extends RefCounted

## Normalized, signed demands. Reused by real controls, flight lessons and replay.
var drive := 0.0
var strafe := 0.0
var climb := 0.0
var yaw := 0.0
var pitch := 0.0
var bank := 0.0
var boost := false
var acro := false
var brake := false
var steady := false
var primary := false
var secondary := false
var shield := false
var flare := false

func clear() -> void:
	drive = 0.0
	strafe = 0.0
	climb = 0.0
	yaw = 0.0
	pitch = 0.0
	bank = 0.0
	boost = false
	acro = false
	brake = false
	steady = false
	primary = false
	secondary = false
	shield = false
	flare = false
