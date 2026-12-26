extends RefCounted
## The street by itself and in answer to you: what people stop for (core/scenarios.gd), what
## they do about what they see (core/reactions.gd), who comes when someone is hurt or a car
## burns (core/emergency.gd), what happens by itself (core/random_events.gd) and whose corner
## it is (core/gangs.gd). Every system throws its own dice, always the same ones, and what is
## asked about a chance is asked of the answer itself.

const Strangers := preload("res://core/strangers.gd")
const Description := preload("res://core/description.gd")
const HandProps := preload("res://core/hand_props.gd")
const HitVolumes := preload("res://core/hit_volumes.gd")

## A bit of pavement by a road none of the region's own cars stand in, and up that pavement.
const PAVEMENT := Vector3(59.65, 0.15, 26.0)
const LANTERNS := "bayport.lanterns"
const KILN_CREW := "bayport.kiln_crew"

var _t: Node
var _main: Node
var _player: Node3D
var _rng := RandomNumberGenerator.new()
var _said: Array[String] = []


func run(t: Node) -> void:
	_t = t
	_rng.seed = 5
	GameState.subtitle.connect(_hear)
	_props()
	await _noon()
	await _bench()
	await _bump()
	await _lets_you_by()
	await _heard_a_crash()
	await _whistled_at()
	await _friends_of_theirs()
	await _film()
	await _lines()
	await _remembers()
	await _at_gunpoint()
	await _shot_down()
	await _ambulance()
	await _fire_truck()
	await _snatched_bag()
	await _broken_down()
	await _lost_tourist()
	await _warned_off()
	await _with_you()
	await _armed_corner()
	await _armed_robbery()
	await _cost()
	GameState.subtitle.disconnect(_hear)
	Engine.time_scale = 1.0


func _hear(_who: String, text: String) -> void:
	_said.append(text)


## A clear noon with only these of its systems awake, and no cars in the streets but the
## ones a check puts there.
func _world(awake: Array) -> void:
	Engine.time_scale = 1.0
	_main = await _t.world()
	_player = _main.player
	_main.day_night.set_time(12.0)
	_main.day_night.paused = true
	_main.weather.forced = "clear"
	GameState.health = 100.0
	for car in _main.traffic.cars():
		_main.traffic.retire(car)
	_main.traffic._respawn_timer = INF
	_said.clear()
	for system: String in awake:
		_main.systems[system].process_mode = Node.PROCESS_MODE_INHERIT


## Until `what` is so, or so many seconds of the game have gone by. True: it came to be so.
func _until(what: Callable, seconds: float) -> bool:
	for n in ceili(seconds * 10.0 / Engine.time_scale):
		if what.call():
			return true
		await _t.frames(6)
	return what.call()


## Someone of this nature.
func _someone(at: Vector3, temper: StringName) -> Node3D:
	for n in 60:
		var one := Strangers.make(_main, _main.npc_root, _rng, at, &"pedestrian", {"speed": 1.1 + 0.01 * n})
		one.fighter = temper == &"bold"
		if one.temper() == temper:
			return one
		one.free()
	return null


## You, on foot at a place, looking up the street (-Z).
func _stand(at: Vector3) -> void:
	_player.velocity = Vector3.ZERO
	_player.global_position = Vector3(at.x, 0.2, at.z)
	_player.set_facing(0.0)


func _props() -> void:
	var most := 0
	var single := true
	for what: String in HandProps.KINDS:
		var mesh: Mesh = HandProps.mesh_of(what)
		single = single and mesh.get_surface_count() == 1 and mesh.get_aabb().size.length() > 0.05
		most = maxi(most, mesh.get_faces().size() / 3)
	_t.check(single and most < 1200, "what someone has in their hand is one draw, of no more than %d triangles" % most)


# --- What they do of themselves --------------------------------------------------------------

