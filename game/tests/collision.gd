extends SceneTree

# Swept obstacle contact: no tunnelling through small rocks at speed, chunk edges,
# and wings/tail strike obstacles the hull centre misses.
const Planet = preload("res://scripts/planet.gd")
const Command = preload("res://scripts/command.gd")
const Flight = preload("res://scripts/flight.gd")
const DT := 1.0 / 120
var fails := 0
var checks := 0

func check(ok: bool, name: String, value: Variant) -> void:
	checks += 1
	if not ok:
		fails += 1
	print("PASS " if ok else "FAIL ", name, " | ", value)

func rock(w: Planet, p: Vector3, r: float) -> void:
	var chunk := Vector2i(floori(p.x / 256.), floori(p.z / 256.))
	if not w.rocks.has(chunk):
		w.rocks[chunk] = []
	w.rocks[chunk].append(Vector4(p.x, p.y, p.z, r))

## Level flight at a fixed speed along `dir` from `at`, for `seconds`.
func fly(w: Planet, at: Vector3, dir: Vector3, speed: float, seconds: float, folded := false) -> Flight:
	var f := Flight.new()
	f.start(w, at, 300.)
	f.orient(Basis.looking_at(dir, Vector3.UP))
	f.set_manual(true)
	if folded:
		f.span = 0.
		f.wing_target = 0.
	var c := Command.new()
	for _i in roundi(seconds / DT):
		f.vel = dir * speed
		f.step(DT, c, w)
		if f.dead:
			break
	return f

func _initialize() -> void:
	# 1. A small rock dead ahead at 300 m/s (2.5 m per step) must not be skipped.
	var w := Planet.new()
	var f0 := Flight.new()
	f0.start(w, Vector3.ZERO, 300.)
	var y := f0.pos.y
	rock(w, Vector3(0, y, -60), .35)
	var f := fly(w, Vector3.ZERO, Vector3.FORWARD, 300., .4)
	check(f.pos.z > -60. and f.health < 100., "small rock at 300 m/s stops the craft", [f.pos.z, f.health])

	# 2. A rock just before a chunk edge while the step ends past it.
	w = Planet.new()
	var f2 := Flight.new()
	f2.start(w, Vector3(200, 0, 0), 300.)
	rock(w, Vector3(255.4, f2.pos.y, 0), .5)
	f = fly(w, Vector3(200, 0, 0), Vector3.RIGHT, 150., .6)
	check(f.pos.x < 255.4 and f.health < 100., "rock on the far side of a chunk edge is found", [f.pos, f2.pos.y, f.health])

	# 3. A pylon 8 m to port: the hull clears it, the port wings do not.
	w = Planet.new()
	w.register_structure(Vector3(-8.5, y, -50), Vector3(1.6, 40, 1.6))
	f = fly(w, Vector3.ZERO, Vector3.FORWARD, 90., 1.0)
	var port := minf(f.component_health(0), f.component_health(1))
	check(port < 1. and f.component_health(2) == 1. and f.component_health(3) == 1., "pylon beside the hull strikes the port wings", f.parts)
	check(f.component_health(Flight.HULL) == 1., "the hull itself is not hit", f.component_health(Flight.HULL))
	check(f.omega.z > .1 or f.bank > .05, "a port wing strike yaws/rolls the craft away from the side hit", [f.omega, f.bank])

	# 4. The same pylon 20 m away is a clean pass.
	w = Planet.new()
	w.register_structure(Vector3(-20, y, -50), Vector3(1.6, 40, 1.6))
	f = fly(w, Vector3.ZERO, Vector3.FORWARD, 90., 1.0)
	check(f.health == 100., "a pylon clear of the wingtips is not hit", f.health)

	# 5. Folded wings pass the 8 m pylon.
	w = Planet.new()
	w.register_structure(Vector3(-8.5, y, -50), Vector3(1.6, 40, 1.6))
	f = fly(w, Vector3.ZERO, Vector3.FORWARD, 90., 1.0, true)
	check(f.health == 100., "folded wings slip past the pylon", [f.health, f.parts])

	# 6. A pylon behind the wings but in line with the tail fin is hit by the tail.
	w = Planet.new()
	w.register_structure(Vector3(1.2, y + 1.8, -50), Vector3(.5, .5, .5))
	f = fly(w, Vector3.ZERO, Vector3.FORWARD, 90., 1.0)
	check(f.health < 100., "small obstacle in the hull line is struck", [f.health, f.last_part])
	check(f.last_part==Flight.TAIL, "fin collision is isolated from the hull and wings", f.last_part)
	swept_surface(y)
	obstacle_paths()
	slope_approach()
	print("COLLISION ", checks - fails, "/", checks)
	quit(1 if fails else 0)

