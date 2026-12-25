extends RefCounted
## What happens in the street by itself (core/random_events.gd): every kind there is, played to
## every one of its ends by what you do or leave undone, and what a player would have of it: what
## is said, what the wallet, the hands and the map show. Then how they are spread over the day,
## and what is left of them afterwards (core/aftermath.gd).

const Strangers := preload("res://core/strangers.gd")
const TrafficCar := preload("res://core/traffic_car.gd")
const Ground := preload("res://core/places.gd")

## A bit of pavement by a road, and up that pavement (tests/parts/street_life.gd).
const PAVEMENT := Vector3(59.65, 0.15, 26.0)
## What you do for each end of each kind, in order; each until the story has moved on:
##   chase, by, between WHO     run after them; stand beside them; get in the middle
##   away M                     go so far off
##   late                       leave it as it is until something comes of it
##   hit, down, held WHO        a blow of yours; they lie there (nobody's doing); your gun on them
##   take, pull_up, race, lose  their car; yours beside theirs; first at the finish; last
##   cop WHO                    an officer comes by
##   pick                       what lies there
##   with WHO                   beside them, on the side of the road
##   alongside                  your boat by theirs
##   flew, fell                 off the ramp again, and down on your wheels or not
##   there WHO                  they are where they wanted to go
##   crowd                      people come by
##   bold, timid WHO            of this nature
##   purse N                    that is all you have
const PLAY := {
	"snatched_bag": {
		"given_back": [["chase", "thief"], ["by", "victim"]], "kept": [["chase", "thief"], ["away", 75]],
		"gone": [["late"]], "worse": [["hit", "victim"]]},
	"shoplifter": {
		"handed_over": [["chase", "thief"], ["by", "thief"]], "let_go": [["chase", "thief"], ["away", 14]],
		"rough": [["down", "thief"]], "gone": [["away", 75]], "worse": [["hit", "keeper"]]},
	"broken_down": {
		"runs": [["by", "driver"]], "jumped": [["pull_up"]], "stolen": [["take"]], "towed": [["late"]], "worse": [["hit", "driver"]]},
	"street_race": {
		"won": [["pull_up"], ["race"]], "lost": [["pull_up"], ["lose"]], "broke": [["purse", 10], ["pull_up"]],
		"scattered": [["cop", "starter"]], "stolen": [["take"]], "nobody": [["late"]], "worse": [["hit", "friend"]]},
	"closing_time": {
		"talked_down": [["by", "one"]], "parted": [["late"], ["between", "one"]], "scattered": [["late"], ["cop", "one"]],
		"knocked_out": [["late"], ["down", "one"], ["down", "two"]], "one_down": [["late"], ["down", "two"]],
		"tired": [["late"], ["late"]], "worse": [["hit", "doorman"]]},
	"lost_tourist": {
		"there": [["by", "tourist"], ["there", "tourist"]], "left_standing": [["by", "tourist"], ["away", 60]],
		"asked_others": [["late"]], "worse": [["hit", "tourist"]]},
	"car_thief": {
		"caught": [["by", "thief"], ["chase", "thief"]], "chased_off": [["by", "thief"], ["away", 60]],
		"yours": [["take"]], "gone": [["late"]]},
	"busker": {
		"grand": [["by", "busker"], ["crowd"]], "listened": [["by", "busker"], ["away", 20]], "robbed": [["pick"]],
		"quiet": [["late"]], "worse": [["hit", "busker"]]},
	"crash_argument": {
		"settled": [["by", "one"]], "parted": [["bold", "one"], ["late"], ["between", "one"]], "ugly": [["bold", "one"], ["late"], ["down", "two"]],
		"storms_off": [["timid", "one"], ["late"]], "stolen": [["take"]], "worse": [["hit", "two"]]},
	"locked_out": {
		"open": [["by", "neighbour"], ["there", "you"], ["by", "neighbour"]], "kept_waiting": [["by", "neighbour"], ["there", "you"], ["late"]],
		"sister": [["late"]], "worse": [["hit", "neighbour"]]},
	"escaped_dog": {
		"home": [["chase", "dog"], ["by", "owner"]], "walked_off": [["chase", "dog"], ["away", 80]], "goes_home": [["late"]], "worse": [["hit", "owner"]]},
	"robbery": {
		"saved": [["down", "lookout"], ["down", "robber"]], "officers": [["cop", "robber"]], "robbed": [["late"]],
		"shot": [["down", "victim"]], "worse": [["hit", "victim"]]},
	"till_robbery": {
		"saved": [["down", "robber"]], "given_back": [["late"], ["chase", "robber"], ["by", "clerk"]], "kept": [["late"], ["chase", "robber"], ["away", 95]],
		"officers": [["late"], ["police", "robber"]], "robbed": [["late"], ["away", 100]], "worse": [["hit", "clerk"]]},
	"your_fault": {
		"settled": [["by", "driver"]], "broke": [["purse", 10], ["by", "driver"]], "swings": [["bold", "driver"], ["late"]], "noted": [["timid", "driver"], ["late"]],
		"drove_off": [["away", 60]], "stolen": [["take"]], "worse": [["hit", "driver"]]},
	"lost_wallet": {
		"given_back": [["pick"], ["by", "owner"]], "kept": [["pick"], ["away", 80]], "found_it": [["late"]], "worse": [["hit", "owner"]]},
	"shakedown": {
		"paid": [["by", "keeper"]], "short": [["purse", 10], ["by", "keeper"]], "joined": [["with", "two"]],
		"driven_off": [["down", "one"], ["down", "two"]], "collected": [["late"]], "worse": [["hit", "keeper"]]},
	"stunt_fan": {
		"filmed": [["flew"]], "fell": [["fell"]], "gave_up": [["late"]], "worse": [["hit", "fan"]]},
	"lost_hiker": {
		"there": [["by", "hiker"], ["there", "hiker"]], "left_there": [["by", "hiker"], ["away", 90]], "rangers": [["late"]], "worse": [["hit", "hiker"]]},
	"adrift": {
		"refuelled": [["alongside"]], "stolen": [["take"]], "coastguard": [["late"]]},
}
const PURSE := 500