func _noon() -> void:
	Engine.time_scale = 1.0
	_main = await _t.world(true)
	_player = _main.player
	var scenarios: Node = _main.systems["scenarios"]
	await _until(func() -> bool: return not scenarios._starting, 3.0)  # (its first look is the first frame's)
	var people: Array = _main.npc_root.get_children().filter(func(p: Node) -> bool: return p.role == &"pedestrian")
	var busy: Array = people.filter(func(p: Node) -> bool: return p.state == "busy" and p.job.has("scenario"))
	var kinds := {}
	for one: Node3D in busy:
		kinds[one.job["scenario"]["id"]] = true
	_t.check(busy.size() * 4 >= people.size() and busy.size() < people.size() and kinds.size() >= 3,
			"before you have done anything %d of the %d people of the street are busy, with %d kinds of things" % [busy.size(), people.size(), kinds.size()])
	var crowded := 0
	for one: Node3D in busy:
		for other: Node3D in busy:
			if one.get_index() < other.get_index() and one.position.distance_to(other.position) < 0.35 and not one.job.has("loop") and not other.job.has("loop"):
				crowded += 1
	_t.check(crowded == 0, "nobody stands in anybody else (%d do)" % crowded)
	var ids := {}
	for hour: float in [7.0, 13.0, 23.0]:
		_main.day_night.set_time(hour)
		_main.weather.at_once("clear")
		scenarios._on_at = -INF
		scenarios._look_at_the_clock()
		ids[hour] = scenarios._on.map(func(what: Dictionary) -> String: return what["id"])
	_t.check(ids[7.0].has("base.jog") and not ids[23.0].has("base.jog") and ids[23.0].has("bayport.dance_outside") and not ids[13.0].has("bayport.dance_outside") and ids[13.0].has("bayport.sunbathe") and not ids[23.0].has("bayport.sunbathe"),
			"they jog in the morning, lie in the sun by day and dance at night")
	_main.day_night.set_time(13.0)
	_main.weather.at_once("rain")
	var all := Content.kinds("scenarios")
	_t.check(not scenarios.fits_now(all["bayport.sunbathe"]) and scenarios.fits_now(all["base.wait_for_bus"]), "in the rain nobody lies on the beach, and the bus is still waited for")
	_main.weather.at_once("clear")
	await _until(func() -> bool: return scenarios._columns >= 14, 8.0)
	_t.check(scenarios._shore.size() >= 4, "there is a beach by the pier to lie on (%d stretches of it)" % scenarios._shore.size())
	_stand(_main.pier.get_meta("start"))
	_player.global_position.y = (_main.pier.get_meta("start") as Vector3).y + 0.3
	var there: bool = await _until(func() -> bool: return scenarios._visitors.size() >= 4, 6.0)
	_t.check(there and scenarios._visitors.all(func(v: Node3D) -> bool: return v.state == "busy" and not is_nan(v._footing(v.global_position))),
			"come to the pier and people are out there, all of them on dry ground or planks (%d)" % scenarios._visitors.size())


func _bench() -> void:
	await _world([])
	var scenarios: Node = _main.systems["scenarios"]
	var person: Node3D = null
	var spot := {}
	for one: Node3D in _main.npc_root.get_children():
		if one.role != &"pedestrian" or person != null:
			continue
		for place: Dictionary in scenarios.spots(one):
			if place["place"] == "bench":
				person = one
				spot = place
	_t.check(person != null, "somebody has a bench on their round")
	if person == null:
		return
	_stand(spot["at"] + Vector3(4, 0, 4))
	person.position = spot["way"][0] + Vector3(0.5, 0, 0.5)
	person.visible = true
	Engine.time_scale = 4.0
	_t.check(scenarios.begin(Content.kinds("scenarios")["base.sit_on_bench"], spot, person, false) and person.state == "busy" and not scenarios.idle(person), "someone leaves their round for it")
	var sat: bool = await _until(func() -> bool: return person._body.pose == "sit", 15.0)
	_t.check(sat and person.position.distance_to(spot["at"]) < 0.4 and absf(angle_difference(person.rotation.y, spot["yaw"])) < 0.05, "walks round it and sits down on it, looking at the street")
	person._state_time = 0.1
	var left: bool = await _until(func() -> bool: return person.state == "walk" and not person.is_crossing(), 12.0)
	_t.check(left and person._body.pose == "stand" and person.job.is_empty(), "and gets up and goes on with their round")


# --- What they do about you ------------------------------------------------------------------

func _bump() -> void:
	await _world(["reactions"])
	var person := _someone(PAVEMENT + Vector3(0, 0, -2), &"bold")
	var poses: Array[String] = []
	for time in 3:
		person.do({"seconds": 600.0})
		_said.clear()
		# (Walked into, from two metres off.)
		var from: Vector3 = person.position + Vector3(0.0, 0.0, 2.0)
		for step in 12:
			_stand(from + Vector3(0.0, 0.0, -step * 0.2))
			await _t.frames(5)
			if not _said.is_empty():
				break
		await _until(func() -> bool: return person._arrived or person.state == "fight", 1.5)
		poses.append(person.state if person.state == "fight" else person._body.pose)
		_t.check(_said.size() == 1, "walk into someone and they say so (%s)" % [_said])
		_stand(person.position + Vector3(0.0, 0.0, 6.0))
		await _t.frames(170)
	_t.check(poses == ["stand", "talk", "fight"], "once they step aside, again and they argue with you, and a third time it is a fight with someone of that temper (%s)" % [poses])
	_t.check(_main.wanted.stars == 0, "and it is no crime")


## You run up the pavement, and somebody comes the other way: they let you by, and nobody is
## walked into.
func _lets_you_by() -> void:
	await _world(["reactions"])
	var touched: Array[String] = []
	for k in 8:
		var one := _someone(PAVEMENT, &"kind")
		var way: Vector3 = (one._ring[1] - one._ring[0]).normalized()
		one.direction = 1
		one._index = 1
		one.position = one._ring[0] + way * 4.0
		_said.clear()
		var least := INF
		var from: Vector3 = one._ring[0] + way * 20.0 + Vector3(-way.z, 0, way.x) * (0.15 * (k % 4) - 0.2)
		await _t.frames(k)  # (they look round a few times a second)
		for step in 60 * 3:
			_stand(from - way * 7.0 * step / 60.0)
			await _t.frames(1)
			least = minf(least, Vector2(one.global_position.x - _player.global_position.x, one.global_position.z - _player.global_position.z).length())
		if least < 0.6 or not _said.is_empty():
			touched.append("%.2f m, %s" % [least, _said])
		one.free()
	_t.check(touched.is_empty(), "somebody who sees you come running takes a step aside (%s)" % [touched])


