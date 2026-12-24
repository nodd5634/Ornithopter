extends "res://scripts/drawing.gd"

const Profile = preload("res://scripts/profile.gd")
const InputProfile = preload("res://scripts/controls.gd")
const Session = preload("res://scripts/sortie.gd")
const Planet = preload("res://scripts/planet.gd")
const ConfigPages = preload("res://scripts/config_pages.gd")
const OFF := 0
const HOME := 1
const BREAK := 2
const SETUP := 3
const GUIDE := 4
const MAP := 5
const RESULT := 6
const CONFIRM := 7
const HOME_LABELS := ["자유 비행","비행 훈련","기동 훈련","전투 출격","생존 비행","시네마틱","손상 비행","설정","조작법","종료"]
const HOME_INFO := ["사막을 탐험하고 지도에서 구조 요청을 받습니다.","이륙부터 착륙까지 12단계를 연습합니다.","회피 기동과 롤, 루프, 방향 반전을 연습합니다.","세 차례의 공중전에서 거점을 지킵니다.","폭풍을 뚫고 협곡의 중계 고리를 통과합니다.","계기를 숨기고 기체와 풍경을 감상합니다.","손상 부위를 지정하고 비상 비행을 연습합니다.","그래픽, 비행 보조, 입력과 소리를 조절합니다.","키를 바꾸거나 비행 안내서를 읽습니다.","비행 기록을 저장하고 게임을 종료합니다."]
const PAUSE_LABELS := ["비행 계속","항법 지도","다시 시작","설정","조작법","메인 메뉴","종료"]
const GUIDE_TABS := ["키보드 · 마우스","게임패드","비행 안내","교전 · 생존"]
const STROKE := Color(.84,.85,.79,.26)
const SOLID := Color("121b20")
const ACCENT := Color("ffb15e")
const PARCHMENT := Color("fff7df")
const DISCREET := Color("b4bdbb")
var profile: Profile
var s: Session
var state := OFF
var home_index := 0
var origin := HOME
var focus := 0
var tab := 0
var waiting := ""
var hover_rects: Array[Dictionary] = []
var limit := 0
var play_time := 0.
var selected_time := 0.
var pad_used := false
var key_order: Array = Profile.KEYS.keys()
var chart: ImageTexture
var dragging := ""
var current_item := ""
var selected_site := 0
var landing_available := false
var exit_return := HOME
var help_return := false
var asterisk := ""
var pending_opts: Dictionary={}
var restore_flight := false
var busy := false

func load_chart() -> void:
	if chart==null:
		var chart_image:=Image.create_from_data(1024,1024,false,Image.FORMAT_RGB8,FileAccess.get_file_as_bytes("res://assets/world/chart.bin"))
		chart_image.generate_mipmaps()
		chart=ImageTexture.create_from_image(chart_image)

func hit(rect: Rect2, index: int, cmd: String="select") -> void:
	hover_rects.append({"rect":rect,"index":index,"cmd":cmd})

func keycap(x: float,y: float,txt: String,explanation: String,color:=PARCHMENT) -> float:
	var size:=maxf(32.,MONO.get_string_size(txt,LEFT,-1,15).x+19.)
	border_box(x,y-22,size,29,Color(color,.54),1.1)
	label(MONO,txt,x+size*.5,y,15,color,MID,size)
	label(KR,explanation,x+size+11,y,16,color)
	return x+size+42+KR.get_string_size(explanation,LEFT,-1,16).x

func _back_button() -> void:
	var right:=w-210
	box(right,47,132,44,Color(.16,.194,.196,.64))
	border_box(right,47,132,44,STROKE)
	label(MONO,"B" if pad_used else "ESC",right+30,75,16,ACCENT,MID,53.)
	label(HEAD,"뒤로",right+71,76,18,PARCHMENT)
	hit(Rect2(right,47,132,44),-1,"back")

func _header(title: String,small: String) -> void:
	box(0,0,w,h,Color(.022,.043,.051,.91))
	gradient(Rect2(0,0,w*.63,h),Color(.024,.056,.067,.49),Color(BLACK,0))
	spaced(MONO,small,Vector2(82.,55.),15,3.2,ACCENT)
	label(HEAD,title,79,116,46,PARCHMENT)
	segment(Vector2(82,143),Vector2(w-78,143),STROKE,1.)
	_back_button()

