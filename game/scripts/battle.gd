extends RefCounted

## Fictional air encounter. Position and timers only; no rendering dependencies.
const Flight = preload("res://scripts/flight.gd")
const Planet = preload("res://scripts/planet.gd")
const GUN := 0
const ROCKET := 1
const HUNTER := 2
const LANCE := 3
const ENEMY_BOLT := 4
const ENEMY_TRACK := 5
const NAMES := ["기관포","직사 미사일","유도 미사일","레이저"]
const SHORT := ["K-22","R-6","N-4","LUX"]
const COOLDOWN := [.077, .49,1.38,.083]
const PAYLOAD := [750,26,14,0]
const TARGETS := ["비행체","방어탑","지휘기"]
const MAX_WAVES := 3

class Contact extends RefCounted:
	var id := 0
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var facing := Vector3.FORWARD
	var air := true
	var ace := false
	var r := 8.4
	var hp := 72.
	var full := 72.
	var hit := 0.
	var shoot := 0.
	var homing := 0.
	var state := "approach"
	var timer := 0.
	var phase := 0.
	var roll := 0.
	var home := Vector3.ZERO
	var dead := false
	var visible_to_player := true

class Round extends RefCounted:
	var tag := 0
	var kind := 0
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var previous := Vector3.ZERO
	var target: Contact
	var elapsed := 0.
	var ttl := 1.6
	var damage := 0.
	var size := 0.
	var hostile := false
	var confused := false
	var trail := 0.
	var hot := true

var f: Flight
var world: Planet
var weapon := GUN
var ammo := PAYLOAD.duplicate()
var energy := 100.
var flares := 8
var shield := false
var shield_ping := 0.
var capacity_delay := 0.
var flare_heat := 0.
var flare_time := 0.
var lock_progress := 0.
var locked := false
var focus: Contact
var targets: Array[Contact] = []
var rounds: Array[Round] = []
var time := 0.
var scan := 0.
var alarm := 0.
var notice := 0.
var hit_cross := 0.
var wave := 0
var next_wave := -1.
var destroyed := 0
var fired := [0,0,0,0]
var hits := 0
var defended := 0
var evaded := 0
var enemy_fired := 0
var kills_this_wave := 0
var total_this_wave := 0
var snap := 0.
var reload := [0.,0.,0.,0.]
var sequence := 0
var id_count := 0
var dirty := false
var has_fired := false
var locked_inbound := false
var muzzle_side := 1.
var flash := 0.
var beam_start := Vector3.ZERO
var beam_end := Vector3.ZERO
var beam_time := 0.
var last_shot := 0.
var line_timer := 0.
var assisted := true
var combat := false
var rng := RandomNumberGenerator.new()

func init(session, is_combat: bool) -> void:
	f=session.f
	world=session.world
	assisted=session.profile.options.assist_aim
	rng.seed=573621
	combat=is_combat
	if combat:
		spawn_wave(session)

func arm_name(index: int) -> String:
	return NAMES[index]

func weapon_name() -> String:
	return arm_name(weapon)

func secondary() -> int:
	return HUNTER if weapon!=HUNTER else ROCKET

func secondary_name() -> String:
	return "%s  %02d"%[NAMES[secondary()],ammo[secondary()]]

func ammo_string() -> String:
	return "%d%%"%roundi(energy) if weapon==LANCE else str(ammo[weapon])

func add_contact(pos: Vector3, airborne: bool, ace:=false) -> Contact:
	var e := Contact.new()
	id_count+=1
	e.id=id_count
	e.pos=pos
	e.home=pos
	e.air=airborne
	e.ace=ace
	e.full=(188. if ace else 66.) if airborne else 95.
	e.hp=e.full
	e.r=(11. if ace else 8.2) if airborne else 8.4
	e.shoot=rng.randf_range(2.8,5.8)
	e.homing=rng.randf_range(6.,10.5)
	e.phase=rng.randf()*TAU
	if not e.air:
		e.pos.y=world.ground(e.pos)+6.4
	else:
		e.pos.y=maxf(pos.y,world.ground(e.pos)+81.)
	e.facing=(f.pos-e.pos).normalized()
	targets.append(e)
	return e