func swept_surface(y: float) -> void:
	var w := Planet.new()
	# A pin through the outboard quarter of just one foil. Repeat on all
	# eight blades to catch shared hinge indices and upper-only sampling.
	for i in 8:
		var f := Flight.new()
		f.start(w,Vector3.ZERO,300.)
		f.drive.stroke = 0.
		var layer := 1. if (i&1)==0 else -1.
		var at := f.pos+f.drive.tip(i>>1,layer,1.,0.,.77)
		w.structures.clear()
		w.register_structure(at,Vector3.ONE*.06)
		f.step(DT,Command.new(),w)
		var damaged := f.wings.blades.filter(func(b): return b.health<1.)
		check(f.last_blade==i and f.last_part==i>>1 and damaged.size()==1 and damaged[0].id==i,
			"pin hits one blade only %d"%i,[f.last_blade,damaged.size(),f.last_strike])
	var craft := Flight.new()
	craft.start(w,Vector3.ZERO,300.)
	craft.drive.stroke = 0.
	var skin := craft.sweep
	var root := Transform3D(Basis.IDENTITY,Vector3(0,y,0))
	var moved := Transform3D(Basis.IDENTITY,root.origin+Vector3.FORWARD*2.83)
	var q := root*craft.drive.tip(0,-1.,1.,0.,.32)+Vector3.FORWARD*1.415
	var small := [Vector4(q.x,q.y,q.z,.025)]
	skin.begin(root,craft.drive,1.,0.,small,false)
	skin.trace(moved,craft.drive,craft.wings,1.,0.,DT,null)
	check(skin.blade==1 and skin.fraction>0. and skin.fraction<.5 and absf(skin.velocity.z+339.6)<.8,
		"thin rock caught between two 340 m/s poses", [skin.blade,skin.fraction,skin.velocity])
	var tip := root*craft.drive.tip(0,-1.,1.,0.,.82)
	var pin := [AABB(tip-Vector3.ONE*.025,Vector3.ONE*.05)]
	craft.damage_wing(1,.99,2)
	skin.begin(root,craft.drive,1.,0.,pin,false)
	skin.trace(root,craft.drive,craft.wings,1.,0.,DT,null)
	check(skin.blade==1, "stalled motor still has a physical blade", skin.blade)
	craft.damage_wing(1,.94)
	skin.begin(root,craft.drive,1.,0.,pin,false)
	skin.trace(root,craft.drive,craft.wings,1.,0.,DT,null)
	check(skin.blade==-1, "missing tip cannot hit a pin", skin.blade)
	craft.damage_wing(1,1.)
	skin.begin(root,craft.drive,1.,0.,small,false)
	skin.trace(moved,craft.drive,craft.wings,1.,0.,DT,null)
	check(skin.blade==-1, "broken blade cannot hit a rock", skin.blade)
	# At both integration endpoints a blade is well below the pin.
	# At mid-stroke its leading edge reaches it.
	craft.repair()
	var drive := craft.drive
	drive.stroke = .44
	drive.hz.fill(34.)
	drive.blade_phase[0] = PI*.5-TAU*34.*DT*.5
	var middle := root*drive.yoke(0,1.,0.)*drive.blade_local(0,1.,1.,DT*.5)
	var high := middle*(drive.spar(0,.93,drive.flex(0,1.,1.,DT*.5))+Vector3.FORWARD*.26)
	pin = [AABB(high-Vector3.ONE*.02,Vector3.ONE*.04)]
	var gap := high.distance_to(root*drive.tip(0,1.,1.,0.,.93))
	skin.begin(root,drive,1.,0.,pin,false)
	drive.blade_phase[0] += TAU*34.*DT
	skin.trace(root,drive,craft.wings,1.,0.,DT,null)
	check(gap>.6 and skin.blade==0, "34 Hz reversal catches a grazing leading edge", [gap,skin.blade])
	var free := _gap(root,craft)
	skin.begin(root,drive,1.,0.,free,false)
	skin.trace(root,drive,craft.wings,1.,0.,DT,null)
	check(skin.blade==-1, "gap between tiers stays passable", skin.blade)

