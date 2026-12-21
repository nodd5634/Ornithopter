extends RefCounted

## Test-only pilot and wall-clock recorder. Requires explicit --test plus
## --route or --measure, never reads or saves the pilot's actual profile.
const Session = preload("res://scripts/sortie.gd")
const Student = preload("res://tests/student.gd")
const Rig = preload("res://scripts/rig.gd")
var student:=Student.new()
var route:=""
var seconds:=0.
var measuring:=false
var start:=0
var last:=0
var next_report:=0
var wall:=0.
var times:=PackedFloat32Array()
var slow:=0
var low:=INF
var high:=0.
var max_g:=0.
var path:=0.
var first_clock:=0.
var missed:=0
var camera_cut:=-1
var intervals:=0
var memory_peak:=0.
var draw_sum:=0.
var steady:=false
var changes:=0
var completed:=false

func setup(s:Session, name:String, duration:float) -> void:
	route=name
	seconds=duration
	measuring=duration>0.
	if name in ["tour","roll","loop","bank","pass","dive","snap","reel"]:
		s.f.aid_hover=false
		s.f.vel=s.f.forward*(132. if name=="pass" else 91.)
		s.f.speed=s.f.vel.length()
		s.f.airspeed=s.f.speed
		s.f.drive.cruise=1.
		s.f.drive.tilt=0.
		s.f.drive.stroke=.045
		s.f.drive.rate=2.
		s.f.drive.hz.fill(2.)
	if name=="tour":
		s.weather_mode=1

func pilot(s:Session,u,dt:float) -> void:
	var c:=s.c
	var f:=s.f
	var t:=s.time
	if route=="school":
		student.tick(s,u,dt)
		return
	if route.is_empty():
		return
	c.clear()
	match route:
		"roll":
			c.acro=t>.38 and t<2.365
			c.bank=1. if c.acro else 0.
		"bank":
			c.drive=1.
			c.bank=1. if t<3.2 else -1.
		"pass":
			c.drive=1.
			c.boost=true
		"loop":
			c.acro=t>.35 and t<12.17
			c.drive=1.
			c.boost=c.acro
			c.pitch=1. if c.acro else 0.
		"snap":
			c.drive=.74
			c.bank=-1. if t<1.45 else (1. if t<3.41 else .0)
		"dive":
			if (t>=.4 and t-dt<.4) or (t>=3.7 and t-dt<3.7):
				s.act("wings")
			c.brake=t>=3.72
		"tour":
			# A sustained climbing/descending orbit. Commands act on the
			# unmodified dynamics, with a short break in the turn each lap.
			var target_v:=78.+12.*sin(t*.158)
			c.drive=clampf((target_v-f.speed)*.09+.36,-.50,1.)
			# Aim at a tangent to a 600 m loiter circle. Reduce bank early
			# to retain a vertical component with body-axis collective.
			var radial:=Vector3(f.pos.x-600.,0.,f.pos.z)
			var course:=Vector3(-radial.z,0.,radial.x).normalized()
			course-=radial.normalized()*clampf((radial.length()-600.)*.003,-.64,1.34)
			var heading_error:=wrapf(atan2(course.x,-course.z)-f.yaw,-PI,PI)
			var y:=s.world.site_pos(0).y+552.+75.*sin(t*.11)
			var ahead:=f.height
			for k in [1.5,3.,5.]:
				ahead=minf(ahead,f.pos.y-s.world.ground(f.pos+f.vel*k))
			var caution:=maxf(1.-smoothstep(179.,300.,ahead),smoothstep(10.,104.,y-f.pos.y))
			c.bank=clampf(.67+1.65*heading_error,-.86,.86)*(1.-.51*caution)
			if absf(y-f.pos.y)>9.:
				c.climb=clampf((y-f.pos.y)*.024,-.46,.88)
			if ahead<176.:
				c.climb=.97
			var change:=floori(t/50.)
			if change!=changes:
				changes=change
				camera_cut=1 if (change%3)==1 else 0
				s.weather_mode=2 if (change%4)==2 else 1
				s.act("hour")
				if change%3==0:
					s.act("worm")
		"reel":
			if t<2.1:
				c.drive=.57
				c.bank=-.87
			elif t<3.9:
				c.drive=.81
				c.bank=1.
			elif t>4.9 and t<6.96:
				c.acro=true
				c.bank=-1.
			elif t>8. and t<11.9:
				if f.wing_target>.7:
					s.act("wings")
			elif t>11.9:
				if f.wing_target<.2:
					s.act("wings")
				c.brake=true

func camera(cam:Rig) -> void:
	if camera_cut>=0:
		cam.switch_to(camera_cut)
		camera_cut=-1

func record(s:Session) -> bool:
	if completed or not measuring:
		return false
	var now:=Time.get_ticks_usec()
	if start==0:
		start=now
		last=now
		next_report=now+2000000
	wall=(now-start)*.000001
	if not steady and wall>=2.:
		steady=true
		start=now
		last=now
		first_clock=s.time
		path=s.total_distance
		next_report=now+10000000
		return false
	if not steady:
		return false
	var ms:=(now-last)*.001
	last=now
	times.append(ms)
	if ms>33.34:
		slow+=1
	if ms>100.:
		missed+=1
	low=minf(low,s.f.height)
	high=maxf(high,s.f.speed)
	max_g=maxf(max_g,s.f.g_load)
	if times.size()%30==0:
		memory_peak=maxf(memory_peak,Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576.)
		draw_sum+=Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		intervals+=1
	if now>=next_report:
		print("FLIGHT  %.1fs  %d frames  %.1f fps  %.1fm agl  %.1fm/s  %.1fMB  hp=%.1f  sim=%.2fs  pos=" % [wall,times.size(),times.size()/wall,s.f.height,s.f.speed,memory_peak,s.f.health,s.time-first_clock],s.f.pos)
		next_report=now+10000000
	if s.f.dead or s.finished or wall>=seconds:
		completed=true
		times.sort()
		print("METRICS ",JSON.stringify({"path":route,"real_seconds":wall,"sim_seconds":s.time-first_clock,"frames":times.size(),"fps":times.size()/maxf(.00001,wall),"median_ms":quantile(.5),"p95_ms":quantile(.95),"p99_ms":quantile(.99),"longest_ms":times[-1],"over_33ms":slow,"over_100ms":missed,"min_agl":low,"max_ground_speed":high,"max_g":max_g,"health":s.f.health,"distance":s.total_distance-path,"draws":draw_sum/maxi(1,intervals),"peak_allocated_vram_mb":memory_peak,"dead":s.f.dead,"victory":s.victory,"view_changes":changes}))
		return true
	return false

func quantile(q:float) -> float:
	return times[mini(times.size()-1,roundi(q*(times.size()-1)))]
