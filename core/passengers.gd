extends Node
## People who wait where something stops: on a station's platform, at a bus stop. How many
## there are goes by the hour; they come to the spot, stand about, and when the doors open
## walk to the nearest one and are gone inside, while others get out and walk off to the
## town. Only ever where you are: a stop nobody is near has nobody at it.
##
## They are the same people as everywhere (core/person.gd), with this to do.

## Those of them who are about: the street's own people are fewer by as many (core/population.gd).
const OUT := &"passengers"
const PersonScript := preload("res://core/person.gd")
const Population := preload("res://core/population.gd")
const Screen := preload("res://core/screen.gd")

## How near you have to be for anyone to be out (m), and from where they are let go again.
const OUT_FROM := 105.0
const GONE_FROM := 135.0
const LOOK := 0.4
## A place you come near for the first time has all of its people at once, unless you are
## this near already (m); then they walk up from the end of their way.
const UNSEEN := 30.0
const POSES := ["stand", "phone", "stand", "read", "stand"]
## Getting on takes no more than this (s): who has not made it by then stays.
const BOARDS_FOR := 11.0
## Out in a hurry, there is one through a door this often (s).
const HURRY := 0.3
## Nobody new comes for so long after something called (s).
const QUIET_AFTER := 20.0

var world: Node
## Twelve numbers, one for each two hours: how many wait at a stop with a "share" of 1.
var hours: Array = []
var _stops: Dictionary = {}  # key -> {at, spots, way, share, who: {spot -> person}, here}
var _to_fill: Array[Dictionary] = []  # those of them where everybody should stand already
var _walking: Array[Node3D] = []  # got out, on their way off
## Those who get out in a hurry: [what of, its doors, how many are in there still, the next in (s)].
var _hurrying: Array[Array] = []
var _look := 0.0
var _now := 0.0
var _dice := RandomNumberGenerator.new()


func setup(p_world: Node, p_hours: Array) -> void:
	world = p_world
	hours = p_hours
	_dice.seed = randi()


## spots: where they stand, the best first, facing (-Z) where it will come from. way: from
## there to where they come from and go off to. share: how busy it is next to the others.
func add_stop(key: Variant, at: Vector3, spots: Array[Transform3D], way: Array[Vector3], share: float) -> void:
	_stops[key] = {"at": at, "spots": spots, "way": way, "share": share, "who": {}, "here": false, "skipped": false, "called": -INF}


## The clock was moved on: whoever was on their way to a stop has long been there.
func time_went_by() -> void:
	for stop: Dictionary in _stops.values():
		stop["here"] = false
		stop["skipped"] = true
		stop["called"] = -INF
		for spot: int in stop["who"]:
			var one: Variant = stop["who"][spot]
			if is_instance_valid(one) and one.state == "busy" and not one.job.get("way", []).is_empty():
				one.position = stop["spots"][spot].origin
				one.job["way"] = []


## Are there people out at a stop, as many as there are?
func is_here(key: Variant) -> bool:
	return _stops.has(key) and _stops[key]["here"]


func waiting(key: Variant) -> int:
	return _stops[key]["who"].size() if _stops.has(key) else 0


func _process(delta: float) -> void:
	if not _hurrying.is_empty():
		_hurry(delta)
	if not _to_fill.is_empty() and Screen.my_turn():
		_one_stands_there()
	_look -= delta
	if _look > 0.0 or _stops.is_empty():
		return
	_look = LOOK
	_now += LOOK
	var you: Vector3 = world.player.global_position
	for stop: Dictionary in _stops.values():
		var far: float = stop["at"].distance_to(you)
		if far > GONE_FROM:
			if not stop["who"].is_empty():
				_clear(stop)
		elif far < OUT_FROM:
			_keep(stop, far, you)
	_walking = _walking.filter(func(one: Variant) -> bool: return is_instance_valid(one))
	for one in _walking:
		if one.state == "walk" and one.global_position.distance_to(you) > 45.0 or one.global_position.distance_to(you) > GONE_FROM:
			one.queue_free()


func _clear(stop: Dictionary) -> void:
	for one: Variant in stop["who"].values():
		if is_instance_valid(one):
			one.queue_free()
	stop["who"].clear()
	stop["here"] = false


