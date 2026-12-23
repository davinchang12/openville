extends RefCounted
## Crimes and the police: core/crimes.gd, core/wanted.gd and who phones it in
## (core/person.gd). On the street along x = 0, with nobody about but who each check puts
## there, and no traffic.

const Crimes := preload("res://core/crimes.gd")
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


func _the_table() -> void:
	var without: Array = []
	for kind: String in Crimes.TABLE:
		var crime: Dictionary = Crimes.TABLE[kind]
		for language: String in ["en", "id"]:
			var words: Dictionary = Content.strings[language]
			if not words.has("radio_" + crime["words"]) or (crime["reported"] > 0.0 and not words.has("call_" + crime["words"])):
				without.append("%s in %s" % [kind, language])
	t.check(without.is_empty(), "callers and the radio have words for every crime, in both languages (without: %s)" % [without])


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
	var with_phone: Array = [witness._body.carrying, witness._phone != null and witness._phone.visible]
	var told: float = await _until(12.0, func() -> bool:
		strayed[elsewhere.state] = true
		return wanted.stars > 0)
	t.check(at_once == 0 and phoned > 2.0 and phoned < 6.0 and clear_by > 12.0 and with_phone == [true, true] and told > 4.0 and told < 8.0 and wanted.stars == 1,
			"a punch seen by a passer-by: no star at once, they get clear (%.0f m off) and take out a phone after %.1f s, and %.1f s on the police know (%d stars; %s)" % [clear_by, phoned, told, wanted.stars, with_phone])
	t.check(said.has(Content.t("call_assault")), "and you hear them call (%s)" % [said])
	await t.frames(90)
	t.check(said.has(Content.t("radio_assault")) and witness.state == "walk" and not witness._body.carrying, "then the radio; and they put the phone away and walk on (%s, %s)" % [said, witness.state])
	t.check(strayed.keys() == ["walk"] and elsewhere.reports.is_empty() and absf(walked - elsewhere.speed) < 0.1, "someone who saw nothing walked on throughout, at their own pace (%s, %.2f m/s for %.2f)" % [strayed.keys(), walked, elsewhere.speed])


func _stopped() -> void:
	await _afresh()
	var witness := _someone(HERE + Vector3(5, 0, -12))
	GameState.report_crime("assault", player.global_position, player)
	var phoned: float = await _until(12.0, func() -> bool: return witness.state == "call")
	witness.take_hit(500.0, player)
	await t.frames(480)
	t.check(phoned < 12.0 and witness.state == "down" and wanted.stars == 0 and not witness._phone.visible, "knock them down while they are on the phone and nobody ever knows (%s, %d stars)" % [witness.state, wanted.stars])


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
	t.check(stayed == [true, 0, 0] and told < 25.0 and wanted.stars == 1 and said.has(Content.t("radio_hit_and_run")),
			"run someone over with nobody else there: stay by them and nobody phones; leave, and they do once they are up (%s; %d stars %.1f s after you left)" % [stayed, wanted.stars, told])
	car.queue_free()
