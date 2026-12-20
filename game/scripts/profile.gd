extends RefCounted

## Persistent pilot preferences and records. Test runs can use a separate path.
const DEFAULTS := {
	"preset":2, "resolution":0, "fullscreen":false, "scale":100, "limit":2, "vsync":false,
	"shake":55, "blur":56, "fov":59, "brightness":100, "hud_scale":100, "hud_tint":0,
	"volume":72, "engine":79, "effects":84, "alerts":75, "ambience":78, "music":56,
	"sensitivity":100, "pad_sensitivity":100, "deadzone":15, "invert":false, "pad_invert":false,
	"level":true,"hover":true,"stability":true,"altitude":true,"manual":false, "assist_aim":true,
	"acro":true, "bank_limit":68, "motion_hud":true, "display_fps":false, "day_speed":1, "storm":0, "subtitles":true
}
const KEYS := {
	"forward":KEY_W, "reverse":KEY_S, "left":KEY_LEFT, "right":KEY_RIGHT, "up":KEY_SPACE, "down":KEY_CTRL,
	"yaw_l":KEY_Q, "yaw_r":KEY_E, "pitch_u":KEY_UP, "pitch_d":KEY_DOWN,
	"bank_l":KEY_A,"bank_r":KEY_D, "boost":KEY_SHIFT, "brake":KEY_Z,
	"wings":KEY_F,"partial":KEY_B,"gear":KEY_G,"hover":KEY_H,"manual":KEY_M,
	"camera":KEY_V,"look":KEY_ALT,"hud":KEY_F2,"map":KEY_TAB,"waypoint":KEY_N,
	"cycle":KEY_R,"lock":KEY_T,"flare":KEY_X,"shield":KEY_C,
	"primary":-MOUSE_BUTTON_LEFT,"secondary":-MOUSE_BUTTON_RIGHT,"zoom":-MOUSE_BUTTON_MIDDLE,
	"hour":KEY_K,"weather":KEY_J,"worm":KEY_L,"performance":KEY_F3,"help":KEY_F1,"retry":KEY_F4
}
const LABELS := {
	"forward":"전진","reverse":"후진","left":"저속 왼쪽 기울임","right":"저속 오른쪽 기울임","up":"상승","down":"하강",
	"yaw_l":"왼쪽 선회","yaw_r":"오른쪽 선회","pitch_u":"기수 들기","pitch_d":"기수 내리기",
	"bank_l":"왼쪽 뱅크 · 롤","bank_r":"오른쪽 뱅크 · 롤","boost":"가속 · 곡예 조합","brake":"에어 브레이크",
	"wings":"날개 접기 · 전개","partial":"부분 전개","gear":"착륙 장치","hover":"호버 보조",
	"manual":"수동 비행","camera":"시점 전환","look":"둘러보기","hud":"HUD 표시","map":"항법 지도",
	"waypoint":"다음 항법 지점","cycle":"무장 전환","lock":"표적 선택","flare":"플레어","shield":"실드 유지",
	"primary":"주 무장","secondary":"보조 무장","zoom":"조준 확대","hour":"시간대 변경","weather":"폭풍 전환",
	"worm":"모래잠행종 호출","performance":"성능 정보","help":"조작 안내","retry":"기동 훈련 재진입"
}
const PRESET := ["낮음","중간","높음","울트라"]
const RESOLUTIONS := [Vector2i(1600,900),Vector2i(1280,720),Vector2i(1920,1080),Vector2i(2560,1440),Vector2i(3840,2160)]
const LIMITS := [0,60,120,144]
const RANGES := {
	"preset":[0,3],"resolution":[0,4],"scale":[55,125],"limit":[0,3],"shake":[0,100],"blur":[0,100],
	"fov":[46,80],"brightness":[70,130],"hud_scale":[85,120],"hud_tint":[0,2],"volume":[0,100],
	"engine":[0,100],"effects":[0,100],"alerts":[0,100],"music":[0,100],"ambience":[0,100],
	"bank_limit":[35,80],"sensitivity":[20,220],"pad_sensitivity":[20,180],"deadzone":[0,45],"day_speed":[0,3],"storm":[0,2]
}
var path := "user://pilot.cfg"
var options: Dictionary = DEFAULTS.duplicate(true)
var bindings: Dictionary = KEYS.duplicate(true)
var data := {"aerobatics":0,"acro_best":0,"combat_best":0,"survival_best":0,"lessons":0,"sorties":0,"distance":0,"sites":1,"rings":0,"precise_landings":0}
var last_error := OK

