extends RefCounted
## What each star sends (core/response.gd) and how you get away from it: roadblocks with
## their gap and spikes, cars that box you in, the helicopter's eyes, the tactical team,
## the patrols out of town, and one way out for each of one to four stars. The dice are
## fixed: the world's own from its seed, the police's here.

const Roadblock := preload("res://core/roadblock.gd")
const TrafficCar := preload("res://core/traffic_car.gd")
const HelicopterScript := preload("res://core/helicopter.gd")
const Spotter := preload("res://core/spotter.gd")
const Around := preload("res://core/around.gd")
const Wanted := preload("res://core/wanted.gd")
const Lanes := preload("res://core/lanes.gd")

var t: Node
var main: Node
var wanted: Node
var player: Node3D
var response: Node
var car: Node3D
## A way off a road into a wood (see _way_into_a_wood).
var _into: Array[Vector3] = []


func run(p_t: Node) -> void:
	t = p_t
	seed(20261224)
	main = await t.world()
	wanted = main.wanted
	player = main.player
	response = main.systems["response"]
	main.weather.set_process(false)
	_nobody_about()
	car = main.spawn_vehicle("base.hatchback", player.global_position + Vector3(0, 0.3, 0), 0.0, "test:chase")
	car.set_meta(&"plated", true)
	t.quickly()
	await _what_is_sent()
	await _at_gunpoint()
	await _roadblocks()
	await _boxed_in()
	await _keeps_off_people()
	await _eyes_in_the_air()
	await _flies_after_you()
	await _tactical_team()
	await _out_of_town()
	await _by_sea()
	await _five_stars()
	await _lost_on_foot()
	await _lost_across_country()
	await _lost_under_the_trees()
	await _lost_in_another_shirt()


func _nobody_about() -> void:
	main.traffic.set_process(false)
	main.highway.set_process(false)
	for one in t.get_tree().get_nodes_in_group("on_wheels"):
		one.traffic.retire(one)
	for one in t.get_tree().get_nodes_in_group("npc"):
		if not one.posted():
			one.free()


## Not wanted, nobody sent, you where `at` is (in the car or not), the camera behind you.
func _afresh(at: Vector3, yaw := 0.0, driving := true) -> void:
	wanted.clear()
	wanted._backup_check = INF
	response.set_process(false)
	response._in.clear()
	response._was_stars = 0
	response._rng.seed = 911
	for sent: Array in response.cars:
		if is_instance_valid(sent[0]) and sent[0].is_in_group("on_wheels"):
			sent[0].traffic.retire(sent[0])
	response.cars.clear()
	for one: Variant in response.helicopters + response.roadblocks:
		if is_instance_valid(one):
			one.free()
	response.helicopters.clear()
	response.roadblocks.clear()
	if is_instance_valid(response.boat):
		response.boat.free()
	response.boat = null
	await t.frames(2)
	_nobody_about()
	if player.vehicle and not (driving and player.vehicle == car):
		player.exit_vehicle()
	GameState.health = GameState.MAX_HEALTH
	GameState.wear("blue")
	car.repair()
	car.set_physics_process(true)
	player.set_physics_process(true)
	car.global_position = at if driving else at + Vector3(300, 0, 300)
	car.rotation = Vector3(0, yaw, 0)
	car.speed = 0.0
	car.velocity = Vector3.ZERO
	if driving:
		if player.vehicle != car:
			player.enter_vehicle(car)
	else:
		player.get_up()
		player.global_position = at
		player.velocity = Vector3.ZERO
		player.set_facing(yaw)
	main.camera_rig.snap_to_target()
	await t.frames(3)


## They know, and see you, and it is this bad.
func _wanted_for(stars: int) -> void:
	wanted.heat = Wanted.STAR_HEAT[stars - 1]
	wanted.spotted()
	wanted._set_stars(stars)
	wanted.seen = true


## The longest lane of the roads out of town.
func _road() -> int:
	var lanes: RefCounted = main.lanes
	var best := -1
	for lane in lanes.lengths.size():
		if lanes.kinds[lane] == Lanes.ROAD and (best < 0 or lanes.lengths[lane] > lanes.lengths[best]):
			best = lane
	return best


func _heading(lane: int, metres: float) -> Vector3:
	var way: Vector3 = main.lanes.point_at(lane, metres + 2.0) - main.lanes.point_at(lane, metres - 2.0)
	way.y = 0.0
	return way.normalized()


func _yaw(way: Vector3) -> float:
	return atan2(-way.x, -way.z)