func spawn_wave(session) -> void:
	wave+=1
	next_wave=-1.
	kills_this_wave=0
	focus=null
	var forward := Vector3(f.forward.x,0,f.forward.z).normalized()
	var side := forward.cross(Vector3.UP)
	var roster := [
		[Vector3(52,8,472),Vector3(-368,74,872),Vector3(267,0,651)],
		[Vector3(-121,23,652),Vector3(279,115,810),Vector3(-455,0,684),Vector3(497,0,903)],
		[Vector3(0,58,826),Vector3(342,0,1141),Vector3(-472,92,1123),Vector3(-336,0,736),Vector3(378,0,650)]]
	for i in roster[wave-1].size():
		var src: Vector3=roster[wave-1][i]
		var pos := f.pos+forward*src.z+side*src.x+Vector3.UP*src.y
		var is_air: bool = (wave==1 and i<2) or (wave==2 and i<2) or (wave==3 and i<3)
		if not is_air:
			pos=_tower_site(pos)
		add_contact(pos,is_air,wave==3 and i==0)
	total_this_wave=targets.size()
	_select_best()
	session.notify("교전  %02d / %02d   ·   적 신호 %d개 탐지"%[wave,MAX_WAVES,targets.size()],3.2)
	session.emit("ping",f.pos)

func _tower_site(p: Vector3) -> Vector3:
	var choice := p
	var score := -INF
	for j in 27:
		var a := j*2.39996
		var candidate := p+Vector3(cos(a),0,sin(a))*sqrt(j)*39.
		candidate.y=world.ground(candidate)+6.4
		var n := world.normal_at(candidate,8.)
		var rating := n.y*227.+(38. if clear_path(f.pos,candidate) else 0.)-j*.85
		if candidate.distance_to(world.site_pos(world.closest_site(candidate)))<140.:
			rating-=135.
		if rating>score:
			choice=candidate
			score=rating
	return choice

func clear_path(a: Vector3, b: Vector3) -> bool:
	var count := clampi(ceili(a.distance_to(b)/38.),3,72)
	for i in range(1,count):
		var p := a.lerp(b,float(i)/count)
		if p.y<=world.ground(p)+1.:
			return false
	return world.obstacle(a,b,false)==null

func aim_score(e: Contact) -> float:
	var line := e.pos-f.pos
	return f.forward.dot(line.normalized())-line.length()*.000115-(0. if e.visible_to_player else .46)

func _select_best() -> void:
	focus=null
	var best := -INF
	for e in targets:
		var rating := aim_score(e)
		if rating>best:
			focus=e
			best=rating
	lock_progress=0.
	locked=false

func act(action: String,session) -> void:
	match action:
		"cycle":
			weapon=(weapon+1)%4
			session.emit("select",f.pos)
			session.notify("주 무장   "+weapon_name(),1.45)
		"lock":
			if targets.is_empty():
				session.notify("탐지 범위 내 표적 없음",1.45)
				return
			if focus==null:
				_select_best()
			else:
				focus=targets[(targets.find(focus)+1)%targets.size()]
			lock_progress=0
			locked=false
			session.emit("ping",f.pos)
			session.notify("표적  %02d   ·   %s"%[focus.id,contact_label(focus)],1.36)
		"flare":
			if flare_heat<=0 and flares>0:
				flares-=1
				flare_heat=1.2
				flare_time=2.65
				dirty=true
				session.emit("flare",f.pos+f.axes.z*3.,f.vel)
				session.notify("플레어 방출",1.4)
			elif flares<=0:
				session.notify("플레어 소진",1.44)

func contact_label(e: Contact) -> String:
	return TARGETS[2 if e.ace else (0 if e.air else 1)]

func _track_targets(dt: float, session) -> void:
	if focus==null or focus.dead:
		_select_best()
	if focus==null:
		return
	scan-=dt
	if scan<=0.:
		scan=.129
		for e in targets:
			e.visible_to_player=clear_path(f.pos,e.pos)
	var line := focus.pos-f.pos
	var in_view: bool = f.forward.dot(line.normalized())>.695 and line.length()<2150.-session.storm*950. and focus.visible_to_player
	var ready := locked
	lock_progress=move_toward(lock_progress,1. if in_view else 0.,dt*(1.66 if in_view else 2.7))
	locked=lock_progress>=.995
	if locked and not ready:
		session.emit("lock",f.pos)

func _solve(kind: int, origin: Vector3) -> Vector3:
	var direction := f.forward
	if kind==HUNTER and locked and focus!=null:
		return (focus.pos-origin).normalized()
	if not assisted:
		return direction
	var best: Contact
	var limit := .99145
	for e in targets:
		if not e.visible_to_player:
			continue
		var line := e.pos-origin
		var metric := line.normalized().dot(f.forward)
		if e==focus and locked:
			metric+=.028
		if metric>limit:
			limit=metric
			best=e
	if best:
		var lead := 0.
		if kind!=LANCE:
			lead=origin.distance_to(best.pos)/(915. if kind==GUN else 365.)
		direction=(best.pos+best.vel*minf(lead,1.77)-origin).normalized()
	return direction

