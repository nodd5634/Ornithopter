extends Node3D

const Battle = preload("res://scripts/battle.gd")
const Kit = preload("res://scripts/fabricator.gd")
const SHELL = preload("res://shaders/shield.gdshader")
const TRACER = preload("res://shaders/tracer.gdshader")
const RED := Color("9c3824")
const CARBON := Color("25272a")
const STEEL := Color("595a55")
const IVORY := Color("dac6a5")
const LIGHT := Color("ff512b")
const INK := Color("11191d")
var hull: ArrayMesh
var vanes: ArrayMesh
var tower: ArrayMesh
var barrel: ArrayMesh
var rocket: ArrayMesh
var material: ShaderMaterial
var active: Dictionary = {}
var missiles: Dictionary = {}
var streaks := ImmediateMesh.new()
var shell := MeshInstance3D.new()
var shell_mat := ShaderMaterial.new()
var trail_mat := ShaderMaterial.new()
var strips := 0
var camera_at := Vector3.ZERO
var camera_up := Vector3.UP

func create(finish: ShaderMaterial) -> void:
	material=finish.duplicate()
	material.set_shader_parameter("reactor",.81)
	material.set_shader_parameter("weathering",.62)
	_build_interceptor()
	_build_turret()
	_build_missile()
	shell_mat.shader=SHELL
	var bubble := SphereMesh.new()
	bubble.radius=1.
	bubble.height=2.
	shell.mesh=bubble
	shell.material_override=shell_mat
	shell.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.visible=false
	add_child(shell)
	trail_mat.shader=TRACER
	var m := MeshInstance3D.new()
	m.mesh=streaks
	m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.custom_aabb=AABB(Vector3(-20000,-1000,-20000),Vector3(40000,12000,40000))
	add_child(m)

func _build_interceptor() -> void:
	var k := Kit.new()
	var stations := [Vector4(-7.3,.21,.28,-.2),Vector4(-3.6,1.76,1.24,.03),Vector4(-1.1,2.07,1.48,.0),Vector4(2.3,1.39,1.06,.11),Vector4(6.5,.64,.56,.35)]
	var outline := PackedVector2Array([Vector2(0,1),Vector2(.84,.71),Vector2(1,-.33),Vector2(.46,-.86),Vector2(-.46,-.86),Vector2(-1,-.33),Vector2(-.84,.71)])
	k.loft_z(stations,outline,CARBON,RED)
	k.coat(.6,.12)
	k.loft_z([Vector4(-6.5,.45,.3,.18),Vector4(-3.31,.94,.62,1.),Vector4(-2.,1.04,.41,1.09)],outline,INK)
	for s in [-1,1]:
		k.coat(.65,.45)
		k.tube(Vector3(s*1.19,-.45,-3.2),Vector3(s*.91,-.43,-5.71),.16,STEEL,8,.11)
		k.beam(Vector3(s*.81,.64,-3.29),Vector3(s*1.34,.75,2.82),.64,.84,RED)
		k.tube(Vector3(s*1.45,0,-1.08),Vector3(s*1.39,.32,3.24),.94,STEEL,8,.72)
		k.extrude([Vector3(s*.67,.21,3.7),Vector3(s*.88,.18,5.93),Vector3(s*3.3,2.55,7.47),Vector3(s*3.23,2.41,6.1)],Vector3(s*.14,-.14,0),RED)
		for j in 2:
			var root := Vector3(s*2.04,.36,-1.34+j*2.52)
			k.tube(root-Vector3.UP*.71,root+Vector3.UP*.73,.373,STEEL,8)
			k.tube(root-Vector3.RIGHT*s*.51,root+Vector3.RIGHT*s*.24,.514,CARBON,12)
		k.lamp(6.6)
		k.tube(Vector3(s*1.39,.32,3.24),Vector3(s*1.39,.32,3.4),.585,LIGHT)
		k.beam(Vector3(s*.29,0,-7.14),Vector3(s*1.35,.22,-3.89),.182,.177,LIGHT)
	hull=k.mesh()
	k=Kit.new()
	k.coat(.64,.41)
	k.tube(Vector3.ZERO,Vector3(2.5,0,0),.21,STEEL,6,.131)
	k.extrude([Vector3(1.,0,-.31),Vector3(4.1,0,-.68),Vector3(11.6,.04,.25),Vector3(12.5,.04,1.06),Vector3(4.,.04,.54),Vector3(1.8,0,.35)],Vector3.UP*.122,CARBON,STEEL)
	k.beam(Vector3(2.31,.16,-.44),Vector3(11.57,.17,.34),.24,.121,RED)
	k.beam(Vector3(9.42,.17,.091),Vector3(9.33,.17,.966),.46,.066,IVORY)
	vanes=k.mesh()