## A patrol car on this lane, at so many metres, driving on along it.
func _patrol_at(lane: int, metres: float, id := "base.police_car", kind := "cars") -> Node3D:
	var lanes: RefCounted = main.lanes
	var at: Vector3 = lanes.point_at(lane, metres)
	var traffic: Node = main.traffic if lanes.kinds[lane] == Lanes.STREET else main.highway
	var cop: Node3D = TrafficCar.new()
	cop.sent = true
	cop.setup(traffic, id, Content.vehicles[id], lane, lanes.next_point(lane, at), at, 13.0)
	cop.speed = 13.0
	traffic.add_child(cop)
	response.cars.append([cop, kind])
	return cop


## Moves you (at the wheel or on foot) one step towards `to`, at this pace, a car turning
## no faster than one does.
func _go(to: Vector3, pace: float) -> void:
	var delta := 1.0 / 60.0
	var body: Node3D = car if player.vehicle == car else player
	body.set_physics_process(false)
	var way := to - body.global_position
	way.y = 0.0
	if body == car:
		car.speed = pace
	if way.length() < 0.1 or pace == 0.0:
		return
	if body == car:
		car.rotation.y = rotate_toward(car.rotation.y, _yaw(way), 1.3 * delta)
		way = -car.global_basis.z
		car.velocity = way * pace
	else:
		player.velocity = way.normalized() * pace
	var next := body.global_position + way.normalized() * pace * delta
	next.y = Around.ground(main, next)
	body.global_position = next


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# --- With a weapon in their hand -------------------------------------------------------------

## In the open, on foot, an officer this far off who has you in sight.
func _officer_before_you(gap: float, role := &"officer") -> Node3D:
	var at := Vector3(2.5, 0.1, 40)
	await _afresh(at, 0.0, false)
	var cop: Node3D = main.spawn_cop_at(at + Vector3.FORWARD * gap, role)
	cop.look_at(cop.global_position + Vector3.BACK, Vector3.UP)
	return cop


func _at_gunpoint() -> void:
	var cop := await _officer_before_you(1.0)
	_wanted_for(1)
	await t.frames(30)
	var full: int = cop.gun.weapon.magazine()
	t.check(cop.gun.hands.held == "base.pistol" and cop.gun.hands.raised and cop._body.pose == "aim_one" and cop.gun.weapon.loaded == full and wanted.stars == 1, "at one star an officer who has got to you holds a pistol on you, and does not fire")
	await t.frames(90)
	t.check(wanted.stars == 0 and GameState.health == GameState.MAX_HEALTH, "stand still for it and you are arrested unhurt (health %.0f)" % GameState.health)

	cop = await _officer_before_you(14.0)
	_wanted_for(2)
	await t.frames(80)
	t.check(cop.gun.weapon.loaded == full and cop.global_position.distance_to(player.global_position) < 10.0, "at two stars they come for you (%.0f m, from 14) and still do not fire" % cop.global_position.distance_to(player.global_position))

	for role: StringName in [&"officer", &"tactical"]:
		cop = await _officer_before_you(14.0, role)
		_wanted_for(3 if role == &"officer" else 4)
		cop.gun.dice.seed = 5
		var seconds := 0.0
		var first := 0.0
		while GameState.health == GameState.MAX_HEALTH and seconds < 20.0:
			wanted.spotted()
			wanted.still = 0.0  # (you, dodging about on one spot)
			await t.frames(1)
			seconds += 1.0 / 60.0
			if first == 0.0 and cop.gun.weapon.loaded < cop.gun.weapon.magazine():
				first = seconds
		t.check(first > 0.3 and GameState.health < GameState.MAX_HEALTH, "at %d stars %s with a %s fires (after %.1f s) and hits you (after %.1f s, for %.0f)" % [wanted.stars, "an officer" if role == &"officer" else "one of the team", cop.gun.weapon.id, first, seconds, GameState.MAX_HEALTH - GameState.health])
	# Out of their sight there is nobody to shoot at.
	wanted.set_process(false)
	wanted.seen = false
	await t.frames(12)  # (steps, several of them to a frame when time is hurried)
	t.check(cop.gun.foe == null and not cop.gun.hands.raised, "nobody sees you, nobody aims")
	wanted.set_process(true)
	var id: String = cop.gun.weapon.id
	cop.take_hit(1000.0, player)
	await t.frames(2)
	var lying := main.get_children().filter(func(one: Node) -> bool: return one.get("id") == id and one.is_in_group("interactable"))
	t.check(cop.state == "down" and cop.gun == null and lying.size() == 1, "put down, their weapon lies in the street")
	for one: Node in lying:
		one.free()

	# Stand still with empty hands, and that is giving up.
	cop = await _officer_before_you(12.0)
	_wanted_for(3)
	wanted.still = Wanted.GIVES_UP_AFTER + 0.1
	var fired := false
	var waited := 0.0
	while wanted.stars > 0 and waited < 15.0:
		await t.frames(1)
		waited += 1.0 / 60.0
		fired = fired or (is_instance_valid(cop) and cop.gun.weapon.loaded < cop.gun.weapon.magazine())
	t.check(wanted.stars == 0 and not fired and GameState.health == GameState.MAX_HEALTH, "stand still at three stars and nobody fires: they come and arrest you (after %.1f s, health %.0f)" % [waited, GameState.health])


