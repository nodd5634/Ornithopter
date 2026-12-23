extends RefCounted

const Profile = preload("res://scripts/profile.gd")
const Command = preload("res://scripts/command.gd")
const Rig = preload("res://scripts/rig.gd")
const PAD_BUTTONS := {
	JOY_BUTTON_A:"wings",JOY_BUTTON_B:"flare",JOY_BUTTON_X:"cycle",JOY_BUTTON_Y:"lock",
	JOY_BUTTON_LEFT_SHOULDER:"secondary",JOY_BUTTON_RIGHT_SHOULDER:"primary",
	JOY_BUTTON_DPAD_UP:"gear",JOY_BUTTON_DPAD_DOWN:"hover",JOY_BUTTON_DPAD_LEFT:"camera",
	JOY_BUTTON_DPAD_RIGHT:"shield",JOY_BUTTON_LEFT_STICK:"boost",JOY_BUTTON_RIGHT_STICK:"brake",
	JOY_BUTTON_BACK:"map",JOY_BUTTON_START:"pause"
}
const PAD_GUIDE := [
	["왼쪽 스틱","전진 · 후진 · 기울이기"],["오른쪽 스틱","피치 · 선회 · 자유 관찰"],
	["RT  /  LT","상승 · 하강"],["LS  /  RS 누르기","가속 및 곡예 · 제동"],
	["A  /  B","날개 접기 및 전개 · 플레어"],["X  /  Y","무장 전환 · 표적 선택"],
	["RB  /  LB","주 무장 · 보조 무장"],["십자키 위 · 아래","착륙 장치 · 호버 보조"],
	["십자키 좌 · 우","시점 전환 · 실드 유지"],["보기  /  메뉴","항법 지도 · 일시 정지"]
]
var profile: Profile
var rig: Rig
var remaining := Vector2.ZERO
var last_device := -1
var held: Dictionary = {}
var pad := -1
var simulated := false
var practice := false
var virtual_axes := PackedFloat32Array([0,0,0,0,0,0])
var pointer_time := 0.0
var sticks:=Vector3.ZERO
var bank_input:=0.
## Seconds since the mouse last moved; a resting hand stops the nose early.
var pointer_idle := 0.0
## Shaped keyboard axes. Keys start at a partial demand and build to full.
var eased := {"bank":0.,"yaw":0.,"pitch":0.,"climb":0.,"strafe":0.}
## Pad rumble per flight event: weak motor, strong motor, seconds.
const FEEL := {"gun":[.22,0.,.06],"launch":[.35,.3,.16],"hit":[.45,.7,.2],"land":[.3,.5,.16],
	"absorb":[.4,.15,.12],"destroy":[.5,.9,.4],"blast":[.4,.8,.3],"breach":[.5,.9,.5],"tremor":[.12,.35,.3]}
var feel_level := 0.
var feel_time := 0.

func init(config: Profile, cam: Rig) -> void:
	profile=config
	rig=cam
	update_devices()

func update_devices() -> void:
	var devices := Input.get_connected_joypads()
	pad = -1 if devices.is_empty() else devices[0]

func reset() -> void:
	remaining=Vector2.ZERO
	held.clear()
	sticks=Vector3.ZERO
	bank_input=0.
	pointer_time=0
	pointer_idle=0.
	for name_id in eased:
		eased[name_id]=0.
	feel_time=0.
	if pad>=0 and not simulated:
		Input.stop_joy_vibration(pad)
	rig.augment=false

func axis(i: int) -> float:
	if simulated:
		return virtual_axes[i]
	return Input.get_joy_axis(pad,i) if pad>=0 else 0.

func pair(x: int,y: int) -> Vector2:
	var v := Vector2(axis(x),axis(y)).limit_length()
	var dz: float = profile.options.deadzone*.01
	if v.length()<=dz:
		return Vector2.ZERO
	return v.normalized()*pow(inverse_lerp(dz,1.,v.length()),1.29)

static func event_key(e: InputEvent) -> int:
	if e is InputEventKey:
		return e.physical_keycode if e.physical_keycode!=0 else e.keycode
	if e is InputEventMouseButton:
		return -e.button_index
	return 0

func action_for(e: InputEvent) -> String:
	if e is InputEventJoypadButton:
		return PAD_BUTTONS.get(e.button_index,"")
	var code := event_key(e)
	if code==KEY_ESCAPE:
		return "pause"
	if code!=0:
		for spec in profile.bindings:
			if profile.bindings[spec]==code:
				return spec
	return ""

func receive(e: InputEvent) -> String:
	if e is InputEventMouseMotion:
		var amount: Vector2 = e.screen_relative
		if amount==Vector2.ZERO:
			amount=e.relative
		if rig.mode==Rig.ORBIT or pressed("look"):
			rig.spin(amount)
		else:
			var delta: Vector2 = amount * (.000021*profile.options.sensitivity)
			delta.y *= -1. if profile.options.invert else 1.
			remaining = (remaining+delta).limit_length(.58)
			pointer_time=.72
			pointer_idle=0.
		last_device=-1
		return ""
	if e is InputEventJoypadMotion:
		if absf(e.axis_value)>.19:
			last_device=e.device
			pad=e.device
		return ""
	if e is InputEventMouseButton and e.pressed:
		if e.button_index==MOUSE_BUTTON_WHEEL_UP or e.button_index==MOUSE_BUTTON_WHEEL_DOWN:
			rig.adjust_zoom(1. if e.button_index==MOUSE_BUTTON_WHEEL_UP else -1.)
			return ""
	if e is InputEventKey and e.echo:
		return ""
	if e is InputEventJoypadButton:
		last_device=e.device
		if not simulated:
			pad=e.device
	elif e is InputEventKey or e is InputEventMouseButton:
		last_device=-1
	var action := action_for(e)
	if action.is_empty():
		return ""
	var source := action+("/pad" if e is InputEventJoypadButton else "/key")
	if e.is_pressed():
		if held.has(source):
			return ""
		held[source]=true
		return action
	held.erase(source)
	return ""

