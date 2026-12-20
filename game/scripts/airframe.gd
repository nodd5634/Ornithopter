extends Node3D

## S-08 "Kestrel". Rigid fuselage, eight shoulder gimbals and retractable skids.
const Kit = preload("res://scripts/fabricator.gd")
const Details = preload("res://scripts/airframe_details.gd")
const Flight = preload("res://scripts/flight.gd")
const HULL_SHADER = preload("res://shaders/hull.gdshader")
const STROKE_SHADER = preload("res://shaders/stroke.gdshader")
const ARMOUR := Color("767568")
const SKIN := Color("979483")
const EDGE := Color("b1ae98")
const STEEL := Color("515453")
const BLACK := Color("22272b")
const CARBON := Color("303536")
const GLASS := Color("183343")
const BRASS := Color("b1824d")
const STRIPE := Color("ce6022")
const LIGHT := Color("9fe8ec")
const PLUME := Color("ffb461")
const FOIL := Color("626664")

const STATIONS := [-1.65,-.41,.83,2.07]
const LENGTHS := [11.7,13.2,12.3,10.5]
const SWEEP := [-.28,-.044,.172,.42]

var metal: ShaderMaterial
var wings: Array[MeshInstance3D] = []
var legs: Array[MeshInstance3D] = []
var hull: MeshInstance3D
var phase_clock := 0.0
var blur := .56
var traces: Array[MeshInstance3D] = []
var blade_material := ShaderMaterial.new()

