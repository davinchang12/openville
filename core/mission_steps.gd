extends RefCounted
## The kinds of step a mission is made of ("do" in its file; docs/missions.md says what
## each takes). A kind knows three things: where it takes you, when it is done, and what
## of its own can go wrong. What can go wrong with any step (someone down, a car wrecked,
## too late) is asked by the run (core/mission_run.gd `trouble`).

const Objective := preload("res://core/objective.gd")
const Places := preload("res://core/places.gd")

## How near is there: on foot, and at the wheel, where you also have to stop (m).
const ON_FOOT := 3.0
const AT_THE_WHEEL := 9.0
const STOPPED := 2.0
## Whoever is to be with you is no further off than this (m).
const TOGETHER := 14.0


## The step of a mission's file, as it is played.
static func make(run: Node, def: Dictionary) -> Objective.Step:
	match String(def["do"]):
		"go": return Go.new(run, def)
		"get_in": return GetIn.new(run, def)
		"get_vehicle": return GetVehicle.new(run, def)
		"take": return Take.new(run, def)
		"bring": return Bring.new(run, def)
		"follow": return Follow.new(run, def)
		"lose_police": return LosePolice.new(run, def)
		"shake_off": return ShakeOff.new(run, def)
		"reach_before": return ReachBefore.new(run, def)
		"protect": return Protect.new(run, def)
		"knock_out": return KnockOut.new(run, def)
		"wait": return Wait.new(run, def)
		"talk": return Talk.new(run, def)
		"photograph": return Photograph.new(run, def)
		"choose": return Choose.new(run, def)
		"scene": return Scene.new(run, def)
		"loot": return Loot.new(run, def)
		"change": return Change.new(run, def)
		"ride": return Ride.new(run, def)
		"race": return Race.new(run, def)
	push_error("No kind of step called '%s'" % def["do"])
	return null


class Act extends Objective.Step:
	var run: Node
	var def: Dictionary
	## Where the step is, once worked out (somewhere that stays where it is).
	var _spot := Vector3.INF

	func _init(p_run: Node, p_def: Dictionary) -> void:
		run = p_run
		def = p_def

	func idle() -> bool:
		return def.has("if") and not run.is_so(def["if"])

	func begin() -> void:
		run.come_to(def)
		start()

	func start() -> void:
		pass

	func failed(delta: float) -> String:
		return run.trouble(def, delta)

	func end() -> void:
		if def.has("limit"):
			run.time_left = -1.0
		finish()

	func finish() -> void:
		pass

	## The place under `key` of the step ("to", "at"): looked up once, unless it moves.
	func spot(key: String) -> Vector3:
		if not def.has(key):
			return Vector3.INF
		if def[key].has("who") or def[key].has("car"):
			return run.place(def[key]).origin
		if _spot == Vector3.INF:
			_spot = run.place(def[key]).origin
		return _spot

	## Have you come to a place, as this step wants you to: on foot, at the wheel, or either
	## way; stopped, if you came by car; with everyone who was to come?
	func here(at: Vector3) -> bool:
		var car: Node3D = run.your_car()
		if at == Vector3.INF or not _by(def.get("by", "any"), car):
			return false
		var near: float = maxf(float(def.get("within", 0.0)), AT_THE_WHEEL if car else ON_FOOT)
		if Places.flat(run.you(), at) > near or (car and absf(car.speed) > STOPPED and not def.get("passing", false)):
			return false
		# (A place on another floor, or a deck over your head, is not there yet.)
		if car == null and absf(run.you().y - at.y) > 3.0:
			return false
		for who: String in def.get("with", []):
			var person: Node3D = run.person(who)
			if person and Places.flat(person.global_position, run.you()) > TOGETHER:
				return false
		return true

	static func _by(how: String, car: Node3D) -> bool:
		match how:
			"foot", "chute": return car == null
			"wheels": return car != null and not car.get("water") and not car.def.get("air", false)
			"boat": return car != null and bool(car.get("water"))
			"plane": return car != null and car.def.get("air", false)
		return true


## Get to a place. "by": "chute" is under a parachute, and coming down anywhere else is the
## end of it.
class Go extends Act:
	## You have been seen hanging under one since the step began.
	var hung := false

	func goal() -> Vector3:
		return spot("to")

	func _up_there() -> bool:
		var chute: StringName = run.world.systems["parachute"].state
		hung = hung or chute == &"canopy"
		return chute != &""

	func failed(delta: float) -> String:
		if def.get("by", "") == "chute" and not _up_there() and hung and not here(goal()) \
				and (run.world.player.is_on_floor() or run.world.player.swimming):
			return "wide"
		return super(delta)

	func tick(_delta: float) -> bool:
		if def.get("by", "") == "chute" and (_up_there() or not hung):
			return false
		return here(goal())


