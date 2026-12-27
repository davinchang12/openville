extends RefCounted
## One small story of the street with a car in it (content/**/trips, handed out by core/trips.gd):
##   park      a car of the traffic turns into a bay, and whoever drove it gets out and walks on, or
##             to a shop's window and back
##   leave     somebody on the pavement walks to their parked car, gets in and drives off
##   haul      a van stands at the kerb and somebody carries things from it to a shop, or a lorry
##             stops down the street and somebody fetches what stands at the kerb
##   set_down  a taxi stops and lets its fare out
##   pick_up   somebody waves for a taxi, and gets in
##
## How the car gets there is core/errand.gd's, how people walk core/person.gd's (`do`). This knows
## what comes after what, and looks a few times a second whether it is all still so: whoever finds
## you in their car minds, a car that is crashed or gone ends it, and nobody waits for ever.

const Errand := preload("res://core/errand.gd")
const IntoBay := preload("res://core/into_bay.gd")
const RandomEvents := preload("res://core/random_events.gd")

## Beside the car, out of its door (m from its side), and behind its tail.
const AT_DOOR := 0.45
const PAST_TAIL := 0.55
## This far in from the kerb they are on their way (m).
const ON_PAVEMENT := 1.4
const DOOR := 0.7  # s
const UNLOCKS_FROM := 9.0  # m
const FLASHES := 0.9  # s
## So long after getting out, and from so near, they still see what becomes of their car (s, m).
const LOOKS_BACK := 25.0
const SEES := 32.0
## The longest any of it takes (s), with whoever is out of the car and with a taxi on its way.
const AT_MOST := 240.0
const WAVES_FOR := 50.0

var trips: Node
var world: Node
var what: Dictionary = {}
var car: Node3D  # while it is one of the traffic's
var who: Node3D
var stands: CharacterBody3D  # their car, parked
var over := false
## How it ended: "" while it is going on, "done", or what was the matter.
var how := ""

var _errand: Errand
var _bay := -1
var _kept: PackedInt32Array = []
var _lane := -1
var _jobs: Array[Dictionary] = []
var _then := Callable()  # when those are done
var _age := 0.0
var _afoot := false
var _flash := -1.0
var _looks_back := -1.0
var _minded := false
var _stops := 0
var _from := Vector3.ZERO
var _at_stands := false  # it is `stands` they have, not `car`


func _init(p_trips: Node, p_what: Dictionary) -> void:
	trips = p_trips
	world = trips.world
	what = p_what
	_stops = trips.rng.randi_range(int(what.get("stops", [1, 1])[0]), int(what.get("stops", [1, 1])[1]))


# --- Setting out ------------------------------------------------------------------------------

func parks(p_car: Node3D, lane: int, number: int, way: IntoBay, along: float) -> void:
	_lane = lane
	_bay = number
	_keep([number])
	_sets_out(p_car, Errand.to_bay(p_car, lane, way, along), _gets_out)
	if car._model.who_sits(0) == null:
		car.driver["look"] = trips.look_there(car.global_position)


## The owner of the car in this bay, on foot now.
func leaves(person: Node3D, number: int) -> void:
	who = person
	_bay = number
	stands = trips.parked.car_in(number)
	_at_stands = true
	_keep([number])
	who.needed = true
	_afoot = true
	var way := _round_the_tail(stands.global_transform, stands.hull)
	way.reverse()
	_do([{"way": way, "face": stands, "seconds": DOOR}], _gets_in)


## Stands `along` metres on in that lane, `out` from the middle of it, with these bays kept free.
func stops(p_car: Node3D, lane: int, along: float, out: float, bays: Array) -> void:
	_lane = lane
	for number in _kept:
		trips.parked.keep(number, false)
	_kept.clear()
	_keep(bays)
	_stops -= 1
	_sets_out(p_car, Errand.to_kerb(p_car, lane, along, out), _halted)
	_errand.hazards = bool(what.get("hazards", false))
	if what["does"] == "set_down" and car.crew.people.is_empty():
		car.crew.ride(_back_seat(), {"role": &"pedestrian", "look": trips.look_there(car.global_position), "fighter": false})


## Somebody waves for it: they are who it stops for.
func waves(person: Node3D) -> void:
	who = person
	who.needed = true
	_afoot = true
	_do([{"pose": ["hail", "cheer", "point"], "face": car, "seconds": WAVES_FOR}], _end.bind("nobody came"))


func _sets_out(p_car: Node3D, errand: Errand, stood: Callable) -> void:
	car = p_car
	_errand = errand
	_errand.stood = stood
	car.errand = errand


func _keep(bays: Array) -> void:
	_kept.append_array(PackedInt32Array(bays))
	for number: int in bays:
		trips.parked.keep(number, true)


# --- Is it all still so? ----------------------------------------------------------------------

