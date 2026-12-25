extends RefCounted
## Pictures of what happens in the street by itself (core/random_events.gd), each kind twice (tests/look.gd):
## as you come upon it, and once you have done something about it, or have not.

const TrafficCar := preload("res://core/traffic_car.gd")
const Ground := preload("res://core/places.gd")

## A bit of pavement with the road to its west, and up that pavement (north).
const STREET := Vector3(59.65, 0.15, 26.0)
## Where it is seen from, and what of it is looked at, from where it is set up: people on the
## pavement, and cars at its kerb.
const PEOPLE := [Vector3(-4.6, 1.7, 3.4), Vector3(0.0, 0.95, -0.7), 58.0]
const CARS := [Vector3(-7.5, 2.4, 6.5), Vector3(-1.4, 0.7, -1.6), 56.0]
## Two drivers, between their cars and the houses.
const DRIVERS := [Vector3(0.4, 2.0, 6.2), Vector3(-1.3, 0.8, -1.2), 58.0]

var _look: Node
var _main: Node
var _player: CharacterBody3D
var _events: Node
var _at := STREET


func run(look: Node) -> void:
	_look = look
	_main = look._main
	if look._only != "" and not look._only.begins_with("event"):
		return
	_player = _main.player
	_events = _main.systems["events"]
	_events._next_in = INF
	_main.systems["gangs"]._try_in = INF
	# (Late in the day the other lead's own car is put back on this street, in the lane the race is to start in.)
	_main.systems["leads"].process_mode = Node.PROCESS_MODE_DISABLED
	_look._sky_now("clear", 0.0)
	_main.day_night.paused = true
	await _in_the_street()
	await _outside_a_club()
	await _at_a_till()
	await _by_a_ramp()
	await _in_the_country()
	await _at_sea()
	_over()
	_main.systems["leads"].process_mode = Node.PROCESS_MODE_INHERIT
	_player.visible = false