## Get into one car: that one.
class GetIn extends Act:
	func goal() -> Vector3:
		var car: Node3D = run.car(def["car"])
		return car.global_position if car else Vector3.INF

	func failed(delta: float) -> String:
		var car: Node3D = run.car(def["car"])
		return "wrecked" if car == null or car.wrecked or car.sunk else super(delta)

	func tick(_delta: float) -> bool:
		return run.your_car() != null and run.your_car() == run.car(def["car"])


## Come by a vehicle of some kind, wherever you like ("kinds": vehicle ids). Which one it
## was is remembered under the name "as", as if the mission had brought it.
class GetVehicle extends Act:
	func goal() -> Vector3:
		return spot("to")

	func tick(_delta: float) -> bool:
		var car: Node3D = run.your_car()
		if car == null or not def["kinds"].has(car.vehicle_id):
			return false
		if def.has("as"):
			run.adopt(def["as"], car)
		return true


## Take something from where it lies.
class Take extends Act:
	func start() -> void:
		run.put_thing(def)

	func goal() -> Vector3:
		var thing: Node3D = run.thing(def["thing"])
		return thing.global_position if thing else Vector3.INF

	func tick(_delta: float) -> bool:
		return run.has_thing(def["thing"])


## Bring something ("item", in your hands), someone ("who") or a car ("car") to a place.
class Bring extends Act:
	func start() -> void:
		if def.has("who") and run.person(def["who"]):
			run.person(def["who"]).follow(run.world.player)

	func goal() -> Vector3:
		if def.has("item"):
			var lying: Node3D = run.lying(def["item"])
			return lying.global_position if lying else spot("to")
		var car: Node3D = run.car(def["car"]) if def.has("car") else null
		return car.global_position if car and run.your_car() != car else spot("to")

	func failed(delta: float) -> String:
		if def.has("item") and GameState.carrying != def["item"] and run.lying(def["item"]) == null:
			return "gone"
		if def.has("car"):
			var car: Node3D = run.car(def["car"])
			if car == null or car.wrecked or car.sunk:
				return "wrecked"
		return super(delta)

	func tick(_delta: float) -> bool:
		var to := spot("to")
		if def.has("item"):
			if GameState.carrying != def["item"] or not here(to):
				return false
			GameState.put_down()
			return true
		if def.has("who"):
			var person: Node3D = run.person(def["who"])
			return here(to) and Places.flat(person.global_position, to) < TOGETHER
		return run.your_car() == run.car(def["car"]) and here(to)


## Stay behind a car or someone on foot until they are where they are going, neither lost
## nor noticed. They set off when you are near.
class Follow extends Act:
	## Seconds too near, or out of reach, before it matters.
	const NOTICED_AFTER := 3.5
	const LOST_AFTER := 7.0
	var _off := false
	var _lost := 0.0
	var _seen := 0.0

	func _whom() -> Node3D:
		return run.car(def["car"]) if def.has("car") else run.person(def["who"])

	func goal() -> Vector3:
		var them := _whom()
		return them.global_position if them else Vector3.INF

	func reach() -> Vector2:
		var driving := def.has("car")
		return Vector2(float(def.get("near", 9.0 if driving else 5.0)), float(def.get("far", 85.0 if driving else 38.0)))

	func failed(delta: float) -> String:
		var them := _whom()
		if them == null:
			return "lost"
		if _off:
			var gap := Places.flat(run.you(), them.global_position)
			_lost = _lost + delta if gap > reach().y else 0.0
			_seen = _seen + delta if gap < reach().x else maxf(0.0, _seen - delta * 0.5)
			if _lost > LOST_AFTER:
				return "lost"
			if _seen > NOTICED_AFTER or run.wanted_now():
				return "noticed"
		return super(delta)

	func tick(_delta: float) -> bool:
		var them := _whom()
		if not _off:
			if Places.flat(run.you(), them.global_position) < reach().y * 0.6:
				_off = true
				if def.has("car"):
					them.drive_to(spot("to"), float(def.get("pace", 9.0)))
				else:
					them.walk_to(spot("to"))
			return false
		return them.there if def.has("car") else them.order == "stand"


## Shake the police off. "stars": how many are after you from the start of it.
class LosePolice extends Act:
	func idle() -> bool:
		return super() or (not def.has("crime") and not run.wanted_now())

	func start() -> void:
		if def.has("crime"):
			run.world.wanted.alarmed(def["crime"], run.you())

	func tick(_delta: float) -> bool:
		return not run.wanted_now()