## You drive into something with a bang: whoever is near and likes to know looks round at it. A
## touch is nobody's business.
func _heard_a_crash() -> void:
	await _world(["reactions"])
	var car: Node3D = _main.spawn_vehicle("base.sedan", Vector3(54.0, 0.1, 26.0), 0.0, "test:crash")
	await _t.frames(10)
	_player.enter_vehicle(car)
	var one := _someone(PAVEMENT + Vector3(0, 0, -5.0), &"nosy")
	one.do({"seconds": 600.0})
	await _t.frames(3)
	car._crash(3.0, null, Vector3.ZERO)
	await _t.frames(3)
	var calm: bool = one.job.get("face") == null
	car._crash_cool = 0.0
	car._crash(9.0, null, Vector3.ZERO)
	await _t.frames(3)
	_t.check(calm and one.state == "busy" and one.job.get("face") is Node3D and one.job["face"] == car, "a crash has people looking round, a touch does not (%s; %s, %s)" % [calm, one.state, one.job])
	_player.exit_vehicle()
	car.queue_free()


func _whistled_at() -> void:
	await _world(["reactions"])
	_stand(PAVEMENT + Vector3(0, 0, 6))
	var one := _someone(PAVEMENT + Vector3(0, 0, -4), &"nosy")
	one.visible = true
	one.hear(_player.global_position)
	_t.check(one.state == "walk", "nobody in the street minds the sound of steps")
	one.hear(_player.global_position, true)
	var looked: bool = await _until(func() -> bool: return one._arrived, 5.0)
	var ahead: Vector3 = -one.global_transform.basis.z
	_t.check(looked and one.position.z > PAVEMENT.z - 2.0 and ahead.dot((_player.global_position - one.global_position).normalized()) > 0.95, "whistled at, they come a few steps nearer and look")
	var went_on: bool = await _until(func() -> bool: return one.state == "walk", 5.0)
	_t.check(went_on, "and go on with what they were about")


func _friends_of_theirs() -> void:
	await _world(["reactions"])
	_stand(PAVEMENT + Vector3(0, 0, 2))
	var both: Array = [_someone(PAVEMENT + Vector3(0, 0, 0.9), &"bold"), _someone(PAVEMENT + Vector3(0.9, 0, 0.4), &"bold")]
	for who: Node3D in both:
		who.do({"pose": "talk", "seconds": 60.0, "company": both, "face": PAVEMENT + Vector3(0.4, 0, 0.7)})
	await _t.frames(3)
	var hit: Node3D = _player.punch()
	_t.check(hit == both[0] and both.all(func(who: Node3D) -> bool: return who.state == "fight" and who._foe == _player), "hit one of two friends and both of them go for you")


func _film() -> void:
	await _world(["reactions"])
	_stand(PAVEMENT + Vector3(0, 0, 2))
	for one in _main.npc_root.get_children():
		one.queue_free()
	await _t.frames(3)
	var reactions: Node = _main.systems["reactions"]
	var here := _player.global_position
	var does := {}
	for temper: StringName in [&"nosy", &"timid", &"kind", &"bold"]:
		var one := _someone(PAVEMENT + Vector3(0, 0, -6), temper)
		does[temper] = {}
		for n in 24:
			one._back_to_walking()
			reactions.answer(one, "assault", here, _player)
			does[temper][one.job["pose"] if one.state == "busy" else one.state] = true
		one.free()
	_t.check(does[&"nosy"].has("film") and not does[&"timid"].has("film") and does[&"timid"].has("flee"), "who does what about a blow goes by their nature (%s)" % [does])
	reactions._films.clear()
	reactions._now += 60.0
	reactions._this_crime = {"kind": "assault", "where": here, "when": _main.wanted._now, "known": false, "saw": Description.of(_player)}
	var nosy := _someone(PAVEMENT + Vector3(0, 0, -6), &"nosy")
	reactions._does(nosy, {"do": "film", "seconds": [20.0, 20.0]}, "assault", here, _player)
	await _t.frames(60)
	_t.check(nosy._body.pose == "film" and _main.wanted.stars == 0, "a second of film is nothing the police can use")
	var learned: bool = await _until(func() -> bool: return _main.wanted.stars > 0, 5.0)
	_t.check(learned and _main.wanted.description.shirt == Description.of(_player).shirt, "a few more and they know what you look like: %s" % _main.wanted.description.words())
	# Broken off, the film is worth nothing.
	_main.wanted.clear()
	reactions._this_crime = {"kind": "assault", "where": here, "when": _main.wanted._now, "known": false, "saw": Description.of(_player)}
	nosy._back_to_walking()
	reactions._does(nosy, {"do": "film", "seconds": [20.0, 20.0]}, "assault", here, _player)
	await _t.frames(60)
	nosy.flee(here)
	await _t.frames(240)
	_t.check(_main.wanted.stars == 0, "scare them off before that and nobody learns anything")


