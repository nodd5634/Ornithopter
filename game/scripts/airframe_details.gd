extends RefCounted

const Kit = preload("res://scripts/fabricator.gd")
const INK := Color("151b1e")
const BASALT := Color("282e30")
const CHARCOAL := Color("434747")
const BLUE_STEEL := Color("596264")
const SATIN := Color("767972")
const ALLOY := Color("a8a796")
const SILVER := Color("d6d1b8")
const SHELL := Color("918c77")
const CREAM := Color("ded7b9")
const BRASS := Color("b48854")
const RUST := Color("b45120")
const FLAME := Color("ff7f2e")
const CYAN := Color("79ecf5")
const STATIONS := [-1.65,-.41,.83,2.07]

static func stencil(k: Kit, center: Vector3, x: Vector3, y: Vector3, ink: Color) -> void:
	# Open stencil 08. Bevelled ends keep the cuts legible at steep angles.
	for i in 2:
		var p := center+(.58 if i==1 else -.58)*x
		for j in range(-1,2):
			if i==0 and j==0:
				continue
			k.beam(p-x*.313+y*j*.818,p+x*.313+y*j*.818,x.length()*.174,.008,ink,x.cross(y))
		for j in [-1,1]:
			for t in [-1,1]:
				k.beam(p+x*j*.375+y*t*.039,p+x*j*.375+y*t*.75,x.length()*.151,.008,ink,x.cross(y))

static func _shell_panel(k: Kit, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, depth: Vector3) -> void:
	var mid := (a+b+c+d)*.25
	k.extrude([a.lerp(mid,.035),b.lerp(mid,.035),c.lerp(mid,.035),d.lerp(mid,.035)],depth,color,CHARCOAL)

static func assemble(k: Kit) -> void:
	# Shoulder seam lines, dorsal turbine hatch, individual service panels.
	k.coat(.64,.48)
	var sections := [Vector4(-1.59,.68,1.254,1.26),Vector4(-.78,.66,1.248,1.246),Vector4(.04,.65,1.235,1.212),Vector4(.93,.64,1.225,1.195),Vector4(1.82,.628,1.214,1.159),Vector4(2.54,.56,1.088,1.036),Vector4(3.42,.49,.92,.904),Vector4(4.72,.377,.717,.696),Vector4(5.33,.34,.70,.632),Vector4(6.12,.29,.671,.54),Vector4(6.98,.241,.653,.45),Vector4(7.68,.20,.64,.38),Vector4(8.49,.126,.71,.24)]
	for s in [-1,1]:
		k.coat(.64,.48)
		for i in range(1,sections.size()):
			var a: Vector4 = sections[i-1]
			var b: Vector4 = sections[i]
			var v := Vector3(s*.033,.046,0)
			var left := Vector3(s*a.y,a.z,a.x)
			var right := Vector3(s*b.y,b.z,b.x)
			var low_a := Vector3(s*a.w,a.z-a.y*.78,a.x)
			var low_b := Vector3(s*b.w,b.z-b.y*.78,b.x)
			var color: Color = [SATIN,SHELL,BLUE_STEEL,SATIN,ALLOY,BLUE_STEEL,CHARCOAL,SHELL,CHARCOAL,SATIN,ALLOY,RUST][i-1]
			_shell_panel(k,left,right,low_b,low_a,color,v)
			_shell_panel(k,left,right,Vector3(s*.008,b.z,b.x),Vector3(s*.008,a.z,a.x),color,Vector3.UP*.031)
			k.tube(left+v,right+v,.020,ALLOY,5)
			if i<8:
				var edge := low_a.lerp(left,.20)+v
				k.tube(edge,edge+v*.4,.039,BRASS,6)
				k.tube(left.lerp(right,.12)+v,left.lerp(right,.12)+v*1.32,.025,INK,6)
		k.beam(Vector3(s*.255,.89,3.94),Vector3(s*.135,.703,7.65),.044,.052,ALLOY)
		k.tube(Vector3(s*.57,.285,4.52),Vector3(s*.335,.29,7.86),.114,BASALT,8,.055)
		k.tube(Vector3(s*.54,.21,4.68),Vector3(s*.365,.25,7.14),.039,BRASS,6)
		k.extrude([Vector3(s*.405,.594,5.21),Vector3(s*.423,.236,5.34),Vector3(s*.41,.274,6.71),Vector3(s*.355,.514,6.59)],Vector3(s*.036,0,0),INK)
		for j in 8:
			k.beam(Vector3(s*(.513-.012*j),.29,5.29+.176*j),Vector3(s*(.466-.012*j),.578,5.49+.17*j),.058,.037,SATIN)
		for j in 3:
			k.tube(Vector3(s*(.328-j*.025),.58,6.02+j*.20),Vector3(s*(.328-j*.025),.58,6.086+j*.20),.099,BRASS,8)
		# Wing drive pods and pneumatic actuators.
		for i in range(4):
			var z: float = STATIONS[i]
			var center := Vector3(s*1.45,.72,z)
			k.coat(.74,.36)
			k.tube(center-Vector3.UP*.47,center-Vector3.UP*.24,.28,SATIN,12,.32)
			k.tube(center+Vector3.UP*.36,center+Vector3.UP*.39,.144,BASALT,12)
			k.tube(center+Vector3.UP*.398,center+Vector3.UP*.415,.072,ALLOY,6)
			k.rim(center+Vector3.UP*.316,Vector3.UP,.297,.031,INK,24)
			for bolt in 6:
				var ang := PI*bolt/3
				var p := center+Vector3(.267*cos(ang),.312,.267*sin(ang))
				k.tube(p,p+Vector3.UP*.024,.025,ALLOY,6)
			k.tube(center+Vector3(0,-.23,-.26),Vector3(s*.72,.69,z-.33),.084,BLACK_METAL,8)
			k.tube(center+Vector3(0,-.26,-.28),Vector3(s*.98,.63,z-.31),.054,BRASS,8)
			k.tube(center+Vector3(-s*.02,.166,.28),Vector3(s*.8,1.06,z+.38),.055,INK,8)
			k.tube(center+Vector3(-s*.19,.197,.29),Vector3(s*.8,1.06,z+.38),.042,SILVER,8)
			k.tube(Vector3(s*.82,1.12,z-.14),Vector3(s*.82,1.12,z+.16),.077,BRASS,8)
		_engine(k,s)
		_weapons(k,s)
		_nose(k,s)
		_tail(k,s)
	k.coat(.62,.47)
	k.box(Vector3(0,1.279,.18),Vector3(.835,.13,2.85),BASALT,Basis.IDENTITY,.158)
	k.box(Vector3(0,1.35,-.39),Vector3(.669,.058,1.42),INK,Basis.IDENTITY,.119)
	for i in range(12):
		var z := -1.0+.103*i
		k.box(Vector3(0,1.38,z),Vector3(.59,.061,.052),SATIN,Basis(Vector3.RIGHT,-.35))
	k.box(Vector3(0,1.371,.924),Vector3(.706,.077,.953),SHELL,Basis.IDENTITY,.14)
	k.coat(.12,.57)
	stencil(k,Vector3(0,1.417,.89),Vector3.RIGHT*.26,Vector3.FORWARD*.347,CREAM)
	k.coat(.65,.33)
	k.box(Vector3(0,1.245,2.11),Vector3(.57,.178,.69),CHARCOAL,Basis(Vector3.RIGHT,.115),.19)
	k.tube(Vector3(0,1.294,2.16),Vector3(0,1.537,2.23),.129,BASALT,10,.08)
	k.tube(Vector3(0,1.523,2.23),Vector3(0,2.31,2.53),.025,INK,6,.012)
	k.tube(Vector3(0,.45,8.49),Vector3(0,.47,9.01),.16,INK,10,.075)
	k.lamp(12)
	k.tube(Vector3(0,.47,9.01),Vector3(0,.47,9.1),.083,FLAME,10,.04)

