extends RefCounted
## The two people one can be (core/leads.gd): that the other one is somebody else in all that
## is a person's, goes on with their day while you are not them, and is found there; the way
## over to them (core/lead_flight.gd), and when there is none; what is known about one and not
## about the other; the two of them together, on foot, at the wheel (core/lead_ride.gd) and in
## the middle of a mission; and that a save has both.

const Places := preload("res://core/places.gd")
const Around := preload("res://core/around.gd")
const CastMember := preload("res://core/cast_member.gd")
const WayRound := preload("res://core/way_round.gd")
const Races := preload("res://core/races.gd")
const SaveFile := preload("res://core/save_file.gd")
const Description := preload("res://core/description.gd")

const JUN := "bayport.jun"
const DITA := "bayport.dita"
## By the road of the first streets.
const HERE := Vector3(7.5, 0.15, 25)

var t: Node
var main: Node
var leads: Node
var player: CharacterBody3D
var said: Array[String] = []
var told: Array[String] = []


func run(p_t: Node) -> void:
	t = p_t
	t.small_bayport(false)
	main = await t.world()
	leads = main.systems["leads"]
	leads.process_mode = Node.PROCESS_MODE_INHERIT  # (the one thing in the street that goes on by itself)
	player = main.player
	main.weather.forced = "clear"
	main.systems["missions"].quick = true
	GameState.subtitle.connect(_on_said)
	GameState.notice.connect(_on_told)
	_two_people()
	_a_day_of_hers()
	await _a_race_a_flight_and_the_other_found()
	await _met_in_the_street()
	await _not_now()
	await _known_of_one()
	await _side_by_side()
	await _round_the_houses()
	await _at_the_wheel()
	await _driven()
	await _up_front_in_a_van()
	await _past_an_empty_car()
	await _what_each_can_do()
	await _a_job_for_two()
	await _keys_and_phone()
	await _kept()
	GameState.subtitle.disconnect(_on_said)
	GameState.notice.disconnect(_on_told)


func _on_said(_who: String, text: String) -> void:
	said.append(text)


func _on_told(text: String) -> void:
	told.append(text)


func _until(seconds: float, what: Callable) -> bool:
	for k in int(seconds * 60.0):
		if what.call():
			return true
		await t.frames(1)
	return what.call()


func _put(at: Vector3) -> void:
	if player.vehicle:
		player.exit_vehicle()
	main.terrain.build_near_now(at)
	player.velocity = Vector3.ZERO
	player.global_position = at + Vector3.UP * 0.1
	main.camera_rig.snap_to_target()
	await t.frames(3)


## You are this one, wherever the other's day has them, with nothing going on.
func _as(id: String) -> void:
	main.systems["missions"].restore({})
	main.wanted.clear()
	main.systems["company"].restore({})
	if leads.flight.on:
		await _until(20.0, func() -> bool: return not leads.flight.on)
	leads.be(id)
	GameState.heal(100.0)
	await t.frames(2)


## The key itself, as a player has it.
func _press(action: String) -> void:
	for down in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = down
		Input.parse_input_event(event)
		await t.get_tree().process_frame
		await t.frames(1)


# --- Two people ------------------------------------------------------------------------------

func _two_people() -> void:
	t.check(GameState.who == JUN and leads.other() == DITA and leads.save().is_empty(), "a game begins as the first of them, and nothing is kept of the second yet")
	var hers: Dictionary = leads.beginning(DITA)
	t.check(int(hers["stats"]["money"]) != GameState.money and hers["systems"]["gunplay"]["carried"].size() == 2, "she has money and weapons of her own ($%d)" % int(hers["stats"]["money"]))
	var one: Node3D = leads.body_for(DITA)
	t.check(one.name_text != leads.name_of(JUN) and one._body.build.get("woman", false) and one._body.shirt != player.body().shirt, "a name, a body and clothes of her own")
	one.free()
	t.check(Content.kinds("leads")[JUN].get("ability", "slow") != Content.kinds("leads")[DITA]["ability"], "and can do something else than he can")
	var his_home: Vector3 = leads.home_at()
	leads.be(DITA)
	t.check(leads.home_at().distance_to(his_home) > 30.0, "she lives somewhere else (%.0f m off)" % leads.home_at().distance_to(his_home))
	t.check(leads.car_of(DITA) != null and leads.car_of(DITA).vehicle_id == "base.pickup", "with a car of her own at the kerb")
	leads.be(JUN)
	t.check(main.systems["missions"].offered().all(func(def: Dictionary) -> bool: return not def.has("lead")), "her work is not offered to him")


