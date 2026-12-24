extends "res://scripts/drawing.gd"

const Session = preload("res://scripts/sortie.gd")
const Rig = preload("res://scripts/rig.gd")
const Flight = preload("res://scripts/flight.gd")
const Planet = preload("res://scripts/planet.gd")
var run: Session
var cam: Rig
var f: Flight
var cyan := ICE
var paper := WHITE
var faint := Color(WHITE,.53)
var aim := Vector2.ZERO
var inside := false
var minimap := Vector2.ZERO
var show_rate := false
var fps := 0.
var frame_ms := 0.
var clock := 0.
var blink := 0.

func init(s: Session, rig: Rig) -> void:
	run=s
	cam=rig

func update(dt: float) -> void:
	clock+=dt
	frame_ms=lerpf(frame_ms,dt*1000.,.047)
	fps=lerpf(fps,1./maxf(.0001,dt),.065)
	queue_redraw()

func _draw() -> void:
	if run==null or not run.hud or not run.active:
		return
	frame(run.profile.options.hud_scale*.01)
	f=run.f
	inside=cam.mode==Rig.PILOT
	var tint: int = run.profile.options.hud_tint
	cyan = [ICE,Color("ffcf80"),Color("e3f3ff")][tint]
	paper = [WHITE,Color("ffeecc"),Color("ecfcff")][tint]
	faint=Color(paper,.58)
	minimap=Vector2(143,h-136)
	blink=.5+.5*sin(clock*8.)
	gradient(Rect2(0,0,w,149),Color(BLACK,.48),Color(BLACK,0),true)
	if not inside:
		gradient(Rect2(0,h-206,w,206),Color(BLACK,.0),Color(BLACK,.61),true)
	if f.damage_flash>.0:
		var tint_amount := f.damage_flash*.6
		for s in [-1,1]:
			gradient(Rect2(0 if s<0 else w,h*.0,-s*w*.43,h),Color(RED,tint_amount),Color(RED,0.))
	shadow=true
	_compass()
	_ident()
	_airframe()
	_sight()
	if not inside:
		_tape(false)
		_tape(true)
		_condition()
		if not _precision(): _radar()
		if run.battle!=null:
			_ordnance()
	elif run.battle!=null:
		_pilot_ordnance()
	if _precision(): _alignment()
	_markers()
	_messages()
	if show_rate:
		label(MONO,"%3d FPS   %4.1f ms"%[roundi(fps),frame_ms],w-44,146,16,paper,RIGHT,245.)
	shadow=false

func _compass() -> void:
	var bearing := fposmod(rad_to_deg(f.yaw),360.)
	var c := mid.x
	var card := ["N","NE","E","SE","S","SW","W","NW"]
	var span := minf(278.,w*.181)
	for i in range(floori(bearing/5.)-11,floori(bearing/5.)+12):
		var value := i*5
		var x := c+(value-bearing)*span/54.
		if absf(x-c)>span or absf(x-c)<43.:
			continue
		var alpha := clampf(1.22-absf(x-c)/span,.19,1.)
		var ink := Color(paper,alpha)
		var major := i%3==0
		segment(Vector2(x,48.),Vector2(x,48.-(12. if major else 6.)),ink,1.45)
		if major:
			var t: String = card[posmod(i/9,8)] if i%9==0 else "%03d"%posmod(value,360)
			label(MONO,t,x,70,15,ink,MID,64.)
	cut(c-39,24,78,37,Color(INK,.71),6.)
	label(MONO,"%03d"%posmod(roundi(bearing),360),c,51,24,paper,MID,72.)
	mark([Vector2(c-6,65),Vector2(c+6,65),Vector2(c,72)],PEACH)
	for side in [-1,1]:
		segment(Vector2(c+side*44.,50),Vector2(c+side*span,50),Color(paper,.39),.85)