func _fire(kind: int,session) -> void:
	if reload[kind]>0. or f.on_ground and f.span<.04:
		return
	if kind==LANCE and (energy<2.45 or capacity_delay>0.):
		if notice<=0.:
			session.notify("레이저 에너지 부족",1.)
			notice=1.4
		return
	if kind!=LANCE and ammo[kind]<=0:
		if notice<=0.:
			session.notify("탄약 소진  ·  기지에서 보급 가능",1.8)
			notice=2.
		return
	if kind==HUNTER and not locked and not targets.is_empty():
		if notice<=0.:
			session.notify("표적을 기수 앞에 유지해 추적하세요",1.42)
			notice=1.7
		return
	muzzle_side=-muzzle_side
	var origin := f.pos+f.axes*Vector3(muzzle_side*(1.08 if kind==GUN else 1.48),-.52,-4.92 if kind==GUN else -2.87)
	var dir := _solve(kind,origin)
	if origin.y<world.ground(origin)+.12:
		origin.y=world.ground(origin)+.23
	reload[kind]=COOLDOWN[kind]
	if kind!=LANCE:
		ammo[kind]-=1
	fired[kind]+=1
	dirty=true
	has_fired=true
	last_shot=time
	flash=.07
	force_recoil(kind)
	match kind:
		GUN:
			dir=(dir+f.axes.x*rng.randf_range(-.0017,.0017)+f.axes.y*rng.randf_range(-.002,.002)).normalized()
			_spawn(kind,origin,dir*915.,11.,1.66,null)
			session.emit("gun",origin,dir)
		ROCKET,HUNTER:
			var duration := 5.5 if kind==ROCKET else 8.0
			_spawn(kind,origin,dir*(365. if kind==ROCKET else 253.),84. if kind==ROCKET else 106.,duration,focus if kind==HUNTER else null)
			session.emit("launch" if kind==ROCKET else "hunter",origin,dir)
		LANCE:
			energy=maxf(0.,energy-2.45)
			if energy<2.45:
				capacity_delay=1.31
			beam_start=origin
			beam_end=_ray(origin,dir,session)
			beam_time=.101
			session.emit("laser",origin,dir)

func force_recoil(kind: int) -> void:
	f.vel-=f.forward*[.062,.53,.35,.026][kind]
	f.omega.x+=float([.003,.024,.015,.001][kind])

func _spawn(kind: int, pos: Vector3, vel: Vector3, damage: float, ttl: float, target: Contact) -> Round:
	var r := Round.new()
	sequence+=1
	r.tag=sequence
	r.kind=kind
	r.pos=pos
	r.previous=pos
	r.vel=vel
	r.damage=damage
	r.ttl=ttl
	r.target=target
	r.hostile=kind>=ENEMY_BOLT
	r.size=1.85 if kind in [HUNTER,ENEMY_TRACK,ROCKET] else .3
	rounds.append(r)
	return r

func _ray(p: Vector3, dir: Vector3, session) -> Vector3:
	var distance := 1630.
	var victim: Contact
	for e in targets:
		var along := (e.pos-p).dot(dir)
		if along>0 and along<distance and (p+dir*along).distance_to(e.pos)<e.r+1.3:
			distance=along
			victim=e
	var end := p+dir*distance
	var wall: Variant = world.obstacle(p,end,false)
	if wall is Vector3:
		end=wall
		distance=p.distance_to(end)
		victim=null
	var count := ceili(distance/10.)
	for i in range(1,count+1):
		var q := p.lerp(end,float(i)/count)
		if q.y<world.ground(q):
			q.y=world.ground(q)+.11
			session.emit("spark",q,dir,.51)
			return q
	if victim:
		_hit(victim,9.6,session)
		session.emit("spark",end,dir,.6)
	elif wall is Vector3:
		session.emit("spark",end,dir,.68)
	return end

func _hit(e: Contact, damage: float, session) -> void:
	if e.dead:
		return
	e.hp-=damage
	hits+=1
	e.hit=.17
	hit_cross=.19
	if e.hp<=0.:
		e.dead=true
		destroyed+=1
		kills_this_wave+=1
		var amount := (950 if e.ace else 320) if e.air else 250
		session.score+=amount
		session.emit("blast",e.pos,e.vel,1.72 if e.ace else 1.18)
		session.notify("%s 격파   +%d"%[contact_label(e),amount],1.78)
		if e==focus:
			focus=null
			locked=false
			lock_progress=0.
		targets.erase(e)