## Every quarter of an hour of a day: somewhere there is, and not always the same place.
func _a_day_of_hers() -> void:
	var kinds := {}
	var spots: Array[Vector3] = []
	var lost: Array[float] = []
	var wordless: Array[float] = []
	var was := Vector3.INF
	var furthest := 0.0
	for quarter in 96:
		var hour := quarter * 0.25 + 0.01
		main.day_night.set_time(hour)
		var here: Dictionary = leads.whereabouts(DITA)
		kinds[here["kind"]] = true
		if not Places.known(here["at"]) or absf(Places.ground(main, here["at"].origin) - here["at"].origin.y) > 3.0:
			lost.append(hour)
			continue
		if leads.words_for(DITA) == "":
			wordless.append(hour)
		var at: Vector3 = here["at"].origin
		if not spots.any(func(spot: Vector3) -> bool: return Places.flat(spot, at) < 25.0):
			spots.append(at)
		if here["kind"] == "drives" and was != Vector3.INF:
			furthest = maxf(furthest, Places.flat(at, was))
		was = at
	t.check(lost.is_empty() and wordless.is_empty(), "at every hour she is somewhere that there is, doing something (%s, %s)" % [lost, wordless])
	t.check(spots.size() >= 6 and kinds.has("inside") and kinds.has("day") and kinds.has("drives"), "at home, at work, on the road: %d places in a day %s" % [spots.size(), kinds.keys()])
	t.check(furthest > 20.0, "and on the road she gets on (%.0f m in a quarter of an hour)" % furthest)
	var began := Time.get_ticks_usec()
	for k in 200:
		leads._process(0.41)
	var each := (Time.get_ticks_usec() - began) / 200.0
	t.check(each < 2500.0 and leads._bodies.is_empty(), "far away she is a line of a timetable, not a body: %.0f us for a look at it, every %.1f s" % [each, leads.EVERY])


# --- The loop of milestone 9 -------------------------------------------------------------------

## Win a race, change over, and find the first one where their day took them.
func _a_race_a_flight_and_the_other_found() -> void:
	main.day_night.set_time(15.3)
	await _as(JUN)
	var races: Node = main.systems["races"]
	GameState.money = 1000
	var id := "bayport.promenade_dash"
	await _put(races.start_of(id).origin)
	var came := [-1]
	var over := func(_id: String, place: int) -> void: came[0] = place
	races.ended.connect(over)
	t.check(races.begin(id), "a race begins")
	leads.switch()
	t.check(GameState.who == JUN and not leads.flight.on, "in the middle of one there is no changing over")
	await _until(20.0, func() -> bool: return races.state == Races.RACING)
	# (Fast legs: how it is really run is tests/parts/games.gd's to find out.)
	for k in 3000:
		if came[0] >= 0:
			break
		var at: Vector3 = races.course.at(minf(races.along + 9.0, races.course.total()))
		player.global_position = Vector3(at.x, Places.ground(main, at) + 0.1, at.z)
		await t.frames(1)
	races.ended.disconnect(over)
	t.check(came[0] == 1, "and is won (place %d)" % came[0])
	await _until(15.0, func() -> bool: return races.state == Races.IDLE)
	if main.systems["missions"].card.asking():
		main.systems["missions"].card.pick(1)
	await t.frames(5)
	var purse := GameState.money
	var finish := player.global_position
	var her_place: Vector3 = leads.whereabouts(DITA)["at"].origin
	main.day_night.set_time(15.4)

	await _press("switch")
	t.check(leads.flight.on and not main.phone.visible, "one key, and it goes up over the city (%s)" % [told.slice(-1)])
	var highest := 0.0
	var dark := false
	while leads.flight.on:
		var eye: Camera3D = t.get_viewport().get_camera_3d()
		highest = maxf(highest, eye.global_position.y)
		dark = dark or main.systems["missions"].card._fade.visible
		await t.frames(1)
	var flight: Node = leads.flight
	t.check(GameState.who == DITA and Places.flat(player.global_position, her_place) < 25.0, "and down to her, where her day has her (%.0f m from it)" % Places.flat(player.global_position, her_place))
	t.check(highest > 60.0 and not dark and flight.took < 9.0, "over the roofs, %.0f m up, in %.1f s, with nothing dark on the way" % [highest, flight.took])
	print("        the longest picture of the flight: %.0f ms" % (flight.longest_picture * 1000.0))
	t.check(not main.city.wanting(), "and the street she stands in is there")
	t.check(t.get_viewport().get_camera_3d() == main.camera_rig._camera and main.hud.visible and main.hud.offset == Vector2.ZERO and player.visible and not player.away, "the picture is the game's own again, and so are you")
	t.check(GameState.money != purse and leads.state_of(JUN)["stats"]["money"] == purse, "her money is hers ($%d) and his is kept ($%d)" % [GameState.money, purse])
	t.check(main.systems["races"].records.get(id, {}).get("place", 0) == 1, "what was won is won")

	# He stays where he was let go of for half an hour, and then goes on with his day.
	var stands: Dictionary = leads.whereabouts(JUN)
	t.check(stands["kind"] == "stayed" and Places.flat(stands["at"].origin, finish) < 3.0, "he is where he was left, at first")
	main.day_night.set_time(16.4)
	var here: Dictionary = leads.whereabouts(JUN)
	t.check(here["kind"] != "stayed" and Places.flat(here["at"].origin, finish) > 20.0, "an hour later his day has taken him somewhere (%s)" % leads.words_for(JUN))
	await _find(JUN)


## Go where they are, and there they are.
func _find(id: String) -> Node3D:
	var hour: float = main.day_night.time_of_day
	for later in 24:
		if leads.whereabouts(id)["kind"] == "day":
			break
		hour = fposmod(hour + 1.0, 24.0)
		main.day_night.set_time(hour)
	var at: Transform3D = leads.whereabouts(id)["at"]
	await _put(at.origin + at.basis.z * 9.0)
	main.camera_rig.yaw = 0.0
	# (They do not come out of nothing before your eyes: look the other way.)
	var away: Vector3 = player.global_position - at.origin
	main.camera_rig.yaw = atan2(-away.x, -away.z)
	main.camera_rig.snap_to_target()
	await _until(4.0, func() -> bool: return leads.body_of(id) != null)
	var them: Node3D = leads.body_of(id)
	t.check(them != null and them.person_id == id and Places.flat(them.global_position, at.origin) < 4.0, "%s is met there as a person, %s" % [leads.name_of(id), leads.words_for(id)])
	return them


