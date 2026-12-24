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
const POOL := 1200
const SAND := Color(.62,.42,.265)
const HAZE := Color(.72,.53,.36)
## Sunlit airborne sand, paler than the ground so a plume reads against the dunes.
const CLOUD := Color(.88,.685,.515)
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
	## Lies along its own motion instead of keeping a fixed angle on screen.
	var flow := false
	## Raised by the wing wash, as opposed to wind, damage or the burrower.
	var skirt := false
	var wide := 1.
	var alpha := 0.

var active: Array[Puff]=[]
var free_list: Array[Puff]=[]
## Drawn far to near in two layers, so the machine sits inside the dust and not
## always in front of or behind all of it.
var mm := MultiMesh.new()
var fore := MultiMesh.new()
var paints: Array[ShaderMaterial] = []
var shown: Array[Puff] = []
var order := PackedInt64Array()
var world: Planet
var rng := RandomNumberGenerator.new()
var amount := 1.
var near_budget := 0.
var ambient_budget := 0.
var drift_budget := 0.
var smoke_budget := 0.
var worm_budget := 0.
var grounded := false
var wash := 0.
var scrape_budget:=0.
var part_budget := PackedFloat32Array([0.,0.,0.,0.,0.,0.])
const Burrow = preload("res://scripts/burrow.gd")
const WingDrive = preload("res://scripts/wing_drive.gd")
const Flight = preload("res://scripts/flight.gd")
const TAIL_POINT := Vector3(0.,1.2,7.6)
var light_nodes: Array[OmniLight3D]=[]

func create(p: Planet, grain: Texture2D) -> void:
	world=p
	rng.seed=18764
	var mesh := QuadMesh.new()
	mesh.size=Vector2.ONE
	for layer in [mm,fore]:
		layer.mesh=mesh
		layer.transform_format=MultiMesh.TRANSFORM_3D
		layer.use_colors=true
		layer.use_custom_data=true
		layer.instance_count=POOL
		layer.visible_instance_count=0
		var n := MultiMeshInstance3D.new()
		n.multimesh=layer
		n.custom_aabb=AABB(Vector3(-50000,-1000,-50000),Vector3(100000,12000,100000))
		n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var paint := ShaderMaterial.new()
		paint.shader=DUST_SHADER
		paint.set_shader_parameter("grain",grain)
		paint.render_priority=-1 if layer==mm else 1
		n.material_override=paint
		paints.append(paint)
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
	scrape_budget=0.
	near_budget=0.
	grounded=false
	wash=0.
	part_budget.fill(0.)
	free_list.append_array(active)
	active.clear()
	mm.visible_instance_count=0
	fore.visible_instance_count=0
	for light in light_nodes:
		light.visible=false
		light.light_energy=0

## The same key light and sky fill the ground gets.
func relight(direction: Vector3, key: Color, fill: Color) -> void:
	for paint in paints:
		paint.set_shader_parameter("sun_dir",direction)
		paint.set_shader_parameter("sun_light",Vector3(key.r,key.g,key.b))
		paint.set_shader_parameter("sky_light",Vector3(fill.r,fill.g,fill.b))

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

func _add(p: Vector3, v: Vector3, kind: int, sz: float, growth: float, ttl: float, color: Color, opacity:=1., g:=0., stretch:=1., flow:=false) -> void:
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
	q.flow=flow
	q.skirt=false
	q.angle=rng.randf_range(0.,TAU)
	q.spin=0. if flow else rng.randf_range(-.4,.4)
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
			_dust_ring(p,120.,120.)
			# A wall of sand is thrown up with the body and hangs before it falls.
			for i in ceili(230*amount):
				var a := rng.randf()*TAU
				var d := Vector3(cos(a),0,sin(a))
				var at := p+d*rng.randf_range(12.,44.)
				at.y=world.ground(at)+rng.randf_range(0.,9.)
				var lift := rng.randf_range(14.,74.)*power
				_add(at,d*rng.randf_range(5.,24.)+Vector3.UP*lift+v*9.,DUST,rng.randf_range(14.,32.),rng.randf_range(38.,72.),rng.randf_range(3.,6.4),SAND.lerp(CLOUD,rng.randf_range(0.,.5)),.9,rng.randf_range(8.,15.))
			cam.bump(minf(1.3,210./maxf(distance,2.)))

