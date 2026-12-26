extends RefCounted
## What is worked out less often than it is seen, where the device has little to spare
## (Screen.sparing): the answer is the one that working it out each time gives.

const Tile := preload("res://core/terrain_tile.gd")
const Terrain := preload("res://core/terrain.gd")
const Screen := preload("res://core/screen.gd")
const Wind := preload("res://core/wind.gd")
const Humanoid := preload("res://core/humanoid.gd")

var t: Node
var main: Node
var player: CharacterBody3D


func run(kit: Node) -> void:
	t = kit
	main = await t.world()
	player = main.player
	_a_piece_of_the_land()
	_colours_at_the_edge()
	_what_bobs()
	await _the_light()
	await _there_and_back()
	await _what_there_is_to_use()
	await _parked_far_off()
	await _out_of_the_picture()
	await _shade_and_lamps()
	await _standing_still()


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
	var such_as := ""
	for place in places:
		var piece := Rect2((place / Terrain.TILE).floor() * Terrain.TILE, Vector2.ONE * Terrain.TILE)
		var near: RefCounted = gen.around(piece)
		for i in 60:
			var at := piece.position + Vector2(dice.randf(), dice.randf()) * Terrain.TILE
			var high: float = gen.height(at.x, at.y)
			asked += 1
			if near.height(at.x, at.y) != high or near.vegetation(at.x, at.y, high, 0.1) != gen.vegetation(at.x, at.y, high, 0.1) \
					or _made_of(near, at) != _made_of(gen, at):
				wrong += 1
				such_as = "%s: %s and %s, %s and %s" % [at, near.height(at.x, at.y), high, _made_of(near, at), _made_of(gen, at)]
	t.check(asked > 3000 and wrong == 0, "a piece of the land by itself is what it is in the whole (%d points in %d places, %d wrong) %s" % [asked, places.size(), wrong, such_as])


## What the ground is made of at a point, asked of the land itself.
static func _made_of(gen: RefCounted, at: Vector2) -> Color:
	var high: float = gen.height(at.x, at.y)
	return gen.makeup(at.x, at.y, high - gen.sea_level, gen.gap_was, gen.land_was, gen.marsh_was)


## A tile hands on how far each of its points is from the city: what it is made of is what the
## land is made of, along the city's edge and in the country. (Round houses and in yards it is
## worn besides: no further off paving than the land says.)
func _colours_at_the_edge() -> void:
	var gen: RefCounted = main.world_gen
	var city: Rect2 = gen.city_rect
	var asked := 0
	var wrong := 0
	var such_as := ""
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
			var land := _made_of(gen, Vector2(x, z))
			var here := tile.colors[i]
			if absf(here.r - land.r) + absf(here.g - land.g) + absf(here.b - land.b) > 0.001 or here.a > land.a + 0.001:
				wrong += 1
				such_as = "%s: %s and %s" % [Vector2(x, z), here, land]
	t.check(asked > 2000 and wrong == 0, "the ground by the city is made of what the land is there (%d points, %d otherwise) %s" % [asked, wrong, such_as])


func _what_bobs() -> void:
	var items := t.get_tree().get_nodes_in_group("world_item")
	var still := items.filter(func(one: Node3D) -> bool: return not one.is_processing())
	t.check(still.size() > 10 and items.all(func(one: Node3D) -> bool: return one.is_processing() == (one.def.get("animate", "") == "bob")),
			"only what bobs is called in every picture (%d of %d things)" % [items.size() - still.size(), items.size()])