func look(delta: float) -> void:
	_age += delta
	if _is_yours():
		_mind()
		return
	if _looks_back >= 0.0:
		_looks_back -= delta
		if _looks_back < 0.0 or not _is_there(who):
			_end("done")
		return
	if _afoot and (not _is_there(who) or who.state in ["down", "thrown", "fight"]):
		_end("hurt")
		return
	if _at_stands:
		_look_at_the_parked(delta)
		return
	if not _is_there(car) or not car.is_in_group(&"on_wheels"):
		_end("car gone")
	elif _errand.gave_up:
		_end("gave up")
	elif _errand.step == Errand.DONE:
		if _stops > 0 and trips.next_stop(self):
			return
		_end("done")
	elif _afoot and who.state != "busy":
		_disturbed()
	elif _age > AT_MOST and _afoot and car.driver.get("out", false):
		_left_standing()


func _look_at_the_parked(delta: float) -> void:
	if not _is_there(stands) or stands.driver != null or stands.wrecked:
		_end("car gone")
		return
	if who.state != "busy" or _age > AT_MOST:
		_end("disturbed")
		return
	if _flash > 0.0:
		_flash -= delta
		if _flash <= 0.0:
			stands.lights.hazards = false
			stands.lights._hold = 0.0
	elif _flash < 0.0 and _is_going_home() and _flat(who.global_position, stands.global_position) < UNLOCKS_FROM:
		_flash = FLASHES
		stands.lights.hazards = true
		stands.lights.set_process(true)


## Their last way is the one to the door.
func _is_going_home() -> bool:
	return _jobs.is_empty()


static func _is_there(one: Variant) -> bool:
	return is_instance_valid(one) and one.is_inside_tree() and not one.is_queued_for_deletion()


## You are at the door of it, or in it.
func _is_yours() -> bool:
	if _minded or not _is_there(who):
		return false
	var player: Node3D = world.player
	var theirs: Variant = null
	if _at_stands:
		theirs = stands
	elif _errand:
		theirs = _errand.became if _errand.became != null else car
	if not is_instance_valid(theirs) or (theirs != player.vehicle and player.getting_in.get("car") != theirs):
		return false
	return _afoot or _looks_back >= 0.0


## Whoever sees you in their car: a shout, after you, and then the phone.
func _mind() -> void:
	_minded = true
	if _flat(who.global_position, world.player.global_position) > SEES or who.state in ["down", "thrown"]:
		_end("taken")
		return
	GameState.say(Content.t("car_owner"), Content.t("carjacked"), who)
	who.needed = true
	var player: Node3D = world.player
	var after := who
	var rings := func(person: Node3D) -> void:
		person.needed = false
		if person.reports.is_empty() and person.phones():
			world.wanted._notice("car_theft", _from, person)
	_from = player.global_position
	if not after.do({"after": player, "near": 2.0, "pace": 4.4, "seconds": 6.0, "pose": "point", "then": rings}):
		after.needed = false
	who = null  # (that is their own affair from here)
	_end("taken")


## Something frightened them off. Once they have their mind back they go back to the car.
func _disturbed() -> void:
	if who.state != "walk" or not who.reports.is_empty():
		return
	if _age > AT_MOST or car == null:
		_left_standing()
		return
	if car.driver.get("out", false):
		_jobs.clear()
		_do([{"way": [_door_of(car.global_transform, car.hull)], "face": car, "seconds": DOOR}], _back_at_the_wheel)
	else:
		_end("disturbed")


## The driver is not coming back: an empty car like any other.
func _left_standing() -> void:
	if _is_there(car) and car.driver.get("out", false):
		car._leave_standing(world).left_behind = true
	_end("left")


func _end(why: String) -> void:
	if over:
		return
	over = true
	how = why
	for number in _kept:
		trips.parked.keep(number, false)
	if _is_there(who):
		who.needed = false
		if who.state == "busy" and why != "done":
			who._back_to_walking()
	if _is_there(car) and car.errand == _errand and _errand:
		if car.driver.get("out", false):
			car._leave_standing(world).left_behind = true
		elif _errand.step == Errand.STANDS:
			_errand.go_on()
		elif _errand.step == Errand.COMES:
			_errand.give_up()
	if _is_there(stands) and stands.lights and _flash > 0.0:
		stands.lights.hazards = false
	if _errand:
		_errand.stood = Callable()
	_then = Callable()
	_jobs.clear()
	trips.ended(self)


# --- On foot ----------------------------------------------------------------------------------

## These one after another, and then that.
func _do(jobs: Array, then: Callable) -> void:
	_jobs.assign(jobs)
	_then = then
	_next()