func _met_in_the_street() -> void:
	await _as(JUN)
	main.day_night.set_time(15.2)
	var her := await _find(DITA)
	if her == null:
		return
	t.check(her._body.pose == "box" and her.can_interact(player), "she is at what her day says, and can be spoken to (%s)" % her._body.pose)
	said.clear()
	her.interact(player)
	t.check(said.has(Content.words(Content.kinds("leads")[DITA]["day"][5]["says"])), "she says something about it (%s)" % [said])
	her.interact(player)
	t.check(main.systems["company"].who == DITA and leads.body_of(DITA) == her, "spoken to again, she comes along")
	main.systems["company"].ask(DITA)
	t.check(main.systems["company"].who == "" and is_instance_valid(her) and leads.body_of(DITA) == her, "sent off, she stays where she is")
	await _put(her.global_position + Vector3(leads.GONE + 60.0, 0, 0))
	await _until(3.0, func() -> bool: return leads.body_of(DITA) == null)
	t.check(leads.body_of(DITA) == null, "and once you are gone there is no body of her")


# --- Not now --------------------------------------------------------------------------------------

func _refused(why: String) -> bool:
	told.clear()
	var who := GameState.who
	var done: bool = leads.switch()
	return not done and GameState.who == who and not leads.flight.on and told.has(Content.t("switch_" + why, [leads.name_of(leads.other())]))


func _not_now() -> void:
	await _as(JUN)
	await _put(HERE)
	main.wanted.alarmed("stolen_car", HERE)
	t.check(main.wanted.stars > 0 and _refused("chase"), "not with the police after you, and you are told why (%s)" % [told])
	main.wanted.clear()
	main.systems["missions"].start("bayport.night_shift")
	t.check(_refused("mission"), "not in the middle of a job (%s)" % [told])
	main.systems["missions"].leave()
	await t.frames(3)
	var foe: Node3D = preload("res://core/cast_member.gd").new()
	foe.cast_as("bayport.guard", Content.people["bayport.guard"])
	foe.foe = true
	foe.add_to_group("fair_game")
	main.npc_root.add_child(foe)
	foe.place(Transform3D(Basis.IDENTITY, player.global_position + Vector3(0, 0, -7)))
	foe.fight(player)
	t.check(_refused("fight"), "not in a fight (%s)" % [told])
	foe.free()
	var transit: Node = main.systems["transit"]
	transit.riding = true
	t.check(_refused("busy"), "not aboard a train or a bus (%s)" % [told])
	transit.riding = false
	transit.ticket = true
	leads.be(DITA)
	t.check(not transit.ticket, "his ticket is not hers")
	leads.be(JUN)
	t.check(transit.ticket, "and he still has it")
	transit.ticket = false
	player.global_position += Vector3.UP * 40.0
	await t.frames(4)
	t.check(_refused("air"), "and not in mid air (%s)" % [told])
	await _put(HERE)
	await _until(3.0, func() -> bool: return player.is_on_floor())
	GameState.heal(100.0)
	t.check(leads.why_not(DITA) == "", "with none of that there is nothing against it (%s; thrown %s, on the floor %s, swims %s, at %s going %s, parachute '%s')" % [leads.why_not(DITA), player.thrown, player.is_on_floor(), player.swimming,
			player.global_position, player.velocity, main.systems["parachute"].state])


# --- What is known about one --------------------------------------------------------------------

func _known_of_one() -> void:
	await _as(JUN)
	await _put(HERE)
	var wanted: Node = main.wanted
	# Somebody saw him, and rings the police when he is somebody else already.
	var late := {"kind": "stolen_car", "where": HERE, "when": wanted._now, "known": false, "saw": Description.of(player), "who": JUN}
	leads.be(DITA)
	await t.frames(2)
	wanted.learn(late)
	t.check(wanted.stars == 0 and leads.stars_of(JUN) > 0, "a call about what he did is about him: she has no stars, he has %d" % leads.stars_of(JUN))
	var his: Dictionary = leads.state_of(JUN)["wanted"]
	t.check(his["looks"]["shirt"] == late["saw"].shirt and wanted.description.shirt != late["saw"].shirt, "and what he had on is known of him alone (%s)" % his["looks"]["shirt"])
	t.check(leads.whereabouts(JUN)["kind"] == "inside" and leads.words_for(JUN) == Content.t("lead_lies_low"), "he lies low at home")
	var heat: float = wanted.heat
	wanted.alarmed("robbery", HERE)
	t.check(wanted.stars > 0 and wanted.heat > heat, "what she does is hers (%d stars)" % wanted.stars)
	wanted.clear()
	leads.be(JUN)
	t.check(wanted.stars > 0 and wanted.description.shirt == late["saw"].shirt, "as him again, they are after you, for what he had on")
	wanted.clear()
	leads.be(DITA)
	t.check(wanted.stars == 0 and wanted.description.shirt == "", "and not after her")
	# Given time, nobody looks for him any more.
	leads.be(JUN)
	wanted.learn({"kind": "stolen_car", "where": HERE, "when": wanted._now, "known": false, "saw": Description.of(player), "who": JUN})
	leads.be(DITA)
	leads.others[JUN]["low"] = 0.5
	await _until(2.0, func() -> bool: return leads.stars_of(JUN) == 0)
	t.check(leads.stars_of(JUN) == 0 and leads.whereabouts(JUN)["kind"] != "inside" or leads.whereabouts(JUN)["entry"] != null, "after a while at home it has blown over")


