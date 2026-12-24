extends RefCounted

## Four independent crankshafts. Channels 0..3 are port front, port rear,
## starboard front, starboard rear. Each drives a mirrored upper/lower pair.
## Rotational controls use cycle-averaged power and pitch, never render frames.
const STATIONS := [-1.21, 1.24]
const LENGTHS := [12.86, 12.22]
## Shared by the mesh and the swept contact surface. Z is the chord axis.
const CUTS := [.063,.146,.265,.55,.817,.841,.932,.988,1.]
const WIDTHS := [.163,.39,.511,.478,.377,.363,.281,.132,.024]
const OPEN_ANGLE := [-.175,.112]
const ROOT_Y := .53
const GAP := .665
const HOVER_TILT := .776
const RPM_TRAVEL := .31
const INCIDENCE_TRAVEL := .29
const MAX_RATE := 34.
## Four folding sleeves, one shared by each pair of independently driven
## foils. A seized sleeve holds its current extension in either direction.
const JAM := .14
var extensions:=PackedFloat64Array([1.,1.,1.,1.])
var travel:=PackedFloat64Array([0.,0.,0.,0.])
var sweep_trim:=PackedFloat64Array([-1.,-1.,-1.,-1.])
var mean_extension:=1.
var widest:=1.
var narrowest:=1.
var balance_dirty:=true
var seized:=0
var guarded:=0
const CLEARANCE_ANGLE:=.31
var dihedral:=PackedFloat64Array([0.,0.,0.,0.])
var raised:=false
var blade_phase:=PackedFloat64Array([0.,0.,2.51,2.51,0.,0.,2.51,2.51])
var load_ratio:=PackedFloat32Array([0.,0.,0.,0.,0.,0.,0.,0.])
var condition:=PackedFloat32Array([1.,1.,1.,1.,1.,1.,1.,1.])
var trim:=PackedFloat32Array([0.,0.,0.,0.,0.,0.,0.,0.])

var phase := PackedFloat64Array([.0,2.51,.0,2.51])
var hz := PackedFloat64Array([0.,0.,0.,0.])
var rpm := PackedFloat64Array([0.,0.,0.,0.])
var vane := PackedFloat64Array([0.,0.,0.,0.])
var cruise := 0.
var tilt := 0.
var stroke := 0.
var rate := 0.
var differential := 0.
var torque := Vector3.ZERO
var average := 0.
var limits := 0.
var cycle := 0.

static func side(ch: int) -> float:
	return -1. if ch<2 else 1.

static func front(ch: int) -> float:
	return 1. if (ch&1)==0 else -1.

static func mount(ch: int) -> Vector3:
	return Vector3(side(ch)*(2.12 if (ch&1)==0 else 1.96),ROOT_Y,STATIONS[ch&1])

func reset_extension(value: float) -> void:
	mean_extension=clampf(value,0.,1.)
	extensions.fill(mean_extension)
	narrowest=mean_extension
	widest=mean_extension
	seized=0
	guarded=0
	balance_dirty=true
	travel.fill(0.)
	sweep_trim.fill(-1.)

func sleeve(ch: int, span: float) -> float:
	return extensions[ch] if widest>narrowest else span

func axis_tilt(span: float) -> float:
	return HOVER_TILT*(1.-cruise)*smoothstep(.52,.98,span) if widest>narrowest else tilt

func slew(dt: float, target: float, bearings: PackedFloat32Array, power: float) -> void:
	var previous := extensions.duplicate()
	seized=0
	guarded=0
	for ch in 4:
		if bearings[ch]<JAM or power<.035:
			seized|=1<<ch
			continue
		var rate:=(1.10 if target>previous[ch] else 1.27)
		var health:=.24+.76*smoothstep(JAM,.86,bearings[ch])
		extensions[ch]=move_toward(previous[ch],target,dt*rate*health*sqrt(power))
	# The front bundle must always pass outside the aft one. If a shaft
	# sticks, arrest only its neighbour on that side at the safe angle.
	for fore in [0,2]:
		var aft:int=fore+1
		if extensions[fore]<extensions[aft]:
			var stop:int=fore if target<previous[fore] else aft
			extensions[stop]=extensions[stop^1]
			guarded|=1<<stop
	mean_extension=0.
	widest=0.
	narrowest=1.
	for ch in 4:
		travel[ch]=extensions[ch]-previous[ch]
		if travel[ch]!=0.: balance_dirty=true
		mean_extension+=extensions[ch]*.25
		widest=maxf(widest,extensions[ch])
		narrowest=minf(narrowest,extensions[ch])

