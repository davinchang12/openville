extends RefCounted
## What grows out of town (content/base/plants/, core/plants.gd, core/undergrowth.gd): many
## kinds, each where it belongs, the same every time, and never in anyone's way.

const Tile := preload("res://core/terrain_tile.gd")
const Terrain := preload("res://core/terrain.gd")
const Plants := preload("res://core/plants.gd")
const Undergrowth := preload("res://core/undergrowth.gd")
const RoadNetwork := preload("res://core/road_network.gd")
const RailLine := preload("res://core/rail_line.gd")
const Places := preload("res://core/places.gd")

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
	_the_same()
	_in_nobodys_way()
	_not_where_you_are_set_down()
	_where_they_belong()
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
		var tall := near.get_aabb().end.y
		t.check(near.get_surface_count() == 1 and cost <= 1300, "%s is one draw of %d triangles" % [id, cost])
		if Plants.trees()[id].has("outline"):
			var far := Plants.mesh(id, false)
			t.check(absf(tall - far.get_aabb().end.y) < 1.3 and absf(near.get_aabb().size.x - far.get_aabb().size.x) < 2.8,
					"and as big from afar (%.1f and %.1f m tall, %.1f and %.1f m wide)" % [tall, far.get_aabb().end.y, near.get_aabb().size.x, far.get_aabb().size.x])
	t.check(Plants.stand_in().surface_get_array_index_len(0) / 3 <= 60, "all of them from afar are one mesh of %d triangles" % (Plants.stand_in().surface_get_array_index_len(0) / 3))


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
	t.check(asked > 500 and wrong == 0, "nothing low grows there either (%d places asked about, %d wrong)" % [asked, wrong])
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
	t.check(pairs > 500 and alike > pairs * 0.4, "they stand with their own kind (the nearest is one of them for %d of %d)" % [alike, pairs])


## What grows low goes with the eye, and costs the same wherever you go.
func _low_growth() -> void:
	var low: Undergrowth = world.terrain.undergrowth()
	var wood := Vector2.INF
	for tile: Tile in tiles.values():
		if tile.has & Tile.HAS_WOOD and trees_of(tile).size() > 120:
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
	for detail: float in [0.45, 0.6, 0.8, 1.0]:
		low.fit(detail)
		var cost := 0
		for one: MultiMeshInstance3D in low.get_children():
			cost += one.multimesh.instance_count * one.multimesh.mesh.surface_get_array_index_len(0) / 3
		print("  what grows low at detail %.2f: %d triangles" % [detail, cost])
		most = maxi(most, cost) if detail <= 0.8 else most
	t.check(most < 200000, "all of it together is %d triangles at most in a browser" % most)
	world.player.global_position = Vector3(26, 0.3, 26)
	for i in 3000:
		await t.frames(1)
		if world.terrain._near.size() == 9 and world.terrain._left.is_empty() and world.terrain._tile == null and world.terrain._player_tile == world.terrain.tile_of(world.player.global_position):
			break
	await t.frames(30)
	t.check(low.get_children().all(func(one: Node3D) -> bool: return not one.visible), "in the middle of the city none of it is drawn")
