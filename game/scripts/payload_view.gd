extends Node3D

const Rack=preload("res://scripts/rack.gd")
const Kit=preload("res://scripts/fabricator.gd")
const DARK:=Color("222727")
const STEEL:=Color("525859")
const PAINT:=Color("959386")
const EDGE:=Color("b3ae97")
const AMBER:=Color("e07433")
const BRONZE:=Color("996734")
const ICE:=Color("90ecf9")

var metal:Material
var doors:Array[MeshInstance3D]=[]
var sockets:Array[Marker3D]=[]
var mounts:Array[Node3D]=[]
var pieces:Array[MeshInstance3D]=[]
var projectiles:Array[MeshInstance3D]=[]
var fitted:=[]
var standard:=Rack.new()
var rack:Rack
var hud_slot:=-1
var lamps:Array[MeshInstance3D]=[]

func create(mat:Material) -> void:
	metal=mat
	var frame:=Kit.new()
	frame.coat(.72,.58)
	frame.box(Vector3(0.,-1.066,-.37),Vector3(1.51,.145,3.54),DARK,Basis.IDENTITY,.11)
	for s in [-1,1]:
		frame.box(Vector3(s*.794,-1.072,-.39),Vector3(.146,.284,3.63),STEEL,Basis.IDENTITY,.066)
		for j in 7:
			var z:float=-1.89+j*.497
			frame.tube(Vector3(s*.76,-1.156,z),Vector3(s*.76,-1.156,z+.29),.081,BRONZE if j in [2,4] else DARK,8)
			frame.box(Vector3(s*.826,-1.112,z),Vector3(.092,.145,.184),EDGE,Basis.IDENTITY,.02)
		var door:=Kit.new()
		door.coat(.73,.451)
		door.box(Vector3(-s*.381,0,0),Vector3(.751,.091,3.38),STEEL,Basis.IDENTITY,.035)
		for j in 4:
			var z:float=-1.248+.834*j
			door.box(Vector3(-s*.374,-.068,z),Vector3(.69,.071,.815),PAINT if j%2==0 else EDGE,Basis.IDENTITY,.035)
			door.box(Vector3(-s*.399,.064,z),Vector3(.55,.051,.749),DARK,Basis.IDENTITY,.023)
			for m in 3:
				var mark:=Vector3(-s*.598,-.112,z-.21+m*.133)
				door.box(mark,Vector3(.162,.016,.063),AMBER if j==0 else STEEL,Basis(Vector3.UP,-s*.42))
		var hinge:=door.install(self,metal,"BayDoor_L" if s<0 else "BayDoor_R")
		hinge.position=Vector3(s*.768,-1.212,-.38)
		doors.append(hinge)
	frame.install(self,metal,"Keel")
	for i in Rack.NODES.size():
		var root:=Node3D.new()
		root.name=Rack.CODES[i]
		add_child(root)
		mounts.append(root)
		var socket:=Marker3D.new()
		socket.name="Muzzle" if i<2 else "LaunchSocket"
		root.add_child(socket)
		sockets.append(socket)
		pieces.append(null)
		projectiles.append(null)
		fitted.append(-2)
		var marker:=Kit.new()
		marker.lamp(2.7)
		marker.rim(Vector3.ZERO,Vector3.FORWARD,.35,.023,ICE,20)
		lamps.append(marker.install(root,metal,"ServiceLocator"))
	sync(null)

