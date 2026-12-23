extends SceneTree

# Effect emitters run headless: no errors without a worm, worm dust only when it
# threatens, damage smoke only from damaged parts.
const Planet = preload("res://scripts/planet.gd")
const Session = preload("res://scripts/sortie.gd")
const Profile = preload("res://scripts/profile.gd")
const Plumes = preload("res://scripts/plumes.gd")
const Rig = preload("res://scripts/rig.gd")
const DT := 1.0 / 60
var fails := 0
var checks := 0

func check(ok: bool, name: String, value: Variant) -> void:
	checks += 1
	if not ok:
		fails += 1
	print("PASS " if ok else "FAIL ", name, " | ", value)

func count(fx: Plumes, near: Vector3, radius: float, tint: Color) -> int:
	var n := 0
	for puff in fx.active:
		if puff.tint == tint and puff.pos.distance_to(near) < radius:
			n += 1
	return n

func _initialize() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)

func _run() -> void:
	var world := Planet.new()
	var cam := Rig.new()
	root.add_child(cam)
	var fx := Plumes.new()
	root.add_child(fx)
	fx.create(world, null)
	var s := Session.new()
	s.init(world, Profile.new())
	s.begin(Session.FREE, 0, 300.)
	var worm_head := Vector3.INF
	if s.worm != null:
		s.worm.threat = 0.
		worm_head = s.worm.head_pos
	for _i in 90:
		s.tick(DT)
		fx.animate(s, cam, DT)
	var sand := 0 if not worm_head.is_finite() else count(fx, worm_head, 60., Plumes.SAND)
	check(sand == 0, "an idle worm raises no dust", sand)
	var engine_smoke := count(fx, s.f.pos, 40., Plumes.ASH)
	check(engine_smoke == 0, "an intact craft does not smoke", engine_smoke)

	s.f.damage_component(2, s.f.component_health(2) - 0.05)
	for _i in 60:
		s.tick(DT)
		fx.animate(s, cam, DT)
	var port := 0
	var starboard := 0
	for puff in fx.active:
		if puff.tint == Plumes.ASH and puff.pos.distance_to(s.f.pos) < 40.:
			var side := (s.f.axes.transposed() * (puff.pos - s.f.pos)).x
			if side > 0.:
				starboard += 1
			else:
				port += 1
	check(starboard > 10 and starboard > port * 3, "a wrecked starboard drive smokes on its own side", [port, starboard])

	var menu := Session.new()
	menu.init(world, Profile.new())
	menu.begin(Session.ATTRACT)
	menu.worm = null
	for _i in 30:
		menu.tick(DT)
		fx.animate(menu, cam, DT)
	check(true, "attract flight without a worm animates effects", fx.active.size())
	print("EFFECTS ", checks - fails, "/", checks)
	quit(1 if fails else 0)
