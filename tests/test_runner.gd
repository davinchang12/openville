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
		check(bridge_car.on_ground and absf(bridge_car.global_position.y - span_mid.y) < 0.3, "a car stands on a bridge over the water (%.2f vs deck %.2f, ground below %.2f)" % [bridge_car.global_position.y, span_mid.y, gen.height(span_mid.x, span_mid.z)])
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
		check(absf(road_car.global_position.y - surface_y) < 0.5 and road_car.on_ground, "the car stays on the road surface (%.2f vs %.2f)" % [road_car.global_position.y, surface_y])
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
		check(hill_car.on_ground and _wheel_gap(hill_car) < 0.03, "with every wheel on the road (largest gap %.3f m)" % _wheel_gap(hill_car))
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
	# Stood in the road, so the bin is all the car meets (on the sidewalk there are poles too).
	# That road is a traffic lane: a car is somewhere in these 13 m one frame in sixteen,
	# and the drive starts inside the crash cooldown of the wall above, so running into
	# one stopped the car short of the bin without a scratch (1 run in 26). Clear the lane.
	var bin_lane: Transform3D = wreck_car.home
	for bin_other in get_tree().get_nodes_in_group("traffic"):
		var bin_rel: Vector3 = bin_lane.affine_inverse() * bin_other.global_position
		if absf(bin_rel.x) < 4.0 and bin_rel.z < 20.0 and bin_rel.z > -45.0:
			bin_other.remove_from_group("traffic")
			bin_other.queue_free()
	await frames(2)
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
		var sea: Node3D = _main.water
		var deck: Vector3 = _main.surface_at(pier_end.x, pier_end.z)
		deck.y = gen.sea_level + 0.6
		check(sea.depth(deck) == 0.0 and sea.over_ground(deck.x, deck.z) > 1.5, "standing on the pier you are dry, over %.1f m of water" % sea.over_ground(deck.x, deck.z))
		check(is_equal_approx(sea.depth(Vector3(deck.x, gen.sea_level - 1.0, deck.z)), 1.0), "a meter under the surface is a meter deep")
		check(sea.depth(Vector3(0, gen.sea_level - 5.0, 0)) == 0.0 and sea.over_ground(0, 0) == 0.0, "under the city there is no water, however low you are")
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
		# Off the boat out here there is only water: over the side, and back in from it.
		boat.speed = 0.0
		var energy_at_sea := GameState.energy
		player.exit_vehicle()
		await frames(90)
		check(player.vehicle == null and player.swimming and absf(gen.sea_level - player.global_position.y - player.FLOAT_DEPTH) < 0.05, "step off the boat in open water and you are swimming beside it (%.1f m from it, feet %.2f m under)" % [_flat_distance(player.global_position, boat.global_position), gen.sea_level - player.global_position.y])
		player.update_focus()
		check(player.focus == boat, "from the water the boat is in reach")
		boat.interact(player)
		check(player.vehicle == boat and not player.swimming, "and you climb back in")
		# Saving steps you out of a car; out here that would be over the side.
		_main.save_game()
		check(player.vehicle == boat, "saving at sea leaves you at the helm")
		GameState.energy = energy_at_sea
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
		# In water too shallow to float in, with no shore in reach (a boat stops in about a
		# meter of it): over the side you are put on the bottom, not 1.35 m down in it.
		var shallow_yaw: float = _main.pier.get_meta("mooring")["yaw"]
		var shallow_out := Vector3(-sin(shallow_yaw), 0, -cos(shallow_yaw))
		var shallow_spot := Vector3.INF
		for shallow_k in 160:
			var shallow_try := pier_end - shallow_out * (60.0 - shallow_k * 0.5) + Vector3(-shallow_out.z, 0, shallow_out.x) * 30.0
			var shallow_deep: float = sea.over_ground(shallow_try.x, shallow_try.z)
			if shallow_deep > 0.5 and shallow_deep < 0.7:
				shallow_spot = shallow_try
				break
		boat.speed = 0.0
		boat.global_position = Vector3(shallow_spot.x, boat.global_position.y, shallow_spot.z) - boat.global_transform.basis.x * 1.6
		await frames(10)
		var shallow_landing: bool = player._landing_near(boat) != Vector3.INF
		player.exit_vehicle()
		var shallows: float = sea.over_ground(player.global_position.x, player.global_position.z)
		var stepped_into: float = (gen.sea_level - shallows) - player.global_position.y
		await frames(30)
		var off_bottom: float = player.global_position.y - (gen.sea_level - shallows)
		check(shallow_spot != Vector3.INF and not shallow_landing and player.vehicle == null and stepped_into < 0.1 and player.is_on_floor() and not player.swimming and absf(off_bottom) < 0.15,
				"over the side in water too shallow to float in, you stand on the bottom (%.2f m of water; put %.2f m into the sea floor, feet %.2f m off it half a second later)" % [shallows, maxf(stepped_into, 0.0), off_bottom])
		player.global_position = boat.global_position + Vector3(0, 1, 0)
		player.enter_vehicle(boat)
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

	print("== Swimming ==")
	var the_sea: Node3D = _main.water
	var swim_pier: Vector3 = _main.pier.get_meta("end")
	var shore := _shore_near(gen, swim_pier)
	var seaward := swim_pier - shore
	seaward.y = 0.0
	seaward = seaward.normalized()
	var swim_money := GameState.money
	var swim_time: float = _main.day_night.time_of_day
	check(player.water_depth() == 0.0 and not player.swimming, "on dry land you are dry")
	# Walk into the sea beside the pier.
	var beach := shore - seaward * 5.0
	beach.y = gen.height(beach.x, beach.z) + 0.3
	player.global_position = beach
	player.velocity = Vector3.ZERO
	_main.terrain.build_near_now(beach)
	GameState.energy = GameState.MAX_ENERGY
	GameState.health = GameState.MAX_HEALTH
	_main.camera_rig.yaw = atan2(-seaward.x, -seaward.z)
	await frames(20)
	Input.action_press("move_forward")
	var dry_speed := 0.0
	var knee_speed := 0.0
	var waist_speed := 0.0
	var walked := 0
	while not player.swimming and walked < 1800:
		await get_tree().physics_frame
		walked += 1
		var wet: float = player.water_depth()
		var pace := Vector2(player.velocity.x, player.velocity.z).length()
		if wet == 0.0:
			dry_speed = pace
		elif wet > 0.3 and wet < 0.5:
			knee_speed = pace
		elif wet > 0.9 and wet < 1.1:
			waist_speed = pace
	check(player.swimming, "walk into the sea and where it reaches your chest you swim (%.1f s from the beach, %.2f m of water)" % [walked / 60.0, player.water_depth()])
	check(dry_speed > knee_speed and knee_speed > waist_speed and waist_speed > 1.5, "wading, the deeper the slower (%.1f m/s dry, %.1f to the knees, %.1f to the waist)" % [dry_speed, knee_speed, waist_speed])
	await frames(120)
	check(absf(the_sea.level - player.global_position.y - player.FLOAT_DEPTH) < 0.03 and absf(player.velocity.y) < 0.05, "afloat, head and shoulders out (feet %.2f m under)" % (the_sea.level - player.global_position.y))
	var swim_energy := GameState.energy
	await frames(120)
	var swim_speed := Vector2(player.velocity.x, player.velocity.z).length()
	var swim_cost := (swim_energy - GameState.energy) / 2.0
	check(absf(swim_speed - player.SWIM_SPEED) < 0.05 and absf(swim_cost - player.SWIM_ENERGY_PER_SECOND) < 0.05, "swimming is slow and costs energy (%.1f m/s, %.2f a second: a full bar lasts %.0f s, %.0f m)" % [swim_speed, swim_cost, GameState.MAX_ENERGY / swim_cost, GameState.MAX_ENERGY / swim_cost * swim_speed])
	var crawl_stroke: float = player._model._stroke
	Input.action_press("run")
	await frames(30)
	swim_energy = GameState.energy
	await frames(60)
	swim_speed = Vector2(player.velocity.x, player.velocity.z).length()
	check(absf(swim_speed - player.SWIM_FAST_SPEED) < 0.05 and absf(swim_energy - GameState.energy - player.SWIM_FAST_ENERGY_PER_SECOND) < 0.1, "swimming fast costs what running costs (%.1f m/s, %.1f a second)" % [swim_speed, swim_energy - GameState.energy])
	GameState.carry("base.water_bottle")
	await frames(30)
	player.drop_carried()
	check(Vector2(player.velocity.x, player.velocity.z).length() < player.SWIM_SPEED + 0.05 and GameState.carrying == "base.water_bottle", "with your hands full you can't swim fast, and there is nowhere to put it down (%.1f m/s)" % Vector2(player.velocity.x, player.velocity.z).length())
	GameState.put_down()
	Input.action_release("run")
	Input.action_release("move_forward")
	await frames(30)
	check(crawl_stroke > 0.99 and player._model._stroke < 0.01 and player._model.pose == "swim", "moving you lie along the water and crawl, still you tread water upright (body tipped %.0f%% and %.0f%%)" % [crawl_stroke * 100.0, player._model._stroke * 100.0])
	var tread_y := player.global_position.y
	var jumped := 0.0
	Input.action_press("jump")
	for i in 20:
		await get_tree().physics_frame
		jumped = maxf(jumped, player.global_position.y - tread_y)
	Input.action_release("jump")
	player._punch_cool = 0.0
	check(jumped < 0.02 and player.punch() == null and player._punch_cool <= 0.0, "afloat there is no jumping and no punching (rose %.3f m)" % jumped)
	_main.camera_rig.pitch = 0.35
	await frames(40)
	var camera_over: float = get_viewport().get_camera_3d().global_position.y - the_sea.level
	check(camera_over > 0.3, "looking up from the water, the camera stays above it (%.2f m over the surface)" % camera_over)
	_main.camera_rig.pitch = -0.35
	# Back to the beach and out.
	var swum := _flat_distance(player.global_position, shore)
	_main.camera_rig.yaw = atan2(seaward.x, seaward.z)
	Input.action_press("move_forward")
	var back := 0
	while (player.water_depth() > 0.0 or not player.is_on_floor()) and back < 3600:
		await get_tree().physics_frame
		back += 1
	Input.action_release("move_forward")
	check(player.water_depth() == 0.0 and player.is_on_floor() and not player.swimming and player._model.pose == "stand", "swim back and walk out onto the beach (%.0f m in %.1f s)" % [swum, back / 60.0])

	# Off the pier's end: under, up again, and to the shore.
	var mooring_side: Vector3 = _main.pier.get_meta("mooring")["pos"] - swim_pier
	mooring_side.y = 0.0
	GameState.energy = GameState.MAX_ENERGY
	player.global_position = swim_pier - mooring_side.normalized() * 4.0 + Vector3(0, 0.3, 0)
	player.velocity = Vector3.ZERO
	await frames(2)
	var deepest_dive := 0.0
	var came_up := 0
	for i in 240:
		await get_tree().physics_frame
		deepest_dive = maxf(deepest_dive, the_sea.level - player.global_position.y)
		if came_up == 0 and deepest_dive > player.FLOAT_DEPTH + 0.2 and absf(the_sea.level - player.global_position.y - player.FLOAT_DEPTH) < 0.03:
			came_up = i
	check(player.swimming and came_up > 0 and deepest_dive < 3.5, "off the pier's end you go under and come back up (feet %.1f m down, afloat after %.1f s)" % [deepest_dive, came_up / 60.0])
	var to_shore := shore - player.global_position
	_main.camera_rig.yaw = atan2(-to_shore.x, -to_shore.z)
	var pier_swim := _flat_distance(player.global_position, shore)
	Input.action_press("move_forward")
	back = 0
	while (player.water_depth() > 0.0 or not player.is_on_floor()) and back < 3600:
		await get_tree().physics_frame
		back += 1
	Input.action_release("move_forward")
	check(player.water_depth() == 0.0 and player.is_on_floor() and GameState.energy > 70.0, "from the pier's end you reach the shore (%.0f m, %.1f s, %.0f energy spent)" % [pier_swim, back / 60.0, GameState.MAX_ENERGY - GameState.energy])

	# The same swim with no energy left: drowning all the way, you just make it.
	GameState.energy = 0.0
	GameState.health = GameState.MAX_HEALTH
	var pier_side := swim_pier - mooring_side.normalized() * 4.0
	player.global_position = Vector3(pier_side.x, the_sea.level - player.FLOAT_DEPTH, pier_side.z)
	player.velocity = Vector3.ZERO
	await frames(2)
	Input.action_press("move_forward")
	back = 0
	var least_health := GameState.health
	while (player.water_depth() > 0.0 or not player.is_on_floor()) and back < 3600:
		await get_tree().physics_frame
		back += 1
		least_health = minf(least_health, GameState.health)
	Input.action_release("move_forward")
	check(least_health > 0.0 and least_health < 40.0 and _flat_distance(player.global_position, shore) < 5.0, "out of energy at the pier's end you still make the shore, just (%.0f health left)" % least_health)
	GameState.health = GameState.MAX_HEALTH
	GameState.energy = GameState.MAX_ENERGY

	# Left on the bottom (a sinking car leaves you there): you come up, you don't walk.
	var deep_spot := swim_pier + seaward * 60.0
	var deep_water: float = the_sea.over_ground(deep_spot.x, deep_spot.z)
	player.global_position = Vector3(deep_spot.x, the_sea.level - deep_water + 0.5, deep_spot.z)
	player.velocity = Vector3.ZERO
	_main.terrain.build_near_now(deep_spot)
	var surfaced := 0
	while the_sea.level - player.global_position.y > player.FLOAT_DEPTH + 0.05 and surfaced < 1200:
		await get_tree().physics_frame
		surfaced += 1
	check(deep_water > 3.0 and surfaced < 1200 and player.swimming, "left on the bottom under %.1f m of water, you come up (%.1f s)" % [deep_water, surfaced / 60.0])

	# Out of energy you drown.
	GameState.energy = 0.0
	GameState.health = GameState.MAX_HEALTH
	Input.action_press("move_forward")
	Input.action_press("run")
	await frames(60)
	Input.action_release("run")
	Input.action_release("move_forward")
	var drowned := GameState.MAX_HEALTH - GameState.health
	check(absf(drowned - player.DROWN_PER_SECOND) < 0.3 and Vector2(player.velocity.x, player.velocity.z).length() < player.SWIM_SPEED + 0.05, "out of energy you drown: %.1f health a second, %.0f s from full health, and no swimming fast" % [drowned, GameState.MAX_HEALTH / maxf(drowned, 0.01)])
	GameState.health = 2.0
	var sinking := 0
	while GameState.health < GameState.MAX_HEALTH and sinking < 300:
		await get_tree().physics_frame
		sinking += 1
	await frames(5)
	check(_flat_distance(player.global_position, hospital["pos"]) < 1.0 and not player.swimming and player._model.pose == "stand" and GameState.health == GameState.MAX_HEALTH, "drowned, you wake up at the hospital, on your feet (%.1f s)" % (sinking / 60.0))
	GameState.money = swim_money
	GameState.energy = GameState.MAX_ENERGY
	_main.day_night.set_time(swim_time)

	# A river: from the middle to the bank and out. (Away from the bridge: under its ends
	# the bank rises to meet the deck and there is no headroom to walk out.)
	var river := _bridge_middle(net)
	var mid_river := river
	for turn in 16:
		var along := river + Vector3(cos(turn * TAU / 16.0), 0, sin(turn * TAU / 16.0)) * 60.0
		if the_sea.over_ground(along.x, along.z) > the_sea.over_ground(mid_river.x, mid_river.z) or mid_river == river:
			mid_river = along
	var river_water: float = the_sea.over_ground(mid_river.x, mid_river.z)
	var bank := _shore_near(gen, mid_river)
	player.global_position = Vector3(mid_river.x, the_sea.level - player.FLOAT_DEPTH, mid_river.z)
	player.velocity = Vector3.ZERO
	_main.terrain.build_near_now(mid_river)
	await frames(10)
	var afloat_in_river: bool = player.swimming
	var to_bank := bank - player.global_position
	_main.camera_rig.yaw = atan2(-to_bank.x, -to_bank.z)
	Input.action_press("move_forward")
	back = 0
	while (player.water_depth() > 0.0 or not player.is_on_floor()) and back < 3600:
		await get_tree().physics_frame
		back += 1
	Input.action_release("move_forward")
	check(afloat_in_river and player.water_depth() == 0.0 and player.is_on_floor(), "from the middle of a river (%.1f m deep) you swim to the bank and walk out (%.0f m, %.1f s)" % [river_water, _flat_distance(mid_river, bank), back / 60.0])
	# Not every bank can be climbed: where a river cuts through higher ground its sides
	# are steeper than you can walk. Near town a gentle bank is always within what a full
	# bar swims (as the crow flies), though from the middle of the worst stretch it takes
	# half of it. (Far to the west the mountains stand in the sea: that coast is cliffs
	# for 750 m at a time, and nobody swims out of there.)
	var steep_banks: Array[Vector2] = []
	var gentle_banks: Array[Vector2] = []
	var steepest_bank := 0.0
	var bank_samples := 0
	var town: Rect2 = gen.city_rect.grow(600.0)
	var bz := town.position.y
	while bz < town.end.y:
		var bx := town.position.x
		while bx < town.end.x:
			var bh: float = gen.height(bx, bz)
			if bh > gen.sea_level - player.FLOAT_DEPTH - 0.1 and bh < gen.sea_level + 0.3:
				var bank_slope := rad_to_deg(atan(Vector2(gen.height(bx + 0.5, bz) - gen.height(bx - 0.5, bz), gen.height(bx, bz + 0.5) - gen.height(bx, bz - 0.5)).length()))
				steepest_bank = maxf(steepest_bank, bank_slope)
				bank_samples += 1
				if bank_slope > rad_to_deg(player.floor_max_angle):
					steep_banks.append(Vector2(bx, bz))
				elif bank_slope < 30.0:
					gentle_banks.append(Vector2(bx, bz))
			bx += 6.0
		bz += 6.0
	var furthest_out := 0.0
	for cliff in steep_banks:
		var nearest_out := INF
		for easy in gentle_banks:
			nearest_out = minf(nearest_out, cliff.distance_to(easy))
		furthest_out = maxf(furthest_out, nearest_out)
	var swim_range: float = GameState.MAX_ENERGY / player.SWIM_ENERGY_PER_SECOND * player.SWIM_SPEED
	check(gentle_banks.size() > 200 and furthest_out < swim_range, "within 600 m of the city a bank you can walk out of is at most %.0f m from one you can't (%d of %d spots at the waterline are steeper than %.0f°, the steepest %.0f°; a full bar swims %.0f m)" % [furthest_out, steep_banks.size(), bank_samples, rad_to_deg(player.floor_max_angle), steepest_bank, swim_range])

	# Nobody else goes in. An officer chases you to the water's edge and stops.
	var afloat := shore + seaward * 14.0
	player.global_position = Vector3(afloat.x, the_sea.level - player.FLOAT_DEPTH, afloat.z)
	player.velocity = Vector3.ZERO
	_main.terrain.build_near_now(afloat)
	_main.camera_rig.snap_to_target()
	await frames(10)
	var officer: Node3D = _main.spawn_cop_at(shore - seaward * 12.0)
	wanted.heat = 1.0
	wanted._set_stars(1)
	wanted.last_seen = player.global_position
	var wettest := 0.0
	for i in 480:
		await get_tree().physics_frame
		wettest = maxf(wettest, the_sea.over_ground(officer.global_position.x, officer.global_position.z))
	var short_of_you := _flat_distance(officer.global_position, player.global_position)
	check(player.swimming and wanted.stars == 1 and wanted.seen and wettest <= officer.WADE_DEPTH + 0.05 and _flat_distance(officer.global_position, shore) < 4.0, "an officer chases you to the water's edge and stops there (in %.2f m of water at most, %.1f m short of you)" % [wettest, short_of_you])
	check(absf(officer.global_position.y - gen.height(officer.global_position.x, officer.global_position.z)) < 0.05, "standing on the ground there, not at street level (y=%.2f)" % officer.global_position.y)
	officer.global_position = player.global_position + Vector3(1.0, player.FLOAT_DEPTH, 0)
	await frames(120)
	check(wanted.stars == 1 and GameState.money == swim_money, "nobody is arrested while they swim, however close the officer")
	# On the pier there is something to stand on: the officer comes out after you.
	# (Had the arrest gone through, the chase would be over and the officer gone home.)
	if not is_instance_valid(officer) or officer.is_queued_for_deletion():
		officer = _main.spawn_cop_at(shore - seaward * 12.0)
	wanted.heat = 1.0
	wanted._set_stars(1)
	var pier_yaw: float = _main.pier.get_meta("mooring")["yaw"]
	var pier_dir := Vector3(-sin(pier_yaw), 0, -cos(pier_yaw))
	player.global_position = swim_pier - pier_dir * 2.0 + Vector3(0, 0.2, 0)
	player.velocity = Vector3.ZERO
	var pier_foot := swim_pier - pier_dir * 30.0
	officer.global_position = Vector3(pier_foot.x, 0, pier_foot.z)
	var on_deck := 0.0
	var deck_gap := INF
	for i in 300:
		await get_tree().physics_frame
		var under: float = the_sea.over_ground(officer.global_position.x, officer.global_position.z)
		if under > on_deck:
			on_deck = under
			deck_gap = absf(officer.global_position.y - swim_pier.y)
		if on_deck > 1.5 or wanted.stars == 0:
			break
	check(on_deck > 1.5 and deck_gap < 0.05, "out on the pier the officer comes after you, on the deck (over %.1f m of water, %.2f m off the planks)" % [on_deck, deck_gap])
	var hill := Vector3.ZERO
	for turn in 72:
		var around: Vector3 = Vector3(gen.city_rect.get_center().x, 0, gen.city_rect.get_center().y) + Vector3(cos(turn * TAU / 72.0), 0, sin(turn * TAU / 72.0)) * 320.0
		if gen.height(around.x, around.z) > gen.height(hill.x, hill.z):
			hill = around
	check(gen.height(hill.x, hill.z) > 3.0 and is_equal_approx(officer._footing(hill), gen.height(hill.x, hill.z)) and is_nan(officer._footing(afloat)), "off the streets an officer stands on the land (a hill %.1f m up near town) and finds no footing in the sea" % gen.height(hill.x, hill.z))
	wanted.clear()
	officer.queue_free()
	GameState.money = swim_money
	GameState.energy = GameState.MAX_ENERGY
	GameState.health = GameState.MAX_HEALTH
	player.global_position = Vector3(2.5, 0, 22)
	player.velocity = Vector3.ZERO
	_main.terrain.build_near_now(player.global_position)
	_main.camera_rig.snap_to_target()
	await frames(5)
	check(not player.swimming and player.is_on_floor(), "put back on the street you stand again")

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

	print("== Suspension ==")
	var sus_parked := _first_vehicle("base.hatchback")
	check(sus_parked.suspension.wheels.size() == 4 and _first_vehicle("base.scooter").suspension.wheels.size() == 2 and _first_vehicle("base.boat").suspension == null,
			"wheels are found in the models: 4 on a car, 2 on a scooter, none on a boat")
	check(_first_vehicle("base.scooter").suspension.wheels[0]["nodes"].size() == 2, "a scooter's hub moves with its tyre")
	var sus_box_bottom: float = sus_parked._box_center.y - sus_parked._collider.shape.size.y * 0.5
	check(absf(sus_box_bottom - 0.25) < 0.001, "the collision box hangs above the road, higher than a curb (%.2f m)" % sus_box_bottom)
	# A parked car costs nothing, and one that is moved by hand comes down on its wheels.
	sus_parked.speed = 0.0
	await frames(90)
	var sus_idle: int = sus_parked.suspension.probes
	await frames(60)
	check(sus_parked.on_ground and sus_parked.suspension.probes == sus_idle, "a parked car does no physics work (%d ground probes in 60 frames)" % (sus_parked.suspension.probes - sus_idle))
	var sus_parked_y: float = sus_parked.global_position.y
	sus_parked.global_position.y += 1.5
	await frames(90)
	check(sus_parked.on_ground and absf(sus_parked.global_position.y - sus_parked_y) < 0.01, "lifted into the air, it comes back down on its wheels (%.2f m off)" % (sus_parked.global_position.y - sus_parked_y))
	# A clean curb to drive at: the city's own sidewalk collision and a raw 15 cm step, on
	# a platform high above a block (no poles, bins, walls or traffic in the way).
	var sus_base := Vector3(26, 300, 26)
	var sus_rig := _curb_rig(sus_base)
	var sus_car: Node3D = _main.spawn_vehicle("base.hatchback", sus_base + Vector3(0, 0.3, 0), 0.0, "test:suspension")
	var sus_scooter: Node3D = _main.spawn_vehicle("base.scooter", sus_base + Vector3(0, 0.3, 14), 0.0, "test:suspension2")
	await frames(30)
	check(sus_car.on_ground and absf(sus_car.global_position.y - sus_base.y) < 0.005 and _wheel_gap(sus_car) < 0.01, "a car stands on its wheels (%.3f m above the ground)" % (sus_car.global_position.y - sus_base.y))
	# Lying on something that then leaves (set down on another car, which drives off): a
	# car on its belly must not stop working there, or it would hang in the air.
	var sus_perch := AnimatableBody3D.new()
	sus_perch.collision_layer = 4
	sus_perch.collision_mask = 0
	var sus_perch_shape := CollisionShape3D.new()
	sus_perch_shape.shape = BoxShape3D.new()
	sus_perch_shape.shape.size = Vector3(2.4, 1.0, 5.0)
	sus_perch.add_child(sus_perch_shape)
	_main.add_child(sus_perch)
	sus_perch.global_position = sus_base + Vector3(0, 0.5, 0)
	await frames(2)
	sus_car.global_position = sus_base + Vector3(0, 1.3, 0)
	await frames(90)
	var sus_perched: float = sus_car.global_position.y - sus_base.y
	sus_perch.queue_free()
	await frames(90)
	check(sus_perched > 0.5 and sus_car.on_ground and absf(sus_car.global_position.y - sus_base.y) < 0.01 and _wheel_gap(sus_car) < 0.01,
			"set down on top of another car that then leaves, it drops back onto the road (%.2f m up, then %.2f)" % [sus_perched, sus_car.global_position.y - sus_base.y])
	var sus_runs := [
		["a car climbs a curb at walking pace", sus_car, Vector3.RIGHT, 0.0, 3.0, 100, 0.0],
		["a car takes a curb at speed", sus_car, Vector3.RIGHT, 0.0, 12.0, 60, 0.0],
		["a car takes a curb at an angle, two wheels first", sus_car, Vector3.RIGHT, 60.0, 8.0, 70, 0.0],
		["a car climbs a 15 cm step with no ramp", sus_car, Vector3.LEFT, 0.0, 3.0, 100, 0.0],
		["a car takes that step at speed", sus_car, Vector3.LEFT, 0.0, 12.0, 60, 0.0],
		["a scooter takes a curb", sus_scooter, Vector3.RIGHT, 20.0, 8.0, 70, 14.0],
		["a scooter takes a step with no ramp", sus_scooter, Vector3.LEFT, 0.0, 8.0, 70, 14.0],
	]
	for sus_run in sus_runs:
		# Each vehicle in its own lane: the edge is 6 m ahead of where it starts.
		var sus_heading: Vector3 = (sus_run[2] as Vector3).rotated(Vector3.UP, deg_to_rad(sus_run[3]))
		var sus_from: Vector3 = sus_base + sus_run[2] * 6.0 - sus_heading * 6.0 + Vector3(0, 0.3, sus_run[6])
		var sus_drive: Dictionary = await _drive_over(player, sus_run[1], sus_from, sus_heading, sus_run[4], sus_run[5])
		check(sus_drive["slowest"] >= sus_run[4] and sus_drive["impact"] == 0.0 and sus_run[1].health == 100.0 and absf(sus_drive["end"] - 0.15) < 0.01 and sus_drive["top"] < 0.2,
				"%s: no speed lost, no damage, not thrown in the air (slowest %.1f of %.1f m/s, impact %.1f, health %.0f, ends %.2f m up, highest %.2f)" % [
				sus_run[0], sus_drive["slowest"], sus_run[4], sus_drive["impact"], sus_run[1].health, sus_drive["end"], sus_drive["top"]])
	# Parked half on the curb (its edge runs along Z at x = 6, the ramp ends at 6.35).
	sus_car.global_position = sus_base + Vector3(6.6, 0.3, 0)
	sus_car.rotation.y = 0.0
	await frames(120)
	var sus_roll := rad_to_deg(absf(sus_car._model.rotation.z))
	var sus_track: float = sus_car.suspension.wheels[1]["rest"].x - sus_car.suspension.wheels[0]["rest"].x
	check(absf(sus_roll - rad_to_deg(atan(0.15 / absf(sus_track)))) < 0.3 and absf(sus_car.global_position.y - sus_base.y - 0.075) < 0.01,
			"half on a curb, the car leans over (%.1f°, the curb makes %.1f°; body %.3f m up)" % [sus_roll, rad_to_deg(atan(0.15 / absf(sus_track))), sus_car.global_position.y - sus_base.y])
	check(_wheel_gap(sus_car) < 0.02, "with every wheel on the ground (largest gap %.3f m)" % _wheel_gap(sus_car))
	check(sus_car.suspension.probes > 0 and not sus_car.is_on_floor(), "standing on its wheels, not on its belly")
	# One wheel up on the step, three on the road: no plane fits, so the wheels differ.
	var sus_diagonal := Vector3.LEFT.rotated(Vector3.UP, deg_to_rad(40.0))
	sus_car.rotation.y = atan2(-sus_diagonal.x, -sus_diagonal.z)
	var sus_on_step := 0
	for sus_k in 80:
		sus_car.global_position = sus_base + Vector3(-2.0, 0.3, 0) + sus_diagonal * (sus_k * 0.05)
		sus_on_step = 0
		var sus_clear := true
		for sus_wheel in sus_car.suspension.wheels:
			var sus_x: float = (sus_car.global_transform * (sus_wheel["rest"] as Vector3)).x - sus_base.x
			sus_on_step += 1 if sus_x < -6.0 else 0
			sus_clear = sus_clear and absf(sus_x + 6.0) > 0.1
		if sus_on_step == 1 and sus_clear:
			break
	await frames(120)
	var sus_squeeze: Array = sus_car.suspension.wheels.map(func(w: Dictionary) -> float: return w["compression"])
	check(sus_on_step == 1 and _wheel_gap(sus_car) < 0.02 and sus_squeeze.max() - sus_squeeze.min() > 0.05,
			"one wheel up on a step: each wheel finds its own ground (gap %.3f m; wheels pushed in by %s cm)" % [_wheel_gap(sus_car), sus_squeeze.map(func(c: float) -> String: return "%.1f" % (c * 100.0))])
	# A driven car probes the ground once per wheel per physics frame: that is the cost.
	sus_car.global_position = sus_base + Vector3(0, 0.3, -12)
	sus_car.rotation.y = 0.0
	await frames(30)
	player.enter_vehicle(sus_car)
	var sus_driven: int = sus_car.suspension.probes
	var sus_clock := Time.get_ticks_usec()
	for sus_k in 1000:
		sus_car.suspension.probe(sus_car.get_world_3d().direct_space_state, sus_car.global_transform)
	var sus_cost := (Time.get_ticks_usec() - sus_clock) / 1000.0
	sus_car.suspension.probes = sus_driven
	await frames(60)
	check(sus_car.suspension.probes - sus_driven == 240, "a driven car makes 4 ground probes per frame (%d in 60 frames; 4 probes take %.1f µs)" % [sus_car.suspension.probes - sus_driven, sus_cost])
	player.exit_vehicle()
	sus_car.queue_free()
	sus_scooter.queue_free()
	sus_rig.queue_free()
	# The real thing: off the road onto a gas station's forecourt, a slab with an upright
	# 5 cm edge. (A box resting on the ground hit that edge like a wall.)
	var sus_pad: Dictionary = net.pads[0]
	var sus_across: Vector3 = sus_pad["side"]
	var sus_road: Vector3 = sus_pad["center"] - sus_across * 12.0
	player.global_position = sus_road + Vector3(0, 2, 0)
	_main.terrain.build_near_now(sus_road)
	var sus_visitor: Node3D = _main.spawn_vehicle("base.hatchback", _main.surface_at(sus_road.x, sus_road.z) + Vector3(0, 0.4, 0), 0.0, "test:forecourt")
	var sus_visit: Dictionary = await _drive_over(player, sus_visitor, sus_visitor.global_position, sus_across, 8.0, 50)
	var sus_slab: float = sus_visitor.global_position.y - sus_pad["center"].y
	check(sus_visit["slowest"] >= 8.0 and sus_visit["impact"] == 0.0 and sus_visitor.health == 100.0 and absf(sus_slab - 0.05) < 0.03,
			"a car drives onto a gas station's forecourt (slowest %.1f of 8.0 m/s, impact %.1f, health %.0f, %.2f m above the road)" % [sus_visit["slowest"], sus_visit["impact"], sus_visitor.health, sus_slab])
	sus_visitor.queue_free()
	player.global_position = Vector3(2.5, 0, 22)
	player.velocity = Vector3.ZERO
	_main.terrain.build_near_now(player.global_position)
	await frames(5)

	print("== Sinking ==")
	# Bayport's beach beside the pier: dry sand at the city's edge, then down into the sea
	# at about one in five. (Before this a car drove on along the sea floor at top speed,
	# 27 m down and a kilometer out, and never stalled.)
	var sink_sea: Node3D = _main.water
	var sink_gen: RefCounted = _main.world_gen
	var sink_yaw: float = _main.pier.get_meta("mooring")["yaw"]
	var sink_out := Vector3(-sin(sink_yaw), 0, -cos(sink_yaw))
	var sink_side := Vector3(-sink_out.z, 0, sink_out.x)
	var sink_end: Vector3 = _main.pier.get_meta("end")
	var sink_beach := sink_end + sink_side * 20.0
	for sink_k in 400:
		sink_beach -= sink_out * 0.5
		if sink_gen.height(sink_beach.x, sink_beach.z) > sink_gen.sea_level + 0.5:
			break
	sink_beach -= sink_out * 3.0
	sink_beach.y = sink_gen.height(sink_beach.x, sink_beach.z) + 0.4
	var sink_energy := GameState.energy
	var sink_notes: Array = []
	var sink_note := func(text: String) -> void: sink_notes.append(text)
	GameState.notice.connect(sink_note)
	var sink_splash: AudioStream = Audio.stream("sounds/vehicle_splash.wav")
	player.global_position = sink_beach + sink_side * 3.0 + Vector3(0, 1, 0)
	_main.terrain.build_near_now(sink_beach)
	await frames(5)
	var sink_car: Node3D = _main.spawn_vehicle("base.hatchback", sink_beach, sink_yaw, "test:sink")
	var sink_scooter: Node3D = _main.spawn_vehicle("base.scooter", sink_beach - sink_side * 6.0, sink_yaw, "test:sink2")
	await frames(60)
	check(is_equal_approx(sink_car.wade_depth, 0.62) and is_equal_approx(sink_scooter.wade_depth, 0.46) and not _first_vehicle("base.boat").sunk,
			"the wheels say how deep a vehicle can wade: a car %.2f m, a scooter %.2f m" % [sink_car.wade_depth, sink_scooter.wade_depth])
	# In until the water is a third of a meter deep, and back out.
	player.enter_vehicle(sink_car)
	var sink_asked: int = sink_car.depth_lookups
	var sink_dry_frames := 0
	var sink_deepest := 0.0
	Input.action_press("move_forward")
	for sink_k in 900:
		await get_tree().physics_frame
		sink_car.speed = minf(sink_car.speed, 2.5)
		if sink_car.global_position.y >= sink_sea.level and sink_car.depth_lookups == sink_asked:
			sink_dry_frames += 1
		sink_deepest = maxf(sink_deepest, sink_sea.depth(sink_car.global_position))
		if sink_deepest > 0.3:
			break
	Input.action_release("move_forward")
	check(sink_dry_frames > 60 and sink_car.depth_lookups > sink_asked, "a car driven above the water line never asks the sea how deep it stands (%d frames down the beach before the first lookup)" % sink_dry_frames)
	Input.action_press("move_back")
	for sink_k in 900:
		await get_tree().physics_frame
		sink_deepest = maxf(sink_deepest, sink_sea.depth(sink_car.global_position))
		if sink_car.global_position.y > sink_sea.level + 0.2:
			break
	Input.action_release("move_back")
	check(not sink_car.sunk and sink_car.driver == player and sink_car.health == 100.0 and sink_deepest > 0.3 and sink_deepest < sink_car.wade_depth and sink_sea.depth(sink_car.global_position) == 0.0,
			"a car wades into shallow water and backs out again, unharmed (in to %.2f of the %.2f m it can take)" % [sink_deepest, sink_car.wade_depth])
	player.exit_vehicle()
	# A ford: a shelf 0.3 m under the surface, out where the sea is deep.
	var sink_ford := StaticBody3D.new()
	var sink_ford_shape := CollisionShape3D.new()
	sink_ford_shape.shape = BoxShape3D.new()
	sink_ford_shape.shape.size = Vector3(8, 1, 70)
	sink_ford.add_child(sink_ford_shape)
	_main.add_child(sink_ford)
	sink_ford.global_transform = Transform3D(Basis.looking_at(sink_side, Vector3.UP), sink_end - sink_out * 12.0 + sink_side * 45.0)
	sink_ford.global_position.y = sink_sea.level - 0.8
	await frames(2)
	sink_car.global_position = sink_ford.global_position - sink_side * 31.0 + Vector3(0, 0.8, 0)
	sink_car.rotation.y = atan2(-sink_side.x, -sink_side.z)
	sink_car.speed = 0.0
	await frames(40)
	var sink_ford_depth: float = sink_sea.depth(sink_car.global_position)
	var sink_limit: float = float(sink_car.def["max_speed"]) * lerpf(1.0, sink_car.WADE_CRAWL, sink_ford_depth / sink_car.wade_depth)
	player.enter_vehicle(sink_car)
	sink_car.speed = 20.0
	Input.action_press("move_forward")
	await frames(60)
	var sink_after_a_second: float = sink_car.speed
	await frames(120)
	Input.action_release("move_forward")
	check(not sink_car.sunk and absf(sink_ford_depth - 0.3) < 0.02 and sink_after_a_second < sink_limit + 0.1 and absf(sink_car.speed - sink_limit) < 0.2,
			"water slows a car: in %.2f m, one doing 20 m/s is down to %.1f m/s within a second and wades on at %.1f (the limit there is %.1f of its %.0f m/s)" % [
			sink_ford_depth, sink_after_a_second, sink_car.speed, sink_limit, float(sink_car.def["max_speed"])])
	player.exit_vehicle()
	sink_ford.queue_free()
	# Driven on down the beach: where the water is over the wheels, that is the end of it.
	sink_car.global_position = sink_beach
	sink_car.rotation.y = sink_yaw
	sink_car.speed = 0.0
	player.global_position = sink_beach + sink_side * 3.0 + Vector3(0, 1, 0)
	await frames(60)
	player.enter_vehicle(sink_car)
	sink_notes.clear()
	var sink_sounds := _sounds(sink_splash)
	var sink_heard := false
	var sink_flood_depth := 0.0
	var sink_flood_frame := -1
	var sink_put_out := false
	var sink_rest_frame := -1
	var sink_flood_at := Vector3.ZERO
	Input.action_press("move_forward")
	for sink_k in 900:
		await get_tree().physics_frame
		sink_car.speed = minf(sink_car.speed, 6.0)
		sink_heard = sink_heard or _sounds(sink_splash) > sink_sounds
		if sink_car.sunk and sink_flood_frame < 0:
			sink_flood_frame = sink_k
			sink_flood_at = sink_car.global_position
			sink_flood_depth = sink_sea.depth(sink_car.global_position)
			sink_put_out = player.vehicle == null and sink_car.driver == null
		if sink_car.sunk and sink_car._resting:
			sink_rest_frame = sink_k
			break
	Input.action_release("move_forward")
	check(sink_flood_frame >= 0 and sink_flood_depth >= sink_car.wade_depth and sink_flood_depth < sink_car.wade_depth + 0.12 and sink_put_out and sink_notes.has(Content.t("vehicle_flooded")),
			"where the water is over its wheels the engine floods and you are put out (at %.2f m; told: %s)" % [sink_flood_depth, sink_notes])
	check(sink_heard, "it goes in with a splash")
	var sink_bed: float = sink_gen.height(sink_car.global_position.x, sink_car.global_position.z)
	var sink_coast := _flat_distance(sink_flood_at, sink_car.global_position)
	check(sink_rest_frame > 0 and sink_coast < 2.0 and absf(sink_car.global_position.y - sink_bed) < 0.1 and sink_sea.depth(sink_car.global_position) > sink_car.wade_depth and sink_car.health == 100.0,
			"the water stops it within %.1f m and it lies on the bed, unharmed (%.2f m of water over the wheels, %.1f s after it flooded)" % [sink_coast, sink_sea.depth(sink_car.global_position), (sink_rest_frame - sink_flood_frame) / 60.0])
	check(not sink_car.can_interact(player) and not sink_car.lights.visible and not sink_car._engine.playing, "lights out, engine silent, and not to be driven any more")
	var sink_probes: int = sink_car.suspension.probes
	sink_asked = sink_car.depth_lookups
	await frames(60)
	check(sink_car.suspension.probes == sink_probes and sink_car.depth_lookups == sink_asked, "lying there it does no work (%d ground probes, %d depth lookups in 60 frames)" % [sink_car.suspension.probes - sink_probes, sink_car.depth_lookups - sink_asked])
	# A scooter the same, in less water.
	player.enter_vehicle(sink_scooter)
	sink_flood_depth = 0.0
	Input.action_press("move_forward")
	for sink_k in 900:
		await get_tree().physics_frame
		sink_scooter.speed = minf(sink_scooter.speed, 6.0)
		if sink_scooter.sunk and sink_flood_depth == 0.0:
			sink_flood_depth = sink_sea.depth(sink_scooter.global_position)
			sink_put_out = player.vehicle == null and sink_scooter.driver == null
		if sink_scooter.sunk and sink_scooter._resting:
			break
	Input.action_release("move_forward")
	check(sink_scooter.sunk and sink_scooter._resting and sink_put_out and sink_flood_depth >= sink_scooter.wade_depth and sink_flood_depth < sink_car.wade_depth and not sink_scooter.can_interact(player),
			"a scooter floods sooner and throws its rider off (at %.2f m, where a car still wades)" % sink_flood_depth)
	# You can see it: no tow truck. Out of sight (and nobody at its home) it comes back dry.
	var sink_lay: Vector3 = sink_car.global_position
	sink_car._wrecked_for = sink_car.TOW_AFTER
	_main.camera_rig.snap_to_target()
	await frames(5)
	check(sink_car.sunk and sink_car.global_position.distance_to(sink_lay) < 0.01, "a sunk car stays where it lies while you can see it")
	player.global_position = Vector3(2.5, 0, 22) + Vector3(0, 0, -300)
	_main.camera_rig.snap_to_target()
	await frames(5)
	check(not sink_car.sunk and sink_car.health == 100.0 and _flat_distance(sink_car.global_position, sink_car.home.origin) < 0.5 and sink_car.lights.visible and sink_car.can_interact(player),
			"out of sight it is towed home like a wreck, and comes back dry")
	player.global_position = sink_beach + sink_side * 3.0 + Vector3(0, 1, 0)
	_main.terrain.build_near_now(sink_beach)
	_main.camera_rig.snap_to_target()
	await frames(60)
	# On fire and into the water: the fire is out, and it doesn't blow up down there.
	sink_car.health = 14.9
	await frames(10)
	var sink_burning: bool = sink_car.damage._fire != null
	player.enter_vehicle(sink_car)
	sink_car.speed = 10.0
	Input.action_press("move_forward")
	for sink_k in 300:
		await get_tree().physics_frame
		if sink_car.sunk:
			break
	Input.action_release("move_forward")
	var sink_left: float = sink_car.health
	await frames(300)
	sink_car.take_damage(500.0)
	check(sink_burning and sink_car.sunk and not sink_car.wrecked and sink_left > 0.0 and sink_car.health == sink_left and sink_car.damage._fire == null and sink_car.damage._smoke == null and sink_car.damage.last_blast == Vector3.INF,
			"a burning car driven into the water stops burning and never explodes (%.1f health left, the same 5 s later)" % sink_left)
	sink_car.queue_free()
	# Off the pier's end, where it is deep.
	player.global_position = sink_end - sink_out * 6.0 + Vector3(0, 0.5, 0)
	player.velocity = Vector3.ZERO
	await frames(5)
	sink_sounds = _sounds(sink_splash)
	var sink_drop: Vector3 = sink_end - sink_side * 6.0 - sink_out * 3.0 + Vector3(0, 1.5, 0)
	var sink_diver: Node3D = _main.spawn_vehicle("base.hatchback", sink_drop, sink_yaw, "test:sink3")
	var sink_hit_water := 0.0
	var sink_mark := -1
	var sink_mark_y := 0.0
	var sink_rate := 0.0
	sink_heard = false
	sink_rest_frame = -1
	for sink_k in 1200:
		await get_tree().physics_frame
		sink_heard = sink_heard or _sounds(sink_splash) > sink_sounds
		if not sink_diver.sunk:
			sink_hit_water = maxf(sink_hit_water, -sink_diver.velocity.y)
		elif sink_mark < 0:
			sink_mark = sink_k + 10
		if sink_k == sink_mark:
			sink_mark_y = sink_diver.global_position.y
		if sink_mark > 0 and sink_k == sink_mark + 120:
			sink_rate = (sink_mark_y - sink_diver.global_position.y) / 2.0
		if sink_diver.sunk and sink_diver._resting:
			sink_rest_frame = sink_k
			break
	sink_bed = sink_gen.height(sink_diver.global_position.x, sink_diver.global_position.z)
	check(sink_heard and sink_hit_water > 5.0 and absf(sink_rate - sink_diver.SINK_SPEED) < 0.01, "dropped off the pier a car hits the water at %.1f m/s with a splash, then sinks at a steady %.2f m/s" % [sink_hit_water, sink_rate])
	check(sink_rest_frame > 0 and absf(sink_diver.global_position.y - sink_bed) < 0.15 and _wheel_gap(sink_diver) < 0.05 and sink_sea.depth(sink_diver.global_position) > 3.0,
			"and settles on its wheels on the sea floor (%.1f m down after %.1f s, wheels %.3f m off the bed)" % [sink_sea.depth(sink_diver.global_position), sink_rest_frame / 60.0, _wheel_gap(sink_diver)])
	# Saved and loaded: it is on the bed because it sank, and that is what the save says.
	var sink_saved: Dictionary = _main.build_save_data()["world"]["vehicles"]
	check(sink_saved["test:sink3"].get("sunk", false) and not sink_saved[_first_vehicle("base.hatchback").key].has("sunk"), "a save records which vehicles are sunk")
	sink_notes.clear()
	sink_sounds = _sounds(sink_splash)
	var sink_loaded: Node3D = _main.spawn_vehicle("base.hatchback", Content.vec3(sink_saved["test:sink3"]["pos"]) - sink_side * 5.0, sink_yaw, "test:sink4")
	sink_loaded.set_condition(100.0)
	sink_loaded.set_sunk(true)
	await frames(120)
	check(sink_loaded.sunk and sink_loaded._resting and not sink_loaded.can_interact(player) and not sink_loaded.lights.visible and _sounds(sink_splash) <= sink_sounds and sink_notes.is_empty(),
			"loaded, a sunk car is on the bed again, with no splash (%.1f m down)" % sink_sea.depth(sink_loaded.global_position))
	sink_loaded.queue_free()
	# A taxi that goes into the sea with a fare aboard: the fare is over, nobody pays.
	var sink_cab := _first_vehicle("bayport.taxi")
	var sink_fares: Node = _main.taxi_fares
	var sink_cab_was: Transform3D = sink_cab.global_transform
	# It starts from its stand in the city, where people walk: the fare driven earlier may
	# have ended in a town out on the island (one in three does), where nobody would hail it.
	_main.traffic.set_process(false)  # nothing new on the street meanwhile
	for sink_other in get_tree().get_nodes_in_group("traffic"):
		if sink_other.global_position.distance_to(sink_cab.home.origin) < 20.0:
			sink_other.remove_from_group("traffic")
			sink_other.queue_free()
	await frames(2)
	sink_cab.global_transform = sink_cab.home
	sink_cab.speed = 0.0
	player.global_position = sink_cab.global_position + Vector3(-1.0, 0, 0)
	_main.terrain.build_near_now(player.global_position)
	player.enter_vehicle(sink_cab)
	_main.camera_rig.snap_to_target()
	sink_fares.cooldown = 0.0
	for sink_k in 600:
		await get_tree().physics_frame
		if sink_fares.state == sink_fares.State.HAILING:
			break
	var sink_hailer: Node3D = sink_fares.caller
	if sink_hailer:
		sink_cab.global_position = sink_hailer.global_position + Vector3(0, 0.8, 0)
		sink_cab.speed = 0.0
		await frames(30)
	var sink_riding: bool = sink_fares.state == sink_fares.State.RIDING
	var sink_money := GameState.money
	sink_cab.global_position = sink_drop - sink_side * 8.0
	sink_cab.speed = 0.0
	for sink_k in 300:
		await get_tree().physics_frame
		if sink_cab.sunk:
			break
	await frames(30)
	# (Not "is visible": 90 m from the camera a pedestrian hides itself again, and the
	# camera is out here at the pier. Awake and no longer waved at is what "back" means.)
	check(sink_riding and sink_cab.sunk and player.vehicle == null and sink_fares.state == sink_fares.State.IDLE and GameState.money == sink_money and sink_hailer.is_processing() and not sink_hailer.is_in_group("objective"),
			"a taxi that sinks with a fare aboard: the fare is over, nobody pays, the passenger goes their own way again (hailed %s, riding %s, sunk %s, state %d, paid %d)" % [sink_hailer != null, sink_riding, sink_cab.sunk, sink_fares.state, GameState.money - sink_money])
	# The two halves of the water together: put out of a car as it goes under, you are not
	# left on the sea floor beside it. You come up and swim.
	var sink_afloat := -1
	for sink_k in 300:
		await get_tree().physics_frame
		if player.swimming and absf(player.water_depth() - player.FLOAT_DEPTH) < 0.1:
			sink_afloat = sink_k
			break
	var sink_under_you: float = sink_sea.over_ground(player.global_position.x, player.global_position.z)
	check(sink_afloat >= 0 and sink_under_you > player.FLOAT_DEPTH + 1.0, "put out of a car that goes under, you come up and swim (afloat %.1f s after it flooded, over %.1f m of water)" % [(sink_afloat + 30) / 60.0, sink_under_you])
	sink_cab.global_transform = sink_cab_was
	sink_cab.speed = 0.0
	sink_cab.repair()
	sink_fares.cooldown = sink_fares.COOLDOWN
	_main.traffic.set_process(true)
	# Far from you the ground has no collision: a sinking car must still stop at the bed,
	# and nothing may put it back on the surface.
	player.global_position = Vector3(2.5, 0, 22) + Vector3(0, 0, -300)
	_main.camera_rig.snap_to_target()
	var sink_bare := false
	for sink_k in 300:
		await get_tree().physics_frame
		var sink_under := sink_diver.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(sink_diver.global_position + Vector3(0, 1, 0), sink_diver.global_position - Vector3(0, 50, 0), 1))
		if sink_under.is_empty():
			sink_bare = true
			break
	sink_diver.global_position.y += 2.0
	await frames(400)
	var sink_off: float = sink_diver.global_position.y - sink_bed
	await frames(120)
	check(sink_bare and sink_diver.sunk and sink_diver._resting and absf(sink_off) < 0.02 and is_equal_approx(sink_diver.global_position.y - sink_bed, sink_off),
			"with no ground loaded under it (you are 500 m away) a sinking car still stops on the sea floor (%.2f m from it), and stays there" % absf(sink_off))
	sink_diver.queue_free()
	sink_scooter.queue_free()
	GameState.notice.disconnect(sink_note)
	GameState.health = GameState.MAX_HEALTH
	GameState.energy = sink_energy
	player.global_position = Vector3(2.5, 0, 22)
	player.velocity = Vector3.ZERO
	_main.terrain.build_near_now(player.global_position)
	_main.camera_rig.snap_to_target()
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
	# It stops astride the curb: front wheel on the sidewalk, rear wheel still on the road.
	check(scooter.global_position.x > 6.3 and scooter.global_position.y > 0.05 and _wheel_gap(scooter) < 0.02,
			"scooter rides up the curb (%.2f, %.2f; wheels %.3f m off the ground)" % [scooter.global_position.x, scooter.global_position.y, _wheel_gap(scooter)])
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


