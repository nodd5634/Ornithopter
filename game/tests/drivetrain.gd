extends SceneTree

const Drive = preload("res://scripts/wing_drive.gd")
const DT:=1./120.
var total:=0
var fails:=0

func verify(label: String, condition: bool, metric: Variant) -> void:
	total+=1
	if not condition:
		fails+=1
	print("PASS " if condition else "FAIL ",label," ",metric)

func mix_at(mode: float, torque: Vector3) -> Drive:
	var d:=Drive.new()
	d.start(true)
	d.cruise=mode
	for i in 36:
		d.mix_controls(DT,torque)
		d.cycle_step(DT,4.8,.32,1.,160.)
	return d

func _initialize() -> void:
	var d:=mix_at(0.,Vector3.BACK)
	verify("hover roll uses faster port",d.hz[0]>d.hz[2]+1.5 and absf(d.vane[0])<.001,d.hz)
	d=mix_at(1.,Vector3.BACK)
	verify("cruise roll uses incidence",d.vane[0]<-.96 and d.vane[2]>.96 and absf(d.rpm[2])<.001,d.vane)
	d=mix_at(0.,Vector3.UP)
	verify("hover yaw uses incidence",d.vane[0]>.96 and d.vane[2]<-.96 and absf(d.rpm[2])<.001,d.vane)
	d=mix_at(1.,Vector3.UP)
	verify("cruise yaw uses faster port",d.hz[0]>d.hz[2]+1.5 and absf(d.vane[0])<.001,d.hz)
	d=mix_at(0.,Vector3.RIGHT)
	verify("hover pitch uses front/rear speed",d.hz[0]>d.hz[1]+1.5 and absf(d.hz[1]-d.hz[3])<.001,d.hz)
	d=mix_at(1.,Vector3.RIGHT)
	verify("cruise pitch uses front/rear incidence",d.vane[0]>.96 and d.vane[1]<-.96 and absf(d.rpm[2])<.001,d.vane)
	var max_error:=0.
	for i in 21:
		for x in [Vector3.UP,Vector3.BACK,Vector3.RIGHT,Vector3(.2,.3,-.35)]:
			d=mix_at(i*.05,x)
			max_error=maxf(max_error,d.torque.distance_to(x))
	verify("no inversion through hover to cruise",max_error<.0001,max_error)
	d=Drive.new()
	d.start(true)
	var near:=INF
	var worst:=[]
	var y_gap:=INF
	var min_arm:=INF
	var min_tail:=INF
	var symmetry:=0.
	var lowest:=INF
	var m:=0
	for k in 3:
		var speed:=float(k)*80.
		d.cruise=k*.5
		for j in 25:
			var span:=j/24.
			d.tilt=Drive.HOVER_TILT*(1.-d.cruise)*smoothstep(.52,.98,span)
			for i in 24:
				d.phase[0]=i*TAU/24.
				d.phase[1]=fposmod(d.phase[0]+2.51,TAU)
				d.phase[2]=d.phase[0]
				d.phase[3]=d.phase[1]
				for jx in 8:
					d.blade_phase[jx]=d.phase[jx>>1]
				d.stroke=.389
				var poses:Array[Transform3D]=[]
				for idx in 8:
					var ch:=idx>>1
					var sign_y:=1. if idx%2==0 else -1.
					var pose:=d.yoke(ch,span,speed)*d.blade_local(ch,sign_y,span)
					poses.append(pose)
					var tip:=pose*Vector3(Drive.side(ch)*Drive.LENGTHS[ch&1],.1,.53)
					if idx>=4:
						var mirror:=poses[idx-4]*Vector3(-Drive.LENGTHS[ch&1],.1,.53)
						symmetry=maxf(symmetry,mirror.distance_to(Vector3(-tip.x,tip.y,tip.z)))
					if idx%2!=0:
						var upper:=poses[idx-1]
						y_gap=minf(y_gap,(upper.origin-pose.origin).length())
						y_gap=minf(y_gap,(upper*Vector3(Drive.side(ch)*Drive.LENGTHS[ch&1],.1,.53)).distance_to(tip))
					if span==0.:
						for n in range(11,26):
							var v:=pose*Vector3(Drive.side(ch)*n*.4,.06,.0)
							if v.z>6.7 and v.z<8.8:
								min_tail=minf(min_tail,Vector2(absf(v.x)-2.74,v.y-.57).length())
				for idx in 2:
					for n in range(1,30):
						var distance:=n*.41
						var t:=distance/Drive.LENGTHS[0]
						var at:=poses[idx]*Vector3(-distance,.09*t*t,.72*t*t*t-.17*t)
						min_arm=minf(min_arm,at.distance_to(Drive.mount(1)))
						for q in [2,3]:
							var p:=poses[q].affine_inverse()*at
							var a:=clampf(-p.x/Drive.LENGTHS[1],0.,1.)
							var center:=Vector3(-a*Drive.LENGTHS[1],.09*a*a,.72*a*a*a-.17*a)
							var gap:=p.distance_to(center)
							if gap<near:
								near=gap
								worst=[k,span,i,idx,q,n]
						m+=1
	d.start(false)
	for i in 360:
		d.transition(DT,0.,0.,0.,false,1.)
		d.cycle_step(DT,1.1,.038,1.,2.31)
		for ch in 4:
			var pos:=d.yoke(ch,1.,0.)*d.blade_local(ch,-1.,1.)*Vector3(Drive.side(ch)*Drive.LENGTHS[ch&1],.1,.53)
			lowest=minf(lowest,2.31+pos.y)
	verify("two pivot levels per station",y_gap>1.29,y_gap)
	verify("bilateral symmetry",symmetry<.0001,symmetry)
	verify("lower blade clears launch pad",lowest>.52,lowest)
	verify("folded spar to tail clearance",min_tail>.59,min_tail)
	verify("fore spar to rear motor clearance",min_arm>.81,min_arm)
	verify("fore/aft spar separation",near>.83,[near,worst,m])
	print("DRIVETRAIN %d/%d"%[total-fails,total])
	quit(1 if fails else 0)
