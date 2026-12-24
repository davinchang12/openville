extends RefCounted
## Builds the city from a region's "city" settings: roads with painted curbs and crossings,
## raised sidewalks, rows of shophouses around every block, power lines, trees and parked
## scooters.
##
## The layout is deterministic (seeded), so every player with the same region data gets the
## same city. That is what lets save files store only *changes* instead of the whole world.
##
## Grid: roads are centered on x/z = i * cell (cell = block_size + road_width). Block (i, j)
## spans [i * cell + road/2, (i + 1) * cell - road/2] on each axis.

const MeshBatcher := preload("res://core/mesh_batcher.gd")
const StreetKit := preload("res://core/street_kit.gd")
const CityShapes := preload("res://core/city_shapes.gd")
const CityPlan := preload("res://core/city_plan.gd")
const CityLots := preload("res://core/city_lots.gd")
const CityStream := preload("res://core/city_stream.gd")
const SunShade := preload("res://core/sun_shade.gd")

const CURB_HEIGHT := CityPlan.CURB_HEIGHT
## How round a sidewalk's corners are. (What you walk on stays square: see ground_height().)
const CURB_RADIUS := 2.0
## Past this distance a block is drawn plain (see MeshBatcher.build_with_far). A window is
## two or three pixels wide there.
const DETAIL_RANGE := 230.0


## Height of the walkable surface at a position: sidewalks are raised, roads are not.
static func ground_height(cfg: Dictionary, pos: Vector3) -> float:
	return CityPlan.of(cfg).ground_height(pos)


## The box the city lies in, for flattening the terrain.
static func footprint(cfg: Dictionary) -> Rect2:
	return CityPlan.of(cfg).bounds()


## Where the city's roads reach its edge, pointing outward: [{pos, dir}].
static func gates(cfg: Dictionary) -> Array:
	return CityPlan.of(cfg).gates


