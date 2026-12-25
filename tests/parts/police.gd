extends RefCounted
## Crimes and the police: core/crimes.gd, core/wanted.gd and who phones it in
## (core/person.gd). On the street along x = 0, with nobody about but who each check puts
## there, and no traffic.

const Crimes := preload("res://core/crimes.gd")
const Description := preload("res://core/description.gd")
const PersonScript := preload("res://core/person.gd")
const HERE := Vector3(2.5, 0.1, 40)

var t: Node
var main: Node
var wanted: Node
var player: Node3D
var said: Array[String] = []
var crimes: Array[String] = []


func run(p_t: Node) -> void:
	t = p_t
	main = await t.world()
	wanted = main.wanted
	player = main.player
	GameState.subtitle.connect(_on_said)
	GameState.crime.connect(_on_crime)
	_empty_the_town()
	_the_table()
	await _phoned_in()
	await _stopped()
	await _threatened()
	await _out_of_view()
	await _officer()
	await _parked_car()
	await _at_the_wheel()
	await _hit_and_run()
	_what_fits()
	await _known_again()
	await _another_shirt()
	await _another_way_to_travel()
	await _another_colour()
	await _told_what_was_seen()
	await _missed_car()
	await _home_to_the_pavement()
	GameState.subtitle.disconnect(_on_said)
	GameState.crime.disconnect(_on_crime)
	Input.action_release("move_forward")


func _on_said(_speaker: String, text: String) -> void:
	said.append(text)


func _on_crime(kind: String, _where: Vector3, _by: Node) -> void:
	crimes.append(kind)


func _empty_the_town() -> void:
	main.traffic.set_process(false)
	if main.highway:
		main.highway.set_process(false)
	for car in t.get_tree().get_nodes_in_group("on_wheels"):
		car.traffic.retire(car)
	for one in t.get_tree().get_nodes_in_group("npc"):
		if not one.posted():
			one.free()


## Everyone gone, nothing known, you on foot at HERE.
func _afresh() -> void:
	wanted.clear()
	wanted._backup_check = INF
	wanted._speeding_cool = 0.0
	for one in t.get_tree().get_nodes_in_group("npc"):
		if not one.posted():
			one.free()
	if player.vehicle:
		player.exit_vehicle()
	player.get_up()
	player.global_position = HERE
	player.velocity = Vector3.ZERO
	player._punch_cool = 0.0
	GameState.health = GameState.MAX_HEALTH
	GameState.wear("blue")
	main.camera_rig.snap_to_target()
	said.clear()
	crimes.clear()
	await t.frames(3)


func _someone(at: Vector3) -> Node3D:
	var one: Node3D = t._stander(at)
	one.fighter = false
	one._back_to_walking()
	one.set_process(true)
	return one


## An officer who stands where they are put, looking `toward`.
func _officer_at(at: Vector3, toward: Vector3) -> Node3D:
	var cop: Node3D = main.spawn_cop_at(at)
	cop.set_process(false)
	cop.look_at(cop.global_position + toward, Vector3.UP)
	return cop


## Seconds until it is so (INF: not within `most`).
func _until(most: float, so: Callable) -> float:
	for i in int(most * 60.0):
		if so.call():
			return i / 60.0
		await t.get_tree().physics_frame
	return INF


func _radioed(key: String) -> bool:
	return said.any(func(line: String) -> bool: return line.contains(Content.t(key)))