func pressed(action: String) -> bool:
	return held.has(action+"/key") or held.has(action+"/pad")

func digital(positive: String, negative: String) -> float:
	return float(pressed(positive))-float(pressed(negative))

## Keyboard demand for one axis. A tap stays small enough to trim with, a hold
## reaches full deflection, and releasing or reversing never lags the finger.
func keyed(axis_id: String, positive: String, negative: String, dt: float, crisp: bool) -> float:
	var raw := digital(positive,negative)
	var soft: float = profile.options.key_soft*.01
	var value: float = eased[axis_id]
	if crisp or soft<=0. or raw==0.:
		value=raw
	else:
		var floor_level := maxf(.04,pow(1.-soft,2.))
		if value*raw<=0.:
			value=raw*floor_level
		else:
			value=move_toward(value,raw,dt*(1.-floor_level)/(.65*soft))
	eased[axis_id]=value
	return value

## Rumble for a flight event. A weaker event never cuts a stronger one short.
func feel(kind: String, amount:=1.) -> bool:
	if not FEEL.has(kind) or profile.options.rumble<=0 or last_device<0:
		return false
	var spec: Array = FEEL[kind]
	var gain: float = clampf(amount,0.,1.)*profile.options.rumble*.01
	var level := maxf(spec[0],spec[1])*gain
	if level<.03 or (feel_time>0. and level<feel_level):
		return false
	feel_level=level
	feel_time=spec[2]
	if not simulated:
		Input.start_joy_vibration(last_device,spec[0]*gain,spec[1]*gain,spec[2])
	return true

func sample(c: Command, dt: float) -> void:
	feel_time=maxf(0.,feel_time-dt)
	var left := pair(JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y)
	var right := pair(JOY_AXIS_RIGHT_X,JOY_AXIS_RIGHT_Y)
	var triggers := clampf(axis(JOY_AXIS_TRIGGER_RIGHT),0.,1.)-clampf(axis(JOY_AXIS_TRIGGER_LEFT),0.,1.)
	if absf(triggers)<.035:
		triggers=0
	if rig.mode==Rig.ORBIT or pressed("look"):
		rig.spin(right*dt*516.)
		right = Vector2.ZERO
		remaining = Vector2.ZERO
	pointer_idle += dt
	if pointer_idle>.05:
		# The hand has stopped: shed the backlog of a big flick, keep small aims exact.
		remaining=remaining.limit_length(maxf(.14,remaining.length()-dt*.8))
	var turn := remaining*(1.-exp(-dt*13.))
	turn.x = clampf(turn.x,-dt*1.27,dt*1.27)
	turn.y = clampf(turn.y,-dt*1.07,dt*1.07)
	remaining -= turn
	if remaining.length_squared()<.0000006:
		remaining=Vector2.ZERO
	var gain: float = profile.options.pad_sensitivity*.01
	var demand:=Vector3(digital("right","left"),digital("up","down"),digital("forward","reverse"))
	for i in 3:
		var duration:=.094 if absf(demand[i])>absf(sticks[i]) else .062
		sticks[i]=move_toward(sticks[i],demand[i],dt/duration)
	var bank_demand:=digital("bank_r","bank_l")
	bank_input=move_toward(bank_input,bank_demand,dt*(14. if bank_demand==0. else 10.5))
	c.drive=clampf(sticks.z-left.y,-1,1)
	c.strafe=keyed("strafe","right","left",dt,profile.options.manual or pressed("free_roll"))
	c.climb=clampf(sticks.y+triggers,-1,1)
	c.yaw=clampf(keyed("yaw","yaw_r","yaw_l",dt,profile.options.manual or pressed("free_roll"))+right.x*gain+turn.x/(dt*1.27),-1,1)
	c.pitch=clampf(keyed("pitch","pitch_u","pitch_d",dt,profile.options.manual or pressed("free_roll"))+right.y*gain*(1. if profile.options.pad_invert else -1.)-turn.y/(dt*1.07),-1,1)
	pointer_time = maxf(0.,pointer_time-dt)
	c.steady = pointer_time>0 or pressed("zoom")
	c.bank=clampf(keyed("bank","bank_r","bank_l",dt,profile.options.manual or pressed("free_roll"))+left.x,-1.,1.)
	c.boost=pressed("boost")
	c.acro=pressed("free_roll") and (profile.options.acro or practice)
	# Legacy pad mapping is isolated from the keyboard's six independent axes.
	if held.has("boost/pad") and profile.options.acro:
		c.acro=true
		c.pitch=clampf(c.pitch+triggers,-1.,1.)
		c.climb=sticks.y
	c.brake=pressed("brake")
	c.primary=pressed("primary")
	c.secondary=pressed("secondary")
	c.shield=false # Shield demand is toggled at the press edge in Battle.act.
	c.flare=pressed("flare")
	rig.augment=pressed("zoom")