## Where the body crosses the sand: xyz and radius for each entry or exit.
func _surface_gates(worm) -> Array[Vector4]:
	var out: Array[Vector4]=[]
	var above := false
	for i in Burrow.COUNT:
		var c: Vector3=worm.centerline[i]
		var now := c.y>world.ground(c)
		if i>0 and now!=above:
			out.append(Vector4(c.x,c.y,c.z,worm.radius[i]))
		above=now
	return out

func _scrape(dt:float,f:Flight) -> void:
	if not f.on_ground or f.speed<1.6 or f.dead: return
	var ground:=Vector2(f.pos.x,f.pos.z)
	if ground.distance_to(Planet.SITES[world.closest_site(f.pos)])<Planet.PAD_RADIUS+4.: return
	var belly:=f.gear<.72
	var pressure:=smoothstep(1.6,12.,f.speed)
	scrape_budget+=dt*amount*pressure*(128. if belly else 85.)
	while scrape_budget>=1.:
		scrape_budget-=1.
		var side:=1. if rng.randf()<.5 else -1.
		var z:=(rng.randf_range(-1.6,1.6) if belly else (2.03 if rng.randf()<.5 else -2.9))
		var p:=f.pos+f.axes*Vector3(side*(.69 if belly else 1.7),0.,z)
		p.y=world.ground(p)+.13
		var throw:=f.vel*.28+f.axes.x*side*rng.randf_range(.6,1.9)+Vector3.UP*rng.randf_range(.4,1.45)
		if (belly or f.gear<.92) and rng.randf()<.11:
			_add(p,throw+_random(2.,1.,2.),SPARK,.083,0.,.29,PALE,1.,6.,.34)
		else:
			_add(p,throw,DUST,.39,1.51 if belly else 1.,.59,SAND.lerp(CLOUD,.47),.52*pressure,1.,.69)