# --- What each star sends -------------------------------------------------------------------

func _what_is_sent() -> void:
	var lane := _road()
	var each: Array[Array] = []
	for stars in range(1, 6):
		await _afresh(main.lanes.point_at(lane, 300.0), _yaw(_heading(lane, 300.0)))
		_wanted_for(stars)
		for second in 70:
			response._process(1.0)
			wanted.spotted()
			response._send()
			await t.frames(1)
		var out := {"cars": 0, "vans": 0, "heavy": 0}
		for sent: Array in response.cars:
			if is_instance_valid(sent[0]):
				out[sent[1]] += 1
		each.append([out["cars"], out["vans"], out["heavy"], response.helicopters.size()])
	t.check(each == [[0, 0, 0, 0], [1, 0, 0, 0], [2, 0, 0, 1], [2, 1, 0, 1], [2, 1, 1, 2]], "each star sends another kind: [cars, vans, heavy vehicles, helicopters] from one to five are %s" % [each])


# --- Roadblocks -----------------------------------------------------------------------------

func _roadblocks() -> void:
	var lanes: RefCounted = main.lanes
	var street: int = lanes.between(lanes.corner(1, 1), lanes.corner(2, 1))
	for place: Array in [["a road", _road(), 300.0, 150.0], ["a street", street, 3.0, 55.0]]:
		var from: Vector3 = lanes.point_at(place[1], place[2])
		var way := _heading(place[1], place[2])
		await _afresh(from, _yaw(way))
		var spot := Roadblock.ahead_of(main, from, way, place[3])
		if spot.is_empty():
			t.check(false, "there is room for a roadblock on %s" % place[0])
			continue
		_wanted_for(3)
		var block := Roadblock.new()
		response.add_child(block)
		var ids: Array[String] = ["base.police_car", "base.police_car", "base.police_car"]
		block.setup(main, spot, ids)
		response.roadblocks.append(block)
		var off: float = _flat(from, spot["at"])
		var straight: float = (spot["at"] - from).normalized().dot(way)
		var gap: float = block.to_local(block.gap).x
		# (Up close, so that what stands there is solid.)
		_put(block, gap, 26.0)
		main.camera_rig.snap_to_target()
		await t.frames(60)
		var through := _hits(block, gap)
		var middle := _hits(block, -gap * 0.5)
		t.check(off > float(place[3]) * 0.6 and straight > 0.8 and block.cars.size() >= 2 and block.officers.size() == 2 and through.is_empty() and not middle.is_empty(),
				"on %s cars stand across it %.0f m ahead of you on the way you go: %d of them and %d officers, and a car fits through the gap (touching %s; in the middle of the road: %s)" % [place[0], off, block.cars.size(), block.officers.size(), through, middle])
		if place[0] != "a road":
			continue
		var whole: Array = await _drive_at(block, gap)
		var burst: Array = await _drive_at(block, -signf(gap) * 1.6)
		t.check(whole[0] and not burst[0], "through the gap the tyres stay whole (%s); over the spikes before the cars they do not (%s)" % [whole, burst])
		var in_sight: bool = block.over()
		_put(block, 0.0, -90.0)
		main.camera_rig.snap_to_target()
		await t.frames(20)
		var behind_you: bool = block.over()
		response._take_back()
		await t.frames(3)
		t.check(not in_sight and behind_you and not is_instance_valid(block), "it stands while you are before it, and is cleared away once it is 90 m behind you (over: %s, then %s)" % [in_sight, behind_you])


## Your car at `x` across the road and `z` before the roadblock, facing the way it did.
func _put(block: Node3D, x: float, z: float) -> void:
	var at: Vector3 = block.to_global(Vector3(x, 0.0, z))
	at.y = Around.ground(main, at) + 0.05
	car.global_position = at
	car.rotation = Vector3(0, block.global_rotation.y, 0)


## What a car 1.8 m wide would touch going past the roadblock at `x`, straight on.
func _hits(block: Node3D, x: float) -> Array:
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.8, 0.8, 4.2)
	query.shape = box
	query.collision_mask = 1 | 2 | 4 | 8
	query.exclude = [player.get_rid(), car.get_rid()]
	var hits := {}
	for k in 30:
		var at: Vector3 = block.to_global(Vector3(x, 0.0, 9.0 - k * 0.6))
		at.y = Around.ground(main, at) + 0.95
		query.transform = Transform3D(block.global_basis, at)
		for hit in space.intersect_shape(query):
			hits[String(hit["collider"].name).rstrip("0123456789@")] = true
	return hits.keys()


