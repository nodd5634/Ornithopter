extends SceneTree

const Menu=preload("res://scripts/menu.gd")
const Session=preload("res://scripts/sortie.gd")
const Profile=preload("res://scripts/profile.gd")
const Planet=preload("res://scripts/planet.gd")
var menu:=Menu.new()
var s:=Session.new()
var user:=Profile.new()
var total:=0
var failed:=0
var action:=""
var payload:=-1

func _initialize() -> void:
	call_deferred("_check")

func record(kind:String,number:int) -> void:
	action=kind
	payload=number

func check(ok:bool,why:String) -> void:
	total+=1
	failed+=0 if ok else 1
	print("PASS " if ok else "FAIL ",why)

func key(code:Key) -> void:
	var e:=InputEventKey.new()
	e.pressed=true
	e.physical_keycode=code
	menu.navigate(e)

func pad(code:JoyButton) -> void:
	var e:=InputEventJoypadButton.new()
	e.pressed=true
	e.button_index=code
	menu.navigate(e)

func select_home(index:int) -> void:
	action=""
	payload=-1
	menu.home_index=0
	menu.set_screen(Menu.HOME)
	for i in index:
		key(KEY_DOWN)
	key(KEY_ENTER)

func _check() -> void:
	user.path=""
	s.init(Planet.new(),user)
	s.begin(Session.ATTRACT)
	root.add_child(menu)
	menu.init(user,s)
	menu.request.connect(record)
	var routes:=[Session.FREE,Session.TRAINING,Session.SCHOOL,Session.COMBAT,Session.SURVIVAL,Session.CINEMA,Session.LAB]
	for i in routes.size():
		select_home(i)
		check(action=="start" and payload==routes[i],"menu %s"%Menu.HOME_LABELS[i])
	select_home(7)
	check(menu.state==Menu.SETUP,"settings")
	pad(JOY_BUTTON_RIGHT_SHOULDER)
	key(KEY_DOWN)
	key(KEY_DOWN)
	key(KEY_DOWN)
	key(KEY_DOWN) # The new assist preset precedes the original flight options.
	key(KEY_LEFT)
	check(menu.tab==1 and menu.pending_opts.bank_limit==67,"bank limit changes")
	key(KEY_DOWN)
	key(KEY_RIGHT)
	key(KEY_ESCAPE)
	check(not user.options.acro and user.options.bank_limit==67 and menu.state==Menu.HOME,"flight assists saved on exit")
	select_home(8)
	check(menu.state==Menu.GUIDE,"guide")
	menu._pick(menu.key_order.find("bank_l"))
	key(KEY_ENTER)
	key(KEY_LEFT)
	check(user.bindings.bank_l==KEY_LEFT and user.bindings.left==KEY_A,"keyboard swap in handbook")
	key(KEY_ESCAPE)
	select_home(9)
	check(menu.state==Menu.CONFIRM,"exit confirmation")
	pad(JOY_BUTTON_B)
	check(menu.state==Menu.HOME,"cancel exit")
	s.begin(Session.SCHOOL)
	menu.open_from_flight(Menu.GUIDE)
	key(KEY_F1)
	check(action=="resume","F1 resume")
	menu.set_screen(Menu.BREAK)
	key(KEY_ESCAPE)
	check(action=="resume","pause resume")
	menu.home_index=0
	menu.set_screen(Menu.HOME)
	pad(JOY_BUTTON_DPAD_DOWN)
	pad(JOY_BUTTON_DPAD_DOWN)
	pad(JOY_BUTTON_A)
	check(action=="start" and payload==Session.SCHOOL,"pad reaches school")
	s.begin(Session.FREE)
	menu.set_screen(Menu.MAP)
	key(KEY_DOWN)
	key(KEY_R)
	check(action=="rescue" and payload==1,"map rescue follows selection")
	s.rescue.start(s,1)
	menu.set_screen(Menu.MAP)
	action=""
	key(KEY_SPACE)
	check(action=="" and not menu.landing_available and menu.focus==1,"contract requires real return flight")
	pad(JOY_BUTTON_RIGHT_SHOULDER)
	check(action=="rescue" and payload==1,"gamepad rescue command")
	action=""
	user.bindings.map=KEY_R
	key(KEY_F6)
	check(action=="rescue","alternate shortcut when R opens chart")
	user.bindings.map=KEY_M
	s.begin(Session.SURVIVAL)
	menu.set_screen(Menu.MAP)
	action=""
	key(KEY_R)
	check(action=="","no rescue interference in survival")
	menu.free()
	print("MENU %d/%d"%[total-failed,total])
	quit(1 if failed else 0)
