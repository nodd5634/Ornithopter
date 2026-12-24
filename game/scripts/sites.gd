extends Node3D

const Planet = preload("res://scripts/planet.gd")
const Kit = preload("res://scripts/fabricator.gd")
const Detail=preload("res://scripts/outpost.gd")
var socks:Array[MeshInstance3D]=[]
var fabric:=ShaderMaterial.new()
const STRUCTURE = preload("res://shaders/structure.gdshader")
const PALE := Color("bfaf8e")
const CLAY := Color("997955")
const RUST := Color("9f5224")
const CHALK := Color("e3d6ad")
const DARK := Color("222729")
const GRIT := Color("5c5951")
const IRON := Color("474746")
const SLATE := Color("65655f")
const ARMOUR := Color("837d69")
const BRASS := Color("a58b60")
const AMBER := Color("ffa13a")
const CYAN := Color("89edff")
const GLASS := Color("213844")
var mat := ShaderMaterial.new()
var world: Planet
var templates: Dictionary = {}
var dishes: Array[MeshInstance3D] = []
var clock := 0.0

func create(p: Planet, detail: Texture2D) -> void:
	world = p
	fabric.shader=preload("res://shaders/windsock.gdshader")
	templates["windsock"]=Detail.windsock()
	mat.shader=STRUCTURE
	mat.set_shader_parameter("grain",detail)
	var builders := {"pad":_pad, "light":_light, "depot":_hangar, "spire":_spire, "beacon":_beacon,
		"ruin":_ruin,"dish":_dish,"tank":_tank,"block":_containers,"arch":_arch}
	for key in builders:
		var k := Kit.new()
		builders[key].call(k)
		templates[key]=k.mesh()
	for idx in Planet.SITES.size():
		_install_base(idx)
	for j in range(5):
		var z := -870.0-437.*j
		var x := 162.*sin(j*.91)
		for s in [-1,1]:
			var coord := Vector3(x+s*90,0,z)
			coord.y = world.ground(coord)
			_place("beacon",coord,0.,.66,Vector3(3,19,3))
	for idx in 13:
		var z := -2650-269.*idx
		var x := 750.*sin(z*.00134+1.8)+215.*sin(z*.0032)
		for s in [-1,1]:
			var coord := Vector3(x+s*68,0,z)
			coord.y = world.ground(coord)
			_place("light",coord,0,1.45)
	var old_sites := [Vector2(2090,-640),Vector2(-1490,-1510),Vector2(-2570,1210),Vector2(-740,3350),Vector2(4820,810),Vector2(3450,-4390),Vector2(620,5480)]
	for j in old_sites.size():
		var p2: Vector2 = old_sites[j]
		var place := Vector3(p2.x,world.height_at(p2.x,p2.y),p2.y)
		_place("ruin",place,PI*(j%2),1.19,Vector3(31,29,15))
		for i in 3:
			var offset := place+Vector3((i+1)*23,0,sin(718.*i)*31)
			offset.y = world.ground(offset)-i*1.7
			_place("tank",offset,0,1.1,Vector3(9,14,9))