## Whoever comes after you by car (core/hunters.gd): get away from them, or see to it that
## they drive no more. "cars": how many; "vehicle", "gang": what in, and whose.
class ShakeOff extends Act:
	## With no road near for them to come by, or all of them in sight, it is tried again this
	## often (s), as you drive on, and after so long they have not found you.
	const TRIES_EVERY := 1.0
	const GIVES_UP := 40.0
	var hunt: RefCounted
	var _tried := 0.0

	func start() -> void:
		hunt = run.world.get_node("Hunters").send(def.get("gang", ""), int(def.get("cars", 1)), def.get("vehicle", ""))

	func tick(delta: float) -> bool:
		if hunt:
			return hunt.over
		var before := floori(_tried / TRIES_EVERY)
		_tried += delta
		if floori(_tried / TRIES_EVERY) > before:
			start()
		return _tried > GIVES_UP

	func finish() -> void:
		if hunt and not hunt.over:
			run.world.get_node("Hunters").call_off(hunt)


## Be there before the clock runs out ("seconds", or "pace": as fast as you would have to
## go on average, m/s), or before someone else is ("rival": a car or someone).
class ReachBefore extends Go:
	var _rival: Node3D

	func start() -> void:
		if def.has("rival"):
			_rival = run.car(def["rival"]) if run.car(def["rival"]) else run.person(def["rival"])
			if _rival.has_method("drive_to"):
				_rival.drive_to(spot("to"), float(def.get("pace", 11.0)))
			else:
				_rival.walk_to(spot("to"), true)
		else:
			run.time_left = float(def["seconds"]) if def.has("seconds") else run.metres_to(spot("to")) / float(def["pace"]) + 12.0

	func failed(delta: float) -> String:
		if def.has("rival"):
			if not is_instance_valid(_rival) or Places.flat(_rival.global_position, spot("to")) < 8.0:
				return "beaten"
		return super(delta)

	func finish() -> void:
		run.time_left = -1.0


## Keep someone on their feet while others come for them.
class Protect extends Act:
	var _held := 0.0

	func start() -> void:
		var friend: Node3D = run.person(def["who"])
		var k := 0
		for name: String in def.get("foes", []):
			# (Two for them, one for you.)
			run.person(name).fight(friend if k % 3 != 2 else run.world.player)
			k += 1

	func goal() -> Vector3:
		var friend: Node3D = run.person(def["who"])
		return friend.global_position if friend else Vector3.INF

	func tick(delta: float) -> bool:
		_held += delta
		if def.has("foes") and run.all_beaten(def["foes"]):
			return true
		return def.has("seconds") and _held >= float(def["seconds"])


## Put someone down, or make them run.
class KnockOut extends Act:
	func start() -> void:
		if def.get("ready", false):
			for name: String in def["who"]:
				run.person(name).fight(run.world.player)

	func goal() -> Vector3:
		var nearest := Vector3.INF
		for name: String in def["who"]:
			var them: Node3D = run.person(name)
			if them and not them.down() and not them.gave_up and (nearest == Vector3.INF or Places.flat(run.you(), them.global_position) < Places.flat(run.you(), nearest)):
				nearest = them.global_position
		return nearest

	func tick(_delta: float) -> bool:
		return run.all_beaten(def["who"])


## Let time pass: so many seconds (fewer with someone good at it, "skill"), staying by a
## place if there is one ("at"), or until an hour of the day, which comes at once.
class Wait extends Act:
	var _left := 0.0
	var _whole := 1.0

	func start() -> void:
		if def.has("until"):
			run.let_time_pass(float(def["until"]))
		_whole = float(def.get("seconds", 0.0)) * run.by_skill(def.get("skill", ""))
		_left = _whole

	func goal() -> Vector3:
		return spot("at")

	## How far along it is (0 to 1), for the screen.
	func share() -> float:
		return 1.0 - _left / maxf(_whole, 0.01)

	func tick(delta: float) -> bool:
		if def.has("at") and not here(spot("at")):
			return false
		_left -= delta
		return _left <= 0.0


## Talk to someone: go up to them and speak, or by phone ("by_phone"), or hear them out
## where you are.
class Talk extends Act:
	var _talking := false

	func _them() -> Node3D:
		return run.person(def["who"]) if def.has("who") and not def.get("by_phone", false) else null

	func start() -> void:
		var them := _them()
		if them:
			them.ready_to_talk = true
			if not them.spoken_to.is_connected(_speak):
				them.spoken_to.connect(_speak)
		else:
			_speak()

	func _speak() -> void:
		if _talking:
			return
		_talking = true
		var them := _them()
		if them:
			them.ready_to_talk = false
		run.hold_phone(def.get("by_phone", false))
		run.speak(def.get("lines", []))

	func goal() -> Vector3:
		var them := _them()
		return them.global_position if them and not _talking else Vector3.INF

	func tick(_delta: float) -> bool:
		return _talking and not run.speaking()

	func finish() -> void:
		run.hold_phone(false)
		var them := _them()
		if them:
			them.ready_to_talk = false
			if them.spoken_to.is_connected(_speak):
				them.spoken_to.disconnect(_speak)