func _tabs(names: Array, y: float, x: float, right: float) -> void:
	var dx: float=(right-x)/names.size()
	for i in names.size():
		var active := tab==i
		var at := x+dx*i
		if active:
			gradient(Rect2(at,y,dx-4,59),Color(ACCENT,.18),Color(ACCENT,.038),true)
		label(HEAD,names[i],at+dx*.5,y+37,21,ACCENT if active else DISCREET,MID,dx-8)
		box(at,y+56,dx-4,2. if active else 1.,ACCENT if active else STROKE)
		hit(Rect2(at,y,dx,59),i,"tab")

func _item_back(rect: Rect2, active: bool) -> void:
	if active:
		gradient(rect,Color(ACCENT,.22),Color(ACCENT,.045))
		box(rect.position.x,rect.position.y,3.,rect.size.y,ACCENT)
	else:
		box(rect.position.x,rect.end.y-1,rect.size.x,1.,Color(WHITE,.105))

func _button(x: float,y: float,sx: float,sy: float,text: String,highlight: bool,cmd: String,id: int=-1) -> void:
	if highlight:
		cut(x,y,sx,sy,ACCENT,10.)
	else:
		box(x,y,sx,sy,Color(WHITE,.064))
		border_box(x,y,sx,sy,STROKE)
	label(HEAD,text,x+sx*.5,y+sy*.5+7.,20,INK if highlight else PARCHMENT,MID,sx-10)
	hit(Rect2(x,y,sx,sy),id,cmd)

func _row_arrow(pos: Vector2, dir: int, color: Color, r:=7.) -> void:
	draw_polyline([pos+Vector2(-dir*r*.59,-r),pos+Vector2(dir*r*.47,0),pos+Vector2(-dir*r*.59,r)],color,2.2,true)

func _settings() -> void:
	_header("설정","SYSTEM")
	_tabs(ConfigPages.GROUPS,166,82,w-79)
	var keys: Array = ConfigPages.ROWS[tab]
	var rw:=minf(889.,w*.594)
	var y:=246.
	var step:=minf(51.,(h-383.)/keys.size())
	for i in keys.size():
		var key: String=keys[i]
		var val: Variant=pending_opts[key]
		var selected := i==focus
		var ink := PARCHMENT if selected else DISCREET
		var rect:=Rect2(82,y+i*step,rw,step-1.)
		var cy:=rect.position.y+step*.5
		_item_back(rect,selected)
		hit(rect,i)
		label(HEAD,ConfigPages.OPTIONS[key][0],107,cy+7,19,ink)
		var left := rect.end.x-383.
		var right := rect.end.x-29.
		var range_key := ConfigPages.is_range(key)
		var control := ConfigPages.format_value(key,val)
		if range_key:
			var limits: Array = Profile.RANGES[key]
			var t:=inverse_lerp(float(limits[0]),float(limits[1]),float(val))
			meter(left+30,cy-2,211,4,t,ACCENT if selected else DISCREET,1,STROKE)
			box(left+28+t*211.,cy-8,5.,16.,ACCENT if selected else PARCHMENT)
			hit(Rect2(left+20,cy-14,231,28),i,"slider")
			label(MONO,control,right-32,cy+6,18,ACCENT if selected else PARCHMENT,RIGHT,86.)
		elif val is bool:
			label(HEAD,control,right-100,cy+6,18,ink,RIGHT,99.)
			box(right-77,cy-8,48.,16,Color(ACCENT,.37) if val else STROKE)
			box(right-43 if val else right-77,cy-11,14.,22.,ACCENT if val else DISCREET)
		else:
			label(HEAD,control,(left+right)*.5,cy+7,19,ACCENT if selected else PARCHMENT,MID,286.)
		if not val is bool:
			_row_arrow(Vector2(left,cy),-1,ink,6.)
			_row_arrow(Vector2(right,cy),1,ink,6.)
			hit(Rect2(left-22,cy-21,42,42),i,"decrease")
			hit(Rect2(right-21,cy-21,42,42),i,"increase")
	var explanation: String=keys[mini(focus,keys.size()-1)]
	var sx:=rw+145.
	var width:=w-sx-90
	segment(Vector2(sx-30,251),Vector2(sx-30,h-143),STROKE,1.)
	spaced(MONO,ConfigPages.TITLES[tab],Vector2(sx,278),14,2.4,ACCENT)
	label(HEAD,ConfigPages.OPTIONS[explanation][0],sx,325,29)
	draw_multiline_string(KR,Vector2(sx,378),ConfigPages.OPTIONS[explanation][2],LEFT,width,20,-1,DISCREET)
	if tab==0:
		label(KR,"렌더링 장치",sx,h-238,16,DISCREET)
		draw_multiline_string(MONO,Vector2(sx,h-205),RenderingServer.get_video_adapter_name(),LEFT,width,17,-1,PARCHMENT)
	if tab==1 and pending_opts.manual:
		draw_multiline_string(HEAD,Vector2(sx,h-218),"수동 비행을 해제하면 설정한 보조 기능이 다시 적용됩니다.",LEFT,width,18,-1,PEACH)
	if tab==2:
		_button(sx,h-221,width,54,"키 변경 · 조작법",false,"guide")
	if tab==3:
		label(HEAD,"Dawn over Khepri",sx,h-237,23,PEACH)
		label(KR,"PROJECT ORNITHOPTER 오리지널 음악",sx,h-201,16,DISCREET)
	segment(Vector2(82,h-123),Vector2(w-78,h-123),STROKE,1.)
	var x:=keycap(82,h-62,"LB RB" if pad_used else "Tab","항목 전환")
	x=keycap(x,h-62,"D-PAD" if pad_used else "< >","조절")
	_button(w-618,h-93,214,54,"기본값 복원",focus==keys.size(),"reset",keys.size())
	_button(w-389,h-93,309,54,"저장하고 돌아가기",focus==keys.size()+1,"apply",keys.size()+1)
	if not asterisk.is_empty():
		label(HEAD,asterisk,mid.x,h-61,17,PEACH,MID,351.)