func start(airborne: bool) -> void:
	rate=14.4 if airborne else 0.
	stroke=.275 if airborne else .0
	tilt=HOVER_TILT if airborne else 0.
	hz.fill(rate)

func transition(dt: float, along: float, speed: float, drive: float, brake: bool, extension: float) -> void:
	# Airspeed-dependent backsweep is also a physical motion. Freeze it
	# with a seized sleeve and blend back in at a bounded rate on repair.
	var requested:=smoothstep(37.,176.,speed)
	for ch in 4:
		var before:=sweep_trim[ch]
		if before<0.:
			sweep_trim[ch]=requested
		elif not (seized & (1<<ch)):
			sweep_trim[ch]=move_toward(sweep_trim[ch],requested,dt*2.6)
		if sweep_trim[ch]!=before: balance_dirty=true
	# Only forward airflow can carry the wings in cruise. A stall or backslide
	# hands control back to the oblique stroke, even with high groundspeed.
	var advancing := smoothstep(10.,83.,along)
	var wanted := advancing*clampf(along/maxf(1.,speed)*1.18,0.,1.)
	if drive>0. and not brake:
		wanted += (1.-wanted)*drive*.37
	cruise=move_toward(cruise,wanted,dt*(1.51 if brake else 1.12))
	tilt=HOVER_TILT*(1.-cruise)*smoothstep(.52,.98,extension)

func mix_controls(dt: float, demand: Vector3) -> Vector3:
	# A cross-fade of gains would lose one degree of freedom halfway between
	# modes. Rotate the roll/yaw axes in actuator space and use its transpose
	# to convert the *delivered*, travel-limited authority back to moments.
	var a := cruise*PI*.5
	var c := cos(a)
	var s := sin(a)
	var rpm_diff := c*demand.z+s*demand.y
	var vane_diff := c*demand.y-s*demand.z
	var rpm_long := demand.x*c
	var vane_long := demand.x*s
	var rpm_lat := 0.
	var inc_lat := 0.
	var rpm_fb := 0.
	var inc_fb := 0.
	limits=0.
	for i in 4:
		var lateral := -side(i)
		var longitudinal := front(i)
		var dr := lateral*rpm_diff+longitudinal*rpm_long
		var di := lateral*vane_diff+longitudinal*vane_long
		limits=maxf(limits,maxf(absf(dr),absf(di)))
		rpm[i]=move_toward(rpm[i],clampf(dr,-1.,1.),dt*14.5)
		vane[i]=move_toward(vane[i],clampf(di,-1.,1.),dt*21.)
		rpm_lat+=lateral*rpm[i]*.25
		inc_lat+=lateral*vane[i]*.25
		rpm_fb+=longitudinal*rpm[i]*.25
		inc_fb+=longitudinal*vane[i]*.25
	differential=rpm_lat
	torque=Vector3(c*rpm_fb+s*inc_fb, s*rpm_lat+c*inc_lat, c*rpm_lat-s*inc_lat)
	return torque

func cycle_step(dt: float, target_rate: float, target_stroke: float, span: float, clearance: float) -> void:
	var free := smoothstep(.52,.96,span)
	rate=lerpf(rate,target_rate*free,1.-exp(-dt*9.3))
	stroke=lerpf(stroke,target_stroke*free,1.-exp(-dt*9.6))
	# A lower blade must not plough through its own pad during spin-up.
	# The compact stroke opens out immediately once there is clearance.
	var reserve := maxf(.04,clearance+ROOT_Y-GAP-.45)
	stroke=minf(stroke,reserve/(LENGTHS[0]*1.18*maxf(.7,cos(tilt))))
	average=0.
	cycle=fposmod(cycle+rate*dt*TAU,TAU)
	for i in 4:
		var neutral := cycle+(.0 if (i&1)==0 else 2.51)
		# Independent RPM integrates to independent phase. Synchronise gently
		# when the differential is released, never teleport the crank.
		var lock := wrapf(neutral-phase[i],-PI,PI)*.34*(1.-absf(rpm[i]))
		hz[i]=clampf(rate*(1.+rpm[i]*RPM_TRAVEL)+lock*minf(rate*.37,1.),0.,MAX_RATE)
		phase[i]=fposmod(phase[i]+hz[i]*TAU*dt,TAU)
		for idx in [i*2,i*2+1]:
			var f:=individual_rate(idx)
			blade_phase[idx]=fposmod(blade_phase[idx]+dt*TAU*f,TAU)
			average+=f*.125

