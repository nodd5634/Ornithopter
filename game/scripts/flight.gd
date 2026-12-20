extends RefCounted

## Hybrid collective/wing-borne flight. Axes: +yaw to starboard, +pitch nose up,
## +bank right wing down. Forces in N, moments in Nm. Called at 120 Hz.
const Command = preload("res://scripts/command.gd")
const Planet = preload("res://scripts/planet.gd")
const MASS := 5820.0
const WEIGHT_G := 10.9
const INERTIA := Vector3(51800,68500,30200)
const BELLY := 1.14
const STRUT := 1.17
const CEILING := 5800.0
const TAU_F := PI * 2.0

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
var wing_target := 1.0
var span := 1.0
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

func start(world: Planet, at: Vector3, altitude := 0.0, heading := 0.0) -> void:
	pos = at
	surface_height = world.surface(pos)
	pos.y = surface_height + BELLY + STRUT + altitude
	yaw = heading
	axes = Basis(Vector3.UP,-yaw)
	forward = -axes.z
	hold_y = pos.y
	on_ground = altitude < .01
	height = altitude
	if not on_ground:
		gear_target = false
		gear = 0
		engine = .52
		collective = 1.0
		freq = 4.3
		pos.y -= STRUT
		hold_y = pos.y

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

func hurt(amount: float, cause: String) -> void:
	if dead or amount <= 0.0:
		return
	health = maxf(0.0,health-amount)
	damage_flash = minf(1.0,.34+amount*.025)
	last_cause = cause
	if health <= 0.0:
		dead = true

func _attitude(dt: float, c: Command, storm: float, integrity: float) -> void:
	var fast := smoothstep(12.0, 208.0, airspeed)
	var authority := (.29+.71*span)*integrity
	var stabilised := aid_damp and not manual
	var level := aid_level and not manual
	var turn_rate := lerpf(1.62,.78,fast)
	var target := Vector3(c.pitch*1.12, c.yaw*turn_rate, c.bank*2.09)
	var trim := clampf(c.yaw*(.26+.63*fast)+c.strafe*.37,-1.08,1.08)
	if level:
		if absf(c.bank) < .01:
			target.z = clampf((trim-bank)*3.7,-2.6,2.6)
		if absf(c.pitch) < .01 and not c.steady:
			var glide_pitch := -smoothstep(.5,2.8,folded_time)*.71
			target.x = clampf((glide_pitch-pitch)*1.65,-1.15,1.15)
	if not level or absf(c.bank) > .01:
		target.y += sin(bank)*fast*.42
	var gain := Vector3(7.8,6.7,8.4) if stabilised else Vector3(2.3,2.1,2.8)
	var moment := (target - omega)*gain*INERTIA*authority
	if not stabilised:
		moment -= omega * INERTIA*.1
	var turbulence := (.005+.28*storm+(1.0-integrity)*.12)
	moment += INERTIA * Vector3(sin(elapsed*4.1),sin(elapsed*6.32),cos(elapsed*5.81))*turbulence
	omega += moment/INERTIA*dt
	if on_ground:
		omega.x = 0.0
		omega.z = 0.0
		pitch = lerpf(pitch,0.0,minf(1.0,dt*5.0))
		bank = lerpf(bank,0.0,minf(1.0,dt*5.0))
		omega.y *= .94
	pitch = clampf(pitch+omega.x*dt,-1.49,1.49)
	yaw = wrapf(yaw+omega.y*dt,-PI,PI)
	bank = wrapf(bank+omega.z*dt,-PI,PI)
	axes = Basis(Vector3.UP,-yaw)*Basis(Vector3.RIGHT,pitch)*Basis(Vector3.BACK,-bank)
	forward = -axes.z

