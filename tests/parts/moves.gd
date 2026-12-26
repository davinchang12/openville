extends RefCounted
## core/player.gd, core/climbing.gd and core/ladder.gd: a body with weight that answers at
## once, crouches, slides, rolls, and gets over, up and down what is really there. All of it
## on slabs of their own, high over the city.

const Ladder := preload("res://core/ladder.gd")
const PLACE := Vector3(-200, 260, -200)

var _t: Node
var _main: Node
var _player: CharacterBody3D
var _climbing: Node


func run(t: Node) -> void:
	_t = t
	_main = await t.world()
	_player = _main.player
	_climbing = _main.systems["climbing"]
	_main.camera_rig.yaw = 0.0
	_box(Vector3(0, -0.5, 0), Vector3(60, 1, 120))
	await _weight()
	await _low()
	await _slide()
	await _roll()
	await _vault()
	await _climb()
	await _never_through()
	await _hang()
	await _car()
	await _ladder()
	for action: String in ["move_forward", "move_back", "move_left", "move_right", "run", "jump", "crouch"]:
		Input.action_release(action)


func _box(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	_main.add_child(body)
	body.global_position = PLACE + at
	return body


func _steps(count: int) -> void:
	for i in ceili(count / 2.0):
		await _t.get_tree().physics_frame


func _stand(at: Vector3) -> void:
	for action: String in ["move_forward", "move_back", "move_left", "move_right", "run", "jump", "crouch"]:
		Input.action_release(action)
	_player.get_up()
	_player.velocity = Vector3.ZERO
	_player.global_position = PLACE + at
	_player.set_facing(0.0)
	GameState.energy = 100.0
	GameState.health = 100.0
	await _steps(6)


func _tap(action: String) -> void:
	Input.action_press(action)
	await _steps(2)
	Input.action_release(action)


func _flat() -> float:
	return Vector2(_player.velocity.x, _player.velocity.z).length()


func _here() -> Vector3:
	return _player.global_position - PLACE


func _weight() -> void:
	await _stand(Vector3(0, 0.05, 40))
	var from := _here()
	Input.action_press("move_forward")
	var moved := -1
	var walking := -1
	var most := 0.0
	var before := 0.0
	for i in (40) / 2:
		await _steps(1)
		if moved < 0 and _here().distance_to(from) > 0.004:
			moved = i + 1
		if walking < 0 and _flat() > 3.6:
			walking = i + 1
		most = maxf(most, _flat() - before)
		before = _flat()
	_t.check(moved > 0 and moved <= 2, "a key down and the body moves within two steps of 1/60 s (%d)" % moved)
	_t.check(walking <= 9 and most < 1.0, "it is walking after %d steps, and gathers its speed (%.2f m/s in the quickest step)" % [walking, most])
	Input.action_press("run")
	await _steps(50)
	_t.check(absf(_flat() - _player.RUN_SPEED) < 0.1, "running it is at 8 m/s (%.2f)" % _flat())
	# Round to the right: the body leans into it and the head goes first.
	Input.action_release("move_forward")
	Input.action_press("move_right")
	await _steps(6)
	var body: Node3D = _player.body()
	_t.check(body.lean.y < -0.02 and body.twist < -0.05, "turning right it leans right (%.2f) and the shoulders go first (%.2f)" % [body.lean.y, body.twist])
	await _steps(14)
	_t.check(_player.velocity.x > 5.0 and absf(_player.velocity.z) < 0.8, "a third of a second later it runs that way (%s)" % _player.velocity)
	Input.action_release("move_right")
	Input.action_release("run")
	await _steps(1)
	var still := _flat()
	var stopped := 0
	while _flat() > 0.05 and stopped < 60:
		await _steps(1)
		stopped += 1
	_t.check(still > 5.0 and stopped <= 16, "let go at a run it stops in %d steps, not in one" % stopped)
	await _steps(40)
	_t.check(body.lean == Vector2.ZERO and body.twist == 0.0, "and stands up straight again")


func _low() -> void:
	await _stand(Vector3(0, 0.05, 40))
	_player.crouch()
	Input.action_press("move_forward")
	await _steps(30)
	_t.check(_player.crouching and absf(_flat() - _player.CROUCH_SPEED) < 0.1 and _player.body().low, "crouched it goes at 2 m/s (%.2f)" % _flat())
	# Under a table 1.4 m high there is no room to stand.
	var table := _box(_here() + Vector3(0, 1.5, -1.5), Vector3(3, 0.2, 2))
	await _steps(45)
	_player.crouch()
	_t.check(_player.crouching and not _player.can_stand(), "under something low it stays down")
	await _steps(90)
	_player.crouch()
	await _steps(2)
	_t.check(not _player.crouching, "past it, it stands up")
	table.queue_free()


func _slide() -> void:
	await _stand(Vector3(0, 0.05, 40))
	Input.action_press("move_forward")
	Input.action_press("run")
	await _steps(60)
	# A bar 1.3 m over the ground, in the way of anyone on their feet.
	var bar := _box(_here() + Vector3(0, 1.8, -4.0), Vector3(6, 1.0, 0.3))
	await _steps(6)
	_player.crouch()
	_t.check(_player.sliding > 0.0 and _player.body().pose == "slide", "crouching at a run is a slide")
	var longest := 0
	while _player.sliding > 0.0 and longest < 120:
		await _steps(1)
		longest += 1
	_t.check(_here().z < bar.global_position.z - PLACE.z - 0.5, "it goes under a bar 1.3 m up (%.1f m past it)" % (bar.global_position.z - PLACE.z - _here().z))
	_t.check(longest > 25 and longest < 70, "and lasts %d steps" % longest)
	await _steps(30)
	_t.check(_flat() > 7.0 and not _player.crouching, "then the run goes on (%.1f m/s)" % _flat())
	bar.queue_free()


func _roll() -> void:
	var harm := [0.0, 0.0]
	for with_push in 2:
		await _stand(Vector3(0, 6.0, 40))
		_player.velocity = Vector3(0, 0, -3.0)
		_player.global_position = PLACE + Vector3(0, 6.0, 40)
		if with_push == 1:
			Input.action_press("move_forward")
		var rolled := false
		for i in (90) / 2:
			await _steps(1)
			rolled = rolled or _player.rolling > 0.0
		harm[with_push] = 100.0 - GameState.health
		_t.check(rolled == (with_push == 1) and _player.rolling == 0.0, "from 6 m %s" % ("going somewhere, it rolls and is up again" if with_push == 1 else "with nothing pressed, it lands on its feet"))
	_t.check(harm[1] < harm[0] * 0.6 and harm[0] > 30.0, "a roll takes half the harm (%.0f, not %.0f)" % [harm[1], harm[0]])


func _vault() -> void:
	var wall := _box(Vector3(0, 0.45, 20), Vector3(6, 0.9, 0.3))
	await _stand(Vector3(0, 0.05, 27))
	Input.action_press("move_forward")
	Input.action_press("run")
	while _here().z > 21.6:
		await _steps(1)
	Input.action_press("jump")
	var vaulted := false
	var slowest := INF
	var highest := 0.0
	var from := Time.get_ticks_msec()
	var steps := 0
	while _here().z > 18.0 and steps < 60:
		var before := _here().z
		await _steps(1)
		Input.action_release("jump")
		steps += 1
		slowest = minf(slowest, (before - _here().z) * 30.0)
		vaulted = vaulted or _player.body().pose == "vault"
		highest = maxf(highest, _here().y)
	_t.check(vaulted and steps < 30, "a wall 0.9 m high is vaulted at a run (%d steps for 3.6 m)" % steps)
	_t.check(slowest > 3.0, "and the run never stops for it (at its slowest %.1f m/s)" % slowest)
	_t.check(highest > 0.55 and highest < 1.2, "over the top, not through it (feet %.2f m up)" % highest)
	await _steps(10)
	_t.check(absf(_here().y) < 0.05 and _flat() > 6.0, "and lands running (%.1f m/s)" % _flat())
	wall.queue_free()


func _climb() -> void:
	# From close by, and from two steps off, where a jump brings the edge to the hands.
	for one: Array in [[1.7, 13.0], [2.35, 13.0], [1.7, 14.0], [2.35, 13.6]]:
		var high: float = one[0]
		var block := _box(Vector3(0, high * 0.5, 10), Vector3(6, high, 4))
		await _stand(Vector3(0, 0.05, one[1]))
		Input.action_press("move_forward")
		await _tap("jump")
		var steps := 0
		while (_player.busy or not _player.is_on_floor()) and steps < 75:
			await _steps(1)
			steps += 1
		Input.action_release("move_forward")
		await _steps(10)
		_t.check(absf(_here().y - high) < 0.06 and steps < 55, "up on something %.2f m high from %.1f m off (%.2f, after %d steps)" % [high, one[1] - 12.0, _here().y, steps])
		block.queue_free()
	var tower := _box(Vector3(0, 1.6, 10), Vector3(6, 3.2, 4))
	await _stand(Vector3(0, 0.05, 12.7))
	Input.action_press("move_forward")
	await _tap("jump")
	_t.check(not _player.busy and _player.velocity.y > 0.0, "out of reach from the ground, a jump is a jump")
	# ...at whose top the hands find the edge.
	var hung := false
	for i in (60) / 2:
		await _steps(1)
		hung = hung or (_player.busy and _climbing.doing.get("kind", "") == "hang")
	_t.check(hung, "but the hands reach the edge from the air, and it hangs there")
	tower.queue_free()


func _never_through() -> void:
	# A sill in front of a wall that goes on up; a slot too low for a body; a wall behind.
	var sill := _box(Vector3(0, 0.5, 10), Vector3(6, 1.0, 0.4))
	var wall := _box(Vector3(0, 2.0, 9.6), Vector3(6, 4.0, 0.4))
	await _stand(Vector3(0, 0.05, 11.0))
	_t.check(not _climbing.find(_player, Vector3(0, 0, -1), 0.45, 2.45, 1.2).has("landing"), "with a wall behind it a sill is not vaulted")
	Input.action_press("move_forward")
	var through := false
	for i in 12:
		await _tap("jump")
		await _steps(12)
		through = through or _here().z < 9.75
	_t.check(not through, "and jumping at it again and again never leads through the wall (%.2f)" % _here().z)
	sill.queue_free()
	wall.queue_free()
	var floor_ := _box(Vector3(0, 0.9, 9), Vector3(6, 1.8, 4))
	var roof := _box(Vector3(0, 2.7, 9), Vector3(6, 0.6, 4))  # (0.6 m of air between)
	await _stand(Vector3(0, 0.05, 11.7))
	var found: Dictionary = _climbing.find(_player, Vector3(0, 0, -1), 0.45, 2.45, 1.2)
	_t.check(found.is_empty() or not found["room"], "nor up to where there is no room for a body")
	floor_.queue_free()
	roof.queue_free()
	await _steps(2)


func _hang() -> void:
	var block := _box(Vector3(0, 6.0, 5), Vector3(6, 4.0, 4))
	await _stand(Vector3(0, 0.05, 7.5))
	await _steps(30)
	Input.action_press("move_forward")
	_player.global_position = PLACE + Vector3(0, 6.15, 7.4)
	_player.velocity = Vector3.ZERO
	var steps := 0
	while not _player.busy and steps < 30:
		await _steps(1)
		steps += 1
	Input.action_release("move_forward")
	await _steps(20)
	_t.check(_player.busy and absf(8.0 - _here().y - _climbing.HANG) < 0.05, "falling past an edge it is caught, hands on it and feet 2.1 m under (%.2f)" % (8.0 - _here().y))
	_t.check(GameState.health == 100.0, "and nothing hurts")
	var x := _here().x
	Input.action_press("move_right")
	await _steps(60)
	Input.action_release("move_right")
	_t.check(_here().x - x > 0.4, "hand over hand along it (%.2f m)" % (_here().x - x))
	Input.action_press("move_right")
	await _steps(400)
	Input.action_release("move_right")
	_t.check(_player.busy and _here().x < 3.0, "and not off its end (%.2f)" % _here().x)
	Input.action_press("move_forward")
	await _steps(90)
	Input.action_release("move_forward")
	_t.check(not _player.busy and absf(_here().y - 8.0) < 0.06, "up it goes (%.2f)" % _here().y)
	# Down again: caught once more, and let go.
	_player.global_position = PLACE + Vector3(0, 6.15, 7.4)
	Input.action_press("move_forward")
	await _steps(30)
	Input.action_release("move_forward")
	await _steps(20)
	var hanging: bool = _player.busy
	await _tap("crouch")
	await _steps(4)
	_t.check(hanging and not _player.busy and not _player.is_on_floor(), "and crouching lets go of it")
	block.queue_free()
	await _steps(80)


func _car() -> void:
	await _stand(Vector3(0, 0.05, 40))
	var car: Node3D = _main.spawn_vehicle("base.hatchback", PLACE + Vector3(0, 0.05, 30), PI * 0.5, "test:car")
	await _steps(30)
	# It faces west: its bonnet is at -x, and we come at it from the south.
	await _stand(Vector3(-1.5, 0.05, 32.6))
	var found: Dictionary = _climbing.find(_player, Vector3(0, 0, -1), 0.45, 2.45, 2.4)
	_t.check(found.has("landing") and found["high"] < 1.0, "a car's bonnet is as high as it looks (%.2f m) and can be vaulted" % found.get("high", 0.0))
	Input.action_press("move_forward")
	Input.action_press("run")
	await _steps(4)
	await _tap("jump")
	var steps := 0
	while (_player.busy or _here().z > 28.5) and steps < 60:
		await _steps(1)
		steps += 1
	_t.check(_here().z < 29.0 and absf(_here().y) < 0.1, "over it (%s)" % _here())
	Input.action_release("move_forward")
	Input.action_release("run")
	car.speed = 5.0
	await _stand(Vector3(-1.5, 0.05, 31.3))
	car.speed = 5.0
	_t.check(_climbing.find(_player, Vector3(0, 0, -1), 0.45, 2.45, 2.4).is_empty(), "but not while it drives")
	_main.dynamic_root.remove_child(car)
	car.queue_free()


func _ladder() -> void:
	var block := _box(Vector3(0, 3.0, -10), Vector3(6, 6.0, 4))
	var ladder: Node3D = Ladder.build(PLACE + Vector3(0, 0, -8), PLACE + Vector3(0, 6, -8), Vector3(0, 0, 1))
	_main.add_child(ladder)
	await _stand(Vector3(0, 0.05, -6.4))
	Input.action_press("move_forward")
	var steps := 0
	while _here().y < 5.95 and steps < 250:
		await _steps(1)
		steps += 1
	await _steps(30)
	Input.action_release("move_forward")
	await _steps(5)
	_t.check(absf(_here().y - 6.0) < 0.06 and _here().z < -8.0, "walking into a ladder it is climbed to the top (%s, %d steps)" % [_here(), steps])
	_t.check(ladder.can_interact(_player), "from up there it is something to use")
	ladder.interact(_player)
	await _steps(20)
	Input.action_press("crouch")
	var down := 0
	while _player.busy and down < 300:
		await _steps(1)
		down += 1
	Input.action_release("crouch")
	_t.check(absf(_here().y) < 0.1 and down < 75 and GameState.health == 100.0, "and slid down in %d steps, unhurt (%.2f)" % [down, _here().y])
	await _gone_under_your_hands(ladder)
	block.queue_free()
	_t.check(_main.pier == null or _t.get_tree().get_nodes_in_group("ladder").size() >= 1, "the pier has one")


## What you hold on to can go while you do: it lets go of you.
func _gone_under_your_hands(ladder: Node3D) -> void:
	await _stand(Vector3(0, 0.05, -6.4))
	Input.action_press("move_forward")
	var steps := 0
	while _here().y < 2.0 and steps < 150:
		await _steps(1)
		steps += 1
	Input.action_release("move_forward")
	var up: bool = _player.busy and _here().y >= 2.0
	ladder.free()
	await _steps(120)
	_t.check(up and not _player.busy and absf(_here().y) < 0.1, "a ladder that goes while you are on it lets you down (%s, %.2f m up)" % ["busy" if _player.busy else "free", _here().y])
	await _stand(Vector3(0, 0.05, 6))
	var car: Node3D = _main.spawn_vehicle("base.sedan", PLACE + Vector3(3, 0.2, 6), 0.0, "taken:moves")
	await _steps(5)
	_player.get_in(car)
	var at_it: bool = not _player.getting_in.is_empty()
	car.free()
	await _steps(10)
	_t.check(at_it and _player.getting_in.is_empty() and _player.vehicle == null, "and a car that goes as you open its door leaves you standing there")
	_player.getting_in = {}
