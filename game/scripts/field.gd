extends RefCounted

## Fictional velocity-selective shield. Requests survive suppression, lockout
## and generator repair. Energy is supplied by the shared weapon capacitor.
## Both the renderer and contact tests use these body-axis semi-axes.
const RADII:=Vector3(5.14,3.11,9.6)
enum State { OFF, ACTIVATING, ACTIVE, HIGH_SPEED, RECHARGING, OVERLOADED, DAMAGED, DESTROYED }
const NAMES:=["꺼짐","기동 중","방어 중","고속 차단","재충전","과부하","출력 저하","발생기 파손"]
var requested:=false
var latched:=false
var suppressed:=false
var state:=State.OFF
var active:=false
var opacity:=0.
var cutoff:=108.
var resume_speed:=84.
var slow_limit:=28.
var charge_time:=0.
var impact:=Vector3.FORWARD
var previous:=false
var stability:=1.

func _init() -> void:
	var config:=ConfigFile.new()
	var path:="res://flight.cfg" if OS.has_feature("editor") else OS.get_executable_path().get_base_dir().path_join("flight.cfg")
	if config.load(path)==OK:
		cutoff=clampf(float(config.get_value("shield","cutoff_ms",cutoff)),28.,400.)
		resume_speed=clampf(float(config.get_value("shield","resume_ms",resume_speed)),5.,cutoff-3.)
		slow_limit=clampf(float(config.get_value("shield","pass_below_ms",slow_limit)),1.,120.)

func toggle() -> void:
	latched=not latched

func step(dt:float, demand:bool, airspeed:float, power:float, lockout:float, integrity:float) -> void:
	requested=demand or latched
	previous=active
	stability=integrity
	if airspeed>cutoff:
		suppressed=true
	elif airspeed<resume_speed:
		suppressed=false
	active=false
	if integrity<=.05:
		state=State.DESTROYED
	elif lockout>0.:
		state=State.OVERLOADED
	elif not requested:
		state=State.OFF if power>=99. else State.RECHARGING
	elif suppressed:
		state=State.HIGH_SPEED
	elif power<=.1 or (not previous and power<16.):
		state=State.RECHARGING
	elif charge_time<.13:
		charge_time+=dt*integrity
		state=State.ACTIVATING
	else:
		state=State.ACTIVE if integrity>=.72 else State.DAMAGED
		active=true
	if not active and state!=State.ACTIVATING: charge_time=0.
	opacity=move_toward(opacity,1. if active else 0.,dt*(6. if active else 4.7))

func intercepts(speed:float, kind:int) -> bool:
	return active and speed>=slow_limit and kind!=3

func overload() -> void:
	state=State.OVERLOADED
	active=false
	charge_time=0.
