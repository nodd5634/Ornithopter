extends "res://scripts/drawing.gd"
## Paused inspection scene. The preview has its own camera, lighting and pose.
## Equipment changes use the same Rack that feeds the flight and combat models.
const Planet=preload("res://scripts/planet.gd")
const Session=preload("res://scripts/sortie.gd")
const Flight=preload("res://scripts/flight.gd")
const Rack=preload("res://scripts/rack.gd")
const Airframe=preload("res://scripts/airframe.gd")
const Controls=preload("res://scripts/controls.gd")
const SOFT:=Color("8fa6aa")
const FADE:=Color(.51,.67,.69,.24)
const CYAN:=Color("73d4cb")
const DARK:=Color("101e24")
const BASE:=Color("081217")
const PANEL:=Color(.083,.143,.165,.82)
const MAP:=[Vector3(1.,.13,3.2),Vector3(-.83,.16,4.33),Vector3(0,.86,.9),Vector3(.62,.67,.1),Vector3(0.,1.34,-3.6),Vector3(1.49,-1.45,1.65),Vector3(1.05,-.7,-4.93),Vector3(.38,-1.21,-.43),Vector3(-1.62,-.59,-1.69),Vector3(1.62,-.59,-1.69),Vector3(0,1.34,.48),Vector3(0.,.54,-2.36),Vector3(0.,1.2,7.6)]
signal dismiss
signal feedback(id:String)
var session:Session
var craft:Airframe
var display:SubViewport
var camera:Camera3D
var inspection:=Rack.new()
var grain:Texture2D
var f:Flight
var loaded:=false
var service:=false
var stores:=false
var lab:=false
var cursor:=0
var component:=0
var yaw:=.6
var pitch:=-.22
var zoom:=1.
var drag:=false
var hits:Array[Dictionary]=[]
var notice:=""
var note_age:=0.
var hover:=-1
var display_area:=Rect2()
var base_mass:=0.
var changed:=false

func init(s:Session,texture:Texture2D) -> void:
	session=s
	grain=texture
	visible=false

func _build() -> void:
	display=SubViewport.new()
	display.size=Vector2i(1460,1100)
	display.transparent_bg=true
	display.own_world_3d=true
	display.msaa_3d=Viewport.MSAA_4X
	display.render_target_update_mode=SubViewport.UPDATE_DISABLED
	add_child(display)
	camera=Camera3D.new()
	camera.fov=36.
	camera.near=.2
	display.add_child(camera)
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("c9e3eb")
	env.ambient_light_energy=.64
	env.tonemap_mode=Environment.TONE_MAPPER_ACES
	camera.environment=env
	for i in 3:
		var lamp:=DirectionalLight3D.new()
		display.add_child(lamp)
		lamp.light_energy=[1.96,1.65,1.24][i]
		lamp.light_color=[Color("ffdfaf"),Color("a6e8ff"),Color("fff5d6")][i]
		lamp.rotation_degrees=[Vector3(-49,-34,0),Vector3(41,151,0),Vector3(22,29,0)][i]
	craft=Airframe.new()
	display.add_child(craft)
	craft.build(grain)
	craft.blur=0.
	craft.metal.set_shader_parameter("solar_power",.86)
	craft.metal.set_shader_parameter("solar_dir",Vector3(.57,.69,-.49))
	loaded=true

func show_panel(at_base:bool,index:=0) -> void:
	if not loaded: _build()
	service=at_base
	stores=service
	lab=session.mode==Session.LAB and not service
	f=session.f
	visible=true
	component=0
	cursor=clampi(index,0,6 if stores else 8+Flight.PART_NAMES.size()-1)
	notice=""
	note_age=0.
	changed=false
	hover=-1
	drag=false
	base_mass=f.mass
	_view_default()
	_refresh()

func _view_default() -> void:
	yaw=.89 if stores else PI+.04
	pitch=-.44 if stores else 1.38
	zoom=1.

