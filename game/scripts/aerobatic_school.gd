extends RefCounted
## Airborne lessons evaluated from actual attitude, not key taps. No snapping
## to a pose on completion. A retry explicitly restores a safe entry state.
const Flight = preload("res://scripts/flight.gd")
const TITLES := ["S자 회피","한 바퀴 롤","상승 루프","반루프와 반롤"]
var stage_time:=0.
var hold:=0.
var timer:=0.
var part:=0
var accumulated:=0.
var twist:=0.
var entry:=Vector3.FORWARD
var peak_g:=0.
var retries:=0
var checkpoint:=Vector3.ZERO
var checkpoint_heading:=0.
var best_height:=0.
var start_height:=0.
var readout:=""

func begin(s) -> void:
	s.f.vel=s.f.forward*90.
	s.f.engine=.58
	s.f.drive.cruise=1.
	s.f.drive.tilt=0.
	s.f.drive.stroke=.045
	s.f.drive.rate=2.
	s.f.drive.hz.fill(2.)
	_checkpoint(s)
	s.notify("기동 훈련   ·   "+s.key("retry")+"  현재 단계 다시 시작",3.)
	tick(s,0.)

func _checkpoint(s) -> void:
	checkpoint=s.f.pos
	checkpoint_heading=s.f.yaw
	stage_time=0.
	_clear(s)

func _clear(s) -> void:
	part=0
	hold=0.
	accumulated=0.
	twist=0.
	timer=0.
	start_height=s.f.pos.y
	best_height=0.
	entry=s.f.forward
	readout=""

func retry(s) -> void:
	var at:=checkpoint
	var height:=maxf(540.,at.y-s.world.surface(at)-Flight.BELLY)
	s.f=Flight.new()
	s.f.start(s.world,at,height,checkpoint_heading)
	s.apply_assists()
	s.f.vel=s.f.forward*90.
	s.f.drive.cruise=1.
	s.f.drive.tilt=0.
	s.f.drive.stroke=.045
	s.f.drive.rate=2.
	s.f.drive.hz.fill(2.)
	s.c.clear()
	s.warning=""
	s.tip_time=0.
	s.progress=0.
	stage_time=0.
	retries+=1
	_clear(s)
	s.notify("진입 자세 복원   ·   324 km/h",1.6)
	tick(s,0.)

func _pass(s) -> void:
	s.emit("pass",s.f.pos)
	s.phase+=1
	s.progress=0.
	s.score+=roundi(900.+maxf(0.,40.-stage_time)*7.)
	s.profile.data.aerobatics=maxi(s.phase,s.profile.data.aerobatics)
	if s.phase==TITLES.size():
		s.victory=true
		s.finished=true
		s.objective=""
		s.profile.data.acro_best=maxi(s.score,s.profile.data.acro_best)
	else:
		s.notify(TITLES[s.phase-1]+" 성공",1.5)
		_checkpoint(s)

func _prepare(s, speed: float, keys: String) -> bool:
	var f:Flight=s.f
	if f.span<.91 or f.wing_target<.82:
		s.hint=s.key("wings")+"  날개를 완전히 펴세요"
	elif f.height<180.:
		s.hint=s.key("up")+"  지상고 180 m 이상으로 상승"
	elif f.forward.dot(f.vel)<speed:
		s.hint=s.key("forward")+"  "+str(roundi(speed*3.6))+" km/h 이상으로 가속"
	elif f.axes.y.y<.954 or absf(f.omega.z)>.6 or absf(f.omega.x)>.37:
		s.hint="조작을 놓고 수평을 회복하세요"
	else:
		s.hint=keys
		entry=f.forward
		start_height=f.pos.y
		best_height=0.
		return true
	s.progress=0.
	return false

func _s_turn(s,dt: float) -> void:
	var f:Flight=s.f
	var dir:=-1. if part==0 else 1.
	var bank:=rad_to_deg(f.bank)
	var bank_key:String=s.key("bank_l" if part==0 else "bank_r")
	var turn:="왼쪽" if part==0 else "오른쪽"
	s.hint=bank_key+("  "+turn+"으로 45° 기울이기" if part==0 else "  바로 오른쪽으로 45° 이상 반전")
	readout="%s  %02d°"%[turn,roundi(maxf(0.,bank*dir))]
	if part==1:
		timer-=dt
		readout+="   /   %.1f s"%maxf(0.,timer)
		if timer<=0.:
			_clear(s)
			s.notify("반전 시간 초과   ·   왼쪽부터 다시 시작",1.8)
			return
	if bank*dir>44.5 and bank*dir<88. and f.forward.dot(f.vel)>38.:
		hold+=dt
	else:
		hold=0.
	if f.forward.dot(f.vel)<38.:
		s.hint=s.key("forward")+"  140 km/h 이상으로 속도를 높이세요"
	s.progress=.5*part+.5*clampf(bank*dir/45.,0.,1.)
	if hold>=.115:
		if part==0:
			part=1
			hold=0.
			timer=3.2
			s.emit("pass",f.pos)
		else:
			_pass(s)

