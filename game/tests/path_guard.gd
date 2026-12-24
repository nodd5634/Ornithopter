extends SceneTree
const Planet=preload("res://scripts/planet.gd")
const Flight=preload("res://scripts/flight.gd")
const Guard=preload("res://scripts/path_guard.gd")
var checks:=0
var fails:=0

func check(ok:bool,title:String,value:Variant=null) -> void:
	checks+=1
	if not ok: fails+=1
	print("PASS " if ok else "FAIL ",title," | ",value)

func _initialize() -> void:
	var world:=Planet.new()
	var f:=Flight.new()
	var g:=Guard.new()
	f.start(world,world.site_pos(0),900.)
	f.vel=Vector3.FORWARD*84.
	var old:=Transform3D(f.axes,f.pos)
	g.scan(f,world)
	check(not is_finite(g.time) and g.horizon>2.,"clear air",g.horizon)
	var edge:=f.pos+f.axes*f.drive.tip(2,1.,f.span,f.airspeed)
	world.register_structure(edge+f.vel*1.33,Vector3(1.76,4.,2.))
	g.scan(f,world)
	check(g.wing>=4 and g.source=="구조물" and absf(g.time-1.33)<.14,"right wing hazard misses cockpit",g.message())
	f.span=0.
	g.scan(f,world)
	check(g.message().is_empty(),"stowed path clears obstacle")
	f.span=1.
	for i in range(4,8): f.damage_wing(i,1.)
	g.scan(f,world)
	check(g.message().is_empty(),"detached side cannot trigger")
	f.repair()
	var p:=f.pos+f.vel*.73
	world.rocks[Vector2i.ZERO]=[Vector4(p.x,p.y,p.z,2.)]
	g.scan(f,world)
	check(g.source=="암석" and g.wing<0 and g.time<.72,"nearer spire supersedes tower",g.message())
	check(old==Transform3D(f.axes,f.pos) and f.vel==Vector3.FORWARD*84. and f.health==100.,"advisory never changes controls or pose")
	world.rocks.clear()
	world.structures.clear()
	f.pos.y=world.ground(f.pos)+65.
	f.vel=Vector3.DOWN*51.
	g.scan(f,world)
	check(g.source=="지형" and g.time>1. and g.time<1.34,"vertical descent intersects dune",g.time)
	f.damage_part(Flight.Part.FCC,1.)
	g.scan(f,world)
	check(g.message().is_empty() and not g.point.is_finite(),"dead computer clears stale warning")
	f.repair()
	f.vel=Vector3.DOWN*8.
	g.scan(f,world)
	check(not is_finite(g.time) and g.samples==0,"normal vertical landing stays quiet")
	f.vel=Vector3.RIGHT*49.
	world.register_structure(f.pos+f.vel*.91,Vector3(2,7,3))
	g.scan(f,world)
	check(is_finite(g.time) and g.time<.94,"crosswind drift accounted for",g.message())
	f.on_ground=true
	g.scan(f,world)
	check(g.message().is_empty(),"parked inactive")
	print("PATH_GUARD %d/%d"%[checks-fails,checks])
	quit(1 if fails else 0)
