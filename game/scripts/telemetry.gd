extends "res://scripts/drawing.gd"

const Session=preload("res://scripts/sortie.gd")
const Flight=preload("res://scripts/flight.gd")
const Controls=preload("res://scripts/controls.gd")
const Rig=preload("res://scripts/rig.gd")
const PANEL:=Color(.025,.062,.077,.84)
var session:Session
var camera:Rig
var selected:=4
var scenario:=0
var ms:=0.
var fps:=0.
var peak:=0.
var timer:=0.

func init(s:Session,cam:Rig) -> void:
	session=s
	camera=cam
	visible=false

func input(e:InputEvent) -> bool:
	if not e is InputEventKey or not e.pressed or e.echo: return false
	var key:=Controls.event_key(e)
	var f:=session.f
	if key in session.profile.bindings.values(): return false
	if key in range(KEY_1,KEY_8+1):
		selected=key-KEY_1
		return true
	if session.mode not in [Session.LAB,Session.FREE,Session.CINEMA]: return false
	match key:
		KEY_DELETE: f.damage_wing(selected,1.)
		KEY_INSERT: f.damage_wing(selected,1.,1)
		KEY_MINUS: f.damage_wing(selected,.25)
		KEY_F7: f.power_limit=1. if f.power_limit<.31 else f.power_limit-.25
		KEY_F8:
			f.repair()
			f.power_limit=1.
			if session.battle: session.battle.replenish()
		KEY_F9:
			scenario=(scenario+1)%5
			f.repair()
			for index in [[],[4],[0,3,4,7],[4,5,6,7],[0,1,2,3,4,5,6,7]][scenario]:
				f.damage_wing(index,1.)
		KEY_HOME,KEY_PAGEUP,KEY_PAGEDOWN:
			var altitude:=maxf(25.,f.height+(100. if key==KEY_PAGEUP else -100.))
			if key==KEY_HOME:
				f.pos=session.world.site_pos(session.spawn)
				f.vel=Vector3.ZERO
				f.omega=Vector3.ZERO
				f.orient(Basis.IDENTITY)
				altitude=620.
			f.height=altitude
			f.pos.y=session.world.surface(f.pos)+Flight.BELLY+f.gear*Flight.STRUT+altitude
			f.hold_y=f.pos.y
			f.on_ground=false
			camera.reset=true
		_: return false
	return true

func update(dt:float) -> void:
	ms=lerpf(ms,dt*1000.,.08)
	fps=lerpf(fps,1./maxf(.00001,dt),.08)
	peak=maxf(peak,dt*1000.)
	timer+=dt
	if timer>=2.:
		peak=dt*1000.
		timer=0.
	queue_redraw()

func _vec(v:Vector3,s:=1.) -> String:
	return "%7.2f %7.2f %7.2f"%[v.x*s,v.y*s,v.z*s]

func _readout(x:float,y:float,title:String,val:String,col:=WHITE) -> void:
	label(HEAD,title,x,y,16,MUTED)
	label(MONO,val,x+397.,y,16,col,RIGHT,288.)

