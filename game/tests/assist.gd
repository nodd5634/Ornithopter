extends SceneTree

# Flight assist presets: settings mapping, legacy profiles and actual handling difference.
const Profile = preload("res://scripts/profile.gd")
const Pages = preload("res://scripts/config_pages.gd")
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

## Mirrors Session.apply_assists for a free flight.
func craft(prefs: Dictionary) -> Flight:
	var f := Flight.new()
	f.start(terrain, Vector3.ZERO, 300)
	f.bank_limit = deg_to_rad(prefs.bank_limit)
	f.aid_level = prefs.level
	f.aid_damp = prefs.stability
	f.aid_height = prefs.altitude
	f.aid_hover = prefs.hover
	f.manual = prefs.manual
	return f

## Cruise, hold a bank for a while, release, report bank and height change after release.
func release_test(prefs: Dictionary) -> Array:
	var f := craft(prefs)
	var c := Command.new()
	c.drive = 1
	for _i in roundi(4.0 / DT):
		f.step(DT, c, terrain)
	c.bank = 1
	for _i in roundi(1.2 / DT):
		f.step(DT, c, terrain)
	c.bank = 0
	var y := f.pos.y
	for _i in roundi(4.0 / DT):
		f.step(DT, c, terrain)
	return [absf(f.bank), f.pos.y - y]

func _initialize() -> void:
	terrain = Planet.new()
	var p := Profile.new()
	p.path = ""
	check(p.options.assist == 2 and Profile.match_assist(p.options) == 2, "default profile is STANDARD (1.1 defaults)", p.options.assist)

	var prefs: Dictionary = Profile.DEFAULTS.duplicate(true)
	Pages.adjust(prefs, "assist", -1)
	check(prefs.assist == 1 and prefs.acro == false and prefs.bank_limit == 50 and prefs.level, "choosing ASSISTED applies its values", prefs)
	Pages.adjust(prefs, "assist", 1)
	Pages.adjust(prefs, "assist", 1)
	check(prefs.assist == 3 and not prefs.level and not prefs.hover and not prefs.stability and not prefs.altitude and prefs.bank_limit == 80,
		"choosing EXPERT removes automatic corrections", prefs)
	Pages.adjust(prefs, "hover", 1)
	check(prefs.assist == 0 and prefs.hover, "changing one assist marks the mix as custom", prefs.assist)
	Pages.adjust(prefs, "hover", 1)
	check(prefs.assist == 3, "returning to the exact preset values is recognised again", prefs.assist)
	Pages.adjust(prefs, "sensitivity", 1)
	check(prefs.assist == 3, "unrelated settings keep the preset", prefs.assist)

	# A 1.1 profile without the key is classified from its stored values.
	var legacy := "user://assist_legacy_test.cfg"
	var cfg := ConfigFile.new()
	cfg.set_value("preferences", "acro", false)
	cfg.set_value("preferences", "bank_limit", 50)
	cfg.save(legacy)
	var old := Profile.new()
	old.read(legacy)
	check(old.options.assist == 1, "legacy profile matching ASSISTED is recognised", old.options.assist)
	cfg.set_value("preferences", "bank_limit", 61)
	cfg.save(legacy)
	old = Profile.new()
	old.read(legacy)
	check(old.options.assist == 0 and old.options.bank_limit == 61, "legacy custom mix is preserved as custom", old.options)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(legacy))

	# Handling: assists level the craft after a released bank, expert keeps it.
	var easy: Dictionary = Profile.DEFAULTS.duplicate(true)
	Profile.apply_assist(easy, 1)
	var hard: Dictionary = Profile.DEFAULTS.duplicate(true)
	Profile.apply_assist(hard, 3)
	var a := release_test(easy)
	var e := release_test(hard)
	check(a[0] < deg_to_rad(5.0), "ASSISTED returns to level after release", rad_to_deg(a[0]))
	check(e[0] > deg_to_rad(20.0), "EXPERT keeps the bank the pilot left", rad_to_deg(e[0]))
	check(absf(a[1]) < absf(e[1]), "ASSISTED holds height better than EXPERT", [a[1], e[1]])
	print("ASSIST ", checks - fails, "/", checks)
	quit(1 if fails else 0)
