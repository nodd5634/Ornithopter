extends RefCounted

## Keep short straight segments in terrain coordinates, independent of LOD
## changes and camera travel. The renderer expands each into four skid soles.
const Planet=preload("res://scripts/planet.gd")
const Flight=preload("res://scripts/flight.gd")
const LIMIT:=16
const LIFE:=104.
const RANGE:=135.

class Mark:
	var from:Vector2
	var to:Vector2
	var side:Vector2
	var age:=0.
	var pressure:=.72
	var belly:=false
	func strength() -> float:
		return pressure*(1.-smoothstep(9.,LIFE,age))

var history:Array[Mark]=[]
var current:Mark
var timer:=0.
var dirty:=true
var anchor:=Vector2.INF
var poses:=PackedVector4Array()
var strokes:=PackedVector4Array()

func _init() -> void:
	poses.resize(LIMIT)
	strokes.resize(LIMIT)

func reset() -> void:
	history.clear()
	current=null
	timer=0.
	dirty=true
	anchor=Vector2.INF

func step(f:Flight,world:Planet,storm:float,dt:float) -> void:
	if not history.is_empty():
		var erosion:=dt*(.76+.044*f.wind.length()+6.1*storm)
		for m in history:
			m.age+=erosion
		while not history.is_empty() and history.front().age>LIFE:
			if history.pop_front()==current: current=null
			dirty=true
		timer-=dt
		if timer<=0.:
			timer=.17
			dirty=true
	if not f.on_ground or f.dead or f.axes.y.y<.5 or f.recovery!=Flight.Recovery.IDLE:
		current=null
		return
	var p:=Vector2(f.pos.x,f.pos.z)
	if p.distance_squared_to(Planet.SITES[world.closest_site(f.pos)])<pow(Planet.PAD_RADIUS+4.,2.) or world.stone(p.x,p.y)>.78:
		current=null
		return
	var side:=Vector2(f.axes.x.x,f.axes.x.z).normalized()
	var belly:=f.gear<.72
	var start:=p
	if current:
		var step_length:=p.distance_to(current.to)
		var turn:=current.side.dot(side)
		if step_length<.065 and turn>.9994 and current.belly==belly:
			# A parked foot stays pressed into the sand.
			if current.age>=8.:
				current.age=0.
			return
		var old:=current.to-current.from
		var travel:=p-current.from
		if turn>.9994 and step_length<2. and travel.length()<8. and current.belly==belly:
			if old.length()<.13 or (absf(old.normalized().cross(travel))<.045 and travel.dot(old)>=old.length_squared()):
				current.to=p
				current.age=0.
				dirty=true
				return
		if step_length<2. and current.belly==belly: start=current.to
	current=Mark.new()
	current.from=start
	current.to=p
	current.side=side
	current.belly=belly
	current.pressure=clampf(.64+.19*(f.mass/Flight.MASS)+.036*f.last_impact,.58,1.)
	if history.size()>=LIMIT: history.pop_front()
	history.append(current)
	dirty=true

func publish(mat:ShaderMaterial,observer:Vector3) -> void:
	var eye:=Vector2(observer.x,observer.z)
	if not dirty and (history.is_empty() or anchor.distance_squared_to(eye)<144.): return
	anchor=eye
	dirty=false
	var n:=0
	var low:=Vector2.INF
	var high:=-Vector2.INF
	for m in history:
		var center:=(m.from+m.to)*.5
		if center.distance_squared_to(eye)>RANGE*RANGE: continue
		var half:=(m.to-m.from)*.5
		var aft:=Vector2(-m.side.y,m.side.x)
		poses[n]=Vector4(center.x,center.y,m.side.x,m.side.y)
		strokes[n]=Vector4(half.dot(m.side),half.dot(aft),m.strength(),1. if m.belly else 0.)
		low=low.min(center-half.abs())
		high=high.max(center+half.abs())
		n+=1
	mat.set_shader_parameter("stamp_count",n)
	if n==0: return
	mat.set_shader_parameter("stamp_rect",Vector4(low.x-5.,low.y-5.,high.x+5.,high.y+5.))
	mat.set_shader_parameter("stamp_pose",poses)
	mat.set_shader_parameter("stamp_flow",strokes)