func step(dt: float, c: Command, world: Planet, storm := 0.0) -> void:
	if dead:
		return
	elapsed += dt
	damage_flash = maxf(0.0,damage_flash-dt*1.9)
	last_impact = 0.0
	var previous_span := span
	span = move_toward(span,wing_target,dt*(1.10 if wing_target > span else 1.27))
	if span < .25:
		folded_time += dt
	else:
		folded_time = 0
	var old_gear := gear
	gear = move_toward(gear,1.0 if gear_target else 0.0,dt*1.16)
	if on_ground:
		pos.y += (gear-old_gear)*STRUT
	var extension := smoothstep(0.0,1.0,span)
	var integrity := .53+.47*minf(health/69.0,1.0)
	wind = world.wind(pos,elapsed,storm)
	var air := vel-wind
	airspeed = air.length()
	_attitude(dt,c,storm,integrity)
	var local_air := axes.transposed()*air
	var flat_v := Vector3(vel.x,0.0,vel.z)
	var ground_speed := flat_v.length()
	var altitude_hold := (aid_height or c.brake) and not manual
	var hover := (aid_hover and not manual) or c.brake
	var slow := 1.0-smoothstep(12,120,ground_speed)
	var air_density := clampf(1.0-(pos.y-150.0)*.000079,.60,1.0)
	var ground_effect := 1.0 + .19*(1.0-smoothstep(.15,13.0,height))*slow
	var horizontal := Vector3(c.strafe, 0, -c.drive).limit_length(1.0)
	var max_acc := (39.5 if c.boost else 22.2)*integrity
	var engine_thrust := max_acc*(.32+.68*extension)
	var drive_force := forward*(-horizontal.z)*engine_thrust*(1.0 if c.drive>0 else .62)
	var lateral := Vector3(axes.x.x,0,axes.x.z).normalized()
	drive_force += lateral*horizontal.x*max_acc*.73*extension
	var no_input := horizontal.length() < .012
	var brake := c.brake or (hover and no_input)
	var brake_request := 0.0
	if brake:
		brake_request = clampf(ground_speed*.095,0.0,1.0)
		drive_force -= flat_v.limit_length(17.0)*(1.79 if c.brake else 1.00)*extension
	brake_load = lerpf(brake_load,brake_request,1.0-exp(-dt*6.0))
	var resistance := Vector3(.0031,.0028,.00069)
	resistance *= (.44+.56*extension+.40*gear)*air_density
	var drag := -(axes*(local_air*local_air.abs()*resistance))
	drag -= air*(.018+.013*extension)
	var side_slip := axes.x * local_air.x
	drag -= side_slip*extension*(.13+smoothstep(44.0,144.0,airspeed)*.65)
	# A cambered wing can carry the craft at cruise even with the actuators idle.
	var speed_lift := clampf(-local_air.z,0.0,180.0)
	var aoa := clampf(atan2(-local_air.y,maxf(14.0,-local_air.z)),-.63,.71)
	var aero := speed_lift*speed_lift*clampf(.00066+aoa*.00215,0.0,.0016)*air_density
	aero = minf(aero,WEIGHT_G*1.5)
	var desired_az := c.climb*(36.0 if c.boost else 23.5)
	var vertical_control := absf(c.climb) > .015
	var voluntary_dive := absf(pitch)>.18 and (absf(c.drive)>.05 or airspeed>39)
	if not vertical_control and active_vertical and altitude_hold:
		# Capture the altitude where the vertical momentum can be arrested.
		var stopping_acc := 10.0 if vel.y>0 else 24.0
		hold_y = pos.y + vel.y*(absf(vel.y)/(2.0*stopping_acc) + .125)
	active_vertical = vertical_control
	if vertical_control or voluntary_dive or on_ground or span < .83 or previous_span < .83:
		hold_y = pos.y
	if vertical_control:
		var rate := c.climb*(62.0 if c.boost else 35.0)
		if rate<0 and gear_target and altitude_hold and not c.boost:
			# Brake above the runway before settling on the shock struts.
			rate = maxf(rate,-sqrt(10.24 + 26.0*maxf(0.0,height-4.0)))
		desired_az = clampf((rate-vel.y)*2.35,-23.0,desired_az if c.climb>0 else 18.0)
		if vel.y< -3.2 and c.climb<0 and gear_target and altitude_hold and not c.boost:
			var required := (vel.y*vel.y-10.24)/(2.0*maxf(.2,height-1.0))
			if required > 12.6:
				desired_az = maxf(desired_az,minf(required+2.6,28.0))
	elif altitude_hold and not voluntary_dive:
		var wanted_v := clampf((hold_y-pos.y)*1.15,-26.0,26.0)
		desired_az = clampf((wanted_v-vel.y)*2.65,-14.0,29.0)
	else:
		desired_az = -.54 - vel.y*.039
	if pos.y>CEILING:
		desired_az = minf(desired_az, -minf(18.0,(pos.y-CEILING)*.08))
	var lift_axis := axes.y
	if not manual:
		lift_axis = Vector3.UP.lerp(axes.y,.30+.18*(1.0-slow)).normalized()
	var need := WEIGHT_G+desired_az
	if altitude_hold and not voluntary_dive:
		need -= drag.y+drive_force.y
	need /= maxf(.48,lift_axis.y)
	var max_lift := 48.0*integrity*ground_effect*sqrt(air_density)
	var possible := clampf(need,0.0,max_lift)
	var glide_lift := minf(aero,possible)
	var beat_lift := possible-glide_lift
	if not altitude_hold:
		beat_lift = clampf(WEIGHT_G-aero*.75+desired_az,0.0,max_lift)
		glide_lift = aero
	if on_ground and c.climb<=.01:
		beat_lift = 0
		glide_lift = 0
		drive_force *= .29*gear
		var roll_drag := flat_v*2.9
		drive_force -= roll_drag
		drag = Vector3.ZERO
	var lift_acc := (glide_lift+beat_lift)*extension
	lift_fraction = lift_acc/WEIGHT_G
	collective = beat_lift/WEIGHT_G
	gliding = extension>.86 and beat_lift<.62 and speed_lift>78 and not on_ground
	var force := (drive_force+drag+lift_axis*lift_acc+Vector3.DOWN*WEIGHT_G)*MASS
	if hover and no_input and not on_ground:
		force -= Vector3(drag.x,0,drag.z)*MASS*extension
	# Fast redeployment trades kinetic energy for a short braking impulse.
	if span>previous_span and not on_ground:
		force -= air * minf(1.0,airspeed*.005)*.42*extension*MASS
	accel = force/MASS
	vel += accel*dt
	vel = vel.limit_length(340)
	var before := pos
	pos += vel*dt
	var impact: Variant = world.obstacle(before,pos)
	if impact is Vector3:
		hurt(vel.length()*1.25+1.5,"구조물 충돌")
		pos = before - vel.normalized()*.24
		vel *= -.27
		hold_y = pos.y
	_contact(world,dt)
	speed = vel.length()
	g_load = (accel+Vector3.UP*WEIGHT_G).length()/WEIGHT_G
	var power := .11+.54*horizontal.length()+.18*absf(c.climb)+.31*minf(collective,1.45)
	if c.boost and (not no_input or vertical_control):
		power = 1
	engine = lerpf(engine,clampf(power,0.0,1.0)*integrity,1.0-exp(-dt*4.0))
	var wanted_freq := clampf(2.3+1.95*sqrt(collective)+1.7*engine+absf(omega.y)*.7,0.0,8.3)
	if on_ground:
		wanted_freq = 1.46 if span>.1 else 0.0
	if gliding:
		wanted_freq = .12
	var beating := smoothstep(.23,.9,span)
	freq = lerpf(freq,wanted_freq*beating,1.0-exp(-dt*6.7))
	phase = fmod(phase + TAU_F*freq*dt, TAU_F)
	var stroke := (.087+.23*minf(1.0,collective)+.047*absf(c.drive))*(1-.46*(1-slow))
	if on_ground:
		stroke = .037
	if gliding:
		stroke = .008
	amplitude = lerpf(amplitude,stroke*beating,1.0-exp(-dt*7.0))
	differential = lerpf(differential,clampf(omega.y*.36+omega.z*.29+c.strafe*.15,-.55,.55),1.0-exp(-dt*7.3))

func _contact(world: Planet, dt: float) -> void:
	surface_height = world.surface(pos)
	var reach := BELLY+gear*STRUT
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
		amount += (1.0-gear)*12.0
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
