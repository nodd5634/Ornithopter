extends SceneTree

const Landscape = preload("res://scripts/landscape.gd")
var total := 0
var failed := 0

func check(ok: bool, label: String) -> void:
	total+=1
	if not ok: failed+=1
	print("PASS " if ok else "FAIL ",label)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var land := Landscape.new()
	root.add_child(land)
	land.material=ShaderMaterial.new()
	land.material.shader=Landscape.TERRAIN_SHADER
	land.atmosphere=ShaderMaterial.new()
	land.atmosphere.shader=Landscape.SKY_SHADER
	land.env=Environment.new()
	land.sun=DirectionalLight3D.new()
	land.add_child(land.sun)
	for hour in [0.,6.,12.,18.,23.]:
		land.set_day(hour,0.)
		var direction: Vector3=land.material.get_shader_parameter("sun_dir")
		check(direction.y>0.,"terrain key light stays above horizon at %s"%hour)
		check(direction.is_equal_approx(land.sun.global_basis.z),"terrain relief agrees with shadow light at %s"%hour)
	land.set_day(0.,0.)
	check(is_zero_approx(land.afterglow),"deep night has no sunset glow")
	land.set_day(18.,0.)
	check(land.afterglow>.5,"sunset retains twilight")
	land.set_day(18.,1.)
	check(is_zero_approx(land.afterglow),"storm masks twilight")
	land.blow(Vector3(10,0,-4),0.,Vector3(3,20,7),.8,.5)
	check(land.stream.is_equal_approx(Vector2(5.5,-2.2)),"sand follows signed world wind")
	land.blow(Vector3(-10,0,4),1.,Vector3.ZERO,0.,.5)
	check(land.stream.is_zero_approx(),"wind reversal retraces displacement")
	var previous := land.stream
	land.blow(Vector3(500,0,500),1.,Vector3.ZERO,0.,0.)
	check(land.stream==previous,"zero elapsed time preserves sand phase")
	check(is_equal_approx(land.material.get_shader_parameter("sand_strength"),1.),"storm reaches full sand strength")
	land.queue_free()
	print("ENVIRONMENT %d/%d"%[total-failed,total])
	quit(1 if failed else 0)
