extends SceneTree
const Battle=preload("res://scripts/battle.gd")
const Hit=preload("res://scripts/airframe_hit.gd")
const Flight=preload("res://scripts/flight.gd")
const Session=preload("res://scripts/sortie.gd")
const Profile=preload("res://scripts/profile.gd")
const Planet=preload("res://scripts/planet.gd")
const DT:=1./120.
var world:=Planet.new()
var s:Session
var b:Battle
var f:Flight
var count:=0
var failed:=0

func check(ok:bool,title:String,detail:Variant=null) -> void:
	count+=1
	if not ok: failed+=1
	print("PASS " if ok else "FAIL ",title," | ",detail)

func reset() -> void:
	s=Session.new()
	s.init(world,Profile.new())
	s.begin(0)
	b=s.battle
	f=s.f
	f.pos.y+=500.
	f.vel=Vector3.ZERO

func at(p:Vector3) -> Vector3:
	return f.pos+f.axes*p

func path(a:Vector3,z:Vector3) -> Hit:
	var t:=Hit.new()
	t.plane(f,at(a),at(z),.012,0.,false,1.,b.rack,true)
	return t

func inbound(a:Vector3,z:Vector3) -> Battle.Round:
	var r:=b._spawn(Battle.ENEMY_BOLT,at(a),(at(z)-at(a))/DT,12.,2.,null)
	r.pos=at(z)
	return r

