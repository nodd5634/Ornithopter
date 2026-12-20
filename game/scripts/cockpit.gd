extends Node3D

const Kit = preload("res://scripts/fabricator.gd")
const Flight = preload("res://scripts/flight.gd")
const Instrument = preload("res://scripts/instrument.gd")
const BLACK := Color("151e20")
const BASE := Color("242b2d")
const GREY := Color("494d4a")
const TIN := Color("969585")
const GOLD := Color("b78546")
const ICE := Color("71dad9")
const OCHRE := Color("ffb144")

var display := SubViewport.new()
var panel := Instrument.new()
var stick: MeshInstance3D
var lever: MeshInstance3D
var timer := 0.

func create(metal: Material) -> void:
	var k := Kit.new()
	_build_canopy(k)
	k.coat(.21,.62)
	k.box(Vector3(0,.06,-4.43),Vector3(1.68,.505,.544),BASE,Basis.IDENTITY,.175)
	k.box(Vector3(0,.308,-4.48),Vector3(1.71,.058,.54),BLACK,Basis.IDENTITY,.12)
	k.box(Vector3(0,.329,-4.389),Vector3(1.24,.072,.437),GREY,Basis.IDENTITY,.093)
	k.box(Vector3(0,.23,-4.144),Vector3(1.214,.346,.051),BLACK,Basis(Vector3.RIGHT,-.272),.02)
	k.box(Vector3(0,.036,-4.113),Vector3(1.16,.038,.14),GREY,Basis.IDENTITY,.04)
	k.beam(Vector3(-.911,.192,-4.49),Vector3(-.745,-.086,-3.57),.35,.41,BLACK)
	k.beam(Vector3(.911,.192,-4.49),Vector3(.745,-.086,-3.57),.35,.41,BLACK)
	for s in [-1,1]:
		k.coat(.46,.57)
		k.box(Vector3(s*.677,.179,-4.133),Vector3(.148,.312,.093),GREY,Basis(Vector3.RIGHT,-.21),.019)
		for j in 4:
			var p := Vector3(s*.683,.265-j*.061,-4.087+.013*j)
			k.box(p,Vector3(.099,.048,.029),BLACK)
			k.lamp(2.44)
			k.box(p+Vector3.BACK*.017,Vector3(.057,.017,.006),ICE if (j+s)%3 else OCHRE)
			k.coat(.57,.46)
		for j in 7:
			var pos := Vector3(s*(.089+.076*j),.417,-4.162)
			k.box(pos,Vector3(.046,.019,.018),BASE)
			k.lamp(1.66)
			k.box(pos+Vector3.BACK*.011,Vector3(.028,.008,.006),OCHRE if j>3 else ICE)
			k.coat(.42,.51)
		for j in 8:
			var p := Vector3(s*(.06+.069*j),-.024,-4.026)
			k.tube(p,p+Vector3.BACK*.038,.023,TIN,9,.021)
			k.tube(p+Vector3.BACK*.037,p+Vector3.BACK*.064,.016,BLACK,9)
			k.lamp(1.7)
			k.box(p+Vector3(0,-.033,.067),Vector3(.02,.009,.005),ICE if j%3 else OCHRE)
			k.coat(.32,.48)
		k.box(Vector3(s*.619,.031,-4.073),Vector3(.08,.109,.087),TIN,Basis.IDENTITY,.025)
		k.tube(Vector3(s*.622,.03,-4.038),Vector3(s*.622,.03,-4.0),.031,BLACK,12)
	k.install(self,metal,"Dashboard")
	var stick_kit := Kit.new()
	stick_kit.tube(Vector3.ZERO,Vector3(0,.342,-.052),.034,GREY)
	stick_kit.box(Vector3(0,.382,-.041),Vector3(.101,.131,.136),BASE,Basis.IDENTITY,.04)
	stick_kit.tube(Vector3(0,.399,.018),Vector3(0,.399,.031),.032,Color("952d17"))
	stick = stick_kit.install(self,metal,"Control_column")
	stick.position = Vector3(.31,-.314,-3.873)
	var drive := Kit.new()
	drive.box(Vector3(0,.16,0),Vector3(.048,.299,.066),GREY)
	drive.tube(Vector3(-.076,.331,0),Vector3(.076,.331,0),.053,BLACK)
	drive.box(Vector3(0,.377,0),Vector3(.104,.013,.036),GOLD)
	lever = drive.install(self,metal,"Collective")
	lever.position = Vector3(-.566,-.299,-3.91)
	display.size = Vector2i(1024,256)
	display.disable_3d = true
	display.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(display)
	display.add_child(panel)
	panel.size = display.size
	var screen := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(1.153,.28825)
	screen.mesh = quad
	screen.position = Vector3(0,.231,-4.111)
	screen.rotation.x = -.272
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = display.get_texture()
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	mat.albedo_color = Color(1.37,1.37,1.37)
	screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	screen.material_override = mat
	add_child(screen)
	position = Vector3(0,.048,-.085)
	visible = false

