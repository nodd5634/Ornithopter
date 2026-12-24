extends RefCounted

## Earliest hit along one round's path in a moving aircraft's coordinates.
## The short time-of-flight calculation is independent of scene visibility.
const Flight=preload("res://scripts/flight.gd")
const Drive=preload("res://scripts/wing_drive.gd")
const Planet=preload("res://scripts/planet.gd")
const Field=preload("res://scripts/field.gd")
const Rack=preload("res://scripts/rack.gd")
const NONE:=2.
const UNIT:=Vector4(0.,0.,0.,1.)
const ACE_SCALE:=1.38
var start:=Vector3.ZERO
var finish:=Vector3.ZERO
var radius:=0.
var at:=NONE
var part:=-1
var blade:=-1
var field_at:=NONE
var field_dir:=Vector3.ZERO

static func fraction(a:Vector3,b:Vector3,point:Vector3) -> float:
	var delta:=b-a
	return clampf((point-a).dot(delta)/maxf(1.e-12,delta.length_squared()),0.,1.)

static func ellipsoid(a:Vector3,b:Vector3,center:Vector3,radii:Vector3) -> float:
	var p:=(a-center)/radii
	var q:=(b-center)/radii
	var hit:Variant=Planet.entry(p,q,UNIT,0.)
	return fraction(p,q,hit) if hit is Vector3 else NONE

func _body(origin:Vector3,size:Vector3,component:int) -> void:
	var t:=ellipsoid(start,finish,origin,size+Vector3.ONE*radius)
	if t<at:
		at=t
		part=component

func _box(origin:Vector3,size:Vector3,component:int) -> void:
	var box:=AABB(origin-size*.5,size)
	var hit:Variant=Planet.entry(start,finish,box,radius)
	if hit is Vector3:
		var t:=fraction(start,finish,hit)
		if t<at:
			at=t
			part=component

func tower(a:Vector3,b:Vector3,center:Vector3,facing:Vector3,padding:float) -> void:
	start=a-center
	finish=b-center
	radius=padding
	_body(Vector3(0,-6.8,0),Vector3(8.5,3.45,8.5),Flight.Part.FRAME)
	_body(Vector3(0,-3.3,0),Vector3(5.9,2.65,5.9),Flight.Part.POWER)
	var swivel:=Basis.looking_at(facing,Vector3.UP) if absf(facing.y)<.998 else Basis.IDENTITY
	start=swivel.transposed()*start
	finish=swivel.transposed()*finish
	_box(Vector3(0,.1,0),Vector3(7.6,2.85,6.5),Flight.Part.FRAME)
	_box(Vector3(0,1.66,0),Vector3(3.8,.85,3.),Flight.Part.FCC)
	for s in [-1.,1.]:
		_box(Vector3(1.92*s,.34,-6.45),Vector3(.89,.89,7.),Flight.Part.GUN)

func plane(f:Flight,a:Vector3,b:Vector3,padding:float,dt:float,enemy:=false,scale:=1.,rack:Rack=null,shield:=false) -> void:
	var last:=f.sweep.old_frame
	finish=(f.axes.transposed()*(b-f.pos))/scale
	if dt>0. and f.elapsed>0. and last.origin.distance_squared_to(f.pos)<25.:
		start=(last.basis.transposed()*(a-last.origin))/scale
	else:
		start=(f.axes.transposed()*(a-f.pos))/scale
	radius=padding/scale
	if shield and (start/Field.RADII).length_squared()>1.:
		field_at=ellipsoid(start,finish,Vector3.ZERO,Field.RADII)
		if field_at<=1.:
			field_dir=(start.lerp(finish,field_at)/Field.RADII).normalized()
	if enemy:
		_body(Vector3(0,0,-3.18),Vector3(1.81,1.4,4.1),Flight.Part.CABIN)
		_body(Vector3(0,.06,-.62),Vector3(2.03,1.52,3.42),Flight.Part.FRAME)
		_body(Vector3(0,.2,3.4),Vector3(1.26,1.,3.15),Flight.Part.TAIL)
		for s in [-1.,1.]:
			_body(Vector3(1.4*s,.1,1.06),Vector3(.87,.91,2.43),Flight.Part.ENGINE)
			_body(Vector3(2.18*s,1.46,6.02),Vector3(1.04,1.11,1.36),Flight.Part.TAIL)
	else:
		_body(Vector3(0,-.25,-3.81),Vector3(1.26,.66,2.77),Flight.Part.FCC)
		_body(Vector3(0,.51,-3.7),Vector3(1.16,.94,2.54),Flight.Part.CABIN)
		_body(Vector3(0,-.12,0),Vector3(1.36,1.07,2.86),Flight.Part.FRAME)
		_body(Vector3(0,.75,-.15),Vector3(1.27,.62,1.85),Flight.Part.SHIELD)
		_body(Vector3(0,.36,2.38),Vector3(.94,.85,2.02),Flight.Part.POWER)
		_body(Vector3(0,.27,5.68),Vector3(.62,.49,2.8),Flight.Part.TAIL)
		_box(Vector3(0,-1.13,-.39),Vector3(1.62,.29,3.59),Flight.Part.BAY)
		for s in [-1.,1.]:
			_body(Vector3(s*.83,.11,2.89),Vector3(.66,.64,1.54),Flight.Part.ENGINE)
			_body(Vector3(s*.84,.14,4.21),Vector3(.57,.57,.34),Flight.Part.PROP)
			_body(Vector3(1.29*s,.53,7.76),Vector3(1.46,.16,1.03),Flight.Part.TAIL)
			_body(Vector3(.96*s,1.1,7.75),Vector3(.36,.83,.81),Flight.Part.TAIL)
			if f.gear>.32:
				for z in [-2.9,2.03]:
					_box(Vector3(1.7*s,-1.05-Flight.STRUT*f.gear,z),Vector3(.38,.22,1.64),Flight.Part.GEAR)
		if rack:
			for slot in 6:
				if rack.mounted[slot]==Rack.EMPTY: continue
				if Rack.internal(slot) and rack.aperture<.4: continue
				_box(rack.mount(slot)+Vector3.FORWARD*.21,Vector3(.36 if slot<2 else .56,.43,2.32),Rack.PARTS[slot])
	if at==0.: return
	for foil in f.wings.blades:
		if not foil.broken: _foil(f,foil,dt)