## Take a picture of someone, something or a place with the phone's camera.
class Photograph extends Act:
	func goal() -> Vector3:
		return spot("from") if def.has("from") else subject()

	func subject() -> Vector3:
		if def.has("who") or def.has("car"):
			var them: Node3D = run.person(def["who"]) if def.has("who") else run.car(def["car"])
			return them.global_position + Vector3.UP * (1.2 if def.has("who") else 0.8) if them else Vector3.INF
		var at := spot("of")
		return at + Vector3.UP * 1.5 if at != Vector3.INF else at

	func tick(_delta: float) -> bool:
		return run.pictured(self)


## Make up your mind: a card with what there is to choose, each with what follows ("set",
## "pay").
class Choose extends Act:
	var picked := -1

	func start() -> void:
		run.ask(def, func(index: int) -> void: picked = index)

	func tick(_delta: float) -> bool:
		if picked < 0:
			return false
		var option: Dictionary = run.options_of(def)[picked]
		run.settle(option)
		return true

	func finish() -> void:
		run.stop_asking()


## A staged scene (core/scene_player.gd).
class Scene extends Act:
	func start() -> void:
		run.play(def["scene"])

	func tick(_delta: float) -> bool:
		return not run.playing()

	func finish() -> void:
		run.stop_playing()


## Empty something, bag by bag, for as long as you dare: "bags" of "each" dollars, each so
## many "seconds" at "at". Done when it is empty, or when you leave it with something.
class Loot extends Act:
	const WALKED_OFF := 5.0
	var bags := 0
	var _left := 0.0

	func start() -> void:
		_left = float(def["seconds"])

	func goal() -> Vector3:
		return spot("at")

	func share() -> float:
		return 1.0 - _left / float(def["seconds"])

	func tick(delta: float) -> bool:
		if not here(spot("at")):
			return bags > 0 and Places.flat(run.you(), spot("at")) > WALKED_OFF
		_left -= delta
		if _left <= 0.0:
			_left += float(def["seconds"])
			bags += 1
			run.bagged(int(def["each"]))
		return bags >= int(def["bags"])


## Be the other one ("to": an id in leads/), who is at their own end of the job: the player
## changes over (core/leads.gd), and what comes next is theirs to do.
class Change extends Act:
	func whom() -> String:
		return def["to"]

	func start() -> void:
		run.show_the_key(whom())

	func failed(delta: float) -> String:
		if GameState.who != whom() and not run.world.systems["leads"].flight.on and run.partner(whom()) == "":
			run.with_whom = Content.display_name(Content.people[whom()])
			return "down"
		return super(delta)

	func tick(_delta: float) -> bool:
		return GameState.who == whom() and not run.world.systems["leads"].flight.on


## Ride there on what runs to a timetable ("on": "train" or "bus"): from any stop it calls at
## to the one called "to". Whoever is "with" you gets on too.
class Ride extends Act:
	const SERVICE := {"train": "railway", "bus": "buses"}
	## Off, and as near to where it stops as this (m).
	const NEAR := {"train": 48.0, "bus": 24.0}
	## You have been aboard since the step began.
	var aboard := false

	func _service() -> Node:
		return run.world.systems[SERVICE[def["on"]]]

	## Where they stop with that name.
	func there() -> Vector3:
		if _spot == Vector3.INF:
			_spot = run.place({"station" if def["on"] == "train" else "stop": def["to"]}).origin
		return _spot

	func goal() -> Vector3:
		if _riding():
			return there()
		return run.place(def["from"]).origin if def.has("from") else run.stop_nearest(def["on"], def["to"])

	func _riding() -> bool:
		var transit: Node = run.world.systems["transit"]
		return transit.riding and transit.service == _service()

	func tick(_delta: float) -> bool:
		if _riding():
			aboard = true
			return false
		return aboard and Places.flat(run.you(), there()) < NEAR[def["on"]]


## Run a race (races/) and come in at least so high ("place"). You are on its grid at once,
## in what they lend, and nobody asks for the fee.
class Race extends Act:
	var place := -1

	func _races() -> Node:
		return run.world.systems["races"]

	func start() -> void:
		_races().ended.connect(_on_ended)
		if not _races().begin(def["race"], true):
			place = 0

	func _on_ended(_id: String, p_place: int) -> void:
		place = p_place

	func failed(delta: float) -> String:
		return "beaten" if place == 0 or place > int(def["place"]) else super(delta)

	func tick(_delta: float) -> bool:
		return place > 0

	func finish() -> void:
		if _races().ended.is_connected(_on_ended):
			_races().ended.disconnect(_on_ended)
		if place < 0:
			_races().call_off()
