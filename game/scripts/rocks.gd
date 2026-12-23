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
enum {BOULDER, SLAB, SPIRE}
## Broad mineral regions: ochre, grey and dark basalt, blended across kilometres.
const REGION_TINTS := [Color(1.,1.,1.),Color(.82,.86,.9),Color(.62,.58,.56)]

func init(p: Planet, grain: Texture2D) -> void:
	world = p
	material_rock.shader=ROCK_SHADER
	material_rock.set_shader_parameter("grain",grain)
	# 0-5 rounded boulders (1.1), 6-8 layered slabs, 9-11 weathered spires.
	for i in 6:
		templates.append(_model(401+i*11,i%3))
	for i in 3:
		templates.append(_model(613+i*7,i,SLAB))
	for i in 3:
		templates.append(_model(829+i*13,i,SPIRE))

func set_quality(level: int) -> void:
	radius = [2,3,3,4][level]
	density = [.48,.72,1.,1.38][level]
	for node in active.values():
		node.queue_free()
	active.clear()
	world.rocks.clear()
	center = Vector2i(99999,99999)

func _model(seed_value: int, style: int, family := BOULDER) -> ArrayMesh:
	var k := Kit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed=seed_value
	var n := 7+style
	var profile := [.93,1.07,.88,.84,.58]
	var heights := [-1.,-.06,.23,.64,.98]
	if family==SLAB:
		# Stacked ledges: a wide lip, a step back and a flat top.
		profile = [1.,1.04,.86,.9,.74]
		heights = [-1.,-.38,-.3,.52,.98]
	elif family==SPIRE:
		profile = [1.05,.86,.62,.47,.2]
		heights = [-1.,-.42,.18,.7,1.]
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

func region(x: float, z: float) -> Color:
	var a := .5+.5*sin(x*.00071+z*.00023+1.7)*cos(z*.00052-x*.00017)
	var b := .5+.5*sin(z*.00093+x*.00041+4.1)
	var tint: Color = REGION_TINTS[0].lerp(REGION_TINTS[1],smoothstep(.55,.85,a))
	return tint.lerp(REGION_TINTS[2],smoothstep(.62,.9,b))

func _populate(id: Vector2i) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)+24191
	# One shape of each family per tile; clusters pick by terrain.
	var picks := [rng.randi_range(0,5),6+rng.randi_range(0,2),9+rng.randi_range(0,2)]
	var node := Node3D.new()
	node.name = "scree_%d_%d"%[id.x,id.y]
	var groups := [[],[],[]]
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
		var family := BOULDER
		var roll := rng.randf()
		if rocky>.42 and roll<.22+.3*rocky:
			family = SPIRE
		elif roll>.62-.2*rocky:
			family = SLAB
		var tint := region(p.x,p.y)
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
			# Scree around a spire or slab is broken boulders.
			var kind := family if j==0 else BOULDER
			var y := r*rng.randf_range(.48,1.12)
			var scale3 := Vector3(r*rng.randf_range(.82,1.35),y,r*rng.randf_range(.61,1.3))
			if kind==SLAB:
				y = r*rng.randf_range(.22,.42)
				scale3 = Vector3(r*rng.randf_range(1.1,1.6),y,r*rng.randf_range(.9,1.4))
			elif kind==SPIRE:
				y = r*rng.randf_range(1.5,2.6)
				scale3 = Vector3(r*rng.randf_range(.42,.62),y,r*rng.randf_range(.38,.58))
			var basis3 := Basis(Vector3.UP,rng.randf()*TAU)*Basis(Vector3.FORWARD,rng.randf_range(-.34,.34)*(.3 if kind==SPIRE else 1.))*Basis.from_scale(scale3)
			var pos := Vector3(point.x,world.height_at(point.x,point.y)-y*.136,point.y)
			var shade := tint*rng.randf_range(.9,1.08)
			shade.a = 1.
			groups[kind].append([Transform3D(basis3,pos-Vector3(id.x*CELL,0,id.y*CELL)),shade])
			if y>2.:
				# Tall shapes get a stack of spheres so wings cannot pass through the top.
				var across := minf(scale3.x,scale3.z)
				var radius_c := minf(y,across)*.86
				var stack := clampi(ceili(y/maxf(across,.1)),1,5)
				for s_i in stack:
					var h := pos.y+(-.6+1.5*(s_i+.5)/stack)*y if stack>1 else pos.y
					solids.append(Vector4(pos.x,h,pos.z,radius_c))
	world.rocks[id]=solids
	for g in 3:
		if groups[g].is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_custom_data=true
		mm.mesh = templates[picks[g]]
		mm.instance_count=groups[g].size()
		for j in groups[g].size():
			mm.set_instance_transform(j,groups[g][j][0])
			mm.set_instance_custom_data(j,groups[g][j][1])
		var inst := MultiMeshInstance3D.new()
		inst.multimesh=mm
		inst.material_override=material_rock
		inst.visibility_range_end=(radius-.18)*CELL
		inst.visibility_range_end_margin=95.
		inst.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		node.add_child(inst)
	node.position=Vector3(id.x*CELL,0,id.y*CELL)
	node.set_meta("layout",[picks,groups])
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
