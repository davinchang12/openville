extends RefCounted
## core/terrain.gd: ground under your feet however slowly its tiles are worked out, the
## same ground whichever way they are, and plants where they have always stood.

const Tile := preload("res://core/terrain_tile.gd")
const Terrain := preload("res://core/terrain.gd")
const Plants := preload("res://core/plants.gd")


func run(t: Node) -> void:
	var world: Node = await t.world()
	await _on_foot(t, world)
	await _at_the_wheel(t, world)
	_a_tile(t, world.world_gen)
	_the_same_plants(t, world.world_gen)
	_shapes(t)


## With no tile coming at all (the streaming is stopped), put down on a hill out of town.
func _on_foot(t: Node, world: Node) -> void:
	var player: CharacterBody3D = world.player
	world.terrain.set_process(false)
	var worst := 0.0
	for spot: Vector2 in [Vector2(-520, 120), Vector2(-640, 320), Vector2(-512, 256)]:  # (the last on the corner of four tiles)
		var ground: float = world.world_gen.height(spot.x, spot.y)
		player.global_position = Vector3(spot.x, ground + 3.0, spot.y)
		player.velocity = Vector3.ZERO
		await t.frames(90)
		worst = maxf(worst, absf(player.global_position.y - world.world_gen.height(player.global_position.x, player.global_position.z)))
	t.check(not world.terrain._near.has(world.terrain.tile_of(player.global_position)), "the detailed ground is not there yet (held back)")
	t.check(worst < 0.6, "and you stand on the hills all the same (at worst %.2f m off the ground)" % worst)
	world.terrain.set_process(true)
	for i in 1200:
		await t.get_tree().physics_frame
		if world.terrain._near.size() == 9:
			break
	await t.frames(30)
	t.check(world.terrain._near.size() == 9 and world.terrain._patches.is_empty(), "when the tiles have come they are the ground, and nothing is left under them")
	t.check(absf(player.global_position.y - world.world_gen.height(player.global_position.x, player.global_position.z)) < 0.6, "and you have not moved")


## Fast along a road between towns, still with no tile coming.
func _at_the_wheel(t: Node, world: Node) -> void:
	var car: CharacterBody3D = t._first_vehicle("base.hatchback")
	var road: PackedVector3Array = PackedVector3Array()
	for edge: Dictionary in world.world_gen.roads.edges:
		if edge["points"].size() > road.size():
			road = edge["points"]
	var from := road[road.size() / 2]
	var to := road[road.size() / 2 + 1]
	world.terrain.set_process(false)
	world.player.enter_vehicle(car)
	car.global_position = from + Vector3(0, 0.8, 0)
	car.rotation.y = atan2(from.x - to.x, from.z - to.z)
	car.velocity = Vector3.ZERO
	await t.frames(20)
	car.fuel = car.fuel_capacity
	car.speed = 30.0
	Input.action_press("move_forward")
	var deepest := 0.0
	var gone := 0.0
	var last := car.global_position
	for i in 240:
		await t.get_tree().physics_frame
		gone += car.global_position.distance_to(last)
		last = car.global_position
		deepest = maxf(deepest, world.world_gen.height(last.x, last.z) - last.y)
	Input.action_release("move_forward")
	t.check(gone > 60.0 and deepest < 0.7, "at the wheel too: %.0f m across country at up to 30 m/s, never under the ground (%.2f m at worst)" % [gone, deepest])
	world.player.exit_vehicle()
	world.terrain.set_process(true)