func _build_canopy(k: Kit) -> void:
	# The inner safety frame is independent of the outside glazing layer.
	# Chamfered uprights leave the instrument sightline and gun axis clear.
	k.coat(.32,.64)
	k.box(Vector3(0,-.183,-3.657),Vector3(2.36,.104,3.02),BLACK)
	k.box(Vector3(0,1.426,-3.308),Vector3(1.55,.16,1.36),BLACK)
	k.box(Vector3(0,.43,-2.29),Vector3(2.45,1.76,.13),BASE)
	k.beam(Vector3(-.784,1.24,-4.522),Vector3(.784,1.24,-4.522),.092,.074,BLACK)
	k.beam(Vector3(-.765,1.28,-4.473),Vector3(.765,1.28,-4.473),.071,.063,GREY)
	k.beam(Vector3(-.99,.142,-4.776),Vector3(.99,.142,-4.776),.185,.17,BLACK)
	k.box(Vector3(0,.075,-4.77),Vector3(1.918,.243,.35),BASE,Basis.IDENTITY,.18)
	for s in [-1,1]:
		var foot := Vector3(s*.978,.145,-4.676)
		var head := Vector3(s*.675,1.23,-4.526)
		var lower := Vector3(s*1.226,.112,-3.22)
		var upper := Vector3(s*1.148,.776,-3.156)
		var roof := Vector3(s*.74,1.384,-3.644)
		k.beam(foot,head,.107,.101,BLACK)
		k.beam(foot+Vector3.BACK*.047,head+Vector3.BACK*.047,.086,.063,BASE)
		k.tube(foot+Vector3(-s*.055,0,.023),head+Vector3(-s*.055,0,.023),.016,GREY,8)
		k.tube(foot+Vector3(s*.056,0,.025),head+Vector3(s*.056,0,.025),.012,BLACK,7)
		k.beam(head,roof,.14,.124,BASE)
		k.beam(foot,lower,.14,.206,BASE)
		k.beam(head,upper,.08,.084,BLACK)
		k.beam(lower,upper,.166,.113,BLACK)
		k.beam(roof,upper,.087,.102,BASE)
		k.beam(foot.lerp(head,.83),head+Vector3(s*.039,.073,0),.15,.112,BASE)
		k.beam(head+Vector3(-s*.14,.006,.026),head+Vector3(s*.124,.0,.018),.082,.088,BASE)
		k.beam(upper,Vector3(s*1.207,.719,-2.209),.127,.142,BLACK)
		k.beam(lower,Vector3(s*1.212,.133,-2.166),.21,.25,BASE)
		k.extrude([foot,lower,Vector3(s*1.22,-.25,-3.22),Vector3(s*.971,-.25,-4.676)],Vector3(-s*.04,0,0),BASE)
		for j in 12:
			var p := foot.lerp(head,.052+j*.081)
			k.tube(p+Vector3.BACK*.078,p+Vector3.BACK*.086,.0145,BLACK,8)
			k.tube(p+Vector3.BACK*.086,p+Vector3.BACK*.091,.009,TIN,6)
		for j in 3:
			var p := foot.lerp(head,.164+.028*j)+Vector3.BACK*.087
			k.beam(p-Vector3(.039,.013*s,0),p+Vector3(.039,.013*s,0),.013,.009,GOLD)
		k.tube(foot.lerp(head,.10)+Vector3(s*.113,0,.047),foot.lerp(head,.49)+Vector3(s*.113,0,.047),.022,BLACK)
		for t in [.10,.49]:
			k.tube(foot.lerp(head,t),foot.lerp(head,t)+Vector3(s*.113,0,.047),.023,GREY)
		k.box(Vector3(s*.914,.12,-4.21),Vector3(.25,.32,.73),BASE,Basis.IDENTITY,.073)
		k.tube(Vector3(s*.885,.142,-3.95),Vector3(s*.885,.142,-3.795),.096,BLACK,14)
		k.rim(Vector3(s*.885,.142,-3.788),Vector3.BACK,.08,.012,TIN,22)
		for j in 7:
			var v := Vector3(cos(j*.69-.4),sin(j*.69-.4),0)
			k.beam(Vector3(s*.885,.142,-3.781)+v*.044,Vector3(s*.885,.142,-3.781)+v*.063,.006,.006,TIN)
		k.lamp(1.5)
		k.beam(Vector3(s*.885,.142,-3.775),Vector3(s*.91,.185,-3.775),.009,.005,OCHRE,Vector3.BACK)
		k.coat(.37,.6)
	for j in range(-7,8):
		var p := Vector3(j*.085,1.239,-4.454)
		k.tube(p,p+Vector3.BACK*.008,.009,TIN,6)

func update(f: Flight, dt: float, active: bool) -> void:
	visible = active
	if not active:
		timer = 0
		return
	stick.rotation = Vector3(f.omega.x*.27,0,-f.omega.y*.144-f.omega.z*.12)
	lever.rotation.x = -.64*f.engine
	timer -= dt
	if timer<=0:
		panel.f = f
		panel.queue_redraw()
		display.render_target_update_mode = SubViewport.UPDATE_ONCE
		timer = 1./36.
