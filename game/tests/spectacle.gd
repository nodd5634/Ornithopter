extends SceneTree

# The drawn wing beat, the burrower and lift-off sand: visuals must never disagree
# with the simulation they decorate.
const Planet = preload("res://scripts/planet.gd")
const Airframe = preload("res://scripts/airframe.gd")
const Session = preload("res://scripts/sortie.gd")
const Profile = preload("res://scripts/profile.gd")
const Drive = preload("res://scripts/wing_drive.gd")
const Events = preload("res://scripts/world_events.gd")
const Plumes = preload("res://scripts/plumes.gd")
const Rig = preload("res://scripts/rig.gd")
const DT := 1. / 120.
var fails := 0
var checks := 0
var world := Planet.new()

func check(ok: bool, name: String, value: Variant) -> void:
	checks += 1
	if not ok:
		fails += 1
	print("PASS " if ok else "FAIL ", name, " | ", value)

func session(altitude: float) -> Session:
	var s := Session.new()
	s.init(world, Profile.new())
	s.begin(Session.FREE, 0, altitude)
	s.worm.next = INF
	return s

func _initialize() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)

func _run() -> void:
	_wings()
	_burrower()
	_survival_clearance()
	_liftoff()
	_exposure()
	_dust_order()
	print("SPECTACLE ", checks - fails, "/", checks)
	quit(1 if fails else 0)

func _wings() -> void:
	var model := Airframe.new()
	root.add_child(model)
	model.build(null)
	var s := session(120.)
	var drawn := 0.
	var real := 0.
	var outside := 0.
	for i in 240:
		s.tick(DT)
		var before := model.beat[0]
		var crank: float = s.f.drive.phase[0]
		model.animate(s.f, DT)
		if i >= 120:
			drawn += fposmod(model.beat[0] - before, TAU)
			real += s.f.drive.hz[0] * DT * TAU
		for ch in 4:
			var arc: Vector2 = s.f.drive.arc(ch, s.f.span)
			for k in 12:
				var a: float = s.f.drive.opening(ch, s.f.span, k / 12. / s.f.drive.hz[ch])
				outside = maxf(outside, maxf(arc.x - a, a - arc.y))
		if not is_equal_approx(crank, s.f.drive.phase[0]):
			outside = INF
	check(drawn / real > 3., "in hover the drawn beat runs over three times the crank", drawn / real)
	check(outside < .001, "the swept fan covers exactly the stroke, and drawing leaves the crank alone", outside)
	check(model.smear(s.f, 0) > .8 and model.fans[0].visible, "hover dissolves the blades into fans", model.smear(s.f, 0))
	check(model.wings[0].material_override == model.veil, "beating blades use the blended skin", true)
	for key in ["reactor", "distress"]:
		check(model.metal.get_shader_parameter(key) == model.veil.get_shader_parameter(key), "hull and blended skin share " + key, model.veil.get_shader_parameter(key))
	model.blur = 0.
	model.animate(s.f, DT)
	check(not model.fans[0].visible and model.wings[0].material_override == model.metal, "blur option 0 draws solid blades", model.smear(s.f, 0))
	model.blur = .56
	s.f.wing_target = 0.
	for i in 360:
		s.tick(DT)
		model.animate(s.f, DT)
	var shown := 0
	for fan in model.fans:
		shown += int(fan.visible)
	check(shown == 0 and model.wings[0].material_override == model.metal, "folded wings are solid", shown)
	var drift := 0.
	for ch in 8:
		drift = maxf(drift, absf(wrapf(model.beat[ch] - s.f.drive.blade_phase[ch], -PI, PI)))
	check(drift < .05, "at rest the drawn crank rejoins the real one", drift)
	model.queue_free()

func _burrower() -> void:
	var s := session(300.)
	var events := Events.new()
	root.add_child(events)
	events.create(null, ShaderMaterial.new(), ShaderMaterial.new())
	s.worm.wake(s, Vector3.INF, true)
	var peak := 0.
	var bend := 0.
	var worst := []
	while s.worm.active:
		s.worm.tick(s, DT)
		if not s.worm.active:
			break
		events.render(s)
		peak = maxf(peak, s.worm.head_pos.y - world.ground(s.worm.head_pos))
		var w := s.worm
		for i in range(1, w.COUNT):
			# Only what can be seen: the top of the hide above the sand.
			if w.centerline[i].y + w.radius[i] < world.ground(w.centerline[i]):
				continue
			var tight: float = (w.centerline[i - 1] - w.centerline[i]).angle_to(w.centerline[i] - w.centerline[i + 1]) * w.radius[i] / w.centerline[i].distance_to(w.centerline[i + 1])
			if tight > bend:
				bend = tight
				worst = [w.clock, i, w.centerline[i].y - world.ground(w.centerline[i])]
	check(peak > 150. and peak < 320., "the arch towers over the dunes", peak)
	check(bend < 1., "the body never bends tighter than its own radius", [bend, worst])
	check(events.spine.size() == s.worm.COUNT + 1 and events.spine[0].w > 25., "the skin follows the collision centreline", events.spine[0])
	s.tick(DT)
	events.render(s)
	check(not events.body.visible, "it disappears once buried", events.body.visible)
	events.queue_free()