func _ident() -> void:
	emblem(Vector2(73,54),43,PEACH)
	label(FACE,"S–08",117,53,23,paper)
	segment(Vector2(193,34),Vector2(193,53),faint)
	label(HEAD,Session.MODES[run.mode],211,53,20,paper)
	var site := run.world.closest_site(f.pos)
	var msg := "%s   /   %s"%( [Planet.NAMES[site],run.time_string()] )
	label(KR,msg,48,89,17,paper)
	if run.rescue.active:
		label(MONO,"SAR   "+clock_string(run.rescue.elapsed),47,125,19,cyan)
		label(HEAD,"해발   %d m"%roundi(f.pos.y),198,125,17,paper)
		var wind:=Vector2(f.wind.x,f.wind.z).rotated(-f.yaw)
		var color:=PEACH if wind.length()>20. else paper
		arc(Vector2(60.,152.),12.,Color(color,.58))
		if wind.length()>.1: arrow(Vector2(60.,152.),wind,9.,color)
		label(HEAD,"바람   %.1f m/s"%wind.length(),84,158,16,color)
	if run.school:
		label(HEAD,run.school.readout,47,134,20,cyan)
		label(KR,run.key("retry")+"  단계 재진입",47,165,16,paper)
	if run.mode in [Session.COMBAT,Session.SURVIVAL]:
		label(NUM,"%06d"%run.score,47,132,36,cyan)
		label(MONO,clock_string(run.time),166,129,18,paper)
		if run.mode==Session.COMBAT:
			label(HEAD,"교전  %d / 3    ·    남은 표적  %d"%[run.battle.wave,run.battle.targets.size()],47,165,18,paper)

func _airframe() -> void:
	var p := Vector2(w-89,59)
	var color := cyan if f.span>.88 else PEACH
	for i in 4:
		var sign_x := -1. if i<2 else 1.
		var deployed:=f.drive.extensions[i]
		var offset := 1. if (i&1)==0 else -1.
		var root := p+Vector2(sign_x*6,offset*3.)
		for tier: float in [-1.,1.]:
			var actual := f.drive.opening(i,f.span,0.,-tier) if run.profile.options.motion_hud else .14
			var angle := .072+actual*.88
			var theta := lerpf(1.39,tier*angle+offset*.12-f.drive.dihedral[i],smoothstep(0.,1.,deployed))
			var dir := Vector2(sign_x*cos(theta),sin(theta))
			var pivot := root+Vector2(0.,tier*5.5)
			var blade:=f.wings.blades[i*2+int(tier>0.)]
			var tint:=color if offset>0. else Color(color,.67)
			if blade.quality<.95: tint=PEACH if blade.quality>.42 else RED
			if not blade.broken:
				segment(pivot,pivot+dir*(40.-2.34*offset)*blade.reach(),tint,2.32)
			else: label(MONO,"×",pivot.x+dir.x*24.,pivot.y+dir.y*24.+6.,19,RED,MID,23.)
			var jam:=(f.drive.seized & (1<<i))!=0
			var blocked:=(f.drive.guarded & (1<<i))!=0
			draw_circle(pivot,3.2 if jam or blocked else 1.8,RED if jam else (PEACH if blocked else paper))
	segment(p+Vector2.UP*15,p+Vector2.DOWN*18,paper,3.5)
	var stage:=run.wing_label()
	if stage=="전개" and not f.on_ground:
		stage="호버" if f.drive.cruise<.22 else ("순항" if f.drive.cruise>.86 else "전환")
	label(HEAD,"날개  "+stage,p.x-66,52,20,paper,RIGHT,210.)
	label(MONO,"%d°  /  %.1f Hz"%[roundi(rad_to_deg(f.drive.tilt)),f.freq] if f.span>.94 else "%d%%  /  %.1f Hz"%[roundi(f.span*100),f.freq],p.x-66,79,15,paper,RIGHT,213.)
	var mode := "수동" if f.manual else ("호버 보조" if f.aid_hover else "관성 비행")
	if run.c.acro:
		mode="곡예 조작"
	var gear_text := "기어 내림" if f.gear>.89 else ("기어 이동" if f.gear>.1 else "기어 올림")
	if f.drive.raised:
		gear_text="익면 보호"
	if f.jammed():
		gear_text="기어 고착"
	label(HEAD,"%s   ·   %s"%[mode,gear_text],w-44,109,16,PEACH if f.manual or run.c.acro or f.jammed() else paper,RIGHT,269.)
	if not inside and run.profile.options.motion_hud and (absf(f.bank)>.13 or run.school or run.c.acro):
		var center:=Vector2(mid.x,180.)
		var needle:=clampf(f.bank,-PI*.5,PI*.5)
		for tick in range(-3,4):
			var a:=tick*PI/9.
			var ray:=Vector2.UP.rotated(a)
			segment(center+ray*56.,center+ray*(63. if tick==0 else 60.),Color(paper,.77),1.6)
		var pin:=Vector2.UP.rotated(needle)
		mark([center+pin*54.,center+pin*45.+pin.orthogonal()*4.,center+pin*45.-pin.orthogonal()*4.],PEACH)
		var readout:="%.0f°"%absf(rad_to_deg(f.bank))
		if absf(f.forward.y)>.992:
			readout="수직"
		label(MONO,readout,mid.x,171,16,paper,MID,90.)