func _in_the_street() -> void:
	# kind: [hour, seen from, what you do next, seconds of it, seen from then on (else the same)]
	var how := {
		"snatched_bag": [12.0, PEOPLE, _give_back_the_bag, 0.2, []],
		"shoplifter": [12.0, PEOPLE, _catch.bind("thief"), 1.5, []],
		"broken_down": [16.0, CARS, _pull_up, 0.7, []],
		"street_race": [21.5, CARS, _race, 1.0, []],
		"lost_tourist": [12.0, PEOPLE, _come_with_me, 2.0, []],
		"car_thief": [22.0, CARS, _beside.bind("thief", 4.0), 0.9, []],
		"busker": [15.0, PEOPLE, _a_crowd, 4.0, [Vector3(-7.4, 2.6, 4.6), Vector3(-0.4, 0.8, 0.0), 58.0]],
		"crash_argument": [12.0, DRIVERS, _to_blows, 2.2, []],
		"locked_out": [19.0, PEOPLE, _the_key, 0.5, []],
		"escaped_dog": [12.0, [Vector3(-5.2, 1.7, 1.6), Vector3(0.0, 0.7, -2.4), 62.0], _the_dog, 1.5, PEOPLE],
		"robbery": [22.5, PEOPLE, _save_them, 1.6, []],
		"lost_wallet": [12.0, [Vector3(-3.4, 1.8, 3.6), Vector3(0.0, 0.5, -3.0), 62.0], _give_back_the_wallet, 0.4, [Vector3(-4.6, 1.7, -4.0), Vector3(0.0, 0.95, -8.4), 58.0]],
		"shakedown": [15.0, PEOPLE, _pay_them, 0.6, []],
	}
	for kind: String in how:
		var one: Array = how[kind]
		_over()
		_main.day_night.set_time(one[0])
		await _look._go(STREET + Vector3(0, 0, 30.0))
		_clear_the_way()
		await _look._wait(4)
		var begun := false
		for back in 8:  # (a race needs room ahead of it before the corner)
			_at = STREET + Vector3(0, 0, back * 5.0)
			begun = begun or _events.begin(Content.kinds("events")["base." + kind], {"at": _at, "yaw": PI * 0.5, "gang": "bayport.dock_nine"})
			if begun:
				break
		if not begun:
			_look._not_drawn("event_" + kind, "no room for it: " + _in_the_way(kind))
			continue
		await _seen("event_" + kind, one[1], _at, 50)
		await _come_by()
		await (one[2] as Callable).call()
		await _look._wait(int(one[3] * 60.0))
		await _seen("event_%s_then" % kind, one[4] if not one[4].is_empty() else one[1], _at, 1)
	# A dent of yours.
	_over()
	_main.day_night.set_time(12.0)
	await _look._go(STREET + Vector3(0, 0, 30.0))
	_clear_the_way()
	await _look._wait(4)
	var lanes: RefCounted = _main.lanes
	var lane: int = lanes.nearest_lane(STREET)
	var at: Vector3 = lanes.point_at(lane, lanes.along(lane, STREET))
	var theirs: Node3D = TrafficCar.new()
	theirs.setup(_main.traffic, "base.sedan", Content.vehicles["base.sedan"], lane, lanes.next_point(lane, at), at, 9.0)
	theirs.driver["fighter"] = false
	_main.traffic.add_child(theirs)
	var yours: Node3D = _main.spawn_vehicle("base.hatchback", at + theirs.global_basis.z * 5.2 + Vector3.UP * 0.1, theirs.rotation.y, "look:events")
	_player.enter_vehicle(yours)
	await _look._wait(10)
	theirs.knocked(2.2, theirs.global_transform * Vector3(0.0, 0.6, theirs.hull.end.z), -theirs.global_basis.z, yours)
	_player.exit_vehicle()
	_player.visible = true
	await _look._wait(20)
	if _events.now_on.is_empty():
		_look._not_drawn("event_your_fault", "nobody got out")
	else:
		var driver: Node3D = _events.one_of("driver")
		_player.global_position = driver.global_position + theirs.global_basis.z * 1.8
		_player.set_facing(theirs.rotation.y)
		await _seen("event_your_fault", [Vector3(-5.5, 2.0, 5.0), Vector3(0, 0.8, 0.6), 60.0], driver.global_position, 40)
	_over()
	yours.queue_free()


## On a street with a club in it, where the game itself would put it.
func _outside_a_club() -> void:
	_main.day_night.set_time(23.5)
	var clubs: Array = _main.jobs.shops.filter(func(shop: Dictionary) -> bool: return String(shop["name"]).contains("CLUB"))
	var what: Dictionary = Content.kinds("events")["base.closing_time"]
	var spot := {}
	for club: Dictionary in clubs:
		await _look._go((club["pos"] as Vector3) + Vector3(0, 0, 55.0))
		_look._settle(club["pos"])
		await _look._wait(200)
		for n in 12:
			if spot.is_empty():
				spot = _events.places.find(what)
		if not spot.is_empty():
			break
	if spot.is_empty():
		_look._not_drawn("event_closing_time", "no club of %d has a front" % clubs.size())
		return
	var basis := Basis(Vector3.UP, float(spot["yaw"]))
	var from := [basis * Vector3(3.0, 1.7, -5.0), basis * Vector3(-0.7, 1.0, 0.3), 60.0]
	_player.global_position = spot["at"] + basis * Vector3(0, 0.2, -16.0)
	_events.begin(what, spot)
	await _seen("event_closing_time", from, spot["at"], 60)
	_events.in_stage = 100.0
	await _look._wait(130)
	await _seen("event_closing_time_then", from, spot["at"], 1)


