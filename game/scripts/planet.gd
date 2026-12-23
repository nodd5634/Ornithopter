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
var structures: Array[Dictionary] = []
var rocks: Dictionary = {}

func register_structure(center: Vector3, size: Vector3) -> void:
	var box := AABB(center-.5*size,size)
	structures.append({"box":box,"camera":box.grow(.4),"contact":box.grow(.82),"center":center,
		"radius":size.length()*.5+3.})

func camera_guard(pivot: Vector3, eye: Vector3) -> Vector3:
	var best := eye
	var reach := eye.distance_to(pivot)
	for entry in structures:
		if pivot.distance_to(entry.center)>entry.radius+reach:
			continue
		var hit: Variant = entry.camera.intersects_segment(pivot,best)
		if hit is Vector3:
			best = hit.lerp(pivot,.06)
	for stone_center in near_rocks(eye):
		var d: Vector3 = eye-Vector3(stone_center.x,stone_center.y,stone_center.z)
		if d.length_squared()<pow(stone_center.w+1.0,2.):
			best.y = maxf(best.y,stone_center.y+stone_center.w+1.)
	return best

func obstacle(a: Vector3, b: Vector3, margin := true) -> Variant:
	var path := a.distance_to(b)
	var best: Variant = null
	for e in structures:
		if a.distance_to(e.center)>e.radius+path:
			continue
		var box: AABB = e.contact if margin else e.box
		var hit: Variant = box.intersects_segment(a,b)
		if hit is Vector3:
			path = a.distance_to(hit)
			b = hit
			best = hit
	# Rocks are swept along the whole step (no skipping at speed) and searched in
	# the chunks around both ends, so a stone just across a chunk edge is found.
	var chunks := {}
	for end in [a,b]:
		for dx in [-1,0,1]:
			for dz in [-1,0,1]:
				chunks[_chunk(end)+Vector2i(dx,dz)]=true
	var seg := b-a
	var span := seg.length()
	var dir := seg/span if span>1e-6 else Vector3.ZERO
	for chunk in chunks:
		for rock in rocks.get(chunk,[]):
			var center := Vector3(rock.x,rock.y,rock.z)
			var r: float = rock.w+(.85 if margin else 0.)
			var along := clampf((center-a).dot(dir),0.,span)
			var miss := a+dir*along
			if miss.distance_squared_to(center) >= r*r:
				continue
			# Entry point of the segment into the sphere.
			var back := sqrt(maxf(0.,r*r-miss.distance_squared_to(center)))
			var hit := a+dir*maxf(0.,along-back)
			if a.distance_to(hit)<=path:
				path = a.distance_to(hit)
				best = hit
	return best

## Any structure or streamed rock within `reach` of p. A cheap gate for extra probes.
func clutter(p: Vector3, reach: float) -> bool:
	for e in structures:
		if p.distance_to(e.center)<e.radius+reach:
			return true
	for dx in [-1,0,1]:
		for dz in [-1,0,1]:
			for rock in rocks.get(_chunk(p)+Vector2i(dx,dz),[]):
				if p.distance_to(Vector3(rock.x,rock.y,rock.z))<rock.w+reach:
					return true
	return false

func _chunk(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x/256.),floori(p.z/256.))

func near_rocks(p: Vector3) -> Array:
	return rocks.get(_chunk(p),[])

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