# --- Together ---------------------------------------------------------------------------------------

## Asked on the phone, she comes.
func _with_her() -> Node3D:
	await _as(JUN)
	main.day_night.set_time(12.0)
	await _put(HERE)
	main.camera_rig.yaw = 0.0
	var company: Node = main.systems["company"]
	company.ask(DITA)
	t.quickly()
	await _until(60.0, func() -> bool: return company.who == DITA and company.friend.global_position.distance_to(player.global_position) < 6.0)
	t.quickly(false)
	return company.friend


## So far north of a place, or a little to the side of that, where nothing solid is: where she stops
## differs from run to run, and now and then the lamp post up the street was just there. In it
## nobody can see him, nor hit him.
func _where_one_fits(from: Vector3, far: float) -> Vector3:
	var ball := SphereShape3D.new()
	ball.radius = 0.4
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = ball
	ask.collision_mask = 1 | 4 | 8
	for turn: float in [0.0, 0.1, -0.1, 0.2, -0.2]:
		var at := from + Vector3(0, 0, -far).rotated(Vector3.UP, turn)
		ask.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP)
		if main.get_world_3d().direct_space_state.intersect_shape(ask, 1).is_empty():
			return at
	t.check(false, "there is room for somebody %.0f m up the street" % far)
	return from + Vector3(0, 0, -far)


func _side_by_side() -> void:
	var her := await _with_her()
	var company: Node = main.systems["company"]
	t.check(her != null and company.who == DITA and her.global_position.distance_to(player.global_position) < 7.0, "asked on the phone she comes to where you are")
	if her == null:
		return
	var his := player.global_position
	var hers := her.global_position
	var purse := GameState.money
	t.check(leads.switch(), "side by side there is no flight")
	t.check(GameState.who == DITA and not player.away and Places.flat(player.global_position, hers) < 1.0, "you are her, where she stood")
	t.check(company.who == JUN and Places.flat(company.friend.global_position, his) < 1.0 and company.friend.order == "follow", "and he stands where you stood, and comes along")
	t.check(GameState.money != purse, "with her money")
	await _until(3.0, func() -> bool: return not leads.flight.on)
	t.check(leads.flight.took < 1.5, "it takes %.1f s" % leads.flight.took)
	# Somebody comes for you: whoever you are not has your back, and you can be either.
	var foe: Node3D = preload("res://core/cast_member.gd").new()
	foe.cast_as("bayport.guard", Content.people["bayport.guard"])
	foe.foe = true
	foe.add_to_group("fair_game")
	main.npc_root.add_child(foe)
	foe.place(Transform3D(Basis.IDENTITY, _where_one_fits(player.global_position, 9.0)))
	foe.fight(player)
	foe.set_process(false)
	await t.frames(5)
	var no: String = leads.why_not(JUN)
	t.check(leads.switch() and GameState.who == JUN and company.who == DITA, "in the middle of a fight you can be the other of the two (%s; %s, %.1f m, %s)" % [no, main.systems["saving"].trouble(), company.friend.global_position.distance_to(player.global_position), company.friend.state])
	var covers: Node3D = company.friend
	var aims: RefCounted = null
	for k in 60 * 40:  # (a revolver at 7 m: what she misses with is chance, so the dice are ours from the first shot)
		await t.frames(1)
		if not is_instance_valid(covers) or covers.down():
			break
		if covers._gun and (covers._gun != aims or k % 60 == 0):
			aims = covers._gun
			aims.dice.seed = 5 + k
		if foe.down():
			break
	t.check(foe.down() and company.friend == covers, "and she covers him, and is still with him (%s; foe %s with %.0f at %s)" % ["%s, %s, health %.0f, gun %s, at %s, %s" % [covers.order, covers.state, covers.health, covers.weapon, covers.global_position, _with_her_gun(covers, foe)] if is_instance_valid(covers) else "gone", foe.state, foe.health, foe.global_position])
	foe.free()
	# Whoever goes for her, somebody one of her shots hit, she does not let beat her.
	if is_instance_valid(covers) and not covers.down():
		var cross: Node3D = preload("res://core/person.gd").new()
		cross.setup(&"pedestrian", GameState.region().get("city", {}), Vector2i.ZERO, 0, 1, {})
		main.npc_root.add_child(cross)
		cross.global_position = covers.global_position + Vector3(2.5, 0, 0)
		cross.fighter = true
		covers.health = 100.0
		cross.take_hit(1.0, covers)
		var went_for_her: bool = cross.state == "fight" and cross._foe == covers
		await _until(30.0, func() -> bool: return cross.state == "down" or covers.down())
		t.check(went_for_her and cross.state == "down" and not covers.down() and company.friend == covers, "a passer-by who goes for her does not beat her down (%s, they are %s, she has %.0f of 100 left)" % [went_for_her, cross.state, covers.health])
		cross.queue_free()
	main.wanted.clear()
	company.restore({})