func _keep(stop: Dictionary, far: float, you: Vector3) -> void:
	var who: Dictionary = stop["who"]
	for spot: int in who.keys():
		if not is_instance_valid(who[spot]):
			who.erase(spot)
		elif who[spot].state != "busy":  # (scared off, or hurt: not waiting any more)
			_walking.append(who[spot])
			who.erase(spot)
	var at_once: bool = not stop["here"] and (far > UNSEEN or stop["skipped"])
	stop["here"] = true
	stop["skipped"] = false
	if at_once:
		_to_fill.append(stop)
	if not _to_fill.is_empty() or not _wants_more(stop):
		return
	# (Up the way they would leave by, from as much of it as is out of your sight.)
	var way: Array[Vector3] = []
	way.assign(stop["way"])
	if way.is_empty() or way[-1].distance_to(you) < UNSEEN:
		return
	way.reverse()
	_one_comes(stop, way)


func _wants_more(stop: Dictionary) -> bool:
	var room := 1.0 if Materials.high_quality else Population.SMALL_DEVICE
	var wanted := mini(roundi(Population.at_hour(hours, world.day_night.time_of_day) * float(stop["share"]) * room), stop["spots"].size())
	return stop["who"].size() < wanted and _now - float(stop["called"]) > QUIET_AFTER


## The next of those who have long been waiting, one a picture.
func _one_stands_there() -> void:
	var stop: Dictionary = _to_fill[-1]
	if stop["here"] and _wants_more(stop):
		_one_comes(stop, [])
	else:
		_to_fill.pop_back()


## Someone takes a place at a stop: up the way, or there already where there is none.
func _one_comes(stop: Dictionary, way: Array[Vector3]) -> void:
	var who: Dictionary = stop["who"]
	var free := range(stop["spots"].size()).filter(func(spot: int) -> bool: return not who.has(spot))
	var spot: int = free[_dice.randi() % mini(free.size(), 4)]
	var there: Transform3D = stop["spots"][spot]
	var from := there.origin
	if not way.is_empty():
		from = way.pop_front()
		way.append(there.origin)
	var one := _someone(from)
	who[spot] = one
	one.do({"way": way, "pose": [POSES[_dice.randi() % POSES.size()], "stand"], "face": there.origin - there.basis.z * 4.0, "seconds": 1e6})


func _someone(at: Vector3) -> Node3D:
	var one: Node3D = PersonScript.new()
	one.setup(&"pedestrian", world.city_cfg, Vector2i.ZERO, 0, 1, look(_dice))
	var home: Array[Vector3] = [at, at + Vector3(1, 0, 0), at + Vector3(1, 0, 1), at]
	one.walks(home)
	one.passing = true
	one.add_to_group(OUT)
	world.npc_root.add_child(one)
	one.position = at
	return one


## What someone of here wears.
func look(dice: RandomNumberGenerator) -> Dictionary:
	var skins: Array = world.region.get("npc_skins", ["skin"])
	var shirts: Array = world.region.get("npc_colors", ["blue"])
	return {"skin": String(skins[dice.randi() % skins.size()]), "shirt": String(shirts[dice.randi() % shirts.size()]),
		"pants": ["denim", "dark", "navy", "olive"][dice.randi() % 4], "hijab": dice.randf() < 0.1, "speed": dice.randf_range(1.2, 1.7)}


## The doors are open. doors: [{"out": where one stands before it, "in": inside it}]. Those
## who wait get on, as many as there is `room` for; `off` people get out. on_board is called
## with the look of each who has gone in.
func call_at(key: Variant, doors: Array[Dictionary], room: int, off: int, on_board: Callable) -> void:
	if not _stops.has(key):
		return
	var stop: Dictionary = _stops[key]
	if not stop["here"]:
		return
	stop["called"] = _now
	for k in off:
		var door := doors[_dice.randi() % doors.size()]
		var one := _someone(door["in"])
		var way: Array = [door["out"]]
		way.append_array(stop["way"])
		_walking.append(one)
		one.do({"way": way, "pace": _dice.randf_range(1.3, 1.8), "seconds": 0.1, "then": _gone})
	var who: Dictionary = stop["who"]
	for spot: int in who.keys():
		var one: Variant = who[spot]
		if room <= 0 or not is_instance_valid(one) or one.state != "busy":
			continue
		var best := doors[0]
		for door in doors:
			if door["out"].distance_to(one.global_position) < best["out"].distance_to(one.global_position):
				best = door
		if best["out"].distance_to(one.global_position) > BOARDS_FOR * 1.7:
			continue
		room -= 1
		who.erase(spot)
		_walking.append(one)
		one.do({"way": [best["out"], best["in"]], "pace": 1.8, "seconds": 0.05, "then": func(p: Node3D) -> void:
			if on_board.is_valid():
				on_board.call()
			p.queue_free()})


