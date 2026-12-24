extends SceneTree

## Uses real Main dispatch, (non-synthetic) scene nodes, rendered mounts and
## a disposable pilot profile. Run with --test, never the pilot's saved game.
const App=preload("res://scripts/main.gd")
const Session=preload("res://scripts/sortie.gd")
const Rack=preload("res://scripts/rack.gd")
const Menu=preload("res://scripts/menu.gd")
var app:App
var total:=0
var failed:=0

func check(ok:bool,title:String,value:Variant=null) -> void:
	total+=1
	if not ok: failed+=1
	print("PASS " if ok else "FAIL ",title," | ",value)

func key(code:Key) -> void:
	var ev:=InputEventKey.new()
	ev.physical_keycode=code
	ev.pressed=true
	app.handle_event(ev)
	ev.pressed=false
	app.handle_event(ev)

func _initialize() -> void:
	if "--test" not in OS.get_cmdline_user_args():
		quit(2)
		return
	call_deferred("run")

func run() -> void:
	app=App.new()
	root.add_child(app)
	app.start_session(Session.FREE,0,0.)
	var s:=app.run
	for i in 190:
		s.tick(1./120.)
	key(KEY_ENTER)
	check(app.inspection.visible and app.inspection.stores and app.suspended,"stable landing opens hangar")
	key(KEY_DOWN)
	key(KEY_DOWN)
	key(KEY_DELETE)
	check(app.inspection.craft.payload.pieces[2]==null and s.battle.rack.mounted[2]==-1,"removal changes model")
	key(KEY_RIGHT)
	key(KEY_RIGHT)
	check(app.inspection.craft.payload.pieces[2]!=null and s.battle.rack.mounted[2]==Rack.HUNTER,"visible replacement and mass",s.f.mass)
	s.battle.ammo[Rack.HUNTER]=0
	app.inspection._refresh()
	var payload:=app.inspection.craft.payload
	check(payload.pieces[2].visible and not payload.projectiles[2].visible,"empty pylon retains rail only")
	key(KEY_L)
	check(payload.projectiles[2].visible and s.battle.ammo[Rack.HUNTER]==28,"supply restores visible rounds on both racks")
	key(KEY_ENTER)
	check(app.profile.loadout[2]==Rack.HUNTER,"equipment saved in profile")
	s.f.damage_wing(0,1.)
	s.f.damage_wing(3,1.)
	key(KEY_TAB)
	key(KEY_ENTER)
	check(not s.f.wings.blades[0].broken and s.f.wings.blades[3].broken,"repair selected")
	key(KEY_R)
	key(KEY_ESCAPE)
	check(not app.inspection.visible and not app.suspended and s.f.broken_count==0,"repair all and resume")
	s.f.damage_part(s.f.Part.TAIL,.75)
	check(s.service("repair",8+s.f.Part.TAIL) and s.f.parts[s.f.Part.TAIL]==1.,"tail repair uses unified hangar part list")
	app.start_session(Session.FREE,0,4.)
	s.f.damage_part(s.f.Part.GEAR,1.)
	s.c.climb=-1.
	for i in 480: s.tick(1./120.)
	key(KEY_ENTER)
	for i in 320: s.tick(1./120.)
	app.model.animate(s.f,1./60.)
	check(not app.suspended and app.model.jacks.visible and app.model.jacks.heads.size()==2 and s.f.gear>0.,
		"Enter starts a live two-sided lift",s.f.gear)
	for i in 530: s.tick(1./120.)
	app.model.animate(s.f,1./60.)
	key(KEY_ENTER)
	check(app.suspended and app.inspection.visible and not app.model.jacks.visible,"after lift Enter opens workshop")
	key(KEY_R)
	key(KEY_ESCAPE)
	key(KEY_Y)
	check(s.f.engine_running and not s.f.jammed() and not app.suspended,"repair and restart after belly landing")
	app.start_session(Session.LAB)
	key(KEY_TAB)
	key(KEY_2)
	key(KEY_LEFT)
	check(s.f.wings.blades[0].hinge==.75 and app.inspection.visible,"edit specific hinge")
	key(KEY_1)
	key(KEY_DELETE)
	key(KEY_SPACE)
	check(s.f.wings.blades[0].broken and not app.suspended,"launch damaged flight")
	key(KEY_F6)
	key(KEY_5)
	key(KEY_DELETE)
	check(app.telemetry.visible and s.f.wings.blades[4].broken,"telemetry injection")
	key(KEY_INSERT)
	check(s.f.wings.blades[4].hinge==0.,"live telemetry bearing fault")
	key(KEY_F8)
	key(KEY_PAGEUP)
	check(s.f.broken_count==0 and s.f.height>700.,"repair & altitude")
	key(KEY_F6)
	key(KEY_B)
	check(not s.f.aid_damp,"attitude command")
	key(KEY_J)
	for i in 33: s.tick(1./120.)
	check(s.battle.shield,"shield latch via J")
	key(KEY_M)
	check(app.suspended and app.menu.state==Menu.MAP,"map via M")
	key(KEY_ESCAPE)
	key(KEY_ESCAPE)
	check(app.suspended and app.menu.state==Menu.BREAK,"pause via Escape")
	key(KEY_ESCAPE)
	s.f.orient(Basis(Vector3.UP,.57)*Basis(Vector3.FORWARD,.91))
	var model:=app.model
	var rack:=s.battle.rack
	rack.aperture=1.
	model.animate(s.f,0.)
	model.payload.sync(rack)
	for i in 7:
		var actual:=model.payload.sockets[i].global_transform
		var expected:=rack.world_socket(i,s.f)
		check(actual.origin.distance_to(expected.origin)<.001 and actual.basis.z.dot(expected.basis.z)>.9999,"visual to simulation "+Rack.CODES[i],actual.origin)
	for i in 15:
		app.start_session(Session.LAB)
		app.run.f.hurt(110.,"test")
		app._result_sequence(2.)
		if not app.suspended: break
	check(app.suspended and app.menu.state==Menu.RESULT,"15 destruction/restart cycles")
	app.start_session(Session.FREE)
	check(app.run.f.health==100. and not app.suspended,"resume after restart")
	var home:=app.sites
	home.clock=0.
	home.animate(1./60.,16.,s.time,.95)
	var aligned:=home.socks.size()==8
	for cone in home.socks:
		var breeze:=s.world.wind(cone.position,s.time,.95)
		breeze.y=0.
		aligned=aligned and cone.basis.z.dot(breeze.normalized())>.999 and cone.get_instance_shader_parameter("tension")>.9
	check(aligned,"all eight windsocks point downwind")
	key(KEY_M)
	key(KEY_R)
	check(s.rescue.active and s.rescue.site==0 and not app.suspended,"M then R accepts a rescue")
	var carrier:=s.f
	# Stage a stationary hover for the mesh and dispatch checks. The long
	# simulation in rescue.gd flies the routes from the actual spawn points.
	s.f.pos=s.rescue.signal_point+Vector3.UP*16.
	s.f.hold_y=s.f.pos.y
	for i in 345: s.tick(1./120.)
	app.rescue_view.render(s)
	var view:=app.rescue_view
	check(view.visible and view.line.visible and view.grab.visible and view.capsule.visible and s.rescue.reel>.5,"live winch and capsule")
	var endpoint:=view.line.transform*Vector3.FORWARD
	check(endpoint.distance_to(view.grab.position)<.01 and view.drum.position.distance_to(s.rescue.hook(s.f))<.01,"cable joins mount and latch")
	key(KEY_M)
	key(KEY_SPACE)
	check(app.suspended and s.f==carrier and not app.menu.landing_available,"in-flight rescue cannot be skipped")
	key(KEY_R)
	app.rescue_view.render(s)
	check(not view.visible and not app.suspended and not s.rescue.active and is_zero_approx(s.f.cabin_mass),"cancel removes winch and partial payload")
	print("FLOW %d/%d"%[total-failed,total])
	app.close_game(1 if failed else 0)
