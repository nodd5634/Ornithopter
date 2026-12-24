extends SceneTree

## Combined full-stick stress runs. Distinguish force tracking error from
## physical constraint violations; a heavily damaged craft is allowed to fall.
const Flight=preload("res://scripts/flight.gd")
const Planet=preload("res://scripts/planet.gd")
const DT:=1./120.
const CASES:=["intact","tip","port_front","motors","one_side","jammed"]
var world:=Planet.new()
var n:=0
var failures:=0
var rows:=PackedStringArray(["case,entry_ms,roll,pitch,mean_effort,peak_effort,limit_fraction,force_rms_kn,torque_rms_knm,max_g,max_spin,altitude_delta_m,passed"])

func stress(index:int, speed:float, roll:float, pitch:float) -> void:
	var f:=Flight.new()
	f.start(world,Vector3.ZERO,1220.)
	f.vel=f.forward*speed
	f.airspeed=speed
	f.drive.cruise=smoothstep(10.,83.,speed)
	match index:
		1: f.damage_wing(1,.83)
		2: f.damage_component(0,1.)
		3:
			f.damage_wing(2,.7,2)
			f.damage_wing(5,.88,2)
			f.damage_wing(6,.92,1)
		4:
			f.damage_component(2,1.)
			f.damage_component(3,1.)
		5:
			f.span=.62
			f.damage_wing(0,1.,1)
	var c:=Flight.Command.new()
	c.boost=true
	c.acro=true
	c.drive=1.
	c.strafe=-roll
	c.climb=1.
	c.bank=roll
	c.pitch=pitch
	c.yaw=-roll
	var start_y:=f.pos.y
	var total:=0.
	var peak:=0.
	var saturated:=0
	var force_error:=0.
	var torque_error:=0.
	var peak_g:=0.
	var peak_spin:=0.
	var ok:=true
	var ticks:=180
	for j in ticks:
		f.step(DT,c,world,.7)
		var a:=f.wings
		var force:=Vector3.ZERO
		var torque:=Vector3.ZERO
		var maximum:=0.
		for b in a.blades:
			var limit:=b.cap
			if b.request.y<0.: limit.y=-b.lower.y
			var effort:=(b.request/limit.max(Vector3.ONE*.0001)).length()
			maximum=maxf(maximum,effort)
			total+=effort
			force+=b.force
			torque+=b.arm.cross(b.force)
			ok=ok and b.request.is_finite() and b.force.is_finite()
			ok=ok and b.request.distance_to(b.request.clamp(b.lower,b.cap))<.01
			ok=ok and (not b.broken or (b.force.is_zero_approx() and b.cap.is_zero_approx()))
		if maximum>.995: saturated+=1
		peak=maxf(peak,maximum)
		peak_g=maxf(peak_g,f.g_load)
		peak_spin=maxf(peak_spin,f.omega.length())
		force_error+=force.distance_squared_to(a.target_force)
		torque_error+=torque.distance_squared_to(a.target_torque)
		ok=ok and force.distance_to(a.delivered)<.15 and torque.distance_to(a.moment)<.2
		ok=ok and not f.dead and f.axes.is_finite() and f.pos.is_finite() and absf(f.axes.determinant()-1.)<.001
	ok=ok and peak<=1.0001 and peak>0. and peak_spin<19. and peak_g<8.
	var line:="%s,%.0f,%d,%d,%.5f,%.5f,%.5f,%.4f,%.4f,%.4f,%.4f,%.3f,%s"%[CASES[index],speed,roll,pitch,total/(ticks*8.),peak,float(saturated)/ticks,sqrt(force_error/ticks)*.001,sqrt(torque_error/ticks)*.001,peak_g,peak_spin,f.pos.y-start_y,str(ok)]
	rows.append(line)
	n+=1
	if not ok:
		print("FAIL ",line)
		failures+=1

func _initialize() -> void:
	for i in CASES.size():
		for v in [0.,85.,175.]:
			for side in [-1.,1.]:
				for sign_y in [-1.,1.]:
					stress(i,v,side,sign_y)
	if OS.get_cmdline_user_args().size()>0:
		var out:=FileAccess.open(OS.get_cmdline_user_args()[0],FileAccess.WRITE)
		if out==null:
			push_error("Cannot write control limits CSV")
			quit(1)
			return
		out.store_string("\n".join(rows)+"\n")
		out.close()
	print("CONTROL_LIMITS %d/%d"%[n-failures,n])
	quit(1 if failures else 0)
