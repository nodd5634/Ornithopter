extends Node3D

## Bounded multimesh stream. The hash depends on the tile itself, never load order.
const Planet = preload("res://scripts/planet.gd")
const Kit = preload("res://scripts/fabricator.gd")
const ROCK_SHADER = preload("res://shaders/rocks.gdshader")
const CELL := 256
var world: Planet
var material_rock := ShaderMaterial.new()
var templates: Array[ArrayMesh] = []
var active: Dictionary = {}
var pending: Array[Vector2i] = []
var center := Vector2i(99999,99999)
var radius := 3
var density := 1.

func init(p: Planet, grain: Texture2D) -> void:
	world = p
	material_rock.shader=ROCK_SHADER
	material_rock.set_shader_parameter("grain",grain)
	for i in 6:
		templates.append(_model(401+i*11,i%3))

func set_quality(level: int) -> void:
	radius = [2,3,3,4][level]
	density = [.48,.72,1.,1.38][level]
	for node in active.values():
		node.queue_free()
	active.clear()
	world.rocks.clear()
	center = Vector2i(99999,99999)

func _model(seed_value: int, style: int) -> ArrayMesh:
	var k := Kit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed=seed_value
	var n := 7+style
	var profile := [.93,1.07,.88,.84,.58]
	var heights := [-1.,-.06,.23,.64,.98]
	var previous := PackedVector3Array()
	var taper := rng.randf_range(-.37,.37)
	for layer in 5:
		var pts := PackedVector3Array()
		for j in n:
			var a := TAU*j/n + rng.randf_range(-.09,.09)
			var r: float = profile[layer]*rng.randf_range(.81,1.22)
			var y: float = heights[layer]+rng.randf_range(-.09,.09)
			pts.append(Vector3(cos(a)*r+taper*y,y+sin(a)*.091,sin(a)*r*.87))
		if layer>0:
			for j in n:
				var next := (j+1)%n
				var tone := rng.randf_range(.51,.89)
				var out := pts[j]+pts[next]
				out.y=0
				k.quad(previous[j],pts[j],pts[next],previous[next],Color(tone,tone,tone),out)
		previous=pts
	k.panel(previous,Color(.77,.77,.77),Vector3.UP)
	return k.mesh()

func _populate(id: Vector2i) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)+24191
	var sn := rng.randi_range(0,5)
	var node := MultiMeshInstance3D.new()
	node.name = "scree_%d_%d"%[id.x,id.y]
	var mm := MultiMesh.new()
	mm.mesh = templates[sn]
	mm.transform_format=MultiMesh.TRANSFORM_3D
	var transforms: Array[Transform3D] = []
	var solids := []
	for i in ceili(17*density):
		var u := Vector2(rng.randf_range(6.,250.),rng.randf_range(6.,250.))
		var p := Vector2(id*CELL)+u
		var base := world.stone(p.x,p.y)
		var close := false
		for site in Planet.SITES:
			if p.distance_squared_to(site)<16384.:
				close=true
				break
		if close:
			continue
		var norm := world.normal_at(Vector3(p.x,0,p.y),6.)
		var rocky := clampf(base+1.8*(1.-norm.y),0.,1.)
		if rng.randf()>.34+rocky:
			continue
		var biggest := (.28+pow(rng.randf(),3.0)*(2.36+11.35*rocky))*(.64+rocky)
		if rocky>.42:
			biggest += rng.randf_range(1.25,7.48)
		var count := 4+rng.randi_range(1,8)
		for j in count:
			var point := p
			if j>0:
				point += Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(.26,6.)*(1.+biggest*.51)
			var r := biggest if j==0 else biggest*rng.randf_range(.054,.52)
			if r<.1:
				continue
			var y := r*rng.randf_range(.48,1.12)
			var scale3 := Vector3(r*rng.randf_range(.82,1.35),y,r*rng.randf_range(.61,1.3))
			var basis3 := Basis(Vector3.UP,rng.randf()*TAU)*Basis(Vector3.FORWARD,rng.randf_range(-.34,.34))*Basis.from_scale(scale3)
			var pos := Vector3(point.x,world.height_at(point.x,point.y)-y*.136,point.y)
			transforms.append(Transform3D(basis3,pos-Vector3(id.x*CELL,0,id.y*CELL)))
			if y>2.:
				solids.append(Vector4(pos.x,pos.y,pos.z,minf(y,r)*.86))
	world.rocks[id]=solids
	mm.instance_count=transforms.size()
	for j in transforms.size():
		mm.set_instance_transform(j,transforms[j])
	node.multimesh=mm
	node.material_override=material_rock
	node.position=Vector3(id.x*CELL,0,id.y*CELL)
	node.visibility_range_end=(radius-.18)*CELL
	node.visibility_range_end_margin=95.
	node.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(node)
	active[id]=node

func track(p: Vector3, populate_all:=false) -> void:
	var next := Vector2i(floori(p.x/CELL),floori(p.z/CELL))
	if next!=center:
		center=next
		pending.clear()
		for cell in active.keys():
			var d: Vector2i = (center-cell).abs()
			if maxi(d.x,d.y)>radius:
				active[cell].queue_free()
				active.erase(cell)
				world.rocks.erase(cell)
		# Start the next frame with the centre tile already resident.
		for l in range(0,radius+1):
			for x in range(-l,l+1):
				for z in range(-l,l+1):
					if maxi(absi(x),absi(z))!=l:
						continue
					var cell := center+Vector2i(x,z)
					if not active.has(cell):
						pending.append(cell)
	var limit := pending.size() if populate_all else mini(pending.size(),2)
	for j in limit:
		_populate(pending.pop_front())
