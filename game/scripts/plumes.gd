extends Node3D
## Bounded, instanced billboards. Simulation of all effects stops with the flight.
const Planet = preload("res://scripts/planet.gd")
const Rig = preload("res://scripts/rig.gd")
const Session = preload("res://scripts/sortie.gd")
const DUST_SHADER = preload("res://shaders/dust.gdshader")
const DUST := 0
const FIRE := 1
const SPARK := 2
const GLOW := 3
const FRAGMENT := 4
const POOL := 672
const SAND := Color(.61,.325,.122)
const HAZE := Color(.69,.443,.187)
const ASH := Color(.092,.073,.057)
const HOT := Color(1.,.337,.047)
const PALE := Color(1.,.787,.381)
class Puff:
	var pos := Vector3.ZERO
	var v := Vector3.ZERO
	var size := 1.
	var expand := 1.
	var width := 1.
	var remaining := 1.
	var life := 1.
	var kind := 0
	var angle := 0.
	var spin := 0.
	var gravity := 0.
	var tint := Color.WHITE
	var strength := 1.
	var shape := 0.
	var hidden := false

var active: Array[Puff]=[]
var free_list: Array[Puff]=[]
var mm := MultiMesh.new()
var world: Planet
var rng := RandomNumberGenerator.new()
var amount := 1.
var near_budget := 0.
var ambient_budget := 0.
var drift_budget := 0.
var smoke_budget := 0.
var worm_budget := 0.
var light_nodes: Array[OmniLight3D]=[]
var brightness := 1.

func create(p: Planet, grain: Texture2D) -> void:
	world=p
	rng.seed=18764
	var mesh := QuadMesh.new()
	mesh.size=Vector2.ONE
	mm.mesh=mesh
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	mm.use_custom_data=true
	mm.instance_count=POOL
	mm.visible_instance_count=0
	var n := MultiMeshInstance3D.new()
	n.multimesh=mm
	n.custom_aabb=AABB(Vector3(-50000,-1000,-50000),Vector3(100000,12000,100000))
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var paint := ShaderMaterial.new()
	paint.shader=DUST_SHADER
	paint.set_shader_parameter("grain",grain)
	n.material_override=paint
	add_child(n)
	for i in POOL:
		free_list.append(Puff.new())
	for i in 5:
		var light := OmniLight3D.new()
		light.light_color=Color("ffb057")
		light.light_energy=0
		light.visible=false
		light.omni_range=28.
		add_child(light)
		light_nodes.append(light)

func reset() -> void:
	free_list.append_array(active)
	active.clear()
	mm.visible_instance_count=0
	for light in light_nodes:
		light.visible=false
		light.light_energy=0

func _flash(p: Vector3, intensity: float, radius: float, color:=Color("ffb04a")) -> void:
	var light:=light_nodes[0]
	for slot in light_nodes:
		if slot.light_energy<light.light_energy:
			light=slot
	light.position=p
	light.light_color=color
	light.light_energy=intensity
	light.omni_range=radius
	light.visible=true

func _random(sx: float,sy: float,sz: float) -> Vector3:
	return Vector3(rng.randf_range(-sx,sx),rng.randf_range(-sy,sy),rng.randf_range(-sz,sz))

func _add(p: Vector3, v: Vector3, kind: int, sz: float, growth: float, ttl: float, color: Color, opacity:=1., g:=0., stretch:=1., bearing:=INF) -> void:
	if free_list.is_empty():
		return
	var q: Puff=free_list.pop_back()
	q.pos=p
	q.v=v
	q.kind=kind
	q.size=sz
	q.expand=growth
	q.width=stretch
	q.life=ttl
	q.remaining=ttl
	q.tint=color
	q.strength=opacity
	q.gravity=g
	q.angle=rng.randf_range(0.,TAU) if is_inf(bearing) else bearing
	q.spin=rng.randf_range(-1.,1.) if is_inf(bearing) else 0.
	q.shape=rng.randf()*4.
	active.append(q)

