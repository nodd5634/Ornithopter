extends SceneTree

const Planet = preload("res://scripts/planet.gd")
const Command = preload("res://scripts/command.gd")
const Flight = preload("res://scripts/flight.gd")
const DT := 1.0/120
var terrain: Planet
var f: Flight
var c: Command
var fails := 0
var checks := 0

func begin(h := 0.0) -> void:
	f = Flight.new()
	c = Command.new()
	f.start(terrain,Vector3.ZERO,h)

func tick(seconds: float, storm := 0.0) -> void:
	for _i in roundi(seconds/DT):
		f.step(DT,c,terrain,storm)

func check(ok: bool, name: String, value: Variant) -> void:
	checks += 1
	if not ok:
		fails += 1
	print("PASS " if ok else "FAIL ", name, " | ", value)

func _initialize() -> void:
	terrain = Planet.new()
	begin()
	tick(3)
	check(f.on_ground and f.vel.length()<.01,"stationary pad", f.vel)
	c.climb = 1
	tick(5)
	check(not f.on_ground and f.height>95 and f.lift_off_count==1,"VTOL",f.height)
	c.clear()
	tick(7)
	var hold := f.pos
	tick(15)
	check(f.pos.distance_to(hold)<.45 and absf(f.bank)<.01 and absf(f.pitch)<.01,"15 s hover", f.pos-hold)
	c.drive = 1
	c.boost = true
	tick(7.1)
	check(f.speed>135 and not f.dead and not f.gliding and f.freq>3. and f.amplitude>.13,"powered cruise",[f.speed,f.height,f.freq])
	c.yaw = 1
	# Compare the actual track with the nose. At cruise, a 57 degree pivot
	# in 1.65 s (the v1.0 acceptance test) would skid through the turn.
	var max_rpm_gap:=0.
	for i in 198:
		f.step(DT,c,terrain)
		max_rpm_gap=maxf(max_rpm_gap,absf(f.drive.hz[0]-f.drive.hz[2]))
	var track:=atan2(f.vel.x,-f.vel.z)
	check(f.yaw>.18 and f.yaw<.57 and f.bank>.65 and track>.14 and absf(track-f.yaw)<.20 and not f.dead,"bounded cruise turn",[f.yaw,f.bank,track])
	check(max_rpm_gap>.40,"asymmetric actuators",max_rpm_gap)
	c.clear()
	tick(1.1)
	check(f.gliding and f.speed>120. and f.freq<.65,"power-off automatic glide",[f.speed,f.freq,f.collective])
	c.brake = true
	tick(10.0)
	check(f.speed<3.0 and not f.dead, "inertial brake",[f.speed,f.pos,f.health])
	begin(450)
	f.toggle_fold()
	tick(4.0)
	check(f.span==0 and f.vel.y < -28.0 and f.height<410 and f.lift_fraction==0,"unpowered drop",[f.height,f.vel.y,f.pitch])
	f.toggle_fold()
	tick(6)
	check(f.span==1 and absf(f.vel.y)<1.8 and f.height>250 and not f.dead,"recovery",[f.height,f.vel.y,f.pitch])
	f.toggle_partial()
	tick(1.25)
	check(absf(f.span-.62)<.01 and f.height>200 and f.vel.y< -1.1, "partial span descent", [f.span,f.vel.y])
	begin(95)
	f.gear_target = true
	c.climb = -.13
	tick(25)
	check(f.on_ground and f.touchdown_count==1 and f.health==100,"soft touchdown",[f.height,f.health,f.touchdown_count])
	f.toggle_fold()
	tick(2)
	check(f.span==0 and f.on_ground,"parked wings",f.span)
	begin(178)
	f.gear_target = true
	c.climb=-1
	tick(10)
	check(f.on_ground and f.health==100,"assisted descent from 178m",[f.health, f.height, f.vel.y])
	begin(10)
	c.climb = -.07
	tick(8)
	check(f.on_ground and not f.dead and f.health<100,"belly landing",f.health)
	begin(190)
	f.toggle_fold()
	tick(9)
	check(f.dead and f.health==0, "ground impact",f.last_cause)
	begin(510)
	f.set_manual(true)
	c.bank = 1
	c.pitch = .3
	tick(1.5)
	check(absf(f.bank)>1.55 and f.omega.x>.29 and f.omega.z>2.55 and absf(f.axes.determinant()-1.)<.0001, "simultaneous local pitch and roll",[f.bank,f.pitch,f.omega])
	begin(150)
	tick(9,1.0)
	check(f.height>125 and f.pos.is_finite() and f.wind.length()>10, "storm",[f.wind,f.pos])
	begin(110)
	c.drive = -1
	tick(2)
	check(f.vel.z>8.0 and f.vel.z<18., "limited reverse thrust", f.vel)
	begin(110)
	c.clear()
	c.strafe = -1
	tick(2)
	check(f.vel.x< -3.0 and f.vel.x> -11. and absf(f.bank)<.02, "level local translation", [f.vel,f.bank])
	begin(90)
	f.aid_hover=false
	c.drive=1
	tick(2)
	c.clear()
	tick(1.5)
	check(f.speed>25.0,"inertial cruise",f.speed)
	print("PHYSICS ",checks-fails,"/",checks)
	quit(1 if fails else 0)