## A city with a "plan" is a city_stream.gd: known all at once and built as you come near.
static func build(cfg: Dictionary, avoid: Array[Vector3] = []) -> Node3D:
	if cfg.has("plan"):
		return _streamed(cfg, avoid)
	var root := Node3D.new()
	root.name = "City"
	var collision := StaticBody3D.new()
	collision.name = "CityCollision"
	root.add_child(collision)
	var labels := Node3D.new()
	labels.name = "Signs"
	root.add_child(labels)

	var blocks_x := int(cfg.get("blocks_x", 3))
	var blocks_z := int(cfg.get("blocks_z", 3))
	var block := float(cfg.get("block_size", 40.0))
	var road := float(cfg.get("road_width", 12.0))
	var walk := float(cfg.get("sidewalk_width", 3.0))
	var cell := block + road
	var style: Dictionary = cfg.get("buildings", {})
	var park_chance := float(cfg.get("park_chance", 0.1))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(cfg.get("seed", 1))

	# --- Ground, roads, sidewalks ---------------------------------------------------------
	var ground := MeshBatcher.new()
	var g := StreetKit.new(ground, collision, labels, rng, style)
	# The playable grid is surrounded by a ring of "edge" blocks (buildings facing inward),
	# so the city never ends in an empty field.
	var min_xz := -cell + road * 0.5
	var max_x := (blocks_x + 1) * cell - road * 0.5
	var max_z := (blocks_z + 1) * cell - road * 0.5
	# Standalone cities (no world around them) get a grass margin, invisible walls and a
	# painted skyline. Cities placed in a generated world sit on its terrain instead.
	var standalone := bool(cfg.get("standalone", true))
	var margin := 30.0 if standalone else 0.0
	var size_x := max_x - min_xz
	var size_z := max_z - min_xz
	var center := Vector3((min_xz + max_x) * 0.5, 0, (min_xz + max_z) * 0.5)
	if standalone:
		g.add("box", Vector3(size_x + margin * 2, 0.1, size_z + margin * 2), center + Vector3(0, -0.07, 0), "grass", "foliage")
	g.add("box", Vector3(size_x, 0.1, size_z), center + Vector3(0, -0.05, 0), "asphalt", "asphalt")
	g.solid(Vector3(size_x + margin * 2, 1.0, size_z + margin * 2), center + Vector3(0, -0.5, 0))
	if standalone:
		var wall_h := 6.0
		var outer_x := size_x + margin * 2
		var outer_z := size_z + margin * 2
		g.solid(Vector3(outer_x, wall_h, 1), center + Vector3(0, wall_h * 0.5, outer_z * 0.5))
		g.solid(Vector3(outer_x, wall_h, 1), center + Vector3(0, wall_h * 0.5, -outer_z * 0.5))
		g.solid(Vector3(1, wall_h, outer_z), center + Vector3(outer_x * 0.5, wall_h * 0.5, 0))
		g.solid(Vector3(1, wall_h, outer_z), center + Vector3(-outer_x * 0.5, wall_h * 0.5, 0))

	for ix in range(-1, blocks_x + 1):
		for iz in range(-1, blocks_z + 1):
			var x0 := ix * cell + road * 0.5
			var z0 := iz * cell + road * 0.5
			_sidewalk_collision(collision, x0, z0, block)
	_road_markings(g, blocks_x, blocks_z, cell, road)
	if standalone:
		_skyline(g, rng, center, maxf(size_x, size_z))
	var ground_mesh := ground.build("Ground")
	ground_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # (it lies flat)
	root.add_child(ground_mesh)

	# --- Blocks: one mesh per block so off-screen blocks are culled -------------------------
	var names: Array = style.get("shop_names", ["SHOP"]).duplicate()
	var name_index := 0
	# Every shop's name and the sidewalk spot in front of it (used for delivery jobs).
	var shops: Array[Dictionary] = []
	root.set_meta("shops", shops)
	# Walk-in shops: {shop, item, hours, counter, clerk, way, block, door: Transform3D}.
	var counters: Array[Dictionary] = []
	root.set_meta("counters", counters)
	# Knockable street props: {kind, pos, yaw}.
	var props: Array[Dictionary] = []
	root.set_meta("props", props)
	# Park blocks (their grassy inner area), for the maps.
	var parks: Array[Rect2] = []
	root.set_meta("parks", parks)
	# Landmarks (police station, hospital): {role, name, pos (sidewalk in front), yaw}.
	var landmarks: Array[Dictionary] = []
	root.set_meta("landmarks", landmarks)
	# Landmarks with a room of their own behind the door ("interior", see core/interior.gd):
	# {role, facade: Transform3D, width, depth, interior}.
	var halls: Array[Dictionary] = []
	root.set_meta("halls", halls)
	# The player's home, when the region has one ("home": {"block": [x, z]}): the first
	# shophouse in that block that is not on a corner, a landmark or a walk-in shop (so no
	# shop or landmark moves). {facade: Transform3D, width, block: Vector2i}, or {}.
	var home := {}
	var home_cfg: Dictionary = cfg.get("home", {})
	var home_block := Vector2i(int(home_cfg["block"][0]), int(home_cfg["block"][1])) if home_cfg.has("block") else Vector2i(-2, -2)
	# Someone else's homes, one in each block the region names ("houses": {"blocks":
	# [[x, z], ...]}): the first shophouse there that is not on a corner, a landmark, a
	# walk-in shop or your home. [{facade: Transform3D, width, block: Vector2i, key}].
	var houses: Array[Dictionary] = []
	root.set_meta("houses", houses)
	var house_blocks: Array[Vector2i] = []
	for hb in cfg.get("houses", {}).get("blocks", []):
		house_blocks.append(Vector2i(int(hb[0]), int(hb[1])))
	var floors: Array = style.get("floors", [1, 3])
	for ix in range(-1, blocks_x + 1):
		for iz in range(-1, blocks_z + 1):
			var batch := MeshBatcher.new()
			batch.sorts = true
			var kit := StreetKit.new(batch, collision, labels, rng, style)
			var x0 := ix * cell + road * 0.5
			var z0 := iz * cell + road * 0.5
			var ix0 := x0 + walk
			var iz0 := z0 + walk
			var inner := block - walk * 2.0
			var ring := ix < 0 or iz < 0 or ix >= blocks_x or iz >= blocks_z
			_sidewalk(kit, x0, z0, block, walk)
			_painted_curb(kit, x0, z0, block, String(style.get("curb", "painted")) == "painted")
			if ring:
				name_index = _edge_block(kit, rng, ix, iz, blocks_x, blocks_z, ix0, iz0, inner, floors, names, name_index, shops)
				kit.dress_sides()
				root.add_child(_with_shade(batch.build_with_far("Edge_%d_%d" % [ix, iz], DETAIL_RANGE)))
				var occ := kit.build_occluder()
				if occ:
					root.add_child(occ)
				continue
			if rng.randf() < park_chance:
				parks.append(Rect2(ix0, iz0, inner, inner))
				kit.add("box", Vector3(inner, 0.04, inner), Vector3(ix0 + inner * 0.5, CURB_HEIGHT + 0.02, iz0 + inner * 0.5), "grass", "foliage")
				_park(kit, Vector3(ix0 + inner * 0.5, CURB_HEIGHT, iz0 + inner * 0.5), inner)
				for t in 6:
					kit.tree(Vector3(ix0 + rng.randf_range(3, inner - 3), CURB_HEIGHT, iz0 + rng.randf_range(3, inner - 3)))
			else:
				var depth := 12.0
				# Rows on all four sides. North/south rows run the full width; east/west rows
				# fill the gap between them.
				var rows := [
					{"start": Vector3(ix0, 0, iz0), "dir": Vector3.RIGHT, "yaw": 0.0, "length": inner},
					{"start": Vector3(ix0 + inner, 0, iz0 + inner), "dir": Vector3.LEFT, "yaw": 180.0, "length": inner},
					{"start": Vector3(ix0, 0, iz0 + inner - depth), "dir": Vector3.BACK * -1.0, "yaw": 90.0, "length": inner - depth * 2.0},
					{"start": Vector3(ix0 + inner, 0, iz0 + depth), "dir": Vector3.BACK, "yaw": -90.0, "length": inner - depth * 2.0},
				]
				for row in rows:
					var length: float = row["length"]
					var count := maxi(1, int(round(length / 5.6)))
					var w := length / count
					for k in count:
						var pos: Vector3 = row["start"] + row["dir"] * (w * (k + 0.5))
						pos.y = CURB_HEIGHT
						kit.push(StreetKit.at(pos, row["yaw"]))
						# The first and last shophouse of the long rows stand on a corner: their
						# side wall faces a street, so it gets windows and a side shop too.
						var corner: bool = row["yaw"] == 0.0 or row["yaw"] == 180.0
						var shop_name := String(names[name_index % names.size()])
						var landmark := _claim_landmark(cfg, landmarks, Vector2i(ix, iz))
						if not landmark.is_empty():
							shop_name = String(landmark["name"])
							_record_landmark(landmarks, landmark, pos, row["yaw"])
						var walk_in := _claim_walk_in(cfg, counters, shop_name)
						var storeys := rng.randi_range(int(floors[0]), int(floors[1]))
						var block_at := Vector2i(ix, iz)
						var plain: bool = landmark.is_empty() and not walk_in and not (corner and (k == 0 or k == count - 1))
						var lived_in := false
						if home.is_empty() and block_at == home_block and plain:
							# Built from the same draws as the shophouse it replaces (see StreetKit.home).
							kit.home(w, storeys, shop_name, k + 1)
							home = {"facade": StreetKit.at(pos, row["yaw"]), "width": w, "block": block_at}
							lived_in = true
						elif plain and house_blocks.has(block_at) and not houses.any(func(hs: Dictionary) -> bool: return hs["block"] == block_at):
							# (As the home: built from the same draws as the shophouse it replaces.)
							kit.other_home(w, storeys, shop_name, k + 1)
							houses.append({"facade": StreetKit.at(pos, row["yaw"]), "width": w, "block": block_at, "key": "house:%d,%d" % [ix, iz]})
							lived_in = true
						else:
							var hall := String(landmark.get("interior", ""))
							kit.ruko(w, storeys, shop_name, corner and k == 0, corner and k == count - 1, walk_in, "", "hall" if hall != "" else "shutter")
							if hall != "":
								halls.append({"role": landmark["role"], "facade": StreetKit.at(pos, row["yaw"]), "width": w, "depth": depth, "interior": hall})
						# (A home is no shop: no job or fare goes to it. Both draw from dice of
						# their own, so one shop fewer changes nothing else.)
						if not lived_in:
							_record_shop(shops, shop_name, pos, row["yaw"])
						if walk_in:
							_record_counter(cfg, counters, shop_name, StreetKit.at(pos, row["yaw"]), w, Vector2i(ix, iz))
						name_index += 1
						kit.pop()
				var core := inner - depth * 2.0
				if core > 2.0 and rng.randf() < float(style.get("tower_chance", 0.6)):
					kit.push(StreetKit.at(Vector3(ix0 + inner * 0.5, CURB_HEIGHT, iz0 + inner * 0.5)))
					kit.tower(Vector3(core - 0.5, rng.randf_range(14, 34), core - 0.5))
					kit.pop()
			kit.dress_sides()
			_street_furniture(kit, rng, x0, z0, block, walk, avoid, props, counters,
					home if Vector2i(ix, iz) == home_block else {})
			root.add_child(_with_shade(batch.build_with_far("Block_%d_%d" % [ix, iz], DETAIL_RANGE)))
			var occ := kit.build_occluder()
			if occ:
				root.add_child(occ)
	root.set_meta("home", home)
	return root