func _the_table() -> void:
	var without: Array = []
	for kind: String in Crimes.TABLE:
		var crime: Dictionary = Crimes.TABLE[kind]
		for language: String in ["en", "id"]:
			var words: Dictionary = Content.strings[language]
			if not words.has("radio_" + crime["words"]) or (crime["reported"] > 0.0 and not words.has("call_" + crime["words"])):
				without.append("%s in %s" % [kind, language])
	var colours := {}
	for id: String in Content.vehicles:
		var paints: Array = Content.vehicles[id].get("paints", [""])
		var called := {}
		for paint: String in paints:
			var colour: String = Description.paint_of(Content.vehicles[id], paint)
			colours[colour] = true
			called[Content.strings["en"].get("color_" + colour, colour)] = true
		if called.size() < paints.size():
			without.append("%s, two of whose colours are called the same" % id)
	for shirt: String in ["blue"] + Content.items.values().map(func(item: Dictionary) -> String: return item.get("effects", {}).get("outfit", {}).get("shirt", "blue")):
		colours[shirt] = true
	for colour: String in colours:
		for language: String in ["en", "id"]:
			if not Content.strings[language].has("color_" + colour):
				without.append("the colour %s in %s" % [colour, language])
	t.check(without.is_empty(), "callers and the radio have words for every crime, and for every colour of shirt and vehicle, in both languages (without: %s)" % [without])


## A punch in front of someone 12 m off, and someone else too far off to see it.
func _phoned_in() -> void:
	await _afresh()
	var witness := _someone(HERE + Vector3(5, 0, -12))
	var elsewhere := _someone(Vector3(40, 0.15, 44.5))
	elsewhere.cross_chance = 0.0
	var hit := _someone(HERE + Vector3(0, 0, -1.2))
	player.set_facing(0.0)
	await t.frames(3)
	player.punch()
	hit.free()  # (whoever was hit would phone too)
	var at_once: int = wanted.stars
	var strayed := {}
	var from: Vector3 = elsewhere.global_position
	var walked_from := Engine.get_physics_frames()
	var phoned: float = await _until(12.0, func() -> bool:
		strayed[elsewhere.state] = true
		return witness.state == "call")
	var walked: float = from.distance_to(elsewhere.global_position) / ((Engine.get_physics_frames() - walked_from) / 60.0)
	var clear_by: float = witness.global_position.distance_to(HERE)
	var with_phone: Array = [witness._body.phoning, witness._body._phone != null and witness._body._phone.visible]
	var told: float = await _until(12.0, func() -> bool:
		strayed[elsewhere.state] = true
		return wanted.stars > 0)
	t.check(at_once == 0 and phoned > 2.0 and phoned < 6.0 and clear_by > 12.0 and with_phone == [true, true] and told > 4.0 and told < 8.0 and wanted.stars == 1,
			"a punch seen by a passer-by: no star at once, they get clear (%.0f m off) and take out a phone after %.1f s, and %.1f s on the police know (%d stars; %s)" % [clear_by, phoned, told, wanted.stars, with_phone])
	t.check(said.has(Content.t("call_assault")), "and you hear them call (%s)" % [said])
	await t.frames(90)
	t.check(_radioed("radio_assault") and witness.state == "walk" and not witness._body.carrying, "then the radio; and they put the phone away and walk on (%s, %s)" % [said, witness.state])
	t.check(strayed.keys() == ["walk"] and elsewhere.reports.is_empty() and absf(walked - elsewhere.speed) < 0.1, "someone who saw nothing walked on throughout, at their own pace (%s, %.2f m/s for %.2f)" % [strayed.keys(), walked, elsewhere.speed])


func _stopped() -> void:
	await _afresh()
	var witness := _someone(HERE + Vector3(5, 0, -12))
	GameState.report_crime("assault", player.global_position, player)
	var phoned: float = await _until(12.0, func() -> bool: return witness.state == "call")
	witness.take_hit(500.0, player)
	await t.frames(480)
	t.check(phoned < 12.0 and witness.state == "down" and wanted.stars == 0 and not witness._body._phone.visible, "knock them down while they are on the phone and nobody ever knows (%s, %d stars)" % [witness.state, wanted.stars])


