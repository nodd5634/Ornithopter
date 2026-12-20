extends Node

const Planet = preload("res://scripts/planet.gd")
const Flight = preload("res://scripts/flight.gd")
const Command = preload("res://scripts/command.gd")
const Landscape = preload("res://scripts/landscape.gd")
const Airframe = preload("res://scripts/airframe.gd")

var world := Planet.new()
var craft := Flight.new()
var c := Command.new()
var landscape := Landscape.new()
var cam := Camera3D.new()
var model := Airframe.new()
var aim := Vector2.ZERO
var cam_yaw := 0.0
var flags := OS.get_cmdline_user_args()
var shots := ""
var frames := 0

func _ready() -> void:
	if flags.has("--shot"):
		shots = flags[flags.find("--shot")+1]
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	add_child(landscape)
	landscape.create(world)
	add_child(model)
	model.build(landscape.grain)
	craft.start(world,world.site_pos(0),117.)
	cam.near = .15
	cam.far = 22000.
	cam.fov = 60.
	add_child(cam)
	cam.current = true
	if shots=="":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	print("GPU ",RenderingServer.get_video_adapter_name()," | ",get_viewport().size," | joypads ",Input.get_connected_joypads())

func _input(e: InputEvent) -> void:
	if shots!="":
		return
	if e is InputEventMouseMotion:
		aim += e.relative*.031
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_ESCAPE: get_tree().quit()
			KEY_F: craft.toggle_fold()
			KEY_G: craft.gear_target = not craft.gear_target
			KEY_H: craft.toggle_hover()
			KEY_M: craft.set_manual(not craft.manual)
			KEY_B: craft.toggle_partial()
			KEY_V: cam_yaw = wrapf(cam_yaw+PI/4,-PI,PI)

func key(k: Key) -> float:
	return float(Input.is_physical_key_pressed(k))

func _physics_process(dt: float) -> void:
	if shots=="":
		c.climb = key(KEY_SPACE)-key(KEY_CTRL)
		c.drive = key(KEY_W)-key(KEY_S)
		c.strafe = key(KEY_D)-key(KEY_A)
		c.boost = Input.is_key_pressed(KEY_SHIFT)
		c.brake = key(KEY_Z)>0.
		c.pitch = clampf(key(KEY_UP)-key(KEY_DOWN)-aim.y,-1.,1.)
		c.yaw = clampf(key(KEY_E)-key(KEY_Q)+aim.x,-1.,1.)
		c.bank = key(KEY_RIGHT)-key(KEY_LEFT)
		aim *= exp(-dt*10.)
	elif flags.has("--fold"):
		craft.span=0
		craft.wing_target=0
	craft.step(dt,c,world)

func _process(dt: float) -> void:
	model.animate(craft,dt)
	landscape.track(craft.pos)
	var angle := cam_yaw
	if flags.has("--front"):
		angle=2.45
	var offset := Basis(Vector3.UP,angle-craft.yaw)*Vector3(0,6,23)
	cam.look_at_from_position(craft.pos+offset, craft.pos+Vector3(0,1.8,0),Vector3.UP)
	frames += 1
	if shots!="" and frames==30:
		await RenderingServer.frame_post_draw
		var err := get_viewport().get_texture().get_image().save_png(shots)
		print("SCREEN ", err, " ", shots)
		get_tree().quit(err)