func _refresh() -> void:
	if not visible: return
	inspection.mounted=session.battle.rack.mounted.duplicate() if session.battle else Rack.DEFAULT.duplicate()
	if session.battle: inspection.loads=session.battle.rack.loads.duplicate()
	inspection.aperture=1. if (stores or cursor==15) else 0.
	craft.animate(f,0.)
	craft.transform=Transform3D.IDENTITY
	craft.payload.sync(inspection,cursor if stores else -1)
	# Frame the underside in service and the entire span in diagnostics.
	var dist:=(23.8 if stores else 40.)*zoom
	var target:=Vector3(0.,-.4,-.2) if stores else Vector3.ZERO
	camera.look_at_from_position(target+Vector3(cos(pitch)*sin(yaw),sin(pitch),-cos(pitch)*cos(yaw))*dist,target,Vector3.UP)
	display.render_target_update_mode=SubViewport.UPDATE_ONCE
	queue_redraw()

func _process(dt:float) -> void:
	if not visible: return
	if note_age>0.:
		note_age-=dt
		if note_age<=0.: queue_redraw()

func _note(t:String) -> void:
	notice=t
	note_age=2.75
	feedback.emit("accept")
	queue_redraw()

func _quality(i:int) -> float:
	if i>=8: return f.parts[i-8]
	var b:=f.wings.blades[i]
	return minf(b.health,minf(b.hinge,b.motor))

func _name(i:int) -> String:
	return Flight.WingBank.NAMES[i]+" 날개" if i<8 else Flight.PART_NAMES[i-8]

func _condition(q:float) -> String:
	if q<=.001: return "파손"
	if q<.42: return "심각"
	if q<.995: return "손상"
	return "정상"

func _ink(q:float) -> Color:
	return RED if q<.42 else (PEACH if q<.995 else CYAN)

func _choose(i:int) -> void:
	cursor=i
	feedback.emit("ui")
	_refresh()

func _change(direction:int) -> void:
	if stores:
		var fits:=Rack.FITS[cursor] as Array
		var list:=[-1]+fits
		var item:int=session.battle.rack.mounted[cursor]
		_fit(list[posmod(list.find(item)+direction,list.size())])
	elif lab:
		var loss:float=-direction*.25
		if cursor<8:
			f.damage_wing(cursor,loss,component)
		else:
			f.damage_part(cursor-8,loss,"훈련 설정")
		_refresh()
		if f.dead: _close()

func _fit(kind:int) -> void:
	if session.service("loadout",cursor,kind):
		changed=true
		_note(Rack.CODES[cursor]+"   /   "+Rack.label(kind))
		_refresh()

func _close() -> void:
	visible=false
	drag=false
	if changed: session.notify("이번 비행에 적용  ·  다음 출격에는 저장한 구성을 사용합니다",3.)
	dismiss.emit()

func _action(code:String,value:=-1) -> void:
	match code:
		"back": _close()
		"view":
			_view_default()
			_refresh()
		"slot": _choose(value)
		"tab":
			if not service: return
			stores=not stores
			cursor=0
			_view_default()
			_refresh()
		"fit": _fit(value)
		"component":
			component=value
			queue_redraw()
		"minus": _change(-1)
		"plus": _change(1)
		"destroy":
			if not lab: return
			if cursor<8: f.damage_wing(cursor,1.,component)
			else: f.damage_part(cursor-8,1.,"훈련 설정")
			if f.dead: _close()
			else: _refresh()
		"reset":
			if lab:
				f.repair()
				f.power_limit=1.
				_refresh()
		"all","repair","save","supply","ammo":
			if session.service(code,cursor):
				if code=="save": changed=false
				if code=="ammo": changed=true
				_note({"all":"전 부위 복구 및 재보급 완료","repair":"선택 부위 복구 완료","save":"다음 출격에 사용할 구성 저장됨","supply":"탄약 및 에너지 보급 완료","ammo":"기관포 급탄 방식 변경"}[code])
				_refresh()
			else: _note("정비 조건 또는 저장 경로를 확인하세요")

