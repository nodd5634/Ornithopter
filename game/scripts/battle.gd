extends RefCounted

## Fictional air encounter. Position and timers only; no rendering dependencies.
const Command=preload("res://scripts/command.gd")
const Flight = preload("res://scripts/flight.gd")
const Planet = preload("res://scripts/planet.gd")
const Hit=preload("res://scripts/airframe_hit.gd")
const Rack=preload("res://scripts/rack.gd")
const Field=preload("res://scripts/field.gd")
const GUN=Rack.GUN
const ROCKET=Rack.ROCKET
const HUNTER=Rack.HUNTER
const LANCE=Rack.LANCE
const BOMB=Rack.BOMB
const SHELL=Rack.SHELL
const ENEMY_BOLT:=7
const ENEMY_TRACK:=8
const NAMES=Rack.NAMES
const SHORT=Rack.SHORT
const COOLDOWN=Rack.RELOAD
const PAYLOAD=Rack.PAYLOAD
var rack:=Rack.new()
var field:=Field.new()
var auxiliary:=HUNTER
var last_socket:=Transform3D.IDENTITY
var last_slot:=-1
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
	var flight:Flight
	var stick:=Command.new()
	var hardpoint:=-1.
	func socket() -> Vector3:
		hardpoint=-hardpoint
		if flight:
			return pos+flight.axes*Vector3(.91*hardpoint,-.43,-5.71)*(Hit.ACE_SCALE if ace else 1.)
		var basis:=Basis.looking_at(facing,Vector3.UP) if absf(facing.y)<.998 else Basis.IDENTITY
		return pos+basis*Vector3(1.92*hardpoint,.34,-9.92)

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
	var pierced := false
	var trail := 0.
	var hot := true

var f: Flight
var world: Planet
var weapon := GUN
## Compatibility totals for instruments and the scenario harness. Inventory
## always originates at the fitted slots, including after partial resupply.
var ammo: PackedInt32Array:
	get: return rack.stock.duplicate()
	set(value):
		for kind in mini(value.size(),rack.stock.size()):
			if value[kind]!=rack.stock[kind]:
				rack.set_total(kind,value[kind],f)
var energy := 100.
var flares: int:
	get: return rack.stock[Rack.FLARE]
	set(value): rack.set_total(Rack.FLARE,value,f)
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
var fired := [0,0,0,0,0,0]
var hits := 0
var defended := 0
var hit_from:=Vector3.ZERO
var hit_timer:=0.
var hit_label:=""
var hit_blocked:=false
var evaded := 0
var enemy_fired := 0
var kills_this_wave := 0
var total_this_wave := 0
var snap := 0.
var reload := [0.,0.,0.,0.,0.,0.]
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
	rack.gun_type=session.profile.ammunition
	rack.restore(session.profile.loadout,f)
	sync_weapons()
	if combat:
		spawn_wave(session)

func sync_weapons() -> void:
	weapon=GUN if GUN in rack.mounted else (LANCE if LANCE in rack.mounted else -1)
	var choices:=rack.candidates(weapon)
	if auxiliary not in choices:
		auxiliary=-1 if choices.is_empty() else choices.front()

func arm_name(index: int) -> String:
	if index<0: return ""
	return NAMES[index]+(" · 중탄" if index==GUN and rack.gun_type==1 else "")

func weapon_name() -> String:
	return arm_name(weapon)

func secondary() -> int:
	return auxiliary

func secondary_name() -> String:
	if auxiliary<0: return ""
	return "%s  %s"%[NAMES[auxiliary],("%d%%"%roundi(energy) if auxiliary==LANCE else "%02d"%rack.stock[auxiliary])]

func ammo_string() -> String:
	if weapon<0: return ""
	return "%d%%"%roundi(energy) if weapon==LANCE else str(rack.stock[weapon])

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
	if e.air:
		e.flight=Flight.new()
		e.flight.start(world,e.pos,maxf(5.,e.pos.y-world.surface(e.pos)-Flight.BELLY),atan2(e.facing.x,-e.facing.z))
		e.flight.vel=e.flight.forward*31.
		e.flight.aid_hover=false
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

