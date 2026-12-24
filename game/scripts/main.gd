extends Node
## Root. Fixed-rate simulation, render-only presentation, independent menu state.
const Planet = preload("res://scripts/planet.gd")
const Flight = preload("res://scripts/flight.gd")
const Landscape = preload("res://scripts/landscape.gd")
const Airframe = preload("res://scripts/airframe.gd")
const Rig = preload("res://scripts/rig.gd")
const Cockpit = preload("res://scripts/cockpit.gd")
const Sites = preload("res://scripts/sites.gd")
const Rocks = preload("res://scripts/rocks.gd")
const Profile = preload("res://scripts/profile.gd")
const Controls = preload("res://scripts/controls.gd")
const Session = preload("res://scripts/sortie.gd")
const HUD = preload("res://scripts/hud.gd")
const ConflictView = preload("res://scripts/conflict_view.gd")
const Wake = preload("res://scripts/wake.gd")
const Imprints=preload("res://scripts/imprints.gd")
const Plumes = preload("res://scripts/plumes.gd")
const Events = preload("res://scripts/world_events.gd")
const Soundscape = preload("res://scripts/soundscape.gd")
const Showcase = preload("res://scripts/showcase.gd")
const Menu = preload("res://scripts/menu.gd")

var profile := Profile.new()
var world := Planet.new()
var run := Session.new()
var controls := Controls.new()
var landscape := Landscape.new()
var cam := Rig.new()
var model := Airframe.new()
var cockpit := Cockpit.new()
var sites := Sites.new()
var rocks := Rocks.new()
var layer := CanvasLayer.new()
var hud := HUD.new()
var combat_view := ConflictView.new()
var fx := Plumes.new()
var imprints:=Imprints.new()
var wake := Wake.new()
var scenery := Events.new()
var rescue_view:=preload("res://scripts/rescue_view.gd").new()
var sound := Soundscape.new()
var showcase := Showcase.new()
var menu := Menu.new()
const Inspection=preload("res://scripts/inspection.gd")
var inspection:=Inspection.new()
const Telemetry=preload("res://scripts/telemetry.gd")
var telemetry:=Telemetry.new()
var flags := OS.get_cmdline_user_args()
var shots := ""
var frames := 0
var automated := false
var suspended := false
var last_quality := -1
var saved_distance := 0
var closing := false
var result_delay := 0.
var opening_page := ""
const Trial = preload("res://tests/flight_run.gd")
var trial: Trial

func arg(flag: String, fallback: String) -> String:
	if flags.has(flag) and flags.find(flag)+1 < flags.size():
		return flags[flags.find(flag)+1]
	return fallback

