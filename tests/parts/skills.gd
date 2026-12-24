extends RefCounted
## core/skills.gd: getting better by doing, and the slow seconds.


func run(t: Node) -> void:
	var main: Node = await t.world()
	var skills: Node = main.systems["skills"]
	var player: CharacterBody3D = main.player
	skills.restore({})
	t.check(skills.share(&"stamina") == 0.0 and player.run_cost == 1.0, "nobody starts out good at anything")
	skills.practise(&"stamina", 100.0)
	var half: float = skills.share(&"stamina")
	skills.practise(&"stamina", 100.0)
	t.check(absf(half - 0.5) < 0.001 and skills.share(&"stamina") - half < half, "practice helps, the first of it most (%.2f, %.2f)" % [half, skills.share(&"stamina")])
	t.check(player.run_cost < 0.7, "a run takes less out of them (%.2f of it)" % player.run_cost)
	var before: float = main.systems["diving"].full_breath()
	skills.practise(&"breath", 300.0)
	t.check(before == 15.0 and main.systems["diving"].full_breath() > 35.0, "a breath of 15 s becomes one of %.0f" % main.systems["diving"].full_breath())
	var kept: Dictionary = JSON.parse_string(JSON.stringify(skills.save()))
	skills.restore({})
	var gone: float = skills.share(&"breath")
	skills.restore(kept)
	t.check(gone == 0.0 and skills.share(&"breath") > 0.8 and player.run_cost < 0.7, "it is in the save, and an old one without it still loads")

	skills.practise(&"shooting", 300.0)
	t.check(player.spread > skills.SPREAD_LEAST and player.spread < 0.65, "a practised hand shoots closer to where it aims (%.2f as wide)" % player.spread)

	var car: Node3D = main.spawn_vehicle("base.hatchback", player.global_position + Vector3(0, 0.1, 8), 0.0, "test:car")
	skills.practise(&"driving", 300.0)
	player.enter_vehicle(car)
	await t.frames(5)
	var held: float = car.skill
	player.exit_vehicle()
	await t.frames(40)
	t.check(held > 1.05 and car.skill == 1.0, "a practised driver gets more out of the tyres (%.2f), and only while driving" % held)
	car.queue_free()
	player.velocity = Vector3(0, 0, -8)
	var heavy: float = main.systems["stealth"].carries()
	skills.practise(&"stealth", 300.0)
	player.velocity = Vector3(0, 0, -8)
	t.check(heavy > 10.0 and main.systems["stealth"].carries() < heavy * 0.75, "and practised feet are softer (%.0f m, then %.0f)" % [heavy, main.systems["stealth"].carries()])
	player.velocity = Vector3.ZERO

	skills.focus = 0.0
	t.check(not skills.can_focus(), "with nothing earned the world does not slow down")
	player.done_well.emit(0.5)
	t.check(is_equal_approx(skills.focus, 0.5), "doing something well earns it")
	skills.slow(true)
	await t.frames(40)
	var slow := Engine.time_scale
	skills.focus = 0.001
	await t.frames(60)
	t.check(is_equal_approx(slow, skills.SLOW) and Engine.time_scale == 1.0 and not skills.slowed, "it lasts as long as there is any, and then the clock runs as before (%.2f)" % slow)
	t.check(AudioServer.playback_speed_scale == 1.0, "and so do the sounds")
