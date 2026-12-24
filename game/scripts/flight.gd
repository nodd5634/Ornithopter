extends RefCounted

## Hybrid collective/wing-borne flight. Axes: +yaw to starboard, +pitch nose up,
## +bank right wing down. Forces in N, moments in Nm. Called at 120 Hz.
const Command = preload("res://scripts/command.gd")
const Planet = preload("res://scripts/planet.gd")
const MASS := 5820.0
const WEIGHT_G := 10.9
const INERTIA := Vector3(36200,50700,19600)
const BELLY := 1.14
const STRUT := 1.17
const CEILING := 5800.0
const WingDrive = preload("res://scripts/wing_drive.gd")
const WingBank = preload("res://scripts/wing_bank.gd")
const SIGN_AXES:=Vector3(1.,-1.,-1.)
const PART_NAMES:=["엔진","추진계","전력망","동체","조종석","착륙 장치","기관포","무장실","좌측 파일런","우측 파일런","실드 발생기","비행 컴퓨터","꼬리"]
enum Part {ENGINE, PROP, POWER, FRAME, CABIN, GEAR, GUN, BAY, LEFT, RIGHT, SHIELD, FCC, TAIL}
var parts:=PackedFloat32Array([1.,1.,1.,1.,1.,1.,1.,1.,1.,1.,1.,1.,1.])
var wings:=WingBank.new()
var orientation:=Quaternion.IDENTITY
var mass:=MASS
var inertia:=INERTIA
var center:=Vector3.ZERO
var parasitic:=1.
var input_rate:=1.
var aid_roll:=true
var aid_speed:=true
var power_limit:=1.
var charge:=1.
var heat:=0.
var overdrive:=false
var power_lock:=false
var deployment_load:=0.
var target_rate:=Vector3.ZERO
var hull_drag:=Vector3.ZERO
var engine_thrust:=Vector3.ZERO
var total_force:=Vector3.ZERO
var total_torque:=Vector3.ZERO
var shape_torque:=Vector3.ZERO
var actuator_budget:=1.
var strafe_trim:=0.
var broken_count:=0
var equipment_mass:=0.
var equipment_moment:=Vector3.ZERO
var equipment_inertia:=Vector3.ZERO
var engine_running:=true
var cabin_mass:=0.
const CABIN_CENTER:=Vector3(.41,.06,-1.28)

func load_cabin(kg:float) -> void:
	cabin_mass=maxf(0.,kg)
	weigh()

func set_payload(kg:float, first:Vector3, second:Vector3, drag:float) -> void:
	equipment_mass=kg
	equipment_moment=first
	equipment_inertia=second
	parasitic=1.+drag
	weigh()

func weigh() -> void:
	mass=MASS+equipment_mass+cabin_mass
	var sum:=equipment_moment+CABIN_CENTER*cabin_mass
	inertia=INERTIA+equipment_inertia
	inertia+=(Vector3.ONE*CABIN_CENTER.length_squared()-CABIN_CENTER*CABIN_CENTER)*cabin_mass
	broken_count=0
	# MASS and INERTIA describe the intact, spread airframe at rest.
	# Replace each reference contribution with its actual swept geometry.
	for b in wings.blades:
		var ch:=b.id>>1
		b.balance(drive.spread(ch,drive.extensions[ch],airspeed))
		if b.broken: broken_count+=1
		mass+=b.attached-b.mass
		sum+=b.centroid*b.attached-b.reference_first
		inertia+=b.moment2-b.reference_second
	drive.balance_dirty=false
	center=sum/mass
	inertia-=(Vector3.ONE*center.length_squared()-center*center)*mass

func damage_part(index:int, amount:float, cause:="부품 손상") -> void:
	if index<0 or index>=parts.size() or dead:
		return
	parts[index]=clampf(parts[index]-amount,0.,1.)
	if index==Part.FRAME:
		health=parts[index]*100.
	if amount>0.:
		damage_flash=maxf(damage_flash,.43)
		last_cause=cause+" · "+PART_NAMES[index]
	if parts[index]<=0. and index in [Part.FRAME,Part.CABIN]:
		health=0.
		dead=true

func damage_wing(index:int,amount:float,part:=0) -> void:
	wings.damage(index,amount,part)
	weigh()
	if amount>0.:
		last_cause=WingBank.NAMES[index]+" 날개 손상"
		damage_flash=.81

func repair(amount: float = 1.) -> void:
	if dead: return
	for blade in wings.blades:
		blade.health=minf(1.,blade.health+amount)
		blade.hinge=minf(1.,blade.hinge+amount)
		blade.motor=minf(1.,blade.motor+amount)
		blade.damage(0.)
	for i in parts.size(): parts[i]=minf(1.,parts[i]+amount)
	health=minf(100.,health+amount*100.)
	charge=minf(1.,charge+amount)
	heat=maxf(0.,heat-amount)
	weigh()