## With a house between you, whoever follows you and whoever comes for you goes round it: at
## no step is there a wall between where they were and where they are.
func _round_the_houses() -> void:
	await _as(JUN)
	main.systems["company"].restore({})
	await _put(HERE)
	var one: Node3D = CastMember.new()
	one.cast_as("bayport.guard", Content.people["bayport.guard"])
	main.npc_root.add_child(one)
	one.set_process(false)
	var open: Array[Vector3] = []
	for x in range(-10, 11):
		for z in range(-10, 11):
			var at := HERE + Vector3(x, 0, z) * 4.0
			at.y = one._footing(at)
			if not is_nan(at.y) and absf(at.y - HERE.y) < 0.3 and Around.open_sky(main, at) and one._clear(at, at + Vector3(0.6, 0, 0)) and one._clear(at, at + Vector3(0, 0, 0.6)):
				open.append(at)
	var ways: Array[Array] = []  # [where they are, where you are]
	for from in open:
		if ways.size() >= 6:
			break
		if ways.any(func(way: Array) -> bool: return Places.flat(way[0], from) < 9.0):
			continue
		for to in open:
			if absf(Places.flat(from, to) - 15.0) < 5.0 and not Around.open_way(main, from, to) and not Around.open_way(main, to, from) and not ways.any(func(way: Array) -> bool: return way[1] == to):
				# (Not into a yard with a wall all round it.)
				var round_it := WayRound.new(from, to, one._clear, one._footing)
				round_it.look(5000)
				if not round_it.line.is_empty():
					ways.append([from, to])
					break
	t.check(ways.size() == 6, "places with a house between them (%d, of %d that are open)" % [ways.size(), open.size()])
	var through: Array[String] = []
	var late: Array[String] = []
	for k in ways.size():
		var way: Array = ways[k]
		await _put(way[1])
		GameState.heal(100.0)
		one.place(Transform3D(Basis.IDENTITY, way[0]))
		one.foe = k % 2 == 1
		if one.foe:
			one.fight(player)
		else:
			one.follow(player)
		one.set_process(true)
		t.quickly()
		var was := one.global_position
		var there := false
		for step in 60 * 45:
			await t.frames(1)
			var now := one.global_position
			if Places.flat(was, now) < 1.5 and not Around.open_way(main, was, now):
				through.append("%d at %s" % [k, now])
			was = now
			there = Places.flat(now, player.global_position) < 4.5 and Around.open_way(main, now, player.global_position)
			if there:
				break
		t.quickly(false)
		one.set_process(false)
		if not there:
			late.append("%d, a %s: from %s to %s, at %s" % [k, "foe" if one.foe else "friend", way[0], way[1], one.global_position])
	t.check(through.is_empty(), "whoever follows you or comes for you walks through no wall (%s)" % [through.slice(0, 5)])
	t.check(late.is_empty(), "and gets to you round the house (%s)" % [late])
	one.free()
	GameState.heal(100.0)


func _car(id := "base.hatchback") -> Node3D:
	var lane: int = main.lanes.nearest_lane(HERE)
	var on: Vector3 = main.lanes.point_at(lane, main.lanes.along(lane, HERE))
	var ahead: Vector3 = main.lanes.point_at(lane, main.lanes.along(lane, HERE) + 4.0)
	var dir := ahead - on
	var car: Node3D = main.spawn_vehicle(id, on + Vector3.UP * 0.3, atan2(-dir.x, -dir.z), "test:leads")
	return car


func _at_the_wheel() -> void:
	var her := await _with_her()
	if her == null:
		return
	var company: Node = main.systems["company"]
	var car := _car()
	await t.frames(5)
	player.enter_vehicle(car)
	t.quickly()
	await _until(20.0, func() -> bool: return company.friend.riding())
	t.quickly(false)
	await _until(3.0, func() -> bool: return car.on_ground)
	t.check(company.friend.riding(), "she rides along")
	var no: String = leads.why_not(DITA)
	t.check(leads.switch() and player.vehicle == car and GameState.who == DITA and company.friend.riding(), "changed over, she has the wheel and he sits beside her (%s; %s)" % [no, main.systems["saving"].trouble()])
	await _until(3.0, func() -> bool: return not leads.flight.on)
	# Let out, he waits by the car.
	player.exit_vehicle()
	await t.frames(5)
	t.check(company.wait_by(car) and company.waiting(), "asked to, he waits with the car")
	var away := HERE + Vector3(0, 0, 40)
	await _put(away)
	await _until(4.0, func() -> bool: return false)
	t.check(company.who == JUN and company.friend.global_position.distance_to(car.global_position) < 6.0, "and is there when you are round the corner (%.1f m from it)" % company.friend.global_position.distance_to(car.global_position))
	await _put(car.global_position + car.global_basis.x * 3.0)
	await _until(3.0, func() -> bool: return not company.waiting())
	t.check(not company.waiting() and company.friend.order == "follow", "you come back, and he comes along again")
	company.restore({})
	car.queue_free()
	await t.frames(2)


