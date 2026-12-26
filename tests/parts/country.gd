extends RefCounted
## What grows out of town (content/base/plants/, core/plants.gd, core/undergrowth.gd): many
## kinds, each where it belongs, the same every time, and never in anyone's way. And what
## stands along the roads there (core/roadside.gd).

const Tile := preload("res://core/terrain_tile.gd")
const Terrain := preload("res://core/terrain.gd")
const Plants := preload("res://core/plants.gd")
const Undergrowth := preload("res://core/undergrowth.gd")
const RoadNetwork := preload("res://core/road_network.gd")
const RailLine := preload("res://core/rail_line.gd")
const Places := preload("res://core/places.gd")
const Roadside := preload("res://core/roadside.gd")
const Prop := preload("res://core/prop.gd")
const Leaves := preload("res://core/leaves.gd")

## What says where something is out there (core/places.gd, core/town_places.gd).
const NAMES := ["coast", "round", "yard", "town", "station"]

var t: Node
var world: Node
var gen: RefCounted
var tiles: Dictionary = {}  # Vector2i -> Tile, worked out when first asked for


func run(kit: Node) -> void:
	t = kit
	world = await t.world()
	gen = world.world_gen
	_kinds()
	_leaves_and_sky()
	_the_same()
	_in_nobodys_way()
	_not_where_you_are_set_down()
	_where_they_belong()
	_trees_near()
	await _by_the_road()
	await _low_growth()


func tile_at(at: Vector2) -> Tile:
	var key := Vector2i((at / Terrain.TILE).floor())
	if not tiles.has(key):
		var tile := Tile.new(gen, key, Terrain.TILE, Terrain.NEAR_CELLS, [1], Terrain.NEAR_SKIRT, true)
		tile.advance()
		tiles[key] = tile
	return tiles[key]


## Every tree of a tile: {id, at, wide (of its trunk)}.
func trees_of(tile: Tile) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in tile.plants:
		var trunk: float = Plants.trees()[id]["trunk"]
		for square: PackedFloat32Array in tile.plants[id]:
			for i in range(0, square.size(), 16):
				out.append({"id": id, "at": Vector2(square[i + 3], square[i + 11]), "over": square[i + 7] - gen.sea_level, "wide": trunk * Vector2(square[i], square[i + 8]).length()})
	return out


func _kinds() -> void:
	for id: String in Plants.trees():
		var near := Plants.mesh(id, true)
		var cost := near.surface_get_array_index_len(0) / 3
		var tall := near.custom_aabb.end.y
		t.check(near.get_surface_count() == 1 and cost <= 1300, "%s is one draw of %d triangles" % [id, cost])
		if Plants.trees()[id].has("outline"):
			var far := Plants.mesh(id, false)
			t.check(absf(tall - far.custom_aabb.end.y) < 1.3 and absf(near.custom_aabb.size.x - far.custom_aabb.size.x) < 2.8,
					"and as big from afar (%.1f and %.1f m tall, %.1f and %.1f m wide)" % [tall, far.custom_aabb.end.y, near.custom_aabb.size.x, far.custom_aabb.size.x])
	t.check(Plants.stand_in().surface_get_array_index_len(0) / 3 <= 66, "all of them from afar are one mesh of %d triangles" % (Plants.stand_in().surface_get_array_index_len(0) / 3))


