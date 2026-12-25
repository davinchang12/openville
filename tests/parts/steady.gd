extends RefCounted
## What is worked out less often than it is seen, where the device has little to spare
## (Screen.sparing): the answer is the one that working it out each time gives.

const Tile := preload("res://core/terrain_tile.gd")
const Terrain := preload("res://core/terrain.gd")
const Screen := preload("res://core/screen.gd")
const PersonScript := preload("res://core/person.gd")

var t: Node
var main: Node
var player: CharacterBody3D


func run(kit: Node) -> void:
	t = kit
	main = await t.world()
	player = main.player
	_a_piece_of_the_land()
	_colours_at_the_edge()
	_beside_the_rails()
	_what_bobs()
	await _there_and_back()
	await _what_there_is_to_use()
	await _standing_still()
	await _parked_far_off()
	await _behind_you()


## In towns, by yards, along the shore, under the railway and anywhere: what a tile asks of its
## piece of the world is what the whole world says.
func _a_piece_of_the_land() -> void:
	var gen: RefCounted = main.world_gen
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	var places: Array[Vector2] = []
	for i in range(0, gen.roads._towns.size(), 4):
		places.append(Vector2(gen.roads._towns[i], gen.roads._towns[i + 1]))
	for i in range(0, gen.roads._pad_data.size(), 8):
		places.append(Vector2(gen.roads._pad_data[i], gen.roads._pad_data[i + 1]))
	for isl: Vector3 in gen._islands:
		for k in 4:
			places.append(Vector2(isl.x, isl.y) + Vector2.from_angle(TAU * k / 4.0) * isl.z)
	if gen.rails:
		for k in range(0, gen.rails.points.size(), 60):
			places.append(Vector2(gen.rails.points[k].x, gen.rails.points[k].z))
	for i in 40:
		places.append(Vector2(dice.randf_range(-0.5, 0.5), dice.randf_range(-0.5, 0.5)) * gen.size)
	var asked := 0
	var wrong := 0
	for place in places:
		var piece := Rect2((place / Terrain.TILE).floor() * Terrain.TILE, Vector2.ONE * Terrain.TILE)
		var near: RefCounted = gen.around(piece)
		for i in 60:
			var at := piece.position + Vector2(dice.randf(), dice.randf()) * Terrain.TILE
			var high: float = gen.height(at.x, at.y)
			asked += 1
			if near.height(at.x, at.y) != high or near.ground_color(at.x, at.y, high, 0.1) != gen.ground_color(at.x, at.y, high, 0.1) \
					or near.vegetation(at.x, at.y, high, 0.1) != gen.vegetation(at.x, at.y, high, 0.1):
				wrong += 1
	t.check(asked > 3000 and wrong == 0, "a piece of the land by itself is what it is in the whole (%d points in %d places, %d wrong)" % [asked, places.size(), wrong])


## A tile hands on how far each of its points is from the city: its colours are those the land
## has, along the city's edge and in the country.
func _colours_at_the_edge() -> void:
	var gen: RefCounted = main.world_gen
	var city: Rect2 = gen.city_rect
	var asked := 0
	var wrong := 0
	for place: Vector2 in [city.position, city.end, Vector2(city.position.x, city.end.y), Vector2(city.end.x, city.position.y), city.get_center() + Vector2(0.0, city.size.y), city.end + Vector2(700.0, 0.0)]:
		var tile := Tile.new(gen, Vector2i((place / Terrain.TILE).floor()), Terrain.TILE, 32, [1], 2.0, true)
		tile.advance()
		for i in mini(tile.colors.size(), 33 * 33):
			var row := i / 33
			var at := (row + 1) * 35 + i % 33 + 1
			if tile._floor[at]:
				continue
			asked += 1
			var x: float = tile.key.x * Terrain.TILE + (i % 33) * Terrain.TILE / 32.0
			var z: float = tile.key.y * Terrain.TILE + row * Terrain.TILE / 32.0
			wrong += int(tile.colors[i] != PackedColorArray([gen.ground_color(x, z, tile._heights[at], (1.0 - tile.normals[i].y) * 4.0)])[0])
	t.check(asked > 2000 and wrong == 0, "the ground by the city has the colours of the land there (%d points, %d otherwise)" % [asked, wrong])


## Beside the railway: the nearest of its line is what looking at all of it finds.
func _beside_the_rails() -> void:
	var line: RefCounted = main.world_gen.rails
	if line == null:
		return
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	var asked := 0
	var wrong := 0
	for k in range(0, line.points.size() - 1, 4):
		for far: float in [3.0, 25.0, 60.0]:
			var x: float = line.points[k].x + dice.randf_range(-far, far)
			var z: float = line.points[k].z + dice.randf_range(-far, far)
			var least := INF
			for j in line.points.size() - 1:
				var on := Geometry2D.get_closest_point_to_segment(Vector2(x, z), Vector2(line.points[j].x, line.points[j].z), Vector2(line.points[j + 1].x, line.points[j + 1].z))
				least = minf(least, on.distance_to(Vector2(x, z)))
			var said: float = line.distance(x, z)
			asked += 1
			wrong += int(absf(said - least) > 0.01 if least < line.REACH else said < line.REACH)
	t.check(asked > 300 and wrong == 0, "beside the railway its line is as far off as it is (%d places, %d wrong)" % [asked, wrong])


