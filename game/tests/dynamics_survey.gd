extends SceneTree

const Planet = preload("res://scripts/planet.gd")
const Flight = preload("res://scripts/flight.gd")
const Command = preload("res://scripts/command.gd")
const DT := 1./120.
var world := Planet.new()

func _initialize() -> void:
	for key in OS.get_cmdline_user_args():
		run_case(key)
	quit()

func run_case(key: String) -> void:
	var f := Flight.new()
	f.start(world,Vector3.ZERO,1100.)
	var c := Command.new()
	var parts:=key.split(",")
	var start_speed:=float(parts[1]) if parts.size()>1 else 90.
	var hold:=float(parts[2]) if parts.size()>2 else 2.5
	f.vel=f.forward*start_speed
	f.drive.cruise=smoothstep(10.,83.,start_speed)
	f.airspeed=start_speed
	var start:=f.pos
	var first := f.axes
	var angle:=Vector3.ZERO
	var min_v:=INF
	var peak_g:=0.
	var min_h:=0.
	var max_h:=0.
	var peak_aoa:=0.
	var peak_load:=0.
	print("CASE ",key)
	for i in roundi((hold+3.)/DT):
		var t:=i*DT
		c.clear()
		if t<hold:
			match parts[0]:
				"roll","pitch","negative","poweredroll","loop":
					c.acro=true
					c.boost=true
					if parts[0]=="roll" or parts[0]=="poweredroll":
						c.bank=1.
					else:
						c.pitch=-1. if parts[0]=="negative" else 1.
					if parts[0] in ["loop","poweredroll"]:
						c.drive=1.
				"bank": c.bank=1.
				"bankW":
					c.bank=1.
					c.drive=1.
				"swing":
					c.bank=1. if t<hold*.5 else -1.
					c.drive=1.
				"turn": c.yaw=1.
				"climb": c.climb=1.
				"forward": c.drive=1.
				"reverse": c.drive=-1.
				"pitchup": c.pitch=1.
				"strafe": c.strafe=1.
				"coast": f.aid_hover=false
				"fold":
					if i==0:
						f.toggle_fold()
		else:
			if f.wing_target<.5:
				f.toggle_fold()
		f.step(DT,c,world)
		angle+=f.omega*DT
		min_v=minf(min_v,f.speed)
		min_h=minf(min_h,f.pos.y-start.y)
		max_h=maxf(max_h,f.pos.y-start.y)
		peak_g=maxf(peak_g,f.g_load)
		peak_aoa=maxf(peak_aoa,absf(f.aoa))
		peak_load=maxf(peak_load,absf(f.lift_fraction))
		if i%60==29 or i==roundi(hold/DT)-1:
			var h:=f.pos-start
			print("%5.2f   %4d %4d %4d   %4d %4d %4d m/s   %5d %5d %5d m    %.2fg  a%4d   p:%4d r:%4d"%[t,roundi(rad_to_deg(f.bank)),roundi(rad_to_deg(f.pitch)),roundi(rad_to_deg(f.yaw)),roundi(f.vel.x),roundi(f.vel.y),roundi(f.vel.z),roundi(h.x),roundi(h.y),roundi(h.z),f.g_load,roundi(rad_to_deg(f.aoa)),roundi(rad_to_deg(angle.x)),roundi(rad_to_deg(angle.z))])
		if f.dead:
			break
	print("SUM %s   g=%.2f   low=%.1f  high=%.1f   minV=%.2f  aoa=%.1f   lift=%.2f   align=%.2f" % [key,peak_g,min_h,max_h,min_v,rad_to_deg(peak_aoa),peak_load,f.axes.y.dot(first.y)])
