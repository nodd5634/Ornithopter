extends SceneTree
const Session = preload("res://scripts/sortie.gd")
const Profile = preload("res://scripts/profile.gd")
const Planet = preload("res://scripts/planet.gd")
var world: Planet
var s: Session
const DT := 1./120.
var failed:=0
var count:=0

func check(ok: bool, title: String, value: Variant) -> void:
	count+=1
	if not ok:
		failed+=1
	print("PASS " if ok else "FAIL ",title," ",value)

func start(mode: int) -> void:
	s=Session.new()
	s.init(world,Profile.new())
	s.begin(mode)

func tick(t: float) -> void:
	for j in roundi(t/DT):
		s.tick(DT)
		s.event_queue.clear()

func _initialize() -> void:
	world=Planet.new()
	start(Session.TRAINING)
	var prev:=-1
	for i in 120*110:
		if s.finished or s.f.dead:
			break
		var f:=s.f
		if s.phase!=prev:
			prev=s.phase
			print("  training ",s.phase+1," at ",snappedf(s.time,.1)," ",f.pos)
		s.c.clear()
		match s.phase:
			0:s.c.climb=1.
			2:s.c.strafe=1.
			3:s.c.yaw=1.
			4:s.c.pitch=1.
			5:
				s.c.bank=1.
				s.c.strafe=1.
			6:
				if f.gear_target:
					s.act("gear")
				s.c.drive=1.
				s.c.boost=true
			7:
				s.c.brake=true
				s.c.climb=1.
			8:
				if f.wing_target>.9:
					s.act("wings")
			9:
				if f.wing_target<.9:
					s.act("wings")
				s.c.brake=true
			10:
				if not f.gear_target:
					s.act("gear")
				s.c.brake=true
			11:s.c.climb=-1
		s.tick(DT)
		s.event_queue.clear()
	check(s.victory and s.phase==12 and s.f.on_ground and s.f.health>95., "lesson chain",[s.phase,s.time,s.f.height,s.f.health])
	start(Session.FREE)
	s.act("weather")
	tick(9.)
	check(s.storm>.99 and s.wind_peak>37., "enter storm",[s.storm,s.wind_peak])
	s.act("weather")
	tick(9.)
	check(s.storm<.01, "clear storm",s.storm)
	s.act("worm")
	tick(7.7)
	check(s.worm.active and s.worm.breaches==1 and s.worm.head_pos.y-world.ground(s.worm.head_pos)>125., "breach",s.worm.head_pos)
	s.f.pos=s.worm.head_pos
	s.f.hold_y=s.f.pos.y
	tick(.08)
	check(s.f.health<66. and s.f.vel.length()>9., "worm impact",[s.f.health,s.f.vel])
	s.f.pos+=Vector3.UP*220.
	s.f.hold_y=s.f.pos.y
	tick(14.)
	check(not s.worm.active and s.worm.threat==0., "burrow complete",s.worm.clock)
	start(Session.CINEMA)
	tick(8.)
	check(not s.hud and s.f.speed>24. and s.f.pos.z< -201., "film drift",s.f.pos)
	start(Session.SURVIVAL)
	tick(190.)
	check(s.f.dead and not s.victory,"survival failure",[s.f.last_cause,s.time])
	start(Session.SURVIVAL)
	prev=-1
	var closest:=INF
	for i in 120*190:
		if s.finished or s.f.dead:
			break
		if s.phase!=prev:
			prev=s.phase
			print("  relay ",s.phase+1," at ", snappedf(s.time,.1)," ",s.f.pos, " health ",s.f.health)
		steer()
		s.tick(DT)
		closest=minf(closest,s.f.height)
		s.event_queue.clear()
	check(s.victory and s.phase==10 and s.score>3500., "survival course",[s.time,s.phase,s.score,s.f.pos,s.f.last_cause,closest,s.wind_peak])
	print("MODES %d/%d"%[count-failed,count])
	quit(1 if failed else 0)

func steer() -> void:
	var f:=s.f
	var delta:=s.course.guide_point-f.pos
	var yaw:=wrapf(atan2(delta.x,-delta.z)-f.yaw,-PI,PI)
	s.c.clear()
	var yaw_base:=Basis(Vector3.UP,-f.yaw)
	var lv:=yaw_base.transposed()*f.vel
	var target:=(yaw_base.transposed()*Vector3(delta.x,0,delta.z).normalized())*minf(76.,delta.length()*.28)
	var requested:=(target-lv)*.061
	s.c.drive=clampf(-requested.z,-1,1)
	s.c.strafe=clampf(requested.x,-1,1)
	s.c.yaw=clampf(yaw*1.75,-1.,1.)
	s.c.climb=clampf(delta.y*.018-f.vel.y*.011,-.81,.81)
	if s.storm>.65 and s.battle.energy>28.:
		s.c.shield=true