func _what_bobs() -> void:
	var items := t.get_tree().get_nodes_in_group("world_item")
	var still := items.filter(func(one: Node3D) -> bool: return not one.is_processing())
	t.check(still.size() > 10 and items.all(func(one: Node3D) -> bool: return one.is_processing() == (one.def.get("animate", "") == "bob")),
			"only what bobs is called in every picture (%d of %d things)" % [items.size() - still.size(), items.size()])


## Over the edge of a tile and back: the ground you left is there again, and not worked out anew,
## unless something has been cleared of its plants meanwhile.
func _there_and_back() -> void:
	var land: Node = main.terrain
	var from := player.global_position
	var here: Vector2i = land.tile_of(from)
	# (Once for nothing: what is cleared of plants was said after the first tiles were there.)
	for x: float in [Terrain.TILE, 0.0]:
		await _all_there()
		player.global_position = from + Vector3(x, 40.0 if x > 0.0 else 0.0, 0.0)
	await _all_there()
	var kept: Array = land._near.keys().map(func(key: Vector2i) -> Tile: return land._kept[key])
	player.global_position += Vector3(Terrain.TILE, 40.0, 0.0)
	await _all_there()
	var away: Vector2i = land.tile_of(player.global_position)
	var gone: Array = kept.filter(func(tile: Tile) -> bool: return not land._near.has(tile.key))
	player.global_position = from
	player.velocity = Vector3.ZERO
	await _all_there()
	var same := kept.all(func(tile: Tile) -> bool: return land._near.has(tile.key) and is_same(land._kept[tile.key], tile))
	t.check(away != here and gone.size() >= 3 and same, "a tile further on and back, the %d that had gone are there again as they were" % gone.size())
	t.check(land._kept.size() <= Terrain.KEEPS, "and no more than %d are kept (%d)" % [Terrain.KEEPS, land._kept.size()])
	var bare: Array[Dictionary] = main.world_gen.bare
	main.world_gen.bare = bare.duplicate()
	t.check(not kept[0].is_as_it_would_be(main.world_gen), "with other places cleared of plants it is worked out again")
	main.world_gen.bare = bare


func _all_there() -> void:
	player.velocity = Vector3.ZERO
	await t.frames(2)
	for i in 3000:
		if main.terrain._near.size() == 9 and main.terrain._queue.is_empty() and main.terrain._left.is_empty() and main.terrain._tile == null:
			return
		await t.frames(1)


## Past whatever can be used in the street: what glows is what would if all of it were asked.
func _what_there_is_to_use() -> void:
	Screen.sparing = true
	var things: Array = t.get_tree().get_nodes_in_group("interactable").filter(func(one: Node3D) -> bool: return one.is_visible_in_tree())
	var found := 0
	var asked := 0
	var other := 0
	for thing: Node3D in things.slice(0, 24):
		if not is_instance_valid(thing):
			continue
		for step in 12:
			player.global_position = thing.global_position + Vector3(6.0 - step, 0.1, 0.4)
			player.velocity = Vector3.ZERO
			await t.get_tree().process_frame
			player.update_focus()
			var glows: Node3D = player.focus
			Screen.sparing = false
			player.update_focus()
			Screen.sparing = true
			asked += 1
			found += int(player.focus != null)
			other += int(player.focus != glows)
	t.check(found > 40 and other == 0, "walking up to what can be used, the same thing glows as if all were asked (%d of %d steps by something, %d otherwise)" % [found, asked, other])
	Screen.sparing = false


## Three steps of the game to a picture, and you on a crate, going nowhere: you stay where you
## are, jump as high as with a picture to every step, and fall when the crate is gone.
func _standing_still() -> void:
	var crate := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(2.0, 2.0, 2.0)
	crate.add_child(shape)
	main.add_child(crate)
	crate.global_position = Vector3(26, 1.2, 26)
	var highest := []
	var drifted := 0.0
	for spares: bool in [false, true]:
		Screen.sparing = spares
		Engine.max_fps = 20 if spares else 0
		player.global_position = crate.global_position + Vector3.UP * 1.05
		player.velocity = Vector3.ZERO
		await t.frames(60)
		var from := player.global_position
		await t.frames(60)
		drifted = maxf(drifted, player.global_position.distance_to(from))
		highest.append(0.0)
		Input.action_press("jump")
		for i in 60:
			await t.get_tree().physics_frame
			highest[-1] = maxf(highest[-1], player.global_position.y - from.y)
		Input.action_release("jump")
	t.check(drifted < 0.001 and highest[0] > 0.5 and absf(highest[1] - highest[0]) < 0.02, "standing you stay where you are, and jump as high as ever (%.4f m, %s)" % [drifted, highest])
	crate.free()
	await t.frames(60)
	t.check(player.is_on_floor() and player.global_position.y < 0.5, "and what you stood on gone, you fall (%.2f m)" % player.global_position.y)
	Engine.max_fps = 0
	Screen.sparing = false