## A crown ends in leaves with sky between them, and not in a skin.
func _leaves_and_sky() -> void:
	var sheet := Leaves.sheet().get_image()
	for which in 4:
		var there := 0
		var at_the_rim := 0
		for y in range(0, Leaves.CELL, 2):
			for x in range(0, Leaves.CELL, 2):
				var off := (Vector2(x, y) / Leaves.CELL - Vector2.ONE * 0.5).length() * 2.0
				var leaf := int(sheet.get_pixel(which * Leaves.CELL + x, y).g > 0.48)
				there += leaf if off < 0.6 else 0
				at_the_rim += leaf if off > 0.72 and off < 0.95 else 0
		var inside := there / (PI * 0.6 * 0.6 * 1024.0)
		var outside := at_the_rim / (PI * (0.95 * 0.95 - 0.72 * 0.72) * 1024.0)
		t.check(inside > 0.4 and outside < 0.45 and outside < inside * 0.7, "spray %d of leaves is %.0f %% leaf in its middle and %.0f %% at its rim: there is sky between them" % [which, inside * 100.0, outside * 100.0])
	for id: String in ["base.live_oak", "base.broadleaf", "base.bald_cypress", "base.slash_pine", "base.wax_myrtle", "base.sapling", "base.mangrove"]:
		var arrays := Plants.mesh(id, true).surface_get_arrays(0)
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var sprays := 0
		for one in uv:
			sprays += int(one.y >= 1.0)
		t.check(sprays / 4 >= 16, "the leaves of %s are %d sprays" % [id, sprays / 4])


func _the_same() -> void:
	var same := true
	var many := 0
	for key: Vector2i in [Vector2i(-2, 0), Vector2i(-3, 1), Vector2i(-6, -2)]:
		var one := tile_at((Vector2(key) + Vector2.ONE * 0.5) * Terrain.TILE)
		var other := Tile.new(gen, key, Terrain.TILE, Terrain.NEAR_CELLS, [1], Terrain.NEAR_SKIRT, true)
		while not other.advance(Time.get_ticks_usec() + 700):
			pass
		same = same and one.plants == other.plants and one.stand_ins == other.stand_ins and one.card == other.card and one.colors == other.colors
		many += trees_of(one).size()
	t.check(many > 100 and same, "worked out again, a little at a time, every tree stands where it did (%d of them)" % many)


## Along all the roads and the railway, round houses, filling stations, yards and ramps.
func _in_nobodys_way() -> void:
	var on_roads: Array[Vector2] = []
	for edge: Dictionary in gen.roads.edges:
		for k in range(0, edge["points"].size(), 12):
			on_roads.append(Vector2(edge["points"][k].x, edge["points"][k].z))
	var on_rails: Array[Vector2] = []
	if gen.rails:
		for k in range(0, gen.rails.points.size(), 12):
			on_rails.append(Vector2(gen.rails.points[k].x, gen.rails.points[k].z))
	for at in on_roads + on_rails:
		tile_at(at)
	for keep in gen.keeps:
		tile_at(keep.at)
	var trees := 0
	var on_road := 0
	var on_rail := 0
	var in_keep := 0
	var on_ramp := 0
	for tile: Tile in tiles.values():
		var piece: RefCounted = gen.around(Rect2(Vector2(tile.key) * Terrain.TILE, Vector2.ONE * Terrain.TILE).grow(8.0))
		for tree in trees_of(tile):
			trees += 1
			var at: Vector2 = tree["at"]
			on_road += int(gen.road_distance(at.x, at.y) - tree["wide"] < RoadNetwork.HALF_WIDTH + 1.0)
			on_rail += int(gen.rails != null and gen.rails.distance(at.x, at.y) - tree["wide"] < RailLine.HALF_WIDTH)
			in_keep += int(piece.keeps.any(func(keep: RefCounted) -> bool: return keep.off(at) < tree["wide"] + 0.3))
			on_ramp += int(piece._is_bare(at.x, at.y))
	t.check(trees > 3000 and on_road == 0, "of %d trees in %d places none stands on a road or its edge (%d)" % [trees, tiles.size(), on_road])
	t.check(on_rail == 0, "none by the rails (%d)" % on_rail)
	t.check(gen.keeps.size() > 100 and in_keep == 0, "none in a house, before its door, at a pump or in a yard (%d, of %d such places)" % [in_keep, gen.keeps.size()])
	t.check(on_ramp == 0, "and none in the way over a ramp (%d)" % on_ramp)

	var low := Undergrowth.new()
	t.add_child(low)
	low.setup(gen, Terrain.TILE, Terrain.NEAR_CELLS)
	var clears: Array = Plants.covers().map(func(def: Dictionary) -> float: return def["clear"])
	var least: float = clears.min()
	var wrong := 0
	var asked := 0
	var off_height := 0.0
	for tile: Tile in tiles.values():
		low.lay(tile.key, tile.card, tile.has)
		var within := func(at: Vector2) -> bool: return Vector2i((at / Terrain.TILE).floor()) == tile.key and Vector2i(((at + Vector2.ONE * 4.0) / Terrain.TILE).floor()) == tile.key
		for at in (on_roads + on_rails).filter(within):
			asked += 1
			wrong += int(low.said_of(at).g > least)
			if low.said_of(at).g > -50.0:
				off_height = maxf(off_height, absf(low.said_of(at).r - gen.height(at.x, at.y)))
		for keep in gen.keeps:
			if within.call(keep.at):
				asked += 1
				wrong += int(low.said_of(keep.at).g > least)
		low.take_up(tile.key)
	low.queue_free()
	t.check(asked > 150 and wrong == 0, "nothing low grows there either (%d places asked about, %d wrong)" % [asked, wrong])
	t.check(off_height < 1.0, "and what grows beside them stands on the ground (at worst %.2f m off it)" % off_height)