func handle(e:InputEvent) -> void:
	if e is InputEventMouseMotion:
		if drag:
			yaw-=e.relative.x*.009
			pitch=clampf(pitch+e.relative.y*.008,-1.53,1.53)
			_refresh()
		else:
			var i:=_pick(e.position/ratio)
			if i!=hover:
				hover=i
				queue_redraw()
		return
	if e is InputEventMouseButton:
		var i:=_pick(e.position/ratio)
		if e.button_index==MOUSE_BUTTON_LEFT:
			drag=false
			if e.pressed:
				if i>=0: _action(hits[i].code,hits[i].value)
				else: drag=display_area.has_point(e.position/ratio)
		elif e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			zoom=clampf(zoom*(.89 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1.12),.37,1.86)
			_refresh()
		return
	if not e is InputEventKey or not e.pressed or e.echo: return
	var k:=Controls.event_key(e)
	if k in [KEY_ESCAPE,session.profile.bindings.pause] or (not service and k==session.profile.bindings.status):
		_close()
		return
	match k:
		KEY_TAB: _action("tab")
		KEY_UP,KEY_DOWN:
			_choose(posmod(cursor+(1 if k==KEY_DOWN else -1),7 if stores else 8+Flight.PART_NAMES.size()))
		KEY_LEFT,KEY_RIGHT:
			if stores or lab: _change(1 if k==KEY_RIGHT else -1)
			else:
				yaw+=.32 if k==KEY_RIGHT else -.32
				_refresh()
		KEY_1,KEY_2,KEY_3:
			if lab: _action("component",k-KEY_1)
		KEY_DELETE:
			if stores: _fit(Rack.EMPTY)
			elif lab: _action("destroy")
		KEY_HOME:
			_action("reset" if lab else "view")
		KEY_R: _action("all")
		KEY_L: _action("supply")
		KEY_T: _action("ammo")
		KEY_SPACE:
			if lab: _close()
		KEY_ENTER,KEY_KP_ENTER:
			if service: _action("save" if stores else "repair")
			else: _close()

func _pick(pos:Vector2) -> int:
	for i in range(hits.size()-1,-1,-1):
		if hits[i].rect.has_point(pos): return i
	return -1

func _button(rect:Rect2,title:String,action:String,value:=-1,active:=false,danger:=false) -> void:
	var hot:=hits.size()==hover
	var color:=RED if danger else PEACH
	var bg:=Color(color,.19) if active or hot else Color(CYAN,.072)
	draw_rect(rect,bg)
	if active or hot:
		box(rect.position.x,rect.position.y,3.,rect.size.y,color)
	label(HEAD,title,rect.get_center().x,rect.get_center().y+6,17,color if active or hot or danger else WHITE,MID,rect.size.x-12)
	hits.append({"rect":rect,"code":action,"value":value})

func _line_item(x:float,y:float,length:float,title:String,value:String,color:=WHITE) -> void:
	label(KR,title,x,y,17,SOFT)
	label(HEAD,value,x+length,y,17,color,RIGHT,length*.63)