func _home() -> void:
	var x:=w*.0635
	var top:=maxf(0.,(h-900.)*.43)
	gradient(Rect2(0,0,w*.474,h),Color(.026,.047,.052,.931),Color(.012,.033,.041,0.))
	gradient(Rect2(0,0,w*.42,h),Color(.015,.021,.024,.32),Color(.015,.021,.024,0.))
	gradient(Rect2(0,h*.681,w,h*.319),Color(BLACK,0),Color(BLACK,.64),true)
	gradient(Rect2(0,0,w,168.),Color(.033,.031,.034,.286),Color(BLACK,0.),true)
	var y:=top+105.
	emblem(Vector2(x+32,y-7.),47.,ACCENT)
	spaced(FACE,"PROJECT",Vector2(x+87,y),23,9.4,PEACH)
	segment(Vector2(x+271,y-9.),Vector2(x+473,y-9.),Color(PEACH,.42),1.15)
	shadow=false
	spaced(FACE,"ORNITHOPTER",Vector2(x-4.,y+88),76,2.33,PARCHMENT)
	var start:=top+239.
	var rw:=379.
	for i in HOME_LABELS.size():
		var main:=i<7
		var iy:=start+i*51.+(21. if i>=7 else 0.)-maxf(0.,i-7)*4.
		var selected:=i==focus
		var text_ink:=PARCHMENT if main else Color("e0dbcf")
		var shift:=0.
		if selected:
			shift=5.*(1.-exp(-selected_time*21.))
			gradient(Rect2(x-2,iy-5,rw+59.,54.),Color(ACCENT,.287),Color(ACCENT,0.))
			box(x-2,iy-5,4,54.,ACCENT)
			_row_arrow(Vector2(x+rw-20.+shift,iy+22),1,ACCENT,7.)
			text_ink=PEACH
		if main:
			label(MONO,"%02d"%(i+1),x+19.+shift,iy+28,16,PEACH if selected else Color("b5b7ac"))
		else:
			_menu_icon(Vector2(x+29.+shift,iy+21),i-2,text_ink)
		label(HEAD if main or selected else KR,HOME_LABELS[i],x+70.+shift,iy+31.,26 if main else 22,text_ink)
		hit(Rect2(x-6,iy-7,rw+39,51 if main else 47),i)
		if i==6:
			segment(Vector2(x,iy+56.),Vector2(x+rw-2.,iy+56.),STROKE,1.1)
	label(KR,HOME_INFO[focus],x,h-74.,18,PARCHMENT)
	var b:=w-87.
	shadow=true
	label(MONO,"S–08   /   KESTREL",b,h-100.,18,PARCHMENT,RIGHT,324.)
	label(KR,"케프리  ·  여명 분지",b,h-65.,18,Color(PARCHMENT,.93),RIGHT,310.)
	segment(Vector2(b+17.,h-115),Vector2(b+17.,h-64.),ACCENT,2.4)
	shadow=false

func _menu_icon(c: Vector2,index: int,ink: Color) -> void:
	if index==5:
		arc(c,6.85,ink,1.66)
		arc(c,2.,ink,1.22)
		for i in 8:
			var v:=Vector2.from_angle(i*PI/4.)
			segment(c+v*6.7,c+v*10.,ink,2.)
	elif index==6:
		border_box(c.x-11,c.y-7.,22.,14.,ink,1.52)
		for x in range(-2,3):
			box(c.x+x*3.6-.7,c.y-4.,1.58,1.61,ink)
		segment(c+Vector2(-6,3),c+Vector2(6,3),ink,1.4)
	else:
		arc(c,8.43,ink,1.78,-1.04,4.18)
		segment(c+Vector2.UP*11.,c+Vector2.UP,ink,1.8)