func _threatened() -> void:
	await _afresh()
	var witness := _someone(HERE + Vector3(5, 0, -12))
	GameState.report_crime("assault", player.global_position, player)
	await _until(12.0, func() -> bool: return witness.state == "call")
	var first: Vector3 = witness.global_position
	await t.frames(60)
	player.global_position = first + Vector3(0, 0.1, 4)
	await t.frames(10)
	var ran: String = witness.state
	var again: float = await _until(12.0, func() -> bool: return witness.state == "call")
	var off: float = witness.global_position.distance_to(player.global_position)
	var told: float = await _until(12.0, func() -> bool: return wanted.stars > 0)
	t.check(ran == "flee" and again < 12.0 and off > PersonScript.CALL_ROOM and told > 4.0 and told < 12.0,
			"walk up to someone on the phone and they run; %.0f m off they start the call again, and get through (%s, after %.1f s and %.1f s more)" % [off, ran, again, told])


func _out_of_view() -> void:
	await _afresh()
	# Round the corner of the block: you on its one side, they on the other.
	var at := Vector3(7.5, 0.15, 35.5)
	var hidden := Vector3(22, 0.15, 44.5)
	player.global_position = hidden + Vector3.UP * 0.1
	await t.frames(2)
	var witness := _someone(at)
	GameState.report_crime("assault", player.global_position, player)
	t.check(not wanted._clear_line(at, hidden) and witness.state == "flee" and witness.reports.is_empty(), "someone %.0f m off with a building between hears trouble and runs, but saw nothing to report (%s)" % [at.distance_to(hidden), witness.state])


func _officer() -> void:
	await _afresh()
	var witness := _someone(HERE + Vector3(5, 0, -12))
	_officer_at(HERE + Vector3(0, 0, -20), Vector3.BACK)
	GameState.report_crime("assault", player.global_position, player)
	t.check(wanted.stars == 1 and witness.reports.is_empty(), "an officer who sees it knows at once, and nobody else phones (%d stars)" % wanted.stars)
	await _afresh()
	_officer_at(HERE + Vector3(0, 0, -45), Vector3.FORWARD)
	GameState.report_crime("assault", player.global_position, player)
	var quiet: int = wanted.stars
	GameState.report_crime("car_alarm", player.global_position, player)
	t.check(quiet == 0 and wanted.stars == 1, "45 m off with their back to you they miss a blow and hear an alarm (%d, then %d stars)" % [quiet, wanted.stars])


func _parked_car() -> void:
	await _afresh()
	var car: Node3D = t._first_vehicle("base.hatchback")
	car.global_transform = car.home
	car.security._locks = false
	car.security.set_window(false)
	var witness := _someone(car.global_position + Vector3(0, 0, 10))
	player.global_position = car.global_position + car.global_transform.basis.x * 1.6
	await t.frames(3)
	car.interact(player)
	var in_after: float = await _until(4.0, func() -> bool: return player.vehicle == car)
	await t.frames(2)
	t.check(in_after < 4.0 and crimes == ["car_theft"] and witness.reports.size() == 1 and wanted.stars == 0, "get into someone's parked car, open as it is, and a passer-by has a theft to report (%s)" % [crimes])
	player.exit_vehicle()
	car.global_position += Vector3(0, 0, 12)
	await t.frames(5)
	car.interact(player)
	await _until(4.0, func() -> bool: return player.vehicle == car)
	t.check(player.vehicle == car and crimes == ["car_theft"], "the same car again, where you left it, is no new theft (%s)" % [crimes])