func _ready() -> void:
	get_tree().auto_accept_quit=false
	shots=arg("--shot","")
	automated=shots!="" or flags.has("--test")
	if automated:
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
		if flags.has("--render-size"):
			var dims := arg("--render-size","2560x1440").split("x")
			render_size(Vector2i(int(dims[0]),int(dims[1])))
		profile.path=""
		profile.options.preset=clampi(int(arg("--preset","2")),0,3)
		profile.options.scale=clampi(int(arg("--scale","100")),55,125)
		profile.options.display_fps=flags.has("--stats")
	else:
		profile.read()
	add_child(landscape)
	landscape.create(world)
	add_child(model)
	model.build(landscape.grain)
	model.add_child(cockpit)
	cockpit.create(model.metal)
	add_child(sites)
	sites.create(world,landscape.grain)
	add_child(rocks)
	rocks.init(world,landscape.grain)
	add_child(combat_view)
	combat_view.create(model.metal)
	add_child(fx)
	fx.create(world,landscape.grain)
	add_child(wake)
	wake.create(landscape.grain)
	add_child(scenery)
	scenery.create(landscape.grain,landscape.material,model.metal)
	add_child(rescue_view)
	rescue_view.create(model.metal)
	add_child(sound)
	sound.create(profile)
	add_child(cam)
	add_child(layer)
	layer.add_child(hud)
	layer.add_child(telemetry)
	telemetry.init(run,cam)
	layer.add_child(inspection)
	layer.add_child(menu)
	inspection.init(run,landscape.grain)
	inspection.dismiss.connect(_resume)
	inspection.feedback.connect(_menu_sound)
	run.init(world,profile)
	hud.init(run,cam)
	menu.init(profile,run)
	menu.request.connect(_menu_action)
	menu.effect.connect(_menu_sound)
	controls.init(profile,cam)
	Input.joy_connection_changed.connect(_device)
	apply_options(true)
	var starting_mode:=clampi(int(arg("--mode","0" if automated else "5")),0,Session.LAB)
	start_session(starting_mode,clampi(int(arg("--site","0")),0,7),0. if flags.has("--pad") else float(arg("--alt","-1")))
	if automated:
		opening_page=arg("--page","")
		if flags.has("--route") or flags.has("--measure"):
			trial=Trial.new()
			trial.setup(run,arg("--route",""),float(arg("--measure","0")))
			if trial.route=="school":
				controls.simulated=true
		if flags.has("--cap"):
			Engine.max_fps=int(arg("--cap","0"))
	if automated:
		print("READY ",Time.get_ticks_msec()," ms")
	print("GPU ",RenderingServer.get_video_adapter_name()," | ",get_viewport().size," | joypads ",Input.get_connected_joypads())

func render_size(size: Vector2i) -> void:
	var root := get_window()
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
	root.content_scale_size=size

func _device(_id: int,_connected: bool) -> void:
	controls.reset()
	controls.update_devices()

func start_session(mode: int, site := 0, height := -1.) -> void:
	if run.active:
		flush_record()
	suspended=false
	inspection.visible=false
	telemetry.visible=automated and flags.has("--telemetry")
	model.visible=true
	result_delay=0.
	menu.help_return=false
	menu.settings_return=false
	menu.set_screen(Menu.OFF)
	hud.visible=true
	controls.reset()
	combat_view.clear_all()
	fx.reset()
	wake.reset()
	imprints.reset()
	sound.silence()
	run.begin(mode,site,height)
	controls.practice=mode==Session.SCHOOL
	saved_distance=0
	cam.switch_to(Rig.FILM if mode==Session.CINEMA else Rig.CHASE)
	if automated:
		cam.switch_to(int(arg("--camera",str(cam.mode))))
		run.hour=float(arg("--hour",str(run.hour)))
		run.storm=float(arg("--storm","0"))
		if flags.has("--storm"):
			run.weather_mode=2 if run.storm>.5 else 1
		run.hud=run.hud and not flags.has("--clean")
		if flags.has("--fold"):
			run.f.span=0.
			run.f.wing_target=0.
		if flags.has("--jam"):
			var id:=clampi(int(arg("--jam","0")),0,7)
			run.f.damage_wing(id,1.,1)
			run.f.wing_target=1.-run.f.span
		if flags.has("--damage"):
			for i in arg("--damage","4").split(","): run.f.damage_wing(clampi(int(i),0,7),1.)
		if flags.has("--nav"):
			run.show_nav=true
		if flags.has("--health"):
			run.f.health=clampf(float(arg("--health","100")),1.,100.)
		if flags.has("--parts"):
			for pair in arg("--parts","").split(",",false):
				var kv := pair.split(":")
				if kv.size()==2 and int(kv[0])>=0 and int(kv[0])<run.f.parts.size():
					var component:=clampi(int(kv[0]),0,Flight.PARTS.size()-1)
					run.f.damage_component(component,maxf(0.,run.f.component_health(component)-clampf(float(kv[1]),0.,1.)))
		if flags.has("--jack") and run.f.on_ground:
			run.f.damage_part(Session.Flight.Part.GEAR,1.)
			run.f.gear=0.
			run.f.pos.y-=Session.Flight.STRUT
			run.f.hold_y=run.f.pos.y
			run.request_service()
		if flags.has("--pos"):
			var position_arg := arg("--pos","0,0,0").split(",")
			run.f.pos=Vector3(float(position_arg[0]),float(position_arg[1]),float(position_arg[2]))
			run.f.hold_y=run.f.pos.y
		if flags.has("--agl"):
			run.f.pos.y=world.ground(run.f.pos)+float(arg("--agl","0"))
			run.f.hold_y=run.f.pos.y
		if flags.has("--heading"):
			run.f.orient(Basis(Vector3.UP,-deg_to_rad(float(arg("--heading","0.")))))
		if flags.has("--rescue") and run.rescue.start(run,clampi(int(arg("--rescue","0")),0,7)):
			if flags.has("--hoist"):
				run.f.pos=run.rescue.signal_point+Vector3.UP*float(arg("--hoist","17"))
				run.f.hold_y=run.f.pos.y
				run.f.height=run.f.pos.y-world.surface(run.f.pos)-Flight.BELLY
		if flags.has("--belly"):
			run.f.gear=0.
			run.f.gear_target=false
			run.f.damage_part(Flight.Part.GEAR,1.)
		if flags.has("--slide"):
			run.f.vel=run.f.forward*float(arg("--slide","13"))
		if flags.has("--orbit"):
			var angles:=arg("--orbit","0,40").split(",")
			if angles.size()==2: cam.orbit=Vector2(deg_to_rad(float(angles[0])),deg_to_rad(float(angles[1])))
		if flags.has("--worm") and run.worm:
			run.worm.wake(run,Vector3.INF,true)
			run.worm.clock=float(arg("--worm","0"))
	else:
		_set_capture(mode!=Session.ATTRACT)
	if mode==Session.ATTRACT:
		showcase.angle=float(arg("--angle",str(showcase.angle)))
		showcase.distance=float(arg("--distance",str(showcase.distance)))
		showcase.rise=float(arg("--rise",str(showcase.rise)))
		showcase.shift=float(arg("--shift",str(showcase.shift)))
		showcase.sun_time=float(arg("--hour",str(showcase.sun_time)))
		showcase.heading=float(arg("--orientation",str(showcase.heading)))
		showcase.bank=float(arg("--bank",str(showcase.bank)))
		showcase.begin(run,cam)
		if not flags.has("--clean"):
			menu.set_screen(Menu.HOME)
	rocks.track(run.f.pos,true)
	cam.reset=true
	if mode==Session.LAB and not automated:
		_inspect(false)

