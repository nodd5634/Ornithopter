extends "res://scripts/menu_pages.gd"

signal request(action: String, argument: int)
signal effect(cue: String)

var repeat_time := 0.
var repeat_dir := Vector2i.ZERO
var settings_return := false
var cursor_button := ""
var last_mouse:=Vector2(-1,-1)

func init(config: Profile, session: Session) -> void:
	profile=config
	s=session
	set_screen(OFF)

func set_screen(page: int) -> void:
	state=page
	visible=page!=OFF
	waiting=""
	dragging=""
	repeat_time=0.
	repeat_dir=Vector2i.ZERO
	play_time=0.
	selected_time=0.
	hover_rects.clear()
	tab=0
	focus=0
	asterisk=""
	match page:
		HOME:
			origin=HOME
			focus=home_index
		BREAK:
			origin=BREAK
		SETUP:
			pending_opts=profile.options.duplicate(true)
			settings_return=false
		MAP:
			load_chart()
			focus=s.nav if s.show_nav else s.world.closest_site(s.f.pos)
			landing_available=s.mode in [Session.FREE,Session.CINEMA] and not s.rescue.active
			if s.rescue.active: focus=s.rescue.site
		RESULT:
			origin=RESULT
	queue_redraw()

func open_from_flight(page: int) -> void:
	origin=BREAK
	help_return=true
	set_screen(page)

func _draw() -> void:
	if state==OFF:
		return
	frame()
	hover_rects.clear()
	shadow=false
	match state:
		HOME:_home()
		BREAK:_pause()
		RESULT:_result()
		CONFIRM:_confirm()
		SETUP:_settings()
		GUIDE:_guide()
		MAP:_map()

func _process(delta: float) -> void:
	if state==OFF:
		return
	play_time+=delta
	selected_time+=delta
	if repeat_dir!=Vector2i.ZERO and waiting.is_empty():
		repeat_time-=delta
		if repeat_time<=0.:
			move(repeat_dir)
			repeat_time=.15
	if selected_time<.36 or state==MAP:
		queue_redraw()

func _count() -> int:
	match state:
		HOME:return HOME_LABELS.size()
		BREAK:return PAUSE_LABELS.size()
		RESULT,CONFIRM:return 2
		SETUP:return ConfigPages.ROWS[tab].size()+2
		GUIDE:return (key_order.size()+1) if tab==0 else 1
		MAP:return Planet.SITES.size()
	return 0

func _pick(index: int) -> void:
	if index<0 or index>=_count() or index==focus:
		return
	focus=index
	selected_time=0.
	if state==HOME:
		home_index=index
	effect.emit("ui")
	queue_redraw()

func _go_tab(index: int) -> void:
	if state not in [SETUP,GUIDE]:
		return
	tab=posmod(index,4)
	focus=0
	effect.emit("ui")
	queue_redraw()

func move(direction: Vector2i) -> void:
	var x:=direction.x
	var y:=direction.y
	if state==SETUP and x!=0:
		if focus<ConfigPages.ROWS[tab].size():
			_adjust(x)
			return
	if state in [RESULT,CONFIRM]:
		_pick(posmod(focus+x+y,2))
		return
	if state==GUIDE and x!=0:
		if tab==0 and focus<key_order.size():
			_pick(posmod(focus+x*ceili(key_order.size()/3.),key_order.size()))
		else:
			_go_tab(tab+x)
		return
	if state==GUIDE and tab!=0 and y!=0:
		_go_tab(tab+y)
		return
	var count:=_count()
	if count>0:
		_pick(posmod(focus+y+x,count))

func _adjust(amount: int) -> void:
	if state!=SETUP or focus>=ConfigPages.ROWS[tab].size():
		return
	var key: String=ConfigPages.ROWS[tab][focus]
	ConfigPages.adjust(pending_opts,key,amount)
	_preview()

func _slider_value(point: Vector2, area: Dictionary) -> void:
	if state!=SETUP:
		return
	var rect: Rect2=area.rect
	var key: String=ConfigPages.ROWS[tab][area.index]
	var range_value: Array=Profile.RANGES[key]
	var step: int=ConfigPages.OPTIONS[key][1]
	var x:=clampf((point.x-rect.position.x-10.)/(rect.size.x-20.),0.,1.)
	pending_opts[key]=clampi(snappedi(roundi(lerpf(range_value[0],range_value[1],x)),step),range_value[0],range_value[1])
	_preview(false)

