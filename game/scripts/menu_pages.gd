extends "res://scripts/menu_base.gd"

const Course = preload("res://scripts/course.gd")
const BASE_NAV := ["여명 분지","황토 절벽","동쪽 고원","남동쪽 사구","남서쪽 관문","북쪽 수로","폐광 능선","남부 저지대"]
const MANUAL := [
	["이륙과 정지","날개를 펼친 뒤 상승을 누르세요. 상승을 놓으면 관성으로 더 솟은 다음 고도가 안정됩니다. 호버 보조는 수평 이동을 줄입니다."],
	["경사 선회와 곡예","마우스는 기수, 좌우 기울이기는 뱅크를 제어합니다. 곡예 키를 누르면 롤과 피치 제한이 풀립니다. 최대 출력은 따로 씁니다. 기동 훈련에서 연습하세요."],
	["날개와 급강하","위아래 날개가 모이고 벌어지며 호버와 순항 사이에서 구동축이 기울어집니다. 날개를 접으면 양력이 사라집니다. 다시 펴고 기수를 수평으로 맞추세요."],
	["착륙과 정비","평지 위에서 속도를 낮춰 기어를 내리고 가속 없이 하강하세요. 고도 유지가 켜져 있으면 자동 감속합니다. 착륙장에서 1.5초간 정지한 뒤 정비 키로 격납고를 여세요."],
	["조종석과 카메라","추적, 조종석, 자유 관찰, 시네마틱, 측면, 하부 순으로 전환됩니다. 자유 관찰에서는 마우스로 궤도를 바꾸고 휠로 거리를 조절합니다."],
	["항법과 구조","자유 비행 지도에서 기지를 고르고 구조를 수락하세요. 신호 위 9~24 m에서 5초간 호버링한 뒤 같은 기지에 착륙합니다."]]
const TACTICS := [
	["표적 선택","표적을 선택해 기수 앞에 유지하면 원이 차오릅니다. 엄폐한 표적은 추적할 수 없습니다. 청록색 작은 원은 기관포 예상 조준점입니다."],
	["주 무장","기수 기관포는 좌우 교대로 발사합니다. 정비 격납고에서 표준탄과 중탄을 바꿀 수 있습니다. 기관포를 모두 떼면 장착된 레이저가 주 무장이 됩니다."],
	["보조 무장","전환 키로 보조 무장을 고르세요. 내부 무장은 한 번 누르면 문이 열리고 발사됩니다. 유도탄은 표적 추적이 필요하며 폭탄은 기체 속도를 이어받습니다."],
	["위협 대응","유도탄이 접근하면 플레어를 방출하세요. 실드는 한 번 눌러 요청합니다. 대기속도 108 m/s를 넘으면 차단되고 84 m/s 아래에서 복원됩니다. 느린 물체는 통과합니다."],
	["공역 확보","적 3개 편대와 지상 방어탑을 제거합니다. 편대를 격파할 때마다 수리와 일부 보급을 받습니다. 가까운 기지에 내려 정비할 수도 있습니다."],
	["생존 항로","폭풍 속에서 고리 10개를 순서대로 통과합니다. 실드는 침식 피해를 막아 주고, 고리는 내구도와 에너지를 회복시킵니다. 잠행종의 이동 경로를 피하세요."]]

func _guide() -> void:
	_header("조작법","PILOT HANDBOOK")
	_tabs(GUIDE_TABS,157,82,w-78)
	match tab:
		0:_bindings()
		1:_gamepad()
		2,3:_manual()
	var x:=keycap(82,h-42.,"LB RB" if pad_used else "Tab","다음 페이지")
	if tab==0:
		keycap(x,h-42.,"A" if pad_used else "Enter","키 변경")
		_button(w-345.,h-76.,265.,51.,"기본 키 복원",focus==key_order.size(),"reset_keys",key_order.size())
	else:
		_button(w-279.,h-76.,199.,51.,"돌아가기",false,"back")
	if not waiting.is_empty():
		box(0.,0.,w,h,Color(BLACK,.84))
		cut(mid.x-370.,mid.y-132.,740.,264.,SOLID)
		label(HEAD,"입력 대기    /    "+Profile.LABELS[waiting],mid.x,mid.y-49,29,PEACH,MID,682.)
		label(KR,"키보드 키 또는 마우스 버튼을 누르세요.",mid.x,mid.y+8,20,PARCHMENT,MID,641.)
		label(KR,"겹치는 키는 서로 바뀝니다.  Esc 로 취소합니다.",mid.x,mid.y+62,17,DISCREET,MID,674.)