func _draw() -> void:
	frame()
	var f:=session.f
	var a:=f.wings
	var origin:=f.pos+f.axes*f.center
	if not camera.is_position_behind(origin) and camera.mode!=Rig.PILOT:
		var cg:=camera.unproject_position(origin)/ratio
		arc(cg,9.,PEACH,2.5)
		segment(cg-Vector2(13.,0.),cg+Vector2(13.,0.),PEACH)
		segment(cg-Vector2(0.,13.),cg+Vector2(0.,13.),PEACH)
		for b in a.blades:
			var index:=b.id
			var tip:=f.drive.tip(index>>1,1. if index%2==0 else -1.,f.span,f.airspeed,.46 if index%2==0 else .68)
			var base:=f.pos+f.axes*tip
			if camera.is_position_behind(base): continue
			var root:=camera.unproject_position(f.pos+f.axes*b.joint)/ratio
			var start:=camera.unproject_position(base)/ratio
			var target:=base+f.axes*b.force*.00029
			if camera.is_position_behind(target): continue
			var end:=camera.unproject_position(target)/ratio
			var ink:=RED if b.quality<.7 else (PEACH if index==selected else ICE)
			segment(root,start,Color(ink,.55),1.2)
			draw_circle(start,4.,ink)
			if b.force.length()>10. and start.distance_to(end)>4.:
				segment(start,end,Color(INK,.9),5.)
				segment(start,end,ink,2.1)
				arrow(end,end-start,9.,ink)
			shadow=true
			label(MONO,str(index+1),start.x+7,start.y+18,16,ink)
			shadow=false
	cut(32,30,441,361,PANEL)
	label(HEAD,"힘 · 토크    /    기체 좌표계",53,69,21,PEACH)
	_readout(53,105,"목표 kN",_vec(a.target_force,.001))
	_readout(53,133,"실제 kN",_vec(a.delivered,.001),ICE)
	_readout(53,161,"목표 kNm",_vec(a.target_torque,.001))
	_readout(53,189,"실제 kNm",_vec(a.moment,.001),ICE)
	_readout(53,217,"속도 m/s",_vec(f.axes.transposed()*f.vel))
	_readout(53,245,"회전 rad/s",_vec(f.omega))
	_readout(53,273,"회전 오차",_vec(f.target_rate-f.omega),PEACH)
	_readout(53,301,"CG m",_vec(f.center))
	_readout(53,329,"관성 kg·m²","%d   %d   %d"%[f.inertia.x,f.inertia.y,f.inertia.z])
	_readout(53,357,"양력 / 추력 / 항력","%.1f  %.1f  %.1f kN"%[a.sum_lift.y*.001,(f.axes*a.sum_thrust+f.engine_thrust).length()*.001,(f.axes*a.total_drag+f.hull_drag).length()*.001])
	var x:=w-506.
	cut(x,30,475,362,PANEL)
	label(HEAD,"제어 할당",x+23,67,21,PEACH)
	label(MONO,"%.0f FPS  /  %.2f ms"%[fps,ms],w-52,67,17,ICE,RIGHT,260.)
	label(HEAD,"익면        상태         주파수         힘         부하       내구도",x+23,103,16,MUTED)
	for b in a.blades:
		var y:=135.+b.id*32.
		var ink:=RED if b.quality<.72 else (PEACH if b.id==selected else WHITE)
		if b.id==selected: box(x+13,y-22,447.,30.,Color(PEACH,.115))
		label(HEAD,"%d  %s"%( [b.id+1,Flight.WingBank.NAMES[b.id]] ),x+20,y,15,ink)
		var state:String=Flight.WingBank.LABEL[b.state]
		var bit:=1<<(b.id>>1)
		if not b.broken:
			if f.drive.seized&bit:
				state="고착 %d%%"%roundi(100.*b.span)
				ink=RED
			elif f.drive.guarded&bit:
				state="대기 %d%%"%roundi(100.*b.span)
				ink=PEACH
			elif b.span<.99 and b.span>.01:
				state="%d%%"%roundi(100.*b.span)
		label(KR,state,x+93,y,15,ink)
		label(MONO,"%4.1f Hz   %4.1f kN  %3d%%   %3d%%"%[b.rate,b.force.length()*.001,roundi(100*b.allocation),roundi(100*b.quality)],w-54,y,15,ink,RIGHT,310.)
	cut(32,h-179,w-64,148,PANEL)
	var info:="대기속도  %.1f m/s     지상고  %.0f m     출력 한계  %d%%     제어 여유  %.0f%%     질량  %d kg     %s"%[f.airspeed,f.height,f.power_limit*100,maxf(0.,1.-a.peak)*100.,f.mass,f.status()]
	label(HEAD,info,54,h-140,18,ICE)
	label(MONO,"ΔF  %.2f kN    ΔM  %.2f kNm    G  %.2f    MAX  %.2f ms"%[(a.target_force-a.delivered).length()*.001,a.imbalance*.001,f.g_load,peak],w-54,h-140,15,PEACH,RIGHT,601.)
	var text:="1~8  날개 선택     −  손상     Ins  관절 고착     Del  파손     F7  엔진 제한     F8  복원 · 보급     F9  손상 시나리오     Home  위치 초기화     PgUp / PgDn  고도"
	if session.mode not in [Session.FREE,Session.LAB,Session.CINEMA]:
		text="이 모드에서는 계측만 가능합니다. 손상 비행이나 자유 비행에서 시험 조건을 설정하세요."
	label(KR,text,54,h-98,17,WHITE)
	var help:="%s  계측 닫기     %s  상세 진단     %s  날씨     %s  시간     %s  실드"%[session.key("debug"),session.key("status"),session.key("weather"),session.key("hour"),session.key("shield")]
	label(KR,help,54,h-59,16,MUTED)
	var damaged:=[]
	for i in f.parts.size():
		if f.parts[i]<.995: damaged.append("%s %.0f%%"%[Flight.PART_NAMES[i],f.parts[i]*100])
	label(HEAD,"  ·  ".join(damaged),w-54,h-59,16,PEACH,RIGHT,732.)
