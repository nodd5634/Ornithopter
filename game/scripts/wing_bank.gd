extends RefCounted

## Eight force sources. All vectors here use body coordinates, SI units.
## Port front upper/lower, port rear upper/lower, then starboard. Opposed
## blades share a yoke, but have independent travel, feather and motor limits.
const Drive = preload("res://scripts/wing_drive.gd")
const NAMES := ["좌 전상","좌 전하","좌 후상","좌 후하","우 전상","우 전하","우 후상","우 후하"]
enum State { FOLDED, DEPLOYING, DEPLOYED, FLAPPING, GLIDING, FOLDING, DAMAGED, DESTROYED }
const LABEL := ["접힘","전개 중","전개","구동","활공","수납 중","손상","파손"]

class Blade:
	var id: int
	var mount: Vector3
	var joint: Vector3
	var mass := 32.
	var attached := 32.
	var centroid := Vector3.ZERO
	var moment2 := Vector3.ZERO
	var reference_first := Vector3.ZERO
	var reference_second := Vector3.ZERO
	var length: float
	var area := 0.
	var health := 1.
	var hinge := 1.
	var motor := 1.
	var broken := false
	var state := State.DEPLOYED
	var rate := 0.
	var amplitude := 0.
	var phase := 0.
	var plane := 0.
	var incidence := 0.
	var aoa := 0.
	var twist := 0.
	var span := 1.
	var relative := Vector3.ZERO
	var lift := Vector3.ZERO
	var thrust := Vector3.ZERO
	var drag := Vector3.ZERO
	var force := Vector3.ZERO
	var arm := Vector3.ZERO
	var cap := Vector3.ZERO
	var lower := Vector3.ZERO
	var request := Vector3.ZERO
	var allocation := 0.
	var inv_up := Vector3.ZERO
	var inv_down := 0.
	var margin := 0.
	var quality := 1.
	var swept_speed := 0.
	var flow := 0.

	func _init(index:int) -> void:
		id=index
		mount=Drive.mount(id>>1)
		length=Drive.LENGTHS[(id>>1)&1]
		balance(Drive.OPEN_ANGLE[(id>>1)&1])
		reference_first=centroid*mass
		reference_second=moment2

	## Cycle-averaged mass distribution. A linearly tapering spar has
	## density 2(1-x) on [0,1]. Integrate the remaining interval after a
	## tip tear, so clipping the tip cannot remove the whole root mass.
	func balance(angle:float) -> void:
		var t:=reach()
		var area_factor:=t*(2.-t)
		var mean:=t*(1.-2.*t/3.)/(2.-t)
		var variance:=t*t*(2./3.-.5*t)/(2.-t)-mean*mean
		attached=mass*area_factor
		var axis:=Vector3(Drive.side(id>>1)*cos(angle),0.,sin(angle))
		var offset:=Drive.GAP if (id&1)==0 else -Drive.GAP
		centroid=mount+Vector3.UP*offset+axis*(.32+length*mean)
		moment2=Vector3.ONE*centroid.length_squared()-centroid*centroid
		moment2+=(Vector3.ONE-axis*axis)*length*length*variance
		moment2*=attached

	func damage(amount:float, part:=0) -> void:
		match part:
			0: health=clampf(health-amount,0.,1.)
			1: hinge=clampf(hinge-amount,0.,1.)
			2: motor=clampf(motor-amount,0.,1.)
		broken=health<=0.
		quality=sqrt(health)*(.25+.75*health)*hinge*motor
		if broken:
			force=Vector3.ZERO
			state=State.DESTROYED

	## Only physical damage tears the tip off. Motor or hinge loss can
	## stop a stroke without shortening the blade.
	func reach() -> float:
		return 0. if broken else 1.-smoothstep(.45,.95,1.-health)*.42

	func repair() -> void:
		health=1.
		hinge=1.
		motor=1.
		damage(0.)

var blades: Array[Blade]=[]
var target_force:=Vector3.ZERO
var target_torque:=Vector3.ZERO
var delivered:=Vector3.ZERO
var moment:=Vector3.ZERO
var total_drag:=Vector3.ZERO
var sum_lift:=Vector3.ZERO
var sum_thrust:=Vector3.ZERO
var compensation:=1.
var authority:=1.
var peak:=0.
var max_lift:=0.
var trim_lift:=0.
var imbalance:=0.
var losses:=0
var loading:=0.
var mean_area:=1.
var vibration:=0.
var left_right:=Vector2.ZERO

