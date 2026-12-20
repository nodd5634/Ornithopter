extends Node3D

const Planet = preload("res://scripts/planet.gd")
const TERRAIN_SHADER = preload("res://shaders/terrain.gdshader")
const SKY_SHADER = preload("res://shaders/sky.gdshader")
var planet: Planet
var material: ShaderMaterial
var atmosphere: ShaderMaterial
var sun: DirectionalLight3D
var env: Environment
var rings: Array[MeshInstance3D] = []
var grain: ImageTexture
var sun_vector := Vector3(-.50,.36,-.63).normalized()
var quality := 2
var last_storm := -1.0
var last_hour := -1.0

func create(p: Planet) -> void:
	planet = p
	var map := Image.create_from_data(4096,4096,false,Image.FORMAT_RGBA8,p.bytes)
	var detail := Image.create_from_data(1024,1024,false,Image.FORMAT_RGBA8,FileAccess.get_file_as_bytes("res://assets/world/grain.bin"))
	detail.generate_mipmaps()
	grain = ImageTexture.create_from_image(detail)
	material = ShaderMaterial.new()
	material.shader = TERRAIN_SHADER
	material.set_shader_parameter("survey",ImageTexture.create_from_image(map))
	material.set_shader_parameter("grain",grain)
	_make_lods(128)
	var we := WorldEnvironment.new()
	env = Environment.new()
	we.environment = env
	add_child(we)
	atmosphere = ShaderMaterial.new()
	atmosphere.shader = SKY_SHADER
	atmosphere.set_shader_parameter("noise_map",grain)
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = atmosphere
	env.sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_sky_contribution = .5
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = .96
	env.tonemap_white = 5.0
	env.fog_enabled = true
	env.fog_sky_affect = 0
	env.fog_light_energy = 1.05
	env.fog_sun_scatter = .09
	env.glow_enabled = true
	env.glow_intensity = .54
	env.glow_strength = .95
	env.glow_bloom = .025
	env.glow_hdr_threshold = 1.25
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.058
	env.adjustment_saturation = .97
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.light_specular = .47
	sun.shadow_bias = .035
	sun.shadow_normal_bias = .93
	sun.directional_shadow_max_distance = 560.
	sun.directional_shadow_split_1 = .043
	sun.directional_shadow_split_2 = .155
	sun.directional_shadow_split_3 = .40
	sun.directional_shadow_blend_splits = true
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(sun)
	set_day(16.55,0.0)

func _make_lods(half: int) -> void:
	for ring in rings:
		ring.queue_free()
	rings.clear()
	var core := _patch(half,false)
	var skirt := _patch(half,true)
	material.set_shader_parameter("grid_size",float(half))
	for level in 7:
		var m := MeshInstance3D.new()
		m.name = "Terrain_%d"%level
		m.mesh = core if level==0 else skirt
		m.material_override = material
		var step := 3.0*pow(2.0,level)
		m.scale = Vector3(step,1.0,step)
		m.custom_aabb = AABB(Vector3(-half,-20,-half),Vector3(half*2,2100,half*2))
		if level>2:
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
		rings.append(m)

func _patch(n: int, hollow: bool) -> ArrayMesh:
	var size := 2*n+1
	var half := n>>1
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	vertices.resize(size*size)
	indices.resize((4*n*n-(n*n if hollow else 0))*6)
	var cursor := 0
	for z in range(-n,n+1):
		for x in range(-n,n+1):
			var i := (z+n)*size+x+n
			vertices[i] = Vector3(x,0,z)
			if z==n or x==n:
				continue
			if hollow and z>=-half and z<half and x>=-half and x<half:
				continue
			indices[cursor]=i
			indices[cursor+1]=i+1
			indices[cursor+2]=i+size
			indices[cursor+3]=i+size
			indices[cursor+4]=i+1
			indices[cursor+5]=i+size+1
			cursor += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

func track(observer: Vector3) -> void:
	var center := Vector3(snappedf(observer.x,6.0),0,snappedf(observer.z,6.0))
	if center != rings[0].position:
		for m in rings:
			m.position = center

func set_day(hour: float, storm: float) -> void:
	if absf(hour-last_hour)<.007 and absf(storm-last_storm)<.002:
		return
	last_hour=hour
	last_storm=storm
	var angle := (hour-12.0)*PI/12.0
	var altitude := cos(angle)*.91
	var light := smoothstep(-.15,.29,altitude)
	var noon := smoothstep(.03,.78,altitude)
	sun_vector = Vector3(-sin(angle),altitude,-.54+sin(angle)*.15).normalized()
	var sky_top := Color("080e21").lerp(Color("445466").lerp(Color("194969"),noon),light)
	var haze := Color("5f6578").lerp(Color("ffb672").lerp(Color("f3dfbd"),noon),light)
	var solar_color := Color("ef9250").lerp(Color("ffecc6"),smoothstep(-.025,.52,altitude))
	haze = haze.lerp(Color("ba793c"),storm)
	material.set_shader_parameter("sun_dir",sun_vector)
	atmosphere.set_shader_parameter("solar",sun_vector)
	atmosphere.set_shader_parameter("sunlight",solar_color)
	atmosphere.set_shader_parameter("horizon",haze)
	atmosphere.set_shader_parameter("zenith",sky_top)
	atmosphere.set_shader_parameter("daylight",light)
	atmosphere.set_shader_parameter("storm",storm)
	sun.light_color = solar_color if altitude>0 else Color("9ab1e5")
	sun.light_energy = (.25 + light*1.41 + noon*.54)*(1.0-.87*storm)
	var sd := sun_vector if altitude>0.0 else -sun_vector
	sun.look_at_from_position(sd*100.,Vector3.ZERO,Vector3.UP)
	env.ambient_light_color = Color("8496bb").lerp(Color("afc5dd"),light).lerp(Color("ffc988"),storm)
	env.ambient_light_energy = .23 + .355*light + .16*storm
	env.fog_light_color = haze.lerp(Color("ab9386"),.235*(1.-storm))
	env.fog_density = .000169 + pow(storm,2.5)*.0092
	env.fog_light_energy = .20 + .51*light
