extends RefCounted

const Planet = preload("res://scripts/planet.gd")
const Flight = preload("res://scripts/flight.gd")
const Command = preload("res://scripts/command.gd")
const Profile = preload("res://scripts/profile.gd")
const Rescue=preload("res://scripts/rescue.gd")
const Battle = preload("res://scripts/battle.gd")
const Burrow = preload("res://scripts/burrow.gd")
const Course = preload("res://scripts/course.gd")
const FREE := 0
const TRAINING := 1
const COMBAT := 2
const SURVIVAL := 3
const CINEMA := 4
const ATTRACT := 5
const SCHOOL := 6
const LAB := 7
const School = preload("res://scripts/aerobatic_school.gd")
var school: School
const MODES := ["자유 비행","비행 훈련","전투 출격","생존 비행","시네마틱","격납고","기동 훈련","손상 비행"]
const DAY_TIMES := [6.85,10.22,13.13,16.31,17.66,21.65]
const TIME_SPEED := [0.,.0025,.012,.055]
var world: Planet
var profile: Profile
var f := Flight.new()
var c := Command.new()
var mode := FREE
var active := false
var hud := true
var hour := 16.31
var time := 0.
var dt_acc := 0.
var storm := 0.
var weather_mode := 0
var nav := 1
var spawn := 0
var show_nav := false
var rescue:=Rescue.new()
var total_distance := 0.
var ground_timer := 0.
var repair := 0.
var serviced_touchdown := 0
var tip := ""
var tip_time := 0.
var warning := ""
var guard:=preload("res://scripts/path_guard.gd").new()
var event_queue: Array[Dictionary] = []
var checkup := 0.
var victory := false
var finished := false
var objective := ""
var hint := ""
var progress := 0.
var phase := 0
var score := 0
var stage_text := ""
var battle: Battle
var worm: Burrow
var course: Course
var damage_alarm := 0.
var wind_peak := 0.
var damage_mask:=0

func init(p: Planet, settings: Profile) -> void:
	world=p
	profile=settings

func begin(selected: int, at := 0, override_height := -1.) -> void:
	mode=selected
	spawn=at
	nav=(spawn+1)%Planet.SITES.size()
	show_nav=false
	rescue=Rescue.new()
	if selected==FREE: rescue.configure(world)
	c.clear()
	f=Flight.new()
	var altitude := 110. if mode in [FREE,CINEMA,COMBAT,SURVIVAL] else 0.
	if mode in [SCHOOL,LAB]:
		altitude=620.
	if override_height>=0:
		altitude = override_height
	f.start(world,world.site_pos(at),altitude)
	if mode==CINEMA:
		f.vel = Vector3.FORWARD*48
		f.aid_hover=false
	apply_assists()
	hud=mode not in [CINEMA,ATTRACT]
	active=true
	hour=[16.31,9.12,15.31,16.65,17.02,16.7,16.71,9.57][mode]
	weather_mode=profile.options.storm
	storm=0.0
	time=0.
	total_distance=0.
	ground_timer=0.
	repair=0.
	serviced_touchdown=0
	tip=""
	tip_time=0.
	event_queue.clear()
	warning=""
	guard.clear()
	finished=false
	victory=false
	objective=""
	hint=""
	progress=0.
	phase=0
	score=0
	stage_text=""
	damage_alarm=0
	wind_peak=0
	damage_mask=0
	checkup=0
	if mode!=ATTRACT:
		profile.data.sorties+=1
	battle=null
	if mode in [FREE,COMBAT,SURVIVAL,CINEMA,LAB]:
		battle=Battle.new()
		battle.init(self,mode==COMBAT)
	worm=null
	if mode in [FREE,CINEMA,SURVIVAL]:
		worm=Burrow.new()
		worm.init(world)
	course=Course.new()
	course.init(self)
	school=null
	if mode==SCHOOL:
		school=School.new()
		school.begin(self)
	if mode==FREE:
		notify("%s · %s 이동   %s · %s 롤   %s 상승   %s 지도·구조   %s 조작법"%[key("left"),key("right"),key("bank_l"),key("bank_r"),key("up"),key("map"),key("help")],7.)
	if mode==LAB:
		notify("%s 손상 설정    %s 물리 계측    %s 다시 시작"%[key("status"),key("debug"),key("retry")],5.)

func key(label: String) -> String:
	return profile.key_label(label)