## Whatever the missions, races, finds and jumps name out there.
func _not_where_you_are_set_down() -> void:
	var named: Array[Dictionary] = []
	for folder: String in ["missions", "races", "finds", "jumps", "pastimes", "leads", "scenarios"]:
		for def: Dictionary in Content.kinds(folder).values():
			_look_for(def, named)
	var asked := 0
	var blocked: Array[String] = []
	for where in named:
		var spot := Places.find(world, where)
		if not Places.known(spot) or gen.city_gap(spot.origin.x, spot.origin.z) < 0.0:
			continue
		asked += 1
		var at := Vector2(spot.origin.x, spot.origin.z)
		for tree in trees_of(tile_at(at)):
			if tree["wide"] > 0.0 and at.distance_to(tree["at"]) < tree["wide"] + 0.8:
				blocked.append("%s: %s" % [where, tree["id"]])
	t.check(asked > 20 and blocked.is_empty(), "no trunk stands where the game puts you or something down (%d places) %s" % [asked, blocked])


func _look_for(what: Variant, into: Array[Dictionary]) -> void:
	if what is Dictionary:
		if NAMES.any(func(name: String) -> bool: return what.has(name)):
			into.append(what)
		for one: Variant in what.values():
			_look_for(one, into)
	elif what is Array:
		for one: Variant in what:
			_look_for(one, into)


func _where_they_belong() -> void:
	var count := {}
	var by_the_sea := {}
	var up_high := {}
	var alike := 0
	var pairs := 0
	for tile: Tile in tiles.values():
		var trees := trees_of(tile)
		for tree in trees:
			count[tree["id"]] = count.get(tree["id"], 0) + 1
			if tree["over"] > 75.0:
				up_high[tree["id"]] = up_high.get(tree["id"], 0) + 1
			elif tree["over"] < 0.6:
				by_the_sea[tree["id"]] = by_the_sea.get(tree["id"], 0) + 1
		if trees.size() > 150 and pairs < 1500:
			for tree in trees:
				var nearest: Dictionary = {}
				for other in trees:
					if not is_same(other, tree) and (nearest.is_empty() or tree["at"].distance_squared_to(other["at"]) < tree["at"].distance_squared_to(nearest["at"])):
						nearest = other
				pairs += 1
				alike += int(nearest["id"] == tree["id"])
	print("  trees: %s" % count)
	t.check(count.size() == Plants.trees().size(), "every kind there is grows somewhere (%d of %d)" % [count.size(), Plants.trees().size()])
	var most: int = count.values().max()
	var all: int = count.values().reduce(func(sum: int, n: int) -> int: return sum + n)
	t.check(most < all * 0.45, "and no kind is half of them (%d of %d)" % [most, all])
	t.check(not up_high.has("base.coconut_palm") and not up_high.has("base.bald_cypress") and up_high.has("base.slash_pine"), "high up there are pines, and neither palms nor cypresses (%s)" % up_high)
	t.check(by_the_sea.has("base.bald_cypress") and by_the_sea.has("base.mangrove") and not by_the_sea.has("base.slash_pine"), "in the wet cypresses and mangroves, and no pine (%s)" % by_the_sea)
	var by_chance := 0.0
	for id: String in count:
		by_chance += pow(float(count[id]) / all, 2.0)
	t.check(pairs > 500 and alike > pairs * by_chance * 2.0, "they stand with their own kind (the nearest is one of them for %d of %d, by chance it would be for %d)" % [alike, pairs, by_chance * pairs])