func strike_player(damage: float, cause: String,session) -> void:
	var remaining := damage
	if shield:
		var attenuate := minf(energy/1.47,remaining)
		energy-=attenuate*1.47
		remaining-=attenuate
		defended+=1
		shield_ping=.22
		session.emit("absorb",f.pos)
		if energy<.1:
			energy=0
			capacity_delay=2.1
			shield=false
	if remaining>.005:
		f.hurt(remaining,cause)
		session.emit("hit",f.pos,f.vel,remaining)

func _projectiles(dt: float,session) -> void:
	locked_inbound=false
	for i in range(rounds.size()-1,-1,-1):
		var r:=rounds[i]
		r.elapsed+=dt
		r.previous=r.pos
		if r.kind==HUNTER and r.target!=null and not r.target.dead:
			var dir := (r.target.pos+r.target.vel*.12-r.pos).normalized()
			r.vel=r.vel.normalized().lerp(dir,1.-exp(-dt*5.5)).normalized()*minf(428.,r.vel.length()+74.*dt)
		if r.kind==ENEMY_TRACK and not r.confused:
			var distance := r.pos.distance_to(f.pos)
			if flare_time>0. and distance<840.:
				r.confused=true
				evaded+=1
				r.vel=(f.axes.z+f.axes.x*rng.randf_range(-1.4,1.4)+Vector3.DOWN*.64).normalized()*184.
				r.ttl=minf(r.ttl,r.elapsed+1.56)
			else:
				var dir := (f.pos+f.vel*.106-r.pos).normalized()
				r.vel=r.vel.normalized().lerp(dir,1.-exp(-dt*2.44)).normalized()*175.
				if distance<1400:
					locked_inbound=true
		r.pos+=r.vel*dt
		var spent := r.elapsed>=r.ttl
		var impact := false
		if r.pos.y<=world.ground(r.pos)+.12:
			r.pos.y=world.ground(r.pos)+.12
			impact=true
		elif world.obstacle(r.previous,r.pos,false)!=null:
			impact=true
		elif r.hostile and not r.confused:
			var closest := Geometry3D.get_closest_point_to_segment(f.pos,r.previous,r.pos)
			if closest.distance_to(f.pos)<(7.1 if shield else 3.22)+r.size:
				strike_player(r.damage,"적 유도탄" if r.kind==ENEMY_TRACK else "적 포화",session)
				impact=true
		elif not r.hostile:
			for e in targets:
				if r.pos.distance_squared_to(e.pos)>576.:
					continue
				var nearest := Geometry3D.get_closest_point_to_segment(e.pos,r.previous,r.pos)
				if nearest.distance_to(e.pos)<e.r+r.size:
					_hit(e,r.damage,session)
					impact=true
					break
		if impact or spent:
			if r.size>1:
				session.emit("blast",r.pos,r.vel*.04,.81 if impact else .41)
			elif impact:
				session.emit("spark",r.pos,r.vel.normalized(),.54)
			rounds.remove_at(i)
		elif r.size>1:
			r.trail-=dt
			if r.trail<=0:
				session.emit("trail",r.pos,r.vel,.55)
				r.trail=.029