func _sight() -> void:
	if cam.mode not in [Rig.CHASE,Rig.PILOT]:
		aim=mid
		return
	var projected := cam.unproject_position(f.pos+f.forward*1050.)/ratio
	if cam.is_position_behind(f.pos+f.forward*1050.):
		return
	aim=projected
	if aim.distance_to(mid)>h*.39:
		return
	var radius := 14. if not cam.augment else 24.
	var color := cyan if run.battle!=null and run.battle.locked else paper
	if not inside and run.profile.options.motion_hud:
		for s in [-1,1]:
			var axis := Vector2(cam.basis.x.dot(f.axes.x),-cam.basis.y.dot(f.axes.x)).normalized()
			var n := Vector2(-axis.y,axis.x)
			var pos := mid+Vector2.UP*23+n*clampf(rad_to_deg(f.pitch)*2.5,-125,125)
			segment(pos+axis*s*107.,pos+axis*s*163.,Color(paper,.58),1.2)
			segment(pos+axis*s*163.,pos+axis*s*163.+n*7.,Color(paper,.68),1.3)
			segment(mid+Vector2(s*171.,-23),mid+Vector2(s*184.,-23),Color(paper,.71),1.45)
	for i in 4:
		var a := float(i)*PI/2.
		var d := Vector2(cos(a),sin(a))
		segment(aim+d*(radius-4.),aim+d*(radius+5.),color,1.9)
		arc(aim,radius,Color(color,.74),1.2,a+.21,a+1.33)
	draw_circle(aim,2.7,Color(BLACK,.5))
	draw_circle(aim,1.75,color)
	if f.speed>13 and not cam.is_position_behind(f.pos+f.vel.normalized()*750.):
		var velocity := cam.unproject_position(f.pos+f.vel.normalized()*750.)/ratio
		if velocity.distance_to(aim)>29. and velocity.distance_to(mid)<h*.39:
			arc(velocity,7.,cyan,1.55)
			for dir in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP]:
				segment(velocity+dir*7.,velocity+dir*14.,cyan)

func _tape(alt: bool) -> void:
	var x := w-151. if alt else 151.
	var y := h*.475
	var dir := -1 if alt else 1
	var value := maxf(f.height,0.) if alt else f.speed*3.6
	var unit := "m" if alt else "km/h"
	var title := "지상고" if alt else "속도"
	for i in range(-5,7):
		var n := floori(value/10.)+i
		var cy := y+(value-n*10.)*2.15
		var fade := clampf(1.14-absf(cy-y)/112.,.0,1.)
		if n<0 or fade<.09 or absf(cy-y)<27.:
			continue
		segment(Vector2(x,cy),Vector2(x-dir*(13 if n%5==0 else 7),cy),Color(paper,.73*fade))
		if n%5==0:
			label(MONO,str(n*10),x-dir*42,cy+5,14,Color(paper,fade),MID,54.)
	var start := Vector2(x,y)
	mark([start+Vector2(dir*4,0),start+Vector2(-dir*10,-24),start+Vector2(-dir*103,-24),start+Vector2(-dir*103,24),start+Vector2(-dir*10,24)],Color(INK,.66))
	segment(Vector2(x,y-111),Vector2(x,y-31),faint,1.)
	segment(Vector2(x,y+31),Vector2(x,y+111),faint,1.)
	label(NUM,"%d"%roundi(value),x-dir*54,y+15,40,paper,MID,98.)
	label(HEAD,title,x-dir*62,y-43,17,paper,MID,90.)
	label(MONO,unit,x-dir*65,y+46,15,paper,MID,80.)
	var readout := ("%+.1f m/s"%f.vel.y) if alt else ("%.1f G"%f.g_load)
	if not alt:
		label(MONO,"TAS %03d"%roundi(f.airspeed*3.6),x-dir*55,y+169,15,cyan,MID,128.)
	label(MONO,readout,x-dir*55,y+143,17,PEACH if alt and f.vel.y< -15. else paper,MID,128.)

