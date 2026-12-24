extends MeshInstance3D
## Short, wind-advected sheets from the aft pair. Each sample is in world
## space, so the streamlines record a reversal and fade behind the vehicle.
const Flight = preload("res://scripts/flight.gd")
const SHADER = preload("res://shaders/vortex.gdshader")
const COUNT:=34
const INTERVAL:=1./58.
var ribbon:=ImmediateMesh.new()
var finish:=ShaderMaterial.new()
var samples:=PackedVector3Array()
var opacity:=PackedFloat32Array()
var strength:=PackedFloat32Array()
var acc:=0.
var level:=0.
var head:=0
var used:=0
var last:=Vector3.INF
var enabled:=true

func create(grain:Texture2D) -> void:
	mesh=ribbon
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	finish.shader=SHADER
	finish.set_shader_parameter("grain",grain)
	samples.resize(COUNT*4)
	opacity.resize(COUNT)
	strength.resize(COUNT*4)
	reset()

func reset() -> void:
	used=0
	acc=0.
	level=0.
	head=0
	last=Vector3.INF
	visible=false
	ribbon.clear_surfaces()

static func foil(i:int) -> int:
	return 2+i if i<2 else 4+i

static func origin(f:Flight,i:int) -> Vector3:
	var b:=f.wings.blades[foil(i)]
	var local:=f.drive.tip(b.id>>1,1. if i%2==0 else -1.,b.span,f.airspeed,.985*b.reach())
	return f.pos+f.axes*local

func _sample(f:Flight) -> void:
	head=(head+COUNT-1)%COUNT
	used=mini(COUNT,used+1)
	for i in 4:
		var b:=f.wings.blades[foil(i)]
		strength[head*4+i]=smoothstep(.52,.93,b.span)*b.health
		samples[head*4+i]=origin(f,i)
	opacity[head]=level

func update(f:Flight,eye:Vector3,dt:float,storm:float) -> void:
	if not enabled or f.dead or f.on_ground:
		if used>0:
			reset()
		return
	if last.is_finite() and last.distance_squared_to(f.pos)>40.*40.:
		reset()
	last=f.pos
	var fast:=smoothstep(58.,163.,f.airspeed)
	var pull:=smoothstep(1.27,3.1,f.g_load)*smoothstep(32.,82.,f.airspeed)
	var barrel:=smoothstep(.6,2.8,absf(f.omega.z))*smoothstep(24.,96.,f.airspeed)
	var target:=maxf(.1*fast,maxf(pull,barrel))*smoothstep(.52,.93,maxf(f.drive.extensions[1],f.drive.extensions[3]))*(1.-.68*storm)
	level=lerpf(level,target,1.-exp(-dt*10.))
	if level<.012 and used==0:
		return
	acc+=dt
	if acc>=INTERVAL:
		acc=fmod(acc,INTERVAL)
		_sample(f)
	if used<2:
		return
	if level<.012 and opacity[(head+used-1)%COUNT]<.012 and opacity[(head+used/2)%COUNT]<.012:
		if opacity[(head+1)%COUNT]<.012:
			reset()
			return
	ribbon.clear_surfaces()
	for i in 4:
		if f.wings.blades[foil(i)].broken:
			continue
		ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP,finish)
		var prev:=f.pos
		var axis:=Vector3.UP
		for j in used:
			var sample_index:=(head+j)%COUNT
			var t:=float(j)/float(COUNT-1)
			var age:=j*INTERVAL+acc
			var p:=samples[sample_index*4+i]+f.wind*(age*.85)-Vector3.UP*(age*age*1.34)
			if j>0 and j<used-1:
				var a:=samples[((sample_index+COUNT-1)%COUNT)*4+i]
				var b:=samples[((sample_index+1)%COUNT)*4+i]
				p+=(a+b-2.*samples[sample_index*4+i])*.235
			if j==0:
				p=origin(f,i)
				prev=p+f.forward
			var unit:=(p-prev).cross(eye-p).normalized()
			if unit.length_squared()>.9:
				if unit.dot(axis)<0.:
					unit=-unit
				axis=unit
			prev=p
			var width:=.083+.56*pow(t,.77)
			ribbon.surface_set_color(Color(1.,1.,.63,.68*opacity[sample_index]*strength[sample_index*4+i]))
			ribbon.surface_set_uv(Vector2(0.,t))
			ribbon.surface_add_vertex(p-axis*width)
			ribbon.surface_set_uv(Vector2(1.,t))
			ribbon.surface_add_vertex(p+axis*width)
		ribbon.surface_end()
	visible=ribbon.get_surface_count()>0
