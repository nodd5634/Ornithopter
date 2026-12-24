extends SceneTree

const Planet=preload("res://scripts/planet.gd")
const Flight=preload("res://scripts/flight.gd")
const Airframe=preload("res://scripts/airframe.gd")
var total:=0
var failed:=0

func check(ok:bool,label:String) -> void:
	total+=1
	if not ok: failed+=1
	print("PASS " if ok else "FAIL ",label)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var world:=Planet.new()
	var f:=Flight.new()
	f.start(world,Vector3.ZERO,120.)
	var model:=Airframe.new()
	root.add_child(model)
	model.build(null)
	var cmd:=Flight.Command.new()
	for i in 180: f.step(1./120.,cmd,world)
	model.animate(f,1./60.)
	check(model.fans.size()==8 and model.shades.size()==8,"eight independent swept wings and shadows")
	f.damage_wing(0,1.)
	f.damage_wing(3,1.,2)
	for i in 4: f.step(1./120.,cmd,world)
	var before:=f.orientation
	var position:=f.pos
	var phases:=f.drive.blade_phase.duplicate()
	model.animate(f,1./60.)
	check(not model.wings[0].visible and not model.fans[0].visible and not model.shades[0].visible,"destroyed wing has no skin, sweep or shadow")
	check(model.wings[1].visible,"destroyed upper wing preserves its lower partner")
	check(model.wings[3].visible and not model.fans[3].visible,"stalled motor retains blade without powered sweep")
	check(model.fans[2].visible,"stalled lower motor preserves powered upper partner")
	check(f.orientation==before and f.pos==position and f.drive.blade_phase==phases,"rendering leaves physical pose and phases untouched")
	check(model.global_position.is_equal_approx(f.pos),"render root preserves weapon hardpoint position")
	f.damage_part(Flight.Part.ENGINE,.6)
	check(is_equal_approx(f.component_health(2),1.),"engine damage never aliases a starboard wing channel")
	f.damage_component(Flight.TAIL,.7)
	check(is_equal_approx(f.parts[Flight.Part.TAIL],.3) and is_equal_approx(f.parts[Flight.Part.GEAR],1.),"tail and landing gear remain distinct parts")
	f.repair()
	check(f.wings.blades.all(func(b): return not b.broken and b.motor==1.) and f.parts.count(1.)==f.parts.size(),"hangar repair restores both part models through one state")
	f.span=0.
	f.damage_wing(1,1.,1)
	for i in 145: f.step(1./120.,cmd,world)
	model.animate(f,1./60.)
	check(not model.fans[0].visible and not model.fans[3].visible and model.fans[6].visible,
		"fold interlock suppresses only the stowed side")
	check(model.yokes[0].transform.is_equal_approx(f.drive.yoke(0,0.,f.airspeed)) and
		model.yokes[0].basis.x.z<-.84 and absf(model.yokes[2].basis.x.z)<.4,
		"articulated left and right shafts follow individual extension")
	var wake:=preload("res://scripts/wake.gd").new()
	root.add_child(wake)
	wake.create(null)
	f.repair()
	for i in 145: f.step(1./120.,cmd,world)
	f.airspeed=145.
	f.g_load=3.6
	for i in 14:
		f.pos.z-=2.
		wake.update(f,f.pos+Vector3.BACK*30.,.021,.0)
	check(wake.ribbon.get_surface_count()==4,"four independent aft vortex sheets")
	f.damage_wing(3,1.)
	wake.update(f,f.pos+Vector3.BACK*30.,.021,.0)
	check(wake.ribbon.get_surface_count()==3,"lost foil cannot keep drawing a vortex")
	wake.free()
	model.free()
	print("UNIFIED %d/%d"%[total-failed,total])
	quit(1 if failed else 0)
