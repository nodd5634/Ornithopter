extends RefCounted

## Optional free-flight contract. All progress comes from the flight state.
## Navigation and the winch never set the aircraft's position or attitude.
const Flight=preload("res://scripts/flight.gd")
const Planet=preload("res://scripts/planet.gd")
const SIGNALS: Array[Vector2]=[
	Vector2(83,-1998),Vector2(-5652,-2423),Vector2(5454,-2722),Vector2(3924,6259),
	Vector2(-6484,8779),Vector2(-675,-6481),Vector2(9071,5390),Vector2(-2436,7895)]
const CREW:=["측량사","통신 기사","관측원","정찰대원","탐사대원","항법사","채굴 기사","기상 관측원"]
const LOAD:=186.
const HOVER_RADIUS:=8.
const FLOOR:=9.
const TOP:=24.
const HOOK:=Vector3(1.53,-.34,-1.54)
const WINCH_SECONDS:=5.
var active:=false
var aboard:=false
var site:=-1
var signal_point:=Vector3.ZERO
var deck:=Vector3.ZERO
var elapsed:=0.
var secure:=0.
var reel:=0.
var peak:=0.
var online:=false
var sectors:=PackedFloat32Array()

func configure(world:Planet) -> void:
	if not sectors.is_empty(): return
	for i in SIGNALS.size():
		var high:=0.
		var base:=Planet.SITES[i]
		var samples:=ceili(base.distance_to(SIGNALS[i])/6.)
		for j in samples+1:
			var p:=base.lerp(SIGNALS[i],float(j)/samples)
			high=maxf(high,world.height_at(p.x,p.y))
		sectors.append(high)

func start(s,index:int) -> bool:
	if s.mode!=s.FREE or index<0 or index>=SIGNALS.size() or active or s.f.dead: return false
	configure(s.world)
	var p:=SIGNALS[index]
	signal_point=Vector3(p.x,s.world.height_at(p.x,p.y),p.y)
	deck=s.world.site_pos(index)
	peak=sectors[index]
	site=index
	active=true
	aboard=false
	online=false
	elapsed=0.
	secure=0.
	reel=0.
	s.show_nav=false
	s.notify("%s 구조 요청  ·  신호 지점 상공에서 호버링"%CREW[site],4.)
	s.emit("ping",s.f.pos)
	describe(s)
	return true

func _clear(s) -> void:
	active=false
	online=false
	aboard=false
	reel=0.
	secure=0.
	s.f.load_cabin(0.)
	s.objective=""
	s.hint=""
	s.progress=0.

func cancel(s) -> bool:
	if not active or aboard: return false
	_clear(s)
	s.notify("구조 요청 해제  ·  자유 비행",2.)
	return true

func target() -> Vector3:
	return deck if aboard else signal_point

func hook(f:Flight) -> Vector3:
	return f.pos+f.axes*HOOK

func offset(f:Flight) -> Vector2:
	var p:=f.pos if aboard else hook(f)
	var goal:=target()
	return Vector2(goal.x-p.x,goal.z-p.z)

func altitude(f:Flight) -> float:
	return f.pos.y-target().y

func lift() -> float:
	return smoothstep(.29,.94,reel)

func eligible(f:Flight) -> bool:
	var alt:=altitude(f)
	return (not f.on_ground and f.engine_running and f.parts[Flight.Part.POWER]>.2
			and alt>=FLOOR and alt<=TOP and f.height>=5. and offset(f).length()<=HOVER_RADIUS
			and absf(f.vel.y)<2.5 and Vector2(f.vel.x,f.vel.z).length()<4.5 and f.axes.y.y>.93)

func describe(s) -> void:
	var f:Flight=s.f
	var distance:=offset(f).length()
	var speed:=Vector2(f.vel.x,f.vel.z).length()
	if aboard:
		s.objective="02   /   "+Planet.NAMES[site]+" 귀환   ·   186 kg"
		if distance>155.:
			s.hint="기지까지 %.2f km    ·    최고 지형 %d m (해발)"%[distance*.001,ceili(peak)]
		elif f.gear<.96:
			s.hint="착륙 장치 고착  ·  착륙 후 "+s.key("service")+" 인양" if f.jammed() else s.key("gear")+"   착륙 장치 내리기"
		elif secure>0.:
			s.hint="구조 인계 중   ·   기체를 멈춰 두세요"
		else:
			s.hint="착륙장 중앙 %.0f m   ·   착륙 후 2초 정지"%distance
		s.progress=secure*.5 if distance<28. else 0.
		return
	s.objective="01   /   %s 구조   ·   %s 권역"%[CREW[site],Planet.NAMES[site]]
	s.progress=reel
	if distance>130.:
		s.hint="신호까지 %.2f km    ·    최고 지형 %d m (해발)"%[distance*.001,ceili(peak)]
	elif f.parts[Flight.Part.POWER]<=.2:
		s.hint="윈치 전원 부족   ·   기지에서 전력망 수리"
	elif online:
		s.hint="구조선 내리는 중   ·   호버 유지" if reel<.29 else "캡슐 인양 중   ·   호버 유지"
	elif distance>HOVER_RADIUS:
		s.hint="신호 %.0f m   ·   반경 8 m 안으로 접근"%distance
	elif altitude(f)<FLOOR or f.height<5. or f.on_ground:
		s.hint=s.key("up")+"   상승   ·   신호 위 9–24 m 유지"
	elif altitude(f)>TOP:
		s.hint=s.key("down")+"   하강   ·   신호 위 9–24 m 유지"
	elif f.axes.y.y<=.93:
		s.hint="기체를 수평에 가깝게 유지하세요"
	else:
		s.hint=s.key("brake")+"   제동   ·   수평 %.1f m/s   수직 %.1f m/s"%[speed,f.vel.y]

func tick(s,dt:float) -> void:
	if not active: return
	var f:Flight=s.f
	elapsed+=dt
	if aboard:
		var parked:bool=s.on_pad() and s.world.closest_site(f.pos)==site
		secure=secure+dt if parked else 0.
		if secure>=2.:
			s.profile.data.rescues+=1
			s.profile.data.sectors|=1<<site
			var best_key:="rescue_%d"%site
			var best:int=s.profile.data[best_key]
			var ms:=maxi(1,roundi(elapsed*1000.))
			var record:=best==0 or ms<best
			if record: s.profile.data[best_key]=ms
			_clear(s)
			s.emit("ping",f.pos)
			s.notify("구조 완료   ·   %.1f초   ·   %s"%[elapsed,"최고 기록" if record else "인계 확인"],5.)
			return
	else:
		online=eligible(f)
		var prev:=reel
		reel=move_toward(reel,1. if online else 0.,dt*(1./WINCH_SECONDS if online else .72))
		if prev!=reel:
			f.load_cabin(LOAD*smoothstep(.29,.45,reel))
			if prev<=0. and reel>0.: s.emit("gear",hook(f))
			if prev<.29 and reel>=.29: s.emit("lock",signal_point)
			if reel>=1.:
				aboard=true
				online=false
				s.emit("ping",hook(f))
				s.notify("캡슐 수용 완료  ·  "+Planet.NAMES[site]+" 착륙장으로 귀환",3.8)
	describe(s)