## Whoever asks whether a tree stands near a place (core/event_places.gd) is told what is there.
func _trees_near() -> void:
	var tile: Tile = tiles.values().reduce(func(most: Tile, one: Tile) -> Tile: return one if trees_of(one).size() > trees_of(most).size() else most)
	var trees := trees_of(tile)
	var asked := 0
	var near := 0
	var wrong := 0
	for i in range(0, 400):
		var at := (Vector2(tile.key) + Vector2(fposmod(i * 0.618, 1.0), (i + 0.5) / 400.0)) * Terrain.TILE
		var there := trees.any(func(tree: Dictionary) -> bool: return at.distance_to(tree["at"]) < 3.5)
		asked += 1
		near += int(there)
		wrong += int(tile.has_tree(at, 3.5) != there)
	t.check(near > 20 and near < asked and wrong == 0, "where a tree stands within 3.5 m is known (%d of %d places, %d wrong)" % [near, asked, wrong])


## What grows low goes with the eye, and costs the same wherever you go.
func _low_growth() -> void:
	var low: Undergrowth = world.terrain.undergrowth()
	var wood := Vector2.INF
	for tile: Tile in tiles.values():
		if Array(tile.has).any(func(what: int) -> bool: return what & Tile.HAS_WOOD != 0) and trees_of(tile).size() > 120:
			wood = (Vector2(tile.key) + Vector2.ONE * 0.5) * Terrain.TILE
			break
	world.player.global_position = Vector3(wood.x, gen.height(wood.x, wood.y) + 1.0, wood.y)
	for i in 3000:
		await t.frames(1)
		if world.terrain._near.size() == 9 and world.terrain._left.is_empty() and world.terrain._tile == null and world.terrain._player_tile == world.terrain.tile_of(world.player.global_position):
			break
	await t.frames(30)
	var seen := low.get_children().filter(func(one: Node3D) -> bool: return one.visible).map(func(one: Node3D) -> String: return one.name)
	t.check(seen.has("meadow_grass") and seen.has("sword_fern"), "in a wood there is grass and fern about you (%s)" % [seen])
	var here: Vector3 = world.player.global_position
	t.check(absf(low.said_of(Vector2(here.x, here.z)).r - gen.height(here.x, here.z)) < 1.0, "and it knows how high the ground is under your feet")
	var most := 0
	var was: float = low._detail
	for detail: float in [0.45, 0.6, 0.8, 1.0]:
		low.fit(detail)
		var cost := 0
		for one: MultiMeshInstance3D in low.get_children():
			cost += one.multimesh.instance_count * one.multimesh.mesh.surface_get_array_index_len(0) / 3
		print("  what grows low at detail %.2f: %d triangles" % [detail, cost])
		most = maxi(most, cost) if detail <= 0.8 else most
	t.check(most < 150000, "all of it together is %d triangles at most in a browser" % most)
	low.fit(was)