## The big masses of a block throw their shade on the ground where there is no shadow map.
static func _with_shade(block: Node3D) -> Node3D:
	if block.has_node("Shade"):
		block.add_child(SunShade.thrown((block.get_node("Shade") as MeshInstance3D).mesh))
	return block


static func _streamed(cfg: Dictionary, avoid: Array[Vector3]) -> Node3D:
	var lots := CityLots.new(cfg, avoid)
	var root := CityStream.new()
	root.setup(lots)
	root.set_meta("shops", lots.shops)
	root.set_meta("counters", lots.counters)
	root.set_meta("props", [])  # (they come and go with their blocks)
	root.set_meta("parks", lots.parks)
	root.set_meta("landmarks", lots.landmarks)
	root.set_meta("halls", lots.halls)
	root.set_meta("houses", lots.houses)
	root.set_meta("home", lots.home)
	return root


## The region's city "landmarks" ([{name, role, block: [x, z]}]) take over the first
## shophouse in their block, or in the next built-up block if that one is a park.
static func _claim_landmark(cfg: Dictionary, landmarks: Array[Dictionary], at: Vector2i) -> Dictionary:
	var blocks_z := int(cfg.get("blocks_z", 3))
	for spec in cfg.get("landmarks", []):
		var placed := false
		for l in landmarks:
			placed = placed or l["role"] == spec["role"]
		var want := Vector2i(int(spec["block"][0]), int(spec["block"][1]))
		if not placed and at.x * blocks_z + at.y >= want.x * blocks_z + want.y:
			return spec
	return {}