## Drives the last metres to the spikes at `x` across the road: [the tyres are whole, those
## that are not].
func _drive_at(block: Node3D, x: float) -> Array:
	car.repair()
	for k in 40:
		_put(block, x, 15.0 - k * 0.2)
		car.speed = 12.0
		await t.frames(1)
	return [car.wear.tyres.is_empty(), str(car.wear.tyres)]


# --- Cars after you -------------------------------------------------------------------------

## You drive 12 m/s down a road with four patrol cars 25 to 65 m behind.
func _boxed_in() -> void:
	var lanes: RefCounted = main.lanes
	var lane := _road()
	await _afresh(lanes.point_at(lane, 200.0), _yaw(_heading(lane, 200.0)))
	_wanted_for(3)
	var cops: Array[Node3D] = [_patrol_at(lane, 175.0), _patrol_at(lane, 163.0), _patrol_at(lane, 150.0), _patrol_at(lane, 137.0)]
	var along := 200.0
	var touched := 0
	var held := {}
	var boxed := 0
	var hurt := 0.0
	for step in 60 * 14:
		hurt += GameState.MAX_HEALTH - GameState.health
		GameState.health = GameState.MAX_HEALTH
		along += 12.0 / 60.0
		_go(lanes.point_at(lane, along + 8.0), 12.0)
		wanted.spotted()
		await t.frames(1)
		var round := {}
		for cop in cops:
			var at: Vector3 = car.global_transform.affine_inverse() * cop.global_position
			if absf(at.x) < 1.6 and absf(at.z) < 3.9:
				touched += 1
			if absf(at.x) < 4.0 and absf(at.z) < 11.0:
				round[("left" if at.x < 0.0 else "right") if absf(at.z) < 3.5 else "ahead" if at.z < 0.0 else "behind"] = true
		held.merge(round)
		if step % 30 == 0:
			print("TEMP ", step / 60.0, " ", cops.map(func(cop: Node3D) -> Array:
				var at: Vector3 = car.global_transform.affine_inverse() * cop.global_position
				return [cop._pursuit.place, snappedf(at.x, 0.1), snappedf(at.z, 0.1), snappedf(cop.speed, 0.1), cop.get("_waits"), snappedf(cop._pursuit._in_the_way, 0.01), cop.mind.gap if cop.mind else null, cop._chasing()]))
		boxed = maxi(boxed, round.size())
	t.check(boxed >= 3 and touched == 0, "four patrol cars come up round you: %d places at once (%s), and none of them drives into you (%d steps touching)" % [boxed, held.keys(), touched])
	t.check(player.vehicle == car and hurt < 150.0, "and what they fire at you out of the window you live through for a while (%.0f health in 14 s)" % hurt)
	# Then you are gone.
	car.global_position += Vector3(0, 0, 400)
	wanted.seen = false
	wanted.last_seen = cops[0].global_position
	wanted._sure = 0.0
	wanted.unseen_time = 6.0
	await t.frames(150)
	t.check(cops.all(func(cop: Node3D) -> bool: return cop._pursuit.place < 0 and cop.speed < 15.5), "and with you out of their sight they are back in their lanes, looking (%s m/s)" % [cops.map(func(cop: Node3D) -> float: return snappedf(cop.speed, 0.1))])


## People at both sides of the road, where a car would come up beside you.
func _keeps_off_people() -> void:
	var lanes: RefCounted = main.lanes
	var lane := _road()
	await _afresh(lanes.point_at(lane, 200.0), _yaw(_heading(lane, 200.0)))
	_wanted_for(2)
	var cops: Array[Node3D] = [_patrol_at(lane, 180.0), _patrol_at(lane, 168.0), _patrol_at(lane, 156.0)]
	var people: Array[Node3D] = []
	for k in 5:
		var on: Vector3 = lanes.point_at(lane, 262.0 + k * 3.0)
		var aside := _heading(lane, 262.0 + k * 3.0).cross(Vector3.UP)
		for side: float in [-3.4, 3.4]:
			var one: Node3D = t._stander(on + aside * side)
			one.global_position.y = Around.ground(main, one.global_position)
			people.append(one)
	var health: float = people[0].health
	var along := 200.0
	var nearest := INF
	for step in 60 * 12:
		along += 10.0 / 60.0
		_go(lanes.point_at(lane, along + 8.0), 10.0)
		wanted.spotted()
		await t.frames(1)
		for cop in cops:
			for one in people:
				var at: Vector3 = cop.global_transform.affine_inverse() * one.global_position
				nearest = minf(nearest, Vector2(maxf(0.0, absf(at.x) - 0.9), maxf(0.0, absf(at.z) - 2.2)).length())
	t.check(nearest > 0.3 and people.all(func(one: Node3D) -> bool: return one.health >= health), "past people at both sides of the road no patrol car touches anyone (nearest: %.1f m off)" % nearest)
	for one in people:
		one.free()