## A platform at `base` with two edges to drive over, both running along Z: at x = +6 the
## city's sidewalk (15 cm, with its ramped collision), at x = -6 a 15 cm step with an
## upright face.
func _curb_rig(base: Vector3) -> StaticBody3D:
	var rig := StaticBody3D.new()
	var ground := CollisionShape3D.new()
	ground.shape = BoxShape3D.new()
	ground.shape.size = Vector3(64, 1, 60)
	ground.position = Vector3(0, -0.5, 0)
	rig.add_child(ground)
	CityBuilderScript._sidewalk_collision(rig, 6.0, -25.0, 50.0)
	var step := CollisionShape3D.new()
	step.shape = BoxShape3D.new()
	step.shape.size = Vector3(26, 1, 50)
	step.position = Vector3(-19, CityBuilderScript.CURB_HEIGHT - 0.5, 0)
	rig.add_child(step)
	_main.add_child(rig)
	rig.global_position = base
	return rig


## Puts a vehicle at `from`, facing `heading`, and drives it for `count` frames with the
## throttle down. Returns the slowest it went, the hardest impact, and how high it ended
## and got (m above `from`'s ground, 0.3 m below `from`).
func _drive_over(player: Node3D, car: Node3D, from: Vector3, heading: Vector3, start_speed: float, count: int) -> Dictionary:
	car.repair()
	car.speed = 0.0
	car.velocity = Vector3.ZERO
	car.global_position = from
	car.rotation.y = atan2(-heading.x, -heading.z)
	await frames(30)
	var ground_y: float = car.global_position.y
	player.enter_vehicle(car)
	car.speed = start_speed
	var result := {"slowest": start_speed, "impact": 0.0, "top": 0.0, "end": 0.0}
	Input.action_press("move_forward")
	for i in count:
		await get_tree().physics_frame
		result["slowest"] = minf(result["slowest"], car.speed)
		result["impact"] = maxf(result["impact"], car.last_impact)
		result["top"] = maxf(result["top"], car.global_position.y - ground_y)
	Input.action_release("move_forward")
	result["end"] = car.global_position.y - ground_y
	player.exit_vehicle()
	car.speed = 0.0
	return result