var _t: Node
var _main: Node
var _player: Node3D
var _events: Node
var _after: Node
var _rng := RandomNumberGenerator.new()
var _said: Array[String] = []
var _yours: Node3D
var _cars := 0
var _passers_by: Array[Node3D] = []
var _out_there := {}  # "wild", "water" -> a spot of that kind


func run(t: Node) -> void:
	_t = t
	_rng.seed = 7
	GameState.subtitle.connect(_hear)
	GameState.notice.connect(_read)
	await _world()
	var kinds := Content.kinds("events")
	_send_them_off(true)
	for id: String in kinds:
		await _every_end(kinds[id])
	await _whose_doing()
	await _no_more_shots()
	_send_them_off(false)
	await _no_sign_of_it_first()
	await _each_in_its_place()
	await _the_boat_waits()
	await _whose_street_it_is()
	await _over_the_days()
	await _somebody_you_know()
	await _word_from_them()
	await _the_shop()
	await _the_police()
	await _what_is_left_lying()
	await _in_the_middle()
	await _what_it_costs()
	GameState.subtitle.disconnect(_hear)
	GameState.notice.disconnect(_read)
	_t.quickly(false)


func _hear(_who: String, text: String) -> void:
	_said.append(text)


func _read(text: String) -> void:
	_said.append(text)


## A clear noon, with only what this is about awake, and no cars but those of a check.
func _world() -> void:
	_main = await _t.world()
	_player = _main.player
	_events = _main.systems["events"]
	_after = _main.systems["aftermath"]
	_main.day_night.set_time(12.0)
	_main.day_night.paused = true
	for car in _main.traffic.cars():
		_main.traffic.retire(car)
	_main.traffic._respawn_timer = INF
	for system: String in ["events", "aftermath", "reactions"]:
		_main.systems[system].process_mode = Node.PROCESS_MODE_INHERIT
	_t.quickly()


## Nobody in the street who only happens to come by, or everybody again.
func _send_them_off(off: bool) -> void:
	for one: Node3D in _main.npc_root.get_children():
		if one.role == &"pedestrian":
			one.process_mode = Node.PROCESS_MODE_DISABLED if off else Node.PROCESS_MODE_INHERIT
			one.position.z += -900.0 if off else 900.0


## As if nothing had been.
func _fresh() -> void:
	if _player.vehicle:
		_player.exit_vehicle()
	_player.get_up()
	if is_instance_valid(_yours):
		_yours.queue_free()
	_yours = null
	_main.systems["emergency"].process_mode = Node.PROCESS_MODE_DISABLED
	for trip: RefCounted in _main.systems["emergency"].trips:
		_main.traffic.retire(trip.car)
		for who: Variant in trip.crew:
			if is_instance_valid(who):
				who.queue_free()
	_main.systems["emergency"].trips.clear()
	for car: Node in _main.dynamic_root.get_children():
		if String(car.get("key")).begins_with("taken:"):
			car.queue_free()
	for car: Node3D in _main.traffic.cars():
		_main.traffic.retire(car)
	for cop: Node in _main.get_tree().get_nodes_in_group("police"):
		cop.queue_free()
	_events.restore({})
	for one: Node in _events.get_children():
		if one.is_in_group("npc"):
			one.queue_free()  # (of the story before, on their way: one of them may still have a gun)
	for boat: Variant in _main.systems["sea_traffic"].boats:
		if is_instance_valid(boat):
			boat.queue_free()
	_main.systems["sea_traffic"].boats.clear()
	_events._next_in = INF
	_after.restore({})
	_main.systems["robbery"].past.clear()
	_main.systems["reactions"]._grudges.clear()
	_main.systems["reactions"]._films.clear()
	for one: Variant in _passers_by:
		if is_instance_valid(one):
			one.queue_free()
	_passers_by.clear()
	_main.systems["missions"].messages.clear()
	_main.wanted.clear()
	GameState.put_down()
	GameState.money = PURSE
	GameState.health = GameState.MAX_HEALTH
	_said.clear()


## You, on foot at a place.
func _stand(at: Vector3) -> void:
	if _player.vehicle:
		_player.exit_vehicle()
	_player.get_up()
	_player.velocity = Vector3.ZERO
	if not _main.world_gen.in_city(at.x, at.z):
		at.y = Ground.ground(_main, at)
	_player.global_position = Vector3(at.x, at.y + 0.05, at.z)


## You there, in your boat if you are in one.
func _be(at: Vector3) -> void:
	if not _afloat():
		_stand(at)
		return
	_yours.speed = 0.0
	_yours.global_position = Vector3(at.x, _main.water.level, at.z)


func _afloat() -> bool:
	return _yours != null and is_instance_valid(_yours) and _player.vehicle == _yours and _yours.def.get("water", false)


## Until `what` is so, or so many seconds of the game have gone by; `meanwhile` as it goes. True: it
## came to be so.
func _until(what: Callable, seconds: float, meanwhile := Callable()) -> bool:
	for n in ceili(seconds * 20.0):
		if what.call():
			return true
		if meanwhile.is_valid():
			meanwhile.call()
		GameState.health = GameState.MAX_HEALTH
		await _t.frames(3)
	return what.call()


# --- Every kind, to every end ----------------------------------------------------------------

func _every_end(what: Dictionary) -> void:
	var kind := String(what["id"]).split(".")[1]
	var plays: Dictionary = PLAY.get(kind, {})
	var never: Array = what["ends"].keys().filter(func(how: String) -> bool: return not plays.has(how))
	_t.check(never.is_empty(), "%s: every end it can have is played here (not %s)" % [kind, never])
	for how: String in plays:
		var wrong := await _play(what, kind, how, plays[how])
		_t.check(wrong == "", "%s, %s%s" % [kind, how, "" if wrong == "" else ": " + wrong])