func clear_path(a:Vector3,b:Vector3) -> bool:
	# Sensors must not look through a ridge the projectile solver can see.
	return _wall(a,b,1.)>1.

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
		"shield":
			field.toggle()
			session.notify("실드 자동 방어 요청" if field.latched else "실드 요청 해제",1.6)
		"cycle":
			var available:=rack.candidates(weapon)
			if available.is_empty(): return
			auxiliary=available[(available.find(auxiliary)+1)%available.size()]
			session.emit("select",f.pos)
			session.notify("보조 무장   "+arm_name(auxiliary),1.45)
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
			if not rack.supplied(6,f):
				session.notify("방어대 사용 불가",1.4)
				return
			if flare_heat<=0 and flares>0:
				rack.consume(6,f)
				flare_heat=1.2
				flare_time=2.65
				dirty=true
				session.emit("flare",rack.world_socket(6,f).origin,f.vel)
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

func launch_speed(kind:int) -> float:
	match kind:
		GUN: return 720. if rack.gun_type==1 else 915.
		ROCKET: return 365.
		HUNTER: return 253.
		SHELL: return 232.
		BOMB: return 4.2
	return 0.

## In the launcher's moving frame, the intercept is the earliest positive
## root. Refuse a solution beyond the life of the shot. Beam time is zero.
func intercept(kind:int,origin:Vector3,e:Contact) -> Vector3:
	var delta:=e.pos-origin
	if kind==LANCE:
		return delta.normalized() if delta.length()<=1630. else Vector3.ZERO
	if kind not in [GUN,ROCKET,SHELL]: return Vector3.ZERO
	var speed:=launch_speed(kind)
	var v:=e.vel-f.vel
	var s:=speed*speed-v.length_squared()
	var closing:=-v.dot(delta)
	var r2:=delta.length_squared()
	var disc:=closing*closing+s*r2
	if disc<0.: return Vector3.ZERO
	var divisor:=closing+sqrt(disc)
	if divisor<=.0001: return Vector3.ZERO
	var t:=r2/divisor
	var aim:=delta+v*t
	if kind==SHELL:
		# Semi-implicit gravity uses the end velocity of each fixed step.
		for _j in 5:
			aim=delta+v*t+Vector3.UP*(.5*Flight.WEIGHT_G*t*(t+1./120.))
			t=aim.length()/speed
	if t>(1.66 if kind==GUN else (5.5 if kind==ROCKET else 8.)): return Vector3.ZERO
	return aim.normalized()

func lead_direction() -> Vector3:
	if f.parts[Flight.Part.FCC]<=.12 or not locked or focus==null or focus.dead or not focus.visible_to_player or weapon!=GUN: return Vector3.ZERO
	var slot:=rack.locate(weapon,f)
	if slot<0: return Vector3.ZERO
	return intercept(weapon,rack.world_socket(slot,f).origin,focus)

func _solve(kind:int,origin:Vector3) -> Vector3:
	if kind==HUNTER and locked and focus and focus.visible_to_player:
		return (focus.pos-origin).normalized()
	if not assisted or f.parts[Flight.Part.FCC]<=.12: return f.forward
	var direction:=f.forward
	var limit:=.99145
	for e in targets:
		if not e.visible_to_player or e.dead: continue
		var metric:=(e.pos-origin).normalized().dot(f.forward)
		var tracking:=e==focus and locked
		if tracking: metric+=.028
		if metric<=limit: continue
		var solution:=intercept(kind,origin,e)
		# Limited deflection even when the traced lead is far off the nose.
		if solution.dot(f.forward)<(.9563 if tracking else .985): continue
		direction=solution
		limit=metric
	return direction