func _initialize() -> void:
	reset()
	f.axes=Basis.from_euler(Vector3(.54,-1.56,.78))
	for i in 8:
		var center:=f.drive.tip(i>>1,1. if i%2==0 else -1.,f.span,f.airspeed,.73)
		var hit:=path(center+Vector3.UP*.26,center-Vector3.UP*.26)
		check(hit.blade==i and hit.field_at>1.,"unshielded blade %d"%i,[hit.blade,hit.at])
		if i==1:
			b.shield=true
			b.field.active=true
			var r:=inbound(center+Vector3.UP*.4,center-Vector3.UP*.4)
			check(b._incoming(r,0.,s) and b.defended==0 and f.last_blade==i and f.wings.blades[i].health<1. and f.wings.blades[0].health==1.,"exposed lower foil actually damaged",f.last_cause)
	var span_point:=f.drive.tip(2,1.,f.span,f.airspeed,.87)
	f.damage_wing(4,1.)
	check(path(span_point+Vector3.UP*.3,span_point-Vector3.UP*.3).at>1.,"missing foil passes shot")
	f.span=0.
	var folded:=f.drive.tip(0,1.,0.,f.airspeed,.73)
	check(path(folded+Vector3.UP*.11,folded-Vector3.UP*.11).blade==0,"folded upper spar physically tracked")
	reset()
	for v in [[Vector3(0,5,-4),Flight.Part.CABIN],[Vector3(0,-4,-.1),Flight.Part.BAY],
			[Vector3(0,4,.3),Flight.Part.SHIELD],[Vector3(0,.25,12),Flight.Part.TAIL],
			[Vector3(.84,.14,6),Flight.Part.PROP],[Vector3(2.5,.05,3),Flight.Part.ENGINE],
			[Vector3(0,-.35,-10),Flight.Part.FCC]]:
		var p:Vector3=v[0]
		var aim:=Vector3(0,0,p.z)
		if v[1] in [Flight.Part.FCC,Flight.Part.PROP,Flight.Part.TAIL]: aim=Vector3(p.x,p.y,0)
		var hit:=path(p,aim)
		check(hit.part==v[1],"component "+Flight.PART_NAMES[v[1]],[hit.part,hit.blade,hit.at])
	var gear:=Vector3(1.7,-1.05-Flight.STRUT,2.03)
	f.gear=1.
	check(path(gear+Vector3.DOWN,gear).part==Flight.Part.GEAR,"gear extended")
	f.gear=0.
	check(path(gear+Vector3.DOWN,gear).at>1.,"gear stowed")
	b.shield=true
	b.field.active=true
	var incoming:=inbound(Vector3(0,0,-13),Vector3.ZERO)
	check(b._incoming(incoming,0.,s) and b.defended==1 and f.health==100. and absf(incoming.pos.distance_to(f.pos)-9.6)<.02,"field precedes cabin at visual boundary",incoming.pos)
	check(b.hit_blocked and b.hit_timer>0. and b.hit_from.dot(f.forward)>.999,"shield direction from projectile")
	var internal:=inbound(Vector3(0,.5,-8),Vector3(0,.5,-4))
	check(b._incoming(internal,0.,s) and b.defended==1 and f.parts[Flight.Part.CABIN]<1.,"starting inside bypasses field",f.last_cause)
	check(not b.hit_blocked and "조종석" in b.hit_label,"HUD reports actual damaged part")
	reset()
	f.elapsed=DT
	f.sweep.old_frame=Transform3D(f.axes,f.pos+Vector3.RIGHT*2.6)
	var moving:=Hit.new()
	moving.plane(f,at(Vector3(2.6,.6,-6.38)),at(Vector3(2.6,.6,-3.)),0.,DT)
	check(moving.part==Flight.Part.CABIN and moving.at<.5,"crossing a moving fuselage",moving.at)
	reset()
	b.energy=7.35
	b.field.active=true
	var overflow:=inbound(Vector3(0,.5,-12),Vector3(0,.5,-8))
	check(not b._incoming(overflow,0.,s) and overflow.pierced and is_equal_approx(overflow.damage,7.) and f.health==100.,"partial shield depletion has no phantom hull hit",overflow.damage)
	overflow.previous=overflow.pos
	overflow.pos=at(Vector3(0,.5,-3))
	check(b._incoming(overflow,0.,s) and f.health==93. and b.defended==1,"only remainder hits in next step",f.health)
	reset()
	b.field.active=true
	var slow:=inbound(Vector3(0,0,-9.67),Vector3(0,0,-9.53))
	check(not b._incoming(slow,0.,s) and b.energy==100.,"slow entry is not intercepted")
	b.energy=3.
	var grazing:=inbound(Vector3(0,2.9,-8.),Vector3(0,2.9,8.))
	check(not b._incoming(grazing,0.,s) and grazing.pierced and f.health==100.,"depleted glancing shell misses hull")
	reset()
	var far:=b.add_contact(at(Vector3.FORWARD*740.),true)
	var near:=b.add_contact(at(Vector3.FORWARD*380.),true)
	var trace:=b._trace(f.pos,far.pos,.01,0.)
	check(trace.target==near and trace.at<.514,"nearest of reversed targets",trace.at)
	var end:=b._ray(f.pos,Vector3.FORWARD,s)
	check(near.hp<near.full and far.hp==far.full and end.distance_to(near.pos)<8.,"laser stops at first component",end)
	var miss:=b._trace(f.pos+Vector3.UP*5.,near.pos+Vector3.UP*5.,.01,0.)
	check(miss.at>1. and not miss.target,"empty space inside old target sphere is clear")
	world.register_structure(at(Vector3.FORWARD*280.),Vector3(20,40,10))
	trace=b._trace(f.pos,far.pos,.01,0.)
	check(not trace.target and absf(trace.at*740.-275.)<.01 and not b.clear_path(f.pos,near.pos),"structure occludes sensor and shot",trace.at)
	world.structures.clear()
	var height:=world.ground(f.pos)
	var bottom:=Vector3(f.pos.x,height-40.,f.pos.z)
	var ground:=b._wall(f.pos,bottom)
	check(absf(f.pos.lerp(bottom,ground).y-height-.12)<.025,"ground entry refined",ground)
	near.vel=Vector3(-36,13,-45)
	f.vel=Vector3(52,3,6)
	b.focus=near
	b.locked=true
	for kind in [Battle.GUN,Battle.ROCKET,Battle.SHELL]:
		var aim:=b.intercept(kind,f.pos,near)
		var velocity:=aim*b.launch_speed(kind)+f.vel
		var t:=(near.pos.z-f.pos.z)/(velocity.z-near.vel.z)
		var predicted:=f.pos+velocity*t
		if kind==Battle.SHELL: predicted.y-=.5*Flight.WEIGHT_G*t*(t+DT)
		var error:=predicted.distance_to(near.pos+near.vel*t)
		check(t>0. and error<.025,"moving launch solution %d"%kind,error)
	b.rack.gun_type=1
	var solution:=b.lead_direction()
	b._fire(Battle.GUN,s)
	check((b.rounds.back().vel-Vector3(52,3,6)).distance_to(solution*720.)<2.4,"heavy cannon inherits carrier motion")
	b.assisted=false
	check(b._solve(0,f.pos)==f.forward,"assist off keeps manual axis")
	near.visible_to_player=false
	check(b.lead_direction()==Vector3.ZERO,"covered contacts hide lead marker")
	near.vel=Vector3.FORWARD*1100.
	check(b.intercept(0,f.pos,near)==Vector3.ZERO,"no impossible lead")
	reset()
	var leader:=b.add_contact(at(Vector3.FORWARD*135.),true,true)
	var point:=leader.pos+leader.flight.axes*leader.flight.drive.tip(2,-1.,1.,0.,.8)*Hit.ACE_SCALE
	var shell:=b._spawn(Battle.GUN,point+Vector3.UP*.35,Vector3.DOWN*915.,11.,1.,null)
	shell.pos=point-Vector3.UP*.35
	check(b._outgoing(shell,0.,s) and leader.flight.wings.blades[5].health<1.,"scaled leader blade damage")
	var tower:=b.add_contact(at(Vector3.FORWARD*270.),false)
	tower.facing=Vector3.FORWARD
	var tip:=tower.pos+Vector3(1.92,.34,-8.)
	var old:=tower.shoot
	var shot:=b._spawn(Battle.GUN,tip+Vector3.UP*2.,Vector3.DOWN*915.,11.,1.,null)
	shot.pos=tip-Vector3.UP*2.
	check(b._outgoing(shot,0.,s) and tower.shoot>old,"tower barrel hit slows firing")
	print("HIT_VOLUMES %d/%d"%[count-failed,count])
	quit(1 if failed else 0)
