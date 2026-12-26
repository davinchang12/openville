extends RefCounted
## The sea: under water for as long as a breath lasts, and what there is to go down for
## (core/diving.gd, core/sea_floor.gd, core/sea_life.gd, core/sea_sites.gd, core/salvage.gd);
## boats, each as heavy as it is, on the swell and under it (core/boat.gd, core/submarine.gd);
## where they lie and who goes about in them (core/harbour.gd, core/sea_traffic.gd).

const Boat := preload("res://core/boat.gd")
const Submarine := preload("res://core/submarine.gd")
const Swell := preload("res://core/swell.gd")
const Screen := preload("res://core/screen.gd")

## A hand on the helm that does as it is told.
class Helm:
	var asked := Vector3.ZERO

	func hands(_boat: Node3D) -> Vector3:
		return asked

	func abandon() -> void:
		pass


var _t: Node


func _steps(count: int) -> void:
	for i in count:
		await _t.get_tree().physics_frame


func run(t: Node) -> void:
	_t = t
	var main: Node = await t.world()
	var player: CharacterBody3D = main.player
	var diving: Node = main.systems["diving"]
	var sea: Node3D = main.systems["sea_floor"]
	var level: float = main.water.level
	t.check(sea.spot != Vector3.INF and level - sea.spot.y > 5.0, "off the pier lies a wreck, %.1f m down" % (level - sea.spot.y))
	t.check(sea.spot.distance_to(main.pier.get_meta("end")) < 430.0, "%.0f m from its end" % sea.spot.distance_to(main.pier.get_meta("end")))
	main.terrain.build_near_now(sea.spot)
	var above := Vector3(sea._crates[0].global_position.x, level - 1.35, sea._crates[0].global_position.z)
	player.global_position = above
	player.velocity = Vector3.ZERO
	await _steps(30)
	t.check(player.swimming and not player.diving, "over it, it swims")
	Input.action_press("crouch")
	var money := GameState.money
	var steps := 0
	while GameState.money == money and steps < 300:
		await _steps(1)
		steps += 1
	t.check(player.diving and GameState.money > money, "held down, the key that crouches dives, down to a crate and what is in it (%d after %.1f s)" % [GameState.money - money, steps / 30.0])
	t.check(diving.breath < diving.full_breath() - steps / 30.0 + 0.6, "on one breath (%.1f s left)" % diving.breath)
	t.check(GameState.health > 99.0, "that is long enough")
	await _t.frames(3)
	var env: Environment = main.day_night.environment
	t.check(diving.under and env.fog_density > 0.05 and AudioServer.get_bus_effect_count(0) == 1, "down there it is near, and dull to the ear")
	diving.breath = 0.2
	await _steps(75)
	t.check(GameState.health < 97.0, "out of breath one drowns (%.0f)" % GameState.health)
	Input.action_release("crouch")
	GameState.health = 100.0
	diving.breath = 20.0
	var drawn := [0.0]  # the breath there was when its line was last drawn
	var skills: Node = main.systems["skills"]
	skills._hud.draw.connect(func() -> void: drawn[0] = diving.breath_left())
	steps = 0
	while player.diving and steps < 900:
		await _steps(1)
		steps += 1
	await _steps(60)
	await _t.frames(3)
	t.check(not player.diving and player.swimming and level - player.global_position.y < 1.6, "left alone it comes up by itself (%.0f s)" % (steps / 30.0))
	t.check(not diving.under and env.fog_density < 0.02 and AudioServer.get_bus_effect_count(0) == 0, "and up there everything is as before")
	await _steps(400)
	t.check(diving.breath_left() == 1.0, "a few breaths and it can go again")
	t.check(drawn[0] == 1.0, "and the line that says how much is left is gone from the screen")

	t.check(main.systems["diving"]._bed.get_child_count() > 4, "the sea floor is laid out round it")

	var kept: Dictionary = JSON.parse_string(JSON.stringify(sea.save()))
	sea.restore({})
	var full: bool = sea._crates.all(func(crate: Node3D) -> bool: return crate.visible)
	sea.restore(kept)
	t.check(full and not sea._crates[0].visible and sea._crates[1].visible, "a crate once opened stays open in the save")
	await _without_a_stop(main, player, Vector3(sea.spot.x + 25.0, level, sea.spot.z))
	main = await t.world()
	t.quickly()
	await _on_the_swell(main)
	await _how_they_go(main)
	await _by_the_picture(main)
	await _into_each_other(main)
	await _onto_the_sand(main)
	await _going_down(main)
	await _what_lives_there(main)
	t.quickly(false)
	t.small_bayport(false)
	main = await t.world()
	t.quickly()
	await _inland(main)
	await _where_they_lie(main)
	await _fuel_at_the_dock(main)
	await _under_in_a_submarine(main)
	await _brought_up_and_sold(main)
	await _going_about(main)
	t.quickly(false)


