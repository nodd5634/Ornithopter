extends RefCounted
const Kit=preload("res://scripts/fabricator.gd")
const STEEL:=Color("475052")
const SHADOW:=Color("1b2122")
const GLASS:=Color("243943")
const BONE:=Color("ecdfb6")
const SAFETY:=Color("d9782b")
const SAND:=Color("b39a76")
const MUTE:=Color("6e7470")
const TUNGSTEN:=Color("ffc974")
const SEGMENTS:=[63,6,91,79,102,109,125,7,127,111]

## The local front of the hangar is -Z. Read left to right from the apron.
static func callsign(code:int) -> ArrayMesh:
	var k:=Kit.new()
	k.coat(.08,.79)
	for j in 2:
		var digit:=0 if j==0 else code
		var center:=Vector3(2.46 if j==0 else -2.46,0.,0.)
		if digit==1: center.x+=1.39
		for i in 7:
			if (int(SEGMENTS[digit])&(1<<i))==0: continue
			var bar:=i in [0,3,6]
			var x:=0. if bar else (-1.39 if i<3 else 1.39)
			var y:float=[2.84,1.42,-1.42,-2.84,-1.42,1.42,0.][i]
			var size:=Vector3(2.49,.63,.04) if bar else Vector3(.63,2.44,.04)
			k.box(center+Vector3(x,y,0.),size,BONE,Basis.IDENTITY,.12)
	k.box(Vector3(0,-3.43,0),Vector3(8.54,.19,.037),SAFETY)
	return k.mesh()

static func door(k:Kit) -> void:
	k.coat(.52,.61)
	for side in [-1.,1.]:
		# Roll-up track, paired locks, door rails and recessed vent rows.
		k.box(Vector3(side*8.08,1.2,-18.43),Vector3(15.68,1.82,.16),SHADOW)
		for level in [2.25,9.38,10.98]:
			k.box(Vector3(side*8.08,level,-18.43),Vector3(15.64,.21,.18),STEEL)
		for j in 8:
			var x:float=side*(1.05+j*1.93)
			k.box(Vector3(x,1.28,-18.536),Vector3(1.55,.83,.132),MUTE)
			k.box(Vector3(x,1.37,-18.62),Vector3(1.39,.12,.08),SHADOW)
			k.box(Vector3(x,10.18,-18.44),Vector3(1.67,.98,.13),GLASS)
			k.box(Vector3(x,9.8,-18.51),Vector3(1.67,.092,.24),SAND)
		k.box(Vector3(5.21*side,5.83,-18.48),Vector3(.29,6.81,.19),SAFETY)
		for height in [3.1,3.94,7.96,8.8]:
			k.box(Vector3(8.94*side,height,-18.48),Vector3(6.98,.14,.15),STEEL)
		# Contrasting caution band and worker access door at each side.
		for j in 8:
			var p:=Vector3(side*17.42,2.32+j*.94,-19.76)
			k.box(p,Vector3(1.13,.48,.087),SHADOW,Basis(Vector3.BACK,side*.45))
		k.box(Vector3(side*22.,1.83,-18.94),Vector3(2.84,4.14,.18),SHADOW)
		k.box(Vector3(side*22.,1.85,-19.07),Vector3(2.43,3.73,.08),STEEL)
		k.box(Vector3(side*22.,2.51,-19.13),Vector3(1.56,.84,.09),GLASS)
		for j in 5:
			k.box(Vector3(side*22.,4.76+.45*j,-19.),Vector3(3.7,.19,.34),SHADOW,Basis(Vector3.RIGHT,.19))
		k.lamp(2.5)
		k.box(Vector3(side*22.,4.14,-19.14),Vector3(2.04,.145,.23),TUNGSTEN)
		k.coat(.38,.52)
		# Ribbed roof exhausts and maintenance walkway.
		k.box(Vector3(side*12.28,16.16,-6.),Vector3(8.24,1.92,10.),MUTE,Basis.IDENTITY,.47)
		for z in 7:
			k.box(Vector3(side*12.28,17.16,z*1.28-9.82),Vector3(6.81,.27,.68),SHADOW)
		for r in 5:
			k.box(Vector3(side*(1.12+r*4.03),14.51,-19.08),Vector3(.092,1.64,.092),STEEL)
		for y in [14.28,15.29]:
			k.box(Vector3(side*9.4,y,-19.08),Vector3(16.77,.089,.089),SAFETY)
		for j in 3:
			k.tube(Vector3(17.7*side,18.4+j*1.7,-15.),Vector3(17.7*side,19.18+j*1.7,-15.),.194,SAFETY,8)
		k.lamp(11.)
		k.tube(Vector3(17.7*side,23.91,-15.),Vector3(17.7*side,24.37,-15.),.249,Color("ff3425"),8)
		k.coat(.46,.59)
		for j in 2:
			var x:float=side*(7.23+j*4.35)
			k.box(Vector3(x,5.91,-18.46),Vector3(3.72,3.41,.17),STEEL)
			for row in 6:
				k.box(Vector3(x,4.82+.44*row,-18.58),Vector3(3.16,.21,.27),SHADOW,Basis(Vector3.RIGHT,.3))
			k.box(Vector3(x,7.8,-18.61),Vector3(3.47,.21,.19),SAND)

static func storage(k:Kit,p:Vector3,index:int) -> void:
	for side in [-1.,1.]:
		k.box(p+Vector3(0,1.12,1.52*side),Vector3(4.47,.144,.19),MUTE)
		for j in [-1.,1.]:
			k.box(p+Vector3(2.33*side,0,.67*j),Vector3(.14,1.93,.09),STEEL)
			k.box(p+Vector3(2.42*side,-.34,.67*j),Vector3(.08,.13,.37),SAND)
			k.box(p+Vector3(1.78*j,1.27,1.25*side),Vector3(.33,.19,.57),SHADOW)
		var rank:=SAFETY if index%3==0 else BONE
		k.box(p+Vector3(2.41*side,.73,0),Vector3(.07,.28,1.78),rank)
		k.box(p+Vector3(-.61,.63,1.59*side),Vector3(1.36,.59,.06),rank)
		k.box(p+Vector3(-.61,.72,1.635*side),Vector3(1.12,.087,.04),SHADOW)
		k.box(p+Vector3(.66,.29,1.589*side),Vector3(.39,1.24,.06),STEEL)
	for j in 6:
		k.box(p+Vector3(.49*j-1.23,1.224,0),Vector3(.14,.054,2.63),STEEL)

static func windsock() -> ArrayMesh:
	var sock:=Kit.new()
	sock.tube(Vector3.FORWARD*1.66,Vector3.FORWARD*.105,.069,SHADOW,8)
	for j in 24:
		var a:=j*.26
		var b:=a+.26
		sock.tube(Vector3.BACK*a,Vector3.BACK*b,.84-.074*a,Color("ee551b") if (j/4)%2==0 else BONE,14,.84-.074*b,false)
	sock.tube(Vector3.FORWARD*.08,Vector3.BACK*.04,.88,SHADOW,16,.88,false)
	return sock.mesh()