func _at_a_till() -> void:
	_over()
	_main.day_night.set_time(12.0)
	_main.update_shops()
	var what: Dictionary = Content.kinds("events")["base.till_robbery"]
	for counter: Dictionary in _main.shop_counters:
		var door: Transform3D = counter["door"]
		await _look._go(door.origin + Vector3(0, 0, 20))
		_look._settle(door.origin)
		await _look._wait(30)
		if not _events.places.may_be_robbed(counter):
			continue
		var spot: Dictionary = _events.places.at_the_till(counter)
		var out := (spot["out"][-1] - spot["at"]) as Vector3
		var along := (out * Vector3(1, 0, 1)).normalized()
		_events.begin(what, spot)
		_player.global_position = spot["out"][-1] + along * 14.0
		await _seen("event_till_robbery", [along * 2.6 + along.cross(Vector3.UP) * 1.1 + Vector3.UP * 1.75, along * -0.8 + Vector3.UP * 1.05, 66.0], spot["at"], 50)
		_events.in_stage = 100.0
		var robber: Node3D = _events.one_of("robber")
		await _look._till(func() -> bool: return robber.global_position.distance_to(spot["out"][-1]) < 1.5 or robber.global_position.distance_to(spot["at"]) > 7.0, 12.0)
		var there := robber.global_position
		await _seen("event_till_robbery_then", [along * 5.5 + along.cross(Vector3.UP) * 2.5 + Vector3.UP * 1.8, Vector3.UP * 0.9, 60.0], there, 1)
		return
	_look._not_drawn("event_till_robbery", "no shop open")


## Somebody who saw you go off it, and again when you have.
func _by_a_ramp() -> void:
	_over()
	_main.day_night.set_time(16.0)
	var jumps: Node3D = _main.systems["stunt_jumps"]
	var id := "bayport.redcliff_edge"
	var ramp: Node3D = jumps.ramp(id)
	if ramp == null:
		_look._not_drawn("event_stunt_fan", "no ramp")
		return
	await _look._go(ramp.global_position)
	_player.global_position = ramp.global_transform * Vector3(0.0, 1.0, 16.0)
	_player.visible = false
	jumps.flown.emit(id, 20.0, true)
	await _look._till(func() -> bool: return not _events.now_on.is_empty() and _events.stage != "set", 4.0)
	var fan: Node3D = _events.one_of("fan")
	if fan == null:
		_look._not_drawn("event_stunt_fan", "nobody saw it")
		return
	var at := fan.global_position
	var towards := (ramp.global_position - at).normalized()
	var from := [towards * -3.4 + towards.cross(Vector3.UP) * 2.2 + Vector3.UP * 2.0, towards * 2.0 + Vector3.UP * 0.9, 62.0]
	await _seen("event_stunt_fan", from, at, 40)
	jumps.flown.emit(id, 20.0, true)
	await _look._wait(40)
	await _seen("event_stunt_fan_then", from, at, 1)


## Where the game itself would have somebody lost.
func _in_the_country() -> void:
	_over()
	_main.day_night.set_time(17.0)
	var what: Dictionary = Content.kinds("events")["base.lost_hiker"]
	var spot := {}
	for edge: Dictionary in _main.world_gen.roads.edges.slice(0, 6):
		var points: PackedVector3Array = edge["points"]
		await _look._go(points[points.size() / 2])
		for n in 12:
			if spot.is_empty():
				spot = _events.places.find(what)
		if not spot.is_empty():
			break
	if spot.is_empty():
		_look._not_drawn("event_lost_hiker", "nowhere to be lost")
		return
	var at: Vector3 = spot["at"]
	await _look._go(at + Vector3(0, 0, 20.0))
	_player.global_position = _on_the_ground(at + Vector3(0, 0, 20.0))
	_events.begin(what, spot)
	await _look._till(func() -> bool: return _events.stage != "set", 4.0)
	var stand := Vector3(-3.5, 0, 5.0)
	for k in 8:  # (from where no trunk is in the way)
		var side := Vector3(-3.5, 0, 5.0).rotated(Vector3.UP, k * TAU / 8.0)
		if not _main.terrain.has_tree(at + side, 2.5) and not _main.terrain.has_tree(at + side * 0.6, 1.5):
			stand = side
			break
	var from := [_on_the_ground(at + stand) - at + Vector3.UP * 1.8, Vector3.UP * 0.9, 60.0]
	await _seen("event_lost_hiker", from, at, 40)
	_player.global_position = _on_the_ground(at + Vector3(0, 0, 2.4))
	_player.visible = true
	await _look._till(func() -> bool: return _events.stage == "with_you", 4.0)
	_player.global_position = _on_the_ground(at + Vector3(1.6, 0, 4.0))
	_player.set_facing(PI)
	await _look._wait(60)
	await _seen("event_lost_hiker_then", from, at, 1)


