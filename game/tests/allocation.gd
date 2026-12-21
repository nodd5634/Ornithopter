extends SceneTree

const Flight=preload("res://scripts/flight.gd")
const Command=preload("res://scripts/command.gd")
const Planet=preload("res://scripts/planet.gd")
const DT:=1./120.
var world:=Planet.new()
var f:Flight
var c:Command
var failed:=0
var n:=0

func reset(h:=850.,damage:=[]) -> void:
	f=Flight.new()
	f.start(world,Vector3.ZERO,h)
	c=Command.new()
	for index in damage:
		f.damage_wing(index,1.)

func step(t:float) -> void:
	for i in roundi(t/DT):
		f.step(DT,c,world)

func verify(ok:bool,label:String,data:Variant) -> void:
	n+=1
	if not ok: failed+=1
	print("PASS " if ok else "FAIL ",label," | ",data)

func _initialize() -> void:
	reset(0.)
	f.engine_running=false
	c.climb=1.
	step(1.4)
	verify(f.on_ground and f.freq<.01 and f.wings.max_lift<.01,"engine stop prevents lift",[f.freq,f.wings.max_lift])
	f.engine_running=true
	step(1.8)
	verify(f.height>10. and f.wings.blades[0].swept_speed>10.,"spool before takeoff",[f.height,f.freq])
	reset()
	c.strafe=1.
	step(1.5)
	var lateral:=f.vel.x
	verify(lateral>4. and absf(f.bank)<.012,"level right translation",[f.vel,f.bank])
	reset()
	c.strafe=1.
	c.bank=1.
	step(1.5)
	verify(f.vel.x>lateral*1.5,"inclined thrust adds to local translation",[lateral,f.vel.x,f.bank])
	for a in [PI*.5,PI,-PI*.5]:
		reset()
		f.set_manual(true)
		f.orient(Basis(Vector3.FORWARD,a))
		c.climb=1.
		step(.32)
		var specific:=f.accel+Vector3.UP*Flight.WEIGHT_G
		verify(specific.dot(f.axes.y)>15. and absf(specific.dot(f.axes.x))<2.,"local up %d"%rad_to_deg(a),specific)
	reset()
	step(2.)
	var normal:=f.wings.blades[1].lift.y
	var rate:=f.freq
	c.boost=true
	step(1.)
	verify(f.freq>rate+3. and f.charge<1. and f.heat>0.,"power drives crank and energy",[rate,f.freq,f.charge])
	c.drive=1.
	c.strafe=.35
	c.yaw=.2
	c.pitch=.12
	c.bank=.48
	c.climb=.5
	step(1.1)
	var force:=Vector3.ZERO
	var torque:=Vector3.ZERO
	for b in f.wings.blades:
		force+=b.force
		torque+=(b.joint-f.center).cross(b.force)
	verify(force.distance_to(f.wings.delivered)<.15 and torque.distance_to(f.wings.moment)<.2,"sum F and r cross F",[force,torque])
	verify(f.vel.is_finite() and f.omega.is_finite() and f.vel.abs()[f.vel.abs().min_axis_index()]>.2 and f.omega.abs()[f.omega.abs().min_axis_index()]>.03,"combined six axes",[f.vel,f.omega])
	for idx in 8:
		reset(850.,[idx])
		step(6.)
		var other:=f.wings.blades[idx^1]
		var lost:=f.wings.blades[idx]
		verify(lost.force==Vector3.ZERO and lost.rate==0. and other.lift.y>normal*1.08 and absf(f.bank)<.1 and absf(f.vel.y)<1. and f.axes.y.y>.98,"loss %d compensated"%idx,[other.lift.y,normal,f.vel,f.bank])
	reset(850.,[4])
	f.wings.compensation=0.
	step(1.1)
	verify(absf(f.bank)>.01 or absf(f.vel.y)>.3,"uncompensated output",[f.bank,f.vel,f.wings.imbalance])
	reset(850.,[0,3,4,7])
	step(4.)
	var symmetric:=f.vel.y
	verify(absf(symmetric)<1. and absf(f.bank)<.05,"four balanced losses",[f.vel,f.status()])
	reset(850.,[4,5,6,7])
	step(4.)
	verify(f.vel.y<symmetric-10. and f.wings.trim_lift<1. and f.axes.is_finite(),"four unilateral losses",[f.vel,f.status(),f.bank])
	reset(850.,[0,1,2,3,4,5,6])
	step(3.)
	verify(f.wings.max_lift<f.mass*Flight.WEIGHT_G and f.vel.y< -10.,"insufficient lift",[f.vel,f.wings.max_lift])
	reset(120.,[0,1,2,3,4,5,6,7])
	c.climb=1.
	c.bank=1.
	step(2.)
	verify(f.vel.y< -19. and f.wings.delivered.length()<.05 and f.wings.moment.length()<.05,"no ghost lift or torque",[f.wings.delivered,f.vel])
	step(7.)
	verify(f.dead and f.touchdown_count==1,"physical crash after total loss",f.last_cause)
	reset()
	f.damage_wing(1,.65,1)
	f.damage_wing(6,.48,2)
	step(1.)
	verify(f.wings.blades[1].rate<f.wings.blades[0].rate and f.wings.blades[6].cap.y<f.wings.blades[7].cap.y,"joint and motor derating",[f.wings.blades[1].rate,f.wings.blades[0].rate])
	reset()
	f.damage_part(Flight.Part.ENGINE,.87)
	step(3.)
	verify(f.vel.y< -10. and f.engine<.2,"engine-limited descent",[f.vel,f.engine])
	reset()
	f.span=0.
	f.vel=Vector3.FORWARD*268.
	step(.8)
	verify(f.wings.blades[0].hinge<1. and f.deployment_load>.15,"overspeed deployment stress",[f.wings.blades[0].hinge,f.deployment_load])
	reset()
	f.span=0.
	f.vel=Vector3.FORWARD*98.
	step(1.)
	verify(f.wings.blades[0].hinge==1.,"safe recovery",f.wings.blades[0].hinge)
	print("ALLOCATION %d/%d"%[n-failed,n])
	quit(1 if failed else 0)
