extends Node3D

## S-08 "Kestrel". Rigid fuselage, four double-acting saddles and retractable skids.
const Kit = preload("res://scripts/fabricator.gd")
const Details = preload("res://scripts/airframe_details.gd")
const Flight = preload("res://scripts/flight.gd")
const HULL_SHADER = preload("res://shaders/hull.gdshader")
const VEIL_SHADER = preload("res://shaders/veil.gdshader")
const SHADE_SHADER = preload("res://shaders/shade.gdshader")
const SWEEP_SHADER = preload("res://shaders/sweep.gdshader")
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
const FOIL := Color("4c5354")

const Drive = preload("res://scripts/wing_drive.gd")
const Hardware = preload("res://scripts/wing_hardware.gd")
## The crank model turns at 4-7 Hz for its forces. The eye gets the insect-like beat:
## the drawn stroke runs this much faster once the wings carry weight.
const FLICKER := 3.4
## Seconds of motion the eye blends into one image. Longer than a frame, so the
## haze looks the same at any frame rate and never strobes between poses.
const EXPOSURE := 1./36.
var yokes: Array[MeshInstance3D] = []
var cranks: Array[MeshInstance3D] = []
var metal: ShaderMaterial
## The same paint for blades in motion; receives every hull parameter through tint().
var veil: ShaderMaterial
var wings: Array[MeshInstance3D] = []
var legs: Array[MeshInstance3D] = []
var hull: MeshInstance3D
var phase_clock := 0.0
var blur := .56
var fans: Array[MeshInstance3D] = []
## Blended blades cast no shadow of their own; these solid twins only cast.
var shades: Array[MeshInstance3D] = []
var beat := PackedFloat64Array([0.,0.,2.51,2.51,0.,0.,2.51,2.51])
const PayloadView=preload("res://scripts/payload_view.gd")
var payload:=PayloadView.new()
const GroundJacks = preload("res://scripts/ground_jacks.gd")
var jacks := GroundJacks.new()
var blade_material := ShaderMaterial.new()
var shade_material := ShaderMaterial.new()

func build(texture: Texture2D) -> void:
	blade_material.shader = SWEEP_SHADER
	shade_material.shader = SHADE_SHADER
	blade_material.set_shader_parameter("grain",texture)
	metal = ShaderMaterial.new()
	metal.shader = HULL_SHADER
	veil = ShaderMaterial.new()
	veil.shader = VEIL_SHADER
	tint("surface_noise",texture)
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
		k.extrude([Vector3(s*.23,.29,6.22),Vector3(s*.38,.35,7.84),Vector3(s*1.32,1.77,8.51),Vector3(s*1.21,1.73,8.08)],Vector3(s*.095,-.070,0),STEEL)
		k.extrude([Vector3(s*.19,.37,6.56),Vector3(s*.32,.42,7.77),Vector3(s*2.73,.56,8.51),Vector3(s*2.67,.52,8.09)],Vector3(0,.074,0),ARMOUR)
		for station in 2:
			var key := ("Port" if s<0 else "Starboard")+("_Fore" if station==0 else "_Aft")
			var rocker := Hardware.rocker(s).install(self,metal,key+"_Yoke")
			yokes.append(rocker)
			cranks.append(Hardware.cam_disk(s).install(rocker,metal,"Eccentric"))
			var blade := _blade(station,s).mesh()
			for tier in ["Upper","Lower"]:
				var moving := MeshInstance3D.new()
				moving.mesh=blade
				moving.name=tier
				moving.material_override=metal
				moving.set_instance_shader_parameter("spar_length",Drive.LENGTHS[station])
				moving.extra_cull_margin=.88
				rocker.add_child(moving)
				wings.append(moving)
				var shade := MeshInstance3D.new()
				shade.mesh=blade
				shade.name=tier+"_Shade"
				shade.material_override=shade_material
				shade.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				rocker.add_child(shade)
				shades.append(shade)
				var fan := MeshInstance3D.new()
				fan.mesh=_sweep(s)
				fan.name=tier+"_Sweep"
				fan.material_override=blade_material
				fan.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				fan.custom_aabb=AABB(Vector3(-14,-14,-3),Vector3(28,28,6))
				fan.set_instance_shader_parameter("span_length",Drive.LENGTHS[station])
				rocker.add_child(fan)
				fans.append(fan)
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
	jacks.visible=false
	add_child(jacks)
	add_child(payload)
	payload.create(metal)

func _blade(i: int, s: int) -> Kit:
	var k := Kit.new()
	var length: float = Drive.LENGTHS[i]
	k.coat(.71,.34)
	k.tube(Vector3.ZERO,Vector3(s*1.61,.025,0),.176,CARBON,10,.123)
	k.tube(Vector3.ZERO,Vector3(s*.39,0,0),.231,ARMOUR,10,.26)
	k.tube(Vector3(s*.45,0,0),Vector3(s*.73,0,0),.21,BRASS,10)
	for j in [-1,1]:
		k.tube(Vector3(s*.38,0,.18*j),Vector3(s*2.35,0,.26*j),.055,STEEL,7,.029)
	var prev: Array[Vector3] = []
	for j in Drive.CUTS.size():
		var t: float = Drive.CUTS[j]
		var w: float = Drive.WIDTHS[j]
		var origin := Drive.spar(i+(2 if s>0 else 0),t)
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
	k.tube(Vector3(s*length*.937,.082,.416),Vector3(s*length*.969,.092,.487),.048,Color("ff4c27") if s<0 else Color("96ffd7"),6)
	return k

