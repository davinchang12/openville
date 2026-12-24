extends RefCounted
## core/diving.gd and core/sea_floor.gd: under water, for as long as a breath lasts, and what
## there is to go down for.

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
	while GameState.money == money and steps < 600:
		await _steps(1)
		steps += 1
	t.check(player.diving and GameState.money > money, "held down, the key that crouches dives, down to a crate and what is in it (%d after %.1f s)" % [GameState.money - money, steps / 60.0])
	t.check(diving.breath < diving.full_breath() - steps / 60.0 + 0.6, "on one breath (%.1f s left)" % diving.breath)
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
	steps = 0
	while player.diving and steps < 1800:
		await _steps(1)
		steps += 1
	await _steps(60)
	await _t.frames(3)
	t.check(not player.diving and player.swimming and level - player.global_position.y < 1.6, "left alone it comes up by itself (%.0f s)" % (steps / 60.0))
	t.check(not diving.under and env.fog_density < 0.02 and AudioServer.get_bus_effect_count(0) == 0, "and up there everything is as before")
	await _steps(400)
	t.check(diving.breath_left() == 1.0, "a few breaths and it can go again")

	t.check(main.systems["diving"]._bed.get_child_count() > 4, "the sea floor is laid out round it")

	var kept: Dictionary = JSON.parse_string(JSON.stringify(sea.save()))
	sea.restore({})
	var full: bool = sea._crates.all(func(crate: Node3D) -> bool: return crate.visible)
	sea.restore(kept)
	t.check(full and not sea._crates[0].visible and sea._crates[1].visible, "a crate once opened stays open in the save")
	await _without_a_stop(main, player, Vector3(sea.spot.x + 25.0, level, sea.spot.z))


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
	while player.global_position.z > sea.z - 14.6 and steps < 1500:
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
		still = still + 1 if player.global_position.distance_to(before) < 0.4 / 60.0 else 0
		longest = maxi(longest, still)
		before = player.global_position
		var doing: String = player.body().pose if player.busy else "dive" if player.diving else "swim" if player.swimming else player.body().pose
		if doing in ["vault", "mantle", "swim", "dive", "climb"] and not did.has(doing):
			did.append(doing)
	for action: String in ["move_forward", "run", "jump", "crouch"]:
		Input.action_release(action)
	_t.check(did == ["vault", "mantle", "swim", "dive", "climb"], "a wall, a block, a drop into the sea, a dive and a ladder (%s, %.1f s)" % [did, steps / 60.0])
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
