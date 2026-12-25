extends RefCounted
## The city's buildings and streets (core/street_kit.gd, core/city_builder.gd): what play
## stands on is where it always was, what hides things hides nothing you should see, and
## what it all takes to draw, by kind.

const CityBuilder := preload("res://core/city_builder.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")
const StreetKit := preload("res://core/street_kit.gd")
const Shophouse := preload("res://core/shophouse.gd")
const Tower := preload("res://core/tower.gd")
const Prop := preload("res://core/prop.gd")
const ShopWindow := preload("res://core/shop_window.gd")

## What is solid and where, the shops, the ways in, the homes, the parks, the bins and sign
## posts of each region's city, and the towns' solid boxes, in one word each. How a building
## looks must not change these; what a region says of its layout may (print the new ones
## with `--part=buildings` and say in the commit why they moved).
const KEPT := {
	"bayport": "a03f9a882846be7585915c2fa91ec2f3",
	"jakarta": "9fb7ab3041e9666d36cf040254fb245c",
	"settlements": "2f029d4308e5f5d198dc7c5a452734ec",
}
## Where the shared dice stand after one of each thing (see _dice()).
const DICE := [-1574922175973055100, -3222351614723500294, -6260614808898649051, -6660384095781951742, 2813529253013227226,
	8092465543076449350, -3091353875594446727, -1800911866042823155, 4844463033415649725, -6006602111990514728,
	-6807776794417319967, 2596552615371899156, -1331862331709914537, 8006475363437421646, -6873838193521962845,
	7910286487707398419, 4063572711934962226, -9023949573411247722, 7894912969273656838, 4958921547154475949]


func run(t: Node) -> void:
	_check_layout(t)
	_check_dice(t)
	_check_faces(t)
	_check_hiding(t)
	_check_props(t)
	_check_goods(t)
	_check_whose_goods(t)
	var main: Node = await t.world()
	var towns := _solids(main.settlements).md5_text()
	t.check(towns == KEPT["settlements"], "the towns' solid boxes are where they were (%s)" % towns)
	_check_roads(t, main)


func _check_layout(t: Node) -> void:
	for region_id: String in ["bayport", "jakarta"]:
		var cfg: Dictionary = Content.regions[region_id]["city"].duplicate()
		cfg["standalone"] = false
		_print_kinds(region_id, cfg)
		var start := Time.get_ticks_msec()
		var city: Node3D = CityBuilder.build(cfg)
		var took := Time.get_ticks_msec() - start
		var kept := _digest(city)
		t.check(kept == KEPT[region_id], "%s's boxes, shops, doors, homes and props are where they were (%s)" % [region_id, kept])
		var layers := {}
		var dearest := 0
		var small: Array[int] = []
		for block in city.get_children():
			var surfaces := 0
			for layer in block.get_children():
				if layer is MeshInstance3D:
					layers[layer.name] = layers.get(layer.name, Vector2i.ZERO) + _cost(layer)
					if layer.name in ["Detail", "Fine", "Shade"]:
						surfaces += _cost(layer).x
					if layer.name == "Fine":
						small.append(_cost(layer).y)
			dearest = maxi(dearest, surfaces)
		print("COST %s whole city, surfaces and triangles by layer: %s, built in %d ms" % [region_id, layers, took])
		t.check(dearest <= 14, "a block of %s is a handful of draws, its shadow included (%d at most)" % [region_id, dearest])
		# The worst there can be: every block in view, and round you the nine with most in them.
		small.sort()
		var near: int = layers[&"Detail"].y
		for one: int in small.slice(-9):
			near += one
		t.check(near < 560000, "all of %s is light enough to draw at once (%d triangles, before anything is hidden)" % [region_id, near])
		t.check(layers[&"Far"].y < 40000, "and next to nothing from afar (%d)" % layers[&"Far"].y)
		var again: Node3D = CityBuilder.build(cfg)
		t.check(_looks(city) == _looks(again), "%s comes out the same every time" % region_id)
		city.free()
		again.free()


