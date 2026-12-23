extends SceneTree

# Time-of-day lighting: continuity, twilight window, moonlit night, unchanged noon.
const Planet = preload("res://scripts/planet.gd")
const Landscape = preload("res://scripts/landscape.gd")
var fails := 0
var checks := 0

func check(ok: bool, name: String, value: Variant) -> void:
	checks += 1
	if not ok:
		fails += 1
	print("PASS " if ok else "FAIL ", name, " | ", value)

func sample(l: Landscape, hour: float) -> Dictionary:
	l.set_day(hour, 0.0)
	return {"energy": l.sun.light_energy, "ambient": l.env.ambient_light_energy, "glow": l.afterglow,
		"dir": -l.sun.global_transform.basis.z, "fog": l.env.fog_light_color}

func _initialize() -> void:
	var l := Landscape.new()
	root.add_child(l)
	process_frame.connect(_run.bind(l), CONNECT_ONE_SHOT)

func _run(l: Landscape) -> void:
	l.create(Planet.new())
	var jump_energy := 0.0
	var jump_ambient := 0.0
	var jump_fog := 0.0
	var prev := sample(l, 0.0)
	for i in range(1, 24 * 60 + 1):
		var cur := sample(l, i / 60.0)
		jump_energy = maxf(jump_energy, absf(cur.energy - prev.energy))
		jump_ambient = maxf(jump_ambient, absf(cur.ambient - prev.ambient))
		var c: Color = cur.fog
		var p: Color = prev.fog
		jump_fog = maxf(jump_fog, Vector3(c.r - p.r, c.g - p.g, c.b - p.b).length())
		prev = cur
	check(jump_energy < .035 and jump_ambient < .01, "no per-minute light pops except the sun/moon handover", [jump_energy, jump_ambient])
	check(jump_fog < .02, "horizon haze changes smoothly", jump_fog)
	var noon := sample(l, 12.0)
	check(is_equal_approx(snappedf(noon.energy, .001), 2.2) and absf(noon.ambient - .585) < .002 and noon.glow < .001, "noon matches 1.1", noon)
	var dusk := sample(l, 18.25)
	check(dusk.glow > .6, "twilight glow after sunset", dusk.glow)
	var dawn := sample(l, 5.75)
	check(dawn.glow > .6, "twilight glow before sunrise", dawn.glow)
	var golden := sample(l, 17.2)
	check(golden.glow > .2 and golden.energy > 1.0, "golden hour keeps direct sun", golden)
	var night := sample(l, 0.5)
	check(night.glow < .001, "no glow at midnight", night.glow)
	# The light shines along -basis.z, i.e. from the moon toward the ground.
	check((night.dir as Vector3).normalized().dot(-Landscape.MOON.normalized()) > .999, "night key light comes from the visible moon", night.dir)
	check(night.energy > .3 and night.ambient > .26, "night stays readable", night)
	print("ENVIRONMENT ", checks - fails, "/", checks)
	quit(1 if fails else 0)
