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
const Plumes = preload("res://scripts/plumes.gd")
const Events = preload("res://scripts/world_events.gd")
const Soundscape = preload("res://scripts/soundscape.gd")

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
var scenery := Events.new()
var sound := Soundscape.new()
var flags := OS.get_cmdline_user_args()
var shots := ""
var frames := 0
var automated := false
var suspended := false
var last_quality := -1
var saved_distance := 0
var closing := false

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
	add_child(scenery)
	scenery.create(landscape.grain,landscape.material,model.metal)
	add_child(sound)
	sound.create(profile)
	add_child(cam)
	add_child(layer)
	layer.add_child(hud)
	run.init(world,profile)
	hud.init(run,cam)
	controls.init(profile,cam)
	Input.joy_connection_changed.connect(_device)
	apply_options(true)
	start_session(int(arg("--mode","0")),int(arg("--site","0")),0. if flags.has("--pad") else float(arg("--alt","-1")))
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
	controls.reset()
	combat_view.clear_all()
	fx.reset()
	sound.silence()
	run.begin(mode,site,height)
	saved_distance=0
	cam.switch_to(Rig.FILM if mode==Session.CINEMA else Rig.CHASE)
	if automated:
		cam.switch_to(int(arg("--camera",str(cam.mode))))
		run.hour=float(arg("--hour",str(run.hour)))
		run.storm=float(arg("--storm","0"))
		run.hud=run.hud and not flags.has("--clean")
		if flags.has("--fold"):
			run.f.span=0.
			run.f.wing_target=0.
		if flags.has("--nav"):
			run.show_nav=true
		if flags.has("--pos"):
			var position_arg := arg("--pos","0,0,0").split(",")
			run.f.pos=Vector3(float(position_arg[0]),float(position_arg[1]),float(position_arg[2]))
			run.f.hold_y=run.f.pos.y
		if flags.has("--heading"):
			run.f.yaw=deg_to_rad(float(arg("--heading","0.")))
		if flags.has("--worm") and run.worm:
			run.worm.wake(run,Vector3.INF,true)
			run.worm.clock=float(arg("--worm","0"))
	else:
		Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
	rocks.track(run.f.pos,true)
	cam.reset=true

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
	view.screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA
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
		rocks.set_quality(quality)
		fx.amount=[.45,.72,1.,1.28][quality]
		if quality<2 or landscape.quality<2:
			landscape._make_lods([64,96,128,128][quality])
		landscape.quality=quality
	landscape.env.tonemap_exposure=.96*o.brightness*.01
	model.blur=o.blur*.01
	cam.shake=o.shake*.01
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
	var action := controls.receive(e)
	if action!="":
		dispatch(action)

func dispatch(action: String) -> void:
	match action:
		"pause":
			close_game()
		"camera":
			cam.switch_to(cam.mode+1)
			run.notify("시점  ·  "+Rig.NAMES[cam.mode],1.44)
		"performance":
			hud.show_rate=not hud.show_rate
		_:run.act(action)

func _physics_process(dt: float) -> void:
	if suspended or not run.active:
		return
	if not automated:
		controls.sample(run.c,dt)
	elif flags.has("--forward"):
		run.c.drive=1.
	if automated:
		if run.battle:
			run.battle.weapon=int(arg("--weapon","0"))
		run.c.primary=flags.has("--fire")
		run.c.shield=flags.has("--shield")
		if flags.has("--flares") and run.time>.3 and run.time<.30833:
			run.act("flare")
	run.tick(dt)
	if run.f.dead and not automated:
		start_session(run.mode,run.spawn)

func _process(dt: float) -> void:
	if not run.active:
		return
	if not suspended:
		var f := run.f
		model.animate(f,dt)
		sites.animate(dt,run.hour)
		landscape.track(f.pos)
		landscape.set_day(run.hour,run.storm)
		rocks.track(f.pos)
		cam.follow(f,dt,world,run.storm,controls.pressed("look"))
		if run.battle:
			cockpit.panel.energy=run.battle.energy
			cockpit.panel.weapon=run.battle.SHORT[run.battle.weapon]
			cockpit.panel.remaining=run.battle.ammo_string()
		else:
			cockpit.panel.weapon="NAV"
			cockpit.panel.remaining="SAFE"
		cockpit.update(f,dt,cam.mode==Rig.PILOT)
		combat_view.render(run.battle,cam,cam.mode==Rig.PILOT)
		scenery.render(run)
		for e in run.event_queue:
			fx.consume(e,run,cam)
			sound.handle(e,run)
		fx.animate(run,cam,dt)
		run.event_queue.clear()
		if automated and (flags.has("--close") or flags.has("--front")):
			var angle := 2.45 if flags.has("--front") else 0.
			var offset := Basis(Vector3.UP,angle-f.yaw)*Vector3(0,6,23)
			if flags.has("--close"):
				offset = Basis(Vector3.UP,angle+.43-f.yaw)*Vector3(0,4,11)
			cam.look_at_from_position(f.pos+offset,f.pos+Vector3(0,1.8,0),Vector3.UP)
	hud.update(dt)
	sound.render(run,cam,dt,suspended,run.mode==Session.ATTRACT)
	frames+=1
	if shots!="" and frames==int(arg("--frame","30")):
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var err := img.save_png(shots)
		print("SCREEN ",err," ",img.get_size()," ",shots)
		close_game(err)

func _notification(what: int) -> void:
	if what==NOTIFICATION_WM_CLOSE_REQUEST:
		close_game()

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