func _fire(kind:int,session,opened:=-1) -> void:
	if kind<0 or kind>=reload.size() or reload[kind]>0. or (f.on_ground and f.span<.04):
		return
	if kind!=LANCE and rack.stock[kind]<=0:
		if notice<=0. and kind in rack.mounted:
			session.notify("탄약 소진  ·  기지에서 보급 가능",1.8)
			notice=2.
		return
	var slot:=opened if opened>=0 else rack.locate(kind,f)
	if slot<0 or rack.mounted[slot]!=kind or not rack.supplied(slot,f):
		if notice<=0. and kind in rack.mounted:
			session.notify("발사 불가  ·  장치 손상",1.5)
			notice=1.6
		return
	if kind==LANCE and (energy<2.45 or capacity_delay>0.):
		if notice<=0.:
			session.notify("레이저 에너지 부족",1.)
			notice=1.4
		return
	if kind==HUNTER and not locked and not targets.is_empty():
		if notice<=0.:
			session.notify("표적을 기수 앞에 유지해 추적하세요",1.42)
			notice=1.7
		return
	if Rack.internal(slot):
		if opened<0:
			var before:=rack.bay
			if rack.request(slot,f) and rack.bay!=before:
				session.emit("bay_open",f.pos)
			elif f.height<2. and notice<=0.:
				session.notify("무장실 개방을 위해 이륙하세요",1.5)
				notice=1.7
			return
		if rack.aperture<.99 or rack.bay!=Rack.Bay.READY: return
	var socket:=rack.world_socket(slot,f)
	var origin:=socket.origin
	if origin.y<world.ground(origin)+.12: return
	var dir:=-socket.basis.z
	if kind!=BOMB:
		dir=_solve(kind,origin)
	if not rack.consume(slot,f): return
	muzzle_side=signf(rack.mount(slot).x)
	last_socket=socket
	last_slot=slot
	rack.launch(slot)
	reload[kind]=COOLDOWN[kind]/maxf(.25,f.parts[Rack.PARTS[slot]])
	fired[kind]+=1
	dirty=true
	has_fired=true
	last_shot=time
	flash=.07
	var carrier:=f.vel
	force_recoil(kind,dir,origin)
	var damage:float=Rack.DAMAGE[kind]
	match kind:
		GUN:
			dir=(dir+f.axes.x*rng.randf_range(-.0017,.0017)+f.axes.y*rng.randf_range(-.002,.002)).normalized()
			var heavy:=rack.gun_type==1
			if heavy: reload[kind]*=1.42
			_spawn(kind,origin,carrier+dir*launch_speed(kind),damage*(1.55 if heavy else 1.),1.66,null)
		ROCKET,HUNTER:
			_spawn(kind,origin,carrier+dir*launch_speed(kind),damage,5.5 if kind==ROCKET else 8.,focus if kind==HUNTER else null)
		LANCE:
			energy=maxf(0.,energy-2.45)
			if energy<2.45: capacity_delay=1.31
			beam_start=origin
			beam_end=_ray(origin,dir,session)
			beam_time=.101
		BOMB,SHELL:
			var launch:=carrier+dir*launch_speed(kind)
			_spawn(kind,origin,launch,damage,38. if kind==BOMB else 8.,null)
	session.emit(Rack.CUES[kind],origin,dir)

func force_recoil(kind:int,dir:Vector3,origin:Vector3) -> void:
	var impulse:Vector3=-dir*[355.,840.,580.,95.,79.,750.][kind]
	f.vel+=impulse/f.mass
	var angular:Vector3=(origin-f.pos-f.axes*f.center).cross(impulse)
	f.omega+=(f.axes.transposed()*angular)/f.inertia*Flight.SIGN_AXES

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
	r.size=1.85 if kind in [HUNTER,ENEMY_TRACK,ROCKET,BOMB,SHELL] else .3
	rounds.append(r)
	return r

## First ground or structure crossing, in normalized segment time. A long
## laser and a one-frame projectile share the same ordering and occlusion.
func _wall(a:Vector3,b:Vector3,clearance:=.12) -> float:
	var point:Variant=world.obstacle(a,b,false)
	var t:=Hit.fraction(a,b,point) if point is Vector3 else Hit.NONE
	var limit:=minf(t,1.)
	var count:=maxi(1,ceili(a.distance_to(b)*limit/5.))
	var previous:=0.
	for j in range(1,count+1):
		var time_at:=float(j)*limit/count
		var p:=a.lerp(b,time_at)
		if p.y<=world.ground(p)+clearance:
			for _n in 8:
				var m:=(time_at+previous)*.5
				var q:=a.lerp(b,m)
				if q.y<=world.ground(q)+clearance:
					time_at=m
				else:
					previous=m
			return time_at
		previous=time_at
	return t

class Trace:
	var at:=Hit.NONE
	var target:Contact
	var surface:Hit