func _build_turret() -> void:
	var k := Kit.new()
	k.tube(Vector3.DOWN*11.,Vector3.DOWN*4.4,9.21,STEEL,8,7.)
	k.tube(Vector3.DOWN*4.41,Vector3.DOWN*1.72,7.19,RED,8,4.64)
	k.tube(Vector3.DOWN*1.73,Vector3.DOWN*.9,4.33,INK,12)
	for j in 6:
		var d := Vector3(cos(j*PI/3),0,sin(j*PI/3))
		k.beam(d*8.36+Vector3.DOWN*7.,d*4.7+Vector3.DOWN*2.,1.24,1.12,CARBON)
	k.lamp(3.2)
	k.tube(Vector3.DOWN*1.22,Vector3.DOWN*.82,4.44,LIGHT,12)
	tower=k.mesh()
	k=Kit.new()
	k.box(Vector3.ZERO,Vector3(6,2.83,6.1),STEEL,Basis.IDENTITY,1.11)
	k.box(Vector3.UP*1.47,Vector3(4,1.2,3.),CARBON,Basis.IDENTITY,.64)
	for s in [-1,1]:
		k.tube(Vector3(1.92*s,.34,-2.),Vector3(1.92*s,.34,-9.92),.46,INK,8,.325)
		k.tube(Vector3(1.92*s,.34,-8.54),Vector3(1.92*s,.34,-9.64),.53,RED,8)
		k.box(Vector3(3.*s,.21,.1),Vector3(2.,2.8,6.9),RED,Basis.IDENTITY,.616)
	k.lamp(5.)
	k.box(Vector3(0,1.62,-1.54),Vector3(2.48,.38,.158),LIGHT)
	barrel=k.mesh()

func _build_missile() -> void:
	var k := Kit.new()
	k.tube(Vector3.BACK,Vector3.FORWARD, .141,STEEL,8)
	k.tube(Vector3.FORWARD,Vector3.FORWARD*1.54,.141,RED,8,.026)
	for i in 4:
		var turn:=Basis(Vector3.BACK,i*PI*.5)
		k.box(turn*Vector3(.206,0,.664),Vector3(.34,.048,.51),IVORY,turn)
	k.lamp(5.)
	k.tube(Vector3.BACK,Vector3.BACK*1.68,.135,Color("ffbe73"),8,.041)
	rocket=k.mesh()

func _piece(parent: Node3D, mesh: Mesh) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh=mesh
	part.material_override=material
	parent.add_child(part)
	return part

func _spawn(e: Battle.Contact) -> Node3D:
	var node := Node3D.new()
	node.name="Contact_%d"%e.id
	add_child(node)
	if e.air:
		_piece(node,hull)
		for j in 8:
			var m := _piece(node,vanes)
			m.position=Vector3(-2.11 if j<4 else 2.11,.36+(.64 if j%2==0 else -.64),((j>>1)&1)*2.52-1.34)
	else:
		_piece(node,tower)
		_piece(node,barrel)
	active[e.id]=node
	return node

