extends RefCounted

const Session = preload("res://scripts/sortie.gd")
const Rig = preload("res://scripts/rig.gd")

## A slow tracking shot in the playable valley, using the flight mesh and rig.
var elapsed := 0.
var angle := -2.435
var distance := 21.3
var rise := 3.11
var shift := .226
var heading := -3.61
var sun_time := 17.27
var origin := Vector3(131,256,-574)
var bank := -.298

func begin(s: Session, cam: Rig) -> void:
	elapsed=0.
	s.f.start(s.world,origin,143.,heading)
	s.f.gear=0.
	s.f.gear_target=false
	s.hud=false
	s.hour=sun_time
	cam.switch_to(Rig.CHASE)
	cam.near=.32
	cam.fov=42.
	step(s,cam,0.)

func step(s: Session,cam: Rig,dt: float) -> void:
	elapsed+=dt
	var t:=elapsed
	var f:=s.f
	var base:=Basis(Vector3.UP,-heading)
	f.pos=origin+base*Vector3(sin(t*.069)*35.,sin(t*.58)*2.3+sin(t*.157)*5.7,-315.*sin(t*.053))
	f.yaw=heading+.054*sin(t*.254)
	f.pitch=.036+.018*sin(t*.31)
	f.bank=bank+.062*sin(t*.387)
	f.axes=Basis(Vector3.UP,-f.yaw)*Basis(Vector3.RIGHT,f.pitch)*Basis(Vector3.BACK,-f.bank)
	f.forward=-f.axes.z
	f.height=f.pos.y-s.world.ground(f.pos)
	f.airspeed=86.
	f.engine=.62+.131*sin(t*.58)
	f.freq=2.49+.51*cos(t*.81)
	f.amplitude=.287+.042*sin(.46*t)
	var d:=f.drive
	d.cruise=.73+.24*sin(t*.24)
	d.tilt=(1.-d.cruise)*d.HOVER_TILT
	d.stroke=f.amplitude
	for i in 4:
		d.hz[i]=f.freq
		d.phase[i]=1.46+sin(t*.81)*.38+t*5.2+2.59*(i&1)+d.side(i)*.046
		d.blade_phase[i*2]=d.phase[i]
		d.blade_phase[i*2+1]=d.phase[i]
	f.span=1.
	f.wind=Vector3(8.,0.,-4.)
	var view_angle := angle+.073*sin(t*.174)
	var offset := base*Basis(Vector3.UP,view_angle)*Vector3(0,rise+sin(t*.283)*.84,distance+sin(t*.189)*.98)
	var right:=(-offset).normalized().cross(Vector3.UP).normalized()
	var focus := f.pos-right*offset.length()*shift+Vector3.UP*.9
	cam.look_at_from_position(f.pos+offset,focus,Vector3.UP)
