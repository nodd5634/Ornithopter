extends SceneTree
const Session=preload("res://scripts/sortie.gd")
const Planet=preload("res://scripts/planet.gd")
const Profile=preload("res://scripts/profile.gd")
const DT:=1./120.
var s:=Session.new()
var world:=Planet.new()
var settings:=Profile.new()
var cleared:=false

const Sites=preload("res://scripts/sites.gd")
const Rocks=preload("res://scripts/rocks.gd")
var sites:=Sites.new()
var rocks:=Rocks.new()
var outbound:=false
var margin:=0.
var total:=0
var failed:=0

func check(ok:bool,title:String,value:Variant=null) -> void:
	total+=1
	if not ok: failed+=1
	print("PASS " if ok else "FAIL ",title," | ",value)

func _initialize() -> void:
	process_frame.connect(run,CONNECT_ONE_SHOT)

func run() -> void:
	root.add_child(sites)
	root.add_child(rocks)
	sites.create(world,null)
	rocks.init(world,null)
	settings.path=""
	s.init(world,settings)
	boundaries()
	settings=Profile.new()
	settings.path="user://route-test-%d-%d.cfg"%[OS.get_process_id(),Time.get_ticks_usec()]
	s.init(world,settings)
	for i in 8:
		outbound=false
		cleared=false
		s.begin(0,i,110. if i==0 else 0.)
		s.weather_mode=0 if i==6 else 1
		margin=310. if i==6 else (72. if i==0 else 133.)
		var max_wind:=0.
		s.rescue.start(s,i)
		for j in 120*265:
			if not s.rescue.active or s.f.dead: break
			if j%30==0: rocks.track(s.f.pos)
			navigate()
			s.tick(DT)
			s.event_queue.clear()
			max_wind=maxf(max_wind,s.f.wind.length())
		if i==6: check(max_wind>32.,"departed in crosswinds",max_wind)
		check(not s.rescue.active and not s.f.dead and (s.profile.data.sectors & (1<<i))!=0 and s.f.touchdown_count>0,
			"control-only round trip %d"%i,[s.time,s.f.last_cause,s.f.health,s.f.touchdown_count])
	check(settings.data.sectors==255 and settings.data.rescues==8,"eight contract completion flags",settings.data.sectors)
	var copy:=Profile.new()
	var ok:=settings.write()
	copy.read(settings.path)
	check(ok and copy.data.rescues==8 and copy.data.rescue_7==settings.data.rescue_7 and copy.data.rescue_7>0,"isolated time record survives reload")
	if ok: DirAccess.remove_absolute(ProjectSettings.globalize_path(settings.path))
	print("RESCUE %d/%d"%[total-failed,total])
	quit(1 if failed else 0)