func apply_options(display:=false) -> void:
	var o := profile.options
	var view := get_viewport()
	var quality: int = o.preset
	if display and not automated:
		var target: Vector2i = Profile.RESOLUTIONS[o.resolution]
		if o.fullscreen:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			render_size(target)
		else:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			var res: Vector2i = target
			var area := DisplayServer.screen_get_usable_rect()
			var max_extent := area.size-Vector2i(24,64)
			var scale_factor := minf(1.,minf(float(max_extent.x)/res.x,float(max_extent.y)/res.y))
			res=Vector2i(Vector2(res)*scale_factor)
			DisplayServer.window_set_size(res)
			DisplayServer.window_set_position(area.position+(area.size-res)/2)
			if scale_factor<1.:
				render_size(target)
			else:
				get_window().content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if o.vsync else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=0 if automated else Profile.LIMITS[o.limit]
	view.scaling_3d_scale=o.scale*.01
	view.screen_space_aa=Viewport.SCREEN_SPACE_AA_SMAA if quality>=2 else Viewport.SCREEN_SPACE_AA_FXAA
	if last_quality!=quality:
		last_quality=quality
		view.msaa_3d=[Viewport.MSAA_DISABLED,Viewport.MSAA_DISABLED,Viewport.MSAA_2X,Viewport.MSAA_4X][quality]
		var env := landscape.env
		env.ssao_enabled=quality>=2
		env.ssao_radius=1.3
		env.ssao_intensity=1.28
		env.ssao_power=1.31
		env.glow_enabled=quality>0
		landscape.sun.directional_shadow_max_distance=[185.,352.,562.,836.][quality]
		landscape.sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if quality==0 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		RenderingServer.directional_shadow_atlas_set_size([1024,2048,4096,4096][quality],true)
		wake.enabled=quality>0
		rocks.set_quality(quality)
		fx.amount=[.45,.72,1.,1.28][quality]
		if quality<2 or landscape.quality<2:
			landscape._make_lods([64,96,128,128][quality])
		landscape.quality=quality
	landscape.env.tonemap_exposure=.96*o.brightness*.01
	model.blur=o.blur*.01
	cam.shake=o.shake*.01
	cam.chase_strength=o.follow_roll*.0075
	cam.inversion=-1. if o.invert else 1.
	cam.selected_fov=float(o.fov)
	hud.show_rate=o.display_fps
	sound.apply()

