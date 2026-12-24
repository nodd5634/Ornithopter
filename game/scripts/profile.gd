extends RefCounted

## Persistent pilot preferences and records. Test runs can use a separate path.
const DEFAULTS := {
	"preset":2, "resolution":0, "fullscreen":false, "scale":100, "limit":2, "vsync":false,
	"shake":55, "blur":56, "fov":59, "brightness":100, "hud_scale":100, "hud_tint":0,
	"volume":72, "engine":79, "effects":84, "alerts":75, "ambience":78, "music":56,
	"sensitivity":100, "key_soft":60, "rumble":70, "pad_sensitivity":100, "deadzone":15, "invert":false, "pad_invert":false,
	"level":true,"hover":true,"stability":true,"altitude":true,"manual":false, "assist_aim":true,
	"assist":2,"acro":true,"roll_restore":true,"speed_trim":true,"compensation":100,"max_rate":100,"follow_roll":42, "bank_limit":68, "motion_hud":true, "display_fps":false, "day_speed":1, "storm":0, "subtitles":true
}
const KEYS := {
	"forward":KEY_W, "reverse":KEY_S, "left":KEY_A, "right":KEY_D, "up":KEY_SPACE, "down":KEY_CTRL,
	"yaw_l":KEY_LEFT, "yaw_r":KEY_RIGHT, "pitch_u":KEY_UP, "pitch_d":KEY_DOWN,
	"bank_l":KEY_Q,"bank_r":KEY_E, "boost":KEY_SHIFT, "brake":KEY_Z,
	"wings":KEY_F,"partial":KEY_P,"gear":KEY_G,"hover":KEY_H,"manual":KEY_I,"stable":KEY_B,"free_roll":KEY_C,
	"camera":KEY_V,"look":KEY_ALT,"hud":KEY_F2,"map":KEY_M,"status":KEY_TAB,"waypoint":KEY_N,
	"cycle":KEY_R,"lock":KEY_T,"flare":KEY_X,"shield":KEY_J,
	"primary":-MOUSE_BUTTON_LEFT,"secondary":-MOUSE_BUTTON_RIGHT,"zoom":-MOUSE_BUTTON_MIDDLE,
	"hour":KEY_K,"weather":KEY_O,"worm":KEY_L,"performance":KEY_F3,"help":KEY_F1,"retry":KEY_F4,
	"debug":KEY_F6,"service":KEY_ENTER,"motor":KEY_Y,"pause":KEY_ESCAPE
}
const LABELS := {
	"forward":"전진","reverse":"후진","left":"좌측 이동","right":"우측 이동","up":"상승","down":"하강",
	"yaw_l":"왼쪽 선회","yaw_r":"오른쪽 선회","pitch_u":"기수 들기","pitch_d":"기수 내리기",
	"bank_l":"왼쪽 뱅크 · 롤","bank_r":"오른쪽 뱅크 · 롤","boost":"최대 출력","brake":"에어 브레이크",
	"wings":"날개 접기 · 전개","partial":"부분 전개","gear":"착륙 장치","hover":"호버 보조",
	"manual":"수동 비행","stable":"자세 안정화","free_roll":"곡예 회전","camera":"시점 전환","look":"둘러보기","hud":"HUD 표시","map":"항법 지도","status":"기체 진단",
	"waypoint":"다음 항법 지점","cycle":"무장 전환","lock":"표적 선택","flare":"플레어","shield":"실드 요청",
	"primary":"주 무장","secondary":"보조 무장","zoom":"조준 확대","hour":"시간대 변경","weather":"폭풍 전환",
	"worm":"모래잠행종 호출","performance":"성능 정보","help":"조작 안내","retry":"훈련 재진입","debug":"물리 계측","service":"격납고 정비","motor":"엔진 시동 · 정지","pause":"일시 정지"
}
const PRESET := ["낮음","중간","높음","울트라"]
## Flight assist presets. Index 0 is a custom mix; 2 equals the 1.1 defaults.
const ASSISTS := ["직접 설정","보조 · ASSISTED","표준 · STANDARD","숙련 · EXPERT"]
const ASSIST_KEYS := ["manual","level","hover","stability","altitude","acro","bank_limit"]
const ASSIST_PRESETS := [{},
	{"manual":false,"level":true,"hover":true,"stability":true,"altitude":true,"acro":false,"bank_limit":50},
	{"manual":false,"level":true,"hover":true,"stability":true,"altitude":true,"acro":true,"bank_limit":68},
	{"manual":false,"level":false,"hover":false,"stability":false,"altitude":false,"acro":true,"bank_limit":80}]
