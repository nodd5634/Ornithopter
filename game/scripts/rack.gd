extends RefCounted
## Single source of truth for the equipment screen, geometry, ballistic origins
## and vehicle mass. Slot numbers stay stable across saved configurations.
const Flight=preload("res://scripts/flight.gd")
enum { GUN, ROCKET, HUNTER, LANCE, BOMB, SHELL, FLARE }
enum Bay { CLOSED, OPENING, OPEN, READY, LAUNCHING, CLOSING, JAMMED, DAMAGED }
const EMPTY:=-1
const NAMES:=["기관포","직사 미사일","유도 미사일","레이저","자유낙하 폭탄","고폭탄","플레어"]
const SHORT:=["K-22","R-6","N-4","LUX","B-12","HE-3","FLR"]
const BAY_NAMES:=["닫힘","개방 중","열림","발사 대기","방출","폐쇄 중","걸림","작동 불가"]
const MASS:=[61.,178.,212.,129.,246.,154.,29.]
const PAYLOAD:=[750,26,14,0,6,12,8]
const RELOAD:=[.077,.49,1.38,.083,.83,.68,1.2]
const DAMAGE:=[11.,84.,106.,9.6,145.,91.,0.]
const CUES:=["gun","launch","hunter","laser","drop","lob","flare"]
const DEFAULT:=[GUN,GUN,ROCKET,LANCE,HUNTER,BOMB,FLARE]
const NODES:=["좌측 기수","우측 기수","좌측 파일런","우측 파일런","좌측 무장실","우측 무장실","꼬리 방어대"]
const CODES:=["N1","N2","P1","P2","B1","B2","D1"]
const FITS:=[[GUN,LANCE],[GUN,LANCE],[ROCKET,HUNTER,LANCE,SHELL],[ROCKET,HUNTER,LANCE,SHELL],[HUNTER,BOMB,SHELL],[HUNTER,BOMB,SHELL],[FLARE]]
const LIMITS:=[140,140,220,220,260,260,45]
const PARTS:=[Flight.Part.GUN,Flight.Part.GUN,Flight.Part.LEFT,Flight.Part.RIGHT,Flight.Part.BAY,Flight.Part.BAY,Flight.Part.POWER]
const POINTS:=[Vector3(-1.05,-.67,-3.29),Vector3(1.05,-.67,-3.29),Vector3(-1.58,-.59,-1.31),Vector3(1.58,-.59,-1.31),Vector3(-.354,-.94,-.43),Vector3(.354,-.94,-.43),Vector3(0.,-.13,5.43)]
const EXTRA_DRAG:=[.009,.009,.032,.032,0.,0.,.003]
const BAY_START:=4
const BAY_END:=5

var mounted:=DEFAULT.duplicate()
var bay:=Bay.CLOSED
var aperture:=0.
var timer:=0.
var pending:=-1
var last:=-1
var selected:=-1
var gun_type:=0
var revision:=0
var payload_mass:=0.

static func internal(slot:int) -> bool:
	return slot==BAY_START or slot==BAY_END

static func fits(slot:int,kind:int) -> bool:
	return slot in range(NODES.size()) and (kind==EMPTY or (kind in FITS[slot] and MASS[kind]<=LIMITS[slot]))

static func label(kind:int) -> String:
	return "비어 있음" if kind<0 else NAMES[kind]

func restore(setup:Array, f:Flight) -> void:
	if setup.size()==mounted.size():
		for i in setup.size():
			if setup[i] is int and fits(i,setup[i]):
				mounted[i]=setup[i]
	weigh(f)

func fit(slot:int,kind:int,f:Flight) -> bool:
	if not fits(slot,kind) or not f.on_ground:
		return false
	mounted[slot]=kind
	reset_bay()
	weigh(f)
	return true

