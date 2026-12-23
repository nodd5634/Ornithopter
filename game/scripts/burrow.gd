extends RefCounted

## A mineral-plated burrower. The whole body samples one time-shifted centreline.
const Planet = preload("res://scripts/planet.gd")
const COUNT := 34
const LAG := .246
const PERIOD := 21.5
var world: Planet
var head_pos:=Vector3.ZERO
var direction:=Vector3.RIGHT
var cross_axis:=Vector3.FORWARD
var origin:=Vector3.ZERO
var clock:=0.
var active:=false
var threat:=0.
var rumble:=0.
var wake_amp:=0.
var next:=52.
var breaches:=0
var last_hit:=0.
var centerline := PackedVector3Array()
var radius := PackedFloat32Array()
var ground_plane := 0.
var manual := false
var travel := 55.

func init(terrain: Planet) -> void:
	world=terrain
	centerline.resize(COUNT+1)
	radius.resize(COUNT)
	for i in COUNT:
		var u := float(i)/COUNT
		radius[i]=(37.+3.*sin(u*4.8))*lerpf(.86,1.,smoothstep(0.,.1,u))*lerpf(1.,.14,smoothstep(.58,1.,u))

func wake(s, site:=Vector3.INF, force:=false) -> void:
	if active and not force:
		return
	active=true
	manual=force
	clock=0
	var f=s.f
	var flat := Vector3(f.forward.x,0,f.forward.z).normalized()
	var side := flat.cross(Vector3.UP)
	if site.is_finite():
		origin=site
	else:
		origin=f.pos+flat*(368.+minf(f.speed*5.85,649.))
	origin.y=world.ground(origin)
	var side_sign:=1. if breaches%2==0 else -1.
	direction=(side*side_sign-flat*.46).normalized()
	cross_axis=direction.cross(Vector3.UP)
	ground_plane=origin.y
	threat=.03
	head_pos=_path(0.)
	s.emit("tremor",origin)
	s.notify("지진파 감지  ·  모래잠행종 접근",3.)

func _path(t: float) -> Vector3:
	var elapsed:=t-7.85
	var p:=origin+direction*elapsed*travel+cross_axis*(20.*sin(elapsed*.72))
	# A soft floor under the sine: a hard clamp would fold the body where it starts to rise.
	var swing := sin(clampf((t-3.35)/9.1,-.4,1.4)*PI)
	var arch := .5*(swing+sqrt(swing*swing+.02))
	var base:=lerpf(world.ground(p),ground_plane,arch*.91)
	p.y=base-62.+arch*262.
	return p

func tick(s, dt: float) -> void:
	last_hit=maxf(0.,last_hit-dt)
	if not active:
		if s.time>=next and s.mode in [s.FREE,s.CINEMA] and s.f.height<440. and not s.f.on_ground:
			wake(s)
		return
	var before:=clock
	clock+=dt
	if clock>=PERIOD:
		active=false
		threat=0.
		wake_amp=0.
		rumble=0.
		next=s.time+72.+fmod(s.time*1.77,39.)
		return
	threat=smoothstep(0.,2.,clock)*(1.-smoothstep(16.42,21.3,clock))
	wake_amp=threat*(1.-smoothstep(30.,84.,head_pos.y-world.ground(head_pos)))
	for i in COUNT+1:
		centerline[i]=_path(clock-i*LAG)
	head_pos=centerline[0]
	var dist: float=s.f.pos.distance_to(head_pos)
	rumble=threat*clampf(1.11-dist/1010.,0.,1.)
	if before<3.84 and clock>=3.84:
		breaches+=1
		s.emit("breach",head_pos,direction,1.1)
	if before<11.83 and clock>=11.83:
		s.emit("breach",head_pos,direction,1.4)
	if last_hit>0.:
		return
	for i in range(0,COUNT,2):
		var d: Vector3=s.f.pos-centerline[i]
		if d.length()<radius[i]+5.:
			last_hit=1.15
			var impulse:=d.normalized()
			s.f.vel+=impulse*31.+Vector3.UP*18.
			if s.battle!=null:
				s.battle.strike_player(54.,"잠행종 충돌",s)
			else:
				s.f.hurt(54.,"잠행종 충돌")
			s.emit("breach",s.f.pos,direction,1.)
			return