func _burst(p: Vector3, v: Vector3, strength: float, amount_scale:=1.) -> void:
	_flash(p,9.*strength,44.*strength)
	_add(p,v*.26,GLOW,24.*strength,13.,.36,PALE,1.)
	for i in ceili(amount*amount_scale*15):
		var vec := _random(1.,1.,1.).normalized()*rng.randf_range(3.,20.)*strength
		_add(p+vec*.1,v*.13+vec,FIRE,rng.randf_range(1.,4.)*strength,10.*strength,rng.randf_range(.4,1.25),HOT,.98,-2.5)
	for i in ceili(amount*amount_scale*20):
		var vec := _random(1.,1.,1.).normalized()*rng.randf_range(4.,14.)*strength
		_add(p+vec*.05,vec+Vector3.UP*4.+v*.15,DUST,rng.randf_range(2.,5.),22.*strength,rng.randf_range(1.4,3.8),ASH.lerp(SAND,rng.randf_range(.0,.18)),.8,-1.1)
	for i in ceili(amount*amount_scale*50):
		var vec := _random(1.,1.,1.).normalized()*rng.randf_range(12.,80.)*strength
		_add(p,vec+v*.23,SPARK,rng.randf_range(.19,.58)*strength,.12,rng.randf_range(.39,1.46),PALE if i%2 else HOT,1.,23.,.38)
		if i%3==0:
			_add(p,vec*.65+Vector3.UP*6.,FRAGMENT,rng.randf_range(.32,1.18)*strength,.0,rng.randf_range(.65,2.2),ASH,1.,32.,.48)
	if p.y-world.ground(p)<28.:
		_dust_ring(p,23.*strength,33.*strength)

func _dust_ring(p: Vector3, r: float, count: float) -> void:
	for j in ceili(count*amount):
		var a := rng.randf()*TAU
		var d := Vector3(sin(a),0,cos(a))
		var at := p+d*r*rng.randf_range(.08,.48)
		at.y=world.ground(at)+rng.randf_range(.33,1.7)
		_add(at,d*r*rng.randf_range(.43,1.36)+Vector3.UP*rng.randf_range(1.36,6.8),DUST,2.+r*.15,r*.73,rng.randf_range(.83,2.7),SAND,.68,1.7)

func consume(e: Dictionary, s: Session, cam: Rig) -> void:
	var p: Vector3=e.pos
	var power: float=e.power
	var v: Vector3=e.v
	var distance := cam.position.distance_to(p)
	match e.kind:
		"destroy","blast":
			_burst(p,v,1.72 if e.kind=="destroy" else power)
			cam.bump(clampf(power*85./maxf(5.,distance),.0,1.12))
		"gun","enemy":
			_add(p,v*11.,GLOW,2.2,-.51,.092,PALE,1.)
			_add(p+v*.5,v*5.,FIRE,1.2,.24,.06,HOT,1.)
			if e.kind=="gun":
				cam.bump(.062)
				_flash(p,.88,4.)
		"launch","hunter","lob":
			_flash(p,2.7,7.)
			cam.bump(.35)
			_add(p,v*11.,GLOW,5.,-.51,.136,PALE,.91)
			for i in 8:
				_add(p,s.f.vel*.55+_random(3.,3.,3.),DUST,1.47,4.,.65,HAZE,.42)
		"laser":
			cam.bump(.039)
			_flash(p,1.17,5.,Color("54dffa"))
			_add(p,v*7.,GLOW,1.24,-.25,.108,Color(.24,.87,1.),.83)
		"trail":
			_add(p,-v*.017+_random(.67,.67,.67),DUST,.91,3.9,rng.randf_range(.76,1.64),Color(.57,.519,.38),.62)
		"spark","hit","absorb","fracture":
			var cold: bool=e.kind=="absorb"
			var tint := Color(.16,.68,.91) if cold else HOT
			_add(p,Vector3.ZERO,GLOW,3.1,1.,.21,tint)
			for j in ceili(7*amount):
				_add(p,_random(16.,19.,12.),SPARK,.265,.19,.34,tint,1.,11.)
			if e.kind=="hit":
				cam.bump(.38)
			if e.kind=="absorb":
				cam.bump(.2)
		"flare":
			for j in 18:
				var sign_x:=1. if j%2 else -1.
				var vec := s.f.axes*Vector3(sign_x*rng.randf_range(11.,41.),rng.randf_range(-6.,17.),rng.randf_range(9.,28.))
				var pos := p + s.f.axes.x*sign_x*1.4
				_add(pos,vec+v*.48,SPARK,.71,.57,2.36,PALE,1.,13.)
				_add(pos,vec+v*.48,GLOW,4.5,2.49,2.36,HOT,.87,13.)
			_flash(p,3.,12.)
			cam.bump(.12)
		"land":
			_dust_ring(p,minf(21.,4.5+power*.55),29.)
			cam.bump(minf(.98,power*.037))
		"breach":
			_dust_ring(p,76.,92.)
			cam.bump(minf(.86,100./maxf(distance,2.)))