# --- The helicopter -------------------------------------------------------------------------

## One that hangs still over there, its crew looking at `at`.
func _helicopter_over(at: Vector3) -> Node3D:
	var one: Node3D = HelicopterScript.new()
	one.setup("base.helicopter", Content.vehicles["base.helicopter"], "taken:police")
	response.add_child(one)
	one.set_physics_process(false)
	Spotter.new().setup(one, wanted)
	one.pilot.set_process(false)
	response.helicopters.append(one)
	_hang(one, at, Vector3(35, 45, 0))
	return one


func _hang(one: Node3D, at: Vector3, off: Vector3) -> void:
	one.global_position = at + off
	one.pilot.look_at(Vector3(at.x, one.pilot.global_position.y, at.z), Vector3.UP)


func _eyes_in_the_air() -> void:
	var road: Vector3 = main.lanes.point_at(_road(), 300.0)
	await _afresh(road, 0.0, false)
	var one := _helicopter_over(road)
	await t.frames(3)
	var open: bool = wanted.sees(one.pilot, road)
	var bridge: Vector3 = t._bridge_middle(main.world_gen.roads)
	player.global_position = bridge + Vector3.UP
	await t.frames(20)
	_hang(one, bridge, Vector3(6, 45, 6))
	var on_the_deck: bool = wanted.sees(one.pilot, bridge + Vector3.UP * 0.2)
	var under_it: bool = wanted.sees(one.pilot, Vector3(bridge.x, main.world_gen.sea_level, bridge.z))
	var into := _way_into_a_wood()
	var in_the_wood := true
	if not into.is_empty():
		_hang(one, into[2], Vector3(0, 45, 20))
		in_the_wood = wanted.sees(one.pilot, into[2])
	var street := Vector3(0, 0.1, 26)
	player.global_position = street
	await t.frames(10)
	_hang(one, street, Vector3(0, 40, 34))
	var down_the_street: bool = wanted.sees(one.pilot, street)
	t.check(open and on_the_deck and down_the_street and not under_it and not in_the_wood,
			"from the air they see you on a road (%s), on a bridge (%s) and in a street (%s), not under the bridge (%s) nor in a wood (%s)" % [open, on_the_deck, down_the_street, under_it, in_the_wood])


## A way off a road into a wood: on the road, at the edge of the trees, and 125 m further
## in. [] where there is none.
func _way_into_a_wood() -> Array[Vector3]:
	if not _into.is_empty():
		return _into
	var gen: RefCounted = main.world_gen
	for edge: Dictionary in gen.roads.edges:
		var points: PackedVector3Array = edge["points"]
		for k in range(30, points.size() - 30, 4):
			var forward := (points[k + 1] - points[k - 1]).normalized()
			for side: Vector3 in [forward.cross(Vector3.UP), Vector3.UP.cross(forward)]:
				var way := Vector3(side.x, 0.0, side.z).normalized()
				if _leads_into_trees(points[k], way):
					for metres: float in [0.0, 40.0, 165.0]:
						var spot := points[k] + way * metres
						_into.append(Vector3(spot.x, Around.ground(main, spot), spot.z))
					return _into
	return _into


func _leads_into_trees(from: Vector3, way: Vector3) -> bool:
	var gen: RefCounted = main.world_gen
	for metres in range(14, 171, 6):
		var spot := from + way * metres
		var high: float = gen.height(spot.x, spot.z)
		if high < gen.sea_level + 1.0 or absf(high - from.y) > 30.0 or gen.road_distance(spot.x, spot.z) < 9.0:
			return false
		if metres > 40 and not wanted.under_leaves(Vector3(spot.x, high, spot.z)):
			return false
	return true