func _bindings() -> void:
	var count:=ceili(key_order.size()/3.)
	var rw:=(w-230.)/3.
	var step:=minf(43.2,(h-382.)/count)
	for i in key_order.size():
		var row:=i%count
		var col:=floori(float(i)/count)
		var key: String=key_order[i]
		var start:=82.+(rw+33)*col
		var rect:=Rect2(start,246.+step*row,rw,step-1.)
		var y:=rect.position.y+step*.5+6.2
		var ink:=PEACH if i==focus else PARCHMENT
		_item_back(rect,i==focus)
		label(KR,Profile.LABELS[key],start+14,y,18,ink)
		label(HEAD,profile.key_label(key),rect.end.x-16,y,18,ink,RIGHT,rw*.44)
		hit(rect,i)
	var hint:="마우스  기수 조종    ·    %s + %s / %s  연속 롤    ·    %s + %s / %s  피치 회전    ·    Esc  일시 정지"%[profile.key_label("free_roll"),profile.key_label("bank_l"),profile.key_label("bank_r"),profile.key_label("free_roll"),profile.key_label("pitch_u"),profile.key_label("pitch_d")]
	label(KR,hint,84,h-106.,17,DISCREET)

func _gamepad() -> void:
	var pad:=Input.get_connected_joypads()
	var name_tag: String = Input.get_joy_name(pad[0]) if not pad.is_empty() else "연결된 게임패드 없음"
	label(HEAD,name_tag,84,274,22,PEACH)
	label(KR,"Xbox 기준 버튼 표기",w-84,274,18,DISCREET,RIGHT,330.)
	for i in InputProfile.PAD_GUIDE.size():
		var item: Array=InputProfile.PAD_GUIDE[i]
		var col:=floori(i/5.)
		var rect:=Rect2(82.+col*(w*.5-57),310+(i%5)*76,w*.5-107,73.)
		_item_back(rect,false)
		label(HEAD,item[0],rect.position.x+7.,rect.position.y+43.,20,PARCHMENT)
		label(KR,item[1],rect.end.x-11.,rect.position.y+43.,20,ICE,RIGHT,rect.size.x*.62)
	label(KR,"LS를 누른 채 왼쪽 스틱으로 롤, RT / LT로 피치 회전   ·   메뉴에서 A 선택, B 뒤로 가기",83,h-129.,19,DISCREET)

func _manual() -> void:
	var entries: Array=MANUAL if tab==2 else TACTICS
	for j in entries.size():
		var col:=j%2
		var row:=floori(j/2.)
		var x:=83.+col*(w*.5-49.)
		var y:=279.+row*176.
		var width:=w*.5-151.
		var item: Array=entries[j]
		label(MONO,"%02d"%(j+1),x,y,19,ACCENT)
		label(HEAD,item[0],x+49.,y,23,PARCHMENT)
		draw_multiline_string(KR,Vector2(x,y+45),item[1],LEFT,width,19,-1,DISCREET)
		segment(Vector2(x,y+131),Vector2(x+width,y+131),STROKE,1.)

func _project(point: Vector2,offset: Vector2, side: float) -> Vector2:
	var norm:=point/Planet.LENGTH+Vector2.ONE*.5
	return offset+norm*side

func _rescue_info(corner:Vector2,side:float,current:Vector2) -> void:
	var job:=s.rescue
	var idx:=job.site if job.active else focus
	var point:=Session.Rescue.SIGNALS[idx]
	var station:=_project(Planet.SITES[idx],corner,side)
	var pod:=_project(point,corner,side)
	var accent:=ICE if job.active else PEACH
	if job.active: draw_dashed_line(current,station if job.aboard else pod,accent,1.9,6.,true,true)
	draw_dashed_line(station,pod,Color(accent,.69),1.6,4.,true,true)
	if not job.aboard:
		draw_circle(pod,11.,INK)
		arc(pod,11.,accent,1.7)
		for axis in [Vector2.RIGHT,Vector2.DOWN]:
			segment(pod-axis*6.,pod+axis*6.,accent,2.7)
	var code:="RB" if pad_used else ("F6" if profile.bindings.map==KEY_R else "R")
	var action:="구조 수락" if not job.active else ("귀환 안내" if job.aboard else "임무 취소")
	var best:int=profile.data["rescue_%d"%idx]
	var record:="최고 %.1f초"%(best*.001) if best>0 else "구조 %d회"%profile.data.rescues
	var line:String="구조 신호   /   "+Planet.NAMES[idx]+"   ·   "+Session.Rescue.CREW[idx]
	if job.active: line=("탑승 완료   /   " if job.aboard else "구조 중   /   ")+Planet.NAMES[idx]+"   ·   "+clock_string(job.elapsed)
	var x:=maxf(366.,w*.31)
	var width:=w-464.-x
	label(HEAD,line,x,64.,21,accent,LEFT,width)
	var distance:=Planet.SITES[idx].distance_to(point)
	label(KR,"편도 %.2f km   ·   최고 해발 %d m   ·   %s"%[distance*.001,ceili(job.sectors[idx]),record],x,102.,17,DISCREET,LEFT,width)
	_button(w-433.,46.,199.,47.,code+"    "+action,false,"rescue")

