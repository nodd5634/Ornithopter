extends SceneTree

# Rock streaming: deterministic tiles, several shape families, regional tint and
# collision spheres that reach the top of tall spires.
const Planet = preload("res://scripts/planet.gd")
const Rocks = preload("res://scripts/rocks.gd")
var fails := 0
var checks := 0

func check(ok: bool, name: String, value: Variant) -> void:
	checks += 1
	if not ok:
		fails += 1
	print("PASS " if ok else "FAIL ", name, " | ", value)

func signature(node: Node3D) -> Array:
	var out := []
	for g in node.get_meta("layout")[1]:
		out.append([g.size(), g[0][0].origin.snapped(Vector3.ONE*.001) if g.size() else Vector3.ZERO])
	return out

func _initialize() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)

func _run() -> void:
	var world := Planet.new()
	var rocks := Rocks.new()
	root.add_child(rocks)
	rocks.init(world, null)
	check(rocks.templates.size() == 12, "boulder, slab and spire templates", rocks.templates.size())
	var families := {}
	var tiles := 0
	var instances := 0
	var meshes := 0
	var tints := {}
	var spires := 0
	var spires_covered := 0
	for x in range(-6, 6):
		for z in range(-6, 6):
			var id := Vector2i(x, z)
			rocks._populate(id)
			var node: Node3D = rocks.active[id]
			tiles += 1
			meshes += node.get_child_count()
			var layout: Array = node.get_meta("layout")
			for g in 3:
				var group: Array = layout[1][g]
				if group.size():
					families[g] = true
				instances += group.size()
				for j in group.size():
					var c: Color = group[j][1]
					tints[Vector3(c.r, c.g, c.b).snapped(Vector3.ONE * .1)] = true
					if g == 2:
						var tr: Transform3D = group[j][0]
						var top := node.position + tr.origin + tr.basis.y * .9
						if tr.basis.y.length() > 2.:
							spires += 1
							for s in world.rocks[id]:
								if top.distance_to(Vector3(s.x, s.y, s.z)) < s.w + 1.5:
									spires_covered += 1
									break
	check(families.size() == 3, "all three families appear in a 12x12 km area", families.keys())
	check(tints.size() >= 4, "regional tint varies across the area", tints.size())
	check(float(meshes) / tiles <= 3., "at most three draws per tile", float(meshes) / tiles)
	check(spires > 0 and spires_covered == spires, "tall spire tops are inside collision spheres", [spires_covered, spires])
	# Determinism: rebuilding a tile in another order gives identical placement.
	var a := signature(rocks.active[Vector2i(2, -3)])
	rocks.active[Vector2i(2, -3)].free()
	rocks.active.erase(Vector2i(2, -3))
	rocks._populate(Vector2i(5, 5))
	rocks._populate(Vector2i(2, -3))
	check(a == signature(rocks.active[Vector2i(2, -3)]), "tile contents do not depend on load order", a)
	print("instances ", instances, " over ", tiles, " tiles")
	print("TERRAIN_ROCKS ", checks - fails, "/", checks)
	quit(1 if fails else 0)