func flush_record() -> void:
	var now := floori(run.total_distance)
	profile.data.distance+=maxi(0,now-saved_distance)
	saved_distance=now
	if not profile.write():
		run.notify("설정 저장 실패  ·  "+error_string(profile.last_error))

func _input(e: InputEvent) -> void:
	if automated or not run.active:
		return
	handle_event(e)

func handle_event(e: InputEvent) -> void:
	if closing or not run.active:
		return
	if inspection.visible:
		inspection.handle(e)
		return
	if menu.state!=Menu.OFF:
		menu.navigate(e)
		return
	if run.f.dead or run.finished:
		return
	if telemetry.visible and telemetry.input(e): return
	var action := controls.receive(e)
	if action!="":
		dispatch(action)

func dispatch(action: String) -> void:
	match action:
		"pause":
			_pause(Menu.BREAK)
		"map":
			_pause(Menu.MAP)
		"help":
			_pause(Menu.GUIDE)
		"debug":
			telemetry.visible=not telemetry.visible
		"status": _inspect(false)
		"service":
			if run.request_service():
				_inspect(true)
		"retry":
			if run.mode==Session.LAB:
				start_session(Session.LAB,run.spawn)
			elif run.school:
				controls.reset()
				run.act(action)
				cam.reset=true
				fx.reset()
		"camera":
			cam.switch_to(cam.mode+1)
			run.notify("시점  ·  "+Rig.NAMES[cam.mode],1.44)
		"performance":
			hud.show_rate=not hud.show_rate
		_:run.act(action)

func _set_capture(enabled: bool) -> void:
	if not automated:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)
		Input.mouse_mode=Input.MOUSE_MODE_CAPTURED if enabled else Input.MOUSE_MODE_VISIBLE

func _inspect(base:bool,index:=0) -> void:
	suspended=true
	telemetry.visible=false
	controls.reset()
	run.c.clear()
	hud.visible=false
	_set_capture(false)
	inspection.show_panel(base,index)

func _pause(page: int) -> void:
	if run.mode==Session.ATTRACT or run.f.dead or run.finished:
		return
	suspended=true
	telemetry.visible=false
	hud.visible=false
	controls.reset()
	run.c.clear()
	_set_capture(false)
	if page==Menu.BREAK:
		menu.help_return=false
		menu.set_screen(Menu.BREAK)
	else:
		menu.open_from_flight(page)

func _resume() -> void:
	menu.set_screen(Menu.OFF)
	suspended=false
	hud.visible=true
	controls.reset()
	run.c.clear()
	_set_capture(true)

func _menu_sound(cue: String) -> void:
	sound.oneshot(cue)