func _flies_after_you() -> void:
	var lane := _road()
	var from: Vector3 = main.lanes.point_at(lane, 300.0)
	await _afresh(from, _yaw(_heading(lane, 300.0)))
	var hour: float = main.day_night.time_of_day
	main.day_night.set_time(23.0)
	_wanted_for(3)
	var one: Node3D = response.send_helicopter()
	var set_out := _flat(one.global_position, from)
	var here := INF
	var lowest := INF
	var most := 0.0
	var on_you := 0
	for step in 60 * 40:
		wanted.unseen_time = 0.0
		await t.frames(1)
		var off := _flat(one.global_position, car.global_position)
		if off < 75.0 and here == INF:
			here = step / 60.0
		if here < INF:
			lowest = minf(lowest, one.global_position.y - car.global_position.y)
			most = maxf(most, off)
			if one.pilot._light.visible and _flat(one.pilot.looking, car.global_position) < 6.0:
				on_you += 1
	t.check(set_out > 200.0 and here < 25.0 and lowest > 18.0 and most < 110.0 and not one.wrecked and wanted.seen,
			"at three stars a helicopter comes from %.0f m off, is over you after %.0f s, circles there at least %.0f m up and at most %.0f m off, and they see you" % [set_out, here, lowest, most])
	t.check(on_you > 60 * 8, "at night its searchlight is on you (for %.0f s)" % (on_you / 60.0))
	one.pilot.on_station = 0.0
	var left := false
	for step in 60 * 40:
		await t.frames(1)
		left = one.pilot.gone()
		if left:
			break
	t.check(left and not one.wrecked, "its time on station over, it flies off out of sight (%.0f m off)" % _flat(one.global_position, car.global_position))
	main.day_night.set_time(hour)


# --- Who else -------------------------------------------------------------------------------

func _tactical_team() -> void:
	var lane := _road()
	await _afresh(main.lanes.point_at(lane, 300.0), _yaw(_heading(lane, 300.0)), false)
	player.set_physics_process(false)
	_wanted_for(4)
	_patrol_at(lane, 270.0, "base.police_van", "vans")
	var team: Array = []
	for step in 60 * 8:
		wanted.spotted()
		wanted.seen = true
		await t.frames(1)
		team = t.get_tree().get_nodes_in_group("police").filter(func(one: Node) -> bool: return one.get("role") == &"tactical")
		if not team.is_empty():
			break
	var officer: Node3D = main.spawn_cop_at(player.global_position + Vector3(30, 0, 0))
	var worn := func(one: Node3D) -> int: return one._body.find_children("*", "BoneAttachment3D", true, false).size()
	t.check(team.size() == 4, "at four stars a van stops by you and the four of a tactical team get out (%d)" % team.size())
	t.check(not team.is_empty() and team.all(func(one: Node3D) -> bool: return one.health >= officer.health * 1.5 and worn.call(one) >= worn.call(officer) + 2),
			"in a helmet and a vest, and they stand more than an officer does (%s, not %.0f)" % [team.map(func(one: Node3D) -> float: return one.health), officer.health])


func _out_of_town() -> void:
	var towns: Array = main.world_gen.roads.settlements
	if towns.is_empty():
		t.check(false, "the region has a town")
		return
	var town: Dictionary = towns[0]
	var middle := Vector3(town["center"].x, float(town["height"]), town["center"].y)
	await _afresh(middle + Vector3(40, 0.5, 60), 0.0, false)
	for k in 6:
		response._patrol_the_country()
		await t.frames(20)
	var officer: Node3D = response.town_officer
	var patrol: Node3D = response.highway_car
	var from: Vector3 = officer.global_position if officer else Vector3.ZERO
	await t.frames(240)
	t.check(officer != null and _flat(officer.global_position, middle) < 40.0 and _flat(officer.global_position, from) > 2.0 and absf(officer.global_position.y - Around.ground(main, officer.global_position)) < 0.6,
			"a town has its officer, who walks a beat round its middle (%s)" % ["none" if officer == null else "%.0f m from it, %.1f m on" % [_flat(officer.global_position, middle), _flat(officer.global_position, from)]])
	t.check(is_instance_valid(patrol) and main.lanes.kinds[patrol._under] == Lanes.ROAD, "and a patrol car drives the roads between the towns")
	if officer:
		officer.free()
	response.town_officer = null
	if is_instance_valid(patrol):
		patrol.traffic.retire(patrol)
	response.highway_car = null


func _by_sea() -> void:
	var boat: Node3D = t._first_vehicle("base.boat")
	var gen: RefCounted = main.world_gen
	await _afresh(Vector3(0, 0.2, 26), 0.0, false)
	# Out from its mooring, to where the water is deep.
	var out := boat.global_position
	for step in 60:
		if gen.height(out.x, out.z) < gen.sea_level - 6.0:
			break
		out += -boat.global_basis.z * 10.0
	out.y = gen.sea_level
	boat.global_position = out
	boat.velocity = Vector3.ZERO
	player.enter_vehicle(boat)
	main.camera_rig.snap_to_target()
	await t.frames(5)
	_wanted_for(2)
	response._send_boat()
	var police: Node3D = response.boat
	var from := _flat(police.global_position, out) if police else 0.0
	var nearest := INF
	for step in 60 * 45:
		if wanted.stars == 0 or police == null:
			break
		wanted.unseen_time = 0.0
		nearest = minf(nearest, _flat(police.global_position, boat.global_position))
		await t.frames(1)
	t.check(police != null and from > 100.0 and nearest < 12.0 and wanted.stars == 0 and player.vehicle == null, "at sea a patrol boat comes from %.0f m off, lies alongside (%.0f m), and arrests you if you wait for it (%d stars left)" % [from, nearest, wanted.stars])