func status() -> String:
	if dead:
		return "추락"
	if on_ground:
		return "지상 대기"
	if span<.8:
		return "전개 필요"
	if wings.authority<.015 or actuator_budget<.01:
		return "통제 불능"
	if wings.trim_lift<.05*mass*WEIGHT_G:
		return "회전 제어 상실"
	if wings.max_lift<mass*WEIGHT_G:
		return "비상 강하 · 양력 부족"
	if wings.trim_lift<mass*WEIGHT_G:
		return "호버 불가 · 편하중"
	if wings.authority<.98 or parts[Part.ENGINE]<.98 or wings.vibration>.3:
		return "제한 비행"
	return "정상 비행"

var drive := WingDrive.new()
var throttle := 0.
var aoa := 0.
var bank_limit := deg_to_rad(68.)
var strike_cooldown := 0.
var tip_clearance := 90.
var last_strike := Vector3.ZERO
var strike_count := 0

var pos := Vector3.ZERO
var vel := Vector3.ZERO
var accel := Vector3.ZERO
var omega := Vector3.ZERO
var yaw := 0.0
var pitch := 0.0
var bank := 0.0
var axes := Basis.IDENTITY
var forward := Vector3.FORWARD
var surface_height := 0.0
var height := 0.0
var speed := 0.0
var airspeed := 0.0
var on_ground := true
var dead := false
var health := 100.0
var engine := 0.0
var collective := 0.0
var lift_fraction := 0.0
var brake_load := 0.0
var g_load := 1.0
var gear_target := true
var gear := 1.0
enum Recovery { IDLE, RAISE, EXTEND, LOWER, ABORT }
var recovery := Recovery.IDLE
var jack := 0.
var gear_at_start := 0.
var wing_target := 1.0
## Readout of the four actuators. Direct assignment is reserved for spawning
## a known test/preview configuration. Pilot input only changes wing_target.
var span: float:
	get: return drive.mean_extension
	set(value):
		drive.reset_extension(value)
		weigh()
var bearings:=PackedFloat32Array([1.,1.,1.,1.])
var freq := 0.0
var phase := 0.0
var amplitude := 0.0
var differential := 0.0
var gliding := false
var aid_level := true
var aid_damp := true
var aid_height := true
var aid_hover := true
var manual := false
var hold_y := 0.0
var active_vertical := false
var elapsed := 0.0
var wind := Vector3.ZERO
var last_impact := 0.0
var damage_flash := 0.0
var last_cause := ""
var touchdown_count := 0
var lift_off_count := 0
var folded_time := 0.0
var fuel_load := 0.0
## Part integrity 0..1. Indices 0..3 are the drive channels (see wing_drive.gd).
## The global health keeps its 1.1 meaning; parts add location-specific effects.
const PARTS := ["좌전 구동부","좌후 구동부","우전 구동부","우후 구동부","동체","꼬리","착륙장치"]
const HULL := 4
const TAIL := 5
const GEAR := 6
const PART_WEAR := [1.55,1.55,1.55,1.55,.8,1.35,1.5]
const GEAR_JAM := .3

var last_part := -1
const WingSweep = preload("res://scripts/wing_sweep.gd")
var sweep := WingSweep.new()
var last_blade := -1

func start(world: Planet, at: Vector3, altitude := 0.0, heading := 0.0) -> void:
	cabin_mass=0.
	parts.fill(1.)
	for blade in wings.blades: blade.repair()
	dead=false
	health=100.
	gear_target=true
	gear=1.
	recovery=Recovery.IDLE
	jack=0.
	engine_running=true
	touchdown_count=0
	lift_off_count=0
	vel=Vector3.ZERO
	omega=Vector3.ZERO
	drive=WingDrive.new()
	airspeed=0.
	shape_torque=Vector3.ZERO
	weigh()
	last_part = -1
	last_blade = -1
	strike_cooldown = 0.
	strike_count = 0
	tip_clearance = 90.
	pos = at
	surface_height = world.surface(pos)
	pos.y = surface_height + BELLY + STRUT + altitude
	yaw = heading
	orient(Basis(Vector3.UP,-yaw))
	hold_y = pos.y
	on_ground = altitude < .01
	height = altitude
	wing_target=1.
	drive.start(not on_ground)
	if not on_ground:
		gear_target = false
		gear = 0
		engine = .52
		collective = 1.0
		freq = 14.4
		pos.y -= STRUT
		hold_y = pos.y

func jammed() -> bool:
	return parts[Part.GEAR]<GEAR_JAM

func support() -> float:
	return maxf(jack,gear)

func lift_for_service() -> void:
	if not on_ground or dead or not jammed() or gear>=.96 or recovery!=Recovery.IDLE:
		return
	gear_at_start=gear
	gear_target=true
	engine_running=false
	recovery=Recovery.RAISE

func cancel_service() -> void:
	if recovery in [Recovery.RAISE,Recovery.EXTEND]:
		recovery=Recovery.ABORT

func recovery_progress() -> float:
	match recovery:
		Recovery.RAISE: return .33*jack
		Recovery.EXTEND: return .33+.47*(gear-gear_at_start)/maxf(.04,1.-gear_at_start)
		Recovery.LOWER: return 1.-.20*jack
		Recovery.ABORT: return jack
	return 0.

