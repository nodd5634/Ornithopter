extends SceneTree
const Tracks=preload("res://scripts/imprints.gd")
const Planet=preload("res://scripts/planet.gd")
const Flight=preload("res://scripts/flight.gd")
const Terrain=preload("res://shaders/terrain.gdshader")
const DT:=1./120.
var tests:=0
var failed:=0

func check(ok:bool,title:String,value:Variant=null) -> void:
	tests+=1
	if not ok: failed+=1
	print("PASS " if ok else "FAIL ",title," | ",value)

func _initialize() -> void:
	var world:=Planet.new()
	var f:=Flight.new()
	var tracks:=Tracks.new()
	var mat:=ShaderMaterial.new()
	mat.shader=Terrain
	f.start(world,world.site_pos(0))
	tracks.step(f,world,0.,DT)
	check(tracks.history.is_empty(),"no sand on deck")
	f.pos=Vector3(-5,114.31,-50)
	f.on_ground=false
	tracks.step(f,world,0.,DT)
	check(tracks.history.is_empty(),"no footprint during hover")
	f.on_ground=true
	f.last_impact=5.
	tracks.step(f,world,0.,DT)
	check(tracks.current.pressure>.96 and not tracks.current.belly,"hard skid contact")
	for i in 48:
		f.pos.z-=.1
		tracks.step(f,world,0.,DT)
	tracks.publish(mat,f.pos)
	check(tracks.history.size()==1 and absf(tracks.strokes[0].y+2.4)<.01,"straight scrape compacted",tracks.strokes[0])
	f.pos.x+=.34
	tracks.step(f,world,0.,DT)
	check(tracks.history.size()==2,"lateral skid keeps original heading")
	f.gear=0.
	tracks.step(f,world,0.,DT)
	check(tracks.history.size()==3 and tracks.current.belly,"belly scrape starts separate stroke")
	f.on_ground=false
	tracks.step(f,world,0.,DT)
	var prior:=tracks.history.back() as Tracks.Mark
	f.on_ground=true
	f.pos.x+=5.
	tracks.step(f,world,0.,DT)
	check(tracks.current.from.distance_to(prior.to)>4.,"no line through air")
	for i in 20:
		f.pos.z-=.5
		f.orient(Basis(Vector3.UP,.1*i))
		tracks.step(f,world,0.,DT)
	check(tracks.history.size()==Tracks.LIMIT,"bounded history")
	tracks.publish(mat,f.pos+Vector3.RIGHT*600.)
	check(mat.get_shader_parameter("stamp_count")==0,"far culling")
	tracks.publish(mat,f.pos)
	check(mat.get_shader_parameter("stamp_count")==Tracks.LIMIT,"restored after observer returns")
	f.on_ground=false
	tracks.step(f,world,0.,22.)
	check(not tracks.history.is_empty() and tracks.history.back().strength()>0.,"calm sand persists")
	tracks.step(f,world,1.,15.)
	check(tracks.history.is_empty(),"storm scours exposed prints")
	f.on_ground=true
	tracks.step(f,world,0.,DT)
	tracks.reset()
	tracks.publish(mat,f.pos)
	check(tracks.history.is_empty() and mat.get_shader_parameter("stamp_count")==0,"sortie reset clears shader")
	print("IMPRINTS %d/%d"%[tests-failed,tests])
	quit(1 if failed else 0)