func _check_dice(t: Node) -> void:
	var now := _dice()
	t.check(now == DICE, "every building, tree and scooter takes from the city's dice what it always did (%s)" % [now])
	# However a building looks, whatever is built after it stands on the same dice.
	var states := {}
	for look: String in Shophouse.LOOKS:
		var rng := RandomNumberGenerator.new()
		rng.seed = 9
		var kit := StreetKit.new(null, null, null, rng, {"facades": [look]})
		kit.dry = true
		kit.ruko(5.7, 3, "SHOP", true)
		states[rng.state] = true
	t.check(states.size() == 1, "and none of that depends on a building's look")


## A kit of its own, building one thing in one look: [kit, batch, holder to free].
func _alone(style: Dictionary, make: Callable) -> Array:
	var batch := MeshBatcher.new()
	var body := StaticBody3D.new()
	var labels := Node3D.new()
	body.add_child(labels)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var kit := StreetKit.new(batch, body, labels, rng, style)
	make.call(kit)
	return [kit, batch, body]


## Every look, straight and on either corner; every tower; the trees and a scooter.
func _each_look() -> Dictionary:
	var out := {}
	for look: String in Shophouse.LOOKS:
		for side: int in [-1, 0, 1]:
			for shopfront: String in ["glass", "shutter"]:
				out["%s %d %s" % [look, side, shopfront]] = [{"facades": [look], "shopfront": shopfront, "neon_colors": ["#ff4fa8"]},
					func(kit: StreetKit) -> void: kit.ruko(5.67, 4, "SHOP", side < 0, side > 0)]
	for cottage in 6:  # (which of its roofs, and porch or veranda, goes by where it stands)
		out["cottage %d" % cottage] = [{}, func(kit: StreetKit) -> void:
			kit.push(Transform3D(Basis(), Vector3(cottage * 3.7, 0, 0)))
			kit.house(9.0, 8.5 + cottage * 0.2, 1 + cottage % 2)
			kit.pop()]
	out["walk-in on a corner"] = [{"facades": ["deco"], "shopfront": "glass"}, func(kit: StreetKit) -> void: kit.ruko(5.67, 3, "SHOP", true, false, true)]
	for look: String in Tower.LOOKS:
		out["tower " + look] = [{"towers": [look]}, func(kit: StreetKit) -> void: kit.tower(Vector3(9.5, 28, 11.0))]
	for kind: String in ["palm", "shade"]:
		out["tree " + kind] = [{"street_trees": [kind]}, func(kit: StreetKit) -> void: kit.tree(Vector3.ZERO, Vector3.RIGHT)]
	out["scooter"] = [{}, func(kit: StreetKit) -> void: kit.parked_scooter(Vector3.ZERO, 30.0)]
	return out


## A triangle turned the wrong way is a hole: every one looks the way its normals do.
func _check_faces(t: Node) -> void:
	var looks := _each_look()
	for what: String in looks:
		var made := _alone(looks[what][0], looks[what][1])
		var wrong := 0
		var bad := 0
		for layer in 4:
			var node: MeshInstance3D = made[1].build("Look", layer)
			for i in node.mesh.get_surface_count():
				var arrays: Array = node.mesh.surface_get_arrays(i)
				var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
				for k in range(0, v.size(), 3):
					var out := (v[k + 2] - v[k]).cross(v[k + 1] - v[k])
					if not (v[k].is_finite() and n[k].is_finite()):
						bad += 1
					elif out.length() > 1e-6 and out.dot(n[k] + n[k + 1] + n[k + 2]) < 0.0:
						wrong += 1
			node.free()
		t.check(wrong == 0 and bad == 0, "%s: every face looks outward (%d do not, %d are broken)" % [what, wrong, bad])
		made[2].free()


## The boxes that hide what is behind them stay inside what is drawn, rounded corners and
## set-back storeys too: each of their corners is inside a body.
func _check_hiding(t: Node) -> void:
	var looks := _each_look()
	for what: String in looks:
		var made := _alone(looks[what][0], looks[what][1])
		var body: MeshInstance3D = made[1].build("Body", MeshBatcher.SHADE if not what.begins_with("tower") else MeshBatcher.MAIN)
		var faces := body.mesh.get_faces() if body.mesh.get_surface_count() > 0 else PackedVector3Array()
		var out := 0
		var corners: PackedVector3Array = made[0]._occ_vertices
		for p in corners:
			if not _inside(faces, p):
				out += 1
		t.check(out == 0, "%s hides nothing that shows (%d of %d corners stick out)" % [what, out, corners.size()])
		body.free()
		made[2].free()