func _at_the_wheel() -> void:
	await _afresh()
	var target: Node3D = t._first_vehicle("base.hatchback")
	target.global_position = Vector3(-3, 0.3, 30)
	target.rotation.y = 0.0
	var car: Node3D = main.spawn_vehicle("base.hatchback", Vector3(-3, 0.3, 36), 0.0, "test:ram")
	await t.frames(30)
	player.enter_vehicle(car)
	car.speed = 4.0
	await t.frames(150)
	var bumped: Array = crimes.duplicate()
	car.global_position = Vector3(-3, 0.3, 41)
	car.speed = 12.0
	Input.action_press("move_forward")
	await _until(3.0, func() -> bool: return not crimes.is_empty())
	Input.action_release("move_forward")
	car.speed = 0.0
	t.check(bumped.is_empty() and crimes.has("damage"), "drive into a parked car hard and it is damage; a bump at 4 m/s is not (%s, then %s)" % [bumped, crimes])
	# Past an officer.
	wanted.clear()
	wanted._backup_check = INF
	crimes.clear()
	target.global_position = Vector3(-3, 0.3, -40)
	car.global_position = Vector3(2.8, 0.3, 40)
	car.repair()
	_officer_at(Vector3(7.5, 0.15, 25), Vector3.BACK)
	var limit: float = wanted.speed_limit(car.global_position)
	for i in 40:
		car.speed = limit - 2.0
		car.global_position = Vector3(2.8, car.global_position.y, 40)
		await t.get_tree().physics_frame
	var under: Array = crimes.duplicate()
	for i in 40:
		car.speed = limit + 2.0
		car.global_position = Vector3(2.8, car.global_position.y, 40)
		await t.get_tree().physics_frame
	var once: Array = [crimes.duplicate(), wanted.stars, wanted.heat > 0.4]
	wanted._speeding_cool = 0.0
	for i in 40:
		car.speed = limit + 2.0
		car.global_position = Vector3(2.8, car.global_position.y, 40)
		await t.get_tree().physics_frame
	car.speed = 0.0
	t.check(under.is_empty() and once == [["speeding"], 0, true] and wanted.stars == 1,
			"past an officer at %.0f m/s nothing, at %.0f a mark against you, and again soon after a star (%s, %s, %d stars)" % [limit - 2.0, limit + 2.0, under, once, wanted.stars])
	player.exit_vehicle()
	car.queue_free()


func _hit_and_run() -> void:
	await _afresh()
	t._first_vehicle("base.hatchback").global_position = Vector3(-3, 0.3, -60)
	var car: Node3D = main.spawn_vehicle("base.hatchback", Vector3(-3, 0.3, 44), 0.0, "test:run")
	var victim := _someone(Vector3(-3, 0, 30))
	victim.set_process(false)
	await t.frames(2)
	await t._run_at(player, car, Vector3(-3, 0, 44), Vector3(0, 0, -1), 12.0, victim, true)
	victim.set_process(true)
	await t.frames(480)
	var stayed: Array = [victim.state != "thrown", victim.reports.size(), wanted.stars]
	player.global_position = Vector3(-3, 0.2, 100)
	var told: float = await _until(25.0, func() -> bool: return wanted.stars > 0)
	await t.frames(90)
	t.check(stayed == [true, 0, 0] and told < 25.0 and wanted.stars == 1 and _radioed("radio_hit_and_run"),
			"run someone over with nobody else there: stay by them and nobody phones; leave, and they do once they are up (%s; %d stars %.1f s after you left)" % [stayed, wanted.stars, told])
	car.queue_free()


func _look(shirt: String, ride: String, paint := "") -> RefCounted:
	var look := Description.new()
	look.shirt = shirt
	look.ride = ride
	look.paint = paint
	return look


func _what_fits() -> void:
	var red_on_foot := _look("red", "foot")
	var on_foot: Array = [red_on_foot.fits(_look("red", "foot"), 200.0), red_on_foot.fits(_look("green", "foot"), 1.0),
			red_on_foot.fits(_look("", "base.hatchback", "silver"), 10.0), red_on_foot.fits(_look("", "base.hatchback", "silver"), 60.0)]
	var silver_car := _look("", "base.hatchback", "silver")
	var by_car: Array = [silver_car.fits(_look("", "base.hatchback", "silver"), 200.0), silver_car.fits(_look("", "bayport.taxi", "taxi_yellow"), 1.0),
			silver_car.fits(_look("blue", "foot"), 10.0), silver_car.fits(_look("blue", "foot"), 60.0)]
	t.check(on_foot == [1.0, 0.0, 0.5, 0.0] and by_car == [1.0, 0.0, 0.5, 0.0],
			"told of a red shirt on foot: red fits, green doesn't, a car might only close by; told of a silver hatchback: one like it fits, a taxi doesn't, someone on foot might only close by (%s, %s)" % [on_foot, by_car])