func _next(_person: Node3D = null) -> void:
	if over:
		return
	if _jobs.is_empty():
		var then := _then
		_then = Callable()
		if then.is_valid():
			then.call()
		return
	var job: Dictionary = _jobs.pop_front()
	var done: Callable = job.get("done", Callable())
	job.erase("done")
	job["then"] = func(person: Node3D) -> void:
		if done.is_valid() and not over:
			done.call()
		_next(person)
	job["trip"] = true
	if not who.do(job):
		_end("disturbed")


## Beside the driver's door.
func _door_of(at: Transform3D, hull: AABB) -> Vector3:
	return _grounded(at * Vector3(-_side() * (hull.size.x * 0.5 + AT_DOOR), 0.0, -hull.size.z * 0.06))


## From the driver's door round the tail to the pavement.
func _round_the_tail(at: Transform3D, hull: AABB) -> Array:
	return [_door_of(at, hull), _grounded(at * Vector3(-_side() * (hull.size.x * 0.5 + AT_DOOR), 0.0, hull.end.z + PAST_TAIL)), _kerb_by(at, hull.end.z + PAST_TAIL)]


func _tail_of(at: Transform3D, hull: AABB) -> Vector3:
	return _grounded(at * Vector3(0.0, 0.0, hull.end.z + PAST_TAIL))


## On the pavement, straight across from so far behind the middle of the car.
func _kerb_by(at: Transform3D, behind: float) -> Vector3:
	var plan: RefCounted = world._plan()
	for k in range(1, 20):
		var spot := at * Vector3(_side() * k * 0.5, 0.0, behind)
		if plan.ground_height(spot) > 0.0:
			return _grounded(at * Vector3(_side() * (k * 0.5 + ON_PAVEMENT), 0.0, behind))
	return _grounded(at * Vector3(_side() * 3.0, 0.0, behind))


func _grounded(at: Vector3) -> Vector3:
	return Vector3(at.x, world._plan().ground_height(at), at.z)


func _side() -> float:
	return world._driving_side()


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Along the pavement and up to a shop's window, from the kerb.
func _to_the_shop(kerb: Vector3, shop: Vector3) -> Array:
	var way := Errand.lane_way(world.lanes, _lane)
	return [_grounded(kerb + way * (shop - kerb).dot(way)), _grounded(shop)]


# --- Parking ----------------------------------------------------------------------------------

## It stands in the bay, dark and quiet: the door is opened when nobody is coming, and there is
## somebody beside it and a parked car. True: that is done.
func _gets_out() -> bool:
	if over or not _errand.door_is_clear() or not trips.my_turn():
		return false
	var at := car.global_transform
	var hull: AABB = car.hull
	var look: Dictionary = car.driver["look"]
	var fighter: bool = car.driver["fighter"]
	var id: String = car.vehicle_id
	car.errand = null
	stands = trips.parked.take_in(_bay, id, car.give_body(), at, trips.next_key())
	trips.parked.keep(_bay, true)  # (nobody else gets into it)
	car = null
	_at_stands = true
	Audio.play_at("sounds/thud.wav", at.origin, -14.0, 1.25)
	trips.count("parked")
	who = trips.put_down(look, _door_of(at, hull), at.basis.get_euler().y)
	who.fighter = fighter
	_afoot = true
	_age = 0.0
	var out := _round_the_tail(at, hull)
	out.pop_front()
	var shop: Vector3 = trips.shop_by(out[-1], _lane, float(what.get("within", 45.0)))
	if shop == Vector3.INF:
		_do([{"way": out, "seconds": 0.1}], _walks_on)
		return true
	var there := _to_the_shop(out[-1], shop)
	var seconds: Array = what.get("seconds", [15, 40])
	_do([{"way": out + there, "face": trips.facing_shop(shop, _lane), "seconds": trips.rng.randf_range(seconds[0], seconds[1])}], _comes_back.bind(out, there))
	return true


func _comes_back(out: Array, there: Array) -> void:
	if trips.rng.randf() >= float(what.get("back", 0.5)):
		_walks_on()
		return
	var home := [there[0], out[-1], out[0], _door_of(stands.global_transform, stands.hull)]
	_flash = -1.0
	_do([{"way": home, "face": stands, "seconds": DOOR}], _gets_in)


## One of the people of the street from here on.
func _walks_on() -> void:
	who.needed = false
	_looks_back = LOOKS_BACK
	for number in _kept:
		trips.parked.keep(number, false)
	_kept.clear()


# --- Driving off ------------------------------------------------------------------------------