func _pause() -> void:
	gradient(Rect2(0,0,w,h),Color(BLACK,.96),Color(BLACK,.25))
	var x:=w*.083
	var y:=h*.16
	spaced(MONO,"S–08   /   FLIGHT HOLD",Vector2(x,y),16,2.,ACCENT)
	label(HEAD,"일시 정지",x-3,y+78,57)
	label(KR,Session.MODES[s.mode]+"    ·    "+clock_string(s.time)+"    ·    "+Planet.NAMES[s.world.closest_site(s.f.pos)],x,y+126,21,DISCREET)
	for i in PAUSE_LABELS.size():
		var rect:=Rect2(x,y+175+i*60.+(15 if i>4 else 0),394,57.)
		_item_back(rect,focus==i)
		label(HEAD,PAUSE_LABELS[i],x+23.,rect.position.y+37,23,PEACH if i==focus else PARCHMENT)
		if i==focus:
			_row_arrow(Vector2(rect.end.x-24,rect.position.y+28),1,PEACH)
		hit(rect,i)
	keycap(x,h-57,"B" if pad_used else "ESC","비행 계속")

func _result() -> void:
	var victory:=s.victory
	var ink:=ACCENT if victory else RED
	gradient(Rect2(0,0,w,h),Color(BLACK,.91),Color(BLACK,.42))
	var x:=w*.086
	var y:=h*.243
	var title: String="임무 완료" if victory else "기체 파괴"
	if victory and s.mode==Session.TRAINING:
		title="비행 훈련 수료"
	elif victory and s.mode==Session.SCHOOL:
		title="기동 훈련 수료"
	elif victory and s.mode==Session.SURVIVAL:
		title="협곡 탈출 성공"
	elif victory and s.mode==Session.COMBAT:
		title="공역 확보"
	spaced(MONO,"S–08  /  FLIGHT LOG",Vector2(x,y),17,3.,ink)
	label(HEAD,title,x-4.,y+88.,58,PARCHMENT)
	label(HEAD,Session.MODES[s.mode]+"   ·   "+("목표 달성" if victory else (s.f.last_cause if s.f.last_cause!="" else "원인 미상")),x,y+142.,24,ink)
	segment(Vector2(x,y+181),Vector2(x+660,y+181),STROKE)
	var names:=["비행 시간","비행 거리","최고 속도","점수"]
	var values: Array=[clock_string(s.time),"%.1f km"%(s.total_distance*.001),"%d km/h"%roundi(s.course.peak_speed*3.6),str(s.score)]
	if s.school:
		names[1]="최대 하중"
		values[1]="%.1f G"%s.school.peak_g
	for i in names.size():
		label(KR,names[i],x+i*166,y+228.,17,DISCREET)
		label(NUM,values[i],x+i*166,y+275.,35,PARCHMENT)
	# Airframe condition at the end of the flight, one cell per part.
	segment(Vector2(x,y+312),Vector2(x+660,y+312),STROKE)
	label(KR,"기체 부위 상태",x,y+340.,17,DISCREET)
	var parts:=PackedFloat64Array()
	for component in s.f.PARTS.size(): parts.append(s.f.component_health(component))
	var cell := 660./parts.size()
	for i in parts.size():
		var left := roundi(parts[i]*100.)
		var tone := PARCHMENT if left>=70 else (Color("e0a45a") if left>=35 else RED)
		label(KR,s.f.PARTS[i],x+i*cell,y+372.,15,DISCREET)
		label(NUM,"%d%%"%left,x+i*cell,y+401.,22,tone)
	for i in 2:
		_button(x+i*262.,y+438.,246.,61.,"다시 시작" if i==0 else "메인 메뉴",focus==i,"select",i)

func _confirm() -> void:
	box(0,0,w,h,Color(BLACK,.72))
	var x:=mid.x-303
	var y:=mid.y-156
	cut(x,y,606,312,SOLID,16)
	box(x,y,606-16,3,ACCENT)
	label(HEAD,"게임을 종료할까요?",mid.x,y+92,32,PARCHMENT,MID,551.)
	label(KR,"비행 기록과 설정은 이 PC에 저장됩니다.",mid.x,y+145,19,DISCREET,MID,561.)
	for i in 2:
		_button(x+54+257.*i,y+204,238,56,"취소" if i==0 else "종료",i==focus,"select",i)