## Parked far off it is not called at all, and still it moves when it is pushed, blinks when it
## sounds its alarm, stays dark once it is a wreck, and answers whoever sits down in it at once.
func _parked_far_off() -> void:
	player.global_position = Vector3(26, 0.3, 26)
	var at := player.global_position
	for line: PackedVector3Array in main.traffic.lanes.lines:
		for point in line:
			if point.distance_to(player.global_position) > at.distance_to(player.global_position) and main.world_gen.in_city(point.x, point.z):
				at = point
	Screen.sparing = true
	var car: Node3D = main.spawn_vehicle("base.hatchback", at + Vector3(0, 0.05, 0), 0.0, "test:nap")
	var naps := await _until(func() -> bool: return not car.is_physics_processing() and not car.lights.is_processing(), 400)
	t.check(naps and car.global_position.distance_to(player.global_position) > car.DOZES_FROM, "parked %.0f m off it is not called, nor its lamps" % car.global_position.distance_to(player.global_position))
	var was := car.global_position
	car.shove(-car.global_basis.z * 3.0, 0.0)
	await t.frames(60)
	t.check(car.global_position.distance_to(was) > 0.3, "pushed, it rolls (%.1f m)" % car.global_position.distance_to(was))
	await _until(func() -> bool: return not car.is_physics_processing(), 400)
	car.lights.hazards = true
	await t.frames(30)
	var on := {}
	for i in 90:
		await t.frames(1)
		on[car.lights._left[0].visible] = true
	t.check(on.size() == 2, "its lamps blink when they are to")
	car.lights.hazards = false
	await _until(func() -> bool: return not car.is_physics_processing(), 400)
	player.enter_vehicle(car)
	t.check(car.is_physics_processing(), "whoever sits down in it has it at once")
	player.exit_vehicle()
	player.global_position = Vector3(26, 0.3, 26)
	await _until(func() -> bool: return not car.is_physics_processing(), 600)
	car.damage.explode()
	await t.frames(40)
	t.check(not car.lights.visible and not car.lights.is_processing(), "and a wreck's lamps stay out")
	Screen.sparing = false
	car.queue_free()


## Someone behind the camera walks on, only not in every picture: as far as they would before
## your eyes; and turned to, they are there in every one.
func _behind_you() -> void:
	var before := t.get_viewport().get_camera_3d()
	var eye := Camera3D.new()
	t.add_child(eye)
	eye.make_current()
	var went := []
	var stood := []
	for how: String in ["every picture", "before you", "behind you"]:
		Screen.sparing = how != "every picture"
		var one: Node3D = PersonScript.new()
		one.setup(&"pedestrian", GameState.region().get("city", {}), Vector2i.ZERO, 0, 1, {})
		main.npc_root.add_child(one)
		var way: Vector3 = (one._ring[1] - one._ring[0]).normalized()
		one.position = one._ring[0] + way
		one._index = 1
		var stands: Vector3 = one.position + way * (24.0 if how == "behind you" else -20.0) + Vector3.UP * 3.0
		eye.look_at_from_position(stands, stands + way * 10.0)
		await t.frames(3)
		var from := one.position
		var was := from
		var still := 0
		var passed := 0.0
		while passed < 3.0:
			await t.get_tree().process_frame
			passed += t.get_process_delta_time()
			still += int(one.position == was)
			was = one.position
		went.append(one.position.distance_to(from) / passed)
		stood.append(still)
		if how == "behind you":
			eye.look_at_from_position(stands, one.position)
			await t.frames(2)
			var moved := 0
			for i in 10:
				was = one.position
				await t.frames(1)
				moved += int(one.position != was)
			t.check(moved == 10, "turned to, they walk in every picture (%d of 10)" % moved)
		one.free()
	Screen.sparing = false
	before.make_current()
	eye.free()
	t.check(stood[0] == 0 and stood[1] == 0 and stood[2] > 60 and went.all(func(pace: float) -> bool: return absf(pace - went[0]) < 0.08),
			"behind you someone walks as far as before you (%s m/s), but not in every picture (stood still in %s)" % [went, stood])


func _until(so: Callable, most: int) -> bool:
	for i in most:
		if so.call():
			return true
		await t.frames(1)
	return false