func _ai(dt: float,session) -> void:
	for e in targets:
		e.hit=maxf(0,e.hit-dt)
		var delta := f.pos-e.pos
		var distance := delta.length()
		e.timer-=dt
		var flight_dir := delta.normalized()
		if e.air:
			if e.state=="approach" and distance<252.:
				e.state="break"
				e.timer=4.23
			if e.state=="break" and e.timer<0:
				e.state="circle"
				e.timer=3.8
			if e.state=="circle" and e.timer<0.:
				e.state="approach"
			var side := Vector3(-flight_dir.z,0,flight_dir.x)
			var flank := side*(-1. if e.id%2 else 1.)
			var direction := flight_dir
			if e.state=="break":
				direction=(-flight_dir*.35+flank*.87+Vector3.UP*.18).normalized()
			elif e.state=="circle":
				direction=(flight_dir*.54+flank*.87).normalized()
			else:
				direction=(direction+side*sin(time*.54+e.phase)*.18).normalized()
			var desired_speed := (82. if e.ace else 59.) + (27. if distance>1020 else 0.)
			var ahead := e.pos+direction*147.
			var fly_y := maxf(world.ground(e.pos)+54.,maxf(world.ground(ahead)+69.,f.pos.y+23.+sin(time*.6+e.phase)*45.))
			var goal := direction*desired_speed
			goal.y=clampf((fly_y-e.pos.y)*.71,-43.,62.)
			e.vel=e.vel.lerp(goal,1.-exp(-dt*1.43))
			e.pos+=e.vel*dt
			e.pos.y=maxf(world.ground(e.pos)+33.,e.pos.y)
			e.roll=lerpf(e.roll,clampf(e.facing.cross(direction).y*1.88,-.87,.87),dt*3.1)
			e.facing=e.facing.lerp(e.vel.normalized(),dt*3.2).normalized()
		else:
			e.facing=e.facing.lerp(flight_dir,dt*2.1).normalized()
		e.shoot-=dt
		e.homing-=dt
		if distance>1380. or distance<30. or not e.visible_to_player:
			continue
		var can_fire := not e.air or e.facing.dot(flight_dir)>.49 or e.ace
		if e.shoot<=0 and can_fire:
			var aim := f.pos+f.vel*(distance/442.)*.78
			var spread := clampf(distance*.009,1.6,16.)*(.57 if e.ace else 1.)
			aim+=Vector3(rng.randf_range(-spread,spread),rng.randf_range(-spread,spread),rng.randf_range(-spread,spread))
			var direction := (aim-e.pos).normalized()
			_spawn(ENEMY_BOLT,e.pos+direction*6.,direction*442.,7. if e.air else 9.,3.4,null)
			session.emit("enemy",e.pos,direction)
			e.shoot=rng.randf_range(1.23,2.34)*(.58 if e.ace else 1.)
			enemy_fired+=1
		if e.homing<=0 and distance>230. and (e.air or wave>1):
			var direction := (flight_dir+Vector3.UP*.16).normalized()
			_spawn(ENEMY_TRACK,e.pos+direction*6.,direction*161.,17.,9.,null)
			e.homing=rng.randf_range(8.,13.)
			session.emit("inbound",e.pos,direction)
			enemy_fired+=1

func replenish() -> void:
	ammo=PAYLOAD.duplicate()
	flares=8
	energy=100.
	dirty=false

func tick(session, dt: float) -> void:
	time+=dt
	hit_cross=maxf(0.,hit_cross-dt)
	flash=maxf(0.,flash-dt)
	beam_time=maxf(0.,beam_time-dt)
	flare_heat=maxf(0.,flare_heat-dt)
	flare_time=maxf(0.,flare_time-dt)
	shield_ping=maxf(0.,shield_ping-dt)
	notice=maxf(0.,notice-dt)
	capacity_delay=maxf(0.,capacity_delay-dt)
	for j in reload.size():
		reload[j]=maxf(0.,reload[j]-dt)
	var shielding: bool = session.c.shield and energy>.02 and capacity_delay<=0
	if shielding!=shield:
		session.emit("shield_on" if shielding else "shield_off",f.pos)
	shield=shielding
	if shield:
		energy=maxf(0.,energy-dt*10.6)
		if energy<=.03:
			capacity_delay=1.88
	elif time-last_shot>.38 or weapon!=LANCE:
		energy=minf(100.,energy+dt*(15.3 if f.health>31. else 9.7))
	if combat:
		_track_targets(dt,session)
		_ai(dt,session)
	if session.c.primary:
		_fire(weapon,session)
	if session.c.secondary:
		_fire(secondary(),session)
	_projectiles(dt,session)
	if session.repair>2.35 and not session.c.primary and not session.c.secondary and dirty:
		replenish()
		session.notify("무장 보급 완료")
	if combat and targets.is_empty():
		if next_wave<0.:
			next_wave=4.31 if wave<MAX_WAVES else 1.56
			if wave<MAX_WAVES:
				session.notify("구역 확보  ·  다음 편대 접근 중",3.7)
				f.health=minf(100.,f.health+22.)
				flares=mini(8,flares+3)
				ammo[HUNTER]=mini(14,ammo[HUNTER]+5)
				ammo[ROCKET]=mini(26,ammo[ROCKET]+6)
		next_wave=maxf(0.,next_wave-dt)
		if next_wave==0.:
			if wave<MAX_WAVES:
				spawn_wave(session)
			elif not f.dead:
				session.score+=roundi(f.health*9.)
				session.victory=true
				session.finished=true
				session.profile.data.combat_best=maxi(session.profile.data.combat_best,session.score)