## The largest gap (m) between a wheel as drawn and the ground under it.
func _wheel_gap(car: Node3D) -> float:
	var space := car.get_world_3d().direct_space_state
	var worst := 0.0
	for i in car.suspension.wheels.size():
		var at: Vector3 = car.suspension.contact_point(i)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3(0, 1, 0), at - Vector3(0, 2, 0), 1))
		worst = maxf(worst, absf(hit["position"].y - at.y) if not hit.is_empty() else INF)
	return worst


## How many one-shot sounds of this kind are playing (Audio.play_at adds a player for each).
func _sounds(stream: AudioStream) -> int:
	var count := 0
	var scene := get_tree().current_scene if get_tree().current_scene else get_tree().root
	for node in scene.get_children():
		if node is AudioStreamPlayer3D and node.stream == stream and not node.is_queued_for_deletion():
			count += 1
	return count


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


## The nearest dry land to a spot in the water (at the height of the ground there).
func _shore_near(gen: RefCounted, from: Vector3) -> Vector3:
	var best := Vector3.INF
	var best_distance := 400
	for turn in 72:
		var dir := Vector3(cos(turn * TAU / 72.0), 0, sin(turn * TAU / 72.0))
		for meters in range(1, best_distance):
			var p := from + dir * float(meters)
			var h: float = gen.height(p.x, p.z)
			if h >= gen.sea_level:
				best_distance = meters
				best = Vector3(p.x, h, p.z)
				break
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