func _driven() -> void:
	var her := await _with_her()
	if her == null:
		return
	var ride: Node = main.systems["lead_ride"]
	var car := _car()
	await t.frames(5)
	player.enter_vehicle(car)
	await t.frames(5)
	var from := player.global_position
	main.route.mark(from - car.global_basis.z * 200.0)
	# (She may be anywhere near when you ask: here in the road, right before the car.)
	her.stand()
	her.place(Transform3D(car.global_basis, Vector3(car.global_position.x, 0.0, car.global_position.z) - car.global_basis.z * 5.0))
	t.check(ride.begin() and player.vehicle == null and ride.on(), "she takes the wheel")
	# (Yours stands where it was, unseen: from just behind it she drives off as well.)
	ride.on_road.global_position += car.global_basis.z * 1.5
	t.check(not Nearby.around(&"vehicle", car.global_position, 2.0).has(car), "and yours, which nobody sees, is in nobody's way")
	t.quickly()
	await _until(75.0, func() -> bool: return Places.flat(player.global_position, from) > 60.0)
	t.quickly(false)
	t.check(Places.flat(player.global_position, from) > 60.0, "and drives to the place on your map, you beside her (%.0f m on, %s)" % [Places.flat(player.global_position, from), _at_her_wheel(ride)])
	t.check(leads.why_not(DITA) == "" and leads.switch(), "you can be her in the middle of it")
	t.check(GameState.who == DITA and player.vehicle == car and not ride.on() and car.visible, "and then the wheel is yours, of the car you came in")
	t.check(Nearby.around(&"vehicle", car.global_position, 2.0).has(car), "which is there again for everyone")
	await _until(3.0, func() -> bool: return not leads.flight.on)
	player.exit_vehicle()
	main.route.mark(Vector3.INF)
	main.systems["company"].restore({})
	car.queue_free()
	await t.frames(2)


## Two have run from their cars and left them side by side in the road, just before a junction.
## (Behind one of those she once stood for longer than anyone sits still for.)
func _past_an_empty_car() -> void:
	var her := await _with_her()
	if her == null:
		return
	var ride: Node = main.systems["lead_ride"]
	var car := _car("base.van")
	await t.frames(5)
	player.enter_vehicle(car)
	await t.frames(5)
	var left: Array[Node3D] = [main.spawn_vehicle("base.coupe", Vector3(2.6, 0.1, 9.0), car.rotation.y, "test:left"),
			main.spawn_vehicle("base.coupe", Vector3(-0.4, 0.1, 9.0), car.rotation.y, "test:left_too"), main.spawn_vehicle("base.coupe", Vector3(-3.4, 0.1, 9.0), car.rotation.y, "test:left_as_well")]
	var from := player.global_position
	main.route.mark(from - car.global_basis.z * 200.0)
	var begun: bool = ride.begin()
	t.quickly()
	var stood := [0]  # (behind one of them, and not for the lights)
	var through := await _until(150.0, func() -> bool:
		var hers: Variant = ride.on_road
		stood[0] += int(is_instance_valid(hers) and hers.speed < 0.3 and not hers.mind.at_red and hers.mind.who in left)
		return Places.flat(player.global_position, from) > 24.0)
	t.quickly(false)
	t.check(begun and through and stood[0] < 60 * 20, "empty cars all over the road do not hold her up for long (%.0f m on, stood for %.0f s, %s)" % [Places.flat(player.global_position, from), stood[0] / 60.0, _at_her_wheel(ride)])
	ride.stop(false)
	main.route.mark(Vector3.INF)
	main.systems["company"].restore({})
	car.queue_free()
	for one in left:
		one.queue_free()
	await t.frames(2)


## What keeps her from firing, for a check that failed.
func _with_her_gun(her: Node3D, foe: Node3D) -> String:
	var gun: RefCounted = her._gun
	if gun == null or gun.foe == null:
		return "after nobody"
	var from: Vector3 = gun.hands.muzzle()
	var to: Vector3 = preload("res://core/hit_volumes.gd").chest(foe)
	return "after %s, %s, sees %s, unseen %.1f, pause %.1f, loaded %d, up %s, spot %s, peek %s, nobody between %s" % ["him" if gun.foe == foe else gun.foe.get_groups(), gun.doing, gun._sees, gun._unseen,
			gun._pause, gun.weapon.loaded, gun._up, gun._spot, gun._peek, gun.nobody_between(from, to, [her, foe])]


## What she is at, for a check that failed.
func _at_her_wheel(ride: Node) -> String:
	if not is_instance_valid(ride.on_road):
		return "not on the road"
	var car: Node3D = ride.on_road
	var mind: RefCounted = car.mind
	return "at %s, %.1f m/s of %.1f, there %s, for %s, red %s, holds %s, siren %.1f, waited %.1f and %.1f, stunned %.1f, you at %s, thrown %s" % [car.global_position, car.speed, car.cruise,
			car.there, "%s %s %.1f m ahead" % [mind.who, mind.who.get_groups(), mind.gap] if is_instance_valid(mind.who) else "nobody", mind.at_red, mind.holds, mind._room_for, mind.waited, mind._held_up, car._stunned, player.global_position, player.thrown]