func _animate(node: Node3D, e: Battle.Contact, time: float) -> void:
	node.position=e.pos
	var dir := e.facing.normalized()
	if dir.length_squared()>.2 and absf(dir.y)<.998:
		if e.air:
			node.basis=e.flight.axes if e.flight else Basis.looking_at(dir,Vector3.UP)*Basis(Vector3.BACK,e.roll)
			if e.ace:
				node.scale=Vector3.ONE*Battle.Hit.ACE_SCALE
		else:
			node.get_child(1).basis=Basis.looking_at(dir,Vector3.UP)
	if e.air:
		for j in 8:
			var s := -1. if j<4 else 1.
			var wing: MeshInstance3D=node.get_child(j+1)
			var layer := 1. if (j&1)==0 else -1.
			var blade:=e.flight.wings.blades[j]
			wing.visible=not blade.broken
			if not wing.visible: continue
			var d:=e.flight.drive
			var ch:=j>>1
			var pose:=d.yoke(ch,e.flight.span,e.flight.airspeed)*d.blade_local(ch,layer,e.flight.span)
			pose.basis*=Basis.from_scale(Vector3(s*blade.length*blade.reach()/12.5,1.,1.))
			wing.transform=pose
			wing.set_instance_shader_parameter("flex",d.flex(ch,layer,e.flight.span))

func _line(a: Vector3,b: Vector3,width: float,ink: Color) -> void:
	if a.distance_squared_to(b)<.0004:
		return
	if strips==0:
		streaks.surface_begin(Mesh.PRIMITIVE_TRIANGLES,trail_mat)
	var side := (b-a).cross(camera_at-a).normalized()
	if side.length_squared()<.1:
		side=camera_up
	side*=width
	streaks.surface_set_color(ink)
	for pt in [Vector2.ZERO, Vector2.RIGHT,Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
		streaks.surface_set_uv(pt)
		streaks.surface_add_vertex((a if pt.x==0 else b)+side*(1. if pt.y==0 else -1.))
	strips+=1

func clear_all() -> void:
	for n in active.values():
		n.queue_free()
	for m in missiles.values():
		m.queue_free()
	active.clear()
	missiles.clear()
	shell.visible=false
	streaks.clear_surfaces()
	strips=0

func render(b: Battle, cam: Camera3D, cockpit: bool) -> void:
	if b==null:
		return
	camera_at=cam.global_position
	camera_up=cam.global_basis.y
	var ids := {}
	for e in b.targets:
		var n: Node3D=active.get(e.id)
		if not n:
			n=_spawn(e)
		_animate(n,e,b.time)
		ids[e.id]=true
	for id in active.keys():
		if not ids.has(id):
			active[id].queue_free()
			active.erase(id)
	streaks.clear_surfaces()
	strips=0
	var flight := {}
	for r in b.rounds:
		var dir := r.vel.normalized()
		var tint := Color("ff3726") if r.hostile else Color("ffbc68")
		var width := clampf(r.pos.distance_to(camera_at)*.0014,.086,1.51)
		if r.size>1.:
			if not missiles.has(r.tag):
				missiles[r.tag]=_piece(self,rocket)
			var m: MeshInstance3D = missiles[r.tag]
			m.position=r.pos
			if absf(dir.y)<.998:
				m.basis=Basis.looking_at(dir)
			flight[r.tag]=true
			if r.kind!=Battle.BOMB: _line(r.pos-dir,r.pos-dir*6.2,.41+width,tint)
		else:
			_line(r.pos-dir*minf(22.,r.elapsed*900.),r.pos,width*1.6,tint)
			_line(r.pos-dir*7.,r.pos,width,Color("fff4bd"))
	for t in missiles.keys():
		if not flight.has(t):
			missiles[t].queue_free()
			missiles.erase(t)
	if b.beam_time>.0:
		_line(b.beam_start,b.beam_end,.66,Color(.075,.46,.92,.41))
		_line(b.beam_start,b.beam_end,.134,Color(.47,1.,1.))
	if strips>0:
		streaks.surface_end()
	shell.visible=(b.field.opacity>.01 or b.shield_ping>0.) and not cockpit
	if shell.visible:
		shell.transform=Transform3D(b.f.axes*Basis.from_scale(Battle.Field.RADII),b.f.pos)
		shell_mat.set_shader_parameter("energy",b.energy*.01)
		shell_mat.set_shader_parameter("pulse",b.shield_ping*2.84)
		shell_mat.set_shader_parameter("impact",b.field.impact)
		shell_mat.set_shader_parameter("activation",b.field.opacity)
		shell_mat.set_shader_parameter("time",b.time)