## What is wrong with it ("": nothing).
func _play(what: Dictionary, kind: String, how: String, steps: Array) -> String:
	_fresh()
	await _t.frames(3)
	if not await _begin(what):
		return "it does not begin (%d stars, %s)" % [_main.wanted.stars, _events.stage]
	var end: Dictionary = what["ends"][how]
	var hat := false
	for step: Array in steps:
		if _events.now_on.is_empty():
			return "over (%s) before '%s'" % [_events.ended, " ".join(step)]
		if step[0] == "purse":
			GameState.money = int(step[1])
			continue
		hat = hat or (step[0] == "pick" and kind == "busker")
		var on := [_events.stage]
		if step[0] in ["bold", "timid", "down"]:
			_do(step)
			continue
		var moved := await _until(func() -> bool: return _events.now_on.is_empty() or _events.stage != on[0], 60.0 if step[0] != "police" else 145.0, _do.bind(step))
		if not moved:
			return "nothing comes of '%s' at '%s'%s" % [" ".join(step), _events.stage, _who_came() if step[0] == "police" else ""]
		if step[0] == "crowd" and _events.ended != how:
			return "ends as '%s'; %s" % [_events.ended, _crowd_was]
	if not await _until(func() -> bool: return _events.now_on.is_empty(), 4.0):
		return "goes on at '%s'" % _events.stage
	if _events.ended != how:
		return "ends as '%s'" % _events.ended
	return _what_you_have_of_it(kind, end, how, hat)


var _crowd_was := ""

func _who_came() -> String:
	var said := "; still to be rung %s" % [_events._to_call]
	for trip: RefCounted in _main.systems["emergency"].trips:
		said += "; %s %s for %.0f s, %.0f m off" % [trip.kind, trip.stage, trip.time, _flat(trip.car.global_position, trip.place)]
	return said


## What it says it leaves you with, and what you see of that.
func _what_you_have_of_it(kind: String, end: Dictionary, how: String, hat: bool) -> String:
	for said: String in ["say", "note"]:
		if end.has(said) and not _heard("event_%s_%s" % [kind, end[said]]) and not (said == "say" and _too_far(kind, how)):
			return "nobody says '%s'" % end[said]
	var broke: bool = PLAY[kind][how][0][0] == "purse"
	var should := (10 if broke else PURSE) + int(end.get("money", 0)) + (18 if hat else 0)
	if GameState.money != should:
		return "you have %d, not %d" % [GameState.money, should]
	if GameState.carrying != "":
		return "you still carry %s" % GameState.carrying
	if _signs().any(func(one: Dictionary) -> bool: return true) or not _player.get_tree().get_nodes_in_group("objective").is_empty():
		return "it is still on the map"
	return ""


## Said to nobody: you were too far off to hear.
func _too_far(_kind: String, _how: String) -> bool:
	return _events.where.distance_to(_main.wanted.player_position()) > _events.NOTICE - 5.0


func _heard(key: String) -> bool:
	var n := 1
	while Content.strings["en"].has(key if n == 1 else "%s_%d" % [key, n]):
		if Content.t(key if n == 1 else "%s_%d" % [key, n]) in _said:
			return true
		n += 1
	return false


func _signs() -> Array:
	return _main.minimap.signs().filter(func(one: Dictionary) -> bool: return String(one["sign"]).begins_with("event_"))


## It is set up, and you come by.
func _begin(what: Dictionary) -> bool:
	match String(what["place"]):
		"knock":
			return await _run_into_one()
		"till":
			var counter: Dictionary = _main.shop_counters[0]
			_stand((counter["door"] as Transform3D).origin + (counter["door"] as Transform3D).basis.z * -40.0)
			# (Who saw something happen there may still be out.)
			await _until(func() -> bool: return _events.places.may_be_robbed(counter), 60.0)
			if not _events.places.may_be_robbed(counter) or not _events.begin(what, _events.places.at_the_till(counter)):
				return false
			_stand((counter["door"] as Transform3D).origin)
		"ramp":
			var jumps: Node = _main.systems["stunt_jumps"]
			var id: String = jumps._ramps.keys()[0]
			_stand(jumps.ramp(id).global_transform * Vector3(0, 0, 30))
			await _t.frames(3)
			jumps.flown.emit(id, 20.0, true)
			await _until(func() -> bool: return not _events.now_on.is_empty(), 1.0)
		"wild", "water":
			var spot := await _spot_out_there(what)
			if spot.is_empty():
				return false
			if what["place"] == "water":
				_yours = _main.spawn_vehicle("base.speedboat", spot["at"] + Vector3(0, 0, 20), 0.0, "test:events:boat")
				_player.enter_vehicle(_yours)
			_be(spot["at"] + Vector3(0, 0, 20))
			if not _events.begin(what, spot):
				return false
		_:
			_stand(PAVEMENT + Vector3(0, 0, 34))
			if not _events.begin(what, {"at": PAVEMENT, "yaw": PI * 0.5, "gang": Content.kinds("gangs").keys()[0]} if what.get("turf", false) else {"at": PAVEMENT, "yaw": PI * 0.5}):
				return false
			await _t.frames(20)
			if _events.stage != "set":
				return false
			_stand(PAVEMENT + Vector3(0, 0, 13))
	return await _until(func() -> bool: return _events.stage != "set", 4.0)


## Where the game itself finds one out of town, looked for from one place after the other ({}: nowhere).
func _spot_out_there(what: Dictionary) -> Dictionary:
	var place: String = what["place"]
	if not _out_there.has(place):
		_out_there[place] = {}
		var from: Array[Vector3] = []
		if place == "wild":
			for edge: Dictionary in _main.world_gen.roads.edges:
				var points: PackedVector3Array = edge["points"]
				for n: float in [0.3, 0.5, 0.7]:
					from.append(points[int(points.size() * n)] + Vector3(30, 0, 30))
		else:
			for n in 30:
				from.append(Vector3(180.0 + (n % 10) * 25.0, 0.0, 20.0 + (n / 10) * 60.0))
		for here in from:
			_stand(here)
			if not _events.places.could(what):
				continue
			for n in 10:
				var spot: Dictionary = _events.places.find(what)
				if not spot.is_empty():
					_out_there[place] = spot
					_main.terrain.build_near_now(spot["at"])
					await _t.frames(3)
					return spot
	return _out_there[place]