func _lines() -> void:
	await _world([])
	var reactions: Node = _main.systems["reactions"]
	var one := _someone(_player.global_position + Vector3(2, 0, 0), &"nosy")
	for n in 30:
		reactions._quiet_until = -1.0
		reactions.say(one, "react_film")
	var once := {}
	for text in _said:
		once[text] = true
	_t.check(once.size() == 5 and _said.size() == 5, "nobody says what was only just said: %d lines, %d of them different" % [_said.size(), once.size()])
	reactions._now += reactions.SAID_AGAIN + 1.0
	_t.check(reactions.say(one, "react_film"), "minutes later it may be said again")
	var missing: Array[String] = []
	for key: String in Content.strings["en"]:
		if not Content.strings["id"].has(key):
			missing.append(key)
	_t.check(missing.is_empty(), "every line is there in both languages (%s)" % [missing])


func _remembers() -> void:
	await _world(["reactions"])
	var reactions: Node = _main.systems["reactions"]
	_stand(PAVEMENT + Vector3(0, 0, 2))
	var victim := _someone(PAVEMENT + Vector3(0, 0, 1), &"kind")
	_player.punch()
	await _t.frames(2)
	_t.check(victim.state == "flee" and reactions.holds_against_you(victim) > 0, "someone you hit runs, and holds it against you")
	victim.hang_up()
	victim._back_to_walking()
	victim.position = PAVEMENT + Vector3(0, 0, -6)
	victim.do({"seconds": 600.0})
	reactions._now += 30.0
	_stand(PAVEMENT + Vector3(0, 0, -2))
	var ran: bool = await _until(func() -> bool: return victim.state == "flee", 3.0)
	_t.check(ran, "they know you when you come back, and are off")
	victim._back_to_walking()
	victim.position = PAVEMENT + Vector3(0, 0, -6)
	victim.do({"seconds": 600.0})
	reactions._now += reactions.REMEMBERS + 1.0
	await _t.frames(40)
	_t.check(victim.state == "busy" and reactions.holds_against_you(victim) == 0, "minutes later it is forgotten")


# --- With a gun ------------------------------------------------------------------------------

## A pistol in your hand and up, on whatever is up the street.
func _aim() -> Node:
	var gunplay: Node = _main.systems["gunplay"]
	gunplay.dice.seed = 3
	if not gunplay.has("base.pistol"):
		gunplay.take("base.pistol")
	gunplay.draw(0)
	gunplay.device = &"mouse"
	_main.camera_rig.yaw = 0.0
	_main.camera_rig.pitch = -0.1
	_main.camera_rig.snap_to_target()
	gunplay.hold_aim(true)
	return gunplay


## How often anyone but you has fired, counted in what this returns.
func _shots_of_others() -> Array[int]:
	var count: Array[int] = [0]
	_main.systems["shots"].fired.connect(func(by: Node3D, _muzzle: Vector3, _hits: Array[Dictionary]) -> void:
		if by != _player:
			count[0] += 1)
	return count


func _at_gunpoint() -> void:
	await _world(["reactions"])
	_stand(PAVEMENT + Vector3(0, 0, 6))
	var held := _someone(PAVEMENT, &"kind")
	var behind := _someone(PAVEMENT + Vector3(0, 0, 16), &"kind")
	for one: Node3D in [held, behind]:
		one.do({"seconds": 600.0})
	await _t.frames(5)
	var gunplay := _aim()
	var up: bool = await _until(func() -> bool: return held._body.pose == "hands_up", 1.5)
	_t.check(up and behind._body.pose != "hands_up", "hold a gun on someone and their hands go up; not of whoever stands behind you")
	await _t.frames(300)
	_t.check(held._body.pose == "hands_up" and held.position.distance_to(PAVEMENT) < 0.3, "they stand still for as long as it is on them")
	gunplay.hold_aim(false)
	var ran: bool = await _until(func() -> bool: return held.state == "flee", 4.0)
	_t.check(ran and _said.size() >= 1, "and run once it is not (%s)" % [_said])