func _trace(a:Vector3,b:Vector3,padding:float,dt:float) -> Trace:
	var result:=Trace.new()
	result.at=_wall(a,b)
	for e in targets:
		if e.dead: continue
		var nearest:=Geometry3D.get_closest_point_to_segment(e.pos,a,b)
		var scale:=Hit.ACE_SCALE if e.ace else 1.
		if nearest.distance_to(e.pos)>18.*scale+padding+e.vel.length()*dt: continue
		var surface:=Hit.new()
		if e.flight:
			surface.plane(e.flight,a,b,padding,dt,true,scale)
		else:
			surface.tower(a,b,e.pos,e.facing,padding)
		if surface.at<result.at:
			result.at=surface.at
			result.target=e
			result.surface=surface
	return result

func _ray(p: Vector3, dir: Vector3, session) -> Vector3:
	var end:=p+dir*1630.
	var shot:=_trace(p,end,.035,0.)
	if shot.at<=1.:
		end=p.lerp(end,shot.at)
		if shot.target:
			_hit(shot.target,Rack.DAMAGE[LANCE],session,end,shot.surface)
		session.emit("spark",end,dir,.6)
	return end

func _hit(e: Contact, damage: float, session, point:=Vector3.INF, surface:Hit=null) -> void:
	if e.dead:
		return
	if surface and point.is_finite():
		if e.flight:
			if surface.blade>=0:
				e.flight.damage_wing(surface.blade,damage*.034)
				damage*=.64
			elif surface.part>=0:
				e.flight.damage_part(surface.part,damage*.006)
		elif surface.part==Flight.Part.GUN:
			e.shoot+=minf(4.,damage*.045)
		elif surface.part==Flight.Part.FCC:
			e.homing+=minf(6.,damage*.065)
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

func _absorb(damage:float,hit_pos:Vector3,unit:Vector3,session) -> float:
	var cost:=1.47/maxf(.1,field.stability)
	var attenuate:=minf(energy/cost,damage)
	energy-=attenuate*cost
	defended+=1
	shield_ping=.35
	field.impact=unit
	session.emit("absorb",hit_pos)
	if energy<.1:
		energy=0.
		capacity_delay=2.1
		shield=false
		field.overload()
	return damage-attenuate

func strike_player(damage:float, cause:String, session, relative:=450., kind:=ENEMY_BOLT,
		point:=Vector3.INF, surface:Hit=null) -> void:
	var remaining:=damage
	var hit_pos:=point if point.is_finite() else f.pos+f.forward*3.
	var local:=f.axes.transposed()*(hit_pos-f.pos)
	# Abstract damage events (blast/diagnostic). A traced projectile has
	# already tested the shell, and can reach an exposed wing outside it.
	if surface==null and field.intercepts(relative,kind):
		remaining=_absorb(damage,hit_pos,(local/Field.RADII).normalized(),session)
	if remaining<=.005: return
	var blade:=surface.blade if surface else -1
	var part:=surface.part if surface else Flight.Part.FRAME
	if not surface:
		if absf(local.x)>1.72:
			blade=(4 if local.x>0. else 0)+(2 if local.z>0. else 0)+(1 if local.y<.5 else 0)
		elif local.z< -1.8:
			part=Flight.Part.CABIN if local.y>.05 else Flight.Part.GUN
		elif local.z>1.55:
			part=Flight.Part.ENGINE if local.y>.0 else Flight.Part.PROP
		elif local.y< -.6:
			part=Flight.Part.GEAR if absf(local.x)>.68 else Flight.Part.BAY
		elif absf(local.x)>1.:
			part=Flight.Part.RIGHT if local.x>0. else Flight.Part.LEFT
		else:
			part=Flight.Part.SHIELD if local.y>.53 else (Flight.Part.POWER if local.z>.0 else Flight.Part.FCC)
	if blade>=0:
		var fault:=0 if kind==ENEMY_BOLT else (1 if local.y>0. else 2)
		f.damage_wing(blade,remaining*.029,fault)
		if fault!=0: f.damage_wing(blade,remaining*.014)
		f.hurt(remaining,cause+" · "+Flight.WingBank.NAMES[blade])
		f.last_part=blade>>1
		f.last_blade=blade
	else:
		if part!=Flight.Part.FRAME: f.damage_part(part,remaining*.011,cause)
		f.hurt(remaining,cause+" · "+Flight.PART_NAMES[part])
		if part==Flight.Part.TAIL: f.last_part=Flight.TAIL
		elif part==Flight.Part.GEAR: f.last_part=Flight.GEAR
	session.emit("hit",hit_pos,f.vel,remaining)