static func _record_landmark(landmarks: Array[Dictionary], spec: Dictionary, facade: Vector3, yaw: float) -> void:
	var forward := Vector3(-sin(deg_to_rad(yaw)), 0, -cos(deg_to_rad(yaw)))
	landmarks.append({"role": String(spec["role"]), "name": String(spec["name"]), "pos": facade + forward * 2.0, "yaw": deg_to_rad(yaw)})


## True the first time a shop name with "walk_in" in the region's city "shops" table comes
## up: that one shophouse gets a room you can enter.
static func _claim_walk_in(cfg: Dictionary, counters: Array[Dictionary], shop_name: String) -> bool:
	var spec: Dictionary = cfg.get("shops", {}).get(shop_name, {})
	if not spec.get("walk_in", false):
		return false
	for c in counters:
		if c["shop"] == shop_name:
			return false
	return true


## "clerk": where the clerk stands; "way": from there to just outside the door (see
## StreetKit.shop_way); "block": the block the shop is on.
static func _record_counter(cfg: Dictionary, counters: Array[Dictionary], shop_name: String, facade: Transform3D, width: float, block: Vector2i) -> void:
	var spec: Dictionary = cfg.get("shops", {}).get(shop_name, {})
	var way: Array = StreetKit.shop_way(width).map(func(point: Vector3) -> Vector3: return facade * point)
	counters.append({
		"shop": shop_name,
		"item": String(spec.get("counter", "")),
		"hours": spec.get("hours", cfg.get("default_hours", [9, 18])),
		"counter": facade * Vector3(-0.3, 1.0, StreetKit.SHOP_COUNTER_Z + 0.25),
		"clerk": way[0],
		"way": way,
		"block": block,
		"door": facade * Transform3D(Basis(), Vector3(0, 1.4, -0.03)),
		"yaw": facade.basis.get_euler().y,
	})


static func _record_shop(shops: Array[Dictionary], shop_name: String, facade: Vector3, yaw: float) -> void:
	var forward := Vector3(-sin(deg_to_rad(yaw)), 0, -cos(deg_to_rad(yaw)))
	shops.append({"name": shop_name, "pos": facade + forward * 1.6})


