extends SceneTree

const Session=preload("res://scripts/sortie.gd")
const Profile=preload("res://scripts/profile.gd")
const Planet=preload("res://scripts/planet.gd")
const Flight=preload("res://scripts/flight.gd")
const Battle=preload("res://scripts/battle.gd")
const Rack=preload("res://scripts/rack.gd")
const Field=preload("res://scripts/field.gd")
const DT:=1./120.
var session:=Session.new()
var user:=Profile.new()
var world:=Planet.new()
var b:Battle
var f:Flight
var fails:=0
var total:=0

func reset(h:=110.) -> void:
	session.begin(Session.FREE,0,h)
	f=session.f
	b=session.battle

func tick(t:float) -> void:
	for i in roundi(t/DT):
		session.tick(DT)
		session.event_queue.clear()

func check(cond:bool,why:String,x:Variant=null) -> void:
	total+=1
	if not cond: fails+=1
	print("PASS " if cond else "FAIL ",why," | ",x)

func _initialize() -> void:
	user.path="user://test_hangar.cfg"
	session.init(world,user)
	reset()
	b.assisted=false
	for sign_x in [-1.,1.]:
		f.orient(Basis(Vector3.FORWARD,.62*sign_x)*Basis(Vector3.RIGHT,.44)*Basis(Vector3.UP,.881))
		b.reload[0]=0.
		b._fire(0,session)
		var actual:=b.rounds.back() as Battle.Round
		var expected:=f.pos+f.axes*Vector3(1.05*sign_x,-.67,-4.952)
		check(actual.pos.distance_to(expected)<.001 and actual.vel.normalized().dot(f.forward)>.999,"rotated gun muzzle "+str(sign_x),[expected,actual.pos])
		check(session.event_queue.back().pos==actual.pos,"flash and shot share socket")
	reset()
	session.c.secondary=true
	tick(.05)
	session.c.secondary=false
	check(b.rack.aperture>0 and b.fired[2]==0 and b.ammo[2]==14,"queued, closed interlock",b.rack.aperture)
	tick(.37)
	check(b.rack.bay==Rack.Bay.OPEN and b.rounds.is_empty(),"fully open before release",b.rack.bay)
	tick(.1)
	check(b.rack.bay==Rack.Bay.LAUNCHING and b.fired[2]==1 and b.last_slot==4 and b.ammo[2]==13,"single tap retained and charged once",b.last_socket.origin)
	tick(1.4)
	check(b.rack.bay==Rack.Bay.CLOSED and b.rack.aperture==0.,"auto stow",b.rack.aperture)
	session.c.secondary=true
	tick(.17)
	f.damage_part(Flight.Part.BAY,.8)
	tick(1.)
	check(b.rack.bay==Rack.Bay.JAMMED and b.ammo[2]==13 and b.rack.pending<0,"damage aborts queued launch",b.rack.aperture)
	reset()
	session.act("shield")
	tick(.06)
	check(b.field.state==Field.State.ACTIVATING and not b.shield,"arming")
	tick(.14)
	check(b.shield and b.field.requested,"low airspeed activation")
	f.vel=Vector3.FORWARD*125.
	tick(.05)
	check(b.field.requested and not b.shield and b.field.state==Field.State.HIGH_SPEED,"airspeed suppresses without losing request",f.airspeed)
	f.vel=Vector3.FORWARD*98.
	tick(.24)
	check(b.field.suppressed and not b.shield,"deadband while fast",f.airspeed)
	f.vel=Vector3.FORWARD*65.
	tick(.31)
	check(b.shield and not b.field.suppressed,"automatic reactivation",f.airspeed)
	f.vel=Vector3.FORWARD*97.
	tick(.12)
	check(b.shield,"deadband while active",f.airspeed)
	b.strike_player(7.,"slow",session,15.,Battle.ENEMY_BOLT,f.pos+f.axes.x*3.+f.forward*1.21)
	check(f.health<100. and f.wings.blades[5].health<1. and b.defended==0,"slow body passes / local wing hit")
	var before:=f.health
	b.strike_player(8.,"fast",session,410.,Battle.ENEMY_BOLT,f.pos+f.axes.x*3.)
	check(f.health==before and b.defended==1 and b.field.impact.x>.98,"fast object absorbed locally",b.field.impact)
	f.damage_part(Flight.Part.SHIELD,.41)
	tick(.1)
	check(b.field.state==Field.State.DAMAGED and b.field.stability<.6,"weakened generator",b.field.stability)
	f.damage_part(Flight.Part.SHIELD,1.)
	tick(.1)
	check(b.field.requested and not b.shield and b.field.state==Field.State.DESTROYED,"generator failure")
	reset()
	check(not session.service("all"),"service unavailable in flight")
	f.gear_target=true
	session.c.climb=-1.
	tick(10.)
	session.c.clear()
	tick(2.)
	check(session.can_service() and f.touchdown_count==1,"stabilized pad landing",[f.height,f.health,session.repair])
	f.gear=.5
	check(not session.service("all"),"landing gear interlock")
	f.gear=1.
	f.vel.x=3.
	check(not session.service("all"),"speed interlock")
	f.vel.x=0.
	f.pos.x+=34.
	check(not session.service("all"),"pad boundary")
	f.pos.x-=34.
	b.ammo[2]=0
	b.energy=3.
	b.flares=0
	f.damage_wing(2,1.)
	f.damage_wing(4,.84,1)
	f.damage_wing(4,.61,2)
	f.damage_part(Flight.Part.ENGINE,.54)
	f.damage_part(Flight.Part.GEAR,.6)
	f.damage_part(Flight.Part.SHIELD,1.)
	f.damage_part(Flight.Part.BAY,.91)
	check(session.service("supply") and b.ammo[2]==14 and b.energy==100 and b.flares==8 and f.wings.blades[2].broken,"supply separate from repair")
	check(session.service("repair",2) and not f.wings.blades[2].broken and f.wings.blades[4].hinge<.2,"individual blade replacement")
	check(session.service("all") and f.parts[Flight.Part.ENGINE]==1. and f.wings.blades[4].quality==1. and f.parts[Flight.Part.BAY]==1. and f.parts[Flight.Part.SHIELD]==1. and f.parts[Flight.Part.GEAR]==1.,"systems restored")
	var old_mass:=f.mass
	var old_center:=f.center
	check(not session.service("loadout",0,Rack.BOMB),"incompatible equipment rejected")
	for i in 100:
		session.service("loadout",2,Rack.EMPTY)
		session.service("loadout",2,Rack.ROCKET)
	check(f.mass==old_mass and f.center==old_center,"100 loadout cycles",f.mass)
	session.service("loadout",2,Rack.EMPTY)
	b._fire(Rack.ROCKET,session)
	check(f.mass<old_mass and f.center.x>old_center.x and b.fired[1]==0,"removed pylon cannot fire",[old_mass,f.mass,old_center,f.center])
	session.service("loadout",5,Rack.SHELL)
	session.service("ammo")
	check(session.service("save"),"hangar configuration saved")
	var test:=Profile.new()
	test.read(user.path)
	check(test.loadout==b.rack.mounted and test.ammunition==1,"loadout restoration",test.loadout)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(user.path))
	session.c.climb=1.
	tick(3.)
	check(not f.on_ground and f.height>28. and not f.dead and absf(f.bank)<.11,"post repair takeoff",[f.height,f.bank])
	session.c.clear()
	tick(2.)
	b.auxiliary=Rack.SHELL
	session.c.secondary=true
	tick(.52)
	check(b.fired[Rack.SHELL]==1 and b.last_slot==5,"internal HE",b.fired)
	user.loadout.clear()
	reset(65.)
	var tower:=b.add_contact(f.pos,false)
	b.auxiliary=Rack.BOMB
	session.c.secondary=true
	tick(.1)
	session.c.clear()
	tick(4.1)
	check(b.fired[Rack.BOMB]==1 and tower.dead,"gravity bomb and splash",[tower.hp,b.fired])
	reset(0.)
	tick(2.)
	for i in Rack.NODES.size(): session.service("loadout",i,-1)
	session.c.climb=1.
	tick(1.6)
	session.c.clear()
	session.c.drive=1.
	tick(2.)
	var light:=f.vel.dot(f.forward)
	check(b.weapon<0 and b.secondary()<0 and b.weapon_name().is_empty(),"unarmed state")
	reset(0.)
	tick(2.)
	session.c.climb=1.
	tick(1.6)
	session.c.clear()
	session.c.drive=1.
	tick(2.)
	var heavy:=f.vel.dot(f.forward)
	check(light>heavy+1.5,"loadout affects flight",[light,heavy])
	emergency_service()
	ordnance_mass()
	print("SYSTEMS %d/%d"%[total-fails,total])
	quit(1 if fails else 0)