func build(texture: Texture2D) -> void:
	blade_material.shader = STROKE_SHADER
	metal = ShaderMaterial.new()
	metal.shader = HULL_SHADER
	metal.set_shader_parameter("surface_noise",texture)
	var k := Kit.new()
	var profile := PackedVector2Array([Vector2(-.51,1),Vector2(.51,1),Vector2(.94,.53),Vector2(1,-.12),Vector2(.79,-.76),Vector2(.49,-1),Vector2(-.49,-1),Vector2(-.79,-.76),Vector2(-1,-.12),Vector2(-.94,.53)])
	k.coat(.68,.43)
	k.loft_z([Vector4(-6.57,.42,.22,-.36),Vector4(-5.11,1.01,.42,-.34),Vector4(-3.1,1.28,.51,-.32),Vector4(-2.0,1.35,.72,-.2),Vector4(-1.55,1.33,1.16,.095),Vector4(1.84,1.23,1.17,.04),Vector4(3.43,.96,.87,.05),Vector4(4.74,.73,.57,.14),Vector4(7.7,.39,.31,.32),Vector4(8.56,.24,.22,.49)],profile,ARMOUR,STEEL)
	k.coat(.50,.14)
	var glass_outline := PackedVector2Array([Vector2(-.53,1),Vector2(.53,1),Vector2(.96,.4),Vector2(1,-1),Vector2(-1,-1),Vector2(-.96,.4)])
	var glass_stations := [Vector4(-6.28,.52,.12,-.065),Vector4(-4.74,1.02,.64,.484),Vector4(-3.23,1.18,.81,.635),Vector4(-2.37,1.21,.78,.606),Vector4(-1.64,1.22,.62,.545)]
	k.loft_z(glass_stations,glass_outline,GLASS)
	k.coat(.58,.36)
	for ring in glass_stations:
		for j in glass_outline.size():
			var a := glass_outline[j]
			var b := glass_outline[(j+1)%glass_outline.size()]
			k.tube(Vector3(a.x*ring.y,a.y*ring.z+ring.w,ring.x),Vector3(b.x*ring.y,b.y*ring.z+ring.w,ring.x),.058,BLACK,7)
	for s in [-1,1]:
		for i in range(1,glass_stations.size()):
			var a: Vector4 = glass_stations[i-1]
			var b: Vector4 = glass_stations[i]
			for idx in [1,2,3]:
				var uv := glass_outline[idx]
				k.tube(Vector3(s*uv.x*a.y,uv.y*a.z+a.w,a.x),Vector3(s*uv.x*b.y,uv.y*b.z+b.w,b.x),.067,STEEL,6)
		k.beam(Vector3(s*.48,-.26,-6.45),Vector3(s*1.21,-.34,-3.3),.19,.31,ARMOUR)
		k.beam(Vector3(s*1.21,-.34,-3.3),Vector3(s*1.37,-.36,-1.3),.24,.37,SKIN)
		k.tube(Vector3(s*.8,-.05,1.46),Vector3(s*.83,.09,3.87),.61,STEEL,10,.55)
		k.tube(Vector3(s*.83,.09,3.86),Vector3(s*.84,.14,4.32),.56,BLACK,14,.44)
		k.tube(Vector3(s*.84,.14,4.31),Vector3(s*.84,.14,4.36),.39,BRASS,14)
		k.lamp(7.5)
		k.tube(Vector3(s*.84,.14,4.37),Vector3(s*.84,.14,4.39),.32,PLUME,14)
		k.coat(.77,.36)
		k.tube(Vector3(s*.84,.14,4.4),Vector3(s*.84,.14,4.45),.16,BLACK,12)
		k.box(Vector3(s*1.39,-.52,-.73),Vector3(.92,.58,2.63),STEEL,Basis.IDENTITY,.29)
		for j in range(3):
			k.tube(Vector3(s*(1.19+.206*j),-.52,-1.4),Vector3(s*(1.19+.206*j),-.52,-2.48),.096,BLACK,8)
		k.tube(Vector3(s*1.05,-.67,-2.2),Vector3(s*1.05,-.67,-4.79),.118,BLACK,8,.073)
		k.tube(Vector3(s*1.05,-.67,-4.56),Vector3(s*1.05,-.67,-4.91),.107,STEEL,8)
		k.extrude([Vector3(s*.23,.29,6.22),Vector3(s*.38,.35,7.84),Vector3(s*1.32,1.77,8.51),Vector3(s*1.21,1.73,8.08)],Vector3(s*.095,-.070,0),STEEL)
		k.extrude([Vector3(s*.19,.37,6.56),Vector3(s*.32,.42,7.77),Vector3(s*2.73,.56,8.51),Vector3(s*2.67,.52,8.09)],Vector3(0,.074,0),ARMOUR)
		for i in range(4):
			var z: float = STATIONS[i]
			var center := Vector3(s*1.45,.72,z)
			k.beam(Vector3(s*.78,.27,z+.14),center,.63,.43,STEEL)
			k.tube(center-Vector3.UP*.31,center+Vector3.UP*.275,.364,BLACK,12)
			k.tube(center+Vector3.UP*.24,center+Vector3.UP*.31,.329,BRASS,12)
			k.tube(center+Vector3.UP*.31,center+Vector3.UP*.358,.235,ARMOUR,12)
			var blade := _blade(i,s)
			var moving := blade.install(self,metal,"Wing_%d_%d"%[s,i])
			moving.position = center
			wings.append(moving)
			for j in 2:
				var ghost := MeshInstance3D.new()
				ghost.mesh = moving.mesh
				ghost.name = "Slipstream_%d_%d_%d"%[s,i,j]
				ghost.material_override = blade_material
				ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(ghost)
				ghost.position = center
				traces.append(ghost)
		for j in range(2):
			var leg := Kit.new()
			leg.tube(Vector3.ZERO,Vector3(s*.96,-1.51,.39),.105,STEEL,8,.072)
			leg.tube(Vector3(0,.05,.86),Vector3(s*.79,-1.2,.35),.063,BRASS,8)
			leg.tube(Vector3(s*.7,-1.12,.31),Vector3(s*.96,-1.54,.39),.107,EDGE,8)
			leg.box(Vector3(s*.96,-1.61,.38),Vector3(.345,.18,1.67),CARBON,Basis.IDENTITY,.135)
			leg.tube(Vector3(s*.81,-1.49,.37),Vector3(s*1.12,-1.49,.37),.14,BLACK,10)
			var skid := leg.install(self,metal,"Skid_%d_%d"%[s,j])
			skid.position = Vector3(s*.74,-.61,-3.28 if j==0 else 1.65)
			legs.append(skid)
	Details.assemble(k)
	hull = k.install(self,metal,"Kestrel")
	hull.layers = 2

