extends Node3D

const Burrow = preload("res://scripts/burrow.gd")
const Kit = preload("res://scripts/fabricator.gd")
const Session = preload("res://scripts/sortie.gd")
const Course = preload("res://scripts/course.gd")
const BEAST = preload("res://shaders/beast.gdshader")
const RIND := Color("6a5341")
const CRUST := Color("97795a")
const ROCK := Color("7a614b")
const DARK := Color("2a1d16")
const BONES := Color("b89d76")
var trunk: MeshInstance3D
var hide_mat := ShaderMaterial.new()
var spine: Array[Vector4]=[]
var head: MeshInstance3D
var body := Node3D.new()
var mat := ShaderMaterial.new()
var terrain: ShaderMaterial
var gate: MeshInstance3D
var next: MeshInstance3D

func create(grain: Texture2D, surface: ShaderMaterial, metal: ShaderMaterial) -> void:
	terrain=surface
	mat.shader=BEAST
	mat.set_shader_parameter("grain",grain)
	add_child(body)
	hide_mat.shader=BEAST
	hide_mat.set_shader_parameter("grain",grain)
	hide_mat.set_shader_parameter("skinned",true)
	trunk=MeshInstance3D.new()
	trunk.name="Trunk"
	trunk.mesh=_trunk()
	trunk.material_override=hide_mat
	trunk.custom_aabb=AABB(Vector3(-50000,-1000,-50000),Vector3(100000,12000,100000))
	body.add_child(trunk)
	spine.resize(Burrow.COUNT+1)
	head=_crown().install(body,mat,"Siphon")
	body.visible=false
	var relay:=_gate()
	gate=relay.install(self,metal,"Relay")
	next=MeshInstance3D.new()
	next.mesh=gate.mesh
	next.material_override=metal
	add_child(next)
	for item in [gate,next]:
		item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		item.visible=false

## A unit tube; beast.gdshader bends it along the centreline each frame.
func _trunk() -> ArrayMesh:
	const RINGS := 190
	const SIDES := 36
	var points := PackedVector3Array()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for i in RINGS+1:
		for j in SIDES+1:
			var a := TAU*j/SIDES
			points.append(Vector3(cos(a),sin(a),float(i)/RINGS))
			normals.append(Vector3(cos(a),sin(a),0.))
			uvs.append(Vector2(float(j)/SIDES,float(i)/RINGS))
			if i<RINGS and j<SIDES:
				var n := i*(SIDES+1)+j
				indices.append_array([n,n+1,n+SIDES+1,n+SIDES+1,n+1,n+SIDES+2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=points
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_TEX_UV]=uvs
	arrays[Mesh.ARRAY_INDEX]=indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

## Muzzle, in body radii, facing -Z: a rolled lip, sieve rows raked into a dark
## throat, and low overlapping plates that shield the seam behind the lip.
func _crown() -> Kit:
	var k:=Kit.new()
	# Blunt, rounded muzzle: swelling neck, rolled lip, then the drop into the throat.
	var profile := [Vector2(-.35,.96),Vector2(-.05,1.035),Vector2(.2,1.08),Vector2(.42,1.07),Vector2(.6,1.0),Vector2(.74,.9),Vector2(.82,.79),Vector2(.80,.71),Vector2(.68,.66)]
	for i in range(1,profile.size()):
		var a: Vector2=profile[i-1]
		var b: Vector2=profile[i]
		k.tube(Vector3.FORWARD*a.x,Vector3.FORWARD*b.x,a.y,RIND if i<6 else ROCK,64,b.y,false)
	k.tube(Vector3.FORWARD*.30,Vector3.FORWARD*.32,.69,Color("0c0705"),48)
	k.tube(Vector3.FORWARD*.68,Vector3.FORWARD*.3,.66,Color("160d09"),48,.62,false)
	for row in 7:
		var count:=54-row*4
		for j in count:
			var a:=TAU*j/count+.41*row
			var n:=Vector3(cos(a),sin(a),0)
			var cross_dir:=Vector3(-n.y,n.x,0)
			var r:=.76-row*.035
			var root:=n*r+Vector3.FORWARD*(.79-.055*row)
			var size:=.17+.028*row+.04*sin(j*2.4+row)
			var bend:=root-n*size*.45+Vector3.FORWARD*(.10-.02*row)+cross_dir*.02*sin(j*1.7)
			var end:=root-n*size-Vector3.FORWARD*.03+cross_dir*.035*sin(j*1.7)
			var ink:=BONES if (j+row)%4 else CRUST
			k.tube(root,bend,.0165,ink,5,.011)
			k.tube(bend,end,.011,ink,5,.0015)
	return k

func _gate() -> Kit:
	var k:=Kit.new()
	for i in 12:
		var a:=i*TAU/12.
		var arc:=TAU/12.
		k.lamp(2.16)
		k.rim(Vector3.ZERO,Vector3.BACK,1.0,.014,Color("68e7db"),11,a+.028,a+arc-.028)
		k.rim(Vector3.ZERO,Vector3.FORWARD,1.0,.014,Color("68e7db"),11,a+.028,a+arc-.028)
		var d:=Vector3(cos(a),sin(a),0)
		k.tube(d*.93,d*1.047,.011,Color("f8c269"),6)
		k.tube(d*1.047,d*1.077,.026,Color("fffac4"),6)
	return k

func render(s: Session) -> void:
	var worm:=s.worm
	body.visible=worm!=null and worm.active
	if body.visible:
		for i in Burrow.COUNT+1:
			var at:=worm.centerline[i]
			spine[i]=Vector4(at.x,at.y,at.z,worm.radius[mini(i,Burrow.COUNT-1)])
		hide_mat.set_shader_parameter("spine",spine)
		hide_mat.set_shader_parameter("side_axis",worm.cross_axis)
		var heading:=worm.centerline[0]-worm.centerline[1]
		if heading.length_squared()>.01:
			head.transform=Transform3D(Basis.looking_at(heading.normalized(),worm.cross_axis)*Basis(Vector3.BACK,sin(worm.clock*.9)*.12)*Basis.from_scale(Vector3.ONE*worm.radius[0]*1.03),worm.centerline[0])
		terrain.set_shader_parameter("burrow",Vector4(worm.head_pos.x,0,worm.head_pos.z,worm.wake_amp))
		terrain.set_shader_parameter("worm_dir",Vector2(worm.direction.x,worm.direction.z))
	else:
		terrain.set_shader_parameter("burrow",Vector4.ZERO)
	gate.visible=s.mode==Session.SURVIVAL and not s.finished
	next.visible=gate.visible and s.phase+1<Course.ROUTE.size()
	if gate.visible:
		var r:=s.course.ring_radius
		var p:=s.course.guide_point
		var start:=Course.ROUTE[s.phase-1] if s.phase>0 else s.course.route_start
		gate.transform=Transform3D(Basis.looking_at((p-start).normalized())*Basis(Vector3.BACK,s.time*.108)*Basis.from_scale(Vector3.ONE*r),p)
		if next.visible:
			var p2:=Course.ROUTE[s.phase+1]
			next.transform=Transform3D(Basis.looking_at((p2-p).normalized())*Basis.from_scale(Vector3.ONE*r),p2)