func _a_tile(t: Node, gen: RefCounted) -> void:
	var key := Vector2i(-3, 0)
	var whole := Tile.new(gen, key, Terrain.TILE, 64, [1], 2.0, true)
	whole.advance()
	var sliced := Tile.new(gen, key, Terrain.TILE, 64, [1], 2.0, true)
	var slices := 1
	while not sliced.advance(Time.get_ticks_usec() + 1000):
		slices += 1
	t.check(slices > 5 and sliced.verts == whole.verts and sliced.faces == whole.faces and sliced.indices == whole.indices and sliced.plants == whole.plants,
			"a tile worked out a little at a time (%d times) is the same tile" % slices)
	t.check(absf(area(whole) - Terrain.TILE * Terrain.TILE) < 1.0, "there is ground to stand on in all of it (%.0f m²)" % area(whole))

	# Along the shore: what is well under the sea is not drawn, what is above it all is.
	var shore := Vector2i.ZERO
	for x in range(-9, 9):
		for z in range(-9, 9):
			var a: float = gen.height((x + 0.2) * 256.0, (z + 0.5) * 256.0) - gen.sea_level
			var b: float = gen.height((x + 0.8) * 256.0, (z + 0.5) * 256.0) - gen.sea_level
			if a * b < 0.0 and absf(a) > 2.0 and absf(b) > 2.0:
				shore = Vector2i(x, z)
	var tile := Tile.new(gen, shore, Terrain.TILE, 64, [1, 2, 4], 2.0, true)
	tile.advance()
	var drawn := {}
	var wet := 0
	for i in range(0, tile.indices[0].size(), 3):
		var highest := -INF
		for k in 3:
			var at := tile.indices[0][i + k]
			drawn[at] = true
			highest = maxf(highest, tile.verts[at].y)
		if highest < gen.sea_level - 3.0:
			wet += 1
	var missing := 0
	for i in 65 * 65:
		if tile.verts[i].y > gen.sea_level and not gen.city_rect.has_point(Vector2(tile.verts[i].x, tile.verts[i].z)) and not drawn.has(i):
			missing += 1
	t.check(missing == 0 and tile.indices[0].size() < 64 * 64 * 6 * 0.95, "a tile by the shore is drawn as far as the sea hides it (%d points of dry land missing, %d triangles of %d)" % [missing, tile.indices[0].size() / 3, 64 * 64 * 2])
	t.check(wet < tile.indices[0].size() / 3 * 0.12, "and hardly any of it deep under (%d triangles)" % wet)
	t.check(tile.indices[1].size() < tile.indices[0].size() * 0.4 and tile.indices[2].size() < tile.indices[1].size() * 0.5 and not tile.indices[2].is_empty(),
			"coarser versions have fewer triangles (%d, %d, %d)" % [tile.indices[0].size() / 3, tile.indices[1].size() / 3, tile.indices[2].size() / 3])


## What there is to stand on in a tile, seen from above (m²).
static func area(tile: Tile) -> float:
	var out := 0.0
	for i in range(0, tile.faces.size(), 3):
		var a := tile.faces[i + 1] - tile.faces[i]
		var b := tile.faces[i + 2] - tile.faces[i]
		out += absf(a.x * b.z - a.z * b.x) * 0.5
	return out


## The dice as they were thrown before the plants were drawn in squares.
func _the_same_plants(t: Node, gen: RefCounted) -> void:
	var compared := 0
	var same := true
	for key: Vector2i in [Vector2i(-2, 0), Vector2i(-3, 1), Vector2i(1, -2)]:
		var tile := Tile.new(gen, key, Terrain.TILE, 64, [1], 2.0, true)
		tile.advance()
		var stand := {}
		for kind: String in tile.plants:
			for square: PackedFloat32Array in tile.plants[kind]:
				for i in range(0, square.size(), 16):
					stand[Vector2i(roundi(square[i + 3] * 100.0), roundi(square[i + 11] * 100.0))] = kind
		var before := {}
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(key)
		for j in 28:
			for i in 28:
				var x := key.x * 256.0 + (i + rng.randf()) * 9.0
				var z := key.y * 256.0 + (j + rng.randf()) * 9.0
				var h: float = gen.height(x, z)
				var slope := absf(gen.height(x + 2.0, z) - h) * 0.5 + absf(gen.height(x, z + 2.0) - h) * 0.5
				var kind: String = gen.vegetation(x, z, h, slope)
				if kind == "" or (kind == "palm" and rng.randf() > 0.25) or (kind == "mangrove" and rng.randf() > 0.45):
					continue
				rng.randf()
				rng.randf()
				before[Vector2i(roundi(x * 100.0), roundi(z * 100.0))] = kind
		compared += before.size()
		same = same and stand.size() == before.size()
		for spot: Vector2i in before:
			same = same and (stand.get(spot, "") == before[spot] or _beside(stand, spot) == before[spot])
	t.check(compared > 100 and same, "every tree and palm stands where it always has (%d of them)" % compared)


## (A buffer holds single precision: a centimetre either way.)
func _beside(stand: Dictionary, spot: Vector2i) -> String:
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			if stand.has(spot + Vector2i(dx, dz)):
				return stand[spot + Vector2i(dx, dz)]
	return ""


func _shapes(t: Node) -> void:
	for kind: String in Plants.KINDS:
		var near := Plants.mesh(kind, true)
		var far := Plants.mesh(kind, false)
		var near_cost := near.surface_get_array_index_len(0) / 3
		var far_cost := far.surface_get_array_index_len(0) / 3
		t.check(near.get_surface_count() == 1 and near_cost <= 1100 and far_cost <= 100, "a %s is one draw: %d triangles close by, %d from afar" % [kind, near_cost, far_cost])
		var a := near.get_aabb()
		var b := far.get_aabb()
		t.check(absf(a.end.y - b.end.y) < 1.2 and absf(a.size.x - b.size.x) < 2.0 and a.end.y > 3.5 and a.position.y > -0.3, "and as big from afar as from close by (%.1f and %.1f m tall)" % [a.end.y, b.end.y])