func _preview(chime:=true) -> void:
	if tab==3:
		for key in ConfigPages.ROWS[3]:
			profile.options[key]=pending_opts[key]
		request.emit("mix",0)
	if chime:
		effect.emit("ui")
	queue_redraw()

func _save_options() -> void:
	var display: bool=false
	for setting in ["resolution","fullscreen","vsync"]:
		if profile.options[setting]!=pending_opts[setting]:
			display=true
	profile.options=pending_opts.duplicate(true)
	request.emit("settings",1 if display else 0)

func _back() -> void:
	effect.emit("back")
	if waiting!="":
		waiting=""
		queue_redraw()
		return
	match state:
		HOME,BREAK,RESULT:
			if state==BREAK:
				request.emit("resume",0)
			elif state==RESULT:
				request.emit("home",0)
			else:
				exit_return=HOME
				set_screen(CONFIRM)
		CONFIRM:set_screen(exit_return)
		SETUP:
			_save_options()
			set_screen(origin)
		GUIDE,MAP:
			if state==GUIDE:
				request.emit("save",0)
			if settings_return:
				set_screen(SETUP)
				_go_tab(2)
			elif help_return:
				help_return=false
				request.emit("resume",0)
			else:
				set_screen(origin)

func _select() -> void:
	if state==OFF:
		return
	effect.emit("accept")
	match state:
		HOME:
			home_index=focus
			help_return=false
			settings_return=false
			if focus<7:
				request.emit("start",[Session.FREE,Session.TRAINING,Session.SCHOOL,Session.COMBAT,Session.SURVIVAL,Session.CINEMA,Session.LAB][focus])
			elif focus==7:
				set_screen(SETUP)
			elif focus==8:
				set_screen(GUIDE)
			else:
				exit_return=HOME
				set_screen(CONFIRM)
		BREAK:
			help_return=false
			settings_return=false
			match focus:
				0:request.emit("resume",0)
				1:set_screen(MAP)
				2:request.emit("restart",0)
				3:set_screen(SETUP)
				4:set_screen(GUIDE)
				5:request.emit("home",0)
				6:
					exit_return=BREAK
					set_screen(CONFIRM)
		SETUP:
			var size: int=ConfigPages.ROWS[tab].size()
			if focus==size:
				pending_opts=Profile.DEFAULTS.duplicate(true)
				asterisk="기본값 선택됨"
				_preview()
			elif focus>size:
				_save_options()
				set_screen(origin)
			else:
				_adjust(1)
		GUIDE:
			if tab!=0:
				_back()
			elif focus==key_order.size():
				profile.bindings=Profile.KEYS.duplicate(true)
				request.emit("save",0)
				queue_redraw()
			else:
				waiting=key_order[focus]
				queue_redraw()
		MAP:
			request.emit("nav",focus)
			help_return=false
		RESULT:
			request.emit("restart" if focus==0 else "home",0)
		CONFIRM:
			if focus==1:
				request.emit("exit",0)
			else:
				_back()

func _hover(point: Vector2) -> Dictionary:
	for i in range(hover_rects.size()-1,-1,-1):
		var area: Dictionary=hover_rects[i]
		var rect: Rect2=area.rect
		if dragging!="":
			if area.cmd=="slider" and area.index==focus:
				_slider_value(point,area)
				return area
			continue
		if rect.has_point(point):
			if area.cmd!="tab":
				_pick(area.index)
			return area
	return {}

func _pointer(e: InputEvent) -> void:
	var point: Vector2=e.position/maxf(.05,ratio)
	if e is InputEventMouseMotion:
		if point.distance_to(last_mouse)<.47 and dragging=="":
			return
		last_mouse=point
		var a:=_hover(point)
		if not busy:
			Input.set_default_cursor_shape(Input.CURSOR_ARROW if a.is_empty() else Input.CURSOR_POINTING_HAND)
		return
	if not e.pressed:
		dragging=""
		return
	if e.button_index in [MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_UP]:
		var dir:=1 if e.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1
		if state==SETUP:
			_adjust(-dir)
		else:
			move(Vector2i(0,dir))
		return
	if e.button_index==MOUSE_BUTTON_RIGHT:
		_back()
		return
	if e.button_index!=MOUSE_BUTTON_LEFT:
		return
	var area:=_hover(point)
	if area.is_empty():
		return
	match area.cmd:
		"select","reset","apply","reset_keys","select_site":_select()
		"tab":_go_tab(area.index)
		"back":_back()
		"rescue":request.emit("rescue",focus)
		"travel":request.emit("travel",focus)
		"clear":request.emit("nav",-1)
		"poi":
			if e.double_click:
				_select()
		"guide":
			_save_options()
			settings_return=true
			set_screen(GUIDE)
		"slider":
			dragging="slide"
			_slider_value(point,area)
		"decrease":_adjust(-1)
		"increase":_adjust(1)