func _condition() -> void:
	var x := 277.
	var y := h-109.
	var health := RED if f.health<26. else paper
	label(HEAD,"내구도",x,y,17,health)
	label(MONO,"%03d"%roundi(f.health),x+239,y,18,health,RIGHT,59.)
	meter(x,y+11,239,6,f.health*.01,health,12)
	label(HEAD,"최대 출력" if f.overdrive else ("냉각 중" if f.power_lock else ("엔진" if f.engine_running else "정지")),x,y+53,17,PEACH if f.overdrive else paper)
	if f.overdrive or f.power_lock:
		label(MONO,"PWR %02d%%   TEMP %02d%%"%[roundi(f.charge*100.),roundi(f.heat*100.)],x,y-31.,15,PEACH)
	label(MONO,"%d %%"%roundi(f.engine*100.),x+239,y+53,17,paper,RIGHT,90.)
	meter(x,y+65,239,4,f.engine,PEACH if f.engine>.92 else cyan)
	_parts(Vector2(x+196,y-52))
	if run.battle==null:
		label(HEAD,"풍속",w-227,y,17,paper)
		label(MONO,"%.1f m/s"%f.wind.length(),w-48,y,17,paper,RIGHT,145.)
		label(HEAD,"해발 고도",w-227,y+45,17,paper)
		label(MONO,"%d m"%roundi(f.pos.y),w-48,y+45,17,paper,RIGHT,122.)

func _part_ink(i: int) -> Color:
	var v: float = f.component_health(i)
	if v<.35:
		return Color(RED,.55+.45*blink)
	return PEACH if v<.7 else Color(paper,.7)

## Top-down damage schematic, nose up. Shown only once something is hurt.
func _parts(c: Vector2) -> void:
	if f.worst_part(.98)<0:
		return
	for blade in f.wings.blades:
		var sign_x := -1. if blade.id<4 else 1.
		var front := -1. if (blade.id&2)==0 else 1.
		var dy := front*9.+(-3. if (blade.id&1)==0 else 3.)
		var base := c+Vector2(sign_x*7.,dy)
		var axis := Vector2(sign_x*29.,front*5.)
		var level := minf(blade.health,minf(blade.hinge,blade.motor))
		var ink := Color(RED,.65+.35*blink) if level<.35 else (PEACH if level<.95 else Color(paper,.72))
		if blade.broken:
			draw_line(base,base+axis*.39,RED,2.5,true)
			draw_line(base+axis*.67,base+axis,Color(RED,.46),2.5,true)
		else:
			draw_line(base,base+axis*blade.reach(),ink,2.5,true)
	draw_rect(Rect2(c+Vector2(-5,-24),Vector2(10,38)),_part_ink(Flight.HULL))
	draw_line(c+Vector2(0,14),c+Vector2(0,30),_part_ink(Flight.TAIL),3.)
	draw_line(c+Vector2(-9,32),c+Vector2(9,32),_part_ink(Flight.TAIL),3.)
	draw_circle(c+Vector2(-9,-2),2.6,_part_ink(Flight.GEAR))
	draw_circle(c+Vector2(9,-2),2.6,_part_ink(Flight.GEAR))