func _shot_down() -> void:
	await _world([])
	_stand(PAVEMENT + Vector3(0, 0, 6))
	for one in _main.npc_root.get_children():
		one.queue_free()  # (nobody to tell the police, and no police to take you away)
	_main.wanted._backup_check = INF
	await _t.frames(3)
	var one := _someone(PAVEMENT, &"kind")
	one.do({"seconds": 600.0})
	await _t.frames(5)
	var shots: Node3D = _main.systems["shots"]
	var dice := RandomNumberGenerator.new()
	dice.seed = 2
	var ran := false
	var fired := 0
	while one.state != "down" and fired < 12:
		var from := _player.global_position + Vector3.UP * 1.4
		shots.fire(_player, Content.weapons["base.pistol"], from, (HitVolumes.chest(one) - from).normalized(), 0.0, dice)
		fired += 1
		ran = ran or one.state == "flee"
		await _t.frames(6)
	_t.check(one.state == "down" and one.hurt_badly and ran and fired > 1, "someone shot at runs, and is down after %d shots" % fired)
	var out := _someone(PAVEMENT + Vector3(0.5, 0, 2), &"kind")
	out.take_hit(500.0, null)
	_t.check(out.state == "down" and not out.hurt_badly, "someone knocked out will come round")
	var again := _someone(PAVEMENT + Vector3(-0.5, 0, 2), &"kind")
	again.take_hit(500.0, null)
	again.struck_by_shot(&"torso", 20.0, null, again.position)
	_stand(one.global_position + Vector3(0, 0, 4))
	_main.wanted.clear()
	_main.wanted._backup_check = INF
	Engine.time_scale = 4.0
	await _until(func() -> bool: return not is_instance_valid(out) or out.state != "down", 40.0)
	await _t.frames(30)
	var here: bool = [one, out, again].all(func(who: Variant) -> bool: return is_instance_valid(who))
	_t.check(here, "all three are still there")
	if not here:
		return
	_t.check(out.state != "down" and one.state == "down" and again.state == "down", "and does; who has been shot does not, nor who is shot lying there (%s, %s, %s)" % [out.state, one.state, again.state])


# --- Who comes -------------------------------------------------------------------------------

func _ambulance() -> void:
	await _world(["emergency"])
	var emergency: Node = _main.systems["emergency"]
	_stand(PAVEMENT + Vector3(0, 0, 8))
	var hurt := _someone(PAVEMENT, &"kind")
	var passer_by := _someone(PAVEMENT + Vector3(0, 0, -9), &"timid")
	passer_by.do({"seconds": 600.0})
	hurt.struck_by_shot(&"torso", 500.0, null, hurt.position)
	_t.check(hurt.state == "down" and hurt.hurt_badly, "someone shot is down, and stays down")
	Engine.time_scale = 4.0
	var rang: bool = await _until(func() -> bool: return _main.npc_root.get_children().any(func(p: Node) -> bool: return p.state == "busy" and p._body.pose == "phone"), 8.0)
	_t.check(rang, "a passer-by stops and rings for an ambulance")
	var sent: bool = await _until(func() -> bool: return not emergency.trips.is_empty(), 20.0)
	_t.check(sent, "and one sets out")
	if not sent:
		return
	var trip: RefCounted = emergency.trips[0]
	var gap: float = trip.car.global_position.distance_to(_player.global_position)
	_t.check(gap > 60.0 and trip.car.siren_on() and trip.car.vehicle_id == "base.ambulance", "from a street you cannot see (%.0f m off), siren on" % gap)
	var held: Vector2i = _main.traffic._held()
	trip.car.on_call = false
	_t.check(_main.traffic._held() - held == Vector2i(1, 0), "and is not one of the cars the streets have room for")
	trip.car.on_call = true
	var here: bool = await _until(func() -> bool: return trip.stage != "driving", 80.0)
	gap = trip.car.global_position.distance_to(hurt.global_position)
	_t.check(here and trip.crew.size() == 2 and gap < 24.0, "it comes by the streets to %.0f m from them, and two get out" % gap)
	var kneel: bool = await _until(func() -> bool: return trip.crew.size() == 2 and trip.crew.all(func(who: Node3D) -> bool: return who._body.pose == "kneel"), 25.0)
	_t.check(kneel, "kneel down by them")
	var chest: Vector3 = load("res://core/hit_volumes.gd").chest(hurt)
	var beside: Array = trip.crew.map(func(who: Node3D) -> float: return snappedf(Vector2(who.global_position.x - chest.x, who.global_position.z - chest.z).length(), 0.01))
	_t.check(beside.all(func(far: float) -> bool: return far > 0.3 and far < 1.3), "beside their chest, however they have come to lie (%s m)" % [beside])
	hurt.health = -100.0  # (as bad as it gets: this one goes to hospital)
	var carried: bool = await _until(func() -> bool: return trip.stage == "loading" and hurt.global_position.y > 0.6, 25.0)
	_t.check(carried and trip.stretcher != null, "lift them up between the two of them")
	var done: bool = await _until(func() -> bool: return trip.stage == "leaving", 60.0)
	_t.check(done and (not is_instance_valid(hurt) or hurt.is_queued_for_deletion()), "take them to the car, and get in")
	await _t.frames(3)
	_t.check(emergency.get_child_count() == 0 and not trip.car.siren_on(), "and it drives off without a siren")
	_stand(Vector3(148.5, 0.2, 148.5))
	var gone: bool = await _until(func() -> bool: return emergency.trips.is_empty(), 90.0)
	_t.check(gone, "and is off the road once nobody can see it")