## Run, vault, climb, drop, swim, dive and up a ladder, with the way ahead held down from
## start to end.
func _without_a_stop(main: Node, player: CharacterBody3D, sea: Vector3) -> void:
	_t.check(main.water.over_ground(sea.x, sea.z) > 3.0 and main.water.over_ground(sea.x, sea.z - 14.0) > 3.0, "there is water enough for what follows")
	_slab(main, sea + Vector3(0, 0.7, 12), Vector3(8, 1, 16))  # a deck 1.2 m over the water,
	_slab(main, sea + Vector3(0, 1.65, 14), Vector3(8, 0.9, 0.3))  # a wall across it,
	_slab(main, sea + Vector3(0, 2.1, 5.5), Vector3(8, 1.8, 3))  # a block at its end,
	_slab(main, sea + Vector3(0, -0.2, -16), Vector3(8, 5.6, 4))  # and a quay beyond, too high to reach
	main.add_child(load("res://core/ladder.gd").build(sea + Vector3(0, -2.5, -14), sea + Vector3(0, 2.6, -14), Vector3(0, 0, 1)))
	main.camera_rig.yaw = 0.0
	main.camera_rig.pitch = -0.1
	player.get_up()
	player.velocity = Vector3.ZERO
	player.global_position = sea + Vector3(0, 1.25, 19)
	GameState.energy = 100.0
	GameState.health = 100.0
	await _steps(5)
	Input.action_press("move_forward")
	Input.action_press("run")
	var did := []
	var still := 0
	var longest := 0
	var steps := 0
	var dived := 0
	var before := player.global_position
	while player.global_position.z > sea.z - 14.6 and steps < 750:
		var z := player.global_position.z - sea.z
		_hold("jump", (z < 15.6 and z > 14.6) or (z < 8.3 and z > 7.6) or dived > 45)
		if player.swimming and dived == 0:
			Input.action_press("crouch")
		if player.diving:
			dived += 1
		if dived > 45:
			Input.action_release("crouch")
			if not player.diving:
				dived = 1
		await _steps(1)
		steps += 1
		still = still + 1 if player.global_position.distance_to(before) < 0.4 / 30.0 else 0
		longest = maxi(longest, still)
		before = player.global_position
		var doing: String = "dive" if player.diving else "swim" if player.swimming and not player.busy else player.body().pose
		if doing in ["vault", "mantle", "swim", "dive", "climb"] and not did.has(doing):
			did.append(doing)
	for action: String in ["move_forward", "run", "jump", "crouch"]:
		Input.action_release(action)
	_t.check(did == ["vault", "mantle", "swim", "dive", "climb"], "a wall, a block, a drop into the sea, a dive and a ladder (%s, %.1f s)" % [did, steps / 30.0])
	_t.check(longest < 15, "all in one go: never still for as long as a quarter of a second (%d steps, ends at %s)" % [longest, player.global_position - sea])


func _hold(action: String, on: bool) -> void:
	if on and not Input.is_action_pressed(action):
		Input.action_press(action)
	elif not on and Input.is_action_pressed(action):
		Input.action_release(action)


