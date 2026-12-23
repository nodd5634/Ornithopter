extends SceneTree

# Handling response through the real key/mouse path: taps, holds, releases and flicks.
const Planet = preload("res://scripts/planet.gd")
const Command = preload("res://scripts/command.gd")
const Controls = preload("res://scripts/controls.gd")
const Flight = preload("res://scripts/flight.gd")
const Profile = preload("res://scripts/profile.gd")
const Rig = preload("res://scripts/rig.gd")
const DT := 1.0 / 120
var fails := 0
var checks := 0
var world := Planet.new()
var cam := Rig.new()
var f: Flight
var u: Controls
var c: Command

func check(ok: bool, name: String, value: Variant) -> void:
	checks += 1
	if not ok:
		fails += 1
	print("PASS " if ok else "FAIL ", name, " | ", value)

func fresh(speed: float) -> void:
	f = Flight.new()
	f.start(world, Vector3.ZERO, 900.)
	f.vel = f.forward * speed
	f.drive.cruise = smoothstep(10., 83., speed)
	u = Controls.new()
	u.init(Profile.new(), cam)
	u.simulated = true
	c = Command.new()

func key(code: int, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = down
	u.receive(e)

func step() -> void:
	u.sample(c, DT)
	f.step(DT, c, world)

## Bank through a tap or hold: rise to 63 % of the peak, overshoot, settle after release.
func bank_run(speed: float, held: float) -> Dictionary:
	fresh(speed)
	key(KEY_W, true)
	for i in 60:
		step()
	key(KEY_E, true)
	var log: Array[float] = []
	for i in roundi(held / DT):
		step()
		log.append(rad_to_deg(f.bank))
	key(KEY_E, false)
	var peak := 0.
	var under := 0.
	var settle := 0.
	for i in roundi(3. / DT):
		step()
		var b := rad_to_deg(f.bank)
		peak = maxf(peak, b)
		under = minf(under, b)
		if absf(b) > 3.:
			settle = (i + 1) * DT
	for b in log:
		peak = maxf(peak, b)
	var rise := 0.
	for i in log.size():
		if log[i] >= peak * .63:
			rise = i * DT
			break
	return {"peak": snappedf(peak, .1), "rise": snappedf(rise, .001), "under": snappedf(under, .1), "settle": snappedf(settle, .001)}

## Mouse flick: how long the nose command keeps running after the hand stops.
func flick(pixels: float) -> Dictionary:
	fresh(60.)
	for i in 60:
		step()
	var start := f.yaw
	for i in 12:
		if i % 2 == 0:
			var m := InputEventMouseMotion.new()
			m.relative = Vector2(pixels / 6., 0.)
			u.receive(m)
		step()
	var tail := 0.
	for i in 240:
		step()
		if absf(c.yaw) > .05:
			tail = (i + 1) * DT
	return {"tail": snappedf(tail, .001), "turn": snappedf(rad_to_deg(wrapf(f.yaw - start, -PI, PI)), .01)}

func _initialize() -> void:
	var out := {}
	for speed in [30., 60., 110.]:
		out["tap80_%d" % speed] = bank_run(speed, .08)
		out["tap200_%d" % speed] = bank_run(speed, .2)
		out["hold_%d" % speed] = bank_run(speed, 1.6)
	for px in [100., 400., 1500., 6000.]:
		out["flick_%d" % px] = flick(px)
	for k in out:
		print("DATA ", k, " ", out[k])
	for speed in [30, 60, 110]:
		check(out["tap80_%d" % speed].peak < 7.5, "a quick tap at %d m/s trims a few degrees" % speed, out["tap80_%d" % speed].peak)
		check(out["tap200_%d" % speed].peak < 24., "a short press at %d m/s stays a gentle bank" % speed, out["tap200_%d" % speed].peak)
		var held: Dictionary = out["hold_%d" % speed]
		check(held.peak > 66. and held.rise < .53, "a hold at %d m/s still reaches full bank promptly" % speed, held)
		check(held.under > -2. and held.settle < .7, "release at %d m/s levels without wobble" % speed, held)
	check(out.flick_1500.tail < .52 and out.flick_1500.turn > 15., "a big flick stops soon after the hand", out.flick_1500)
	check(absf(out.flick_100.turn - 3.73) < .1, "a small mouse aim is unchanged", out.flick_100.turn)
	fresh(60.)
	key(KEY_E, true)
	u.sample(c, DT)
	check(c.bank > 0. and c.bank < .3, "first frame of a key is partial but not dead", c.bank)
	for i in 60:
		u.sample(c, DT)
	check(c.bank == 1., "a held key reaches full deflection", c.bank)
	key(KEY_E, false)
	key(KEY_Q, true)
	u.sample(c, DT)
	check(c.bank < 0., "reversing acts on the same frame", c.bank)
	key(KEY_Q, false)
	u.sample(c, DT)
	check(c.bank == 0., "releasing acts on the same frame", c.bank)
	key(KEY_C, true)
	key(KEY_E, true)
	u.sample(c, DT)
	check(c.acro and c.bank == 1., "the aerobatic layer keeps raw keys", c.bank)
	u.reset()
	u.profile.options.manual = true
	key(KEY_E, true)
	u.sample(c, DT)
	check(c.bank == 1., "manual flight keeps raw keys", c.bank)
	u.reset()
	u.profile.options.manual = false
	u.profile.options.key_soft = 0
	key(KEY_E, true)
	u.sample(c, DT)
	check(c.bank == 1., "softness 0 restores the 2.0 response", c.bank)
	check(not u.feel("hit"), "no rumble without a pad in use", u.last_device)
	u.last_device = 0
	check(u.feel("hit"), "a hit rumbles", u.feel_level)
	check(not u.feel("gun"), "gunfire does not cut a hit short", u.feel_level)
	u.reset()
	u.profile.options.rumble = 0
	check(not u.feel("hit"), "rumble can be turned off", u.profile.options.rumble)
	cam.free()
	print("RESPONSE ", checks - fails, "/", checks)
	quit(1 if fails else 0)
