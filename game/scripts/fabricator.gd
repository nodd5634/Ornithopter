extends RefCounted
## Small indexed-by-construction modeller. Every part is drawn with one surface,
## using hard normals at armour edges. UV stores finish and emission values.

var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var treatment := PackedVector2Array()
var finish := Vector2(.63,.42)

func coat(metal: float, roughness: float) -> void:
	finish = Vector2(metal, roughness)

func lamp(intensity := 2.5) -> void:
	finish = Vector2(-intensity,.25)

func _v(p: Vector3, n: Vector3, col: Color) -> void:
	vertices.append(p)
	normals.append(n)
	colors.append(col)
	treatment.append(finish)

func tri(a: Vector3, b: Vector3, c: Vector3, col: Color, outward: Vector3) -> void:
	var n := (b-a).cross(c-a).normalized()
	var flip := n.dot(outward)<0.0
	if flip:
		n = -n
	_v(a,n,col)
	_v(b if flip else c,n,col)
	_v(c if flip else b,n,col)

func quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,col: Color,outward: Vector3) -> void:
	tri(a,b,c,col,outward)
	tri(a,c,d,col,outward)

func panel(points: PackedVector3Array, col: Color, outward: Vector3) -> void:
	for i in range(1,points.size()-1):
		tri(points[0],points[i],points[i+1],col,outward)

func extrude(points: PackedVector3Array, by: Vector3, col: Color, edge := Color.TRANSPARENT) -> void:
	var face := PackedVector3Array()
	var center := Vector3.ZERO
	for pt in points:
		face.append(pt+by)
		center += pt
	center /= points.size()
	panel(points,col,-by)
	panel(face,col,by)
	for i in points.size():
		var j := (i+1)%points.size()
		quad(points[i],points[j],face[j],face[i],edge if edge.a>0 else col,(points[i]+points[j])*.5-center)

func box(p: Vector3, size: Vector3, col: Color, basis := Basis.IDENTITY, bevel := 0.0) -> void:
	var x := size.x*.5
	var y := size.y*.5
	var z := size.z*.5
	var b := minf(bevel,minf(x,z)*.97)
	var outline: PackedVector3Array
	if b>0:
		outline = PackedVector3Array([Vector3(-x+b,-y,-z),Vector3(x-b,-y,-z),Vector3(x,-y,-z+b),Vector3(x,-y,z-b),Vector3(x-b,-y,z),Vector3(-x+b,-y,z),Vector3(-x,-y,z-b),Vector3(-x,-y,-z+b)])
	else:
		outline = PackedVector3Array([Vector3(-x,-y,-z),Vector3(x,-y,-z),Vector3(x,-y,z),Vector3(-x,-y,z)])
	for i in outline.size():
		outline[i] = p+basis*outline[i]
	extrude(outline,basis.y*(2*y),col)

func tube(a: Vector3,b: Vector3,r: float,col: Color,n := 10,end_radius := -1.0, caps := true) -> void:
	var axis := (b-a).normalized()
	var x := axis.cross(Vector3.UP if absf(axis.y)<.99 else Vector3.BACK).normalized()
	var y := axis.cross(x)
	var r2 := r if end_radius<0 else end_radius
	for i in n:
		var t1 := TAU*i/n
		var t2 := TAU*(i+1)/n
		var u := x*cos(t1)+y*sin(t1)
		var v := x*cos(t2)+y*sin(t2)
		quad(a+u*r,a+v*r,b+v*r2,b+u*r2,col,u+v)
		if caps:
			tri(a+u*r,a+v*r,a,col,-axis)
			tri(b+v*r2,b+u*r2,b,col,axis)

func rim(center: Vector3, axis: Vector3, r: float, width: float, col: Color, n := 16, start := 0.0, end := TAU) -> void:
	var normal := axis.normalized()
	var x := normal.cross(Vector3.UP if absf(normal.y)<.99 else Vector3.BACK).normalized()
	var y := normal.cross(x)
	for i in n:
		var t1 := lerpf(start,end,float(i)/n)
		var t2 := lerpf(start,end,float(i+1)/n)
		var u := x*cos(t1)+y*sin(t1)
		var v := x*cos(t2)+y*sin(t2)
		quad(center+u*r,center+v*r,center+v*(r-width),center+u*(r-width),col,normal)

func beam(a: Vector3,b: Vector3, width: float, thickness: float, col: Color, up := Vector3.UP) -> void:
	var dir := (b-a).normalized()
	var basis := Basis.looking_at(dir, up if absf(dir.dot(up))<.995 else Vector3.FORWARD)
	box((a+b)*.5,Vector3(width,thickness,a.distance_to(b)),col,basis)

func loft_z(sections: Array, profile: PackedVector2Array, col: Color, alternate := Color.TRANSPARENT) -> void:
	# Each Vector4 is a station along z, x radius, y radius and y offset.
	var previous := PackedVector3Array()
	for k in sections.size():
		var s: Vector4 = sections[k]
		var row := PackedVector3Array()
		for pt in profile:
			row.append(Vector3(pt.x*s.y,pt.y*s.z+s.w,s.x))
		if k==0:
			panel(row,col,Vector3.FORWARD)
		else:
			for i in profile.size():
				var j := (i+1)%profile.size()
				var d := (profile[i]+profile[j])*.5
				var ink := alternate if alternate.a>0 and (absf(d.x)>.92 or d.y<-.73) else col
				quad(previous[i],previous[j],row[j],row[i],ink,Vector3(d.x,d.y,0))
		previous = row
	panel(previous,col,Vector3.BACK)

func mesh() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_COLOR]=colors
	arrays[Mesh.ARRAY_TEX_UV]=treatment
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return result

func install(parent: Node3D, mat: Material, title: String) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = title
	m.mesh = mesh()
	m.material_override = mat
	parent.add_child(m)
	return m