func _gear_step(dt: float) -> void:
	var old_support := support()
	if not on_ground:
		recovery=Recovery.IDLE
		jack=0.
	match recovery:
		Recovery.RAISE:
			jack=move_toward(jack,1.,dt*.64)
			if jack>=1.: recovery=Recovery.EXTEND
		Recovery.EXTEND:
			# A ground crew can bypass a jam mechanically, without healing it.
			gear=move_toward(gear,1.,dt*.46)
			if gear>=1.: recovery=Recovery.LOWER
		Recovery.LOWER, Recovery.ABORT:
			jack=move_toward(jack,0.,dt*.94)
			if jack<=0.: recovery=Recovery.IDLE
		_:
			if not jammed():
				gear=move_toward(gear,1. if gear_target else 0.,dt*1.16*parts[Part.GEAR])
	# Transport a resting craft with its moving ground constraint only.
	if on_ground:
		pos.y+=(support()-old_support)*STRUT

func toggle_fold() -> void:
	wing_target = 1.0 if wing_target < .8 else 0.0
	hold_y = pos.y

func toggle_partial() -> void:
	wing_target = 1.0 if is_equal_approx(wing_target, .62) else .62
	hold_y = pos.y

func toggle_hover() -> void:
	if manual:
		manual = false
		aid_hover = true
	else:
		aid_hover = not aid_hover
	hold_y = pos.y

func set_manual(enabled: bool) -> void:
	manual = enabled
	hold_y = pos.y

func hurt(amount: float, cause: String, at := Vector3.INF, part := -1, blade_id := -1) -> void:
	if dead or amount <= 0.0:
		return
	health = maxf(0.0,health-amount)
	damage_flash = minf(1.0,.34+amount*.025)
	last_cause = cause
	var p := part if part>=0 else locate(at)
	last_blade = blade_id
	if blade_id>=0:
		damage_wing(blade_id,amount*.01*PART_WEAR[p])
		last_cause = cause+" · "+WingBank.NAMES[blade_id]
	elif p==HULL:
		parts[Part.FRAME]=minf(parts[Part.FRAME],health*.01)
	else:
		damage_component(p,amount*.01*PART_WEAR[p])
	last_part = p
	if health <= 0.0:
		dead = true

## Nearest part to a world-space impact point. Unknown points hit the hull.
func locate(at: Vector3) -> int:
	if not at.is_finite():
		return HULL
	var local := axes.transposed()*(at-pos)
	if absf(local.x)>3.2:
		return (0 if local.x<0. else 2)+(0 if local.z<0. else 1)
	if local.z>5.6:
		return TAIL
	if local.y< -.8 and gear>.3:
		return GEAR
	return HULL

## Most damaged part below the given integrity, or -1.
func component_health(index: int) -> float:
	if index<4:
		var a=wings.blades[index*2]
		var b=wings.blades[index*2+1]
		return (minf(a.health,minf(a.hinge,a.motor))+minf(b.health,minf(b.hinge,b.motor)))*.5
	return parts[Part.FRAME if index==HULL else (Part.TAIL if index==TAIL else Part.GEAR)]

func damage_component(index: int, amount: float) -> void:
	if index<4:
		damage_wing(index*2,amount)
		damage_wing(index*2+1,amount)
	else:
		damage_part(Part.FRAME if index==HULL else (Part.TAIL if index==TAIL else Part.GEAR),amount)

func worst_part(below := .35) -> int:
	var worst := -1
	for i in PARTS.size():
		if component_health(i)<below and (worst<0 or component_health(i)<component_health(worst)):
			worst=i
	return worst

func channel_output(ch: int) -> float:
	return component_health(ch)

func orient(frame: Basis) -> void:
	axes=frame.orthonormalized()
	orientation=axes.get_rotation_quaternion().normalized()
	forward=-axes.z
	pitch=asin(clampf(forward.y,-1.,1.))
	# Euler angles are for instruments and limited-angle assists only. Body
	# rotation is integrated directly, including through both vertical poles.
	if forward.x*forward.x+forward.z*forward.z>.00001:
		yaw=atan2(forward.x,-forward.z)
		bank=atan2(-axes.x.y,axes.y.y)

func flat_side_speed() -> float:
	return vel.dot(Vector3(cos(yaw),0.,sin(yaw)))

