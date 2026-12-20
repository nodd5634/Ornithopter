extends Node3D

const Burrow = preload("res://scripts/burrow.gd")
const Kit = preload("res://scripts/fabricator.gd")
const Session = preload("res://scripts/sortie.gd")
const Course = preload("res://scripts/course.gd")
const BEAST = preload("res://shaders/beast.gdshader")
const RIND := Color("69412a")
const CRUST := Color("9d714a")
const ROCK := Color("744e36")
const DARK := Color("281713")
const BONES := Color("d3a16a")
const HOT := Color("da5424")
var beast: Array[MeshInstance3D]=[]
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
	var segment_mesh := _segment()
	for i in Burrow.COUNT:
		var part:=MeshInstance3D.new()
		part.mesh=segment_mesh
		part.material_override=mat
		part.name="Carapace_%02d"%i
		body.add_child(part)
		beast.append(part)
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

func _segment() -> ArrayMesh:
	var k := Kit.new()
	k.tube(Vector3.BACK*.78,Vector3.FORWARD*.77,.85,DARK,26,.82)
	for j in range(3):
		var z := -.52+.42*j
		k.tube(Vector3.BACK*z,Vector3.BACK*(z+.37),.86,ROCK if j%2 else RIND,24,.961,false)
	for i in 22:
		var a:=TAU*i/22.
		var rot:=Basis(Vector3.BACK,a)
		var pts := PackedVector3Array()
		for p in [Vector3(-.109,.874,-.57),Vector3(.09,.874,-.565),Vector3(.139,1.008,.266),Vector3(.072,1.015,.746),Vector3(-.086,1.003,.564),Vector3(-.126,.99,.37)]:
			pts.append(rot*p)
		k.extrude(pts,rot*Vector3.UP*.084,CRUST if i%4 else RIND,DARK)
		var root:=rot*Vector3(0,1.04,.11)
		if i%2==0:
			k.tube(root,rot*Vector3(.014,1.254,.942),.069,ROCK,6,.006)
		k.tube(rot*Vector3(.125,1.006,.15),rot*Vector3(.111,1.031,.61),.027,RIND,5,.031)
	return k.mesh()

func _crown() -> Kit:
	var k:=Kit.new()
	k.tube(Vector3.BACK*.44,Vector3.FORWARD*.734,1.015,RIND,36,1.201)
	k.tube(Vector3.FORWARD*.71,Vector3.FORWARD*.763,1.12,DARK,42)
	k.tube(Vector3.FORWARD*.764,Vector3.FORWARD*.787,.75,Color("170c0b"),36)
	for row in 4:
		var count:=22+row*11
		for j in count:
			var a:=TAU*j/count+.165*row
			var normal:=Vector3(cos(a),sin(a),0)
			var crosswise:=Vector3(-sin(a),cos(a),0)
			var r:=.42+row*.186
			var start:=normal*r+Vector3.FORWARD*(.8+.038*row)
			var end:=start-normal*(.22+.091*cos(j*1.196))+crosswise*.053+Vector3.FORWARD*(.092+.048*row)
			k.tube(start,end,.029+.004*row,BONES if j%3 else CRUST,5,.002)
	for j in 8:
		var rot:=Basis(Vector3.BACK,TAU*j/8.)
		var pts := PackedVector3Array()
		for p in [Vector3(-.31,1.033,.13),Vector3(.34,1.033,.134),Vector3(.398,1.163,-.65),Vector3(.246,1.15,-1.02),Vector3(.0,.97,-1.48),Vector3(-.303,1.174,-.97),Vector3(-.421,1.121,-.64)]:
			pts.append(rot*p)
		k.extrude(pts,rot*Vector3.UP*.214,CRUST,RIND)
		k.tube(rot*Vector3(.0,1.36,-.43),rot*Vector3(.0,1.236,-1.33),.154,ROCK,7,.022)
		k.tube(rot*Vector3(.06,1.16,.354),rot*Vector3(.0,1.42,-.536),.124,ROCK,6,.042)
		k.lamp(2.07)
		k.tube(rot*Vector3(.306,1.01,-.646),rot*Vector3(.428,1.074,-.849),.042,HOT,7)
		k.coat(.11,.82)
	k.rim(Vector3.FORWARD*.789,Vector3.FORWARD,.264,.043,Color("7c3119"),28)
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
		var prev:=Vector3.UP
		for i in Burrow.COUNT:
			var part:=beast[i]
			var a:=worm.centerline[i]
			var b:=worm.centerline[i+1]
			var d:=(a-b).normalized()
			var z:=d.length_squared()
			if z<.01:
				continue
			var orient:=Basis.looking_at(d,prev if absf(prev.dot(d))<.99 else Vector3.RIGHT)
			prev=orient.y
			var r:=worm.radius[i]
			part.transform=Transform3D(orient*Basis(Vector3.BACK,i*.084+sin(worm.clock*.96-i*.11)*.098)*Basis.from_scale(Vector3(r,r,a.distance_to(b)*1.25)),a.lerp(b,.5))
			if i==0:
				head.transform=Transform3D(orient*Basis.from_scale(Vector3.ONE*23.8),a)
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
