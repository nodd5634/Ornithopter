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
	locked_sleeves()
	mass_properties()
	reserve()
	print("ALLOCATION %d/%d"%[n-failed,n])
	quit(1 if failed else 0)

func reserve() -> void:
	reset()
	step(.5)
	var room:=f.wings.lift_reserve()
	verify(room>70000. and room<=f.wings.max_lift-f.wings.sum_lift.y+1.,"hover has finite balanced reserve",room)
	f.toggle_fold()
	step(1.)
	verify(f.wings.lift_reserve()==0.,"zero available reserve when folded",f.wings.lift_reserve())
	reset(850.,[0,1,2,3])
	step(.32)
	verify(f.wings.lift_reserve()<1.,"unilateral thrust cannot add balanced lift",f.wings.lift_reserve())
	reset()
	c.drive=1.
	c.boost=true
	c.climb=1.
	step(.35)
	verify(f.wings.lift_reserve()<room,"surge and climb consume shared margin",[room,f.wings.lift_reserve()])

func mass_properties() -> void:
	reset()
	var kg:=f.mass
	var nominal:=f.inertia
	f.toggle_fold()
	f.omega.z=1.5
	var peak:=0.
	var max_diff:=0.
	for i in 120:
		var old:=f.inertia
		var spin:=f.omega*Flight.SIGN_AXES
		f.step(DT,c,world)
		peak=maxf(peak,f.shape_torque.length())
		max_diff=maxf(max_diff,(old*spin-f.inertia*spin-f.shape_torque*DT).length())
	verify(f.span==0. and f.mass==kg and f.center.z>.16 and absf(f.center.x)<.0001,"fold shifts CG aft, not laterally",f.center)
	verify(f.inertia.z<.55*nominal.z and f.inertia.x>nominal.x and f.inertia.y>0.,"fold changes diagonal moments",f.inertia)
	verify(peak>100. and max_diff<.025,"internal angular momentum balance",[peak,max_diff])
	f.toggle_fold()
	step(1.3)
	verify(f.mass==kg and f.center.length()<.0001 and f.inertia.is_equal_approx(nominal),"sweep returns to calibrated mass properties",[f.center,f.inertia])
	reset()
	f.damage_wing(2,1.,2)
	verify(f.mass==kg and f.center.is_zero_approx(),"motor failure does not eject a spar",f.center)
	f.damage_wing(2,.96)
	verify(f.mass<kg and f.mass>kg-32. and f.center.x>0. and f.inertia.z<nominal.z,"torn tip sheds only outboard mass",[f.mass,f.inertia])
	f.damage_wing(2,1.)
	verify(f.mass==kg-32. and f.wings.blades[2].attached==0.,"whole spar loss counted once",f.mass)
	f.repair()
	verify(f.mass==kg and f.inertia==nominal and f.center.is_zero_approx(),"full repair restores exact dry reference",f.inertia)

func locked_sleeves() -> void:
	for i in 8:
		reset()
		var ch:=i>>1
		var other:=ch^1
		f.toggle_fold()
		step(.3)
		var d:=f.drive
		var stop:=d.extensions[ch]
		var angle:=d.spread(ch,f.span,f.airspeed)
		f.damage_wing(i,1.,1)
		f.vel=Vector3.FORWARD*123.
		step(.9)
		verify(is_equal_approx(d.extensions[ch],stop) and d.seized==1<<ch and
			is_equal_approx(d.spread(ch,f.span,f.airspeed),angle) and d.extensions[ch^2]==0.,
			"seized bearing holds extension and sweep under airflow %d"%i,[stop,d.extensions,d.seized])
		var guarded:=ch&1
		verify(d.extensions[other]==(stop if guarded else 0.) and d.guarded==(1<<other if guarded else 0),
			"aft blockage protects fore bundle only %d"%i,[d.guarded,d.extensions])
		f.toggle_fold()
		step(1.35)
		verify(d.extensions[ch]==stop and d.extensions[other]==(1. if guarded else stop) and d.extensions[ch^2]==1. and
			f.wings.blades[i^1].span==stop and d.guarded==(0 if guarded else 1<<other),
			"reverse command remains ordered %d"%i,[d.guarded,d.extensions])
		f.repair()
		step(DT)
		verify(d.extensions[ch]>stop and d.extensions[ch]<=stop+1.1*DT+.0001,"repair respects slew rate %d"%i,d.extensions[ch])
		step(.6)
		verify(d.seized==0 and d.guarded==0 and f.span==1. and f.axes.is_finite(),"restored geometry %d"%i,d.extensions)
	reset()
	f.span=0.
	f.damage_wing(0,1.,1)
	step(1.12)
	var b:=f.wings.blades[1]
	verify(f.drive.extensions==PackedFloat64Array([0.,0.,1.,1.]) and b.force.is_zero_approx() and b.rate==0. and b.area==0. and
		b.amplitude==0. and b.cap.is_zero_approx() and f.wings.blades[5].cap.y>1000.,
		"stowed partner has no phantom authority",[b.rate,b.force,b.cap,f.drive.extensions])
	reset()
	f.damage_wing(0,1.,2)
	f.toggle_fold()
	step(1.)
	verify(f.span==0. and f.drive.seized==0,"motor failure leaves sleeve free",f.drive.extensions)
	reset()
	f.damage_wing(0,.58,1)
	f.toggle_fold()
	step(.42)
	verify(f.drive.extensions[0]>f.drive.extensions[1]+.14 and f.drive.seized==0,
		"damaged bearing slows before seizure",f.drive.extensions)
	reset()
	f.damage_part(Flight.Part.POWER,1.)
	f.toggle_fold()
	step(.7)
	verify(f.span==1. and f.drive.seized==15 and f.omega.is_finite(),"no powered folding after bus loss",f.drive.extensions)