func _init() -> void:
	for i in 8:
		blades.append(Blade.new(i))

func damage(index:int, amount:float, part:=0) -> void:
	blades[index].damage(amount,part)

func prepare(d:Drive, span:float, speed:float, rel:Vector3, spin:Vector3, center:Vector3, limits:Vector3, negative:float, rho:float, deploy:float) -> void:
	var peak_area:=smoothstep(.03,.99,d.widest)
	max_lift=0.
	losses=0
	mean_area=0.
	authority=0.
	left_right=Vector2.ZERO
	var front_rear:=Vector2.ZERO
	total_drag=Vector3.ZERO
	for b in blades:
		var ch:=b.id>>1
		var layer:=1. if (b.id&1)==0 else -1.
		b.span=d.sleeve(ch,span)
		var extension:=smoothstep(.03,.99,b.span)
		var ratio:=extension/maxf(.0001,peak_area) if d.widest>d.narrowest else 1.
		b.joint=d.yoke(ch,span,speed)*Vector3(Drive.side(ch)*.32,layer*Drive.GAP,0.)
		b.arm=b.joint-center
		b.relative=rel+spin.cross(b.arm)
		b.area=b.length*.91*extension*b.health
		b.aoa=atan2(-b.relative.y,maxf(9.,-b.relative.z))
		var drive_factor:=b.quality
		mean_area+=b.health*ratio*.125
		authority+=drive_factor*ratio*.125
		if b.broken:
			losses+=1
		# Cycle-averaged authority from local cross-flow and the tangential
		# speed of the driven spar at 53% span. A stationary crank at rest
		# cannot provide hover. In cruise, forward flow supports feathering.
		b.swept_speed=b.length*.53*PI*d.stroke*d.individual_rate(b.id)*sqrt(drive_factor)*smoothstep(.54,.99,b.span)
		var forward_flow:=maxf(0.,-b.relative.z)
		b.flow=smoothstep(.15,1.,b.swept_speed/21.+forward_flow/62.)
		var load_factor:=.125*drive_factor*b.flow*ratio*cos(d.dihedral[ch])
		b.cap=limits*load_factor
		b.lower=-Vector3(b.cap.x,negative*load_factor,b.cap.z)
		b.inv_up=Vector3.ONE/b.cap.max(Vector3.ONE*.000001)
		b.inv_down=1./maxf(.000001,-b.lower.y)
		max_lift+=b.cap.y
		left_right[b.id>>2]+=b.cap.y
		front_rear[ch&1]+=b.cap.y
		# Profile and reopening drag. Unpowered but intact foils still brake.
		var pressure:=b.relative.length()*rho*b.area
		var opening_load:=deploy if d.travel[ch]>0. else 0.
		b.drag=-b.relative*pressure*(.009+.017*(1.-drive_factor)+opening_load*.061)
		total_drag+=b.drag
		b.request=Vector3.ZERO
	trim_lift=2.*minf(minf(left_right.x,left_right.y),minf(front_rear.x,front_rear.y))