func _radar() -> void:
	var p := minimap
	draw_circle(p,92.,Color(INK,.42))
	arc(p,91.,Color(paper,.68))
	arc(p,47.,Color(paper,.24),1.1)
	for i in 32:
		var dir := Vector2.from_angle(i*PI/16.)
		segment(p+dir*91,p+dir*(82. if i%4==0 else 87.),Color(paper,.68),1.1)
	var north := Vector2.UP.rotated(-f.yaw)
	label(MONO,"N",p.x+north.x*104,p.y+north.y*104+5,15,PEACH,MID,21.)
	arrow(p,Vector2.UP,10.,paper)
	for dir in [-1,1]:
		segment(p+Vector2(dir*6,-8),p+Vector2(dir*50,-72),Color(paper,.22),1.)
	for i in Planet.SITES.size():
		var v := Planet.SITES[i]-Vector2(f.pos.x,f.pos.z)
		var chosen := run.show_nav and i==run.nav
		if v.length()>1700. and not chosen:
			continue
		if v.length()<125 and not chosen:
			continue
		var at := p+(v.rotated(-f.yaw)*.048).limit_length(79)
		diamond(at,6.,cyan if chosen else paper)
	if run.battle!=null:
		for enemy in run.battle.targets:
			var rel: Vector3=enemy.pos-f.pos
			var vec := Vector2(rel.x,rel.z).rotated(-f.yaw)
			var mark_at := p+(vec*.048).limit_length(80.)
			if enemy.air:
				arrow(mark_at,vec,6.,RED)
			else:
				box(mark_at.x-3.6,mark_at.y-3.6,7.2,7.2,RED)
			if enemy==run.battle.focus:
				arc(mark_at,9.,PEACH,1.6)

func _precision() -> bool:
	var job:=run.rescue
	if f.on_ground or f.dead: return false
	if job.active:
		return job.offset(f).length()<125. and job.altitude(f)<210.
	if run.mode not in [Session.FREE,Session.TRAINING,Session.LAB,Session.CINEMA]: return false
	if f.gear<.65 and not f.jammed(): return false
	return f.height<95. and f.speed<45. and f.pos.distance_to(run.world.site_pos(run.world.closest_site(f.pos)))<107.

func _alignment() -> void:
	var job:=run.rescue
	var pickup:=job.active and not job.aboard
	var destination:=job.target() if job.active else run.world.site_pos(run.world.closest_site(f.pos))
	var off:=job.offset(f) if job.active else Vector2(destination.x-f.pos.x,destination.z-f.pos.z)
	var delta:=off.rotated(-f.yaw)
	var speed:=Vector2(f.vel.x,f.vel.z).rotated(-f.yaw)
	var alt:=f.pos.y-destination.y if pickup else f.height
	var okay:=job.online if pickup else (f.gear>.95 and speed.length()<4. and f.vel.y> -3. and off.length()<22.)
	var tolerance:=Session.Rescue.HOVER_RADIUS if pickup else Planet.PAD_RADIUS-3.
	var ink:=cyan if okay else PEACH
	var center:=Vector2(142.,h*.39) if inside else minimap
	var radius:=72.
	var zoom:=radius/maxf(tolerance*1.62,off.length()+tolerance*.6)
	draw_circle(center,radius+2.,Color(INK,.72))
	arc(center,radius,Color(paper,.74),1.5)
	for i in 4:
		var d:=Vector2.from_angle(i*PI*.5)
		segment(center+d*radius,center+d*12.,Color(paper,.38),1.)
	var point:=center+delta*zoom
	var goal:=minf(tolerance*zoom,radius+1.-point.distance_to(center))
	draw_circle(point,goal,Color(ink,.1))
	arc(point,goal,ink,1.9)
	if off.length()>.9: diamond(point,4.,ink,1.6)
	# From the pilot's origin to the predicted position 1.5 seconds ahead.
	var trend:=(speed*1.5*zoom).limit_length(radius-6.)
	if trend.length()>3.:
		segment(center,center+trend,paper,1.9)
		draw_circle(center+trend,3.,paper)
	arrow(center,Vector2.UP,8.,paper)
	label(HEAD,"윈치 정렬" if pickup else "착륙 유도",center.x,center.y-86.,18,ink,MID,204.)
	label(MONO,"%2.1f m   /   %+.1f m/s"%[off.length(),f.vel.y],center.x,center.y+94,15,paper,MID,232.)
	if pickup:
		var guide:=center+Vector2(91.,0.)
		segment(guide+Vector2.UP*radius,guide+Vector2.DOWN*radius,Color(INK,.72),6.)
		segment(guide+Vector2.UP*36.,guide+Vector2.DOWN*31.5,cyan,5.)
		var y:=clampf(72.-alt*4.5,-72.,72.)
		arrow(guide+Vector2(6.,y),Vector2.LEFT,7.,ink)
		label(MONO,"%.0f m"%alt,guide.x+17.,guide.y+y+5.,16,ink)

