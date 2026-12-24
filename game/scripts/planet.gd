extends RefCounted

## Offline height survey shared by instruments, contact model, AI and the GPU.
const SIZE := 4096
const STEP := 6.0
const LENGTH := SIZE * STEP
const HALF := LENGTH / 2.0
const SITES: Array[Vector2] = [
	Vector2.ZERO, Vector2(-4470,-3720), Vector2(6330,-4860), Vector2(5550,4440),
	Vector2(-6660,6240), Vector2(-1800,-9072), Vector2(9100,7920), Vector2(540,8490)
]
const NAMES := ["여명 기지", "적벽 관측소", "백야 고원", "유리 사구", "황혼 관문", "북부 협곡", "폐광 지대", "남부 환초"]
const PAD_RADIUS := 28.0
const PAD_HEIGHT := 0.38
var bytes: PackedByteArray
var structures: Array[AABB] = []
var rocks: Dictionary = {}

func register_structure(center: Vector3, size: Vector3) -> void:
	var box := AABB(center-.5*size,size)
	structures.append(box)

func camera_guard(pivot: Vector3, eye: Vector3) -> Vector3:
	# Pull the boom in at the nearest crossing, including stones between
	# pivot and eye that were outside the camera's own streaming cell.
	var hit: Variant = first_hit(pivot,eye,nearby(pivot,eye,.4),.4)
	if hit is Vector3:
		if pivot.distance_squared_to(hit)<.01:
			return pivot+(eye-pivot).limit_length(.1)
		return hit.lerp(pivot,.06)
	return eye

## The largest generated secondary rock can spill across its source tile.
## Include scatter and radius when picking tiles, even for long sight lines.
const TILE_MARGIN := 138.

func nearby(a: Vector3, b: Vector3, reach: float) -> Array:
	var targets := []
	var lo := a.min(b)-Vector3.ONE*reach
	var hi := a.max(b)+Vector3.ONE*reach
	var bounds := AABB(lo,hi-lo).grow(.001)
	for box in structures:
		if bounds.intersects(box):
			targets.append(box)
	if rocks.is_empty():
		return targets
	var first := _chunk(lo-Vector3.ONE*TILE_MARGIN)
	var last := _chunk(hi+Vector3.ONE*TILE_MARGIN)
	# A long ray usually crosses mostly unloaded terrain. Limit the search
	# to loaded cells then, rather than walking the empty desert.
	if (last.x-first.x+1)*(last.y-first.y+1)>24:
		for key: Vector2i in rocks:
			if key.x>=first.x and key.x<=last.x and key.y>=first.y and key.y<=last.y:
				_collect(rocks[key],bounds,targets)
	else:
		for i in range(first.x,last.x+1):
			for j in range(first.y,last.y+1):
				var key := Vector2i(i,j)
				if rocks.has(key):
					_collect(rocks[key],bounds,targets)
	return targets

func _collect(solids: Array, bounds: AABB, targets: Array) -> void:
	for rock: Vector4 in solids:
		if rock.y+rock.w<bounds.position.y or rock.y-rock.w>bounds.end.y:
			continue
		var center := Vector3(rock.x,rock.y,rock.z)
		if center.distance_squared_to(center.clamp(bounds.position,bounds.end))<=rock.w*rock.w:
			targets.append(rock)

## Earliest entry, including segments ending inside a rock and starts in contact.
static func entry(a: Vector3, b: Vector3, solid: Variant, padding: float) -> Variant:
	if solid is AABB:
		var box: AABB = solid.grow(padding)
		if box.has_point(a):
			return a
		return box.intersects_segment(a,b)
	var center := Vector3(solid.x,solid.y,solid.z)
	var offset := center-a
	var radius: float = solid.w+padding
	var c := offset.length_squared()-radius*radius
	if c<=0.:
		return a
	var delta := b-a
	var len2 := delta.length_squared()
	var along := offset.dot(delta)
	if along<=0. or len2<1e-12:
		return null
	var closest := delta*(along/len2)
	var disc := radius*radius-offset.distance_squared_to(closest)
	if disc<0.:
		return null
	var fraction := c/(along+sqrt(disc*len2))
	return a+delta*fraction if fraction<=1. else null

static func first_hit(a: Vector3, b: Vector3, targets: Array, padding: float) -> Variant:
	var best: Variant = null
	for solid in targets:
		var point: Variant = entry(a,b,solid,padding)
		if point is Vector3:
			b = point
			best = point
	return best

func obstacle(a: Vector3, b: Vector3, margin := true) -> Variant:
	var padding := .85 if margin else 0.
	return first_hit(a,b,nearby(a,b,padding),padding)

func _chunk(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x/256.),floori(p.z/256.))

func _init() -> void:
	bytes = FileAccess.get_file_as_bytes("res://assets/world/land.bin")
	assert(bytes.size() == SIZE*SIZE*4, "Missing survey. Run tools/terrain.py")

func _h(i: int, j: int) -> float:
	var k := (((j & 4095) << 12) | (i & 4095)) << 2
	return float((bytes[k]<<8) + bytes[k+1]) * (1.0/32.0)

func height_at(x: float, z: float) -> float:
	var a := x/STEP + SIZE*0.5
	var b := z/STEP + SIZE*0.5
	var i := floori(a)
	var j := floori(b)
	return lerpf(lerpf(_h(i,j), _h(i+1,j), a-i), lerpf(_h(i,j+1), _h(i+1,j+1), a-i), b-j)

func ground(p: Vector3) -> float:
	return height_at(p.x,p.z)

func stone(x: float, z: float) -> float:
	var i := roundi(x/STEP)+2048
	var j := roundi(z/STEP)+2048
	return bytes[(((j & 4095)<<12) | (i & 4095))*4 + 2]/255.0

func surface(p: Vector3) -> float:
	var h := ground(p)
	var pos := Vector2(p.x,p.z)
	for site in SITES:
		if pos.distance_squared_to(site) < PAD_RADIUS*PAD_RADIUS:
			return h + PAD_HEIGHT
	return h

func normal_at(p: Vector3, r := 2.6) -> Vector3:
	return Vector3(height_at(p.x-r,p.z)-height_at(p.x+r,p.z), 2.0*r,
		height_at(p.x,p.z-r)-height_at(p.x,p.z+r)).normalized()

func site_pos(index: int) -> Vector3:
	var site := SITES[index]
	return Vector3(site.x, height_at(site.x,site.y)+PAD_HEIGHT,site.y)

func closest_site(p: Vector3) -> int:
	var best := INF
	var index := 0
	for i in SITES.size():
		var d := Vector2(p.x,p.z).distance_squared_to(SITES[i])
		if d < best:
			best = d
			index = i
	return index

func wind(p: Vector3, time: float, storm: float) -> Vector3:
	var wave := sin(p.z*0.003+time*0.58) + sin(p.x*0.0035-time*0.91)
	var gust := sin(time*3.41+p.x*.029)*sin(time*1.322+p.z*.01)
	var altitude := clampf(p.y/2400.0,0.0,1.0)
	return Vector3(3.9 + wave*2.2 + 11*altitude + storm*(30.0 + 12*gust),
		(0.6+storm*7.0)*(gust+wave*.46),
		-2.3 + 2.55*sin(time*.18+p.x*.001) + storm*(wave*6.0-7.0))