func _blade(i: int, s: int) -> Kit:
	var k := Kit.new()
	var length: float = LENGTHS[i]
	k.coat(.71,.34)
	k.tube(Vector3.ZERO,Vector3(s*1.61,.025,0),.176,CARBON,10,.123)
	k.tube(Vector3.ZERO,Vector3(s*.39,0,0),.231,ARMOUR,10,.26)
	k.tube(Vector3(s*.45,0,0),Vector3(s*.73,0,0),.21,BRASS,10)
	for j in [-1,1]:
		k.tube(Vector3(s*.38,0,.18*j),Vector3(s*2.35,0,.26*j),.055,STEEL,7,.029)
	var cuts := [.063,.146,.265,.55,.826,.866,.932,.988,1.]
	var widths := [.163,.391,.519,.502,.394,.373,.276,.126,.018]
	var prev: Array[Vector3] = []
	for j in cuts.size():
		var t: float = cuts[j]
		var w: float = widths[j]
		var origin := Vector3(s*length*t,.28*t*t+.075*sin(t*PI),.64*t*t*t-.14*t)
		var h := (.085-.053*t)
		var row: Array[Vector3] = [origin+Vector3(0,0,-w),origin+Vector3(0,h,-w*.48),origin+Vector3(0,h*.8,w*.77),origin+Vector3(0,-h*.47,w),origin+Vector3(0,-h*.92,-w*.78)]
		if j>0:
			for face in range(5):
				var n := (face+1)%5
				var ink := FOIL if face==1 else STEEL
				if face==0:
					ink = EDGE
				if j==5:
					ink = STRIPE
				if j>=7:
					ink = BLACK
				var outward := (row[face]+row[n])*.5-origin
				outward.x = 0.
				if face==1:
					outward = Vector3.UP
				if face==3:
					outward = Vector3.DOWN
				k.quad(prev[face],row[face],row[n],prev[n],ink,outward)
			k.tube(prev[0],row[0],.047*(1.-.65*t),EDGE,5)
			k.tube(prev[2],row[2],.032*(1.-.6*t),CARBON,5)
			if j in [2,3,4,6]:
				k.beam(row[0],row[2],.039,.053,BLACK)
				k.beam(row[0]+Vector3(s*.048,.01,0),row[2]+Vector3(s*.048,.01,0),.046,.062,SKIN)
			if j in [3,4]:
				for slot in range(4):
					var a := prev[2].lerp(row[2],.035+.24*slot)
					var b := prev[2].lerp(row[2],.255+.24*slot)
					k.extrude([a,b,b+Vector3(-s*.035,-.067,.232),a+Vector3(s*.042,-.068,.228)],Vector3.UP*.019,STEEL if slot%2 else ARMOUR,CARBON)
					k.tube(a,b,.034,BRASS,6)
		prev = row
	k.tube(Vector3(s*.49,.153,-.062),Vector3(s*3.48,.153,-.29),.042,BRASS,6,.019)
	k.tube(Vector3(s*.87,.149,.10),Vector3(s*3.07,.15,.226),.049,EDGE,6,.026)
	k.tube(Vector3(s*1.57,.125,-.247),Vector3(s*1.57,.125,.24),.083,BLACK,8)
	k.lamp(3.35)
	k.tube(Vector3(s*length*.937,.26,.49),Vector3(s*length*.969,.265,.49),.048,Color("ff4c27") if s<0 else Color("96ffd7"),6)
	return k

func animate(f: Flight, dt: float) -> void:
	position = f.pos
	basis = f.axes
	phase_clock += dt
	var open := smoothstep(.0,1.,f.span)
	for index in wings.size():
		var i := index%4
		var s := -1.0 if index<4 else 1.0
		var phase := f.phase + float(i)*1.69 + s*f.differential*.33
		var flap := sin(phase)*f.amplitude*(1.-s*f.differential)
		var sweep := lerpf(PI*.5-.036*(3-i),SWEEP[i]+smoothstep(40.,185.,f.airspeed)*.19,open)
		var dihedral := lerpf(-.067+.033*i,.084+.024*i,open)
		var feather := lerpf(.88,.064+cos(phase)*f.amplitude*.74,open)
		var wing := wings[index]
		wing.basis = Basis(Vector3.UP,-s*sweep)*Basis(Vector3.BACK,s*(dihedral+flap))*Basis(Vector3.RIGHT,feather)
		wing.position.y = .72+(1-open)*(i-1.35)*.22
		var flex := -.015*f.amplitude*cos(phase-.28)
		wing.set_instance_shader_parameter("flex",flex)
		var blade_speed := absf(cos(phase))*f.freq*f.amplitude
		for j in 2:
			var trace := traces[index*2+j]
			var alpha := blur*smoothstep(.16,1.32,blade_speed)*(.197-.087*j)
			trace.visible = alpha>.008
			if trace.visible:
				var past := phase - f.freq*TAU*(j+1)*.0063
				var old_flap := sin(past)*f.amplitude*(1.-s*f.differential)
				trace.position = wing.position
				trace.basis = Basis(Vector3.UP,-s*sweep)*Basis(Vector3.BACK,s*(dihedral+old_flap))*Basis(Vector3.RIGHT,feather)
				trace.set_instance_shader_parameter("flex",flex)
				trace.set_instance_shader_parameter("opacity",alpha)
	for i in legs.size():
		legs[i].rotation.z = (-1. if i<2 else 1.)*(1.-smoothstep(0.,1.,f.gear))*-1.53
		legs[i].visible = f.gear>.075
	metal.set_shader_parameter("reactor",f.engine+.076*sin(phase_clock*45))
	metal.set_shader_parameter("distress",1.0-f.health*.01)
