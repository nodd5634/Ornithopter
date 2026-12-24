extends RefCounted

## Collision skin of one airframe. Sweeps five longitudinal rails on each
## tapered foil. The rails share the visible spar, chord, hinge and flex.
const Drive = preload("res://scripts/wing_drive.gd")
const Bank = preload("res://scripts/wing_bank.gd")
const Planet = preload("res://scripts/planet.gd")
const SKIN := .145
const WIDTH_SAMPLES := [-1.,-.5,0.,.5,1.]
const CUT_INDEX := [-1,1,2,3,4,6,8]
const FIN := [Vector3(1.2,1.8,8.1),Vector3(-1.2,1.8,8.1)]
const TAIL := 8
var old_frame := Transform3D.IDENTITY
var old_yoke: Array[Transform3D] = []
var old_pose: Array[Transform3D] = []
var old_bend := PackedFloat32Array()
var targets := []
var blade := -1
var point := Vector3.ZERO
var fraction := 1.
var velocity := Vector3.ZERO
var clearance := 90.
var low_blade := -1
var low_point := Vector3.ZERO

func _init() -> void:
	old_yoke.resize(4)
	old_pose.resize(8)
	old_bend.resize(8)

## Save the actual previous pose before the crank, actuators and rigid body
## advance. No dependence on render rate, exposure, or a prior frame of contact.
func begin(frame: Transform3D, drive: Drive, span: float, speed: float, obstacles: Array, near_ground: bool) -> void:
	old_frame = frame
	targets = obstacles
	blade = -1
	fraction = 1.
	low_blade = -1
	clearance = 90.
	if targets.is_empty() and not near_ground:
		return
	for ch in 4:
		old_yoke[ch] = frame*drive.yoke(ch,span,speed)
		for tier in 2:
			var i := ch*2+tier
			var layer := 1. if tier==0 else -1.
			old_pose[i] = old_yoke[ch]*drive.blade_local(ch,layer,span)
			old_bend[i] = drive.flex(ch,layer,span)

func trace(frame: Transform3D, drive: Drive, bank: Bank, span: float, speed: float, dt: float, terrain: Planet) -> void:
	if targets.is_empty() and terrain==null:
		return
	for b in bank.blades:
		if b.broken:
			continue
		var i := b.id
		var ch := i>>1
		var layer := 1. if (i&1)==0 else -1.
		var yoke := frame*drive.yoke(ch,span,speed)
		var end := yoke*drive.blade_local(ch,layer,span)
		var bend := drive.flex(ch,layer,span)
		var reach := b.reach()
		if terrain!=null:
			_ground(terrain,i,end,bend,reach)
		# Curved strokes need intermediate poses near a reversal. At 34 Hz the
		# arc between samples stays below 26 degrees of crank phase.
		var count := clampi(ceili(drive.individual_rate(i)*dt*14.),1,4)
		if targets.is_empty() and clearance>3.5:
			continue
		var previous := old_pose[i]
		var previous_bend := old_bend[i]
		for n in count:
			var t := float(n+1)/count
			var pose := end
			var flex := bend
			if n+1<count:
				var offset := (t-1.)*dt
				pose = old_yoke[ch].interpolate_with(yoke,t)*drive.blade_local(ch,layer,span,offset)
				flex = drive.flex(ch,layer,span,offset)
				if terrain!=null and clearance<3.5:
					_ground(terrain,i,pose,flex,reach)
			if not targets.is_empty() and float(n)/count<=fraction:
				_panel(i,previous,pose,previous_bend,flex,reach,float(n)/count,1./count,dt)
			previous = pose
			previous_bend = flex
	if targets.is_empty():
		return
	for fin in FIN:
		var a: Vector3 = old_frame*fin
		var b: Vector3 = frame*fin
		var impact: Variant = Planet.first_hit(a,b,targets,.17)
		if impact is Vector3:
			var t := a.distance_to(impact)/maxf(.00001,a.distance_to(b))
			if t<=fraction:
				fraction = t
				blade = TAIL
				point = impact
				velocity = (b-a)/dt

func _ground(world: Planet, i: int, pose: Transform3D, bend: float, reach: float) -> void:
	# The height survey has a six-metre grid. Sample the bent spar at
	# shorter intervals and both edges where a bank can touch the ground.
	for k in CUT_INDEX:
		var t: float = Drive.CUTS[k] if k>=0 else 0.
		var p := pose*Drive.spar(i>>1,minf(t,reach),bend)
		var h := p.y-world.surface(p)-SKIN
		if h<1.3:
			var width: float = Drive.WIDTHS[k] if k>=0 else .21
			for side in [-1.,1.]:
				var q: Vector3 = p+pose.basis.z*width*side
				_low(i,q,q.y-world.surface(q)-SKIN)
		_low(i,p,h)
		if t>=reach:
			break

func _low(i: int, p: Vector3, h: float) -> void:
	if h<clearance:
		low_point = p
		clearance = h
		low_blade = i

func _panel(i: int, before: Transform3D, after: Transform3D, bend0: float, bend1: float,
		reach: float, start: float, duration: float, dt: float) -> void:
	var ch := i>>1
	var a := before.origin
	var c := after.origin
	var half_width := .21
	var prev_t := 0.
	for k in CUT_INDEX:
		if k<0:
			continue
		var t := minf(Drive.CUTS[k],reach)
		var w := lerpf(half_width,Drive.WIDTHS[k],(t-prev_t)/(Drive.CUTS[k]-prev_t))
		var b := before*Drive.spar(ch,t,bend0)
		var d := after*Drive.spar(ch,t,bend1)
		var bound := AABB(a,Vector3.ZERO).expand(b).expand(c).expand(d).grow(maxf(w,half_width)+SKIN)
		for solid in targets:
			if solid is AABB:
				if not bound.intersects(solid):
					continue
			else:
				var center := Vector3(solid.x,solid.y,solid.z)
				if center.distance_squared_to(center.clamp(bound.position,bound.end))>solid.w*solid.w:
					continue
			for rail: float in WIDTH_SAMPLES:
				var z0 := before.basis.z*rail
				var z1 := after.basis.z*rail
				_rail(i,solid,a+z0*half_width,b+z0*w,c+z1*half_width,d+z1*w,start,duration,dt)
		if t>=reach:
			break
		a = b
		c = d
		half_width = w
		prev_t = t

## At midpoint the moving segment is within half its maximum endpoint
## displacement. Reject the entire interval if even this inflated rail misses.
## Bisect near contact, earlier half first, down to a 4 cm spatial tolerance.
func _rail(i: int, solid: Variant, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		start: float, duration: float, dt: float) -> void:
	if start>fraction:
		return
	var left := (a+c)*.5
	var right := (b+d)*.5
	var pad := .5*maxf(a.distance_to(c),b.distance_to(d))
	var hit: Variant = Planet.entry(left,right,solid,SKIN+pad)
	if hit==null:
		return
	if pad>.04 and duration>.0005:
		_rail(i,solid,a,b,left,right,start,duration*.5,dt)
		_rail(i,solid,left,right,c,d,start+duration*.5,duration*.5,dt)
		return
	var t := start+.5*duration
	if t>fraction:
		return
	blade = i
	fraction = t
	point = hit
	var along := clampf(left.distance_to(point)/maxf(.001,left.distance_to(right)),0.,1.)
	velocity = (c-a).lerp(d-b,along)/(duration*dt)