func _atmosphere(dt: float,s: Session,cam: Rig) -> void:
	var f := s.f
	_scrape(dt,f)
	# Downwash reaches the full 30 m the manual promises, thinning gradually.
	var proximity := pow(1.-smoothstep(2.,32.,f.height),.7)
	wash = proximity*clampf(f.lift_fraction*.83+f.speed*.01+f.freq*.064,0.,1.47)
	if grounded and not f.on_ground and not f.dead:
		# Lift-off: the first full strokes blow a ring of sand clear of the skids.
		_dust_ring(f.pos,26.,46.)
		cam.bump(.34)
	grounded=f.on_ground
	if wash>.035:
		near_budget+=dt*92.*wash*amount
		var on_pad:=f.pos.distance_to(world.site_pos(world.closest_site(f.pos)))<30.
		var thick:=proximity*(.45 if on_pad else 1.)
		while near_budget>=1.:
			near_budget-=1.
			var a:=rng.randf()*TAU
			var d:=Vector3(cos(a),0,sin(a))
			# The jet spreads as it falls, meets the sand and runs outward along it.
			var foot:=4.+f.height*.38
			var p:=f.pos+d*foot*rng.randf_range(.75,1.7)
			p.y=world.ground(p)+rng.randf_range(.2,.9)
			var out:=d*rng.randf_range(13.,25.)*(.55+.45*proximity)
			var roll:=rng.randf()
			if roll<.42:
				# Grains skimming the surface: long, thin and quick.
				_add(p,out*1.45+f.wind*.3,DUST,rng.randf_range(3.,6.),7.,rng.randf_range(.45,.95),SAND.lerp(CLOUD,.55),.5*thick,0.,.13,true)
			else:
				# Behind them the slowed front rolls up and leans downwind.
				_add(p,out+f.vel*.1+f.wind*.4+Vector3.UP*rng.randf_range(.4,2.2),DUST,rng.randf_range(3.,6.5),rng.randf_range(14.,24.),rng.randf_range(1.6,3.4),SAND.lerp(CLOUD,rng.randf_range(.2,.7)),.42*thick,rng.randf_range(-1.5,-.3),rng.randf_range(.55,.9))
			if not active.is_empty():
				active.back().skirt=true
	if f.health<63. and not f.dead:
		smoke_budget+=dt*18.*amount
		while smoke_budget>=1.:
			smoke_budget-=1.
			_add(f.pos+f.axes.z*2.38+f.axes.y,_random(.64,.66,.82)+Vector3.UP*3.+f.vel*.37,DUST,.86,3.4,2.1,ASH,.8)
	# Damaged drives and tail trail smoke from where they are; wrecked ones spark.
	if not f.dead:
		for i in 5:
			var part := i if i<4 else Flight.TAIL
			var wear := 1.-f.component_health(part)
			if wear<.3:
				continue
			part_budget[i]+=dt*amount*(5.+wear*15.)
			var origin := f.pos+f.axes*(WingDrive.mount(i) if i<4 else TAIL_POINT)
			while part_budget[i]>=1.:
				part_budget[i]-=1.
				_add(origin+_random(.3,.2,.3),_random(.5,.5,.5)+Vector3.UP*2.4+f.vel*.42,DUST,.55+wear*.5,2.6+wear*1.6,1.5+wear,ASH,.55+.3*wear)
				if wear>.65 and rng.randf()<.35:
					_add(origin,_random(5.,4.,5.)+f.vel*.6,SPARK,.22,.1,.42,PALE if rng.randf()<.5 else HOT,1.,12.,.4)
	if s.worm!=null and s.worm.threat>.01:
		worm_budget+=dt*amount*120.
		var gates := _surface_gates(s.worm)
		while worm_budget>=1.:
			worm_budget-=1.
			if gates.is_empty():
				# Still below: the sand boils and drifts along the moving ridge.
				var p: Vector3=s.worm.head_pos+_random(34.,0.,34.)
				p.y=world.ground(p)+rng.randf_range(.5,8.)
				_add(p,_random(14.,6.,14.)+Vector3.UP*8.,DUST,12.,34.,2.6,SAND.lerp(CLOUD,.35),.62,4.)
				continue
			var gate: Vector4=gates[rng.randi()%gates.size()]
			var a := rng.randf()*TAU
			var d := Vector3(cos(a),0,sin(a))
			var at := Vector3(gate.x,0,gate.z)+d*gate.w*rng.randf_range(.8,1.25)
			at.y=world.ground(at)+rng.randf_range(0.,7.)
			_add(at,d*rng.randf_range(6.,20.)+Vector3.UP*rng.randf_range(6.,26.),DUST,rng.randf_range(16.,30.),rng.randf_range(34.,58.),rng.randf_range(1.9,3.8),SAND.lerp(CLOUD,rng.randf_range(0.,.5)),.86,7.)
			if rng.randf()<.45:
				# Sand sheeting off the raised back.
				var n: int=rng.randi_range(1,Burrow.COUNT*2/3)
				var c: Vector3=s.worm.centerline[n]
				if c.y>world.ground(c)+20.:
					_add(c+_random(.8,-.5,.8)*s.worm.radius[n],Vector3.DOWN*6.+_random(4.,2.,4.),DUST,9.,18.,2.4,SAND.lerp(CLOUD,.35),.5,17.,1.7)
	var wind_factor := s.storm
	ambient_budget+=dt*(9.+wind_factor*330.)*amount
	while ambient_budget>=1.:
		ambient_budget-=1.
		# Single grains near the lens. They streak with the air rushing past it.
		var at:=cam.position-cam.basis.z*rng.randf_range(9.,40.)+cam.basis.x*rng.randf_range(-28.,28.)+cam.basis.y*rng.randf_range(-14.,14.)+f.vel*.25
		_add(at,f.wind*.95+_random(2.,2.,2.),FRAGMENT,rng.randf_range(.022,.042)*(1.+.4*wind_factor),0.,rng.randf_range(.5,1.1),CLOUD,.18+.5*wind_factor,0.,1.,true)
	if f.height<416. or wind_factor>.12:
		drift_budget+=dt*(7.+wind_factor*30.)*amount
		while drift_budget>=1.:
			drift_budget-=1.
			# Sheets of blown sand, long downwind, hugging the ground; a storm lifts them.
			var p:=cam.position-cam.basis.z*rng.randf_range(30.,210.)*Vector3(1.,0.,1.)+_random(130.,0.,130.)+f.vel*.8
			var lift:=rng.randf_range(.8,5.)
			if rng.randf()<wind_factor*.6:
				lift=rng.randf_range(6.,75.)
			p.y=world.ground(p)+lift
			_add(p,f.wind*1.35,DUST,rng.randf_range(26.,48.)*(1.+.7*wind_factor),22.,rng.randf_range(2.4,4.6),CLOUD.lerp(SAND,.3*(1.-wind_factor)),.13+.4*wind_factor,0.,rng.randf_range(.1,.2)+.06*wind_factor,true)