func _place(kind: String, p: Vector3, heading := 0., ratio := 1., solid := Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = kind
	node.mesh = templates[kind]
	node.position=p
	node.scale=Vector3.ONE*ratio
	node.rotation.y=heading
	node.material_override=mat
	node.visibility_range_end = 7900 if kind in ["spire","depot","ruin","pad","arch"] else (1550 if kind in ["light","block"] else 3800)
	node.visibility_range_end_margin=160.
	node.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(node)
	if solid!=Vector3.ZERO:
		var size := solid*ratio
		if absf(sin(heading))>.7:
			size=Vector3(size.z,size.y,size.x)
		world.register_structure(p+Vector3.UP*(size.y*.5-1.2),size+Vector3.UP*2.4)
	return node

func _install_base(idx: int) -> void:
	var pad := world.site_pos(idx)
	var number:=Detail.callsign(idx+1)
	var deck:=_place("pad",pad)
	var orient:=Basis(Vector3.RIGHT,PI*.5)
	_mark(deck,number,Transform3D(orient.scaled_local(Vector3(.71,.71,1.)),Vector3(0,.105,11.64)))
	for j in range(12):
		var a := (j+.5)*PI/6.
		_place("light",pad+Vector3(sin(a)*28.45,-.38,cos(a)*28.45),a)
	for j in range(5):
		for s in [-1,1]:
			var p := pad+Vector3(s*16.,0,-32.-j*11.2)
			var lamp:=_place("light",p-Vector3.UP*.38,0,.591)
			lamp.set_instance_shader_parameter("approach",j/5.)
	if idx in [2,5,6]:
		_place("ruin",pad+Vector3(-50,0,23),PI*.5,1.36,Vector3(30,30,14))
		_place("ruin",pad+Vector3(50,-6,-19),-PI*.5,.96,Vector3(30,27,15))
		_sock(_place("beacon",pad+Vector3(36,0,18),0,1.56,Vector3(3,19,3)))
		for j in 3:
			_place("tank",pad+Vector3(j*15-18,j*-3.1,55),0,1.18,Vector3(9,14,9))
		return
	var orientation := -1. if idx%2 else 1.
	_depot(pad+Vector3(0,-.39,63),0,1.,Vector3(53,17,31),number)
	_depot(pad+Vector3(68*orientation,-.39,14),PI*.5*orientation,.91,Vector3(51,17,31),number)
	var mast := pad+Vector3(-63*orientation,-.39,-42)
	var size := 1. if idx==0 else .81+.06*idx
	_place("spire",mast,0,size,Vector3(11,63,12))
	world.register_structure(mast+Vector3(0,43,0)*size,Vector3(21,9,24)*size)
	var dish := _place("dish",mast+Vector3.UP*50.5*size,0,size)
	dishes.append(dish)
	for s in [-1,1]:
		var tower:=_place("beacon",pad+Vector3(35*s,0,-36),0,.94,Vector3(3,19,3))
		if s>0: _sock(tower)
		_place("block",pad+Vector3(37*s,0,22),0,1.,Vector3(9,4,11))
		_place("block",pad+Vector3(38*s,0,36),PI*.5,.91,Vector3(10,5,11))
	for j in range(4):
		_place("tank",pad+Vector3(-60*orientation,-.36,4+j*13.),0.,.94+.09*(j%2),Vector3(9,14,9))
	for j in range(3):
		var p := pad+Vector3(84*orientation,0,-38.-j*24)
		p.y=world.ground(p)
		_place("beacon",p,0,1.2+j*.13,Vector3(3,19,3))
	if idx in [1,3,7]:
		var at := pad+Vector3(0,0,-128)
		at.y = world.ground(at)
		_place("arch",at)
		for s in [-1,1]:
			world.register_structure(at+Vector3(s*39.,21.,0),Vector3(10,45,12))
		world.register_structure(at+Vector3(0,45,0),Vector3(84,8,12))

func _sock(tower:MeshInstance3D) -> void:
	var sleeve:=MeshInstance3D.new()
	sleeve.name="WindCone"
	sleeve.mesh=templates["windsock"]
	sleeve.material_override=fabric
	sleeve.position=tower.position+Vector3.UP*20.26*tower.scale.y
	sleeve.custom_aabb=AABB(Vector3(-2,-8,-2),Vector3(4,10,11))
	sleeve.visibility_range_end=1450.
	sleeve.set_instance_shader_parameter("phase",float(socks.size())*1.62)
	add_child(sleeve)
	socks.append(sleeve)

func _mark(parent:MeshInstance3D,number:ArrayMesh,pose:Transform3D) -> void:
	var paint:=MeshInstance3D.new()
	paint.mesh=number
	paint.material_override=mat
	paint.transform=pose
	paint.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	paint.visibility_range_end=850.
	parent.add_child(paint)

func _depot(at:Vector3,heading:float,ratio:float,size:Vector3,number:ArrayMesh) -> void:
	var hangar:=_place("depot",at,heading,ratio,size)
	_mark(hangar,number,Transform3D(Basis.IDENTITY,Vector3(0,5.84,-18.59)))

func animate(dt:float,hour:float,elapsed:=0.,storm:=0.) -> void:
	for sleeve in socks:
		var wind:=world.wind(sleeve.position,elapsed,storm)
		var v:=Vector2(wind.x,wind.z)
		if v.length_squared()>.005:
			var azimuth:=atan2(v.x,v.y)
			sleeve.rotation.y=lerp_angle(sleeve.rotation.y,azimuth,1. if clock==0. else 1.-exp(-dt*3.7))
		sleeve.set_instance_shader_parameter("tension",smoothstep(.1,12.,v.length()))
	clock += dt
	for i in dishes.size():
		dishes[i].rotation.y = clock*.23+i*1.75
	mat.set_shader_parameter("daylight",smoothstep(-.03,.39,cos((hour-12.)*PI/12.)))

func _pad(k: Kit) -> void:
	k.coat(.11,.84)
	k.tube(Vector3.DOWN*1.53,Vector3.ZERO,28.,GRIT,72,27.98)
	k.rim(Vector3.UP*.013,Vector3.UP,27.67,2.08,IRON,72)
	k.rim(Vector3.UP*.027,Vector3.UP,26.03,.127,BRASS,72)
	k.rim(Vector3.UP*.029,Vector3.UP,23.94,.187,PALE,72)
	k.rim(Vector3.UP*.041,Vector3.UP,17.62,.078,IRON,72)
	k.rim(Vector3.UP*.044,Vector3.UP,16.01,.293,CHALK,72)
	for i in 48:
		var a := i*TAU/48
		var turn := Basis(Vector3.UP,-a)
		var p := turn*Vector3.RIGHT
		k.box(p*26.656+Vector3.UP*.038,Vector3(1.52,.049,.17),BRASS if i%4 else CHALK,turn)
		k.rim(Vector3.UP*.06,Vector3.UP,21.25,.12,SLATE if i%2 else DARK,4,a+.003,a+.108)
		if i%3==0:
			k.box(p*24.75+Vector3.UP*.052,Vector3(1.07,.053,2.92),DARK,turn,.15)
			k.lamp(2.5)
			k.box(p*24.75+Vector3.UP*.092,Vector3(.201,.026,2.22),AMBER if i%12 else CYAN,turn)
			k.coat(.135,.78)
	for s in [-1,1]:
		k.box(Vector3(5.4*s,.033,0),Vector3(.432,.059,17.6),CHALK)
		for j in range(3):
			k.box(Vector3(11.28*s,.041,-1.74+j*1.7),Vector3(3.9,.053,.54),PALE)
			k.beam(Vector3(0,.066,-11.23-.97*j),Vector3(s*2.61,.066,-9.76-.97*j),.41,.041,CHALK)
		for j in 4:
			k.box(Vector3(3.41*s,.046,-20.14-j*1.65),Vector3(.248,.038,1.055),PALE)
		k.box(Vector3(s*2.71,.046,.0),Vector3(.209,.042,6.24),RUST)
	k.box(Vector3(0,.038,0),Vector3(10.71,.052,.433),CHALK)
	k.rim(Vector3.UP*.064,Vector3.UP,4.04,.119,PALE,36)

func _light(k: Kit) -> void:
	k.coat(.46,.51)
	k.tube(Vector3.DOWN*.84,Vector3.UP*.34,.46,DARK,8,.32)
	k.tube(Vector3.UP*.33,Vector3.UP*1.19,.16,BRASS,8,.13)
	k.tube(Vector3.UP*1.17,Vector3.UP*1.55,.269,IRON,8)
	k.lamp(5.4)
	k.tube(Vector3.UP*1.204,Vector3.UP*1.45,.281,CYAN,8)

func _beacon(k: Kit) -> void:
	k.coat(.37,.55)
	k.box(Vector3(0,1.1,0),Vector3(5,5,5),GRIT,Basis.IDENTITY,1.1)
	k.tube(Vector3.ZERO,Vector3.UP*18.5,2.,SLATE,8,.84)
	for j in 3:
		k.tube(Vector3.UP*(6+j*3.51),Vector3.UP*(7.12+j*3.51),1.72-.2*j,RUST,8)
	k.tube(Vector3.UP*16.9,Vector3.UP*18.1,1.42,DARK,12)
	k.tube(Vector3.UP*18.15,Vector3.UP*23.1,.186,IRON,6,.092)
	k.lamp(4.25)
	k.tube(Vector3.UP*18.08,Vector3.UP*19.06,1.17,AMBER,12)
	k.lamp(12)
	k.tube(Vector3.UP*22.83,Vector3.UP*23.51,.24,Color("ff4721"),8)

func _hangar(k: Kit) -> void:
	k.coat(.09,.81)
	k.loft_z([Vector4(-17,28,9,6.7),Vector4(15,28,9,6.7)],
		[Vector2(-1,-1),Vector2(-.867,.33),Vector2(-.66,1),Vector2(.66,1),Vector2(.867,.33),Vector2(1,-1)],ARMOUR,GRIT)
	for j in 5:
		var z := -16.44+j*7.61
		for s in [-1,1]:
			k.beam(Vector3(s*28.1,-1.6,z),Vector3(s*24.66,9.95,z),2.51,1.03,CLAY)
			k.beam(Vector3(s*24.66,9.95,z),Vector3(s*18.5,16.16,z),2.47,1.06,GRIT)
		k.box(Vector3(0,16.12,z),Vector3(37.82,1.29,2.55),CLAY)
	k.box(Vector3(0,5.32,-17.48),Vector3(33.54,12.881,1.24),DARK)
	k.box(Vector3(0,5.59,-18.13),Vector3(31.32,10.981,.24),IRON)
	k.box(Vector3(0,13.,-17.8),Vector3(38.3,1.416,3.85),GRIT)
	for j in 14:
		k.box(Vector3(-14.81+j*2.28,5.58,-18.27),Vector3(.134,10.942,.24),DARK if j!=7 else PALE)
	for s in [-1,1]:
		k.box(Vector3(s*17.46,5.36,-17.99),Vector3(2.66,13.52,3.16),GRIT)
		k.box(Vector3(s*17.46,6.4,-19.626),Vector3(.75,9,.19),RUST)
		k.box(Vector3(s*22.9,3.4,-17.562),Vector3(5.84,9.42,2.61),CLAY,Basis.IDENTITY,.6)
		k.tube(Vector3(s*17.7,15.55,-15.),Vector3(s*17.7,24,-15.),.179,DARK,7,.093)
		k.lamp(4.2)
		k.box(Vector3(s*15.93,6.0,-18.549),Vector3(.142,9.91,.14),AMBER)
		k.box(Vector3(s*8.1,12.53,-19.783),Vector3(14.84,.232,.151),CYAN)
		k.coat(.25,.6)
	Detail.door(k)

func _spire(k: Kit) -> void:
	k.coat(.115,.79)
	k.tube(Vector3.DOWN*4.1,Vector3.UP*8.3,15.9,GRIT,8,10.14)
	k.tube(Vector3.ZERO,Vector3.UP*45.,8.73,ARMOUR,8,5.158)
	for s in [-1,1]:
		k.beam(Vector3(s*8.4,2,0),Vector3(s*5.44,42.4,0),5.46,2.72,CLAY)
		k.beam(Vector3(s*3.87,2,-7.8),Vector3(s*2.2,42,-5.274),1.64,1.83,BRASS)
		k.beam(Vector3(s*3.87,2,7.8),Vector3(s*2.2,42,5.274),1.61,1.83,GRIT)
	k.box(Vector3(0,25,-6.12),Vector3(2.4,31,1.45),RUST)
	k.tube(Vector3.UP*37,Vector3.UP*43,6.3,GRIT,8,13.3)
	k.tube(Vector3.UP*42,Vector3.UP*44,14.41,SLATE,8)
	k.tube(Vector3.UP*44,Vector3.UP*48.12,11.46,GLASS,12,13.6)
	k.tube(Vector3.UP*48.09,Vector3.UP*49.8,14.96,GRIT,12,13.28)
	k.tube(Vector3.UP*49.8,Vector3.UP*50.64,10.31,CLAY,8)
	for i in 12:
		var v := Vector3(cos(i*PI/6.),0,sin(i*PI/6.))
		k.tube(v*11.51+Vector3.UP*43.93,v*13.74+Vector3.UP*48.168,.261,IRON,6)
	for j in 3:
		var p := Vector3(-6+j*6,50.,4)
		k.tube(p,p+Vector3.UP*(18.-3*j),.24,DARK,8,.12)
		k.lamp(12.)
		k.tube(p+Vector3.UP*(18.-3*j),p+Vector3.UP*(18.91-3*j),.305,Color("ff451f"),8)
		k.coat(.33,.58)
	k.lamp(2.5)
	k.tube(Vector3.UP*43.42,Vector3.UP*43.73,14.52,AMBER,8)

func _dish(k: Kit) -> void:
	k.coat(.47,.39)
	k.tube(Vector3.ZERO,Vector3.UP*3.1,1.72,DARK,10,.73)
	k.tube(Vector3.UP*3.09,Vector3(0,6,-1),1.18,SLATE,10,.85)
	k.tube(Vector3(0,6,-1),Vector3(0,8,-3),1.53,PALE,16,6.16)
	k.tube(Vector3(0,8,-3),Vector3(0,10.3,-6.48),.21,IRON)
	k.tube(Vector3(0,10.3,-6.48),Vector3(0,10.67,-7.12),.51,RUST)
	for s in [-1,1]:
		k.tube(Vector3(s*4.37,8,-3),Vector3(0,10.47,-6.7),.116,GRIT,6)

func _tank(k: Kit) -> void:
	k.coat(.54,.51)
	k.tube(Vector3.DOWN*1.5,Vector3.UP*14.4,5.,ARMOUR,16,4.79)
	k.tube(Vector3.UP*14.4,Vector3.UP*15.8,4.82,CLAY,16,3.8)
	for i in 5:
		var p := Vector3.UP*(1.3+3.*i)
		k.tube(p,p+Vector3.UP*.52,5.05,GRIT if i!=3 else RUST,16)
	k.tube(Vector3.UP*15.8,Vector3.UP*16.7,1.75,DARK)
	k.tube(Vector3(0,0,-5.),Vector3(0,13.06,-5.),.37,IRON)

func _containers(k: Kit) -> void:
	for i in 6:
		var p := Vector3(i%2*5.-2.5,1.56+(1.79 if i==4 else -.51),floori(i/2.)*3.43-3.4)
		k.coat(.46,.63)
		Detail.storage(k,p,i)
		k.box(p,Vector3(4.72,2.4,3.134),CLAY if i%2 else GRIT,Basis.IDENTITY,.217)
		for s in [-1,1]:
			k.box(p+Vector3(s*1.781,0,0),Vector3(.234,2.55,3.32),IRON)

func _ruin(k: Kit) -> void:
	k.coat(.08,.88)
	for i in 5:
		var x := -14.+i*7.
		var h: float = [22.,31.,16.,8.,12.][i]
		k.box(Vector3(x,h*.45,0),Vector3(6.07,h,13.4),CLAY if i%2 else GRIT,Basis(Vector3.BACK,.074*i-.127),.6)
		for j in 3:
			k.box(Vector3(x,h*(.52+.12*j),-6.78),Vector3(4.8,1.18,.61),DARK)
		k.tube(Vector3(x,h*.92,0),Vector3(x+2.64,h+5.,1.77),.47,IRON,6)
	k.beam(Vector3(-18.,21.,-7),Vector3(15.,1.,-8.),2.5,2.35,RUST)
	k.beam(Vector3(-8.,23.,7.),Vector3(11.,2.,9.),2.6,2.35,IRON)

func _arch(k: Kit) -> void:
	for s in [-1,1]:
		k.box(Vector3(s*39.,18.,0),Vector3(10.,54.,12.),ARMOUR,Basis.IDENTITY,2.)
		k.beam(Vector3(s*43.,1.,0),Vector3(s*34.,42.,0),5.,6.,CLAY)
		k.lamp(2.8)
		k.box(Vector3(s*33.8,23,0),Vector3(.45,34,.61),AMBER)
		k.coat(.12,.81)
	k.box(Vector3(0,45.,0),Vector3(91.,8.,13.),GRIT,Basis.IDENTITY,2.)
	k.box(Vector3(0,49.,0),Vector3(79.,3.,9.),PALE,Basis.IDENTITY,2.)
