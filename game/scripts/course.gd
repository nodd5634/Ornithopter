extends RefCounted

## Authored gates follow the low channel through the northern escarpment.
const ROUTE: Array[Vector3] = [
	Vector3(0,222,-728),Vector3(-289,214,-1638),Vector3(-874,220,-2364),
	Vector3(-841,241,-2761),Vector3(-501,303,-3039),Vector3(-173,361,-3301),
	Vector3(89,316,-3581),Vector3(327,235,-4033),Vector3(538,221,-4568),
	Vector3(847,217,-5010)]
const LESSONS := 12
const LIMIT := 184.
## Metres past a survival ring where the burrower surfaces.
const WORM_CLEAR := 150.
var start_heading := 0.
var steady := 0.
var stage_time := 0.
var peak_speed := 0.
var timer := LIMIT
var damage := 0.
var last_ring_time := 0.
var route_start := Vector3.ZERO
var ring_radius := 108.
var guide_point := Vector3.ZERO
var start_dist := 1.
var pilot_was_low := false

func init(s) -> void:
	route_start=s.f.pos
	start_heading=s.f.yaw
	if s.mode==s.TRAINING:
		s.notify("S–08  ·  기초 비행 과정",2.)
		_training(s,0.)
	if s.mode==s.SURVIVAL:
		s.f.health=73.
		s.storm=.16
		guide_point=ROUTE[0]
		start_dist=s.f.pos.distance_to(guide_point)
		s.notify("폭풍 속 중계 고리 10개를 통과하세요",4.3)
		_survival(s,0.)

func _advance(s) -> void:
	s.phase+=1
	s.progress=0.
	stage_time=0.
	steady=0.
	s.emit("pass",s.f.pos)
	if s.mode==s.TRAINING:
		s.profile.data.lessons=maxi(s.profile.data.lessons,s.phase)
		if s.phase>=LESSONS:
			s.finished=true
			s.victory=true

func _training(s,dt: float) -> void:
	var f=s.f
	var i: int=s.phase
	var prefix := "%02d / %02d     "%[i+1,LESSONS]
	var pass_stage:=false
	match i:
		0:
			s.objective=prefix+"수직 이륙"
			s.hint="%s 로 지상고 45 m까지 상승하세요"%s.key("up")
			s.progress=clampf(f.height/45.,0,1)
			pass_stage=f.height>=45.
		1:
			s.objective=prefix+"제자리 비행"
			if not f.aid_hover or f.manual:
				s.hint="%s 키로 호버 보조를 켜세요"%s.key("hover")
			else:
				s.hint="조작을 놓고 3초 동안 정지하세요"
			if f.speed<1.4 and absf(f.bank)<.06 and f.height>18. and f.aid_hover and not f.manual:
				steady+=dt
			else:
				steady=maxf(0.,steady-dt*1.5)
			s.progress=steady/3.
			pass_stage=steady>=3.
			start_heading=f.yaw
		2:
			s.objective=prefix+"수평 측면 이동"
			s.hint="%s 또는 %s 로 기울이지 않고 옆으로 이동하세요"%[s.key("left"),s.key("right")]
			s.progress=absf(f.axes.x.dot(f.vel))/4.5
			pass_stage=s.progress>=1. and absf(f.bank)<.11 and absf(s.c.strafe)>.42
		3:
			s.objective=prefix+"기수 선회"
			s.hint="%s 또는 %s 로 기수를 60° 돌리세요"%[s.key("yaw_l"),s.key("yaw_r")]
			s.progress=absf(wrapf(f.yaw-start_heading,-PI,PI))/deg_to_rad(60.)
			pass_stage=s.progress>=1. and not f.on_ground
		4:
			s.objective=prefix+"기수 들기"
			s.hint="마우스를 위로 밀거나 %s 키로 기수를 10° 올리세요"%s.key("pitch_u")
			s.progress=maxf(0.,f.pitch)/deg_to_rad(10.)
			pass_stage=s.progress>=1.
		5:
			s.objective=prefix+"경사 가속"
			s.hint="%s + %s 또는 %s + %s 로 같은 방향의 이동과 롤을 함께 쓰세요"%[s.key("left"),s.key("bank_l"),s.key("right"),s.key("bank_r")]
			s.progress=absf(f.bank)/.42
			pass_stage=s.progress>=1. and s.c.strafe*f.bank>.14
		6:
			s.objective=prefix+"최대 출력 가속"
			s.hint="%s 로 기어를 접고 %s + %s 로 215 km/h까지 가속하세요"%[s.key("gear"),s.key("boost"),s.key("forward")]
			s.progress=clampf(f.vel.dot(f.forward)*3.6/215.,0.,1.)
			pass_stage=s.progress>=1. and f.gear<.1 and f.overdrive
		7:
			s.objective=prefix+"급강하 준비"
			s.hint="%s 로 감속하고  %s 로 200 m까지 상승하세요"%[s.key("brake"),s.key("up")]
			s.progress=f.height/200.
			pass_stage=f.height>=200. and not f.on_ground
		8:
			s.objective=prefix+"날개 접기와 자유낙하"
			s.hint="%s 로 날개를 접고 수직 속도 −14 m/s까지 대기"%s.key("wings")
			s.progress=.51*(1.-f.span)+.49*clampf(-f.vel.y/14.,0,1)
			if f.span<.09 and f.vel.y< -14.:
				pass_stage=true
				s.emit("alert",f.pos)
			elif f.height<101.:
				s.phase=7
				f.wing_target=1.
				s.notify("고도가 낮아 날개를 자동 전개했습니다")
		9:
			s.objective=prefix+"양력 회복"
			s.hint="즉시 %s 로 전개하고  %s 로 감속하세요"%[s.key("wings"),s.key("brake")]
			s.progress=.52*f.span+.48*clampf(1.-absf(f.vel.y)/23.,0.,1.)
			pass_stage=f.span>.97 and absf(f.vel.y)<2.4 and f.height>28.
			if f.height<83. and f.wing_target<.81:
				f.wing_target=1.
				f.set_manual(false)
				f.aid_height=true
				s.phase=7
				s.notify("훈련 안전장치 작동  ·  다시 고도를 확보하세요",3.)
		10:
			s.objective=prefix+"착륙 준비"
			s.hint="평지 위에서 %s 로 멈추고  %s 로 기어를 내리세요"%[s.key("brake"),s.key("gear")]
			s.progress=.55*f.gear+.45*clampf(1.-f.speed/25.,0.,1.)
			pass_stage=f.gear>.98 and f.speed<3.
		11:
			s.objective=prefix+"안전 착륙"
			s.hint="가속 없이 %s 을 길게 눌러 착륙하세요"%s.key("down")
			if f.gear<.8:
				s.hint="%s 로 착륙 장치를 다시 내리세요"%s.key("gear")
			s.progress=clampf(1.-f.height/202.,0.,1.)
			pass_stage=f.on_ground and f.gear>.9 and f.speed<1.1 and s.ground_timer>.76 and f.health>65.
	if pass_stage:
		_advance(s)
		if not s.finished:
			_training(s,0.)
		else:
			s.score=roundi(f.health*10.)