func _on_the_ground(at: Vector3) -> Vector3:
	return Vector3(at.x, Ground.ground(_main, at), at.z)


func _at_sea() -> void:
	_over()
	_main.day_night.set_time(15.0)
	var at := Vector3(380.0, _main.water.level, 20.0)
	await _look._go(at)
	var yours: Node3D = _main.spawn_vehicle("base.speedboat", at + Vector3(0, 0, 26.0), 0.0, "look:events:boat")
	_player.enter_vehicle(yours)
	_events.begin(Content.kinds("events")["base.adrift"], {"at": at, "yaw": 0.7})
	await _look._till(func() -> bool: return _events.stage != "set", 4.0)
	if _events.cars.is_empty():
		_look._not_drawn("event_adrift", "no boat")
		return
	var from := [Vector3(-5.5, 2.4, 5.5), Vector3(0, 0.6, 0), 58.0]
	await _seen("event_adrift", from, _events.cars[0].global_position, 40)
	yours.global_position = _events.cars[0].global_position + Vector3(4.6, 0.0, 1.0)
	await _look._till(func() -> bool: return _events.now_on.is_empty(), 7.0)
	await _seen("event_adrift_then", [Vector3(-6.0, 3.4, 9.0), Vector3(1.8, 0.6, 0), 60.0], at, 1)


# --- What you do about it --------------------------------------------------------------------

func _come_by() -> void:
	_player.global_position = _at + Vector3(0, 0.1, 13.0)
	await _look._till(func() -> bool: return _events.stage != "set", 3.0)
	await _look._wait(20)


func _beside(name_of: String, near := 1.7) -> void:
	var who: Node3D = _events.one_of(name_of)
	_player.visible = true
	_player.global_position = who.global_position + Vector3(0, 0.05, near)
	_player.set_facing(0.0)


func _catch(name_of: String) -> void:
	var on: String = _events.stage
	for n in 80:
		if _events.stage != on:
			return
		_beside(name_of, 0.8)
		await _look._wait(4)


func _give_back_the_bag() -> void:
	await _catch("thief")
	_player.global_position = STREET + Vector3(0, 0.05, 3.6)
	_player.set_facing(0.0)


func _give_back_the_wallet() -> void:
	var lies: Node3D = _events._things[0]["node"]
	_player.global_position = lies.global_position + Vector3(0.4, 0.05, 0.4)
	lies.interact(_player)
	await _look._till(func() -> bool: return _events.stage == "found", 3.0)
	_beside("owner")


func _pay_them() -> void:
	GameState.money = maxi(GameState.money, 500)
	_beside("keeper", 1.4)
	await _look._till(func() -> bool: return _events.now_on.is_empty(), 7.0)


func _come_with_me() -> void:
	_beside("tourist")
	await _look._till(func() -> bool: return _events.stage == "with_you", 4.0)
	_player.global_position = STREET + Vector3(0, 0.05, -2.6)
	_player.set_facing(0.0)


func _pull_up() -> void:
	var theirs: Node3D = _events.cars[0]
	var yours: Node3D = _main.spawn_vehicle("base.hatchback", theirs.global_position + theirs.global_basis.z * 6.2 + Vector3.UP * 0.1, theirs.rotation.y, "look:events:beside")
	_player.enter_vehicle(yours)


func _race() -> void:
	_events._on_to("off")


func _a_crowd() -> void:
	_beside("busker", 3.0)
	for one: Node3D in _look._gather(STREET + Vector3(-1.2, 0, -2.4), 4):
		_main.systems["reactions"]._does(one, {"do": "watch", "seconds": [60.0, 60.0]}, "show", _events.where, _events.one_of("busker"))