func tint(key: String, value: Variant) -> void:
	metal.set_shader_parameter(key,value)
	veil.set_shader_parameter(key,value)
	if key=="solar_power":
		blade_material.set_shader_parameter(key,value)

## Two chordwise sheets across the stroke plus a blade-shaped cap at each end.
func _sweep(s: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quad := func(points: Array) -> void:
		for n in [0,1,2,2,1,3]:
			var q: Array = points[n]
			st.set_uv(Vector2(q[0],q[1]))
			st.set_uv2(Vector2(q[2],q[3]))
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(s,0,0))
	for i in 14:
		var a := i/14.
		var b := (i+1)/14.
		for z in [-.5,.5]:
			for j in 12:
				quad.call([[a,j/12.,z,0.],[b,j/12.,z,0.],[a,(j+1)/12.,z,0.],[b,(j+1)/12.,z,0.]])
		for e in [0.,1.]:
			for j in 4:
				var z0 := -1.+j*.5
				quad.call([[a,e,z0,1.],[b,e,z0,1.],[a,e,z0+.5,1.],[b,e,z0+.5,1.]])
	return st.commit()

## How far the drawn beat has left the eye behind: 0 separate strokes, 1 a haze.
func smear(f: Flight, ch: int) -> float:
	return smoothstep(1.3,3.6,f.drive.hz[ch])*smoothstep(.03,.17,f.drive.stroke)*smoothstep(.6,.95,f.drive.extensions[ch])*minf(1.,blur*1.7)

## Crank travel inside one exposure, short of a full turn.
static func window(rate: float, dt: float) -> float:
	return clampf(rate*TAU*maxf(EXPOSURE,dt),.6,TAU*.96)

func animate(f: Flight, dt: float) -> void:
	position = f.pos
	basis = f.axes
	phase_clock += dt
	var d := f.drive
	var shiver := 0.
	for ch in 4:
		yokes[ch].transform=d.yoke(ch,f.span,f.airspeed)
		cranks[ch].rotation.x=d.phase[ch]*Drive.side(ch)
		for tier in 2:
			var layer := 1. if tier==0 else -1.
			var index := ch*2+tier
			var wing := wings[index]
			var blade: Flight.WingBank.Blade=f.wings.blades[index]
			var intact: bool=not blade.broken
			wing.visible=intact
			var haze:=smear(f,ch)*smoothstep(.05,.8,blade.quality)
			var rate:=d.individual_rate(index)*lerpf(1.,FLICKER,haze)
			beat[index]=fposmod(beat[index]+rate*TAU*dt,TAU)
			if haze<.02:
				beat[index]=lerp_angle(beat[index],d.blade_phase[index],1.-exp(-dt*6.))
			var ahead:=wrapf(beat[index]-d.blade_phase[index],-PI,PI)/(TAU*maxf(.05,d.individual_rate(index)))
			var wear:=1.-minf(blade.health,minf(blade.hinge,blade.motor))
			var torn:=blade.reach()
			var arc:=d.arc(ch,f.span)
			arc=Vector2(arc.x,arc.x+(arc.y-arc.x)*blade.quality)
			shiver+=haze*d.stroke*sin(beat[index])*.125
			wing.transform=d.blade_local(ch,layer,f.span,ahead)
			# A damaged crank drives its blades unevenly: a small flutter on top of the beat.
			var flutter := wear*wear*.0022*sin(phase_clock*(29.+ch*3.)+tier*1.7)
			wing.set_instance_shader_parameter("flex",d.flex(ch,layer,f.span,ahead)+flutter)
			wing.set_instance_shader_parameter("wear",1.-blade.health)
			wing.set_instance_shader_parameter("smear",haze)
			wing.material_override=veil if haze>.03 else metal
			wing.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if haze>.03 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			var shade := shades[index]
			# Higher up a blade shadow is thinner than a shadow texel.
			shade.visible=intact and haze>.03 and f.height<170.
			if shade.visible:
				shade.transform=wing.transform
				shade.set_instance_shader_parameter("flex",d.flex(ch,layer,f.span,ahead))
				shade.set_instance_shader_parameter("reach",Drive.LENGTHS[ch&1]*torn)
			var fan := fans[index]
			fan.visible=intact and haze>.03
			if fan.visible:
				var turn := Drive.side(ch)*layer
				fan.position=Vector3(Drive.side(ch)*.32,layer*Drive.GAP,0.)
				fan.set_instance_shader_parameter("arc",arc*turn+Vector2.ONE*Drive.side(ch)*d.dihedral[ch])
				fan.set_instance_shader_parameter("mirror",layer)
				fan.set_instance_shader_parameter("bend",-layer*.009*d.stroke)
				fan.set_instance_shader_parameter("pitch",layer*minf(.56,d.stroke*1.73))
				fan.set_instance_shader_parameter("window",Vector2(beat[index],window(rate,dt)))
				fan.set_instance_shader_parameter("opacity",haze)
				fan.set_instance_shader_parameter("cut",torn)
	# The hull hangs from eight beating blades and trembles with them.
	# Keep the render root on the physical hardpoints; camera shake carries vibration.
	jacks.update(f,metal)
	var fold_angle := (1.-smoothstep(0.,1.,f.gear))*1.53
	# Slide the hinge up its rail as the skids rotate into the belly.
	var guide := 1.7*cos(fold_angle)+1.1325*sin(fold_angle)
	for i in legs.size():
		legs[i].rotation.z = (1. if i<2 else -1.)*fold_angle
		legs[i].position.y = guide-Flight.BELLY-Flight.STRUT*f.gear
		legs[i].visible = f.gear>.075
	tint("reactor",f.engine+.076*sin(phase_clock*45))
	tint("distress",1.0-f.health*.01)