func _report_hit(r:Round,label:String,blocked:=false) -> void:
	# Always retain the arrival bearing in world space as the pilot banks.
	hit_from=(f.vel-r.vel).normalized()
	hit_label=label
	hit_blocked=blocked
	hit_timer=.78 if blocked else 1.62

func _incoming(r:Round,dt:float,session) -> bool:
	var wall:=_wall(r.previous,r.pos)
	var near:=Geometry3D.get_closest_point_to_segment(f.pos,r.previous,r.pos)
	if not r.confused and near.distance_squared_to(f.pos)<22.*22.:
		var relative:=(r.vel-f.vel).length()
		var field_check:=not r.pierced and field.intercepts(relative,r.kind)
		var hit:=Hit.new()
		hit.plane(f,r.previous,r.pos,.41 if r.kind==ENEMY_TRACK else .13,dt,false,1.,rack,field_check)
		if hit.field_at<minf(wall,hit.at):
			var edge:=r.previous.lerp(r.pos,hit.field_at)
			r.damage=_absorb(r.damage,edge,hit.field_dir,session)
			r.pierced=true
			if r.damage<=.005:
				_report_hit(r,"실드 차단",true)
				r.pos=edge
				return true
		if hit.at<wall:
			r.pos=r.previous.lerp(r.pos,hit.at)
			var label:String=Flight.WingBank.NAMES[hit.blade]+" 날개" if hit.blade>=0 else Flight.PART_NAMES[hit.part]
			_report_hit(r,label+" 피격")
			strike_player(r.damage,"적 유도탄" if r.kind==ENEMY_TRACK else "적 포화",session,relative,r.kind,r.pos,hit)
			return true
	if wall<=1.:
		r.pos=r.previous.lerp(r.pos,wall)
		return true
	return false

func _outgoing(r:Round,dt:float,session) -> bool:
	var padding:=.073 if r.kind==GUN else (.85 if r.kind==HUNTER else .24)
	var hit:=_trace(r.previous,r.pos,padding,dt)
	if hit.at>1.: return false
	r.pos=r.previous.lerp(r.pos,hit.at)
	if hit.target and r.kind not in [BOMB,SHELL]:
		_hit(hit.target,r.damage,session,r.pos,hit.surface)
	return true

func _splash(at:Vector3,kind:int,damage:float,session) -> void:
	var radius:=34. if kind==BOMB else 19.
	for e in targets.duplicate():
		var distance:=at.distance_to(e.pos)
		if distance<radius+e.r and clear_path(at+Vector3.UP*1.2,e.pos):
			_hit(e,damage*(1.-smoothstep(e.r,radius+e.r,distance)),session)
	var own:=at.distance_to(f.pos)
	if own<radius:
		strike_player(damage*.46*(1.-own/radius),"폭발 충격",session,16.,kind,at)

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
		if r.kind in [BOMB,SHELL]: r.vel.y-=Flight.WEIGHT_G*dt
		r.pos+=r.vel*dt
		var spent := r.elapsed>=r.ttl
		var impact:=_incoming(r,dt,session) if r.hostile else _outgoing(r,dt,session)
		if impact or spent:
			if impact and r.kind in [BOMB,SHELL]: _splash(r.pos,r.kind,r.damage,session)
			if r.size>1:
				session.emit("blast",r.pos,r.vel*.04,.81 if impact else .41)
			elif impact:
				session.emit("spark",r.pos,r.vel.normalized(),.54)
			rounds.remove_at(i)
		elif r.size>1 and r.kind!=BOMB:
			r.trail-=dt
			if r.trail<=0:
				session.emit("trail",r.pos,r.vel,.55)
				r.trail=.029