func _draw() -> void:
	if not loaded or not visible: return
	frame()
	hits.clear()
	shadow=false
	box(0,0,w,h,BASE)
	gradient(Rect2(0,0,w,h*.6),Color(.095,.17,.19,.94),Color(DARK,0.),true)
	var left:=47.
	var top:=141.
	var right:=w-393.
	var bottom:=h-116.
	var title:="정비 격납고" if service else ("손상 비행 시험" if lab else "기체 진단")
	emblem(Vector2(left+26,65),48,AMBER)
	label(HEAD,title,left+78,78,35)
	spaced(FACE,"S–08   /   "+("MAINTENANCE" if service else "SYSTEMS"),Vector2(left+78,105),14,3.3,SOFT)
	var subtitle:String=Planet.NAMES[session.world.closest_site(f.pos)] if service else ("손상 설정  ·  비행 일시 정지" if lab else "비행 일시 정지")
	label(HEAD,subtitle,w-244,76,19,ICE,RIGHT,376)
	_button(Rect2(w-206,43,159,51),"Esc   돌아가기","back")
	segment(Vector2(left,122),Vector2(w-left,122),FADE)
	cut(left,top,346,bottom-top,PANEL,12.)
	cut(right,top,346,bottom-top,PANEL,12.)
	var center:=Rect2(407.,top,w-814.,bottom-top)
	_draw_preview(center)
	if stores:
		_store_page(left,right,top)
	else:
		_damage_page(left,right,top)
	segment(Vector2(left,h-94),Vector2(w-left,h-94),FADE)
	var hint:="↑ ↓   부위 선택      ·      드래그   기체 회전      ·      휠   확대      ·      Tab   비행 복귀"
	if service:
		hint="Tab   "+("부품 수리" if stores else "무장 구성")+"      ·      ↑ ↓   선택      ·      "+("← →   구성 변경      ·      Del   탈착      ·      L   보급      ·      Enter   저장" if stores else "Enter   선택 수리")+"      ·      R   전체 정비"
	elif lab:
		hint="↑ ↓   부위 선택      ·      ← →   내구도 ±25%      ·      Del   파손      ·      Home   복원      ·      Space   비행 시작"
	label(KR,hint,left,h-42,17,MUTED)
	if note_age>0.:
		label(HEAD,notice,w-51,h-42,18,ICE,RIGHT,454.)
	elif service and changed:
		label(HEAD,"현재 구성 미저장",w-51,h-42,17,PEACH,RIGHT,300.)

func _draw_preview(area:Rect2) -> void:
	var p:=area.get_center()
	for i in range(-7,8):
		segment(p+Vector2(i*48.,-area.size.y*.42),p+Vector2(i*48.,area.size.y*.42),Color(CYAN,.037),1.)
	for i in range(-5,6):
		segment(p+Vector2(-area.size.x*.45,i*48.),p+Vector2(area.size.x*.45,i*48.),Color(CYAN,.04),1.)
	for r in [121.,234.]:
		arc(p,r,Color(ICE,.128),1.1)
	for i in 64:
		var a:=Vector2.from_angle(i*TAU/64.)
		segment(p+a*234.,p+a*(242. if i%4==0 else 237.),Color(ICE,.25),1.1)
	corners(p,area.size-Vector2(22.,18.),17.,FADE,1.35)
	var scale_by:=minf(area.size.x/1460.,(area.size.y-32.)/1100.)
	display_area=Rect2(p-Vector2(display.size)*scale_by*.5,Vector2(display.size)*scale_by)
	draw_texture_rect(display.get_texture(),display_area,false)
	label(MONO,"S–08    /    KESTREL",area.position.x+31.,area.position.y+38.,16,SOFT)
	_button(Rect2(area.end.x-146,area.position.y+17,118,33),"시점 복원","view")
	shadow=true
	var point:Vector3
	if stores: point=inspection.mount(cursor)
	elif cursor<8:
		var blade:=craft.wings[cursor]
		point=blade.global_transform*Vector3(Flight.WingDrive.side(cursor>>1)*5.,0.,0.)
	else: point=MAP[cursor-8]
	var marker:=display_area.position+camera.unproject_position(point)*scale_by
	var color:=PEACH if stores else _ink(_quality(cursor))
	if area.grow(-12.).has_point(marker):
		arc(marker,14,Color(INK,.96),4.)
		arc(marker,14,color,2.)
		draw_circle(marker,3.,color)
		var side:=-1. if marker.x>p.x else 1.
		var anchor:=marker+Vector2(side*53.,-51. if marker.y>area.position.y+160 else 51.)
		segment(marker+marker.direction_to(anchor)*14.,anchor,color,1.6)
		segment(anchor,anchor+Vector2(side*116.,0.),color,1.6)
		cut(anchor.x-118. if side<0 else anchor.x,anchor.y-31.,118.,30.,Color(INK,.88),5.)
		label(HEAD,Rack.NODES[cursor] if stores else _name(cursor),anchor.x+side*58.,anchor.y-9,16,color,MID,116.)
	shadow=false
	label(KR,"드래그로 회전     /     휠로 확대",p.x,area.end.y-21,16,SOFT,MID,372.)