func apply_assists() -> void:
	f.bank_limit=deg_to_rad(profile.options.bank_limit)
	f.aid_roll=profile.options.roll_restore
	f.aid_speed=profile.options.speed_trim
	f.input_rate=profile.options.max_rate*.01
	f.wings.compensation=profile.options.compensation*.01
	f.aid_level=profile.options.level
	f.aid_damp=profile.options.stability
	f.aid_height=profile.options.altitude
	f.aid_hover=profile.options.hover and mode!=CINEMA
	f.set_manual(profile.options.manual)
	if mode in [TRAINING,SCHOOL]:
		f.aid_level=true
		f.aid_roll=true
		f.input_rate=1.
		f.aid_damp=true
		f.aid_height=true
		f.aid_hover=mode!=SCHOOL
		f.set_manual(false)
		if mode==SCHOOL:
			f.bank_limit=deg_to_rad(68.)

func notify(msg: String, duration:=2.4) -> void:
	tip=msg
	tip_time=duration

func emit(kind: String, pos: Vector3, direction:=Vector3.ZERO, intensity:=1.) -> void:
	if event_queue.size()<192:
		event_queue.append({"kind":kind,"pos":pos,"v":direction,"power":intensity})

func act(action: String) -> void:
	if finished or f.dead:
		return
	if f.recovery!=Flight.Recovery.IDLE and action in ["gear","motor","cycle","shield","wings","partial","flare","lock"]:
		notify("지상 작업 중   ·   장비 잠금",1.4)
		return
	match action:
		"retry":
			if school:
				school.retry(self)
		"cycle","lock","flare","shield":
			if battle!=null:
				battle.act(action,self)
		"wings","partial":
			if action=="partial":
				f.toggle_partial()
			else:
				f.toggle_fold()
			emit("servo",f.pos,Vector3.ZERO,f.wing_target)
			notify("날개 전개" if f.wing_target>.8 else ("날개 접기" if f.wing_target<.2 else "날개 부분 전개"),1.4)
		"gear":
			if f.jammed():
				notify("착륙 장치 고착   ·   기지 착륙장으로 복귀하세요" if f.gear<.96 else "착륙 장치 고착   ·   수납 불가")
			elif f.on_ground and f.gear_target:
				notify("이륙 후 착륙 장치를 접을 수 있습니다")
			else:
				f.gear_target=not f.gear_target
				notify("착륙 장치 내림" if f.gear_target else "착륙 장치 올림",1.5)
				emit("gear",f.pos)
		"motor":
			if f.on_ground:
				f.engine_running=not f.engine_running
				notify("엔진 시동" if f.engine_running else "엔진 정지")
		"stable":
			f.aid_damp=not f.aid_damp
			notify("자세 안정화 켬" if f.aid_damp else "자세 안정화 끔")
		"hover":
			f.toggle_hover()
			notify("호버 보조 켜짐" if f.aid_hover else "호버 보조 꺼짐  ·  관성 비행")
		"manual":
			f.set_manual(not f.manual)
			notify("수동 비행  ·  비행 보조 해제" if f.manual else "비행 보조 복원")
		"hud":
			hud=not hud
		"waypoint":
			if show_nav:
				nav=(nav+1)%Planet.SITES.size()
			show_nav=true
			notify("항법 목표   "+Planet.NAMES[nav])
		"hour":
			if mode in [CINEMA,FREE,LAB]:
				var next_time: float = DAY_TIMES[0]
				for t in DAY_TIMES:
					if t>hour+.08:
						next_time=t
						break
				hour=next_time
				notify("현지 시각   "+time_string())
		"weather":
			if mode in [CINEMA,FREE,LAB]:
				weather_mode=1 if weather_mode==2 or storm>.75 else 2
				notify("맑음" if weather_mode==1 else "모래폭풍 접근")
		"worm":
			if worm!=null and mode in [CINEMA,FREE,LAB]:
				worm.wake(self,Vector3.INF,true)

func time_string() -> String:
	return "%02d:%02d"%[floori(hour),floori(fmod(hour*60.,60.))]

func destination() -> Vector3:
	return world.site_pos(nav)