func _ai(dt: float,session) -> void:
	for e:Contact in targets.duplicate():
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
			var plane:=e.flight
			var stick:=e.stick
			var heading_error:=wrapf(atan2(direction.x,-direction.z)-plane.yaw,-PI,PI)
			var clearance:=minf(plane.height,e.pos.y-world.ground(e.pos+e.vel*2.))
			var cautious:=1.-smoothstep(46.,101.,clearance)
			var safe_speed:=desired_speed*(1.-.53*smoothstep(.61,2.46,absf(heading_error)))
			stick.clear()
			stick.drive=clampf(.23+(safe_speed-e.vel.dot(plane.forward))*.079,-.85,1.)
			stick.boost=distance>930. or (e.ace and e.state=="break")
			stick.yaw=clampf(heading_error*1.8,-1.,1.)*(1.-cautious*.88)
			stick.bank=clampf(heading_error*.37,-.39,.39)*(1.-cautious)
			if absf(fly_y-e.pos.y)>5.:
				stick.climb=clampf((fly_y-e.pos.y)*.043,-.63,.9)
			if clearance<55.: stick.climb=1.
			if plane.wings.authority<.52:
				e.state="emergency"
				plane.gear_target=true
				stick.clear()
				stick.brake=true
				stick.climb=-.32
			plane.step(dt,stick,world,session.storm)
			e.vel=plane.vel
			e.pos=plane.pos
			e.facing=plane.forward
			e.roll=-plane.bank
			if plane.dead or plane.on_ground:
				_hit(e,e.hp+1.,session)
				continue
			if e.state=="emergency": continue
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
			var muzzle:=e.socket()
			_spawn(ENEMY_BOLT,muzzle,direction*442.,7. if e.air else 9.,3.4,null)
			session.emit("enemy",muzzle,direction)
			e.shoot=rng.randf_range(1.23,2.34)*(.58 if e.ace else 1.)
			enemy_fired+=1
		if e.homing<=0 and distance>230. and (e.air or wave>1):
			var direction := (flight_dir+Vector3.UP*.16).normalized()
			_spawn(ENEMY_TRACK,e.socket(),direction*161.,17.,9.,null)
			e.homing=rng.randf_range(8.,13.)
			session.emit("inbound",e.pos,direction)
			enemy_fired+=1

func replenish() -> void:
	rack.refill(f)
	energy=100.
	dirty=false

func tick(session, dt: float) -> void:
	time+=dt
	hit_timer=maxf(0.,hit_timer-dt)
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
	var prior:=field.state
	field.step(dt,session.c.shield,f.airspeed,energy,capacity_delay,f.parts[Flight.Part.SHIELD]*f.parts[Flight.Part.POWER])
	if field.active!=shield: session.emit("shield_on" if field.active else "shield_off",f.pos)
	if field.state==Field.State.HIGH_SPEED and field.state!=prior:
		session.notify("대기속도 한계  ·  실드 자동 차단",2.)
	shield=field.active
	if shield:
		energy=maxf(0.,energy-dt*9.6/maxf(.18,field.stability))
		if energy<=.03:
			capacity_delay=1.88
			shield=false
			field.overload()
	elif time-last_shot>.38 or weapon!=LANCE:
		energy=minf(100.,energy+dt*15.3*f.parts[Flight.Part.POWER]*(.5+.5*f.parts[Flight.Part.SHIELD]))
	var previous:=rack.bay
	var ready:=rack.tick(dt,f)
	if ready>=0: _fire(rack.mounted[ready],session,ready)
	if rack.bay==Rack.Bay.CLOSING and previous!=rack.bay:
		session.emit("bay_close",f.pos)
	if combat:
		_track_targets(dt,session)
		_ai(dt,session)
	if session.c.primary:
		_fire(weapon,session)
	if session.c.secondary:
		_fire(secondary(),session)
	_projectiles(dt,session)
	if combat and targets.is_empty():
		if next_wave<0.:
			next_wave=4.31 if wave<MAX_WAVES else 1.56
			if wave<MAX_WAVES:
				session.notify("구역 확보  ·  다음 편대 접근 중",3.7)
				f.damage_part(Flight.Part.FRAME,-.22)
				rack.set_total(Rack.FLARE,flares+3,f)
				rack.set_total(HUNTER,ammo[HUNTER]+5,f)
				rack.set_total(ROCKET,ammo[ROCKET]+6,f)
		next_wave=maxf(0.,next_wave-dt)
		if next_wave==0.:
			if wave<MAX_WAVES:
				spawn_wave(session)
			elif not f.dead:
				session.score+=roundi(f.health*9.)
				session.victory=true
				session.finished=true
				session.profile.data.combat_best=maxi(session.profile.data.combat_best,session.score)