## The light of a cloudy day set anew ten times a second is that of every picture, the wind goes
## on in between, and lightning and the light under water are of every picture still.
func _the_light() -> void:
	var clock: Node = main.day_night
	var weather: Node = main.weather
	var hour: float = clock.time_of_day
	var stood: bool = clock.paused
	clock.paused = true
	clock.set_time(13.0)
	weather.at_once("overcast")
	Screen.sparing = false
	for i in 5:
		await t.get_tree().process_frame
	var asked := _lit()
	Screen.sparing = true
	await _until_it_rests(clock)
	var went := 0.0
	var made := 0
	var other := 0
	var still := 0
	for i in 120:
		var gusts := Wind.went
		await t.get_tree().process_frame
		went += main.get_process_delta_time()
		made += int(clock._waited == 0.0)
		still += int(Wind.went == gusts)
		var now := _lit()
		for k in now.size():
			if absf(now[k] - asked[k]) > 0.004:
				other += 1
	t.check(made >= 1 and made * clock.EVERY <= went + 2.0 * clock.EVERY and other == 0 and still == 0,
			"on a sparing device the light of a cloudy day is set %d times in %.1f s, the same as in every picture (%d values otherwise), and the wind never stands (%d of 120 pictures)" % [made, went, other, still])
	weather._flash = 1.0
	for i in 200:
		await t.get_tree().process_frame
		if clock.sky.flash > 0.0:
			break
	var fades := []
	while clock.sky.flash > 0.0 and fades.size() < 200:
		fades.append(clock.sky.flash)
		await t.get_tree().process_frame
	var stuck := range(1, fades.size()).filter(func(i: int) -> bool: return fades[i] >= fades[i - 1]).size()
	t.check(not fades.is_empty() and stuck == 0, "and a flash of lightning fades from picture to picture (%d, %d of them like the one before)" % [fades.size(), stuck])
	await _until_it_rests(clock)
	weather.under_water = true
	clock.hurries = true
	var waited := 0
	for i in 20:
		await t.get_tree().process_frame
		waited += int(clock._waited > 0.0)
	weather.under_water = false
	t.check(waited == 0, "under water, where it is darkened in place, it is set anew in every picture (%d of 20 not)" % waited)
	weather.at_once("clear")
	weather.forced = "overcast"
	for i in 200:
		await t.get_tree().process_frame
		if clock.sky.front > 0.0:
			break
	var stops := 0
	for i in 30:
		var edge: float = clock.sky.front
		await t.get_tree().process_frame
		stops += int(clock.sky.front <= edge)
	t.check(clock.sky.front > 0.0 and stops == 0, "a bank of cloud comes up from picture to picture (%.4f of the sky, %d of 30 pictures without)" % [clock.sky.front, stops])
	Screen.sparing = false
	weather.at_once("")
	clock.set_time(hour)
	clock.paused = stood


func _until_it_rests(clock: Node) -> void:
	for i in 200:
		await t.get_tree().process_frame
		if not clock.hurries:
			return


func _lit() -> Array[float]:
	var sun: DirectionalLight3D = main.day_night.sun
	var env: Environment = main.day_night.environment
	var sky: Node3D = main.day_night.sky
	var out: Array[float] = [sun.light_energy, env.ambient_light_energy, env.fog_density * 100.0, sky.cover, sky.stars]
	for color: Color in [sun.light_color, env.ambient_light_color, env.fog_light_color, env.background_color, sky.zenith, sky.horizon, sky.cloud_lit]:
		out.append_array([color.r, color.g, color.b])
	return out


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
		if main.terrain._player_tile == main.terrain.tile_of(player.global_position) and main.terrain._near.size() == 9 and main.terrain._queue.is_empty() and main.terrain._left.is_empty() and main.terrain._tile == null:
			return
		await t.frames(1)


## Past whatever can be used in the street: what glows is what would if all of it were asked.
func _what_there_is_to_use() -> void:
	Screen.sparing = true
	var things: Array = t.get_tree().get_nodes_in_group("interactable").filter(func(one: Node3D) -> bool: return one.is_visible_in_tree())
	var found := 0
	var asked := 0
	var other := 0
	for thing: Variant in things.slice(0, 24):
		if not is_instance_valid(thing):
			continue
		for step in 12:
			if not is_instance_valid(thing):
				break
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
	var called := 0
	for i in 90:
		await t.frames(1)
		called += int(car.is_physics_processing() or car.lights.is_processing())
	t.check(called == 0, "nor in the second and a half after (%d steps)" % called)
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