func _markers() -> void:
	if is_finite(run.guard.time) and cam.mode in [Rig.CHASE,Rig.PILOT] and not cam.is_position_behind(run.guard.point):
		var at:=cam.unproject_position(run.guard.point)/ratio
		if Rect2(160,157,w-320,h-321).has_point(at):
			var r:=10.+minf(1.,run.guard.time)*6.
			var danger:=RED if run.guard.time<1.24 else PEACH
			var tint:=Color(danger,.78+.22*blink)
			diamond(at,r,Color(INK,.71),4.)
			diamond(at,r,tint,2.25)
			label(HEAD,"!",at.x,at.y+5.,15,paper,MID,16.)
	if run.rescue.active:
		var job:=run.rescue
		var point:=job.target()+Vector3.UP*1.8
		var distance:=point.distance_to(f.pos)
		if distance>38. and not _precision():
			var title:String=Planet.NAMES[job.site] if job.aboard else "구조 신호"
			world_pin(point,title+"   "+distance_string(distance),cyan,14.)
		elif not cam.is_position_behind(point) and job.offset(f).length()>11.:
			var p:=cam.unproject_position(point)/ratio
			if p.y<h-171.: diamond(p,11.,cyan,2.)
	if run.show_nav and not _precision() and not (run.rescue.active and run.rescue.aboard and run.nav==run.rescue.site):
		var dest := run.destination()+Vector3.UP*5.
		var text: String = Planet.NAMES[run.nav]+"   "+distance_string(f.pos.distance_to(dest))
		world_pin(dest,text,cyan,12.)
	if run.battle!=null:
		_targets()
	if run.worm!=null and run.worm.threat>0.:
		world_pin(run.worm.head_pos,"잠행종",PEACH,13.)
	if run.mode==Session.SURVIVAL and not run.finished:
		world_pin(run.course.guide_point,distance_string(f.pos.distance_to(run.course.guide_point)),cyan,16.)

func _targets() -> void:
	var b := run.battle
	if b.hit_timer>0.: _arrival()
	if b.hit_cross>0 and cam.mode in [Rig.CHASE,Rig.PILOT]:
		for j in 4:
			var dir := Vector2.from_angle(PI*.25+j*PI*.5)
			segment(aim+dir*17.,aim+dir*23.,PEACH,2.54)
	if b.shield:
		var alpha := .19+b.shield_ping*.91
		gradient(Rect2(0,0,w*.2,h),Color(cyan,alpha),Color(cyan,0))
		gradient(Rect2(w,0,-w*.2,h),Color(cyan,alpha),Color(cyan,0))
	for e in b.targets:
		var d := e.pos.distance_to(f.pos)
		var at := cam.unproject_position(e.pos)/ratio
		var selected := b.focus==e
		var tint := RED if e.visible_to_player else Color(paper,.55)
		if e.hit>.01:
			tint=paper
		if selected and b.locked:
			tint=PEACH
		if cam.is_position_behind(e.pos) or not Rect2(166,134,w-332,h-319).has_point(at):
			if selected:
				world_pin(e.pos,distance_string(d),tint,10.)
			continue
		var r := clampf(19.+2600./maxf(d,21.),21.,78.)
		if selected:
			corners(at,Vector2.ONE*r*2.,10.,tint,2.4)
			if b.lock_progress>0.:
				arc(at,r+5.,tint,1.8,-PI*.5,-PI*.5+b.lock_progress*TAU)
			if b.locked and cam.mode in [Rig.CHASE,Rig.PILOT]: _lead(at,b.lead_direction())
			var name_tag := b.contact_label(e)+"   "+distance_string(d)
			label(HEAD,name_tag,at.x,at.y-r-22,16,paper,MID,211.)
			meter(at.x-36,at.y-r-13.,72.,4.,e.hp/e.full,tint)
			var line := "추적 중" if b.locked else ("탐색" if e.visible_to_player else "엄폐")
			label(HEAD,line,at.x,at.y+r+26.,15,tint,MID,120.)
		else:
			diamond(at,11.,Color(INK,.72),3.1)
			diamond(at,11.,tint,2.1)
			label(MONO,distance_string(d),at.x,at.y-20.,14,paper,MID,132.)