## Your car into the back of theirs, no harder than a dent.
func _run_into_one() -> bool:
	var lanes: RefCounted = _main.lanes
	var lane: int = lanes.nearest_lane(PAVEMENT)
	var at: Vector3 = lanes.point_at(lane, lanes.along(lane, PAVEMENT))
	var theirs: Node3D = TrafficCar.new()
	theirs.setup(_main.traffic, "base.sedan", Content.vehicles["base.sedan"], lane, lanes.next_point(lane, at), at, 9.0)
	theirs.driver["fighter"] = false
	_main.traffic.add_child(theirs)
	_yours = _a_car(at - theirs.global_basis.z * -7.0, theirs.rotation.y)
	_player.enter_vehicle(_yours)
	await _t.frames(6)
	theirs.knocked(2.0, theirs.global_transform * Vector3(0.0, 0.6, 2.0), -theirs.global_basis.z, _yours)
	return await _until(func() -> bool: return not _events.now_on.is_empty() and _events.stage != "set", 4.0)


func _a_car(at: Vector3, yaw: float) -> Node3D:
	_cars += 1
	return _main.spawn_vehicle("base.hatchback", at + Vector3.UP * 0.1, yaw, "test:events:%d" % _cars)


# --- What you do -----------------------------------------------------------------------------

func _do(step: Array) -> void:
	if _events.now_on.is_empty():
		return
	var name_of: String = step[1] if step.size() > 1 and step[1] is String else ""
	var who: Node3D = _events.one_of(name_of)
	match String(step[0]):
		"chase":
			_stand(_events.where_is(name_of) + Vector3(0.4, 0.0, 0.4))
		"by":
			if name_of == "clerk":
				_stand(_events.where)
			elif who and (_player.vehicle or _flat(who.global_position, _player.global_position) > 2.2):
				_stand(who.global_position + Vector3(0.0, 0.0, 1.6))
		"between":
			if who:
				_stand(who.global_position + Vector3(0.0, 0.0, 0.9))
		"away":
			var off: Vector3 = PAVEMENT + Vector3(0, 0, float(step[1])) if _events.shop() == "" and _events.now_on["place"] != "wild" else _events.where + Vector3(0, 0, float(step[1]))
			_stand(off)
		"late":
			_be(_events.where + Vector3(0, 0, 13.0))
			_events.in_stage += 1000.0
		"hit":
			_stand(_events.where_is(name_of) + Vector3(0.0, 0.0, 1.4))
			who.take_hit(4.0, _player)
		"down":
			who.struck_by_shot(&"torso", 500.0, null, who.global_position)
		"police":
			_main.systems["emergency"].process_mode = Node.PROCESS_MODE_INHERIT
			_stand(_events.where + _out_of_the_door() * 14.0)
			_keep_down(who)
		"cop":
			if _main.get_tree().get_nodes_in_group("police").is_empty():
				_main.spawn_cop_at(who.global_position + Vector3(0, 0, 5))
		"with":
			_stand(who.global_position + Vector3(-1.4, 0.0, 0.0))
		"alongside":
			_be(_events.cars[0].global_position + _events.cars[0].global_basis.x * 6.0)
		"flew", "fell":
			var jumps: Node = _main.systems["stunt_jumps"]
			jumps.flown.emit(jumps._ramps.keys()[0], 20.0, step[0] == "flew")
		"take":
			if _afloat():
				_player.exit_vehicle()
				_events.cars[0].got_in(_player)
			elif _player.vehicle == _events.cars[0]:
				return
			elif is_instance_valid(_events.cars[0]) and not _events.cars[0].is_queued_for_deletion():
				_stand(_events.cars[0].door().origin)
				_events.cars[0].got_in(_player)
		"pull_up":
			if _yours == null:
				var theirs: Node3D = _events.cars[0]
				_yours = _a_car(theirs.global_position + theirs.global_basis.z * 7.5, theirs.rotation.y)
				_player.enter_vehicle(_yours)
			_yours.speed = 0.0
		"race":
			_yours.global_position = _events.goal + Vector3.UP * 0.1
		"lose":
			if is_instance_valid(_events.cars[1]):
				_events.cars[1].global_position = _events.goal
		"pick":
			var lies: Variant = _events._things[0]["node"]
			if is_instance_valid(lies):
				_stand(lies.global_position)
				lies.interact(_player)
		"there":
			if name_of != "you":
				who.global_position = _events.goal
			_stand(_events.goal + Vector3(1, 0, 0))
		"crowd":
			_people_come_by()
		"bold", "timid":
			who.fighter = step[0] == "bold"


func _out_of_the_door() -> Vector3:
	var out: Array = _events._spot["out"]
	return ((out[1] - out[0]) * Vector3(1, 0, 1)).normalized()


## Knocked out by nobody, and not so badly that it is one for the ambulance: he would come round.
func _keep_down(who: Node3D) -> void:
	if who and not who.state in ["down", "thrown"] and not who.has_meta(&"led_away"):
		who.health = 1.0
		who.take_hit(5.0, null)
		who.hurt_badly = false


## Somebody walks past, now and then.
func _people_come_by() -> void:
	var who: Node3D = _events.one_of("busker")
	_stand(who.global_position + Vector3(-3.0, 0, 0))
	var states := {}
	for one: Variant in _passers_by:
		var said := "gone"
		if is_instance_valid(one):
			said = "%s%s%s" % [one.state, "" if _events.Scenarios.idle(one) else "!", " near" if _flat(one.global_position, who.global_position) < 8.0 else ""]
		states[said] = states.get(said, 0) + 1
	_crowd_was = "%d watch, of those who came by %s" % [_events.watchers(who).size(), states]
	if Nearby.around(&"npc", who.global_position, 8.0).filter(func(one: Node3D) -> bool: return one.state == "walk" and _flat(one.global_position, who.global_position) < 8.0).size() < 4 and _passers_by.size() < 40:
		var one: Node3D = Strangers.make(_main, _main.npc_root, _rng, who.global_position + Vector3(0, 0, 4.5 + _rng.randf() * 3.0), &"pedestrian", {})
		one.backup = false  # (somebody who lives here: whoever is sent for has no time to stop)
		_passers_by.append(one)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# --- When ------------------------------------------------------------------------------------