const BLACK_METAL := Color("202529")

static func _engine(k: Kit, s: int) -> void:
	var a := Vector3(s*.84,.14,4.386)
	k.coat(.68,.32)
	for j in range(16):
		var v := TAU*(j/16.0+.032)
		var w := v+TAU*.058
		var u := Vector3(cos(v),sin(v),0)
		var b := Vector3(cos(w),sin(w),0)
		var p := a-Vector3.BACK*.641
		k.quad(p+u*.58,p+b*.58,a+b*.467,a+u*.467,BLUE_STEEL if j%2 else SATIN,u)
		k.quad(a+u*.469,a+b*.469,a+b*.387,a+u*.387,CHARCOAL,Vector3.BACK)
	k.rim(a+Vector3.BACK*.003,Vector3.BACK,.468,.017,BRASS,24)
	k.rim(a+Vector3.BACK*.014,Vector3.BACK,.36,.029,INK,24)
	k.lamp(8.)
	k.rim(a+Vector3.BACK*.017,Vector3.BACK,.382,.029,FLAME,24)
	k.rim(a+Vector3.BACK*.078,Vector3.BACK,.133,.035,CYAN,18)
	k.coat(.7,.41)
	k.tube(a+Vector3.BACK*.072,a+Vector3.BACK*.156,.083,CHARCOAL,12,.057)
	for j in range(3):
		var z := 2.48+j*.47
		k.tube(Vector3(s*.82,.04,z),Vector3(s*.82,.04,z+.31),.609,SATIN if j!=1 else BLUE_STEEL,14,.595)
	k.tube(Vector3(s*1.357,.27,2.24),Vector3(s*1.264,.26,3.89),.124,BASALT,8)
	k.tube(Vector3(s*1.42,.297,2.39),Vector3(s*1.345,.276,3.72),.054,BRASS,8)
	for j in range(9):
		k.box(Vector3(s*1.386,.063,2.5+.123*j),Vector3(.138,.371,.067),SATIN,Basis(Vector3.RIGHT,.4))