func _slab(main: Node, at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	main.add_child(body)
	body.global_position = at


# --- Boats -----------------------------------------------------------------------------------

## Open water off the pier, `out` m beyond the wreck, and which way the open sea is.
func _off_the_pier(main: Node, out: float) -> Vector3:
	var way: Vector3 = main.pier.get_meta("end") - main.pier.get_meta("start")
	way.y = 0.0
	return Vector3(main.systems["sea_floor"].spot.x, main.water.level, main.systems["sea_floor"].spot.z) + way.normalized() * out


## You, afloat near `at`, so that what is there is awake, and out of its way.
func _watch(main: Node, at: Vector3) -> void:
	main.player.get_up()
	main.player.global_position = at + Vector3(0.0, -1.3, 0.0)
	main.player.velocity = Vector3.ZERO
	main.camera_rig.snap_to_target()
	GameState.energy = 100.0
	GameState.health = 100.0


func _launch(main: Node, id: String, at: Vector3, yaw: float) -> Node3D:
	var boat: Node3D = main.spawn_vehicle(id, at, yaw, "test:%s:%d" % [id, randi()])
	boat.pilot = Helm.new()
	return boat


func _on_the_swell(main: Node) -> void:
	main.weather.at_once("clear")
	var at := _off_the_pier(main, 90.0)
	_watch(main, at + Vector3(0, 0, 30))
	await _t.frames(3)
	var kinds := ["base.skiff", "base.speedboat", "base.trawler", "base.yacht", "base.jet_ski", "base.boat"]
	var boats: Array[Node3D] = []
	for i in kinds.size():
		boats.append(_launch(main, kinds[i], at + Vector3(0, 0, -16.0 * i), 1.1))  # (bows on to it)
	var most := {}
	var pitch := {}
	for boat in boats:
		most[boat] = Vector3.ZERO
	# (Forty seconds of it. In twelve the trawler may be among waves that happen to run together,
	# and the dinghy among such as cancel out.)
	const LONG := 2400
	for step in 200 + LONG:
		await _steps(1)
		if step < 200:
			continue
		for boat in boats:
			most[boat] = (most[boat] as Vector3).max((boat.riding as Vector3).abs())
			pitch[boat] = float(pitch.get(boat, 0.0)) + absf(boat.riding.y) / LONG
	var said: Array[String] = []
	var within := true
	for boat in boats:
		var up: Vector3 = most[boat]
		said.append("%s %.2f m %.0f and %.0f deg" % [boat.vehicle_id.get_slice(".", 1), up.x, rad_to_deg(up.y), rad_to_deg(up.z)])
		within = within and up.x > 0.05 and up.x < 1.3 and up.y > 0.004 and up.y < 0.35 and up.z > 0.004 and up.z < 0.4
	_t.check(within, "every hull heaves, pitches and rolls on the swell, and none too far (%s)" % ", ".join(said))
	# (All along, not at the worst of it: one wave that the trawler met end on would decide it.)
	_t.check(pitch[boats[0]] > pitch[boats[2]] * 1.2, "a dinghy pitches more than a trawler (%.2f and %.2f deg, at most %.1f and %.1f)" % [rad_to_deg(pitch[boats[0]]), rad_to_deg(pitch[boats[2]]), rad_to_deg(most[boats[0]].y), rad_to_deg(most[boats[2]].y)])
	_t.check(absf(boats[0].global_position.y - main.water.level) < 0.3, "its body stays at the level of the sea")
	for boat in boats:
		boat.queue_free()
	await _steps(2)


func _how_they_go(main: Node) -> void:
	var at := _off_the_pier(main, 60.0)
	var out := at - _off_the_pier(main, 0.0)
	var yaw := atan2(-out.x, -out.z)
	var kinds := ["base.jet_ski", "base.skiff", "base.speedboat", "base.yacht", "base.trawler"]
	var planes := {}
	var fastest := {}
	var about := {}
	var slid := {}
	for id: String in kinds:
		_watch(main, at)
		var boat := _launch(main, id, at + Vector3(0, 0, 12), yaw)
		boat.pilot.asked = Vector3(1, 0, 0)
		var steps := 0
		while steps < 450:
			await _steps(1)
			steps += 1
			fastest[id] = maxf(fastest.get(id, 0.0), boat.speed)
		planes[id] = boat.planing
		# Then hard over, until it has come about.
		boat.pilot.asked = Vector3(1, 1, 0)
		var before: float = boat.rotation.y
		var turned := 0.0
		steps = 0
		slid[id] = 0.0
		while turned < PI and steps < 1200:
			await _steps(1)
			steps += 1
			turned += absf(wrapf(boat.rotation.y - before, -PI, PI))
			before = boat.rotation.y
			slid[id] = maxf(slid[id], absf(boat.slip))
		about[id] = steps / 30.0
		boat.free()
	print("BOATS fastest %s, planing %s, about %s, sideways %s" % [fastest, planes, about, slid])
	_t.check(planes["base.speedboat"] > 0.95 and planes["base.jet_ski"] > 0.95 and planes["base.skiff"] > 0.95, "light hulls come up and plane")
	_t.check(planes["base.trawler"] == 0.0 and planes["base.yacht"] == 0.0, "heavy ones never do")
	_t.check(fastest["base.speedboat"] > 22.0 and fastest["base.trawler"] < 9.0 and fastest["base.trawler"] > 6.0, "a speedboat does %.0f m/s, a trawler %.0f" % [fastest["base.speedboat"], fastest["base.trawler"]])
	_t.check(about["base.jet_ski"] < about["base.speedboat"] and about["base.speedboat"] < about["base.trawler"] and about["base.trawler"] > about["base.jet_ski"] * 1.8,
		"the heavier, the longer to come about (jet ski %.1f s, speedboat %.1f, trawler %.1f)" % [about["base.jet_ski"], about["base.speedboat"], about["base.trawler"]])
	_t.check(slid["base.speedboat"] > 1.0, "in a turn they slide sideways (%.1f m/s)" % slid["base.speedboat"])


## On a device with little to spare, and three steps to a picture, those far off go once for
## each picture, and get as far.
func _by_the_picture(main: Node) -> void:
	var at := _off_the_pier(main, 90.0)
	_watch(main, at + Vector3(0, 0, 60))
	Engine.max_fps = 200  # (of the 600 steps a second that make these checks quick)
	var went := []
	var moved := []
	for spares: bool in [false, true]:
		Screen.sparing = spares
		var boat := _launch(main, "base.speedboat", at, PI * 0.5)
		boat.pilot.asked = Vector3(1, 0, 0)
		await _steps(1)
		var from := boat.global_position
		var was := from
		moved.append(0)
		for step in (300) / 2:
			await _steps(1)
			moved[-1] += int(boat.global_position != was)
			was = boat.global_position
		went.append(Vector2(boat.global_position.x - from.x, boat.global_position.z - from.z).length())
		boat.free()
	Screen.sparing = false
	Engine.max_fps = 0
	_t.check(absf(went[1] - went[0]) < went[0] * 0.04 and moved[0] > 290 and moved[1] < 200,
			"far off, a boat goes once a picture and as far as one that takes every step (%.1f and %.1f m in five seconds, moved in %d and %d steps)" % [went[0], went[1], moved[0], moved[1]])


func _into_each_other(main: Node) -> void:
	var at := _off_the_pier(main, 90.0)
	_watch(main, at + Vector3(0, 0, 30))
	var one := _launch(main, "base.speedboat", at, 0.0)
	var other := _launch(main, "base.trawler", at + Vector3(0, 0, -45), PI * 0.5)
	one.pilot.asked = Vector3(1, 0, 0)
	await _steps(1)
	var closest := INF
	for step in (420) / 2:
		await _steps(1)
		closest = minf(closest, one.global_position.distance_to(other.global_position))
	_t.check(closest > 2.4 and closest < 9.0, "a boat run into another stops at it (%.1f m between their middles)" % closest)
	_t.check(one.health < 99.0 and other.global_position.distance_to(at + Vector3(0, 0, -45)) > 0.1, "it takes harm, and the other one a push")
	_t.check(one.health < other.health, "the lighter comes off worse (%.0f and %.0f)" % [one.health, other.health])
	one.free()
	other.free()


## Flat out at the beach, and off it again.
func _onto_the_sand(main: Node) -> void:
	var deep := _off_the_pier(main, 0.0)
	var in_way: Vector3 = main.pier.get_meta("start") - main.pier.get_meta("end")
	in_way.y = 0.0
	in_way = in_way.normalized()
	var aside := Vector3(-in_way.z, 0.0, in_way.x) * 30.0
	for id: String in ["base.speedboat", "base.jet_ski"]:
		_watch(main, deep + aside)
		var boat := _launch(main, id, deep + aside, atan2(-in_way.x, -in_way.z))
		boat.pilot = null
		main.player.enter_vehicle(boat)
		GameState.health = 100.0
		Input.action_press("move_forward")
		var fastest := 0.0
		var steps := 0
		while not boat.aground and steps < 1200:
			await _steps(1)
			steps += 1
			fastest = maxf(fastest, boat.speed)
		await _steps(120)
		Input.action_release("move_forward")
		var left: float = main.water.over_ground(boat.global_position.x, boat.global_position.z)
		_t.check(fastest > 12.0 and absf(boat.speed) < 1.0 and left > 0.2 and left < 2.5 and boat.health > 50.0 and boat.health < 100.0, "a %s driven at the beach at %.0f m/s runs aground (in %.1f m of water, %.0f left of it)" % [id.get_slice(".", 1), fastest, left, boat.health])
		_t.check(main.player.vehicle == boat and GameState.health > 60.0, "which jolts whoever has the helm and no more (%.0f)" % GameState.health)
		Input.action_press("move_back")
		var before := boat.global_position
		await _steps(300)
		Input.action_release("move_back")
		_t.check(boat.global_position.distance_to(before) > 3.0 and not boat.aground, "and backs off it (%.1f m)" % boat.global_position.distance_to(before))
		main.player.exit_vehicle()
		boat.free()


func _going_down(main: Node) -> void:
	var at := _off_the_pier(main, 5.0)
	_watch(main, at + Vector3(0, 0, 25))
	var boat := _launch(main, "base.speedboat", at, 0.0)
	boat.pilot.asked = Vector3(1, 0, 0)
	boat.holes = 0.03
	await _steps(600)
	var slow: float = boat.speed
	_t.check(boat.filled > 0.1 and not boat.sunk, "holed, it takes on water (%.0f%% after 10 s)" % (boat.filled * 100.0))
	var kept: Dictionary = JSON.parse_string(JSON.stringify(boat.state_to_dict()))
	_t.check(kept.has("leaks"), "which the save knows")
	boat.pilot.asked = Vector3.ZERO
	boat.holes = 0.2
	var steps := 0
	while not boat.sunk and steps < 600:
		await _steps(1)
		steps += 1
	_t.check(boat.sunk, "and in the end it founders (%.1f m/s before that)" % slow)
	await _steps(2400)
	var bed: float = main.world_gen.height(boat.global_position.x, boat.global_position.z)
	_t.check(boat.global_position.y < main.water.level - 2.0 and absf(boat.global_position.y - bed) < 1.6, "it goes to the bottom and lies there (%.1f m down)" % (main.water.level - boat.global_position.y))
	boat.free()
	# With you in it you are not taken along.
	boat = _launch(main, "base.skiff", at, 0.0)
	boat.pilot = null
	main.player.enter_vehicle(boat)
	boat.holes = 0.6
	await _steps(200)
	_t.check(main.player.vehicle == null and boat.sunk, "whoever is in it swims")
	boat.free()


# --- What lives there ------------------------------------------------------------------------

func _what_lives_there(main: Node) -> void:
	var life: Node3D = main.systems["sea_life"]
	main.player.get_up()
	main.player.global_position = Vector3(2.5, 0.3, 22)
	await _steps(1500)
	_t.check(life._gardens.is_empty() and life.get_child_count() == 0 and not life.visible, "ashore there is nothing of the sea")
	var at := _off_the_pier(main, 0.0)
	_watch(main, at)
	var began := Time.get_ticks_usec()
	await _steps(900)
	var plants := 0
	var kinds := {}
	for garden: RefCounted in life._gardens.values():
		kinds[garden.kind] = true
		for bed: MultiMeshInstance3D in garden.root.get_children():
			plants += bed.multimesh.instance_count
	print("SEA_LIFE %d squares, %d plants, %d shoals, kinds %s, %.0f us a step with all else" % [life._gardens.size(), plants, life.shoals.size(), kinds.keys(), (Time.get_ticks_usec() - began) / 900.0])
	_t.check(plants > 200 and kinds.size() > 1, "in the water things grow all round, not the same everywhere (%d)" % plants)
	_t.check(life.shoals.size() >= 3, "and shoals go about (%d)" % life.shoals.size())
	var clear := true
	for one: RefCounted in life.shoals:
		var y: float = one.node.position.y
		clear = clear and y > main.world_gen.height(one.node.position.x, one.node.position.z) and y < main.water.level
	_t.check(clear, "each in the water, over the floor")
	# Put in the middle of a shoal, they are off.
	var shoal: RefCounted = life.shoals[0]
	shoal.fright = 0.0
	shoal.node.position = main.player.global_position + Vector3(2.0, 0.5, 0.0)
	await _steps(60)
	_t.check(shoal.fright > 0.9 and shoal.pace > 1.2, "whoever swims into a shoal scares it (%.1f m/s)" % shoal.pace)
	var cost := 0
	for i in 200:
		var from := Time.get_ticks_usec()
		life._process(1.0 / 30.0)
		cost += Time.get_ticks_usec() - from
	_t.check(cost / 200 < 1500, "all of them take %d us a frame" % (cost / 200))


# --- The whole coast -------------------------------------------------------------------------

func _go_to(main: Node, at: Vector3) -> void:
	main.player.get_up()
	main.player.global_position = at
	main.player.velocity = Vector3.ZERO
	main.camera_rig.snap_to_target()
	main.city.settle(at)
	main.terrain.build_near_now(at)
	GameState.energy = 100.0
	GameState.health = 100.0


func _moored(main: Node) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for one: Node3D in main.dynamic_root.get_children():
		if String(one.get("key")).begins_with("mooring:"):
			out.append(one)
	return out


## In the streets, well away from the water, nothing of all this is at work.
func _inland(main: Node) -> void:
	_go_to(main, Vector3(2.5, 0.3, 22.0))
	main.systems["sea_traffic"].process_mode = Node.PROCESS_MODE_INHERIT
	await _steps(240)
	var boats := _moored(main)
	var at_work := 0
	for step in (60) / 2:
		await _steps(1)
		at_work += boats.filter(func(boat: Node3D) -> bool: return boat.is_physics_processing()).size()
	_t.check(at_work <= boats.size() * 6, "with you in town the boats in the harbour are asleep (%.1f of %d looked up in a step)" % [at_work / 30.0, boats.size()])
	_t.check(main.systems["sea_traffic"].boats.is_empty(), "and none go about")
	var said: Array[String] = []
	var sum := 0.0
	for name: String in ["sea_floor", "sea_traffic", "sea_life", "sea_sites", "salvage", "wakes"]:
		var system: Node = main.systems[name]
		var from := Time.get_ticks_usec()
		for i in 200:
			if system.has_method("_process"):
				system._process(1.0 / 30.0)
			if system.has_method("_physics_process"):
				system._physics_process(1.0 / 30.0)
		var took := (Time.get_ticks_usec() - from) / 200.0
		sum += took
		said.append("%s %.1f" % [name, took])
	main.systems["sea_traffic"].process_mode = Node.PROCESS_MODE_DISABLED
	_t.check(sum < 60.0, "the sea takes %.0f us of a frame there (%s)" % [sum, ", ".join(said)])
	# Put at the helm from there (a mission does, and a save), you do not wait for it to wake.
	var boat := _boat_of(main, "base.speedboat")
	for step in (120) / 2:
		if not boat.is_physics_processing():
			break
		await _steps(1)
	var slept: bool = not boat.is_physics_processing()
	main.player.enter_vehicle(boat)
	_t.check(slept and boat.is_physics_processing(), "one that sleeps is awake as soon as you have the helm (%s, %s)" % ["asleep" if slept else "awake", "then awake" if boat.is_physics_processing() else "still asleep"])
	main.player.exit_vehicle()
	_go_to(main, Vector3(2.5, 0.3, 22.0))


func _where_they_lie(main: Node) -> void:
	main.weather.at_once("clear")
	var berths: Array = main.region["world"]["harbour"]["berths"]
	var boats := _moored(main)
	_t.check(boats.size() == berths.size() + 1, "there is a boat at every berth, and the submarine (%d)" % boats.size())
	var kinds := {}
	var wrong: Array[String] = []
	for boat in boats:
		kinds[boat.vehicle_id] = true
		var home: Vector3 = boat.global_position
		var deep: float = main.water.over_ground(home.x, home.z)
		_go_to(main, home + Vector3(0, 0.3, 0) + boat.global_basis.x * (boat._half.y + 2.5))
		await _steps(300)
		var off: float = Vector2(boat.global_position.x - home.x, boat.global_position.z - home.z).length()
		if deep < boat.draws() + 0.3 or off > 0.8 or absf(boat.global_position.y - main.water.level) > 0.3 or boat.sunk or boat.health < 99.0:
			wrong.append("%s %s: %.1f m of water, %.1f m off, y %.1f, %.0f" % [boat.key, boat.vehicle_id, deep, off, boat.global_position.y, boat.health])
	_t.check(wrong.is_empty(), "each lies afloat where it was tied up (%s)" % [wrong])
	_t.check(kinds.size() >= 6, "of %d kinds" % kinds.size())
	var save: String = JSON.stringify(main.build_save_data())
	_t.check(save.length() < 50000, "the save with all of them is %d bytes" % save.length())


func _boat_of(main: Node, id: String) -> Node3D:
	for boat in _moored(main):
		if boat.vehicle_id == id:
			return boat
	return null


func _fuel_at_the_dock(main: Node) -> void:
	_t.check(main.gas_stations.docks.size() == 1, "the marina has a pump at the water")
	var dock: Vector3 = main.gas_stations.docks[0]
	var boat := _boat_of(main, "base.speedboat")
	_go_to(main, dock + Vector3(0, 0.3, 0))
	boat.global_position = Vector3(dock.x, main.water.level, dock.z)
	main.player.enter_vehicle(boat)
	boat.fuel = 20.0
	GameState.money = 5000
	await _steps(1500)
	_t.check(boat.fuel > boat.fuel_capacity - 1.0 and GameState.money < 4900, "a boat fills up there and pays (%.0f l, %d)" % [boat.fuel, GameState.money])
	boat.fuel = 0.0
	boat.global_position = _off_the_pier(main, 60.0)
	Input.action_press("move_forward")
	await _steps(300)
	Input.action_release("move_forward")
	_t.check(absf(boat.speed) < 1.2, "out of it there are only the paddles (%.1f m/s)" % boat.speed)
	main.player.exit_vehicle()


func _under_in_a_submarine(main: Node) -> void:
	var sub: Node3D = _boat_of(main, "base.submarine")
	var player: CharacterBody3D = main.player
	var level: float = main.water.level
	_t.check(sub is Submarine and sub.global_position.distance_to(main.landmark("sea_lab")["pos"]) < 25.0, "a submarine lies at the research barge")
	var deep := Vector3(420, level, 100)
	_t.check(main.water.over_ground(deep.x, deep.z) > 42.0, "beyond the drop-off it is %.0f m deep" % main.water.over_ground(deep.x, deep.z))
	_go_to(main, deep + Vector3(0, 1, 0))
	sub.global_position = deep
	player.enter_vehicle(sub)
	await _steps(30)
	_t.check(sub.under < 0.2, "it floats")
	Input.action_press("sink")
	var steps := 0
	while sub.under < 12.0 and steps < 750:
		await _steps(1)
		steps += 1
	Input.action_release("sink")
	_t.check(sub.under >= 12.0 and sub.submerged(), "with its tanks full it goes down (12 m in %.0f s)" % (steps / 30.0))
	await _steps(360)
	var held: float = sub.under
	await _steps(240)
	_t.check(absf(sub.under - held) < 0.6 and held < 22.0, "and hangs where it is once they are trimmed (%.1f m)" % sub.under)
	_t.check(sub._lamps[0].visible and sub.air < 1.0 and main.systems["diving"].breath_left() == sub.air, "its lamps are on, and you breathe its air (%.2f)" % sub.air)
	_t.check(GameState.health > 99.0 and not player.diving, "dry")
	# Out through the hatch, and in again.
	player.exit_vehicle()
	await _steps(20)
	_t.check(player.vehicle == null and player.diving and player.global_position.y < level - 8.0, "the hatch opens under water, and out you swim")
	player.global_position = sub.global_position + Vector3(0, 0.8, 0)
	await _steps(3)
	_t.check(sub.can_interact(player), "and back in")
	player.enter_vehicle(sub)
	Input.action_press("sink")
	steps = 0
	while sub.under < sub.good_for() + 2.5 and steps < 1800:
		await _steps(1)
		steps += 1
	Input.action_release("sink")
	var dry: float = sub.filled
	await _steps(300)
	_t.check(sub.under > sub.good_for() and sub.filled > dry, "deeper than it is good for, it leaks (%.1f m, %.1f%%)" % [sub.under, sub.filled * 100.0])
	Input.action_press("rise")
	steps = 0
	while sub.under > 0.3 and steps < 2700:
		await _steps(1)
		steps += 1
	Input.action_release("rise")
	_t.check(sub.under <= 0.3 and not sub.sunk, "with the water blown out it comes up (%.0f s)" % (steps / 30.0))
	await _steps(300)
	_t.check(sub.air > 0.9, "where its air is fresh again")
	player.exit_vehicle()


func _brought_up_and_sold(main: Node) -> void:
	var sites: Node3D = main.systems["sea_sites"]
	var salvage: Node3D = main.systems["salvage"]
	var diving: Node = main.systems["diving"]
	var player: CharacterBody3D = main.player
	var depths: Array[String] = []
	var shallowest := INF
	for i in sites._places.size():
		var deep: float = main.water.level - sites.spot(i).y
		depths.append("%s %.0f m" % [sites._places[i]["site"], deep])
		shallowest = minf(shallowest, deep)
		sites.build(i)
	_t.check(shallowest > 5.0 and sites._places.size() >= 4, "wrecks and stranger things lie off the coast (%s)" % ", ".join(depths))
	var buried: Array[String] = []
	for relic: Node3D in sites.relics:
		var ground: float = main.world_gen.height(relic.global_position.x, relic.global_position.z)
		if relic.global_position.y < ground - 0.15 or relic.global_position.y > ground + 9.0:
			buried.append("%s %.1f" % [relic.id, relic.global_position.y - ground])
	_t.check(sites.relics.size() >= 10 and buried.is_empty(), "with %d things to bring up, none in the sand (%s)" % [sites.relics.size(), buried])
	var find: Node3D = sites.relics[0]
	_go_to(main, find.global_position + Vector3(0.6, 0.3, 0.6))
	diving.start(player)
	await _steps(2)
	player.global_position = find.global_position + Vector3(0.6, -0.6, 0.6)
	diving._left = player.global_position
	await _steps(2)
	_t.check(player.focus == find, "a diver beside one can take it (%s)" % [player.focus])
	find.interact(player)
	_t.check(salvage.net == [find.id] and not find.visible, "it goes into the net")
	var kept: Dictionary = JSON.parse_string(JSON.stringify(main.build_save_data()))
	_t.check(kept["systems"]["salvage"]["net"] == [find.id] and kept["systems"]["sea_sites"]["taken"] == [find.key], "and into the save")
	# To the counter.
	main.day_night.set_time(11.0)
	_go_to(main, salvage.counter.to_global(Vector3(0, -0.9, 1.0)))
	await _steps(40)
	_t.check(player.is_on_floor() and player.focus == salvage.counter, "on the pier there is a counter to stand at (%s)" % [player.focus])
	var money := GameState.money
	var price: int = Content.items[find.id]["economy"]["price"]
	salvage.counter.interact(player)
	_t.check(GameState.money == money + price and salvage.net.is_empty(), "where they pay for it (%d)" % (GameState.money - money))
	GameState.money = 5000
	salvage.counter.interact(player)
	_t.check(salvage.has_tank and GameState.money == 5000 - salvage.TANK_PRICE and diving.tank == diving.TANK, "and sell a tank")
	_go_to(main, _off_the_pier(main, 0.0) + Vector3(8, -4, 0))
	diving.start(player)
	diving.breath = 10.0
	Input.action_press("crouch")
	await _steps(1500)
	Input.action_release("crouch")
	_t.check(player.diving and GameState.health > 99.0 and diving.breath > 9.0 and diving.tank < diving.TANK - 20.0, "with it you stay down (%.0f s left)" % diving.tank)
	kept = JSON.parse_string(JSON.stringify(salvage.save()))
	salvage.restore({})
	var without: bool = salvage.has_tank
	salvage.restore(kept)
	_t.check(not without and salvage.has_tank and diving.tank > 150.0, "which is kept too")
	player.get_up()


func _going_about(main: Node) -> void:
	var traffic: Node3D = main.systems["sea_traffic"]
	main.day_night.set_time(2.0)
	var night: int = traffic.wanted()
	main.day_night.set_time(13.0)
	_t.check(traffic.wanted() > night, "there are more boats about by day than at night (%d and %d)" % [traffic.wanted(), night])
	var eye := Vector3(300, main.water.level, 100)
	_go_to(main, eye)
	var where := [Vector3(290, 0, 60), Vector3(330, 0, 150), Vector3(360, 0, 40), Vector3(330, 0, -20), Vector3(300, 0, 200)]
	var ids: Array = traffic.WHO.keys()
	var boats: Array[Node3D] = []
	for i in ids.size():
		boats.append(traffic.send(ids[i], where[i], i * 1.3))
	# (These five and nobody else: the system itself, which sends and takes away, does not look.)
	traffic.set_process(false)
	traffic.process_mode = Node.PROCESS_MODE_INHERIT
	var came_from := {}
	for boat in boats:
		came_from[boat] = boat.global_position
	var went := {}
	var shallowest := INF
	for step in (3600) / 2:
		await _steps(1)
		if step % 20 == 0:
			main.player.global_position = eye + Vector3(0, -1.3, 0)
			for boat in boats:
				went[boat] = maxf(went.get(boat, 0.0), boat.global_position.distance_to(came_from[boat]))
				shallowest = minf(shallowest, main.water.over_ground(boat.global_position.x, boat.global_position.z) - boat.draws())
	var afloat := boats.all(func(boat: Node3D) -> bool: return not boat.sunk and not boat.aground and boat.health > 80.0)
	_t.check(afloat and shallowest > 0.0, "five skippers go about for a minute and none runs aground (%.1f m to spare; %s)" % [shallowest,
			", ".join(boats.map(func(boat: Node3D) -> String: return "%s %.0f health%s%s" % [boat.def["id"], boat.health, ", sunk" if boat.sunk else "", ", aground" if boat.aground else ""]))])
	_t.check(went.values().max() > 40.0 and went.values().all(func(far: float) -> bool: return far > 5.0), "they get somewhere (%s m)" % [went.values().map(func(far: float) -> int: return int(far))])
	# One of them taken.
	var boat: Node3D = boats[3]
	boat.speed = 0.0
	boat.got_in(main.player)
	_t.check(main.player.vehicle == boat and boat.pilot == null, "stop one and it is yours")
	_t.check(main.get_children().any(func(one: Node) -> bool: return one is Node3D and one.get("body") != null and one.has_method("_look_for_land")), "its skipper swims")
	traffic._look_in = 0.0
	traffic.set_process(true)
	# (It looks once a picture, and as fast as this runs three steps can go by in one.)
	for i in 2:
		await main.get_tree().process_frame
	await _t.frames(1)
	_t.check(boat.get_parent() == main.dynamic_root and main.player.vehicle == boat, "and it stays when they are gone")
	main.player.exit_vehicle()