## The whole length of every road: what stands beside it is out of the way of the road, of others
## that join it, of the railway, of ramps and races, and what is solid stops a car.
func _by_the_road() -> void:
	var side: Roadside = world.roadside
	var courses: Array[PackedVector3Array] = []
	for race: Dictionary in Content.kinds("races").values():
		var course: RefCounted = world.systems["races"].course_of(race["id"])
		if course and course.legs.any(func(leg: Dictionary) -> bool: return leg["way"] == "country"):
			var line := PackedVector3Array()
			for k in course.line.size():
				if course.leg_at(k * course.step)["way"] == "country":
					line.append(course.line[k])
			courses.append(line)
	var count := {"solid": 0, "marker": 0, "rail_fence": 0, "bend_sign": 0, "mailbox": 0}
	var beside := {"lay_by": 0, "stall": 0, "bales": 0, "trail": 0, "gate": 0, "culvert": 0, "stone": 0}
	var overgrown := 0
	var least_bank := INF
	var by_town := {}  # town -> what there is within 600 m of it to stand by
	var on_road := 0
	var on_rail := 0
	var in_the_way := 0
	var stops: Array[Vector3] = []
	for line: RefCounted in world.systems["buses"].lines:
		for stop: Dictionary in line.stops:
			stops.append(stop["at"].origin)
	var off_ground := 0
	var hard: Array[Vector3] = []
	var bend: Array[Transform3D] = []
	var loose_at := Transform3D()
	for piece: Dictionary in side._pieces:
		var middle: Vector3 = piece["middle"]
		side.settle(middle)
		for number: int in side._up:
			var root: Node3D = side._up[number]
			if root.has_meta("counted"):
				continue
			root.set_meta("counted", true)
			var here: Vector3 = side._pieces[number]["middle"]
			for one: Dictionary in root.get_meta("beside", []):
				var what: String = one["what"]
				beside[what] += 1
				if what == "culvert":
					var mouth: Transform3D = one["at"]
					var bank := mouth * Vector3(0, 0, float(one["out"]) - 0.9)
					var foot := mouth * Vector3(0, 0, float(one["out"]) + 0.8)
					least_bank = minf(least_bank, gen.height(bank.x, bank.z) - gen.height(foot.x, foot.z))
				if what in ["lay_by", "stall"]:
					var at: Transform3D = one["at"]
					var room: Vector2 = Roadside.Things.ROOM[what]
					var near := {}
					for x: float in [-room.x, room.x]:
						for z: float in [0.0, room.y]:
							var corner := at * Vector3(x, 0, z)
							var tile := tile_at(Vector2(corner.x, corner.z))
							near[tile.key] = tile
					for tile: Tile in near.values():
						for tree in trees_of(tile):
							var foot := at.affine_inverse() * Vector3(tree["at"].x, at.origin.y, tree["at"].y)
							overgrown += int(absf(foot.x) < room.x - 1.0 and foot.z > 0.0 and foot.z < room.y - 0.5)
				for town: Dictionary in gen.roads.settlements:
					if (town["center"] as Vector2).distance_to(Vector2(here.x, here.z)) < 600.0:
						by_town.get_or_add(town["name"], []).append(what)
			for prop in root.get_children().filter(func(n: Node) -> bool: return n is Prop):
				on_road += int(gen.road_distance(prop.global_position.x, prop.global_position.z) < RoadNetwork.HALF_WIDTH + 0.6)
		for body in side.standing():
			if body.has_meta("seen"):
				continue
			body.set_meta("seen", true)
			var spots: Array[Transform3D] = []
			if body is Roadside.Loose:
				count[body.kind] += 1
				spots.append(body.global_transform)
				if body.kind == "marker":
					loose_at = body.global_transform
			else:
				for shape in body.get_children():
					count["solid"] += 1
					spots.append(shape.global_transform)
					hard.append(shape.global_position)
					if shape.shape.size.x < 0.25 and shape.shape.size.z > 6.0 and absf(shape.global_basis.z.y) < 0.02 and shape.global_position.y > gen.sea_level + 3.0:
						bend.append(shape.global_transform)
			for spot in spots:
				var at := spot.origin
				on_road += int(gen.road_distance(at.x, at.z) < RoadNetwork.HALF_WIDTH + 0.6)
				on_rail += int(gen.rails != null and gen.rails.distance(at.x, at.z) < RailLine.HALF_WIDTH + 1.0)
				in_the_way += int(gen._is_bare(at.x, at.z) or gen.city_gap(at.x, at.z) < 10.0 or stops.any(func(stop: Vector3) -> bool: return Vector2(stop.x - at.x, stop.z - at.z).length() < 6.0))
				if body is Roadside.Loose:
					off_ground += int(absf(at.y - gen.height(at.x, at.z)) > 0.5)
	t.check(count["solid"] > 100 and count["marker"] > 100 and count["rail_fence"] > 100, "along the roads stand rails and poles, posts and fences (%s)" % count)
	t.check(on_road == 0 and on_rail == 0 and in_the_way == 0, "none of it on a road (%d), by the rails (%d) or before a ramp, a gate or a bus stop (%d)" % [on_road, on_rail, in_the_way])
	t.check(beside.values().all(func(many: int) -> bool: return many >= 2) and count["bend_sign"] >= 2 and count["mailbox"] >= 2, "and what people put there: gates, stalls, lay-bys, bales, culverts, stones, signs before bends, mailboxes (%s, %s)" % [beside, count])
	t.check(least_bank > 0.4, "a culvert opens at the foot of a bank (the lowest falls %.2f m there)" % least_bank)
	t.check(overgrown == 0, "no tree has come up through a lay-by or a stall (%d)" % overgrown)
	t.check(["Redcliff", "Ashby"].all(func(town: String) -> bool: return by_town.get(town, []).size() >= 2), "outside Redcliff and Ashby there is something to stand by (%s)" % [by_town])
	t.check(off_ground == 0, "and it stands on the ground (%d do not)" % off_ground)
	var blocked: Array[Vector3] = []
	for line in courses:
		for at in hard:
			for point in line:
				if Vector2(at.x - point.x, at.z - point.z).length() < 4.0:
					if not blocked.has(at):
						blocked.append(at)
					break
	t.check(not courses.is_empty() and blocked.is_empty(), "no race over the country runs into it (%d races) %s, round %s" % [courses.size(), blocked, side._raced])
	await _hit(side, bend, loose_at)


