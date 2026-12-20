extends RefCounted
## Samples the school like a player at 20 Hz. Only sends ordinary physical
## key events. Does not write to the aircraft or the stage state.
const Session = preload("res://scripts/sortie.gd")
const Controls = preload("res://scripts/controls.gd")
var held: Array=[]
var last:=-1
var pause:=0.
var next:=0.
var right:=true

func _set_keys(u:Controls, desired:Array) -> void:
	for k in held+desired:
		if (k in held)==(k in desired):
			continue
		var event:=InputEventKey.new()
		event.physical_keycode=k
		event.pressed=k in desired
		u.receive(event)
	held=desired

func tick(s:Session,u:Controls,dt:float) -> void:
	next-=dt
	if next<=0.:
		next+=.05
		_set_keys(u,decide(s))
	u.sample(s.c,dt)

func decide(s:Session) -> Array:
	if s.finished or s.f.dead:
		return []
	if last!=s.phase:
		pause=s.time+.76
		last=s.phase
	if s.time<pause:
		return []
	var d:=s.school
	var roll_key:=KEY_D if right else KEY_A
	var vel:=s.f.vel.dot(s.f.forward)
	if s.phase==0:
		return [KEY_W,KEY_A] if d.part==0 else [KEY_W,KEY_D]
	if d.part==3:
		return []
	if d.part==0:
		if s.f.axes.y.y<.986 or s.f.omega.length()>.25:
			return []
		if vel<(63. if s.phase==1 else 89.):
			return [KEY_W]
	if s.phase==1:
		return [KEY_SHIFT,roll_key] if absf(rad_to_deg(d.accumulated))<316. else []
	if s.phase==2:
		return [KEY_W,KEY_SHIFT,KEY_SPACE] if rad_to_deg(d.accumulated)<332. else []
	if d.part==2 or rad_to_deg(d.accumulated)>165.:
		return [KEY_SHIFT,roll_key] if absf(rad_to_deg(d.twist))<125. else []
	return [KEY_W,KEY_SHIFT,KEY_SPACE]
