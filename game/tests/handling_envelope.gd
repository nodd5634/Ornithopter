extends SceneTree

const Flight = preload("res://scripts/flight.gd")
const Planet = preload("res://scripts/planet.gd")
const Command = preload("res://scripts/command.gd")
const DT:=1./120.
var world:=Planet.new()
var count:=0
var failed:=0
var rows:=PackedStringArray(["maneuver,initial_speed_ms,heading_degrees,storm,duration_s,span_rotation_degrees,lowest_dy_m,highest_dy_m,max_g,peak_aoa_degrees,final_up_dot,final_heading_error_degrees,pass"])

func fly(loop:bool,speed:float,heading:float,storm:float,sign_z:float) -> void:
	var f:=Flight.new()
	var c:=Command.new()
	f.start(world,Vector3.ZERO,1060.,deg_to_rad(heading))
	f.vel=f.forward*speed
	f.airspeed=speed
	f.drive.cruise=smoothstep(10.,83.,speed)
	var entry:=f.forward
	var y:=f.pos.y
	var rotation:=0.
	var low:=0.
	var high:=0.
	var peak_g:=0.
	var peak_aoa:=0.
	var duration:=0.
	var ok:=true
	var released:=false
	var settle:=0.
	for j in 120*35:
		c.clear()
		if not released:
			if rotation>deg_to_rad(351. if loop else 321.):
				released=true
			else:
				c.acro=true
				c.boost=true
				c.drive=1. if loop else 0.
				c.pitch=1. if loop else 0.
				c.bank=0. if loop else sign_z
				duration+=DT
		else:
			settle+=DT
		f.step(DT,c,world,storm)
		rotation+=DT*(f.omega.x if loop else f.omega.z*sign_z)
		low=minf(low,f.pos.y-y)
		high=maxf(high,f.pos.y-y)
		peak_aoa=maxf(peak_aoa,absf(f.aoa))
		peak_g=maxf(peak_g,f.g_load)
		if not f.pos.is_finite() or not f.axes.is_finite() or f.dead or absf(f.axes.determinant()-1.)>.002:
			ok=false
			break
		if settle>=3.:
			break
	var err:=rad_to_deg(entry.angle_to(f.forward))
	ok=ok and released and f.axes.y.y>.97 and peak_g<5.8 and absf(rad_to_deg(rotation)-360.)<18.
	if loop:
		ok=ok and high>44. and low> -270.
	else:
		ok=ok and low> -39. and low< -1.5
	var row:="%s,%.1f,%d,%.2f,%.3f,%.3f,%.2f,%.2f,%.3f,%.2f,%.4f,%.2f,%s"%[("loop" if loop else ("roll_L" if sign_z<0. else "roll_R")),speed,heading,storm,duration,rad_to_deg(rotation),low,high,peak_g,rad_to_deg(peak_aoa),f.axes.y.y,err,str(ok)]
	rows.append(row)
	count+=1
	if not ok:
		print("FAIL ",row)
		failed+=1

func _initialize() -> void:
	for agl in [0.,90.,180.,270.]:
		for dust in [.0,.85]:
			for speed in [55.,90.,148.]:
				fly(false,speed,agl,dust,1.)
				fly(false,speed,agl,dust,-1.)
			for speed in [72.,90.,126.,158.]:
				fly(true,speed,agl,dust,1.)
	if OS.get_cmdline_user_args().size()>0:
		var file:=FileAccess.open(OS.get_cmdline_user_args()[0],FileAccess.WRITE)
		if file:
			file.store_string("\n".join(rows)+"\n")
			file.close()
	print("ENVELOPE %d/%d"%[count-failed,count])
	quit(1 if failed else 0)
