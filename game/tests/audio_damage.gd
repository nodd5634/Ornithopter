extends SceneTree

# Damage sound layers: worn drives sound lower, rougher and quieter; each part tier
# is announced once; no loop is ever driven above full scale.
const Planet = preload("res://scripts/planet.gd")
const Session = preload("res://scripts/sortie.gd")
const Profile = preload("res://scripts/profile.gd")
const Soundscape = preload("res://scripts/soundscape.gd")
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

func settle(sound: Soundscape, s: Session, cam: Rig, frames: int) -> Dictionary:
	var lo := {"rotor": INF, "wings": INF}
	var hi := {"rotor": -INF, "wings": -INF}
	var peak := -INF
	for i in frames:
		s.tick(DT)
		sound.render(s, cam, DT, false, false)
		if i > frames / 2:
			for id in ["rotor", "wings"]:
				var pitch: float = sound.loops[id].pitch_scale
				lo[id] = minf(lo[id], pitch)
				hi[id] = maxf(hi[id], pitch)
		for p in sound.loops.values():
			peak = maxf(peak, p.volume_db)
	return {"rotor_pitch": (lo.rotor + hi.rotor) * .5, "rotor_swing": hi.rotor - lo.rotor,
		"wings_pitch": (lo.wings + hi.wings) * .5, "rotor_db": sound.loops.rotor.volume_db, "peak": peak}

func _run() -> void:
	var world := Planet.new()
	var cam := Rig.new()
	root.add_child(cam)
	var profile := Profile.new()
	var sound := Soundscape.new()
	root.add_child(sound)
	sound.create(profile)
	var s := Session.new()
	s.init(world, profile)
	s.begin(Session.FREE, 0, 300.)
	var good := settle(sound, s, cam, 240)
	var before := sound.effect_count
	s.f.damage_component(0, s.f.component_health(0) - .5)
	s.f.damage_component(1, s.f.component_health(1) - .5)
	s.f.damage_component(2, s.f.component_health(2) - .5)
	s.f.damage_component(3, s.f.component_health(3) - .5)
	var worn := settle(sound, s, cam, 240)
	check(worn.rotor_pitch < good.rotor_pitch * .97, "worn drives lower the rotor pitch", [good.rotor_pitch, worn.rotor_pitch])
	check(worn.wings_pitch < good.wings_pitch * .95, "worn drives lower the wing beat", [good.wings_pitch, worn.wings_pitch])
	check(worn.rotor_swing > good.rotor_swing + .004, "worn drives make the rotor pitch uneven", [good.rotor_swing, worn.rotor_swing])
	check(worn.rotor_db < good.rotor_db, "worn drives are a little quieter", [good.rotor_db, worn.rotor_db])
	check(sound.effect_count - before == 4, "each of four parts announces its worn tier once", sound.effect_count - before)
	var mid := sound.effect_count
	settle(sound, s, cam, 120)
	check(sound.effect_count == mid, "a steady damage state does not repeat the announcement", sound.effect_count - mid)
	var announced := sound.effect_count
	s.f.damage_component(1, s.f.component_health(1) - .2)
	settle(sound, s, cam, 30)
	s.f.damage_component(1, s.f.component_health(1) - .05)
	settle(sound, s, cam, 30)
	check(sound.effect_count - announced == 2, "failing then wrecked tiers are announced", sound.effect_count - announced)
	s.f.damage_component(2, s.f.component_health(2) - .02)
	announced = sound.effect_count
	settle(sound, s, cam, 30)
	check(sound.effect_count - announced == 1, "a drop straight to wrecked is announced once", sound.effect_count - announced)
	check(worn.peak <= 0. and good.peak <= 0., "no loop is driven above full scale", [good.peak, worn.peak])
	var hover_drone: float = sound.loops.thrum.volume_db
	check(sound.loops.thrum.playing and hover_drone > -20. and hover_drone < 0., "the wing drone sounds in hover", hover_drone)
	check(sound.loops.thrum.stream.loop_mode == AudioStreamWAV.LOOP_FORWARD and sound.loops.thrum.stream.loop_end > 100000, "the drone loops over its whole length", sound.loops.thrum.stream.loop_end)
	s.f.wing_target = 0.
	settle(sound, s, cam, 150)
	check(sound.loops.thrum.volume_db < hover_drone - 15., "folding the wings silences the drone", sound.loops.thrum.volume_db)
	sound.finish()
	var until:=Time.get_ticks_msec()+320
	while Time.get_ticks_msec()<until:
		await process_frame
	sound.free()
	cam.free()
	print("AUDIO_DAMAGE ", checks - fails, "/", checks)
	quit(1 if fails else 0)