static func _weapons(k: Kit, s: int) -> void:
	k.coat(.68,.42)
	k.box(Vector3(s*1.31,-.47,-1.62),Vector3(1.074,.28,.85),BASALT,Basis.IDENTITY,.112)
	for i in 3:
		var center := Vector3(s*(1.19+.206*i),-.52,-2.49)
		k.tube(center,center+Vector3.FORWARD*.147,.098,SHELL,10,.037)
		k.lamp(2.1)
		k.tube(center+Vector3.FORWARD*.149,center+Vector3.FORWARD*.18,.033,FLAME,8,.02)
		k.coat(.65,.41)
	for i in range(5):
		k.box(Vector3(s*1.852,-.51,-1.44+.293*i),Vector3(.086,.273,.105),RUST if i==1 else SATIN,Basis(Vector3.RIGHT,.24))
	for j in 4:
		k.tube(Vector3(s*1.05,-.67,-3.7-j*.24),Vector3(s*1.05,-.67,-3.76-j*.24),.136,BLUE_STEEL,10)
	k.tube(Vector3(s*1.05,-.67,-4.91),Vector3(s*1.05,-.67,-4.952),.076,INK,10)

static func _nose(k: Kit, s: int) -> void:
	k.coat(.57,.436)
	var nose := Vector3(s*.39,-.249,-6.59)
	var cheek := Vector3(s*1.23,-.18,-4.01)
	var back := Vector3(s*1.385,-.164,-2.03)
	_shell_panel(k,nose,cheek,cheek+Vector3(-s*.09,-.52,.08),nose+Vector3(0,-.274,.16),SHELL,Vector3(s*.068,.03,-.03))
	_shell_panel(k,cheek,back,back+Vector3(-s*.09,-.511,.171),cheek+Vector3(-s*.09,-.51,.08),SATIN,Vector3(s*.08,.024,0))
	k.beam(nose+Vector3(0,.047,0),cheek+Vector3(0,.052,0),.135,.157,ALLOY)
	k.beam(cheek+Vector3(0,.025,0),back+Vector3(0,.025,0),.187,.146,ALLOY)
	for j in 8:
		var at := cheek.lerp(back,.09+j*.09)+Vector3(s*.078,-.243,0)
		k.beam(at-Vector3(0,.142,.025),at+Vector3(0,.143,.071),.041,.068,BASALT)
	k.tube(Vector3(s*.378,-.364,-6.43),Vector3(s*.389,-.37,-6.79),.161,BLACK_METAL,10,.103)
	k.lamp(4.5)
	k.tube(Vector3(s*.389,-.37,-6.794),Vector3(s*.389,-.37,-6.823),.083,CYAN,10)
	k.coat(.63,.31)
	k.tube(Vector3(s*.589,-.39,-6.19),Vector3(s*.611,-.381,-7.12),.034,BLUE_STEEL,6,.013)
	k.beam(Vector3(s*.29,.051,-6.28),Vector3(s*.564,1.151,-4.73),.058,.086,ALLOY)
	k.beam(Vector3(s*.557,1.15,-4.74),Vector3(s*.655,1.489,-3.21),.068,.076,ALLOY)
	k.beam(Vector3(s*.658,1.488,-3.21),Vector3(s*.666,1.426,-2.376),.076,.081,ALLOY)
	k.beam(Vector3(s*.66,1.407,-2.37),Vector3(s*.681,1.2,-1.63),.068,.09,ALLOY)
	k.tube(Vector3(s*1.32,.15,-2.38),Vector3(s*1.36,.53,-1.74),.084,BRASS,8)
	k.tube(Vector3(s*.98,-.638,-4.49),Vector3(s*.717,-.659,-5.48),.076,INK,8)
	k.lamp(2.6)
	k.tube(Vector3(s*.94,-.656,-4.63),Vector3(s*.753,-.67,-5.34),.041,CYAN,6)

static func _tail(k: Kit, s: int) -> void:
	k.coat(.53,.46)
	k.extrude([Vector3(s*.29,.352,6.04),Vector3(s*.39,.407,7.27),Vector3(s*1.269,1.87,8.13),Vector3(s*1.149,1.79,7.72)],Vector3(s*.077,-.024,0),SHELL,BLUE_STEEL)
	k.beam(Vector3(s*.39,.53,6.29),Vector3(s*1.13,1.792,7.734),.047,.067,BRASS)
	k.beam(Vector3(s*.967,1.356,7.366),Vector3(s*1.167,1.47,8.336),.104,.067,RUST)
	k.beam(Vector3(s*1.111,1.578,7.654),Vector3(s*1.267,1.625,8.5),.071,.078,CREAM)
	k.extrude([Vector3(s*1.9,.583,7.873),Vector3(s*1.932,.586,8.31),Vector3(s*2.23,.608,8.406),Vector3(s*2.19,.602,7.952)],Vector3.UP*.046,RUST)
	k.lamp(3.45)
	k.tube(Vector3(s*2.674,.599,8.25),Vector3(s*2.762,.609,8.45),.052,Color("ff3321") if s<0 else Color("4cfa9e"),7)