## No dot before you could have noticed it: round the corner there is none, in front of you
## there is.
func _no_sign_of_it_first() -> void:
	var early: Array[String] = []
	var none: Array[String] = []
	var kinds := Content.kinds("events")
	for id: String in kinds:
		var what: Dictionary = kinds[id]
		if not what.has("mark") or what["place"] in ["till", "ramp", "water"]:
			continue
		_fresh()
		_stand(PAVEMENT + Vector3(0, 0, 60))
		await _t.frames(3)  # (what stood there is gone only then)
		# (Beside the lamp post there and not behind it.)
		if not _events.begin(what, {"at": PAVEMENT + Vector3(0, 0, 2.5), "yaw": PI * 0.5}):
			none.append(id + ": no room")
			continue
		await _t.frames(40)
		if not _signs().is_empty():
			early.append(id)
		for aside: float in [0.0, 1.3, -0.9]:  # (a lamp post may be in the way)
			_stand(PAVEMENT + Vector3(aside, 0, 28))
			if await _until(func() -> bool: return not _signs().is_empty(), 1.0):
				break
		if _signs().size() != 1:
			none.append("%s: %s, %.0f m, %s" % [id, _events.noticed, _flat(_events.where_is(what.get("about", "")), _player.global_position), _in_the_way(_events.where_is(what.get("about", "")))])
	_t.check(early.is_empty(), "nothing on the map of what you could not have noticed (%s)" % [early])
	_t.check(none.is_empty(), "and a dot on it once you could have (none for %s)" % [none])
	_fresh()
	_events._next_in = 0.0
	_main.wanted.stars = 1
	await _t.frames(60)
	_t.check(_events.now_on.is_empty(), "nothing of the kind while the police are after you")
	_main.wanted.stars = 0


## Nobody is lost in the middle of the city, nor adrift on its streets.
func _each_in_its_place() -> void:
	_fresh()
	var kinds := Content.kinds("events")
	var hiker: Dictionary = kinds["base.lost_hiker"]
	var adrift: Dictionary = kinds["base.adrift"]
	var could := func(ids: Array) -> Array: return ids.filter(func(id: String) -> bool: return _events.that_fit().any(func(what: Dictionary) -> bool: return what["id"] == id))
	var some := ["base.lost_hiker", "base.adrift", "base.busker", "base.lost_wallet"]
	_main.day_night.time_of_day = 16.0
	_stand(PAVEMENT)
	await _t.frames(3)
	_t.check(could.call(some) == ["base.busker", "base.lost_wallet"], "in the street there is what belongs there (%s)" % [could.call(some)])
	var wild := await _spot_out_there(hiker)
	_t.check(not wild.is_empty(), "somewhere in the country to be lost in")
	if not wild.is_empty():
		_stand(wild["at"])
		await _t.frames(3)
		_t.check(could.call(some).has("base.lost_hiker") and not could.call(some).has("base.busker"), "out there somebody who is lost, and nobody who plays for money (%s)" % [could.call(some)])
		var road: Vector3 = _events.places.to_the_road(wild["at"])
		_t.check(_flat(road, wild["at"]) > 25.0 and _flat(road, wild["at"]) < 200.0, "with a road %.0f m off" % _flat(road, wild["at"]))
	var sea := await _spot_out_there(adrift)
	_t.check(not sea.is_empty(), "somewhere on the water to be adrift on")
	if not sea.is_empty() and await _begin(adrift):
		var boat: Node3D = _events.cars[0]
		_t.check(boat.pilot != null and _flat(boat.global_position, sea["at"]) < 5.0 and _main.water.over_ground(boat.global_position.x, boat.global_position.z) > 2.0, "a boat lies there with somebody in it")
		var tank: float = _yours.fuel
		await _until(func() -> bool: return _events.now_on.is_empty(), 12.0, _do.bind(["alongside"]))
		_t.check(is_equal_approx(_yours.fuel, tank - 8.0), "what they got came out of your tank (%.1f, then %.1f)" % [tank, _yours.fuel])
	_fresh()
	_main.day_night.time_of_day = 12.0


## You go ashore and look the other way, and take a car there: they still lie where they lay, and
## nobody says you took anything. Once it is over the sea has the boat back.
func _the_boat_waits() -> void:
	_fresh()
	_main.day_night.time_of_day = 16.0
	var sea: Node = _main.systems["sea_traffic"]
	var begun := await _begin(Content.kinds("events")["base.adrift"])
	var ashore := _inland_of(_events.where) if begun else Vector3.INF
	_t.check(begun and ashore != Vector3.INF, "somebody is adrift, and there is a place inland of them")
	if begun and ashore != Vector3.INF:
		var boat: Variant = _events.cars[0]
		var lay: Vector3 = boat.global_position
		var camera := Camera3D.new()
		_main.add_child(camera)
		camera.make_current()
		var off := _flat(ashore, lay)
		_player.exit_vehicle()
		_yours.queue_free()
		_main.terrain.build_near_now(ashore)
		_stand(ashore)
		camera.global_position = ashore + Vector3.UP * 2.0
		camera.look_at(camera.global_position + (ashore - lay) * Vector3(1, 0, 1))
		sea.process_mode = Node.PROCESS_MODE_INHERIT
		var gone := await _until(func() -> bool: return not is_instance_valid(boat) or boat.is_queued_for_deletion(), 3.0)
		_yours = _a_car(ashore, 0.0)
		_player.enter_vehicle(_yours)
		var over := await _until(func() -> bool: return _events.now_on.is_empty(), 3.0)
		_t.check(not gone and not over and not _heard("event_adrift_stolen"), "from %.0f m inland, in a car of yours, they are still adrift (gone %s, over %s)" % [off, gone, over])
		if not over:
			_events._end("coastguard")
		_t.check(await _until(func() -> bool: return not is_instance_valid(boat) or boat.is_queued_for_deletion(), 3.0), "and once that is over nobody keeps a boat nobody sees")
		sea.process_mode = Node.PROCESS_MODE_DISABLED
		_main.camera_rig._camera.make_current()
		camera.queue_free()
	_fresh()
	_main.day_night.time_of_day = 12.0


