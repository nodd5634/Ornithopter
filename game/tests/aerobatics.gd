extends SceneTree

const Flight = preload("res://scripts/flight.gd")
const Command = preload("res://scripts/command.gd")
const Rig = preload("res://scripts/rig.gd")
const Controls = preload("res://scripts/controls.gd")
const Profile = preload("res://scripts/profile.gd")
const Planet = preload("res://scripts/planet.gd")
const DT:=1./120.
var sim:=Planet.new()
var f:Flight
var cmd:=Command.new()
var cam:=Rig.new()
var keys:=Controls.new()
var count:=0
var fails:=0
var origin:=Vector3.ZERO
var spin:=Vector3.ZERO
var max_g:=0.
var low:=0.
var high:=0.
var max_aoa:=0.
var cam_jump:=0.
var prev:=Basis.IDENTITY
var max_bank:=0.
var min_up:=1.
var finite:=true

func check(title: String, ok: bool, result: Variant) -> void:
	count+=1
	if not ok:
		fails+=1
	print("PASS " if ok else "FAIL ",title, " | ",result)

func start(speed:=0., height:=800.) -> void:
	f=Flight.new()
	f.start(sim,Vector3.ZERO,height)
	f.vel=f.forward*speed
	f.airspeed=speed
	f.drive.cruise=smoothstep(10.,83.,speed)
	origin=f.pos
	spin=Vector3.ZERO
	low=0.
	high=0.
	max_g=0.
	max_aoa=0.
	cam_jump=0.
	max_bank=0.
	min_up=1.
	prev=Basis.IDENTITY
	finite=true
	keys.reset()
	cmd.clear()
	cam.switch_to(0)

func press(codes: Array, down:=true) -> void:
	for code in codes:
		var e:=InputEventKey.new()
		e.physical_keycode=code
		e.pressed=down
		keys.receive(e)

func step(t: float) -> void:
	for j in roundi(t/DT):
		keys.sample(cmd,DT)
		f.step(DT,cmd,sim)
		min_up=minf(min_up,f.axes.y.y)
		spin+=f.omega*DT
		low=minf(low,f.pos.y-origin.y)
		high=maxf(high,f.pos.y-origin.y)
		max_g=maxf(max_g,f.g_load)
		max_aoa=maxf(max_aoa,absf(f.aoa))
		max_bank=maxf(max_bank,absf(f.bank))
		finite=finite and f.axes.is_finite() and f.pos.is_finite() and absf(f.axes.determinant()-1.)<.0001
		if j%2==1:
			var b:=cam._transport(f,DT*2.,1. if cam.reset else 1.-exp(-14.6*DT))
			var frame:=b.rotated(-b.z,cam.roll)
			if not cam.reset:
				cam_jump=maxf(cam_jump,prev.get_rotation_quaternion().angle_to(frame.get_rotation_quaternion()))
			cam.reset=false
			prev=frame

func _initialize() -> void:
	keys.init(Profile.new(),cam)
	keys.simulated=true
	# Compare identical wind fields with hover hold disengaged. A wind gust
	# and actively banking the aircraft are distinct sources of side motion.
	start()
	f.aid_hover=false
	step(.1)
	var wind_drift:=f.vel.x
	start()
	press([KEY_D])
	step(.1)
	check("no instant hover slide",absf(f.vel.x-wind_drift)<.055 and f.bank>0.,[f.bank,f.vel.x,wind_drift])
	step(3.9)
	check("bounded hover sidestep",f.vel.x>9. and f.vel.x<22. and max_bank<.72 and absf(f.yaw)<.15,[max_bank,f.vel])
	press([KEY_D],false)
	step(8.)
	check("settle after hover sidestep",f.speed<.3 and absf(f.bank)<.006,[f.bank,f.vel])
	start(95.)
	press([KEY_W,KEY_D])
	step(1.15)
	var first:=f.pos.x
	check("bank holds and track bends",f.bank>1.08 and max_bank<1.34 and f.vel.x>16. and first>6.,[f.bank,max_bank,f.vel.x,first])
	press([KEY_D],false)
	press([KEY_A])
	step(1.2)
	check("rapid reversal through level",f.bank< -1.06 and f.accel.x< -15.,[f.bank,f.accel])
	press([KEY_W,KEY_A],false)
	step(1.5)
	check("roll assist recaptures horizon",absf(f.bank)<.03 and absf(f.pos.y-origin.y)<1.1,[f.bank,f.pos.y-origin.y])
	for direction in [KEY_D,KEY_A]:
		start(90.)
		press([KEY_SHIFT,direction])
		step(2.1)
		var deg:=rad_to_deg(spin.z)
		check("360 roll "+str(direction),deg*(1. if direction==KEY_D else -1.)>346. and absf(deg)<395. and min_up<-.97,[deg,min_up,low])
		keys.reset()
		step(2.)
		check("roll recovery "+str(direction),low< -2. and low> -42. and f.axes.y.y>.996 and max_g<4.6 and cam_jump<.07 and finite,[low,max_g,rad_to_deg(cam_jump)])
	start(90.)
	press([KEY_W,KEY_SHIFT,KEY_SPACE])
	step(12.)
	check("powered vertical loop",min_up<-.999 and rad_to_deg(spin.x)>345. and rad_to_deg(spin.x)<375. and high>160. and f.forward.z<-.97,[rad_to_deg(spin.x),high,low])
	check("path follows loop",max_aoa<.18 and max_g<4.65 and f.vel.z< -58.,[rad_to_deg(max_aoa),max_g,f.vel])
	keys.reset()
	step(3.)
	check("camera continuity across both poles",cam_jump<.05 and finite and f.axes.y.y>.99,[rad_to_deg(cam_jump),f.axes.y])
	start()
	f.set_manual(true)
	f.orient(Basis(Vector3.BACK,PI))
	step(2.)
	check("no upside-down hover",f.vel.y< -17. and f.pos.y<origin.y-17.,[f.vel.y,low])
	start()
	f.toggle_fold()
	step(1.)
	press([KEY_D,KEY_Q,KEY_SPACE])
	step(1.)
	check("no folded air pivot",max_bank<.13 and absf(f.yaw)<.27 and f.vel.y< -11.,[f.bank,f.yaw,f.vel])
	start(154.)
	f.toggle_fold()
	step(3.3)
	check("clean high speed dive",f.vel.y< -24. and f.span<.01 and f.speed>100.,[f.vel,f.span,f.speed])
	f.toggle_fold()
	press([KEY_Z])
	step(5.5)
	check("unfold and recover",f.axes.y.y>.94 and f.span==1. and absf(f.vel.y)<3.5 and finite,[f.axes.y.y,f.vel,max_g])
	start(35.,6.)
	f.orient(Basis(Vector3.BACK,-.92))
	step(.1)
	check("wingtip hits before belly",f.strike_count==1 and not f.on_ground and f.health<95. and f.strike_cooldown>.0,[f.tip_clearance,f.health,f.height])
	start(0.,0.)
	press([KEY_D,KEY_E,KEY_W])
	step(3.)
	check("no taxi spin on skids",f.on_ground and f.pos.distance_to(origin)<.04 and absf(f.yaw)<.0001,f.pos-origin)
	print("AEROBATICS %d/%d"%[count-fails,count])
	cam.free()
	quit(1 if fails else 0)