func _fire_truck() -> void:
	await _world(["emergency"])
	var emergency: Node = _main.systems["emergency"]
	var car: Node3D = null
	for one in _t.get_tree().get_nodes_in_group("vehicle"):
		if one.vehicle_id == "base.hatchback":
			car = one
	_stand(car.global_position + Vector3(14, 0.0, 0))
	car.set_condition(10.0)
	await _t.frames(10)
	_t.check(car.damage._fire != null, "a car is on fire")
	Engine.time_scale = 4.0
	var sent: bool = await _until(func() -> bool: return not emergency.trips.is_empty(), 25.0)
	_t.check(sent and emergency.trips[0].kind == "fire" and emergency.trips[0].car.vehicle_id == "base.fire_truck", "a fire truck sets out")
	if not sent:
		return
	var trip: RefCounted = emergency.trips[0]
	var hosed: bool = await _until(func() -> bool: return trip.stage == "working", 110.0)
	_t.check(hosed and trip.crew.size() == 2 and trip.crew.all(func(who: Node3D) -> bool: return who.has_node("Water") and who._body.get_meta(&"prop", "") == "hose"), "two of them turn their hoses on it")
	var out: bool = await _until(func() -> bool: return car.damage._fire == null, 15.0)
	_t.check(out, "and it is out")


# --- What happens by itself ------------------------------------------------------------------

func _set_up(id: String) -> bool:
	var events: Node = _main.systems["events"]
	events._next_in = INF
	return events.begin(Content.kinds("events")[id], {"at": PAVEMENT, "yaw": PI * 0.5})


func _snatched_bag() -> void:
	await _world(["events"])
	var events: Node = _main.systems["events"]
	_stand(PAVEMENT + Vector3(0, 0, 34))
	var purse := GameState.money
	_set_up("base.snatched_bag")
	var thief: Node3D = events.people["thief"]
	await _t.frames(30)
	_t.check(thief.state == "busy" and thief.is_in_group("fair_game"), "a bag is snatched, up the street from you")
	_stand(PAVEMENT + Vector3(0, 0, 18))
	var ran: bool = await _until(func() -> bool: return thief.state == "flee", 4.0)
	_t.check(ran and thief._body.get_meta(&"prop", "") == "bag", "come near and the thief runs, bag in hand")
	for n in 60:
		if events.stage != "chase":
			break
		_stand(thief.global_position + Vector3(0.4, 0.0, 0.4))
		await _t.frames(2)
	_t.check(GameState.carrying == "base.handbag" and thief._body.pose == "hands_up", "catch him: hands up, and the bag is yours to give back (%s, %s)" % [GameState.carrying, thief._body.pose])
	_stand(events.people["victim"].global_position + Vector3(0.0, 0.0, 1.4))
	await _until(func() -> bool: return events.ended != "", 4.0)
	_t.check(events.ended == "given_back" and GameState.money == purse + 30 and GameState.carrying == "", "there is something in it for you (%s, %+d)" % [events.ended, GameState.money - purse])
	_t.check(_main.wanted.stars == 0 and events._mark == null, "it is no crime, and the dot is gone")


func _broken_down() -> void:
	await _world(["events"])
	var events: Node = _main.systems["events"]
	_stand(PAVEMENT + Vector3(0, 0, 14))
	_set_up("base.broken_down")
	var car: Node3D = events.cars[0]
	var where := car.global_position
	await _t.frames(60)
	_t.check(car.global_position.distance_to(where) < 0.2, "a car stands at the kerb and will not start")
	_stand(events.people["driver"].global_position + Vector3(0.0, 0.0, 1.6))
	Engine.time_scale = 4.0
	var won: bool = await _until(func() -> bool: return events.ended == "runs", 12.0)
	_t.check(won, "stay and lend a hand, and it does")
	_stand(PAVEMENT + Vector3(0, 0, 14))
	var drove: bool = await _until(func() -> bool: return is_instance_valid(car) and car.global_position.distance_to(where) > 6.0, 25.0)
	_t.check(drove and events.people.is_empty(), "the driver gets in and is on the way")


func _lost_tourist() -> void:
	await _world(["events"])
	var events: Node = _main.systems["events"]
	_stand(PAVEMENT + Vector3(0, 0, 14))
	_set_up("base.lost_tourist")
	var tourist: Node3D = events.people["tourist"]
	await _t.frames(20)
	_stand(PAVEMENT + Vector3(0, 0, 1.4))
	var asked: bool = await _until(func() -> bool: return events._goal_mark != null, 4.0)
	_t.check(asked and events._goal_mark.is_in_group("objective"), "someone lost asks the way, and it is on your map")
	if not asked:
		return
	_stand(PAVEMENT + Vector3(0, 0, 9))
	var came: bool = await _until(func() -> bool: return tourist.global_position.distance_to(_player.global_position) < 2.8, 8.0)
	_t.check(came, "they come along with you")
	var goal: Vector3 = events._goal_mark.global_position
	tourist.position = goal
	_stand(goal + Vector3(1, 0, 0))
	var won: bool = await _until(func() -> bool: return events.ended == "there", 4.0)
	_t.check(won, "and are where they wanted to be")
	_set_up("base.escaped_dog")
	_t.check(events.dog != null and events.dog.owner_of == null, "a dog is loose")
	_stand(Vector3(148.5, 0.2, 148.5))
	await _until(func() -> bool: return events.now_on.is_empty(), 4.0)
	_t.check(events.ended == "passed" and events.dog == null, "go another way, and it is none of your business")