func ordnance_mass() -> void:
	user.ammunition=0
	reset()
	var rack:=b.rack
	var original:=f.mass
	var center:=f.center
	var inertia:=f.inertia
	check(b.ammo[Rack.GUN]==750 and rack.loads[0]==375 and rack.loads[1]==375 and b.ammo[Rack.SHELL]==0 and
		is_equal_approx(f.equipment_mass,rack.payload_mass),"inventory comes only from installed stations",b.ammo)
	b._fire(Rack.GUN,session)
	check(rack.loads[0]==374 and rack.loads[1]==375 and absf(original-f.mass-.082)<.0001 and f.center.x>center.x and f.inertia.y<inertia.y,
		"left belt depletion moves CG right and reduces yaw inertia", [rack.loads,f.mass,f.center])
	b._fire(Rack.GUN,session)
	check(b.ammo[0]==749,"cooldown cannot debit a second cartridge")
	b.reload[0]=0.
	b._fire(Rack.GUN,session)
	check(rack.loads[0]==374 and rack.loads[1]==374 and b.last_slot==1,"alternate feeds independent belts")
	b.ammo[0]=2
	b.reload[0]=0.
	b._fire(Rack.GUN,session)
	check(b.last_slot==1 and rack.loads[0]==0 and rack.loads[1]==1,"skip empty station with usable partner",rack.loads)
	b.replenish()
	check(f.mass==original and f.center==center and f.inertia==inertia,"replenish exactly restores moments")
	b._fire(Rack.LANCE,session)
	check(f.mass==original and b.energy<100.,"laser draws power without ejecting mass")
	session.act("flare")
	check(absf(f.mass-original+Rack.ROUND_KG[Rack.FLARE])<.0001 and f.center.z<center.z and b.flares==7,"flare leaves aft station")
	b.replenish()
	var drag:=f.parasitic
	b._fire(Rack.HUNTER,session)
	tick(.42)
	check(rack.aperture>=.99 and f.mass==original and f.center.y<center.y and f.parasitic>drag,"open loaded tray lowers CG and adds drag",[f.center,center])
	tick(.2)
	check(absf(f.mass-original+Rack.ROUND_KG[Rack.HUNTER])<.0001 and rack.loads[4]==13,"release lightens specific internal rack")
	tick(1.6)
	check(f.parasitic==drag and rack.aperture==0. and f.center.x>center.x,"closing tray retains asymmetric load")
	reset(0.)
	tick(1.6)
	rack=b.rack
	var normal:=f.mass
	session.service("ammo")
	check(absf(f.mass-normal-750.*(Rack.HEAVY_KG-Rack.ROUND_KG[0]))<.001,"heavy belt raises loaded mass")
	session.service("loadout",3,Rack.ROCKET)
	check(b.ammo[Rack.ROCKET]==52 and rack.loads[3]==26,"duplicate stations add independent magazines")
	b.ammo[Rack.ROCKET]=0
	var empty:=f.mass
	session.service("loadout",2,Rack.ROCKET)
	check(not rack.loaded(2) and not rack.loaded(3) and f.mass==empty,"same fit cannot regenerate cartridges")
	rack.set_total(Rack.ROCKET,6,f)
	check(rack.loads[2]==6 and rack.loads[3]==0 and absf(f.mass-empty-6.*Rack.ROUND_KG[Rack.ROCKET])<.001,"partial wave award fills installed magazines only")
	rack.set_total(Rack.ROCKET,999,f)
	check(b.ammo[Rack.ROCKET]==52 and rack.loads[3]==26,"resupply clamps per-slot capacity")
	session.service("loadout",6,Rack.EMPTY)
	session.service("supply")
	check(b.flares==0 and rack.module_mass(6)==0.,"no phantom tail ammunition")
	var stable:=f.mass
	for i in 80:
		rack.consume(2,f)
		rack.consume(0,f)
		b.replenish()
	check(is_equal_approx(f.mass,stable) and b.ammo[0]==750,"repeated spending and resupply do not drift")