## Out of the picture nobody is posed, and whoever goes somewhere goes a few steps at a time.
## Looked at, they are in the middle of the step they would be in, and as far as they would be.
func _out_of_the_picture() -> void:
	player.global_position = Vector3(26, 0.3, 26)
	player.velocity = Vector3.ZERO
	await t.frames(20)
	var camera: Camera3D = main.camera_rig._camera
	var ahead := -camera.global_basis.z
	ahead = Vector3(ahead.x, 0.0, ahead.z).normalized()
	var spots: Array[Vector3] = [camera.global_position - ahead * 12.0, camera.global_position + ahead * 12.0]
	var bodies: Array[Node3D] = []
	for spot in spots:
		var body: Node3D = Humanoid.new()
		main.add_child(body)
		body.global_position = spot
		bodies.append(body)
	await t.frames(2)
	for i in 10:  # (up to their pace)
		for body in bodies:
			body.animate(1.4, 1.0 / 30.0)
	Screen.sparing = true
	var stood := _bones(bodies[0])
	var seen := _bones(bodies[1])
	for i in 45:
		await t.get_tree().process_frame
		for body in bodies:
			body.animate(1.4, 1.0 / 30.0)
	t.check(_off(_bones(bodies[0]), stood) == 0.0 and _off(_bones(bodies[1]), seen) > 0.1, "behind the camera nobody is posed anew, before it they walk (%.2f and %.2f rad)" % [_off(_bones(bodies[0]), stood), _off(_bones(bodies[1]), seen)])
	bodies[0].global_position = spots[1] + camera.global_basis.x
	await t.get_tree().process_frame
	for body in bodies:
		body.animate(1.4, 1.0 / 30.0)
	t.check(_off(_bones(bodies[0]), _bones(bodies[1])) < 0.12, "looked at, they are in the step they would be in (%.3f rad off at the most)" % _off(_bones(bodies[0]), _bones(bodies[1])))
	for body in bodies:
		body.free()
	var someone: Node3D = t._stander(spots[0])
	var from := someone.global_position
	var moves := 0
	someone.do({"way": [from - ahead * 30.0], "pace": 2.0, "seconds": 60.0})
	someone.set_process(false)  # (called from here, so that time goes by the same everywhere)
	for i in 60:
		var was := someone.global_position
		await t.get_tree().process_frame
		someone._process(1.0 / 30.0)
		moves += int(someone.global_position != was)
	var short := 4.0 - ((someone.global_position - from) * Vector3(1, 0, 1)).length()
	t.check(moves > 10 and moves < 30 and absf(short) < 2.0 * someone.UNSEEN + 0.05, "and whoever goes somewhere there is as far as they would be (%.2f m short after 2 s, moved in %d of 60 pictures)" % [short, moves])
	Screen.sparing = false
	someone.queue_free()


## What moves behind the camera has its patch of shade laid when it comes into the picture, and
## a car's lamps are looked at in every picture only while they blink.
func _shade_and_lamps() -> void:
	var camera: Camera3D = main.camera_rig._camera
	var ahead := -camera.global_basis.z
	ahead = Vector3(ahead.x, 0.0, ahead.z).normalized()
	var shade: Node = main.quality.get_node("GroundShade")
	var someone: Node3D = t._stander(camera.global_position - ahead * 12.0)
	Screen.sparing = true
	var laid := []
	for off: float in [-12.0, 12.0]:
		someone.global_position = camera.global_position + ahead * off
		await t.get_tree().process_frame
		shade._looked_from = camera.global_position
		shade._look()
		shade.lay()
		var i: int = shade._close.find(someone)
		laid.append(i >= 0 and shade._at[i].origin.is_equal_approx(someone.global_position))
	t.check(laid == [false, true], "shade is laid under who is in the picture, not under who is behind the camera (%s)" % [laid])
	someone.queue_free()
	var car: Node3D = main.traffic.spawn_car(player.global_position)
	var rests := car != null and await _until(func() -> bool: return car._waits and not car.lights.is_processing(), 1800)
	t.check(rests, "the lamps of a car in traffic rest while none of them blinks")
	if rests:
		car.lights.hazards = true
		var on := {}
		for i in 120:
			await t.frames(1)
			on[car.lights._left[0].visible] = true
		t.check(on.size() == 2, "and blink when they are to")
		main.traffic.retire(car)
	Screen.sparing = false


## Standing still you are moved once a picture, and fall as soon as there is nothing under you.
func _standing_still() -> void:
	player.global_position = Vector3(26, 0.3, 26)
	player.velocity = Vector3.ZERO
	Screen.sparing = true
	await t.frames(60)
	var stood := player.global_position
	player._moved_in = -1
	var again := [player._stands(), player._stands()]
	player.velocity = Vector3(1.0, 0.0, 0.0)
	again.append(player._stands())
	player.velocity = Vector3.ZERO
	t.check(again == [false, true, false], "standing still, one of a picture's steps will do; pushed, every step counts (%s)" % [again])
	player.global_position = stood + Vector3.UP
	await t.frames(90)
	t.check(absf(player.global_position.y - stood.y) < 0.02, "lifted, you come down again (%.3f m off)" % (player.global_position.y - stood.y))
	Screen.sparing = false


static func _bones(body: Node3D) -> Array[Quaternion]:
	var out: Array[Quaternion] = []
	for bone in Humanoid.Body.BONES:
		out.append(body._pelvis.get_bone_pose_rotation(bone))
	return out


static func _off(some: Array[Quaternion], other: Array[Quaternion]) -> float:
	var most := 0.0
	for i in some.size():
		most = maxf(most, some[i].angle_to(other[i]) if some[i] != other[i] else 0.0)
	return most


func _until(so: Callable, most: int) -> bool:
	for i in most:
		if so.call():
			return true
		await t.frames(1)
	return false