## Evaluate the shot relative to the moving blade at intervals of at most
## 26 degrees of crank rotation. Intersect the flexed, tapered chord in each.
func _foil(f:Flight,foil:Flight.WingBank.Blade,dt:float) -> void:
	var i:=foil.id
	var ch:=i>>1
	var layer:=1. if (i&1)==0 else -1.
	var d:=f.drive
	var mount:=d.yoke(ch,f.span,f.airspeed).inverse()
	var local_start:=mount*start
	var local_end:=mount*finish
	var count:=clampi(ceili(d.individual_rate(i)*dt*14.),1,4)
	var a:=d.blade_local(ch,layer,f.span,-dt).inverse()*local_start
	a.x*=Drive.side(ch)
	var length:=foil.length*foil.reach()
	for n in count:
		var t:=float(n+1)/count
		if at<=float(n)/count: break
		var b:=d.blade_local(ch,layer,f.span,(t-1.)*dt).inverse()*local_start.lerp(local_end,t)
		b.x*=Drive.side(ch)
		# Quick rejection in the foil's own coordinates.
		var within_span:=minf(a.x,b.x)<=length+radius and maxf(a.x,b.x)>=-radius
		var within_chord:=minf(a.z,b.z)<=.97+radius and maxf(a.z,b.z)>=-.63-radius
		if within_span and within_chord and (minf(absf(a.y),absf(b.y))<=1.36+radius or a.y*b.y<0.):
			var bend:=d.flex(ch,layer,f.span,(t-1.-.5/count)*dt)
			var hit:=_skin(a,b,ch,foil.reach(),bend)
			if hit<=1. and (n+hit)/count<at:
				at=(n+hit)/count
				blade=i
				part=-1
		a=b

func _skin(a:Vector3,b:Vector3,ch:int,reach:float,bend:float) -> float:
	var x0:=0.
	var p0:=Vector3.ZERO
	var prev_width:=.21
	var best:=NONE
	var lo:=minf(a.x,b.x)-radius
	var hi:=maxf(a.x,b.x)+radius
	for k in Drive.CUTS.size():
		var t:=minf(reach,Drive.CUTS[k])
		var x1:float=t*Drive.LENGTHS[ch&1]
		if hi<x0: break
		var p1:=Drive.spar(ch,t,bend)
		var width:float=Drive.WIDTHS[k]
		if lo<=x1:
			var slope:=(p1-p0)/maxf(.0001,x1-x0)
			slope.x=0.
			var u:=a-slope*(a.x-x0)
			var v:=b-slope*(b.x-x0)
			var w:=maxf(width,prev_width)
			var h:=.19 if k<2 else .106
			var box:=AABB(Vector3(x0,p0.y-h,p0.z-w),Vector3(x1-x0,2.*h,2.*w))
			var hit:Variant=Planet.entry(u,v,box,radius)
			if hit is Vector3:
				best=minf(best,fraction(u,v,hit))
		if t>=reach: break
		x0=x1
		p0=p1
		prev_width=width
	return best