## Dry land that is not by the sea any more, as near to `at` as there is.
func _inland_of(at: Vector3) -> Vector3:
	var gen: Object = _main.world_gen
	for far in range(110, 250, 10):
		for n in 32:
			var way := Vector2.from_angle(TAU * n / 32.0) * far
			var here := Vector3(at.x + way.x, 0.0, at.z + way.y)
			here.y = gen.height(here.x, here.z)
			if here.y > gen.sea_level + 0.5 and not _main.systems["sea_traffic"].by_the_sea(here):
				return here
	return Vector3.INF


## What you did about the collectors, whoever's street it is knows, and so does the shop.
func _whose_street_it_is() -> void:
	var what: Dictionary = Content.kinds("events")["base.shakedown"]
	var gangs: Node = _main.systems["gangs"]
	var gang: String = Content.kinds("gangs").keys()[0]
	for how: String in ["paid", "driven_off", "joined"]:
		gangs.standing.clear()
		var was: float = gangs.of_you(gang)
		var wrong := await _play(what, "shakedown", how, PLAY["shakedown"][how])
		var by: float = gangs.of_you(gang) - was
		_t.check(wrong == "" and (by < 0.0 if how == "driven_off" else by > 0.0), "%s: they think %s of you (%+.0f) %s" % [how, "less" if by < 0.0 else "more", by, wrong])
	gangs.standing.clear()


func _in_the_way(at: Vector3) -> String:
	var query := PhysicsRayQueryParameters3D.create(_player.global_position + Vector3.UP * 1.5, at + Vector3.UP * 2.7, 1)
	query.exclude = [_player.get_rid()]
	var hit: Dictionary = _main.get_world_3d().direct_space_state.intersect_ray(query)
	return "" if hit.is_empty() else "%s at %s" % [hit["collider"].get_path(), hit["position"]]


## Four days of the game in the streets, played by the clock alone: you walk about and look at
## all of it, and leave it be.
func _over_the_days() -> void:
	_fresh()
	_events.process_mode = Node.PROCESS_MODE_DISABLED
	_events._last.clear()
	_events._next_in = _events.FIRST_AFTER
	_main.systems["scenarios"].process_mode = Node.PROCESS_MODE_DISABLED
	var kinds := Content.kinds("events")
	var began: Array = []  # [seconds, id]
	var on := 0.0
	var wrong: Array[String] = []
	var seconds := 4 * 1440
	var was: Dictionary = {}
	for n in seconds * 4:
		if n % 40 == 0:
			_main.day_night.time_of_day = fposmod(8.0 + n / 4.0 / 60.0, 24.0)
			_stand(PAVEMENT + Vector3(0, 0, 45.0 + 45.0 * sin(n / 900.0)))
			GameState.money = PURSE
			GameState.put_down()
			_after.known.clear()
			await _t.frames(1)
		_events._tick = 0.0
		if not _events._to_make.is_empty():
			_events._next_one()
			continue
		_events._process(0.25)
		var now_on: Dictionary = _events.now_on
		if now_on.is_empty():
			was = now_on
			continue
		on += 0.25
		if was.is_empty():
			var id: String = now_on["id"]
			if not _main.systems["scenarios"].fits_now(now_on):
				wrong.append("%s at %.1f" % [id, _main.day_night.time_of_day])
			began.append([n / 4.0, id])
		was = now_on
		_events.in_stage += 0.25  # (a little faster than they would: nobody helps)
	var twice := 0
	var too_soon := 0
	var least := INF
	for i in range(1, began.size()):
		twice += int(began[i][1] == began[i - 1][1])
		least = minf(least, began[i][0] - began[i - 1][0])
		for j in i:
			too_soon += int(began[i][1] == began[j][1] and began[i][0] - began[j][0] < _events.SAME_AGAIN)
	var seen := {}
	for one: Array in began:
		seen[one[1]] = seen.get(one[1], 0) + 1
	print("EVENTS in four days of the game: %d, one on for %.0f%% of the time, the least from one to the next %.0f s: %s" % [began.size(), on * 100.0 / seconds, least, seen])
	_t.check(began.size() >= 12 and began.size() <= 60, "things happen now and then: %d in four days of the game" % began.size())
	_t.check(on < seconds * 0.4, "and for most of the time nothing does (%.0f%%)" % (on * 100.0 / seconds))
	_t.check(twice == 0 and too_soon == 0, "never the same one twice running, nor again within a day (%d, %d)" % [twice, too_soon])
	_t.check(wrong.is_empty(), "each at its hours (%s)" % [wrong])
	_t.check(seen.size() >= 6, "of %d kinds" % seen.size())
	_main.day_night.time_of_day = 12.0
	_fresh()
	_events.process_mode = Node.PROCESS_MODE_INHERIT
	_t.check(_in_a_storm_and_after(), "in a storm that shuts the city nothing begins, nor for a jump off a ramp, and when it is over it does again")
	_fresh()


## (Nobody has the time to go home meanwhile: it is the weather alone that keeps them.)
func _in_a_storm_and_after() -> bool:
	var began := {}
	_events._last.clear()
	_stand(PAVEMENT + Vector3(0, 0, 45.0))
	for sky: String in ["tropical_storm", "clear"]:
		_main.weather.at_once(sky)
		for n in 40:
			_events._tick = 0.0
			_events._next_in = 0.0
			if _events.now_on.is_empty() and _events._to_make.is_empty():
				_events._process(0.25)
		if sky == "tropical_storm":
			var jumps: Node = _main.systems["stunt_jumps"]
			jumps.flown.emit(jumps._ramps.keys()[0], 20.0, true)
		began[sky] = not _events.now_on.is_empty() or not _events._to_make.is_empty()
	return not began["tropical_storm"] and began["clear"]


# --- Whose doing it is -------------------------------------------------------------------------