## In a van you sit well before its middle: she does not wait for you to get out of the way,
## and whoever bumps into it does not knock you out of your seat.
func _up_front_in_a_van() -> void:
	var her := await _with_her()
	if her == null:
		return
	var ride: Node = main.systems["lead_ride"]
	var car := _car("base.van")
	await t.frames(5)
	player.enter_vehicle(car)
	await t.frames(5)
	var from := player.global_position
	main.route.mark(from - car.global_basis.z * 200.0)
	var begun: bool = ride.begin()
	var for_you := [0]
	var behind := {}  # (what else she stood behind -> how long)
	t.quickly()
	await _until(75.0, func() -> bool:
		if is_instance_valid(ride.on_road) and ride.on_road.mind.who == player:
			for_you[0] += 1
		if is_instance_valid(ride.on_road) and is_instance_valid(ride.on_road.mind.who) and ride.on_road.speed < 0.5:
			var it: Node3D = ride.on_road.mind.who
			behind["%s %s" % [it.get("vehicle_id"), it.get("key")]] = snappedf(ride.on_road.mind._held_up, 0.1)
		return Places.flat(player.global_position, from) > 30.0)
	t.quickly(false)
	t.check(begun and for_you[0] == 0 and Places.flat(player.global_position, from) > 30.0, "in a van you are not in her way (%d steps she waited for you, %.0f m on, %s; stood behind %s)" % [for_you[0], Places.flat(player.global_position, from), _at_her_wheel(ride), behind])
	var health := GameState.health
	player.struck(Vector3(9.0, 0, 0), null)
	await t.frames(3)
	t.check(ride.on() and not player.thrown and GameState.health == health and Places.flat(player.global_position, ride.on_road.global_position) < 2.0, "and what bumps into it does not throw you out")
	var bomb: Node3D = main.spawn_vehicle("base.hatchback", player.global_position + Vector3(4.0, 0.3, 0), 0.0, "test:bomb")
	await t.frames(2)
	bomb.damage.explode()
	await t.frames(2)
	t.check(GameState.health < health and GameState.health > 0.0 and not player.thrown, "a car that blows up beside it shakes you all the same (%.0f of %.0f left)" % [GameState.health, health])
	bomb.queue_free()
	ride.stop(false)
	main.route.mark(Vector3.INF)
	main.systems["company"].restore({})
	car.queue_free()
	await t.frames(2)


# --- What each can do ------------------------------------------------------------------------------

func _hurt_by_a_blow() -> float:
	GameState.health = 100.0
	GameState.armour = 0.0
	player.struck(Vector3(6.0, 0, 0), null)
	await t.frames(2)
	return 100.0 - GameState.health


func _what_each_can_do() -> void:
	var skills: Node = main.systems["skills"]
	await _as(JUN)
	await _put(HERE)
	skills.focus = 1.0
	skills.slow(true)
	await _until(2.0, func() -> bool: return Engine.time_scale < 0.6)
	t.check(Engine.time_scale < 0.6 and player.braced == 0.0, "his seconds are slow ones (%.2f)" % Engine.time_scale)
	skills.slow(false)
	leads.be(DITA)
	t.check(is_equal_approx(Engine.time_scale, 1.0), "which stay with him")
	await _put(HERE)
	var plain := await _hurt_by_a_blow()
	await _until(6.0, func() -> bool: return player.busy == false and player.is_on_floor())
	player.get_up()
	var strength: float = player.strength
	skills.focus = 1.0
	skills.slow(true)
	await _until(2.0, func() -> bool: return player.braced >= 1.0)
	t.check(player.braced >= 1.0 and Engine.time_scale == 1.0 and player.strength > strength * 1.5, "hers are not: she hits harder (%.2f for %.2f)" % [player.strength, strength])
	var braced := await _hurt_by_a_blow()
	t.check(plain > 0.0 and braced < plain * 0.5 and not player.thrown, "and what lands on her neither throws her nor hurts as much (%.0f for %.0f)" % [braced, plain])
	skills.slow(false)
	await _until(2.0, func() -> bool: return player.braced <= 0.0)
	t.check(player.braced <= 0.0, "until it is over")
	GameState.heal(100.0)


# --- A mission for the two -----------------------------------------------------------------------------

func _a_job_for_two() -> void:
	await _as(DITA)
	await _put(HERE)
	var missions: Node = main.systems["missions"]
	missions.start("bayport.two_names")
	t.check(missions.run != null and missions.run.partner(JUN) == "jun", "there is a job for the two of them")
	missions.run._from_step(1)
	await t.frames(5)
	t.check(leads.why_not(JUN) == "" and leads.switch() and GameState.who == JUN, "in which you can be either")
	t.check(missions.run != null and missions.run.partner(DITA) == "jun" and missions.run.objective.at == 1, "and it goes on where it was, with the other one beside you")
	await _until(3.0, func() -> bool: return not leads.flight.on)
	var kept: Dictionary = JSON.parse_string(JSON.stringify(missions.save()))
	missions.restore(kept)
	t.check(missions.run != null and missions.run.partner(DITA) == "jun", "loaded, it is the same two")
	await t.frames(3)
	missions.leave()
	await t.frames(3)
	t.check(leads.body_of(DITA) != null, "given up, she is still there beside you")

	missions.start("bayport.night_bus")
	missions.run._from_step(1)
	var hers: Vector3 = missions.run.person("dita").global_position
	await _put(hers + Vector3(0, 0, 260))
	t.check(_refused("part"), "each at an end of it, there is no changing over until the job asks for it (%s)" % [told])
	missions.run._from_step(2)
	main.wanted.alarmed("stolen_car", player.global_position)
	await t.frames(2)
	t.check(leads.switch() and leads.flight.on, "when it does, there is a way over, the police after you or not")
	await _until(20.0, func() -> bool: return not leads.flight.on)
	t.check(GameState.who == DITA and player.global_position.distance_to(hers) < 4.0 and main.wanted.stars == 0, "to where she waits, and nobody is after her (%.1f m off, %d stars)" % [player.global_position.distance_to(hers), main.wanted.stars])
	var his: Node3D = missions.run.person("dita")
	t.check(his != null and his.person_id == JUN and his.global_position.distance_to(hers) > 200.0, "and he is where you left him")
	await _until(3.0, func() -> bool: return missions.run.objective.at == 3)
	t.check(missions.run.objective.at == 3, "and the job goes on with her")
	missions.leave()
	await _as(JUN)
	main.wanted.clear()
	await t.frames(3)