## Straight up from p, more ways out of bodies than into them.
func _inside(faces: PackedVector3Array, p: Vector3) -> bool:
	var depth := 0
	var way := Vector3(0.0137, 1.0, 0.0071)
	for k in range(0, faces.size(), 3):
		if Geometry3D.ray_intersects_triangle(p, way, faces[k], faces[k + 1], faces[k + 2]) != null:
			depth += 1 if (faces[k + 2] - faces[k]).cross(faces[k + 1] - faces[k]).dot(way) > 0.0 else -1
	return depth > 0


func _check_props(t: Node) -> void:
	for kind: String in Prop.KINDS:
		var prop: RigidBody3D = Prop.new()
		prop.setup(kind, Vector3.ZERO, 0.0)
		var seen: AABB = prop.find_children("*", "MeshInstance3D", true, false)[0].mesh.get_aabb()
		var box: Vector3 = Prop.KINDS[kind]["box"]
		t.check(absf(seen.position.y) < 0.02 and absf(seen.end.y - box.y) < 0.25 and seen.size.x < box.x + 0.4, "a %s stands on the ground and is as big as it feels (%s for %s)" % [kind, seen.size, box])
		prop.free()


# --- Shop windows ---------------------------------------------------------------------------

## Everything there is to put in a window: it stands between the glass and the back of the
## window, in the room it says it takes, and is light enough for a street of windows.
func _check_goods(t: Node) -> void:
	var kit: StreetKit = _alone({}, func(_kit: StreetKit) -> void: pass)[0]
	for kind: String in ShopWindow.WIDE:
		var wide: float = ShopWindow.WIDE[kind]
		var most := 0
		var sticks_out := []
		var looks := {}
		for which in ShopWindow.VARIANTS:
			var made := ShopWindow.display(kit, kind, which)
			var count := 0
			for part: Array in [made[0], made[1]]:
				if part.is_empty():
					continue
				count += part[0].size() / 3
				for p: Vector3 in part[0]:
					if absf(p.x) > wide * 0.5 + 0.09 or p.y < -0.03 or p.y > 1.86 or p.z < -0.16 or p.z > 0.081:
						sticks_out.append(p)
			most = maxi(most, count)
			looks[hash(made)] = true
		t.check(sticks_out.is_empty() and most > 0, "%s stand inside a shop's window (%d points do not: %s)" % [kind, sticks_out.size(), sticks_out.slice(0, 2)])
		t.check(most <= 220 * maxf(wide, 0.9), "%s are light enough to have in many windows (%d triangles)" % [kind, most])
		t.check(looks.size() == ShopWindow.VARIANTS, "and no two windows of %s side by side are the same" % kind)
	kit.collision.free()


## Every shop of a city has its own goods in its window, and one with another name for the
## same trade what the first of them has.
func _check_whose_goods(t: Node) -> void:
	t.small_bayport(false)  # (the whole city)
	for region_id: String in ["bayport", "jakarta"]:
		var cfg: Dictionary = Content.regions[region_id]["city"]
		var sells: Dictionary = cfg["buildings"]["sells"]
		var without := []
		for style: Dictionary in [cfg["buildings"]] + cfg.get("districts", {}).values().map(func(one: Dictionary) -> Dictionary: return one.get("buildings", {})):
			without.append_array(style.get("shop_names", []).filter(func(shop: String) -> bool: return not ShopWindow.WIDE.has(sells.get(shop, ""))))
		t.check(without.is_empty(), "every shop of %s has something of its own in its window (not: %s)" % [region_id, without])
	var city: Dictionary = Content.regions["bayport"]["city"]
	var wrong := []
	var renamed := 0
	var lots: RefCounted = load("res://core/city_lots.gd").new(city)
	for at: Vector2i in lots.blocks:
		for lot: Dictionary in lots.blocks[at]["lots"]:
			for first: String in city["names"]["others"]:
				if lot["kind"] == "shop" and lot["name"] in city["names"]["others"][first]:
					renamed += 1
					if lot.get("trade", "") != first:
						wrong.append(lot["name"])
	t.check(renamed > 20 and wrong.is_empty(), "the second bike shop has bikes too, whatever it is called (%d shops; not: %s)" % [renamed, wrong])
	t.small_bayport()


