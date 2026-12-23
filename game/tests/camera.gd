extends SceneTree

# Cinematic camera: four shots cycle, the flyby camera stays planted and the craft
# passes it, the wing shot stays close, and every eye stays above the ground.
const Planet = preload("res://scripts/planet.gd")
const Command = preload("res://scripts/command.gd")
const Flight = preload("res://scripts/flight.gd")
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

func _run() -> void:
	var w := Planet.new()
	var cam := Rig.new()
	root.add_child(cam)
	var run := func(speed: float, seconds: float, altitude := 40.) -> Dictionary:
		var f := Flight.new()
		f.start(w, Vector3.ZERO, altitude)
		f.orient(Basis.looking_at(Vector3.FORWARD, Vector3.UP))
		f.set_manual(true)
		cam.switch_to(Rig.FILM)
		var c := Command.new()
		var seen := {}
		var fly_eyes := []
		var wing_far := 0.
		var low := INF
		var finite := true
		var passed := false
		for _i in roundi(seconds / DT):
			f.vel = Vector3.FORWARD * speed
			for _k in 2:
				f.step(DT / 2, c, w)
			cam.follow(f, DT, w, 0.)
			seen[cam.shot] = true
			if not cam.global_position.is_finite():
				finite = false
			low = minf(low, cam.global_position.y - w.surface(cam.global_position))
			if cam.shot == 1:
				fly_eyes.append(cam.global_position)
				if (f.pos - cam.anchor).dot(f.forward) > 0.:
					passed = true
			if cam.shot == 2:
				wing_far = maxf(wing_far, cam.global_position.distance_to(f.pos))
		var drift := 0.
		for e in fly_eyes:
			drift = maxf(drift, e.distance_to(fly_eyes[0])) if fly_eyes.size() < 400 else 0.
		return {"seen": seen, "wing_far": wing_far, "low": low, "finite": finite, "passed": passed, "flyby_frames": fly_eyes.size()}
	var r: Dictionary = run.call(120., 60.)
	check(r.seen.size() == 4, "all four shots appear in a minute of cruise", r.seen.keys())
	check(r.finite, "camera position never becomes non-finite", r.finite)
	check(r.low > .7, "eye stays above the ground in every shot", r.low)
	check(r.wing_far < 14., "wing close-up stays within 14 m of the craft", r.wing_far)
	check(r.passed and r.flyby_frames > 120, "the craft passes the planted flyby camera", [r.passed, r.flyby_frames])
	var high: Dictionary = run.call(120., 60., 1200.)
	check(not high.seen.has(1) and high.seen.size() == 3, "no ground-fixed flyby when the craft is far above the ground", high.seen.keys())
	var slow: Dictionary = run.call(8., 60.)
	check(not slow.seen.has(1), "no flyby is cut to at hover speed", slow.seen.keys())
	check(slow.seen.size() == 3 and slow.low > .7, "slow flight still alternates the other shots safely", [slow.seen.keys(), slow.low])
	# Chase feel: boost opens the view, a banked turn leads the frame to its inside.
	var chase := func(boost: bool, bank: float) -> Dictionary:
		var f := Flight.new()
		f.start(w, Vector3.ZERO, 900.)
		f.vel = f.forward * 60.
		f.drive.cruise = .7
		cam.switch_to(Rig.CHASE)
		var c := Command.new()
		c.drive = 1.
		c.boost = boost
		c.bank = bank
		var peak_fov := 0.
		for _i in 90:
			for _k in 2:
				f.step(DT / 2, c, w)
			cam.follow(f, DT, w, 0.)
			peak_fov = maxf(peak_fov, cam.fov)
		var to_craft := cam.global_transform.affine_inverse() * f.pos
		return {"fov": peak_fov, "surge": cam.surge, "turn": cam.into_turn, "screen": to_craft.x / -to_craft.z}
	var plain: Dictionary = chase.call(false, 0.)
	var boosted: Dictionary = chase.call(true, 0.)
	check(boosted.fov > plain.fov + 2.5, "boost opens the view", [plain.fov, boosted.fov])
	var right: Dictionary = chase.call(false, 1.)
	var left: Dictionary = chase.call(false, -1.)
	check(right.turn > .25 and left.turn < -.25 and absf(plain.turn) < .05, "the camera leads into a turn", [left.turn, plain.turn, right.turn])
	check(right.screen < -.02 and left.screen > .02 and absf(right.screen) < .3, "the craft shifts to the outside but stays framed", [left.screen, right.screen])
	print("CAMERA ", checks - fails, "/", checks)
	quit(1 if fails else 0)