func _five_stars() -> void:
	await _afresh(Vector3(2.5, 0.1, 40), 0.0, false)
	t._stander(Vector3(2.5, 0.1, 50))
	var cop: Node3D = main.spawn_cop_at(Vector3(150, 0.1, 150))
	cop.set_process(false)
	var reach: Array[float] = []
	var search: Array[Vector3] = []
	for stars in [4, 5]:
		_wanted_for(stars)
		wanted.seen = false
		wanted._sure = 0.0
		wanted.last_seen = Vector3(90, 0, 90)
		wanted.unseen_time = 6.0
		wanted._tip_in = 0.0
		await t.frames(30)
		reach.append(wanted.cone(cop).y)
		search.append(wanted.last_seen)
	t.check(search[0].x == 90.0 and _flat(search[1], player.global_position) < 1.0 and reach[1] > reach[0] * 1.2 and wanted.unseen_time > 6.0,
			"at five stars someone in the street who sees you says where you are, and officers look further (%.0f m, not %.0f); it does not start the search over (%.1f s)" % [reach[1], reach[0], wanted.unseen_time])


# --- And how you lose them ------------------------------------------------------------------

## Everything the police have is on. Until the stars are gone `flee` moves you, a step at a
## time (it is told the seconds so far). You got away if no arrest came first.
func _get_away(stars: int, how: String, most: float, flee: Callable) -> void:
	wanted._backup_check = 0.0
	main._cop_rng.seed = 911
	response.set_process(true)
	_wanted_for(stars)
	var came := {"officers": 0, "cars": 0, "vans": 0, "helicopters": 0, "roadblocks": 0}
	var highest := stars
	var seconds := 0.0
	var busted := [false]
	var said := [""]
	var on_notice := func(text: String) -> void:
		said[0] = text
		busted[0] = busted[0] or text.begins_with(Content.t("busted", [""]).left(6)) or text.begins_with(Content.t("wasted", [""]).left(6))
	GameState.notice.connect(on_notice)
	var hurt := 0.0
	var worn := 100.0
	var last := GameState.health
	while seconds < most and wanted.stars > 0 and not busted[0]:
		flee.call(seconds)
		await t.frames(1)
		seconds += 1.0 / 60.0
		hurt += maxf(0.0, last - GameState.health)
		last = GameState.health
		if is_instance_valid(car):
			worn = minf(worn, car.health)
		highest = maxi(highest, wanted.stars)
		came["officers"] = maxi(came["officers"], wanted.on_foot())
		for kind: String in ["cars", "vans"]:
			came[kind] = maxi(came[kind], response.cars.filter(func(sent: Array) -> bool: return is_instance_valid(sent[0]) and sent[1] == kind).size())
		came["helicopters"] = maxi(came["helicopters"], response.helicopters.size())
		came["roadblocks"] = maxi(came["roadblocks"], response.roadblocks.size())
	GameState.notice.disconnect(on_notice)
	t.check(wanted.stars == 0 and not busted[0] and highest == stars, "%d star%s, %s: lost after %.0f s (%d left, arrested or worse: %s, %.0f health lost, the car down to %.0f; what came: %s; last said: %s)" % [stars, "" if stars == 1 else "s", how, seconds, wanted.stars, busted[0], hurt, worn, came, said[0]])


## Round the corner and away, faster than an officer runs, and never towards one: at each
## corner the next street is the one furthest from any of them. (Where the second one comes from
## is the dice's business, so a path laid down beforehand is a path into their arms.)
func _lost_on_foot() -> void:
	await _afresh(Vector3(2.5, 0.1, 40), PI, false)
	var cop: Node3D = main.spawn_cop_at(Vector3(2.5, 0.1, 22))
	cop.look_at(cop.global_position + Vector3.BACK, Vector3.UP)
	var corners := [Vector3(0, 0, 0), Vector3(0, 0, 52)]
	await _get_away(1, "round the corners on foot", 90.0, func(_seconds: float) -> void:
		var here: Vector3 = player.global_position
		if _flat(here, corners[1]) < 1.5:
			corners.assign([corners[1], _corner_away_from_them(corners[1])])
		elif _nearest_officer(here) < 30.0 and _nearest_officer(corners[1]) < _flat(here, corners[1]) and _nearest_officer(corners[0]) > _nearest_officer(corners[1]):
			corners.reverse()
		_go(corners[1], 7.5))


