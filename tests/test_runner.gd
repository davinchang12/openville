extends Node
## Headless smoke test. Run with:
##   godot --headless --path . res://tests/test_runner.tscn
## Exits with code 0 when everything passes, 1 otherwise.

const CityBuilderScript := preload("res://core/city_builder.gd")

var _failures := 0
var _main: Node


func _ready() -> void:
	_run.call_deferred()


func check(condition: bool, label: String) -> void:
	if condition:
		print("  PASS  ", label)
	else:
		_failures += 1
		printerr("  FAIL  ", label)


func frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _run() -> void:
	print("== Content ==")
	check(Content.errors.is_empty(), "content loads without errors %s" % [Content.errors])
	check(Content.items.size() >= 14, "items loaded (%d)" % Content.items.size())
	check(Content.vehicles.size() >= 4, "vehicles loaded (%d)" % Content.vehicles.size())
	check(Content.regions.has("bayport"), "Bayport region present")
	check(Content.regions.has("jakarta"), "Jakarta region present")

	print("== World ==")
	_main = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child(_main)
	await frames(60)
	var player: CharacterBody3D = _main.player
	check(GameState.region_id == "bayport", "Bayport is the default region")
	check(GameState.format_money(1500) == "$1,500", "money shows in dollars (%s)" % GameState.format_money(1500))
	check(player.is_on_floor(), "player stands on the ground (y=%.2f)" % player.global_position.y)
	var walkers := get_tree().get_nodes_in_group("npc").filter(func(n: Node) -> bool: return not n.is_in_group("police"))
	check(walkers.size() == 24, "24 pedestrians spawned (%d)" % walkers.size())
	check(get_tree().get_nodes_in_group("vehicle").size() == 4, "3 parked vehicles and a boat spawned")
	var parked_high := 0.0
	for parked in get_tree().get_nodes_in_group("vehicle"):
		if not parked.water:
			parked_high = maxf(parked_high, absf(parked.global_position.y - parked.home.origin.y))
	check(parked_high < 0.05, "every parked vehicle stands on the road where it was put (furthest off: %.2f m)" % parked_high)

	var said: Array = []
	GameState.subtitle.connect(func(speaker, text): said.append([speaker, text]))

	var batcher: RefCounted = load("res://core/mesh_batcher.gd").new()
	for i in 300:
		batcher.add("box", Transform3D(Basis(), Vector3(i, 0, 0)), StandardMaterial3D.new())
	var big: MeshInstance3D = batcher.build("Big")
	check(big.mesh.get_surface_count() == 256 and big.get_child_count() == 1 and big.get_child(0).mesh.get_surface_count() == 44, "a batch with 300 materials is split into meshes of at most 256 surfaces")
	big.free()

	print("== Calendar & weather ==")
	var clock: Node = _main.day_night
	var sky: Node = _main.weather
	check(clock.day == 0 and clock.date_text() == "Tue 1 Jun", "the game starts on Tuesday 1 June 2027 (%s)" % clock.date_text())
	var saved_hour: float = clock.time_of_day
	clock.set_time(23.995)
	await frames(60)
	check(clock.day == 1 and clock.date_text() == "Wed 2 Jun", "midnight turns the date (%s)" % clock.date_text())
	var states := {}
	var same := true
	for d in 7:
		for slot in 8:
			clock.day = d
			clock.time_of_day = slot * 3.0 + 1.0
			var w: String = sky.scheduled()
			same = same and w == sky.scheduled()
			states[w] = true
	check(same and states.size() >= 3, "each date and hour has its own weather, the same every time (%s in a week)" % ", ".join(states.keys()))
	clock.day = 1
	clock.set_time(saved_hour)
	sky.forced = "rain"
	await frames(240)
	check(sky.state == "rain" and sky._rain_fx.emitting, "rain falls when it rains")
	sky.wet = 1.0
	await frames(2)
	var wet_car := _first_vehicle("base.hatchback")
	check(absf(wet_car._road_grip() - 0.65) < 0.01 and Materials.wet > 0.95, "soaked roads turn glossy and cost tyres a third of their grip")
	sky.forced = ""
	sky.wet = 0.0
	Materials.set_wet(0.0)
	await frames(2)

	print("== Island ==")
	var gen: RefCounted = _main.world_gen
	check(gen != null and _main.terrain != null, "Bayport stands on a generated island")
	check(is_equal_approx(gen.height(80, 80), -0.3), "the city ground is flattened")
	check(gen.height(gen.center.x, gen.center.y + 3000.0) < gen.sea_level, "far from the island there is open sea")
	var highest := -INF
	for i in 40:
		for j in 40:
			highest = maxf(highest, gen.height(gen.center.x - 1500 + i * 75, gen.center.y - 1500 + j * 75))
	check(highest > 120.0, "the island has mountains (highest %.0f m)" % highest)
	check(_main.terrain._near.size() == 9 and _main.terrain._far.size() > 100, "detailed terrain around the player, coarse terrain everywhere else")
	var inland := Vector3(-520, 0, 120)
	inland.y = gen.height(inland.x, inland.z)
	player.global_position = inland + Vector3(0, 4, 0)
	player.velocity = Vector3.ZERO
	await frames(10)
	for i in 400:
		await get_tree().physics_frame
		if _main.terrain._near.has(_main.terrain.tile_of(inland)) and i > 30:
			break
	await frames(60)
	check(absf(player.global_position.y - inland.y) < 0.6, "the player stands on the hills outside the city (%.1f vs %.1f)" % [player.global_position.y, inland.y])
	check(_main.terrain._near.has(_main.terrain.tile_of(inland)), "terrain streams in where the player goes")
	player.global_position = Vector3(2.5, 0, 22)
	player.velocity = Vector3.ZERO
	await frames(5)

	print("== Towns & roads ==")
	var net: RefCounted = gen.roads
	var towns: Array = net.settlements.filter(func(s): return s["kind"] == "town")
	check(towns.size() == 2 and net.settlements.size() == 7, "2 towns and 5 villages on the island (%d)" % net.settlements.size())
	# All gates lead into the city, so they start out reached.
	var gate_count: int = net.nodes.size() - net.settlements.size()
	var reached := {}
	for k in gate_count:
		reached[k] = true
	for pass_index in net.nodes.size():
		for e in net.edges:
			if reached.has(e["a"]) or reached.has(e["b"]):
				reached[e["a"]] = true
				reached[e["b"]] = true
	var all_reached := true
	for k in range(gate_count, net.nodes.size()):
		all_reached = all_reached and reached.has(k)
	check(all_reached, "every town and village is reachable by road from Bayport")
	var worst_grade := 0.0
	var worst_merge := 0.0
	var lowest_road := INF
	var worst_fit := 0.0
	for e in net.edges:
		var pts: PackedVector3Array = e["points"]
		for k in pts.size() - 1:
			var run := Vector2(pts[k].x, pts[k].z).distance_to(Vector2(pts[k + 1].x, pts[k + 1].z))
			var grade := absf(pts[k + 1].y - pts[k].y) / run
			var near_other := false
			for other in net.edges:
				if other != e:
					for q in other["points"]:
						near_other = near_other or Vector2(q.x, q.z).distance_to(Vector2(pts[k].x, pts[k].z)) < 25.0
			if near_other:
				worst_merge = maxf(worst_merge, grade)
			else:
				worst_grade = maxf(worst_grade, grade)
			lowest_road = minf(lowest_road, pts[k].y)
			if not e["deck"][k]:
				worst_fit = maxf(worst_fit, absf(gen.height(pts[k].x, pts[k].z) - pts[k].y))
	check(worst_grade <= 0.101, "no road is steeper than 10%% (steepest %.1f%%)" % (worst_grade * 100.0))
	check(worst_merge <= 0.151, "where roads join, the ramp stays under 15%% (steepest %.1f%%)" % (worst_merge * 100.0))
	check(lowest_road >= gen.sea_level + 0.5, "roads stay above the sea (lowest %.2f m)" % lowest_road)
	var exit: Vector3 = net.edges[0]["points"][0]
	check(absf(exit.y) < 0.01 and gen.city_rect.grow(1.0).has_point(Vector2(exit.x, exit.z)), "roads leave the city level with its streets (y=%.2f)" % exit.y)
	check(worst_fit < 0.05, "the ground follows every road off bridges (worst gap %.3f m)" % worst_fit)
	var bridges: Node3D = _main.bridges
	check(bridges != null and bridges.get_meta("spans") >= 1, "roads cross water on bridges (%s spans, %.0f m)" % [bridges.get_meta("spans") if bridges else 0, bridges.get_meta("length") if bridges else 0.0])
	var dry_spans := 0
	var span_count := 0
	var no_deck := 0
	var deck_points := 0
	var space: PhysicsDirectSpaceState3D = _main.get_world_3d().direct_space_state
	for e in net.edges:
		var pts: PackedVector3Array = e["points"]
		var k := 0
		while k < pts.size():
			if not e["deck"][k]:
				k += 1
				continue
			var first := k
			while k + 1 < pts.size() and e["deck"][k + 1]:
				k += 1
			span_count += 1
			var mid := pts[(first + k) / 2]
			if gen.height(mid.x, mid.z) >= gen.sea_level + 0.3:  # the same "wet" rule as RoadNetwork
				dry_spans += 1
			for j in range(first, k + 1):
				deck_points += 1
				var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(pts[j] + Vector3(0, 3, 0), pts[j] - Vector3(0, 3, 0)))
				if hit.is_empty() or absf(hit["position"].y - pts[j].y) > 0.15:
					no_deck += 1
			k += 1
	check(deck_points > 0 and no_deck == 0, "a deck carries the road across every bridge (%d points, %d missing)" % [deck_points, no_deck])
	var span_mid := _bridge_middle(net)
	if span_mid != Vector3.INF:
		player.global_position = span_mid + Vector3(0, 1, 8)
		var bridge_car: Node3D = _main.spawn_vehicle("base.hatchback", span_mid + Vector3(0, 0.8, 0), 0.0, "test:bridge")
		await frames(60)
		check(bridge_car.is_on_floor() and absf(bridge_car.global_position.y - span_mid.y) < 0.3, "a car stands on a bridge over the water (%.2f vs deck %.2f, ground below %.2f)" % [bridge_car.global_position.y, span_mid.y, gen.height(span_mid.x, span_mid.z)])
		bridge_car.queue_free()
		player.global_position = Vector3(2.5, 0, 22)
		player.velocity = Vector3.ZERO
		await frames(3)
	check(dry_spans == 0, "water flows under every bridge (%d of %d spans dry in the middle)" % [dry_spans, span_count])
	var tightest := INF
	for e in net.edges:
		var pts: PackedVector3Array = e["points"]
		for k in range(2, pts.size() - 2):
			# Radius of the circle through points two steps apart on either side.
			var a := Vector2(pts[k - 2].x, pts[k - 2].z)
			var b := Vector2(pts[k].x, pts[k].z)
			var c := Vector2(pts[k + 2].x, pts[k + 2].z)
			var cross := (b - a).cross(c - b)
			if absf(cross) > 0.0001:
				var r := (b - a).length() * (c - b).length() * (c - a).length() / (2.0 * absf(cross))
				tightest = minf(tightest, r)
	check(tightest > 15.0, "no bend is tighter than 15 m (tightest %.1f m)" % tightest)
	# Drive a car down a straight stretch of country road, far from the city.
	var stretch := _straight_stretch(net, gen)
	check(stretch.size() == 2, "found a straight stretch of country road")
	if stretch.size() == 2:
		var from: Vector3 = stretch[0]
		var dir: Vector3 = (stretch[1] - from).normalized()
		player.global_position = from + Vector3(0, 1, 0)
		_main.terrain.build_near_now(from)
		var road_car: Node3D = _main.spawn_vehicle("base.hatchback", from + dir * 2.0 + Vector3(0, 0.6, 0), atan2(-dir.x, -dir.z), "test:road")
		await frames(20)
		player.enter_vehicle(road_car)
		Input.action_press("move_forward")
		await frames(300)
		Input.action_release("move_forward")
		var travelled := Vector2(road_car.global_position.x - from.x, road_car.global_position.z - from.z).length()
		var off_center: float = gen.road_distance(road_car.global_position.x, road_car.global_position.z)
		var surface_y: float = gen.height(road_car.global_position.x, road_car.global_position.z)
		check(travelled > 40.0 and off_center < 2.5, "a car drives along the country road (%.0f m, %.1f m off center)" % [travelled, off_center])
		check(absf(road_car.global_position.y - surface_y) < 0.5 and road_car.is_on_floor(), "the car stays on the road surface (%.2f vs %.2f)" % [road_car.global_position.y, surface_y])
		check(_main.get_node("Roads").get_child_count() > 20, "roads are drawn along the whole network (%d pieces)" % _main.get_node("Roads").get_child_count())
		player.exit_vehicle()
		road_car.queue_free()
		player.global_position = Vector3(2.5, 0, 22)
		player.velocity = Vector3.ZERO
		_main.terrain.build_near_now(player.global_position)
		await frames(10)
	var places: Node3D = _main.settlements
	var built_ok := true
	for node in places.get_children():
		var count: int = node.get_meta("buildings")
		built_ok = built_ok and count >= 5
	check(built_ok, "every town and village has buildings (%s)" % ", ".join(places.get_children().map(func(n): return "%s %d" % [n.name, n.get_meta("buildings")])))
	var town_shops: Array = []
	for s in net.settlements:
		if s["kind"] == "town":
			town_shops.append(places.get_node(String(s["name"]).replace(" ", "")).get_meta("shops"))
	check(town_shops.size() == 2 and town_shops.min() >= 8, "town centers have rows of shops %s" % [town_shops])
	var clear_of_roads := true
	for b in places.get_meta("buildings"):
		for c in b["corners"]:
			clear_of_roads = clear_of_roads and net.distance(c.x, c.y) > net.HALF_WIDTH + 1.0
	check(clear_of_roads, "no building stands on a road (%d buildings)" % places.get_meta("buildings").size())
	var town_vendors := 0
	for item in get_tree().get_nodes_in_group("world_item"):
		if String(item.key).begins_with("town:") and item.has_tag("vendor"):
			town_vendors += 1
	check(town_vendors == 2, "each town has a street vendor (%d)" % town_vendors)
	var sign_texts := {}
	for label in places.find_children("*", "Label3D", true, false):
		sign_texts[label.text] = true
	var signed := true
	for s in net.settlements:
		signed = signed and sign_texts.has(String(s["name"]).to_upper())
	check(signed, "a name sign stands on the road into every town and village")
	# A parked car on a climbing road leans with it.
	var slope := _sloped_stretch(net)
	check(not slope.is_empty(), "found a climbing stretch of road")
	if not slope.is_empty():
		var at: Vector3 = slope["pos"]
		var uphill: Vector3 = slope["dir"]
		player.global_position = at + Vector3(0, 1, 6)
		_main.terrain.build_near_now(at)
		var hill_car: Node3D = _main.spawn_vehicle("base.hatchback", at + Vector3(0, 0.8, 0), atan2(-uphill.x, -uphill.z), "test:slope")
		await frames(90)
		var expected := rad_to_deg(atan(slope["grade"]))
		var pitch := rad_to_deg(hill_car._model.rotation.x)
		check(absf(pitch - expected) < 1.5, "a car on a %.0f%% road leans with it (nose up %.1f°, road %.1f°)" % [slope["grade"] * 100.0, pitch, expected])
		hill_car.queue_free()
		player.global_position = Vector3(2.5, 0, 22)
		player.velocity = Vector3.ZERO
		_main.terrain.build_near_now(player.global_position)
		await frames(5)
	var parked: Node3D = _first_vehicle("base.hatchback")
	check(absf(parked._model.rotation.x) < 0.01 and absf(parked._model.rotation.z) < 0.01, "a car on flat ground sits level")
	var again: RefCounted = gen.get_script().new(_main.region["world"], gen.city_rect, CityBuilderScript.gates(_main.city_cfg))
	check(again.roads.edges.size() == net.edges.size() and again.roads.settlements[0]["center"] == net.settlements[0]["center"], "the same seed gives the same towns and roads")

	print("== Highway traffic ==")
	var highway: Node3D = _main.highway
	var country := _straight_stretch(net, gen)
	player.global_position = country[0] + Vector3(0, 1, 0)
	player.velocity = Vector3.ZERO
	_main.terrain.build_near_now(country[0])
	for i in 600:
		await get_tree().physics_frame
		if highway.cars().size() >= highway.count:
			break
	var hw_cars: Array = highway.cars()
	check(hw_cars.size() >= 4, "cars drive the roads near the player (%d)" % hw_cars.size())
	var hw_on_road := 0
	var hw_right := 0
	var hw_directions := {}
	var hw_starts := {}
	for car in hw_cars:
		var p: Vector3 = car.global_position
		if gen.road_distance(p.x, p.z) < net.HALF_WIDTH and absf(p.y - net.road_height(p.x, p.z)) < 0.5:
			hw_on_road += 1
		hw_directions[car._forward] = true
		hw_starts[car] = p
	check(hw_on_road == hw_cars.size(), "they drive on the road surface (%d/%d)" % [hw_on_road, hw_cars.size()])
	await frames(150)
	var hw_moved := 0
	for car in hw_starts:
		if is_instance_valid(car) and car.is_inside_tree():
			var p: Vector3 = car.global_position
			var forward: Vector3 = -car.global_transform.basis.z
			var right := Vector3(-forward.z, 0, forward.x).normalized()
			var lane_side := 0.0
			var lane: PackedVector3Array = highway.lane_points(car._edge, car._forward)
			var nearest := 0
			for k in lane.size():
				if lane[k].distance_to(p) < lane[nearest].distance_to(p):
					nearest = k
			var road_pts: PackedVector3Array = net.edges[car._edge]["points"]
			var road_k := nearest if car._forward else road_pts.size() - 1 - nearest
			lane_side = (p - road_pts[road_k]).dot(right)
			if lane_side > 0.8:
				hw_right += 1
			if p.distance_to(hw_starts[car]) > 15.0:
				hw_moved += 1
	check(hw_moved >= hw_starts.size() - 1, "and make progress along them (%d/%d)" % [hw_moved, hw_starts.size()])
	check(hw_right >= hw_starts.size() - 1, "keeping to the right-hand lane (%d/%d)" % [hw_right, hw_starts.size()])
	var samples: Array = []
	for i in 12:
		var extra: Node3D = highway.spawn_near(player.global_position, 0.0, 2000.0)
		if extra:
			hw_directions[extra._forward] = true
			samples.append(extra)
	for extra in samples:
		highway.retire(extra)
	check(hw_directions.size() == 2, "traffic goes both ways")
	var braker: Node3D = highway.cars()[0]
	# Stand on the car's own lane a little way ahead of it.
	var ahead_of: Vector3 = braker._waypoints[mini(2, braker._waypoints.size() - 1)]
	player.global_position = ahead_of + Vector3(0, 0.5, 0)
	player.velocity = Vector3.ZERO
	await frames(240)
	check(is_instance_valid(braker) and braker.speed < 1.0, "a highway car stops for the player in its lane (%.1f m/s)" % (braker.speed if is_instance_valid(braker) else -1.0))
	var hw_victim: Node3D = highway.cars()[0]
	player.global_position = hw_victim.global_position + Vector3(1.5, 0, 0)
	hw_victim.interact(player)
	await frames(2)
	check(player.vehicle != null and String(player.vehicle.key).begins_with("taken:"), "the player can take a car on the highway")
	if player.vehicle:
		player.vehicle.queue_free()
		player.exit_vehicle()
	player.global_position = Vector3(2.5, 0, 22)
	player.velocity = Vector3.ZERO
	_main.terrain.build_near_now(player.global_position)
	await frames(5)
	var hw_far := 0
	for car in highway.cars():
		if car.global_position.distance_to(player.global_position) > highway.DESPAWN:
			hw_far += 1
	check(hw_far == 0, "cars far behind the player are dropped")

	print("== Fuel ==")
	var stations: Node3D = _main.gas_stations
	check(stations != null and stations.pumps.size() >= 6, "gas stations stand by the roads (%d pumps)" % (stations.pumps.size() if stations else 0))
	var thirsty := _first_vehicle("base.hatchback")
	# Away from any pump first: an empty tank won't pull.
	player.global_position = thirsty.global_position + Vector3(-1.5, 0, 0)
	player.enter_vehicle(thirsty)
	thirsty.fuel = 0.0
	thirsty.speed = 0.0
	Input.action_press("move_forward")
	await frames(90)
	Input.action_release("move_forward")
	check(absf(thirsty.speed) < 0.5, "an empty tank won't pull (%.1f m/s)" % thirsty.speed)
	player.exit_vehicle()
	var pump: Vector3 = stations.pumps[0]
	_main.terrain.build_near_now(pump)
	player.global_position = pump + Vector3(0, 1, 6)
	thirsty.global_position = pump + Vector3(0, 0.8, 0) + (stations.pumps[1] - pump).normalized().cross(Vector3.UP) * 1.8
	thirsty.rotation.y = atan2(-(stations.pumps[1] - pump).x, -(stations.pumps[1] - pump).z)
	thirsty.speed = 0.0
	await frames(20)
	player.enter_vehicle(thirsty)
	thirsty.fuel = 10.0
	GameState.money = 200
	await frames(360)
	check(thirsty.fuel > thirsty.fuel_capacity - 0.1 and GameState.money == 200 - int(ceil((thirsty.fuel_capacity - 10.0) * stations.price)), "stopping at a pump fills the tank, paid by the litre ($%d left)" % GameState.money)
	var full: float = thirsty.fuel
	Input.action_press("move_forward")
	await frames(240)
	Input.action_release("move_forward")
	check(thirsty.fuel < full - 0.05, "driving burns fuel (%.2f L used)" % (full - thirsty.fuel))
	player.exit_vehicle()
	thirsty.fuel = thirsty.fuel_capacity
	player.global_position = Vector3(2.5, 0, 22)
	player.velocity = Vector3.ZERO
	_main.terrain.build_near_now(player.global_position)
	await frames(5)

	print("== Fists ==")
	var npcs := get_tree().get_nodes_in_group("npc")
	var punched: Node3D = npcs[0]
	var bystander: Node3D = npcs[1]
	var brawler: Node3D = npcs[2]
	punched.fighter = false
	brawler.fighter = true
	player.global_position = punched.global_position + Vector3(0, 1, 2)
	_main.camera_rig.snap_to_target()
	await frames(40)  # NPCs near the camera wake up
	bystander.global_position = punched.global_position + Vector3(6, 0, 0)
	check(bystander.state == "walk", "a passer-by is just walking")
	_face(player, punched, 1.2)
	var landed: Node3D = player.punch()
	check(landed == punched and is_equal_approx(punched.health, 100.0 - player.PUNCH_DAMAGE), "a punch lands on whoever stands in front (%.0f hp left)" % punched.health)
	check(punched.state == "flee", "a punched pedestrian runs away (%s)" % punched.state)
	check(bystander.state == "flee", "people who saw it run too (%s)" % bystander.state)
	check(player.punch() == null, "punches need a moment between them")
	var fled_from: Vector3 = punched.global_position
	await frames(60)
	check(punched.global_position.distance_to(fled_from) > 4.0, "fleeing is a run (%.1f m in 1 s)" % punched.global_position.distance_to(fled_from))
	for i in 3:
		player._punch_cool = 0.0
		_face(player, punched, 1.2)
		player.punch()
	check(punched.state == "down", "enough punches knock someone down (%s)" % punched.state)
	punched._state_time = 0.05
	await frames(5)
	check(punched.state == "walk" and punched.health > 0.0, "they get back up after a while")
	GameState.health = GameState.MAX_HEALTH
	player._punch_cool = 0.0
	_face(player, brawler, 1.2)
	player.punch()
	check(brawler.state == "fight", "some people hit back (%s)" % brawler.state)
	await frames(150)
	check(GameState.health < GameState.MAX_HEALTH, "and it hurts (%.0f health)" % GameState.health)
	brawler._state_time = 0.0
	await frames(3)
	check(brawler.state == "walk", "the fight ends and they walk on")
	var calm_health := GameState.health
	player._calm = 6.0
	await frames(60)
	check(GameState.health > calm_health, "health comes back after a calm moment (%.0f -> %.0f)" % [calm_health, GameState.health])
	GameState.money = 200
	GameState.health = 5.0
	var clock_before: float = _main.day_night.time_of_day
	GameState.hurt(10.0)
	await frames(3)
	check(absf(fmod(_main.day_night.time_of_day - clock_before + 24.0, 24.0) - 2.0) < 0.1, "a couple of hours pass while you're out")
	_main.day_night.set_time(clock_before)
	var hospital: Dictionary = _main.landmark("hospital")
	check(GameState.health == GameState.MAX_HEALTH and GameState.money == 150, "running out of health means waking up patched up, minus a fee ($%d)" % GameState.money)
	check(not hospital.is_empty() and _flat_distance(player.global_position, hospital["pos"]) < 1.0, "back on your feet outside the hospital")
	_main.wanted.clear()
	check(InputMap.has_action("attack") and _main.touch.BUTTONS.any(func(b: Dictionary) -> bool: return b["action"] == "attack"), "punch has a key, a pad button and a touch button")
	player.global_position = Vector3(2.5, 0, 22)
	player.velocity = Vector3.ZERO
	_main.terrain.build_near_now(player.global_position)
	await frames(5)

	print("== Police ==")
	var wanted: Node = _main.wanted
	var cops := get_tree().get_nodes_in_group("police").filter(func(c: Node) -> bool: return c.get("backup") == false)
	check(cops.size() == int(_main.region["police"]["foot_patrol"]), "officers walk a beat (%d)" % cops.size())
	var station: Dictionary = _main.landmark("police_station")
	check(not station.is_empty() and not _main.landmark("hospital").is_empty(), "the city has a police station and a hospital")
	check(not wanted.witnessed(Vector3(2600, 0, 2600)), "a crime nobody sees doesn't count")
	var beat: Node3D = cops[0]
	var mark: Node3D = get_tree().get_nodes_in_group("npc")[3]
	mark.state = "walk"
	player.global_position = beat.global_position + Vector3(0, 1, 6)
	_main.camera_rig.snap_to_target()
	await frames(5)
	mark.global_position = beat.global_position + Vector3(0, 0, 4)
	mark.visible = true
	_face(player, mark, 1.2)
	player._punch_cool = 0.0
	player.punch()
	check(wanted.stars == 1, "an officer sees the assault: one star (%d)" % wanted.stars)
	await frames(20)
	check(wanted.seen and beat.state == "chase", "and comes after you (%s)" % beat.state)
	GameState.money = 500
	GameState.health = GameState.MAX_HEALTH
	wanted.heat = 6.0
	wanted._set_stars(3)
	var waited := 0
	while wanted.stars > 0 and waited < 900:
		await frames(10)
		waited += 10
	check(wanted.stars == 0 and GameState.money == 500 - 3 * int(_main.region["police"]["fine_per_star"]), "caught: busted, fined per star ($%d left, %.1f s)" % [GameState.money, waited / 60.0])
	check(GameState.health < GameState.MAX_HEALTH, "from three stars they get rough first (%.0f health)" % GameState.health)
	check(not station.is_empty() and _flat_distance(player.global_position, station["pos"]) < 1.0, "out the police station's front door")
	# Wanted, far out of sight: backup comes, then the police give up.
	player.global_position = Vector3(2.5, 0, 22) + Vector3(0, 0, -400)
	_main.terrain.build_near_now(player.global_position)
	_main.camera_rig.snap_to_target()
	wanted.heat = 3.0
	wanted._set_stars(2)
	wanted.last_seen = Vector3(2.5, 0, 22)
	await frames(200)
	var on_duty := get_tree().get_nodes_in_group("police").filter(func(c: Node) -> bool: return c.get("backup") != null).size()
	check(on_duty > cops.size(), "backup joins the chase (%d officers)" % on_duty)
	var lost := 0
	while wanted.stars > 0 and lost < 1500:
		await frames(10)
		lost += 10
	check(wanted.stars == 0, "out of sight long enough, they give up (%.1f s)" % (lost / 60.0))
	await frames(5)
	var stayed := get_tree().get_nodes_in_group("police").filter(func(c: Node) -> bool: return c.get("backup") == true)
	check(stayed.is_empty(), "backup goes home (%s)" % ", ".join(stayed.map(func(c: Node) -> String: return "%s %.0fm" % [c.state, c.global_position.distance_to(player.global_position)])))
	player.global_position = Vector3(2.5, 0, 22)
	player.velocity = Vector3.ZERO
	_main.terrain.build_near_now(player.global_position)
	await frames(5)

	print("== Patrol cars & tickets ==")
	var traffic_node: Node3D = _main.traffic
	var patrols: Array = traffic_node.patrol_cars()
	check(patrols.size() == int(_main.region["police"]["patrol_cars"]) and patrols.all(func(c: Node) -> bool: return c.is_in_group("police")), "patrol cars drive with the traffic (%d)" % patrols.size())
	wanted.clear()
	var jacked: Node3D = traffic_node.cars().filter(func(c: Node) -> bool: return not c.police)[0]
	var onlooker: Node3D = get_tree().get_nodes_in_group("npc").filter(func(n: Node) -> bool: return not n.is_in_group("police"))[5]
	onlooker.state = "walk"
	onlooker.global_position = jacked.global_position + Vector3(8, 0, 0)
	player.global_position = jacked.global_position + Vector3(1.5, 0, 0)
	jacked.interact(player)
	await frames(2)
	check(wanted.stars >= 1, "taking a car with people watching is a crime (%d stars)" % wanted.stars)
	player.exit_vehicle()
	wanted.clear()
	# A chase by car alone: the officers on foot sit this one out.
	var on_foot := get_tree().get_nodes_in_group("police").filter(func(c: Node) -> bool: return c.get("backup") != null)
	for c in on_foot:
		c.set_process(false)
	var cell_size: float = traffic_node.cell
	var far_node := Vector3.ZERO
	for nx in 4:
		for nz in 4:
			var spot := Vector3(nx * cell_size, 0, nz * cell_size)
			var spot_gap := INF
			for car in patrols:
				spot_gap = minf(spot_gap, car.global_position.distance_to(spot))
			var best_nearest := INF
			for car in patrols:
				best_nearest = minf(best_nearest, car.global_position.distance_to(far_node))
			if spot_gap > best_nearest:
				far_node = spot
	var start_gap := INF
	for car in patrols:
		start_gap = minf(start_gap, car.global_position.distance_to(far_node))
	player.global_position = far_node + Vector3(0, 0.2, 0)
	player.velocity = Vector3.ZERO
	_main.camera_rig.snap_to_target()
	wanted.heat = 3.0
	wanted._set_stars(2)
	wanted.last_seen = player.global_position
	var deployed: Node3D = null
	var chase_time := 0
	# A patrol car averages about 8 m/s on a chase (15 on the straights, 6 through every
	# junction) and may have 360 m to drive: across the grid both ways, after finishing the
	# lane it is on. That is 45 s; the limit used to be 40, and runs took up to 38.
	while deployed == null and chase_time < 3600 and wanted.stars > 0:
		await frames(10)
		chase_time += 10
		wanted.unseen_time = 0.0  # the cars may need a while to get here
		# Backup called in on foot while we wait sits it out too (it would get here first).
		for c in get_tree().get_nodes_in_group("police"):
			if c.get("backup") != null and not on_foot.has(c):
				on_foot.append(c)
				c.set_process(false)
		for car in patrols:
			if car._deploy_cool > 0.0:
				deployed = car
	check(patrols.all(func(c: Node) -> bool: return c.state == "chase") and (deployed == null or deployed._siren == null or deployed._siren.playing), "on a chase, patrol cars turn their sirens on")
	check(deployed != null and deployed.global_position.distance_to(player.global_position) < 20.0, "a patrol car runs you down and stops (from %.0f m away in %.1f s)" % [start_gap, chase_time / 60.0])
	var out_of_car := get_tree().get_nodes_in_group("police").filter(func(c: Node) -> bool: return c.get("backup") == true and deployed != null and c.global_position.distance_to(deployed.global_position) < 6.0)
	check(out_of_car.size() >= 2, "and two officers get out (%d)" % out_of_car.size())
	wanted.clear()
	for c in on_foot:
		c.set_process(true)
	await frames(5)
	# Red light, with a patrol car watching: a ticket.
	var ride := _first_vehicle("base.hatchback")
	var junction := Vector3(cell_size, 0, cell_size)
	var watcher: Node3D = patrols[0]
	var other_patrol: Node3D = patrols[1]
	watcher.set_physics_process(false)
	other_patrol.set_physics_process(false)
	var watcher_home: Vector3 = watcher.global_position
	var other_home: Vector3 = other_patrol.global_position
	watcher.global_position = junction + Vector3(-cell_size * 0.5, 0, 2.8)
	other_patrol.global_position = Vector3(2000, 0, 2000)
	# Nothing queued at the light in our lane (we'd crash into it now).
	for car in traffic_node.cars():
		if not car.police and car.global_position.distance_to(junction) < 45.0:
			car.remove_from_group("traffic")
			car.queue_free()
	GameState.health = GameState.MAX_HEALTH
	ride.repair()
	ride.global_position = junction + Vector3(2.8, 0.6, 16)
	ride.rotation.y = 0.0
	player.enter_vehicle(ride)
	ride.speed = 10.0
	traffic_node.signal_time = 14.0  # roads along X have green, so along Z it's red
	traffic_node._ticket_cool = 0.0
	GameState.money = 300
	Input.action_press("move_forward")
	await frames(90)
	Input.action_release("move_forward")
	check(GameState.money == 300 - int(_main.region["police"]["red_light_fine"]) and traffic_node.last_ticket == Vector2i(1, 1), "running a red light near a patrol car: a ticket ($%d left)" % GameState.money)
	watcher.global_position = Vector3(-2000, 0, -2000)
	traffic_node._ticket_cool = 0.0
	ride.global_position = junction + Vector3(2.8, 0.6, 16)
	ride.rotation.y = 0.0
	ride.speed = 10.0
	traffic_node.signal_time = 14.0
	traffic_node._in_junction = Vector2i(-1, -1)
	Input.action_press("move_forward")
	await frames(90)
	Input.action_release("move_forward")
	check(GameState.money == 300 - int(_main.region["police"]["red_light_fine"]), "with no patrol car around, nobody writes one ($%d)" % GameState.money)
	player.exit_vehicle()
	watcher.global_position = watcher_home
	other_patrol.global_position = other_home
	watcher.set_physics_process(true)
	other_patrol.set_physics_process(true)
	player.global_position = Vector3(2.5, 0, 22)
	player.velocity = Vector3.ZERO
	_main.terrain.build_near_now(player.global_position)
	await frames(5)

	print("== Crashes & damage ==")
	var wreck_car := _first_vehicle("base.hatchback")
	_main.terrain.build_near_now(wreck_car.global_position)
	wreck_car.repair()
	var lane_pos: Vector3 = wreck_car.global_position
	var crash_heading: Vector3 = -wreck_car.global_transform.basis.z
	var wall := StaticBody3D.new()
	var wall_shape := CollisionShape3D.new()
	wall_shape.shape = BoxShape3D.new()
	wall_shape.shape.size = Vector3(6, 3, 1)
	wall.add_child(wall_shape)
	_main.add_child(wall)
	wall.global_position = lane_pos + crash_heading * 14.0 + Vector3(0, 1.5, 0)
	wall.look_at(wall.global_position + crash_heading, Vector3.UP)
	player.global_position = lane_pos + Vector3(1.5, 0, 0)
	player.enter_vehicle(wreck_car)
	GameState.health = GameState.MAX_HEALTH
	wreck_car.speed = 16.0
	var hardest_hit := 0.0
	Input.action_press("move_forward")
	for i in 120:
		await get_tree().physics_frame
		hardest_hit = maxf(hardest_hit, wreck_car.last_impact)
		if hardest_hit > 0.0 and i > 5:
			break
	Input.action_release("move_forward")
	await frames(2)
	check(hardest_hit > 10.0 and wreck_car.health < 100.0 and wreck_car.speed < 2.0, "a head-on crash stops the car and damages it (hit at %.1f m/s, health %.0f)" % [hardest_hit, wreck_car.health])
	check(GameState.health < GameState.MAX_HEALTH, "and hurts the driver (%.0f health)" % GameState.health)
	player.exit_vehicle()
	wall.queue_free()
	# Bins and signs get knocked over.
	var bins := get_tree().get_nodes_in_group("prop")
	check(bins.size() > 20, "the city has bins and sign posts to knock over (%d)" % bins.size())
	var bin: RigidBody3D = bins.filter(func(b: Node) -> bool: return b.kind == "bin")[0]
	# Stood in the road (the curb would stop the car first: suspension is the next step).
	wreck_car.repair()
	wreck_car.global_position = wreck_car.home.origin + Vector3(0, 0.6, 0)
	wreck_car.global_transform.basis = wreck_car.home.basis
	bin.global_position = wreck_car.global_position - wreck_car.global_transform.basis.z * 9.0 - Vector3(0, 0.6, 0)
	var bin_home := bin.global_position
	wreck_car.velocity = Vector3.ZERO
	player.global_position = wreck_car.global_position + Vector3(1.5, 0, 0)
	player.enter_vehicle(wreck_car)
	wreck_car.speed = 9.0
	Input.action_press("move_forward")
	await frames(90)
	Input.action_release("move_forward")
	check(bin.knocked and bin.global_position.distance_to(bin_home) > 1.0, "driving into a bin knocks it flying (%.1f m)" % bin.global_position.distance_to(bin_home))
	check(wreck_car.health > 95.0, "without much harm to the car (health %.0f)" % wreck_car.health)
	check(absf(wreck_car.global_position.y - wreck_car.home.origin.y) < 1.0, "and the car stays on the road (y %.1f)" % wreck_car.global_position.y)
	player.exit_vehicle()
	# Smoke, fire, explosion.
	wreck_car.speed = 0.0
	wreck_car.set_condition(35.0)
	await frames(2)
	check(wreck_car.damage._smoke != null and wreck_car.damage._fire == null, "a beaten-up car smokes")
	var bystander_npc: Node3D = get_tree().get_nodes_in_group("npc").filter(func(n: Node) -> bool: return not n.is_in_group("police"))[2]
	bystander_npc.state = "walk"
	bystander_npc.global_position = wreck_car.global_position + Vector3(3, 0, 0)
	bystander_npc.set_process(false)  # stays put to watch the fire
	player.global_position = wreck_car.global_position + Vector3(0, 0.2, 5.0)
	GameState.health = GameState.MAX_HEALTH
	wreck_car.health = 10.0
	await frames(10)
	check(wreck_car.damage._fire != null, "a wrecked-enough car catches fire")
	var burn := 0
	while not wreck_car.wrecked and burn < 600:
		await frames(10)
		burn += 10
	check(wreck_car.wrecked and not wreck_car.can_interact(player), "and explodes, leaving a wreck you can't drive (%.1f s)" % (burn / 60.0))
	check(bystander_npc.state == "down" and GameState.health < GameState.MAX_HEALTH, "the blast knocks people over and hurts you (%s, %.0f health; blast at %s, npc %.1f m, you %.1f m)" % [bystander_npc.state, GameState.health,
		wreck_car.damage.last_blast, bystander_npc.global_position.distance_to(wreck_car.damage.last_blast), player.global_position.distance_to(wreck_car.damage.last_blast)])
	bystander_npc.set_process(true)
	# The wreck is far away, but you are standing where it would come back: not yet.
	var wreck_far: Vector3 = wreck_car.home.origin + Vector3(0, 0, 300)
	wreck_car.global_position = wreck_far
	wreck_car._wrecked_for = wreck_car.TOW_AFTER
	player.global_position = wreck_car.home.origin + Vector3(3, 0.2, 0)
	_main.camera_rig.snap_to_target()
	await frames(5)
	check(wreck_car.wrecked and wreck_car.global_position.distance_to(wreck_far) < 0.5, "a wreck isn't towed home while you stand at its home")
	player.global_position = Vector3(2.5, 0, 22) + Vector3(0, 0, -300)
	_main.camera_rig.snap_to_target()
	await frames(5)
	check(not wreck_car.wrecked and wreck_car.global_position.distance_to(wreck_car.home.origin) < 0.5, "out of sight, the wreck is towed home, good as new")
	# Repairs at the pumps.
	var shop_pump: Vector3 = _main.gas_stations.pumps[0]
	_main.terrain.build_near_now(shop_pump)
	wreck_car.global_position = shop_pump + Vector3(0, 0.8, 0) + (_main.gas_stations.pumps[1] - shop_pump).normalized().cross(Vector3.UP) * 1.8
	wreck_car.speed = 0.0
	wreck_car.fuel = wreck_car.fuel_capacity
	wreck_car.set_condition(60.0)
	player.global_position = wreck_car.global_position + Vector3(1.5, 0.5, 0)
	await frames(10)
	player.enter_vehicle(wreck_car)
	GameState.money = 200
	await frames(30)
	check(wreck_car.health == 100.0 and GameState.money == 160, "stopped at a pump with the tank full, the dents get fixed ($%d left)" % GameState.money)
	# A vehicle with no tank at all (fuel_capacity 0, like a region's minibus) is fixed too.
	var tank_size: float = wreck_car.fuel_capacity
	wreck_car.fuel_capacity = 0.0
	wreck_car.fuel = 0.0
	wreck_car.set_condition(80.0)
	await frames(30)
	check(wreck_car.health == 100.0 and GameState.money == 140, "a vehicle without a fuel tank gets its dents fixed too ($%d left)" % GameState.money)
	wreck_car.fuel_capacity = tank_size
	wreck_car.fuel = tank_size
	player.exit_vehicle()
	wreck_car.global_position = wreck_car.home.origin
	wreck_car.global_transform = wreck_car.home
	GameState.health = GameState.MAX_HEALTH
	player.global_position = Vector3(2.5, 0, 22)
	player.velocity = Vector3.ZERO
	_main.terrain.build_near_now(player.global_position)
	await frames(5)

	print("== Boats ==")
	var boat: Node3D = _first_vehicle("base.boat")
	check(_main.pier != null and boat != null, "a boat is moored at a pier off Bayport")
	if boat:
		var pier_end: Vector3 = _main.pier.get_meta("end")
		check(gen.height(pier_end.x, pier_end.z) < gen.sea_level - 1.5, "the pier reaches deep water (%.1f m below the sea)" % (gen.sea_level - gen.height(pier_end.x, pier_end.z)))
		await frames(30)
		check(absf(boat.global_position.y - gen.sea_level) < 0.25, "the boat floats on the water (y=%.2f, sea %.2f)" % [boat.global_position.y, gen.sea_level])
		player.global_position = boat.global_position + Vector3(0, 1, 0)
		player.enter_vehicle(boat)
		var boat_start: Vector3 = boat.global_position
		Input.action_press("move_forward")
		await frames(240)
		Input.action_release("move_forward")
		var sailed := Vector2(boat.global_position.x - boat_start.x, boat.global_position.z - boat_start.z).length()
		check(sailed > 20.0 and absf(boat.global_position.y - gen.sea_level) < 0.3, "the boat sails out to sea (%.0f m)" % sailed)
		player.exit_vehicle()
		check(player.vehicle == boat, "you can't step off into open water")
		# Head back to land at full throttle: the boat stops short of the shore.
		boat.rotation.y += PI
		boat.speed = 0.0
		Input.action_press("move_forward")
		var lowest_depth := INF
		for i in 900:
			await get_tree().physics_frame
			lowest_depth = minf(lowest_depth, gen.sea_level - gen.height(boat.global_position.x, boat.global_position.z))
		Input.action_release("move_forward")
		check(lowest_depth > 0.0, "the boat never runs onto land (shallowest %.1f m of water)" % lowest_depth)
		var mooring: Dictionary = _main.pier.get_meta("mooring")
		boat.global_position = mooring["pos"]
		boat.rotation.y = mooring["yaw"]
		boat.speed = 0.0
		await frames(10)
		player.exit_vehicle()
		check(player.vehicle == null and absf(player.global_position.y - (pier_end.y + 0.2)) < 0.5, "step off the boat onto the pier (y=%.2f, deck %.2f)" % [player.global_position.y, pier_end.y])
		player.global_position = Vector3(2.5, 0, 22)
		player.velocity = Vector3.ZERO
		await frames(5)

	print("== Traffic & minimap ==")
	# The sections above cleared cars out of their way and took one. The street refills at
	# one car every few seconds: wait for that, not for however many happened to be missing.
	var refill := 0
	while _main.traffic.cars().filter(func(c: Node) -> bool: return not c.police).size() < 14 and refill < 3600:
		await frames(30)
		refill += 30
	var traffic_cars: Array = _main.traffic.cars().filter(func(c: Node) -> bool: return not c.police)
	check(traffic_cars.size() == 14, "14 cars drive around Bayport, refilled after %.0f s (%d)" % [refill / 60.0, traffic_cars.size()])
	var starts := {}
	for car in traffic_cars:
		starts[car] = car.global_position
	# Long enough for cars waiting at a red light to get a green one.
	await frames(720)
	var moved := 0
	var on_right := 0
	for car in traffic_cars:
		if car.global_position.distance_to(starts[car]) > 3.0:
			moved += 1
		var forward: Vector3 = -car.global_transform.basis.z
		var right := Vector3(-forward.z, 0, forward.x)
		# Distance from the nearest road center line, measured to the car's right.
		var cell: float = _main.traffic.cell
		var dx: float = car.global_position.x - roundf(car.global_position.x / cell) * cell
		var dz: float = car.global_position.z - roundf(car.global_position.z / cell) * cell
		var offset := Vector3(dx, 0, 0) if absf(forward.z) > 0.9 else Vector3(0, 0, dz)
		if offset.dot(right) > 1.0:
			on_right += 1
	check(moved >= 10, "most cars are moving (%d/14)" % moved)
	check(on_right >= 10, "cars keep to the right-hand lane (%d/14)" % on_right)
	var signalled := 0
	var braked := 0
	for i in 40:
		await frames(15)
		for car in traffic_cars:
			if is_instance_valid(car) and car.lights.signalling() != 0:
				signalled += 1
			if is_instance_valid(car) and car.lights.braking:
				braked += 1
	check(signalled > 0 and braked > 0, "traffic signals before turns and shows brake lights (%d, %d samples)" % [signalled, braked])
	check(_main.minimap != null and _main.minimap.is_visible_in_tree(), "the minimap is on screen")
	var mini: Control = _main.minimap
	check(mini._roads.size() == _main.world_gen.roads.edges.size() and mini._houses.size() > 50, "the minimap knows every road and town building (%d roads, %d buildings)" % [mini._roads.size(), mini._houses.size()])
	var fine_wait := 0
	while mini._fine_task >= 0 and fine_wait < 1800:
		await frames(30)
		fine_wait += 30
	check(mini.map_texture.get_width() == mini.FINE_MAP, "the sharper island picture is built in the background (%d px, %.1f s more)" % [mini.map_texture.get_width(), fine_wait / 60.0])
	var victim: Node3D = traffic_cars[0]
	player.global_position = victim.global_position + Vector3(1.5, 0, 0)
	victim.interact(player)
	await frames(2)
	check(player.vehicle != null and String(player.vehicle.key).begins_with("taken:"), "the player takes a car from traffic")
	var taken_key := String(player.vehicle.key) if player.vehicle else ""
	var taken_id: String = player.vehicle.vehicle_id
	player.exit_vehicle()
	await frames(2)
	check(_main.traffic.cars().filter(func(c: Node) -> bool: return not c.police).size() == 13 and not is_instance_valid(victim), "the taken car left the traffic")
	_main.wanted.clear()

	print("== Traffic lights, horns & sound ==")
	var traffic: Node3D = _main.traffic
	traffic.signal_time = 0.0
	check(traffic.signal_for("z") == "green" and traffic.signal_for("x") == "red", "lights start green for one road, red for the other")
	traffic.signal_time = 14.0
	check(traffic.signal_for("x") == "green" and traffic.signal_for("z") == "red", "then they swap")
	traffic.set_process(false)  # hold the lights and stop respawns while we test
	for car in get_tree().get_nodes_in_group("traffic"):
		car.remove_from_group("traffic")
		car.queue_free()
	var test_car: Node3D = load("res://core/traffic_car.gd").new()
	var lane: Array = traffic.lane(Vector2i(1, 0), Vector2i(1, 1))
	test_car.setup(traffic, "base.hatchback", Content.vehicles["base.hatchback"], Vector2i(1, 0), Vector2i(1, 1), lane[0], 9.0)
	test_car.runs_reds = false
	traffic.add_child(test_car)
	# Two more cars on parallel roads; each picks its own way on through the junction, so
	# between them some will be about to turn.
	var others: Array[Node3D] = []
	for x in [2, 3]:
		var other: Node3D = load("res://core/traffic_car.gd").new()
		var other_lane: Array = traffic.lane(Vector2i(x, 0), Vector2i(x, 1))
		other.setup(traffic, "base.hatchback", Content.vehicles["base.hatchback"], Vector2i(x, 0), Vector2i(x, 1), other_lane[0], 9.0)
		other.runs_reds = false
		other.set_meta("stop_line", other_lane[1])
		traffic.add_child(other)
		others.append(other)
	player.global_position = Vector3(-20, 0, -20)
	await frames(480)
	var stop_line: Vector3 = lane[1]
	check(test_car.speed < 0.3 and test_car.global_position.distance_to(stop_line) < 2.0, "a car stops at the red light (%.1f m from the line)" % test_car.global_position.distance_to(stop_line))
	var stopped := 0
	for other in others:
		if other.speed < 0.3 and other.global_position.distance_to(other.get_meta("stop_line")) < 2.0:
			stopped += 1
		other.remove_from_group("traffic")
		other.queue_free()
	check(stopped == 2, "cars stop at red whether they go straight or turn next (%d/2)" % stopped)
	traffic.signal_time = 0.0
	await frames(180)
	check(test_car.global_position.distance_to(stop_line) > 4.0, "it drives on when the light turns green (%.1f m past the line)" % test_car.global_position.distance_to(stop_line))
	said.clear()
	await frames(5)
	var fwd: Vector3 = -test_car.global_transform.basis.z
	player.global_position = test_car.global_position + fwd * 4.5
	player.velocity = Vector3.ZERO
	await frames(140)
	var honked := false
	for line in said:
		if line[1] == Content.t("driver_move"):
			honked = true
	check(honked, "a driver honks and shouts when the player blocks the road")
	check(Audio.stream("sounds/engine_car.wav", true) != null and Audio.stream("sounds/engine_car.wav", true).loop_mode == AudioStreamWAV.LOOP_FORWARD, "engine sound loads and loops")
	check(_first_vehicle("base.scooter")._engine != null, "vehicles have an engine sound")

	print("== Pedestrians crossing ==")
	var walker: Node3D = get_tree().get_nodes_in_group("npc")[0]
	walker.block = Vector2i(1, 1)
	walker._ring = walker._ring_points(walker.block)
	walker.position = walker._ring[0]
	walker._index = 1
	walker.speed = 3.0
	walker.cross_chance = 0.0  # only the crossing we ask for
	var west: Array = walker._crossings_at(0).filter(func(o): return o[0] == Vector2i(0, 1))[0]
	traffic.signal_time = 0.0  # cars on that road have green: the pedestrian must wait
	walker.plan_crossing(west)
	await frames(150)
	check(walker.is_crossing() and walker.block == Vector2i(1, 1) and walker.global_position.distance_to(west[1]) < 0.3, "a pedestrian waits at the curb while cars have green")
	traffic.signal_time = 14.0  # now the cars on that road have red
	await frames(600)
	check(walker.block == Vector2i(0, 1) and not walker.is_crossing(), "the pedestrian crosses the zebra to the next block on red")
	walker.position = test_car.global_position - test_car.global_transform.basis.z * 5.0
	walker.position.y = 0.0
	walker._path.assign([walker.position])  # standing on the road
	walker._wait_axis = "z"
	test_car._impatient = 0.0
	check(test_car._blocked(), "cars brake for a pedestrian on the road")
	walker._path.clear()
	walker._wait_axis = ""
	walker._ring = walker._ring_points(walker.block)
	test_car.queue_free()

	print("== Carry & deliver ==")
	var box := _first_item("base.parcel_box")
	player.global_position = box.global_position + Vector3(-1.0, 0, 0)
	player.update_focus()
	check(player.focus == box, "parcel box is the usable thing nearby")
	check(box.get_child(0).get_child(0).material_overlay != null, "the parcel box glows softly (no text prompt)")
	player.focus.interact(player)
	check(GameState.carrying == "base.parcel_box", "player carries the parcel in their hands")
	await frames(2)
	check(player._held != null, "the parcel is visible in the player's hands")
	var money_before := GameState.money
	var dropoff := _first_item("base.delivery_point")
	player.global_position = dropoff.global_position + Vector3(-1.0, 0, 0)
	await frames(20)
	check(GameState.money == money_before + 15, "walking up to the drop-off delivers automatically (+$15)")
	check(GameState.carrying == "", "hands are empty after delivering")

	print("== Phone & jobs ==")
	var phone: Control = _main.phone
	phone.toggle()
	check(phone.visible, "P opens the phone")
	phone.toggle()
	check(not phone.visible, "P closes the phone")
	var jobs: Node = _main.jobs
	check(jobs.offers.size() == 4, "the jobs app offers 3 deliveries in town and 1 out of town (%d)" % jobs.offers.size())
	var far_offer: Dictionary = jobs.offers[3]
	var far_town := ""
	for s in net.settlements:
		if Vector2(far_offer["dropoff"].x, far_offer["dropoff"].z).distance_to(s["center"]) < s["radius"]:
			far_town = s["name"]
	check(far_offer["distance"] >= 600.0 and far_town != "" and far_town in String(far_offer["to"]), "the out-of-town job goes to %s (%s, %d m, %s)" % [far_town, far_offer["to"], int(far_offer["distance"]), GameState.format_money(far_offer["reward"])])
	var offer: Dictionary = jobs.offers[0]
	jobs.accept(0)
	check(not jobs.active.is_empty() and jobs.parcel_node() != null and jobs.dropoff_node() != null, "accepting a job puts a parcel and a drop-off in the city")
	var job_parcel: Node3D = jobs.parcel_node()
	player.global_position = job_parcel.global_position + Vector3(-1.0, 0, 0)
	player.update_focus()
	player.focus.interact(player)
	check(GameState.carrying_job, "the player picks up the job parcel")
	player.drop_carried()
	await frames(2)
	check(not jobs.active.is_empty() and jobs.parcel_node() != null, "putting the job parcel down keeps the job going")
	player.global_position = jobs.parcel_node().global_position + Vector3(-0.8, 0, 0)
	player.update_focus()
	player.focus.interact(player)
	check(GameState.carrying_job, "and picking it up again still counts")
	money_before = GameState.money
	var region_drop := _first_item("base.delivery_point")
	player.global_position = region_drop.global_position + Vector3(-1.0, 0, 0)
	await frames(20)
	check(GameState.money == money_before and GameState.carrying_job, "other drop-offs don't take a job parcel")
	player.global_position = jobs.dropoff_node().global_position + Vector3(-1.0, 0, 0)
	await frames(20)
	check(GameState.money == money_before + int(offer["reward"]), "delivering to the job's drop-off pays the job (+%s)" % GameState.format_money(int(offer["reward"])))
	check(jobs.active.is_empty() and jobs.completed == 1 and jobs.offers.size() == 4, "the job is done and new offers appear")
	# The out-of-town run, start to finish.
	jobs.accept(3)
	var far_job: Dictionary = jobs.active
	player.global_position = jobs.parcel_node().global_position + Vector3(-1.0, 0, 0)
	player.update_focus()
	player.focus.interact(player)
	money_before = GameState.money
	var far_drop: Vector3 = jobs.dropoff_node().global_position
	_main.terrain.build_near_now(far_drop)
	player.global_position = far_drop + Vector3(-1.0, 0.5, 0)
	await frames(30)
	check(GameState.money == money_before + int(far_job["reward"]), "delivering out of town pays the job (+%s)" % GameState.format_money(int(far_job["reward"])))
	player.global_position = Vector3(2.5, 0, 22)
	player.velocity = Vector3.ZERO
	_main.terrain.build_near_now(player.global_position)
	await frames(5)

	print("== Touch controls ==")
	var touch: Control = _main.touch
	get_tree().root.size = Vector2i(1280, 720)  # headless starts at 64x64
	await _input_frames()
	var screen: Vector2 = touch.get_viewport_rect().size
	var down := InputEventScreenTouch.new()
	down.index = 0
	down.position = Vector2(screen.x * 0.2, screen.y * 0.55)
	down.pressed = true
	Input.parse_input_event(down)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = down.position + Vector2(0, -90)
	drag.relative = Vector2(0, -90)
	Input.parse_input_event(drag)
	await _input_frames()
	check(touch.visible, "touch controls show up at the first touch")
	check(Input.is_action_pressed("move_forward") and Input.get_action_strength("move_forward") > 0.9, "pushing the left stick up walks forward (%.2f)" % Input.get_action_strength("move_forward"))
	var up := InputEventScreenTouch.new()
	up.index = 0
	up.position = drag.position
	up.pressed = false
	Input.parse_input_event(up)
	await _input_frames()
	check(not Input.is_action_pressed("move_forward"), "letting go stops")
	var yaw_before: float = _main.camera_rig.yaw
	var look_down := InputEventScreenTouch.new()
	look_down.index = 1
	look_down.position = Vector2(screen.x * 0.6, screen.y * 0.4)
	look_down.pressed = true
	Input.parse_input_event(look_down)
	var look_drag := InputEventScreenDrag.new()
	look_drag.index = 1
	look_drag.position = look_down.position + Vector2(120, 0)
	look_drag.relative = Vector2(120, 0)
	Input.parse_input_event(look_drag)
	var look_up := InputEventScreenTouch.new()
	look_up.index = 1
	look_up.position = look_drag.position
	look_up.pressed = false
	Input.parse_input_event(look_up)
	await _input_frames()
	check(absf(_main.camera_rig.yaw - yaw_before) > 0.5, "dragging on the right turns the camera")
	var phone_index: int = touch.BUTTONS.map(func(b: Dictionary) -> String: return b["action"]).find("phone")
	var phone_button: Rect2 = touch._button_rect(phone_index)
	var tap := InputEventScreenTouch.new()
	tap.index = 2
	tap.position = phone_button.get_center()
	tap.pressed = true
	Input.parse_input_event(tap)
	tap = tap.duplicate()
	tap.pressed = false
	Input.parse_input_event(tap)
	await _input_frames()
	check(_main.phone.visible, "the phone button opens the phone")
	_main.phone.toggle()
	await _input_frames()

	print("== Buy & eat ==")
	var cart := _first_item("bayport.hotdog_cart")
	said.clear()
	player.global_position = cart.global_position + Vector3(-1.4, 0, 0)
	await frames(20)
	check(said.size() > 0 and "$4" in String(said[-1][1]), "the hot dog vendor calls out the price (%s)" % [said])
	player.update_focus()
	check(player.focus == cart, "hot dog cart is the usable thing nearby")
	money_before = GameState.money
	GameState.drain_energy(60.0)
	player.focus.interact(player)
	check(GameState.money == money_before - 4, "a hot dog costs $4")
	check(is_equal_approx(GameState.energy, 80.0), "the hot dog is eaten on the spot (+40 energy, now %.1f)" % GameState.energy)
	check(GameState.carrying == "", "food does not end up in the player's hands")

	print("== Shops ==")
	var walk_ins: Array = _main.shop_counters
	check(walk_ins.size() == 6, "six shops you can walk into (%s)" % ", ".join(walk_ins.map(func(c): return c["shop"])))
	var deli: Dictionary = walk_ins.filter(func(c): return c["shop"] == "CORNER DELI")[0]
	var market: Dictionary = walk_ins.filter(func(c): return c["shop"] == "24H MARKET")[0]
	var deli_till: Node3D = _main._find_by_key("shop:CORNER DELI")
	var market_till: Node3D = _main._find_by_key("shop:24H MARKET")
	_main.day_night.set_time(3.0)
	_main.update_shops()
	check(not deli_till.visible and _main._doors["CORNER DELI"].visible and market_till.visible, "at 3 a.m. the deli is shut and the 24-hour market is open")
	# Try the deli door at night, then at noon.
	var door_xf: Transform3D = deli["door"]
	var inward: Vector3 = door_xf.basis.z
	var outside: Vector3 = door_xf.origin - inward * 3.0
	outside.y = 0.3
	for attempt in ["night", "noon"]:
		if attempt == "noon":
			_main.day_night.set_time(12.0)
			_main.update_shops()
		player.global_position = outside
		player.velocity = Vector3.ZERO
		_main.camera_rig.yaw = atan2(-inward.x, -inward.z)
		await frames(5)
		Input.action_press("move_forward")
		await frames(240)
		Input.action_release("move_forward")
		await frames(10)
		var to_till := Vector2(player.global_position.x - deli_till.global_position.x, player.global_position.z - deli_till.global_position.z).length()
		if attempt == "night":
			check(to_till > 4.0, "the closed door keeps you out (%.1f m from the counter)" % to_till)
		else:
			check(deli_till.visible and to_till < 2.6, "at noon you walk in off the street up to the counter (%.1f m)" % to_till)
	var thrift_till: Node3D = _main._find_by_key("shop:THRIFT STORE")
	player.global_position = thrift_till.global_position - (walk_ins.filter(func(c): return c["shop"] == "THRIFT STORE")[0]["door"] as Transform3D).basis.z * 1.2
	player.global_position.y = 0.3
	await frames(10)
	money_before = GameState.money
	player.update_focus()
	check(player.focus == thrift_till, "the thrift store's shopkeeper is right there")
	if player.focus == thrift_till:
		thrift_till.interact(player)
		await frames(2)
	check(GameState.outfit == "red" and player._model.shirt == "red" and GameState.money == money_before - 12, "buying a red T-shirt puts it on (-$12)")

	print("== Motel ==")
	var desk: Node3D = _main._find_by_key("shop:MOTEL")
	check(desk != null, "Bayport has a motel with a night clerk")
	if desk:
		_main.day_night.set_time(22.0)
		var night_before: int = _main.day_night.day
		GameState.energy = 20.0
		GameState.money = 100
		player.global_position = desk.global_position - (walk_ins.filter(func(c): return c["shop"] == "MOTEL")[0]["door"] as Transform3D).basis.z * 1.2
		player.global_position.y = 0.3
		await frames(10)
		player.update_focus()
		if player.focus == desk:
			desk.interact(player)
		await frames(2)
		check(_main.day_night.day == night_before + 1 and absf(_main.day_night.time_of_day - 8.0) < 0.05 and GameState.energy >= GameState.MAX_ENERGY - 0.1 and GameState.money == 60, "a room for the night: $40, wake at 8:00 the next day, rested (%s %s)" % [_main.day_night.date_text(), _main.day_night.clock_text()])
		check(not GameState.read_save().is_empty() and int(GameState.read_save().get("day", -1)) == _main.day_night.day, "and the game is saved")
		_main.day_night.set_time(12.0)
		_main.update_shops()

	print("== Taxi fares ==")
	var cab := _first_vehicle("bayport.taxi")
	var fares: Node = _main.taxi_fares
	player.global_position = cab.global_position + Vector3(-1.0, 0, 0)
	player.enter_vehicle(cab)
	fares.cooldown = 0.0
	said.clear()
	for i in 240:
		await get_tree().physics_frame
		if fares.state == fares.State.HAILING:
			break
	var hailer: Node3D = fares.caller
	check(fares.state == fares.State.HAILING and hailer != null and hailer.is_in_group("objective"), "someone on the sidewalk hails the taxi")
	# From the middle of town few shops, or none, are the usual 120 m away: there must still
	# always be somewhere to go, and it is the furthest there is. (Drawing shops at random
	# until one fit left such a fare with no destination, and it ended without a word.)
	var town_middle := Vector3.ZERO
	var town_edge := 0.0
	for shop in _main.jobs.shops:
		town_middle += shop["pos"] / _main.jobs.shops.size()
	for shop in _main.jobs.shops:
		town_edge = maxf(town_edge, _flat_distance(town_middle, shop["pos"]))
	var nowhere := 0
	var too_close := 0
	for i in 300:
		var trip: Dictionary = fares._pick_destination(town_middle)
		if trip.is_empty():
			nowhere += 1
		elif _flat_distance(town_middle, trip["pos"]) < minf(120.0, town_edge) - 0.01:
			too_close += 1
	check(nowhere == 0 and too_close == 0, "a fare from the middle of town always has somewhere to go, as far as it gets (furthest shop %.0f m; %d of 300 with nowhere, %d too close)" % [town_edge, nowhere, too_close])
	check(said.size() > 0 and said[-1][1] == Content.t("taxi_hail"), "and calls out \"Taxi!\"")
	if hailer:
		cab.global_position = hailer.global_position + Vector3(0, 0.8, 0)
		cab.speed = 0.0
		await frames(30)
		check(fares.state == fares.State.RIDING and not hailer.visible and fares.destination != null, "pulling up beside them, the passenger gets in and says where to (%s; state %d, %.1f m away, %.1f m/s)" % [
			said[-1][1] if said.size() > 0 else "", fares.state, Vector2(cab.global_position.x - hailer.global_position.x, cab.global_position.z - hailer.global_position.z).length(), cab.speed])
	if hailer and fares.destination != null:
		var fare_due: int = fares.fare
		var drop_at: Vector3 = fares.destination.global_position
		money_before = GameState.money
		_main.terrain.build_near_now(drop_at)
		cab.global_position = drop_at + Vector3(0, 0.8, 0)
		cab.speed = 0.0
		await frames(30)
		check(fares.state == fares.State.IDLE and GameState.money == money_before + fare_due and hailer.is_processing(), "stopping there, they pay the fare (+%s)" % GameState.format_money(fare_due))
	player.exit_vehicle()
	await frames(3)
	check(fares.state == fares.State.IDLE, "no fares outside the taxi")
	player.global_position = Vector3(2.5, 0, 22)
	player.velocity = Vector3.ZERO
	_main.terrain.build_near_now(player.global_position)
	await frames(5)

	print("== Fallen vehicles ==")
	var faller := _first_vehicle("base.hatchback")
	var fall_spot := Vector3(faller.global_position.x, -5000.0, faller.global_position.z)
	faller.global_position = fall_spot
	await frames(3)
	check(absf(faller.global_position.y - _main.surface_at(fall_spot.x, fall_spot.z).y) < 2.0, "a vehicle that falls out of the world is put back on the ground (y=%.1f)" % faller.global_position.y)

	print("== Drive ==")
	var scooter := _first_vehicle("base.scooter")
	var scooter_start := scooter.global_position
	# From the curb side: the lane side may hold the car taken from traffic earlier, parked
	# wherever that traffic car happened to be.
	player.global_position = scooter.global_position + Vector3(1.0, 0, 0)
	player.update_focus()
	var focused: Node3D = player.focus
	check(focused == scooter, "scooter is focused (got %s at %s; scooter %s %s; player %s)" % [
		"%s/%s" % [focused.get("vehicle_id"), focused.get("key")] if focused else "nothing", focused.global_position if focused else Vector3.ZERO,
		scooter.key, scooter.global_position, player.global_position])
	player.focus.interact(player)
	check(player.vehicle == scooter, "player rides the scooter")
	Input.action_press("move_forward")
	await frames(120)
	Input.action_release("move_forward")
	var travelled := scooter.global_position.distance_to(scooter_start)
	check(travelled > 8.0, "scooter drove forward (%.1f m)" % travelled)
	player.exit_vehicle()
	check(player.vehicle == null and player.visible, "player got off")

	print("== Vehicle lights & speedometer ==")
	var lit_car := _first_vehicle("base.hatchback")
	_main.terrain.build_near_now(lit_car.global_position)
	player.global_position = lit_car.global_position + Vector3(1.5, 0, 0)
	player.enter_vehicle(lit_car)
	check(lit_car.lights.brake_glow() > 0.0 and lit_car.lights._reverse.size() == 2, "a car has brake lights (its tail lights) and reverse lights")
	Input.action_press("move_forward")
	await frames(60)
	check(_main.hud._speed.visible and _main.hud._speed.text.ends_with(" mph"), "the speedometer shows while driving (%s)" % _main.hud._speed.text)
	Input.action_press("move_left")
	await frames(10)
	check(lit_car.lights.signalling() == -1, "steering left blinks the left signal")
	Input.action_release("move_left")
	Input.action_release("move_forward")
	Input.action_press("move_back")
	await frames(5)
	check(lit_car.lights.braking and lit_car.lights.brake_glow() >= lit_car.lights.BRAKE_GLOW, "braking lights up the brake lights")
	var reversed := false
	for i in 180:
		await get_tree().physics_frame
		if lit_car.speed < -0.5:
			reversed = true
			break
	await _input_frames()
	check(reversed and lit_car.lights._reverse[0].visible, "backing up turns the reverse lights on")
	Input.action_release("move_back")
	check(_main.hud.speed_text(10.0, "mph") == "22 mph" and _main.hud.speed_text(10.0, "km/h") == "36 km/h", "speed shows in the region's unit (10 m/s = 22 mph = 36 km/h)")
	player.exit_vehicle()
	await _input_frames()
	check(not _main.hud._speed.visible, "and hides on foot")

	print("== Curbs, riders & time ==")
	_main.camera_rig.yaw = 0.0
	player.global_position = Vector3(3.6, 0.0, 30.0)
	player.velocity = Vector3.ZERO
	await frames(5)
	Input.action_press("move_right")
	await frames(70)
	Input.action_release("move_right")
	check(player.global_position.x > 6.6 and player.global_position.y > 0.1, "player walks up the curb onto the sidewalk (%.2f, %.2f)" % [player.global_position.x, player.global_position.y])
	var car := _first_vehicle("base.hatchback")
	player.global_position = car.global_position + Vector3(1.5, 0, 0)
	player.enter_vehicle(car)
	check(not player.visible, "car driver is hidden inside the car")
	player.exit_vehicle()
	scooter.global_position = Vector3(3.0, 0.05, 28.5)
	scooter.rotation.y = deg_to_rad(-90)
	scooter.speed = 0.0
	player.enter_vehicle(scooter)
	Input.action_press("move_forward")
	await frames(40)
	Input.action_release("move_forward")
	await frames(30)
	check(scooter.global_position.x > 6.3 and scooter.global_position.y > 0.1, "scooter rides up the curb (%.2f, %.2f)" % [scooter.global_position.x, scooter.global_position.y])
	check(player.visible, "scooter rider is visible")
	player.exit_vehicle()
	_main.day_night.paused = true
	_main.day_night.set_time(21.0)
	check(Materials.night > 0.9, "windows glow at night (night=%.2f)" % Materials.night)

	print("== Drop, save & load ==")
	var bottle := _first_item("base.water_bottle")
	player.global_position = bottle.global_position + Vector3(-1.0, -bottle.global_position.y + 0.15, 0)
	player.update_focus()
	check(player.focus == bottle, "water bottle is the usable thing nearby")
	GameState.drain_energy(20.0)
	var energy_before := GameState.energy
	player.focus.interact(player)
	check(GameState.energy > energy_before, "the water is drunk on the spot")
	var spare := _first_item("base.parcel_box")
	player.global_position = spare.global_position + Vector3(-1.0, 0, 0)
	player.update_focus()
	player.focus.interact(player)
	player.drop_carried()
	await frames(5)
	var dropped_count := _count_dynamic_items()
	check(dropped_count == 1, "the put-down parcel stays in the world")
	var saved_pos := player.global_position
	var parked_scooter := scooter.global_position
	var saved_money := GameState.money
	check(_main.save_game(), "game saved")
	var save_data := GameState.read_save()
	check(save_data.get("world", {}).get("removed", []).size() == 1, "save records the drunk water bottle")
	check(save_data.get("world", {}).get("added", []).size() == 1, "save records the put-down parcel")
	check(save_data.get("world", {}).get("vehicles", {}).has(taken_key), "save records the car taken from traffic (%s)" % taken_key)
	check(FileAccess.get_file_as_string(GameState.SAVE_PATH).length() < 4000, "save file is small (%d bytes)" % FileAccess.get_file_as_string(GameState.SAVE_PATH).length())

	player.global_position = Vector3(100, 0, 100)
	_main.day_night.set_time(10.0)
	GameState.earn(9999)
	GameState.carry("base.parcel_box")
	check(_main.load_game(), "game loaded")
	await frames(5)
	check(player.global_position.distance_to(saved_pos) < 0.1, "player position restored")
	check(GameState.money == saved_money, "money restored")
	check(absf(_main.day_night.time_of_day - 21.0) < 0.05, "time of day restored")
	var restored_taken := false
	for v in get_tree().get_nodes_in_group("vehicle"):
		if String(v.key).begins_with("taken:") and v.vehicle_id == taken_id:
			restored_taken = true
	check(restored_taken, "the taken car is still yours after loading")
	check(_count_dynamic_items() == 1, "put-down parcel restored")
	check(GameState.carrying == "", "empty hands restored")
	check(_first_item("base.water_bottle", true) == null, "drunk water bottle stays gone")
	check(_first_vehicle("base.scooter").global_position.distance_to(parked_scooter) < 0.5, "scooter stays where it was parked")

	print("== Saved date ==")
	_main.day_night.day = 12
	_main.save_game()
	_main.day_night.day = 0
	_main.load_game()
	check(_main.day_night.day == 12, "the date is saved with the game (%s)" % _main.day_night.date_text())

	print("== Saved jobs ==")
	jobs.refresh_offers()
	jobs.accept(0)
	var saved_job: Dictionary = jobs.active.duplicate()
	player.global_position = jobs.parcel_node().global_position + Vector3(-1.0, 0, 0)
	player.update_focus()
	player.focus.interact(player)
	check(_main.save_game(), "game saved mid-job, parcel in hand")
	jobs.cancel()
	check(_main.load_game(), "game loaded")
	check(jobs.active.get("to", "") == saved_job["to"] and int(jobs.active.get("reward", 0)) == int(saved_job["reward"]) and GameState.carrying_job and jobs.dropoff_node() != null, "the job and the parcel in hand come back (%s)" % jobs.active.get("to", "none"))
	player.drop_carried()
	await frames(2)
	var dropped_at: Vector3 = jobs.parcel_node().global_position
	check(_main.save_game(), "saved again with the parcel put down")
	jobs.cancel()
	_main.load_game()
	await frames(2)
	check(not jobs.active.is_empty() and jobs.parcel_node() != null and jobs.parcel_node().global_position.distance_to(dropped_at) < 0.3 and not GameState.carrying_job, "the put-down job parcel comes back where it was")
	check(_count_dynamic_items() == 1, "and isn't also restored as a plain box (%d dropped items)" % _count_dynamic_items())
	jobs.cancel()

	await frames(60)
	print("")
	if _failures == 0:
		print("ALL TESTS PASSED")
	else:
		printerr("%d TEST(S) FAILED" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _first_item(item_id: String, spawned_only := false) -> Node3D:
	for node in get_tree().get_nodes_in_group("world_item"):
		if node.is_queued_for_deletion() or node.item_id != item_id:
			continue
		if spawned_only and not String(node.key).begins_with("spawn:"):
			continue
		return node
	return null


func _first_vehicle(vehicle_id: String) -> Node3D:
	for node in get_tree().get_nodes_in_group("vehicle"):
		if not node.is_queued_for_deletion() and node.vehicle_id == vehicle_id:
			return node
	return null


func _count_dynamic_items() -> int:
	var count := 0
	for node in get_tree().get_nodes_in_group("world_item"):
		if not node.is_queued_for_deletion() and String(node.key).begins_with("dyn:"):
			count += 1
	return count


## Start and end of a ~100 m straight, level stretch of road at least 300 m from the city.
func _straight_stretch(net: RefCounted, gen: RefCounted) -> Array:
	for e in net.edges:
		var pts: PackedVector3Array = e["points"]
		for k in range(0, pts.size() - 14):
			var a := pts[k]
			if gen._rect_distance(Vector2(a.x, a.z), gen.city_rect) < 300.0:
				continue
			var heading := Vector2(pts[k + 1].x - a.x, pts[k + 1].z - a.z).normalized()
			var straight := true
			for j in range(k + 1, k + 14):
				var h := Vector2(pts[j + 1].x - pts[j].x, pts[j + 1].z - pts[j].z).normalized()
				straight = straight and h.dot(heading) > 0.995 and absf(pts[j].y - a.y) < 3.0
			if straight:
				return [a, pts[k + 13]]
	return []


## A spot in the middle of a steady climb: {pos, dir (uphill, flat), grade}.
func _sloped_stretch(net: RefCounted) -> Dictionary:
	for e in net.edges:
		var pts: PackedVector3Array = e["points"]
		for k in range(3, pts.size() - 4):
			var a := pts[k - 3]
			var b := pts[k + 3]
			var run := Vector2(b.x - a.x, b.z - a.z).length()
			var grade := (b.y - a.y) / run
			var heading := Vector2(pts[k + 1].x - pts[k].x, pts[k + 1].z - pts[k].z).normalized()
			var straight := Vector2(b.x - a.x, b.z - a.z).normalized().dot(heading) > 0.998
			if absf(grade) > 0.075 and straight:
				var dir := Vector3(b.x - a.x, 0, b.z - a.z).normalized() * signf(grade)
				return {"pos": pts[k], "dir": dir, "grade": absf(grade)}
	return {}


## The middle of the longest bridge span, or INF.
func _bridge_middle(net: RefCounted) -> Vector3:
	var best := Vector3.INF
	var best_len := 0
	for e in net.edges:
		var pts: PackedVector3Array = e["points"]
		var k := 0
		while k < pts.size():
			if not e["deck"][k]:
				k += 1
				continue
			var first := k
			while k + 1 < pts.size() and e["deck"][k + 1]:
				k += 1
			if k - first > best_len:
				best_len = k - first
				best = pts[(first + k) / 2]
			k += 1
	return best


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))


## Stands the player `gap` metres from someone, facing them.
func _face(player: Node3D, other: Node3D, gap: float) -> void:
	var away := player.global_position - other.global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.1 else Vector3.BACK
	player.global_position = other.global_position + away * gap + Vector3(0, 0.1, 0)
	player.velocity = Vector3.ZERO
	player.set_facing(atan2(away.x, away.z))


## Injected input reaches nodes on the next process frame (physics frames can run several
## times before one), so wait for process frames after Input.parse_input_event().
func _input_frames() -> void:
	for i in 3:
		await get_tree().process_frame
