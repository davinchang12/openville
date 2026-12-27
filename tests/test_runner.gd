extends Node
## Headless smoke test. Run with:
##   godot --headless --path . res://tests/test_runner.tscn
## Exits with code 0 when everything passes, 1 otherwise.
##
## What the run draws by lot hangs on one number, printed at the start: `-- --seed=<that>`
## draws the same again. (The traffic and people of a run that failed; what the machine's own
## speed decides may still differ. Every dice in core/ takes its seed from randi().)

const CityBuilderScript := preload("res://core/city_builder.gd")
const RunInjury := preload("res://core/injury.gd")
const VehicleStrikeScript := preload("res://core/vehicle_strike.gd")
const StreetKitScript := preload("res://core/street_kit.gd")
const Settings := preload("res://core/settings.gd")
const Screen := preload("res://core/screen.gd")
const VehicleHandlingScript := preload("res://core/vehicle_handling.gd")

var _failures := 0
var _main: Node
var _script_errors := ScriptErrors.new()
var _seed := randi()


## What scripts raised while the run went. A script that raises an error carries on with
## a default value (false, 0, null), and the checks around it can pass all the same: a
## car that asked a traffic with no lights for its light drove exactly as before.
class ScriptErrors extends Logger:
	var count := 0
	var first: Array[String] = []
	## How often something out of the world was asked where in it it is.
	var out_of_the_world := 0
	var _lock := Mutex.new()

	func _log_error(_function: String, file: String, line: int, code: String, _rationale: String, _editor_notify: bool, error_type: int, _script_backtraces: Array) -> void:
		if code.contains("is_inside_tree()"):
			_lock.lock()
			out_of_the_world += 1
			_lock.unlock()
		if error_type != ERROR_TYPE_SCRIPT:
			return
		_lock.lock()
		count += 1
		if first.size() < 5:
			first.append("%s:%d %s" % [file, line, code])
		_lock.unlock()


func _ready() -> void:
	# A save file of this run's own: not the player's slot, nor another run's.
	GameState.save_path = "user://saves/test_%d.json" % OS.get_process_id()
	# Nor what they chose for themselves, their keys above all.
	Settings.path = "user://test_%d.cfg" % OS.get_process_id()
	Settings.again()
	OS.add_logger(_script_errors)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			_seed = int(arg.trim_prefix("--seed="))
	print("SEED %d" % _seed)
	seed(_seed)
	small_bayport()
	_run.call_deferred()


## These checks know the streets of Bayport by heart, as they were when it was three blocks
## each way (tests/small_bayport.json), and play in those. The city as it is now, with the
## streets that come and go, is tests/parts/city.gd's. `small`: false puts it back.
static var _whole := {}

static func small_bayport(small := true) -> void:
	if _whole.is_empty():
		_whole = Content.regions["bayport"]
	if not small:
		Content.regions["bayport"] = _whole
		return
	var region: Dictionary = _whole.duplicate()
	var then: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/small_bayport.json"))
	region["city"] = then["city"]
	region["world"] = _whole["world"].duplicate(true)
	region["world"]["settlements"].erase("people")
	for what: String in ["harbour", "sea_sites", "railway", "buses"]:  # (it has no marina, and its pier is the one these checks know)
		region["world"].erase(what)
	Content.regions["bayport"] = region


func check(condition: bool, label: String) -> void:
	if condition:
		print("  PASS  ", label)
	else:
		_failures += 1
		printerr("  FAIL  ", label)


func frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
	# (While a question holds the game up: not in the middle of a physics step. Answered there,
	# the game goes on with a step before the last one's moves have been handed out, and the
	# engine has an error line for every body that moved.)
	if get_tree().paused:
		await get_tree().process_frame


## What the street does by itself (core/systems.gd): people who stop for things, look on,
## get into trouble, and the other one you can be going about their day. Checks that want a street where only what they do happens switch it off,
## and the animals (core/wildlife.gd) with it.
const STREET_LIFE := ["scenarios", "reactions", "emergency", "events", "aftermath", "gangs", "sea_traffic", "leads", "street_talk", "trips"]

func hush(world: Node, quiet := true) -> void:
	# (You go down, or are taken, in no time: tests/parts/going_down.gd looks at how.)
	world.systems["going_down"].at_once = true
	for system: String in STREET_LIFE + ["wildlife"]:
		world.systems[system].process_mode = PROCESS_MODE_DISABLED if quiet else PROCESS_MODE_INHERIT


func _run() -> void:
	print("== Content ==")
	check(Content.errors.is_empty(), "content loads without errors %s" % [Content.errors])
	check(Content.items.size() >= 14, "items loaded (%d)" % Content.items.size())
	check(Content.vehicles.size() >= 4, "vehicles loaded (%d)" % Content.vehicles.size())
	check(Content.regions.has("bayport"), "Bayport region present")
	check(Content.regions.has("jakarta"), "Jakarta region present")

	print("== World ==")
	Screen.by_the_clock = not OS.get_cmdline_user_args().has("--no-clock")
	_main = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child(_main)
	hush(_main)  # (tests/parts/street_life.gd looks at that)
	await frames(60)
	var player: CharacterBody3D = _main.player
	check(GameState.region_id == "bayport", "Bayport is the default region")
	check(GameState.format_money(1500) == "$1,500", "money shows in dollars (%s)" % GameState.format_money(1500))
	check(player.is_on_floor(), "player stands on the ground (y=%.2f)" % player.global_position.y)
	var walkers := get_tree().get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n.role == &"pedestrian")
	check(walkers.size() == 24, "24 pedestrians spawned (%d)" % walkers.size())
	# (What stands on a landing pad or behind a fence has its own checks: tests/parts/chase.gd.)
	check(get_tree().get_nodes_in_group("vehicle").filter(func(one: Node) -> bool: return one.key.begins_with("vehicle:")).size() == 4, "3 parked vehicles and a boat spawned")
	# This run counts on officers on foot and the city's own patrol cars alone.
	_main.systems["response"].set_process(false)
	# (Nor is anything sent when backup is called: that does not wait for its process, and the
	# police boat came for whoever swam with a star, and arrested them.)
	_main.wanted.backup_called.disconnect(_main.systems["response"]._send)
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
	sky.at_once("rain")
	await frames(2)
	check(sky.state == "rain" and sky.raining() and sky._air.visible, "rain falls when it rains")
	sky.wet = 1.0
	await frames(2)
	var wet_car := _first_vehicle("base.hatchback")
	check(absf(wet_car._road_grip() - 0.65) < 0.01 and Materials.wet > 0.95, "soaked roads turn glossy and cost tyres a third of their grip")
	sky.at_once("", 0.0)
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

	print("== Lanes ==")
	var LanesScript: GDScript = load("res://core/lanes.gd")
	var highway: Node3D = _main.highway
	# Lanes made by hand: a street from a to b and back, and a lane on from b to a dead end.
	var ln_tiny: RefCounted = LanesScript.new()
	var ln_a: int = ln_tiny.add_junction(Vector3(0, 0, 0), LanesScript.CORNER)
	var ln_b: int = ln_tiny.add_junction(Vector3(50, 0, 0), LanesScript.CORNER)
	var ln_c: int = ln_tiny.add_junction(Vector3(50, 0, 50), LanesScript.CORNER)
	var ln_ab: int = ln_tiny.add_lane(ln_a, ln_b, LanesScript.STREET, PackedVector3Array([Vector3(7, 0, 3), Vector3(43, 0, 3)]))
	var ln_ba: int = ln_tiny.add_lane(ln_b, ln_a, LanesScript.STREET, PackedVector3Array([Vector3(43, 0, -3), Vector3(7, 0, -3)]))
	var ln_bc: int = ln_tiny.add_lane(ln_b, ln_c, LanesScript.STREET, PackedVector3Array([Vector3(47, 0, 7), Vector3(47, 0, 43)]))
	ln_tiny.pair(ln_ab, ln_ba)
	check(ln_tiny.after(ln_ab) == PackedInt32Array([ln_bc]) and ln_tiny.after(ln_ba).is_empty() and ln_tiny.after(ln_bc).is_empty() and ln_tiny.back(ln_ab) == ln_ba and ln_tiny.back(ln_ba) == ln_ab and ln_tiny.back(ln_bc) == -1 and ln_tiny.between(ln_b, ln_c) == ln_bc and ln_tiny.between(ln_c, ln_b) == -1, "a lane leads on to the other lanes out of where it ends, never to the one straight back; at a dead end to none")
	# The lanes of the region.
	var lanes: RefCounted = _main.lanes
	var ln_places := [0, 0, 0]
	for place in lanes.places:
		ln_places[place] += 1
	var ln_kinds := [0, 0]
	var ln_unpaired := 0
	for lane in lanes.from.size():
		ln_kinds[lanes.kinds[lane]] += 1
		var ln_other: int = lanes.back(lane)
		if ln_other < 0 or lanes.back(ln_other) != lane or lanes.from[ln_other] != lanes.to[lane] or lanes.to[ln_other] != lanes.from[lane]:
			ln_unpaired += 1
	# (A gate a road reaches has a street out to it, a lane each way: "Through the gates" below.)
	var ln_linked := 0
	for junction in lanes.junctions.size():
		if lanes.places[junction] == LanesScript.GATE and not lanes.leaving(junction).is_empty():
			ln_linked += 1
	check(ln_places == [16, gate_count, net.settlements.size()] and ln_linked == 1 and ln_kinds == [48 + ln_linked * 2, net.edges.size() * 2] and ln_unpaired == 0, "the streets and the roads between towns are all in the lanes, each lane with the lane back beside it (junctions: %d corners, %d gates, %d towns; lanes: %d of streets, %d of roads; %d with no lane back)" % [ln_places[0], ln_places[1], ln_places[2], ln_kinds[0], ln_kinds[1], ln_unpaired])
	var ln_gates_off := 0
	for lane in lanes.from.size():
		# (A road's lane starts and ends beside its junctions, at their height: within 3 m.)
		var ln_ends: PackedVector3Array = lanes.lines[lane]
		if lanes.kinds[lane] == LanesScript.ROAD and (ln_ends[0].distance_to(lanes.junctions[lanes.from[lane]]) > 3.0 or ln_ends[ln_ends.size() - 1].distance_to(lanes.junctions[lanes.to[lane]]) > 3.0):
			ln_gates_off += 1
	for junction in lanes.junctions.size():
		var ln_at := Vector2(lanes.junctions[junction].x, lanes.junctions[junction].z)
		if lanes.places[junction] == LanesScript.GATE and not CityBuilderScript.gates(_main.city_cfg).any(func(g: Dictionary) -> bool: return g["pos"].distance_to(ln_at) < 1.0):
			ln_gates_off += 1
		if lanes.places[junction] == LanesScript.TOWN and not net.settlements.any(func(s: Dictionary) -> bool: return s["center"].distance_to(ln_at) < 1.0):
			ln_gates_off += 1
	check(ln_gates_off == 0, "a road's lanes run from and to a gate of the city or the middle of a town, and the lanes know which is which (%d that do not)" % ln_gates_off)
	# A street's lanes: beside its middle on the side the region drives on, and short of
	# both junctions by half a street and a metre. Checked for a region that keeps left too.
	var ln_street: float = float(_main.city_cfg["road_width"])
	var ln_left: RefCounted = LanesScript.on_wheels(_main.city_cfg, null, -1.0)
	var ln_misplaced := [0, 0]
	for ln_which in 2:
		var ln_set: RefCounted = [lanes, ln_left][ln_which]
		for lane in ln_set.from.size():
			if ln_set.kinds[lane] != LanesScript.STREET or ln_set.places[ln_set.from[lane]] != LanesScript.CORNER or ln_set.places[ln_set.to[lane]] != LanesScript.CORNER:
				continue
			var ln_from: Vector3 = ln_set.junctions[ln_set.from[lane]]
			var ln_to: Vector3 = ln_set.junctions[ln_set.to[lane]]
			var ln_dir := (ln_to - ln_from).normalized()
			var ln_right := ln_dir.cross(Vector3.UP) * (1.0 if ln_which == 0 else -1.0)
			var ln_line: PackedVector3Array = ln_set.lines[lane]
			if ln_line.size() != 2 or not ln_line[0].is_equal_approx(ln_from + ln_dir * (ln_street * 0.5 + 1.0) + ln_right * 2.8) or not ln_line[1].is_equal_approx(ln_to - ln_dir * (ln_street * 0.5 + 1.0) + ln_right * 2.8):
				ln_misplaced[ln_which] += 1
	check(ln_misplaced == [0, 0] and ln_left.from.size() == 48 and ln_left.junctions.size() == 16, "a street's lanes run 2.8 m to the right of its middle, to the left where the region drives on the left, and stop 7 m short of each junction (%d and %d misplaced)" % [ln_misplaced[0], ln_misplaced[1]])
	# A city that is not square: every corner is where it should be, and joined to its neighbours.
	var ln_oblong_cfg: Dictionary = _main.city_cfg.duplicate()
	ln_oblong_cfg["blocks_x"] = 2
	ln_oblong_cfg["blocks_z"] = 4
	var ln_oblong: RefCounted = LanesScript.on_wheels(ln_oblong_cfg, null, 1.0)
	var ln_oblong_cell: float = float(ln_oblong_cfg["block_size"]) + ln_street
	var ln_oblong_off := 0
	for i in 3:
		for j in 5:
			if not ln_oblong.junctions[ln_oblong.corner(i, j)].is_equal_approx(Vector3(i * ln_oblong_cell, 0, j * ln_oblong_cell)):
				ln_oblong_off += 1
			if i < 2 and (ln_oblong.between(ln_oblong.corner(i, j), ln_oblong.corner(i + 1, j)) < 0 or ln_oblong.between(ln_oblong.corner(i + 1, j), ln_oblong.corner(i, j)) < 0):
				ln_oblong_off += 1
			if j < 4 and (ln_oblong.between(ln_oblong.corner(i, j), ln_oblong.corner(i, j + 1)) < 0 or ln_oblong.between(ln_oblong.corner(i, j + 1), ln_oblong.corner(i, j)) < 0):
				ln_oblong_off += 1
	check(ln_oblong_off == 0 and ln_oblong.junctions.size() == 15 and ln_oblong.from.size() == 44, "a city two blocks by four has its fifteen corners in their places, each joined both ways to the next (%d lanes, %d things wrong)" % [ln_oblong.from.size(), ln_oblong_off])
	# A junction's lanes are in a fixed order, which a car's choice among them is drawn from.
	var ln_mid: int = lanes.corner(1, 1)
	var ln_order: Array = []
	for lane in lanes.leaving(ln_mid):
		ln_order.append(lanes.to[lane])
	var ln_from_west: int = lanes.between(lanes.corner(0, 1), ln_mid)
	var ln_on: Array = []
	for lane in lanes.after(ln_from_west):
		ln_on.append(lanes.to[lane])
	check(ln_order == [lanes.corner(2, 1), lanes.corner(0, 1), lanes.corner(1, 2), lanes.corner(1, 0)] and ln_on == [lanes.corner(2, 1), lanes.corner(1, 2), lanes.corner(1, 0)], "the lanes out of a junction come east, west, south, north, and a car arriving from the west can go on east, south or north (%s, %s)" % [ln_order, ln_on])
	# Turns. The middle of a turn's curve gives away its control point, which is where the
	# two lanes' own lines cross: the car leaves along its lane and arrives along the next.
	var ln_bent := [0, 0]
	var ln_short := [0.0, 0.0]  # how long the turns to the right are, and to the left
	var ln_long := [0.0, 0.0]
	var ln_turns := 0
	for ln_which in 2:
		var ln_set: RefCounted = [lanes, ln_left][ln_which]
		for lane in ln_set.from.size():
			if ln_set.kinds[lane] != LanesScript.STREET or ln_set.places[ln_set.to[lane]] != LanesScript.CORNER:
				continue
			var ln_line: PackedVector3Array = ln_set.lines[lane]
			var ln_d1: Vector3 = (ln_line[1] - ln_line[0]).normalized()
			for next in ln_set.after(lane):
				var ln_onto: PackedVector3Array = ln_set.lines[next]
				var ln_d2: Vector3 = (ln_onto[1] - ln_onto[0]).normalized()
				var ln_turn: PackedVector3Array = ln_set.turn(lane, next)
				ln_turns += 1
				if ln_turn.size() != 6 or ln_turn[5].distance_to(ln_onto[0]) > 0.001:
					ln_bent[ln_which] += 1
					continue
				var ln_control: Vector3 = ln_turn[2] * 2.0 - (ln_line[1] + ln_onto[0]) * 0.5
				var ln_leaves: Vector3 = ln_control - ln_line[1]
				var ln_arrives: Vector3 = ln_onto[0] - ln_control
				if ln_leaves.cross(ln_d1).length() > 0.001 or ln_arrives.cross(ln_d2).length() > 0.001 or ln_leaves.dot(ln_d1) <= 0.0 or ln_arrives.dot(ln_d2) <= 0.0:
					ln_bent[ln_which] += 1
				var ln_length := 0.0
				var ln_last: Vector3 = ln_line[1]
				for point in ln_turn:
					ln_length += ln_last.distance_to(point)
					ln_last = point
				var ln_way: float = ln_d1.cross(ln_d2).y
				if ln_way < -0.5:
					ln_short[ln_which] += ln_length
				elif ln_way > 0.5:
					ln_long[ln_which] += ln_length
	check(ln_bent == [0, 0] and ln_turns == 214 and ln_short[0] < ln_long[0] * 0.7 and ln_long[1] < ln_short[1] * 0.7, "a turn leaves along the lane the car is on and arrives along the next, and the short way round is to the right where the region drives on the right, to the left where it drives on the left (%d and %d of %d turns do not; right %.0f m against left %.0f m, and %.0f m against %.0f m)" % [ln_bent[0], ln_bent[1], ln_turns, ln_short[0], ln_long[0], ln_short[1], ln_long[1]])
	var ln_u: PackedVector3Array = lanes.turn(ln_from_west, lanes.back(ln_from_west))
	var ln_swing := 0.0
	for point in ln_u:
		ln_swing = maxf(ln_swing, point.x - lanes.lines[ln_from_west][1].x)
	check(ln_u.size() == 6 and ln_u[5].distance_to(lanes.lines[lanes.back(ln_from_west)][0]) < 0.001 and ln_swing > 5.0 and ln_swing < ln_street, "turning back, a car swings out into the junction and comes round onto the lane back (%.1f m in)" % ln_swing)
	# A road's lanes: beside every point of its middle line, on the right of the way along
	# (on the left in a region that keeps left).
	var ln_keeps_left: RefCounted = LanesScript.on_wheels(_main.city_cfg, net, -1.0)
	var ln_off_road := 0
	var ln_road_points := 0
	for ln_which in 2:
		var ln_set: RefCounted = [lanes, ln_keeps_left][ln_which]
		for edge in net.edges.size():
			var ln_middle: PackedVector3Array = net.edges[edge]["points"]
			for ln_forward in [true, false]:
				var ln_line: PackedVector3Array = ln_set.lines[ln_set.along_road(edge, ln_forward)]
				if ln_line.size() != ln_middle.size():
					ln_off_road += 1
					continue
				for k in ln_line.size():
					var ln_mid_k := k if ln_forward else ln_middle.size() - 1 - k
					var ln_step := 1 if ln_forward else -1
					var ln_before: Vector3 = ln_middle[clampi(ln_mid_k - ln_step, 0, ln_middle.size() - 1)]
					var ln_after: Vector3 = ln_middle[clampi(ln_mid_k + ln_step, 0, ln_middle.size() - 1)]
					var ln_along := Vector3(ln_after.x - ln_before.x, 0, ln_after.z - ln_before.z).normalized()
					ln_road_points += 1
					if not ln_line[k].is_equal_approx(ln_middle[ln_mid_k] + ln_along.cross(Vector3.UP) * (2.25 if ln_which == 0 else -2.25)):
						ln_off_road += 1
	var ln_road_lane: int = lanes.along_road(0, true)
	var ln_join: PackedVector3Array = lanes.turn(ln_road_lane, lanes.back(ln_road_lane))
	check(ln_off_road == 0 and ln_road_points > 2000 and ln_join == PackedVector3Array([lanes.lines[lanes.back(ln_road_lane)][0]]), "a road's lanes run 2.25 m to the right of its middle, point for point (to the left where the region drives on the left), and one joins the next at that lane's first point (%d of %d points elsewhere)" % [ln_off_road, ln_road_points])
	# Which way at a junction. In the streets: any way on but back.
	var traffic_lanes: Node3D = _main.traffic
	var ln_city_rng: int = traffic_lanes.rng.state
	var ln_picked := {}
	for i in 300:
		ln_picked[traffic_lanes.next_lane(ln_from_west, Vector3.ZERO)] = true
	traffic_lanes.rng.state = ln_city_rng
	var ln_options: Array = Array(lanes.after(ln_from_west))
	var ln_picked_keys: Array = ln_picked.keys()
	ln_picked_keys.sort()
	check(ln_picked_keys == ln_options, "at a junction a car takes any of the lanes on, and never turns back for no reason (%d of %d taken in 300 goes)" % [ln_picked.size(), ln_options.size()])
	# Round in the road, from the lane at z = 3 onto the one at z = -3: out ahead and
	# round in a half circle, 3 m to its middle.
	var tr_round: PackedVector3Array = ln_tiny.turn_round(ln_ab, Vector3(20, 0, 4))
	var tr_half := 3.0 * sin(PI / 4.0)
	var tr_right: bool = tr_round.size() == 4 and tr_round[0].is_equal_approx(Vector3(20 + tr_half, 0, tr_half)) and tr_round[1].is_equal_approx(Vector3(23, 0, 0)) and tr_round[2].is_equal_approx(Vector3(20 + tr_half, 0, -tr_half)) and tr_round[3].is_equal_approx(Vector3(20, 0, -3))
	check(tr_right and ln_tiny.turn_round(ln_bc, Vector3(47, 0, 20)).is_empty() and ln_tiny.turn_round(ln_ab, Vector3(43, 0, 3)).is_empty() and ln_tiny.next_point(ln_ba, Vector3(20, 0, -3)) == 1 and ln_tiny.next_point(ln_ba, Vector3(7, 0, -3)) == 2
			and ln_tiny.point_at(ln_ab, 10.0) == Vector3(17, 0, 3) and ln_tiny.point_at(ln_ab, 99.0) == Vector3(43, 0, 3),
			"the way round in the road swings out ahead and comes back onto the lane the other way beside where it began, and the lane's next point from there is known; there is none where no lane leads back, nor at a lane's end (%s)" % [tr_round])
	# The shortest way somewhere. Lanes made by hand first: from the end of the lane in,
	# a spur to a dead end that ends nearer the target than the way round to it does.
	var sw: RefCounted = LanesScript.new()
	var sw_at: Array[Vector3] = [Vector3(-50, 0, 0), Vector3(0, 0, 0), Vector3(60, 0, 20), Vector3(0, 0, -60), Vector3(100, 0, -60), Vector3(100, 0, 0), Vector3(160, 0, 0)]
	var sw_j: Array = sw_at.map(func(at: Vector3) -> int: return sw.add_junction(at, LanesScript.CORNER))
	var sw_both := func(a: int, b: int) -> int:  # a lane each way, straight between two junctions
		var there: int = sw.add_lane(sw_j[a], sw_j[b], LanesScript.STREET, PackedVector3Array([sw_at[a], sw_at[b]]))
		sw.pair(there, sw.add_lane(sw_j[b], sw_j[a], LanesScript.STREET, PackedVector3Array([sw_at[b], sw_at[a]])))
		return there
	var sw_in: int = sw_both.call(0, 1)
	var sw_spur: int = sw_both.call(1, 2)
	var sw_round: int = sw_both.call(1, 3)
	var sw_far: int = sw_both.call(3, 4)
	var sw_last: int = sw_both.call(4, 5)
	var sw_one_way: int = sw.add_lane(sw_j[5], sw_j[6], LanesScript.STREET, PackedVector3Array([sw_at[5], sw_at[6]]))
	var sw_target := Vector3(95, 3, -10)  # 5 m beside the last lane, 50 m along it
	var sw_spur_length := Vector3(60, 0, 20).length()
	check(is_equal_approx(sw.lengths[sw_spur], sw_spur_length) and sw.lengths[sw_far] == 100.0 and sw.lengths.size() == 11 and sw.nearest_lane(sw_target) == sw_last and sw.along(sw_last, sw_target) == 50.0 and sw.along(sw.back(sw_last), sw_target) == 10.0,
			"the lanes know how long each of them is, which passes nearest a point, and how far along it that is (a spur of %.2f m; lane %d, %.0f m along)" % [sw.lengths[sw_spur], sw.nearest_lane(sw_target), sw.along(sw_last, sw_target)])
	var sw_way: int = sw.toward(sw_in, sw_target)
	var sw_metres: Array = [sw.metres_to(sw_in, Vector3(-40, 0, 0), sw_target), sw.metres_to(sw_spur, sw_at[1], sw_target), sw.metres_to(sw_one_way, Vector3(130, 0, 0), sw_target)]
	check(sw_way == sw_round and sw_at[2].distance_to(sw_target) < sw_at[3].distance_to(sw_target) and is_equal_approx(sw_metres[0], 250.0) and is_equal_approx(sw_metres[1], 2.0 * sw_spur_length + LanesScript.TURN_BACK + 210.0)
			and sw.toward(sw_spur, sw_target) == sw.back(sw_spur) and sw.toward(sw_one_way, sw_target) == -1 and sw_metres[2] == INF,
			"the way somewhere is the shortest along the lanes, not the lane that ends nearest: round by three lanes (%.0f m) and not up the dead end beside the target; out of a dead end the way is back; a lane nothing leaves leads nowhere (lane %d; %.1f m from the spur)" % [sw_metres[0], sw_way, sw_metres[1]])
	# (A lane added later is a way from then on: what was worked out before is dropped.)
	var sw_short: int = sw.add_lane(sw_j[1], sw_j[5], LanesScript.STREET, PackedVector3Array([sw_at[1], sw_at[5]]))
	var sw_shorter: float = sw.metres_to(sw_in, Vector3(-40, 0, 0), sw_target)
	check(sw.toward(sw_in, sw_target) == sw_short and is_equal_approx(sw_shorter, 40.0 + 100.0 + 10.0), "a lane added afterwards is taken into account: a short cut to the far end of the target's road makes the way %.0f m" % sw_shorter)
	# (A road that joins nothing: there is no way to it, and a car asked to go there is
	# still given a lane on, not taken off the road.)
	var sw_island: Array = [sw.add_junction(Vector3(300, 0, 300), LanesScript.TOWN), sw.add_junction(Vector3(400, 0, 300), LanesScript.TOWN)]
	sw.pair(sw.add_lane(sw_island[0], sw_island[1], LanesScript.ROAD, PackedVector3Array([Vector3(300, 0, 300), Vector3(400, 0, 300)])), sw.add_lane(sw_island[1], sw_island[0], LanesScript.ROAD, PackedVector3Array([Vector3(400, 0, 300), Vector3(300, 0, 300)])))
	var sw_nowhere: int = sw.toward(sw_in, Vector3(350, 0, 310))
	check(sw_nowhere == sw.leaving(sw_j[1])[0] and sw.metres_to(sw_in, Vector3(-40, 0, 0), Vector3(350, 0, 310)) == INF and sw.toward(sw_in, sw_target) == sw_short, "where no lane leads to the place asked about, the way is still a lane on (the first that leaves the junction: %d), and the lanes say there is no way (INF)" % sw_nowhere)
	# Two lanes said to be one road's two directions afterwards: the answer about a point
	# asked about before is not kept (beside the lane back, the car is there as well).
	var pc: RefCounted = LanesScript.new()
	var pc_j: Array = [pc.add_junction(Vector3(0, 0, 0), LanesScript.TOWN), pc.add_junction(Vector3(100, 0, 0), LanesScript.TOWN), pc.add_junction(Vector3(200, 0, 0), LanesScript.TOWN)]
	var pc_in: int = pc.add_lane(pc_j[0], pc_j[1], LanesScript.ROAD, PackedVector3Array([Vector3(0, 0, 0), Vector3(100, 0, 0)]))
	var pc_out: int = pc.add_lane(pc_j[1], pc_j[2], LanesScript.ROAD, PackedVector3Array([Vector3(100, 0, 0), Vector3(200, 0, 0)]))
	var pc_home: int = pc.add_lane(pc_j[2], pc_j[1], LanesScript.ROAD, PackedVector3Array([Vector3(200, 0, 4), Vector3(100, 0, 4)]))
	var pc_target := Vector3(170, 0, 5)
	var pc_apart: float = pc.metres_to(pc_in, Vector3.ZERO, pc_target)
	pc.pair(pc_out, pc_home)
	var pc_paired: float = pc.metres_to(pc_in, Vector3.ZERO, pc_target)
	check(pc_apart == 230.0 and pc_paired == 170.0 and pc.nearest_lane(pc_target) == pc_home,
			"two lanes paired afterwards are one road from then on: to a point beside the lane back it was %.0f m (to the end and back), and is %.0f m (beside it on the way out)" % [pc_apart, pc_paired])

	# Turning back is a way like any other, at 40 m more: round a block 60 m square, to a
	# point on the side behind the corner the car is at.
	var rg: RefCounted = LanesScript.new()
	var rg_at: Array[Vector3] = [Vector3(0, 0, 0), Vector3(60, 0, 0), Vector3(60, 0, 60), Vector3(0, 0, 60)]
	var rg_j: Array = rg_at.map(func(at: Vector3) -> int: return rg.add_junction(at, LanesScript.CORNER))
	var rg_lanes: Array = []
	for k in 4:
		var rg_next := (k + 1) % 4
		rg_lanes.append(rg.add_lane(rg_j[k], rg_j[rg_next], LanesScript.STREET, PackedVector3Array([rg_at[k], rg_at[rg_next]])))
		rg.pair(rg_lanes[k], rg.add_lane(rg_j[rg_next], rg_j[k], LanesScript.STREET, PackedVector3Array([rg_at[rg_next], rg_at[k]])))
	var rg_on: int = rg_lanes[0]
	var rg_back: int = rg.back(rg_on)
	var rg_ways: Array = [rg.toward(rg_on, Vector3(0, 0, 35)), rg.toward(rg_on, Vector3(0, 0, 45))]
	check(rg_ways == [rg_back, rg_lanes[1]] and LanesScript.TURN_BACK == 40.0,
			"a car turns back at a junction when that saves more than 40 m of driving (70 m: back; 30 m: on round the block) (%s)" % [rg_ways])
	var rg_mid := Vector3(30, 0, 0)
	var rg_far: Array = [rg.metres_to(rg_on, rg_mid, Vector3(0, 0, 20)), rg.metres_to(rg_back, rg_mid, Vector3(0, 0, 20)), rg.metres_to(rg_on, rg_mid, Vector3(10, 0, 0)), rg.metres_to(rg_back, rg_mid, Vector3(10, 0, 0)),
			rg.metres_to(rg_on, rg_mid, Vector3(40, 0, 0)), rg.metres_to(rg_on, rg_mid, Vector3(60, 0, 20))]
	check(rg_far == [150.0, 50.0, 120.0, 20.0, 10.0, 50.0],
			"from anywhere along a lane the lanes say how far it is driving on, and how far on the lane back: to a point round the corner behind, to one behind on the same road, to one ahead (%s m)" % [rg_far])
	# A long way. Past 32 km a single cannot hold a distance to the millimetre, so what
	# the lanes keep is doubles. Seven lanes one after another (each drawn beside the
	# last: only their lengths matter here), 9 km each and one of them a millimetre more.
	var lg: RefCounted = LanesScript.new()
	var lg_j: Array = range(8).map(func(k: int) -> int: return lg.add_junction(Vector3(0, 0, 10.0 * k), LanesScript.TOWN))
	for k in 7:
		lg.add_lane(lg_j[k], lg_j[k + 1], LanesScript.ROAD, PackedVector3Array([Vector3(0, 0, 10.0 * k), Vector3(9000.001 if k == 2 else 9000.0, 0, 10.0 * k)]))
	var lg_target := Vector3(4000, 0, 61)
	var lg_metres: float = lg.metres_to(0, Vector3(6000, 0, 0), lg_target)
	var lg_added: float = 3000.0 + 4000.0
	for k in range(1, 6):
		lg_added += lg.lengths[k]
	check(lg.nearest_lane(lg_target) == 6 and lg.lengths[2] > 9000.0009 and lg.lengths[2] < 9000.0011 and absf(lg_metres - lg_added) < 0.0001 and absf(lg_metres - 52000.001) < 0.0001,
			"a way 52 km long is right to a tenth of a millimetre (%.4f m; the lanes added up: %.4f m)" % [lg_metres, lg_added])

	# The way round in the road, in Bayport and where the region drives on the left, on a
	# street and on a road: out ahead of where it begins, back onto the other lane beside
	# it, and no wider than the two lanes are apart.
	var tr_wrong := 0
	var tr_widest := 0.0
	for tr_set: RefCounted in [lanes, ln_keeps_left]:
		for tr_lane: int in [tr_set.between(tr_set.corner(1, 1), tr_set.corner(2, 1)), tr_set.along_road(0, true), tr_set.along_road(0, false)]:
			var tr_half_way: float = tr_set.lengths[tr_lane] * 0.5
			var tr_from: Vector3 = tr_set.point_at(tr_lane, tr_half_way)
			var tr_ahead: Vector3 = (tr_set.point_at(tr_lane, tr_half_way + 1.0) - tr_from).normalized()
			var tr_way: PackedVector3Array = tr_set.turn_round(tr_lane, tr_from)
			var tr_other: int = tr_set.back(tr_lane)
			var tr_gap: float = _flat_distance(tr_from, tr_set.point_at(tr_other, tr_set.along(tr_other, tr_from)))
			tr_widest = maxf(tr_widest, tr_gap)
			if tr_way.size() != 4 or _off_lane(tr_set, tr_other, tr_way[3]) > 0.01 or _flat_distance(tr_way[3], tr_from) > tr_gap + 0.01 or (tr_way[1] - tr_from).dot(tr_ahead) < tr_gap * 0.45 or (tr_way[1] - tr_from).dot(tr_ahead) > tr_gap * 0.55:
				tr_wrong += 1
	check(tr_wrong == 0 and is_equal_approx(tr_widest, 5.6), "on Bayport's streets and roads, and on the left where the region drives on the left, the way round goes out ahead by half of what the lanes are apart and ends on the other lane (%d of 6 that do not; lanes up to %.1f m apart)" % [tr_wrong, tr_widest])
	# In Bayport, from the west into the middle junction: to somewhere east, north, a
	# block away to the north-west (round by the north, not back), and by the street it
	# has just driven along (back).
	var ln_cell: float = traffic_lanes.cell
	var ln_here: Vector3 = lanes.junctions[ln_mid]
	var ln_east: int = lanes.to[lanes.toward(ln_from_west, ln_here + Vector3(ln_cell * 4, 0, ln_cell * 0.2))]
	var ln_north: int = lanes.to[lanes.toward(ln_from_west, ln_here + Vector3(ln_cell * 0.2, 0, -ln_cell * 4))]
	var ln_beside: int = lanes.to[lanes.toward(ln_from_west, ln_here + Vector3(-ln_cell, 0, -ln_cell))]
	var ln_behind: int = lanes.toward(ln_from_west, ln_here + Vector3(-ln_cell * 1.4, 0, 0))
	check(ln_east == lanes.corner(2, 1) and ln_north == lanes.corner(1, 0) and ln_beside == lanes.corner(1, 0) and ln_behind == lanes.back(ln_from_west) and traffic_lanes.next_lane(ln_from_west, Vector3.ZERO, ln_here + Vector3(-ln_cell * 1.4, 0, 0)) == ln_behind,
			"a patrol car on a chase takes the shortest way to you, and turns back only when you are well behind it (to corners %d, %d, %d; back: lane %d)" % [ln_east, ln_north, ln_beside, ln_behind])
	# How far, lane by lane: half a lane on, then a lane and a half. And for any lane
	# someone asks the way to, the lanes hold a distance from the end of every lane that
	# is no more and no less than the best of what the lanes on from there make it.
	var ln_ahead: int = lanes.between(ln_mid, lanes.corner(2, 1))
	var ln_ahead_line: PackedVector3Array = lanes.lines[ln_ahead]
	var ln_round: int = lanes.between(lanes.corner(2, 1), lanes.corner(2, 2))
	var ln_from_end: Vector3 = lanes.lines[ln_from_west][1]
	var ln_metres: Array = [lanes.metres_to(ln_from_west, ln_from_end, ln_ahead_line[0].lerp(ln_ahead_line[1], 0.5)), lanes.metres_to(ln_from_west, ln_from_end, lanes.lines[ln_round][0].lerp(lanes.lines[ln_round][1], 0.5))]
	var ln_unsettled := 0
	var ln_wayless := 0
	for ln_goal in [ln_ahead, lanes.along_road(0, true), lanes.along_road(3, false)]:
		var ln_search: RefCounted = lanes._ends_to(ln_goal)
		var ln_ends := PackedFloat64Array()
		for lane in lanes.from.size():
			ln_ends.append(ln_search.from_end_of(lane))
		for lane in lanes.from.size():
			var ln_best := INF
			for next in lanes.leaving(lanes.to[lane]):
				var ln_turn: float = LanesScript.TURN_BACK if next == lanes.back(lane) else 0.0
				ln_best = minf(ln_best, ln_turn if next == ln_goal else ln_turn + lanes.lengths[next] + ln_ends[next])
			if ln_ends[lane] == INF:
				ln_wayless += 1
			elif absf(ln_ends[lane] - ln_best) > 0.01:
				ln_unsettled += 1
	var ln_lane_length: float = lanes.lengths[ln_ahead]
	check(is_equal_approx(ln_lane_length, ln_cell - 14.0) and is_equal_approx(ln_metres[0], ln_lane_length * 0.5) and is_equal_approx(ln_metres[1], ln_lane_length * 1.5) and ln_unsettled == 0 and ln_wayless == 0,
			"a street's lane is %.0f m long, and the way on is counted lane by lane (%.0f m to halfway along the next, %.0f m to halfway along the one after); from every lane there is a way to every lane asked about, the shortest (%d lanes with none, %d not the shortest)" % [ln_lane_length, ln_metres[0], ln_metres[1], ln_wayless, ln_unsettled])
	# On the roads: at a gate of the city a car leaves, or turns back if you could see it;
	# at a town it takes another road out, and comes back only from a dead end.
	var ln_to_gate := -1
	var ln_to_town := -1
	var ln_to_end := -1
	for lane in lanes.from.size():
		if lanes.kinds[lane] != LanesScript.ROAD:
			continue
		if lanes.places[lanes.to[lane]] == LanesScript.GATE:
			ln_to_gate = lane
		elif lanes.after(lane).size() >= 2:
			ln_to_town = lane
		elif lanes.after(lane).is_empty():
			ln_to_end = lane
	# (You stand at the far end of the road that runs to that gate.)
	player.global_position = lanes.lines[ln_to_gate][0] + Vector3(0, 1, 0)
	player.velocity = Vector3.ZERO
	var ln_you: Vector3 = highway._player_position()
	var ln_gate_gap: float = ln_you.distance_to(lanes.junctions[lanes.to[ln_to_gate]])
	var ln_road_rng: int = highway.rng.state
	# (The streets are made full, or given room, by what the region is taken to ask for.)
	var ln_asked: int = int(traffic_lanes.settings["count"])
	var ln_in_town: int = _in_the_streets(traffic_lanes)
	traffic_lanes.settings["count"] = ln_in_town
	var ln_full: bool = not traffic_lanes.room()
	var ln_leaves_world: int = highway.next_lane(ln_to_gate, ln_you + Vector3(121, 0, 0))
	var ln_turns_back: int = highway.next_lane(ln_to_gate, ln_you + Vector3(119, 0, 0))
	var ln_no_draw: bool = highway.rng.state == ln_road_rng
	traffic_lanes.settings["count"] = ln_in_town + 1
	var ln_room: bool = traffic_lanes.room()
	var ln_comes_in: int = highway.next_lane(ln_to_gate, ln_you + Vector3(121, 0, 0))
	traffic_lanes.settings["count"] = ln_asked
	var ln_out := {}
	for i in 300:
		ln_out[highway.next_lane(ln_to_town, ln_you)] = true
	var ln_out_keys: Array = ln_out.keys()
	ln_out_keys.sort()
	var ln_dead_end: int = highway.next_lane(ln_to_end, ln_you) if ln_to_end >= 0 else -2
	highway.rng.state = ln_road_rng
	check(ln_to_gate >= 0 and ln_room and lanes.kinds[ln_comes_in] == LanesScript.STREET and lanes.from[ln_comes_in] == lanes.to[ln_to_gate], "a car that reaches a gate of the city drives on into the streets while they have room for it (the lane it takes: %d)" % ln_comes_in)
	check(ln_full and ln_leaves_world == -1 and ln_turns_back == lanes.back(ln_to_gate) and ln_no_draw, "with the streets full it leaves the roads when you are more than 120 m off, and turns back when you are nearer (%d, %d)" % [ln_leaves_world, ln_turns_back])
	check(ln_to_town >= 0 and ln_out_keys == Array(lanes.after(ln_to_town)) and (ln_to_end < 0 or ln_dead_end == lanes.back(ln_to_end)), "at a town a car takes any other road out, and at the end of a road with no other it comes back (%d of %d roads taken in 300 goes; a dead end: %s)" % [ln_out.size(), lanes.after(ln_to_town).size(), "yes" if ln_to_end >= 0 else "none on this island"])
	# A street that ends, with no lane back (none in Bayport: the lanes made by hand above):
	# its traffic has no lane for the car, and the car is taken off the road.
	traffic_lanes.lanes = ln_tiny
	var ln_no_way: int = traffic_lanes.next_lane(ln_bc, Vector3.ZERO)
	var ln_only_back: int = traffic_lanes.next_lane(ln_ba, Vector3.ZERO)
	var ln_stuck: Node3D = load("res://core/traffic_car.gd").new()
	ln_stuck.setup(traffic_lanes, "base.hatchback", Content.vehicles["base.hatchback"], ln_bc, 1, Vector3(47, 0, 7), 9.0)
	traffic_lanes.add_child(ln_stuck)
	ln_stuck.set_physics_process(false)  # (after it is in the tree: entering turns it on)
	ln_stuck._plan_next()
	traffic_lanes.lanes = lanes
	traffic_lanes.rng.state = ln_city_rng
	ln_stuck.remove_from_group("interactable")
	check(ln_no_way == -1 and ln_only_back == ln_ab and ln_stuck.is_queued_for_deletion() and not ln_stuck.is_in_group("traffic"), "where a street ends a car comes back the way it came, and where there is no lane back it is taken off the road")
	# A gate two roads reach (Bayport has none): from one road onto the other is a turn as
	# at a town, and only between a road and the street is there none. A car there takes
	# the other road or the street in, and with the streets full the other road.
	var fk: RefCounted = LanesScript.new()
	var fk_corner: int = fk.add_junction(Vector3(0, 0, 0), LanesScript.CORNER)
	var fk_gate: int = fk.add_junction(Vector3(-46, 0, 0), LanesScript.GATE)
	var fk_north: int = fk.add_junction(Vector3(-200, 0, -80), LanesScript.TOWN)
	var fk_south: int = fk.add_junction(Vector3(-200, 0, 80), LanesScript.TOWN)
	var fk_from_north: int = fk.add_lane(fk_north, fk_gate, LanesScript.ROAD, PackedVector3Array([Vector3(-198, 0, -78), Vector3(-54, 0, 2.25), Vector3(-46, 0, 2.25)]))
	var fk_to_north: int = fk.add_lane(fk_gate, fk_north, LanesScript.ROAD, PackedVector3Array([Vector3(-46, 0, -2.25), Vector3(-54, 0, -2.25), Vector3(-198, 0, -82)]))
	fk.pair(fk_from_north, fk_to_north)
	var fk_to_south: int = fk.add_lane(fk_gate, fk_south, LanesScript.ROAD, PackedVector3Array([Vector3(-46, 0, -2.25), Vector3(-54, 0, -2.25), Vector3(-202, 0, 78)]))
	var fk_from_south: int = fk.add_lane(fk_south, fk_gate, LanesScript.ROAD, PackedVector3Array([Vector3(-198, 0, 82), Vector3(-54, 0, 2.25), Vector3(-46, 0, 2.25)]))
	fk.pair(fk_to_south, fk_from_south)
	var fk_out: int = fk.add_lane(fk_corner, fk_gate, LanesScript.STREET, PackedVector3Array([Vector3(-7, 0, -2.8), Vector3(-46, 0, -2.8)]))
	var fk_in: int = fk.add_lane(fk_gate, fk_corner, LanesScript.STREET, PackedVector3Array([Vector3(-46, 0, 2.8), Vector3(-7, 0, 2.8)]))
	fk.pair(fk_out, fk_in)
	var fk_turns: bool = fk.turn(fk_from_north, fk_to_south) == PackedVector3Array([fk.lines[fk_to_south][0]]) and fk.turn(fk_from_north, fk_to_north) == PackedVector3Array([fk.lines[fk_to_north][0]])
	var fk_runs_on: bool = fk.turn(fk_from_north, fk_in).is_empty() and fk.turn(fk_out, fk_to_south).is_empty()
	var fk_rng: int = highway.rng.state
	var fk_asked: int = int(traffic_lanes.settings["count"])
	var fk_here: int = _in_the_streets(traffic_lanes)
	highway.lanes = fk
	var fk_with_room := {}
	var fk_full := {}
	for i in 200:
		traffic_lanes.settings["count"] = fk_here + 1
		fk_with_room[highway.next_lane(fk_from_north, Vector3(-50, 0, 2))] = true
		traffic_lanes.settings["count"] = fk_here
		fk_full[highway.next_lane(fk_from_north, Vector3(-50, 0, 2))] = true
	highway.lanes = lanes
	highway.rng.state = fk_rng
	traffic_lanes.settings["count"] = fk_asked
	var fk_with_room_keys: Array = fk_with_room.keys()
	fk_with_room_keys.sort()
	check(fk_turns and fk_runs_on and fk_with_room_keys == [fk_to_south, fk_in] and fk_full.keys() == [fk_to_south],
			"at a gate two roads reach, from one road onto the other is a turn and onto the street is none; a car takes either, and with the streets full the other road (%s, %s)" % [fk_with_room_keys, fk_full.keys()])
	# What a car plans: the end of its lane, the turn, the lane after.
	var ln_car: Node3D = load("res://core/traffic_car.gd").new()
	ln_car.setup(traffic_lanes, "base.hatchback", Content.vehicles["base.hatchback"], ln_from_west, 1, lanes.lines[ln_from_west][0], 9.0)
	traffic_lanes.add_child(ln_car)
	ln_car.set_physics_process(false)  # (after it is in the tree: entering turns it on)
	var ln_first: Array = ln_car._waypoints.duplicate()
	ln_car._plan_next()
	traffic_lanes.rng.state = ln_city_rng
	var ln_next: int = ln_car._lane
	var ln_planned: Array = ln_car._waypoints.duplicate()
	var ln_flags: Array = ln_car._turning.duplicate()
	var ln_car_on: Array = ln_car._lane_of.duplicate()
	ln_car.remove_from_group("traffic")
	ln_car.remove_from_group("interactable")
	ln_car.queue_free()
	check(ln_first == [lanes.lines[ln_from_west][1]] and ln_options.has(ln_next) and ln_planned.size() == 8 and ln_planned.slice(1, 7) == Array(lanes.turn(ln_from_west, ln_next)) and ln_planned[7] == lanes.lines[ln_next][1] and ln_flags == [false, true, true, true, true, true, true, false]
			and ln_car_on == [ln_from_west, ln_next, ln_next, ln_next, ln_next, ln_next, ln_next, ln_next],
			"a car plans to the end of its lane, then the turn onto the lane its traffic picks and that lane to its end, each point with the lane it is on (the turn's: the lane turned onto) (%d points)" % ln_planned.size())
	var ln_far_car: Node3D = load("res://core/traffic_car.gd").new()
	var ln_town_line: PackedVector3Array = lanes.lines[ln_to_town]
	ln_far_car.setup(highway, "base.hatchback", Content.vehicles["base.hatchback"], ln_to_town, ln_town_line.size() - 2, ln_town_line[ln_town_line.size() - 3], 15.0)
	highway.add_child(ln_far_car)
	ln_far_car.set_physics_process(false)  # (after it is in the tree: entering turns it on)
	ln_far_car._plan_next()
	var ln_far_next: int = ln_far_car._lane
	var ln_far_planned: Array = ln_far_car._waypoints.duplicate()
	var ln_far_flags: Array = ln_far_car._turning.duplicate()
	var ln_far_on: Array = ln_far_car._lane_of.duplicate()
	# (At the last point of its road, the turn next: where a car in the streets looks at the light.)
	ln_far_car._waypoints.pop_front()
	ln_far_car._turning.pop_front()
	ln_far_car._lane_of.pop_front()
	var ln_far_light: Variant = ln_far_car._red_light_ahead(8.0)
	# And one whose road runs into the city, with you nowhere near: it is taken off the road.
	var ln_gate_car: Node3D = load("res://core/traffic_car.gd").new()
	var ln_gate_line: PackedVector3Array = lanes.lines[ln_to_gate]
	ln_gate_car.setup(highway, "base.hatchback", Content.vehicles["base.hatchback"], ln_to_gate, ln_gate_line.size() - 1, ln_gate_line[ln_gate_line.size() - 2], 15.0)
	highway.add_child(ln_gate_car)
	ln_gate_car.set_physics_process(false)  # (after it is in the tree: entering turns it on)
	traffic_lanes.settings["count"] = _in_the_streets(traffic_lanes)  # the streets are full
	ln_gate_car._plan_next()
	traffic_lanes.settings["count"] = ln_asked
	var ln_gate_left: bool = ln_gate_car.is_queued_for_deletion() and not ln_gate_car.is_in_group("highway_traffic") and ln_gate_car._waypoints.size() == 1
	highway.rng.state = ln_road_rng
	ln_far_car.remove_from_group("highway_traffic")
	ln_far_car.remove_from_group("interactable")
	ln_far_car.queue_free()
	ln_gate_car.remove_from_group("interactable")
	var ln_far_line: PackedVector3Array = lanes.lines[ln_far_next]
	check(lanes.after(ln_to_town).has(ln_far_next) and ln_far_planned.size() == 9 and ln_far_planned.slice(0, 2) == Array(ln_town_line.slice(ln_town_line.size() - 2)) and ln_far_planned.slice(2) == Array(ln_far_line.slice(0, 7)) and ln_far_flags == [false, false, true, false, false, false, false, false, false]
			and ln_far_on == [ln_to_town, ln_to_town, ln_far_next, ln_far_next, ln_far_next, ln_far_next, ln_far_next, ln_far_next, ln_far_next],
			"a car on the roads plans a few points of its lane at a time, and at a town eases onto the first point of the road it takes next (%d points)" % ln_far_planned.size())
	check(is_same(ln_far_light, false), "where its road ends at a town a car looks for no light: the lights are at the corners of the streets (%s)" % [ln_far_light])
	check(ln_gate_left and ln_gate_gap > 200.0, "and one that reaches a city with no room for it, with you out of sight, is taken off the road (you are %.0f m from the gate)" % ln_gate_gap)
	# A signal pole for every street lane, on the right of where it stops.
	var ln_poles: Array[Vector3] = []
	for shape in traffic_lanes.get_child(0).get_children():
		ln_poles.append(shape.position)
	var ln_unlit := 0
	for lane in lanes.from.size():
		if lanes.kinds[lane] != LanesScript.STREET or lanes.places[lanes.to[lane]] != LanesScript.CORNER:
			continue
		var ln_line: PackedVector3Array = lanes.lines[lane]
		var ln_dir := (ln_line[1] - ln_line[0]).normalized()
		var ln_stand: Vector3 = ln_line[1] + ln_dir * 0.2 + ln_dir.cross(Vector3.UP) * 4.0
		if not ln_poles.any(func(pole: Vector3) -> bool: return _flat_distance(pole, ln_stand) < 0.05):
			ln_unlit += 1
	check(ln_unlit == 0 and ln_poles.size() == 48 + ln_linked, "every street lane that ends at a corner stops at a signal pole 4 m to its right, the street in from a gate too, and there is none at a gate (%d poles, %d lanes without)" % [ln_poles.size(), ln_unlit])

	print("== Through the gates ==")
	# Where a road reaches a gate of the city, the street runs out from the nearest corner
	# to meet it, a lane each way; a gate no road reaches has none.
	var gt_out := -1
	var gt_ways_out := 0
	for lane in lanes.from.size():
		if lanes.leads_out(lane):
			gt_out = lane
			gt_ways_out += 1
	var gt_in: int = lanes.back(gt_out)
	var gt_gate: int = lanes.to[gt_out]
	var gt_corner: int = lanes.from[gt_out]
	var gt_from_gate: int = lanes.back(ln_to_gate)
	var gt_at_gate: Vector3 = lanes.junctions[gt_gate]
	var gt_at_corner: Vector3 = lanes.junctions[gt_corner]
	var gt_dir := (gt_at_gate - gt_at_corner).normalized()  # out of town
	var gt_right := gt_dir.cross(Vector3.UP)  # the right of a car driving out
	var gt_same := func(line: PackedVector3Array, a: Vector3, b: Vector3) -> bool: return line.size() == 2 and line[0].is_equal_approx(a) and line[1].is_equal_approx(b)
	var gt_unroaded := 0
	for lane in lanes.from.size():
		var gt_ends: Array = [lanes.from[lane], lanes.to[lane]]
		for junction in gt_ends:
			if lanes.places[junction] == LanesScript.GATE and junction != gt_gate:
				gt_unroaded += 1
	var gt_left_out := -1
	for lane in ln_keeps_left.from.size():
		if ln_keeps_left.leads_out(lane):
			gt_left_out = lane
	check(gt_ways_out == 1 and gt_corner == lanes.corner(0, 2) and lanes.to[ln_to_gate] == gt_gate and gt_unroaded == 0
			and lanes.kinds[gt_in] == LanesScript.STREET and lanes.from[gt_in] == gt_gate and lanes.to[gt_in] == gt_corner and not lanes.leads_out(gt_in) and not lanes.leads_out(ln_to_gate)
			and gt_same.call(lanes.lines[gt_out], gt_at_corner + gt_dir * 7.0 + gt_right * 2.8, gt_at_gate + gt_right * 2.8)
			and gt_same.call(lanes.lines[gt_in], gt_at_gate - gt_right * 2.8, gt_at_corner + gt_dir * 7.0 - gt_right * 2.8),
			"a street runs from the corner nearest a road's gate out to the gate, a lane each way on its right, from 7 m short of the corner to the gate itself; a gate no road reaches has none (%d ways out, from corner %d; %d lanes at other gates)" % [gt_ways_out, gt_corner, gt_unroaded])
	check(gt_left_out >= 0 and gt_same.call(ln_keeps_left.lines[gt_left_out], gt_at_corner + gt_dir * 7.0 - gt_right * 2.8, gt_at_gate - gt_right * 2.8)
			and gt_same.call(ln_keeps_left.lines[ln_keeps_left.back(gt_left_out)], gt_at_gate + gt_right * 2.8, gt_at_corner + gt_dir * 7.0 + gt_right * 2.8),
			"on its left where the region drives on the left")
	# What leads on to what: the road into the street in, the street out onto the road, the
	# street in onto any street of its corner, and the way out last of what leaves the corner.
	var gt_arrive: int = lanes.between(lanes.corner(1, 2), gt_corner)
	var gt_corner_ways: PackedInt32Array = lanes.leaving(gt_corner)
	var gt_stays: Array = Array(lanes.after(gt_arrive)).filter(func(l: int) -> bool: return l != gt_out)
	check(lanes.after(ln_to_gate) == PackedInt32Array([gt_in]) and lanes.after(gt_out) == PackedInt32Array([gt_from_gate]) and gt_corner_ways.size() == 4 and gt_corner_ways[3] == gt_out
			and lanes.after(gt_in) == gt_corner_ways.slice(0, 3) and Array(lanes.after(gt_arrive)) == gt_stays + [gt_out] and gt_stays.size() == 2,
			"the road leads into the street in and the street out onto the road; at the corner the way out comes last of the lanes on (%s after the street in, %s arriving from the east)" % [lanes.after(gt_in), lanes.after(gt_arrive)])
	# Nothing is crossed at a gate: no turn, and the step sideways from the one lane to the
	# other (they run 2.25 and 2.8 m from the middle) is spread over the next stretch.
	var gt_road_line: PackedVector3Array = lanes.lines[ln_to_gate]
	var gt_onto_road: Vector3 = lanes.lines[gt_from_gate][1] - lanes.lines[gt_out][1]
	var gt_onto_street: Vector3 = lanes.lines[gt_in][1] - gt_road_line[gt_road_line.size() - 1]
	var gt_kinks := [rad_to_deg(gt_onto_road.angle_to(gt_dir)), rad_to_deg(gt_onto_street.angle_to(-gt_dir))]
	check(lanes.turn(gt_out, gt_from_gate).is_empty() and lanes.turn(ln_to_gate, gt_in).is_empty() and gt_kinks[0] < 5.0 and gt_kinks[1] < 2.0 and gt_onto_road.length() > 8.0 and lanes.turn(gt_arrive, gt_out).size() == 6,
			"through the gate a car drives straight from the one lane onto the other, bending %.1f° going out and %.1f° coming in" % [gt_kinks[0], gt_kinks[1]])
	# The streets hold what the region asks for, and never more. The way out is taken only
	# when they are full, and then it is the only way; a patrol car never takes it. (They
	# are made full, or a car short, by what the region is taken to ask for.)
	var gt_rng: int = traffic_lanes.rng.state
	var gt_asked: int = int(traffic_lanes.settings["count"])
	var gt_counts := [traffic_lanes.staying_cars(), traffic_lanes.leaving_cars()]
	var gt_all: int = gt_counts[0] + gt_counts[1]
	traffic_lanes.settings["count"] = gt_counts[0] + 1
	var gt_kept := {}
	for i in 300:
		gt_kept[traffic_lanes.next_lane(gt_arrive, Vector3.ZERO)] = true
	var gt_no_start: bool = not Array(traffic_lanes.starts(gt_corner)).has(gt_out) and traffic_lanes.starts(gt_corner).size() == 3
	traffic_lanes.settings["count"] = gt_counts[0]
	var gt_sent := {}
	var gt_patrol := {}
	for i in 100:
		gt_sent[traffic_lanes.next_lane(gt_arrive, Vector3.ZERO)] = true
		gt_patrol[traffic_lanes.next_lane(gt_arrive, Vector3.ZERO, Vector3.INF, true)] = true
	var gt_chase: int = traffic_lanes.next_lane(gt_arrive, Vector3.ZERO, gt_at_gate + gt_dir * 300.0, true)
	traffic_lanes.settings["count"] = gt_all + 1
	var gt_room_for_one: bool = traffic_lanes.room()
	traffic_lanes.settings["count"] = gt_all
	var gt_no_more: bool = not traffic_lanes.room()
	# Who is counted. A patrol car is not (it is there on top of what the region asks for).
	# A car that has taken the way out is not staying any more, so no second car follows
	# it out; but its place is not free until it is through the gate.
	var gt_as_any: Array = gt_counts
	var gt_patrols: Array = traffic_lanes.patrol_cars()
	if not gt_patrols.is_empty():
		gt_patrols[0].police = false
		gt_as_any = [traffic_lanes.staying_cars(), traffic_lanes.leaving_cars()]
		gt_patrols[0].police = true
	var gt_on_its_way: Array = gt_counts
	var gt_place_kept := false
	var gt_followed := {}
	for car in traffic_lanes.cars():
		if not car.police and lanes.kinds[car._lane] == LanesScript.STREET and not lanes.leads_out(car._lane):
			var gt_was_on: int = car._lane
			car._lane = gt_out
			gt_on_its_way = [traffic_lanes.staying_cars(), traffic_lanes.leaving_cars()]
			gt_place_kept = not traffic_lanes.room()
			for i in 100:
				gt_followed[traffic_lanes.next_lane(gt_arrive, Vector3.ZERO)] = true
			car._lane = gt_was_on
			break
	# A car too few is the gate's to make up; two too few and the streets put a new car
	# down. Where there is no way out of town, one too few is already theirs to make up.
	var gt_theirs: Array = traffic_lanes.cars()
	var gt_clock: float = traffic_lanes.signal_time
	traffic_lanes.settings["count"] = gt_all + 1
	traffic_lanes._respawn_timer = 0.0
	traffic_lanes._process(0.1)
	var gt_one_short: int = traffic_lanes.cars().size() - gt_theirs.size()
	traffic_lanes.settings["count"] = gt_all + 2
	traffic_lanes._respawn_timer = 0.0
	traffic_lanes._process(0.1)
	var gt_two_short: int = traffic_lanes.cars().size() - gt_theirs.size()
	for car in traffic_lanes.cars():
		if not gt_theirs.has(car):
			car.remove_from_group("interactable")
			traffic_lanes.retire(car)
	traffic_lanes.lanes = ln_tiny
	var gt_spare_no_gate: int = traffic_lanes.spare()
	traffic_lanes.lanes = lanes
	traffic_lanes.signal_time = gt_clock
	traffic_lanes.settings["count"] = gt_asked
	traffic_lanes.rng.state = gt_rng
	var gt_kept_keys: Array = gt_kept.keys()
	gt_kept_keys.sort()
	var gt_patrol_keys: Array = gt_patrol.keys()
	gt_patrol_keys.sort()
	gt_stays.sort()
	check(gt_kept_keys == gt_stays and gt_no_start, "with a car fewer in the streets than the region asks for, none takes the way out, and no new car is put on it (%d lanes taken in 300 goes)" % gt_kept.size())
	check(gt_sent.keys() == [gt_out] and gt_patrol_keys == gt_stays and gt_chase == gt_out, "with the streets full, the next car to reach the way out takes it; a patrol car on patrol does not, and one chasing you beyond the gate does (%s; a patrol car: %s, %d)" % [gt_sent.keys(), gt_patrol_keys, gt_chase])
	check(gt_room_for_one and gt_no_more, "a car is let in from the roads only while the streets hold fewer than the region asks for")
	check(gt_as_any == [gt_counts[0] + 1, gt_counts[1]] and gt_on_its_way == [gt_counts[0] - 1, gt_counts[1] + 1] and gt_place_kept and not gt_followed.has(gt_out) and not gt_followed.is_empty(),
			"a patrol car is not counted; a car that has taken the way out is not staying, so no second car follows it out, and its place is not free until it is through the gate (%s staying and leaving; %s with a patrol car as any other, %s with a car on its way out)" % [gt_counts, gt_as_any, gt_on_its_way])
	check(gt_one_short == 0 and gt_two_short == 1 and traffic_lanes.spare() == 1 and gt_spare_no_gate == 0,
			"one car short is left for the gate to make up, two short and the streets put a new car down; with no way out of town, one short already (%d and %d new cars)" % [gt_one_short, gt_two_short])
	# A car driven through, by hand: no other car near the gate to look out for (they are
	# taken out of the group that is looked out for, and put back after), you far up the
	# road, and the lights red for the street out.
	var gt_aside: Array = []
	for car in get_tree().get_nodes_in_group("on_wheels"):
		if car.global_position.distance_to(gt_at_gate) < 150.0:
			car.remove_from_group("on_wheels")
			gt_aside.append(car)
	var gt_def: Dictionary = Content.vehicles["base.hatchback"]
	var gt_car_script: GDScript = load("res://core/traffic_car.gd")
	var gt_signal: float = traffic_lanes.signal_time
	var gt_red := 1.0 if absf(gt_dir.x) > 0.5 else 14.0
	var gt_green := 14.0 if absf(gt_dir.x) > 0.5 else 1.0
	var gt_road_rng: int = highway.rng.state
	var gt_city_speeds: Array = traffic_lanes.settings["speed"]
	traffic_lanes.signal_time = gt_red
	traffic_lanes.settings["count"] = _in_the_streets(traffic_lanes) + 1  # room for one
	# In: from the road onto the street in.
	var gt_before: int = traffic_lanes.staying_cars()
	var gt_comer: Node3D = gt_car_script.new()
	gt_comer.setup(highway, "base.hatchback", gt_def, ln_to_gate, gt_road_line.size() - 3, gt_road_line[gt_road_line.size() - 4], 15.0)
	highway.add_child(gt_comer)
	gt_comer.set_physics_process(false)  # (after it is in the tree: entering turns it on)
	var gt_on_the_road: bool = gt_comer.traffic == highway and gt_comer._on_road and gt_comer.is_in_group("highway_traffic") and not gt_comer.is_in_group("traffic") and gt_comer.is_in_group("on_wheels")
	var gt_counted := -99  # what the streets hold once it has planned its way in, still on the road
	var gt_roads_said := 0  # the roads' dice once they have sent it in
	var gt_replaced := 0
	var gt_came_in := []
	var gt_waited := -1.0
	for i in 1500:
		Nearby._forget()
		gt_comer._physics_process(1.0 / 60.0)
		if gt_counted == -99 and gt_comer._lane == gt_in and gt_comer.traffic == highway:
			gt_counted = traffic_lanes.staying_cars()
			gt_roads_said = highway.rng.state
			# One car short with the one coming, two without: the streets put no new car down.
			var gt_mine: Array = traffic_lanes.cars()
			traffic_lanes.settings["count"] += 1
			traffic_lanes._respawn_timer = 0.0
			traffic_lanes._process(0.1)
			traffic_lanes.signal_time = gt_red
			traffic_lanes.settings["count"] -= 1
			for car in traffic_lanes.cars():
				if not gt_mine.has(car):
					gt_replaced += 1
					car.remove_from_group("interactable")
					traffic_lanes.retire(car)
		if gt_came_in.is_empty() and gt_comer._under == gt_in:
			gt_came_in = [gt_comer.traffic == traffic_lanes, gt_comer.is_in_group("traffic"), not gt_comer.is_in_group("highway_traffic"), gt_comer.is_in_group("on_wheels"),
					gt_comer.cruise >= float(gt_city_speeds[0]) and gt_comer.cruise <= float(gt_city_speeds[1]), not gt_comer._on_road, gt_comer.global_position.y == 0.0 and gt_comer.rotation.x == 0.0,
					_flat_distance(gt_comer.global_position, gt_road_line[gt_road_line.size() - 1]) < 1.0, traffic_lanes.staying_cars() == gt_before + 1]
			gt_comer.runs_reds = false  # (one driver in twenty would not stop: this one does)
		if not gt_came_in.is_empty() and gt_comer.speed < 0.01:
			gt_waited = _flat_distance(gt_comer.global_position, lanes.lines[gt_in][1]) - gt_comer.stops_short()
			break
	var gt_waits_on: bool = gt_comer._under == gt_in
	traffic_lanes.signal_time = gt_green
	for i in 900:
		Nearby._forget()
		gt_comer._physics_process(1.0 / 60.0)
		if gt_comer._under != gt_in:
			break
	var gt_drove_on: bool = lanes.from[gt_comer._under] == gt_corner and gt_comer._under != gt_out and lanes.kinds[gt_comer._under] == LanesScript.STREET and gt_comer.global_position.y == 0.0
	var gt_streets_say: bool = highway.rng.state == gt_roads_said
	gt_comer.remove_from_group("interactable")
	traffic_lanes.retire(gt_comer)
	check(gt_on_the_road and gt_counted == gt_before + 1 and gt_came_in == [true, true, true, true, true, true, true, true, true],
			"a car that drives in at the gate is the streets' car from the gate on: theirs to count (and counted from when it plans its way in), at a speed of theirs, level on the street (%s; counted %d for %d)" % [gt_came_in, gt_counted, gt_before + 1])
	check(gt_waits_on and absf(gt_waited) < 1.0 and gt_drove_on, "it stops for the red light at the first corner, and drives on into the streets on green (stopped %.1f m short of the line)" % gt_waited)
	check(gt_streets_say, "where it goes from the street in is the streets' to say, though it is asked while the car is still on the road: the roads throw no dice for it")
	check(gt_replaced == 0, "and a car on its way in is counted before it arrives: the streets put down no new car in its place (%d)" % gt_replaced)
	# Out: from the street out onto the road, with the light at the corner behind it red.
	traffic_lanes.signal_time = gt_red
	var gt_goer: Node3D = gt_car_script.new()
	gt_goer.setup(traffic_lanes, "base.hatchback", gt_def, gt_out, 1, lanes.lines[gt_out][0], 9.0)
	traffic_lanes.add_child(gt_goer)
	gt_goer.set_physics_process(false)
	gt_goer.speed = 9.0
	var gt_slowest := 99.0
	for i in 900:
		Nearby._forget()
		gt_goer._physics_process(1.0 / 60.0)
		gt_slowest = minf(gt_slowest, gt_goer.speed)
		if gt_goer._under == gt_from_gate:
			break
	var gt_went_out := [gt_goer.traffic == highway, gt_goer.is_in_group("highway_traffic"), not gt_goer.is_in_group("traffic"), gt_goer.is_in_group("on_wheels"),
			gt_goer.cruise >= highway.speed.x and gt_goer.cruise <= highway.speed.y, gt_goer._on_road, _flat_distance(gt_goer.global_position, lanes.lines[gt_out][1]) < 1.0]
	var gt_off_road := 0.0
	for i in 240:
		Nearby._forget()
		gt_goer._physics_process(1.0 / 60.0)
		gt_off_road = maxf(gt_off_road, absf(gt_goer.global_position.y - net.road_height(gt_goer.global_position.x, gt_goer.global_position.z)))
	var gt_gone: float = _flat_distance(gt_goer.global_position, gt_at_gate)
	gt_goer.remove_from_group("interactable")
	highway.retire(gt_goer)
	check(gt_went_out == [true, true, true, true, true, true, true] and gt_slowest > 7.0 and gt_off_road < 0.05 and gt_gone > 30.0,
			"a car that drives out at the gate is the roads' car from the gate on, at a speed of theirs and on the road's surface; nothing stops it at the gate (%s; slowest %.1f m/s, %.0f m up the road 4 s later, %.2f m off its surface at most)" % [gt_went_out, gt_slowest, gt_gone, gt_off_road])
	# Each sees the other across the gate: a car of the streets behind one of the roads, and
	# a car of the roads behind one of the streets.
	var gt_parked: Node3D = gt_car_script.new()
	gt_parked.setup(highway, "base.hatchback", gt_def, gt_from_gate, 2, lanes.lines[gt_from_gate][1], 15.0)
	highway.add_child(gt_parked)
	gt_parked.set_physics_process(false)
	var gt_behind: Node3D = gt_car_script.new()
	gt_behind.setup(traffic_lanes, "base.hatchback", gt_def, gt_out, 1, lanes.lines[gt_out][1] - gt_dir * 4.0, 9.0)
	traffic_lanes.add_child(gt_behind)
	gt_behind.set_physics_process(false)
	gt_behind.speed = 9.0
	Nearby._forget()
	var gt_sees_out: bool = gt_behind._blocked()
	gt_parked.remove_from_group("interactable")
	highway.retire(gt_parked)
	Nearby._forget()
	var gt_clear_out: bool = not gt_behind._blocked()
	gt_behind.remove_from_group("interactable")
	traffic_lanes.retire(gt_behind)
	var gt_parked_in: Node3D = gt_car_script.new()
	gt_parked_in.setup(traffic_lanes, "base.hatchback", gt_def, gt_in, 1, lanes.lines[gt_in][0] - gt_dir * 8.0, 9.0)
	traffic_lanes.add_child(gt_parked_in)
	gt_parked_in.set_physics_process(false)
	var gt_no_place: bool = not highway._clear(gt_at_gate)  # (no new car of the roads is put down on one of the streets')
	var gt_behind_in: Node3D = gt_car_script.new()
	gt_behind_in.setup(highway, "base.hatchback", gt_def, ln_to_gate, gt_road_line.size() - 1, gt_road_line[gt_road_line.size() - 2], 15.0)
	highway.add_child(gt_behind_in)
	gt_behind_in.set_physics_process(false)
	gt_behind_in.speed = 15.0
	Nearby._forget()
	var gt_sees_in: bool = gt_behind_in._blocked()
	gt_parked_in.remove_from_group("interactable")
	traffic_lanes.retire(gt_parked_in)
	Nearby._forget()
	var gt_clear_in: bool = not gt_behind_in._blocked()
	# Bayport's road comes to its gate level. One that came down a slope would hand over a
	# car nose down and off the ground, and nothing in the streets would put it right.
	gt_behind_in._under = gt_in
	gt_behind_in.global_position.y = 0.4
	gt_behind_in.rotation.x = 0.1
	traffic_lanes.take_over(gt_behind_in)
	var gt_level: bool = gt_behind_in.global_position.y == 0.0 and gt_behind_in.rotation.x == 0.0
	gt_behind_in.remove_from_group("interactable")
	traffic_lanes.retire(gt_behind_in)
	var gt_place: bool = highway._clear(gt_at_gate)
	check(gt_sees_out and gt_clear_out and gt_sees_in and gt_clear_in, "a car brakes for the car ahead of it across the gate, whichever traffic each belongs to (going out %s, coming in %s)" % [gt_sees_out, gt_sees_in])
	check(gt_no_place and gt_place, "and the roads put no new car down within 30 m of one of the streets' (%s with one at the gate, %s with none)" % [not gt_no_place, gt_place])
	check(gt_level, "a car that comes in off a slope is put level on the street as the streets take it over")
	# Turned away: the streets full and you by the gate. The car turns round at the gate
	# and drives back up the road, the roads' car all the way.
	traffic_lanes.settings["count"] = _in_the_streets(traffic_lanes)
	var gt_you: Vector3 = player.global_position
	player.global_position = gt_at_gate + gt_right * 14.0 + Vector3(0, 1, 0)
	var gt_turner: Node3D = gt_car_script.new()
	gt_turner.setup(highway, "base.hatchback", gt_def, ln_to_gate, gt_road_line.size() - 3, gt_road_line[gt_road_line.size() - 4], 15.0)
	highway.add_child(gt_turner)
	gt_turner.set_physics_process(false)
	gt_turner.speed = 12.0
	var gt_turned := false
	var gt_strayed := 0
	var gt_turn_speed := 99.0
	for i in 1500:
		Nearby._forget()
		gt_turner._physics_process(1.0 / 60.0)
		if gt_turner.is_queued_for_deletion():
			break
		if gt_turner.traffic != highway or lanes.kinds[gt_turner._under] != LanesScript.ROAD or not gt_turner.is_in_group("highway_traffic"):
			gt_strayed += 1
		gt_turn_speed = minf(gt_turn_speed, gt_turner.speed)
		if gt_turner._under == gt_from_gate and _flat_distance(gt_turner.global_position, gt_at_gate) > 25.0:
			gt_turned = true
			break
	var gt_turner_side: float = (gt_turner.global_position - gt_at_gate).dot(gt_right)
	var gt_turner_out: float = (gt_turner.global_position - gt_at_gate).dot(gt_dir)
	var gt_still_there: bool = not gt_turner.is_queued_for_deletion()
	gt_turner.remove_from_group("interactable")
	highway.retire(gt_turner)
	player.global_position = gt_you
	check(gt_turned and gt_still_there and gt_strayed == 0 and gt_turn_speed < 6.0 and gt_turner_side > 0.8 and gt_turner_out > 20.0,
			"with the streets full and you at the gate, a car turns round there and drives back up the road on its right, slowing for the turn (down to %.1f m/s; %.1f m up the road, %.1f m to the right; %d steps off the roads)" % [gt_turn_speed, gt_turner_out, gt_turner_side, gt_strayed])
	traffic_lanes.settings["count"] = gt_asked
	traffic_lanes.rng.state = gt_rng
	highway.rng.state = gt_road_rng
	for car in gt_aside:
		car.add_to_group("on_wheels")
	# Minutes of the game by the gate, every car stepped by hand as a step of the game does
	# it, with you on the sidewalk of the street out: cars come in and go out, the streets
	# never hold more than they have room for, and every car belongs to the traffic whose
	# lane is under its wheels.
	player.global_position = gt_at_corner + gt_dir * 20.0 + gt_right * 8.0 + Vector3(0, 1, 0)
	player.velocity = Vector3.ZERO
	var gt_owner := {}
	var gt_held: Array = []
	var gt_ins := 0
	var gt_outs := 0
	var gt_most := -99
	var gt_all_most := 0  # the most cars there were at a time, streets and roads together
	var gt_torn := 0
	var gt_steps := 0
	for i in 14400:
		gt_steps = i + 1
		Nearby._forget()
		highway._process(1.0 / 60.0)
		traffic_lanes._process(1.0 / 60.0)
		for car in get_tree().get_nodes_in_group("on_wheels"):
			if car.is_queued_for_deletion():
				continue
			if car.is_physics_processing():
				car.set_physics_process(false)
				gt_held.append(car)
			car._physics_process(1.0 / 60.0)
			if car.is_queued_for_deletion():
				continue
			var gt_roads: bool = car.traffic == highway
			if gt_owner.has(car) and gt_owner[car] != gt_roads:
				if gt_roads:
					gt_outs += 1
				else:
					gt_ins += 1
			gt_owner[car] = gt_roads
			if gt_roads != car._on_road or car.is_in_group("highway_traffic") != gt_roads or car.is_in_group("traffic") == gt_roads or (not gt_roads and car.global_position.y != 0.0):
				gt_torn += 1
		gt_most = maxi(gt_most, _in_the_streets(traffic_lanes) - gt_asked)
		gt_all_most = maxi(gt_all_most, get_tree().get_nodes_in_group("on_wheels").filter(func(c: Node) -> bool: return not c.police and not c.is_queued_for_deletion()).size())
		if gt_ins >= 2 and gt_outs >= 2 and i >= 3600:
			break
	for car in gt_held:
		if is_instance_valid(car) and not car.is_queued_for_deletion():
			car.set_physics_process(true)
	traffic_lanes.signal_time = gt_signal
	check(gt_ins >= 1 and gt_outs >= 1 and gt_most <= 0 and gt_all_most <= gt_asked + highway.count and gt_torn == 0,
			"%.0f s by the gate: %d cars came in and %d went out, one for one: the streets never held more than the region asks for (%d over at most) nor the streets and the roads together more than both ask for (%d at most, for %d), and no car was ever on one traffic's lane while it belonged to the other (%d times)" % [gt_steps / 60.0, gt_ins, gt_outs, gt_most, gt_all_most, gt_asked + highway.count, gt_torn])
	player.global_position = lanes.lines[ln_to_gate][0] + Vector3(0, 1, 0)
	player.velocity = Vector3.ZERO

	print("== A patrol car leaves town ==")
	# The way out of town, for a car that is after someone up the road: out by the street
	# to the gate and on up the road, whether the streets are full or not; and the way
	# home from there: in by the street in, full or not.
	var pl_wanted: Node = _main.wanted
	var pl_points: int = gt_road_line.size()
	var pl_up: Vector3 = gt_road_line[pl_points - 41]  # 40 points up the road from the gate
	var pl_out_line: PackedVector3Array = lanes.lines[gt_from_gate]
	var pl_arrive_line: PackedVector3Array = lanes.lines[gt_arrive]
	var pl_start: Vector3 = pl_arrive_line[0].lerp(pl_arrive_line[1], 0.6)
	var pl_rngs: Array = [traffic_lanes.rng.state, highway.rng.state, _main._cop_rng.state]
	var pl_road_count: int = highway.count
	var pl_road_timer: float = highway._timer
	var pl_compliance: float = traffic_lanes.compliance
	var pl_signal: float = traffic_lanes.signal_time
	traffic_lanes.settings["count"] = _in_the_streets(traffic_lanes) + 5
	var pl_ways: Array = [traffic_lanes.next_lane(gt_arrive, Vector3.ZERO, pl_up, true), traffic_lanes.next_lane(gt_out, Vector3.ZERO, pl_up, true)]
	traffic_lanes.settings["count"] = _in_the_streets(traffic_lanes)
	var pl_full: bool = not traffic_lanes.room()
	pl_ways += [traffic_lanes.next_lane(gt_arrive, Vector3.ZERO, pl_up, true), highway.next_lane(ln_to_gate, gt_at_gate, pl_start, true)]
	var pl_by_road: float = lanes.metres_to(gt_arrive, pl_arrive_line[1], pl_up)
	check(pl_full and pl_ways == [gt_out, gt_from_gate, gt_out, gt_in] and is_equal_approx(pl_by_road, lanes.lengths[gt_out] + lanes.along(gt_from_gate, pl_up)) and pl_by_road > 250.0,
			"the shortest way to someone up the road leads out through the gate, and the way home from there in through it, with room in the streets or without (lanes %s; %.0f m from the corner to %d points up the road)" % [pl_ways, pl_by_road, 40])
	# A patrol car that finds no way on at a gate while it looks round (nowhere it is
	# heading for, the streets full, you far off) turns back: any other car would leave.
	var pl_gone: int = highway.next_lane(ln_to_gate, gt_at_gate, Vector3.INF, false)
	var pl_stays: int = highway.next_lane(ln_to_gate, gt_at_gate, Vector3.INF, true)
	check(pl_gone == -1 and pl_stays == gt_from_gate and player.global_position.distance_to(gt_at_gate) > 120.0, "at the gate with the streets full and you far away a car leaves the game, but never a patrol car: it turns back (%d, %d)" % [pl_gone, pl_stays])

	# The chase, one patrol car stepped by hand and nothing else on the road. You are 40
	# points up the road with three stars, and the police know where.
	var pl_others: Array = get_tree().get_nodes_in_group("on_wheels")
	for car in pl_others:
		car.remove_from_group("on_wheels")
	traffic_lanes.settings["count"] = _in_the_streets(traffic_lanes) + 5  # (room: no other car would take the way out)
	var pl_counts: Array = [traffic_lanes.staying_cars(), traffic_lanes.leaving_cars()]
	var pl_def: Dictionary = Content.vehicles["base.police_car"]
	player.global_position = pl_up + Vector3(0, 1, 0)
	pl_wanted.heat = 6.0
	pl_wanted._set_stars(3)
	pl_wanted.spotted()
	pl_wanted.seen = true
	pl_wanted.last_seen = pl_up
	var pl_car: Node3D = gt_car_script.new()
	pl_car.setup(traffic_lanes, "base.police_car", pl_def, gt_arrive, 1, pl_start, 9.0)
	traffic_lanes.add_child(pl_car)
	pl_car.set_physics_process(false)
	var pl_before: Array = get_tree().get_nodes_in_group("police")
	var pl_drove: Array = [gt_arrive]  # the lanes under its wheels, in order
	var pl_leaving: Array = []  # what the streets count while it is on the way out
	var pl_on_road: Array = []
	var pl_kept := false
	var pl_made_up := 0
	var pl_steps := 0
	for i in 4800:
		pl_steps = i + 1
		Nearby._forget()
		pl_car._physics_process(1.0 / 60.0)
		if pl_car._under != pl_drove[pl_drove.size() - 1]:
			pl_drove.append(pl_car._under)
		if pl_car._under == gt_out and pl_leaving.is_empty():
			pl_leaving = [traffic_lanes.staying_cars(), traffic_lanes.leaving_cars()]
		if pl_car._under == gt_from_gate and pl_on_road.is_empty():
			pl_on_road = [pl_car.traffic == highway, pl_car.is_in_group("highway_traffic"), not pl_car.is_in_group("traffic"), pl_car.is_in_group("on_wheels"), pl_car.police and pl_car.is_in_group("police"),
					pl_car.runs_reds, pl_car._on_road, pl_car.state == "chase", traffic_lanes.patrol_cars() == [pl_car], [traffic_lanes.staying_cars(), traffic_lanes.leaving_cars()] == pl_counts]
			# The roads' own business goes on without it: it is not one of the cars they
			# ask for (with none of their own they put one down), and however far from
			# you it is, they do not take it off the road.
			var pl_road_cars: Array = highway.cars().filter(func(c: Node) -> bool: return c != pl_car)
			for car in pl_road_cars:
				car.remove_from_group("highway_traffic")
			highway.count = 1
			highway._timer = 0.0
			highway._process(0.1)
			for car in highway.cars():
				if car != pl_car:
					pl_made_up += 1
					car.remove_from_group("interactable")
					highway.retire(car)
			player.global_position = pl_car.global_position + Vector3(0, 0, -600)
			highway.count = 0
			highway._process(0.1)
			pl_kept = not pl_car.is_queued_for_deletion() and pl_car.is_in_group("highway_traffic")
			player.global_position = pl_up + Vector3(0, 1, 0)
			highway.count = pl_road_count
			for car in pl_road_cars:
				car.add_to_group("highway_traffic")
		if pl_car._deploy_cool > 0.0:
			break
	var pl_gap: float = _flat_distance(pl_car.global_position, pl_up)
	var pl_officers: Array = get_tree().get_nodes_in_group("police").filter(func(c: Node) -> bool: return not pl_before.has(c))
	var pl_road_y: float = pl_car.global_position.y
	var pl_on_ground: bool = pl_officers.all(func(c: Node) -> bool: return absf(c.global_position.y - pl_road_y) < 0.5 and _flat_distance(c.global_position, pl_car.global_position) < 4.0 and c.state == "chase")
	check(pl_drove == [gt_arrive, gt_out, gt_from_gate] and pl_leaving == pl_counts and pl_car._home.is_equal_approx(pl_start),
			"after you up the road, a patrol car takes the way out at the corner and drives out through the gate, though the streets have room; it is not one of the cars the streets count, staying or leaving (lanes %s; counted %s, %s without it)" % [pl_drove, pl_leaving, pl_counts])
	check(pl_on_road == [true, true, true, true, true, true, true, true, true, true],
			"past the gate it is the roads' car and still a patrol car on a chase: with their cars, following the road, through reds as before, and still among the patrol cars (%s)" % [pl_on_road])
	check(pl_made_up == 1 and pl_kept, "the roads do not count it among the cars they ask for (with none of their own they put one down: %d), and do not take it off the road 600 m from you" % pl_made_up)
	check(pl_car._deploy_cool > 0.0 and pl_gap < 19.0 and pl_gap > 10.0 and pl_car._parked > 0.0 and pl_officers.size() == 2 and pl_on_ground and pl_road_y > 2.0,
			"it runs you down %d points up the road and stops, and two officers get out onto the road, %.1f m above the streets (%.0f m from you after %.0f s; %d officers)" % [40, pl_road_y, pl_gap, pl_steps / 60.0, pl_officers.size()])
	# An officer standing on the road is in a car's way, metres above the streets as it is
	# (a car used to brake only for someone at the height of a street); one beside the
	# road is not.
	var pl_in_way: Array = []
	if pl_officers.size() == 2:
		var pl_ahead: Vector3 = -pl_car.global_transform.basis.z
		pl_officers[1].global_position = pl_car.global_position + pl_ahead * 30.0
		for pl_aside: float in [0.0, 3.0]:
			pl_officers[0].global_position = pl_car.global_position + pl_ahead * 4.0 + pl_ahead.cross(Vector3.UP) * pl_aside
			Nearby._forget()
			pl_in_way.append(pl_car._blocked())
	check(pl_in_way == [true, false] and pl_road_y > 2.0, "a car on the road is blocked by an officer standing on it %.1f m above the streets, and not by one 3 m to the side (%s)" % [pl_road_y, pl_in_way])
	for cop in pl_officers:
		cop.free()

	# You are back down the road behind it now, 6 m off the road: it turns round where it
	# is, on the road, and stops where the road passes you.
	var pl_side := (gt_road_line[pl_points - 31] - gt_road_line[pl_points - 33]).normalized().cross(Vector3.UP)
	var pl_down: Vector3 = gt_road_line[pl_points - 32] + pl_side * 6.0
	player.global_position = pl_down + Vector3(0, 1, 0)
	pl_wanted.last_seen = pl_down
	pl_car._parked = 0.0
	pl_car._deploy_cool = 0.0
	pl_before = get_tree().get_nodes_in_group("police")
	var pl_from: Vector3 = pl_car.global_position
	var pl_faced: Vector3 = -pl_car.global_transform.basis.z
	var pl_turn_steps := -1
	var pl_went_on := 0.0  # how far from where it was it got before it faced the other way
	var pl_off_lane := 0.0  # the furthest from its new lane, from 3 s after the turn
	var pl_off_road := 0.0  # the furthest from the nearer of the road's two lanes, all the while
	var pl_fastest_round := 0.0  # its speed while it swings round, from the first point of the half circle on
	var pl_backwards := 0  # steps in which it moved against the way it faces
	for i in 4800:
		Nearby._forget()
		var pl_was: Vector3 = pl_car.global_position
		var pl_heading: Vector3 = -pl_car.global_transform.basis.z
		pl_car._physics_process(1.0 / 60.0)
		pl_off_road = maxf(pl_off_road, minf(_off_lane(lanes, ln_to_gate, pl_car.global_position), _off_lane(lanes, gt_from_gate, pl_car.global_position)))
		if (pl_car.global_position - pl_was).dot(pl_heading) < -0.001:
			pl_backwards += 1
		if pl_turn_steps < 0:
			# (Round: facing the other way. The swing is the stretch on the lane back until then.)
			if pl_car._under == ln_to_gate:
				pl_fastest_round = maxf(pl_fastest_round, pl_car.speed)
			pl_went_on = maxf(pl_went_on, _flat_distance(pl_car.global_position, pl_from))
			if (-pl_car.global_transform.basis.z).dot(pl_faced) < -0.9:
				pl_turn_steps = i + 1
		elif i > pl_turn_steps + 180:
			pl_off_lane = maxf(pl_off_lane, _off_lane(lanes, ln_to_gate, pl_car.global_position))
			if pl_car._there and pl_car.speed == 0.0 and pl_car._parked <= 0.0:
				break
	var pl_beside: float = _flat_distance(pl_car.global_position, pl_down)
	var pl_abeam: float = absf((pl_down - pl_car.global_position).normalized().dot(pl_car.global_transform.basis.z))
	var pl_second: Array = get_tree().get_nodes_in_group("police").filter(func(c: Node) -> bool: return not pl_before.has(c))
	check(pl_turn_steps > 0 and pl_turn_steps < 300 and pl_went_on < 25.0 and pl_off_lane < 1.0 and pl_off_road < 2.5 and pl_backwards == 0 and pl_fastest_round < pl_car.CHASE_TURN_SPEED + 0.5 and pl_car._under == ln_to_gate,
			"with you back down the road behind it, it slows, turns round in the road and drives back on the right (facing the other way after %.1f s, %.1f m on at most, swinging round at %.1f m/s at most, never moving against the way it faces (%d steps); never more than %.2f m outside the road's two lanes, nor %.2f m off the lane back from 3 s on)" % [pl_turn_steps / 60.0, pl_went_on, pl_fastest_round, pl_backwards, pl_off_road, pl_off_lane])
	check(pl_car._there and pl_car.speed == 0.0 and pl_beside < 11.0 and pl_abeam < 0.5 and pl_second.size() == 2,
			"and stops where the road passes you, officers out (%.1f m from you, you abeam; %d officers)" % [pl_beside, pl_second.size()])
	for cop in pl_second:
		cop.free()
	# A second patrol car coming up the same way stops behind the first, and its officers
	# get out too: it does not lose patience and push through to the same spot.
	var pl_mate_from: int = lanes.next_point(ln_to_gate, pl_car.global_position) - 7
	var pl_mate: Node3D = gt_car_script.new()
	pl_mate.setup(highway, "base.police_car", pl_def, ln_to_gate, pl_mate_from + 1, gt_road_line[pl_mate_from], 15.0)
	highway.add_child(pl_mate)
	pl_mate.set_physics_process(false)
	var pl_mate_start: float = _flat_distance(pl_mate.global_position, pl_car.global_position)
	var pl_closest := INF
	for i in 1200:
		Nearby._forget()
		pl_car._physics_process(1.0 / 60.0)
		pl_mate._physics_process(1.0 / 60.0)
		pl_closest = minf(pl_closest, _flat_distance(pl_mate.global_position, pl_car.global_position))
	var pl_both: Array = get_tree().get_nodes_in_group("police").filter(func(c: Node) -> bool: return not pl_before.has(c) and c != pl_mate)
	check(pl_mate_start > 40.0 and pl_closest > 4.5 and pl_closest < 14.0 and pl_mate.speed == 0.0 and pl_mate._stopped and pl_car._stopped and pl_mate._deploy_cool > 0.0 and pl_both.size() >= 2,
			"a second patrol car coming up behind stops behind the first for as long as it stands there, and lets its officers out (from %.0f m back; never nearer than %.1f m in 20 s; %d officers)" % [pl_mate_start, pl_closest, pl_both.size()])
	for cop in pl_both:
		cop.free()
	pl_mate.remove_from_group("interactable")
	pl_mate.traffic.retire(pl_mate)
	pl_mate.remove_from_group("police")

	# You are 60 m off the road, and someone can still see you: the road leads no nearer
	# than the point it passes you at, so that is where the car stops, and stays, and the
	# officers go on on foot. When you move on along the road, so does the car.
	var pl_field: Vector3 = gt_road_line[pl_points - 24] + (gt_road_line[pl_points - 23] - gt_road_line[pl_points - 25]).normalized().cross(Vector3.UP) * 60.0
	var pl_nearest: int = lanes.nearest_lane(pl_field)
	player.global_position = pl_field + Vector3(0, 1, 0)
	pl_wanted.last_seen = pl_field
	pl_car._deploy_cool = 0.0
	pl_before = get_tree().get_nodes_in_group("police")
	var pl_stopped_at := Vector3.INF
	var pl_stood := 0
	for i in 4800:
		Nearby._forget()
		pl_car._physics_process(1.0 / 60.0)
		if pl_stopped_at == Vector3.INF:
			if pl_car._there and pl_car.speed == 0.0 and pl_car._deploy_cool > 0.0:
				pl_stopped_at = pl_car.global_position
		else:
			pl_stood += 1
			if pl_stood >= 600:
				break
	var pl_third: Array = get_tree().get_nodes_in_group("police").filter(func(c: Node) -> bool: return not pl_before.has(c))
	var pl_passes: Vector3 = _point_along(lanes, ln_to_gate, lanes.along(ln_to_gate, pl_field))
	var pl_field_gap: float = _flat_distance(pl_car.global_position, pl_field)
	check((pl_nearest == ln_to_gate or pl_nearest == gt_from_gate) and pl_stopped_at != Vector3.INF and _flat_distance(pl_stopped_at, pl_passes) < 10.0 and pl_field_gap > 50.0 and pl_third.size() == 2
			and pl_car.global_position.is_equal_approx(pl_stopped_at) and pl_car.speed == 0.0,
			"with you 60 m off the road it stops where the road passes nearest you and stays there, and two officers get out to go on on foot (%.1f m from that point, %.0f m from you; stood %d s; %d officers)" % [_flat_distance(pl_car.global_position, pl_passes), pl_field_gap, pl_stood / 60, pl_third.size()])
	for cop in pl_third:
		cop.free()
	# It lets officers out only while there are fewer on foot than the wanted level calls
	# for and four more: with that many about, it is due to let two more out and does not.
	var pl_extras: Array = []
	while pl_wanted.on_foot() < pl_wanted.RESPONDERS[3] + pl_car.OFFICERS_OVER and pl_extras.size() < 20:
		pl_extras.append(_main.spawn_cop_at(pl_field + Vector3(pl_extras.size() * 2.0, 0, 0)))
	var pl_about: int = get_tree().get_nodes_in_group("police").size()
	pl_car._deploy_cool = 0.0
	for i in 10:
		Nearby._forget()
		pl_car._physics_process(1.0 / 60.0)
	check(not pl_extras.is_empty() and get_tree().get_nodes_in_group("police").size() == pl_about and pl_car._deploy_cool > 0.0 and pl_car._stopped and pl_car.speed == 0.0,
			"with %d officers on foot already (%d for three stars and four more) the car stays where it stopped and lets nobody else out" % [pl_wanted.on_foot(), pl_wanted.RESPONDERS[3]])
	for cop in pl_extras:
		cop.free()
	var pl_on: Vector3 = gt_road_line[pl_points - 16] + (gt_road_line[pl_points - 15] - gt_road_line[pl_points - 17]).normalized().cross(Vector3.UP) * 6.0
	player.global_position = pl_on + Vector3(0, 1, 0)
	pl_wanted.last_seen = pl_on
	for i in 600:
		Nearby._forget()
		pl_car._physics_process(1.0 / 60.0)
	check(_flat_distance(pl_car.global_position, pl_stopped_at) > 20.0 and _flat_distance(pl_car.global_position, pl_on) < pl_field_gap, "when you move on along the road it drives on after you (%.0f m on, %.0f m from you)" % [_flat_distance(pl_car.global_position, pl_stopped_at), _flat_distance(pl_car.global_position, pl_on)])
	for cop in get_tree().get_nodes_in_group("police").filter(func(c: Node) -> bool: return not pl_before.has(c)):
		cop.free()
	pl_car.remove_from_group("interactable")
	pl_car.traffic.retire(pl_car)

	# Nobody sees you any more: a car comes to where you were last seen, and from there
	# looks round, taking any lane, until that has led it 110 m away; then it comes back.
	# (Heading for the spot all the while, it would turn round on it every few seconds.)
	var pl_seeker: Node3D = gt_car_script.new()
	pl_seeker.setup(highway, "base.police_car", pl_def, gt_from_gate, 4, pl_out_line[3], 15.0)
	highway.add_child(pl_seeker)
	pl_seeker.set_physics_process(false)
	var pl_spot: Vector3 = pl_out_line[14]
	player.global_position = gt_road_line[0] + Vector3(0, 1, 0)
	pl_wanted.seen = false
	pl_wanted.last_seen = pl_spot
	var pl_began := INF  # how far from the spot it was when it began to look round
	var pl_looked := 0.0  # how far from the spot looking round took it
	var pl_turned_on_it := false
	var pl_came_back := INF
	var pl_search_lanes: Array = []
	for i in 4800:
		Nearby._forget()
		pl_seeker._physics_process(1.0 / 60.0)
		var pl_away: float = _flat_distance(pl_seeker.global_position, pl_spot)
		if pl_began == INF:
			if pl_seeker._searching:
				pl_began = pl_away
		elif pl_seeker._searching:
			pl_looked = maxf(pl_looked, pl_away)
			if pl_away < 60.0 and pl_seeker._under != gt_from_gate:
				pl_turned_on_it = true
			if not pl_search_lanes.has(pl_seeker._under):
				pl_search_lanes.append(pl_seeker._under)
		elif pl_looked > 0.0:
			pl_came_back = minf(pl_came_back, pl_away)
			if pl_came_back < 12.0:
				break
	check(pl_began < 12.0 and pl_looked >= pl_seeker.SEARCH_FAR - 1.0 and pl_looked < pl_seeker.SEARCH_FAR + 5.0 and not pl_turned_on_it and pl_came_back < 12.0,
			"with nobody seeing you a patrol car comes to where you were last seen (%.1f m from it), drives on to look round until that is %.0f m behind it, and comes back (to %.1f m)" % [pl_began, pl_looked, pl_came_back])

	# The chase is over with the car out on the road and driving away from town: it
	# turns round and drives home, in through the gate though the streets are full, and
	# is the streets' patrol car again.
	pl_wanted.clear()
	pl_seeker.remove_from_group("interactable")
	pl_seeker.traffic.retire(pl_seeker)
	var pl_homer: Node3D = gt_car_script.new()
	pl_homer.setup(highway, "base.police_car", pl_def, gt_from_gate, 11, pl_out_line[10], 15.0)
	highway.add_child(pl_homer)
	pl_homer.set_physics_process(false)
	pl_homer._home = pl_start
	traffic_lanes.settings["count"] = _in_the_streets(traffic_lanes)
	traffic_lanes.signal_time = gt_green
	var pl_home_counts: Array = [traffic_lanes.staying_cars(), not traffic_lanes.room()]
	var pl_heads: Array = [pl_homer._heading_for() == pl_start]
	var pl_home_lanes: Array = [gt_from_gate]
	var pl_coming := -1  # what the streets count once it has planned its way in, still on the road
	var pl_in_town: Array = []
	for i in 4800:
		Nearby._forget()
		pl_homer._physics_process(1.0 / 60.0)
		traffic_lanes.signal_time = gt_green
		if pl_homer._under != pl_home_lanes[pl_home_lanes.size() - 1]:
			pl_home_lanes.append(pl_homer._under)
		if pl_coming < 0 and pl_homer._lane == gt_in and pl_homer.traffic == highway:
			pl_coming = traffic_lanes.staying_cars()
		if pl_homer._under == gt_in and pl_in_town.is_empty():
			pl_in_town = [pl_homer.traffic == traffic_lanes, pl_homer.is_in_group("traffic"), not pl_homer.is_in_group("highway_traffic"), not pl_homer._on_road, pl_homer.global_position.y == 0.0,
					pl_homer.state == "walk", not pl_homer.runs_reds, traffic_lanes.staying_cars() == pl_home_counts[0], pl_homer._heading_for() == Vector3.INF]
		if pl_home_lanes.size() >= 4:
			break
	# (On from the corner by a street of the city; which one is the streets' dice.)
	var pl_patrols_on: bool = pl_home_lanes.size() == 4 and Array(traffic_lanes.starts(gt_corner)).has(pl_home_lanes[3])
	check(pl_heads == [true] and pl_home_lanes.slice(0, 3) == [gt_from_gate, ln_to_gate, gt_in] and pl_home_counts[1] and pl_coming == pl_home_counts[0],
			"the chase over, a patrol car out on the road turns round and drives home: back down the road and in through the gate though the streets are full, uncounted by them on its way in (lanes %s; %d staying, %d with it coming)" % [pl_home_lanes, pl_home_counts[0], pl_coming])
	check(pl_in_town == [true, true, true, true, true, true, true, true, true] and pl_patrols_on, "from the gate on it is the streets' patrol car again: theirs, level on the street, on patrol with nowhere to get to, and on from the first corner by a street of the city (%s; lanes %s)" % [pl_in_town, pl_home_lanes])
	pl_homer.remove_from_group("interactable")
	pl_homer.traffic.retire(pl_homer)

	# On a chase into town it comes in through reds: what the streets would have a car
	# of theirs do about red lights is not for a patrol car. (Every driver here is made
	# one who stops, so only its being on a chase lets it through.)
	traffic_lanes.compliance = 1.0
	player.global_position = pl_start + Vector3(0, 1, 0)
	pl_wanted.heat = 6.0
	pl_wanted._set_stars(3)
	pl_wanted.spotted()
	pl_wanted.seen = true
	pl_wanted.last_seen = pl_start
	var pl_comer: Node3D = gt_car_script.new()
	pl_comer.setup(highway, "base.police_car", pl_def, ln_to_gate, pl_points - 5, gt_road_line[pl_points - 6], 15.0)
	highway.add_child(pl_comer)
	pl_comer.set_physics_process(false)
	var pl_dice: int = traffic_lanes.rng.state
	var pl_thrown := RandomNumberGenerator.new()  # the two throws the streets make for a car they take over: its speed, and whether it stops for reds
	pl_thrown.state = pl_dice
	pl_thrown.randf_range(float(gt_city_speeds[0]), float(gt_city_speeds[1]))
	pl_thrown.randf()
	for i in 1200:
		Nearby._forget()
		pl_comer._physics_process(1.0 / 60.0)
		if pl_comer._under == gt_in:
			break
	check(pl_comer._under == gt_in and pl_comer.traffic == traffic_lanes and pl_comer.runs_reds and pl_comer.state == "chase" and traffic_lanes.rng.state == pl_thrown.state and pl_thrown.state != pl_dice and not traffic_lanes.room(),
			"after you into town it comes in through the gate with the streets full, and still goes through reds (the streets throw their dice for it as for any car, and it does not go by them)")
	for cop in get_tree().get_nodes_in_group("police").filter(func(c: Node) -> bool: return not pl_before.has(c) and c != pl_comer and c != pl_homer and c != pl_seeker and c != pl_car):
		cop.free()
	pl_comer.remove_from_group("interactable")
	pl_comer.traffic.retire(pl_comer)
	pl_wanted.clear()

	# You are on the street a patrol car has just turned into, and before it gets to you
	# you have moved on through the next junction: it comes after you. (It asks which
	# lane is next when it gets to the junction. Asking a lane ahead, as traffic does, it
	# would have been told to turn back there, for that was the way to where you were.)
	var pl_street: PackedVector3Array = lanes.lines[ln_from_west]
	pl_wanted.heat = 6.0
	pl_wanted._set_stars(3)
	pl_wanted.spotted()
	pl_wanted.seen = true
	var pl_follower: Node3D = gt_car_script.new()
	pl_follower.setup(traffic_lanes, "base.police_car", pl_def, ln_from_west, 1, pl_street[0], 6.0)
	traffic_lanes.add_child(pl_follower)
	pl_follower.set_physics_process(false)
	pl_follower._deploy_cool = 1000.0  # (nobody gets out: this is about which way it goes)
	player.global_position = pl_street[0].lerp(pl_street[1], 0.8) + Vector3(0, 1, 0)
	pl_wanted.last_seen = player.global_position
	var pl_followed: Array = [ln_from_west]
	var pl_asked_at := -1.0  # how far from the end of its lane it was when it had the next lane
	for i in 1200:
		if i == 30:
			player.global_position = ln_ahead_line[0].lerp(ln_ahead_line[1], 0.7) + Vector3(0, 1, 0)
			pl_wanted.last_seen = player.global_position
		Nearby._forget()
		pl_follower._physics_process(1.0 / 60.0)
		if pl_asked_at < 0.0 and pl_follower._lane != ln_from_west:
			pl_asked_at = _flat_distance(pl_follower.global_position, pl_street[1])
		if pl_follower._under != pl_followed[pl_followed.size() - 1]:
			pl_followed.append(pl_follower._under)
		if pl_followed.size() >= 2 and pl_follower.speed == 0.0:
			break
	check(pl_followed == [ln_from_west, ln_ahead] and pl_asked_at > 9.0 and pl_asked_at <= pl_follower.ASK_WITHIN + 0.5 and _flat_distance(pl_follower.global_position, player.global_position) < 12.0,
			"when you move on through the junction ahead of a patrol car it comes after you: it asks the way %.1f m before the junction, not a lane ahead (lanes %s; %.1f m from you in the end)" % [pl_asked_at, pl_followed, _flat_distance(pl_follower.global_position, player.global_position)])
	pl_follower.remove_from_group("interactable")
	pl_follower.traffic.retire(pl_follower)
	pl_wanted.clear()

	# The turn in the road needs room to slow down and swing round before the lane ends.
	# 33 m along a street's lane of 38 m a car leaves it for the junction; 10 m along it
	# turns; and with that turn planned it does not plan it again from further on.
	var pl_late: Node3D = gt_car_script.new()
	var pl_late_at := func(metres: float) -> Vector3: return pl_street[0].lerp(pl_street[1], metres / lanes.lengths[ln_from_west])
	pl_late.setup(traffic_lanes, "base.police_car", pl_def, ln_from_west, 1, pl_late_at.call(33.0), 6.0)
	traffic_lanes.add_child(pl_late)
	pl_late.set_physics_process(false)
	pl_late.global_position = pl_late_at.call(33.0)
	var pl_plan: Array = [pl_late._lane, pl_late._waypoints.duplicate()]
	pl_late._turn_round()
	var pl_left_for_junction: bool = [pl_late._lane, pl_late._waypoints] == pl_plan and pl_late._lane == ln_from_west
	pl_late.global_position = pl_late_at.call(10.0)
	pl_late._turn_round()
	var pl_round: Array[Vector3] = pl_late._waypoints.duplicate()
	var pl_round_planned: bool = pl_late._lane == lanes.back(ln_from_west) and pl_round.size() == 5 and _flat_distance(pl_round[0], pl_late_at.call(12.0)) < 0.01
	pl_late.global_position = pl_late_at.call(15.0)
	pl_late._turn_round()
	check(pl_left_for_junction and pl_round_planned and pl_late._waypoints == pl_round,
			"the turn in the road needs room: 33 m along a lane of %.0f m a car leaves it for the junction; 10 m along it turns, from 2 m on; and with the turn planned it does not plan another (%s, %s, %d points from %.1f m along)" % [
			lanes.lengths[ln_from_west], pl_left_for_junction, pl_round_planned, pl_round.size(), lanes.along(ln_from_west, pl_round[0]) if not pl_round.is_empty() else -1.0])
	# What a look at the way says, halfway along that lane. You 5 m behind it: it is
	# there (and so does not turn). 15 m behind it: turn round. On the next street over,
	# 10 m back from abeam: the way back is 20 m shorter, which is not worth turning
	# round for (40 m). 10 m on from abeam: on.
	pl_wanted.heat = 6.0
	pl_wanted._set_stars(3)
	pl_wanted.spotted()
	pl_wanted.seen = false
	pl_late._wanted = pl_wanted
	pl_late.global_position = pl_late_at.call(19.0)
	var pl_west: Vector3 = (pl_street[0] - pl_street[1]).normalized()
	var pl_over: Vector3 = lanes.junctions[lanes.corner(0, 2)].lerp(lanes.junctions[lanes.corner(1, 2)], 0.5)
	var pl_looks: Array = []
	var pl_both_ways: Array = []
	for pl_asked_about: Vector3 in [pl_late_at.call(14.0), pl_late_at.call(4.0), pl_over + pl_west * 10.0, pl_over - pl_west * 10.0]:
		pl_wanted.last_seen = pl_asked_about
		pl_late._rethink = 0.0
		while pl_late._rethink <= 0.0:  # (it is looked for over several pictures)
			lanes._looked_in = -1
			pl_late._look_at_the_way(0.0)
		pl_looks.append([pl_late._there, pl_late._turn_due])
		pl_both_ways.append([roundf(lanes.metres_to(ln_from_west, pl_late.global_position, pl_asked_about)), roundf(lanes.metres_to(lanes.back(ln_from_west), pl_late.global_position, pl_asked_about))])
	pl_wanted.clear()
	check(pl_looks == [[true, false], [false, true], [false, false], [false, false]] and pl_both_ways[2] == [86.0, 66.0] and pl_both_ways[3] == [66.0, 86.0],
			"a look at the way: there with you 5 m behind (no turn), turn round with you 15 m behind, and neither with you a street over, where the way back is only 20 m shorter or longer (there and turn: %s; metres on and back: %s)" % [pl_looks, pl_both_ways])
	pl_late.remove_from_group("interactable")
	pl_late.traffic.retire(pl_late)

	# An officer left out of town when the chase is over walks home over the ground that
	# is there, not at the height of the city's streets.
	var pl_walker: Node3D = _main.spawn_cop_at(pl_up + pl_side * 3.0)
	pl_walker.backup = false
	player.global_position = pl_up + Vector3(0, 1, 0)
	_main.camera_rig.snap_to_target()
	var pl_walk_from: Vector3 = pl_walker.global_position
	var pl_sunk := 0
	for i in 300:
		pl_walker._process(1.0 / 60.0)
		if absf(pl_walker.global_position.y - pl_walker._footing(pl_walker.global_position)) > 0.01:
			pl_sunk += 1
	check(pl_walker.state == "walk" and _flat_distance(pl_walker.global_position, pl_walk_from) > 3.0 and pl_sunk == 0 and pl_walker.global_position.y > 2.0,
			"an officer left up the road when the chase is over walks home on the ground there (%.1f m in 5 s, at %.1f m; %d steps off the ground)" % [_flat_distance(pl_walker.global_position, pl_walk_from), pl_walker.global_position.y, pl_sunk])
	pl_walker.free()

	for car in pl_others:
		if is_instance_valid(car) and not car.is_queued_for_deletion():
			car.add_to_group("on_wheels")
	traffic_lanes.settings["count"] = gt_asked
	traffic_lanes.compliance = pl_compliance
	traffic_lanes.signal_time = pl_signal
	traffic_lanes.rng.state = pl_rngs[0]
	highway.rng.state = pl_rngs[1]
	_main._cop_rng.state = pl_rngs[2]
	highway.count = pl_road_count
	highway._timer = pl_road_timer
	player.global_position = lanes.lines[ln_to_gate][0] + Vector3(0, 1, 0)
	player.velocity = Vector3.ZERO
	_main.camera_rig.snap_to_target()

	print("== Highway traffic ==")
	var country := _straight_stretch(net, gen)
	player.global_position = country[0] + Vector3(0, 1, 0)
	player.velocity = Vector3.ZERO
	_main.terrain.build_near_now(country[0])
	# (The cars near you here: not the ones left where you stood before, which are about to
	# be dropped, nor one at a gate that has already planned its way into the streets.)
	var hw_cars: Array = []
	for i in 600:
		await get_tree().physics_frame
		hw_cars = highway.cars().filter(func(c: Node) -> bool: return lanes.kinds[c._lane] == LanesScript.ROAD and c.global_position.distance_to(country[0]) < highway.DESPAWN)
		if hw_cars.size() >= highway.count:
			break
	check(hw_cars.size() >= 4, "cars drive the roads near the player (%d)" % hw_cars.size())
	var hw_on_road := 0
	var hw_right := 0
	var hw_directions := {}
	var hw_starts := {}
	for car in hw_cars:
		var p: Vector3 = car.global_position
		if gen.road_distance(p.x, p.z) < net.HALF_WIDTH and absf(p.y - net.road_height(p.x, p.z)) < 0.5:
			hw_on_road += 1
		hw_directions[_road_of(lanes, net, car._lane).y] = true
		hw_starts[car] = p
	check(hw_on_road == hw_cars.size(), "they drive on the road surface (%d/%d)" % [hw_on_road, hw_cars.size()])
	await frames(150)
	var hw_moved := 0
	for car in hw_starts:
		if not (is_instance_valid(car) and car.is_inside_tree()):
			continue
		var p: Vector3 = car.global_position
		var lane_side := 0.0
		if lanes.kinds[car._under] == LanesScript.ROAD:
			var forward: Vector3 = -car.global_transform.basis.z
			var right := Vector3(-forward.z, 0, forward.x).normalized()
			var lane: PackedVector3Array = lanes.lines[car._under]
			var nearest := 0
			for k in lane.size():
				if lane[k].distance_to(p) < lane[nearest].distance_to(p):
					nearest = k
			var road: Vector2i = _road_of(lanes, net, car._under)
			var road_pts: PackedVector3Array = net.edges[road.x]["points"]
			var road_k := nearest if road.y == 1 else road_pts.size() - 1 - nearest
			lane_side = (p - road_pts[road_k]).dot(right)
		else:
			# (Gone in through the gate: the street's middle runs from junction to junction.)
			var street_from: Vector3 = lanes.junctions[lanes.from[car._under]]
			var along: Vector3 = (lanes.junctions[lanes.to[car._under]] - street_from).normalized()
			lane_side = (p - street_from).dot(Vector3(-along.z, 0, along.x))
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
			hw_directions[_road_of(lanes, net, extra._lane).y] = true
			samples.append(extra)
	for extra in samples:
		highway.retire(extra)
	check(hw_directions.size() == 2, "traffic goes both ways")
	var braker: Node3D = highway.cars()[0]
	# Stand on the car's own lane a little way ahead of it.
	var ahead_of: Vector3 = braker._waypoints[mini(2, braker._waypoints.size() - 1)]
	player.global_position = ahead_of + Vector3(0, 0.5, 0)
	player.velocity = Vector3.ZERO
	# (Which car is the first, how far off and how fast is not the same in every go: it has the
	# time it needs, but may not touch you.)
	var from_there := "from %.0f m at %.1f m/s" % [braker.global_position.distance_to(ahead_of), braker.speed]
	var it_took := 0
	while is_instance_valid(braker) and braker.speed >= 0.5 and it_took < 600:
		await frames(1)
		it_took += 1
	var short_of := braker.to_local(player.global_position) if is_instance_valid(braker) else Vector3.ZERO
	check(it_took < 600 and not player.thrown and -short_of.z > 3.0 and absf(short_of.x) < 1.5, "a highway car stops for the player in its lane (%s, %s, %.1f s, %.1f m short of them, %s)" % [braker.vehicle_id if is_instance_valid(braker) else "gone", from_there, it_took / 60.0, -short_of.z, _on_what(player)])
	var hw_victim: Node3D = highway.cars()[0]
	player.global_position = hw_victim.global_position + Vector3(1.5, 0, 0)
	var hw_who := "%s, %s at the wheel, locked %s, %.1f m/s" % [hw_victim.vehicle_id, hw_victim.driver["role"], hw_victim.locked, hw_victim.speed]
	await _take(hw_victim)
	await frames(2)
	check(player.vehicle != null and String(player.vehicle.key).begins_with("taken:"), "the player can take a car on the highway (%s; %s)" % [hw_who, _on_what(player)])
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
	await _round_a_bend(highway, lanes)

	print("== Who is near ==")
	# A group of its own, scattered over cell edges and both signs of both axes.
	var near_rng := RandomNumberGenerator.new()
	near_rng.seed = 11
	var near_all: Array[Node3D] = []
	for i in 240:
		var near_dot := Node3D.new()
		add_child(near_dot)
		near_dot.global_position = Vector3(near_rng.randf_range(-130, 130), near_rng.randf_range(0, 20), near_rng.randf_range(-130, 130))
		if i < 40:
			near_dot.global_position = Vector3(Nearby.CELL * near_rng.randi_range(-4, 4), 0, Nearby.CELL * near_rng.randi_range(-4, 4))  # on a cell's corner
		near_dot.add_to_group("near_test")
		near_all.append(near_dot)
	await frames(2)
	var near_drawn: int = Nearby.rebuilds
	var near_asked: int = Nearby.lookups
	var near_missing := 0
	var near_within := 0
	var near_looked_at := 0
	for i in 300:
		var near_at := Vector3(near_rng.randf_range(-140, 140), near_rng.randf_range(-5, 30), near_rng.randf_range(-140, 140))
		var near_radius := near_rng.randf_range(0.2, 40.0)
		var near_answer := Nearby.around("near_test", near_at, near_radius)
		near_looked_at += near_answer.size()
		for dot in near_all:
			if Vector2(dot.global_position.x - near_at.x, dot.global_position.z - near_at.z).length() <= near_radius:
				near_within += 1
				near_missing += 0 if near_answer.has(dot) else 1
	check(near_missing == 0 and near_within > 1000, "around: nobody within the radius is left out, at 300 points (%d of %d missing)" % [near_missing, near_within])
	check(near_looked_at < 300 * 240 / 4, "and it hands back a part of the group, not the group (%.0f of 240 a question)" % (near_looked_at / 300.0))
	near_missing = 0
	near_within = 0
	for i in 300:
		var near_from := Vector3(near_rng.randf_range(-140, 140), 0, near_rng.randf_range(-140, 140))
		var near_to := near_from + Vector3(near_rng.randf_range(-30, 30), 0, near_rng.randf_range(-30, 30))
		var near_width := near_rng.randf_range(0.2, 6.0)
		var near_answer := Nearby.along("near_test", near_from, near_to, near_width)
		for dot in near_all:
			var near_flat := Vector3(dot.global_position.x, 0, dot.global_position.z)
			if Geometry3D.get_closest_point_to_segment(near_flat, near_from, near_to).distance_to(near_flat) <= near_width:
				near_within += 1
				near_missing += 0 if near_answer.has(dot) else 1
	check(near_missing == 0 and near_within > 100, "along: nobody within the width of the line is left out, on 300 lines (%d of %d missing)" % [near_missing, near_within])
	check(Nearby.rebuilds == near_drawn + 1 and Nearby.lookups == near_asked + 600, "600 questions in one step draw the group up once (%d)" % (Nearby.rebuilds - near_drawn))
	# The strip a traffic car asks about, on the flat and nose up or down a hill: whoever
	# its own test would brake for is in the answer.
	var near_car_script: GDScript = load("res://core/traffic_car.gd")
	near_missing = 0
	near_within = 0
	var near_steep := 0
	for i in 3000:
		var near_origin := Vector3(near_rng.randf_range(-120, 120), 0, near_rng.randf_range(-120, 120))
		var near_pitch := near_rng.randf_range(-0.9, 0.9) if i % 2 == 0 else 0.0
		var near_forward := Vector3(0, 0, -1).rotated(Vector3.RIGHT, near_pitch).rotated(Vector3.UP, near_rng.randf_range(0, TAU))
		var near_look := near_rng.randf_range(6.0, 40.0)
		var near_answer := Nearby.along("near_test", near_origin, near_car_script._strip_end(near_origin, near_forward, near_look), 1.9)
		for dot in near_all:
			if near_car_script._ahead(near_origin, near_forward, dot.global_position, near_look):
				near_within += 1
				near_steep += 1 if absf(near_pitch) > 0.5 else 0
				near_missing += 0 if near_answer.has(dot) else 1
	check(near_missing == 0 and near_within > 300 and near_steep > 10, "whoever a car would brake for is in the strip it asks about, on hills too (%d of %d missing, %d on a steep one)" % [near_missing, near_within, near_steep])
	# The people in the city, at the three distances they are asked about.
	near_missing = 0
	near_within = 0
	var near_people := get_tree().get_nodes_in_group("npc")
	for i in 300:
		var near_at := Vector3(near_rng.randf_range(-90, 90), 0, near_rng.randf_range(-90, 90))
		var near_radius: float = [2.0, 7.0, 20.0][i % 3]
		var near_answer := Nearby.around("npc", near_at, near_radius)
		for someone in near_people:
			if someone.global_position.distance_to(near_at) <= near_radius:
				near_within += 1
				near_missing += 0 if near_answer.has(someone) else 1
	check(near_missing == 0 and near_within > 50, "and of the people in the city nobody near is left out (%d of %d missing)" % [near_missing, near_within])
	# Moved since the view was drawn up: over a cell's edge, by less than a step's travel.
	var near_mover: Node3D = near_all[100]
	near_mover.global_position = Vector3(Nearby.CELL - 0.2, 0, 200.0)
	await frames(1)
	Nearby.around("near_test", Vector3.ZERO, 1.0)
	near_mover.global_position.x += 0.9
	var near_stale := Nearby.around("near_test", Vector3(Nearby.CELL + 1.0, 0, 200.0), 0.5)
	check(near_stale.has(near_mover), "someone who moved over a cell's edge since the first question is still found")
	# Joined since, and freed since.
	var near_late := Node3D.new()
	add_child(near_late)
	near_late.global_position = Vector3(300, 0, 300)
	near_late.add_to_group("near_test")
	check(Nearby.around("near_test", Vector3(300, 0, 300), 1.0).has(near_late), "someone who joined the group since is found in the same step")
	# (One in as one goes out, so that the head count says nothing changed.)
	var near_swap := Node3D.new()
	add_child(near_swap)
	near_swap.global_position = Vector3(-300, 0, 300)
	near_swap.add_to_group("near_test")
	near_all.append(near_swap)
	near_late.free()
	var near_left := Nearby.around("near_test", Vector3(300, 0, 300), 1.0)
	check(near_left.is_empty(), "someone freed since is not handed back (%d)" % near_left.size())
	near_swap.remove_from_group("near_test")
	check(Nearby.around("near_test", Vector3(-300, 0, 300), 1.0).is_empty(), "someone who left the group and not the scene is not handed back either")
	# Put down far away: found there from the next step on.
	near_mover.global_position = Vector3(-500, 0, -500)
	await frames(1)
	check(Nearby.around("near_test", Vector3(-500, 0, -500), 1.0) == [near_mover], "someone put down far away is found there the next step")
	# The same when a physics step follows another with no frame between them to throw
	# the view away: three physics steps to a frame.
	var near_fps := Engine.max_fps
	Engine.max_fps = 20
	var near_fresh := -1
	for i in 30:
		await get_tree().physics_frame
		var near_frame := Engine.get_process_frames()
		var near_spot := Vector3(-700.0 - 50.0 * i, 0, 0)
		Nearby.around("near_test", near_spot, 1.0)
		near_mover.global_position = near_spot
		await get_tree().physics_frame
		if Engine.get_process_frames() == near_frame:
			near_fresh = 1 if Nearby.around("near_test", near_spot, 1.0) == [near_mover] else 0
			break
	# (With --fixed-fps every frame is one step, so there it cannot be had at all: the run at
	# the clock's pace asks.)
	if not OS.get_cmdline_user_args().has("--no-clock"):
		check(near_fresh == 1, "a view does not outlive its physics step when the next follows in the same frame (%d)" % near_fresh)
	Engine.max_fps = near_fps
	await frames(2)
	# (Several frames to one physics step cannot be had on demand: a slow machine never
	# draws that fast. So for the frame's own step, only that it is listened to.)
	Nearby.around("near_test", Vector3.ZERO, 1.0)
	Nearby._on_picture()
	check(get_tree().process_frame.is_connected(Nearby._on_picture) and Nearby._cells.is_empty(), "and the frame's own step throws the views away too")
	# Where the device is sparing they last a little: never past KEPT.
	var near_spares := Screen.sparing
	Screen.sparing = true
	Nearby._forget()
	Nearby.around("near_test", Vector3.ZERO, 1.0)
	Nearby._on_picture()
	var near_kept := Nearby._cells.has(&"near_test")
	Nearby._kept_for = Nearby.KEPT
	Nearby._on_picture()
	check(near_kept == (get_process_delta_time() * 2.0 <= Nearby.KEPT) and Nearby._cells.is_empty(), "on a sparing device a view outlives a picture, and not %.2f s (%s)" % [Nearby.KEPT, near_kept])
	Screen.sparing = near_spares
	for dot in near_all:
		dot.free()
	await frames(1)
	check(Nearby.around("near_test", Vector3.ZERO, 500.0).is_empty(), "an emptied group answers with nobody")
	# The streets as they are: every car's "is someone ahead of me" is what going through
	# everyone says.
	var near_differ := 0
	var near_blocked := 0
	var near_asks := 0
	var near_left_out := 0
	# (You stand before one of them, so that it is not left to luck whether anyone is.)
	var near_stood: Vector3 = player.global_position
	var near_car: Node3D = _main.traffic.cars()[0]
	player.global_position = near_car.global_position - near_car.global_basis.z * (6.0 + near_car.speed * 0.8) + Vector3.UP * 0.1
	for i in 240:
		await get_tree().physics_frame
		var near_cars: Array[Node] = _main.traffic.cars() + highway.cars()
		for car in near_cars:
			var near_says: bool = car._blocked()  # (first: it is the look that decides whom to leave out)
			var near_truth := _blocked_by_scan(car)
			near_asks += 1
			near_blocked += 1 if near_truth else 0
			near_differ += 0 if near_says == near_truth else 1
			near_left_out += 1 if car.mind._beside or car.mind.shoulders else 0
	player.global_position = near_stood
	player.velocity = Vector3.ZERO
	check(near_differ == 0 and near_blocked > 20 and near_asks - near_blocked > 20, "traffic brakes for exactly who it braked for (%d of %d answers differ; someone ahead %d times, someone beside its turn or shouldered over left out %d times)" % [near_differ, near_asks, near_blocked, near_left_out])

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
	var thirsty_near: Array = Nearby.around(&"on_wheels", thirsty.global_position, 8.0).map(func(c: Node3D) -> String: return "%.1f m off at %.1f m/s, going round %s" % [c.global_position.distance_to(thirsty.global_position), c.speed, c.mind.passing == thirsty])
	check(absf(thirsty.speed) < 0.5, "an empty tank won't pull (%.1f m/s; at %.0v, traffic near: %s)" % [thirsty.speed, thirsty.global_position, thirsty_near])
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
	# (On the pavement: in the lane beside it a passing car throws them, and somebody lying
	# in the street throws no punch in the checks below.)
	player.global_position = Vector3(7.5, 0.15, 25)
	player.velocity = Vector3.ZERO
	_main.terrain.build_near_now(player.global_position)
	await frames(5)

	print("== One kind of person ==")
	# Everyone is the same script; what they are is their role, and the role is data.
	var pp_script: Script = preload("res://core/person.gd")
	# (The guards at a gate are out of town: tests/parts/places.gd. The story's people are
	# there while there is a job to give: tests/parts/missions.gd.)
	var pp_everyone: Array = get_tree().get_nodes_in_group("npc").filter(func(one: Node) -> bool: return one.role not in [&"guard", &"cast"])
	var pp_pedestrians: int = pp_everyone.filter(func(one: Node) -> bool: return one.role == &"pedestrian" and not one.backup).size()
	var pp_outsiders: int = pp_everyone.filter(func(one: Node) -> bool: return one.role == &"pedestrian" and one.backup).size()  # (put out of a car)
	var pp_officers: int = pp_everyone.filter(func(one: Node) -> bool: return one.role == &"officer").size()
	var pp_clerks: int = pp_everyone.filter(func(one: Node) -> bool: return one.role == &"clerk").size()
	check(pp_everyone.all(func(one: Node) -> bool: return one.get_script() == pp_script and one.is_in_group("police") == (one.role == &"officer"))
			and pp_pedestrians == int(_main.region.get("npc_count", 0)) and pp_officers > 0 and pp_pedestrians + pp_outsiders + pp_officers + pp_clerks == pp_everyone.size(),
			"everyone in town is one kind of person, and what they are is their role: %d pedestrians, %d officers and %d clerks, the police being whoever is an officer" % [pp_pedestrians, pp_officers, pp_clerks])
	# What may follow what is said for everything anyone can be doing, and from all of
	# it there is a way back to walking (but from standing at a place of one's own,
	# which is where walking ends).
	var pp_loose: Array = []
	for pp_role: StringName in pp_script.ROLES:
		var pp_may: Dictionary = pp_script.ROLES[pp_role]["may"]
		for pp_doing: String in pp_may:
			for pp_next: String in pp_may[pp_doing]:
				if not pp_may.has(pp_next):
					pp_loose.append("%s: %s after %s" % [pp_role, pp_next, pp_doing])
			if pp_doing != "walk" and pp_doing != "stand" and not pp_may[pp_doing].has("walk"):
				pp_loose.append("%s: no walking after %s" % [pp_role, pp_doing])
	var pp_doings: Array = [pp_script.ROLES[&"pedestrian"]["may"].keys(), pp_script.ROLES[&"officer"]["may"].keys(), pp_script.ROLES[&"clerk"]["may"].keys()]
	check(pp_loose.is_empty() and pp_doings == [["walk", "busy", "flee", "fight", "call", "down", "thrown"], ["walk", "chase", "down", "thrown"], ["walk", "stand", "flee", "call", "down", "thrown"]],
			"each role says what may follow everything its people can be doing, and walking follows all of it (%s; loose ends: %s)" % [pp_doings, pp_loose])
	# (Nothing in the script asks which role someone is: it goes by what the role says.)
	var pp_source: String = FileAccess.get_file_as_string("res://core/person.gd")
	var pp_asks: Array = Array(pp_source.split("\n")).filter(func(line: String) -> bool: return line.contains("role ==") or line.contains("role !=") or line.contains("match role"))
	check(pp_source.length() > 1000 and pp_asks.is_empty(), "no line of the script asks which role someone is (%s)" % [pp_asks])
	# One of each, made by hand, standing still.
	var pp_spot := Vector3(32.5, 0, 22)
	var pp_walker: Node3D = _stander(pp_spot)
	var pp_officer: Node3D = pp_script.new()
	pp_officer.setup(&"officer", _main.region.get("city", {}), Vector2i.ZERO, 0, 1, {"skin": "skin_tan", "speed": 1.6})
	_main.npc_root.add_child(pp_officer)
	pp_officer.set_process(false)
	pp_officer.global_position = pp_spot + Vector3(2, 0, 0)
	check(pp_walker.health == 100.0 and pp_officer.health == 150.0 and pp_officer.is_in_group("npc") and pp_officer.is_in_group("police") and not pp_walker.is_in_group("police")
			and [pp_officer._body.shirt, pp_officer._body.pants, pp_officer._body.cap, pp_officer._body.skin] == ["navy", "dark", "navy", "skin_tan"]
			and pp_walker._body.cap == "" and [pp_officer._lane, pp_officer.speed] == [1.8, 1.6] and [pp_walker._lane, pp_walker.speed] == [1.5, 1.4],
			"a role is how someone starts out: an officer in navy with a cap, 150 health, among the police; what setup is told is theirs alone, and theirs before the role's (the skin, a pace of 1.6)")
	# The same things happen to both, and each goes on to what their role lets follow.
	var pp_asked: Array = [pp_walker.may("flee"), pp_walker.may("chase"), pp_officer.may("flee"), pp_officer.may("fight"), pp_officer.may("chase"), pp_walker.go("chase"), pp_walker.state]
	var pp_did: Array = []
	var pp_beat: Array = []  # is the officer walking the same way round its block after each as before it
	for pp_event in 6:
		var pp_row: Array = []
		for pp_one: Node3D in [pp_walker, pp_officer]:
			pp_one._back_to_walking()
			pp_one.health = 100.0
			pp_one.fighter = pp_event == 3 or pp_event == 5
			var pp_round: Array = [pp_one.direction, pp_one._index]
			match pp_event:
				0: pp_one._on_crime("assault", pp_spot + Vector3(0, 0, 5), player)
				1: pp_one.struck(Vector3(0, 0, 2.5), player)
				2, 3: pp_one.take_hit(10.0, player)
				4, 5: pp_one.take_hit(10.0, pp_walker if pp_one == pp_officer else pp_officer)
			pp_row.append(pp_one.state)
			if pp_one == pp_officer:
				pp_beat.append([pp_one.direction, pp_one._index] == pp_round)
		pp_did.append(pp_row)
	check(pp_asked == [true, false, false, false, true, false, "walk"] and pp_did == [["flee", "walk"], ["flee", "walk"], ["flee", "chase"], ["fight", "chase"], ["flee", "walk"], ["fight", "walk"]]
			and pp_beat == [true, true, true, true, true, true],
			"trouble nearby, a touch from a car, a punch from you (taken, and by a fighter), a punch from someone else (taken, and by a fighter): a pedestrian runs, runs, runs, hits back, runs, hits back; an officer walks on, stands, comes after you twice, walks on twice, the same way round the block throughout (%s; asked: %s)" % [pp_did, pp_asked])
	# Someone already running who is hit again runs on from there: the time starts over.
	pp_walker._back_to_walking()
	pp_walker.health = 100.0
	pp_walker.fighter = false
	pp_walker.flee(pp_spot + Vector3(0, 0, 5))
	pp_walker._state_time = 1.0
	pp_walker.take_hit(10.0, player)
	check(pp_walker.state == "flee" and pp_walker._state_time == pp_walker.FLEE_SECONDS and pp_walker.health == 90.0, "someone running who is hit again runs on from there, for as long again (%s, %.0f s)" % [pp_walker.state, pp_walker._state_time])
	# A touch moves only someone who was walking: not someone already running (their
	# time does not start over), nor someone in a fight. And running ends by itself.
	pp_walker._state_time = 4.0
	var pp_way: Array = [pp_walker.direction, pp_walker._index]
	pp_walker.struck(Vector3(0, 0, 2.5), player)
	var pp_touched: Array = [pp_walker.state, pp_walker._state_time, [pp_walker.direction, pp_walker._index] == pp_way]
	pp_walker._back_to_walking()
	pp_walker.fighter = true
	pp_walker.take_hit(10.0, player)
	pp_walker.struck(Vector3(0, 0, 2.5), player)
	pp_touched.append(pp_walker.state)
	pp_walker.fighter = false
	pp_walker._back_to_walking()
	pp_walker.flee(pp_spot + Vector3(0, 0, 5))
	pp_walker._no_stagger()  # (the blow before that)
	pp_walker._state_time = 0.05
	pp_walker._process(0.1)
	pp_touched.append(pp_walker.state)
	check(pp_touched == ["flee", 4.0, true, "fight", "walk"],
			"a touch from a car moves only someone who was walking: someone running runs on as they were, someone fighting fights on; and when its time is up, running is walking again (%s)" % [pp_touched])
	var pp_ends: Array = []
	for pp_one: Node3D in [pp_walker, pp_officer]:
		pp_one._back_to_walking()
		pp_one.take_hit(500.0, player)
		var pp_down: String = pp_one.state
		pp_one.flee(pp_spot)
		pp_one.take_hit(10.0, player)
		pp_one.struck(Vector3(0, 0, 14), player)
		pp_ends.append([pp_down, pp_one.state, pp_one.may("walk"), pp_one.may("flee"), pp_one.may("thrown")])
		pp_one._back_to_walking()
		pp_one.struck(Vector3(0, 0, 14), player)
		pp_ends.append([pp_one.state, pp_one.may("down"), pp_one.may("walk"), pp_one.go("flee")])
	check(pp_ends == [["down", "down", true, false, false], ["thrown", true, true, false], ["down", "down", true, false, false], ["thrown", true, true, false]],
			"down, anyone stays down whatever else happens, and only walking follows; thrown, down or walking follow, and running is refused (%s)" % [pp_ends])
	pp_walker.free()
	pp_officer.free()
	# Left out of town (by a fight, a throw, a chase), anyone walks back over the ground
	# that is there: someone who gets up and runs, and someone who comes round.
	if _main.world_gen and _main.world_gen.roads:
		var pp_far: Vector3 = _main.world_gen.roads.edges[0]["points"][40]
		var pp_lost: Array = []
		for pp_how in 2:
			var pp_one: Node3D = _stander(pp_far)
			pp_one._back_to_walking()
			if pp_how == 0:
				pp_one.flee(pp_far + Vector3(1, 0, 0))
			else:
				pp_one._abroad = false
				pp_one.take_hit(500.0, player)
				pp_one._state_time = 0.0
			for i in 30:
				pp_one._process(1.0 / 60.0)
			pp_lost.append([pp_one.state, _flat_distance(pp_one.position, pp_far) > (0.5 if pp_how == 0 else 0.15), pp_one.position.y > 1.0, absf(pp_one.position.y - pp_one._footing(pp_one.position)) < 0.01, pp_one._abroad])
			pp_one.free()
		check(pp_lost == [["flee", true, true, true, true], ["walk", true, true, true, true]],
				"left out of town, anyone goes back over the ground that is there, not at the height of the streets: someone who runs, and someone who comes round there (%s)" % [pp_lost])

	print("== The clerk ==")
	# Behind the till of each open shop stands its clerk: a person like anyone, with a
	# place of their own.
	var ck_clock: float = _main.day_night.time_of_day
	_main.day_night.set_time(12.0)
	_main.update_shops()
	await frames(2)
	var ck_wrong: Array = []
	var ck_open := 0
	for c: Dictionary in _main.shop_counters:
		var ck_one: Node3D = _main._clerks.get(c["shop"])
		var ck_its_till: Node3D = _main._find_by_key("shop:%s" % c["shop"])
		if not _main.shop_open(c["hours"], 12.0):
			if ck_one != null:
				ck_wrong.append(c["shop"])
			continue
		ck_open += 1
		if ck_one == null or ck_one.role != &"clerk" or ck_one.state != "stand" or ck_one.is_processing() or not ck_one.visible or not ck_one.is_in_group("npc") or ck_one.is_in_group("police") \
				or ck_one.position.distance_to(c["clerk"]) > 0.01 or absf(angle_difference(ck_one.rotation.y, c["yaw"])) > 0.01 or ck_its_till.keeper != ck_one or not ck_one.posted() or ck_one.block != c["block"]:
			ck_wrong.append(c["shop"])
	var ck_deli: Dictionary = _main.shop_counters.filter(func(c: Dictionary) -> bool: return c["shop"] == "CORNER DELI")[0]
	var ck_who: Node3D = _main._clerks.get("CORNER DELI")
	var ck_till: Node3D = _main._find_by_key("shop:CORNER DELI")
	var ck_count: int = get_tree().get_nodes_in_group("npc").filter(func(one: Node) -> bool: return one.role == &"clerk").size()
	var ck_passer: Node3D = _stander(Vector3(0, 0, 400))
	var ck_no_place: bool = not ck_passer.posted()
	ck_passer.free()
	check(ck_open >= 4 and ck_wrong.is_empty() and ck_count == ck_open + get_tree().get_nodes_in_group("interior").size() and _main._clerks.size() == ck_open and ck_who != null and ck_no_place
			and [ck_who._body.shirt, ck_who._body.pants, ck_who.health, ck_who.notices] == ["teal_dark", "dark", 100.0, 7.0],
			"behind the till of every open shop stands its clerk, facing the door: one of the people of the town, with a place of their own (%d of them at noon; wrong: %s)" % [ck_count, ck_wrong])
	# The way from each one's place to the pavement goes round the counter, not through
	# it, nor through shelves or walls: nothing solid on any stretch of it, either way.
	# (What stands in a shop is there with you at its door: core/rooms.gd. Seen from there.)
	var ck_blocked: Array = []
	var ck_midways: Array = []
	var ck_space := player.get_world_3d().direct_space_state
	var ck_player_was: Vector3 = player.global_position
	for shop: String in _main._clerks:
		var ck_way: Array = _main._clerks[shop]._way
		player.global_position = ck_way[-2] + Vector3.UP * 0.1
		_main.systems["rooms"].settle(ck_way[-2])
		await frames(2)
		for i in ck_way.size() - 1:
			for ends: Array in [[ck_way[i], ck_way[i + 1]], [ck_way[i + 1], ck_way[i]]]:
				if not ck_space.intersect_ray(PhysicsRayQueryParameters3D.create(ends[0] + Vector3.UP * 0.5, ends[1] + Vector3.UP * 0.5, 1)).is_empty():
					ck_blocked.append("%s %d" % [shop, i])
		# (Round the end of the counter midway between it and the wall: from level with the
		# counter's end, as far to the one as to the other.)
		var ck_at: Vector3 = (ck_way[1] + ck_way[2]) * 0.5 + Vector3.UP * 0.5
		var ck_along: Vector3 = (ck_way[1] - ck_way[0]).normalized()
		var ck_hits: Array = [ck_at + ck_along * 5.0, ck_at - ck_along * 5.0].map(func(to: Vector3) -> Dictionary: return ck_space.intersect_ray(PhysicsRayQueryParameters3D.create(ck_at, to, 1)))
		ck_midways.append(-1.0 if ck_hits.any(func(hit: Dictionary) -> bool: return hit.is_empty()) else snappedf(absf(ck_at.distance_to(ck_hits[0]["position"]) - ck_at.distance_to(ck_hits[1]["position"])), 0.01))
	player.global_position = ck_player_was
	await frames(2)
	var ck_out: Vector3 = ck_who._way[-1]
	var ck_ring: Array = ck_who._ring
	var ck_side: float = _flat_distance(ck_ring[0], ck_ring[1])
	check(ck_blocked.is_empty() and ck_midways.all(func(gap: float) -> bool: return gap >= 0.0 and gap < 0.05) and ck_who._way.size() == 6 and absf(_flat_distance(ck_out, ck_who._way[-2]) - (float(_main.region["city"].get("sidewalk_width", 3.0)) - 0.4 - ck_who._lane)) < 0.01
			and _flat_distance(ck_out, ck_who._on_line(ck_out, ck_ring[ck_who._door_side], ck_ring[(ck_who._door_side + 1) % 4])) < 0.001
			and absf(_flat_distance(ck_out, ck_ring[ck_who._door_side]) / ck_side - ck_who._door_along) < 0.001 and ck_who._door_along > 0.1 and ck_who._door_along < 0.9,
			"each one's way out goes round the end of the counter, down the aisle, out at the door and straight onto the round of their block, with nothing solid in it, and round the counter's end midway between it and the wall (blocked: %s; how much nearer the one than the other: %s; the deli's door is %.2f of the way along its side)" % [ck_blocked, ck_midways, ck_who._door_along])
	# (All six shops of Bayport face north. A shop on any side of a block: its clerk's
	# place is indoors, the way comes out on that side's pavement, and they run out to it.)
	var ck_cfg: Dictionary = _main.region.get("city", {})
	var ck_walk: float = float(ck_cfg.get("sidewalk_width", 3.0))
	var ck_inner: float = float(ck_cfg.get("block_size", 40.0)) - ck_walk * 2.0
	var ck_corner := Vector3(float(ck_cfg.get("block_size", 40.0)) + float(ck_cfg.get("road_width", 12.0)) * 1.5 + ck_walk, 0.15, float(ck_cfg.get("block_size", 40.0)) + float(ck_cfg.get("road_width", 12.0)) * 1.5 + ck_walk)
	var ck_middle: Vector3 = ck_corner + Vector3(ck_inner * 0.5, 0, ck_inner * 0.5)
	var ck_sides: Array = []
	for ck_row: Array in [[0.0, Vector3(ck_inner * 0.3, 0, 0)], [-90.0, Vector3(ck_inner, 0, ck_inner * 0.3)], [180.0, Vector3(ck_inner * 0.7, 0, ck_inner)], [90.0, Vector3(0, 0, ck_inner * 0.7)]]:
		var ck_facade: Transform3D = preload("res://core/street_kit.gd").at(ck_corner + ck_row[1], ck_row[0])
		var ck_made: Node3D = pp_script.new()
		ck_made.setup(&"clerk", ck_cfg, Vector2i(1, 1), 0, 1)
		_main.clerk_root.add_child(ck_made)
		ck_made.post(preload("res://core/street_kit.gd").shop_way(5.6).map(func(point: Vector3) -> Vector3: return ck_facade * point), ck_facade.basis.get_euler().y)
		var ck_door: Vector3 = ck_made._way[-2]
		var ck_faces: Vector3 = -ck_made.global_transform.basis.z
		var ck_row_says: Array = [ck_made._door_side, snappedf(ck_made._door_along, 0.01), _flat_distance(ck_made._way[0], ck_middle) < _flat_distance(ck_door, ck_middle) - 5.0,
				absf(_flat_distance(ck_made._way[-1], ck_door) - (ck_walk - 0.4 - ck_made._lane)) < 0.01, _flat_distance(ck_made._way[-1], ck_middle) > _flat_distance(ck_door, ck_middle),
				ck_faces.dot((ck_door - ck_made._way[0]).normalized()) > 0.99]
		ck_made.take_hit(10.0, player)
		ck_made.set_process(false)
		for i in 200:
			ck_made._process(1.0 / 30.0)
			if ck_made._path.is_empty():
				break
		ck_row_says.append_array([ck_made.state, _flat_distance(ck_made.position, ck_made._way[-1]) < 0.01])
		ck_sides.append(ck_row_says)
		ck_made.free()
	# (0.32 of the way along: 3 m of pavement and three tenths of the 34 m of fronts, less the 1.5 m the round is in from the curb, of 37 m.)
	check(ck_sides == [[0, 0.32, true, true, true, true, "flee", true], [1, 0.32, true, true, true, true, "flee", true], [2, 0.32, true, true, true, true, "flee", true], [3, 0.32, true, true, true, true, "flee", true]],
			"a shop on the north, east, south or west side of a block: its clerk stands indoors facing the door, their way comes out straight onto that side's pavement, and they run out to it (%s: side, how far along it, indoors, straight out, onto the pavement, facing the door, then running, out on the pavement)" % [ck_sides])
	# Who notices what: a clerk, what happens in their shop and on its doorstep; not
	# what happens in the street beyond their window, nor behind their back wall. They
	# run from it, and they can tell of it.
	var ck_others: Array = get_tree().get_nodes_in_group("npc").filter(func(one: Node) -> bool: return one != ck_who)
	var ck_were: Array = ck_others.map(func(one: Node) -> String: return one.state)
	for one in ck_others:
		one.state = "down"  # (for this check nobody else on foot can tell of anything)
	var ck_aisle: Vector3 = ck_deli["way"][3]
	var ck_street: Vector3 = ck_out + (ck_out - ck_who._way[-2]).normalized() * 6.0
	var ck_behind: Vector3 = ck_who.position + (ck_who._way[-2] - ck_out).normalized() * 9.0  # (in the wall: no officer sees in there)
	var ck_tells: Array = [_main.wanted.witnessed(ck_aisle), _main.wanted.witnessed(ck_behind), _flat_distance(ck_street, ck_who.position) < 20.0]
	ck_who._on_crime("assault", ck_street, player)
	ck_tells.append(ck_who.state)
	ck_who._on_crime("assault", ck_aisle, player)
	ck_tells.append_array([ck_who.state, ck_who.is_processing(), ck_who.is_crossing()])
	ck_who.state = "down"
	ck_tells.append(_main.wanted.witnessed(ck_aisle))
	ck_who.state = "walk"
	ck_who._take_post()
	for i in ck_others.size():
		ck_others[i].state = ck_were[i]
	check(ck_tells == [true, false, true, "stand", "flee", true, true, false],
			"a clerk notices what happens in their shop, and runs from it and can tell of it; not what happens 9 m behind their wall or across the street, within 20 m as both are (%s)" % [ck_tells])
	# Hit, they run: out at the door and away along their block. Nobody is at the till
	# then. When it is over they walk back, round their own block and in, and serve again.
	var ck_before_till: Vector3 = ck_till.global_position - (ck_deli["door"] as Transform3D).basis.z * 1.2
	ck_before_till.y = 0.3
	player.global_position = ck_before_till
	player.velocity = Vector3.ZERO
	_main.camera_rig.snap_to_target()
	await frames(5)
	player.update_focus()
	var ck_purse: int = GameState.money
	GameState.earn(100)
	var ck_money: int = GameState.money
	var ck_serves: Array = [player.focus == ck_till, ck_till.can_interact(player)]
	player.global_position = ck_deli["way"][1]  # (behind the counter, at its end)
	_face(player, ck_who, 1.2)
	player._punch_cool = 0.0
	var ck_you := _on_what(player)
	var ck_landed: Node3D = player.punch()
	_main.wanted.clear()
	# (Along the pavement, to the end of that side that is further from where it happened.)
	var ck_ends: Array = [ck_ring[ck_who._door_side], ck_ring[(ck_who._door_side + 1) % 4]]
	var ck_runs_to: Vector3 = ck_ring[ck_who._index]
	var ck_away: bool = ck_ends.has(ck_runs_to) and _flat_distance(ck_runs_to, player.global_position) >= maxf(_flat_distance(ck_ends[0], player.global_position), _flat_distance(ck_ends[1], player.global_position))
	player.global_position = ck_before_till
	player.update_focus()
	ck_who.set_process(false)  # (stepped by hand from here)
	seed(4242)
	var ck_went: Array = [ck_who.state]
	var ck_passed := 0  # points of the way come by, in order
	var ck_furthest := 0.0
	var ck_seconds := 0.0
	var ck_refused: Array = []
	for i in 4000:
		ck_who._process(1.0 / 30.0)
		ck_seconds += 1.0 / 30.0
		if ck_who.state != ck_went[-1]:
			ck_went.append(ck_who.state)
		if ck_went.size() == 1 and ck_passed < ck_who._way.size() - 1 and _flat_distance(ck_who.position, ck_who._way[ck_passed + 1]) < 0.01:
			ck_passed += 1
		if ck_who.state == "flee" and ck_refused.is_empty() and ck_who._path.is_empty():
			# Out on the pavement: nobody at the till, nothing to be had there, and
			# nobody to call out what there is or to ask about it.
			player.update_focus()
			var ck_said: int = said.size()
			ck_till.interact(player)
			ck_till.cycle()
			ck_till._greeted = false
			ck_till._look_who_comes()
			ck_refused = [player.focus == ck_till, ck_till.can_interact(player), GameState.money == ck_money, said.size() == ck_said]
		ck_furthest = maxf(ck_furthest, _flat_distance(ck_who.position, ck_deli["clerk"]))
		if ck_who.state == "stand":
			break
	var ck_dice: int = randi()
	seed(4242)
	var ck_no_dice: bool = ck_dice == randi()
	seed(_seed)
	player.update_focus()
	var ck_said_back: int = said.size()
	ck_till._greeted = false
	ck_till._look_who_comes()
	var ck_bought: bool = said.size() == ck_said_back + 1  # (they call out what there is again)
	GameState.money = ck_purse
	check(ck_serves == [true, true] and ck_landed == ck_who and ck_away and ck_went == ["flee", "walk", "stand"] and ck_passed == ck_who._way.size() - 1 and ck_refused == [false, false, true, true]
			and ck_furthest > 15.0 and ck_seconds < 65.0 and ck_bought and ck_who.block == ck_deli["block"] and ck_who.crossings == 0 and ck_no_dice
			and ck_who.position.distance_to(ck_deli["clerk"]) < 0.01 and absf(angle_difference(ck_who.rotation.y, ck_deli["yaw"])) < 0.01 and not ck_who.is_processing()
			and ck_who.health == 100.0 - player.PUNCH_DAMAGE and player.focus == ck_till and ck_till.can_interact(player),
			"punched (you are %s), the clerk runs out round the counter and at the door, as far as %.0f m off along their own block; nobody is at the till meanwhile, to sell, to call out or to ask; %.0f s later they are back behind it and serve again (%s; points of the way passed: %d; away from where it happened: %s; at the till meanwhile: %s; calls out again after: %s; dice thrown: %s)" % [ck_you, ck_furthest, ck_seconds, ck_went, ck_passed, ck_away, ck_refused, ck_bought, not ck_no_dice])
	# From wherever they end up they come back: knocked out at their place; and left on
	# another side of their block, or across the street, the shorter way round.
	var ck_backs: Array = []
	ck_who.take_hit(500.0, player)
	ck_backs.append(ck_who.state)
	ck_who._state_time = 0.0
	var ck_lay: Vector3 = ck_who.position
	var ck_strayed := 0.0
	for i in 600:
		ck_who._process(1.0 / 30.0)
		ck_strayed = maxf(ck_strayed, _flat_distance(ck_who.position, ck_deli["clerk"]))
		if ck_who.state == "stand":
			break
	ck_backs.append_array([ck_who.state, ck_who.health, _flat_distance(ck_lay, ck_deli["clerk"]) < 0.01, ck_strayed < 0.01])
	var ck_d: int = ck_who._door_side
	var ck_far_from: Vector3 = ck_ring[(ck_d + 2) % 4]
	var ck_far_to: Vector3 = ck_ring[(ck_d + 3) % 4]
	# (Half the round from the door is as far along the far side as the door is along
	# its own; a tenth of a side short of that one way round is the shorter, a tenth
	# past it the other.)
	var ck_from: Array = [ck_far_from.lerp(ck_far_to, ck_who._door_along - 0.1), ck_far_from.lerp(ck_far_to, ck_who._door_along + 0.1),
			ck_far_from.lerp(ck_far_to, 0.5) + (ck_far_from - ck_ring[(ck_d + 1) % 4]).normalized() * (ck_who._lane * 2.0 + float(ck_cfg.get("road_width", 12.0))),
			ck_ring[(ck_d + 1) % 4].lerp(ck_far_from, 0.5), ck_far_to.lerp(ck_ring[ck_d], 0.5), ck_ring[ck_d].lerp(ck_ring[(ck_d + 1) % 4], 0.8)]
	var ck_walked: Array = []
	var ck_tended_away := 0  # steps in which the till served with its clerk away
	for ck_start: Vector3 in ck_from:
		ck_who.take_hit(1.0, player)
		ck_who.position = ck_start
		ck_who._back_to_walking()
		var ck_metres := 0.0
		var ck_turned: int = ck_who.direction
		var ck_on_it := false  # (from the first time they are on the round or their way, they stay on it)
		var ck_off := 0.0
		for i in 6000:
			var ck_step_from: Vector3 = ck_who.position
			ck_who._process(1.0 / 30.0)
			ck_metres += _flat_distance(ck_step_from, ck_who.position)
			if ck_who.state == "stand":
				break
			var ck_gap: float = _off_the_way(ck_who)
			ck_on_it = ck_on_it or ck_gap < 0.05
			if ck_on_it:
				ck_off = maxf(ck_off, ck_gap)
			if ck_till.can_interact(player):
				ck_tended_away += 1
		ck_walked.append([ck_who.state, ck_who.block == ck_deli["block"], ck_turned, snappedf(ck_metres / ck_side, 0.1), ck_off < 0.05])
	check(ck_backs == ["down", "stand", 60.0, true, true] and ck_walked.all(func(row: Array) -> bool: return row[0] == "stand" and row[1] and row[4]) and ck_tended_away == 0
			and [ck_walked[0][2], ck_walked[1][2], ck_walked[3][2], ck_walked[4][2]] == [-1, 1, -1, 1]
			and ck_walked[0][3] < 2.4 and ck_walked[1][3] < 2.4 and ck_walked[2][3] < 2.8 and ck_walked[3][3] < 1.7 and ck_walked[4][3] < 1.7 and ck_walked[5][3] < 0.9,  # (that last: 0.48 of a side to the door, and 11 m of way in)
			"knocked out behind the counter they come round there and stay; left elsewhere they walk back the shorter way round their block, on its pavement and then their way in: from just either side of half the round away, from across the street, from the middle of each side next to theirs, and from further along their own (%s; %s: back at their place, on their block, which way round, sides of %.0f m walked, never off the pavement or their way; the till served meanwhile in %d steps)" % [ck_backs, ck_walked, ck_side, ck_tended_away])
	# Run into on the pavement outside their own door (on their way in), they are
	# thrown, get up, and run on along the pavement: not in at the door. Then back.
	# Struck where they stand, and hit again while they run, they run as anyone does.
	ck_who.take_hit(1.0, player)
	ck_who.health = 100.0
	ck_who.position = ck_ring[ck_d].lerp(ck_ring[(ck_d + 1) % 4], ck_who._door_along + 0.05)
	ck_who._back_to_walking()
	var ck_thrown: Array = [ck_who.is_crossing()]
	ck_who.struck((ck_ring[(ck_d + 1) % 4] - ck_ring[ck_d]).normalized() * 8.0, player)
	var ck_went_then: Array = [ck_who.state]
	var ck_in_again := false
	var ck_off_then := 0.0
	for i in 6000:
		ck_who._process(1.0 / 30.0)
		if ck_who.state != ck_went_then[-1]:
			ck_went_then.append(ck_who.state)
		if ck_who.state == "flee":
			ck_in_again = ck_in_again or ck_who._stretch() >= 0 and _flat_distance(ck_who.position, ck_who._way[-1]) > 0.5
			ck_off_then = maxf(ck_off_then, _off_the_way(ck_who))
		if ck_till.can_interact(player) and ck_who.state != "stand":
			ck_tended_away += 1
		if ck_who.state == "stand":
			break
	var ck_still: Array = []
	for i in 3:
		ck_who._body.settle()
		ck_still.append(absf(ck_who._body.foot(0).origin.y - ck_who._body.foot(1).origin.y) < 0.005)  # (both flat on the ground, one of them ahead in some ways to stand)
	ck_who.struck(Vector3(0, 0, 14), player)
	ck_still.append(ck_who.state)
	ck_who._airborne = false
	ck_who._state_time = 0.0
	ck_who._process(1.0 / 30.0)
	ck_who._state_time = 1.0
	ck_who.take_hit(1.0, player)
	ck_still.append_array([ck_who.state, ck_who._state_time == ck_who.FLEE_SECONDS])
	for i in 6000:
		ck_who._process(1.0 / 30.0)
		if ck_who.state == "stand":
			break
	ck_thrown.append_array([ck_went_then, ck_in_again, ck_off_then < 0.05, ck_tended_away, ck_still, ck_who.state])
	check(ck_thrown == [true, ["thrown", "flee", "walk", "stand"], false, true, 0, [true, true, true, "thrown", "flee", true], "stand"],
			"run into on the pavement outside their door, on their way in, a clerk is thrown, gets up and runs on along the pavement, not in at the door, and comes back; standing again their legs are still; struck where they stand they are thrown, and hit while they run they run on for as long again (%s)" % [ck_thrown])
	# Running, they run past their own door: it is walking that brings them in. And
	# walking back along the pavement they are not someone who hails a taxi.
	ck_who.take_hit(1.0, player)
	ck_who.position = ck_far_to.lerp(ck_ring[ck_d], 0.9)
	ck_who._back_to_walking()
	ck_who.flee(ck_far_from)
	for i in 60:
		ck_who._process(1.0 / 30.0)
	var ck_past: Array = [ck_who.state, ck_who.is_crossing(), ck_who._index == (ck_d + 1) % 4, _flat_distance(ck_who.position, ck_ring[ck_d]) > 2.0]
	ck_who._back_to_walking()
	ck_who.position = ck_far_from.lerp(ck_far_to, 0.5)
	ck_who._back_to_walking()
	for one in ck_others:
		one.state = "down"  # (nobody else is there to hail one)
	var ck_fares: Node = _main.taxi_fares
	var ck_cooldown: float = ck_fares.cooldown
	var ck_cab := Node3D.new()
	_main.add_child(ck_cab)
	ck_cab.global_position = ck_who.position + (ck_far_from - ck_ring[(ck_d + 1) % 4]).normalized() * 30.0
	var ck_hails: Array = [ck_who.state, ck_who.visible, ck_who.is_crossing(), ck_fares.state == ck_fares.State.IDLE]
	ck_fares._hail(ck_cab)
	ck_hails.append_array([ck_fares.state == ck_fares.State.IDLE, ck_fares.caller == null, ck_who.is_processing()])
	ck_fares.cooldown = ck_cooldown
	ck_cab.free()
	for i in ck_others.size():
		ck_others[i].state = ck_were[i]
	for i in 6000:
		ck_who._process(1.0 / 30.0)
		if ck_who.state == "stand":
			break
	check(ck_past == ["flee", false, true, true] and ck_hails == ["walk", true, false, true, true, true, true] and ck_who.state == "stand",
			"running, a clerk runs on past the corner onto the side their door is on, and does not turn in; and walking back along the pavement they are not taken for someone who wants a taxi (%s; %s)" % [ck_past, ck_hails])
	# Shut, a shop has nobody in it; open again, the same person.
	var ck_skin: String = ck_who._body.skin
	var ck_skins: Dictionary = {}
	for shop: String in _main._clerks:
		ck_skins[shop] = _main._clerks[shop]._body.skin
	_main.day_night.set_time(3.0)
	_main.update_shops()
	await frames(2)
	var ck_night: Array = [is_instance_valid(ck_who), _main._clerks.has("CORNER DELI"), _main._clerks.has("24H MARKET"), get_tree().get_nodes_in_group("npc").filter(func(one: Node) -> bool: return one.role == &"clerk").size() == _main._clerks.size()]
	_main.day_night.set_time(12.0)
	_main.update_shops()
	await frames(2)
	var ck_again: Node3D = _main._clerks.get("CORNER DELI")
	var ck_same: bool = _main._clerks.keys().all(func(shop: String) -> bool: return _main._clerks[shop]._body.skin == ck_skins.get(shop))
	var ck_looks: Dictionary = {}
	for shop: String in ck_skins:
		ck_looks[ck_skins[shop]] = true
	check(ck_night == [false, false, true, true] and ck_same and ck_looks.size() >= 2 and ck_again != null and ck_again._body.skin == ck_skin and ck_again.health == 100.0 and ck_again.state == "stand" and ck_till.keeper == ck_again and _main._clerks.size() == ck_open,
			"shut, a shop has nobody in it; open again, the same person is behind the till, as they were (%s)" % [ck_night])
	_main.day_night.set_time(ck_clock)
	_main.update_shops()
	await frames(2)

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
	player.get_up()  # (whatever drove by in the meantime)
	_face(player, punched, 1.2)
	var strength: float = player.strength
	punched.look_at(Vector3(player.global_position.x, punched.global_position.y, player.global_position.z))  # (seeing it come: from behind it is worse)
	var you := _on_what(player)
	var landed: Node3D = player.punch()
	check(landed == punched and is_equal_approx(punched.health, 100.0 - player.PUNCH_DAMAGE * strength), "a punch lands on whoever stands in front (%.0f hp left; you are %s)" % [punched.health, you])
	check(punched.state == "flee", "a punched pedestrian runs away (%s)" % punched.state)
	check(bystander.state == "flee", "people who saw it run too (%s)" % bystander.state)
	check(player.punch() == null, "punches need a moment between them")
	while punched._reeling > 0.0:
		await frames(1)  # (a step or two with the blow, first)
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
	GameState.health = 40.0  # (by itself it comes back to a half, no further)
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
	# (In the open street: beside a building there may be a wall between them. The one who
	# was punched used to tell at once, and hid it when the officer could not see.)
	# (And no car comes along there: one that ran you over kept you from hitting anybody.)
	_empty_the_lane(Rect2(-2.0, 25.0, 9.0, 30.0))
	beat.global_position = Vector3(2.5, 0, 34)
	player.global_position = beat.global_position + Vector3(0, 1, 6)
	_main.camera_rig.snap_to_target()
	await frames(5)
	mark.global_position = beat.global_position + Vector3(0, 0, 4)
	mark.visible = true
	_face(player, mark, 1.2)
	# (Officers see by a cone since line 3.1: this one is turned to look at it.)
	beat.look_at(beat.global_position + Vector3.BACK, Vector3.UP)
	player._punch_cool = 0.0
	player.punch()
	check(wanted.stars == 1, "an officer sees the assault: one star (%d)" % wanted.stars)
	await frames(20)
	check(wanted.seen and beat.state == "chase", "and comes after you (%s)" % beat.state)
	GameState.money = 500
	GameState.health = GameState.MAX_HEALTH
	wanted.heat = 6.0
	wanted._set_stars(3)
	wanted.spotted()
	wanted.still = wanted.GIVES_UP_AFTER + 0.1
	var waited := 0
	while wanted.stars > 0 and waited < 900:
		await frames(10)
		waited += 10
	check(wanted.stars == 0 and GameState.money == 500 - 3 * int(_main.region["police"]["fine_per_star"]), "caught: busted, fined per star ($%d left, %.1f s)" % [GameState.money, waited / 60.0])
	check(GameState.health == GameState.MAX_HEALTH, "you stood still for it: from three stars they fire, but not on someone who gives up (%.0f health)" % GameState.health)
	check(not station.is_empty() and _flat_distance(player.global_position, station["pos"]) < 1.0, "out the police station's front door")
	# Wanted, far out of sight: backup comes, then the police give up.
	player.global_position = Vector3(2.5, 0, 22) + Vector3(0, 0, -400)
	_main.terrain.build_near_now(player.global_position)
	_main.camera_rig.snap_to_target()
	wanted.heat = 3.0
	wanted._set_stars(2)
	wanted.spotted()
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

	print("== Cones & the search ==")
	# One officer of our own on the street along x = 0 (a straight run with nothing in
	# the way); everyone else in the police sits this out, out of the group that sees,
	# and nobody calls backup.
	var sr_others: Array = get_tree().get_nodes_in_group("police")
	var sr_ran: Array = sr_others.map(func(one: Node) -> Array: return [one.is_processing(), one.is_physics_processing()])
	for one in sr_others:
		one.remove_from_group("police")
		one.set_process(false)
		one.set_physics_process(false)
		one.global_position += OUT_OF_IT  # (a patrol car that held still in the lane stood between the two)
	wanted.clear()
	wanted._backup_check = 100000.0
	var sr_clock: float = _main.day_night.time_of_day
	_main.day_night.set_time(12.0)
	player.global_position = Vector3(2.5, 0.2, 40)
	player.velocity = Vector3.ZERO
	_main.camera_rig.snap_to_target()
	var sr_cop: Node3D = _main.spawn_cop_at(Vector3(2.5, 0, 30))
	sr_cop.set_process(false)
	sr_cop.look_at(sr_cop.global_position + Vector3.FORWARD, Vector3.UP)  # facing -z, away from you
	await frames(2)
	var sr_at: Vector3 = sr_cop.global_position
	var sr_side := sr_at + Vector3(sin(deg_to_rad(70.0)), 0, -cos(deg_to_rad(70.0))) * 10.0
	check(not wanted.sees(sr_cop, sr_at + Vector3(0, 0, 10)) and wanted.sees(sr_cop, sr_at + Vector3(0, 0, -10)),
			"an officer sees 10 m in front of them, not 10 m behind (the old rule saw all round to 35 m)")
	check(wanted.sees(sr_cop, sr_at + Vector3(0, 0, 2)) and not wanted.sees(sr_cop, sr_side) and not wanted.sees(sr_cop, sr_at + Vector3(0, 0, -50)),
			"right beside them either way; not 70° off to the side, nor past the cone's reach (%.0f m)" % wanted.cone(sr_cop).y)
	var sr_patrol: Node3D = sr_others.filter(func(c: Node) -> bool: return c.get("police") == true)[0]
	# (The weather as it is takes its share too: by day in the clear for these.)
	var sr_night_was: float = Materials.night
	var sr_weather_was: Array = [_main.weather._fog, _main.weather._rain]
	Materials.set_night(0.0)
	_main.weather._fog = 0.0
	_main.weather._rain = 0.0
	var sr_day: Vector2 = wanted.cone(sr_cop)
	var sr_car: Vector2 = wanted.cone(sr_patrol)
	Materials.set_night(1.0)
	var sr_night: float = wanted.cone(sr_cop).y
	Materials.set_night(0.0)
	_main.weather._fog = 1.0
	var sr_fog: float = wanted.cone(sr_cop).y
	Materials.set_night(sr_night_was)
	_main.weather._fog = sr_weather_was[0]
	_main.weather._rain = sr_weather_was[1]
	check(sr_car.x > sr_day.x and sr_car.y > sr_day.y and is_equal_approx(sr_day.y, wanted.SIGHT["on_foot"]["range"]),
			"by day in the clear an officer on foot sees %.0f° to %.0f m; a patrol car's crew wider and further, %.0f° to %.0f m" % [rad_to_deg(sr_day.x) * 2.0, sr_day.y, rad_to_deg(sr_car.x) * 2.0, sr_car.y])
	check(is_equal_approx(sr_night, sr_day.y * wanted.NIGHT_SIGHT) and is_equal_approx(sr_fog, sr_day.y * 0.6), "night and fog shorten it (%.0f m by day, %.0f at night, %.0f in thick fog)" % [sr_day.y, sr_night, sr_fog])
	# The minimap draws each officer's cone as a fan.
	var sr_fan: PackedVector2Array = _main.minimap._cone_points(sr_cop, sr_day, sr_at, 0.0)
	var sr_tip: Vector2 = _main.minimap.to_map(sr_at + Vector3.FORWARD * sr_day.y, sr_at, 0.0)
	check(sr_fan.size() == _main.minimap.CONE_STEPS + 2 and sr_fan[0].distance_to(_main.minimap.to_map(sr_at, sr_at, 0.0)) < 0.01 and sr_fan[1 + _main.minimap.CONE_STEPS / 2].distance_to(sr_tip) < 0.5,
			"the minimap draws an officer's cone: their place, then %d points along its reach, the middle one straight ahead" % (sr_fan.size() - 1))
	# Wanted, behind their back: not seen, and the stars blink.
	wanted.heat = 1.0
	wanted._set_stars(1)
	wanted.spotted()
	wanted.last_seen = sr_at + Vector3(0, 0, -20)
	await frames(20)
	check(wanted.stars == 1 and not wanted.seen, "wanted, 10 m behind an officer who looks the other way: not seen")
	sr_cop.look_at(sr_cop.global_position + Vector3.BACK, Vector3.UP)
	# (With no car between the two of them, who stand in its lane.)
	await _frames_alone(20, Rect2(-2.0, 10.0, 9.0, 60.0))
	check(wanted.seen and _flat_distance(wanted.last_seen, player.global_position) < 0.5, "turned round, they see you, and the police know where you are (seen %s, %.1f m from it)" % [wanted.seen, _flat_distance(wanted.last_seen, player.global_position)])
	# Out of sight, the search: to where you were last seen, not to you.
	sr_cop.look_at(sr_cop.global_position + Vector3.FORWARD, Vector3.UP)
	player.global_position = Vector3(2.5, 0.2, 150)
	player.velocity = Vector3.ZERO
	_main.camera_rig.snap_to_target()
	var sr_mark := Vector3(2.5, sr_at.y, 10)
	wanted.last_seen = sr_mark
	wanted.unseen_time = 0.0
	sr_cop.set_process(true)
	var sr_reached := INF
	var sr_from_you := INF
	for k in 30:
		await frames(10)
		sr_reached = minf(sr_reached, _flat_distance(sr_cop.global_position, sr_mark))
		sr_from_you = minf(sr_from_you, _flat_distance(sr_cop.global_position, player.global_position))
	check(not wanted.seen and sr_reached < 2.0 and sr_from_you > 100.0,
			"out of sight, the officer goes to where you were last seen (came within %.1f m of it) and not to you (never nearer than %.0f m)" % [sr_reached, sr_from_you])
	check(wanted.unseen_time > 4.0 and absf(wanted.search_radius() - (wanted.SEARCH_FROM + wanted.SEARCH_GROWS * wanted.unseen_time)) < 0.01,
			"the search widens the longer you are out of sight (%.0f m after %.1f s)" % [wanted.search_radius(), wanted.unseen_time])
	var sr_wander := 0.0
	var sr_outside := 0.0
	for k in 24:
		await frames(10)
		var sr_off := _flat_distance(sr_cop.global_position, sr_mark)
		sr_wander = maxf(sr_wander, sr_off)
		sr_outside = maxf(sr_outside, sr_off - wanted.search_radius())
	check(sr_wander > 4.0 and sr_outside < 1.0, "and looks round it, inside the circle (as far as %.0f m out, never more than %.1f m past its edge)" % [sr_wander, maxf(sr_outside, 0.0)])
	# Seen again, the clock starts over; then the police give up after the full time.
	var sr_lost_by: float = wanted.unseen_time
	# (They stand still for it: walking on, they would leave you behind their back.)
	sr_cop.set_process(false)
	var sr_ahead_of: Vector3 = -sr_cop.global_transform.basis.z
	sr_ahead_of.y = 0.0
	player.global_position = sr_cop.global_position + sr_ahead_of.normalized() * 2.0 + Vector3(0, 0.2, 0)
	player.velocity = Vector3.ZERO
	await frames(70)  # (a moment's doubt first, since line 3.2)
	sr_cop.set_process(true)
	check(wanted.seen and wanted.unseen_time == 0.0 and wanted.stars == 1, "seen again (after %.1f s out of sight), the time out of sight starts over" % sr_lost_by)
	player.global_position = Vector3(2.5, 0.2, 150)
	player.velocity = Vector3.ZERO
	_main.camera_rig.snap_to_target()
	var sr_gone := 0
	while wanted.stars > 0 and sr_gone < 1500:
		await frames(10)
		sr_gone += 10
	check(wanted.stars == 0 and absf(sr_gone / 60.0 - wanted.LOSE_SECONDS[1]) < 1.5,
			"out of every cone for %.0f s, they give up (after %.1f s)" % [wanted.LOSE_SECONDS[1], sr_gone / 60.0])
	if is_instance_valid(sr_cop):
		sr_cop.free()  # (a backup officer: gone by now unless someone could see them)
	for k in sr_others.size():
		sr_others[k].global_position -= OUT_OF_IT
		sr_others[k].add_to_group("police")
		sr_others[k].set_process(sr_ran[k][0])
		sr_others[k].set_physics_process(sr_ran[k][1])
	wanted.clear()
	wanted._backup_check = 1.0
	_main.day_night.set_time(sr_clock)
	player.global_position = Vector3(2.5, 0, 22)
	player.velocity = Vector3.ZERO
	_main.camera_rig.snap_to_target()
	await frames(5)

	print("== Patrol cars & tickets ==")
	var traffic_node: Node3D = _main.traffic
	var patrols: Array = traffic_node.patrol_cars()
	check(patrols.size() == int(_main.region["police"]["patrol_cars"]) and patrols.all(func(c: Node) -> bool: return c.is_in_group("police")), "patrol cars drive with the traffic (%d)" % patrols.size())
	wanted.clear()
	# (One that can be seen from 8 m behind it: round a corner nobody would tell.)
	var jacked_ones: Array = traffic_node.cars().filter(func(c: Node) -> bool: return not c.police)
	var jacked_seeable: Array = jacked_ones.filter(func(c: Node3D) -> bool: return wanted._clear_line(c.global_position + c.global_transform.basis.z * 8.0, c.global_position))
	var jacked: Node3D = (jacked_seeable if not jacked_seeable.is_empty() else jacked_ones)[0]
	# (Someone who would tell: a clerk, a gang's lookout or the crew of an ambulance does not.)
	var onlooker: Node3D = get_tree().get_nodes_in_group("npc").filter(func(n: Node) -> bool: return not n.is_in_group("police") and n._may.has("call") and n.notices >= 20.0 and not n.posted() and not n.needed)[0]
	# (On from where they are put, not on over the crossing they may have been in the middle
	# of: who is over a road gets across it before they phone, and from here that is far.)
	onlooker.global_position = jacked.global_position + jacked.global_transform.basis.z * 8.0
	onlooker._back_to_walking()
	onlooker.state = "walk"
	player.global_position = jacked.global_position + Vector3(1.5, 0, 0)
	# (The police sit this out. An officer who saw it would know at once, with no call; and one at
	# arm's length arrests you at the car's door, the stars are gone, and nobody phones any more.)
	var jacked_police: Array = get_tree().get_nodes_in_group("police")
	for one: Node in jacked_police:
		one.remove_from_group("police")
	var jacked_seen := []  # of each crime: where, how far off they were, was the way clear, what they were at
	var jacked_note := func(_kind: String, where: Vector3, _by: Node) -> void:
		jacked_seen.append([where, onlooker.global_position.distance_to(where), wanted._clear_line(onlooker.global_position, where), onlooker.state])
	GameState.crime.connect(jacked_note)
	await _take(jacked)
	GameState.crime.disconnect(jacked_note)
	var jacked_told: float = await _phoned_in(onlooker)
	for one: Variant in jacked_police:
		if is_instance_valid(one):
			one.add_to_group("police")
	check(wanted.stars >= 1, "taking a car with people watching is a crime, once one of them has phoned (%d stars after %.1f s; %s %s; where, m off, clear, state: %s)" % [wanted.stars, jacked_told, onlooker.role, onlooker.state, jacked_seen])
	player.exit_vehicle()
	wanted.clear()
	# A chase by car alone: the officers on foot sit this one out, and off the road: one who
	# is held where they ran after you stands in the lane for good, and in the game nobody does
	# (the patrol cars once queued behind two of them until the time was up).
	var on_foot := {}  # (who, and where they were)
	for c in get_tree().get_nodes_in_group("police").filter(func(c: Node) -> bool: return c.get("backup") != null):
		on_foot[c] = c.global_position
		c.set_process(false)
		c.global_position = OUT_OF_IT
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
	wanted.spotted()
	wanted.last_seen = player.global_position
	for car in patrols:
		car._deploy_cool = 0.0  # (left from the checks on patrol cars before)
	var deployed: Node3D = null
	var chase_time := 0
	var chase_from := Engine.get_physics_frames()
	var came_by := []  # (every ten seconds: where each is, for when none comes)
	var sirens := {}  # (whose was heard on the way: one that has lost sight of you looks round without)
	# You are at the corner furthest from both patrol cars, and they come by car alone,
	# 6 m/s through every junction and with the traffic in their way: from 191 m off that
	# took 41 s in one run of this suite and 51 s in the next (132 to 184 m took 22 to
	# 42 s before the cars went by the shortest way). The limit was a minute; it is a
	# minute and a half, counted in steps of the game, which is what the cars drive by.
	while deployed == null and chase_time < 5400 and wanted.stars > 0:
		await frames(10)
		chase_time = Engine.get_physics_frames() - chase_from
		wanted.unseen_time = 0.0  # the cars may need a while to get here
		for car in patrols:
			if car._siren == null or car._siren.playing:
				sirens[car] = true
			if car._deploy_cool > 0.0:
				deployed = car
		# Backup called in on foot while we wait sits it out too (it would get here first),
		# all but those the car that came has just let out.
		for c in get_tree().get_nodes_in_group("police"):
			if c.get("backup") != null and not on_foot.has(c):
				on_foot[c] = c.global_position
				c.set_process(false)
				if deployed == null:
					c.global_position = OUT_OF_IT
		if chase_time % 600 < 10:
			came_by.append(patrols.map(func(c: Node3D) -> String: return "%s %.0f m/s%s" % [_place(c), c.speed, _waits_for(c)]))
	check(patrols.all(func(c: Node) -> bool: return c.state == "chase") and (deployed == null or sirens.has(deployed)), "on a chase, patrol cars turn their sirens on")
	check(deployed != null and deployed.global_position.distance_to(player.global_position) < 20.0, "a patrol car runs you down and stops (%.1f m from you, from %.0f m away in %.1f s; stars %d, health %.0f, you at %s%s)" % [deployed.global_position.distance_to(player.global_position) if deployed else INF, start_gap, chase_time / 60.0, wanted.stars, GameState.health, player.global_position, "" if deployed else "; on the way: %s" % [came_by]])
	var out_of_car := get_tree().get_nodes_in_group("police").filter(func(c: Node) -> bool: return c.get("backup") == true and deployed != null and c.global_position.distance_to(deployed.global_position) < 6.0)
	check(out_of_car.size() >= 2, "and two officers get out (%d)" % out_of_car.size())
	wanted.clear()
	for c in on_foot:
		if is_instance_valid(c):
			c.global_position = on_foot[c]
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
	# Nor anyone on foot in the way: they cross on the cars' red, running one over is a
	# crime, and a driver who is wanted gets no ticket.
	for walker in get_tree().get_nodes_in_group("npc"):
		var walker_from: Vector3 = walker.global_position - junction
		if absf(walker_from.x) < 9.0 and walker_from.z > -12.0 and walker_from.z < 22.0:
			walker.global_position += Vector3(0, 0, 40)  # (down the street, behind the car)
	# Nor any other car standing there, taken or parked: those are not the traffic's.
	for standing in get_tree().get_nodes_in_group("vehicle"):
		var standing_from: Vector3 = standing.global_position - junction
		if standing != ride and absf(standing_from.x) < 9.0 and standing_from.z > -12.0 and standing_from.z < 26.0:
			standing.global_position += Vector3(0, 0, 60)
	# (Gone at the end of this step and not before: put where one of them stood now, the ride
	# runs into it, and is not at the light in time. One go in thirteen had one there.)
	await frames(2)
	var ran_into := {}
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
	# (The light is held: it runs on the clock and the car on physics steps, so on a
	# machine busy enough the light was green again before the car got there.)
	for i in 90:
		traffic_node.signal_time = 14.0
		await get_tree().physics_frame
		for hit in ride.get_slide_collision_count():
			var bump: KinematicCollision3D = ride.get_slide_collision(hit)
			if bump.get_normal().y < 0.5 and bump.get_collider():
				ran_into["%s at %s" % [bump.get_collider(), (bump.get_position() - junction).snappedf(0.1)]] = true
	Input.action_release("move_forward")
	check(GameState.money == 300 - int(_main.region["police"]["red_light_fine"]) and traffic_node.last_ticket == Vector2i(1, 1), "running a red light near a patrol car: a ticket ($%d left; the car ended %s from the junction at %.1f m/s, health %.0f; %d stars; it ran into %s; the patrol car %s it)" % [GameState.money, ride.global_position - junction, ride.speed, ride.health, wanted.stars, ran_into.keys(), "could see" if wanted._clear_line(watcher.global_position, ride.global_position) else "could not see"])
	watcher.global_position = Vector3(-2000, 0, -2000)
	traffic_node._ticket_cool = 0.0
	ride.global_position = junction + Vector3(2.8, 0.6, 16)
	ride.rotation.y = 0.0
	ride.speed = 10.0
	traffic_node.signal_time = 14.0
	traffic_node._in_junction = Vector2i(-1, -1)
	Input.action_press("move_forward")
	for i in 90:
		traffic_node.signal_time = 14.0
		await get_tree().physics_frame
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
	bystander_npc.visible = true  # (with that off they would not wake up by themselves: who is asleep is not there to be hit)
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
	check((bystander_npc.state == "thrown" or bystander_npc.state == "down") and GameState.health < GameState.MAX_HEALTH, "the blast takes people off their feet and hurts you (%s, %.0f health; blast at %s, npc %.1f m, you %.1f m)" % [bystander_npc.state, GameState.health,
		wreck_car.damage.last_blast, bystander_npc.global_position.distance_to(wreck_car.damage.last_blast), player.global_position.distance_to(wreck_car.damage.last_blast)])
	# Three meters from the car the blast is more than a pedestrian has (126 of 100): they
	# are thrown outward and stay down where they land.
	var blast_wait := 0
	while bystander_npc.state == "thrown" and blast_wait < 240:
		await frames(5)
		blast_wait += 5
	var blown := bystander_npc.global_position.distance_to(wreck_car.damage.last_blast)
	check(bystander_npc.state == "down" and blown > 4.0, "someone that close is thrown clear and stays down (%s, %.1f m from the blast, was 3.0)" % [bystander_npc.state, blown])
	blast_wait = 0
	while player.thrown and blast_wait < 240:
		await frames(5)
		blast_wait += 5
	check(not player.thrown, "and you get up again (after %.1f s)" % (blast_wait / 60.0))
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
	# (A wreck left where the ground has gone has been falling: that speed stays behind.)
	wreck_car._lift = -70.0
	wreck_car.on_ground = false
	await frames(5)
	check(not wreck_car.wrecked and wreck_car.global_position.distance_to(wreck_car.home.origin) < 0.5, "out of sight, the wreck is towed home, good as new")
	await frames(30)
	check(not wreck_car.wrecked and wreck_car.health == 100.0, "and it is set down there, not dropped with the speed of the fall it was in (health %.0f)" % wreck_car.health)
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
		check(lowest_depth > 0.0, "the boat never runs onto land (shallowest %.1f m of water, you %.0f)" % [lowest_depth, GameState.health])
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
		if shallows <= 0.0:
			print("  (the shallows were to be at %s, the boat is at %s, turned %.2f, %.1f m/s; you at %s, landing %s, health %.0f)" % [shallow_spot, boat.global_position, boat.rotation.y, boat.speed, player.global_position, shallow_landing, GameState.health])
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

	# Nobody else goes in. An officer chases you to the water's edge and stops. (Down the
	# coast from the pier: beside it, the pier is how an officer gets nearest to you.)
	var edge_shore := _shore_near(gen, swim_pier + Vector3(-seaward.z, 0, seaward.x) * 60.0)
	var edge_out := (swim_pier + Vector3(-seaward.z, 0, seaward.x) * 60.0 - edge_shore) * Vector3(1, 0, 1)
	edge_out = edge_out.normalized()
	var afloat := edge_shore + edge_out * 14.0
	player.global_position = Vector3(afloat.x, the_sea.level - player.FLOAT_DEPTH, afloat.z)
	player.velocity = Vector3.ZERO
	_main.terrain.build_near_now(afloat)
	_main.camera_rig.snap_to_target()
	await frames(10)
	var officer: Node3D = _main.spawn_cop_at(edge_shore - edge_out * 12.0)
	wanted.heat = 1.0
	wanted._set_stars(1)
	wanted.spotted()
	wanted.last_seen = player.global_position
	var wettest := 0.0
	for i in 480:
		await get_tree().physics_frame
		if not is_instance_valid(officer):
			var police_boat: Node3D = _main.systems["response"].boat
			check(false, "the officer who chases you to the water's edge stays there (gone after %d steps; %d stars, seen %s, $%d of $%d, health %.0f, energy %.0f, swimming %s, you at %s, the police boat %s)" % [i, wanted.stars, wanted.seen, GameState.money, swim_money, GameState.health, GameState.energy, player.swimming, player.global_position, "%.0f m off" % police_boat.global_position.distance_to(player.global_position) if is_instance_valid(police_boat) else "not out"])
			officer = _main.spawn_cop_at(edge_shore)
		wettest = maxf(wettest, the_sea.over_ground(officer.global_position.x, officer.global_position.z))
	var short_of_you := _flat_distance(officer.global_position, player.global_position)
	check(_main.systems["response"].boat == null, "no police boat in this run")
	check(player.swimming and wanted.stars == 1 and wanted.seen and wettest <= officer.WADE_DEPTH + 0.05 and _flat_distance(officer.global_position, edge_shore) < 4.0, "an officer chases you to the water's edge and stops there (in %.2f m of water at most, %.1f m short of you)" % [wettest, short_of_you])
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
	wanted.spotted()
	var pier_yaw: float = _main.pier.get_meta("mooring")["yaw"]
	var pier_dir := Vector3(-sin(pier_yaw), 0, -cos(pier_yaw))
	player.global_position = swim_pier - pier_dir * 2.0 + Vector3(0, 0.2, 0)
	player.velocity = Vector3.ZERO
	var pier_foot := swim_pier - pier_dir * 30.0
	officer.global_position = Vector3(pier_foot.x, 0, pier_foot.z)
	# (Seen out there, and turned to look up the pier at you: since line 3.1 an officer
	# sees only what is in front of them and within reach (less after dark), and one who
	# does not see you searches where you were last seen, which was in the water off the
	# beach.)
	wanted.last_seen = player.global_position
	officer.look_at(Vector3(player.global_position.x, officer.global_position.y, player.global_position.z), Vector3.UP)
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
	_empty_the_lane(Rect2(-2.0, 7.0, 9.0, 30.0))
	player.global_position = Vector3(2.5, 0, 22)
	player.velocity = Vector3.ZERO
	_main.terrain.build_near_now(player.global_position)
	_main.camera_rig.snap_to_target()
	await frames(5)
	check(not player.swimming and player.is_on_floor(), "put back on the street you stand again")

	print("== Ways on foot ==")
	var WaysScript: GDScript = load("res://core/ways.gd")
	# A way made by hand: three points in a row and one joined to nothing.
	var tiny: RefCounted = WaysScript.new()
	var tiny_a: int = tiny.add(Vector3(0, 0, 0), WaysScript.STREET)
	var tiny_b: int = tiny.add(Vector3(10, 0, 0), WaysScript.STREET)
	var tiny_c: int = tiny.add(Vector3(10, 0, 10), WaysScript.STREET)
	tiny.add(Vector3(100, 0, 100), WaysScript.STREET)
	tiny.join(tiny_a, tiny_b)
	tiny.join(tiny_b, tiny_c)
	var tiny_route: PackedVector3Array = tiny.route(Vector3(-1, 0, 0), Vector3(10, 0, 11))
	check(tiny_route == PackedVector3Array([Vector3(0, 0, 0), Vector3(10, 0, 0), Vector3(10, 0, 10)]) and is_equal_approx(WaysScript.length(Vector3(-1, 0, 0), tiny_route, Vector3(10, 0, 11)), 22.0), "a way is the points to pass through, in order (%d points, %.0f m)" % [tiny_route.size(), WaysScript.length(Vector3(-1, 0, 0), tiny_route, Vector3(10, 0, 11))])
	check(tiny.route(Vector3(-1, 0, 0), Vector3(99, 0, 99)).is_empty() and WaysScript.new().route(Vector3.ZERO, Vector3.ONE).is_empty(), "where there is no way, there are no points")
	var tiny_wall := func(from: Vector3, to: Vector3) -> bool: return from != Vector3.ZERO and to != Vector3.ZERO
	var tiny_never := func(_from: Vector3, _to: Vector3) -> bool: return false
	check(tiny.route(Vector3(4, 0, 0), Vector3(10, 0, 11), tiny_wall) == PackedVector3Array([Vector3(10, 0, 0), Vector3(10, 0, 10)]), "the nearest point out of reach, a way starts at the next nearest")
	check(tiny.route(Vector3(4, 0, 0), Vector3(10, 0, 11), tiny_never).size() == 3, "and with nothing in reach, at the nearest all the same")
	# The ways of the region.
	var ways: RefCounted = _main.ways_on_foot
	var ways_centre := Vector3(78, 0, 78)
	var ways_kinds := [0, 0, 0, 0]
	for kind in ways.kinds:
		ways_kinds[kind] += 1
	var ways_cut_off := 0
	for point in ways.points:
		ways_cut_off += 1 if ways.route(ways_centre, point).is_empty() else 0
	check(ways_kinds[WaysScript.STREET] == 20 and ways_kinds[WaysScript.ROAD] > 300 and ways_kinds[WaysScript.DECK] > 40 and ways_kinds[WaysScript.PIER] >= 2 and ways_cut_off == 0, "streets, roads, bridges and the pier are one set of ways, and every point of it can be reached from the city (%d points: %s; %d cut off)" % [ways.points.size(), ways_kinds, ways_cut_off])
	# How far each town is along the roads themselves: a way to it is no longer.
	var CityBuilderScript: GDScript = load("res://core/city_builder.gd")
	var road_far: Array[float] = []
	for node in net.nodes:
		road_far.append(INF)
	for gate in CityBuilderScript.gates(_main.city_cfg):
		var gate_at := Vector3(gate["pos"].x, 0, gate["pos"].y)
		for n in net.nodes.size():
			if net.nodes[n].distance_to(gate["pos"]) < 1.0:
				road_far[n] = WaysScript.length(ways_centre, ways.route(ways_centre, gate_at), gate_at)
	for turn in net.nodes.size():
		for road in net.edges:
			var road_line: PackedVector3Array = road["points"]
			var road_length := 0.0
			for k in range(1, road_line.size()):
				road_length += road_line[k].distance_to(road_line[k - 1])
			road_far[road["b"]] = minf(road_far[road["b"]], road_far[road["a"]] + road_length)
			road_far[road["a"]] = minf(road_far[road["a"]], road_far[road["b"]] + road_length)
	var ways_towns := 0
	var ways_longest_street := 0.0
	var ways_longest_step := 0.0
	var ways_worst_detour := 0.0
	var ways_worst_against_road := 0.0
	for ways_town in net.settlements:
		var town_at := Vector3(ways_town["center"].x, 0, ways_town["center"].y)
		var to_town: PackedVector3Array = ways.route(ways_centre, town_at)
		if to_town.is_empty() or Vector2(to_town[-1].x, to_town[-1].z).distance_to(ways_town["center"]) > 1.0:
			continue
		ways_towns += 1
		for k in range(1, to_town.size()):
			var step_length := to_town[k].distance_to(to_town[k - 1])
			if gen.city_rect.has_point(Vector2(to_town[k].x, to_town[k].z)) and gen.city_rect.has_point(Vector2(to_town[k - 1].x, to_town[k - 1].z)):
				ways_longest_street = maxf(ways_longest_street, step_length)
			else:
				ways_longest_step = maxf(ways_longest_step, step_length)
		var town_far: float = WaysScript.length(ways_centre, to_town, town_at)
		ways_worst_detour = maxf(ways_worst_detour, town_far / ways_centre.distance_to(town_at))
		for n in net.nodes.size():
			if net.nodes[n].distance_to(ways_town["center"]) < 1.0:
				ways_worst_against_road = maxf(ways_worst_against_road, town_far / road_far[n])
	check(ways_towns == net.settlements.size() and ways_longest_street < 60.0 and ways_longest_step < 8.0 * WaysScript.ROAD_EVERY + 4.0 and ways_worst_against_road > 0.9 and ways_worst_against_road < 1.01, "there is a way from the city to the middle of every town, no longer than the roads there (%d of %d towns; at worst %.3f of the road's length, and %.1f times the straight line; longest step %.0f m in the streets, %.0f m outside)" % [ways_towns, net.settlements.size(), ways_worst_against_road, ways_worst_detour, ways_longest_street, ways_longest_step])
	var ways_pier_start: Vector3 = _main.pier.get_meta("start")
	var ways_pier_end: Vector3 = _main.pier.get_meta("end")
	var to_pier: PackedVector3Array = ways.route(ways_centre, ways_pier_end)
	var pier_first := -1
	var pier_longest := 0.0
	for k in to_pier.size():
		if ways.kinds[ways.nearest(to_pier[k])] != WaysScript.PIER:
			continue
		if pier_first < 0:
			pier_first = k
		pier_longest = maxf(pier_longest, to_pier[k].distance_to(to_pier[k - 1]))
	var pier_by_its_gate := false
	for gate in CityBuilderScript.gates(_main.city_cfg):
		var gate_to_end: Vector2 = Vector2(ways_pier_end.x, ways_pier_end.z) - gate["pos"]
		if pier_first > 0 and Vector2(to_pier[pier_first - 1].x, to_pier[pier_first - 1].z).distance_to(gate["pos"]) < 0.01 and gate["dir"].dot(gate_to_end.normalized()) > 0.99:
			pier_by_its_gate = true
	check(pier_by_its_gate and to_pier[-1] == ways_pier_end and to_pier.size() - pier_first >= 2 and pier_longest <= WaysScript.PIER_EVERY + 0.01, "the way to the pier's end leaves the city by the gate the pier runs out from, with a point every %.0f m of it at most (%d points of the pier, %.1f m apart at most)" % [WaysScript.PIER_EVERY, to_pier.size() - pier_first, pier_longest])
	# The bridge nearest the city: where the road is over water, and the banks beside it.
	var ways_road: Dictionary = net.edges[0]
	var ways_line: PackedVector3Array = ways_road["points"]
	var ways_wet: Array[int] = []
	for k in ways_line.size():
		if ways_road["deck"][k] == 1 and gen.height(ways_line[k].x, ways_line[k].z) < gen.sea_level - 0.4:
			ways_wet.append(k)
	var ways_deck: Array[int] = []
	for k in ways_line.size():
		if ways_road["deck"][k] == 1:
			ways_deck.append(k)
	# (The road on the ground at each end of the deck, where it can be stepped onto.)
	var ways_near_end: Vector3 = ways_line[ways_deck[0] - 1]
	var ways_far_end: Vector3 = ways_line[ways_deck[-1] + 1]
	var over_bridge: PackedVector3Array = ways.route(ways_near_end, ways_far_end)
	var ways_decks := 0
	for point in over_bridge:
		var at: int = ways.nearest(point)
		ways_decks += 1 if ways.kinds[at] == WaysScript.DECK and point.y > gen.sea_level + 2.0 else 0
	check(ways_wet.size() >= 8 and ways_decks >= ways_wet.size(), "the way over the river is the bridge's deck (%d points of it, over %d points of water)" % [ways_decks, ways_wet.size()])
	# An officer on one bank, you on the other, the bridge to the side of you both.
	var ways_along := (ways_far_end - ways_near_end) * Vector3(1, 0, 1)
	var ways_side := Vector3(-ways_along.z, 0, ways_along.x).normalized() * 14.0
	var ways_bank: Vector3 = ways_near_end + ways_side
	var ways_you: Vector3 = ways_far_end + ways_side
	ways_bank.y = gen.height(ways_bank.x, ways_bank.z)
	ways_you.y = gen.height(ways_you.x, ways_you.z)
	player.global_position = ways_you + Vector3(0, 0.3, 0)
	player.velocity = Vector3.ZERO
	_main.terrain.build_near_now(ways_you)
	_main.camera_rig.snap_to_target()
	await frames(10)
	# (The checks from here on are each about one officer's way: the others stand still
	# and nobody is called, or one of them gets to you first and the chase is over.)
	var held: Array = get_tree().get_nodes_in_group("police").filter(func(one: Node) -> bool: return one.get("backup") != null)
	for one in held:
		one.set_process(false)
	wanted._backup_check = 100000.0
	var ways_cop: Node3D = _main.spawn_cop_at(ways_bank)
	var ways_standing := 0
	var ways_not := ""
	for k in ways.points.size():
		var ways_ground: float = ways_cop._footing(ways.points[k])
		# (Half a metre: a gate with no road out of it is 30 cm above the ground beyond.)
		if not is_nan(ways_ground) and absf(ways_ground - ways.points[k].y) < 0.5:
			ways_standing += 1
		else:
			ways_not += " %s (kind %d): %.2f" % [ways.points[k], ways.kinds[k], ways_ground]
	check(ways_standing == ways.points.size(), "an officer can stand on every point of the ways (%d of %d%s)" % [ways_standing, ways.points.size(), ways_not])
	var ways_high := Vector3.ZERO
	var ways_clearance := 0.0
	for k in ways.points.size():
		var ways_under_it: float = maxf(gen.height(ways.points[k].x, ways.points[k].z), gen.sea_level)
		if ways.kinds[k] == WaysScript.DECK and ways.points[k].y - ways_under_it > ways_clearance:
			ways_clearance = ways.points[k].y - ways_under_it
			ways_high = ways.points[k]
	check(ways_clearance > 10.0 and is_equal_approx(ways_cop._footing(ways_high), ways_high.y), "on a high bridge the deck is the ground (%.1f m over what is under it)" % ways_clearance)
	var ways_water_between := 0
	for k in 40:
		var ways_spot: Vector3 = ways_bank.lerp(ways_you, k / 39.0)
		ways_water_between += 1 if the_sea.over_ground(ways_spot.x, ways_spot.z) > ways_cop.WADE_DEPTH else 0
	check(ways_water_between > 20 and not ways_cop._can_go(ways_bank, ways_you) and ways_cop._can_go(ways_bank, ways_near_end), "from the bank the straight line to you is water, and the road is in reach (%d of 40 steps wet, %.0f m apart)" % [ways_water_between, ways_bank.distance_to(ways_you)])
	wanted.heat = 1.0
	wanted._set_stars(1)
	wanted.spotted()
	var ways_wettest := 0.0
	var ways_on_deck := 0
	var ways_took := 0
	var ways_gap := INF
	for i in 2400:
		await get_tree().physics_frame
		# (This is about the way there, not about losing them: the chase is kept alive.)
		wanted.unseen_time = 0.0
		wanted.last_seen = ways_you
		var ways_under: float = the_sea.over_ground(ways_cop.global_position.x, ways_cop.global_position.z)
		if ways_under > 1.0 and absf(ways_cop.global_position.y - net.road_height(ways_cop.global_position.x, ways_cop.global_position.z)) < 0.1:
			ways_on_deck += 1
		ways_wettest = maxf(ways_wettest, the_sea.depth(ways_cop.global_position))
		ways_took = i
		ways_gap = _flat_distance(ways_cop.global_position, player.global_position)
		if ways_gap < 4.0 or wanted.stars == 0:
			break
	check(ways_gap < 4.0 and ways_on_deck > 300 and ways_wettest <= ways_cop.WADE_DEPTH + 0.05, "the officer goes round by the bridge and reaches you (%.1f s, %d steps on the deck over deep water, never in more than %.2f m of it, %.1f m from you)" % [ways_took / 60.0, ways_on_deck, ways_wettest, ways_gap])
	wanted.clear()
	ways_cop.queue_free()
	# The pier: from the beach beside it, straight at you is water.
	var pier_out := ((ways_pier_end - ways_pier_start) * Vector3(1, 0, 1)).normalized()
	var pier_across := Vector3(-pier_out.z, 0, pier_out.x)
	var pier_beach: Vector3 = ways_pier_start + pier_across * 35.0
	var pier_you: Vector3 = ways_pier_start + pier_out * 19.0
	player.global_position = pier_you + Vector3(0, 0.2, 0)
	player.velocity = Vector3.ZERO
	_main.terrain.build_near_now(pier_you)
	_main.camera_rig.snap_to_target()
	await frames(10)
	var pier_cop: Node3D = _main.spawn_cop_at(pier_beach)
	pier_beach.y = pier_cop._footing(pier_beach)
	var pier_straight: bool = pier_cop._can_go(pier_beach, pier_you)
	wanted.heat = 1.0
	wanted._set_stars(1)
	wanted.spotted()
	var pier_wettest := 0.0
	var pier_gap := INF
	var pier_took := 0
	for i in 1200:
		await get_tree().physics_frame
		wanted.unseen_time = 0.0
		wanted.last_seen = pier_you
		pier_wettest = maxf(pier_wettest, the_sea.depth(pier_cop.global_position))
		pier_gap = _flat_distance(pier_cop.global_position, player.global_position)
		pier_took = i
		if pier_gap < 4.0 or wanted.stars == 0:
			break
	check(not pier_straight and pier_gap < 4.0 and pier_wettest <= pier_cop.WADE_DEPTH + 0.05, "from the beach beside the pier the officer comes out along it to you (%.1f s, never in more than %.2f m of water, %.1f m from you)" % [pier_took / 60.0, pier_wettest, pier_gap])
	# In the water on the far side of it: the way ends on the planks beside you.
	wanted.clear()
	pier_cop.queue_free()
	var pier_afloat: Vector3 = ways_pier_start + pier_out * 22.0 - pier_across * 5.0
	player.global_position = Vector3(pier_afloat.x, gen.sea_level, pier_afloat.z)
	player.velocity = Vector3.ZERO
	await frames(10)
	pier_cop = _main.spawn_cop_at(pier_beach)
	wanted.heat = 1.0
	wanted._set_stars(1)
	wanted.spotted()
	for i in 900:
		await get_tree().physics_frame
		wanted.unseen_time = 0.0
		wanted.last_seen = player.global_position
	var pier_beside := _flat_distance(pier_cop.global_position, player.global_position)
	check(pier_beside < 6.0 and absf(pier_cop.global_position.y - ways_pier_end.y) < 0.05 and the_sea.over_ground(pier_cop.global_position.x, pier_cop.global_position.z) > pier_cop.WADE_DEPTH, "with you in the water beside the pier, the officer stands on the planks above you (%.1f m from you, over %.2f m of water)" % [pier_beside, the_sea.over_ground(pier_cop.global_position.x, pier_cop.global_position.z)])
	wanted.clear()
	pier_cop.queue_free()
	# (You stay out on the pier for the rest: further from the streets than any officer sees.)
	player.global_position = pier_you + Vector3(0, 0.2, 0)
	player.velocity = Vector3.ZERO
	await frames(5)
	# Someone on dry land past the water is gone round to, however near the bank straight
	# ahead gets. (A pier of two points for this: the real one ends a way too near you.)
	var plan_cop: Node3D = _main.spawn_cop_at(pier_beach)
	plan_cop.set_process(false)
	plan_cop.global_position = pier_beach
	var plank_far: Vector3 = ways_pier_start + pier_out * 24.0
	var two_points: RefCounted = WaysScript.new()
	two_points.join(two_points.add(ways_pier_start, WaysScript.PIER), two_points.add(ways_pier_end, WaysScript.PIER))
	_main.ways_on_foot = two_points
	var past_water: Array[Vector3] = plan_cop._plan_route(plank_far)
	_main.ways_on_foot = ways
	var bank_gap := _flat_distance(plan_cop._as_far_as(pier_beach, plank_far), plank_far)
	check(bank_gap > 1.0 and bank_gap < 23.0 and PackedVector3Array(past_water) == PackedVector3Array([ways_pier_start, plank_far]), "someone on dry land past the water is gone round to, though the bank is nearer them than the way's end (bank %.1f m from them, the way's end 24 m: %s)" % [bank_gap, past_water])
	# In the streets: plans made standing still, each read whole.
	plan_cop.global_position = Vector3(10, 0, 52)
	var round_corner: Array[Vector3] = plan_cop._plan_route(Vector3(52, 0, 70))
	check(not wanted._clear_line(Vector3(10, 0, 52), Vector3(52, 0, 70)) and PackedVector3Array(round_corner) == PackedVector3Array([Vector3(52, 0, 52), Vector3(52, 0, 70)]), "round a corner, the way does not start at the corner behind them (%s)" % [round_corner])
	plan_cop.global_position = Vector3(30, 0, 52)
	var short_of_corner: Array[Vector3] = plan_cop._plan_route(Vector3(52, 0, 96))
	check(PackedVector3Array(short_of_corner) == PackedVector3Array([Vector3(52, 0, 52), Vector3(52, 0, 96)]), "nor run on to the corner past you (%s)" % [short_of_corner])
	plan_cop._route.assign([Vector3(52, 0, 52), Vector3(104, 0, 52), Vector3(104, 0, 60)])
	var doubled_back: Array[Vector3] = plan_cop._plan_route(Vector3(0, 0, 70))
	check(PackedVector3Array(doubled_back) == PackedVector3Array([Vector3(0, 0, 52), Vector3(0, 0, 70)]), "on their way to a corner when you double back, they turn where they are (%s)" % [doubled_back])
	# A chase that starts again does not go on from the old one's plan. You are out of
	# sight, last seen round the corner.
	# (So whoever of the police is about where you are, a patrol car, or a boat that came while
	# you were in the water, is none of them for as long as this takes.)
	var onlookers: Array = get_tree().get_nodes_in_group("police").filter(func(one: Node3D) -> bool: return one != plan_cop and _flat_distance(one.global_position, player.global_position) < 130.0)
	for one: Node3D in onlookers:
		one.remove_from_group("police")
	print("  (police about the pier: %s)" % [onlookers.map(func(one: Node3D) -> String: return "%s, %.0f m" % [one.get_script().resource_path.get_file(), _flat_distance(one.global_position, player.global_position)])])
	var seen_at := Vector3(52, 0, 70)
	plan_cop.global_position = Vector3(10, 0, 52)
	plan_cop._route.assign([Vector3(156, 0, 156), Vector3(156, 0, 104), Vector3(156, 0, 100)])
	plan_cop._route_timer = 0.0
	wanted.heat = 1.0
	wanted._set_stars(1)
	wanted.spotted()
	wanted.unseen_time = 0.0
	wanted.last_seen = seen_at
	plan_cop.set_process(true)
	for i in 12:
		await get_tree().process_frame
		wanted.unseen_time = 0.0
		wanted.last_seen = seen_at
	check(not wanted.seen and not plan_cop._route.is_empty() and plan_cop._route[0] == Vector3(52, 0, 52), "a chase that starts again plans from where they stand, not from the last one's way (heading for %s; seen: %s)" % [plan_cop._route[0] if not plan_cop._route.is_empty() else Vector3.INF, wanted.seen])
	# An officer standing where you were last seen does not keep the others from planning.
	plan_cop.global_position = seen_at
	plan_cop._route.clear()
	for i in 5:
		await get_tree().process_frame
		wanted.unseen_time = 0.0
		wanted.last_seen = seen_at
	var late_cop: Node3D = _main.spawn_cop_at(Vector3(10, 0, 52))
	for i in 30:
		await get_tree().process_frame
		wanted.unseen_time = 0.0
		wanted.last_seen = seen_at
	var late_run := _flat_distance(late_cop.global_position, Vector3(10, 0, 52))
	check(_flat_distance(plan_cop.global_position, seen_at) < 1.0 and late_run > 1.0, "an officer standing where you were last seen leaves the others their turn to plan (the one who came later has run %.1f m)" % late_run)
	wanted.clear()
	plan_cop.queue_free()
	late_cop.queue_free()
	for one in onlookers:
		if is_instance_valid(one):
			one.add_to_group("police")
			if one.get("water"):
				one.queue_free()  # (or you come down on its deck below, not in the water)
	for one in held:
		if is_instance_valid(one):
			one.set_process(true)
	wanted._backup_check = 1.0
	player.global_position = Vector3(2.5, 0, 22)
	player.velocity = Vector3.ZERO
	_main.terrain.build_near_now(player.global_position)
	_main.camera_rig.snap_to_target()
	await frames(5)
	print("== Injuries ==")
	var Injury := preload("res://core/injury.gd")
	check(Injury.landing(sqrt(40.0 * 3.0)) == 0.0 and Injury.landing(6.5) == 0.0, "a 3 m drop and a jump cost nothing")
	check(absf(Injury.landing(sqrt(40.0 * 6.0)) - 40.4) < 0.5 and Injury.landing(sqrt(40.0 * 12.0)) > 95.0, "a 6 m drop costs 40, a 12 m drop nearly everything (%.1f, %.1f)" % [Injury.landing(sqrt(40.0 * 6.0)), Injury.landing(sqrt(40.0 * 12.0))])
	check(Injury.hit(3.0) == 0.0 and Injury.hit(8.0) == 25.0 and Injury.hit(23.0) == 100.0, "a hit at walking pace is a nudge, at 8 m/s it costs 25, at 23 m/s a pedestrian's all")
	var tossed := Injury.toss(Vector3(10, -4, 0))
	check(tossed.is_equal_approx(Vector3(11, 3, 0)) and Injury.toss(Vector3(0, 0, 40)).y == 6.0, "a blow sends you on ahead of what hit you and a little up, never high (%s)" % tossed)
	check(Injury.pitch(Vector3(10, -4, 0)).is_equal_approx(Vector3(8, 3, 0)), "thrown off what you ride you keep most of your speed, no more")

	# Falls: a landing hurts by the speed you land at.
	var inj_street := Vector3(2.5, 0, 22)
	# (Through Audio, as the game gets it: `load` only finds a sound that has been imported,
	# which a fresh checkout, and so CI, has not.)
	var inj_thud: AudioStream = Audio.stream("sounds/thud.wav")
	# That spot is in a traffic lane. Traffic stands still for the falls, and no car is left
	# on the spot: on CI one was once, the jump ended on its bonnet (landing at 2.5 m/s),
	# and being run into cost the 7 health the next two checks then found missing.
	var inj_held: Array = _traffic_stands_still(inj_street)
	await frames(2)
	GameState.health = GameState.MAX_HEALTH
	var inj_jump: float = await _drop(player, inj_street, 1.06)
	var inj_low: float = await _drop(player, inj_street, 3.0)
	check(GameState.health == GameState.MAX_HEALTH and inj_jump < Injury.LANDING_FREE and inj_low > 10.5 and inj_low < Injury.LANDING_FREE - 0.1, "a jump's height and a 3 m drop cost nothing (landing at %.2f and %.2f m/s)" % [inj_jump, inj_low])
	var inj_thuds := _sounds(inj_thud)
	_main.camera_rig._shake = 0.0
	var inj_mid: float = await _drop(player, inj_street, 6.0)
	var inj_mid_cost: float = GameState.MAX_HEALTH - GameState.health
	check(absf(inj_mid_cost - Injury.landing(sqrt(40.0 * 6.0))) < 2.0 and is_equal_approx(inj_mid_cost, Injury.landing(inj_mid)) and not player.thrown, "a 6 m drop costs about 40 and you keep your feet (%.1f, landing at %.2f m/s)" % [inj_mid_cost, inj_mid])
	check(_sounds(inj_thud) > inj_thuds and _main.camera_rig._shake > 0.0, "and you hear and feel it (shake %.2f)" % _main.camera_rig._shake)
	GameState.health = GameState.MAX_HEALTH
	var inj_high: float = await _drop(player, inj_street, 12.0)
	check(GameState.health > 0.0 and GameState.health < 6.0, "a 12 m drop leaves you barely alive (%.1f health, landing at %.2f m/s)" % [GameState.health, inj_high])
	_traffic_drives_on(inj_held)
	GameState.health = GameState.MAX_HEALTH
	_main.terrain.build_near_now(afloat)
	player.global_position = Vector3(afloat.x, the_sea.level + 12.0, afloat.z)
	player.velocity = Vector3.ZERO
	var inj_dive := 0
	while not player.swimming and inj_dive < 300:
		await get_tree().physics_frame
		inj_dive += 1
	await frames(90)
	check(player.swimming and GameState.health == GameState.MAX_HEALTH, "the same 12 m into water deep enough to swim in costs nothing")
	# Water you can only just float in: the bottom is reached in the same step as the
	# surface, and it still costs nothing.
	var inj_neck := Vector3.INF
	for inj_step in 80:
		var inj_try: Vector3 = shore + seaward * (inj_step * 0.25)
		var inj_deep: float = the_sea.over_ground(inj_try.x, inj_try.z)
		if inj_neck == Vector3.INF and inj_deep > player.SWIM_DEPTH + 0.05 and inj_deep < player.SWIM_DEPTH + 0.2:
			inj_neck = inj_try
	player.global_position = Vector3(inj_neck.x, the_sea.level + 12.0, inj_neck.z)
	player.velocity = Vector3.ZERO
	await frames(2)  # (afloat a moment ago: no longer)
	inj_dive = 0
	while not player.swimming and inj_dive < 300:
		await get_tree().physics_frame
		inj_dive += 1
	await frames(30)
	check(inj_neck != Vector3.INF and player.swimming and GameState.health == GameState.MAX_HEALTH, "nor into water just deep enough to float in (%.2f m)" % the_sea.over_ground(inj_neck.x, inj_neck.z))

	# Thrown into the water, swimming takes over.
	player.global_position = Vector3(afloat.x, the_sea.level + 1.0, afloat.z)
	player.velocity = Vector3.ZERO
	await get_tree().physics_frame
	player.throw(seaward * 5.0 + Vector3(0, 2, 0))
	var inj_splash := 0
	while player.thrown and inj_splash < 300:
		await get_tree().physics_frame
		inj_splash += 1
	await frames(3)
	check(inj_splash > 3 and inj_splash < 90 and player.swimming and player._model.pose == "swim", "thrown into the sea, you come up swimming (after %.2f s)" % (inj_splash / 60.0))
	await frames(60)
	player.struck(seaward * 14.0, null)
	await frames(3)
	check(player.swimming and not player.thrown and player._model.pose == "swim" and is_equal_approx(GameState.health, 45.0), "run into while you swim, you are hurt and swim on (%s, %.0f health)" % [player._model.pose, GameState.health])
	GameState.health = GameState.MAX_HEALTH
	player.global_position = inj_street
	player.velocity = Vector3.ZERO
	_main.terrain.build_near_now(inj_street)
	_main.camera_rig.snap_to_target()
	await frames(5)

	# Run into on foot. (Nothing else on this stretch of road while we lie in it.)
	for car in _main.traffic.cars():
		if not car.police and absf(car.global_position.x) < 8.0 and car.global_position.z > -10.0 and car.global_position.z < 60.0:
			car.remove_from_group("traffic")
			car.queue_free()
	GameState.health = GameState.MAX_HEALTH
	player.set_facing(0.0)
	player.struck(Vector3(0, 0, -2.5), null)
	check(not player.thrown and GameState.health == GameState.MAX_HEALTH, "a touch under 3 m/s is a push: no harm and still standing")
	inj_thuds = _sounds(inj_thud)
	var inj_from: Vector3 = player.global_position
	player.struck(Vector3(0, 0, -14), null)
	check(player.thrown and is_equal_approx(GameState.health, 100.0 - Injury.hit(14.0)) and _sounds(inj_thud) > inj_thuds and player._model.pose == "thrown", "run into at 14 m/s: 55 health gone and off your feet (%.0f left)" % GameState.health)
	player.struck(Vector3(0, 0, -14), null)
	player._punch_cool = 0.0
	check(is_equal_approx(GameState.health, 45.0) and player.punch() == null and player._punch_cool <= 0.0, "tumbling, nothing more lands on you and you throw no punch")
	Input.action_press("move_right")
	var inj_frames := 0
	var inj_ground := -1
	var inj_lying_pose := ""
	var inj_air_pose := ""
	var inj_air_limp := false
	while player.thrown and inj_frames < 400:
		await get_tree().physics_frame
		inj_frames += 1
		if inj_frames == 20:
			inj_air_pose = player._model.pose
			inj_air_limp = player._model.is_limp()
		if inj_ground < 0 and inj_frames > 2 and player.is_on_floor():
			inj_ground = inj_frames
		if inj_ground > 0 and inj_frames == inj_ground + 20:
			inj_lying_pose = player._model.pose
	Input.action_release("move_right")
	var inj_went: Vector3 = player.global_position - inj_from
	check(inj_went.z < -5.0 and absf(inj_went.x) < 0.1, "you fly and slide the way of the blow, whatever you press (%.1f m, %.2f m aside)" % [-inj_went.z, inj_went.x])
	check(inj_ground > 20 and inj_air_pose == "thrown" and inj_air_limp and inj_lying_pose == "prone" and inj_frames - inj_ground >= 58 and inj_frames < 150 and player._model.pose == "stand", "in the air %.2f s, on the ground %.2f s, then up" % [inj_ground / 60.0, (inj_frames - inj_ground) / 60.0])
	check(is_equal_approx(GameState.health, 45.0) and player.last_landing < Injury.LANDING_FREE, "the landing after a blow is a landing like any other: this one free (%.1f m/s)" % player.last_landing)
	player.throw(Vector3(0, 4, 0))
	player.get_up()
	check(not player.thrown and player._model.pose == "stand", "whoever puts you somewhere else can put you on your feet")
	await frames(30)

	# What you carry lies where you land.
	GameState.health = GameState.MAX_HEALTH
	GameState.carry("base.parcel_box")
	var inj_loose := _count_dynamic_items()
	var inj_before: Array = get_tree().get_nodes_in_group("world_item")
	player.struck(Vector3(0, 0, 14), null)
	await frames(5)
	var inj_held_in_air: bool = GameState.carrying == "base.parcel_box"
	await _on_your_feet(true)
	await frames(3)
	var inj_parcel: Node3D = null
	for item in get_tree().get_nodes_in_group("world_item"):
		if String(item.key).begins_with("dyn:") and not item.is_queued_for_deletion() and _flat_distance(item.global_position, player.global_position) < 2.0:
			inj_parcel = item
	check(inj_held_in_air and GameState.carrying == "" and _count_dynamic_items() == inj_loose + 1 and inj_parcel != null and absf(inj_parcel.global_position.y - player.global_position.y) < 0.1, "what you carried lies on the ground where you landed")
	await _on_your_feet()
	GameState.put_down()
	for item in get_tree().get_nodes_in_group("world_item"):
		if String(item.key).begins_with("dyn:") and not inj_before.has(item):
			item.queue_free()  # (later sections count what lies about)

	# Thrown off what you ride.
	# (In a traffic lane again, and what is checked is that nothing costs you health: traffic
	# stands still, as for the falls. A full run of this branch failed both with a car coming by.)
	inj_held = _traffic_stands_still(Vector3(2.5, 0, 30))
	var inj_scooter := _first_vehicle("base.scooter")
	var inj_scooter_home: Transform3D = inj_scooter.global_transform
	inj_scooter.global_transform = Transform3D(Basis.IDENTITY, Vector3(2.5, 0.3, 30))
	inj_scooter.speed = 0.0
	player.global_position = Vector3(4.0, 0.1, 30)
	player.velocity = Vector3.ZERO
	GameState.health = GameState.MAX_HEALTH
	await frames(30)
	player.update_focus()
	var inj_reach: bool = player.focus == inj_scooter
	player.throw(Vector3(0, 4, 0))
	var inj_use := InputEventAction.new()
	inj_use.action = "interact"
	inj_use.pressed = true
	player._unhandled_input(inj_use)
	await frames(3)
	check(inj_reach and player.vehicle == null and player.focus == null, "tumbling you reach for nothing and get on nothing")
	await _on_your_feet()
	player.enter_vehicle(inj_scooter)
	await frames(3)
	player.struck(Vector3(14, 0, 0), null)
	check(player.vehicle == inj_scooter and not player.thrown and GameState.health == GameState.MAX_HEALTH, "riding, it is the vehicle that is run into, not you")
	var inj_seat: Vector3 = player.global_position
	player.throw(Vector3(0, 3.0, -9.6))
	check(player.vehicle == null and inj_scooter.driver == null and player.thrown and player.visible and player.global_position.distance_to(inj_seat) < 0.01, "thrown off a scooter you leave from the seat, not from a step to its side")
	var inj_off := 0
	while (player.thrown or not player.get_collision_exceptions().is_empty()) and inj_off < 400:
		await get_tree().physics_frame
		inj_off += 1
	check(player.global_position.z < inj_seat.z - 2.0 and absf(player.global_position.x - inj_seat.x) < 0.1 and GameState.health == GameState.MAX_HEALTH, "over the handlebars and through nothing: %.1f m ahead, %.2f m aside, and the throw itself costs nothing" % [inj_seat.z - player.global_position.z, player.global_position.x - inj_seat.x])
	check(not player.thrown and player.get_collision_exceptions().is_empty() and inj_off < 200, "up and clear of it, the scooter is solid to you again (%.2f s)" % (inj_off / 60.0))
	inj_scooter.global_transform = inj_scooter_home
	_traffic_drives_on(inj_held)
	player.global_position = inj_street
	player.velocity = Vector3.ZERO
	await frames(5)

	# Pedestrians: thrown, lying, up and away.
	var inj_peds := get_tree().get_nodes_in_group("npc").filter(func(n: Node) -> bool: return not n.is_in_group("police"))
	var inj_ped: Node3D = inj_peds[0]
	_stand_at(inj_ped, Vector3(3.0, 0.0, 30.0))
	await frames(2)
	inj_ped.struck(Vector3(0, 0, 2.5), player)
	check(inj_ped.state == "flee" and inj_ped.health == 100.0, "a pedestrian touched under 3 m/s is unhurt and gets out of the way (%s)" % inj_ped.state)
	_stand_at(inj_ped, Vector3(3.0, 0.0, 30.0))
	var inj_hit_at: Vector3 = inj_ped.position
	inj_thuds = _sounds(inj_thud)
	inj_ped.struck(Vector3(0, 0, 14), player)
	check(inj_ped.state == "thrown" and is_equal_approx(inj_ped.health, 45.0) and _sounds(inj_thud) > inj_thuds, "a pedestrian run into at 14 m/s loses 55 health and is thrown (%s, %.0f left)" % [inj_ped.state, inj_ped.health])
	inj_ped.take_hit(34.0, player)
	inj_ped.struck(Vector3(14, 0, 0), player)
	check(inj_ped.state == "thrown" and is_equal_approx(inj_ped.health, 45.0), "in the air nothing more lands on them: not a punch, not a second car")
	var inj_peak := 0.0
	var inj_air := 0
	while inj_ped._airborne and inj_air < 200:
		await get_tree().physics_frame
		inj_air += 1
		inj_peak = maxf(inj_peak, inj_ped.position.y)
	var inj_flew := _flat_distance(inj_hit_at, inj_ped.position)
	# (What the toss says: 15.4 m/s along and 4.2 up under gravity 20 is 0.42 s and 6.5 m.)
	var inj_toss := Injury.toss(Vector3(0, 0, 14))
	var inj_should := inj_toss.z * 2.0 * inj_toss.y / 20.0
	check(inj_peak > 0.3 and absf(inj_flew - inj_should) < 0.5 and inj_ped.position.z > inj_hit_at.z and absf(inj_ped.position.x - inj_hit_at.x) < 0.01 and inj_ped.position.y == inj_ped._footing(inj_ped.position), "thrown %.1f m the way of the blow, %.2f m up, and down on the ground" % [inj_flew, inj_peak])
	check(inj_ped._body.pose == "prone" or inj_ped._body.pose == "down", "lying where they landed (%s)" % inj_ped._body.pose)
	await frames(150)
	var inj_still_lying: bool = inj_ped.state == "thrown"
	await frames(45)
	check(inj_still_lying and inj_ped.state == "flee" and inj_ped._body.pose == "stand", "still lying after 2.5 s, up and running after 3.25 (%s)" % inj_ped.state)
	var inj_run_from: Vector3 = inj_ped.position
	await frames(30)
	check(_flat_distance(inj_run_from, inj_ped.position) > inj_ped.speed * 3.2 * 0.4, "at a run (%.1f m in half a second)" % _flat_distance(inj_run_from, inj_ped.position))
	# A blow that takes all they have: down, as from a beating.
	_stand_at(inj_ped, Vector3(3.0, 0.0, 30.0))
	inj_ped.struck(Vector3(0, 0, 30), player)
	inj_air = 0
	while inj_ped._airborne and inj_air < 200:
		await get_tree().physics_frame
		inj_air += 1
	await frames(210)
	check(inj_ped.health <= 0.0 and inj_ped.state == "down" and inj_ped.visible, "run into at 30 m/s they stay down (%s)" % inj_ped.state)
	# Asleep beyond the sleep distance, they are woken by the blow.
	var inj_far: Node3D = inj_peds[1]
	_stand_at(inj_far, Vector3(3.0, 0.0, 140.0))
	inj_far._check_timer = 0.0
	await frames(3)
	var inj_asleep: bool = not inj_far.visible
	inj_far.struck(Vector3(0, 0, -14), player)
	var inj_woke: bool = inj_far.visible
	await frames(60)
	check(inj_asleep and inj_woke and not inj_far._airborne and inj_far.position.z < 137.0, "someone asleep far from the camera is thrown all the same")
	# A wall ends the throw: nobody lands inside a building.
	var inj_walled: Node3D = inj_peds[2]
	_stand_at(inj_walled, inj_walled._ring[0])
	var inj_wall := Vector3.INF
	var inj_wall_from := Vector3.ZERO
	var inj_space := player.get_world_3d().direct_space_state
	for corner in 4:
		for share in [0.5, 0.3, 0.7, 0.2, 0.8]:
			var inj_a: Vector3 = inj_walled._ring[corner]
			var inj_b: Vector3 = inj_walled._ring[(corner + 1) % 4]
			var inj_spot: Vector3 = inj_a.lerp(inj_b, share)
			var inj_inward: Vector3 = (inj_walled._ring[(corner + 2) % 4] - inj_b).normalized()
			var inj_ray := inj_space.intersect_ray(PhysicsRayQueryParameters3D.create(inj_spot + Vector3.UP * 0.9, inj_spot + Vector3.UP * 0.9 + inj_inward * 3.5, 1))
			if inj_wall == Vector3.INF and not inj_ray.is_empty():
				inj_wall = inj_ray["position"]
				inj_wall_from = inj_spot
	var inj_wall_gap := _flat_distance(inj_wall_from, inj_wall)
	_stand_at(inj_walled, inj_wall_from)
	inj_walled.struck(Vector3(inj_wall.x - inj_wall_from.x, 0, inj_wall.z - inj_wall_from.z).normalized() * 14.0, player)
	inj_air = 0
	while inj_walled._airborne and inj_air < 200:
		await get_tree().physics_frame
		inj_air += 1
	var inj_wall_flew := _flat_distance(inj_wall_from, inj_walled.position)
	check(inj_wall != Vector3.INF and inj_wall_gap < 3.5 and inj_wall_flew <= inj_wall_gap - 0.3, "thrown at a wall %.1f m away they come down short of it (%.1f m)" % [inj_wall_gap, inj_wall_flew])
	# Nobody is thrown into water over their knees: they come down at its edge.
	var inj_wet: Node3D = inj_peds[3]
	_stand_at(inj_wet, shore - seaward * 0.5)
	inj_wet.position.y = gen.height(inj_wet.position.x, inj_wet.position.z)
	var inj_wet_from: Vector3 = inj_wet.position
	var inj_wet_to: Vector3 = inj_wet_from + seaward * 9.6
	inj_wet.struck(seaward * 23.0, player)
	inj_air = 0
	while inj_wet._airborne and inj_air < 200:
		await get_tree().physics_frame
		inj_air += 1
	check(_flat_distance(inj_wet_from, inj_wet.position) > 1.0 and the_sea.over_ground(inj_wet.position.x, inj_wet.position.z) <= inj_wet.WADE_DEPTH + 0.001 and the_sea.over_ground(inj_wet_to.x, inj_wet_to.z) > inj_wet.WADE_DEPTH, "thrown toward the sea they come down at the water's edge (%.1f m on, in %.2f m of water; the throw was 9.6 m, to %.2f m of it)" % [
		_flat_distance(inj_wet_from, inj_wet.position), the_sea.over_ground(inj_wet.position.x, inj_wet.position.z), the_sea.over_ground(inj_wet_to.x, inj_wet_to.z)])
	for inj_one in [inj_ped, inj_far, inj_walled, inj_wet]:
		inj_one.state = "walk"
		_stand_at(inj_one, inj_one._ring[0])
	# Officers: thrown like anyone, then back to the beat or to the chase.
	var inj_cop: Node3D = _main.spawn_cop_at(Vector3(3.0, 0, 34))
	await frames(3)
	inj_cop.struck(Vector3(0, 0, 2.5), player)
	var inj_cop_stood: bool = inj_cop.state != "flee" and inj_cop.state != "thrown"
	inj_cop.struck(Vector3(0, 0, 14), player)
	inj_cop.take_hit(34.0, player)
	check(inj_cop_stood and inj_cop.state == "thrown" and is_equal_approx(inj_cop.health, 95.0), "an officer doesn't step aside for a touch; run into at 14 m/s, 55 of 150 gone and thrown (%s, %.0f left)" % [inj_cop.state, inj_cop.health])
	inj_air = 0
	while inj_cop.state == "thrown" and inj_air < 400:
		await get_tree().physics_frame
		inj_air += 1
	await frames(2)
	check(inj_air > 180 and inj_air < 240 and inj_cop.state == "walk" and inj_cop._body.pose == "stand", "up after %.1f s and back on the beat (%s)" % [inj_air / 60.0, inj_cop.state])
	wanted.heat = 1.0
	wanted._set_stars(1)
	wanted.spotted()
	await frames(2)
	var inj_chasing: bool = inj_cop.state == "chase"
	inj_cop.struck(Vector3(0, 0, 14), player)
	await frames(10)
	var inj_cop_flying: bool = inj_cop.state == "thrown" and inj_cop._airborne
	inj_air = 0
	while inj_cop._airborne and inj_air < 60:
		await get_tree().physics_frame
		inj_air += 1
	inj_cop._state_time = 0.05  # (not the whole three seconds with a wanted level running)
	await frames(8)
	check(inj_chasing and inj_cop_flying and inj_air < 60 and inj_cop.state == "chase", "an officer on a chase is thrown too, and goes back to the chase (%s)" % inj_cop.state)
	wanted.clear()
	inj_cop.queue_free()
	GameState.health = GameState.MAX_HEALTH
	GameState.energy = GameState.MAX_ENERGY  # (the dives above cost some)
	player.global_position = inj_street
	player.velocity = Vector3.ZERO
	await frames(5)

	print("== Traffic & minimap ==")
	# (Nor is a car that a crash above took out of the traffic left in one of the lanes, or
	# one of the town's that a check drove there and walked away from.)
	for car in get_tree().get_nodes_in_group("vehicle"):
		if car.driver == null and (car.left_behind or car.key.begins_with("taken:")):
			car.free()
		elif car.driver == null and not car.water:
			car.global_transform = car.home
			car.speed = 0.0
			car.velocity = Vector3.ZERO
	# The sections above cleared cars out of their way and took one. The street refills at
	# one car every few seconds: wait for that, not for however many happened to be missing.
	var refill := 0
	while _main.traffic.cars().filter(func(c: Node) -> bool: return not c.police).size() < 13 and refill < 3600:
		await frames(30)
		refill += 30
	var traffic_cars: Array = _main.traffic.cars().filter(func(c: Node) -> bool: return not c.police)
	# (As many as the region asks for, or one fewer while a car has left through the gate
	# and the next has not come in.)
	check(traffic_cars.size() >= 13 and traffic_cars.size() <= 14, "the 14 cars the region asks for drive around Bayport, or 13 between one leaving through the gate and the next coming in; refilled after %.0f s (%d)" % [refill / 60.0, traffic_cars.size()])
	var starts := {}
	for car in traffic_cars:
		starts[car] = car.global_position
	# Long enough for cars waiting at a red light to get a green one.
	await frames(720)
	var moved := 0
	var on_right := 0
	var in_lane := 0  # neither in a turn nor going round someone, or on the way back in from that
	var elsewhere := []
	var standing := []
	traffic_cars = traffic_cars.filter(func(c: Variant) -> bool: return is_instance_valid(c))  # (one may have left through the gate)
	for car in traffic_cars:
		if car.global_position.distance_to(starts[car]) > 3.0:
			moved += 1
		else:
			var in_way: Node3D = car.mind.who
			standing.append("%.0v%s%s" % [car.global_position, " at a red light" if car.mind.at_red else "", " %.1f m behind %s at %.0v for %.0f s" % [car.mind.gap, in_way.get("key") if in_way.get("key") else in_way.name, in_way.global_position, car.mind.waited] if in_way else ""])
		var forward: Vector3 = -car.global_transform.basis.z
		var right := Vector3(-forward.z, 0, forward.x)
		# Distance from the nearest road center line, measured to the car's right.
		var cell: float = _main.traffic.cell
		var dx: float = car.global_position.x - roundf(car.global_position.x / cell) * cell
		var dz: float = car.global_position.z - roundf(car.global_position.z / cell) * cell
		var offset := Vector3(dx, 0, 0) if absf(forward.z) > 0.9 else Vector3(0, 0, dz)
		if car.mind.passing or absf(car._aside) > 0.3 or (car._turning.size() > 0 and car._turning[0]):
			continue
		in_lane += 1
		if offset.dot(right) > 1.0:
			on_right += 1
		else:
			elsewhere.append("%.0v facing %.1v" % [car.global_position, forward])
	check(moved >= 10, "most cars are moving (%d/14; standing: %s)" % [moved, standing])
	check(in_lane >= 4 and on_right >= in_lane - 1, "cars keep to the right-hand lane (%d of the %d that drive along one; not: %s)" % [on_right, in_lane, elsewhere])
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
	# (One still in town: one on its way out through the gate may go while you are at its
	# door. Ten minutes on, the first of the cars counted then may be gone already. And no
	# truck or bus: it goes into your garage further on, and the shutter comes down behind it.)
	var tk_cell: float = float(_main.region["city"].get("block_size", 40.0)) + float(_main.region["city"].get("road_width", 12.0))
	var tk_town := Rect2(0, 0, int(_main.region["city"].get("blocks_x", 3)) * tk_cell, int(_main.region["city"].get("blocks_z", 3)) * tk_cell)
	var victim: Node3D = _main.traffic.cars().filter(func(c: Node) -> bool: return not c.police and c.hull.size.z < 5.8 and tk_town.has_point(Vector2(c.global_position.x, c.global_position.z)))[0]
	# (On your feet: the waits above were stood out in the street, and a car that has just
	# knocked you down leaves you lying there, where no door is gone for.)
	player.get_up()
	player.global_position = victim.global_position + Vector3(1.5, 0, 0)
	await _take(victim)
	await frames(2)
	check(player.vehicle != null and String(player.vehicle.key).begins_with("taken:"), "the player takes a car from traffic (%s)" % ("gone" if not is_instance_valid(victim) else "still there, at %s, %.1f m/s" % [victim.global_position, victim.speed]))
	var taken_key := String(player.vehicle.key) if player.vehicle else ""
	var taken_id: String = player.vehicle.vehicle_id
	player.exit_vehicle()
	await frames(2)
	# (The car itself, not how many are left: cars come and go through the gate meanwhile.)
	check(not is_instance_valid(victim), "the taken car left the traffic")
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
	# (And the roads empty, with no new car put on them: theirs would drive in through
	# the gate, sixteen of them in time, and wait at the held lights.)
	_main.highway.set_process(false)
	for car in _main.highway.cars():
		_main.highway.retire(car)
	# (Nor a car that a crash took out of the traffic, standing in one of the lanes, or the
	# one just taken from it: that waits at the kerb.)
	for car in get_tree().get_nodes_in_group("vehicle"):
		if car.left_behind:
			car.free()
		elif car.key == taken_key:
			car.global_transform = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(2.0 * tk_cell + 25.0, 0.25, 7.4))
	var test_car: Node3D = load("res://core/traffic_car.gd").new()
	var lane_id: int = lanes.between(lanes.corner(1, 0), lanes.corner(1, 1))
	var lane: PackedVector3Array = lanes.lines[lane_id]
	test_car.setup(traffic, "base.hatchback", Content.vehicles["base.hatchback"], lane_id, 1, lane[0], 9.0)
	test_car.runs_reds = false
	traffic.add_child(test_car)
	# Two more cars on parallel roads; each picks its own way on through the junction, so
	# between them some will be about to turn.
	var others: Array[Node3D] = []
	for x in [2, 3]:
		var other: Node3D = load("res://core/traffic_car.gd").new()
		var other_id: int = lanes.between(lanes.corner(x, 0), lanes.corner(x, 1))
		var other_lane: PackedVector3Array = lanes.lines[other_id]
		other.setup(traffic, "base.hatchback", Content.vehicles["base.hatchback"], other_id, 1, other_lane[0], 9.0)
		other.runs_reds = false
		other.set_meta("stop_line", other_lane[1].move_toward(other_lane[0], other.stops_short()))
		traffic.add_child(other)
		others.append(other)
	player.global_position = Vector3(-20, 0, -20)
	await frames(480)
	var stop_line: Vector3 = lane[1].move_toward(lane[0], test_car.stops_short())
	# (Someone still on the crossing keeps it a little further back. The lights are held, so
	# it comes up to the line once they are over, and no further.)
	test_car.set_meta("stop_line", stop_line)
	var at_line := func(c: Node3D) -> bool: return c.speed < 0.3 and c.global_position.distance_to(c.get_meta("stop_line")) < 2.0
	for i in 60:
		if at_line.call(test_car) and others.all(at_line):
			break
		await frames(10)
	check(test_car.speed < 0.3 and test_car.global_position.distance_to(stop_line) < 2.0, "a car stops at the red light (%.1f m from the line)" % test_car.global_position.distance_to(stop_line))
	var stopped := 0
	var where := []
	for other in others:
		if at_line.call(other):
			stopped += 1
		var in_way: Node3D = other.mind.who
		where.append("%.1f m off at %.1f m/s%s" % [other.global_position.distance_to(other.get_meta("stop_line")), other.speed, ", in its way: %s %s, %.1f m" % [in_way.get("key"), "left behind" if in_way.get("left_behind") else in_way.get("state"), other.mind.gap] if in_way else ""])
		other.remove_from_group("traffic")
		other.queue_free()
	check(stopped == 2, "cars stop at red whether they go straight or turn next (%d/2: %s)" % [stopped, where])
	traffic.signal_time = 0.0
	await frames(180)
	# (Someone still on the crossing goes first, or a car still in the junction.)
	var held_by: Node3D = test_car.mind.who
	var held_for := 0
	while test_car.global_position.distance_to(stop_line) <= 4.0 and held_for < 300:
		await frames(10)
		held_for += 10
	check(test_car.global_position.distance_to(stop_line) > 4.0, "it drives on when the light turns green (%.1f m past the line, %.1f s later than most; in its way: %s)" % [test_car.global_position.distance_to(stop_line), held_for / 60.0, "%s, %s, at %.1v" % [held_by.get("role"), held_by.get("state"), held_by.global_position] if is_instance_valid(held_by) else "nobody"])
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
	var dropoff_ring := dropoff.get_node_or_null("Ring") as MeshInstance3D
	check(dropoff_ring != null and dropoff_ring.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() >= 120, "a drop-off is a round ring of light, as the places of a mission are")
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
	# (Offers are drawn at random: not one to the very place that is not to take its parcel.)
	var not_there: Vector3 = _first_item("base.delivery_point").global_position
	for draw in 50:
		if _flat_distance(jobs.offers[0]["dropoff"], not_there) > 15.0:
			break
		jobs.refresh_offers()
	var offer: Dictionary = jobs.offers[0]
	jobs.accept(0)
	check(not jobs.active.is_empty() and jobs.parcel_node() != null and jobs.dropoff_node() != null, "accepting a job puts a parcel and a drop-off in the city")
	var job_parcel: Node3D = jobs.parcel_node()
	_pick_up(job_parcel)
	check(GameState.carrying_job, "the player picks up the job parcel")
	player.drop_carried()
	await frames(2)
	check(not jobs.active.is_empty() and jobs.parcel_node() != null, "putting the job parcel down keeps the job going")
	var used := _pick_up(jobs.parcel_node())
	check(GameState.carrying_job, "and picking it up again still counts (%s)" % used)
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
	_pick_up(jobs.parcel_node())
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
		# (A night's sleep takes back the cars you took and left in the street; one in your
		# garage you keep. The car taken from traffic above goes there: the save is looked
		# at for it further on.)
		var kept_car: Node3D = _main._find_by_key(taken_key)
		if kept_car and _main.home:
			kept_car.global_transform = _main.home.global_transform * Transform3D(Basis(), Vector3(0, 0.3, 3.4))
		await frames(10)
		player.update_focus()
		if player.focus == desk:
			desk.interact(player)
		await frames(2)
		check(kept_car == null or (is_instance_valid(kept_car) and kept_car.is_inside_tree()), "a car taken from traffic and left in your garage is kept while you sleep")
		check(_main.day_night.day == night_before + 1 and absf(_main.day_night.time_of_day - 8.0) < 0.05 and GameState.energy >= GameState.MAX_ENERGY - 0.1 and GameState.money == 60, "a room for the night: $40, wake at 8:00 the next day, rested (%s %s)" % [_main.day_night.date_text(), _main.day_night.clock_text()])
		check(not GameState.read_save().is_empty() and int(GameState.read_save().get("day", -1)) == _main.day_night.day, "and the game is saved")
		_main.day_night.set_time(12.0)
		_main.update_shops()

	print("== Home ==")
	var home: Node3D = _main.home
	check(home != null, "Bayport gives you a home")
	if home:
		var hx: Transform3D = home.global_transform
		# (A point in the home's own space: its facade on z = 0, facing -Z.)
		var at_home := func(x: float, z: float) -> Vector3: return hx * Vector3(x, 0.2, z)
		var hl: Dictionary = home.layout
		var hm_cfg: Dictionary = _main.region["city"]["home"]
		check(Vector2i(floori((hx.origin.x - 6.0) / 52.0), floori((hx.origin.z - 6.0) / 52.0)) == Vector2i(int(hm_cfg["block"][0]), int(hm_cfg["block"][1])),
				"it is in the block the region says (%s)" % [hx.origin])
		check(not _main.jobs.shops.any(func(s: Dictionary) -> bool: return _flat_distance(s["pos"], hx.origin) < 3.0)
				and not _main.shop_counters.any(func(c: Dictionary) -> bool: return _flat_distance((c["door"] as Transform3D).origin, hx.origin) < 3.0),
				"it is no shop: no job or fare goes there, and it is not one you walk into")
		# The way in from the road is clear: nothing solid between the curb and the shutter.
		var hm_space := player.get_world_3d().direct_space_state
		var hm_sweep := PhysicsShapeQueryParameters3D.new()
		var hm_box := BoxShape3D.new()
		# (As wide as the opening and most of a metre either side: room to turn in.)
		hm_box.size = Vector3(float(hl["shutter_width"]) + 1.6, 1.6, 2.6)
		hm_sweep.shape = hm_box
		hm_sweep.transform = Transform3D(hx.basis, hx * Vector3(0, 1.2, -1.6))
		var hm_hits: Array = hm_space.intersect_shape(hm_sweep).filter(func(h: Dictionary) -> bool: return h["collider"] != home._body and not (h["collider"] is CharacterBody3D) and not h["collider"].is_in_group("vehicle"))
		check(hm_hits.is_empty(), "nothing stands between the road and the shutter (%s)" % [hm_hits.map(func(h: Dictionary) -> String: return str(h["collider"].name))])

		# The shutter: down with you away, up as you come, down again once you have gone.
		_main.wanted.clear()
		player.global_position = at_home.call(-12.0, -1.5)
		await frames(120)
		check(home.shut() and not home._shape.disabled, "with you away the shutter is down, and solid")
		player.global_position = at_home.call(0.0, -2.0)
		await frames(120)
		check(home.open >= 1.0 and home._shape.disabled, "walk up to it and it rolls up (%.2f up)" % home.open)
		_main.camera_rig.yaw = atan2(-hx.basis.z.x, -hx.basis.z.z)
		await frames(5)
		# (The car the motel night left in the garage, above, is a long one or a short one:
		# it is not in your way here.)
		var hm_parked: Node3D = _main._find_by_key(taken_key) if taken_key != "" else null
		var hm_solid: int = hm_parked.collision_layer if hm_parked else 0
		if hm_parked:
			hm_parked.collision_layer = 0
		Input.action_press("move_forward")
		for i in 120:
			await get_tree().physics_frame
			if (hx.affine_inverse() * player.global_position).z > 1.5:
				break
		Input.action_release("move_forward")
		await frames(10)
		var hm_in: Vector3 = hx.affine_inverse() * player.global_position
		check(hm_in.z > 0.6 and hm_in.z < StreetKitScript.HOME_GARAGE_DEPTH, "and you walk in off the street, into the garage (%.1f m in)" % hm_in.z)
		player.global_position = at_home.call(-12.0, -1.5)
		if hm_parked:
			hm_parked.collision_layer = hm_solid
		await frames(120)
		check(home.shut() and not home._shape.disabled, "walk off and it comes down behind you")

		# The car you took from traffic, in the garage since the motel night: out of the way
		# for now, on the sidewalk along from here.
		var hm_mine: Node3D = _main._find_by_key(taken_key) if taken_key != "" else null
		if hm_mine == null:
			hm_mine = _main.spawn_taken_vehicle("base.hatchback", at_home.call(-12.0, -1.8), hx.basis.get_euler().y)
		hm_mine.global_transform = Transform3D(hx.basis * Basis(Vector3.UP, PI * 0.5), at_home.call(-12.0, -1.8))
		hm_mine.velocity = Vector3.ZERO
		player.global_position = at_home.call(-16.0, -1.5)
		await frames(120)

		# At the wheel: driving by along the street does not open it; turning in does.
		var hm_car: Node3D = _main._find_by_key("vehicle:1")  # (the hatchback parked in the street)
		var hm_car_home: Transform3D = hm_car.home
		hm_car.global_transform = Transform3D(hx.basis * Basis(Vector3.UP, PI * 0.5), at_home.call(0.0, -5.0))
		hm_car.velocity = Vector3.ZERO
		player.global_position = at_home.call(0.0, -6.5)
		player.enter_vehicle(hm_car)
		await frames(90)
		check(home.shut(), "a car going by in the street, nose along it, leaves it down")
		hm_car.global_transform = Transform3D(hx.basis * Basis(Vector3.UP, PI), at_home.call(0.0, -5.0))
		await frames(120)
		check(home.open >= 1.0, "a car turned to it opens it (%.2f up)" % home.open)
		# Coming at it from the sidewalk across the street at a steady 11 m/s, it is up past
		# the roof in time: the car goes in under it without a scratch. (Opening for it only
		# 8 m off, or solid until all the way up, it would be met half open.)
		hm_car.global_transform = Transform3D(hx.basis * Basis(Vector3.UP, PI), at_home.call(0.0, -16.0))
		player.exit_vehicle()
		player.global_position = at_home.call(-16.0, -1.5)
		await frames(120)
		var hm_was_shut: bool = home.shut()
		# The way across is traffic's and people's too: once on CI something in it took 8
		# health off the car on its way in (11.0 m/s at the line, so not the shutter). What
		# is in the street between here and the shutter is cleared first: traffic and cars
		# taken earlier go, people are sent along the sidewalk.
		for other in get_tree().get_nodes_in_group("traffic") + get_tree().get_nodes_in_group("vehicle") + get_tree().get_nodes_in_group("npc"):
			if other == hm_car or other == hm_mine:
				continue
			var hm_o: Vector3 = hx.affine_inverse() * other.global_position
			if absf(hm_o.x) > 7.0 or hm_o.z < -24.0 or hm_o.z > 2.0:
				continue
			if other.is_in_group("traffic"):
				other.remove_from_group("traffic")
				other.queue_free()
			elif other.is_in_group("npc"):
				other.global_position = at_home.call(-24.0 if hm_o.x < 0.0 else 24.0, -1.5)
			elif String(other.key).begins_with("taken:"):
				other.queue_free()
		await frames(2)
		player.enter_vehicle(hm_car)
		var hm_health: float = hm_car.health
		var hm_hit := ""
		var hm_fast := 0.0
		for i in 180:
			hm_car.speed = 11.0
			await frames(1)
			if hm_hit == "" and hm_car.health < hm_health:
				# The first scratch: where, how hard, and what was nearest the car then.
				var hm_near := "nothing within 8 m"
				var hm_gap := 8.0
				for other in get_tree().get_nodes_in_group("traffic") + get_tree().get_nodes_in_group("vehicle") + get_tree().get_nodes_in_group("npc"):
					if other != hm_car and not other.is_queued_for_deletion() and other.global_position.distance_to(hm_car.global_position) < hm_gap:
						hm_gap = other.global_position.distance_to(hm_car.global_position)
						hm_near = "%s at %.1f m" % [other.name, hm_gap]
				hm_hit = "; scratched %.1f m out, impact %.1f m/s, shutter %.2f up, nearest %s" % [
						-(hx.affine_inverse() * hm_car.global_position).z, hm_car.last_impact, home.open, hm_near]
			if (hx.affine_inverse() * hm_car.global_position).z > 1.0:
				hm_fast = absf(hm_car.speed)
				break
		check(hm_was_shut and hm_fast > 10.0 and hm_car.health == hm_health,
				"driven at from across the street, it is up in time: in without a stop or a scratch (%.1f m/s at the line, health %.0f of %.0f%s)" % [hm_fast, hm_car.health, hm_health, hm_hit])
		hm_car.speed = 0.0
		hm_car.velocity = Vector3.ZERO
		await frames(2)
		player.exit_vehicle()
		await frames(2)
		# (Left in the street, moved from where it was parked: see the night below.)
		hm_car.global_transform = Transform3D(hx.basis * Basis(Vector3.UP, PI * 0.5), at_home.call(12.0, -1.8))
		hm_car.velocity = Vector3.ZERO
		# (A step for the physics to have it there too: until then its body is still in the
		# shutter's line, where the next car goes, and that car was thrown out of it.)
		await frames(2)

		# Never down on a car: the one you took from traffic, left standing in its line
		# (put there with the shutter up, as a car gets there: driven in under it).
		player.global_position = at_home.call(-2.2, -2.6)
		for i in 180:
			if home.open >= 1.0:
				break
			await frames(1)
		hm_mine.global_transform = Transform3D(hx.basis, at_home.call(0.0, 0.0))
		hm_mine.velocity = Vector3.ZERO
		player.global_position = at_home.call(-12.0, -1.5)
		await frames(150)
		check(home.open >= 1.0, "it does not come down on a car standing under it (%.2f up; the car at %s in the home's space)" % [home.open, hx.affine_inverse() * hm_mine.global_position])
		hm_mine.global_transform = Transform3D(hx.basis, at_home.call(0.0, 3.4))
		hm_mine.velocity = Vector3.ZERO
		await frames(150)
		check(home.shut() and home.holds(hm_mine.global_position), "in the garage, it comes down behind the car")
		check(not home.holds(hm_car.global_position) and not home.holds(at_home.call(0.0, -1.0)) and not home.holds(at_home.call(0.0, 9.0)),
				"and only what is in the garage is held (not the street, nor the room)")

		# The night: a car taken from traffic left in the street, the parked one moved.
		var hm_mine_key := String(hm_mine.key)  # (asked of the save below, whatever became of the car)
		var hm_street: Node3D = _main.spawn_taken_vehicle("base.hatchback", at_home.call(-20.0, -1.8), hx.basis.get_euler().y + PI * 0.5)
		await frames(5)
		var hm_bed: Node3D = _main._find_by_key("home:bed")
		var hm_wardrobe: Node3D = _main._find_by_key("home:wardrobe")
		check(hm_bed != null and hm_wardrobe != null, "there is a bed and a wardrobe")
		player.global_position = at_home.call(-0.3, (hl["bed"] as Transform3D).origin.z)
		await frames(10)
		player.update_focus()
		check(player.focus == hm_bed, "in the room, the bed is the thing to use (%s)" % [player.focus.get("key") if player.focus else "nothing"])
		_main.day_night.set_time(23.0)
		var hm_day: int = _main.day_night.day
		GameState.energy = 30.0
		var hm_money := GameState.money
		said.clear()
		if player.focus == hm_bed:
			hm_bed.interact(player)
		await frames(2)
		check(_main.day_night.day == hm_day + 1 and absf(_main.day_night.time_of_day - 8.0) < 0.05 and GameState.energy >= GameState.MAX_ENERGY - 0.1 and GameState.money == hm_money,
				"your own bed: sleep to 8:00 the next day, rested, for nothing (%s %s)" % [_main.day_night.date_text(), _main.day_night.clock_text()])
		check(not GameState.read_save().is_empty() and int(GameState.read_save().get("day", -1)) == _main.day_night.day, "and the game is saved")
		check(not is_instance_valid(hm_street) or not hm_street.is_inside_tree(), "the car you took and left in the street was taken back in the night")
		check(is_instance_valid(hm_mine) and hm_mine.is_inside_tree() and home.holds(hm_mine.global_position), "the one in your garage is still there")
		check(hm_car.global_position.distance_to(hm_car_home.origin) < 0.1, "the parked car you moved is back where it was parked (%.2f m off)" % hm_car.global_position.distance_to(hm_car_home.origin))
		var hm_left: Array = get_tree().get_nodes_in_group("vehicle").filter(func(v: Node3D) -> bool:
			return not v.wrecked and not v.sunk and not home.holds(v.global_position) and (String(v.key).begins_with("taken:") or v.global_position.distance_to(v.home.origin) > 2.0))
		check(hm_left.is_empty(), "every car you took is in your garage or back with its owner (%s)" % [hm_left.map(func(v: Node3D) -> String: return String(v.key))])
		check(said.any(func(s: Array) -> bool: return "cars" in String(s[1])), "and you are told so when you wake (%s)" % [said])
		var hm_saved: Dictionary = GameState.read_save().get("world", {}).get("vehicles", {})
		check(hm_saved.has(hm_mine_key) and home.holds(Content.vec3(hm_saved[hm_mine_key]["pos"])), "the save has the car in your garage")
		said.clear()
		_main.sleep_until(9.0)
		check(said.is_empty(), "a night with nothing to take back says nothing of cars (%s)" % [said])

		# The wardrobe: every shirt you have bought (the red, at the thrift store) and the
		# blue you started in.
		player.global_position = at_home.call((hl["wardrobe"] as Transform3D).origin.x - 1.1, (hl["wardrobe"] as Transform3D).origin.z)
		await frames(10)
		player.update_focus()
		check(player.focus == hm_wardrobe, "by the wardrobe, it is the thing to use (%s)" % [player.focus.get("key") if player.focus else "nothing"])
		check(GameState.wardrobe == ["blue", "red"] and GameState.outfit == "red", "your wardrobe has the shirts you bought (%s, wearing %s)" % [GameState.wardrobe, GameState.outfit])
		if player.focus == hm_wardrobe:
			hm_wardrobe.interact(player)
		await frames(2)
		check(GameState.outfit == "blue" and player._model.shirt == "blue", "the wardrobe changes you into the next one (%s)" % GameState.outfit)
		hm_wardrobe.interact(player)
		await frames(2)
		check(GameState.outfit == "red" and player._model.shirt == "red", "and round again (%s)" % GameState.outfit)
		var hm_stats := GameState.stats_to_dict()
		check(hm_stats.get("wardrobe") == ["blue", "red"], "the wardrobe is saved")
		GameState.stats_from_dict({"money": 5, "outfit": "green"})
		check(GameState.wardrobe == ["blue", "green"], "a save from before it gives the blue and what you had on (%s)" % [GameState.wardrobe])
		GameState.stats_from_dict({"money": 5})
		check(GameState.wardrobe == ["blue"] and not hm_wardrobe.can_interact(player), "with one shirt there is nothing to change into: it does not glow")
		GameState.stats_from_dict(hm_stats)
		check(GameState.wardrobe == ["blue", "red"] and GameState.outfit == "red", "and loaded back as saved")
		player.global_position = at_home.call(-12.0, -1.5)
		_main.day_night.set_time(12.0)
		_main.update_shops()
		await frames(5)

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
	# Only one a taxi can stop beside: with nobody about but one far from any road, nobody.
	var yard := Vector3.INF
	for i in 400:
		var try_at: Vector3 = cab.global_position + Vector3(25.0 + (i % 20) * 3.0, 0, 0).rotated(Vector3.UP, (i / 20) * TAU / 20.0)
		if yard == Vector3.INF and _flat_distance(fares._curbside(try_at), try_at) > 12.0:
			yard = try_at
	if hailer and yard != Vector3.INF:
		var bystanders: Array = get_tree().get_nodes_in_group("npc").filter(func(one: Node3D) -> bool: return one != hailer and one.visible)
		for one: Node3D in bystanders:
			one.visible = false
		var stood: Vector3 = hailer.global_position
		fares._end("")
		hailer.set_process(false)
		hailer.global_position = yard
		fares._hail(cab)
		check(fares.state == fares.State.IDLE and fares.caller == null, "nobody hails you from where no taxi can stop beside them (%.0f m from the road)" % _flat_distance(fares._curbside(yard), yard))
		hailer.global_position = stood
		fares._end("")
		fares._hail(cab)
		for one: Node3D in bystanders:
			one.visible = true
		check(fares.state == fares.State.HAILING and fares.caller == hailer, "and from the kerb they do")
	else:
		check(false, "somewhere there is no road beside (%s)" % yard)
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
		await _pull_up(cab, hailer)
		check(fares.state == fares.State.RIDING and not hailer.visible and fares.destination != null, "pulling up beside them, the passenger gets in and says where to (%s; state %d, %.1f m away, %.1f m/s; they %s)" % [
			said[-1][1] if said.size() > 0 else "", fares.state, Vector2(cab.global_position.x - hailer.global_position.x, cab.global_position.z - hailer.global_position.z).length(), cab.speed, hailer.state])
	if hailer and fares.destination != null:
		var hailed_at: Vector3 = hailer.global_position
		var fare_due: int = fares.fare
		var drop_at: Vector3 = fares.destination.global_position
		money_before = GameState.money
		_main.terrain.build_near_now(drop_at)
		cab.global_position = drop_at + Vector3(0, 0.8, 0)
		cab.speed = 0.0
		# (The camera there with the taxi, as it is when you drive there: put that far
		# behind, it saw them get out from beyond the sleep distance, and they slept.)
		_main.camera_rig.snap_to_target()
		# (They get out at the back door, 1.8 m from the middle of the taxi, and walk on. How
		# far that is, is measured then: half a second later they have taken a step or two and
		# the taxi, set down on whatever slope is there, may have rolled the other way.)
		var let_out := INF
		var kerb_side := 0.0
		for i in 30:
			await frames(1)
			if let_out == INF and fares.state == fares.State.IDLE:
				let_out = _flat_distance(hailer.global_position, cab.global_position)
				kerb_side = (hailer.global_position - cab.global_position).dot(cab.global_transform.basis.x * _main._driving_side())
		var walking_to: float = _flat_distance(hailer.position, hailer._ring[hailer._index])
		check(fares.state == fares.State.IDLE and GameState.money == money_before + fare_due and hailer.is_processing() and hailer.visible and let_out < Vector2(1.4, 1.2).length() + 0.3 and hailer.state == "walk"
				and _flat_distance(hailer.global_position, hailed_at) > 100.0 and (walking_to < 60.0 or hailer._abroad),
				"stopping there, they pay the fare (+%s) and get out there, beside the taxi (%.1f m from it, %.1f m to the kerb side; which side is checked where they get out, below), not where they waved from (%.0f m away), and walk on round the block there, or out of town towards it (%.0f m to the corner%s; %s; fare state %d, %s earned, processing %s, visible %s)" % [
				GameState.format_money(fare_due), let_out, kerb_side, _flat_distance(hailer.global_position, hailed_at), walking_to, ", out of town" if hailer._abroad else "", hailer.state,
				fares.state, GameState.format_money(GameState.money - money_before), hailer.is_processing(), hailer.visible])
		# Out of that taxi and into another, or the taxi gone, or in the water: they are
		# back on the curb they waved from (there is nowhere else to put them).
		var gone_cases: Array = []
		var gone_taxi := Node3D.new()  # (another taxi, which is not in the world)
		var gone_sea: Vector3 = Vector3.INF
		var gone_pier: Vector3 = _main.pier.get_meta("end") if _main.pier else Vector3.INF
		if gone_pier != Vector3.INF:
			var gone_shore := _shore_near(_main.world_gen, gone_pier)
			var gone_out := Vector3(gone_pier.x - gone_shore.x, 0, gone_pier.z - gone_shore.z).normalized()
			for gone_turn in [1.0, -1.0]:
				var gone_try: Vector3 = gone_pier + gone_out * 20.0 + gone_out.cross(Vector3.UP) * 25.0 * gone_turn
				if gone_sea == Vector3.INF and is_nan(hailer._footing(gone_try)) and is_nan(hailer._footing(gone_try + Vector3(0, 0, 1.2))) and is_nan(hailer._footing(gone_try + Vector3(1.4, 0, 0))):
					gone_sea = gone_try
		for gone_how in ["another taxi", "in the water"]:
			var gone_from: Vector3 = hailer.global_position
			fares.caller = hailer
			hailer.set_process(false)
			hailer.visible = false
			fares.state = fares.State.RIDING
			if gone_how == "another taxi":
				fares._cab = gone_taxi
				fares._tick = 0.0
				await frames(2)
			elif gone_sea != Vector3.INF:
				fares._cab = cab
				cab.global_position = gone_sea
				fares._end("")
			# (Let go in the first of the two frames, they may have taken a step in the second.)
			gone_cases.append([gone_how, fares.state == fares.State.IDLE, hailer.visible, _flat_distance(hailer.global_position, gone_from) < 0.1, fares._cab == null])
		gone_taxi.free()
		# And where there is ground: out at the back door on the kerb side, not where you
		# step off (1.6 m to the right of the middle: on that side where they drive on
		# the right).
		fares.caller = hailer
		hailer.set_process(false)
		fares.state = fares.State.RIDING
		fares._cab = cab
		cab.global_transform = cab.home
		cab.global_position.y += 0.8  # (the middle of a taxi is well above the road)
		_main.terrain.build_near_now(cab.global_position)
		fares._end("")
		var ground_cab: Transform3D = cab.global_transform
		var ground_step_off: Vector3 = ground_cab.origin + ground_cab.basis.x * 1.6
		var ground_kerb: float = (hailer.global_position - ground_cab.origin).dot(ground_cab.basis.x * _main._driving_side())
		check(_flat_distance(hailer.global_position, ground_step_off) > 1.0 and ground_kerb > 1.0 and absf(hailer.global_position.y - hailer._footing(hailer.global_position)) < 0.01,
				"let out where there is ground, at the back door on the kerb side (%.1f m to that side), on the ground, not where you step off (%.1f m from it)" % [ground_kerb, _flat_distance(hailer.global_position, ground_step_off)])
		check(gone_sea != Vector3.INF and gone_cases == [["another taxi", true, true, true, true], ["in the water", true, true, true, true]],
				"out of that taxi and into another, or with the taxi in the water, the passenger is back where they waved from, not in the water (%s)" % [gone_cases])
	# Run into the one who waves and there is no fare: they are let go, to fly and to lie
	# there. (Waiting, they stand still with nothing else running; punched or run into,
	# they used to stay frozen until the fare gave up.)
	cab.global_transform = cab.home  # (the last fare may have ended in a town)
	cab.speed = 0.0
	_main.terrain.build_near_now(cab.global_position)
	await frames(5)
	fares.cooldown = 0.0
	for i in 240:
		await get_tree().physics_frame
		if fares.state == fares.State.HAILING:
			break
	var hit_hailer: Node3D = fares.caller
	if hit_hailer:
		hit_hailer.struck(Vector3(0, 0, 1.0), player)
		await frames(20)
		check(fares.state == fares.State.HAILING and hit_hailer.state == "walk", "a touch from the taxi as it rolls up, and whoever waves goes on waving (state %d, %s)" % [fares.state, hit_hailer.state])
		var hailed_from: Vector3 = hit_hailer.position
		hit_hailer.struck(Vector3(0, 0, 14), player)
		var hailer_woke: bool = hit_hailer.is_processing()
		await frames(40)
		check(hailer_woke and fares.state == fares.State.IDLE and hit_hailer.is_processing() and not hit_hailer.is_in_group("objective") and hit_hailer.state == "thrown", "run into the one who hails and the fare is off: they are thrown like anyone (%s, %.1f m)" % [hit_hailer.state, _flat_distance(hailed_from, hit_hailer.position)])
		hit_hailer.health = 100.0
	else:
		check(false, "someone hails again")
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
	check(sus_parked._model.wheels.size() == 4 and _first_vehicle("base.scooter")._model.wheels.size() == 2, "and drawn as wheels, tyre and rim in one")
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
	# Lying on something that then leaves (set down on a crate that is lifted away): a car
	# on its belly must not stop working there, or it would hang in the air. (On another car
	# it cannot lie: two vehicles part along the ground.)
	var sus_perch := AnimatableBody3D.new()
	sus_perch.collision_layer = 8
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
			"set down on top of a crate that then leaves, it drops back onto the road (%.2f m up, then %.2f)" % [sus_perched, sus_car.global_position.y - sus_base.y])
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
	check(sink_dry_frames > 60 and sink_car.depth_lookups > sink_asked, "a car driven above the water line never asks the sea how deep it stands (%d frames down the beach before the first lookup; %.1f m from where it set out, against %s)" % [sink_dry_frames, _flat_distance(sink_car.global_position, sink_beach), range(sink_car.get_slide_collision_count()).map(func(i: int) -> String: return str(sink_car.get_slide_collision(i).get_collider()))])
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
		sink_sounds = mini(sink_sounds, _sounds(sink_splash))  # (the last car's may still be dying away)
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
	_hush(sink_splash)  # (one that ends while the car falls would hide the new one)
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
		sink_sounds = mini(sink_sounds, _sounds(sink_splash))  # (the last car's may still be dying away)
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
		await _pull_up(sink_cab, sink_hailer)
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
	_main.highway.set_process(true)  # (held since the lights)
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

	print("== Run over ==")
	# A slab high in the air and well away from the city: nothing on it but what the test
	# puts there, and nobody near enough to see (a witness is within 20 m, an officer 35).
	var ro_base := Vector3(-300, 500, -300)
	var ro_slab := StaticBody3D.new()
	var ro_ground := CollisionShape3D.new()
	ro_ground.shape = BoxShape3D.new()
	ro_ground.shape.size = Vector3(120, 1, 120)
	ro_ground.position = Vector3(0, -0.5, 0)
	ro_slab.add_child(ro_ground)
	_main.add_child(ro_slab)
	ro_slab.global_position = ro_base
	var ro_crimes: Array = []
	var ro_crime := func(kind: String, _where: Vector3, by: Node) -> void: ro_crimes.append([kind, by])
	GameState.crime.connect(ro_crime)
	_main.wanted.clear()
	GameState.health = GameState.MAX_HEALTH
	var ro_car: Node3D = _main.spawn_vehicle("base.hatchback", ro_base + Vector3(0, 0.3, 0), 0.0, "test:runover")
	var ro_ahead := Vector3(0, 0, -1)
	var ro_side := Vector3(1, 0, 0)
	player.global_position = ro_base + Vector3(-6, 0.1, 0)
	player.velocity = Vector3.ZERO
	await frames(90)
	# Asked only by a vehicle that moves.
	var ro_asked: int = ro_car.people_lookups
	await frames(60)
	check(ro_car._resting and ro_car.people_lookups == ro_asked, "a parked car asks nobody whether they are in its way (%d lookups in 60 frames)" % (ro_car.people_lookups - ro_asked))
	player.enter_vehicle(ro_car)
	await frames(30)
	ro_asked = ro_car.people_lookups
	await frames(60)
	check(ro_car.driver == player and ro_car.people_lookups == ro_asked, "nor does one that stands still with you at the wheel (%d)" % (ro_car.people_lookups - ro_asked))
	player.exit_vehicle()

	# Someone standing in the road, a car driven into them at 10 m/s, nobody there to see.
	var ro_walker := _stander(ro_base + ro_ahead * 9.0)
	await frames(2)
	var ro_run: Dictionary = await _run_at(player, ro_car, ro_base, ro_ahead, 10.0, ro_walker, true)
	var ro_harm: float = RunInjury.hit(ro_run["blow"])
	check(ro_run["struck"] and absf((100.0 - ro_walker.health) - ro_harm) < 0.01 and ro_harm > 30.0, "a car driven into someone at %.1f m/s hurts them as a blow at that speed does (%.1f health gone, %.1f by the rule)" % [ro_run["blow"], 100.0 - ro_walker.health, ro_harm])
	check(ro_run["lookups"] == ro_run["frames"] and ro_run["examined"] <= 12, "the car asks once a frame while it moves, and looks closely only at who is beside it (%d lookups in %d frames, %d close looks)" % [ro_run["lookups"], ro_run["frames"], ro_run["examined"]])
	check(absf(ro_run["kept"] - 0.9) < 0.02 and absf((100.0 - ro_car.health) - ro_harm * 0.2) < 0.01, "it costs the car a tenth of its speed and a dent (kept %.2f, %.1f health)" % [ro_run["kept"], ro_car.health])
	check(ro_crimes.size() == 1 and ro_crimes[0][0] == "run_over" and ro_crimes[0][1] == player, "running someone over is the driver's crime, reported once (%s)" % [ro_crimes.map(func(c: Array) -> String: return c[0])])
	check(_main.wanted.stars == 0, "with nobody else there to see, no star: who was hit is not a witness (%d)" % _main.wanted.stars)
	ro_walker.queue_free()

	# The same with a bystander 8 m off: one star, once they have phoned. Lying in the road, they tell nobody.
	ro_crimes.clear()
	ro_walker = _stander(ro_base + ro_ahead * 9.0)
	var ro_onlooker := _stander(ro_base + ro_ahead * 9.0 + ro_side * 8.0)
	ro_onlooker.state = "thrown"
	await frames(2)
	await _run_at(player, ro_car, ro_base, ro_ahead, 10.0, ro_walker, true)
	check(ro_crimes.size() == 1 and _main.wanted.stars == 0, "someone lying thrown in the road is no witness either (%d stars)" % _main.wanted.stars)
	ro_walker.queue_free()
	ro_walker = _stander(ro_base + ro_ahead * 9.0)
	ro_onlooker.state = "walk"
	await frames(2)
	await _run_at(player, ro_car, ro_base, ro_ahead, 10.0, ro_walker, true)
	var ro_at_once: int = _main.wanted.stars
	var ro_told: float = await _phoned_in(ro_onlooker)
	check(ro_at_once == 0 and _main.wanted.stars == 1, "with a bystander 8 m away it is one star once they have phoned (%d at once, %d after %.1f s)" % [ro_at_once, _main.wanted.stars, ro_told])
	_main.wanted.clear()
	ro_walker.queue_free()
	ro_onlooker.queue_free()

	# An officer: a graver crime.
	ro_crimes.clear()
	var ro_officer: Node3D = _main.spawn_cop_at(Vector3(0, 0, 0))
	ro_officer.set_process(false)
	ro_officer.global_position = ro_base + ro_ahead * 9.0
	await frames(2)
	ro_run = await _run_at(player, ro_car, ro_base, ro_ahead, 10.0, ro_officer, true)
	check(ro_crimes.size() == 1 and ro_crimes[0][0] == "run_over_cop" and absf((150.0 - ro_officer.health) - RunInjury.hit(ro_run["blow"])) < 0.01, "running an officer over is its own crime (%s, %.1f health gone)" % [ro_crimes.map(func(c: Array) -> String: return c[0]), 150.0 - ro_officer.health])
	ro_officer.queue_free()
	_main.wanted.clear()

	# Walking pace is a nudge: no harm, no crime, nothing lost.
	ro_crimes.clear()
	ro_walker = _stander(ro_base + ro_ahead * (0.5 - ro_car._reach.position.z))  # half a meter clear of the nose
	await frames(2)
	ro_run = await _run_at(player, ro_car, ro_base, ro_ahead, 2.9, ro_walker, false)
	check(ro_run["reached"] and ro_run["blow"] > 1.5 and ro_run["blow"] < 3.0 and ro_walker.health == 100.0 and ro_crimes.is_empty() and ro_car.health == 100.0, "at walking pace (%.1f m/s) it is a nudge: no harm, no crime, no dent" % ro_run["blow"])
	ro_walker.queue_free()

	# Someone already lying in the road is driven over, not run over a second time.
	ro_crimes.clear()
	ro_walker = _stander(ro_base + ro_ahead * 9.0)
	ro_walker.state = "down"
	await frames(2)
	ro_run = await _run_at(player, ro_car, ro_base, ro_ahead, 10.0, ro_walker, true)
	check(ro_run["reached"] and ro_walker.health == 100.0 and ro_crimes.is_empty() and ro_car.health == 100.0, "someone already down in the road is not run over again (no harm, no crime, no dent)")
	ro_walker.queue_free()

	# Backing into someone counts as much as driving into them.
	ro_crimes.clear()
	ro_walker = _stander(ro_base - ro_ahead * 7.0)
	await frames(2)
	ro_run = await _run_at(player, ro_car, ro_base, ro_ahead, -6.0, ro_walker, true)
	check(ro_run["struck"] and ro_walker.health < 90.0 and ro_crimes.size() == 1, "backing into someone at %.1f m/s hurts them too (%.1f health left)" % [ro_run["blow"], ro_walker.health])
	ro_walker.queue_free()

	# Someone who walked up against the car's side is not run over when it drives off.
	ro_crimes.clear()
	ro_walker = _stander(ro_base + ro_side * 1.0 + ro_ahead * 0.5)
	await frames(2)
	ro_run = await _run_at(player, ro_car, ro_base, ro_ahead, 10.0, ro_walker, true)
	check(not ro_run["struck"] and ro_walker.health == 100.0 and ro_crimes.is_empty(), "someone already against the car's side when it pulls away is not run over")
	ro_walker.queue_free()

	# Rolling with nobody at the wheel it still hurts, but it is nobody's crime.
	ro_crimes.clear()
	ro_walker = _stander(ro_base + ro_ahead * 9.0)
	await frames(2)
	ro_run = await _run_at(null, ro_car, ro_base, ro_ahead, 10.0, ro_walker, false)
	check(ro_run["struck"] and ro_walker.health < 80.0 and ro_crimes.is_empty(), "a car rolling with nobody in it hurts whoever it reaches, and is nobody's crime (%.1f health left)" % ro_walker.health)
	ro_walker.queue_free()
	# You on foot, in front of your own rolling car.
	GameState.health = GameState.MAX_HEALTH
	player.global_position = ro_base + ro_ahead * 9.0 + Vector3(0, 0.1, 0)
	player.velocity = Vector3.ZERO
	await frames(10)
	ro_run = await _run_at(null, ro_car, ro_base, ro_ahead, 10.0, player, false)
	check(ro_run["struck"] and absf((GameState.MAX_HEALTH - ro_run["health"]) - RunInjury.hit(ro_run["blow"])) < 0.01, "it hurts you the same when you stand in its way (%.1f health gone at %.1f m/s)" % [GameState.MAX_HEALTH - ro_run["health"], ro_run["blow"]])
	await frames(30)
	GameState.health = GameState.MAX_HEALTH

	# Traffic brakes for you; when it reaches you all the same, you are hit.
	var ro_traffic: Node3D = null
	for ro_other in get_tree().get_nodes_in_group("traffic"):
		if not ro_other.police and not ro_other.is_queued_for_deletion():
			ro_traffic = ro_other
			break
	ro_traffic.runs_reds = true
	ro_traffic.global_position = ro_base + ro_side * 20.0 + Vector3(0, 0, 40)
	ro_traffic.look_at_direction(ro_ahead)
	ro_traffic._waypoints.assign([ro_base + ro_side * 20.0 - Vector3(0, 0, 20), ro_base + ro_side * 20.0 - Vector3(0, 0, 40), ro_base + ro_side * 20.0 - Vector3(0, 0, 55)])
	ro_traffic._turning.assign([false, false, false])
	ro_traffic.speed = 9.0
	ro_traffic._stunned = 0.0
	ro_traffic._impatient = 0.0
	# (Whichever car it is: it may just have been going round somebody, 2.9 m out of its lane.)
	ro_traffic.mind = ro_traffic.mind.get_script().new(ro_traffic)
	ro_traffic._aside = 0.0
	ro_traffic._out = Vector3.ZERO
	player.global_position = ro_base + ro_side * 20.0 + Vector3(0, 0.1, 22)
	player.velocity = Vector3.ZERO
	var ro_closest := 99.0
	for i in 300:  # (it brakes, then creeps up to 6 m from you, which takes a few seconds)
		await get_tree().physics_frame
		ro_closest = minf(ro_closest, ro_traffic.global_position.distance_to(player.global_position))
	check(ro_traffic.speed < 0.5 and ro_closest > 3.5 and GameState.health == GameState.MAX_HEALTH, "traffic that sees you 18 m ahead stops short of you (%.1f m away, %.1f m/s, %.1f m out of its lane, for %s), and you are unhurt (%.0f)" % [ro_closest, ro_traffic.speed, ro_traffic._aside, "you" if ro_traffic.mind.who == player else str(ro_traffic.mind.who), GameState.health])
	# It has lost patience (or you stepped out too close): 9 m/s, 2.8 m from its nose.
	ro_traffic._impatient = 3.0
	ro_traffic.speed = 9.0
	player.global_position = ro_traffic.global_position + ro_ahead * (ro_traffic._front + 2.8) + Vector3(0, 0.1, 0)
	player.velocity = Vector3.ZERO
	var ro_after := -1.0
	var ro_at_hit := -1.0
	for i in 90:
		var ro_was: float = ro_traffic.speed
		await get_tree().physics_frame
		if GameState.health < GameState.MAX_HEALTH and ro_at_hit < 0.0:
			ro_at_hit = ro_was
			ro_after = ro_traffic.speed
	check(ro_at_hit > 5.0 and GameState.health < GameState.MAX_HEALTH and GameState.health > 0.0, "a traffic car that reaches you on foot at %.1f m/s hurts you (%.1f health left)" % [ro_at_hit, GameState.health])
	check(ro_after == 0.0, "and its driver stops (%.1f m/s)" % ro_after)
	ro_traffic.remove_from_group("traffic")
	ro_traffic.queue_free()
	GameState.health = GameState.MAX_HEALTH
	await frames(2)

	# A rider in the open. A wall across the slab.
	var ro_wall := StaticBody3D.new()
	var ro_wall_shape := CollisionShape3D.new()
	ro_wall_shape.shape = BoxShape3D.new()
	ro_wall_shape.shape.size = Vector3(12, 3, 1)
	ro_wall.add_child(ro_wall_shape)
	_main.add_child(ro_wall)
	ro_wall.global_position = ro_base - ro_side * 30.0 + ro_ahead * 12.0 + Vector3(0, 1.5, 0)
	var ro_scooter: Node3D = _main.spawn_vehicle("base.scooter", ro_base - ro_side * 30.0 + Vector3(0, 0.3, 0), 0.0, "test:runover2")
	await frames(30)
	var ro_crash: Dictionary = await _ride_into(player, ro_scooter, ro_base - ro_side * 30.0, 5.0)
	check(ro_crash["impact"] > 3.5 and ro_crash["impact"] < 6.0 and ro_crash["aboard"] and absf(ro_crash["lost"] - RunInjury.hit(ro_crash["impact"])) < 0.01 and ro_crash["lost"] > 0.0,
			"a scooter into a wall at %.1f m/s: you keep your seat, hurt as anyone hit at that speed (%.1f health)" % [ro_crash["impact"], ro_crash["lost"]])
	player.exit_vehicle()
	ro_crash = await _ride_into(player, ro_scooter, ro_base - ro_side * 30.0, 12.0)
	check(ro_crash["impact"] > 10.0 and not ro_crash["aboard"] and ro_scooter.driver == null and absf(ro_crash["lost"] - RunInjury.hit(ro_crash["impact"])) < 0.01,
			"at %.1f m/s you are thrown off (%.1f health gone, where a car's driver loses none)" % [ro_crash["impact"], ro_crash["lost"]])
	await frames(30)
	player.exit_vehicle()
	ro_wall.queue_free()
	# Running someone over on a scooter takes the rider off it too.
	ro_crimes.clear()
	ro_walker = _stander(ro_base - ro_side * 30.0 + ro_ahead * 9.0)
	await frames(2)
	GameState.health = GameState.MAX_HEALTH
	ro_run = await _run_at(player, ro_scooter, ro_base - ro_side * 30.0, ro_ahead, 14.0, ro_walker, true)
	check(ro_run["struck"] and ro_scooter.driver == null and absf((GameState.MAX_HEALTH - ro_run["health"]) - RunInjury.hit(ro_run["blow"] * 0.5)) < 0.01,
			"a scooter that runs someone over at %.1f m/s throws its rider too (you lose %.1f, they lose %.1f)" % [ro_run["blow"], GameState.MAX_HEALTH - ro_run["health"], 100.0 - ro_walker.health])
	ro_walker.queue_free()
	await frames(30)
	player.exit_vehicle()
	GameState.health = GameState.MAX_HEALTH
	_main.wanted.clear()

	# Coming down hard. The springs take a 2 m drop; 10 m is a crash.
	ro_car.repair()
	ro_car.speed = 0.0
	ro_car.velocity = Vector3.ZERO
	ro_car.global_position = ro_base + Vector3(0, 0.3, 0)
	ro_car.rotation.y = 0.0
	await frames(60)
	var ro_floor: float = ro_car.global_position.y
	ro_car.global_position.y = ro_floor + 2.0
	await frames(90)
	check(ro_car.on_ground and ro_car.health == 100.0, "a car dropped 2 m lands on its springs unharmed (%.0f health)" % ro_car.health)
	ro_car.global_position.y = ro_floor + 10.0
	var ro_landing := 0.0
	for i in 150:
		await get_tree().physics_frame
		ro_landing = maxf(ro_landing, ro_car.last_impact)
	check(absf(ro_landing - 12.5) < 0.6 and absf((100.0 - ro_car.health) - (ro_landing - 2.5) * 5.0) < 0.01, "dropped 10 m it lands as a crash at %.1f m/s would (%.0f health left)" % [ro_landing, ro_car.health])
	ro_car.repair()
	GameState.health = GameState.MAX_HEALTH
	player.enter_vehicle(ro_car)
	ro_car.global_position.y = ro_floor + 14.0
	ro_landing = 0.0
	for i in 150:
		await get_tree().physics_frame
		ro_landing = maxf(ro_landing, ro_car.last_impact)
	check(ro_landing > 12.0 and absf((GameState.MAX_HEALTH - GameState.health) - (ro_landing - 12.0) * 3.0) < 0.01 and player.vehicle == ro_car, "from 14 m it hurts the driver as that crash would (%.1f m/s, %.1f health gone)" % [ro_landing, GameState.MAX_HEALTH - GameState.health])
	player.exit_vehicle()
	GameState.health = GameState.MAX_HEALTH

	# A blast is a blow too: it does what it did, as a blow away from the car.
	ro_car.repair()
	ro_car.global_position = ro_base + Vector3(0, 0.3, 0)
	await frames(30)
	ro_walker = _stander(ro_car.global_position + ro_side * 5.25)
	player.global_position = ro_car.global_position - ro_side * 5.25 + Vector3(0, 0.1, 0)
	player.velocity = Vector3.ZERO
	await frames(10)
	var ro_gap: float = player.global_position.distance_to(ro_car.global_position)
	var ro_npc_gap: float = ro_walker.global_position.distance_to(ro_car.global_position)
	ro_car.damage.explode()
	check(absf((100.0 - ro_walker.health) - 220.0 * (1.0 - ro_npc_gap / 7.0)) < 0.01 and absf((GameState.MAX_HEALTH - GameState.health) - 80.0 * (1.0 - ro_gap / 7.0)) < 0.01,
			"a blast %.1f m away hurts as it did (they lose %.0f, you %.0f)" % [ro_npc_gap, 100.0 - ro_walker.health, GameState.MAX_HEALTH - GameState.health])
	check(player.velocity.dot(-ro_side) > 1.0, "and throws you away from it (%.1f m/s)" % player.velocity.dot(-ro_side))
	ro_walker.queue_free()
	ro_car.queue_free()
	ro_scooter.queue_free()
	ro_slab.queue_free()
	GameState.crime.disconnect(ro_crime)
	_main.wanted.clear()
	GameState.health = GameState.MAX_HEALTH
	player.global_position = Vector3(2.5, 0, 22)
	player.velocity = Vector3.ZERO
	_main.terrain.build_near_now(player.global_position)
	_main.camera_rig.snap_to_target()
	await frames(5)

	# The two halves together, on a real street: the car's side (who is in its way, the
	# crime) and the body's side (the flight, the landing, getting up) were built apart.
	_empty_the_lane()
	var seam_others := _nobody_around(Vector3(0, 0, 30), 60.0)
	_main.wanted.clear()
	GameState.health = GameState.MAX_HEALTH
	var seam_car: Node3D = _main.spawn_vehicle("base.hatchback", Vector3(-3, 0.3, 44), 0.0, "test:seam")
	var seam_walker := _stander(Vector3(-3, 0, 30))
	var seam_onlooker := _stander(Vector3(2, 0.15, 30))
	await frames(2)
	var seam_run: Dictionary = await _run_at(player, seam_car, Vector3(-3, 0, 44), Vector3(0, 0, -1), 12.0, seam_walker, true)
	check(seam_run["struck"] and seam_walker.state == "thrown" and not seam_onlooker.reports.is_empty(), "run down in the street in front of someone: off their feet, and seen (%s, %d to report, %d stars, hit at %.1f m/s)" % [seam_walker.state, seam_onlooker.reports.size(), _main.wanted.stars, seam_run["blow"]])
	var seam_wait := 0
	var seam_highest := 0.0
	while seam_walker._airborne and seam_wait < 240:
		await get_tree().physics_frame
		seam_wait += 1
		seam_highest = maxf(seam_highest, seam_walker.global_position.y)
	var seam_flew: float = 30.0 - seam_walker.global_position.z
	check(seam_walker.state == "thrown" and seam_flew > 2.0 and seam_highest > 0.3 and absf(seam_walker.global_position.y) < 0.2,
			"they fly the way the car was going and land on the road (%.1f m on, %.2f m up, lying at y %.2f)" % [seam_flew, seam_highest, seam_walker.global_position.y])
	seam_wait = 0
	while seam_walker.state == "thrown" and seam_wait < 600:
		await get_tree().physics_frame
		seam_wait += 1
	check(seam_walker.state == "flee" and absf(seam_walker.health - (100.0 - RunInjury.hit(seam_run["blow"]))) < 0.01 and seam_wait > 150 and seam_wait < 240,
			"hurt as the blow says, they lie three seconds, then get up and run (%s, %.0f health, %.1f s)" % [seam_walker.state, seam_walker.health, seam_wait / 60.0])
	var seam_told: float = await _phoned_in(seam_onlooker)
	check(_main.wanted.stars == 1, "and whoever saw it phones it in: one star (%d, after %.1f s)" % [_main.wanted.stars, seam_told])
	seam_walker.queue_free()
	seam_onlooker.queue_free()
	_main.wanted.clear()

	# You, on foot, and a car rolling down the street with nobody in it. (The street filled
	# up again during that phone call: a car standing there would stop your tumble.)
	# (And still nobody around: whoever runs from what they just saw is run into on the way, or
	# phones about it only now.)
	var seam_back := _empty_the_lane()
	seam_others += _nobody_around(Vector3(0, 0, 30), 60.0)
	player.global_position = Vector3(-3, 0.1, 30)
	player.velocity = Vector3.ZERO
	GameState.health = GameState.MAX_HEALTH
	await frames(5)
	var seam_crimes: Array[String] = []
	var seam_note := func(kind: String, _where: Vector3, _by: Node) -> void: seam_crimes.append(kind)
	GameState.crime.connect(seam_note)
	seam_run = await _run_at(null, seam_car, Vector3(-3, 0, 44), Vector3(0, 0, -1), 12.0, player, false)
	GameState.crime.disconnect(seam_note)
	check(seam_run["struck"] and player.thrown and _main.wanted.stars == 0 and seam_crimes.is_empty() and absf((GameState.MAX_HEALTH - seam_run["health"]) - RunInjury.hit(seam_run["blow"])) < 0.01,
			"a car rolling by itself knocks you down too, and is nobody's crime (%.2f health gone at %.2f m/s, thrown %s, %d stars, crimes %s)" % [GameState.MAX_HEALTH - seam_run["health"], seam_run["blow"], player.thrown, _main.wanted.stars, seam_crimes])
	_back_again(seam_others)
	var seam_health: float = GameState.health
	seam_wait = 0
	var seam_hit := {}
	while player.thrown and seam_wait < 600:
		await get_tree().physics_frame
		seam_wait += 1
		for i in player.get_slide_collision_count():
			var seam_body: Object = player.get_slide_collision(i).get_collider()
			if seam_body is CollisionObject3D and seam_body.collision_layer & (4 | 8):
				seam_hit[seam_body.name] = true
	check(not player.thrown and player.is_on_floor() and 30.0 - player.global_position.z > 1.5 and GameState.health >= seam_health,
			"you tumble along the road and get up, hurt once and not again by the landing (%.1f m on, %.1f s, %.0f health; against %s; %d cars had come back to the lane)" % [30.0 - player.global_position.z, seam_wait / 60.0, GameState.health, seam_hit.keys(), seam_back])
	seam_car.queue_free()
	GameState.health = GameState.MAX_HEALTH

	# What an independent review of the merged halves found. A slab in the air again:
	# nobody near but who the test puts there.
	var fix_base := Vector3(-300, 500, -300)
	var fix_slab := StaticBody3D.new()
	var fix_ground := CollisionShape3D.new()
	fix_ground.shape = BoxShape3D.new()
	fix_ground.shape.size = Vector3(120, 1, 120)
	fix_ground.position = Vector3(0, -0.5, 0)
	fix_slab.add_child(fix_ground)
	_main.add_child(fix_slab)
	fix_slab.global_position = fix_base
	var fix_crimes: Array = []
	var fix_crime := func(kind: String, _where: Vector3, _by: Node) -> void: fix_crimes.append(kind)
	GameState.crime.connect(fix_crime)
	_main.wanted.clear()
	var fix_car: Node3D = _main.spawn_vehicle("base.hatchback", fix_base + Vector3(0, 0.3, 0), 0.0, "test:fix")
	player.global_position = fix_base + Vector3(-6, 0.1, 0)
	player.velocity = Vector3.ZERO
	await frames(60)

	# A car creeping onto someone: under 3 m/s nobody is hurt, but they are told, and move.
	var fix_walker := _stander(fix_base + Vector3(0, 0, -(fix_car._reach.end.z + 0.5)))
	await frames(2)
	var fix_run: Dictionary = await _run_at(player, fix_car, fix_base, Vector3(0, 0, -1), 2.0, fix_walker, false)
	check(fix_run["reached"] and not fix_run["struck"] and fix_walker.state == "flee" and fix_walker.health == 100.0 and fix_crimes.is_empty() and fix_car.health == 100.0,
			"a car creeping onto someone at %.1f m/s hurts nobody, and they get out of its way (%s, %d crimes)" % [fix_run["blow"], fix_walker.state, fix_crimes.size()])
	fix_walker.queue_free()

	# Someone who is not there to be seen (asleep far off, or riding in your taxi) is not
	# there to be hit.
	fix_walker = _stander(fix_base + Vector3(0, 0, -9))
	fix_walker.visible = false
	await frames(2)
	fix_run = await _run_at(player, fix_car, fix_base, Vector3(0, 0, -1), 10.0, fix_walker, true)
	check(fix_run["reached"] and not fix_run["struck"] and fix_walker.state == "walk" and fix_crimes.is_empty(), "a car passes through where a hidden passenger stands (%s, %d crimes)" % [fix_walker.state, fix_crimes.size()])
	fix_walker.queue_free()

	# The tail of a turning car swings out. One person each side of the rear, a hand's
	# width clear of it: turning left, the one on the right is swept, the other is not.
	fix_car.repair()
	fix_car.speed = 0.0
	fix_car.velocity = Vector3.ZERO
	fix_car.global_position = fix_base + Vector3(0, 0.3, 0)
	fix_car.rotation.y = 0.0
	await frames(30)
	var fix_right := _stander(fix_car.global_position + Vector3(fix_car._reach.end.x + 0.12, -0.3, 1.0))
	var fix_left := _stander(fix_car.global_position + Vector3(fix_car._reach.position.x - 0.12, -0.3, 1.0))
	await frames(2)
	player.enter_vehicle(fix_car)
	Input.action_press("move_left")
	for i in 40:
		fix_car.speed = 6.0
		await get_tree().physics_frame
	Input.action_release("move_left")
	fix_car.speed = 0.0
	player.exit_vehicle()
	check(fix_right.health < 100.0 and fix_right.state != "walk" and fix_left.health == 100.0 and fix_crimes == ["run_over"],
			"the tail of a turning car sweeps whoever stands outside the turn, and only them (right %.0f health, left %.0f, %s)" % [fix_right.health, fix_left.health, fix_crimes])
	fix_right.queue_free()
	fix_left.queue_free()
	fix_crimes.clear()
	_main.wanted.clear()
	await frames(2)

	# Punched from right up against them, they still tell (who is punched stays on their feet).
	fix_walker = _stander(fix_base + Vector3(12, 0, 12))
	await frames(2)
	_face(player, fix_walker, 0.3)
	player._punch_cool = 0.0
	await frames(2)
	var fix_punched: Node3D = player.punch()
	var fix_told: float = await _phoned_in(fix_walker)
	check(fix_punched == fix_walker and _main.wanted.stars == 1, "someone punched from 0.3 m away is their own witness (%d stars, after %.1f s)" % [_main.wanted.stars, fix_told])
	fix_walker.queue_free()
	_main.wanted.clear()
	fix_crimes.clear()

	# Down a bank too steep to stand on you come down slower than you would fall: it
	# must not cost more than the drop.
	for fix_case in [[50.0, 3.0], [50.0, 6.0], [70.0, 6.0]]:
		var fix_tilt := deg_to_rad(fix_case[0])
		var fix_length: float = fix_case[1] / sin(fix_tilt)
		var fix_along := Vector3(0, sin(fix_tilt), -cos(fix_tilt))
		var fix_normal := Vector3(0, cos(fix_tilt), sin(fix_tilt))
		var fix_ramp := StaticBody3D.new()
		var fix_ramp_shape := CollisionShape3D.new()
		fix_ramp_shape.shape = BoxShape3D.new()
		fix_ramp_shape.shape.size = Vector3(6, 0.2, fix_length + 0.5)
		fix_ramp.add_child(fix_ramp_shape)
		_main.add_child(fix_ramp)
		fix_ramp.global_position = fix_base + Vector3(30, 0, 30) + fix_along * (fix_length * 0.5) - fix_normal * 0.1
		fix_ramp.rotation.x = fix_tilt
		await frames(3)
		GameState.health = GameState.MAX_HEALTH
		player.get_up()
		player.global_position = fix_base + Vector3(30, 0.1, 30) + fix_along * (fix_length - 0.1) + fix_normal * 0.5
		player.velocity = Vector3.ZERO
		var fix_from_y: float = player.global_position.y
		var fix_slid := 0
		for i in 600:
			await get_tree().physics_frame
			if player.is_on_wall():
				fix_slid += 1
			if player.is_on_floor() and player.global_position.y < fix_base.y + 0.3:
				break
		var fix_drop: float = fix_from_y - player.global_position.y
		var fix_sheer: float = Injury.landing(sqrt(40.0 * fix_drop))
		var fix_cost: float = GameState.MAX_HEALTH - GameState.health
		check(fix_slid > 10 and fix_cost <= fix_sheer + 0.01 and player.last_landing < sqrt(40.0 * fix_drop),
				"sliding %.1f m down a %d° bank costs %.0f health, no more than falling it (%.0f): you land at %.1f m/s, not %.1f" % [fix_drop, fix_case[0], fix_cost, fix_sheer, player.last_landing, sqrt(40.0 * fix_drop)])
		fix_ramp.queue_free()
		await frames(3)
	GameState.health = GameState.MAX_HEALTH

	# Thrown off a scooter by the blow that finishes you: you leave the seat for good,
	# not for the hospital still sitting.
	var fix_scooter: Node3D = _main.spawn_vehicle("base.scooter", fix_base + Vector3(-20, 0.3, 0), 0.0, "test:fix2")
	await frames(30)
	player.enter_vehicle(fix_scooter)
	await frames(2)
	GameState.health = 0.0  # (set, not hurt: the hospital is not part of this)
	player.throw(Vector3(0, 3, -8))
	check(player.vehicle == null and fix_scooter.driver == null and not player.thrown and player._model.pose == "stand", "thrown off by the blow that finishes you, you are out of the seat and on your feet for the hospital (%s)" % player._model.pose)
	GameState.health = GameState.MAX_HEALTH
	player.get_up()
	await frames(5)
	fix_scooter.queue_free()
	fix_car.queue_free()
	fix_slab.queue_free()
	GameState.crime.disconnect(fix_crime)
	_main.wanted.clear()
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
	# Falling there for real, 60 m under the city, it has picked up 49 m/s by the time it
	# is saved. Put back on the road, it must not land with that.
	faller.repair()
	faller.global_position = Vector3(fall_spot.x, -60.0, fall_spot.z)
	# (Onto the road, and not onto a car that comes along it, or in front of one.)
	await _frames_alone(300, Rect2(fall_spot.x - 5.0, fall_spot.z - 60.0, 10.0, 120.0))
	check(faller.global_position.y > -5.0 and faller.on_ground and faller.health == 100.0, "one that fell there by itself is put back whole, not landed at the speed of its fall (y=%.1f, %.0f health)" % [faller.global_position.y, faller.health])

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
	# The street ahead is traffic's too, and may hold a car taken earlier and left where it
	# stopped. With something in the way the scooter got 2.4 m (once, on CI): cleared.
	# (The one car the save section looks for later is put behind the scooter, not freed:
	# freed, "save records the car taken from traffic" failed whenever it stood here.)
	_clear_ahead(scooter, taken_key)
	await frames(2)
	Input.action_press("move_forward")
	# (And kept clear: it got 3.8 m, once, with whoever turned in there meanwhile.)
	var lane_ahead := -scooter.global_basis.z
	var lane_from := Vector2(scooter_start.x - lane_ahead.x * 15.0, scooter_start.z - lane_ahead.z * 15.0)
	await _frames_alone(120, Rect2(lane_from, Vector2.ZERO).expand(lane_from + Vector2(lane_ahead.x, lane_ahead.z) * 60.0).grow(7.0))
	Input.action_release("move_forward")
	var travelled := scooter.global_position.distance_to(scooter_start)
	check(travelled > 8.0, "scooter drove forward (%.1f m; %.1f m/s, %.0f health%s)" % [travelled, scooter.speed, scooter.health, _nearest_to(scooter)])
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
	check(player.visible and player._model.pose == "drive", "whoever drives a car sits in it, behind its windows")
	player.exit_vehicle()
	scooter.global_position = Vector3(3.0, 0.05, 28.5)
	scooter.rotation.y = deg_to_rad(-90)
	scooter.speed = 0.0
	# (Once in some forty runs it came no further than the kerb: what drives by on the lanes it
	# crosses is taken off them, and nobody stands where it goes up.)
	_clear_ahead(scooter, taken_key, 35.0)
	var curb_people := _nobody_around(scooter.global_position, 12.0)
	await frames(2)
	player.enter_vehicle(scooter)
	Input.action_press("move_forward")
	await frames(40)
	Input.action_release("move_forward")
	await frames(30)
	# It stops astride the curb: front wheel on the sidewalk, rear wheel still on the road.
	check(scooter.global_position.x > 6.3 and scooter.global_position.y > 0.05 and _wheel_gap(scooter) < 0.02,
			"scooter rides up the curb (%.2f, %.2f; wheels %.3f m off the ground; %.1f m/s, %.0f health%s)" % [scooter.global_position.x, scooter.global_position.y, _wheel_gap(scooter), scooter.speed, scooter.health, _nearest_to(scooter)])
	_back_again(curb_people)
	check(player.visible, "scooter rider is visible")
	player.exit_vehicle()
	_main.day_night.paused = true
	_main.day_night.set_time(21.0)
	check(Materials.night > 0.9, "windows glow at night (night=%.2f)" % Materials.night)

	print("== A driver gets out ==")
	# Every car on wheels has a driver: who they are is data on the car, and nobody is
	# made of them until they get out. A patrol car's is an officer.
	_main.wanted.clear()
	player.global_position = Vector3(2.5, 0, 22)
	player.velocity = Vector3.ZERO
	_main.camera_rig.snap_to_target()
	# (A chase earlier on may have taken the patrol cars out of town: one more, in the
	# street, made as the traffic makes one.)
	var dg_lanes: RefCounted = _main.traffic.lanes
	var dg_lane: int = dg_lanes.between(dg_lanes.corner(1, 0), dg_lanes.corner(1, 1))
	if get_tree().get_nodes_in_group("on_wheels").filter(func(dg_c: Node) -> bool: return dg_c.police).is_empty():
		var dg_extra: Node3D = load("res://core/traffic_car.gd").new()
		dg_extra.setup(_main.traffic, "base.police_car", Content.vehicles["base.police_car"], dg_lane, 1, dg_lanes.lines[dg_lane][0].lerp(dg_lanes.lines[dg_lane][1], 0.6), 0.0)
		_main.traffic.add_child(dg_extra)
	await frames(5)
	var dg_cars: Array = get_tree().get_nodes_in_group("on_wheels")
	var dg_without: Array = dg_cars.filter(func(dg_c: Node) -> bool: return dg_c.driver.is_empty() or dg_c.driver["role"] != (&"officer" if dg_c.police else &"pedestrian"))
	var dg_dressed: Array = dg_cars.filter(func(dg_c: Node) -> bool: return not dg_c.police and dg_c.driver["look"].has("shirt") and dg_c.driver["look"].has("skin"))
	# (Who is made here is counted, not everyone: someone put out earlier on may go while
	# you stand at a door. Nor who gets off a bus round the corner, core/passengers.gd, nor
	# somebody of the cast who is there because you came near.)
	var dg_known := {}
	for one in get_tree().get_nodes_in_group("npc"):
		dg_known[one] = true
	var dg_strangers := func() -> Array: return get_tree().get_nodes_in_group("npc").filter(func(one: Node) -> bool: return not dg_known.has(one) and not one.is_in_group("passengers") and one.role != &"cast")
	var dg_count := func() -> int: return dg_strangers.call().size()
	var dg_told := func() -> Array: return dg_strangers.call().map(func(one: Node) -> String: return "%s %s, backup %s, %s" % [one.role, one.state, one.backup, one.global_position])
	var dg_before := 0
	check(dg_cars.size() > 5 and dg_cars.any(func(dg_c: Node) -> bool: return dg_c.police) and dg_without.is_empty() and dg_dressed.size() == dg_cars.filter(func(dg_c: Node) -> bool: return not dg_c.police).size(),
			"every car on wheels has a driver, an officer in a patrol car; nobody is made of them while they drive (%d cars, %d of them patrol cars, %d without, %d dressed)" % [dg_cars.size(), dg_cars.filter(func(dg_c: Node) -> bool: return dg_c.police).size(), dg_without.size(), dg_dressed.size()])
	# Who drives is not drawn from the dice (a car more or less must not change what
	# anything else draws): the same car setting out from the same place has the same
	# driver whatever the dice say; and some of them hit back, not all in one shirt.
	var dg_twice: Array = []
	var dg_like: Node3D = _main.traffic.cars().filter(func(dg_c: Node) -> bool: return not dg_c.police and not dg_c.def.get("rider_visible", false))[0]  # (a scooter's rider is anyone, in the open)
	var dg_dice := randi()
	for dg_seed in [1, 2]:
		seed(dg_seed)
		var dg_made: Node3D = load("res://core/traffic_car.gd").new()
		dg_made.setup(_main.traffic, dg_like.vehicle_id, Content.vehicles[dg_like.vehicle_id], 0, 0, Vector3(31, 0, 7), 0.0)
		dg_twice.append(dg_made.driver.duplicate(true))
		dg_made.free()
	seed(dg_dice)
	# (Forty cars setting out from forty places: not the traffic there is now, which is
	# fifteen or so, and some runs none of them one who hits back.)
	var dg_fighters: Dictionary = {}
	var dg_lockers := 0
	for dg_i in 40:
		var dg_made: Node3D = load("res://core/traffic_car.gd").new()
		dg_made.setup(_main.traffic, dg_like.vehicle_id, Content.vehicles[dg_like.vehicle_id], 0, 0, Vector3(31 + dg_i * 7, 0, 7), 0.0)
		dg_fighters[dg_made.driver["fighter"]] = dg_fighters.get(dg_made.driver["fighter"], []) + [dg_made.driver["look"]["shirt"]]
		dg_lockers += int(dg_made.driver["locks"])
		dg_made.free()
	var dg_shirts_both: bool = dg_fighters.has(true) and dg_fighters.has(false) and dg_fighters[true].any(func(dg_s: String) -> bool: return dg_s in dg_fighters[false])
	check(dg_twice[0] == dg_twice[1] and dg_shirts_both and dg_lockers > 0, "the same car from the same place has the same driver whatever the dice say; some drivers hit back, and not by their shirt, and some lock up (%s; %s; %d of 40 lock up)" % [dg_twice[0], dg_fighters, dg_lockers])
	# Go for a car in the street: at its driver's door, facing it, the car stopped and the
	# driver still in it, for as long as it takes to open the door and pull them out.
	# Then they are on the road at their door and run from you; nobody else saw it.
	# (Any car in the town's streets, its driver made one who neither hits back nor locks up:
	# which of the cars there are now are, is luck, and the checks take one after another.)
	var dg_city: Dictionary = _main.region["city"]
	var dg_cell: float = float(dg_city.get("block_size", 40.0)) + float(dg_city.get("road_width", 12.0))
	var dg_town := Rect2(0, 0, int(dg_city.get("blocks_x", 3)) * dg_cell, int(dg_city.get("blocks_z", 3)) * dg_cell)
	# (The one furthest from a crossing: in the middle of one there is no kerb on the far side
	# of the car, and its driver is off down whichever street is nearest without rounding it. So
	# is one whose car is over the middle of the road, going round somebody or fresh from a turn:
	# only if there is no other.)
	var dg_from_crossing := func(dg_o: Node) -> float:
		var dg_at: Vector3 = dg_o.global_position
		var dg_line: PackedVector3Array = dg_lanes.lines[dg_o._under]
		var dg_astray: float = dg_at.distance_to(Geometry3D.get_closest_point_to_segment(dg_at, dg_line[0], dg_line[1]))
		return (-1000.0 if dg_astray > 0.6 else 0.0) + maxf(absf(dg_at.x - roundf(dg_at.x / dg_cell) * dg_cell), absf(dg_at.z - roundf(dg_at.z / dg_cell) * dg_cell))
	var dg_plain := func() -> Node3D:
		var dg_in_town := func(dg_o: Node) -> bool: return dg_town.has_point(Vector2(dg_o.global_position.x, dg_o.global_position.z))  # (not on its way out)
		var dg_any: Array = _main.traffic.cars().filter(func(dg_o: Node) -> bool: return not dg_o.police and not dg_o.locked and not dg_o.def.get("rider_visible", false) and dg_o.hull.size.z < 5.5 and dg_in_town.call(dg_o))  # (round a bus is a longer run)
		var dg_c: Node3D = dg_any.reduce(func(dg_a: Node, dg_b: Node) -> Node: return dg_b if dg_from_crossing.call(dg_b) > dg_from_crossing.call(dg_a) else dg_a)
		dg_c.driver["fighter"] = false
		dg_c.driver["locks"] = false
		return dg_c
	var dg_tc: GDScript = preload("res://core/traffic_car.gd")
	var dg_car: Node3D = dg_plain.call()
	var dg_who: Dictionary = dg_car.driver.duplicate(true)
	var dg_box: AABB = dg_car.get_children().filter(func(dg_n: Node) -> bool: return dg_n.has_meta("aabb"))[0].get_meta("aabb")
	# (Nobody else near, and no officer or patrol car anywhere, for the moment.)
	for one in get_tree().get_nodes_in_group("npc"):
		if _flat_distance(one.global_position, dg_car.global_position) < 25.0:
			one.global_position += Vector3(0, 0, 60)
	var dg_police: Array = get_tree().get_nodes_in_group("police")
	for one in dg_police:
		one.remove_from_group("police")
	player.global_position = dg_car.global_position + dg_car.global_transform.basis.x * 1.6
	var dg_said := said.size()
	dg_car.interact(player)
	for one in dg_police:
		one.add_to_group("police")
	var dg_spot: Transform3D = dg_car.global_transform
	var dg_stopped_at: Vector3 = dg_spot.origin
	var dg_aside: float = (maxf(0.9, dg_car._half_wide) + 0.5) * _main._driving_side()
	var dg_door: Vector3 = dg_spot.origin - dg_spot.basis.x * dg_aside
	await frames(60)
	var dg_stand: Transform3D = dg_car.door() if is_instance_valid(dg_car) else Transform3D()
	var dg_crept: String = "%.3f m at %.2f m/s, knocked %s, touching %s" % [dg_car.global_position.distance_to(dg_spot.origin), dg_car.speed, dg_car._slide, dg_car.mind.touching] if is_instance_valid(dg_car) else "gone"
	var dg_mid: Array = [not player.getting_in.is_empty(), player.vehicle == null, is_instance_valid(dg_car) and dg_car.speed < 0.01 and dg_car.global_position.distance_to(dg_spot.origin) < 0.01,
			_flat_distance(player.global_position, dg_stand.origin) < 0.01, absf(wrapf(player.facing() - dg_stand.basis.get_euler().y, -PI, PI)) < 0.01, dg_count.call() == dg_before, said.slice(dg_said).any(func(dg_s: Array) -> bool: return dg_s[1] == Content.t("carjacked"))]
	var dg_waited := 60
	while player.vehicle == null and dg_waited < 150:
		if is_instance_valid(dg_car) and not dg_car.is_queued_for_deletion():
			dg_spot = dg_car.global_transform  # (stopped, it may still finish a turn)
		await get_tree().physics_frame
		dg_waited += 1
	dg_door = dg_spot.origin - dg_spot.basis.x * dg_aside
	check(dg_mid == [true, true, true, true, true, true, true] and player.vehicle != null and absf(dg_waited / 60.0 - (dg_tc.DOOR_SECONDS + dg_tc.PULL_SECONDS)) < 0.1 and dg_spot.origin.distance_to(dg_stopped_at) < 0.05,
			"go for a car in the street and you stand at its driver's door, facing it, the car stopped and its driver still in it, while the door is opened and they are pulled out (in after %.2f s; %s; the car went %s)" % [dg_waited / 60.0, dg_mid, dg_crept])
	var dg_put_out := func() -> Array: return dg_strangers.call().filter(func(one: Node) -> bool: return one.backup and one.role == &"pedestrian")  # (not one put out in a check long before)
	var dg_out: Array = dg_put_out.call()
	var dg_one: Node3D = dg_out[0] if dg_out.size() == 1 else null
	var dg_got: Array = []
	var dg_far_side := false
	if dg_one:
		# (Put out during the step, they have had that frame's run since: 4.5 m/s.)
		var dg_corners: PackedVector2Array = _main._plan().quad(dg_one.block)
		var dg_block := Rect2(dg_corners[0], dg_corners[2] - dg_corners[0])
		dg_got = [dg_one.state, _flat_distance(dg_one.global_position, dg_door) < 0.1, absf(dg_one.global_position.y - dg_one._footing(dg_one.global_position)) < 0.01,
				[dg_one._body.shirt, dg_one._body.skin, dg_one.fighter] == [dg_who["look"]["shirt"], dg_who["look"]["skin"], dg_who["fighter"]], _main.wanted.stars, dg_count.call() == dg_before + 1,
				dg_block.grow(float(_main.region["city"].get("road_width", 12.0)) + 0.01).has_point(Vector2(dg_door.x, dg_door.z))]  # (the road round the town's edge is all the edge blocks')
		var dg_inside: Rect2 = dg_block.grow(-dg_one._lane - 1.0)
		var dg_into := 0
		var dg_through := 0
		for dg_f in 240:  # (whichever way leads from you: past their own car it is the longer)
			await get_tree().physics_frame
			if is_instance_valid(dg_one) and dg_inside.has_point(Vector2(dg_one.global_position.x, dg_one.global_position.z)):
				dg_into += 1
			# (Their car stands where it stopped, now yours: round it, not through it.)
			var dg_local: Vector3 = dg_spot.affine_inverse() * dg_one.global_position if is_instance_valid(dg_one) else Vector3.INF
			if absf(dg_local.x - dg_box.get_center().x) < dg_box.size.x / 2.0 + 0.2 and absf(dg_local.z - dg_box.get_center().z) < dg_box.size.z / 2.0 + 0.2:
				dg_through += 1
			if dg_local.x * _main._driving_side() > dg_box.size.x / 2.0 and dg_local != Vector3.INF:
				dg_far_side = true
		dg_got.append(is_instance_valid(dg_one) and _flat_distance(dg_one.global_position, dg_spot.origin) > 7.0 and dg_into == 0)  # (round a van it is 7.6)
		dg_got.append(dg_through)
	check(dg_got == ["flee", true, true, true, 0, true, true, true, 0] and dg_far_side and player.vehicle != null,
			"pulled out, the driver is on the road at their door, looking as they did, and runs off round the block beside them (more than 7 m in 4 s, never into it), round their car, not through it; nobody saw it, so no stars (%s; door %s, block %s; to the far side of the car: %s; after 4 s %s; about: %s)" % [dg_got, dg_door, dg_one.block if is_instance_valid(dg_one) else Vector2i(-1, -1), dg_far_side,
			"%s %.1f m off, %s" % [dg_one.state, _flat_distance(dg_one.global_position, dg_spot.origin), dg_one.global_position] if is_instance_valid(dg_one) else "gone", dg_told.call()])
	# Once nobody can see them, they are gone: they are not from here.
	var dg_round_done := true
	if is_instance_valid(dg_one):
		dg_one._state_time = 0.0
		# (Not over a road, or at its curb for the lights, by now: nobody halfway over one
		# vanishes, and the lights may be held. Walking round on the pavement.)
		dg_round_done = not dg_one.is_crossing() or dg_one._crossing_to != dg_one.block  # (round their car long since: a crossing, if anything)
		dg_one._path.clear()
		dg_one._wait_axis = ""
		player.exit_vehicle()
		player.global_position = dg_one.global_position + Vector3(250, 0, 0)
		_main.camera_rig.snap_to_target()
		await frames(70)
	var dg_still: String = "" if not is_instance_valid(dg_one) else "%s, %s, %.0f m from the camera, %s, crossing %s" % [dg_one.state, dg_one.visible, dg_one.global_position.distance_to(get_viewport().get_camera_3d().global_position), dg_one.is_processing(), dg_one.is_crossing()]
	check(dg_got.size() == 9 and dg_round_done and not is_instance_valid(dg_one) and dg_count.call() == dg_before, "once nobody can see them, they are gone (%d made here still about, %d before; %s; round their car long since: %s)" % [dg_count.call(), dg_before, dg_still, dg_round_done])
	player.exit_vehicle()
	_main.wanted.clear()
	# Walk off before it is done and there is no getting in: the driver stays in their
	# car, which drives on once they have got over it.
	var dg_away: Node3D = dg_plain.call()
	player.global_position = dg_away.global_position + dg_away.global_transform.basis.x * 1.6
	player.velocity = Vector3.ZERO
	_main.camera_rig.snap_to_target()
	dg_away.interact(player)
	_main.wanted.clear()  # (whoever saw it is not what this is about; an arrest would end it)
	await frames(20)
	Input.action_press("move_forward")
	await frames(3)
	Input.action_release("move_forward")
	var dg_left_it: bool = player.getting_in.is_empty() and player.vehicle == null
	# (And off the road: whichever way that step went, before the car it drives on into you.)
	player.global_position = Vector3(7.5, 0.2, 22)
	await frames(150)
	check(dg_left_it and player.getting_in.is_empty() and player.vehicle == null and is_instance_valid(dg_away) and dg_away.is_in_group("on_wheels") and not dg_away.driver.is_empty() and dg_away._stunned <= 0.0 and dg_count.call() == dg_before,
			"walk off before it is done and you are not in: the driver stays in their car, and drives on once over it (at the door %s, in a car %s, their car %s, somebody new %s)" % [player.getting_in, player.vehicle != null, "gone" if not is_instance_valid(dg_away) else "on the road %s, driver %s, stunned %.1f" % [dg_away.is_in_group("on_wheels"), not dg_away.driver.is_empty(), dg_away._stunned], dg_told.call()])
	_main.wanted.clear()
	# A driver who hits back gets out to deal with you, and leaves the car standing: a
	# car like any other, to get into once you can.
	var dg_brawler: Node3D = dg_plain.call()
	dg_brawler.driver["fighter"] = true  # (one in four is: this one)
	dg_brawler.driver["locks"] = true  # (and would lock up, but for that)
	var dg_brawl_spot: Transform3D = dg_brawler.global_transform
	player.global_position = dg_brawl_spot.origin + dg_brawl_spot.basis.x * 1.6
	_main.camera_rig.snap_to_target()
	dg_brawler.interact(player)
	_main.wanted.clear()  # (whoever saw it is not what this is about; an arrest would end it)
	var dg_fist: Array = dg_put_out.call()
	var dg_left_there: Array = get_tree().get_nodes_in_group("interactable").filter(func(one: Node) -> bool: return str(one.get("key")).begins_with("taken:") and one.global_position.distance_to(dg_brawl_spot.origin) < 0.01)
	check(dg_fist.size() == 1 and dg_fist[0].state == "fight" and dg_fist[0]._foe == player and (not is_instance_valid(dg_brawler) or dg_brawler.is_queued_for_deletion()) and dg_left_there.size() == 1 and player.vehicle == null and player.getting_in.is_empty(),
			"go for the car of a driver who hits back and they get out and come at you, leaving it standing (%s)" % [dg_fist[0].state if dg_fist.size() == 1 else "nobody"])
	for one in dg_fist:
		one.free()
	GameState.health = GameState.MAX_HEALTH
	if dg_left_there.size() == 1:
		player.global_position = dg_left_there[0].global_position + dg_left_there[0].global_transform.basis.x * 1.6
		dg_left_there[0].interact(player)
		var dg_in_after := 0
		while player.vehicle == null and dg_in_after < 90:
			await get_tree().physics_frame
			dg_in_after += 1
		check(player.vehicle == dg_left_there[0] and absf(dg_in_after / 60.0 - dg_tc.DOOR_SECONDS) < 0.1,
				"and then it is a car like any other: half a second at its door and you are in (in after %.2f s; at the door: %s)" % [dg_in_after / 60.0, player.getting_in])
		player.exit_vehicle()
	_main.wanted.clear()
	# A driver who locks up locks the doors and shouts at you: there is no getting in,
	# nor anything to get in by (it does not glow), and they drive on.
	var dg_locker: Node3D = dg_plain.call()
	dg_locker.driver["locks"] = true  # (one in five of the rest does: this one)
	# (On the move, both times: standing still at a light, a locked car has its window
	# to break, see "Locked cars".)
	dg_locker.speed = maxf(dg_locker.speed, 5.0)
	player.global_position = dg_locker.global_position + dg_locker.global_transform.basis.x * 1.6
	_main.camera_rig.snap_to_target()
	dg_said = said.size()
	dg_locker.interact(player)
	_main.wanted.clear()  # (whoever saw it is not what this is about; an arrest would end it)
	player.update_focus()
	check(dg_locker.locked and player.focus != dg_locker and player.getting_in.is_empty() and player.vehicle == null and said.slice(dg_said).any(func(dg_s: Array) -> bool: return dg_s[1] == Content.t("locked_up")) and dg_locker._stunned <= 0.0 and dg_count.call() == dg_before,
			"go for the car of a driver who locks up and the doors lock: no getting in, it does not glow, and they do not stop (locked %s, at the door %s, in a car %s, stunned %.1f, glows %s, somebody new %s)" % [dg_locker.locked, player.getting_in, player.vehicle != null, dg_locker._stunned, player.focus == dg_locker, dg_told.call()])
	await frames(90)
	dg_said = said.size()
	dg_locker.speed = maxf(dg_locker.speed, 5.0)
	dg_locker.interact(player)
	_main.wanted.clear()  # (whoever saw it is not what this is about; an arrest would end it)
	check(dg_locker.locked and player.getting_in.is_empty() and said.size() == dg_said, "and they stay locked: no going for that door again")
	_main.wanted.clear()
	# Go for a door twice at once and it is one go; put somewhere else meanwhile (taken
	# in, or to hospital, or a game loaded) and you are not at that door any more.
	var dg_twice_car: Node3D = dg_plain.call()
	player.global_position = dg_twice_car.global_position + dg_twice_car.global_transform.basis.x * 1.6
	_main.camera_rig.snap_to_target()
	dg_said = said.size()
	dg_twice_car.interact(player)
	dg_twice_car.interact(player)
	_main.wanted.clear()  # (whoever saw it is not what this is about; an arrest would end it)
	var dg_once: int = said.size() - dg_said
	await frames(20)
	player.get_up()
	var dg_elsewhere := Vector3(7.5, 0.2, 22)  # (on the pavement: in the road a car may come along)
	player.global_position = dg_elsewhere
	await frames(120)
	check(dg_once == 1 and player.getting_in.is_empty() and player.vehicle == null and _flat_distance(player.global_position, dg_elsewhere) < 3.0 and is_instance_valid(dg_twice_car) and not dg_twice_car.driver.is_empty(),
			"go for a door twice at once and it is one go (%d said); put somewhere else meanwhile and you are not at that door any more (%.1f m from there, at the door: %s, in a car: %s, their car still about: %s)" % [dg_once, _flat_distance(player.global_position, dg_elsewhere), player.getting_in, player.vehicle != null, is_instance_valid(dg_twice_car)])
	# Knocked off your feet at the door, and that is the end of it too.
	_main.wanted.clear()
	var dg_knocked: Node3D = dg_plain.call()
	player.global_position = dg_knocked.global_position + dg_knocked.global_transform.basis.x * 1.6
	dg_knocked.interact(player)
	_main.wanted.clear()  # (whoever saw it is not what this is about; an arrest would end it)
	await frames(20)
	player.throw(Vector3(0, 3, 4))
	await frames(150)
	check(player.getting_in.is_empty() and player.vehicle == null and is_instance_valid(dg_knocked) and not dg_knocked.driver.is_empty(), "knocked off your feet at the door, you are not getting in")
	player.get_up()
	# A car wrecked while you are at its door is not one to get into.
	var dg_state := func() -> String: return "thrown %s, away %s, in a car %s, %.0f health, %d stars, at %s" % [player.thrown, player.away, player.vehicle != null, GameState.health, _main.wanted.stars, player.global_position]
	var dg_parked: Node3D = _first_vehicle("base.hatchback")
	var dg_was_at_door := false
	for go in 3:  # (once more if somebody ran you over meanwhile: that ends it too)
		dg_parked.wrecked = false
		GameState.health = GameState.MAX_HEALTH
		player.get_up()
		player.global_position = dg_parked.global_position + dg_parked.global_transform.basis.x * 1.6
		dg_parked.interact(player)
		await frames(10)
		dg_was_at_door = not player.getting_in.is_empty()
		dg_parked.wrecked = true
		await frames(40)
		if not player.thrown:
			break
	check(dg_was_at_door and not player.thrown and player.getting_in.is_empty() and player.vehicle == null, "a car wrecked while you are at its door is not one to get into (at the door first: %s, now: %s; %s)" % [dg_was_at_door, player.getting_in, dg_state.call()])
	dg_parked.wrecked = false
	GameState.health = GameState.MAX_HEALTH
	player.get_up()  # (lying in the road you go for no scooter)
	player.global_position = Vector3(2.5, 0, 22)
	_main.wanted.clear()
	_main.wanted.clear()
	# A scooter's rider is the one you saw on it: no door, just the pull.
	var dg_scooter: Node3D = load("res://core/traffic_car.gd").new()
	dg_scooter.setup(_main.traffic, "base.scooter", Content.vehicles["base.scooter"], dg_lane, 1, dg_lanes.lines[dg_lane][0], 0.0)
	dg_scooter.driver["fighter"] = false
	dg_scooter.driver["locks"] = false
	_main.traffic.add_child(dg_scooter)
	var dg_riders: Array = dg_scooter._model.get_children().filter(func(child: Node) -> bool: return child.get_script() == preload("res://core/humanoid.gd"))  # (on the model: he leans with it)
	var dg_seen: String = dg_riders[0].shirt if dg_riders.size() == 1 else ""
	player.global_position = dg_scooter.global_position + Vector3(1.6, 0, 0)
	_main.camera_rig.snap_to_target()
	dg_scooter.interact(player)
	_main.wanted.clear()  # (whoever saw it is not what this is about; an arrest would end it)
	var dg_pulled := 0
	while player.vehicle == null and dg_pulled < 120:
		await get_tree().physics_frame
		dg_pulled += 1
	var dg_rider: Array = dg_put_out.call()
	check(dg_seen != "" and dg_rider.size() == 1 and dg_rider[0]._body.shirt == dg_seen and dg_rider[0]._body.pants == "denim" and dg_rider[0].state == "flee" and absf(dg_pulled / 60.0 - dg_tc.PULL_SECONDS) < 0.1,
			"take a scooter and its rider is pulled off (%.2f s): the one you saw on it, in a %s shirt (at the door: %s; %s)" % [dg_pulled / 60.0, dg_seen, player.getting_in, dg_state.call()])
	player.exit_vehicle()
	for one in dg_rider:
		one.free()
	_main.wanted.clear()
	# Go for a patrol car and its officer gets out, has seen you, and comes after you.
	var dg_patrol: Node3D = null
	for dg_c in get_tree().get_nodes_in_group("on_wheels"):
		if dg_c.police:
			dg_patrol = dg_c
	check(dg_patrol != null, "there is a patrol car in the street to take")
	if dg_patrol:
		var dg_patrol_spot: Transform3D = dg_patrol.global_transform
		# (The one who saw it is the one put out: nobody else near, and no other officer
		# or patrol car anywhere, for the moment.)
		for one in get_tree().get_nodes_in_group("npc"):
			if _flat_distance(one.global_position, dg_patrol_spot.origin) < 25.0:
				one.global_position += Vector3(0, 0, 60)
		var dg_other_police: Array = get_tree().get_nodes_in_group("police").filter(func(one: Node) -> bool: return one != dg_patrol)
		player.global_position = dg_patrol_spot.origin + dg_patrol_spot.basis.x * 1.6
		_main.camera_rig.snap_to_target()
		var dg_officers: int = dg_other_police.filter(func(one: Node) -> bool: return one.get("backup") != null).size()
		for one in dg_other_police:
			one.remove_from_group("police")
		var dg_patrol_aside: float = (dg_patrol._half_wide + 0.5) * _main._driving_side()
		dg_patrol.interact(player)
		for one in dg_other_police:
			one.add_to_group("police")
		var dg_new: Array = get_tree().get_nodes_in_group("police").filter(func(one: Node) -> bool: return one.get("backup") != null and one.backup and _flat_distance(one.global_position, dg_patrol_spot.origin - dg_patrol_spot.basis.x * dg_patrol_aside) < 0.01)
		await frames(2)
		check(dg_new.size() == 1 and get_tree().get_nodes_in_group("police").filter(func(one: Node) -> bool: return one.get("backup") != null).size() == dg_officers + 1 and _main.wanted.stars >= 1 and dg_new[0].state == "chase" and player.vehicle == null,
				"go for a patrol car and its officer gets out at their door, saw you do it, and comes after you (%d stars, %s)" % [_main.wanted.stars, dg_new[0].state if dg_new.size() == 1 else "nobody"])
		_main.wanted.clear()
		for one in dg_new:
			one.free()
	# Put out beside any side of a block, whichever way they were going and wherever the
	# trouble is, they run along that side: not to the corner nearest them, which can be
	# round the block's corner, through the block.
	var dg_runner: Node3D = _stander(Vector3.ZERO)
	var dg_block := Vector2i(1, 1)
	var dg_round: Array[Vector3] = dg_runner._ring_points(dg_block)
	var dg_centre: Vector3 = (dg_round[0] + dg_round[2]) * 0.5
	var dg_wrong: Array = []
	for dg_side in 4:
		var dg_a: Vector3 = dg_round[dg_side]
		var dg_b: Vector3 = dg_round[(dg_side + 1) % 4]
		var dg_outward: Vector3 = ((dg_a + dg_b) * 0.5 - dg_centre)
		dg_outward.y = 0.0
		dg_outward = dg_outward.normalized()
		for dg_way in [1, -1]:
			for dg_share in [0.3, 0.7]:
				for dg_trouble in [0.0, 1.0]:
					dg_runner.go("walk")
					dg_runner.direction = dg_way
					dg_runner.position = dg_a.lerp(dg_b, dg_share) + dg_outward * (dg_runner._lane + 2.0)
					dg_runner._back_to_walking()
					dg_runner.flee(dg_a.lerp(dg_b, dg_trouble) + dg_outward * 3.0)
					var dg_ends := [dg_runner._ring[dg_runner._index], dg_runner._ring[wrapi(dg_runner._index - dg_runner.direction, 0, 4)]]
					if dg_runner.block != dg_block or not (dg_ends == [dg_a, dg_b] or dg_ends == [dg_b, dg_a]):
						dg_wrong.append([dg_side, dg_way, dg_share, dg_trouble])
	dg_runner.free()
	check(dg_wrong.is_empty(), "beside any side of a block, whichever way they were going and wherever the trouble is, someone runs along that side, not through the block (%d of 32 not: %s)" % [dg_wrong.size(), dg_wrong])
	# Out of town, the way on ends where the ground does: at the water's edge (or the
	# side of a bridge), not over the sea at the height of the town's streets.
	if _main.pier:
		var dg_pier: Vector3 = _main.pier.get_meta("end")
		var dg_shore := _shore_near(_main.world_gen, dg_pier)
		var dg_seaward := Vector3(dg_pier.x - dg_shore.x, 0, dg_pier.z - dg_shore.z).normalized()
		var dg_walker: Node3D = _stander(dg_shore - dg_seaward * 2.0)
		dg_walker._back_to_walking()
		var dg_sea: Vector3 = Vector3.INF
		for dg_turn in [1.0, -1.0]:
			var dg_try: Vector3 = dg_shore + dg_seaward * 30.0 + dg_seaward.cross(Vector3.UP) * 25.0 * dg_turn
			if dg_sea == Vector3.INF and is_nan(dg_walker._footing(dg_try)):
				dg_sea = dg_try
		dg_walker._ring[dg_walker._index] = dg_sea if dg_sea != Vector3.INF else dg_shore  # (the way on is over the sea)
		dg_walker.position.y = dg_walker._footing(dg_walker.position)
		var dg_walk_from: Vector3 = dg_walker.position
		player.global_position = dg_walk_from + Vector3(0, 0, 10)
		_main.terrain.build_near_now(player.global_position)
		_main.camera_rig.snap_to_target()
		dg_walker.set_process(true)
		var dg_wet := 0
		for dg_f in 600:
			await get_tree().physics_frame
			if is_nan(dg_walker._footing(dg_walker.position)) or absf(dg_walker.position.y - dg_walker._footing(dg_walker.position)) > 0.01:
				dg_wet += 1
		var dg_walked: float = _flat_distance(dg_walk_from, dg_walker.position)
		var dg_on: Vector3 = dg_walker._ring[dg_walker._index] - dg_walker.position
		dg_on.y = 0.0
		var dg_at_edge: bool = is_nan(dg_walker._footing(dg_walker.position + dg_on.normalized() * 0.5))
		check(dg_sea != Vector3.INF and dg_walker._abroad and dg_wet == 0 and dg_walked > 1.0 and dg_at_edge,
				"out of town, walking on towards the sea, someone stops at the water's edge (half a metre on is water), on the ground all the way (%.1f m on; %d frames off it; at the edge: %s)" % [dg_walked, dg_wet, dg_at_edge])
		dg_walker.free()
		# A way off the round over the water (round a car put out at the water's edge)
		# ends at the edge too: on round the block from there, not stuck there for good.
		var dg_rounder: Node3D = _stander(dg_shore - dg_seaward * 2.0)
		dg_rounder._back_to_walking()
		dg_rounder.position.y = dg_rounder._footing(dg_rounder.position)
		var dg_off_round: Array[Vector3] = [dg_shore + dg_seaward * 6.0]
		dg_rounder.round_first(dg_off_round)
		dg_rounder.set_process(true)
		var dg_round_wet := 0
		for dg_f in 400:  # (walking pace: at the edge in two or three seconds)
			await get_tree().physics_frame
			if is_nan(dg_rounder._footing(dg_rounder.position)):
				dg_round_wet += 1
		check(is_nan(dg_rounder._footing(dg_off_round[0])) and not dg_rounder.is_crossing() and dg_round_wet == 0 and dg_rounder._abroad,
				"a way off the round over the water ends at the water's edge, and they walk on from there (still on it: %s; %d frames off the ground; %s, out of town %s, %.1f m from the edge, processing %s)" % [dg_rounder.is_crossing(), dg_round_wet, dg_rounder.state, dg_rounder._abroad, _flat_distance(dg_rounder.position, dg_shore), dg_rounder.is_processing()])
		dg_rounder.free()
		player.global_position = Vector3(2.5, 0, 22)
		_main.terrain.build_near_now(player.global_position)
	# Someone from here left out of town is back in it once nobody can see them, at the
	# corner of the nearest block they were walking to (unless that is in view);
	# someone from elsewhere is gone.
	if _main.world_gen and _main.world_gen.roads:
		var dg_far: Vector3 = _main.world_gen.roads.edges[0]["points"][40]
		player.global_position = Vector3(2.5, 0, 22)
		_main.camera_rig.snap_to_target()
		await frames(2)
		var dg_home: Array = []
		for dg_outsider in [false, true]:
			var dg_left: Node3D = _stander(dg_far)
			dg_left.backup = dg_outsider
			dg_left._back_to_walking()
			var dg_abroad: bool = dg_left._abroad
			dg_left._check_timer = 0.0
			dg_left._process(1.0 / 60.0)
			if dg_outsider:
				dg_home.append([dg_abroad, dg_left.is_queued_for_deletion()])
			else:
				dg_home.append([dg_abroad, dg_left._abroad, dg_left.position.distance_to(dg_left._ring[dg_left._index]) < 0.01, Rect2(Vector2(-200, -200), Vector2(1000, 1000)).has_point(Vector2(dg_left.position.x, dg_left.position.z))])
				dg_left.free()
		check(dg_home == [[true, false, true, true], [true, true]],
				"left out of town where nobody can see them, someone from here is back in town at a corner of the nearest block, and someone from elsewhere is gone (%s)" % [dg_home])
		# Not where anyone would see them come: with the camera by that corner, they stay
		# out there for now.
		var dg_seen_left: Node3D = _stander(dg_far)
		dg_seen_left._back_to_walking()
		player.global_position = dg_seen_left._ring[dg_seen_left._index] + Vector3(0, 0, 6)
		_main.camera_rig.snap_to_target()
		await frames(2)
		var dg_camera_gap: float = get_viewport().get_camera_3d().global_position.distance_to(dg_seen_left.position)
		dg_seen_left._check_timer = 0.0
		dg_seen_left._process(1.0 / 60.0)
		check(dg_camera_gap > 90.0 and dg_seen_left._abroad and _flat_distance(dg_seen_left.position, dg_far) < 1.0,
				"but not at a corner the camera is by: then they stay out there for now (%.0f m from the camera)" % dg_camera_gap)
		dg_seen_left.free()
		player.global_position = Vector3(2.5, 0, 22)
		_main.camera_rig.snap_to_target()

	print("== Locked cars ==")
	# Which parked cars are locked, and which of those have an alarm, is the car's data
	# (`security`), each car's lot chosen by where it is parked (its key): not the dice.
	var lk_def: Dictionary = Content.vehicles["base.hatchback"]
	var lk_script: GDScript = preload("res://core/vehicle.gd")
	var lk_lots: Array = []
	for lk_i in 60:
		var lk_made: Node3D = lk_script.new()
		lk_made.setup("base.hatchback", lk_def, "vehicle:%d" % lk_i)
		lk_lots.append([lk_made.security.locked, lk_made.security.has_alarm])
		lk_made.free()
	var lk_again: Node3D = lk_script.new()
	lk_again.setup("base.hatchback", lk_def, "vehicle:7")
	var lk_same: bool = [lk_again.security.locked, lk_again.security.has_alarm] == lk_lots[7]
	lk_again.free()
	var lk_never: Array = []
	for lk_other in [["base.scooter", "vehicle:1"], ["base.boat", "vehicle:2"], ["base.hatchback", "taken:3"]]:
		var lk_one: Node3D = lk_script.new()
		lk_one.setup(lk_other[0], Content.vehicles[lk_other[0]], lk_other[1])
		lk_never.append(lk_one.security.locked)
		lk_one.free()
	var lk_locked: int = lk_lots.filter(func(lk_l: Array) -> bool: return lk_l[0]).size()
	var lk_alarmed: int = lk_lots.filter(func(lk_l: Array) -> bool: return lk_l[1]).size()
	check(lk_same and lk_locked > 24 and lk_locked < 48 and lk_alarmed * 4 > lk_locked and lk_alarmed * 4 < lk_locked * 3 and lk_lots.all(func(lk_l: Array) -> bool: return lk_l[0] or not lk_l[1]) and lk_never == [false, false, false],
			"parked cars are locked by where they are parked, about as many as their data says, some with an alarm; nothing else is ever locked (%d of 60 locked, %d with an alarm; scooter, boat, a car you took: %s)" % [lk_locked, lk_alarmed, lk_never])
	# Go for a locked car and you break its window: at once, glass on the road. With an
	# alarm, it goes off, the hazard lights blink, and an officer who could not see it
	# from where they are hears it. Then it takes as long as the car's security says to
	# reach in, and the door, and you are in.
	var lk_car: Node3D = null
	var lk_key := ""
	for lk_v in get_tree().get_nodes_in_group("vehicle"):
		if lk_car == null and lk_v.vehicle_id == "base.hatchback" and not String(lk_v.key).begins_with("taken:") and lk_v.driver == null:
			lk_car = lk_v
	check(lk_car != null, "there is a parked car to break into")
	if lk_car:
		lk_key = String(lk_car.key)
		lk_car.security._locks = true  # (this one is: locked, and with an alarm)
		lk_car.security.has_alarm = true
		lk_car.security.set_window(false)
		_main.wanted.clear()
		for one in get_tree().get_nodes_in_group("npc"):
			if _flat_distance(one.global_position, lk_car.global_position) < 25.0:
				one.global_position += Vector3(0, 0, 60)
		var lk_police: Array = get_tree().get_nodes_in_group("police")
		for one in lk_police:
			one.remove_from_group("police")
		var lk_cop: Node3D = _main.spawn_cop_at(lk_car.global_position + Vector3(45, 0, 0))
		lk_cop.go("walk")
		player.global_position = lk_car.global_position + lk_car.global_transform.basis.x * 1.6
		_main.camera_rig.snap_to_target()
		# (You stand in the road at that door for two seconds: nothing drives by meanwhile, as a
		# car that knocks you down ends it. And on your feet, whatever came before.)
		player.get_up()
		var lk_moving: Array = get_tree().get_nodes_in_group("on_wheels").filter(func(lk_w: Node) -> bool: return lk_w != lk_car and lk_w.is_physics_processing())
		for lk_w in lk_moving:
			lk_w.set_physics_process(false)
		var lk_knocked := false
		var lk_glowed: bool = lk_car.can_interact(player)
		var lk_glass_before: int = get_tree().get_nodes_in_group("broken_glass").size()
		lk_car.interact(player)
		var lk_at_once: Array = [lk_car.security.window_broken, lk_car.security.locked, absf(lk_car.security.alarm_left - lk_car.security.ALARM_SECONDS) < 0.01, lk_car.lights.hazards,
				_main.wanted.stars >= 1, get_tree().get_nodes_in_group("broken_glass").size() == lk_glass_before + 1,
				not player.getting_in.is_empty()]
		var lk_both := 0
		var lk_none := 0
		var lk_waited := 0
		while player.vehicle == null and lk_waited < 240:
			await get_tree().physics_frame
			lk_waited += 1
			lk_knocked = lk_knocked or player.thrown
			var lk_lit: Array = [lk_car.lights._left.any(func(lk_m: Node) -> bool: return lk_m.visible), lk_car.lights._right.any(func(lk_m: Node) -> bool: return lk_m.visible)]
			lk_both += int(lk_lit == [true, true])
			lk_none += int(lk_lit == [false, false])
		_main.wanted.clear()
		lk_cop.free()
		for one in lk_police:
			one.add_to_group("police")
		check(lk_glowed and lk_at_once == [true, false, true, true, true, true, true] and player.vehicle == lk_car
				and absf(lk_waited / 60.0 - (lk_car.DOOR_SECONDS + lk_car.security.break_in_seconds())) < 0.1 and lk_both > 10 and lk_none > 10,
				"go for a locked car and you break its window: glass on the road; its alarm goes off, the hazard lights blink, and an officer 45 m off who could not see it hears it; in after %.2f s (%s; both lights on %d frames, both off %d; knocked down meanwhile: %s)" % [lk_waited / 60.0, lk_at_once, lk_both, lk_none, lk_knocked])
		var lk_crumbs: MeshInstance3D = get_tree().get_nodes_in_group("broken_glass").back()
		var lk_corners: PackedVector3Array = lk_crumbs.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var lk_widest := 0.0
		for lk_i in range(0, lk_corners.size(), 3):
			lk_widest = maxf(lk_widest, lk_corners[lk_i].distance_to(lk_corners[lk_i + 1]))
		check(lk_corners.size() > 600 and lk_widest < 0.09, "that glass is crumbs: %d corners, the widest of them %.0f mm" % [lk_corners.size(), lk_widest * 1000.0])
		# The alarm sounds its time and stops.
		lk_car.security.alarm_left = 0.05
		await frames(6)
		check(lk_car.security.alarm_left <= 0.0 and not lk_car.lights.hazards and not lk_car.security._alarm.playing,
				"and the alarm stops after its time, the hazard lights too")
		player.exit_vehicle()
		# A car with no alarm: breaking in is seen, not heard. The same officer, as far off,
		# does not know.
		var lk_quiet: Node3D = lk_car
		lk_quiet.security.has_alarm = false
		lk_quiet.security.set_window(false)
		for one in lk_police:
			one.remove_from_group("police")
		var lk_cop2: Node3D = _main.spawn_cop_at(lk_quiet.global_position + Vector3(45, 0, 0))
		lk_cop2.go("walk")
		player.global_position = lk_quiet.global_position + lk_quiet.global_transform.basis.x * 1.6
		# (Someone walking by who sees it phones it in later: what is checked here is that
		# nobody hears it.)
		lk_quiet.interact(player)
		var lk_quiet_said: Array = [lk_quiet.security.window_broken, lk_quiet.security.alarm_left, lk_quiet.lights.hazards, _main.wanted.stars]
		lk_cop2.free()
		for one in lk_police:
			one.add_to_group("police")
		# Walk off before you are in: the window stays broken, and the car is not locked
		# any more. Next time it is the door, and half a second.
		await frames(20)
		Input.action_press("move_forward")
		await frames(4)
		Input.action_release("move_forward")
		var lk_off: Array = [player.vehicle == null, player.getting_in.is_empty(), lk_quiet.security.window_broken, lk_quiet.security.locked]
		_main.wanted.clear()
		player.global_position = lk_quiet.global_position + lk_quiet.global_transform.basis.x * 1.6
		lk_quiet.interact(player)
		var lk_second := 0
		while player.vehicle == null and lk_second < 120:
			await get_tree().physics_frame
			lk_second += 1
		check(lk_quiet_said == [true, 0.0, false, 0] and lk_off == [true, true, true, false] and player.vehicle == lk_quiet and absf(lk_second / 60.0 - lk_quiet.DOOR_SECONDS) < 0.1,
				"with no alarm, an officer as far off does not know; walk off and the window stays broken, the car unlocked: next time half a second at the door (%s; %s; in after %.2f s)" % [lk_quiet_said, lk_off, lk_second / 60.0])
		for lk_w in lk_moving:
			if is_instance_valid(lk_w):
				lk_w.set_physics_process(true)
		player.exit_vehicle()
		_main.wanted.clear()
		# Saved, a broken window is in the save (and back after loading: below); new again,
		# the car is whole and locked, as it was.
		var lk_saved: Dictionary = _main.build_save_data()["world"]["vehicles"]
		var lk_whole_saved: bool = lk_saved.keys().all(func(lk_k: String) -> bool: return lk_k == lk_key or not lk_saved[lk_k].has("window_broken"))
		check(lk_saved.get(lk_key, {}).get("window_broken", false) and lk_whole_saved, "a broken window is saved, and only that one")
		var lk_spare: Node3D = lk_script.new()
		lk_spare.setup("base.hatchback", lk_def, "vehicle:7")
		_main.dynamic_root.add_child(lk_spare)
		lk_spare.global_position = Vector3(-40, 0, -40)
		lk_spare.security._locks = true
		lk_spare.security.set_window(true)
		lk_spare.repair()  # (as the pump's attendant does: the dents)
		var lk_pumped: Array = [lk_spare.security.window_broken, lk_spare.security.locked]
		lk_spare.home = Transform3D(Basis(), Vector3(-300, 0, -300))  # (where nobody sees it come back)
		lk_spare.global_position = Vector3(-300, 0, -260)
		lk_spare.wrecked = true
		lk_spare._wrecked_for = lk_spare.TOW_AFTER
		lk_spare._tow_wreck(0.0)
		check(lk_pumped == [true, false] and not lk_spare.wrecked and not lk_spare.security.window_broken and lk_spare.security.locked and not lk_spare.security._window.visible,
				"dents fixed at a pump, the window stays broken; new again (a wreck towed back), it is whole and the car locked as before (%s)" % [lk_pumped])
		lk_spare.free()
	# A driver locked in, standing still (at a light, in a queue): the window, and they are
	# pulled out as anyone is. Moving, there is no going for it.
	var lk_town_cell: float = float(_main.region["city"].get("block_size", 40.0)) + float(_main.region["city"].get("road_width", 12.0))
	var lk_town := Rect2(0, 0, int(_main.region["city"].get("blocks_x", 3)) * lk_town_cell, int(_main.region["city"].get("blocks_z", 3)) * lk_town_cell)
	var lk_taken_car: Node3D = null
	var lk_taken_at := Vector3.INF
	var lk_in: Array = _main.traffic.cars().filter(func(lk_c: Node) -> bool: return not lk_c.police and not lk_c.def.get("rider_visible", false) and lk_town.has_point(Vector2(lk_c.global_position.x, lk_c.global_position.z)))
	check(not lk_in.is_empty(), "there is a car in the town's traffic to go for")
	# (Its door is on the road: whoever comes along it meanwhile would run you over.)
	var lk_hold := func(lk_but: Node3D) -> void:
		for lk_c: Node3D in _main.traffic.cars():
			if lk_c != lk_but and _flat_distance(lk_c.global_position, lk_but.global_position) < 60.0:
				lk_c._stunned = 6.0
	if not lk_in.is_empty():
		var lk_locker: Node3D = dg_plain.call()  # (in its lane: halfway through a turn, or round somebody, it is parted from them where it stands)
		lk_hold.call(lk_locker)
		lk_locker.driver["fighter"] = false
		lk_locker.locked = true
		lk_locker.speed = maxf(lk_locker.speed, 5.0)  # (on the move: it may have been standing at a light)
		var lk_moving_glow: bool = lk_locker.can_interact(player)
		lk_locker.speed = 0.0
		lk_locker._stunned = 1.0  # (standing: at a light)
		var lk_spot: Transform3D = lk_locker.global_transform
		player.global_position = lk_spot.origin + lk_spot.basis.x * 1.6
		_main.camera_rig.snap_to_target()
		var lk_standing_glow: bool = lk_locker.can_interact(player)
		lk_locker.interact(player)
		_main.wanted.clear()  # (whoever saw it is not what this is about)
		var lk_pull := 0
		while player.vehicle == null and lk_pull < 300:
			await get_tree().physics_frame
			lk_pull += 1
		var lk_tc: GDScript = preload("res://core/traffic_car.gd")
		var lk_taken: Node3D = player.vehicle
		var lk_moved: float = _flat_distance(lk_taken.global_position, lk_spot.origin) if lk_taken else INF
		check(not lk_moving_glow and lk_standing_glow and lk_taken != null and lk_taken.security.window_broken and not lk_taken.security.locked and lk_moved < 0.05
				and absf(lk_pull / 60.0 - (lk_tc.DOOR_SECONDS + lk_tc.PULL_SECONDS + lk_taken.security.break_in_seconds())) < 0.1,
				"a driver locked in: moving, no going for it; standing still, you break the window and pull them out (in after %.2f s), the car where it stood (%.2f m on); the car you take has that window broken" % [lk_pull / 60.0, lk_moved])
		if lk_taken:
			lk_taken_car = lk_taken
			lk_taken_at = lk_taken.global_position
		player.exit_vehicle()
	# Break the window of another and walk off: it stays broken, the doors no longer
	# locked, and the driver locks nothing any more. Back at it, the door and the pull.
	lk_in = _main.traffic.cars().filter(func(lk_c: Node) -> bool: return not lk_c.police and not lk_c.def.get("rider_visible", false) and lk_town.has_point(Vector2(lk_c.global_position.x, lk_c.global_position.z)))
	if not lk_in.is_empty():
		var lk_back: Node3D = lk_in[0]
		lk_hold.call(lk_back)
		lk_back.driver["fighter"] = false
		lk_back.driver["locks"] = true
		lk_back.locked = true
		lk_back.speed = 0.0
		lk_back._stunned = 1.0
		var lk_back_spot: Transform3D = lk_back.global_transform
		player.global_position = lk_back_spot.origin + lk_back_spot.basis.x * 1.6
		_main.camera_rig.snap_to_target()
		lk_back.interact(player)
		_main.wanted.clear()
		await frames(20)
		Input.action_press("move_forward")
		await frames(4)
		Input.action_release("move_forward")
		var lk_left_it: Array = [player.vehicle == null, player.getting_in.is_empty(), lk_back._glass != null and lk_back._glass.window_broken, lk_back.locked]
		player.global_position = lk_back.global_position + lk_back.global_transform.basis.x * 1.6
		lk_back.interact(player)
		_main.wanted.clear()
		var lk_again_in := 0
		while player.vehicle == null and lk_again_in < 300:
			await get_tree().physics_frame
			lk_again_in += 1
		var lk_tc2: GDScript = preload("res://core/traffic_car.gd")
		check(lk_left_it == [true, true, true, false] and player.vehicle != null and absf(lk_again_in / 60.0 - (lk_tc2.DOOR_SECONDS + lk_tc2.PULL_SECONDS)) < 0.1,
				"break a locked-in driver's window and walk off: it stays broken, the doors no longer locked; back at it, the door and the pull, and you are in (after %.2f s; %s%s)" % [lk_again_in / 60.0, lk_left_it, "; run over" if player.thrown or GameState.health < 100.0 else ""])
		if player.vehicle:
			player.exit_vehicle()
	_main.wanted.clear()

	await _test_handling(player, touch)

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
	# (A car left standing in the street is run into by the traffic: it is where it stands
	# now that the save has to keep.)
	var lk_pushed := 0.0
	if lk_taken_car:
		lk_pushed = _flat_distance(lk_taken_car.global_position, lk_taken_at)
		lk_taken_at = lk_taken_car.global_position
	check(_main.save_game(), "game saved")
	var save_data := GameState.read_save()
	check(save_data.get("world", {}).get("removed", []).size() == 1, "save records the drunk water bottle")
	check(save_data.get("world", {}).get("added", []).size() == 1, "save records the put-down parcel")
	check(save_data.get("world", {}).get("vehicles", {}).has(taken_key), "save records the car taken from traffic (%s)" % taken_key)
	check(FileAccess.get_file_as_string(GameState.save_path).length() < 8000, "save file is small (%d bytes)" % FileAccess.get_file_as_string(GameState.save_path).length())

	player.global_position = Vector3(100, 0, 100)
	_main.day_night.set_time(10.0)
	GameState.earn(9999)
	GameState.carry("base.parcel_box")
	# (A clerk who has run when the game is loaded is back behind the till after it.)
	var gone_clerk: Node3D = _main._clerks.get("24H MARKET")
	gone_clerk.take_hit(10.0, player)
	var clerk_ran: bool = gone_clerk.state == "flee"
	check(_main.load_game(), "game loaded")
	await frames(5)
	var lk_loaded: Node3D = _main._find_by_key(lk_key) if lk_key != "" else null
	var lk_taken_back: Array = get_tree().get_nodes_in_group("vehicle").filter(func(lk_v: Node) -> bool: return String(lk_v.key).begins_with("taken:") and _flat_distance(lk_v.global_position, lk_taken_at) < 0.5)
	check(lk_key == "" or (lk_loaded != null and lk_loaded.security.window_broken and lk_loaded.security._window.visible),
			"a car whose window you broke is still so after loading")
	var lk_nearest: Array = get_tree().get_nodes_in_group("vehicle").map(func(lk_v: Node) -> Array: return [snappedf(_flat_distance(lk_v.global_position, lk_taken_at), 0.1), lk_v.key])
	lk_nearest.sort()
	var lk_by: Array = _main.traffic.cars().map(func(lk_c: Node) -> Array: return [snappedf(_flat_distance(lk_c.global_position, lk_taken_at), 0.1), snappedf(lk_c.speed, 0.1)])
	lk_by.sort()
	check(lk_taken_at == Vector3.INF or (lk_taken_back.size() == 1 and lk_taken_back[0].security.window_broken),
			"and so is one you took from a driver locked in (%d there; it had been pushed %.1f m before the save; nearest %s, of the traffic %s)" % [lk_taken_back.size(), lk_pushed, lk_nearest.slice(0, 2), lk_by.slice(0, 2)])
	var back_clerk: Node3D = _main._clerks.get("24H MARKET")
	var clerks_now: int = get_tree().get_nodes_in_group("npc").filter(func(one: Node) -> bool: return one.role == &"clerk").size()
	check(clerk_ran and not is_instance_valid(gone_clerk) and back_clerk != null and back_clerk.state == "stand" and back_clerk.health == 100.0
			and _main._find_by_key("shop:24H MARKET").keeper == back_clerk and clerks_now == _main._clerks.size(),
			"a loaded game has every open shop's clerk behind the till, whatever they were doing (%d of them)" % clerks_now)
	check(player.global_position.distance_to(saved_pos) < 0.1, "player position restored")
	check(GameState.money == saved_money, "money restored")
	check(absf(_main.day_night.time_of_day - 21.0) < 0.05, "time of day restored (%.2f, saved at %.2f)" % [_main.day_night.time_of_day, float(save_data.get("time_of_day", -1.0))])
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
	_pick_up(jobs.parcel_node())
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

	await _test_break_ins(player)

	await frames(60)
	_finish()


## Someone else's homes (core/house.gd): locked, forced at the door (a crime), an alarm
## that officers hear, a room to walk into, and something in it worth taking.
func _test_break_ins(player: CharacterBody3D) -> void:
	print("== Break-ins ==")
	var houses: Array[Node3D] = _main.houses
	var bi_cfg: Dictionary = _main.region["city"]["houses"]
	var bi_blocks: Array = houses.map(func(h: Node3D) -> Vector2i: return Vector2i(floori((h.global_position.x - 6.0) / 52.0), floori((h.global_position.z - 6.0) / 52.0)))
	var bi_listed: Array = bi_cfg["blocks"].map(func(b: Array) -> Vector2i: return Vector2i(int(b[0]), int(b[1])))
	var bi_unique := {}
	for b in bi_blocks:
		bi_unique[b] = true
	check(houses.size() >= 3 and houses.size() <= bi_listed.size() and bi_unique.size() == houses.size() and bi_blocks.all(func(b: Vector2i) -> bool: return bi_listed.has(b)),
			"Bayport has someone else's homes, one in each block it names (%d of %d: %s)" % [houses.size(), bi_listed.size(), bi_blocks])
	var bi_doors: Array = houses.map(func(h: Node3D) -> Vector3: return h.doorway())
	check(not _main.jobs.shops.any(func(s: Dictionary) -> bool: return bi_doors.any(func(d: Vector3) -> bool: return _flat_distance(s["pos"], d) < 2.0))
			and not _main.shop_counters.any(func(c: Dictionary) -> bool: return bi_doors.any(func(d: Vector3) -> bool: return _flat_distance((c["door"] as Transform3D).origin, d) < 3.0))
			and (_main.home == null or bi_doors.all(func(d: Vector3) -> bool: return _flat_distance(d, _main.home.global_position) > 4.0)),
			"none of them is a shop, a shop you walk into, or your home")

	# Built in place of a plain shophouse, from the same dice: the city's rng is left where
	# the shophouse would have left it, so nothing built after it moves.
	var bi_style: Dictionary = _main.region["city"].get("buildings", {})
	var bi_rng := RandomNumberGenerator.new()
	var bi_kit := StreetKitScript.new(null, null, null, bi_rng, bi_style)
	bi_kit.dry = true
	var bi_after := []
	for bi_way in ["ruko", "other_home"]:
		bi_rng.seed = 4242
		if bi_way == "ruko":
			bi_kit.ruko(5.6, 3, "SHOP")
		else:
			bi_kit.other_home(5.6, 3, "SHOP", 2)
		bi_after.append(bi_rng.state)
	check(bi_after[0] == bi_after[1], "a house leaves the city's dice where a plain shophouse would (%s)" % [bi_after])

	# Which ones have an alarm is chosen by the key, not the dice: the same in every game,
	# and about the share the region says.
	var bi_script: GDScript = preload("res://core/house.gd")
	var bi_alarms := 0
	var bi_same := true
	for i in 60:
		var bi_one: Node3D = bi_script.new()
		bi_one.setup(Transform3D(), 5.6, "house:%d,%d" % [i, i * 7], bi_cfg)
		var bi_two: Node3D = bi_script.new()
		bi_two.setup(Transform3D(), 5.6, "house:%d,%d" % [i, i * 7], bi_cfg)
		bi_alarms += int(bi_one.has_alarm)
		bi_same = bi_same and bi_one.has_alarm == bi_two.has_alarm
		bi_one.free()
		bi_two.free()
	check(bi_same and bi_alarms > 18 and bi_alarms < 42, "a house's alarm is chosen by where it is, about as many as the region says (%d of 60)" % bi_alarms)

	var bi_house: Node3D = null
	var bi_quiet_house: Node3D = null
	for h in houses:
		if h.has_alarm and bi_house == null:
			bi_house = h
		elif not h.has_alarm and bi_quiet_house == null:
			bi_quiet_house = h
	check(bi_house != null and bi_quiet_house != null, "some have an alarm and some do not")
	if bi_house == null or bi_quiet_house == null:
		return
	var bi_police: Array = get_tree().get_nodes_in_group("police")
	for one in bi_police:
		one.remove_from_group("police")
	_main.wanted.clear()
	GameState.health = GameState.MAX_HEALTH
	player.get_up()

	# Nobody about: no one sees the door being forced. It glows; it takes the region's
	# time at the door, and then it gives: it swings in and is no longer solid, and the
	# alarm goes off (its lamp blinks), which an officer 45 m off, out of sight, hears.
	for one in get_tree().get_nodes_in_group("npc"):
		if _flat_distance(one.global_position, bi_house.global_position) < 25.0:
			one.global_position += Vector3(0, 0, 80)
	var bi_cop: Node3D = _main.spawn_cop_at(bi_house.global_position - bi_house.global_transform.basis.z * 45.0)
	bi_cop.go("walk")
	bi_cop.set_physics_process(false)  # (stays where it was put: it is there to hear)
	bi_cop.set_process(false)
	player.global_position = bi_house.global_position + Vector3.UP * 0.1
	await frames(3)
	player.update_focus()
	var bi_glowed: bool = player.focus == bi_house
	var bi_solid_before: bool = not bi_house._door_shape.disabled
	# (Someone walking by who sees it phones it in later: what is checked here is that
	# nobody knows until the alarm.)
	bi_house.interact(player)
	var bi_at_start: Array = [not player.getting_in.is_empty(), _main.wanted.stars, bi_house.forced]
	var bi_waited := 0
	var bi_lit := 0
	var bi_dark := 0
	while not bi_house.forced and bi_waited < 600:
		await get_tree().physics_frame
		bi_waited += 1
	for i in 60:
		await get_tree().physics_frame
		bi_lit += int(bi_house._lamp.visible)
		bi_dark += int(not bi_house._lamp.visible)
	var bi_given: Array = [bi_house.forced, bi_house._door_shape.disabled, bi_house.alarm_left > 0.0, bi_house._alarm.playing, _main.wanted.stars, bi_house.can_interact(player)]
	check(bi_glowed and bi_solid_before and bi_at_start == [true, 0, false] and absf(bi_waited / 60.0 - float(bi_cfg["break_in_seconds"])) < 0.1
			and bi_given == [true, true, true, true, 1, false] and bi_lit > 10 and bi_dark > 10,
			"force a locked front door with nobody about: no star until it gives after %.2f s; then it swings in, the alarm goes off and an officer 45 m off hears it (%s; %s; lamp lit %d frames, dark %d)" % [bi_waited / 60.0, bi_at_start, bi_given, bi_lit, bi_dark])
	bi_cop.free()

	# In you go, through the doorway into the room.
	_main.camera_rig.yaw = atan2(-bi_house.global_transform.basis.z.x, -bi_house.global_transform.basis.z.z)
	await frames(2)
	Input.action_press("move_forward")
	await frames(70)
	Input.action_release("move_forward")
	await frames(5)
	var bi_in: Vector3 = bi_house.global_transform.affine_inverse() * player.global_position
	check(bi_in.z > 2.0 and bi_in.z < 6.6 and absf(bi_in.x) < 1.0, "and you walk in off the street, into the front room (%.1f m past the door)" % (bi_in.z - 0.65))

	# What is worth taking glows on the sideboard; take it and it is money in your pocket.
	player.global_position = bi_house.stash_position() - bi_house.global_transform.basis.z * 0.9 + Vector3.DOWN * 0.6
	await frames(3)
	player.update_focus()
	var bi_stash: Node3D = player.focus
	var bi_money := GameState.money
	var bi_is_stash: bool = bi_stash != null and String(bi_stash.get("key")) == "%s:stash" % bi_house.key
	if bi_is_stash:
		bi_stash.interact(player)
	await frames(2)
	check(bi_is_stash and GameState.money - bi_money == int(Content.items[String(bi_cfg["stash"])]["cash"]["amount"]) and _main._find_by_key("%s:stash" % bi_house.key) == null,
			"the cash on the sideboard glows; take it and it is yours ($%d)" % (GameState.money - bi_money))

	# Saved and loaded: what you took stays gone (and only that), the door is whole and
	# locked again, and the alarm quiet.
	_main.wanted.clear()
	player.global_position = bi_house.global_position - bi_house.global_transform.basis.z * 2.0 + Vector3.UP * 0.2
	await frames(2)
	_main.save_game()
	var bi_removed: Array = _main.build_save_data()["world"]["removed"].filter(func(k: String) -> bool: return k.ends_with(":stash"))
	_main.load_game()
	await frames(2)
	check(bi_removed == ["%s:stash" % bi_house.key] and _main._find_by_key("%s:stash" % bi_house.key) == null
			and houses.all(func(h: Node3D) -> bool: return h == bi_house or _main._find_by_key("%s:stash" % h.key) != null)
			and not bi_house.forced and not bi_house._door_shape.disabled and bi_house.alarm_left <= 0.0 and not bi_house._alarm.playing,
			"saved and loaded, what you took stays gone and only that; the door is whole and locked again, the alarm quiet (%s)" % [bi_removed])

	# A house with no alarm: forced with nobody about, nobody knows. Walk off before it
	# gives and it stays shut. Someone close by who sees you at it phones it in.
	for one in get_tree().get_nodes_in_group("npc"):
		if _flat_distance(one.global_position, bi_quiet_house.global_position) < 25.0:
			one.global_position += Vector3(0, 0, 80)
	var bi_cop2: Node3D = _main.spawn_cop_at(bi_quiet_house.global_position - bi_quiet_house.global_transform.basis.z * 45.0)
	bi_cop2.go("walk")
	bi_cop2.set_physics_process(false)
	bi_cop2.set_process(false)
	player.get_up()
	player.global_position = bi_quiet_house.global_position + Vector3.UP * 0.1
	await frames(3)
	bi_quiet_house.interact(player)
	await frames(30)
	_main.camera_rig.yaw = atan2(bi_quiet_house.global_transform.basis.z.x, bi_quiet_house.global_transform.basis.z.z)
	Input.action_press("move_forward")
	await frames(4)
	Input.action_release("move_forward")
	await frames(int(float(bi_cfg["break_in_seconds"]) * 60.0) + 10)
	var bi_off: Array = [player.getting_in.is_empty(), bi_quiet_house.forced, bi_quiet_house._door_shape.disabled, _main.wanted.stars]
	_main.wanted.clear()
	player.global_position = bi_quiet_house.global_position + Vector3.UP * 0.1
	await frames(3)
	bi_quiet_house.interact(player)
	var bi_q := 0
	while not bi_quiet_house.forced and bi_q < 600:
		await get_tree().physics_frame
		bi_q += 1
	await frames(10)
	var bi_quiet_said: Array = [bi_quiet_house.forced, bi_quiet_house.alarm_left, _main.wanted.stars]
	bi_cop2.free()
	check(bi_off == [true, false, false, 0] and bi_quiet_said == [true, 0.0, 0],
			"with no alarm and nobody about, nobody knows; walk off before it gives and it stays shut (%s; %s)" % [bi_off, bi_quiet_said])
	# Overnight the door is mended.
	_main.sleep_until(8.0)
	await frames(2)
	check(not bi_quiet_house.forced and not bi_quiet_house._door_shape.disabled, "and by morning it is mended")
	# A passer-by a few metres off sees you at it, and phones it in.
	var bi_npc: Node3D = null
	for one in get_tree().get_nodes_in_group("npc"):
		if bi_npc == null and not one.is_in_group("police") and one.get("role") == "pedestrian" and one.state == "walk":
			bi_npc = one
	check(bi_npc != null, "there is someone walking by to see it")
	if bi_npc:
		bi_npc.global_position = bi_quiet_house.global_position - bi_quiet_house.global_transform.basis.z * 4.0 + bi_quiet_house.global_transform.basis.x * 3.0
		bi_npc.set_physics_process(false)
		bi_npc.set_process(false)
		_main.wanted.clear()
		player.global_position = bi_quiet_house.global_position + Vector3.UP * 0.1
		await frames(3)
		bi_quiet_house.interact(player)
		var bi_seen_at_once: int = _main.wanted.stars
		player.get_up()
		bi_npc.set_physics_process(true)
		var bi_told: float = await _phoned_in(bi_npc)
		check(bi_seen_at_once == 0 and _main.wanted.stars == 1, "someone walking by who sees you at the door phones it in (%d stars at once, %d after %.1f s)" % [bi_seen_at_once, _main.wanted.stars, bi_told])
	_main.wanted.clear()
	for one in bi_police:
		one.add_to_group("police")
	for h in houses:
		h.mend()


## The end of the run: no script raised an error on the way, and the result.
func _finish() -> void:
	check(_script_errors.count == 0, "no script raised an error in the whole run (%d%s)" % [_script_errors.count, "" if _script_errors.first.is_empty() else ": " + "; ".join(_script_errors.first)])
	OS.remove_logger(_script_errors)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameState.save_path))
	print("")
	if _failures == 0:
		print("ALL TESTS PASSED")
	else:
		printerr("%d TEST(S) FAILED" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


## You use what lies there, standing over it: from a step away something else may be nearer
## (a scooter somebody left beside the parcel). The name of what was used.
func _pick_up(what: Node3D) -> String:
	var player: CharacterBody3D = _main.player
	player.global_position = what.global_position + Vector3(-0.1, 0, 0)
	player.update_focus()
	var name_ := String(player.focus.name) if player.focus else "nothing"
	if player.focus:
		player.focus.interact(player)
	return name_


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


## Handling (core/vehicle_handling.gd): grip per axle, the handbrake, a wet road.
func _test_handling(player: CharacterBody3D, touch: Control) -> void:
	print("== Handling ==")
	# A pad high above the sea, far from traffic and people: nothing on it but the car.
	var hd_pad := Vector3(0, 400, -2600)
	var hd_rig := StaticBody3D.new()
	var hd_ground := CollisionShape3D.new()
	hd_ground.shape = BoxShape3D.new()
	hd_ground.shape.size = Vector3(400, 1, 400)
	hd_ground.position = Vector3(0, -0.5, 0)
	hd_rig.add_child(hd_ground)
	_main.add_child(hd_rig)
	hd_rig.global_position = hd_pad
	var hd_car: Node3D = _main.spawn_vehicle("base.hatchback", hd_pad + Vector3(0, 0.6, 0), 0.0, "test:handling")
	var hd_police: Node3D = _main.spawn_vehicle("base.police_car", hd_pad + Vector3(40, 0.6, 0), 0.0, "test:handling2")
	var hd_boat: Node3D = _first_vehicle("base.boat")
	check(hd_car.handling.weight_front == 0.62 and hd_car.handling.drive_rear == 0.0 and hd_police.handling.drive_rear == 1.0 and hd_boat.handling == null,
			"handling comes from the vehicle's data: the hatchback drives its front wheels, the police car its rear; a boat has none")
	var hd_bare := VehicleHandlingScript.new()
	hd_bare.setup({})
	check(hd_bare.grip_front == hd_bare.grip_rear and hd_bare.weight_front == 0.5 and hd_bare.slide_grip < 1.0, "a vehicle with no handling block gets the defaults")

	var hd_run := await _handle(player, hd_car, hd_pad, 0.0, ["move_forward"], 120)
	check(absf(hd_run["speed"] - 10.0) < 0.25 and hd_run["most_slip"] == 0.0 and hd_run["aside"] < 0.01,
			"dry, straight, flat out: 5 m/s² as before, 10 m/s after 2 s (%.2f), and straight as a die (%.3f m aside)" % [hd_run["speed"], hd_run["aside"]])
	hd_run = await _handle(player, hd_police, hd_pad + Vector3(40, 0, 0), 0.0, ["move_forward"], 120)
	check(absf(hd_run["speed"] - 14.0) < 0.3, "the police car too: 7 m/s², 14 m/s after 2 s (%.2f)" % hd_run["speed"])
	hd_run = await _handle(player, hd_car, hd_pad, 0.0, ["move_forward"], 120, 1.0)
	check(hd_run["speed"] < 9.0 and hd_run["speed"] > 6.0, "on a soaked road the front tyres can't put all of it down: %.2f m/s after 2 s" % hd_run["speed"])

	hd_run = await _handle(player, hd_car, hd_pad, 8.0, ["move_left"], 30)
	check(absf(hd_run["turned"] - 1.6 * 0.5) < 0.1 and hd_run["turned"] < 1.6 * 0.5 and hd_run["most_slip"] == 0.0,
			"at 8 m/s the tyres hold: it turns as steered, 1.6 rad/s once its weight has come round (%.3f rad in 0.5 s), and goes where it points" % hd_run["turned"])
	var hd_dry := await _handle(player, hd_car, hd_pad, 16.0, ["move_left"], 30)
	var hd_wet := await _handle(player, hd_car, hd_pad, 16.0, ["move_left"], 30, 1.0)
	check(hd_dry["turned"] < 0.8 * 0.75 and hd_dry["turned"] > 0.3 and hd_dry["most_slip"] == 0.0,
			"at 16 m/s full lock asks more than the front tyres hold: the nose runs wide (%.2f rad in 0.5 s, not 0.8)" % hd_dry["turned"])
	check(hd_wet["turned"] < hd_dry["turned"] * 0.75,
			"on a wet road the same turn slips more: %.2f rad against %.2f dry" % [hd_wet["turned"], hd_dry["turned"]])

	var hd_marks: Node = get_tree().get_first_node_in_group("skid_marks")
	var hd_laid: int = hd_marks.laid if hd_marks else 0
	hd_run = await _handle(player, hd_car, hd_pad, 14.0, ["move_left", "move_back"], 40)
	var hd_since: int = (get_tree().get_first_node_in_group("skid_marks").laid if get_tree().get_first_node_in_group("skid_marks") else 0) - hd_laid
	check(hd_run["most_slip"] < 5.0, "braking hard in a fast turn, the tail stays behind the nose (slides at most %.1f°)" % hd_run["most_slip"])

	hd_run = await _handle(player, hd_car, hd_pad, 14.0, ["move_left", "handbrake"], 36)
	var hd_moving: Vector3 = hd_car.velocity
	var hd_nose: Vector3 = -hd_car.global_transform.basis.z
	var hd_off := rad_to_deg(Vector2(hd_nose.x, hd_nose.z).angle_to(Vector2(hd_moving.x, hd_moving.z)))
	check(hd_run["most_slip"] > 25.0 and hd_car.handling.sliding and absf(hd_off) > 20.0 and hd_car.handbraking(),
			"the handbrake locks the rear: the back steps out, %.0f° of slide, and the car goes %.0f° off where its nose points" % [hd_run["most_slip"], absf(hd_off)])
	check(hd_run["speed"] < 14.0 - 2.0, "and the locked wheels drag it down (%.1f m/s)" % hd_run["speed"])
	hd_marks = get_tree().get_first_node_in_group("skid_marks")
	check(hd_since == 0 and hd_marks != null and hd_marks.laid - hd_laid >= 2 * 20 and hd_marks.multimesh.visible_instance_count > 0,
			"and leave rubber on the road: %d strips of skid marks (none from braking in a turn)" % [(hd_marks.laid - hd_laid) if hd_marks else 0])
	var hd_caught := -1
	for i in 120:
		await get_tree().physics_frame
		if hd_caught < 0 and hd_car.handling.angle(hd_car.speed) < deg_to_rad(1.0):
			hd_caught = i
	check(hd_caught > 0 and hd_caught < 90 and not hd_car.handling.sliding and hd_car.handling.slip == 0.0 and hd_car.speed > 0.5,
			"let go, and the tyres catch it: straight again after %.2f s, still rolling at %.1f m/s" % [hd_caught / 60.0, hd_car.speed])
	hd_run = await _handle(player, hd_car, hd_pad, 14.0, ["move_left", "handbrake"], 36)
	hd_car.speed = 5.0
	await get_tree().physics_frame
	check(hd_car.handling.slip == 0.0, "a car put somewhere by hand (its speed set) forgets its slide")
	hd_run = await _handle(player, hd_car, hd_pad, 14.0, ["handbrake"], 40)
	check(hd_run["most_slip"] < 1.0 and hd_run["speed"] < 14.0 - 3.0, "the handbrake with the wheel straight: it slows (%.1f m/s), it does not slide" % hd_run["speed"])

	# On touch, at the wheel the jump button is the handbrake, held while the finger is down.
	var hd_index: int = touch.BUTTONS.map(func(b: Dictionary) -> String: return b["action"]).find("jump")
	var hd_tap := InputEventScreenTouch.new()
	hd_tap.index = 3
	hd_tap.position = touch._button_rect(hd_index).get_center()
	hd_tap.pressed = true
	Input.parse_input_event(hd_tap)
	await _input_frames()
	var hd_held := Input.is_action_pressed("handbrake") and not Input.is_action_pressed("jump")
	hd_tap = hd_tap.duplicate()
	hd_tap.pressed = false
	Input.parse_input_event(hd_tap)
	await _input_frames()
	check(hd_held and not Input.is_action_pressed("handbrake") and touch.has_meta("at_wheel"), "on touch, at the wheel, the jump button is the handbrake while held")
	check(InputMap.action_get_events("handbrake").any(func(e: InputEvent) -> bool: return e is InputEventJoypadButton) and InputMap.action_get_events("handbrake").any(func(e: InputEvent) -> bool: return e is InputEventKey),
			"the handbrake has a key and a pad button")
	player.exit_vehicle()
	_main.weather.wet = 0.0
	hd_car.queue_free()
	hd_police.queue_free()
	player.global_position = Vector3(2.5, 0, 22)
	player.velocity = Vector3.ZERO
	_main.terrain.build_near_now(player.global_position)
	await frames(5)
	hd_rig.queue_free()


## Puts `car` on the handling pad at `pad`, facing -Z at `start` m/s with the player at the
## wheel, on a road `wet` (0 dry, 1 soaked), and holds `actions` for `count` frames. Says
## how far it turned (rad, + to the left), the largest slide (degrees), how far it went
## sideways of where it faced (m), and its speed at the end.
func _handle(player: Node3D, car: Node3D, pad: Vector3, start: float, actions: Array, count: int, wet := 0.0) -> Dictionary:
	for action in ["move_forward", "move_back", "move_left", "move_right", "handbrake"]:
		Input.action_release(action)
	if player.vehicle != car:
		if player.vehicle:
			player.exit_vehicle()
		player.enter_vehicle(car)
	car.repair()
	car.speed = 0.0
	car.velocity = Vector3.ZERO
	car.global_position = pad + Vector3(0, 0.6, 0)
	car.rotation.y = 0.0
	await frames(20)
	_main.weather.wet = wet
	car.speed = start
	var result := {"turned": 0.0, "most_slip": 0.0, "aside": 0.0, "speed": 0.0}
	var from: Vector3 = car.global_position
	var yaw: float = car.rotation.y
	for action in actions:
		Input.action_press(action)
	for i in count:
		_main.weather.wet = wet  # (the weather would dry it, or wet it, as it goes)
		await get_tree().physics_frame
		result["turned"] += angle_difference(yaw, car.rotation.y)
		yaw = car.rotation.y
		result["most_slip"] = maxf(result["most_slip"], rad_to_deg(car.handling.angle(car.speed)))
	for action in actions:
		Input.action_release(action)
	result["aside"] = absf(car.global_position.x - from.x)
	result["speed"] = car.speed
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
## Lets the player fall `height` meters onto `ground`; returns the speed they landed at.
func _drop(player: CharacterBody3D, ground: Vector3, height: float) -> float:
	player.global_position = ground + Vector3(0, height + 0.02, 0)
	player.velocity = Vector3.ZERO
	await frames(2)
	var waited := 0
	while not player.is_on_floor() and waited < 400:
		await get_tree().physics_frame
		waited += 1
	return player.last_landing


## Puts a pedestrian somewhere, awake, unhurt and just walking.
func _stand_at(ped: Node3D, spot: Vector3) -> void:
	ped.set_process(true)
	ped.position = spot
	ped.rotation.y = 0.0
	ped.health = 100.0
	ped.visible = true
	ped._airborne = false
	ped._body.set_pose("stand")
	ped._back_to_walking()


func _sounds(stream: AudioStream) -> int:
	var count := 0
	var scene := get_tree().current_scene if get_tree().current_scene else get_tree().root
	for node in scene.get_children():
		if node is AudioStreamPlayer3D and node.stream == stream and not node.is_queued_for_deletion():
			count += 1
	return count


func _hush(stream: AudioStream) -> void:
	var scene := get_tree().current_scene if get_tree().current_scene else get_tree().root
	for node in scene.get_children():
		if node is AudioStreamPlayer3D and node.stream == stream:
			node.queue_free()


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


## For a check staged in a traffic lane: everyone on wheels stands still, in the streets
## and on the roads (a car of the roads would drive in through the gate), no new car is
## put down, and no car is left within 12 m of the spot (a patrol car is not taken off
## the road: there would be no other). Hand what it returns to _traffic_drives_on.
func _traffic_stands_still(spot: Vector3) -> Array:
	var held: Array = []
	_main.traffic.set_process(false)
	_main.highway.set_process(false)
	for car in get_tree().get_nodes_in_group("on_wheels"):
		if _flat_distance(car.global_position, spot) < 12.0 and not car.police:
			car.traffic.retire(car)
		else:
			car.set_physics_process(false)
			held.append(car)
	return held


## Stops the taxi for whoever waves, where a driver stops: in the street, at the kerb. (Put
## down on top of them it is on the pavement, and what stands there pushes it about: off
## them, or back onto them, and then they are hurt or run and there is no fare.)
func _pull_up(cab: Node3D, waving: Node3D) -> void:
	var stop: Vector3 = _main.taxi_fares._curbside(waving.global_position)
	var streets_ran: bool = _main.traffic.is_processing()
	var held := _traffic_stands_still(stop)
	cab.global_transform = Transform3D(Basis(Vector3.UP, PI * 0.5 if absf(stop.x - waving.global_position.x) < 0.01 else 0.0), stop + Vector3(0, 0.8, 0))
	cab.speed = 0.0
	for k in 12:
		await frames(15)
		if k > 0 and _main.taxi_fares.state != _main.taxi_fares.State.HAILING:
			break
	if _main.taxi_fares.state != _main.taxi_fares.State.RIDING:
		print("  (no fare: they %s at %s, the taxi at %s, %.1f m/s, for a stop at %s)" % [waving.state, waving.global_position, cab.global_position, cab.speed, stop])
	_traffic_drives_on(held)
	_main.traffic.set_process(streets_ran)


## How many cars the streets hold: staying, on their way out, and on their way in.
func _in_the_streets(traffic: Node) -> int:
	return traffic.staying_cars() + traffic.leaving_cars()


func _traffic_drives_on(held: Array) -> void:
	_main.traffic.set_process(true)
	_main.highway.set_process(true)
	for car in held:
		if is_instance_valid(car) and not car.is_queued_for_deletion():
			car.set_physics_process(true)


## How far a point is from a lane's line, across the ground.
func _off_lane(lanes: RefCounted, lane: int, p: Vector3) -> float:
	return _flat_distance(p, _point_along(lanes, lane, lanes.along(lane, p)))


## The point of a lane's line so many metres along it.
func _point_along(lanes: RefCounted, lane: int, metres: float) -> Vector3:
	var line: PackedVector3Array = lanes.lines[lane]
	for k in range(1, line.size()):
		var step := line[k - 1].distance_to(line[k])
		if metres <= step:
			return line[k - 1].lerp(line[k], metres / step)
		metres -= step
	return line[line.size() - 1]


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))


## How far someone with a place of their own is off the round of their block and the
## way from their place to it (flat, m).
func _off_the_way(who: Node3D) -> float:
	var gap := INF
	for i in 4:
		gap = minf(gap, _flat_distance(who.position, who._on_line(who.position, who._ring[i], who._ring[(i + 1) % 4])))
	for i in who._way.size() - 1:
		gap = minf(gap, _flat_distance(who.position, who._on_line(who.position, who._way[i], who._way[i + 1])))
	return gap


## Stands the player `gap` metres from someone, facing them.
func _face(player: Node3D, other: Node3D, gap: float) -> void:
	var away := player.global_position - other.global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.1 else Vector3.BACK
	player.global_position = other.global_position + away * gap + Vector3(0, 0.1, 0)
	player.velocity = Vector3.ZERO
	player.set_facing(atan2(away.x, away.z))


## What a punch depends on, in a word, for the check that one landed.
func _on_what(player: Node3D) -> String:
	if player.vehicle:
		return "in a vehicle"
	if player.swimming:
		return "swimming"
	return "thrown" if player.thrown else "on your feet"


## Injected input reaches nodes on the next process frame (physics frames can run several
## times before one), so wait for process frames after Input.parse_input_event().
func _input_frames() -> void:
	for i in 3:
		await get_tree().process_frame


## In the sharpest bend of the country roads somebody stands in the lane, and then a car, where
## a lorry looking straight ahead would not see them: it stops short of both.
func _round_a_bend(highway: Node, lanes: RefCounted) -> void:
	var player: Node3D = _main.player
	var from_here := player.global_position
	var at_lane := -1
	var at_point := 0
	var most := 0.0
	for lane: int in lanes.from.size():
		if lanes.kinds[lane] != preload("res://core/lanes.gd").ROAD:
			continue
		var line: PackedVector3Array = lanes.lines[lane]
		for k in range(1, line.size() - 6):
			var ahead := (line[k + 1] - line[k]).normalized()
			var off := line[k + 3] - line[k]
			var aside := absf(off.x * -ahead.z + off.z * ahead.x)
			if aside > most:
				most = aside
				at_lane = lane
				at_point = k
	var points: PackedVector3Array = lanes.lines[at_lane]
	var stands: Vector3 = points[at_point + 3]
	var said: Array[String] = []
	var fine := most > 4.0
	for what: String in ["you", "a car"]:
		for car in highway.cars():
			highway.retire(car)
		player.global_position = (stands if what == "you" else points[at_point + 6]) + Vector3.UP * 0.5
		player.velocity = Vector3.ZERO
		_main.terrain.build_near_now(stands)
		var before := points[at_point + 4] - stands
		var parked: Node3D = null if what == "you" else _main.spawn_taken_vehicle("base.sedan", stands, atan2(-before.x, -before.z))
		var lorry: Node3D = load("res://core/traffic_car.gd").new()
		lorry.setup(highway, "base.truck", Content.vehicles["base.truck"], at_lane, at_point + 1, points[at_point], 13.7)
		highway.add_child(lorry)
		lorry.speed = 13.7
		var steps := 0
		while lorry.speed >= 0.3 and steps < 600:
			await frames(1)
			steps += 1
		var short_of: float = lorry.global_position.distance_to(player.global_position if what == "you" else parked.global_position) - lorry._front
		fine = fine and steps < 600 and short_of > (0.8 if what == "you" else 2.0) and not player.thrown and (parked == null or parked.global_position.distance_to(stands) < 1.0)
		said.append("%s: %.1f s, its nose %.1f m from them, %s" % [what, steps / 60.0, short_of, _on_what(player)])
		highway.retire(lorry)
		if parked:
			parked.queue_free()
	# With the road to itself: it takes the bend as slowly as one does, and drives on.
	# (You stand well out of its way, outside the bend.)
	var ahead := (points[at_point + 1] - points[at_point]).normalized()
	var inwards := Vector3(-ahead.z, 0.0, ahead.x)
	inwards *= signf(inwards.dot(points[at_point + 3] - points[at_point]))
	var beside := points[at_point] - inwards * 25.0
	beside.y = highway.ground(beside.x, beside.z) + 0.5
	var slowest := {"base.truck": INF, "base.sedan": INF}
	var through := 0
	for id: String in slowest:
		for car in highway.cars():
			highway.retire(car)
		player.global_position = beside
		player.velocity = Vector3.ZERO
		var first := maxi(at_point - 5, 0)
		var one: Node3D = load("res://core/traffic_car.gd").new()
		one.setup(highway, id, Content.vehicles[id], at_lane, first + 1, points[first], 13.7)
		highway.add_child(one)
		one.speed = 13.7
		for step in 900:
			await frames(1)
			slowest[id] = minf(slowest[id], one.speed)
			if one.global_position.distance_to(points[at_point + 5]) < 5.0:
				through += 1
				break
		highway.retire(one)
	check(through == 2 and slowest["base.truck"] > 3.0 and slowest["base.truck"] < slowest["base.sedan"] and slowest["base.sedan"] < 9.0,
			"and with nobody there it slows for the bend, a lorry more than a car, and is through it (down to %s m/s, from 13.7; %d of 2 through)" % [slowest, through])
	player.global_position = from_here
	player.velocity = Vector3.ZERO
	_main.terrain.build_near_now(from_here)
	await frames(5)
	check(fine, "a lorry stops for somebody in its lane round the bend, %.1f m aside of where it is heading, and for a car standing there (%s)" % [most, "; ".join(said)])


## What a traffic car's `_blocked` would say without core/nearby.gd: through everyone.
func _blocked_by_scan(car: Node3D) -> bool:
	if car._impatient > 0.0:
		return false
	var mind: RefCounted = car.mind
	mind._face_ahead()
	var free := INF
	for other in get_tree().get_nodes_in_group("on_wheels") + get_tree().get_nodes_in_group("vehicle"):
		if other != car and other != mind.passing and other != mind._beside and other != mind.shoulders:
			free = minf(free, minf(mind.gap_to(other), mind.round_the_bend(other).x))
	if _main.player.vehicle == null:
		free = minf(free, minf(mind.gap_to_person(_main.player), mind.round_the_bend(_main.player).x))
	for npc in get_tree().get_nodes_in_group("npc"):
		if car._on_road or npc.global_position.y < 0.1:
			free = minf(free, minf(mind.gap_to_person(npc), mind.round_the_bend(npc).x))
	return free < 4.0 + car.speed * 0.9


## Goes for a car in traffic as anyone would, one whose driver neither hits back nor
## locks up, and waits at its door until in. Returns what the player is in then.
func _take(car: Node3D) -> Node3D:
	var player: Node3D = _main.player
	car.driver["fighter"] = false
	car.driver["locks"] = false
	car.interact(player)
	for i in 180:
		if player.getting_in.is_empty():
			break
		await get_tree().physics_frame
	return player.vehicle


## Until you have got up from where you were thrown (or only landed). One long run never ended
## and nobody knows where: a fall without an end is a failure that says so, not a wait.
func _on_your_feet(landed := false) -> void:
	var player: Node3D = _main.player
	for i in 1200:
		if not player.thrown or (landed and not player._flying):
			return
		await get_tree().physics_frame
	check(false, "thrown, you come down and get up (%s after 20 s at %s, %s)" % ["still in the air" if player._flying else "still lying", player.global_position, player.velocity])
	player.get_up()


## Someone who saw a crime gets clear and phones: seconds until there is a star for it.
func _phoned_in(who: Node3D) -> float:
	who.set_process(true)
	for i in 1800:
		if _main.wanted.stars > 0:
			return i / 60.0
		await get_tree().physics_frame
	return INF


## Nothing on wheels in the 45 m before a vehicle and so far to each side; `kept` (a key) is
## put behind it.
func _clear_ahead(who: Node3D, kept: String, aside := 7.0) -> void:
	var forward := -who.global_basis.z
	for other in get_tree().get_nodes_in_group("traffic") + get_tree().get_nodes_in_group("vehicle"):
		var to: Vector3 = other.global_position - who.global_position
		var along := to.dot(forward)
		if other == who or along < -4.0 or along > 45.0 or (to - forward * along).length() > aside:
			continue
		if other.is_in_group("traffic"):
			other.remove_from_group("traffic")
			other.queue_free()
		elif String(other.key) == kept:
			other.global_position -= forward * (along + 12.0)
		elif String(other.key).begins_with("taken:"):
			other.queue_free()


## What is nearest to a vehicle within 12 m, for a failure to say.
func _nearest_to(who: Node3D) -> String:
	var out := ""
	var gap := 12.0
	for other in get_tree().get_nodes_in_group("traffic") + get_tree().get_nodes_in_group("vehicle") + get_tree().get_nodes_in_group("npc"):
		if other != who and not other.is_queued_for_deletion() and other.global_position.distance_to(who.global_position) < gap:
			gap = other.global_position.distance_to(who.global_position)
			out = "; nearest to it %s at %.1f m" % [other.name, gap]
	return out


func _place(of: Node3D) -> Vector2i:
	return Vector2i(roundi(of.global_position.x), roundi(of.global_position.z))


## For whom a car on the road waits, and for whom those do (for a message).
func _waits_for(car: Node3D) -> String:
	var out := " (%s%.0f s)" % ["backing, " if car.mind._backing else "", car.mind.waited]
	var next: Variant = car.mind.passing if is_instance_valid(car.mind.passing) else car.mind.who
	for i in 4:
		if not is_instance_valid(next):
			break
		var driven: bool = next.is_in_group("on_wheels")
		out += " behind %s at %s%s" % [next.vehicle_id if next.get("vehicle_id") else "%s, %s," % [next.get("role"), next.get("state")], _place(next), "" if driven else " standing" if next.get("vehicle_id") else " held" if not next.is_processing() else ""]
		next = next.mind.who if driven else null
	return out


## Where nobody meets them.
const OUT_OF_IT := Vector3(0, 0, 3000)


## So many steps with no traffic on that stretch of street.
func _frames_alone(count: int, stretch: Rect2) -> void:
	for i in count:
		if i % 15 == 0:
			_empty_the_lane(stretch)
		await frames(1)


## Takes the traffic off a stretch of street (x by z), that where people are run down if
## none is said: how many cars. (Of patrol cars there are always as many: another comes for one.)
func _empty_the_lane(stretch := Rect2(-13.0, -20.0, 14.0, 90.0)) -> int:
	var gone := 0
	for car in get_tree().get_nodes_in_group("traffic"):
		var at: Vector3 = car.global_position
		if stretch.has_point(Vector2(at.x, at.z)):
			if car.police and not car.sent:
				_main.traffic.spawn_car(Vector3(stretch.get_center().x, 0, stretch.get_center().y), car.vehicle_id)
			_main.traffic.retire(car)
			gone += 1
	return gone


## Nobody but those a check puts there: whoever else is around neither sees nor tells. (An
## officer on their beat sees a crime at once, and has you arrested before anyone phones;
## of passers-by only the nearest two phone.) Who it was, for _back_again().
func _nobody_around(at: Vector3, reach: float) -> Array:
	var out := []
	for group in [&"npc", &"police"]:
		for someone: Node3D in get_tree().get_nodes_in_group(group):
			if someone.global_position.distance_to(at) < reach:
				someone.remove_from_group(group)
				out.append([someone, group])
				# (Nor do they phone about what they saw before.)
				if someone.get("reports"):
					someone.reports.clear()
					someone._back_to_walking()
	Nearby._forget()
	return out


func _back_again(them: Array) -> void:
	for one: Array in them:
		if is_instance_valid(one[0]):
			one[0].add_to_group(one[1])
	Nearby._forget()


func _stander(at: Vector3) -> Node3D:
	var someone: Node3D = preload("res://core/person.gd").new()
	someone.setup(&"pedestrian", _main.region.get("city", {}), Vector2i.ZERO, 0, 1)
	_main.npc_root.add_child(someone)
	someone.set_process(false)
	someone.global_position = at
	return someone


## Puts a vehicle at `from` facing `heading` and sends it at `speed` (negative: backward)
## toward `target`, with the player at the wheel or (driver null) rolling by itself.
## Returns whether the target lost health ("struck"), the vehicle's speed over the ground
## in the frame it did ("blow"), the share of its speed it kept across that frame, the
## player's health right after, and how often it looked for people.
func _run_at(driver: Node3D, car: Node3D, from: Vector3, heading: Vector3, speed: float, target: Node3D, hold_throttle: bool) -> Dictionary:
	car.repair()
	car.speed = 0.0
	car.velocity = Vector3.ZERO
	car.global_position = from + Vector3(0, 0.3, 0)
	car.rotation.y = atan2(-heading.x, -heading.z)
	await frames(30)
	if driver:
		driver.enter_vehicle(car)
	car.speed = speed
	var result := {"struck": false, "reached": false, "blow": 0.0, "kept": 1.0, "health": GameState.health, "lookups": 0, "examined": 0, "frames": 0}
	var is_player := target.is_in_group("player")
	var health_before: float = GameState.health if is_player else float(target.health)
	var lookups: int = car.people_lookups
	var examined: int = car.people_examined
	var action := "move_forward" if speed > 0.0 else "move_back"
	if hold_throttle:
		Input.action_press(action)
	for i in 150:
		var speed_before: float = car.speed
		await get_tree().physics_frame
		result["frames"] += 1
		var rel: Vector3 = car.global_transform.affine_inverse() * target.global_position
		if not result["reached"] and VehicleStrikeScript.inside(car._reach, rel):
			result["reached"] = true
			result["blow"] = Vector2(car.velocity.x, car.velocity.z).length()
		var health_now: float = GameState.health if is_player else float(target.health)
		if health_now < health_before:
			result["struck"] = true
			result["blow"] = Vector2(car.velocity.x, car.velocity.z).length()
			result["kept"] = car.speed / speed_before if not is_zero_approx(speed_before) else 1.0
			result["health"] = GameState.health
			break
		if result["reached"] and absf(rel.z) > 3.0:
			break  # past them
	if hold_throttle:
		Input.action_release(action)
	result["lookups"] = car.people_lookups - lookups
	result["examined"] = car.people_examined - examined
	if driver and driver.vehicle == car:
		driver.exit_vehicle()
	car.speed = 0.0
	return result


## Rides a scooter from `from` straight at the wall 12 m ahead (-Z) at `speed`. Returns
## the hardest impact, the health it cost, and whether the rider is still aboard.
func _ride_into(player: Node3D, scooter: Node3D, from: Vector3, speed: float) -> Dictionary:
	scooter.repair()
	scooter.speed = 0.0
	scooter.velocity = Vector3.ZERO
	scooter.global_position = from + Vector3(0, 0.3, 0)
	scooter.rotation.y = 0.0
	await frames(30)
	GameState.health = GameState.MAX_HEALTH
	player.enter_vehicle(scooter)
	scooter._crash_cool = 0.0
	var impact := 0.0
	var aboard := true
	var lost := 0.0
	for i in 240:
		if impact == 0.0:
			scooter.speed = speed  # hold the speed up to the wall
		await get_tree().physics_frame
		if scooter.last_impact > impact:
			impact = scooter.last_impact
			aboard = player.vehicle == scooter
			lost = GameState.MAX_HEALTH - GameState.health
			break
	return {"impact": impact, "aboard": aboard, "lost": lost}


## Which road between towns a lane runs along, and which way: (the road, 1 from its a to
## its b or 0 back), or (-1, -1) for a street.
func _road_of(lanes: RefCounted, net: RefCounted, lane: int) -> Vector2i:
	for edge in net.edges.size():
		if lanes.along_road(edge, true) == lane:
			return Vector2i(edge, 1)
		if lanes.along_road(edge, false) == lane:
			return Vector2i(edge, 0)
	return Vector2i(-1, -1)