func _arrival() -> void:
	var b:=run.battle
	var dir:=Vector2(b.hit_from.dot(f.axes.x),b.hit_from.dot(f.axes.z))
	var axis:=dir.normalized()
	var tone:=Color(cyan if b.hit_blocked else Color("ff9978"),minf(1.,b.hit_timer*3.))
	var pos:=Vector2(w-56,179. if show_rate else 144.)
	if dir.length_squared()>.012:
		arc(pos,10.,Color(paper,.48*tone.a),1.3)
		arrow(pos+axis*14.,axis,8.,tone)
		segment(pos+Vector2.UP*6.,pos+Vector2.DOWN*4.,tone,1.8)
		if cam.mode in [Rig.CHASE,Rig.PILOT] and aim.distance_to(mid)<h*.38:
			var a:=axis.angle()
			arc(aim,81.,Color(INK,.5*tone.a),5.,a-.27,a+.27)
			arc(aim,81.,tone,2.6,a-.27,a+.27)
			arrow(aim+axis*94.,axis,7.,tone)
	else:
		arrow(pos,Vector2.UP if b.hit_from.dot(f.axes.y)>0. else Vector2.DOWN,9.,tone)
	label(HEAD,b.hit_label,pos.x-23.,pos.y+6.,17,tone,RIGHT,217.)

func _lead(target:Vector2,dir:Vector3) -> void:
	if dir.is_zero_approx(): return
	var p:=f.pos+dir*1050.
	if cam.is_position_behind(p): return
	var center:=cam.unproject_position(p)/ratio
	var sep:=center.distance_to(target)
	if sep<10. or not Rect2(166,134,w-332,h-319).has_point(center): return
	var line:=target.direction_to(center)
	if sep>32.:
		draw_dashed_line(target+line*10.,center-line*11.,Color(cyan,.65),1.35,4.,true,true)
	arc(center,6.,Color(INK,.75),3.5)
	arc(center,6.,cyan,1.65)
	draw_circle(center,2.,cyan)

func world_pin(at: Vector3, msg: String, ink: Color, r: float) -> void:
	var p := cam.unproject_position(at)/ratio
	var behind := cam.is_position_behind(at)
	if behind:
		p=mid-(p-mid)
	var extent := Vector2(w*.5-277.,h*.30)
	if run.rescue.active: extent.y=h*(.19 if not inside else .205)
	var norm := (p-mid)/extent
	var lower_arrow:=false
	if norm.length()>1. or behind:
		if norm.length_squared()<.0001:
			norm=Vector2.DOWN
		var unit := norm.normalized()
		p=mid+unit*extent
		lower_arrow=unit.y>.48
		arrow(p,unit,12.,ink)
		p-=unit*25.
	else:
		diamond(p,r+1.,Color(INK,.64),3.)
		diamond(p,r,ink,1.9)
	if not msg.is_empty():
		var y:=p.y+(58. if lower_arrow else 33.)
		if run.rescue.active and inside and y<h*.35: y=maxf(y,259.)
		label(HEAD,msg,p.x,y,15,ink,MID,249.)

func _ordnance() -> void:
	var b=run.battle
	var x := w-321
	var y := h-117
	label(HEAD,b.weapon_name(),x,y,23,paper)
	label(NUM,b.ammo_string(),w-47,y+2,38,paper,RIGHT,138.)
	meter(x,y+15,274,6,b.energy*.01,cyan,14)
	label(KR,"에너지   %d%%"%roundi(b.energy),x,y+47,17,cyan)
	if b.rack.mounted[6]>=0: label(HEAD,"플레어   %02d"%b.flares,w-47,y+47,17,paper,RIGHT,147.)
	if b.secondary()>=0: label(KR,"보조  ·  "+b.secondary_name(),x,y+80,16,paper)
	if b.field.requested or b.field.state in [5,7]:
		label(HEAD,"실드 "+b.field.NAMES[b.field.state],w-47,y+80,15,cyan if b.shield else PEACH,RIGHT,122.)
	if b.rack.bay!=0:
		label(HEAD,"무장실   /   "+b.rack.BAY_NAMES[b.rack.bay],w-47,y-42,16,PEACH,RIGHT,252.)