# --- Whose streets they are ------------------------------------------------------------------

func _corner() -> RefCounted:
	var gangs: Node = _main.systems["gangs"]
	gangs._try_in = INF
	return gangs.stand_at(LANTERNS, Vector3(59.7, 0.15, 125.0), Vector3.RIGHT)


func _warned_off() -> void:
	await _world(["reactions", "gangs"])
	var gangs: Node = _main.systems["gangs"]
	var kinds := Content.kinds("gangs")
	_t.check(kinds.size() >= 2 and gangs.turf_at(Vector3(80, 0, 130), Vector2i(1, 2)) == LANTERNS and gangs.turf_at(Vector3(20, 0, 20), Vector2i(0, 0)) == "", "some streets are somebody's, and some are nobody's")
	_stand(Vector3(59.7, 0.2, 142.0))
	var corner := _corner()
	await _t.frames(20)
	_t.check(corner.members.size() >= 3 and corner.members.all(func(m: Node3D) -> bool: return m.state == "busy" and m._body.shirt in kinds[LANTERNS]["shirts"]), "%d of them stand on a corner, in their colours" % corner.members.size())
	_stand(Vector3(59.7, 0.2, 128.0))
	var warned: bool = await _until(func() -> bool: return corner.mood == "warned", 2.0)
	_t.check(warned and _said.size() == 1, "come close and they tell you to move on (%s)" % [_said])
	_stand(Vector3(59.7, 0.2, 142.0))
	await _until(func() -> bool: return corner.mood == "idle", 2.0)
	_t.check(corner.mood == "idle" and corner.members.all(func(m: Node3D) -> bool: return m.state == "busy") and gangs.of_you(LANTERNS) == 0.0, "do, and that is the end of it")
	corner.quiet_until = 0.0
	_stand(Vector3(59.7, 0.2, 128.0))
	Engine.time_scale = 4.0
	var twice: bool = await _until(func() -> bool: return corner.mood == "warned_twice", 9.0)
	var fought: bool = await _until(func() -> bool: return corner.mood == "fight", 8.0)
	var at_you: int = corner.members.filter(func(m: Node3D) -> bool: return m.state == "fight" and m._foe == _player).size()
	_t.check(twice and fought and at_you >= 2 and at_you <= gangs.AT_ONCE, "stay, and after a second warning %d of them come at you together" % at_you)
	var hurt: bool = await _until(func() -> bool: return GameState.health < 100.0, 8.0)
	_t.check(hurt, "and it hurts")
	Engine.time_scale = 1.0
	GameState.health = 100.0
	_stand((corner.members[0] as Node3D).global_position + Vector3(0.0, 0.0, 0.9))
	_player._punch_cool = 0.0
	var hit: Node3D = _player.punch()
	_t.check(hit != null and gangs.of_you(LANTERNS) < 0.0 and gangs.of_you(KILN_CREW) > 0.0, "hit back and they think less of you, and their rivals more (%.0f, %.0f)" % [gangs.of_you(LANTERNS), gangs.of_you(KILN_CREW)])
	var kept: Dictionary = JSON.parse_string(JSON.stringify(gangs.save()))
	var was: float = gangs.of_you(LANTERNS)
	gangs.restore({})
	_t.check(gangs.of_you(LANTERNS) == 0.0 and gangs.save().is_empty(), "a new game knows nothing of it")
	gangs.restore(kept)
	_t.check(is_equal_approx(gangs.of_you(LANTERNS), was), "a saved one does")


func _with_you() -> void:
	await _world(["reactions", "gangs"])
	var gangs: Node = _main.systems["gangs"]
	gangs.moved(LANTERNS, 60.0)
	_stand(Vector3(59.7, 0.2, 131.0))
	var corner := _corner()
	await _t.frames(10)
	_t.check(corner.mood == "idle", "friends of yours do not send you away")
	var brute := _someone(Vector3(59.7, 0.15, 133.5), &"bold")
	brute.confront(_player)
	var helped: bool = await _until(func() -> bool: return corner.members.any(func(m: Node3D) -> bool: return m.state == "fight" and m._foe == brute), 3.0)
	_t.check(helped, "and do not stand by while someone goes for you")
	await _world(["reactions", "gangs"])
	gangs = _main.systems["gangs"]
	gangs.moved(LANTERNS, -60.0)
	_stand(Vector3(59.7, 0.2, 135.0))
	corner = _corner()
	var at_once: bool = await _until(func() -> bool: return corner.mood == "fight", 2.0)
	_t.check(at_once, "enemies of yours do not bother with a warning")