func weigh(f:Flight) -> void:
	var first:=Vector3.ZERO
	var second:=Vector3.ZERO
	var drag:=0.
	payload_mass=0.
	for i in mounted.size():
		var kind:int=mounted[i]
		if kind==EMPTY: continue
		var mass:float=MASS[kind]
		var r:Vector3=POINTS[i]
		payload_mass+=mass
		first+=r*mass
		second+=(Vector3.ONE*r.length_squared()-r*r)*mass
		drag+=EXTRA_DRAG[i]
	f.set_payload(payload_mass,first,second,drag)
	revision+=1

func supplied(i:int,f:Flight) -> bool:
	if i<0 or i>=mounted.size() or mounted[i]==EMPTY: return false
	var part:int=PARTS[i]
	return f.parts[part]>(.31 if internal(i) else .07) and f.parts[Flight.Part.POWER]>.01

func locate(kind:int, f:Flight) -> int:
	if kind==EMPTY: return -1
	for k in mounted.size():
		var idx:=(last+1+k)%mounted.size()
		if mounted[idx]==kind and supplied(idx,f):
			return idx
	return -1

func candidates(exclude:int) -> Array:
	var list:=[]
	for kind in [HUNTER,ROCKET,LANCE,BOMB,SHELL,GUN]:
		if kind!=exclude and kind in mounted:
			list.append(kind)
	return list

func reset_bay() -> void:
	pending=-1
	bay=Bay.CLOSED
	aperture=0.
	timer=0.

func request(i:int,f:Flight) -> bool:
	if not supplied(i,f) or not internal(i) or pending>=0 or f.on_ground or f.height<2.:
		return false
	if bay in [Bay.JAMMED,Bay.DAMAGED]: return false
	pending=i
	if bay==Bay.CLOSED or bay==Bay.CLOSING:
		bay=Bay.OPENING
	return true

func tick(dt:float,f:Flight) -> int:
	var health:=f.parts[Flight.Part.BAY]
	if health<=.31:
		bay=Bay.DAMAGED if health<.08 else Bay.JAMMED
		pending=-1
		return -1
	if bay in [Bay.DAMAGED,Bay.JAMMED]:
		bay=Bay.CLOSING
	if f.on_ground or f.height<2.:
		pending=-1
		if aperture>0. or bay!=Bay.CLOSED: bay=Bay.CLOSING
	timer=maxf(0.,timer-dt)
	match bay:
		Bay.OPENING:
			aperture=move_toward(aperture,1.,dt*2.55*health)
			if aperture>=1.:
				bay=Bay.OPEN
				timer=.061
		Bay.OPEN:
			if timer<=0.:
				bay=Bay.READY
				timer=.45
		Bay.READY:
			if pending>=0:
				var slot:=pending
				pending=-1
				if aperture>=.99 and supplied(slot,f): return slot
			if timer<=0.: bay=Bay.CLOSING
		Bay.LAUNCHING:
			if timer<=0.:
				bay=Bay.READY
				timer=.44
		Bay.CLOSING:
			aperture=move_toward(aperture,0.,dt*1.85*health)
			if aperture<=0.: bay=Bay.CLOSED
	return -1

func launch(slot:int) -> void:
	last=slot
	if internal(slot):
		bay=Bay.LAUNCHING
		timer=.19

func mount(i:int) -> Vector3:
	var p:Vector3=POINTS[i]
	if internal(i):
		p.y-=smoothstep(.35,1.,aperture)*.72
	return p

func exit_offset(i:int) -> Vector3:
	if i==6: return Vector3(0.,-.13,.66)
	if i<2: return Vector3.FORWARD*(1.662 if mounted[i]==GUN else 1.41)
	if mounted[i]==BOMB: return Vector3.DOWN*.19
	return Vector3.FORWARD*(1.32 if internal(i) else 1.47)

func socket(i:int) -> Transform3D:
	var axis:=Basis.IDENTITY
	if mounted[i]==BOMB: axis=Basis(Vector3.RIGHT,-PI*.5)
	if i==6: axis=Basis(Vector3.RIGHT,PI+.31)
	return Transform3D(axis,mount(i)+exit_offset(i))

func world_socket(i:int,f:Flight) -> Transform3D:
	return Transform3D(f.axes,f.pos)*socket(i)