## Edge blocks: a full row of shophouses facing the playable grid, taller buildings behind.
static func _edge_block(kit: StreetKit, rng: RandomNumberGenerator, ix: int, iz: int, blocks_x: int, blocks_z: int,
		ix0: float, iz0: float, inner: float, floors: Array, names: Array, name_index: int, shops: Array[Dictionary]) -> int:
	var row := {}
	if ix == -1 and iz >= 0 and iz < blocks_z:
		row = {"start": Vector3(ix0 + inner, 0, iz0), "dir": Vector3.BACK, "yaw": -90.0}
	elif ix == blocks_x and iz >= 0 and iz < blocks_z:
		row = {"start": Vector3(ix0, 0, iz0 + inner), "dir": Vector3.FORWARD, "yaw": 90.0}
	elif iz == -1 and ix >= 0 and ix < blocks_x:
		row = {"start": Vector3(ix0 + inner, 0, iz0 + inner), "dir": Vector3.LEFT, "yaw": 180.0}
	elif iz == blocks_z and ix >= 0 and ix < blocks_x:
		row = {"start": Vector3(ix0, 0, iz0), "dir": Vector3.RIGHT, "yaw": 0.0}
	if not row.is_empty():
		var count := maxi(1, int(round(inner / 5.6)))
		var w := inner / count
		for k in count:
			var pos: Vector3 = row["start"] + row["dir"] * (w * (k + 0.5))
			pos.y = CURB_HEIGHT
			kit.push(StreetKit.at(pos, row["yaw"]))
			kit.ruko(w, rng.randi_range(int(floors[0]), int(floors[1])), String(names[name_index % names.size()]))
			_record_shop(shops, String(names[name_index % names.size()]), pos, row["yaw"])
			name_index += 1
			kit.pop()
	# Taller buildings fill the rest of the block (behind the row, or the whole corner block).
	var spots := [Vector3(0.3, 0, 0.3), Vector3(0.72, 0, 0.3), Vector3(0.3, 0, 0.72), Vector3(0.72, 0, 0.72)]
	for spot in spots:
		var p := Vector3(ix0 + inner * spot.x, CURB_HEIGHT, iz0 + inner * spot.z)
		# Leave the street-facing row clear.
		if not row.is_empty():
			var facade: Vector3 = row["start"]
			var normal := Vector3(-row["dir"].z, 0, row["dir"].x)  # points into the block
			if (p - facade).dot(normal) < 15.0:
				continue
		kit.push(StreetKit.at(p))
		kit.tower(Vector3(rng.randf_range(9, 13), rng.randf_range(12, 40), rng.randf_range(9, 13)))
		kit.pop()
	return name_index


## Distant towers all around, so the horizon reads as a big city. Visual only.
static func _skyline(g: StreetKit, rng: RandomNumberGenerator, center: Vector3, city_size: float) -> void:
	for i in 70:
		var angle := rng.randf() * TAU
		var distance := city_size * 0.8 + rng.randf_range(40, 240)
		var pos := center + Vector3(cos(angle), 0, sin(angle)) * distance
		var size := Vector3(rng.randf_range(16, 32), rng.randf_range(25, 110), rng.randf_range(16, 32))
		var tone := Color.from_hsv(0.58 + rng.randf_range(-0.04, 0.04), rng.randf_range(0.06, 0.18), rng.randf_range(0.5, 0.78))
		g.add("box", size, pos + Vector3(0, size.y * 0.5, 0), tone, "glass")
		var floors := int(size.y / 6.0)
		for f in floors:
			if rng.randf() < 0.5:
				g.add("box", size + Vector3(0.1, -size.y + 1.2, 0.1), pos + Vector3(0, 3.0 + f * 6.0, 0), "glass", "window")