func animate(s: Session, cam: Rig, dt: float) -> void:
	for light in light_nodes:
		if light.visible:
			light.light_energy*=exp(-dt*12.8)
			if light.light_energy<.021:
				light.visible=false
				light.light_energy=0
	_atmosphere(dt,s,cam)
	shown.clear()
	order.clear()
	var eye:=cam.global_position
	var axes:=cam.global_basis
	var ahead:=-axes.z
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
		var depth:=(q.pos-eye).dot(ahead)
		if depth<.1:
			continue
		var fade := 1.-smoothstep(.16,1.,age)
		if q.kind==DUST:
			# Its shader also wears the cloud away from the edges.
			fade=smoothstep(0.,.14,age)*(1.-smoothstep(.35,1.,age))
		elif q.kind==FRAGMENT and q.flow:
			fade=smoothstep(0.,.2,age)*(1.-smoothstep(.6,1.,age))
		q.alpha=fade*q.strength
		if q.alpha<.002:
			continue
		q.wide=size
		if order.size()<2048:
			order.append(int(depth*64.)<<11|order.size())
			shown.append(q)
	order.sort()
	var split:=int((s.f.pos-eye).dot(ahead)*64.)
	var behind:=0
	var before:=0
	for j in range(order.size()-1,-1,-1):
		var q:=shown[order[j]&2047]
		var span:=q.wide
		var height:=q.wide*q.width
		if q.flow:
			# Grains blur against the moving lens; sheets of dust lie along the wind.
			var motion:=q.v-s.f.vel if q.kind==FRAGMENT else q.v
			var x:=motion.dot(axes.x)
			var y:=motion.dot(axes.y)
			q.angle=atan2(y,x)
			var across:=sqrt(x*x+y*y)
			if q.kind==FRAGMENT:
				span=maxf(q.wide,minf(2.2,across*.02))
			else:
				span=maxf(height,span*across/maxf(.01,motion.length()))
		var layer:=mm
		var slot:=behind
		if order[j]>>11<split:
			layer=fore
			slot=before
			before+=1
		else:
			behind+=1
		layer.set_instance_transform(slot,Transform3D(Basis.from_scale(Vector3(span,height,span)),q.pos))
		layer.set_instance_color(slot,q.tint)
		layer.set_instance_custom_data(slot,Color(q.alpha,q.angle,float(q.kind)+minf(.98,1.-q.remaining/q.life),q.shape))
	mm.visible_instance_count=behind
	fore.visible_instance_count=before
