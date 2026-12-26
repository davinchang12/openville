extends RefCounted
## Races through the air: the rings hang where anybody can fly through them, everyone is in the
## air and apart when it begins, a robot that flies by your own three controls can win one, a ring
## missed is paid for with seconds, and whoever is brought down flies on.

const Races := preload("res://core/races.gd")
const Pilot := preload("res://core/race_pilot.gd")
const Course := preload("res://core/race_course.gd")
const Places := preload("res://core/places.gd")

const KEYS: Array[String] = ["move_forward", "move_back", "move_left", "move_right", "rise", "sink"]
## What a craft and whoever is a little off the line take (m).
const CLEAR := 8.0

var _t: Node
var _main: Node
var _races: Node


func run(t: Node) -> void:
	_t = t
	_t.small_bayport(false)
	_main = await t.world()
	_main.weather.forced = "clear"
	_races = _main.systems["races"]
	GameState.money = 100000
	await _nothing_in_the_way()
	await _off_they_go()
	await _brought_down()
	await _won()
	await _a_ring_missed()
	for key in KEYS:
		Input.action_release(key)


func _flown() -> Array:
	return _races.all().filter(func(race: Dictionary) -> bool: return race["legs"][0]["way"] == "air")


func _put(at: Vector3) -> void:
	var player: CharacterBody3D = _main.player
	if player.vehicle:
		player.exit_vehicle()
	_main.terrain.build_near_now(at)
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(at.x, Places.ground(_main, at) + 0.2, at.z)
	_main.camera_rig.snap_to_target()


## The whole of each course, from ring to ring, with the town that stands there: no wall, no roof
## and no bridge within reach of a wing.
func _nothing_in_the_way() -> void:
	const EACH := 100.0
	var ball := SphereShape3D.new()
	ball.radius = CLEAR
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = ball
	ask.collision_mask = 1
	_t.check(_flown().size() >= 3, "there are races in the air (%d)" % _flown().size())
	for race: Dictionary in _flown():
		var course: RefCounted = _races.course_of(race["id"])
		if course == null:
			_t.check(false, "%s can be laid" % race["id"])
			continue
		var rings: int = race["legs"][0]["through"].size() - (0 if course.closed else 1)
		var off := 0.0
		for k in course.gates.size():
			var place: Dictionary = race["legs"][0]["through"][(k + 1) % race["legs"][0]["through"].size()]
			off = maxf(off, course.at(course.gates[k]).distance_to(Places.find(_main, place).origin))
		_t.check(course.gates.size() == rings and off < 2.0, "%s has a ring at each place it is laid through (%d, %.1f m off at most)" % [race["id"], course.gates.size(), off])
		_main.player.set_physics_process(false)
		var met := []
		var m := 0.0
		while m < course.length:
			var there: Vector3 = course.at(m + EACH * 0.5)
			_main.terrain.build_near_now(there)
			_main.player.global_position = there + Vector3.UP * 60.0
			if _main.city:
				_main.city.settle(there)
			await _t.frames(3)
			var space: PhysicsDirectSpaceState3D = _main.get_world_3d().direct_space_state
			for k in int(EACH / 5.0):
				ask.transform = Transform3D(Basis.IDENTITY, course.at(minf(m + k * 5.0, course.length)))
				var hit := space.intersect_shape(ask, 1)
				if not hit.is_empty():
					met.append("%d m at %s: %s" % [m + k * 5.0, ask.transform.origin.round(), hit[0]["collider"].name])
			m += EACH
		_main.player.set_physics_process(true)
		_t.check(met.is_empty(), "%s: nothing stands within %d m of the way (%s)" % [race["id"], CLEAR, ", ".join(met.slice(0, 6))])


## In what they lend you, up there with the others, held in your place until it is yours.
func _off_they_go() -> void:
	for race: Dictionary in _flown():
		_put(_races.start_of(race["id"]).origin)
		await _t.frames(3)
		_t.check(_races.begin(race["id"]), "%s begins" % race["id"])
		var craft: Node3D = _main.player.vehicle
		var everyone: Array = _races.rivals.duplicate()
		everyone.append(craft)
		var nearest := INF
		var lowest := INF
		var furthest := 0.0
		var steps := 0
		while _races.state == Races.COUNTING and steps < 600:
			await _t.frames(1)
			steps += 1
			for a: Node3D in everyone:
				lowest = minf(lowest, a.global_position.y - Places.ground(_main, a.global_position))
				var there: float = _races.course.along(a.global_position, a.along if a != craft else _races.along, 40.0)
				furthest = maxf(furthest, absf(_races.course.at(there).y - a.global_position.y))
				for b: Node3D in everyone:
					if a != b:
						nearest = minf(nearest, a.global_position.distance_to(b.global_position))
		_t.check(Races.kind_of(craft) == race["legs"][0]["by"] and craft.def["id"] == race["lends"], "%s: you sit in what they lend you" % race["id"])
		_t.check(nearest > 12.0 and lowest > 8.0 and furthest < 8.0, "%s: everyone waits in the air, each in a place of their own (%.0f m apart, %.0f m up, %.1f m off their height)" % [race["id"], nearest, lowest, furthest])
		_t.check(_races.state == Races.RACING and craft.pilot == null and not craft.landed, "%s: at the start the controls are yours, in the air" % race["id"])
		var ring: Node3D = _races._rings[0]
		_t.check(ring.visible and ring.global_position.distance_to(_races.goal()) < 1.0 and _races._rings[1].visible, "%s: the first ring and the one after it hang there" % race["id"])
		_t.check(not _races.may_save(), "%s: nobody saves in the middle of it" % race["id"])
		_races.call_off()
		_t.check(_races.state == Races.IDLE and _main.player.vehicle == null and not ring.visible, "%s: called off, you are out of it" % race["id"])
		await _t.frames(3)