func _module(i:int,kind:int) -> Kit:
	var k:=Kit.new()
	k.coat(.76,.45)
	var nose:=i<2
	var inside:=Rack.internal(i)
	var exit_z:=rack.exit_offset(i).z
	if nose or not inside and i<6:
		var width:=.293 if nose else .624
		k.box(Vector3(0.,.052,.186),Vector3(width,.37 if nose else .49,1.83),STEEL,Basis.IDENTITY,.12)
		k.box(Vector3(0.,.017,.13),Vector3(width+.036,.22,1.446),PAINT,Basis.IDENTITY,.06)
		for j in 5:
			k.box(Vector3(0.,.015,.13+j*.151),Vector3(width+.061,.31,.056),DARK if j!=2 else AMBER,Basis(Vector3.RIGHT,.32))
	elif inside:
		k.box(Vector3(0.,.215,.04),Vector3(.389,.089,2.49),DARK,Basis.IDENTITY,.033)
		for j in [-1.,1.]:
			k.box(Vector3(0.,.312,j*.618),Vector3(.157,.23,.17),BRONZE)
	match kind:
		Rack.GUN:
			k.tube(Vector3(0,0,.65),Vector3(0,0,exit_z),.121,DARK,10,.083)
			for j in 4:
				var z:=exit_z+.27+.22*j
				k.tube(Vector3(0,0,z),Vector3(0,0,z+.062),.138,STEEL,10)
			k.tube(Vector3(0,0,exit_z+.19),Vector3(0,0,exit_z+.003),.133,EDGE,10,.107)
			k.tube(Vector3(0,0,exit_z+.01),Vector3(0,0,exit_z),.083,DARK,10)
		Rack.LANCE:
			k.tube(Vector3(0,0,.4),Vector3(0,0,exit_z+.06),.217,DARK,12,.177)
			for j in 5:
				var z:=exit_z+.096+.136*j
				k.tube(Vector3(0,0,z),Vector3(0,0,z+.064),.216,BRONZE,12,.199)
			k.lamp(4.2)
			k.tube(Vector3(0,0,exit_z+.16),Vector3(0,0,exit_z),.125,ICE,12,.093)
		Rack.ROCKET,Rack.HUNTER,Rack.SHELL,Rack.BOMB:
			var rail:=k
			k=Kit.new()
			k.coat(.76,.45)
			var radius:=.213 if kind==Rack.BOMB else .179
			if kind==Rack.BOMB: exit_z=-1.142
			var col:=AMBER if kind==Rack.SHELL else PAINT
			k.tube(Vector3(0,0,1.04),Vector3(0,0,exit_z+.362),radius,col,10)
			k.tube(Vector3(0,0,exit_z+.362),Vector3(0,0,exit_z),radius,STEEL,10,.044)
			k.tube(Vector3(0,0,exit_z+.404),Vector3(0,0,exit_z+.519),radius+.014,AMBER,10)
			for z in [-.51,.61]:
				k.tube(Vector3(0,0,z),Vector3(0,0,z+.086),radius+.017,DARK,10)
			for j in 4:
				var rot:=Basis(Vector3.BACK,PI*.25+PI*.5*j)
				k.box(rot*Vector3(0.,radius+.034,.873),Vector3(.04,.176,.356),STEEL,rot)
			k.lamp(2.2)
			k.tube(Vector3(0,0,exit_z+.032),Vector3(0,0,exit_z-.012),.05,ICE if kind==Rack.HUNTER else AMBER,8)
			projectiles[i]=k.install(mounts[i],metal,"Chambered")
			k=rail
		Rack.FLARE:
			k.box(Vector3(0.,0.,.04),Vector3(.619,.313,1.14),STEEL,Basis.IDENTITY,.11)
			for j in 5:
				k.tube(Vector3((j-2)*.101,0.,.22),Vector3((j-2)*.101,-.13,.66),.048,DARK,7)
	return k

func sync(system:Rack,highlight:=-1) -> void:
	rack=standard if system==null else system
	hud_slot=highlight
	for i in doors.size():
		doors[i].rotation.z=(1. if i==1 else -1.)*smoothstep(0.,.87,rack.aperture)*1.84
	for i in mounts.size():
		mounts[i].position=rack.mount(i)
		sockets[i].position=rack.exit_offset(i)
		sockets[i].basis=rack.socket(i).basis
		lamps[i].visible=i==highlight
		lamps[i].position=sockets[i].position
		var item:int=rack.mounted[i]
		if fitted[i]!=item:
			if projectiles[i]!=null:
				projectiles[i].visible=false
				projectiles[i].queue_free()
				projectiles[i]=null
			if pieces[i]!=null:
				pieces[i].visible=false
				pieces[i].queue_free()
				pieces[i]=null
			fitted[i]=item
			if item!=Rack.EMPTY:
				pieces[i]=_module(i,item).install(mounts[i],metal,Rack.SHORT[item])
		if pieces[i]:
			pieces[i].visible=not Rack.internal(i) or rack.aperture>.44
			if projectiles[i]:
				var releasing:=rack.bay==Rack.Bay.LAUNCHING and rack.last==i
				projectiles[i].visible=pieces[i].visible and rack.loaded(i) and not releasing