func warning_text() -> String:
	if f.dead:
		return f.last_cause
	if battle!=null and battle.locked_inbound:
		return "유도탄 접근   ·   "+key("flare")+"  플레어"
	if f.on_ground and not f.engine_running and c.climb>.05:
		return key("motor")+"   엔진을 시동하세요"
	if f.wing_target<.2 and f.on_ground and c.climb>.05:
		return key("wings")+"   날개를 전개하세요"
	if f.on_ground:
		return ""
	if f.pos.y>Flight.CEILING-210:
		return "상승 한계"
	if f.drive.seized and absf(f.wing_target-f.span)>.015:
		return "날개 관절 고착   ·   "+key("status")+"  기체 진단"
	if f.span<.44:
		return "즉시 날개 전개" if f.height<80.+absf(f.vel.y)*1.4 else "양력 상실"
	if f.strike_cooldown>.0:
		return "꼬리 충돌   ·   자세 확인" if f.last_part==Flight.TAIL else "날개 접촉   ·   수평 회복"
	if f.tip_clearance<1.8 and absf(f.bank)>.16 and f.speed>7.:
		return "날개 지상고 주의"
	if f.vel.y < -12. and f.height < 8. + pow(f.vel.y,2.)/27.:
		return "급강하  ·  기수를 올리세요"
	if f.jammed() and f.gear<.96:
		return "기어 고착  ·  수평 유지 후 동체 착륙" if f.height<24. else "기어 고착  ·  착륙장으로 복귀"
	if f.height<16. and f.gear<.4 and f.vel.y< -1.7:
		return "착륙 장치 확인"
	if is_finite(guard.time): return guard.message()
	if f.parts[Flight.Part.FCC]<.18: return "비행 컴퓨터 손상   ·   진로 경보 중단"
	if f.wings.authority<.97 or f.parts[Flight.Part.ENGINE]<.86:
		return f.status()+"   ·   "+key("status")+" 기체 진단"
	if f.parts[Flight.Part.BAY]<.31: return "무장실 고장  ·  정비 필요"
	if f.parts[Flight.Part.GEAR]<.51: return "착륙 장치 손상  ·  천천히 접근"
	if f.parts[Flight.Part.SHIELD]<.06: return "실드 발생기 파손"
	if f.health<24:
		return "동체 심각 손상  ·  기지로 복귀"
	if storm>.71:
		return "모래폭풍  ·  시계 불량"
	return ""

func wing_label() -> String:
	if f.drive.seized and absf(f.wing_target-f.span)>.015:
		return "전개 제한"
	if f.span<.05:
		return "접힘"
	if absf(f.wing_target-f.span)>.01:
		return "접는 중" if f.wing_target<f.span else "펼치는 중"
	if f.span<.79:
		return "부분 전개"
	if f.gliding:
		return "활공"
	return "전개"

func parked() -> bool:
	if not battle or f.dead or finished or not f.on_ground or f.vel.length()>=1.1:
		return false
	var site:=world.closest_site(f.pos)
	var at:=world.site_pos(site)
	return Vector2(at.x-f.pos.x,at.z-f.pos.z).length()<=Planet.PAD_RADIUS and absf(f.pos.y-at.y)<3.2

func on_pad() -> bool:
	return f.gear>=.96 and f.recovery==Flight.Recovery.IDLE and parked()

func can_recover() -> bool:
	return f.recovery==Flight.Recovery.IDLE and f.jammed() and f.gear<.96 and parked()

## Returns true only when the workshop may actually be opened.
func request_service() -> bool:
	if can_service():
		return true
	if f.recovery!=Flight.Recovery.IDLE:
		if f.recovery in [Flight.Recovery.RAISE,Flight.Recovery.EXTEND]:
			f.cancel_service()
			notify("작업 취소   ·   받침대를 내립니다")
		return false
	if can_recover():
		f.lift_for_service()
		c.clear()
		repair=0.
		serviced_touchdown=f.touchdown_count
		tip_time=0.
		emit("gear",f.pos)
	elif f.jammed() and f.gear<.96:
		notify("기지 착륙장에 동체로 착륙한 후 정지하세요",2.6)
	else:
		notify("기지 착륙장에 기어를 내리고 1.5초 동안 정지하세요",2.6)
	return false

func can_service() -> bool:
	return on_pad() and repair>=1.5