func boundaries() -> void:
	s.begin(Session.COMBAT)
	check(not s.rescue.start(s,0),"restricted to free flight")
	s.begin(Session.FREE)
	var job:=s.rescue
	check(not job.start(s,-1) and not job.start(s,8),"invalid site ignored")
	check(job.start(s,2) and not job.start(s,1) and job.peak>850.,"single route with terrain preview",job.peak)
	var f:=s.f
	f.pos=job.signal_point+Vector3.UP*16.
	f.height=14.
	check(job.eligible(f),"stable hover engages")
	f.pos.x+=10.
	check(not job.eligible(f),"beyond hook radius")
	f.pos.x-=10.
	f.vel=Vector3.RIGHT*4.6
	check(not job.eligible(f),"crossing too fast")
	f.vel=Vector3.UP*2.6
	check(not job.eligible(f),"climbing too fast")
	f.vel=Vector3.ZERO
	f.orient(Basis(Vector3.BACK,.5))
	check(not job.eligible(f),"excess bank")
	f.orient(Basis.IDENTITY)
	f.damage_part(Session.Flight.Part.POWER,1.)
	check(not job.eligible(f),"power loss disables winch")
	f.repair()
	var m:=f.mass
	var cg:=f.center
	for i in 221: job.tick(s,DT)
	check(f.cabin_mass>0. and f.cabin_mass<job.LOAD and cg.distance_to(f.center)>.004,"pickup changes balance gradually",f.cabin_mass)
	f.pos.y+=12.
	for i in 90: job.tick(s,DT)
	check(is_zero_approx(job.reel) and is_equal_approx(m,f.mass),"altitude loss releases unfinished lift")
	f.pos.y-=12.
	for i in 244: job.tick(s,DT)
	check(job.cancel(s) and not job.active and s.objective.is_empty() and is_equal_approx(m,f.mass),"abort removes temporary load")
	job.start(s,2)
	for i in 610: job.tick(s,DT)
	check(job.aboard and not job.cancel(s) and absf(f.mass-m-job.LOAD)<.01,"cannot discard passenger")
	s.battle.rack.consume(0,f)
	var after:=f.mass
	check(after<m+job.LOAD and after>m+job.LOAD-.2,"rack preserves cabin load")
	f.gear=1.
	f.on_ground=true
	f.pos=world.site_pos(1)+Vector3.UP*2.31
	for i in 250: job.tick(s,DT)
	check(is_zero_approx(job.secure) and job.active,"wrong station rejected")
	f.pos=job.deck+Vector3.UP*2.31
	for i in 180: job.tick(s,DT)
	f.vel=Vector3.FORWARD*2.
	job.tick(s,DT)
	check(is_zero_approx(job.secure) and job.active,"motion resets transfer dwell")
	f.vel=Vector3.ZERO
	for i in 251: job.tick(s,DT)
	check(not job.active and absf(f.mass-after+job.LOAD)<.01 and settings.data.sectors==4 and settings.data.rescues==1,"unload once and retain used ammo")
	s.begin(Session.FREE)
	check(not s.rescue.active and is_zero_approx(s.f.cabin_mass),"sortie starts empty")

## Test pilot with only normalized stick, brake and gear inputs.
func navigate() -> void:
	var f:=s.f
	var c:=s.c
	var job:=s.rescue
	var delta:=job.offset(f)
	var d:=delta.length()
	var yaw:=wrapf(atan2(delta.x,-delta.y)-f.yaw,-PI,PI)
	var bearing:=delta.rotated(-f.yaw)
	var speed:=Vector2(f.vel.x,f.vel.z).rotated(-f.yaw)
	var level:=job.target().y
	c.clear()
	if job.aboard and not cleared:
		cleared=f.pos.y>job.peak+margin-(52. if job.site==6 else (19. if job.site==0 else 33.))
	if not job.aboard and not outbound:
		outbound=f.pos.y>job.peak+margin-(52. if job.site==6 else (19. if job.site==0 else 33.))
	if f.height>75. and f.gear_target and not job.aboard: s.act("gear")
	if d>65.:
		c.yaw=clampf(yaw*1.45,-1.,1.)
	var ready:=(outbound if not job.aboard else cleared) and (absf(yaw)<.22 or d<65.)
	if not ready:
		c.brake=true
	elif d<(5.3 if not job.aboard else 9.):
		c.brake=true
	else:
		var wanted:=minf(81.,minf(sqrt(17.*d),d*.58))
		if speed.length()>wanted+2. or (-speed.y>wanted and d<50.):
			c.brake=true
		else:
			c.drive=clampf((-bearing.normalized().y*wanted+speed.y)*.14,-1.,1.)
			c.strafe=clampf((bearing.normalized().x*wanted-speed.x)*.31,-1.,1.)
	var y:=level+(2.6 if job.aboard else 16.)
	if d>16.: y=lerpf(y,job.peak+margin,smoothstep(16.,106.,d))
	if job.aboard and d<63. and not f.gear_target: s.act("gear")
	if job.aboard and d<10. and speed.length()<3. and (f.height<26. or job.site==0):
		c.climb=-.19 if not f.on_ground else 0.
	elif absf(y-f.pos.y)>1.: c.climb=clampf((y-f.pos.y)*.032,-.85,1.)