func _hit(side: Roadside, rails: Array[Transform3D], post: Transform3D) -> void:
	var car: CharacterBody3D = t._first_vehicle("base.hatchback")
	var player: CharacterBody3D = world.player
	player.enter_vehicle(car)
	car.fuel = car.fuel_capacity
	t.check(not rails.is_empty(), "there is a rail to drive at (%d lengths)" % rails.size())
	var rail := rails[rails.size() / 2]
	var toward := rail.basis.x
	if gen.road_distance(rail.origin.x + toward.x, rail.origin.z + toward.z) < gen.road_distance(rail.origin.x, rail.origin.z):
		toward = -toward
	await _drive_at(side, car, rail.origin, toward, 7.0)
	var past := (car.global_position - rail.origin).dot(toward)
	t.check(past < 0.5, "a car driven at the rail stays on the road (%.1f m past it)" % past)
	var way := post.basis.z
	await _drive_at(side, car, post.origin, way, 9.0)
	var beyond := (car.global_position - post.origin).dot(way)
	var fallen := side.find_children("*", "RigidBody3D", true, false).filter(func(one: RigidBody3D) -> bool: return one.get("knocked") == true)
	t.check(beyond > 2.0 and not fallen.is_empty(), "a post gives way and falls (%.1f m past it, %d lying there)" % [beyond, fallen.size()])
	player.exit_vehicle()


func _drive_at(side: Roadside, car: CharacterBody3D, at: Vector3, way: Vector3, off: float) -> void:
	var from := at - way * off
	from.y = gen.height(from.x, from.z) + 0.6
	world.terrain.build_near_now(from)
	side.settle(from)
	car.global_position = from
	car.rotation.y = atan2(-way.x, -way.z)
	car.velocity = Vector3.ZERO
	car.speed = 0.0
	await t.frames(20)
	car.speed = 12.0
	Input.action_press("move_forward")
	await t.frames(90)
	Input.action_release("move_forward")
	car.speed = 0.0