func _attitude(dt: float, c: Command, air: Vector3) -> Vector3:
	var rel := axes.transposed()*air
	var approaching := maxf(0.,-rel.z)
	var fast := smoothstep(12.,112.,approaching)
	var extension := smoothstep(.04,.99,span)
	var stabilised := aid_damp and not manual and parts[Part.FCC]>.22
	var level := aid_level and not manual and parts[Part.FCC]>.31
	var body_control := manual or (c.acro and (absf(c.bank)>.01 or absf(c.pitch)>.01)) or not level
	var roll_cmd:=c.bank
	var turn_speed := lerpf(1.53,.275,fast)
	var roll_rate := lerpf(3.48,2.77,smoothstep(30.,196.,airspeed))
	# Limit pitch rate by the normal acceleration the current airspeed can
	# sustain. The wing generates more positive than negative normal load.
	var pull_limit := (40.5 if c.pitch>=0. else 16.8)-signf(c.pitch)*WEIGHT_G*axes.y.y
	var pitch_rate := clampf(pull_limit/maxf(17.,airspeed),.095,1.54)
	roll_rate*=input_rate
	pitch_rate*=input_rate
	turn_speed*=input_rate
	var command := Vector3(c.pitch*pitch_rate,c.yaw*turn_speed,roll_cmd*roll_rate)
	var trim := 0.
	var upright := clampf(axes.y.y,0.,1.)
	if not body_control:
		var steer := c.yaw*smoothstep(3.,58.,approaching)*.91
		var cruise_bank := smoothstep(10.,58.,approaching)
		var side_speed := signf(roll_cmd)*flat_side_speed()
		var taxi_angle := lerpf(.572,.08,smoothstep(7.,22.,side_speed))
		var max_bank := lerpf(minf(bank_limit,taxi_angle),bank_limit,cruise_bank)
		trim=clampf(roll_cmd*max_bank+steer,-bank_limit,bank_limit)
		# Below the wingtip height the assisted pilot limits the bank angle.
		# The aerobatic layer deliberately retains the pilot's full authority.
		var clearance := asin(clampf((height+.22)/16.,0.,1.))
		trim=clampf(trim,-clearance,clearance)
		var roll_error := wrapf(trim-bank,-PI,PI) if aid_roll or absf(roll_cmd)>.01 else 0.
		if absf(roll_error)>2.94 and absf(omega.z)>.14:
			roll_error=signf(omega.z)*absf(roll_error)
		command.z=clampf(roll_error*4.52,-roll_rate,roll_rate)
		var nose := c.pitch*pitch_rate*(1.-smoothstep(1.18,1.37,signf(c.pitch)*pitch))
		if absf(c.pitch)<.01 and not c.steady:
			var glide_pitch := -smoothstep(.4,2.55,folded_time)*.96
			nose=clampf((glide_pitch-pitch)*1.96,-pitch_rate,pitch_rate)
		# Coordinated turning is limited by available normal load and speed.
		# Turning the nose never rotates velocity instantaneously.
		var side := clampf(sin(bank)/maxf(.35,cos(bank)),-2.45,2.45)
		var coordinated := side*WEIGHT_G/maxf(28.,approaching)*smoothstep(5.,33.,approaching)
		var slip := atan2(rel.x,maxf(24.,approaching))
		var requested := c.yaw*turn_speed+coordinated
		var yaw_rate := requested+clampf(slip*1.6,-.77,.77)*smoothstep(28.,100.,approaching)
		var rotate := yaw_rate*maxf(.0,cos(pitch))
		command.x=cos(bank)*nose+sin(bank)*rotate
		command.y=cos(bank)*rotate-sin(bank)*nose
		command.z-=yaw_rate*sin(pitch)
	elif absf(roll_cmd)<.01 and c.acro and not manual and level:
		# No auto-roll when a held loop passes the vertical.
		command.z=0.
	var available := (.95-.24*fast)*(.51+.49*parts[Part.FCC])
	var limit := Vector3(7.4,7.7,18.4)*available
	var gain := Vector3(8.25,8.25,10.8) if stabilised else Vector3(4.1,3.3,5.52)
	var requested_acc := (command-omega)*gain
	var demanded := (requested_acc/limit).clamp(Vector3.ONE*-1.,Vector3.ONE)
	var request := drive.mix_controls(dt,demanded)
	target_rate=command
	# Mixer positions request a moment. Only the forces actually delivered at
	# each hinge and aerodynamic forces can change the attitude.
	return request*limit*extension*SIGN_AXES*inertia

func _integrate(dt:float, storm:float) -> void:
	var spin:=omega*SIGN_AXES
	var gyro:=spin.cross(inertia*spin)
	var passive:=.125+1.32*(1.-span)+.37*(1.-wings.authority)
	var turbulence:=(.0018+.31*storm+wings.vibration*.29)*(.6+.4*maxf(axes.y.y,0.))
	var tail:=smoothstep(3.,115.,airspeed)*(1.-smoothstep(.04,.99,span))
	var rudder:=drive.torque*Vector3(2.12,1.28,1.62)*tail*SIGN_AXES*inertia*parts[Part.FCC]*parts[Part.TAIL]
	var buffet:=Vector3(sin(elapsed*4.1),-sin(elapsed*6.32),-cos(elapsed*5.81))*turbulence
	total_torque=wings.moment+shape_torque+rudder+(buffet-spin*passive)*inertia
	total_torque+=(-center).cross(axes.transposed()*(engine_thrust+hull_drag))
	if on_ground:
		omega=Vector3.ZERO
		orient(Basis(Vector3.UP,-yaw))
		return
	spin+=(total_torque-gyro)/inertia*dt
	# Quadratic angular drag at extreme rates, including uncommanded tumbles.
	spin/=1.+dt*.028*spin.length_squared()
	omega=spin*SIGN_AXES
	if spin.length_squared()>1e-12:
		orientation=(orientation*Quaternion(spin.normalized(),spin.length()*dt)).normalized()
		orient(Basis(orientation))

