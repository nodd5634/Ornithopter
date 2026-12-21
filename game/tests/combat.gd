extends SceneTree
const Session = preload("res://scripts/sortie.gd")
const Profile = preload("res://scripts/profile.gd")
const Planet = preload("res://scripts/planet.gd")
const Battle = preload("res://scripts/battle.gd")
var world: Planet
var settings: Profile
var s: Session
var b: Battle
var failed:=0
var count:=0
const DT:=1./120.

func check(ok: bool, text: String, value: Variant=null) -> void:
	count+=1
	if not ok:
		failed+=1
	print("PASS " if ok else "FAIL ",text," | ",value)

func start(mode:=0) -> void:
	s=Session.new()
	s.init(world,settings)
	s.begin(mode)
	b=s.battle

func advance(seconds: float) -> void:
	for i in roundi(seconds/DT):
		s.tick(DT)
		s.event_queue.clear()

func _initialize() -> void:
	world=Planet.new()
	settings=Profile.new()
	for kind in 4:
		start()
		var unit := b.add_contact(s.f.pos+Vector3.FORWARD*206.,true)
		b._select_best()
		advance(.72)
		b._track_targets(.72,s)
		b.weapon=kind
		s.c.primary=true
		advance(.84 if kind in [0,3] else .1)
		s.c.primary=false
		advance(1.7 if kind==2 else 1.)
		check(b.fired[kind]>0 and b.hits>0 and unit.dead and b.destroyed==1, "weapon #%d damage"%kind,[b.fired,b.hits,b.energy,unit.hp])
		check(b.energy<100. if kind==3 else b.ammo[kind]<Battle.PAYLOAD[kind],"weapon cost",b.ammo)
	start()
	s.c.secondary=true
	advance(.69)
	check(b.ammo[2]==13 and b.rounds.size()==1,"secondary rocket recharge",[b.ammo,b.rounds.size()])
	s.c.clear()
	s.act("cycle")
	check(b.weapon==0 and b.auxiliary==1,"cycle secondary only",b.secondary_name())
	s.c.shield=true
	advance(.21)
	b.strike_player(30.,"check",s)
	check(b.shield and b.energy<70. and s.f.health==100.,"energy shield",[b.energy,s.f.health])
	b.strike_player(60.,"overflow",s)
	check(not b.shield and s.f.health<100. and s.f.health>50.,"shield overload",[b.energy,s.f.health])
	s.c.clear()
	advance(4)
	check(b.energy>40.,"energy recharge",b.energy)
	start()
	var r := b._spawn(Battle.ENEMY_TRACK,s.f.pos-Vector3.FORWARD*236.,Vector3.FORWARD*171.,20,4.,null)
	advance(.38)
	check(b.locked_inbound,"incoming warning")
	s.act("flare")
	advance(1.6)
	check(b.evaded==1 and r.confused and b.flares==7 and s.f.health==100.,"decoy",[b.evaded,b.flares,s.f.health])
	start(2)
	var old := b.targets[0].pos
	advance(1.41)
	check(b.locked and b.targets[0].pos.distance_to(old)>21,"AI intercept + lock",[b.lock_progress,old,b.targets[0].pos])
	var primary := b.focus
	s.act("lock")
	check(primary!=b.focus and not b.locked,"contact switching",b.focus.id)
	advance(15.)
	check(b.enemy_fired>0 and s.f.health<100.,"AI attacks",[b.enemy_fired,s.f.health])
	start()
	var shield_wall := s.f.pos+Vector3.FORWARD*115
	world.register_structure(shield_wall,Vector3(32,50,31))
	var e := b.add_contact(s.f.pos+Vector3.FORWARD*221.,true)
	b._select_best()
	b._track_targets(1.,s)
	s.c.primary=true
	advance(1.1)
	check(not b.locked and e.hp==e.full,"structure blocks sensors and fire",[b.locked,e.hp])
	world.structures.clear()
	start()
	s.c.primary=true
	b.ammo[0]=1
	advance(.5)
	check(b.ammo[0]==0 and b.fired[0]==1,"magazine floor",b.fired)
	start(2)
	for i in 120*180:
		if s.finished or s.f.dead:
			break
		auto_pilot()
		s.tick(DT)
		s.event_queue.clear()
	check(s.victory and b.destroyed==12 and b.wave==3,"three-wave mission",[s.time,b.destroyed,b.wave,s.score,s.f.health,b.fired,b.enemy_fired])
	print("COMBAT %d/%d"%[count-failed,count])
	quit(1 if failed else 0)

func auto_pilot() -> void:
	s.c.clear()
	s.c.steady=true
	if b.locked_inbound:
		s.act("flare")
	if b.focus==null:
		s.c.shield=b.energy>45.
		return
	var delta := b.focus.pos-s.f.pos
	var desired := delta.normalized()
	var difference := wrapf(atan2(desired.x,-desired.z)-s.f.yaw,-PI,PI)
	var elev := asin(desired.y)-s.f.pitch
	s.c.yaw=clampf(difference*2.53,-1,1)
	s.c.pitch=clampf(elev*3.1,-1,1)
	if b.locked and b.ammo[2]>0 and delta.length()>310.:
		s.c.secondary=true
	if s.f.forward.dot(desired)>.989 and delta.length()<1250:
		s.c.primary=true
	if not b.focus.visible_to_player:
		s.c.climb=.65
	else:
		s.c.shield=b.energy>29.