# --- Roads ----------------------------------------------------------------------------------

## The line along a road's edge has no corners in it, not where two roads go on as one
## another either; where they meet at an angle none runs over the other's asphalt.
func _check_roads(t: Node, main: Node) -> void:
	var white := Content.color("road_line")
	var lines := []  # of the paint along the edges, each piece: [from, to], along its middle
	var triangles := 0
	for road: MeshInstance3D in main.get_node("Roads").get_children():
		var arrays := road.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var c: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		triangles += v.size() / 3
		var painted := PackedVector3Array()  # (six points to a piece)
		for k in v.size():
			if absf(c[k].r - white.r) + absf(c[k].g - white.g) + absf(c[k].b - white.b) < 0.02:
				painted.append(v[k])
		for k in range(0, painted.size(), 6):
			lines.append([(painted[k] + painted[k + 2]) * 0.5, (painted[k + 1] + painted[k + 5]) * 0.5])
	var ends := {}  # what ends where, by the metre: [where, which way its line goes from there]
	var sharpest := 0.0
	var where := Vector3.ZERO
	var met := 0
	for line: Array in lines:
		for end in 2:
			var here: Vector3 = line[end]
			var way: Vector3 = line[1 - end] - here
			for x in [-1, 0, 1]:
				for z in [-1, 0, 1]:
					for other: Array in ends.get(Vector2i(floori(here.x) + x, floori(here.z) + z), []):
						if here.distance_to(other[0]) < 0.01:
							var turn := _turn(way, -other[1])
							met += 1
							if turn > sharpest:
								sharpest = turn
								where = here
			ends.get_or_add(Vector2i(floori(here.x), floori(here.z)), []).append([here, way])
	t.check(met > 500 and sharpest < 9.0, "no road's edge line has a corner in it (%d places, %.1f degrees at most, at %s)" % [met, sharpest, where])
	# (Every stretch of road by where it is, in cells no stretch is longer than.)
	var stretches := {}
	var count := 0
	for edge: Dictionary in main.world_gen.roads.edges:
		var points: PackedVector3Array = edge["points"]
		count += points.size() - 1
		for k in points.size() - 1:
			var a := Vector2(points[k].x, points[k].z)
			var b := Vector2(points[k + 1].x, points[k + 1].z)
			stretches.get_or_add(Vector2i(((a + b) * 0.5 / 16.0).floor()), []).append([a, b])
	# (Straight, the asphalt, its two edge lines and a dash are 8 triangles a stretch.)
	t.check(triangles < count * 10, "and the roads are drawn in no more pieces than their bends take (%.1f triangles a stretch of 8 m)" % (float(triangles) / count))
	var over := 0
	for line: Array in lines:
		var at := Vector2(line[0].x + line[1].x, line[0].z + line[1].z) * 0.5
		var cell := Vector2i((at / 16.0).floor())
		var nearest := INF
		for x in [-1, 0, 1]:
			for z in [-1, 0, 1]:
				for one: Array in stretches.get(cell + Vector2i(x, z), []):
					nearest = minf(nearest, at.distance_to(Geometry2D.get_closest_point_to_segment(at, one[0], one[1])))
		if nearest < main.world_gen.roads.HALF_WIDTH - 1.3:
			over += 1
			where = line[0]
	t.check(over == 0, "and none runs over a road's asphalt, where roads meet, share their way or part (%d of %d do, at %s)" % [over, lines.size(), where])


## How far apart two ways are, seen from above (degrees).
func _turn(a: Vector3, b: Vector3) -> float:
	if minf(a.length(), b.length()) < 0.02:
		return 0.0
	return absf(rad_to_deg(Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z))))


# --- What it takes to draw ------------------------------------------------------------------