func target_storm(s) -> float:
	var pulse := .5+.5*sin(s.time*.17-1.2)
	return clampf(.174+smoothstep(4.,22.,s.time)*.414+.371*pulse,0.,1.)

func _survival(s,dt: float) -> void:
	timer=maxf(0,timer-dt)
	if timer<=0:
		s.f.hurt(150.,"폭풍 전선에 고립")
		return
	var dist: float=guide_point.distance_to(s.f.pos)
	s.progress=clampf(1.-dist/start_dist,0.,1.)
	var i: int=s.phase
	var clock := "%02d:%02d"%[floori(timer/60.),floori(timer)%60]
	s.objective="협곡 탈출    %02d / %02d     ·     %s"%[i+1,ROUTE.size(),clock]
	var dy: float=guide_point.y-s.f.pos.y
	var steering := "고도 유지" if absf(dy)<46. else (("상승  " if dy>0 else "하강  ")+"%d m"%roundi(absf(dy)))
	s.hint="고리까지  %d m     %s     ·     폭풍 %d%%"%[roundi(dist),steering,roundi(s.storm*100)]
	var severe: float=maxf(0.,s.storm-.45)
	if not s.battle.shield:
		damage+=severe*dt*3.23
		if damage>1.:
			damage-=1.
			s.f.hurt(1.,"폭풍 침식")
			s.f.damage_flash*=.29
	if dist<ring_radius:
		s.score+=roundi(320.+maxf(0,30.-(s.time-last_ring_time))*7.)
		s.f.health=minf(100.,s.f.health+9.)
		s.battle.energy=minf(100.,s.battle.energy+38.)
		s.profile.data.rings+=1
		last_ring_time=s.time
		_advance(s)
		if s.phase>=ROUTE.size():
			s.score+=roundi(timer*7.+s.f.health*6.)
			s.profile.data.survival_best=maxi(s.profile.data.survival_best,s.score)
			s.finished=true
			s.victory=true
		else:
			guide_point=ROUTE[s.phase]
			ring_radius=103. if s.phase<4 else 97.
			start_dist=s.f.pos.distance_to(guide_point)
			s.notify("신호 동기화   ·   내구도 +9    에너지 +38",1.73)
			if s.phase in [1,4,7] and s.worm!=null:
				# Surface past the ring, not in it: the animal is a sight and a threat, never a wall.
				var leg: Vector3=(guide_point-s.f.pos)*Vector3(1,0,1)
				s.worm.wake(s,guide_point+leg.normalized()*WORM_CLEAR)

func tick(s,dt: float) -> void:
	stage_time+=dt
	peak_speed=maxf(peak_speed,s.f.speed)
	if s.mode==s.TRAINING:
		_training(s,dt)
	elif s.mode==s.SURVIVAL:
		_survival(s,dt)