func _gets_in() -> void:
	if not _is_there(stands) or stands.driver != null or world.player.getting_in.get("car") == stands or stands != trips.parked.car_in(_bay):
		_end("car gone")
		return
	var way: Dictionary = trips.way_out(_bay)
	if way.is_empty():
		_end("no way out")
		return
	if not trips.my_turn():
		_do([{"face": stands, "seconds": 0.05}], _gets_in)
		return
	stands.lights.hazards = false
	var look := RandomEvents.look_of(who)
	var driver := {"role": &"pedestrian", "look": look, "fighter": who.fighter, "locks": trips.rng.randf() < 0.2}
	var body: Dictionary = trips.parked.let_out(_bay)
	car = world.traffic.out_of_a_bay(body, way["lane"], driver, trips.a_pace())
	car._model.sit(0, look, _side())
	Audio.play_at("sounds/thud.wav", car.global_position, -12.0, 1.2)
	who.queue_free()
	who = null
	stands = null
	_at_stands = false
	_afoot = false
	_errand = Errand.from_bay(car, way["lane"], way["way"], way["along"])
	car.errand = _errand
	trips.count("left")


# --- Standing at the kerb ---------------------------------------------------------------------

func _back_seat() -> int:
	return maxi(1, car._model.seats.size() - 1)


## Beside the back door on the kerb's side.
func _back_door() -> Vector3:
	return _grounded(car.global_transform * Vector3(_side() * (car.hull.size.x * 0.5 + AT_DOOR), 0.0, car.hull.size.z * 0.12))


func _halted() -> bool:
	if over:
		return true
	match what["does"]:
		"set_down":
			return _sets_down()
		"pick_up":
			_do([{"way": [_kerb_by(car.global_transform, car.hull.size.z * 0.12), _back_door()], "face": car, "seconds": DOOR}], _aboard)
			return true
	if not _errand.door_is_clear() or not trips.my_turn():
		return false
	_afoot = true
	var at := car.global_transform
	who = trips.put_down(car.driver["look"].merged(what.get("wears", {}), true), _door_of(at, car.hull), at.basis.get_euler().y)
	car.let_out(true)
	_do(_carrying(), _back_at_the_wheel)
	trips.count("hauls")
	return true


## What they do there: to and fro with something in their hands, and to the door again.
func _carrying() -> Array:
	var at := car.global_transform
	var out := _round_the_tail(at, car.hull)
	var tail := _tail_of(at, car.hull)
	var kerb: Vector3 = out[2]
	var times: int = trips.rng.randi_range(int(what["times"][0]), int(what["times"][1]))
	var seconds: float = trips.rng.randf_range(float(what["seconds"][0]), float(what["seconds"][1]))
	var carry := String(what["carry"])
	var jobs := []
	var shop: Vector3 = trips.shop_by(kerb, _lane, 30.0) if what.get("to", "kerb") == "shop" else Vector3.INF
	var there := [kerb] + (_to_the_shop(kerb, shop) if shop != Vector3.INF else [])
	var back := there.duplicate()
	back.reverse()
	back.pop_front()
	for k in times:
		var from: Array = [out[1], tail] if k == 0 else back + [tail]
		if what.get("from", "car") == "kerb":
			jobs.append({"way": ([out[1], tail] if k == 0 else []) + [kerb + (at.basis.z * 1.1 * (k % 2))], "pose": "crouch", "seconds": seconds})
			jobs.append({"way": [tail], "carry": carry, "prop": carry, "face": car, "seconds": 0.9})
			continue
		jobs.append({"way": from, "face": car, "seconds": seconds})
		var spot: Vector3 = there[-1]
		jobs.append({"way": there.duplicate(), "carry": carry, "prop": carry, "pace": 1.15, "face": trips.facing_shop(spot, _lane), "seconds": 1.1,
				"done": trips.put_there.bind(carry, spot, k, _lane)})
	jobs.append({"way": ([] if what.get("from", "car") == "kerb" else back) + [tail, out[1], out[0]], "face": car, "seconds": DOOR})
	return jobs


func _back_at_the_wheel() -> void:
	if not _is_there(car):
		_end("car gone")
		return
	car.let_out(false)
	_model_sits()
	who.queue_free()
	who = null
	_afoot = false
	_errand.go_on()


func _model_sits() -> void:
	car._look_at_driver = 0.0


func _sets_down() -> bool:
	if not trips.my_turn():
		return false
	var seat := _back_seat()
	var look: Dictionary = car.crew.people.get(seat, {}).get("look", trips.look_there(car.global_position))
	car.crew.get_out(seat)
	who = trips.put_down(look, _back_door(), car.global_rotation.y)
	var on := who
	on.do({"way": [_kerb_by(car.global_transform, car.hull.size.z * 0.12)], "seconds": 0.1, "then": func(person: Node3D) -> void: person.needed = false})
	who = null
	trips.count("set_down")
	_errand.go_on()
	return true


func _aboard() -> void:
	if not _is_there(car):
		_end("car gone")
		return
	car.crew.ride(_back_seat(), {"role": &"pedestrian", "look": RandomEvents.look_of(who), "fighter": who.fighter})
	who.queue_free()
	who = null
	_afoot = false
	trips.count("picked_up")
	_errand.go_on()