func _menu_action(action: String, payload: int) -> void:
	match action:
		"start":start_session(payload)
		"restart":start_session(run.mode,run.spawn)
		"home":start_session(Session.ATTRACT)
		"resume":_resume()
		"exit":close_game()
		"mix":sound.apply()
		"save":flush_record()
		"settings":
			apply_options(payload==1)
			run.apply_assists()
			run.weather_mode=profile.options.storm
			if run.battle:
				run.battle.assisted=profile.options.assist_aim
			flush_record()
		"rescue":
			if run.mode!=Session.FREE: return
			if run.rescue.aboard:
				run.show_nav=false
				run.notify(Planet.NAMES[run.rescue.site]+" 착륙장으로 귀환",3.)
			elif run.rescue.active:
				run.rescue.cancel(run)
			else:
				run.rescue.start(run,payload)
			_resume()
		"nav":
			run.show_nav=payload>=0
			if payload>=0:
				run.nav=payload
				run.notify("항법 목표   "+Planet.NAMES[payload])
			else:
				run.notify("항법 목표 해제")
			_resume()
		"travel":
			if run.mode in [Session.FREE,Session.CINEMA] and not run.rescue.active:
				var saved_hour:=run.hour
				var saved_weather:=run.weather_mode
				var saved_wind:=run.storm
				start_session(run.mode,payload,0.)
				run.hour=saved_hour
				run.weather_mode=saved_weather
				run.storm=saved_wind
				run.notify(Planet.NAMES[payload]+"   ·   "+run.key("up")+" 상승",4.)

func _physics_process(dt: float) -> void:
	if suspended or not run.active or run.mode==Session.ATTRACT:
		return
	if not automated:
		controls.sample(run.c,dt)
	elif flags.has("--forward"):
		run.c.drive=1.
	if automated:
		if run.battle:
			if flags.has("--weapon"): run.battle.weapon=clampi(int(arg("--weapon","0")),0,5)
		run.c.primary=flags.has("--fire")
		run.c.shield=flags.has("--shield")
		run.c.secondary=flags.has("--aux")
		if flags.has("--flares") and run.time>.3 and run.time<.30833:
			run.act("flare")
	if trial:
		trial.pilot(run,controls,dt)
	var rescued:int=profile.data.rescues
	run.tick(dt)
	if rescued!=profile.data.rescues: flush_record()
	imprints.step(run.f,world,run.storm,dt)

func _result_sequence(dt: float) -> void:
	if result_delay==0.:
		controls.reset()
		hud.visible=false
		flush_record()
		if run.f.dead:
			model.visible=false
			cam.switch_to(Rig.CHASE)
		sound.oneshot("win" if run.victory else "lose")
	result_delay+=dt
	if result_delay>(.72 if run.victory else 1.82):
		menu.set_screen(Menu.RESULT)
		suspended=true
		_set_capture(false)