## One of them on the ground, one stopped by something: a moment later they are flying again.
func _brought_down() -> void:
	var id: String = _flown()[0]["id"]
	_put(_races.start_of(id).origin)
	_races.begin(id)
	while _races.state == Races.COUNTING:
		await _t.frames(1)
	var one: Node3D = _races.rivals[0]
	one.take_damage(5000.0, _main.player)
	one.velocity = Vector3.ZERO
	one.global_position.y = Places.ground(_main, one.global_position) + 0.3
	one.landed = true
	var steps := 0
	await _t.frames(30)
	while steps < 400 and (one.landed or one.velocity.length() < 25.0):
		steps += 1
		await _t.frames(1)
	_t.check(not one.wrecked and not one.landed and one.velocity.length() > 25.0, "whoever is brought down is in the race again after %.1f s" % (0.5 + steps / 60.0))
	_races.call_off()
	await _t.frames(3)


## A robot with sure hands comes in first, by the keys a player has.
func _won() -> void:
	var before := GameState.money
	var fee := int(Content.kinds("races")["bayport.unfinished_business"]["fee"])
	var out := await _fly("bayport.unfinished_business", 1.0, -1)
	_t.check(out["place"] == 1 and out["missed"] == 0, "a race in the air can be won (place %d, %d rings missed, %.1f s)" % [out["place"], out["missed"], out["time"]])
	var record: Dictionary = _races.records.get("bayport.unfinished_business", {})
	_t.check(int(record.get("place", 0)) == 1 and absf(float(record.get("best", 0.0)) - out["time"]) < 0.1, "and the time and the place are kept")
	_t.check(GameState.money == before - fee + int(Content.kinds("races")["bayport.unfinished_business"]["prize"]), "and the prize is yours")
	_t.check(out["others"] >= 14 and out["flew"], "the others fly it too, off the ground all the way (each past %d of 20 rings by then)" % out["others"])


## The same robot goes round the second ring: five seconds more on its clock than when it was there.
func _a_ring_missed() -> void:
	var out := await _fly("bayport.over_the_rooftops", 0.95, 1)
	_t.check(out["place"] > 0 and out["missed"] == 1, "with a ring missed you still come in (place %d, %d missed)" % [out["place"], out["missed"]])
	_t.check(absf(out["time"] - out["there"] - Course.MISSED) < 0.2, "and wait %.1f s for it at the end" % (out["time"] - out["there"]))


## One race by the robot. `past`: the ring it goes wide of (-1: none).
func _fly(id: String, nerve: float, past: int) -> Dictionary:
	var player: CharacterBody3D = _main.player
	_put(_races.start_of(id).origin)
	_main.wanted.clear()
	GameState.heal(100.0)
	await _t.frames(3)
	var out := {"place": 0, "missed": 0, "time": 0.0, "there": 0.0, "others": 0, "flew": true}
	if not _races.begin(id):
		return out
	var came := [-1]
	var over := func(_id: String, place: int) -> void: came[0] = place
	_races.ended.connect(over)
	var how := [""]
	var gone := func(why: String) -> void: how[0] = "%s at %d m, health %d" % [why, _races.along, GameState.health]
	GameState.taken_out.connect(gone)
	_t.quickly()
	var course: RefCounted = _races.course
	var paces: PackedFloat32Array = Pilot.paces_of(player.vehicle, course, nerve)
	var steps := 0
	var owed := 0.0
	var aside := 0.0
	while came[0] < 0 and steps < 60 * 300:
		steps += 1
		var craft: Node3D = player.vehicle
		if craft == null:
			break
		if _races.state == Races.RACING:
			aside = move_toward(aside, 40.0 if _races.passed == past else 0.0, 0.5)
			_press(craft, Pilot.steer(craft, course, _races.along, aside, 0.0, course.pace_at(paces, _races.along + craft.speed * 0.3)))
			if _races._through_all() and out["there"] == 0.0:
				out["there"] = _races.time
			out["missed"] += int(_races._owed > owed + 1.0)
			owed = _races._owed
			for one: Node3D in _races.rivals:
				out["flew"] = out["flew"] and not one.landed
		await _t.frames(1)
	_t.quickly(false)
	_races.ended.disconnect(over)
	GameState.taken_out.disconnect(gone)
	for key in KEYS:
		Input.action_release(key)
	out["place"] = maxi(came[0], 0)
	out["time"] = _races.time
	if out["there"] == 0.0:
		out["there"] = _races.time
	out["others"] = _races.rivals.map(func(one: Node3D) -> int: return one.hand.passed).min()
	print("        %s: %.1f s, place %d, %s %s; the others %s" % [id, _races.time, came[0], _races._went_wrong, how[0], " ".join(_races.rivals.map(func(one: Node3D) -> String: return "%.1f (%d rings, owes %d)" % [one.time, one.hand.passed, one.hand.owes]))])
	var card: Control = _main.systems["missions"].card
	for wait in 900:
		if _races.state == Races.IDLE:
			break
		await _t.frames(1)
	if card.asking():
		card.pick(1)
	await _t.frames(2)
	return out


func _press(craft: Node3D, hands: Vector3) -> void:
	var asks := {}
	if craft.def.has("plane"):
		asks = {"move_right": hands.x, "move_left": -hands.x, "move_back": hands.y, "move_forward": -hands.y, "rise": hands.z, "sink": -hands.z}
	else:
		asks = {"move_left": hands.x, "move_right": -hands.x, "move_forward": hands.y, "move_back": -hands.y, "rise": hands.z, "sink": -hands.z}
	for key: String in asks:
		if asks[key] > 0.02:
			Input.action_press(key, minf(asks[key], 1.0))
		else:
			Input.action_release(key)
