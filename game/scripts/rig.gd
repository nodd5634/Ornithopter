extends Camera3D

const Planet = preload("res://scripts/planet.gd")
const Flight = preload("res://scripts/flight.gd")
const NAMES := ["추적", "조종석", "자유 관찰", "시네마틱", "측면", "하부"]
const CHASE := 0
const PILOT := 1
const ORBIT := 2
const FILM := 3
const SIDE := 4
const BELLY := 5

var mode := CHASE
var orbit := Vector2(2.28,.25)
var boom := 23.7
var shake := .55
var impulse := 0.0
var heading := 0.0
var carrier := Basis.IDENTITY
var horizon := Basis.IDENTITY
var chase_strength := .31
var clearance_blend := 0.
var roll := 0.0
var clock := 0.0
var reset := true
var lead := Vector3.ZERO
var look := Vector2.ZERO
var zoom := 1.0
var augment := false
var inversion := 1.0
var selected_fov := 59.0

func _ready() -> void:
	near = .1
	far = 22500
	fov = selected_fov
	current = true

func switch_to(next: int) -> void:
	mode = posmod(next, NAMES.size())
	orbit = Vector2(2.28,.25)
	look = Vector2.ZERO
	zoom = 1.
	near = .037 if mode==PILOT else .15
	set_cull_mask_value(2,mode!=PILOT)
	reset = true

func spin(motion: Vector2) -> void:
	if mode==PILOT:
		look = (look+motion*Vector2(-.0028,.0028*inversion)).clamp(Vector2(-1.36,-.98),Vector2(1.36,.83))
	else:
		orbit.x -= motion.x*.005
		orbit.y = clampf(orbit.y+motion.y*.004*inversion,-1.26,1.38)

func adjust_zoom(amt: float) -> void:
	zoom = clampf(zoom*pow(.91,amt),.56,2.28)

func bump(value: float) -> void:
	impulse = minf(1.8,impulse+value)

func _safe_position(pivot: Vector3, eye: Vector3, world: Planet) -> Vector3:
	var delta := eye-pivot
	var limited := eye
	if minf(eye.y,pivot.y)<world.ground(pivot)+delta.length()*1.4+6.:
		for j in range(1,9):
			var t := j*.125
			var point := pivot.lerp(limited,t)
			limited.y += maxf(0,world.surface(point)+1.15-point.y)/t
	limited = world.camera_guard(pivot,limited)
	limited.y = maxf(limited.y,world.surface(limited)+.73)
	return limited

func _transport(f: Flight, dt: float, gain: float) -> Basis:
	# Parallel transport through the poles. Yaw and bank both wrap at the
	# vertical, so an Euler chase flips at the top of even a perfect loop.
	if reset:
		carrier=f.axes if absf(f.forward.y)>.94 else Basis.looking_at(f.forward,Vector3.UP)
		horizon=carrier
		heading=f.yaw
	var delta := Quaternion(-carrier.z,f.forward)
	carrier=(Basis(delta)*carrier).orthonormalized()
	var world_up := Vector3.UP.slide(f.forward)
	var follows_loop := carrier.y.dot(f.axes.y)>.60 and (f.axes.y.y<.24 or absf(f.forward.y)>.68)
	if world_up.length_squared()>.008 and not follows_loop:
		var unwind := carrier.y.signed_angle_to(world_up.normalized(),f.forward)
		var rate := clampf(unwind*3.4,-2.13,2.13)
		carrier=carrier.rotated(f.forward,rate*dt)
	horizon=horizon.slerp(carrier,gain).orthonormalized()
	# Looking across the wing plane reveals the bank but keeps the desert
	# readable. Sine is continuous even when the aircraft rolls past 180°.
	var lean := f.axes.y.dot(carrier.x)*chase_strength
	roll=lerpf(roll,lean,1. if reset else 1.-exp(-dt*6.8))
	var flat := Vector2(f.forward.x,f.forward.z)
	if flat.length_squared()>.075:
		heading=lerp_angle(heading,f.yaw,minf(gain,.112))
	return horizon