## Raised sidewalk collision with sloped edges, so people and vehicles roll up the curb
## instead of getting stuck on a 15 cm step.
static func _sidewalk_collision(body: StaticBody3D, x0: float, z0: float, block: float) -> void:
	var slope := 0.35
	var top := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(block - slope * 2, CURB_HEIGHT, block - slope * 2)
	top.shape = box
	top.position = Vector3(x0 + block * 0.5, CURB_HEIGHT * 0.5, z0 + block * 0.5)
	body.add_child(top)
	var x1 := x0 + block
	var z1 := z0 + block
	var h := CURB_HEIGHT
	var wedges := [
		[Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x0 + slope, h, z0 + slope), Vector3(x1 - slope, h, z0 + slope), Vector3(x0 + slope, 0, z0 + slope), Vector3(x1 - slope, 0, z0 + slope)],
		[Vector3(x0, 0, z1), Vector3(x1, 0, z1), Vector3(x0 + slope, h, z1 - slope), Vector3(x1 - slope, h, z1 - slope), Vector3(x0 + slope, 0, z1 - slope), Vector3(x1 - slope, 0, z1 - slope)],
		[Vector3(x0, 0, z0), Vector3(x0, 0, z1), Vector3(x0 + slope, h, z0 + slope), Vector3(x0 + slope, h, z1 - slope), Vector3(x0 + slope, 0, z0 + slope), Vector3(x0 + slope, 0, z1 - slope)],
		[Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x1 - slope, h, z0 + slope), Vector3(x1 - slope, h, z1 - slope), Vector3(x1 - slope, 0, z0 + slope), Vector3(x1 - slope, 0, z1 - slope)],
	]
	for points in wedges:
		var shape := ConvexPolygonShape3D.new()
		shape.points = PackedVector3Array(points)
		var node := CollisionShape3D.new()
		node.shape = shape
		body.add_child(node)


## The paving of a block, its corners rounded, with joints between the slabs close by.
static func _sidewalk(kit: StreetKit, x0: float, z0: float, block: float, walk: float) -> void:
	var middle := Transform3D(Basis(), Vector3(x0 + block * 0.5, 0, z0 + block * 0.5))
	var paving := Content.color("sidewalk").lerp(Color("d8cbb4"), 0.45)
	var slab: Array = CityShapes.keep(["sidewalk", block], func() -> Array:
		return CityShapes.extrude(CityShapes.plan(block, block, [CURB_RADIUS, CURB_RADIUS, CURB_RADIUS, CURB_RADIUS]), 0.0, CURB_HEIGHT))
	kit.put(slab, middle, paving)
	kit.put(slab, middle, paving, "paint", StreetKit.FAR)
	var joints: Array = CityShapes.keep(["joints", block, walk], func() -> Array:
		var parts := []
		for side in 4:
			var turn := Transform3D(Basis(Vector3.UP, side * PI * 0.5), Vector3.ZERO)
			for k in range(1, int(block / 1.5)):
				parts.append([StreetKit.unit("slab"), turn * StreetKit.sized(Vector3(0.025, 1, walk - 0.25), Vector3(-block * 0.5 + k * 1.5, 0, -block * 0.5 + 0.2 + (walk - 0.25) * 0.5)), Color.WHITE])
			parts.append([StreetKit.unit("slab"), turn * StreetKit.sized(Vector3(block - walk, 1, 0.025), Vector3(0, 0, -block * 0.5 + walk * 0.55)), Color.WHITE])
		var all: Array = StreetKit.joined(parts)
		return [all[0], all[1]])
	kit.put(joints, middle.translated(Vector3(0, CURB_HEIGHT + 0.006, 0)), paving.darkened(0.22), "paint", StreetKit.FINE)


static func _painted_curb(kit: StreetKit, x0: float, z0: float, block: float, painted: bool) -> void:
	var stripes := [Content.color("white"), Content.color("dark")] if painted else [Content.color("concrete").lightened(0.25)]
	var kerb: Array = CityShapes.keep(["kerb", block, painted], func() -> Array:
		var outline: Array = CityShapes.plan(block, block, [CURB_RADIUS, CURB_RADIUS, CURB_RADIUS, CURB_RADIUS])
		return CityShapes.rim(CityShapes.divided(outline, 1.0) if painted else outline, 0.2, 0.0, CURB_HEIGHT + 0.02, stripes))
	kit.put(kerb, Transform3D(Basis(), Vector3(x0 + block * 0.5, 0, z0 + block * 0.5)), Color.WHITE)


## A park's paths: a round place in the middle and a way out to each side.
static func _park(kit: StreetKit, middle: Vector3, inner: float) -> void:
	var gravel := Color("d9c7a0")
	for turned in 2:
		kit.flat(Vector2(2.6, inner) if turned == 0 else Vector2(inner, 2.6), middle + Vector3(0, 0.05 + turned * 0.004, 0), gravel)
	kit.put(CityShapes.keep(["round place"], func() -> Array: return CityShapes.extrude(CityShapes.circle(11.0, 20), 0.0, 0.065)), Transform3D(Basis(), middle), gravel)
	kit.put(CityShapes.keep(["round bed"], func() -> Array: return CityShapes.extrude(CityShapes.circle(3.6, 16), 0.0, 0.42)), Transform3D(Basis(), middle), Color("e9e2d2"))
	for k in 7:
		var out := Vector3(cos(k * TAU / 7.0), 0, sin(k * TAU / 7.0)) * 1.05
		kit.put(StreetKit.unit("bush"), StreetKit.sized(Vector3(1.1, 0.9, 1.1), middle + out + Vector3(0, 0.55, 0)), [Color("4c8a3d"), Color("e0567a"), Color("5a9a45")][k % 3], "foliage")