func service(action:String, idx:=-1, kind:=-1) -> bool:
	if not can_service(): return false
	match action:
		"all":
			f.repair()
			battle.rack.reset_bay()
			battle.replenish()
			battle.capacity_delay=0.
		"repair":
			if idx<0 or idx>=8+Flight.PART_NAMES.size(): return false
			if idx<8:
				f.wings.blades[idx].repair()
				f.weigh()
			else:
				f.damage_part(idx-8,-1.)
				if idx-8==Flight.Part.BAY:
					battle.rack.reset_bay()
					battle.rack.weigh(f)
		"supply":
			battle.replenish()
			f.charge=1.
			f.heat=0.
		"loadout":
			if not battle.rack.fit(idx,kind,f): return false
			battle.sync_weapons()
		"ammo":
			battle.rack.gun_type=1-battle.rack.gun_type
			battle.rack.weigh(f)
		"save":
			profile.loadout=battle.rack.mounted.duplicate()
			profile.ammunition=battle.rack.gun_type
			return profile.write()
		_:return false
	return true

func _ground(dt: float) -> void:
	if not f.on_ground:
		ground_timer=0.
		repair=0.
		return
	ground_timer+=dt
	if on_pad():
		repair+=dt
		if repair>=1.5 and repair-dt<1.5:
			var site:=world.closest_site(f.pos)
			if f.engine_running and not rescue.aboard:
				notify(Planet.NAMES[site]+"   ·   "+key("service")+"  정비 및 무장 구성",4.)
			if f.touchdown_count>serviced_touchdown and f.pos.distance_to(world.site_pos(site))<8.:
				profile.data.precise_landings+=1
			serviced_touchdown=f.touchdown_count
	else:
		repair=0.
	if f.last_impact>0.:
		emit("land",f.pos,f.vel,f.last_impact)

func tick(dt: float) -> void:
	if finished or not active or f.dead:
		return
	time+=dt
	hour=fposmod(hour+TIME_SPEED[profile.options.day_speed]*dt,24.)
	tip_time=maxf(0,tip_time-dt)
	damage_alarm=maxf(0,damage_alarm-dt)
	var wanted_storm := 0.
	if mode==SURVIVAL:
		wanted_storm=course.target_storm(self)
	if mode in [FREE,CINEMA,LAB]:
		if weather_mode==2:
			wanted_storm=1.
		elif weather_mode==0:
			wanted_storm=smoothstep(.78,.99,sin(time*.019-1.8+f.pos.x*.00053-f.pos.z*.00028))
	storm=move_toward(storm,wanted_storm,dt*.12)
	var recovery_before := f.recovery
	if recovery_before!=Flight.Recovery.IDLE:
		if not parked(): f.cancel_service()
		f.engine_running=false
		c.clear()
	var strikes:=f.strike_count
	f.step(dt,c,world,storm)
	if recovery_before!=f.recovery:
		emit("gear",f.pos)
		if f.recovery==Flight.Recovery.IDLE and recovery_before==Flight.Recovery.LOWER and parked():
			notify("기어 고정 완료   ·   격납고에서 착륙 장치를 수리하세요",1.55)
	if strikes!=f.strike_count:
		emit("land",f.last_strike,f.vel,16.)
		emit("hit",f.last_strike,f.vel,.37)
	if f.broken_count>0 or damage_mask!=0:
		var mask:=0
		for b in f.wings.blades:
			if b.broken:
				mask|=1<<b.id
				if not (damage_mask & (1<<b.id)): emit("fracture",f.pos+f.axes*b.joint,f.vel)
		damage_mask=mask
	total_distance+=dt*f.speed
	wind_peak=maxf(wind_peak,f.wind.length())
	_ground(dt)
	if battle and not f.dead:
		battle.tick(self,dt)
	if worm:
		worm.tick(self,dt)
	if not f.dead:
		course.tick(self,dt)
		if rescue.active: rescue.tick(self,dt)
		if school:
			school.tick(self,dt)
	checkup-=dt
	if checkup<=0:
		checkup=.124
		guard.scan(f,world)
		warning=warning_text()
		if not warning.is_empty() and damage_alarm<=0:
			damage_alarm=2.05
			emit("alert",f.pos)
		var site := world.closest_site(f.pos)
		if not (profile.data.sites & (1<<site)) and f.pos.distance_to(world.site_pos(site))<315.:
			profile.data.sites|=1<<site
			notify("신규 탐사 지점  ·  "+Planet.NAMES[site],4.)
	if f.dead:
		emit("destroy",f.pos,f.vel)
