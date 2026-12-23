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
	print("COLLISION ", checks - fails, "/", checks)
	quit(1 if fails else 0)