func step(dt: float, c: Command, world: Planet, storm := 0.0) -> void:
	if dead:
		return
	elapsed += dt
	damage_flash = maxf(0.0,damage_flash-dt*1.9)
	last_impact = 0.0
	strike_cooldown = maxf(0.,strike_cooldown-dt)
	var solids := world.nearby(pos,pos,20.)
	var near_ground := not on_ground and height<26.
	sweep.begin(Transform3D(axes,pos),drive,span,airspeed,solids if strike_cooldown<=0. else [],near_ground)
	var previous_span := span
	for ch in 4:
		bearings[ch]=minf(wings.blades[ch*2].hinge,wings.blades[ch*2+1].hinge)
	drive.slew(dt,wing_target,bearings,parts[Part.POWER])
	if drive.widest < .25:
		folded_time += dt
	else:
		folded_time = 0
	_gear_step(dt)
	# Size the common power request for the most open shaft. WingBank
	# then limits every blade using its own sleeve extension and airflow.
	var extension := smoothstep(.03,.99,drive.widest)
	var exposed := smoothstep(.03,.99,span)
	if heat>=1. or charge<=.015:
		power_lock=true
	elif heat<.64 and charge>.22:
		power_lock=false
	overdrive=c.boost and not power_lock and engine_running and power_limit>.01 and parts[Part.ENGINE]>.01 and parts[Part.POWER]>.01
	var integrity:=minf(power_limit,parts[Part.ENGINE])*sqrt(parts[Part.POWER])*float(engine_running)
	actuator_budget=integrity*(1. if overdrive else .82)
	heat=clampf(heat+dt*(.013 if overdrive else -.032),0.,1.05)
	charge=clampf(charge+dt*((-.0065-.017*wings.loading) if overdrive else .012*parts[Part.POWER]),0.,1.)
	wind = world.wind(pos,elapsed,storm)
	var air := vel-wind
	airspeed = air.length()
	drive.transition(dt,forward.dot(air),airspeed,c.drive,c.brake,span)
	shape_torque=Vector3.ZERO
	if drive.balance_dirty:
		var prior:=inertia
		weigh()
		# In body coordinates d(Iω)/dt = I·ω' + I'·ω. This term only
		# accounts for internal movement, never ejected stores or debris.
		shape_torque=(prior-inertia)*(omega*SIGN_AXES)/dt
	var moment_order:=_attitude(dt,c,air)
	var local_air := axes.transposed()*air
	var flat_v := Vector3(vel.x,0.0,vel.z)
	var ground_speed := flat_v.length()
	var angular := absf(c.bank)>.014
	var acrobatics := c.acro and (angular or absf(c.pitch)>.01)
	var altitude_hold := (aid_height or c.brake) and not manual and not acrobatics and axes.y.y>.27 and parts[Part.FCC]>.27
	var hover := (aid_hover and not manual) or c.brake
	var slow := 1.0-smoothstep(12,120,ground_speed)
	var air_density := clampf(1.-(pos.y-150.)*.000079,.60,1.)
	var ground_effect := 1.+.16*(1.-smoothstep(.15,13.,height))*slow
	var no_input := absf(c.strafe)<.015 and absf(c.drive)<.015 and not angular and absf(c.pitch)<.015
	var brake := c.brake or (hover and ground_speed<31. and no_input and axes.y.y>.75 and absf(omega.z)<.55)
	var brake_request := clampf(ground_speed*.095,0.,1.) if brake else 0.
	brake_load = lerpf(brake_load,brake_request,1.-exp(-dt*6.))
	# No lateral thruster. The only sustained source of cross-track
	# acceleration is the banked normal force, including in hover.
	var along := -local_air.z
	var requested := c.drive*(1. if not c.brake else .0)
	var reversing := requested<-.01
	if reversing:
		requested*=.45*(1.-smoothstep(6.,19.,-along))
	throttle=move_toward(throttle,requested,dt*(3.25 if absf(requested)>absf(throttle) else 4.85))
	var max_acc := (37.5 if overdrive else 21.2)*integrity*parts[Part.PROP]
	var power_split := 1.-.67*smoothstep(.1,.97,absf(c.pitch))*float(acrobatics)
	var drive_force := forward*throttle*max_acc*(.115+.885*extension)*power_split
	var resistance := Vector3(.0044,.0036,.00057)*parasitic
	resistance *= (.44+.56*exposed+.42*gear)*air_density
	var drag := -(axes*(local_air*local_air.abs()*resistance))
	drag -= air*(.018+.013*exposed)
	var lateral_drag := .10+smoothstep(27.,123.,airspeed)*.64
	drag -= axes.x * local_air.x*exposed*lateral_drag
	var braking:=Vector3.ZERO
	if brake and not on_ground:
		# A symmetric drag brake acts against the flight path. Hover trim
		# compensates for modest wind, but cannot cancel a sandstorm.
		var max_decel := (27. if c.brake else 11.8)*integrity
		var correction := Vector3(drag.x,0.,drag.z).limit_length(2.3)*slow
		braking-=(flat_v*(1.67 if c.brake else .94)+correction).limit_length(max_decel)*extension
	elif reversing and along>0.:
		braking-=forward*minf(along*.29,13.)*extension
	var speed_lift := clampf(along,0.,235.)
	aoa=atan2(-local_air.y,maxf(9.,along))*smoothstep(2.,14.,along)
	var loading := speed_lift*speed_lift*air_density
	var stall := smoothstep(.32,.79,absf(aoa))
	var aero := loading*clampf(.00077+aoa*.0038,-.00128,.00212)*(1.-stall*.84)
	aero=clampf(aero,-WEIGHT_G*2.1,WEIGHT_G*4.1)
	var desired_az := c.climb*(33. if overdrive else 21.5)
	var vertical_control := absf(c.climb)>.015
	var voluntary_dive := absf(pitch)>.135 and (absf(c.drive)>.05 or airspeed>39.)
	if not vertical_control and active_vertical and altitude_hold:
		var stopping_acc := 10.0 if vel.y>0 else 24.0
		hold_y = pos.y+vel.y*(absf(vel.y)/(2.*stopping_acc)+.125)
	active_vertical=vertical_control
	if vertical_control or voluntary_dive or on_ground or span<.83 or previous_span<.83 or not altitude_hold:
		hold_y=pos.y
	if vertical_control:
		var rate := c.climb*(51. if overdrive else 35.)
		var gentle := jammed() and gear<.96
		var approach := gear_target or gentle
		var touchdown_v2 := 1.96 if gentle else 10.24
		if rate<0 and approach and altitude_hold and not c.boost:
			rate=maxf(rate,-sqrt(touchdown_v2+26.*maxf(0.,height-4.)))
		var v_up:=vel.dot(axes.y)
		desired_az=clampf((rate-v_up)*2.35,-23.,desired_az if c.climb>0 else 18.)
		if vel.y< -sqrt(touchdown_v2) and c.climb<0 and approach and altitude_hold and not c.boost:
			var required := (vel.y*vel.y-touchdown_v2)/(2.*maxf(.2,height-1.))
			if required>12.6:
				desired_az=maxf(desired_az,minf(required+2.6,28.))
	elif altitude_hold and not voluntary_dive:
		var wanted_v := clampf((hold_y-pos.y)*1.15,-26.,26.)
		desired_az=clampf((wanted_v-vel.y)*2.65,-14.,29.)
	else:
		desired_az=-.47-vel.y*.035
	if pos.y>CEILING:
		desired_az=minf(desired_az,-minf(18.,(pos.y-CEILING)*.08))
	# Cambered lift is orthogonal to airflow. Flapping force acts in the
	# local normal, never world-up. Sustained inverted hover is impossible.
	var lift_axis := axes.y
	var wing_normal := lift_axis
	if speed_lift>3.:
		wing_normal=lift_axis.slide(air.normalized()).normalized()
	var max_lift := 45.*actuator_budget*ground_effect*sqrt(air_density)
	var available := max_lift*extension*smoothstep(.46,.91,drive.widest)
	var glide_lift := 0.
	var beat_lift := 0.
	var need := WEIGHT_G+desired_az
	if altitude_hold and not voluntary_dive and (not vertical_control or axes.y.y>.97):
		need -= drag.y+drive_force.y+braking.y
		glide_lift=clampf(need/maxf(.25,wing_normal.y),0.,maxf(0.,aero))*extension
		beat_lift=clampf((need-glide_lift*wing_normal.y)/maxf(.27,lift_axis.y),0.,available)
	else:
		var along_fraction := smoothstep(2.,16.,speed_lift)
		var tracking := clampf((aoa-.050)*speed_lift*1.80,-14.,25.)*along_fraction
		var commanded := WEIGHT_G*maxf(.04,lift_axis.y)+desired_az+tracking
		if absf(c.pitch)>.012 and (acrobatics or manual or voluntary_dive):
			commanded+=speed_lift*omega.x
			commanded-=desired_az if not vertical_control else 0.
			commanded+=WEIGHT_G*minf(0.,lift_axis.y)*along_fraction
		commanded=clampf(commanded,-19.5*along_fraction,max_lift)
		# A pitch servo trims passive incidence first. Rapid negative-G
		# manoeuvres need oncoming flow, a stopped craft cannot push down.
		var lift_min := minf(0.,aero*.2)-minf(18.,loading*.004)
		var lift_max := maxf(0.,aero)+minf(7.,loading*.001)
		glide_lift=clampf(commanded,lift_min,lift_max)*extension
		beat_lift=clampf(commanded*extension-glide_lift,0.,available)
	if on_ground and (c.climb<=.01 or not engine_running):
		beat_lift=0.
		glide_lift=0.
		drive_force=Vector3.ZERO
		braking=Vector3.ZERO
		drag=-flat_v*2.9
	var lift_acc := glide_lift+beat_lift
	lift_fraction=lift_acc/WEIGHT_G
	collective=beat_lift/WEIGHT_G
	gliding=exposed>.86 and beat_lift<.62 and speed_lift>78 and not on_ground and absf(throttle)<.075 and not brake and not acrobatics
	var normal_force := lift_axis*beat_lift+wing_normal*glide_lift
	# Induced drag costs energy in a hard pull. Frontal area grows when the
	# wing packs open, producing a bounded deployment brake along the wind.
	drag-=air.normalized()*pow(absf(lift_fraction),2.)*.37*smoothstep(10.,62.,speed_lift)
	var deploy:=smoothstep(60.,180.,airspeed) if span>previous_span else 0.
	deployment_load=maxf(deployment_load-3.*dt,deploy*extension)
	if deploy>0.:
		for b in wings.blades:
			var ch:=b.id>>1
			var local:=drive.extensions[ch]
			if drive.travel[ch]<=0. or local<=.52 or local>=.98 or b.broken:
				continue
			var excess:=airspeed-lerpf(119.,192.,b.quality)
			if excess>0.:
				b.damage(excess*dt*.008,1)
	# Restricted local sideways force comes from inclining the stroke plane.
	# A bank adds a second component along the same world direction.
	var lateral:=c.strafe*(7.6 if overdrive else 5.2)
	if aid_speed and not manual:
		lateral*=1.-smoothstep(13.,28.,signf(lateral)*local_air.x)
	strafe_trim=move_toward(strafe_trim,lateral,dt*23.)
	var sidestep:=axes.x*strafe_trim*extension*integrity
	var spin:=omega*SIGN_AXES
	var fcc:=parts[Part.FCC]
	var energy:=sqrt(air_density)*actuator_budget
	var max_y:=maxf(0.,max_lift*extension*smoothstep(.28,.91,drive.widest)) + minf(31.,loading*.0012)*extension
	var limits:=Vector3(10.*energy*extension,max_y,(49. if overdrive else 34.)*energy*extension)
	var neg:=(5.7*energy+minf(22.,loading*.005))*extension
	wings.prepare(drive,span,airspeed,local_air,spin,center,limits*MASS,neg*MASS,air_density,deploy)
	if wings.losses!=broken_count:
		weigh()
	var effective:=wings.mean_area
	hull_drag=drag*MASS*(.56+.44*effective)
	engine_thrust=drive_force*MASS*(.115/maxf(.115,.115+.885*extension))
	var demand:=(drive_force*MASS-engine_thrust)+(normal_force+sidestep+braking)*MASS
	if not manual:
		demand+=(normal_force+braking)*(mass-MASS)*fcc*wings.compensation
	var body_force:=axes.transposed()*demand
	var anti_gyro:=spin.cross(inertia*spin)
	var feed_forward:=center.cross(axes.transposed()*(engine_thrust+hull_drag))
	moment_order+=fcc*(anti_gyro+feed_forward*wings.compensation)
	wings.allocate(body_force+wings.total_drag,moment_order,drive)
	total_force=engine_thrust+hull_drag+axes*wings.delivered
	accel=total_force/mass+Vector3.DOWN*WEIGHT_G
	collective*=wings.authority
	lift_fraction=wings.sum_lift.y/(mass*WEIGHT_G)
	_integrate(dt,storm)
	vel += accel*dt
	vel = vel.limit_length(340)
	var before := pos
	pos += vel*dt
	var impact: Variant = Planet.first_hit(before,pos,solids,.85)
	if impact is Vector3:
		hurt(vel.length()*1.25+1.5,"구조물 충돌",impact)
		pos = before - vel.normalized()*.24
		vel *= -.27
		hold_y = pos.y
	g_load = (accel+Vector3.UP*WEIGHT_G).length()/WEIGHT_G
	var power := .11+.53*absf(throttle)+.18*absf(c.climb)+.31*minf(collective,1.45)+.09*absf(omega.z)
	power+=.23*wings.loading+.12*absf(c.strafe)
	if overdrive:
		power=1.
	engine=lerpf(engine,clampf(power,0.,1.)*integrity,1.-exp(-dt*4.))
	var wanted_freq := clampf(5.1+6.5*sqrt(collective)+6.9*engine+absf(omega.y)*1.3+float(overdrive)*5.5,0.,30.)*integrity
	var stroke := (.083+.239*minf(1.16,collective)+.141*absf(throttle)+.063*absf(omega.z))*(.68+.32*slow)
	wanted_freq+=minf(1.,absf(omega.z)*.59)
	if on_ground and c.climb<=.01:
		wanted_freq=2.18*integrity
		stroke=.038
	elif gliding:
		wanted_freq=.08+clampf(absf(throttle)*1.6+drive.limits*1.48,.0,2.35)
		stroke=.004+wanted_freq*.028
	drive.cycle_step(dt,wanted_freq,stroke,drive.widest,height+BELLY+support()*STRUT)
	_clearance_trim(world,dt,ground_speed,acrobatics)
	wings.sample(drive,wing_target,gliding)
	freq=drive.average
	phase=drive.phase[0]
	amplitude=drive.stroke
	differential=lerpf(differential,clampf(omega.y*.42+omega.z*.22+drive.differential*.4,-1.,1.),1.-exp(-dt*8.))

	tip_clearance = 90.
	if not dead and impact==null:
		sweep.trace(Transform3D(axes,pos),drive,wings,span,airspeed,dt,world if near_ground else null)
		tip_clearance = sweep.clearance
		if sweep.blade>=0:
			_strike()
		elif tip_clearance<0. and strike_cooldown<=0.:
			_wing_contact(world)
	_contact(world,dt)
	if on_ground:
		g_load=1.
	speed = vel.length()