func individual_rate(idx:int) -> float:
	var free:=smoothstep(.52,.96,extensions[idx>>1]) if widest>narrowest else 1.
	return minf(MAX_RATE,free*hz[idx>>1]*(1.+trim[idx]*.15)*sqrt(condition[idx]))

func blade_angle(ch:int,layer:float,offset:float) -> float:
	var i:=2*ch+int(layer<0.)
	return blade_phase[i]+TAU*individual_rate(i)*offset

func spread(ch: int, extension: float, speed: float) -> float:
	extension=sleeve(ch,extension)
	# The forward shafts stow outside the aft ones. During the last part of
	# the cycle the yokes level first so that the spars clear the tail.
	var parked := 1.292 if (ch&1)==0 else 1.422
	var trim_angle:=sweep_trim[ch] if sweep_trim[ch]>=0. else smoothstep(37.,176.,speed)
	var flying:float = OPEN_ANGLE[ch&1]+.18*trim_angle
	return lerpf(parked,flying,smoothstep(.0,.945,extension))

func yoke(ch: int, extension: float, speed: float) -> Transform3D:
	var swivel := Basis(Vector3.UP,-side(ch)*spread(ch,extension,speed))
	return Transform3D(swivel*Basis(Vector3.RIGHT,-axis_tilt(sleeve(ch,extension))),mount(ch))

func opening(ch: int, span: float, offset := 0., layer:=1.) -> float:
	span=sleeve(ch,span)
	var active := smoothstep(.54,.99,span)
	var t := blade_angle(ch,layer,offset)
	var rest := lerpf(.014,.032+.016*front(ch),active)
	# One crank, two opposite motions: no paths through the other blade.
	return rest+active*stroke*condition[ch*2+int(layer<0.)]*(.549+.502*sin(t))*(1.+rpm[ch]*.105)

## Lowest and highest opening angle of the current stroke, for drawing its sweep.
func arc(ch: int, span: float) -> Vector2:
	span=sleeve(ch,span)
	var active := smoothstep(.54,.99,span)
	var rest := lerpf(.014,.032+.016*front(ch),active)
	var reach := active*stroke*(1.+rpm[ch]*.105)
	return Vector2(rest+reach*.047,rest+reach*1.051)

func feather(ch: int, layer: float, span: float, offset := 0.) -> float:
	span=sleeve(ch,span)
	var t := blade_angle(ch,layer,offset)
	var i:=ch*2+int(layer<0.)
	var dynamic_pitch := layer*cos(t)*minf(.56,stroke*1.73)*condition[i]+.12*trim[i]
	return lerpf(.14,.059+dynamic_pitch+vane[ch]*INCIDENCE_TRAVEL,smoothstep(.52,1.,span))

func blade_local(ch: int, layer: float, span: float, offset := 0.) -> Transform3D:
	var sweep_axis := Vector3.BACK
	var hinge := Basis(sweep_axis,side(ch)*(dihedral[ch]+layer*opening(ch,span,offset,layer)))
	var chord := Basis(Vector3.RIGHT,feather(ch,layer,span,offset))
	return Transform3D(hinge*chord,Vector3(side(ch)*.32,layer*GAP,0.))

static func spar(ch: int, fraction: float, bend := 0.) -> Vector3:
	var x: float = LENGTHS[ch&1]*fraction
	var y := .087*fraction*fraction+.035*sin(fraction*PI)+x*x*bend
	var z := .72*fraction*fraction*fraction-.17*fraction
	return Vector3(side(ch)*x,y,z)

func tip(ch: int, layer: float, span: float, speed: float, fraction:=1.) -> Vector3:
	return yoke(ch,span,speed)*blade_local(ch,layer,span)*spar(ch,fraction,flex(ch,layer,span))

func flex(ch: int, layer: float, span: float, offset := 0.) -> float:
	span=sleeve(ch,span)
	var t := blade_angle(ch,layer,offset)
	return -layer*.009*condition[ch*2+int(layer<0.)]*stroke*cos(t-.32)*smoothstep(.6,1.,span)