## Something happened to what they sit in (it crashed, or has somebody else at the wheel): all
## of them out, one after the other, and off. doors: where one stands before each, from the
## middle of it.
func all_out(of: Node3D, doors: Array[Vector3], many: int) -> void:
	if many > 0 and of.global_position.distance_to(world.player.global_position) < OUT_FROM:
		_hurrying.append([of, doors, many, 0.0])


func _hurry(delta: float) -> void:
	for one: Array in _hurrying:
		one[3] -= delta
		if one[3] > 0.0 or not is_instance_valid(one[0]) or not Screen.my_turn():
			continue
		one[3] = HURRY
		one[2] -= 1
		var at: Vector3 = one[0].global_transform * (one[1][one[2] % one[1].size()] as Vector3)
		var who: Node3D = PersonScript.new()
		who.setup(&"pedestrian", world.city_cfg, Vector2i.ZERO, 0, 1, look(_dice))
		who.backup = true  # (not from this street: gone once nobody can see them)
		who.add_to_group(OUT)
		world.npc_root.add_child(who)
		var ground: float = who._footing(at)
		who.global_position = Vector3(at.x, at.y if is_nan(ground) else ground, at.z)
		who._back_to_walking()
		who.flee(one[0].global_position)
	_hurrying = _hurrying.filter(func(one: Array) -> bool: return one[2] > 0 and is_instance_valid(one[0]))


func _gone(one: Node3D) -> void:
	if one.global_position.distance_to(world.player.global_position) > UNSEEN:
		one.queue_free()


## Everyone here gone, as when another game is loaded.
func clear() -> void:
	for stop: Dictionary in _stops.values():
		_clear(stop)
	for one in _walking:
		if is_instance_valid(one):
			one.queue_free()
	_walking.clear()
	_hurrying.clear()


# --- On the seats -------------------------------------------------------------------------

## Drawn on their seats while the camera is this near (m).
const SEEN := 45.0
## They take their seats so much before that, and are gone so much after it (m).
const SEATED_BEFORE := 10.0
const GONE_AFTER := 25.0

## Keeps `count` people on the seats of a bus or a train while somebody could see them, and
## none otherwise: each is a body with all its bones. On the way there they come one at a
## time; `at_once` where one looks already. yours: you are aboard, on the seat `kept`.
func seat(body: Node3D, count: int, dice: RandomNumberGenerator, yours: bool, kept: Vector2i, at_once: bool) -> void:
	var off := 0.0
	if not yours:
		var camera := get_viewport().get_camera_3d()
		off = camera.global_position.distance_to(body.global_position) - body.REACHES if camera else INF
	var wanted := count
	if off > SEEN + (GONE_AFTER if body.seated > 0 else SEATED_BEFORE):
		wanted = 0
	elif not at_once and off > SEEN - SEATED_BEFORE:
		wanted = mini(count, body.seated + 1)
	if at_once or wanted != body.seated:
		body.fill(wanted, look, dice, kept)
		body.seated = wanted


## Seats people, or takes out those who are there, until so many are aboard. models: what
## has the seats, one for each car (core/model.gd); firsts: the first seat of each that is
## not a driver's; kept: x the car, y the seat, that is yours.
static func fill(models: Array, firsts: Array, count: int, looks: Callable, dice: RandomNumberGenerator, kept := Vector2i(-1, -1)) -> void:
	var there: Array[Vector2i] = []
	var free: Array[Vector2i] = []
	for k in models.size():
		for seat in range(int(firsts[k]), models[k].seats.size()):
			if models[k].who_sits(seat):
				there.append(Vector2i(k, seat))
			elif Vector2i(k, seat) != kept:
				free.append(Vector2i(k, seat))
	if kept in there:
		models[kept.x].sit(kept.y, null, 1.0)
		there.erase(kept)
	while there.size() > count:
		var gone: Vector2i = there.pop_at(dice.randi() % there.size())
		models[gone.x].sit(gone.y, null, 1.0)
	while there.size() < count and not free.is_empty():
		var at: Vector2i = free.pop_at(dice.randi() % free.size())
		there.append(at)
		models[at.x].sit(at.y, looks.call(dice), 1.0, "aboard")
		for part in models[at.x].who_sits(at.y).find_children("*", "GeometryInstance3D", true, false):
			part.visibility_range_end = SEEN