func _store_page(x:float,r:float,y:float) -> void:
	var rack:=session.battle.rack
	label(HEAD,"장착 위치",x+22,y+40,23)
	label(MONO,"%02d   /   07"%(cursor+1),x+322,y+39,16,PEACH,RIGHT,131.)
	for i in Rack.NODES.size():
		var row:=Rect2(x+12.,y+62.+i*60.,322.,56.)
		var hot:=i==cursor or hits.size()==hover
		if hot:
			draw_rect(row,Color(PEACH,.108))
			box(row.position.x,row.position.y,3.,56.,PEACH)
		var kind:int=rack.mounted[i]
		var has_belt:=kind>=0 and kind!=Rack.LANCE
		var line:=row.get_center().y+(0. if has_belt else 6.)
		label(MONO,Rack.CODES[i],x+26,line,16,PEACH if hot else SOFT)
		label(HEAD,Rack.NODES[i],x+71,line,17)
		label(KR,Rack.label(kind),x+318,line,17,CYAN if kind>=0 else SOFT,RIGHT,147.)
		if has_belt:
			var capacity:int=Rack.CAPACITY[kind]
			var ratio_left:=float(rack.loads[i])/capacity
			var ink:=PEACH if ratio_left<.21 else CYAN
			meter(x+71,line+11,127,3,ratio_left,ink,8)
			label(MONO,"%d / %d"%[rack.loads[i],capacity],x+318,line+19,14,ink,RIGHT,111.)
		hits.append({"rect":row,"code":"slot","value":i})
		segment(Vector2(x+24,row.end.y+1),Vector2(x+319,row.end.y+1),FADE)
	_button(Rect2(x+19,y+498,308,49),"Tab    부품 점검 및 수리","tab")
	_button(Rect2(x+19,y+555,308,57),"R    전체 수리 및 보급","all")
	label(HEAD,"무장 구성",r+22,y+40,23)
	label(MONO,"≤ %d kg"%Rack.LIMITS[cursor],r+320,y+39,17,SOFT,RIGHT,141.)
	var options:Array=Rack.FITS[cursor]+[-1]
	for i in options.size():
		var code:int=options[i]
		var chosen:bool=rack.mounted[cursor]==code
		var item:="탈착" if code<0 else "%s   /   %.1f kg"%[Rack.NAMES[code],rack.module_mass(cursor) if chosen else rack.full_mass(code)]
		_button(Rect2(r+20,y+61+i*43.,306,39),("●   " if chosen else "")+item,"fit",code,chosen)
	_button(Rect2(r+20,y+283,306,40),"T    급탄   /   "+("표준탄" if rack.gun_type==0 else "중탄"),"ammo")
	_line_item(r+25,y+355,295,"기체 총질량","%.1f kg  (%+.1f)"%[f.mass,f.mass-base_mass],PEACH)
	_line_item(r+25,y+387,295,"장비 중량","%.1f kg"%rack.payload_mass)
	_line_item(r+25,y+419,295,"탄약 중량","%.1f kg"%rack.ammunition_mass,CYAN)
	_line_item(r+25,y+451,295,"좌우 무게중심","%+.2f cm"%(f.center.x*100.))
	_line_item(r+25,y+483,295,"항력 변화","+%.1f %%"%((f.parasitic-1.)*100.))
	_line_item(r+25,y+515,295,"전진 추력 / 질량","%.1f m/s²"%(37.5*Flight.MASS*f.parts[0]*f.parts[1]/f.mass),CYAN)
	_button(Rect2(r+20,y+555,306,57),"Enter    출격 구성 저장","save",-1,true)