## Near a landing, the lowest foil may be above a rising dune even when the
## hull is level. Predict the low end of the coming beat, then raise the local
## stroke plane on that side within mechanical travel and slew limits.
func _clearance_trim(world:Planet,dt:float,ground_speed:float,acrobatics:bool) -> void:
	var assist:=not manual and aid_height and not acrobatics and parts[Part.FCC]>.27
	var active:=assist and height<11. and (gear_target or jammed() or on_ground) and ground_speed<18. and axes.y.y>.96
	if not active and not drive.raised: return
	drive.raised=false
	var lookahead:=vel*Vector3(.19,.20,.19)
	lookahead.y=clampf(lookahead.y,-maxf(0.,height),0.)
	for ch in 4:
		var goal:=0.
		var blade:=wings.blades[ch*2+1]
		var extension:=drive.extensions[ch]
		if active and extension>.54 and not blade.broken:
			var hub:=Transform3D(axes,pos+lookahead)*drive.yoke(ch,extension,airspeed)
			var side:=WingDrive.side(ch)
			var low:=drive.arc(ch,extension).y
			var hinge:=hub*Vector3(side*.32,-WingDrive.GAP,0.)
			for cut:float in [.56,.82,1.]:
				var t:=cut*blade.reach()
				var spar:=WingDrive.spar(ch,t,-.009*drive.stroke)
				var offset:=hub.basis*(Basis(Vector3.BACK,-side*low)*spar)
				var p:=hinge+offset
				var need:=world.surface(p)+(.48 if cut>=1. else .77)-p.y
				goal=maxf(goal,need/maxf(.5,absf(spar.x)*hub.basis.y.y))
			goal=clampf(goal,0.,WingDrive.CLEARANCE_ANGLE)*smoothstep(.54,.93,extension)
		var travel:=dt*1.18*parts[Part.POWER]*bearings[ch]
		if not (drive.seized & (1<<ch)):
			drive.dihedral[ch]=move_toward(drive.dihedral[ch],goal,travel)
		drive.raised=drive.raised or drive.dihedral[ch]>.00001