func _settle(s,dt: float) -> void:
	if s.f.axes.y.y>.949 and absf(s.f.omega.z)<.49 and absf(s.f.omega.x)<.34:
		hold+=dt
	else:
		hold=0.
	s.hint="조작을 놓고 수평을 유지하세요"
	if hold>=.34:
		_pass(s)

func tick(s,dt: float) -> void:
	if s.finished:
		return
	var f:Flight=s.f
	var c=s.c
	peak_g=maxf(peak_g,f.g_load)
	stage_time+=dt
	s.objective="%02d / %02d     %s"%[s.phase+1,TITLES.size(),TITLES[s.phase]]
	var boost:String=s.key("free_roll")
	var bank:String=boost+" + "+s.key("bank_l")+" / "+s.key("bank_r")
	var pull:String=s.key("forward")+" + "+s.key("boost")+" + "+boost+" + "+s.key("pitch_u")
	if s.phase==0:
		_s_turn(s,dt)
		return
	if part==0:
		var prompt:=bank+"   수평에서 한쪽으로 계속 롤" if s.phase==1 else pull+"   유지하며 기수 들기"
		readout="진입 속도   %03d km/h"%roundi(f.vel.dot(f.forward)*3.6)
		var ready:=_prepare(s,49. if s.phase==1 else 69.,prompt)
		if ready and c.acro and ((s.phase==1 and absf(c.bank)>.3) or (s.phase>1 and c.pitch>.49)):
			part=1
			timer=0.
		return
	timer+=dt
	best_height=maxf(best_height,f.pos.y-start_height)
	if part==3:
		_settle(s,dt)
		return
	if timer>32. or f.height<90.:
		_clear(s)
		s.notify("기동 재시도   ·   "+s.key("retry")+"  진입 자세 복원",2.1)
		return
	if s.phase==1:
		accumulated+=f.omega.z*dt
		var degrees:=absf(rad_to_deg(accumulated))
		s.progress=minf(1.,degrees/360.)
		readout="롤   %03d°  /  360°"%roundi(degrees)
		s.hint=bank+"   계속 회전하세요" if degrees<299. else "가속 키와 기울이기를 놓으세요"
		if degrees>313. and f.axes.y.y>.7 and f.forward.dot(entry)>.64:
			part=3
		elif timer>1.1 and not c.acro and f.axes.y.y>.95 and degrees<246.:
			_clear(s)
		return
	if part==1:
		accumulated+=f.omega.x*dt
		var degrees:=rad_to_deg(accumulated)
		var half:bool=s.phase==3
		var target:=180. if half else 360.
		s.progress=clampf(degrees/target,0.,1.)*(.5 if half else 1.)
		readout="피치   %03d°  /  %03d°"%[roundi(degrees),roundi(target)]
		s.hint=pull+"   계속 당기세요"
		if degrees< -19. or degrees>target+61. or (timer>1.6 and not c.acro and degrees<100. and f.axes.y.y>.94):
			_clear(s)
			return
		if half and degrees>135.:
			s.hint=s.key("up")+" 놓고  "+bank+"   반롤로 복귀"
		if half and degrees>153. and f.axes.y.y<-.81 and entry.dot(f.forward)<-.74 and best_height>54.:
			part=2
			timer=0.
		elif not half and degrees>329. and entry.dot(f.forward)>.82 and f.axes.y.y>.78 and best_height>65.:
			part=3
		elif degrees>313. and not half:
			s.hint="당기기를 놓고 수평을 회복하세요"
	elif part==2:
		if absf(c.bank)>.25:
			twist+=f.omega.z*dt
		var degrees:=absf(rad_to_deg(twist))
		s.progress=.5+.5*minf(1.,degrees/175.)
		readout="반롤   %03d°  /  180°"%roundi(degrees)
		s.hint=bank+"   뒤집힌 기체를 바로 세우세요"
		if f.axes.y.y>.72 and entry.dot(f.forward)<-.68 and degrees>80.:
			part=3
		elif timer>4. or entry.dot(f.forward)>.0:
			_clear(s)
			s.notify(s.key("retry")+"  다시 진입   ·   반루프 끝에서 바로 롤",2.1)
