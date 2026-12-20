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
const WingDrive = preload("res://scripts/wing_drive.gd")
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
	drive.start(not on_ground)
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

func orient(frame: Basis) -> void:
	axes=frame.orthonormalized()
	forward=-axes.z
	pitch=asin(clampf(forward.y,-1.,1.))
	# Euler angles are for instruments and limited-angle assists only. Body
	# rotation is integrated directly, including through both vertical poles.
	if forward.x*forward.x+forward.z*forward.z>.00001:
		yaw=atan2(forward.x,-forward.z)
		bank=atan2(-axes.x.y,axes.y.y)

func flat_side_speed() -> float:
	return vel.dot(Vector3(cos(yaw),0.,sin(yaw)))

func _attitude(dt: float, c: Command, storm: float, integrity: float, air: Vector3) -> void:
	var rel := axes.transposed()*air
	var approaching := maxf(0.,-rel.z)
	var fast := smoothstep(12.,112.,approaching)
	var extension := smoothstep(.04,.99,span)
	var stabilised := aid_damp and not manual
	var level := aid_level and not manual
	var body_control := manual or (c.acro and (absf(c.bank)>.01 or absf(c.pitch)>.01)) or not level
	var precision := c.strafe*(1.-smoothstep(12.,62.,airspeed))
	var roll_cmd := clampf(c.bank+precision*.59,-1.,1.)
	var turn_speed := lerpf(1.53,.275,fast)
	var roll_rate := lerpf(3.48,2.77,smoothstep(30.,196.,airspeed))
	# Limit pitch rate by the normal acceleration the current airspeed can
	# sustain. The wing generates more positive than negative normal load.
	var pull_limit := (40.5 if c.pitch>=0. else 16.8)-signf(c.pitch)*WEIGHT_G*axes.y.y
	var pitch_rate := clampf(pull_limit/maxf(17.,airspeed),.095,1.54)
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
		var roll_error := wrapf(trim-bank,-PI,PI)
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
	var available := (.95-.24*fast)*integrity
	var limit := Vector3(7.4,7.7,18.4)*available
	var gain := Vector3(8.25,8.25,10.8) if stabilised else Vector3(4.1,3.3,5.52)
	var requested_acc := (command-omega)*gain
	var demanded := (requested_acc/limit).clamp(Vector3.ONE*-1.,Vector3.ONE)
	var supplied := drive.mix_controls(dt,demanded)
	# Rudder and tail retain modest dynamic-pressure authority during a dive.
	var tail := smoothstep(3.,115.,airspeed)
	var moments := supplied*limit*extension
	moments+=demanded*Vector3(2.12,1.28,1.62)*tail*(1.-extension)
	moments-=omega*(.125+1.32*(1.-extension))
	var turbulence := (.0018+.31*storm+(1.-integrity)*.13)*(.6+.4*upright)
	moments+=Vector3(sin(elapsed*4.1),sin(elapsed*6.32),cos(elapsed*5.81))*turbulence
	if on_ground:
		omega=Vector3.ZERO
		orient(Basis(Vector3.UP,-yaw))
		return
	omega+=moments*dt
	omega=omega.clamp(Vector3(-2.,-2.,-3.86),Vector3(2.,2.,3.86))
	var spin := Vector3(omega.x,-omega.y,-omega.z)
	if spin.length_squared()>1e-12:
		orient(axes*Basis(spin.normalized(),spin.length()*dt))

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
	var extension := smoothstep(.03,.99,span)
	var integrity := .53+.47*minf(health/69.0,1.0)
	wind = world.wind(pos,elapsed,storm)
	var air := vel-wind
	airspeed = air.length()
	drive.transition(dt,forward.dot(air),airspeed,c.drive,c.brake,span)
	_attitude(dt,c,storm,integrity,air)
	var local_air := axes.transposed()*air
	var flat_v := Vector3(vel.x,0.0,vel.z)
	var ground_speed := flat_v.length()
	var angular := absf(c.bank)>.014 or absf(c.strafe)>.014
	var acrobatics := c.acro and (angular or absf(c.pitch)>.01)
	var altitude_hold := (aid_height or c.brake) and not manual and not acrobatics and axes.y.y>.27
	var hover := (aid_hover and not manual) or c.brake
	var slow := 1.0-smoothstep(12,120,ground_speed)
	var air_density := clampf(1.-(pos.y-150.)*.000079,.60,1.)
	var ground_effect := 1.+.16*(1.-smoothstep(.15,13.,height))*slow
	var no_input := absf(c.drive)<.015 and not angular and absf(c.pitch)<.015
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
	var max_acc := (37.5 if c.boost else 21.2)*integrity
	var power_split := 1.-.67*smoothstep(.1,.97,absf(c.pitch))*float(acrobatics)
	var drive_force := forward*throttle*max_acc*(.115+.885*extension)*power_split
	var resistance := Vector3(.0044,.0036,.00068)
	resistance *= (.44+.56*extension+.42*gear)*air_density
	var drag := -(axes*(local_air*local_air.abs()*resistance))
	drag -= air*(.018+.013*extension)
	var lateral_drag := .10+smoothstep(27.,123.,airspeed)*.64
	drag -= axes.x * local_air.x*extension*lateral_drag
	if brake and not on_ground:
		# A symmetric drag brake acts against the flight path. Hover trim
		# compensates for modest wind, but cannot cancel a sandstorm.
		var max_decel := (27. if c.brake else 11.8)*integrity
		var correction := Vector3(drag.x,0.,drag.z).limit_length(2.3)*slow
		drag-=(flat_v*(1.67 if c.brake else .94)+correction).limit_length(max_decel)*extension
	elif reversing and along>0.:
		drag-=forward*minf(along*.29,13.)*extension
	var speed_lift := clampf(along,0.,235.)
	aoa=atan2(-local_air.y,maxf(9.,along))*smoothstep(2.,14.,along)
	var loading := speed_lift*speed_lift*air_density
	var stall := smoothstep(.32,.79,absf(aoa))
	var aero := loading*clampf(.00077+aoa*.0038,-.00128,.00212)*(1.-stall*.84)
	aero=clampf(aero,-WEIGHT_G*2.1,WEIGHT_G*4.1)
	var desired_az := c.climb*(33. if c.boost else 21.5)
	var vertical_control := absf(c.climb)>.015
	var voluntary_dive := absf(pitch)>.135 and (absf(c.drive)>.05 or airspeed>39.)
	if not vertical_control and active_vertical and altitude_hold:
		var stopping_acc := 10.0 if vel.y>0 else 24.0
		hold_y = pos.y+vel.y*(absf(vel.y)/(2.*stopping_acc)+.125)
	active_vertical=vertical_control
	if vertical_control or voluntary_dive or on_ground or span<.83 or previous_span<.83 or not altitude_hold:
		hold_y=pos.y
	if vertical_control:
		var rate := c.climb*(51. if c.boost else 35.)
		if rate<0 and gear_target and altitude_hold and not c.boost:
			rate=maxf(rate,-sqrt(10.24+26.*maxf(0.,height-4.)))
		desired_az=clampf((rate-vel.y)*2.35,-23.,desired_az if c.climb>0 else 18.)
		if vel.y< -3.2 and c.climb<0 and gear_target and altitude_hold and not c.boost:
			var required := (vel.y*vel.y-10.24)/(2.*maxf(.2,height-1.))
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
	var max_lift := 45.*integrity*ground_effect*sqrt(air_density)
	var available := max_lift*extension*smoothstep(.46,.91,span)
	var glide_lift := 0.
	var beat_lift := 0.
	var need := WEIGHT_G+desired_az
	if altitude_hold and not voluntary_dive:
		need -= drag.y+drive_force.y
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
	if on_ground and c.climb<=.01:
		beat_lift=0.
		glide_lift=0.
		drive_force=Vector3.ZERO
		drag=-flat_v*2.9
	var lift_acc := glide_lift+beat_lift
	lift_fraction=lift_acc/WEIGHT_G
	collective=beat_lift/WEIGHT_G
	gliding=extension>.86 and beat_lift<.62 and speed_lift>78 and not on_ground and absf(throttle)<.075 and not brake and not acrobatics
	var normal_force := lift_axis*beat_lift+wing_normal*glide_lift
	# Induced drag costs energy in a hard pull. Frontal area grows when the
	# wing packs open, producing a bounded deployment brake along the wind.
	drag-=air.normalized()*pow(absf(lift_fraction),2.)*.37*smoothstep(10.,62.,speed_lift)
	if span>previous_span and not on_ground:
		drag-=air.limit_length(145.)*minf(1.,airspeed*.006)*.32*extension
	var force := ((drive_force+drag+normal_force).limit_length(WEIGHT_G*5.75)+Vector3.DOWN*WEIGHT_G)*MASS
	accel=force/MASS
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
	_wing_contact(world,dt)
	_contact(world,dt)
	speed = vel.length()
	g_load = (accel+Vector3.UP*WEIGHT_G).length()/WEIGHT_G
	var power := .11+.53*absf(throttle)+.18*absf(c.climb)+.31*minf(collective,1.45)+.09*absf(omega.z)
	if c.boost and (not no_input or vertical_control):
		power=1.
	engine=lerpf(engine,clampf(power,0.,1.)*integrity,1.-exp(-dt*4.))
	var wanted_freq := clampf(2.07+1.77*sqrt(collective)+1.72*engine+absf(omega.y)*.49,0.,7.26)
	var stroke := (.083+.239*minf(1.16,collective)+.141*absf(throttle)+.063*absf(omega.z))*(.68+.32*slow)
	wanted_freq+=minf(1.,absf(omega.z)*.59)
	if on_ground:
		wanted_freq=1.12
		stroke=.038
	elif gliding:
		wanted_freq=.08+clampf(absf(throttle)*1.6+drive.limits*1.48,.0,2.35)
		stroke=.004+wanted_freq*.028
	drive.cycle_step(dt,wanted_freq,stroke,span,height+BELLY+gear*STRUT)
	freq=drive.average
	phase=drive.phase[0]
	amplitude=drive.stroke
	differential=lerpf(differential,clampf(omega.y*.42+omega.z*.22+drive.differential*.4,-1.,1.),1.-exp(-dt*8.))

