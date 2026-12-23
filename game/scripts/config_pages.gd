extends RefCounted

const Profile = preload("res://scripts/profile.gd")
const GROUPS := ["그래픽","비행 보조","입력 · 화면","음향 · 환경"]
const TITLES := ["GRAPHICS","FLIGHT","CONTROLS","AUDIO"]
const ROWS := [
	["preset","resolution","fullscreen","scale","limit","vsync","brightness","fov","blur","shake"],
	["assist","manual","level","roll_restore","bank_limit","acro","hover","stability","altitude","speed_trim","compensation"],
	["sensitivity","key_soft","rumble","pad_sensitivity","deadzone","pad_invert","invert","max_rate","follow_roll","assist_aim","hud_scale","hud_tint","motion_hud","subtitles","display_fps"],
	["volume","engine","effects","ambience","alerts","music","day_speed","storm"]]
const OPTIONS := {
	"preset":["그래픽 품질",1,"그림자, 지형 밀도, 입자 수와 안티앨리어싱을 함께 조절합니다."],
	"resolution":["출력 해상도",1,"화면보다 큰 해상도는 내부에서 렌더링한 뒤 창 크기에 맞춰 축소합니다."],
	"fullscreen":["전체 화면",1,"화면 비율을 유지합니다. 창 모드에서는 가장자리를 드래그해 크기를 조절할 수 있습니다."],
	"scale":["3D 해상도 배율",5,"성능이 부족할 때 배율을 낮춰 보세요. 메뉴와 계기 글자는 원래 해상도로 유지됩니다."],
	"limit":["프레임 제한",1,"화면 표시 속도의 상한입니다. 제한을 해제하면 전력 사용량이 늘어날 수 있습니다."],
	"vsync":["수직 동기화",1,"화면이 가로로 갈라질 때 켜세요. 표시 장치의 주사율에 맞춰 출력합니다."],
	"brightness":["화면 밝기",5,"사막과 기체의 노출을 함께 조절합니다."],
	"fov":["추적 시야각",1,"기본 수직 화각입니다. 속도가 빨라지면 시야가 넓어집니다."],
	"blur":["날개 모션 블러",5,"날개가 빠르게 움직일 때의 잔상입니다. 0으로 설정하면 잔상이 사라집니다."],
	"shake":["카메라 흔들림",5,"기류, 발사, 착륙과 피격 시의 카메라 진동을 조절합니다."],
	"assist":["조종 보조 단계",1,"보조는 자동 수평과 호버 안정화 중심, 표준은 균형, 숙련은 최소한의 자동 보정입니다. 아래 항목을 직접 바꾸면 직접 설정으로 바뀝니다."],
	"manual":["수동 비행",1,"네 가지 비행 보조를 모두 일시 해제합니다. 훈련에서는 기본 보조로 시작합니다."],
	"bank_limit":["보조 기울기 한계",1,"좌우 기울이기를 길게 누르면 이 각도로 선회합니다. 곡예 조합과 수동 비행에서는 제한이 풀립니다."],
	"acro":["곡예 회전 허용",1,"곡예 키를 누른 채 롤이나 피치를 입력하면 자세 제한이 풀립니다. 최대 출력과 독립적으로 사용할 수 있습니다."],
	"roll_restore":["자동 롤 복원",1,"롤 입력을 놓으면 수평으로 돌아갑니다. 자동 수평 유지와 함께 작동합니다."],
	"speed_trim":["자동 속도 보정",1,"측면 이동 시 속도가 높아지면 날개의 횡방향 추력을 줄입니다."],
	"compensation":["편하중 보상",5,"기체 손상이나 비대칭 무장으로 생기는 힘의 차이를 남은 날개에 재분배합니다."],
	"max_rate":["최대 각속도",5,"현재 속도에서 허용하는 피치, 요, 롤 회전율에 대한 조종 명령의 비율입니다."],
	"follow_roll":["카메라 롤 추종",5,"추적 카메라가 기체의 경사를 얼마나 따라갈지 정합니다."],
	"level":["자동 수평 유지",1,"선회와 피치 조작을 놓으면 서서히 수평으로 돌아옵니다."],
	"hover":["호버 보조",1,"저속에서 조작을 놓으면 제자리 비행으로 돌아갑니다. 시속 112 km 이상에서는 관성으로 활공합니다. 즉시 감속하려면 에어 브레이크를 쓰세요."],
	"stability":["자세 안정화",1,"조작을 멈춘 뒤 남는 회전 관성을 줄여 줍니다."],
	"altitude":["고도 유지",1,"상승과 하강 입력이 없을 때 해발 고도를 유지합니다. 지형 변화에는 직접 대응해야 합니다."],
	"assist_aim":["조준 보조",1,"가까운 조준 범위의 적에게 탄도를 맞춥니다. 끄면 유도탄 외에는 기수 방향으로 발사합니다."],
	"day_speed":["시간 흐름",1,"현재 시간대를 고정하거나 낮과 밤이 바뀌는 속도를 조절합니다."],
	"storm":["사막 날씨",1,"자유 비행과 시네마틱 모드에서 적용됩니다. 생존 항로의 기상은 임무에 따라 바뀝니다."],
	"sensitivity":["마우스 감도",5,"마우스로 기수를 돌리는 속도입니다."],
	"key_soft":["키보드 부드러움",10,"짧게 누르면 조금, 길게 누르면 끝까지 기울입니다. 0은 누르는 즉시 최대로 반응합니다. 곡예 조합과 수동 비행에는 적용되지 않습니다."],
	"rumble":["게임패드 진동",10,"발사, 피격, 착륙과 폭발을 진동으로 전달합니다. 0으로 설정하면 진동을 끕니다."],
	"pad_sensitivity":["오른쪽 스틱 감도",5,"게임패드로 피치와 좌우 선회를 조절하는 속도입니다."],
	"invert":["마우스 상하 반전",1,"마우스를 아래로 당기면 기수가 위로 향합니다."],
	"pad_invert":["게임패드 상하 반전",1,"오른쪽 스틱을 아래로 당기면 기수가 위로 향합니다."],
	"deadzone":["스틱 데드존",1,"스틱의 중앙에서 무시할 범위입니다. 손을 떼도 움직이면 값을 올리세요."],
	"hud_scale":["HUD 크기",5,"비행 계기와 경고 문구의 크기를 조절합니다."],
	"hud_tint":["HUD 색상",1,"기본, 호박색, 고대비 중에서 선택합니다."],
	"motion_hud":["동적 계기",1,"인공 수평계와 우측 상단의 날개 움직임을 표시합니다."],
	"subtitles":["조작 알림",1,"안내 문구와 조작에 대한 알림을 표시합니다. 안전 경고와 임무 안내는 계속 보입니다."],
	"display_fps":["성능 표시",1,"초당 프레임 수와 최근 프레임 시간을 함께 표시합니다."],
	"volume":["전체 음량",5,"게임에서 출력하는 모든 소리의 크기입니다."],
	"engine":["엔진 · 날갯짓",5,"터빈의 회전음과 날개 구동음, 조종석 내부음을 조절합니다."],
	"effects":["기계 · 전투 효과",5,"장치 개폐, 착륙, 무장, 실드, 충돌과 폭발 효과음입니다."],
	"ambience":["바람 · 환경",5,"비행풍, 모래폭풍과 거대한 잠행종의 지면 진동 소리입니다."],
	"alerts":["경보 · 메뉴",5,"표적 추적과 충돌 경보, 메뉴 및 훈련 안내음입니다."],
	"music":["음악",5,"메인 메뉴와 시네마틱 비행에서 재생되는 오리지널 음악입니다."]
}
const CHOICES := {
	"preset":Profile.PRESET,"limit":["무제한","60 FPS","120 FPS","144 FPS"],
	"day_speed":["고정","보통","빠르게","매우 빠르게"],"storm":["자동","맑음","모래폭풍"],
	"hud_tint":["기본","호박색","고대비"],
	"assist":Profile.ASSISTS
}
static func is_range(key: String) -> bool:
	return Profile.RANGES.has(key) and not CHOICES.has(key) and key!="resolution"

static func format_value(key: String, value: Variant) -> String:
	if value is bool:
		return "켬" if value else "끔"
	if CHOICES.has(key):
		return CHOICES[key][value]
	if key=="resolution":
		var r: Vector2i=Profile.RESOLUTIONS[value]
		return "%d × %d"%[r.x,r.y]
	if key in ["fov","bank_limit"]:
		return str(value)+"°"
	return str(value)+"%"

static func adjust(prefs: Dictionary, key: String, dir: int) -> void:
	_change(prefs,key,dir)
	if key=="assist":
		Profile.apply_assist(prefs,prefs.assist)
	elif key in Profile.ASSIST_KEYS:
		prefs.assist=Profile.match_assist(prefs)

static func _change(prefs: Dictionary, key: String, dir: int) -> void:
	if prefs[key] is bool:
		prefs[key]=not prefs[key]
		return
	var limits: Array=Profile.RANGES[key]
	var value: int=prefs[key]+dir*OPTIONS[key][1]
	if is_range(key):
		prefs[key]=clampi(value,limits[0],limits[1])
	else:
		prefs[key]=wrapi(value,limits[0],limits[1]+1)