func _strike() -> void:
	var tail := sweep.blade==WingSweep.TAIL
	var part := TAIL if tail else sweep.blade>>1
	var side := signf((sweep.point-pos).dot(axes.x)) if tail else WingDrive.side(part)
	# A fast flapping tip can break locally. Only part of its kinetic
	# energy transfers into the fuselage.
	var closing := minf(vel.length()+42.,sweep.velocity.length())
	hurt(5.+closing*.32,"꼬리 충돌" if tail else "날개 충돌",sweep.point,part,-1 if tail else sweep.blade)
	last_strike = sweep.point
	strike_count += 1
	strike_cooldown = .52
	vel *= .9
	omega.z -= side*minf(2.2,.8+closing*.012)*signf(axes.y.y)

func _wing_contact(world: Planet) -> void:
	var low_side := WingDrive.side(sweep.low_blade>>1)
	var low_point := sweep.low_point
	# The only angular impulse here is a ground reaction against the struck
	# side. The normal controls still have to bring the craft back to level.
	var normal:=world.normal_at(low_point)
	var closing:=maxf(0.,-vel.dot(normal))
	var severe:=absf(omega.z)*3.7+closing*.69+vel.length()*.29
	last_strike=low_point
	strike_count+=1
	strike_cooldown=.52
	var amount := minf(100.,4.5+severe+maxf(.0,-tip_clearance-.4)*1.7)
	var extra := maxf(0.,.12+.032*severe-amount*.01*PART_WEAR[0])
	damage_wing(sweep.low_blade,extra)
	hurt(amount,"날개 지면 접촉",low_point,sweep.low_blade>>1,sweep.low_blade)
	vel*=.87
	vel+=normal*minf(8.5,closing*.33+1.8)
	omega.z-=low_side*minf(2.21,.74+absf(omega.z)*.69)*signf(axes.y.y)
	hold_y=maxf(hold_y,pos.y+6.)