# --- How it is asked for ---------------------------------------------------------------------------------

func _keys_and_phone() -> void:
	await _as(JUN)
	await _put(HERE)
	main.day_night.set_time(15.2)
	await t.frames(60)  # (where the others are is looked at every 0.4 s: not where she was before the clock was put on)
	var phone: Control = main.phone
	phone.toggle()
	phone._open_app("people")
	await t.frames(3)
	var words := []
	for label: Label in phone._screens["people"].find_children("*", "Label", true, false):
		words.append(label.text)
	t.check(words.any(func(word: String) -> bool: return leads.name_of(DITA) in word) and words.any(func(word: String) -> bool: return leads.words_for(DITA) in word), "the phone says where she is (%s)" % leads.words_for(DITA))
	var pressed := false
	for button: Button in phone._screens["people"].find_children("*", "Button", true, false):
		if button.text == Content.t("lead_be", ["Dita"]):
			button.pressed.emit()
			pressed = true
			break
	t.check(pressed and leads.flight.on and not phone.visible, "and has a button for being her")
	await _until(20.0, func() -> bool: return not leads.flight.on)
	t.check(GameState.who == DITA, "which works")
	# On a pad: the button of the special seconds, held.
	await _as(JUN)
	await _put(HERE)
	var button := InputEventJoypadButton.new()
	for one: InputEvent in InputMap.action_get_events("ability"):
		if one is InputEventJoypadButton:
			button.button_index = one.button_index
	button.pressed = true
	Input.parse_input_event(button)
	await _until(2.0, func() -> bool: return leads.flight.on)
	t.check(leads.flight.on and not main.systems["skills"].slowed, "on a pad it is the button of the special seconds, held")
	var let_go: InputEventJoypadButton = button.duplicate()
	let_go.pressed = false
	Input.parse_input_event(let_go)
	await _until(20.0, func() -> bool: return not leads.flight.on)
	var touch: Array = main.touch.buttons.filter(func(one: Dictionary) -> bool: return one["action"] == "switch")
	t.check(touch.size() == 1 and touch[0]["when"].call(), "and on glass a button of its own")


# --- Kept ------------------------------------------------------------------------------------------------

func _kept() -> void:
	var folder := SaveFile.folder
	var kept_at := GameState.save_path
	SaveFile.folder = "user://saves/leads_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(SaveFile.folder)
	GameState.save_path = SaveFile.path(1)
	await _as(JUN)
	await _put(HERE)
	GameState.money = 4321
	leads.be(DITA)
	await _put(HERE + Vector3(0, 0, 6))
	GameState.money = 77
	main.systems["skills"].practise(&"driving", 50.0)
	var knows: float = main.systems["skills"].share(&"driving")
	await t.frames(3)
	t.check(main.save_game(), "it can be saved as her")
	var size := FileAccess.get_file_as_string(GameState.save_path).length()
	leads.be(JUN)
	GameState.money = 5
	main.load_game()
	await t.frames(3)
	t.check(GameState.who == DITA and GameState.money == 77 and is_equal_approx(main.systems["skills"].share(&"driving"), knows), "loaded, you are her with what was hers ($%d)" % GameState.money)
	t.check(player.body().build.get("woman", false) and main.systems["skills"].ability == &"steel", "in her body, with what she can do")
	t.check(leads.state_of(JUN)["stats"]["money"] == 4321, "and he has what was his ($%d)" % int(leads.state_of(JUN)["stats"]["money"]))
	leads.be(JUN)
	t.check(GameState.money == 4321 and main.systems["skills"].ability == &"slow", "as him you have it")
	t.check(size < 50000, "both of them in %d bytes" % size)
	# A game from before there were two.
	var file := FileAccess.open(GameState.save_path, FileAccess.WRITE)
	file.store_string("""{"version": 1, "region": "bayport", "saved_at": "2026-11-02T10:00:00", "player": {"pos": [4.0, 0.2, 30.0], "rot": 90.0},
		"stats": {"money": 321, "energy": 70.0, "health": 100.0, "carrying": "", "outfit": "", "wardrobe": ["blue"]}, "time_of_day": 9.5, "day": 3,
		"world": {"removed": [], "added": [], "vehicles": {}}, "job": {}, "waypoint": []}""")
	file.close()
	main.load_game()
	await t.frames(3)
	t.check(GameState.who == JUN and GameState.money == 321, "a game from before there were two is his")
	t.check(int(leads.state_of(DITA)["stats"]["money"]) == int(Content.kinds("leads")[DITA]["money"]) and leads.whereabouts(DITA)["kind"] != "stayed", "and she is at her beginning, at what her day has at that hour")
	# Nonsense in a file is nobody.
	leads.begin({"who": "bayport.nobody", "others": {DITA: "gone", "x": {}}})
	t.check(GameState.who == JUN and leads.others.keys() == [DITA], "a broken one is played on as him")
	SaveFile.remove(GameState.save_path)
	DirAccess.remove_absolute(SaveFile.folder)
	SaveFile.folder = folder
	GameState.save_path = kept_at
