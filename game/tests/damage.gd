extends SceneTree

# Part damage: location, asymmetric flight, assisted recovery, jammed gear, repair.
const Planet = preload("res://scripts/planet.gd")
const Command = preload("res://scripts/command.gd")
const Flight = preload("res://scripts/flight.gd")
const DT := 1.0 / 120
var terrain: Planet
var fails := 0
var checks := 0

func check(ok: bool, name: String, value: Variant) -> void:
	checks += 1
	if not ok:
		fails += 1
	print("PASS " if ok else "FAIL ", name, " | ", value)

func craft(h: float) -> Flight:
	var f := Flight.new()
	f.start(terrain, Vector3.ZERO, h)
	return f

func fly(f: Flight, c: Command, seconds: float) -> float:
	var worst := 0.0
	for _i in roundi(seconds / DT):
		f.step(DT, c, terrain)
		worst = maxf(worst, absf(f.bank))
	return worst

func _initialize() -> void:
	terrain = Planet.new()
	var c := Command.new()

	var f := craft(200)
	f.hurt(30, "시험")
	check(is_equal_approx(f.health, 70.0) and f.component_health(Flight.HULL) < 1.0 and f.component_health(0) == 1.0 and f.component_health(2) == 1.0,
		"unlocated damage keeps 1.1 behaviour and only marks the hull", f.parts)

	f = craft(200)
	var port_front := f.pos + f.axes * Vector3(-8.0, 0.5, -1.2)
	f.hurt(30, "시험", port_front)
	check(f.component_health(0) < .7 and f.component_health(1) == 1.0 and f.component_health(2) == 1.0 and f.component_health(3) == 1.0 and f.last_part == 0,
		"hit on the port front wing damages only channel 0", f.parts)
	f = craft(200)
	f.hurt(20, "시험", f.pos + f.axes * Vector3(.2, .1, 6.5))
	check(f.last_part == Flight.TAIL, "hit behind the hull damages the tail", f.last_part)

	# Manual flight: a crippled port pair should roll the craft to port.
	var healthy := craft(260)
	healthy.set_manual(true)
	fly(healthy, c, 3.0)
	var hurt := craft(260)
	hurt.set_manual(true)
	hurt.damage_component(0, hurt.component_health(0) - 0.0)
	hurt.damage_component(1, hurt.component_health(1) - 0.0)
	fly(hurt, c, 3.0)
	check(absf(healthy.bank) < .05, "undamaged manual craft stays level", healthy.bank)
	check(hurt.bank < -.25, "port drive loss rolls the craft to port without assists", hurt.bank)

	# Assisted flight still holds the wings close to level, at the cost of authority.
	var assisted := craft(260)
	assisted.damage_component(0, assisted.component_health(0) - 0.0)
	var worst := fly(assisted, c, 6.0)
	check(worst < deg_to_rad(12.0) and not assisted.dead, "assists hold attitude with one failed channel", rad_to_deg(worst))
	check(assisted.wings.authority < healthy.wings.authority * .8, "roll authority drops with a failed channel",
		[assisted.wings.authority, healthy.wings.authority])

	# Front pair loss pitches the nose down without assists.
	var nose := craft(260)
	nose.set_manual(true)
	nose.damage_component(0, nose.component_health(0) - 0.0)
	nose.damage_component(2, nose.component_health(2) - 0.0)
	fly(nose, c, 3.0)
	check(nose.pitch < -.15, "front pair loss pitches the nose down", nose.pitch)

	# Badly damaged gear jams where it is.
	var g := craft(120)
	g.damage_component(Flight.GEAR, g.component_health(Flight.GEAR) - .2)
	g.gear_target = true
	fly(g, c, 2.0)
	check(g.gear < .01, "jammed gear does not extend", g.gear)

	# Repair restores parts proportionally and the craft resets on start.
	var r := craft(0)
	r.damage_component(0, r.component_health(0) - .2)
	r.damage_component(Flight.TAIL, r.component_health(Flight.TAIL) - .5)
	r.repair(.3)
	check(is_equal_approx(r.component_health(0), .5) and is_equal_approx(r.component_health(Flight.TAIL), .8), "repair adds integrity per part", r.parts)
	r.start(terrain, Vector3.ZERO, 50)
	check(r.parts.count(1.0) == r.parts.size() and r.wings.blades.all(func(b): return b.health==1.), "a new sortie starts intact", r.parts)
	print("DAMAGE ", checks - fails, "/", checks)
	quit(1 if fails else 0)
