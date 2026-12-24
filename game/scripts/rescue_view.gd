extends Node3D

const Session=preload("res://scripts/sortie.gd")
const Kit=preload("res://scripts/fabricator.gd")
const SURVIVAL:=Color("dc642b")
const STEEL:=Color("525d61")
const DARK:=Color("212a30")
const AMBER:=Color("ffb336")
const WHITE:=Color("f3dfb1")
const COOL:=Color("83ffff")
var capsule:MeshInstance3D
var line:MeshInstance3D
var grab:MeshInstance3D
var drum:MeshInstance3D
var lamps:Array[MeshInstance3D]=[]
var light:=OmniLight3D.new()
var landing:=Vector3.INF

func create(metal:ShaderMaterial) -> void:
	visible=false
	var k:=Kit.new()
	k.coat(.26,.48)
	# Stretcher with lifting harness, viewport and two protective rails.
	k.box(Vector3.ZERO,Vector3(.86,.52,2.19),SURVIVAL,Basis.IDENTITY,.15)
	k.box(Vector3(0,.217,.26),Vector3(.762,.27,1.32),WHITE,Basis.IDENTITY,.14)
	k.coat(.82,.19)
	k.box(Vector3(0,.205,-.597),Vector3(.71,.32,.72),Color("193e46"),Basis(Vector3.RIGHT,-.14),.127)
	for sign_x in [-1.,1.]:
		k.tube(Vector3(.414*sign_x,-.18,-1.02),Vector3(.414*sign_x,-.18,1.02),.043,STEEL,8)
		for z in [-.64,.64]:
			k.tube(Vector3(.38*sign_x,.14,z),Vector3(0,.71,0),.018,DARK,6)
	for z in [-.22,.74]:
		k.box(Vector3(0,.064,z),Vector3(.89,.62,.073),DARK,Basis.IDENTITY,.032)
	k.tube(Vector3.UP*.66,Vector3.UP*.76,.12,STEEL)
	k.lamp(2.35)
	k.box(Vector3(0,.36,.275),Vector3(.41,.025,.105),AMBER)
	k.box(Vector3(0,.36,.275),Vector3(.105,.025,.41),AMBER)
	for sign_x in [-1.,1.]:
		k.box(Vector3(.441*sign_x,-.035,.13),Vector3(.03,.054,1.18),AMBER)
	capsule=k.install(self,metal,"SurvivalPod")
	k=Kit.new()
	k.tube(Vector3.ZERO,Vector3.FORWARD,.026,DARK,8)
	for j in 10:
		k.tube(Vector3.FORWARD*(.02+.1*j),Vector3.FORWARD*(.038+.1*j),.029,WHITE,8)
	line=k.install(self,metal,"Towline")
	k=Kit.new()
	k.tube(Vector3.DOWN*.08,Vector3.UP*.17,.129,SURVIVAL,10,.063)
	k.lamp(4.)
	k.tube(Vector3.DOWN*.05,Vector3.UP*.025,.14,COOL,10)
	grab=k.install(self,metal,"Latch")
	k=Kit.new()
	k.tube(Vector3.LEFT*.39,Vector3.RIGHT*.21,.217,STEEL,12)
	for offset in [-.19,.17]:
		k.tube(Vector3.RIGHT*(offset-.046),Vector3.RIGHT*(offset+.046),.238,SURVIVAL,12)
	k.lamp(3.)
	k.box(Vector3(.22,0,0),Vector3(.03,.073,.19),COOL)
	drum=k.install(self,metal,"Hoist")
	k=Kit.new()
	k.tube(Vector3.DOWN*.45,Vector3.UP*.16,.21,DARK,8,.14)
	k.tube(Vector3.UP*.16,Vector3.UP*.6,.066,SURVIVAL,8)
	k.lamp(5.)
	k.tube(Vector3.UP*.57,Vector3.UP*.82,.119,AMBER,10)
	var beacon:=k.mesh()
	for j in 8:
		var lamp:=MeshInstance3D.new()
		lamp.mesh=beacon
		lamp.material_override=metal
		add_child(lamp)
		lamps.append(lamp)
	light.light_color=AMBER
	light.omni_range=8.
	light.distance_fade_enabled=true
	light.distance_fade_begin=126.
	add_child(light)

func render(s:Session) -> void:
	var job:=s.rescue
	visible=job.active and not job.aboard and not s.f.dead
	if not visible: return
	var top:=job.hook(s.f)
	drum.transform=Transform3D(s.f.axes,top)
	if landing!=job.signal_point:
		landing=job.signal_point
		for j in lamps.size():
			var angle:=TAU*j/lamps.size()
			var p:=landing+Vector3(sin(angle),0,cos(angle))*job.HOVER_RADIUS
			p.y=s.world.ground(p)
			lamps[j].position=p
	var close:=landing.distance_squared_to(s.f.pos)<1800.*1800.
	for lamp in lamps: lamp.visible=close
	capsule.visible=close
	var travel:=job.lift()
	var rest:=landing+Vector3.UP*.32
	var loading:=smoothstep(.9,1.,job.reel)
	var p:=rest.lerp(top-Vector3.UP*.82,travel)
	var latch:=p+Vector3.UP*.76
	var end:=top.lerp(latch,smoothstep(0.,.29,job.reel))
	capsule.basis=Basis(Vector3.UP,-s.f.yaw*travel)
	capsule.position=p.lerp(s.f.pos+s.f.axes*Vector3(.1,.02,-1.26),loading)
	var delta:=end-top
	line.visible=delta.length()>.09 and loading<.48
	grab.visible=line.visible
	if line.visible:
		var pointing:=Basis.looking_at(delta.normalized(),Vector3.BACK if absf(delta.normalized().y)>.97 else Vector3.UP)
		line.transform=Transform3D(pointing.scaled_local(Vector3(1.,1.,delta.length())),top)
		grab.position=end
	light.position=p+Vector3.UP*.92
	light.light_energy=(1.1+4.3*pow(.5+.5*sin(s.time*5.2),6.))*(1.-travel)