func _survival_clearance() -> void:
	var s := Session.new()
	s.init(world, Profile.new())
	s.begin(Session.SURVIVAL)
	var ring: Vector3 = s.course.guide_point
	s.f.pos = ring
	s.tick(DT)
	check(s.phase == 1 and s.worm.active, "the first ring wakes the burrower", s.phase)
	ring = s.course.guide_point
	var nearest := INF
	while s.worm.clock < 17.:
		s.worm.last_hit = 9.
		s.worm.tick(s, DT)
		for i in s.worm.COUNT:
			nearest = minf(nearest, ring.distance_to(s.worm.centerline[i]) - s.worm.radius[i])
	check(nearest > 45., "it never blocks the ring it guards", nearest)

func _liftoff() -> void:
	var s := session(120.)
	var cam := Rig.new()
	root.add_child(cam)
	var fx := Plumes.new()
	root.add_child(fx)
	fx.create(world, null)
	s.f.on_ground = true
	fx._atmosphere(0., s, cam)
	var before := fx.active.size()
	s.f.on_ground = false
	fx._atmosphere(0., s, cam)
	var ring := fx.active.size() - before
	fx._atmosphere(0., s, cam)
	check(ring > 20 and cam.impulse > .2, "leaving the ground throws a sand ring once", ring)
	check(fx.active.size() - before == ring, "and only once", fx.active.size() - before)
	cam.queue_free()
	fx.queue_free()

func _exposure() -> void:
	var hz := 4.8 * Airframe.FLICKER
	check(is_equal_approx(Airframe.window(hz, 1. / 60.), Airframe.window(hz, 1. / 144.)), "the haze is the same at 60 and 144 frames a second", Airframe.window(hz, 1. / 60.))
	check(Airframe.window(hz, 1. / 60.) > hz * TAU / 60., "one exposure is longer than a frame, so the beat never strobes", Airframe.window(hz, 1. / 60.) / (hz * TAU / 60.))
	check(Airframe.window(90., .1) < TAU, "it stays short of a whole beat", Airframe.window(90., .1))
	var model := Airframe.new()
	root.add_child(model)
	model.build(null)
	var s := session(120.)
	for i in 120:
		s.tick(DT)
		model.animate(s.f, DT)
	var gap := 0.
	var cast := 0
	for i in 8:
		cast += int(model.shades[i].visible and model.shades[i].cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
		gap = maxf(gap, model.shades[i].transform.origin.distance_to(model.wings[i].transform.origin) + (model.shades[i].transform.basis.x - model.wings[i].transform.basis.x).length())
	check(cast == 8 and gap < .0001, "blurred blades still throw a shadow", [cast, gap])
	model.blur = 0.
	model.animate(s.f, DT)
	check(not model.shades[0].visible, "solid blades cast their own, not two", model.shades[0].visible)
	model.queue_free()

func _dust_order() -> void:
	var s := session(120.)
	var cam := Rig.new()
	root.add_child(cam)
	var fx := Plumes.new()
	root.add_child(fx)
	fx.create(world, null)
	s.f.on_ground = true
	cam.look_at_from_position(s.f.pos + Vector3(0, 6, 30), s.f.pos, Vector3.UP)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 300:
		fx._add(s.f.pos + Vector3(rng.randf_range(-20, 20), rng.randf_range(-5, 5), rng.randf_range(-60, 25)), Vector3(9, 0, 0), fx.DUST, 3., 4., 2., fx.SAND, .6, 0., .2, true)
	for i in 30:
		fx.animate(s, cam, DT)
	# The headless renderer keeps no instance data, so read the list it is written from.
	var wrong := 0
	var near := 0
	var askew := 0
	var last := INF
	var ahead := -cam.global_basis.z
	var craft := (s.f.pos - cam.global_position).dot(ahead)
	for i in range(fx.order.size() - 1, -1, -1):
		var q = fx.shown[fx.order[i] & 2047]
		var depth: float = (q.pos - cam.global_position).dot(ahead)
		wrong += int(depth > last + .02)
		near += int(depth < craft)
		askew += int(q.flow and q.kind == fx.DUST and absf(cos(q.angle)) < .97)
		last = depth
	check(fx.order.size() > 250 and wrong == 0, "dust is drawn far to near", [fx.order.size(), wrong])
	check(near > 50 and absi(fx.fore.visible_instance_count - near) <= 1 and fx.mm.visible_instance_count > 50, "and split around the machine", [fx.mm.visible_instance_count, fx.fore.visible_instance_count, near])
	check(askew == 0, "blown sand lies along the wind", askew)
	cam.queue_free()
	fx.queue_free()