const RESOLUTIONS := [Vector2i(1600,900),Vector2i(1280,720),Vector2i(1920,1080),Vector2i(2560,1440),Vector2i(3840,2160)]
const LIMITS := [0,60,120,144]
const RANGES := {
	"preset":[0,3],"assist":[0,3],"resolution":[0,4],"scale":[55,125],"limit":[0,3],"shake":[0,100],"blur":[0,100],
	"fov":[46,80],"brightness":[70,130],"hud_scale":[85,120],"hud_tint":[0,2],"volume":[0,100],
	"engine":[0,100],"effects":[0,100],"alerts":[0,100],"music":[0,100],"ambience":[0,100],
	"key_soft":[0,100],"rumble":[0,100],"compensation":[0,100],"max_rate":[40,135],"follow_roll":[0,100],"bank_limit":[35,80],"sensitivity":[20,220],"pad_sensitivity":[20,180],"deadzone":[0,45],"day_speed":[0,3],"storm":[0,2]
}
var path := "user://pilot.cfg"
var options: Dictionary = DEFAULTS.duplicate(true)
var bindings: Dictionary = KEYS.duplicate(true)
var data := {"aerobatics":0,"acro_best":0,"combat_best":0,"survival_best":0,"lessons":0,"sorties":0,"distance":0,"sites":1,"rings":0,"precise_landings":0,
	"rescues":0,"sectors":0,"rescue_0":0,"rescue_1":0,"rescue_2":0,"rescue_3":0,
	"rescue_4":0,"rescue_5":0,"rescue_6":0,"rescue_7":0}
var loadout:=[]
var ammunition:=0
var last_error := OK

func read(custom_path := "") -> void:
	if not custom_path.is_empty():
		path=custom_path
	if path.is_empty():
		return
	var cfg := ConfigFile.new()
	if cfg.load(path)!=OK:
		return
	var saved:Variant=cfg.get_value("hangar","loadout",[])
	if saved is Array:
		loadout=saved
	var rounds:Variant=cfg.get_value("hangar","rounds",0)
	if rounds is int: ammunition=clampi(rounds,0,1)
	for key in options:
		var v: Variant = cfg.get_value("preferences",key,DEFAULTS[key])
		if typeof(v)!=typeof(DEFAULTS[key]):
			continue
		if RANGES.has(key):
			options[key]=clampi(v,RANGES[key][0],RANGES[key][1])
		else:
			options[key]=v
	if not cfg.has_section_key("preferences","assist"):
		options.assist=match_assist(options)
	# Retain explicit customizations while moving only old defaults. Allocate
	# missing keys last so a new command never silently takes a pilot's binding.
	var schema:int=cfg.get_value("schema","bindings",1)
	var previous:=KEYS.duplicate()
	if schema<3:
		previous.merge({"bank_l":KEY_A,"bank_r":KEY_D,"yaw_l":KEY_Q,"yaw_r":KEY_E,"left":KEY_LEFT,"right":KEY_RIGHT,"map":KEY_TAB,"shield":KEY_C,"manual":KEY_M,"partial":KEY_B,"weather":KEY_J},true)
		if schema==1:
			previous.merge({"bank_l":KEY_LEFT,"bank_r":KEY_RIGHT,"left":KEY_A,"right":KEY_D},true)
	var assigned:={}
	for action in KEYS:
		var code:Variant=cfg.get_value("input",action,0)
		if code is int and valid_key(code) and (schema>=3 or code!=previous[action]) and code not in assigned.values():
			assigned[action]=code
	for action in KEYS:
		if not assigned.has(action) and KEYS[action] not in assigned.values():
			assigned[action]=KEYS[action]
	for action in KEYS:
		if not assigned.has(action):
			for code in KEYS.values()+[KEY_F5,KEY_F7,KEY_F8,KEY_F9,KEY_F10,KEY_F11,KEY_F12,KEY_BACKSPACE,KEY_INSERT,KEY_HOME]:
				if code not in assigned.values():
					assigned[action]=code
					break
		bindings[action]=assigned[action]
	for key in data:
		var v: Variant = cfg.get_value("record",key,data[key])
		if v is int:
			data[key]=clampi(v,0,2147483647)

func write() -> bool:
	if path.is_empty():
		return true
	var cfg := ConfigFile.new()
	cfg.set_value("schema","bindings",3)
	cfg.set_value("hangar","loadout",loadout)
	cfg.set_value("hangar","rounds",ammunition)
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

static func apply_assist(prefs: Dictionary, index: int) -> void:
	if index<=0 or index>=ASSIST_PRESETS.size():
		return
	for key in ASSIST_PRESETS[index]:
		prefs[key]=ASSIST_PRESETS[index][key]
	prefs.assist=index

static func match_assist(prefs: Dictionary) -> int:
	for i in range(1,ASSIST_PRESETS.size()):
		var same := true
		for key in ASSIST_KEYS:
			if prefs.get(key)!=ASSIST_PRESETS[i][key]:
				same=false
				break
		if same:
			return i
	return 0

func reset_preferences() -> void:
	options=DEFAULTS.duplicate(true)
	bindings=KEYS.duplicate(true)

func valid_key(code: int) -> bool:
	return (code>0 and code<KEY_UNKNOWN) or code in [-1,-2,-3,-8,-9]

func bind(action: String, code: int) -> bool:
	if not valid_key(code) or not bindings.has(action) or (code==KEY_ESCAPE and action!="pause"):
		return false
	if action=="pause" and code!=KEY_ESCAPE and code in bindings.values():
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
		KEY_ESCAPE:return "Esc"
		KEY_ENTER:return "Enter"
		KEY_UP:return "↑"
		KEY_DOWN:return "↓"
		KEY_LEFT:return "←"
		KEY_RIGHT:return "→"
		KEY_CTRL:return "Ctrl"
		KEY_SHIFT:return "Shift"
		KEY_ALT:return "Alt"
		_:return OS.get_keycode_string(k)
