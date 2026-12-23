extends SceneTree

# Hover downwash: dust kicks up under the craft below 30 m, fades with height and
# is absent high up.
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

func _initialize() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)

## Dust puffs emitted in two seconds of hover at the given height above ground.
func emitted(altitude: float) -> int:
	var world := Planet.new()
	var cam := Rig.new()
	root.add_child(cam)
	var fx := Plumes.new()
	root.add_child(fx)
	fx.create(world, null)
	var s := Session.new()
	s.init(world, Profile.new())
	s.begin(Session.FREE, 0, altitude)
	if s.worm != null:
		s.worm.threat = 0.
	var n := 0
	for _i in 120:
		s.tick(DT)
		fx.animate(s, cam, DT)
		for puff in fx.active:
			if puff.skirt and Vector2(puff.pos.x - s.f.pos.x, puff.pos.z - s.f.pos.z).length() < 14. and puff.pos.y < s.f.pos.y - altitude * .4:
				n += 1
	cam.queue_free()
	fx.queue_free()
	return n

func _run() -> void:
	var counts := {}
	for h in [8., 18., 28., 60.]:
		counts[h] = emitted(h)
	print(counts)
	check(counts[8.] > 150, "hover at 8 m raises a dust skirt", counts[8.])
	check(counts[18.] > 40, "hover at 18 m still raises dust", counts[18.])
	check(counts[28.] > 5, "hover at 28 m (inside 30 m) shows dust", counts[28.])
	check(counts[60.] == 0, "hover at 60 m raises none", counts[60.])
	check(counts[8.] > counts[18.] and counts[18.] > counts[28.], "dust fades with height", [counts[8.], counts[18.], counts[28.]])
	print("DOWNWASH ", checks - fails, "/", checks)
	quit(1 if fails else 0)