func follow(f: Flight, dt: float, world: Planet, storm: float, freelook := false) -> void:
	clock += dt
	var fast := smoothstep(12,208,f.speed)
	var vibration := (.014 + storm*.18+f.damage_flash*.19+f.wings.vibration*.24+f.deployment_load*.16+.035*float(f.overdrive)+.024*fast+impulse)*shake
	impulse = move_toward(impulse,0.0,dt*3.6)
	var tremor := Vector3(sin(clock*41.4)+.31*sin(clock*92.),cos(clock*55.2)+.46*sin(clock*72.3),cos(clock*27.3))
	var target_fov := selected_fov + fast*10.
	if mode==PILOT:
		if not freelook:
			look = look.lerp(Vector2.ZERO,1.0-exp(-dt*6.))
		var eye := Vector3(0,.673,-3.39) + tremor*vibration*.027
		eye -= (f.axes.transposed()*f.accel).limit_length(28.)*.0015
		var head := Basis(Vector3.UP,look.x)*Basis(Vector3.RIGHT,-.058-look.y)
		transform = Transform3D(f.axes*head,f.pos+f.axes*eye)
		target_fov = 76.+fast*6.
	else:
		var gain := 1.0 if reset else 1.-exp(-dt*7.3)
		var pursuit := _transport(f,dt,gain)
		lead=lead.lerp(f.accel.limit_length(38.),gain*.74)
		var projected_bank := absf(f.axes.x.dot(pursuit.y))
		var frame_wing := maxf(smoothstep(.44,.96,projected_bank),smoothstep(.8,2.38,absf(f.omega.z)))
		clearance_blend=lerpf(clearance_blend,frame_wing*f.span,1. if reset else 1.-exp(-dt*(8.6 if frame_wing>clearance_blend else 2.84)))
		var offset := pursuit*Vector3(0,5.29+fast,boom+fast*2.2+clearance_blend*7.6)*zoom
		var focus := f.pos+pursuit*Vector3(0,3.31-clearance_blend*1.83,-1.73)
		var view_roll := roll
		if freelook and mode==CHASE:
			offset = pursuit*Basis(Vector3.UP,orbit.x)*Basis(Vector3.RIGHT,-orbit.y)*Vector3.BACK*boom*zoom
			focus = f.pos
			view_roll = 0
		elif mode==ORBIT:
			offset = Basis(Vector3.UP,orbit.x)*Basis(Vector3.RIGHT,-orbit.y)*Vector3.BACK*(boom+2.2)*zoom
			target_fov = 50.0
			focus = f.pos+Vector3.UP*.25
			view_roll = 0
		elif mode==FILM:
			var angle := clock*.119+1.99
			var rise := .206+.245*sin(clock*.29)
			offset = Basis(Vector3.UP,angle-heading)*Basis(Vector3.RIGHT,-rise)*Vector3.BACK*(27.+5.2*sin(clock*.137))*zoom
			target_fov = 41.0+3.2*cos(clock*.129)
			focus = f.pos+f.forward*1.20+Vector3.UP*.32
			view_roll = .054*sin(clock*.2)
		elif mode==SIDE or mode==BELLY:
			offset = pursuit*(Vector3(26,1.3,-2.32) if mode==SIDE else Vector3(5,-19,9))*zoom
			target_fov = 43. if mode==SIDE else 61.
			focus = f.pos+f.forward*.81
			view_roll = 0.
		var eye := f.pos+offset-lead*.047
		if mode==BELLY and f.height<8:
			eye = f.pos+pursuit*Vector3(16.,-1.4,15.)*zoom
		eye = _safe_position(f.pos,eye,world)
		eye += tremor*vibration
		var up := (Vector3.UP if mode in [ORBIT,FILM] else pursuit.y).rotated(-pursuit.z,view_roll)
		if absf((focus-eye).normalized().dot(up))>.986:
			up = pursuit.z if absf((focus-eye).normalized().dot(pursuit.z))<.95 else pursuit.x
		look_at_from_position(eye,focus+tremor*vibration*.24,up)
	if augment:
		target_fov *= .70
	fov = lerpf(fov,target_fov,1. if reset else 1.-exp(-dt*5.))
	reset = false