func _print_kinds(region_id: String, cfg: Dictionary) -> void:
	var make := {
		"shophouse of 3 floors": func(kit: StreetKit) -> void: kit.ruko(5.7, 3, "SHOP"),
		"corner shophouse of 3 floors": func(kit: StreetKit) -> void: kit.ruko(5.7, 3, "SHOP", true),
		"tower 24 m high": func(kit: StreetKit) -> void: kit.tower(Vector3(9.5, 24, 9.5)),
		"tree": func(kit: StreetKit) -> void: kit.tree(Vector3.ZERO),
		"power pole": func(kit: StreetKit) -> void: kit.power_pole(Vector3.ZERO),
		"cables of one span": func(kit: StreetKit) -> void: kit.pole_cables(Vector3.ZERO, Vector3(17, 0, 0), Vector3(0, 0, 1)),
		"parked scooter": func(kit: StreetKit) -> void: kit.parked_scooter(Vector3.ZERO, 0.0),
		"kerb of one block": func(kit: StreetKit) -> void: CityBuilder._painted_curb(kit, 0, 0, 40, false),
		"road markings": func(kit: StreetKit) -> void: CityBuilder._road_markings(kit, 3, 3, 52.0, 12.0),
	}
	for what: String in make:
		var made := _alone(cfg.get("buildings", {}), make[what])
		var costs := []
		for layer in 4:
			var node: MeshInstance3D = made[1].build("Look", layer)
			costs.append(_cost(node).y)
			node.free()
		print("COST %s one %s: %d triangles, %d more close by, %d from afar, %d for its shadow" % [region_id, what, costs[0], costs[1], costs[2], costs[3]])
		made[2].free()


## Surfaces and triangles of a node and everything under it.
func _cost(node: Node) -> Vector2i:
	var out := Vector2i.ZERO
	for part in [node] + node.find_children("*", "MeshInstance3D", true, false):
		if part is MeshInstance3D and part.mesh:
			for i in part.mesh.get_surface_count():
				var points: int = part.mesh.surface_get_array_index_len(i)
				out += Vector2i(1, (points if points > 0 else part.mesh.surface_get_array_len(i)) / 3)
	return out


func _looks(city: Node3D) -> int:
	var out := []
	for part: MeshInstance3D in city.find_children("*", "MeshInstance3D", true, false):
		for i in part.mesh.get_surface_count():
			out.append(hash(part.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]))
	return out.hash()


# --- What play stands on --------------------------------------------------------------------

func _digest(city: Node3D) -> String:
	var out := PackedStringArray([_solids(city)])
	for what in ["shops", "counters", "parks", "landmarks", "home", "houses"]:
		out.append(var_to_str(city.get_meta(what)))
	for prop: Dictionary in city.get_meta("props"):
		if prop["kind"] in ["bin", "sign"]:
			out.append(var_to_str(prop))
	return "\n".join(out).md5_text()


func _solids(node: Node) -> String:
	var out := PackedStringArray()
	for one: CollisionShape3D in node.find_children("*", "CollisionShape3D", true, false):
		var size: Variant = one.shape.size if one.shape is BoxShape3D else one.shape.points
		out.append("%s %s" % [(one.transform * Vector3(0.1, 0.2, 0.3)).snapped(Vector3.ONE * 0.001), size])
	out.sort()
	return "\n".join(out)


## Where the shared dice are left after one of each thing.
func _dice() -> Array:
	var out := []
	for region_id in ["bayport", "jakarta"]:
		var style: Dictionary = Content.regions[region_id]["city"]["buildings"]
		var rng := RandomNumberGenerator.new()
		rng.seed = 77
		var kit := StreetKit.new(null, null, null, rng, style)
		kit.dry = true
		for make: Callable in [
				func() -> void: kit.ruko(5.7, 4, "SHOP"), func() -> void: kit.ruko(7.0, 3, "SHOP", true),
				func() -> void: kit.ruko(5.7, 2, "SHOP", false, true, true), func() -> void: kit.ruko(5.7, 3, "SHOP", false, false, true),
				func() -> void: kit.home(5.7, 3, "SHOP", 2), func() -> void: kit.other_home(5.7, 4, "SHOP", 2),
				func() -> void: kit.tower(Vector3(9.5, 24, 9.5)), func() -> void: kit.house(8.0, 9.0, 2),
				func() -> void: kit.tree(Vector3.ZERO), func() -> void: kit.parked_scooter(Vector3.ZERO, 0.0)]:
			make.call()
			out.append(rng.state)
	return out