func _map() -> void:
	_header("항법 지도","KHEPRI   /   SECTOR 08")
	var side:=minf(h-229.,w*.496)
	var corner:=Vector2(82.,168.)
	draw_texture_rect(chart,Rect2(corner,Vector2.ONE*side),false)
	for j in 9:
		var p:=corner+Vector2.ONE*(j*side/8.)
		var ink:=Color(PARCHMENT,.16) if j!=4 else Color(PARCHMENT,.33)
		segment(Vector2(p.x,corner.y),Vector2(p.x,corner.y+side),ink,1.)
		segment(Vector2(corner.x,p.y),Vector2(corner.x+side,p.y),ink,1.)
	corners(corner+Vector2.ONE*side*.5,Vector2.ONE*side,22.,PARCHMENT,1.71)
	var current:=_project(Vector2(s.f.pos.x,s.f.pos.z),corner,side)
	var dest:=_project(Planet.SITES[focus],corner,side)
	draw_dashed_line(current,dest,PEACH,1.97,8.,true,true)
	if s.mode==Session.SURVIVAL:
		var route:=PackedVector2Array()
		for point in Course.ROUTE:
			route.append(_project(Vector2(point.x,point.z),corner,side))
		draw_polyline(route,ICE,2.,true)
		if s.phase<10:
			arc(route[s.phase],8.,ICE,2.5)
	if s.battle!=null:
		for e in s.battle.targets:
			var point:=_project(Vector2(e.pos.x,e.pos.z),corner,side)
			diamond(point,4.7,RED,1.84)
	if s.worm and s.worm.active:
		var at:=_project(Vector2(s.worm.head_pos.x,s.worm.head_pos.z),corner,side)
		arc(at,13.+sin(play_time*4)*5.,RED,1.8)
	for j in Planet.SITES.size():
		var pos:=_project(Planet.SITES[j],corner,side)
		var active:=j==focus
		var ink:=ACCENT if active else PARCHMENT
		draw_circle(pos,9.,INK)
		diamond(pos,8.,ink,2.)
		if active:
			arc(pos,14.+sin(play_time*3.)*2.,ink,1.4)
		label(MONO,"%02d"%(j+1),pos.x+15.,pos.y-7,17,ink,LEFT,0,2)
		hit(Rect2(pos-Vector2.ONE*17.,Vector2.ONE*34.),j,"poi")
	if s.mode==Session.FREE: _rescue_info(corner,side,current)
	arrow(current,Vector2.UP.rotated(s.f.yaw),14.,ICE)
	arc(current,16.,Color(ICE,.59),1.3)
	var nw:=corner+Vector2(32,40)
	label(MONO,"N",nw.x,nw.y-9,17,PARCHMENT,MID,36.)
	arrow(nw+Vector2.DOWN*14.,Vector2.UP,11.,PARCHMENT)
	var bottom:=corner+Vector2(25.,side-21.)
	segment(bottom,bottom+Vector2.RIGHT*(3000./Planet.LENGTH)*side,PARCHMENT,3.)
	label(MONO,"3 km",bottom.x,bottom.y-10,14,PARCHMENT)
	var x:=corner.x+side+64.
	var width:=w-83.-x
	label(HEAD,"착륙 지점",x,197.,24,PARCHMENT)
	label(MONO,"%02d / %02d"%[focus+1,Planet.SITES.size()],x+width,195.,17,PEACH,RIGHT,156.)
	var t:=minf((side-167.)/8.,65.)
	for i in Planet.SITES.size():
		var at:=s.world.site_pos(i)
		var selected:=i==focus
		var ink:=PEACH if selected else PARCHMENT
		var rect:=Rect2(x,216.+t*i,width,t-2)
		var y:=rect.position.y+t*.5+7.
		_item_back(rect,selected)
		label(MONO,"%02d"%(i+1),x+16,y,16,ink)
		label(HEAD,Planet.NAMES[i],x+70.,y,20,ink)
		if s.mode==Session.FREE and s.profile.data.sectors & (1<<i):
			label(KR,"구조 완료",x+width*.56,y,15,PEACH,MID,122.)
		elif s.profile.data.sites & (1<<i):
			label(KR,"탐사 완료",x+width*.56,y,15,ICE,MID,122.)
		label(MONO,distance_string(at.distance_to(s.f.pos)),rect.end.x-21.,y,18,ink,RIGHT,160.)
		hit(rect,i,"poi")
	var y:=corner.y+side-76
	var elevation:=s.world.site_pos(focus).y
	label(KR,"%s   ·   해발 %d m"%[BASE_NAV[focus],roundi(elevation)],x,y-13,17,DISCREET)
	_button(x,y+7.,width*.49,54.,"목표 지정",true,"select_site")
	if landing_available:
		_button(x+width*.51,y+7.,width*.49,54.,"착륙장으로 이동",false,"travel")
	else:
		_button(x+width*.51,y+7.,width*.49,54.,"목표 해제",false,"clear")
	var base:=keycap(x,h-23.,"A" if pad_used else "Enter","지정")
	if landing_available:
		base=keycap(base,h-23.,"X" if pad_used else "Space","이동")
	keycap(base,h-23.,"Y" if pad_used else "Del","목표 해제")