static func _road_markings(g: StreetKit, blocks_x: int, blocks_z: int, cell: float, road: float) -> void:
	var length_x := blocks_x * cell
	var length_z := blocks_z * cell
	var spacing := 5.0
	for i in blocks_x + 1:
		var z := road * 0.5
		while z < length_z - road * 0.5:
			if fposmod(z, cell) > road * 0.5 + 4.0 and fposmod(z, cell) < cell - road * 0.5 - 1.0:
				g.flat(Vector2(0.14, 2.4), Vector3(i * cell, 0.012, z), "road_line")
			z += spacing
	for j in blocks_z + 1:
		var x := road * 0.5
		while x < length_x - road * 0.5:
			if fposmod(x, cell) > road * 0.5 + 4.0 and fposmod(x, cell) < cell - road * 0.5 - 1.0:
				g.flat(Vector2(2.4, 0.14), Vector3(x, 0.012, j * cell), "road_line")
			x += spacing
	# Zebra crossings next to every intersection, of paint that many have walked on.
	var stripes := int((road - 1.2) / 1.0)
	for i in blocks_x + 1:
		for j in blocks_z:
			var z := j * cell + road * 0.5 + 2.0
			for k in stripes:
				g.flat(Vector2(0.6, 3.0), Vector3(i * cell - road * 0.5 + 1.1 + k, 0.013, z), "#d4d4cd")
	for j in blocks_z + 1:
		for i in blocks_x:
			var x := i * cell + road * 0.5 + 2.0
			for k in stripes:
				g.flat(Vector2(3.0, 0.6), Vector3(x, 0.013, j * cell - road * 0.5 + 1.1 + k), "#d4d4cd")


## True when a spot is in the way of a car going from the road into the home's garage:
## in front of the shutter's opening (a metre spare either side), between the curb and the
## facade. False without a home.
static func _in_home_way(home: Dictionary, spot: Vector3, walk: float) -> bool:
	if home.is_empty():
		return false
	var local: Vector3 = (home["facade"] as Transform3D).affine_inverse() * spot
	var reach: float = StreetKit.home_layout(float(home["width"]))["shutter_width"] * 0.5 + 1.0
	return absf(local.x) < reach and local.z < 0.0 and local.z > -walk - 0.5


## A power pole in the home's car way steps along the curb to just outside it (the nearer
## side), with its lamp and cables: moved, not left out, so the line and the rng are as
## they would be.
static func _aside_of_home(home: Dictionary, pole: Vector3, walk: float) -> Vector3:
	if not _in_home_way(home, pole, walk):
		return pole
	var facade: Transform3D = home["facade"]
	var local := facade.affine_inverse() * pole
	local.x = signf(local.x if local.x != 0.0 else 1.0) * (StreetKit.home_layout(float(home["width"]))["shutter_width"] * 0.5 + 1.2)
	return facade * local


static func _clear_of(pos: Vector3, avoid: Array[Vector3], radius: float) -> bool:
	for a in avoid:
		if Vector2(a.x - pos.x, a.z - pos.z).length() < radius:
			return false
	return true