## Wanted, as you look now, last seen here, and since then out of sight.
func _wanted_and_gone(stars: int) -> void:
	wanted.heat = wanted.STAR_HEAT[stars - 1]
	wanted._set_stars(stars)
	wanted.spotted()
	wanted._sure = 0.0
	wanted.seen = false


func _known_again() -> void:
	var took: Array = []
	for gap in [30.0, 2.0]:
		await _afresh()
		_wanted_and_gone(1)
		_officer_at(HERE + Vector3(0, 0, -gap), Vector3.BACK)
		took.append(await _until(6.0, func() -> bool: return wanted.seen))
	t.check(took[0] > 1.0 and took[0] < 3.0 and took[1] > 0.3 and took[1] < 1.2 and took[1] < took[0],
			"back in sight and looking as they were told, an officer knows you after a moment: %.1f s at 30 m, %.1f s at 2 m" % took)


func _another_shirt() -> void:
	# Changed with nobody looking.
	await _afresh()
	_wanted_and_gone(2)
	GameState.wear("green")
	var starred: float = await _until(12.0, func() -> bool: return wanted.stars == 1)
	_officer_at(HERE + Vector3(0, 0, -8), Vector3.BACK)
	var known: float = await _until(5.0, func() -> bool: return wanted.seen)
	await t.frames(1)
	t.check(starred > 3.0 and starred < 8.0 and known == INF and _radioed("radio_no_match"), "change your shirt with nobody looking: a star goes after %.1f s, and an officer 8 m off looks straight at you for 5 s without knowing you (%s)" % [starred, said])
	# In front of them.
	await _afresh()
	_wanted_and_gone(2)
	_officer_at(HERE + Vector3(0, 0, -8), Vector3.BACK)
	await _until(5.0, func() -> bool: return wanted.seen)
	GameState.wear("green")
	await t.frames(60)
	t.check(wanted.seen and wanted.stars == 2 and wanted.description.shirt == "green", "change it in front of them and they know the new one (seen %s, %d stars, %s)" % [wanted.seen, wanted.stars, wanted.description.shirt])


func _another_way_to_travel() -> void:
	await _afresh()
	var car: Node3D = t._first_vehicle("base.hatchback")
	car.global_position = HERE + Vector3(0, 0.2, 0)
	car.speed = 0.0
	_wanted_and_gone(2)
	player.enter_vehicle(car)
	wanted.last_seen = HERE + Vector3(0, 0, 80)
	var starred: float = await _until(12.0, func() -> bool: return wanted.stars == 1)
	_officer_at(HERE + Vector3(0, 0, -10), Vector3.BACK)
	var known: float = await _until(4.0, func() -> bool: return wanted.seen)
	t.check(starred < 8.0 and known == INF, "last seen on foot, now in a car 80 m from there: a star goes, and an officer 10 m off lets the car by (after %.1f s)" % starred)
	# The other way round.
	await _afresh()
	car.global_position = HERE + Vector3(0, 0.2, 0)
	player.enter_vehicle(car)
	_wanted_and_gone(2)
	player.exit_vehicle()
	wanted.last_seen = HERE + Vector3(0, 0, 80)
	_officer_at(HERE + Vector3(0, 0, -10), Vector3.BACK)
	var far_off: float = await _until(4.0, func() -> bool: return wanted.seen)
	wanted.last_seen = player.global_position + Vector3(0, 0, 5)
	var beside_it: float = await _until(5.0, func() -> bool: return wanted.seen)
	t.check(far_off == INF and beside_it < 5.0, "told of a car, they pass over someone on foot 80 m from it, and look twice at one beside it (known after %.1f s)" % beside_it)