func _armed_corner() -> void:
	await _world(["reactions", "gangs"])
	var gangs: Node = _main.systems["gangs"]
	_stand(Vector3(59.7, 0.2, 142.0))
	var corner := _corner()
	for i in corner.members.size():
		corner.members[i].arm("base.pistol")
		corner.members[i].gun.dice.seed = 3 + i
	await _t.frames(30)
	_t.check(corner.members.all(func(m: Node3D) -> bool: return m.gun.hands.held == ""), "whoever of a gang has a gun does not show it")
	var count := _shots_of_others()
	var target: Node3D = corner.members[0]
	_stand(target.global_position + Vector3(0, 0, 8))
	var gunplay := _aim()
	var fought: bool = await _until(func() -> bool: return corner.mood == "fight", 2.0)
	var out: Array = corner.members.filter(func(m: Node3D) -> bool: return m.state == "fight" and m.gun.hands.held == "base.pistol")
	_t.check(fought and out.size() >= 2 and gangs.of_you(LANTERNS) < 0.0, "hold a gun on one of them and %d draw theirs" % out.size())
	gunplay.hold_aim(false)
	GameState.health = 100.0
	var hurt: bool = await _until(func() -> bool: return GameState.health < 100.0, 15.0)
	_t.check(hurt and count[0] > 0, "they fire, and it hurts (%d shots, %.0f health left)" % [count[0], GameState.health])
	GameState.health = 100.0
	var fighting: Array = corner.members.filter(func(m: Node3D) -> bool: return m.state == "fight")
	_t.check(not fighting.is_empty(), "it goes on until one side has had enough")
	if fighting.is_empty():
		return
	var one: Node3D = fighting[0]
	one.struck_by_shot(&"torso", 500.0, _player, one.global_position)
	await _t.frames(3)
	var lies: Array = _t.get_tree().get_nodes_in_group("interactable").filter(func(node: Node) -> bool: return node.get("id") == "base.pistol" and node.get("loaded") != null)
	_t.check(one.state == "down" and one.gun == null and lies.size() == 1, "bring one down and the gun lies there (%d)" % lies.size())


func _armed_robbery() -> void:
	await _world(["reactions", "events"])
	var events: Node = _main.systems["events"]
	_stand(PAVEMENT + Vector3(0, 0, 34))
	_set_up("base.robbery")
	var robber: Node3D = events.people["robber"]
	var lookout: Node3D = events.people["lookout"]
	var victim: Node3D = events.people["victim"]
	robber.gun.dice.seed = 4
	await _t.frames(40)
	_t.check(robber.gun.hands.held == "base.pistol" and robber._body.pose == "aim_one" and victim._body.pose == "hands_up", "a robbery: a gun, and hands up before it")
	var purse := GameState.money
	var count := _shots_of_others()
	_stand(Vector3(robber.global_position.x, 0.2, robber.global_position.z + 9.0))
	var gunplay := _aim()
	var both: bool = await _until(func() -> bool: return robber.state == "fight" and lookout.state == "flee", 4.0)
	_t.check(both, "hold a gun on them: whoever has one turns it on you, whoever has none runs (%s, %s)" % [robber.state, lookout.state])
	gunplay.hold_aim(false)
	var fired: bool = await _until(func() -> bool: return count[0] > 0, 8.0)
	_t.check(fired, "and he fires")
	GameState.health = 100.0
	robber.struck_by_shot(&"torso", 500.0, _player, robber.global_position)
	var won: bool = await _until(func() -> bool: return events.ended == "saved", 3.0)
	_t.check(won and GameState.money == purse + 60, "bring him down and there is something in it for you (%s, %+d)" % [events.ended, GameState.money - purse])


# --- What it costs ---------------------------------------------------------------------------

## Someone busy costs no more than someone walking, and the five systems next to nothing a
## frame. (Beside each other, in one run: how fast the machine is does not come into it.)
func _cost() -> void:
	Engine.time_scale = 1.0
	_main = await _t.world(true)
	_player = _main.player
	await _t.frames(120)
	var took := {"walk": 0.0, "busy": 0.0}
	var steps := {"walk": 0, "busy": 0}
	for one: Node3D in _main.npc_root.get_children():
		if one.role != &"pedestrian" or not steps.has(one.state) or one.job.has("after"):
			continue
		one.visible = true
		var doing: String = one.state
		var from := Time.get_ticks_usec()
		for n in 200:
			one._check_timer = 1.0  # (awake, wherever the camera is)
			one._process(1.0 / 600.0)
		took[doing] += Time.get_ticks_usec() - from
		steps[doing] += 200
	var walk: float = took["walk"] / maxi(1, steps["walk"])
	var busy: float = took["busy"] / maxi(1, steps["busy"])
	print("STREET_LIFE a step of someone walking %.1f us, of someone busy %.1f us" % [walk, busy])
	_t.check(steps["busy"] > 0 and busy < walk * 1.5, "someone busy costs about what someone walking does")
	var all := 0.0
	for system: String in _t.STREET_LIFE:
		var worst := 0
		var sum := 0
		for n in 1200:
			var from := Time.get_ticks_usec()
			_main.systems[system]._process(1.0 / 60.0)
			var it := Time.get_ticks_usec() - from
			sum += it
			worst = maxi(worst, it)
		all += sum / 1200.0
		print("STREET_LIFE %s: %.1f us a frame, %d us at worst" % [system, sum / 1200.0, worst])
	_t.check(all < 60.0 * walk, "all five systems together cost less than %d people walking (%.0f us)" % [60, all])
