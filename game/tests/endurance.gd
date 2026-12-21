extends SceneTree
const Tour = preload("res://tests/flight_run.gd")
const Planet = preload("res://scripts/planet.gd")
const Flight = preload("res://scripts/sortie.gd")
const Profile = preload("res://scripts/profile.gd")
func _initialize() -> void:
	var s:=Flight.new()
	s.init(Planet.new(),Profile.new())
	s.begin(Flight.FREE,0,380.)
	var tour:=Tour.new()
	tour.setup(s,"tour",0.)
	var low:=INF
	var radius:=0.
	for i in range(120*609):
		tour.pilot(s,null,1./120.)
		s.tick(1./120.)
		if (i%120==0 and s.f.height<84.) or s.f.dead:
			print("SAMPLE ",snappedf(s.time,.1)," ",s.f.pos," agl=",snappedf(s.f.height,.1)," vel=",s.f.vel," roll=",snappedf(s.f.bank,.01)," pitch=",snappedf(s.f.pitch,.01)," climb=",s.c.climb," lift=",snappedf(s.f.lift_fraction,.01)," trim=",s.f.wings.peak," ",s.f.last_cause)
		low=minf(low,s.f.height)
		radius=maxf(radius,Vector2(s.f.pos.x,s.f.pos.z).length())
		s.event_queue.clear()
		if s.f.dead or not s.f.pos.is_finite():
			break
	var ok:=s.time>608. and not s.f.dead and low>36.
	print("ENDURANCE ", "1/1" if ok else "0/1", " elapsed=",s.time," min_agl=",low," radius=",radius," distance=",s.total_distance," hp=",s.f.health," cycles=",tour.changes)
	quit(0 if ok else 1)