## From one hatchback into the next, with nobody looking.
func _another_colour() -> void:
	var known: Array = []
	var starred: Array = []
	for next: String in ["navy", "red"]:
		await _afresh()
		var first: Node3D = main.spawn_vehicle("base.hatchback", HERE + Vector3(0, 0.2, 0), 0.0, "test:first", "red")
		var second: Node3D = main.spawn_vehicle("base.hatchback", HERE + Vector3(0, 0.2, 7), 0.0, "test:second", next)
		player.enter_vehicle(first)
		_wanted_and_gone(2)
		player.exit_vehicle()
		player.enter_vehicle(second)
		starred.append(await _until(8.0, func() -> bool: return wanted.stars == 1) < 8.0)
		_officer_at(second.global_position + Vector3(0, 0, -10), Vector3.BACK)
		known.append(await _until(4.0, func() -> bool: return wanted.seen) < 4.0)
		player.exit_vehicle()
		first.queue_free()
		second.queue_free()
	t.check(starred == [true, false] and known == [false, true], "wanted in a red hatchback: in a dark blue one a star goes and an officer lets you by, in another red one neither (a star gone %s, known %s)" % [starred, known])


func _told_what_was_seen() -> void:
	await _afresh()
	GameState.wear("red")
	_someone(HERE + Vector3(5, 0, -12))
	GameState.report_crime("assault", player.global_position, player)
	await t.frames(30)
	GameState.wear("yellow")  # (before the call: they tell what they saw)
	await _until(20.0, func() -> bool: return wanted.stars > 0)
	await t.frames(90)
	t.check(wanted.description.shirt == "red" and wanted.description.ride == "foot" and said.any(func(line: String) -> bool: return line.contains(Content.t("suspect_shirt", [Content.t("color_red")])) and line.contains(Content.t("suspect_on_foot"))),
			"the police are told what the caller saw, not what you look like by then (%s)" % [said])
	# An alarm tells an officer where, not who.
	await _afresh()
	_officer_at(HERE + Vector3(0, 0, -45), Vector3.FORWARD)
	GameState.report_crime("car_alarm", player.global_position, player)
	await t.frames(90)
	t.check(wanted.stars == 1 and not wanted.description.known() and _radioed("radio_nobody"), "an alarm heard by an officer who saw nothing: a star, and nobody to look for (%s)" % [said])


func _missed_car() -> void:
	await _afresh()
	var car: Node3D = t._first_vehicle("base.hatchback")
	car.global_transform = car.home
	car.speed = 0.0
	player.enter_vehicle(car)
	await t.frames(20)
	_officer_at(car.global_position + Vector3(0, 0, 10), Vector3.FORWARD)
	await t.frames(180)
	var before: int = wanted.stars
	for taken: Dictionary in wanted._missed.values():
		taken["left"] = 0.5  # (not the whole minute)
	var after: float = await _until(6.0, func() -> bool: return wanted.stars > 0)
	await t.frames(90)
	t.check(before == 0 and after < 6.0 and wanted.stars == 1 and _radioed("radio_stolen_car"), "in someone's car an officer beside you knows nothing until it is reported stolen, and then does (%d stars, then %d after %.1f s; %s)" % [before, wanted.stars, after, said])
	player.exit_vehicle()
	wanted.clear()


## The chase is over and you are far off, with an officer of the beat in the middle of a
## crossroads. Far off people are asleep, hidden and still, but not there: drivers would wait
## for somebody nobody can see.
func _home_to_the_pavement() -> void:
	await _afresh()
	player.global_position = Vector3(-30, 0.1, -30)
	main.camera_rig.snap_to_target()
	await t.frames(3)
	var cop := _officer_at(Vector3(51, 0, 53), Vector3.FORWARD)
	cop.backup = false
	cop.set_process(true)
	var off: float = t.get_viewport().get_camera_3d().global_position.distance_to(cop.global_position)
	var slept_in: Array[Vector3] = []
	var asleep := func() -> bool: return not cop.visible
	var after := await _until(20.0, asleep)
	if after < INF and cop.global_position.y < 0.1:
		slept_in.append(cop.global_position)
	t.check(off > 95.0 and after < 20.0 and slept_in.is_empty(), "%.0f m from you an officer walks home off the crossroads before they pause and hide (after %.1f s; in the street: %s)" % [off, after, slept_in])
	cop.free()
