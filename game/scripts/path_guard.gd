extends RefCounted

## Short, advisory projection at constant attitude and ground velocity.
## Each ray starts on the actual airframe; nothing writes to the flight state.
const Planet=preload("res://scripts/planet.gd")
const Flight=preload("res://scripts/flight.gd")
var time:=INF
var point:=Vector3.INF
var wing:=-1
var source:=""
var horizon:=0.
var samples:=0

func clear() -> void:
	time=INF
	point=Vector3.INF
	wing=-1
	source=""
	samples=0
	horizon=0.

func _project(start:Vector3,vel:Vector3,solids:Array,world:Planet,margin:float,radius:float,blade:=-1) -> void:
	var span:=minf(time,horizon)
	var end:=start+vel*span
	var speed:=vel.length()
	for obj in solids:
		var hit:Variant=Planet.entry(start,end,obj,radius)
		if hit is Vector3:
			span=start.distance_to(hit)/speed
			if span<time:
				time=span
				end=hit
				point=hit
				source="구조물" if obj is AABB else "암석"
				wing=blade
	# Native survey grid spacing is six metres. Test between grid samples
	# so a narrow ridge cannot slip between long, high-speed time steps.
	var n:=clampi(ceili(speed*span/5.8),1,170)
	for j in range(1,n+1):
		var dt:=span*float(j)/n
		var p:=start+vel*dt
		samples+=1
		var y:=world.ground(p)
		if p.y-y>margin: continue
		if dt<time:
			point=Vector3(p.x,y,p.z)
			source="지형"
			wing=blade
			time=dt
		break

func scan(f:Flight,world:Planet) -> void:
	clear()
	if f.on_ground or f.dead or f.parts[Flight.Part.FCC]<.18: return
	var speed:=f.vel.length()
	var horizontal:=Vector2(f.vel.x,f.vel.z).length()
	if speed<18. or (horizontal<12. and f.vel.y> -18.): return
	horizon=clampf(1.25+speed*.0105,1.6,3.35)
	var solids:=world.nearby(f.pos,f.pos+f.vel*horizon,18.)
	var safety:=lerpf(2.65,6.7,smoothstep(32.,115.,speed))
	var nose:=clampf(f.forward.dot(f.vel.normalized()),0.,1.)
	_project(f.pos+f.forward*(5.6*nose),f.vel,solids,world,safety,1.6)
	for foil in f.wings.blades:
		if foil.broken: continue
		var ch:=foil.id>>1
		var layer:=1. if foil.id%2==0 else -1.
		var edge:=f.drive.tip(ch,layer,f.span,f.airspeed,foil.reach())
		var root:=Flight.WingDrive.mount(ch)
		for k in [0.48,.80,1.]:
			var point_at:=f.pos+f.axes*root.lerp(edge,k)
			_project(point_at,f.vel,solids,world,1.16,.89,foil.id)
			if time<=0.: return

func message() -> String:
	if not is_finite(time): return ""
	var side:="진로" if wing<0 else ("왼쪽 날개" if wing<4 else "오른쪽 날개")
	return "%s 앞 %s   ·   약 %.1f초"%[side,source,maxf(time,.1)]