func read(custom_path := "") -> void:
	if not custom_path.is_empty():
		path=custom_path
	if path.is_empty():
		return
	var cfg := ConfigFile.new()
	if cfg.load(path)!=OK:
		return
	for key in options:
		var v: Variant = cfg.get_value("preferences",key,DEFAULTS[key])
		if typeof(v)!=typeof(DEFAULTS[key]):
			continue
		if RANGES.has(key):
			options[key]=clampi(v,RANGES[key][0],RANGES[key][1])
		else:
			options[key]=v
	var fresh := KEYS.duplicate(true)
	for action in bindings:
		var code: Variant = cfg.get_value("input",action,KEYS[action])
		if code is int and valid_key(code):
			fresh[action]=code
	# Upgrade just the original unmodified quartet. Never swap custom roll bindings
	# or re-upgrade a pilot who deliberately restores the old layout in this release.
	if cfg.get_value("schema","bindings",1)==1 and fresh.bank_l==KEY_LEFT and fresh.bank_r==KEY_RIGHT and fresh.left==KEY_A and fresh.right==KEY_D:
		for key in ["bank_l","bank_r","left","right"]:
			fresh[key] = KEYS[key]
	if not cfg.has_section_key("input","retry") and fresh.values().count(fresh.retry)>1:
		for candidate in [KEY_F5,KEY_F6,KEY_F7,KEY_F8,KEY_F9,KEY_F10,KEY_F11,KEY_F12,KEY_BACKSPACE,KEY_INSERT,KEY_HOME]:
			if candidate not in fresh.values():
				fresh.retry=candidate
				break
	var unique := {}
	for code in fresh.values():
		unique[code]=true
	if unique.size()==fresh.size():
		bindings=fresh
	for key in data:
		var v: Variant = cfg.get_value("record",key,data[key])
		if v is int:
			data[key]=clampi(v,0,2147483647)

func write() -> bool:
	if path.is_empty():
		return true
	var cfg := ConfigFile.new()
	cfg.set_value("schema","bindings",2)
	for key in options:
		cfg.set_value("preferences",key,options[key])
	for key in bindings:
		cfg.set_value("input",key,bindings[key])
	for key in data:
		cfg.set_value("record",key,data[key])
	last_error=cfg.save(path+".new")
	if last_error==OK:
		last_error=DirAccess.rename_absolute(ProjectSettings.globalize_path(path+".new"),ProjectSettings.globalize_path(path))
	return last_error==OK

func reset_preferences() -> void:
	options=DEFAULTS.duplicate(true)
	bindings=KEYS.duplicate(true)

func valid_key(code: int) -> bool:
	return (code>0 and code!=KEY_ESCAPE and code<KEY_UNKNOWN) or code in [-1,-2,-3,-8,-9]

func bind(action: String, code: int) -> bool:
	if not valid_key(code) or not bindings.has(action):
		return false
	for key in bindings:
		if bindings[key]==code:
			bindings[key]=bindings[action]
			break
	bindings[action]=code
	return true

func key_label(action: String) -> String:
	var k: int = bindings.get(action,0)
	match k:
		-1:return "마우스 왼쪽"
		-2:return "마우스 오른쪽"
		-3:return "휠 클릭"
		-8:return "마우스 4"
		-9:return "마우스 5"
		KEY_UP:return "↑"
		KEY_DOWN:return "↓"
		KEY_LEFT:return "←"
		KEY_RIGHT:return "→"
		KEY_CTRL:return "Ctrl"
		KEY_SHIFT:return "Shift"
		KEY_ALT:return "Alt"
		_:return OS.get_keycode_string(k)