func emergency_service() -> void:
	reset(44.)
	var count:int=user.data.precise_landings
	f.damage_part(Flight.Part.GEAR,.87)
	check(not session.request_service() and f.recovery==Flight.Recovery.IDLE and f.engine_running,"no lift in flight")
	session.c.climb=-1.
	tick(8.)
	session.c.clear()
	var y:=world.site_pos(0).y
	check(not f.dead and f.on_ground and f.gear==0. and f.health>78. and f.health<100. and absf(f.pos.y-y-Flight.BELLY)<.004,
		"assisted belly landing with a jammed leg", [f.vel,f.health,f.pos.y-y])
	check(session.can_recover() and not session.service("all"),"emergency request precedes service")
	f.pos.x+=31.
	session.request_service()
	check(not session.can_recover() and f.recovery==Flight.Recovery.IDLE,"no lift off the pad")
	f.pos.x-=31.
	f.vel.z=2.
	session.request_service()
	check(f.recovery==Flight.Recovery.IDLE,"no lift in motion")
	f.vel.z=0.
	var home:=f.pos
	var hp:=f.health
	session.request_service()
	session.act("motor")
	session.c.climb=1.
	session.c.primary=true
	b.rack.pending=4
	b.rack.bay=Rack.Bay.READY
	b.rack.aperture=1.
	tick(.76)
	check(f.recovery==Flight.Recovery.RAISE and f.on_ground and not f.engine_running and not session.can_service() and f.jack>.4 and f.pos.y>home.y+.4,
		"lifts support the fuselage and inhibit takeoff", [f.pos,f.jack])
	check(b.fired[0]==0 and b.fired[2]==0 and b.rack.pending==-1,"ground operation clears fire and bay requests")
	session.request_service()
	tick(1.2)
	check(f.recovery==Flight.Recovery.IDLE and f.gear==0. and f.jack==0. and f.pos.distance_to(home)<.001 and f.health==hp,
		"cancelled hoist settles back onto belly", [f.health,f.pos-home])
	session.request_service()
	tick(2.5)
	check(f.recovery==Flight.Recovery.EXTEND and f.jack==1. and f.gear>.3 and f.gear<.65 and f.on_ground and f.touchdown_count==1,
		"external extension with no false touchdowns", [f.gear,f.jack,f.touchdown_count])
	var stuck:=f.gear
	session.request_service()
	tick(1.2)
	check(f.gear==stuck and session.can_recover() and absf(f.pos.y-y-Flight.BELLY-Flight.STRUT*stuck)<.001,"abort midway holds partially extended gear")
	session.request_service()
	tick(4.)
	check(f.gear==1. and not session.can_service() and f.jammed(),"latch precedes workshop, does not repair", [f.recovery,session.repair])
	tick(2.)
	check(session.request_service() and f.jack==0. and f.on_ground and not f.engine_running and f.health==hp and user.data.precise_landings==count,
		"manual service only after stable touchdown", [f.health,session.repair])
	check(session.service("repair",8+Flight.Part.GEAR) and not f.jammed() and f.health==hp,"replace gear only")
	session.c.climb=1.
	tick(.5)
	check(f.on_ground and session.warning_text().contains(session.key("motor")),"parked restart guidance")
	session.act("motor")
	tick(1.8)
	session.act("gear")
	tick(1.1)
	check(not f.on_ground and f.height>25. and f.gear==0. and f.lift_off_count==1,"repaired gear retracts after relaunch",[f.height,f.gear,f.lift_off_count])
	reset(0.)
	f.gear=0.
	f.damage_part(Flight.Part.GEAR,1.)
	session.request_service()
	tick(.2)
	f.pos.x+=45.
	tick(2.)
	check(f.recovery==Flight.Recovery.IDLE and f.gear==0. and f.jack==0. and not session.can_service(),"leaving pad cancels recovery")
	f.hurt(200.,"시험")
	check(not session.request_service() and not session.can_recover(),"destroyed craft cannot be recovered")
