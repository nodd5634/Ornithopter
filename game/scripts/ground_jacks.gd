extends Node3D

## A pair of low mobile ground lifts. The shoes track the pad and the heads
## track the hydraulic ram, independently of the landing legs.
const Kit = preload("res://scripts/fabricator.gd")
const Flight = preload("res://scripts/flight.gd")
const PAINT := Color("dd8126")
const IRON := Color("423f39")
const RUBBER := Color("191918")
const ROD := Color("c6bea7")
const SADDLES := [-1.86,1.16]
var carts: Array[Node3D] = []
var heads: Array[Node3D] = []
var pistons: Array[Node3D] = []

func _build(mat: Material) -> void:
	name="FieldLifts"
	for s: float in [-1.,1.]:
		var base := Kit.new()
		var arms := Kit.new()
		var ram := Kit.new()
		base.coat(.53,.62)
		base.box(Vector3(0,.185,-.35),Vector3(.61,.24,4.23),IRON,Basis.IDENTITY,.08)
		base.box(Vector3(0,.29,-.35),Vector3(.64,.14,4.04),PAINT,Basis.IDENTITY,.06)
		base.box(Vector3(.24*s,.48,-.25),Vector3(.39,.37,1.14),PAINT,Basis.IDENTITY,.05)
		for j in 5:
			base.box(Vector3(.44*s,.49,-.61+.18*j),Vector3(.027,.23,.084),RUBBER,Basis(Vector3.RIGHT,-.43))
		for z: float in SADDLES:
			base.tube(Vector3(0,.24,z),Vector3(0,.51,z),.23,IRON,12,.16)
			base.tube(Vector3(0,.43,z),Vector3(0,.53,z),.19,PAINT,12)
			for side: float in [-1.,1.]:
				var axle := Vector3(.34*side,.148,z)
				base.tube(axle-Vector3.RIGHT*.086,axle+Vector3.RIGHT*.086,.148,RUBBER,12)
				base.tube(axle-Vector3.RIGHT*.093,axle+Vector3.RIGHT*.093,.082,ROD,12)
			ram.coat(.83,.18)
			ram.tube(Vector3(0,0,z),Vector3(0,1,z),.11,ROD,12)
			arms.box(Vector3(-.82*s,0,z),Vector3(2.06,.19,.31),PAINT,Basis.IDENTITY,.042)
			arms.box(Vector3(-1.68*s,.123,z),Vector3(.43,.09,.43),RUBBER,Basis.IDENTITY,.03)
			arms.tube(Vector3(0,-.1,z),Vector3(0,.15,z),.15,IRON,10)
			arms.tube(Vector3(0,.14,z),Vector3(0,.17,z),.12,ROD,10)
			arms.beam(Vector3(0,-.12,z),Vector3(-1.38*s,-.064,z),.11,.14,IRON)
			for j in 3:
				arms.box(Vector3(-s*(.49+j*.22),.003,z),Vector3(.098,.17,.316),IRON,Basis(Vector3.BACK,-.44*s))
		base.lamp(3.4)
		for z in [-.67,.17]:
			base.box(Vector3(s*.24,.69,z),Vector3(.22,.055,.11),Color("ff8c30"))
		var cart := base.install(self,mat,"Cart")
		carts.append(cart)
		heads.append(arms.install(cart,mat,"Saddle"))
		pistons.append(ram.install(cart,mat,"Hydraulics"))

func update(f: Flight, mat: Material) -> void:
	visible=f.recovery!=Flight.Recovery.IDLE and f.on_ground and not f.dead
	if not visible:
		return
	if carts.is_empty():
		_build(mat)
	var lift := f.jack*Flight.STRUT
	position.y=-Flight.BELLY-Flight.STRUT*f.support()
	for i in carts.size():
		carts[i].position.x=(-1. if i==0 else 1.)*(2.61+2.4*(1.-smoothstep(0.,.12,f.jack)))
		heads[i].position.y=.56+lift
		pistons[i].position.y=.42
		pistons[i].scale.y=.14+lift