## Whoever a story asks after is run down: by you, and you are blamed for it; by somebody else, and
## it is over without a word against you.
func _whose_doing() -> void:
	var blamed: Array[String] = []
	var spared: Array[String] = []
	var wrong: Array[String] = []
	var kinds := Content.kinds("events")
	for id: String in kinds:
		for yours: bool in [true, false]:
			_fresh()
			await _t.frames(3)
			if not await _begin(kinds[id]):
				wrong.append("%s does not begin" % id)
				continue
			var asked: Array = kinds[id]["stages"][_events.stage].get("next", []).filter(func(rule: Dictionary) -> bool: return rule["if"] is String and rule["if"] == "hurt")
			if asked.is_empty():
				break
			var who: Node3D = _events.one_of(asked[0]["who"]) if asked[0].has("who") else _events.of_the("decent")[0]
			var one_more: Node3D = Strangers.make(_main, _main.npc_root, _rng, PAVEMENT + Vector3(0, 0, 40), &"pedestrian", {})
			_passers_by.append(one_more)
			who.struck(Vector3(0.0, 0.0, 6.0), _player if yours else one_more)
			await _until(func() -> bool: return _events.now_on.is_empty(), 4.0)
			var held: bool = not _after.known.is_empty() or not _after.shops.is_empty()
			if yours and _events.ended == asked[0]["to"]:
				blamed.append(id)
			elif not yours and _events.now_on.is_empty() and _events.ended != asked[0]["to"] and not held:
				spared.append(id)
			else:
				wrong.append("%s, %s: '%s' %s" % [id, "by you" if yours else "by another", _events.ended, _after.shops])
	_t.check(wrong.is_empty() and blamed.size() >= 12 and blamed == spared, "whoever is run down, you are blamed when it was you and not when it was not (%d stories) %s" % [blamed.size(), wrong])


## The one with the gun is after you when a robbery is over: he runs, and does not shoot on.
func _no_more_shots() -> void:
	_fresh()
	var begun := await _begin(Content.kinds("events")["base.robbery"])
	var robber: Node3D = _events.one_of("robber") if begun else null
	if robber == null:
		_t.check(false, "a robbery, for one who shoots")
		return
	robber.confront(_player)
	var fought: bool = robber.state == "fight"
	_events._end("worse")
	_t.check(fought and robber.state == "flee", "whoever was shooting at you stops when it is over (%s)" % robber.state)
	_fresh()


# --- Afterwards ------------------------------------------------------------------------------

func _days_later(days: float) -> void:
	_main.day_night.day += int(days)


func _somebody_you_know() -> void:
	var what: Dictionary = Content.kinds("events")["base.snatched_bag"]
	for glad: bool in [true, false]:
		var how := "given_back" if glad else "kept"
		await _play(what, "snatched_bag", how, PLAY["snatched_bag"][how])
		var looks := String(_after.known[0]["look"]["shirt"]) if not _after.known.is_empty() else ""
		_days_later(1.0)
		_said.clear()
		_stand(PAVEMENT + Vector3(0, 0, 34))
		var again: Dictionary = _after.somebody_you_know()
		_t.check(not again.is_empty(), "a day later whoever's bag it was is about there again")
		if again.is_empty():
			return
		_events.begin(again, {"at": PAVEMENT, "yaw": PI * 0.5})
		var them: Node3D = _events.one_of("them")
		_t.check(String(them._body.shirt) == looks and _signs().is_empty(), "looking as they did, and with no dot")
		await _t.frames(20)
		_stand(PAVEMENT + Vector3(0, 0, 4))
		var knew := await _until(func() -> bool: return _heard("event_snatched_bag_" + ("again" if glad else "you")), 5.0)
		_t.check(knew, "and knows you: %s" % ["glad to see you" if glad else "not glad at all"])
		_t.check(glad or them.state == "flee", "%s" % ["they stay for a word" if glad else "they are off"])


func _word_from_them() -> void:
	var what: Dictionary = Content.kinds("events")["base.broken_down"]
	await _play(what, "broken_down", "runs", PLAY["broken_down"]["runs"])
	var missions: Node = _main.systems["missions"]
	await _until(func() -> bool: return not missions.messages.is_empty(), 3.0)
	_t.check(missions.messages.is_empty() and GameState.money == PURSE, "you lent a hand, and that was all, so far")
	_days_later(4.0)
	await _until(func() -> bool: return not missions.messages.is_empty(), 5.0)
	_t.check(missions.messages.size() == 1 and GameState.money == PURSE + 60, "days later there is word on your phone, and something with it (%d, %+d)" % [missions.messages.size(), GameState.money - PURSE])
	if not missions.messages.is_empty():
		_t.check(Content.t("message_from", [Content.t("event_driver")]) in _said and Content.words(missions.messages[0]["text"]) != "", "from the driver (%s)" % Content.words(missions.messages[0]["text"]))


func _the_shop() -> void:
	var what: Dictionary = Content.kinds("events")["base.till_robbery"]
	var shop: String = _main.shop_counters[0]["shop"]
	var till: Node3D = _main._find_by_key("shop:" + shop)
	_fresh()
	var product: Dictionary = Content.items[till._current_product()]
	var full: int = till._price_of(product)
	await _play(what, "till_robbery", "given_back", PLAY["till_robbery"]["given_back"])
	_t.check(till._price_of(product) < full, "the shop you saved asks less of you (%d, not %d)" % [till._price_of(product), full])
	_days_later(6.0)
	await _t.frames(80)
	_t.check(till._price_of(product) == full, "for some days")
	await _play(what, "till_robbery", "robbed", PLAY["till_robbery"]["robbed"])
	var shut := await _until(func() -> bool: return not till.visible, 5.0)
	_t.check(shut and not _main._clerks.has(shop) and _main._doors[shop].visible, "the one that was robbed is shut at noon")
	var kept: Dictionary = _after.save()
	_after.restore({})
	_after.restore(JSON.parse_string(JSON.stringify(kept)))
	_t.check(not till.visible, "and after a save as well")
	_days_later(2.0)
	var open := await _until(func() -> bool: return till.visible and _main._clerks.has(shop), 5.0)
	_t.check(open, "and open again two days later")
	await _play(what, "till_robbery", "kept", PLAY["till_robbery"]["kept"])
	_t.check(_main.systems["robbery"].past.has(shop), "keep what was in the till, and they do not serve you there")
	_main.systems["robbery"].past.clear()


