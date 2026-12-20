extends RefCounted
## The outside shells are fixed to the fuselage. A complete yoke, two pitch
## bearings and one eccentric live in each of the four moving assemblies.
const Kit = preload("res://scripts/fabricator.gd")
const Drive = preload("res://scripts/wing_drive.gd")
const OIL := Color("191f22")
const DARK := Color("30373a")
const STEEL := Color("596367")
const SHELL := Color("827e70")
const CUT := Color("c1bb9f")
const GOLD := Color("af7843")
const ORANGE := Color("d76625")
const LAMP := Color("ffd197")

static func shoulders(k: Kit, s: int) -> void:
	var base := Vector3(s*1.59,Drive.ROOT_Y,.02)
	k.coat(.63,.36)
	k.tube(base-Vector3.BACK*1.83,base+Vector3.BACK*1.83,.436,OIL,18)
	# Longitudinal transfer case with individual cooling fins, collars and
	# insulated hydraulic lines visible in both the front and aft three-quarter.
	for j in 15:
		var p := base+Vector3.BACK*(j-7)*.106
		k.tube(p,p+Vector3.BACK*.052,.496 if j%4 else .532,STEEL if j%4 else SHELL,16)
	for h: float in [-1.,1.]:
		var p := base+Vector3.BACK*h*1.33
		var z := Vector3.BACK*h
		k.tube(p-z*.59,p+z*.43,.54,DARK,16,.59)
		k.tube(p+z*.435,p+z*.48,.605,CUT,20,.55)
		k.tube(p+z*.48,p+z*.53,.544,GOLD,20)
		k.tube(p+z*.53,p+z*.635,.496,OIL,20,.439)
		k.tube(p+z*.64,p+z*.65,.374,STEEL,16)
		k.rim(p+z*.66,z,.353,.093,DARK,16)
		k.tube(p+z*.66,p+z*.72,.209,OIL,8,.168)
		k.rim(p+z*.728,z,.144,.033,GOLD,16)
		for n in 8:
			var a := (float(n)+.5)*TAU/8.
			var v := Vector3(cos(a),sin(a),0)
			k.tube(p+v*.404+z*.622,p+v*.404+z*.656,.032,CUT,6)
		k.beam(p+Vector3(-s*.63,.395,.0),p+Vector3(s*.217,.345,.0),.52,.25,SHELL)
		var anchor := Drive.mount((0 if s<0 else 2)+(0 if h<0 else 1))
		var axis := Vector3.RIGHT*s
		k.tube(anchor-axis*.66,anchor+axis*.042,.457,STEEL,16,.412)
		k.tube(anchor-axis*.21,anchor-axis*.025,.445,OIL,16)
		k.tube(anchor-axis*.13,anchor-axis*.059,.457,GOLD,16)
		for layer: float in [-1.,1.]:
			var a := p+Vector3(-s*.66,.44*layer,-.51*h)
			var b := anchor+Vector3(-s*.095,.284*layer,-.16*h)
			k.tube(a,b,.106,DARK,8,.081)
			k.tube(a.lerp(b,.38),a.lerp(b,.71),.113,CUT,9,.108)
			k.tube(a.lerp(b,.72),a.lerp(b,.81),.113,GOLD,9)
		for n in 3:
			var a := base+Vector3(s*(.05+.089*n),.562,-.945*h)
			var b := a+Vector3(.0,.0,1.735*h)
			k.tube(a,b,.045,GOLD if n==1 else OIL,6)
			k.tube(b,p+Vector3(.0,.38,-.313*h),.044,DARK,6)
	k.coat(.62,.39)

static func rocker(s: float) -> Kit:
	var k := Kit.new()
	var axis := Vector3.RIGHT*s
	k.coat(.69,.33)
	k.tube(axis*-.061,axis*.286,.425,DARK,16,.365)
	k.rim(axis*.29,axis,.359,.05,STEEL,20)
	k.rim(axis*.297,axis,.318,.033,CUT,20)
	for layer: float in [-1.,1.]:
		var p := Vector3(s*.32,layer*Drive.GAP,0)
		for z: float in [-1.,1.]:
			var a := Vector3(.0,layer*.078,z*.313)
			var b := p+Vector3(-s*.046,0,z*.189)
			k.beam(a,b,.125,.186,STEEL,Vector3.RIGHT)
			k.tube(a,b,.075,DARK,8)
			k.tube(a.lerp(b,.28),a.lerp(b,.74),.091,GOLD,8,.086)
			k.tube(b-Vector3.BACK*.063,b+Vector3.BACK*.063,.119,CUT,10)
		var box := p-Vector3(s*.182,0,0)
		k.box(box,Vector3(.418,.39,.532),DARK,Basis.IDENTITY,.083)
		k.tube(p-Vector3.BACK*.307,p+Vector3.BACK*.307,.226,STEEL,12)
		for z: float in [-1.,1.]:
			var v := Vector3.BACK*z
			k.tube(p+v*.307,p+v*.339,.18,OIL,12)
			k.tube(p+v*.338,p+v*.369,.12,GOLD,8,.095)
			k.tube(p+v*.367,p+v*.382,.056,CUT,6)
		k.box(p+Vector3(-s*.116,layer*.207,0),Vector3(.233,.056,.32),SHELL,Basis.IDENTITY,.04)
		k.box(p+Vector3(-s*.116,layer*.239,0),Vector3(.087,.011,.32),ORANGE)
	return k

static func cam_disk(s: float) -> Kit:
	var k := Kit.new()
	var axis := Vector3.RIGHT*s
	k.coat(.8,.29)
	k.tube(axis*.289,axis*.361,.275,OIL,20,.25)
	k.rim(axis*.362,axis,.239,.078,GOLD,18,.19,5.03)
	k.tube(axis*.352,axis*.425,.099,CUT,8,.067)
	k.tube(axis*.342+Vector3.UP*.173,axis*.414+Vector3.UP*.173,.056,STEEL,7)
	k.lamp(2.05)
	k.rim(axis*.368,axis,.241,.063,LAMP,4,5.1,5.87)
	return k