func _damage_page(x:float,r:float,y:float) -> void:
	label(HEAD,"날개 구동부",x+22,y+39,23)
	label(MONO,"WING  /  08",x+320,y+37,15,SOFT,RIGHT,122)
	label(HEAD,"기체 계통",r+22,y+39,23)
	label(MONO,"BODY  /  %02d"%Flight.PART_NAMES.size(),r+320,y+37,15,SOFT,RIGHT,122)
	for i in 8+Flight.PART_NAMES.size():
		var left:=i<8
		var pos:=x if left else r
		var row:=Rect2(pos+13,y+55.+(i if left else i-8)*(43. if left else 35.),320.,41. if left else 33.)
		var base:=row.get_center().y+5.
		var hot:=i==cursor or hits.size()==hover
		var amount:=_quality(i)
		var ink:=_ink(amount)
		if hot:
			draw_rect(row,Color(PEACH,.122))
			box(row.position.x,row.position.y,3.,row.size.y,PEACH)
		label(HEAD,_name(i),pos+24,base,16,PEACH if hot else WHITE)
		meter(pos+155,base-8,56.,5.,amount,ink,5)
		label(MONO,"%d%%"%roundi(amount*100.),pos+269,base,15,ink,RIGHT,53.)
		label(HEAD,_condition(amount),pos+321,base,15,ink,RIGHT,50.)
		hits.append({"rect":row,"code":"slot","value":i})
	segment(Vector2(x+23,y+411),Vector2(x+320,y+411),FADE)
	label(HEAD,_name(cursor)+"   /   "+_condition(_quality(cursor)),x+23,y+448,19,_ink(_quality(cursor)))
	if cursor<8:
		var b:=f.wings.blades[cursor]
		for j in 3:
			var q:float=[b.health,b.hinge,b.motor][j]
			var title:=" %s  %d%%"%[["익면","관절","모터"][j],roundi(q*100.)]
			_button(Rect2(x+17+j*105,y+464,102,41),title,"component",j,lab and component==j)
	else:
		_line_item(x+22,y+489,300,"계통 내구도","%d %%"%roundi(f.parts[cursor-8]*100.),_ink(_quality(cursor)))
	if lab:
		_button(Rect2(x+17,y+521,96,43),"− 25%","minus")
		_button(Rect2(x+122,y+521,96,43),"+ 25%","plus")
		_button(Rect2(x+227,y+521,102,43),"파손","destroy",-1,false,true)
		_button(Rect2(x+17,y+576,312,43),"Home    초기 상태 복구","reset")
		_button(Rect2(r+19,y+541,307,72),"Space    이 상태로 비행","back",-1,true)
	elif service:
		_button(Rect2(x+17,y+521,311,45),"Enter    선택 부위 수리 · 교체","repair",-1,true)
		_button(Rect2(x+17,y+575,311,45),"L    탄약 및 에너지 보급","supply")
		_button(Rect2(r+19,y+520,307,45),"R    전체 수리 및 보급","all")
		_button(Rect2(r+19,y+575,307,45),"Tab    무장 구성으로","tab")
	else:
		_line_item(x+22,y+540,300,"상태",f.status(),PEACH)
		_line_item(x+22,y+578,300,"기체 질량","%d kg"%f.mass)
		_line_item(r+22,y+551,300,"최대 양력 / 중량","%.2f"%(f.wings.max_lift/(f.mass*Flight.WEIGHT_G)),ICE)
		_line_item(r+22,y+591,300,"가용 제어 여유","%.0f %%"%(maxf(0.,1.-f.wings.peak)*100.))