func _contact(world: Planet, dt: float) -> void:
	surface_height = world.surface(pos)
	var reach := BELLY+support()*STRUT
	height = pos.y-surface_height-reach
	if height>.035 or (on_ground and vel.y>0.08):
		if on_ground:
			lift_off_count += 1
		on_ground = false
		return
	if height>0.0 and not on_ground:
		return
	var n := world.normal_at(pos)
	var impact := maxf(0.0,-vel.dot(n))
	var speed_flat := Vector2(vel.x,vel.z).length()
	if not on_ground:
		last_impact = maxf(impact,.05)
		touchdown_count += 1
		var unsafe := maxf(0.0,impact-(2.1+4.3*gear))
		var amount := unsafe*2.2 + unsafe*unsafe*.067
		amount += maxf(0.0,speed_flat-(5+15*gear))*1.09
		amount += maxf(0.0,absf(bank)+absf(pitch)-.52)*28.0
		amount += maxf(0.0,.89-n.y)*95.0
		amount += (1.0-gear*parts[Part.GEAR])*12.0
		if amount>1.:
			damage_part(Part.GEAR,minf(1.,amount*.016))
		hurt(amount,"지면 충돌" if gear>.78 else "동체 착륙")
		if amount>8:
			vel *= .18
		hold_y = surface_height+reach
	pos.y = surface_height+reach
	vel.y = 0.0
	height = 0
	on_ground = true
	vel.x = move_toward(vel.x,0,dt*.5)
	vel.z = move_toward(vel.z,0,dt*.5)