func _process(dt: float) -> void:
	if not run.active:
		return
	if not suspended:
		var f := run.f
		if run.finished or run.f.dead:
			_result_sequence(dt)
		if run.mode==Session.ATTRACT:
			showcase.step(run,cam,dt)
		model.animate(f,dt)
		model.payload.sync(run.battle.rack if run.battle else null)
		sites.animate(dt,run.hour,run.time,run.storm)
		landscape.track(f.pos)
		imprints.publish(landscape.material,f.pos)
		landscape.set_day(run.hour,run.storm)
		var wash := (1.-smoothstep(2.,32.,f.height))*clampf(f.lift_fraction,0.,1.)
		landscape.blow(f.wind,run.storm,f.pos,wash,dt)
		fx.relight(landscape.sun.global_basis.z,landscape.key(),landscape.fill()*(1.+.6*run.storm))
		model.tint("solar_dir",landscape.sun_vector)
		model.tint("solar_power",.18+.82*smoothstep(-.07,.21,landscape.sun_vector.y)*(1.-.76*run.storm))
		rocks.track(f.pos)
		if trial:
			trial.camera(cam)
		if run.mode!=Session.ATTRACT:
			cam.quake=run.worm.rumble if run.worm else 0.
			var hoist:=0.
			if run.rescue.active and not run.rescue.aboard:
				hoist=(1.-smoothstep(18.,65.,run.rescue.offset(f).length()))*(1.-smoothstep(24.,55.,run.rescue.altitude(f)))
			cam.follow(f,dt,world,run.storm,controls.pressed("look"),hoist)
		if run.battle:
			cockpit.panel.energy=run.battle.energy
			cockpit.panel.weapon=run.battle.SHORT[run.battle.weapon] if run.battle.weapon>=0 else "SAFE"
			cockpit.panel.remaining=run.battle.ammo_string()
		else:
			cockpit.panel.weapon="NAV"
			cockpit.panel.remaining="SAFE"
		cockpit.update(f,dt,cam.mode==Rig.PILOT)
		combat_view.render(run.battle,cam,cam.mode==Rig.PILOT)
		scenery.render(run)
		rescue_view.render(run)
		for e in run.event_queue:
			fx.consume(e,run,cam)
			sound.handle(e,run)
			controls.feel(e.kind,1./(1.+f.pos.distance_to(e.pos)*.012))
		fx.animate(run,cam,dt)
		wake.update(f,cam.position,dt,run.storm)
		run.event_queue.clear()
		if automated and (flags.has("--close") or flags.has("--front")):
			var angle := 2.45 if flags.has("--front") else 0.
			var offset := Basis(Vector3.UP,angle-f.yaw)*Vector3(0,6,23)
			if flags.has("--close"):
				offset = Basis(Vector3.UP,angle+.43-f.yaw)*Vector3(0,4,11)
			cam.look_at_from_position(f.pos+offset,f.pos+Vector3(0,1.8,0),Vector3.UP)
	if telemetry.visible and not suspended: telemetry.update(dt)
	hud.visible=not suspended and not telemetry.visible and not run.f.dead and not run.finished and menu.state==Menu.OFF
	hud.update(dt)
	sound.render(run,cam,dt,suspended,run.mode==Session.ATTRACT)
	frames+=1
	if trial and frames==26 and trial.measuring:
		var verified:=get_viewport().get_texture().get_size()
		print("RENDER TARGET ",verified,"  scale=",get_viewport().scaling_3d_scale,"  msaa=",get_viewport().msaa_3d,"  preset=",profile.options.preset,"  cap=",Engine.max_fps)
	if trial and trial.record(run):
		close_game(1 if run.f.dead else 0)
		return
	if automated and frames==4 and opening_page!="":
		if opening_page=="setup":
			menu.set_screen(Menu.SETUP)
		elif opening_page=="guide":
			menu.set_screen(Menu.GUIDE)
		elif opening_page=="map":
			_pause(Menu.MAP)
		elif opening_page=="pause":
			_pause(Menu.BREAK)
		elif opening_page=="result":
			menu.set_screen(Menu.RESULT)
		elif opening_page=="confirm":
			menu.set_screen(Menu.CONFIRM)
		menu.tab=clampi(int(arg("--tab","0")),0,3)
		menu.focus=clampi(int(arg("--focus","0")),0,menu._count()-1)
		menu.queue_redraw()
	if automated and not inspection.visible:
		if frames==7 and opening_page=="status":
			_inspect(false,int(arg("--slot","0")))
		elif opening_page=="hangar" and run.can_service():
			_inspect(true,int(arg("--slot","4")))
	if shots!="" and frames==int(arg("--frame","30")):
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var err := img.save_png(shots)
		if flags.has("--slide"): print("IMPRINTS ",imprints.history.size()," visible ",landscape.material.get_shader_parameter("stamp_count")," ground ",run.f.on_ground," pos ",run.f.pos)
		print("SCREEN ",err," ",img.get_size()," ",shots)
		close_game(err)

func _notification(what: int) -> void:
	if what==NOTIFICATION_WM_CLOSE_REQUEST:
		close_game()
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready() and not automated and run.active and not inspection.visible and menu.state==Menu.OFF:
		_pause(Menu.BREAK)

func close_game(code:=0) -> void:
	if closing:
		return
	closing=true
	if run.active and not automated:
		flush_record()
	run.active=false
	sound.finish()
	# Let the audio thread release the last playback handles before unloading Ogg.
	var until := Time.get_ticks_msec()+320
	while Time.get_ticks_msec()<until:
		await get_tree().process_frame
	get_tree().quit(code)