func _gap(frame: Transform3D, craft: Flight) -> Array:
	var p := frame*craft.drive.yoke(0,1.,0.)*Vector3(-4,0,0)
	return [Vector4(p.x,p.y,p.z,.06)]

func slope_approach() -> void:
	# A survey point where the starboard lower wing hangs over a rise.
	var w:=Planet.new()
	var f:=Flight.new()
	var c:=Command.new()
	f.start(w,Vector3(156.,0.,-5.),15.,1.42)
	f.gear_target=true
	c.climb=-1.
	var highest:=0.
	var change:=0.
	for j in 120*6:
		var before:=f.drive.dihedral.duplicate()
		f.step(DT,c,w)
		for ch in 4:
			highest=maxf(highest,f.drive.dihedral[ch])
			change=maxf(change,absf(f.drive.dihedral[ch]-before[ch]))
		if f.on_ground: break
	check(f.on_ground and f.health>99.9 and f.strike_count==0 and highest>.03,
		"landing assist clears a rising dune by lifting the local stroke", [f.pos,f.health,highest,f.drive.dihedral])
	check(highest<=Flight.WingDrive.CLEARANCE_ANGLE and change<=DT*1.18+.0001,
		"clearance trim is bounded and rate limited",[highest,change])
	f.set_manual(true)
	c.clear()
	for j in 50: f.step(DT,c,w)
	check(not f.drive.raised,"manual flight releases automatic clearance trim",f.drive.dihedral)
	f.set_manual(false)
	f.damage_part(Flight.Part.POWER,1.)
	for j in 20: f.step(DT,c,w)
	check(not f.drive.raised,"clearance servos need power",f.drive.dihedral)

func obstacle_paths() -> void:
	var w := Planet.new()
	rock(w,Vector3(770,0,0),1.)
	check(w.obstacle(Vector3.ZERO,Vector3(1630,0,0),false)==Vector3(769,0,0),
		"long line of fire searches middle tiles",w.obstacle(Vector3.ZERO,Vector3(1630,0,0),false))
	var center := Vector3(770,0,0)
	var end: Variant = w.obstacle(center-Vector3.RIGHT*1.7,center-Vector3.RIGHT*.8,false)
	check(end is Vector3 and absf(end.x-769.)<.001, "entry when endpoint lies inside solid", end)
	check(w.obstacle(center,center,false)==center and w.obstacle(Vector3.ZERO,Vector3.ZERO)==null,
		"stationary overlap and empty segment", w.obstacle(center,center,false))
	var eye := w.camera_guard(Vector3(760,0,0),Vector3(785,0,0))
	check(eye.x>767. and eye.x<769., "camera cannot see through an intervening rock", eye)
	w.register_structure(Vector3(123,0,0),Vector3.ONE*2.)
	check(w.obstacle(Vector3.ZERO,Vector3(1630,0,0),false)==Vector3(122,0,0),
		"nearest of rock and structure wins", w.obstacle(Vector3.ZERO,Vector3(1630,0,0),false))
