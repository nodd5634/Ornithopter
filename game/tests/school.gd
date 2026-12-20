extends SceneTree
const Session = preload("res://scripts/sortie.gd")
const Controls = preload("res://scripts/controls.gd")
const Profile = preload("res://scripts/profile.gd")
const Rig = preload("res://scripts/rig.gd")
const Planet = preload("res://scripts/planet.gd")
const Student = preload("res://tests/student.gd")
const DT:=1./120.
var count:=0
var fails:=0
var cam:=Rig.new()
var world:=Planet.new()
var s:Session
var u:Controls

func check(label:String, ok:bool, metric:Variant) -> void:
	count+=1
	if not ok:
		fails+=1
	print("PASS " if ok else "FAIL ",label," ",metric)

func start() -> void:
	s=Session.new()
	var p:=Profile.new()
	p.path=""
	p.options.acro=false
	p.options.manual=true
	p.options.bank_limit=35
	s.init(world,p)
	s.begin(Session.SCHOOL)
	u=Controls.new()
	u.init(p,cam)
	u.simulated=true
	u.practice=true

func _initialize() -> void:
	start()
	check("local assist preset",not s.f.manual and s.profile.options.manual and absf(rad_to_deg(s.f.bank_limit)-68.)<.001,s.f.bank_limit)
	for i in 120*7:
		s.tick(DT)
	check("no idle pass",s.phase==0 and not s.finished,s.progress)
	s.act("retry")
	check("safe entry",s.f.height>510 and s.f.vel.length()>85 and s.phase==0 and s.school.retries==1,s.f.height)
	for which in [true,false]:
		start()
		var student:=Student.new()
		student.right=which
		var prev:=-1
		var prevp:=-1
		for i in 120*97:
			if s.f.dead or s.finished:
				break
			if prev!=s.phase or prevp!=s.school.part or i%1200==0:
				prev=s.phase
				prevp=s.school.part
				if not which and s.phase==2 and prevp==1 and not s.school.retries:
					s.act("retry")
					u.reset()
					student.held=[]
					check("retry keeps progress",s.phase==2 and s.f.height>500. and s.school.part==0,s.phase)
				print(" %.1f #%d.%d   %d km/h   %d m  "%[s.time,s.phase,s.school.part,roundi(s.f.speed*3.6),roundi(s.f.height)],s.hint,"  ",s.school.readout)
			student.tick(s,u,DT)
			s.tick(DT)
			s.event_queue.clear()
		check("graduate "+("right" if which else "left"),s.victory and s.phase==4 and s.f.health==100. and s.profile.data.aerobatics==4 and s.score>3500,[s.time,s.phase,s.score,s.school.peak_g,s.f.health,s.school.retries])
	print("SCHOOL %d/%d"%[count-fails,count])
	cam.free()
	quit(1 if fails else 0)
