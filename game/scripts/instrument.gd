extends Control

## Diegetic cockpit screen. Redraws only while the pilot's seat is in use.
const Flight = preload("res://scripts/flight.gd")
const MONO = preload("res://assets/fonts/IBMPlexMono-Medium.ttf")
const COND = preload("res://assets/fonts/BarlowCondensed-SemiBold.ttf")
const LIT := Color("a5f3ea")
const FAINT := Color("39736f")
const PEARL := Color("e7faf3")
const GOLD := Color("eeb66a")
var f: Flight
var energy := 100.
var weapon := "K-22"
var remaining := "720"
var locked := false

func glyph(font: Font, text: String, x: float, y: float, pt := 26, ink := LIT, width := -1., align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(font,Vector2(x,y),text,align,width,pt,ink)

func bar(x: float, y: float, w: float, h: float, frac: float, ink: Color) -> void:
	draw_rect(Rect2(x,y,w,h),Color(FAINT,.33))
	draw_rect(Rect2(x,y,w*clampf(frac,0,1),h),ink)

func _draw() -> void:
	if f==null:
		return
	draw_rect(Rect2(0,0,1024,256),Color("061314"))
	for x in [315,709]:
		draw_line(Vector2(x,6),Vector2(x,250),FAINT,2)
	glyph(MONO,"01  /  AIR DATA",17,36,24)
	glyph(COND,"%03d"%roundi(f.speed*3.6),16,112,77,PEARL)
	glyph(MONO,"KM/H",154,106,24)
	glyph(COND,"%04d"%roundi(maxf(0.,f.height)),16,185,65,PEARL)
	glyph(MONO,"AGL",167,181,24)
	glyph(MONO,"%+.1f M/S"%f.vel.y,21,232,29,GOLD if f.vel.y< -16 else LIT)
	var center := Vector2(512,128)
	for i in range(-12,13):
		var a := i*.127+f.bank
		var dir := Vector2(sin(a),-cos(a))
		draw_line(center+dir*91,center+dir*(107 if i%3==0 else 99),LIT,3,true)
	draw_set_transform(center,f.bank)
	for j in range(-3,4):
		var y := j*27.+f.pitch*115.
		if absf(y)<70:
			var w := 79. if j==0 else 47.
			for sign_x in [-1,1]:
				draw_line(Vector2(sign_x*w,y),Vector2(sign_x*15,y),LIT if j==0 else FAINT,3,true)
	draw_set_transform(Vector2.ZERO)
	draw_polyline([center+Vector2(-63,0),center+Vector2(-20,0),center+Vector2(0,16),center+Vector2(20,0),center+Vector2(63,0)],GOLD,5,true)
	glyph(COND,"%03d°"%posmod(roundi(rad_to_deg(f.yaw)),360),399,241,43,PEARL,226,HORIZONTAL_ALIGNMENT_CENTER)
	for ch in 4:
		var sign_x:=-1. if ch<2 else 1.
		var order:=1. if ch%2==0 else -1.
		var span:=f.drive.extensions[ch]
		for layer:float in [-1.,1.]:
			var angle:=lerpf(1.39,layer*(.069+f.drive.opening(ch,span,0.,-layer)*.73)+order*.097-f.drive.dihedral[ch],span)
			var origin:=Vector2(857+sign_x*16.,125.+order*6.+layer*12.)
			var blade:=f.wings.blades[ch*2+int(layer>0.)]
			if not blade.broken:
				draw_line(origin,origin+Vector2(sign_x*cos(angle),sin(angle))*103.*blade.reach(),LIT if span>.75 and blade.quality>.96 else GOLD,4,true)
			else:
				draw_circle(origin+Vector2(sign_x*41.,layer*18.),6.,Color("ff4122"))
			draw_circle(origin,4.5,PEARL)
	draw_rect(Rect2(849,78,16,92),PEARL)
	glyph(MONO,"%02d°  /  %.1f Hz"%[roundi(rad_to_deg(f.drive.tilt)),f.freq],729,36,24)
	bar(730,52,272,8,f.health*.01,GOLD if f.health<35 else LIT)
	bar(730,186,272,7,energy*.01,GOLD)
	glyph(MONO,weapon,733,234,28,LIT)
	glyph(MONO,remaining,874,234,30,PEARL,125,HORIZONTAL_ALIGNMENT_RIGHT)