## Power poles and cables along the south and west edges, trees along the north and east
## edges, and scooters parked at the curb. home: the player's home if it is on this block
## (see build()): nothing stands in front of its shutter.
static func _street_furniture(kit: StreetKit, rng: RandomNumberGenerator, x0: float, z0: float, block: float, walk: float, avoid: Array[Vector3], props: Array[Dictionary] = [], counters: Array[Dictionary] = [], home: Dictionary = {}) -> void:
	# Props keep clear of the walk-in shops' doors, and of the home's shutter.
	var doors: Array[Vector3] = []
	for c in counters:
		doors.append((c["door"] as Transform3D).origin)
	if not home.is_empty():
		doors.append((home["facade"] as Transform3D).origin)
	# Where the benches and planters are: no scooter is parked in one.
	var placed: Array[Vector3] = []
	var h := CURB_HEIGHT
	var edges := [
		{"from": Vector3(x0 + 3, h, z0 + 0.5), "to": Vector3(x0 + block - 3, h, z0 + 0.5), "facade": Vector3(0, 0, walk - 0.5)},
		{"from": Vector3(x0 + 0.5, h, z0 + block - 3), "to": Vector3(x0 + 0.5, h, z0 + 3), "facade": Vector3(walk - 0.5, 0, 0)},
	]
	for edge in edges:
		var a: Vector3 = edge["from"]
		var b: Vector3 = edge["to"]
		var poles: Array[Vector3] = []
		for k in 3:
			var p := a.lerp(b, k / 2.0)
			if _clear_of(p, avoid, 2.5):
				p = _aside_of_home(home, p, walk)
				kit.power_pole(p)
				poles.append(p)
		var along := (b - a).normalized()
		var across := Vector3(-along.z, 0, along.x)
		for k in poles.size() - 1:
			kit.pole_cables(poles[k], poles[k + 1], across)
		for p in poles:
			kit.street_lamp(p, -(edge["facade"] as Vector3).normalized())
		# Bins between the poles, a step in from the curb.
		var inward := (edge["facade"] as Vector3).normalized()
		for t in [0.25, 0.75]:
			var spot := a.lerp(b, t) + inward * 0.6
			if _clear_of(spot, avoid, 2.0) and _clear_of(spot, doors, 4.5):
				props.append({"kind": "bin", "pos": spot, "yaw": fposmod(spot.x * 37.0 + spot.z * 11.0, 360.0)})  # not rng: keeps the city's layout
		# And between those, what the region has on its sidewalks, close to the curb.
		for t: float in [0.12, 0.37, 0.63, 0.88]:
			var spot := a.lerp(b, t) + inward * 0.35
			kit.push(StreetKit.at(spot))
			var own := kit.own_dice("furniture")
			var kind := String(kit.pick_own(own, "street_furniture", ["planter"]))
			kit.pop()
			if own.randf() < 0.55 and _clear_of(spot, avoid, 3.0) and _clear_of(spot, doors, 4.5) and _clear_of(spot, poles, 1.8):
				props.append({"kind": kind, "pos": spot, "yaw": rad_to_deg(atan2(inward.x, inward.z))})
				placed.append(spot)
		var drops := int(kit.style.get("service_drops", 2))
		for p in poles:
			for k in drops:
				var target: Vector3 = p + edge["facade"] + along * rng.randf_range(-4.0, 4.0)
				target.y = rng.randf_range(4.4, 5.4)
				kit.cable(p + Vector3(0, 7.0, 0), target, 0.4, 0.02)
	# A sign post at the block's corner by the crossing.
	var corner := Vector3(x0 + 1.2, h, z0 + 1.2)
	if _clear_of(corner, avoid, 2.0) and _clear_of(corner, doors, 4.5):
		props.append({"kind": "sign", "pos": corner, "yaw": 45.0})
	# Trees near the curb on the other two edges.
	for k in 3:
		var tree_spots := [[Vector3(x0 + 8 + k * 12, h, z0 + block - 1.0), Vector3.BACK], [Vector3(x0 + block - 1.0, h, z0 + 8 + k * 12), Vector3.RIGHT]]
		for tree_spot: Array in tree_spots:
			var spot: Vector3 = tree_spot[0]
			if rng.randf() < 0.55 and _clear_of(spot, avoid, 2.5):
				# One in front of the home's shutter is drawn but not built (dry), so the
				# rng moves on as it would have.
				kit.dry = _in_home_way(home, spot, walk)
				kit.tree(spot, tree_spot[1])
				kit.dry = false
	# Scooters parked at the curb in small groups.
	for k in rng.randi_range(1, 3):
		var south := rng.randf() < 0.5
		var start := Vector3(x0 + rng.randf_range(4, block - 8), h, z0 + 1.4) if south else Vector3(x0 + 1.4, h, z0 + rng.randf_range(4, block - 8))
		for j in rng.randi_range(2, 4):
			var pos := start + (Vector3(0.9 * j, 0, 0) if south else Vector3(0, 0, 0.9 * j))
			if _clear_of(pos, avoid, 3.0):
				var yaw := (25.0 if south else -65.0) + rng.randf_range(-8, 8)
				kit.dry = _in_home_way(home, pos, walk) or not _clear_of(pos, placed, 1.3)  # (as the trees)
				kit.parked_scooter(pos, yaw)
				kit.dry = false