func _the_police() -> void:
	_fresh()
	_after.owed = 1
	for told: bool in [false, true]:
		_main.wanted.alarmed("damage", _player.global_position)
		_t.check((_main.wanted.heat > 0.0) == told, "%s" % ["and only once" if told else "you did the police a good turn: something small is let go"])
	_main.wanted.clear()


## Somebody's bag, put down and the story over: it is not gone before your eyes.
func _what_is_left_lying() -> void:
	var camera := Camera3D.new()
	_main.add_child(camera)
	camera.make_current()
	for one: Array in [[25.0, true, true], [25.0, false, false], [45.0, true, false]]:  # [how far off, looked at, stays]
		_fresh()
		var begun := await _begin(Content.kinds("events")["base.snatched_bag"])
		var bag: Node3D = _main.spawn_item("base.handbag", PAVEMENT + Vector3(0, 0, 1), "test:events:bag", 0.0)
		camera.global_position = bag.global_position + Vector3(0, 2.0, one[0])
		camera.look_at(bag.global_position if one[1] else camera.global_position + Vector3(0, 0, 10.0))
		_events._end("gone")
		var gone := await _until(func() -> bool: return not is_instance_valid(bag) or bag.is_queued_for_deletion(), 3.0)
		_t.check(begun and gone != one[2], "what lies there %s, %s from %.0f m" % ["stays" if one[2] else "is gone", "looked at" if one[1] else "with your back to it", one[0]])
	_main.camera_rig._camera.make_current()
	camera.queue_free()
	_fresh()


# --- Kept ------------------------------------------------------------------------------------

## A save in the middle of any of them loads: nothing of it is left, in your hands or in the street.
func _in_the_middle() -> void:
	var kinds := Content.kinds("events")
	var left: Array[String] = []
	for id: String in kinds:
		_fresh()
		await _t.frames(3)
		var before := _people()
		if not await _begin(kinds[id]):
			left.append(id + " (not begun)")
			continue
		if id == "base.snatched_bag":
			await _until(func() -> bool: return _events.stage != "chase", 5.0, _do.bind(["chase", "thief"]))
			if GameState.carrying != "base.handbag":
				left.append(id + " (no bag)")
		var text := JSON.stringify(_main.build_save_data())
		_main.apply(JSON.parse_string(text))
		await _t.frames(5)
		if not _events.now_on.is_empty() or GameState.carrying != "" or _events.people.size() > 0 or _signs().size() > 0 or _people() > before:
			left.append("%s (%s, %d people more)" % [id, GameState.carrying, _people() - before])
		if _events._last_one != id:
			left.append(id + " (forgotten)")
	_t.check(left.is_empty(), "a game saved in the middle of any of them loads, and nothing of it is left (%s)" % [left])


func _people() -> int:
	return _events.get_children().filter(func(one: Node) -> bool: return one.is_in_group("npc") and not one.is_queued_for_deletion()).size()


# --- What it costs ---------------------------------------------------------------------------

## Beside each other, in one run, and by the piece of script the browser is timed with
## (tests/pace.gd): how fast the machine is does not come into it. The limit is 0.2 ms a picture on
## the phone of tests/web_pace.py, which takes some PHONE_YARD ms for that piece.
const PHONE_YARD := 47.0
const MAY_TAKE := 0.2

func _what_it_costs() -> void:
	_fresh()
	await _t.frames(5)
	var walker: Node3D = Strangers.make(_main, _main.npc_root, _rng, PAVEMENT + Vector3(0, 0, 40), &"pedestrian", {})
	await _t.frames(5)
	var step := _took(func() -> void:
		walker._check_timer = 1.0
		walker._process(1.0 / 600.0))
	var idle := _took(func() -> void: _events._process(1.0 / 60.0))
	_t.check(idle < step * 0.25, "nothing on costs next to nothing (%.2f us, somebody walking %.1f)" % [idle, step])
	var pace: Node = preload("res://tests/pace.gd").new()
	pace._yardstick()  # (makes what it runs over)
	var said := {}
	var most := 0.0
	var kinds := Content.kinds("events")
	for id: String in kinds:
		_fresh()
		await _t.frames(3)
		if not await _begin(kinds[id]):
			_t.check(false, "%s: begun, to see what it costs" % id)
			continue
		# (Each beside a yardstick of its own: a machine others are at swings to double and back.)
		var shares: Array[float] = []
		for n in 7:
			shares.append(_dearest_picture() / (pace._yardstick() * 1000.0))
		if _events.now_on.is_empty():
			_t.check(false, "%s: still on while it is timed" % id)
		shares.sort()
		said[id.get_slice(".", 1)] = "%.3f (%.3f-%.3f)" % [shares[3] * PHONE_YARD, shares[0] * PHONE_YARD, shares[-1] * PHONE_YARD]
		most = maxf(most, shares[3] * PHONE_YARD)
	pace.free()
	print("EVENTS the dearest picture of each, in ms on a phone, the median of seven (and from, to): %s" % said)
	_t.check(most < MAY_TAKE, "and one that is on no more than %.1f ms of any picture on a phone (%.3f)" % [MAY_TAKE, most])


## What the dearest picture takes of those between one look and the next (us): each by its place in
## that, the middle one of a hundred looks, so that one that is dear every time is not lost among the
## cheap ones, and a hiccup of the machine counts for nothing.
func _dearest_picture() -> float:
	var took: Array[PackedInt32Array] = []
	for k in int(_events.EVERY * 60.0):
		took.append(PackedInt32Array())
	for n in 100:
		_events._tick = 0.0
		_events.in_stage = -1000.0
		for k in took.size():
			var from := Time.get_ticks_usec()
			_events._process(1.0 / 60.0)
			took[k].append(Time.get_ticks_usec() - from)
	var most := 0.0
	for each in took:
		each.sort()
		most = maxf(most, (each[49] + each[50]) * 0.5)
	return most


static func _took(what: Callable) -> float:
	var from := Time.get_ticks_usec()
	for n in 600:
		what.call()
	return (Time.get_ticks_usec() - from) / 600.0