func _atmosphere(dt: float,s: Session,cam: Rig) -> void:
	var f := s.f
	brightness=.21+.79*smoothstep(-.03,.25,cos((s.hour-12.)*PI/12.))
	var proximity := 1.-smoothstep(2.,26.,f.height)
	var wash := proximity*clampf(f.lift_fraction*.83+f.speed*.01+f.freq*.064,0.,1.47)
	if wash>.035:
		near_budget+=dt*61.*wash*amount
		while near_budget>=1.:
			near_budget-=1.
			var a:=rng.randf()*TAU
			var d:=Vector3(cos(a),0,sin(a))
			var p:=f.pos+d*rng.randf_range(1.71,9.4)
			p.y=world.ground(p)+.48
			var on_pad:=f.pos.distance_to(world.site_pos(world.closest_site(p)))<30.
			var v:=d*rng.randf_range(7.,17.)+f.vel*.126+f.wind*.4+Vector3.UP*rng.randf_range(1.,3.5)
			_add(p,v,DUST,rng.randf_range(.84,3.52),8.6,rng.randf_range(.66,1.82),HAZE,(.25 if on_pad else .53)*proximity,1.21)
	if f.health<63. and not f.dead:
		smoke_budget+=dt*18.*amount
		while smoke_budget>=1.:
			smoke_budget-=1.
			_add(f.pos+f.axes.z*2.38+f.axes.y,_random(.64,.66,.82)+Vector3.UP*3.+f.vel*.37,DUST,.86,3.4,2.1,ASH,.8)
	if s.worm!=null and s.worm.threat>.01:
		worm_budget+=dt*amount*56.
		while worm_budget>=1.:
			worm_budget-=1.
			var p: Vector3=s.worm.head_pos+_random(19.,0.,19.)
			p.y=world.ground(p)+rng.randf_range(.5,12.)
			_add(p,_random(22.,21.,22.)+Vector3.UP*11.,DUST,7.,28.,2.22,SAND,.67,7.)
	var wind_factor := s.storm
	ambient_budget+=dt*(6.+wind_factor*136.)*amount
	while ambient_budget>=1.:
		ambient_budget-=1.
		var at:=cam.position-cam.basis.z*rng.randf_range(4.,62.)+cam.basis.x*rng.randf_range(-39.,39.)+cam.basis.y*rng.randf_range(-18.,18.)
		var size:=rng.randf_range(.049,.18)*(1.+wind_factor)
		_add(at,f.wind*.91+_random(3.,5.,3.)+f.vel*.27,FRAGMENT,size,.03,rng.randf_range(.51,1.2),HAZE,.35+.43*wind_factor,0.,.29,.17)
	if f.height<416. or wind_factor>.12:
		drift_budget+=dt*(6.4+wind_factor*18.)*amount
		while drift_budget>=1.:
			drift_budget-=1.
			var p:=f.pos+_random(204.,0.,204.)
			p.y=world.ground(p)+rng.randf_range(.76,6.)
			if wind_factor>.2 and rng.randf()<.73:
				p=cam.position-cam.basis.z*rng.randf_range(26.,119.)+_random(112.,48.,86.)
			_add(p,f.wind*1.55,DUST,26.+wind_factor*33.,24.,rng.randf_range(2.1,4.3),HAZE,.123+.39*wind_factor,.0,.14+wind_factor*.69,.042)

func animate(s: Session, cam: Rig, dt: float) -> void:
	for light in light_nodes:
		if light.visible:
			light.light_energy*=exp(-dt*12.8)
			if light.light_energy<.021:
				light.visible=false
				light.light_energy=0
	_atmosphere(dt,s,cam)
	var visible_count:=0
	for j in range(active.size()-1,-1,-1):
		var q:=active[j]
		q.remaining-=dt
		if q.remaining<=0.:
			free_list.append(q)
			active[j]=active.back()
			active.pop_back()
			continue
		var age:=1.-q.remaining/q.life
		q.v.y-=q.gravity*dt
		if q.kind==DUST:
			q.v=q.v.lerp(s.f.wind*.68,1.-exp(-.65*dt))
		q.pos+=q.v*dt
		q.angle+=dt*q.spin
		var size:=maxf(.021,q.size+age*q.expand)
		if cam.is_position_behind(q.pos):
			continue
		var fade := 1.-smoothstep(.16,1.,age)
		if q.kind==DUST:
			fade*=smoothstep(0.,.119,age)
		var alpha:=fade*q.strength
		if alpha<.002:
			continue
		var transform3:=Transform3D(Basis.from_scale(Vector3(size,size*q.width,size)),q.pos)
		mm.set_instance_transform(visible_count,transform3)
		mm.set_instance_color(visible_count,q.tint*(brightness if q.kind==DUST or q.kind==FRAGMENT else 1.))
		mm.set_instance_custom_data(visible_count,Color(alpha,q.angle,float(q.kind),q.shape))
		visible_count+=1
	mm.visible_instance_count=visible_count