func allocate(force:Vector3, torque:Vector3, d:Drive) -> void:
	target_force=force
	target_torque=torque
	# Projected least squares. Translate the required moment from the mass
	# centre to the mean joint. Solve the diagonal lever-arm terms separately.
	# An intact symmetric rack has an exact solution in one pass. Redistribution
	# uses the actual residual after clipping, so a stalled blade adds no force.
	var pivot:=Vector3.ZERO
	for b in blades:
		pivot+=b.arm*.125
	var lever:=Vector3.ZERO
	for b in blades:
		var r:=b.arm-pivot
		lever+=Vector3(r.z*r.z,r.x*r.x,r.x*r.x)
	lever=lever.max(Vector3.ONE)
	delivered=Vector3.ZERO
	moment=Vector3.ZERO
	var trim:=compensation
	var passes:=7 if authority<.9999 else 4
	for k in passes:
		var error:=force-delivered
		var rot_error:=torque-moment-pivot.cross(error)
		if k>0 and error.length_squared()+rot_error.length_squared()<.01:
			break
		var correction:=1. if k==0 else trim
		var avg:=error*(correction*.125)
		var moment_delta:=rot_error/lever*correction
		delivered=Vector3.ZERO
		moment=Vector3.ZERO
		for b in blades:
			var r:=b.arm-pivot
			var delta:=avg+Vector3(0.,-r.z*moment_delta.x+r.x*moment_delta.z,-r.x*moment_delta.y)
			if k==0:
				delta*=b.quality
			b.request=(b.request+delta).clamp(b.lower,b.cap)
			# One available load budget in three directions. Negative incidence
			# has a different vertical limit; use it even while manoeuvring.
			var scaled:=b.request*b.inv_up
			if b.request.y<0.: scaled.y=b.request.y*b.inv_down
			var effort2:=scaled.length_squared()
			if effort2>1.:
				# Keep more differential lift for roll and pitch at saturation.
				# A common thrust reduction still leaves room to control yaw.
				var lift2:=scaled.y*scaled.y
				var planar:=maxf(0.,effort2-lift2)
				var vertical:=minf(1.,1./sqrt(lift2+.40*planar))
				var horizontal:=minf(1.,sqrt(maxf(0.,1.-lift2*vertical*vertical)/maxf(.000001,planar)))
				b.request*=Vector3(horizontal,vertical,horizontal)
				effort2=1.
			b.allocation=effort2
			b.force=b.request+b.drag
			delivered+=b.force
			moment+=b.arm.cross(b.force)
	peak=0.
	sum_lift=Vector3.ZERO
	sum_thrust=Vector3.ZERO
	loading=0.
	for b in blades:
		b.lift=Vector3.UP*b.request.y
		b.thrust=b.request-b.lift
		sum_lift+=b.lift
		sum_thrust+=b.thrust
		loading+=b.allocation*.125
		b.allocation=sqrt(b.allocation)
		var lateral:=b.request.x*b.inv_up.x
		var longitudinal:=b.request.z*b.inv_up.z
		b.margin=maxf(0.,b.cap.y*sqrt(maxf(0.,1.-lateral*lateral-longitudinal*longitudinal))-b.request.y)
		peak=maxf(peak,b.allocation)
		d.load_ratio[b.id]=b.allocation
		d.condition[b.id]=b.quality
		d.trim[b.id]=clampf((b.request.y-force.y*.125)/maxf(1.,b.cap.y),-1.,1.)
	imbalance=(moment-torque).length()
	vibration=clampf(imbalance/195000.+(1.-authority)*peak*.32,0.,1.)

## Extra positive normal force with unchanged lateral force and no extra
## pitch/roll moment. The dual of the bounded lift problem has two variables.
## The minimum is at a crossing of two hinge constraints (or on a flat face).
## Only instruments need this, so it stays outside the 120 Hz control loop.
func lift_reserve() -> float:
	var best:=0.
	for b in blades:
		if not b.broken: best+=b.margin
	if best<=.01: return 0.
	for i in blades.size():
		var p:=blades[i].arm
		for j in range(i):
			var q:=blades[j].arm
			var det:=p.x*q.z-p.z*q.x
			if absf(det)<.00001: continue
			var x:=(q.z-p.z)/det
			var z:=(p.x-q.x)/det
			var bound:=0.
			for b in blades:
				if not b.broken:
					bound+=b.margin*maxf(0.,1.-x*b.arm.x-z*b.arm.z)
			best=minf(best,bound)
	return best

func sample(d:Drive, target:float, glide:bool) -> void:
	for b in blades:
		var ch:=b.id>>1
		var layer:=1. if (b.id&1)==0 else -1.
		b.rate=d.individual_rate(b.id)
		b.amplitude=d.stroke*b.quality*smoothstep(.54,.99,b.span)
		b.phase=d.blade_phase[b.id]
		b.plane=d.axis_tilt(b.span)+d.dihedral[ch]+atan2(b.thrust.x,absf(b.lift.y)+4500.)*.23
		b.incidence=d.feather(ch,layer,b.span)
		b.twist=d.flex(ch,layer,b.span)*b.length
		if b.broken:
			b.state=State.DESTROYED
		elif b.quality<.999:
			b.state=State.DAMAGED
		elif target>b.span:
			b.state=State.DEPLOYING
		elif target<b.span:
			b.state=State.FOLDING
		elif b.span<.04:
			b.state=State.FOLDED
		elif glide:
			b.state=State.GLIDING
		else:
			b.state=State.FLAPPING if b.rate>.8 else State.DEPLOYED