func _pilot_ordnance() -> void:
	var b:=run.battle
	var t:="%.0f%%"%b.energy
	if b.rack.mounted[6]>=0: t+="   /   FLR "+str(b.flares)
	label(HEAD,b.weapon_name(),w-45,h-138,20,paper,RIGHT,206.)
	label(MONO,t,w-45,h-100,17,cyan,RIGHT,246.)
	label(HEAD,"실드 "+b.field.NAMES[b.field.state],w-45,h-67,17,cyan if b.shield else PEACH,RIGHT,205.)
	label(HEAD,b.secondary_name(),w-45,h-37,16,paper,RIGHT,219.)
	label(MONO,"ENG %d%%  /  TAS %d"%[roundi(f.engine*100.),roundi(f.airspeed*3.6)],43,h-92,16,PEACH if f.overdrive else cyan)

func _parking() -> void:
	var y := 200. if inside else h-157.
	var state := f.recovery
	var key := run.key("service")
	var line := ""
	var sub := ""
	var gauge := -1.
	if state!=Flight.Recovery.IDLE:
		var steps := ["","기체 인양","기어 수동 전개","받침대 회수","안전 하강"]
		line="비상 정비   /   "+str(steps[state])
		sub=key+"  작업 취소" if state in [Flight.Recovery.RAISE,Flight.Recovery.EXTEND] else "지상 작업 중"
		gauge=f.recovery_progress()
	elif run.can_recover():
		line=key+"   비상 정비 요청"
		sub="엔진 정지 후 기체를 들어 올립니다"
	elif run.can_service():
		line=key+"   정비 격납고"
		if f.jammed(): sub="착륙 장치 수리 필요"
		elif not f.engine_running: sub=run.key("motor")+"   엔진 시동"
	elif run.on_pad() and not f.engine_running:
		line="착륙장 정지 확인"
		gauge=run.repair/1.5
	if line.is_empty():
		return
	if not run.objective.is_empty():
		y=246. if inside else h-260.
	var tall := not sub.is_empty()
	var accent := PEACH if f.jammed() else cyan
	cut(mid.x-187,y-29,374,73 if tall else 46,Color(INK,.82),8.)
	label(HEAD,line,mid.x,y,20,accent,MID,346.)
	if tall: label(KR,sub,mid.x,y+29,17,paper,MID,346.)
	if gauge>=0.:
		meter(mid.x-176,y+(40 if tall else 13),352,3,gauge,accent)

func _messages() -> void:
	if f.on_ground and not f.dead and run.rescue.secure<=0.:
		_parking()
	if not run.warning.is_empty():
		var a := .82+.18*blink
		var len := maxf(213.,HEAD.get_string_size(run.warning,LEFT,-1,21).x+73.)
		cut(mid.x-len*.5,97,len,42,Color(.24,.067,.032,.82),8)
		label(HEAD,run.warning,mid.x,126,21,Color(Color("ffcc90"),a),MID,len-16.)
	if not run.objective.is_empty():
		var bottom := h-56 if not inside else (246. if not run.warning.is_empty() else 203.)
		var len := minf(559.,w*.40)
		cut(mid.x-len*.5,bottom-84,len,91,Color(INK,.71))
		label(HEAD,run.objective,mid.x,bottom-48,21,paper,MID,len-32)
		label(KR,run.hint,mid.x,bottom-15,17,paper,MID,len-32)
		meter(mid.x-len*.5+13,bottom+3,len-26,3,run.progress,PEACH)
	if run.tip_time>0 and not run.tip.is_empty() and run.profile.options.subtitles:
		var fade := minf(1.,run.tip_time*2.25)
		var y := h-64. if not inside else h*.53
		if not run.objective.is_empty() and not inside:
			y-=112
		var len := HEAD.get_string_size(run.tip,LEFT,-1,18).x+48.
		cut(mid.x-len*.5,y-30,len,45,Color(INK,.67*fade),7.)
		label(HEAD,run.tip,mid.x,y,18,Color(paper,fade),MID,len)