func navigate(e: InputEvent) -> void:
	if state==OFF or busy:
		return
	if not waiting.is_empty():
		if e.is_pressed():
			var code:=InputProfile.event_key(e)
			if code==KEY_ESCAPE or (e is InputEventJoypadButton and e.button_index==JOY_BUTTON_B):
				waiting=""
				effect.emit("back")
			elif profile.bind(waiting,code):
				waiting=""
				effect.emit("accept")
				request.emit("save",0)
			queue_redraw()
		return
	if e is InputEventMouseMotion or e is InputEventMouseButton:
		pad_used=false
		_pointer(e)
		return
	if e is InputEventJoypadMotion:
		if e.axis in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y]:
			var amount:=1 if e.axis_value>0. else -1
			var next_dir:=Vector2i(amount,0) if e.axis==JOY_AXIS_LEFT_X else Vector2i(0,amount)
			if absf(e.axis_value)<.35 and ((repeat_dir.x!=0 and e.axis==JOY_AXIS_LEFT_X) or (repeat_dir.y!=0 and e.axis==JOY_AXIS_LEFT_Y)):
				repeat_dir=Vector2i.ZERO
			elif absf(e.axis_value)>.62 and next_dir!=repeat_dir:
				pad_used=true
				move(next_dir)
				repeat_dir=next_dir
				repeat_time=.37
		return
	if not e.is_pressed():
		return
	var key:=0
	if e is InputEventKey:
		pad_used=false
		key=e.physical_keycode if e.physical_keycode!=0 else e.keycode
		if e.echo and key not in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN]:
			return
	elif e is InputEventJoypadButton:
		pad_used=true
		match e.button_index:
			JOY_BUTTON_DPAD_UP:key=KEY_UP
			JOY_BUTTON_DPAD_DOWN:key=KEY_DOWN
			JOY_BUTTON_DPAD_LEFT:key=KEY_LEFT
			JOY_BUTTON_DPAD_RIGHT:key=KEY_RIGHT
			JOY_BUTTON_A:key=KEY_ENTER
			JOY_BUTTON_B,JOY_BUTTON_START:key=KEY_ESCAPE
			JOY_BUTTON_X:key=KEY_SPACE
			JOY_BUTTON_Y:key=KEY_DELETE
			JOY_BUTTON_BACK:
				if state==MAP:
					_back()
			JOY_BUTTON_LEFT_SHOULDER:_go_tab(tab-1)
			JOY_BUTTON_RIGHT_SHOULDER:
				if state==MAP and s.mode==Session.FREE: request.emit("rescue",focus)
				else: _go_tab(tab+1)
				return
	if state==MAP and s.mode==Session.FREE and key==(KEY_F6 if profile.bindings.map==KEY_R else KEY_R):
		request.emit("rescue",focus)
		return
	if key==profile.bindings.map and state==MAP and not pad_used:
		_back()
		return
	if key==profile.bindings.help and state==GUIDE and not pad_used:
		_back()
		return
	match key:
		KEY_UP,KEY_W:move(Vector2i.UP)
		KEY_DOWN,KEY_S:move(Vector2i.DOWN)
		KEY_LEFT,KEY_A:move(Vector2i.LEFT)
		KEY_RIGHT,KEY_D:move(Vector2i.RIGHT)
		KEY_ENTER,KEY_KP_ENTER:_select()
		KEY_SPACE:
			if state==MAP and landing_available:
				request.emit("travel",focus)
			elif state!=MAP:
				_select()
		KEY_ESCAPE,KEY_BACKSPACE:_back()
		KEY_DELETE:
			if state==MAP:
				request.emit("nav",-1)
		KEY_TAB:
			_go_tab(tab+(-1 if Input.is_key_pressed(KEY_SHIFT) else 1))
		KEY_F1:
			if state in [HOME,BREAK]:
				set_screen(GUIDE)