func _wing_contact(world: Planet,dt: float) -> void:
	strike_cooldown=maxf(0.,strike_cooldown-dt)
	tip_clearance=90.
	if on_ground or dead or height>39.:
		return
	var low_side:=.0
	var low_point:=Vector3.ZERO
	for ch in 4:
		var root:=pos+axes*WingDrive.mount(ch)
		for layer in [1.,-1.]:
			var point:=pos+axes*drive.tip(ch,layer,span,airspeed)
			var distance:=point.y-world.surface(point)-.15
			var mid:=point.lerp(root,.43)
			var under:=mid.y-world.surface(mid)-.21
			if under<distance:
				distance=under
				point=mid
			if distance<tip_clearance:
				tip_clearance=distance
				low_side=WingDrive.side(ch)
				low_point=point
	if tip_clearance>=.0 or strike_cooldown>0.:
		return
	# The only angular impulse here is a ground reaction against the struck
	# side. The normal controls still have to bring the craft back to level.
	var normal:=world.normal_at(low_point)
	var closing:=maxf(0.,-vel.dot(normal))
	var severe:=absf(omega.z)*3.7+closing*.69+vel.length()*.29
	last_strike=low_point
	strike_count+=1
	strike_cooldown=.52
	hurt(minf(100.,4.5+severe+maxf(.0,-tip_clearance-.4)*1.7),"날개 지면 접촉")
	vel*=.87
	vel+=normal*minf(8.5,closing*.33+1.8)
	omega.z-=low_side*minf(2.21,.74+absf(omega.z)*.69)*signf(axes.y.y)
	hold_y=maxf(hold_y,pos.y+6.)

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
