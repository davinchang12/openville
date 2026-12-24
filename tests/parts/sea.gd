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
	var above := Vector3(sea.spot.x + 2.6, level - 1.35, sea.spot.z + 1.8)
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
	await _steps(120)
	t.check(diving.breath_left() == 1.0, "a few breaths and it can go again")

	var kept: Dictionary = JSON.parse_string(JSON.stringify(sea.save()))
	sea.restore({})
	var full: bool = sea._crates.all(func(crate: Node3D) -> bool: return crate.visible)
	sea.restore(kept)
	t.check(full and not sea._crates[0].visible and sea._crates[1].visible, "a crate once opened stays open in the save")
