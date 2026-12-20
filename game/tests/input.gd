extends SceneTree

const Profile = preload("res://scripts/profile.gd")
const Controls = preload("res://scripts/controls.gd")
const Rig = preload("res://scripts/rig.gd")
const Command = preload("res://scripts/command.gd")
var count := 0
var failed := 0

func verify(label: String, ok: bool) -> void:
	count+=1
	if not ok:
		failed+=1
	print("PASS " if ok else "FAIL ",label)

func _initialize() -> void:
	var p := Profile.new()
	var u := Controls.new()
	var cam := Rig.new()
	var c := Command.new()
	var filename := "user://test_controls.cfg"
	p.path=filename
	var read_only := "--read" in OS.get_cmdline_user_args()
	if read_only:
		p.read()
		verify("persisted game restart",p.options.scale==87 and p.options.invert==true and p.bindings.wings==KEY_G and p.bindings.gear==KEY_F)
	else:
		for key in Profile.KEYS:
			verify("default "+key,p.valid_key(Profile.KEYS[key]))
		p.options.invert=true
		p.options.scale=87
		verify("swap",p.bind("wings",KEY_G) and p.bindings.gear==KEY_F)
		verify("escape reserved",not p.bind("reverse",KEY_ESCAPE))
		verify("save",p.write())
		verify("replace save",p.write())
	u.init(p,cam)
	u.simulated=true
	var dt := 1./120.
	var e := InputEventKey.new()
	e.physical_keycode=KEY_G
	e.pressed=true
	verify("physical remapping",u.receive(e)=="wings")
	verify("no repeat",u.receive(e)=="")
	e.pressed=false
	u.receive(e)
	var left := InputEventMouseButton.new()
	left.button_index=MOUSE_BUTTON_LEFT
	left.pressed=true
	u.receive(left)
	u.sample(c,dt)
	verify("mouse fire",c.primary)
	left.pressed=false
	u.receive(left)
	var m := InputEventMouseMotion.new()
	m.relative=Vector2(81,39)
	u.receive(m)
	u.sample(c,dt)
	verify("mouse and inversion",not c.primary and c.yaw>0 and c.pitch>0 and c.steady)
	u.reset()
	u.virtual_axes=PackedFloat32Array([.04,.09,-.09,0,.015,.009])
	u.sample(c,dt)
	verify("stick dead zone",c.strafe==0 and c.drive==0 and c.yaw==0 and c.climb==0)
	u.virtual_axes=PackedFloat32Array([.41,-.73,-.55,-.41,.08,.79])
	u.sample(c,dt)
	verify("stick signed analog",c.pitch>0 and c.yaw<0 and c.drive>.25 and c.drive<1 and c.strafe>0)
	verify("differential trigger",absf(c.climb-.71)<.001)
	var button := InputEventJoypadButton.new()
	for k in Controls.PAD_BUTTONS:
		button.button_index=k
		button.pressed=true
		verify("button %s"%k,u.receive(button)==Controls.PAD_BUTTONS[k])
		button.pressed=false
		u.receive(button)
	print("CONTROLS %d/%d"%[count-failed,count])
	cam.free()
	quit(1 if failed else 0)