func _corner_away_from_them(from: Vector3) -> Vector3:
	var best := from
	var furthest := -1.0
	for way: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var next := from + way * 52.0
		if next.x < 0.0 or next.x > 156.0 or next.z < 0.0 or next.z > 156.0:
			continue
		var off := minf(_nearest_officer(next), _nearest_officer((from + next) * 0.5))
		if off > furthest:
			furthest = off
			best = next
	return best


func _nearest_officer(to: Vector3) -> float:
	var nearest := 400.0
	for one in t.get_tree().get_nodes_in_group("police"):
		nearest = minf(nearest, _flat(one.global_position, to))
	return nearest


## Off the road, where no patrol car goes.
func _lost_across_country() -> void:
	var way := _way_into_a_wood()
	if way.is_empty():
		t.check(false, "there is open country by a road")
		return
	var lanes: RefCounted = main.lanes
	var lane: int = lanes.nearest_lane(way[0])
	if lanes.along(lane, way[0]) < 210.0:
		lane = lanes.back(lane)
	var there: float = lanes.along(lane, way[0])
	var at := [there - 150.0]
	await _afresh(lanes.point_at(lane, at[0]), _yaw(_heading(lane, at[0])))
	_patrol_at(lane, at[0] - 25.0)
	_patrol_at(lane, at[0] - 38.0)
	await _get_away(2, "off the road and across country in a car", 90.0, func(_seconds: float) -> void:
		if at[0] < there:
			at[0] += 14.0 / 60.0
			_go(lanes.point_at(lane, at[0] + 8.0), 14.0)
		else:
			_go(way[2], 11.0 if _flat(car.global_position, way[2]) > 6.0 else 0.0))


## A helicopter over you: out of the car at the edge of a wood, and on under the trees.
func _lost_under_the_trees() -> void:
	var way := _way_into_a_wood()
	if way.is_empty():
		return
	# (Down the road for as long as the helicopter takes to come: half a minute, a car's.)
	var lanes: RefCounted = main.lanes
	var lane: int = lanes.nearest_lane(way[0])
	if lanes.along(lane, way[0]) < lanes.lengths[lane] * 0.5:
		lane = lanes.back(lane)
	var there: float = lanes.along(lane, way[0])
	var at := [maxf(20.0, there - 420.0)]
	await _afresh(lanes.point_at(lane, at[0]), _yaw(_heading(lane, at[0])))
	_patrol_at(lane, at[0] - 15.0)
	var over := [false]
	await _get_away(3, "down a road, then out of the car and under the trees, with a helicopter over you", 150.0, func(_seconds: float) -> void:
		over[0] = over[0] or response.helicopters.any(func(one: Node3D) -> bool: return is_instance_valid(one) and _flat(one.global_position, car.global_position) < 75.0)
		if player.vehicle and at[0] < there:
			at[0] += 14.0 / 60.0
			var ahead: Vector3 = lanes.point_at(lane, at[0] + 8.0)
			for block: Variant in response.roadblocks:
				# (Through the gap, not through the cars.)
				if is_instance_valid(block) and absf(block.to_local(ahead).z) < 22.0:
					ahead = block.to_global(Vector3(block.to_local(block.gap).x, 0.0, block.to_local(ahead).z))
			_go(ahead, 14.0)
			wanted.spotted()
			return
		if player.vehicle and _flat(car.global_position, way[1]) > 4.0:
			_go(way[1], 9.0)
			return
		if player.vehicle:
			car.speed = 0.0
			player.exit_vehicle()
		if _flat(player.global_position, way[2]) > 3.0:
			_go(way[2], 7.5))
	t.check(over[0], "(and the helicopter had come)")


## Four stars: under the trees, and there another shirt, which is not the one they look for.
func _lost_in_another_shirt() -> void:
	var way := _way_into_a_wood()
	if way.is_empty():
		return
	await _afresh(way[1] + Vector3.UP * 0.2, _yaw(way[2] - way[1]), false)
	var fewest := [4]
	await _get_away(4, "under the trees and in another shirt", 150.0, func(seconds: float) -> void:
		if seconds < 30.0:
			_go(way[1] + Vector3(sin(seconds), 0, cos(seconds)) * 3.0, 3.0)
			wanted.spotted()
			for cop in t.get_tree().get_nodes_in_group("police"):
				if cop.get("backup") != null and _flat(cop.global_position, player.global_position) < 12.0:
					cop.free()  # (it is not the arrest that is looked at here)
			return
		if _flat(player.global_position, way[2]) > 3.0:
			_go(way[2], 7.5)
		elif not wanted.seen and GameState.outfit != "red":
			GameState.wear("red")
		fewest[0] = mini(fewest[0], maxi(wanted.stars, 1)))
	t.check(fewest[0] < 4, "and for not fitting any more a star went before the rest (down to %d)" % fewest[0])