func _to_blows() -> void:
	_events.one_of("one").fighter = true
	_events.in_stage = 40.0


func _the_key() -> void:
	_beside("neighbour")
	await _look._till(func() -> bool: return _events.stage == "fetch", 4.0)
	_player.global_position = _events.goal + Vector3(0, 0.1, 0)
	await _look._till(func() -> bool: return _events.stage == "key", 4.0)
	_player.global_position = STREET + Vector3(-0.6, 0.05, 1.5)
	_player.set_facing(0.0)


func _the_dog() -> void:
	await _look._till(func() -> bool: return _events.stage == "loose", 2.0)
	for n in 60:
		if _events.stage != "loose":
			break
		_player.global_position = _events.dog.global_position + Vector3(0.3, 0.05, 0.3)
		await _look._wait(4)
	_player.visible = true
	_player.global_position = STREET + Vector3(0, 0.05, 4.4)
	_player.set_facing(0.0)


func _save_them() -> void:
	_beside("victim", 3.0)
	for name_of: String in ["lookout", "robber"]:
		_events.one_of(name_of).struck_by_shot(&"torso", 500.0, null, STREET)


# --- Around it -------------------------------------------------------------------------------

func _seen(shot: String, from: Array, at: Vector3, steps: int) -> void:
	_look._stand(at + from[0])
	await _look._wait(steps)
	await _look._shot(shot, at + from[0], at + from[1], from[2])


## Nobody else in the picture who only happens to stand there.
func _clear_the_way() -> void:
	for car: Node3D in _main.traffic.cars():
		if car.global_position.distance_to(STREET) < 45.0:
			_main.traffic.retire(car)
	for car: Node3D in _main.dynamic_root.get_children():
		if car.is_in_group("vehicle") and car.global_position.distance_to(STREET) < 30.0:
			car.position.z += 300.0  # (one of yours is parked across the street)
	for cop: Node3D in _main.get_tree().get_nodes_in_group("police"):
		if cop.get("role") == &"officer" and cop.global_position.distance_to(STREET) < 60.0:
			cop.queue_free()  # (they would settle it by being there)
	for one: Node3D in _main.npc_root.get_children():
		if one.role == &"pedestrian" and one.global_position.distance_to(STREET) < 14.0:
			one._back_to_walking()
			one.position.z -= 30.0


## What stands where its cars were to, for whoever reads that a picture is missing.
func _in_the_way(kind: String) -> String:
	var lanes: RefCounted = _main.lanes
	var said: Array[String] = []
	for back in 8:
		var at := STREET + Vector3(0, 0, back * 5.0)
		var lane: int = lanes.nearest_lane(at)
		for one: Dictionary in Content.kinds("events")["base." + kind].get("cars", []):
			var along: float = lanes.along(lane, at) + float(one.get("ahead", 0.0))
			if along < 6.0 or along > lanes.lengths[lane] - 10.0:
				said.append("%.0f: the corner" % at.z)
				continue
			var there: Vector3 = lanes.point_at(lane, along)
			for car: Node3D in _main.traffic.cars() + _main.get_tree().get_nodes_in_group("vehicle"):
				if car.global_position.distance_to(there) < 10.0:
					said.append("%.0f: %s %s at %s" % [at.z, car.get("key"), car.def["id"], car.global_position.snappedf(0.1)])
	return ", ".join(said)


func _over() -> void:
	if _player.vehicle:
		var car: Node3D = _player.vehicle
		_player.exit_vehicle()
		if String(car.key).begins_with("look:"):
			car.queue_free()
	_player.visible = false
	_events.restore({})
	_events._next_in = INF
	for one: Node in _events.get_children():
		if one.is_in_group("npc"):
			one.queue_free()  # (whoever was in the last one is not in the next picture)
	_main.systems["aftermath"].restore({})
	_main.wanted.clear()
	GameState.health = GameState.MAX_HEALTH
	GameState.put_down()
