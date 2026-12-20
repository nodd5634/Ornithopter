extends Control

const MONO = preload("res://assets/fonts/IBMPlexMono-Medium.ttf")
const KR = preload("res://assets/fonts/IBMPlexSansKR-Regular.ttf")
const HEAD = preload("res://assets/fonts/IBMPlexSansKR-SemiBold.ttf")
const FACE = preload("res://assets/fonts/ChakraPetch-SemiBold.ttf")
const NUM = preload("res://assets/fonts/BarlowCondensed-SemiBold.ttf")
const SLIM = preload("res://assets/fonts/BarlowCondensed-Medium.ttf")
const WHITE := Color("fff6df")
const MUTED := Color("c9c4b6")
const PEACH := Color("ffbc71")
const AMBER := Color("f3a659")
const ICE := Color("92eee2")
const RED := Color("ff6745")
const INK := Color("0d1519")
const BLACK := Color("060d0f")
const SHADE := Color(.025,.036,.042,.59)
const LEFT := HORIZONTAL_ALIGNMENT_LEFT
const RIGHT := HORIZONTAL_ALIGNMENT_RIGHT
const MID := HORIZONTAL_ALIGNMENT_CENTER
var w := 1600.
var h := 900.
var ratio := 1.
var mid := Vector2(800,450)
var shadow := false
var shadow_color := Color(.027,.035,.031,.67)

func _ready() -> void:
	mouse_filter=MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)

func frame(scale_factor := 1.) -> void:
	var view := get_viewport_rect().size
	ratio = minf(view.x/1600.,view.y/900.)*scale_factor
	w = view.x/ratio
	h = view.y/ratio
	mid = Vector2(w*.5,h*.5)
	draw_set_transform(Vector2.ZERO,0.,Vector2.ONE*ratio)

func label(font: Font, msg: String, x: float, y: float, px: int, ink := WHITE, align:=LEFT, width:=0., outline:=-1) -> void:
	var offset := (width*.5 if align==MID else (width if align==RIGHT else 0.))
	var start := Vector2(x-offset,y)
	var len := width if width>0 else -1.
	var border := (2 if shadow else 0) if outline<0 else outline
	if border>0:
		draw_string_outline(font,start+Vector2(0,1.),msg,align,len,px,border,Color(shadow_color,shadow_color.a*ink.a))
	draw_string(font,start,msg,align,len,px,ink)

func spaced(font: Font, msg: String, point: Vector2, px: int, tracking: float, ink := WHITE) -> float:
	var cursor := point.x
	for i in msg.length():
		var letter := msg[i]
		label(font,letter,cursor,point.y,px,ink)
		cursor += font.get_string_size(letter,LEFT,-1,px).x+tracking
	return cursor

func box(x: float,y: float,sx: float,sy: float,color: Color) -> void:
	draw_rect(Rect2(x,y,sx,sy),color)

func border_box(x: float,y: float,sx: float,sy: float,color: Color,thick:=1.) -> void:
	draw_rect(Rect2(x,y,sx,sy),color,false,thick,true)

func segment(a: Vector2,b: Vector2,ink: Color,width:=1.35) -> void:
	if shadow:
		draw_line(a+Vector2.DOWN,b+Vector2.DOWN,Color(shadow_color,ink.a*.58),width+1.6,true)
	draw_line(a,b,ink,width,true)

func mark(points: PackedVector2Array,ink: Color) -> void:
	draw_colored_polygon(points,ink)

func cut(x: float,y: float,sx: float,sy: float,ink: Color,notch:=11.) -> void:
	mark([Vector2(x,y),Vector2(x+sx-notch,y),Vector2(x+sx,y+notch),Vector2(x+sx,y+sy),Vector2(x+notch,y+sy),Vector2(x,y+sy-notch)],ink)

func diamond(p: Vector2,r: float,ink: Color,stroke:=1.6) -> void:
	draw_polyline([p+Vector2.UP*r,p+Vector2.RIGHT*r,p+Vector2.DOWN*r,p+Vector2.LEFT*r,p+Vector2.UP*r],ink,stroke,true)

func corners(p: Vector2,area: Vector2,edge: float,color: Color,bold:=2.) -> void:
	for x in [-1,1]:
		for y in [-1,1]:
			var a := p+Vector2(x,y)*area*.5
			segment(a,a-Vector2(x*edge,0),color,bold)
			segment(a,a-Vector2(0,y*edge),color,bold)

func arc(p: Vector2, r: float, ink: Color, weight:=1.4, start:=0., end:=TAU) -> void:
	draw_arc(p,r,start,end,maxi(10,ceili((end-start)*r*.46)),ink,weight,true)

func meter(x: float,y: float,length: float,thick: float,fraction: float,tint: Color,parts:=1,background:=Color(.44,.48,.46,.58)) -> void:
	var step := length/parts
	for i in parts:
		var extent := step-(1.9 if parts>1 else 0.)
		box(x+i*step,y,extent,thick,background)
		var part := clampf(fraction*parts-i,0.,1.)
		if part>.01:
			box(x+i*step,y,extent*part,thick,tint)

func emblem(center: Vector2, size: float, ink: Color) -> void:
	for s in [-1,1]:
		for j in 4:
			var a := center+Vector2(s*.067,-.164+.118*j)*size
			var b := center+Vector2(s*(.718-.062*j),-.497+.247*j)*size
			mark([a,b,b+Vector2(-s*.12,.115)*size,a+Vector2(0,.075)*size],ink)
	mark([center+Vector2.UP*size*.311,center+Vector2.RIGHT*size*.038,center+Vector2.DOWN*size*.446,center+Vector2.LEFT*size*.038],ink)

func gradient(rect: Rect2, a: Color, b: Color, vertical:=false) -> void:
	var start := rect.position
	var end := rect.end
	var colors := PackedColorArray([a,a,b,b] if vertical else [a,b,b,a])
	draw_polygon([start,Vector2(end.x,start.y),end,Vector2(start.x,end.y)],colors)

func arrow(p: Vector2, d: Vector2, r: float, tint: Color) -> void:
	var n := d.normalized()
	var p1 := p-n*r*.46
	var perp := Vector2(n.y,-n.x)
	mark([p+n*r,p1+perp*r*.63,p1+n*r*.28,p1-perp*r*.63],tint)

func clock_string(seconds: float) -> String:
	return "%02d:%02d"%[floori(seconds/60.),floori(seconds)%60]

func distance_string(d: float) -> String:
	return ("%.2f km"%(d*.001) if d>=1000. else "%d m"%roundi(d))
