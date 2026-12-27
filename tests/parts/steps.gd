extends RefCounted
## Where pictures come thirty a second the game takes thirty steps instead of sixty
## (core/screen.gd: STEPS_HALVED). Nobody is to feel that in their hands: the same drive and
## the same run, taken both ways, end in the same place.

const Screen := preload("res://core/screen.gd")
const Injury := preload("res://core/injury.gd")
const TrafficCar := preload("res://core/traffic_car.gd")
const PAD := Vector3(0, 400, -2600)
const FASTER := 4
const KEYS: Array[String] = ["move_forward", "move_back", "move_left", "move_right", "run", "jump", "crouch", "handbrake"]
const CARS: Array[String] = ["base.sedan", "base.supercar", "base.bus", "base.scooter"]



## Comes last in every picture, and writes down where things are drawn in it.
class Eye extends Node:
	var car: Node3D
	var rig: Node3D
	var seen: Array[Array] = []  # [s since the last, where the car stands, is drawn, the camera, its speed, µs: when]

	func _process(delta: float) -> void:
		seen.append([delta, car.global_position, car._model.global_position, rig.global_position, car.speed, Time.get_ticks_usec()])

	## How far what is seen went off its speed in this picture, by the five about it (a share).
	func off(what: int, i: int) -> float:
		var way := 0.0
		var time := 0.0
		for k in range(i - 2, i + 3):
			way += _went(what, k)
			time += seen[k][0]
		return _went(what, i) / seen[i][0] / (way / time) - 1.0

	## The same over all of them but the first third (rms).
	func usually_off(what: int) -> float:
		var sum := 0.0
		var many := 0
		for i in range(maxi(seen.size() / 3, 3), seen.size() - 2):
			sum += pow(off(what, i), 2.0)
			many += 1
		return sqrt(sum / maxi(many, 1))

	func _went(what: int, k: int) -> float:
		return Vector2(seen[k][what].x - seen[k - 1][what].x, seen[k][what].z - seen[k - 1][what].z).length()


var t: Node
var main: Node
var player: CharacterBody3D


func run(p_t: Node) -> void:
	t = p_t
	_who_goes_down()
	_who_comes_back()
	_which_it_takes()
	main = await t.world()
	player = main.player
	await _only_play_counts()
	_slab(Vector3(0, -0.5, 0), Vector3(900, 1, 900))
	var wall := _slab(Vector3(300, 3, -100), Vector3(40, 6, 0.3))
	var ends := {}
	for rate: int in [Screen.STEPS, Screen.STEPS_HALVED]:
		Screen.steps = rate
		Engine.time_scale = FASTER
		Engine.physics_ticks_per_second = rate * FASTER
		ends[rate] = await _all_of_it(rate)
	await _evenly()
	for sparing: bool in [false, true]:
		await _others_evenly(sparing)
	for at: int in 4:  # (at four places in a step)
		await _at_the_change(at)
	Screen.steps = Screen.STEPS
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = Screen.STEPS
	wall.queue_free()
	var whole: Dictionary = ends[Screen.STEPS]
	var halved: Dictionary = ends[Screen.STEPS_HALVED]
	for what: String in whole:
		var one: Array = whole[what]
		var other: Array = halved[what]
		var off := absf(one[0] - other[0])
		t.check(off <= one[1], "%s: %.2f in sixty steps a second, %.2f in thirty (no more than %.2f apart)" % [what, one[0], other[0], one[1]])


## So long (s) of pictures that should come thirty a second, so great a share of them half as long again.
## How many s went by until the judge changed its mind, or -1.
func _pictures(judge: Screen.StepJudge, seconds: float, late: float, quiet := true) -> float:
	var gone := 0.0
	var owed := 0.0
	while gone < seconds:
		owed += late
		var took := 0.05 if owed >= 1.0 else 1.0 / 30.0
		owed = fmod(owed, 1.0)
		gone += took
		if judge.picture(took, 1.0 / 30.0, quiet):
			return gone
	return -1.0


func _who_goes_down() -> void:
	var soon := _pictures(Screen.StepJudge.new(), 60.0, 0.35)
	t.check(soon > 0.0 and soon < 15.0, "a device with a third of its pictures late takes thirty steps after %.0f s of play" % soon)
	var fast := Screen.StepJudge.new()
	t.check(_pictures(fast, 5.0, 0.4) < 0.0 and _pictures(fast, 20.0, 0.15) < 0.0 and _pictures(fast, 1800.0, 0.06) < 0.0, "one that is late here and there keeps its sixty, in half an hour")
	var busy := Screen.StepJudge.new()
	t.check(_pictures(busy, 60.0, 0.35, false) < 0.0 and _pictures(busy, 1.0, 0.35) > 0.0, "never in the middle of something, but as soon as that is over")
	var broken := Screen.StepJudge.new()
	var changed := false
	for i in 100:
		changed = changed or _pictures(broken, 4.0, 0.9) > 0.0 or broken.picture(5.0, 1.0 / 30.0, true)
	t.check(not changed, "what comes while the city is put up, and a tab in the background, do not count")


func _who_comes_back() -> void:
	var judge := Screen.StepJudge.new()
	_pictures(judge, 60.0, 0.35)
	t.check(judge.halved and _pictures(judge, 1800.0, 0.03) < 0.0, "thirty steps are kept where pictures still come late with them")
	var back := _pictures(judge, 600.0, 0.0)
	t.check(back >= 60.0 and not judge.halved, "and given up after %.0f s without" % back)
	# One that is slow with sixty and quick with thirty would go to and fro for ever.
	var changes := 0
	for i in 20:
		changes += 1 if _pictures(judge, 600.0, 0.0 if judge.halved else 0.35) > 0.0 else 0
	t.check(changes == 1 and judge.halved, "down a second time it stays there (%d more changes in three hours)" % changes)


func _which_it_takes() -> void:
	var was := Screen.between
	var judge := Screen._step_judge
	var took := []
	Screen._step_judge = Screen.StepJudge.new()
	for halved: bool in [false, true]:
		Screen._step_judge.halved = halved
		for apart: float in [1.0 / 120.0, 1.0 / 60.0, 1.0 / 45.0, 1.0 / 30.0, 1.0 / 28.8]:
			Screen.between = apart
			Screen.step_by_the_picture()
			took.append(Engine.physics_ticks_per_second)
	Screen.between = was
	Screen._step_judge = judge
	Screen.step_by_the_picture()
	t.check(took == [60, 60, 60, 60, 60, 60, 60, 60, 30, 30], "sixty steps a second, and thirty for who cannot keep up where there are no more pictures than that (%s)" % [took])


func _seen(pictures: int) -> void:
	for i in pictures:
		await t.get_tree().process_frame


## Under a menu the judge hears of no pictures.
func _only_play_counts() -> void:
	var was := Screen.between
	var judge := Screen._step_judge
	Screen._step_judge = Screen.StepJudge.new()
	Screen.between = 1.0 / 30.0
	var menu: CanvasLayer = main.systems["menu"]
	await _seen(60)  # (the first ones after a world is made take long)
	Screen._step_judge._skip = 0.0
	await _seen(30)
	var in_play: float = Screen._step_judge._played
	menu.pause()
	await _seen(30)
	var in_menu: float = Screen._step_judge._played - in_play
	menu.resume()
	Screen.between = was
	Screen._step_judge = judge
	t.check(in_play > 0.1 and in_menu < 0.05, "%.2f s of play count, and %.2f s of the menu" % [in_play, in_menu])


## name -> [what came of it, how far apart the two may be].
func _all_of_it(rate: int) -> Dictionary:
	var out := {}
	for id in CARS:
		await _drive(id, out)
	await _into_the_wall(out)
	await _off_a_ledge(out)
	await _on_foot(out)
	await _thrown(out)
	for key in KEYS:
		Input.action_release(key)
	print("STEPS %d %s" % [rate, out])
	return out


## So long (s) of the game's own time.
func _for(seconds: float) -> void:
	await t.frames(roundi(seconds * Screen.steps))


func _slab(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	main.add_child(body)
	body.global_position = PAD + at
	return body


func _take(id: String, at: Vector3, speed := 0.0) -> Node3D:
	var car: Node3D = main.spawn_vehicle(id, PAD + at, 0.0, "test:%s:%s:%d" % [id, at, Screen.steps])
	await _for(0.5)
	player.enter_vehicle(car)
	car.speed = speed
	car._speed_seen = speed
	return car


func _leave(car: Node3D) -> void:
	for key in KEYS:
		Input.action_release(key)
	player.exit_vehicle()
	car.free()
	await _for(0.1)


func _gone(car: Node3D, from: Vector3) -> float:
	return Vector2(car.global_position.x - from.x, car.global_position.z - from.z).length()


## Away from standing, on the brakes, round a bend, and the tail out on the handbrake.
func _drive(id: String, out: Dictionary) -> void:
	var name_ := id.trim_prefix("base.")
	var from := PAD + Vector3(0, 0.1, 200)
	var car := await _take(id, Vector3(0, 0.1, 200))
	Input.action_press("move_forward")
	await _for(4.0)
	out[name_ + ", m/s after 4 s"] = [car.speed, 0.5]
	out[name_ + ", m in them"] = [_gone(car, from), 1.0]
	await _leave(car)
	car = await _take(id, Vector3(0, 0.1, 200), 20.0)
	Input.action_press("move_back")
	from = car.global_position
	var steps := 0
	while car.speed > 0.6 and steps < 10 * Screen.steps:
		await t.frames(1)
		steps += 1
	out[name_ + ", m to stop from 20 m/s"] = [_gone(car, from), 0.8]
	await _leave(car)
	car = await _take(id, Vector3(0, 0.1, 200), 15.0)
	Input.action_press("move_forward")
	Input.action_press("move_left")
	from = car.global_position
	await _for(1.5)
	out[name_ + ", rad turned in a bend"] = [wrapf(car.rotation.y, 0.0, TAU), 0.12]
	out[name_ + ", m across in it"] = [_gone(car, from), 1.0]
	await _leave(car)
	car = await _take(id, Vector3(0, 0.1, 200), 18.0)
	Input.action_press("move_left")
	Input.action_press("handbrake")
	var widest := 0.0
	for i in roundi(1.0 * Screen.steps):
		await t.frames(1)
		widest = maxf(widest, car.handling.angle(car.speed) if car.handling else 0.0)
	out[name_ + ", rad of slide on the handbrake"] = [widest, 0.12]
	await _leave(car)


## Three steps to every two pictures: what is seen of the car, and the camera, still go as far in
## each as the time that went by, and the car itself does not.
func _evenly() -> void:
	var car := await _take("base.sedan", Vector3(0, 0.1, 200), 15.0)
	Input.action_press("move_forward")
	# (Without a screen there are sixty pictures a second and no other number, whatever is asked for.)
	Engine.max_fps = 60
	Engine.time_scale = 3.0
	Engine.physics_ticks_per_second = 90
	var eye := Eye.new()
	eye.process_priority = 1000
	eye.car = car
	eye.rig = main.camera_rig
	main.add_child(eye)
	await _for(4.0)
	Engine.time_scale = FASTER
	Engine.physics_ticks_per_second = Screen.steps * FASTER
	Engine.max_fps = 0
	var pictures := eye.seen.size()
	var metres: float = eye.seen[0][1].distance_to(eye.seen[-1][1]) if pictures > 0 else 0.0
	t.check(pictures > 50 and metres > 40.0, "the car is seen in %d pictures, over %.0f m" % [pictures, metres])
	var off: Array[float] = [eye.usually_off(1), eye.usually_off(2), eye.usually_off(3)]
	eye.free()
	t.check(off[0] > 0.2 and off[1] < 0.1 and off[2] < 0.1, "with three steps to two pictures the car goes %.2f off its speed from one to the next, what is seen of it %.2f and the camera %.2f (rms)" % off)
	await _leave(car)
	t.check(main.player._model.position.x == 0.0 and main.player._model.position.z == 0.0, "and out of it you are drawn where you stand")


## The same of a car in the traffic, that drives in every step or (sparing) only for the picture.
func _others_evenly(sparing: bool) -> void:
	player.global_position = PAD + Vector3(-50, 0.05, 200)  # (on your feet, and far off)
	await _for(0.5)
	Screen.sparing = sparing
	var lanes: RefCounted = main.traffic.lanes
	var lane: int = lanes.between(lanes.corner(1, 1), lanes.corner(1, 2))
	var line: PackedVector3Array = lanes.lines[lane]
	var way := (line[1] - line[0]).normalized()
	var before := t.get_viewport().get_camera_3d()
	var watches := Camera3D.new()
	t.add_child(watches)
	watches.make_current()
	watches.look_at_from_position(line[0] - way * 20.0 + Vector3.UP * 12.0, line[0] + way * 10.0)
	Engine.max_fps = 60
	Engine.time_scale = 3.0
	Engine.physics_ticks_per_second = 90
	var car: Node3D = TrafficCar.new()
	var at: Vector3 = lanes.point_at(lane, 2.0)
	car.setup(main.traffic, "base.hatchback", Content.vehicles["base.hatchback"], lane, lanes.next_point(lane, at), at, 9.0)
	car.runs_reds = true
	main.traffic.add_child(car)
	var eye := Eye.new()
	eye.process_priority = 1000
	eye.car = car
	eye.rig = car
	main.add_child(eye)
	await _for(4.0)
	Screen.sparing = false
	Engine.time_scale = FASTER
	Engine.physics_ticks_per_second = Screen.steps * FASTER
	Engine.max_fps = 0
	var metres: float = eye.seen[0][1].distance_to(eye.seen[-1][1]) if not eye.seen.is_empty() else 0.0
	var stands := eye.usually_off(1)
	var seen := eye.usually_off(2)
	eye.free()
	car.free()
	before.make_current()
	watches.free()
	t.check(metres > 15.0 and stands > 0.2 and seen < 0.1, "a car of the traffic%s goes %.2f off its speed from one picture to the next, and what is seen of it %.2f (rms, over %.0f m)" % [" that drives only for the picture" if sparing else "", stands, seen, metres])


## From sixty steps to thirty and back at the wheel, thirty pictures a second: nothing seen jumps.
## (Where the machine itself held a picture up meanwhile that would be seen too: once more, then. And
## where the engine left out a step before the change: it does now and then at sixty steps, with or
## without a change to come, and that is not what is asked here. Left out in the very last picture
## before it, one in 540 times, it shows in the first after it as well.)
func _at_the_change(quarters: int) -> void:
	Screen.steps = Screen.STEPS
	Engine.max_fps = 60
	Engine.time_scale = 2.0
	Engine.physics_ticks_per_second = Screen.steps * 2
	var car := await _take("base.sedan", Vector3(0, 0.1, 200), 15.0)
	Input.action_press("move_forward")
	var eye := Eye.new()
	eye.process_priority = 1000
	eye.car = car
	eye.rig = main.camera_rig
	main.add_child(eye)
	await _for(2.0)
	var place := 0.0
	var at: Array[int] = []
	var longest := INF  # s, between two of the pictures looked at
	var uneven := INF  # how far off its speed the car went in the pictures before
	for go in 5:
		for i in 120:
			await t.get_tree().process_frame
			if absf(Engine.get_physics_interpolation_fraction() - quarters / 4.0 - 0.125) < 0.125:
				break
			OS.delay_usec(20000)  # (longer than a picture has: the next one is at another place)
		await _for(0.5)
		place = Engine.get_physics_interpolation_fraction()
		at.clear()
		longest = 0.0
		for rate: int in [Screen.STEPS_HALVED, Screen.STEPS]:
			await t.get_tree().process_frame  # (as in play: once the steps of a picture are done)
			at.append(eye.seen.size())
			Screen.steps = rate
			Screen._step_at(rate * 2)
			await _for(1.0)
			for i in range(at[-1] - 5, at[-1] + 22):
				longest = maxf(longest, (eye.seen[i][5] - eye.seen[i - 1][5]) / 1e6)
		uneven = 0.0
		for i in range(at[0] - 5, at[0]):
			uneven = maxf(uneven, absf(eye.off(1, i)))
		if longest < 1.5 / 60.0 and uneven < 0.2:
			break
	Engine.time_scale = FASTER
	Engine.physics_ticks_per_second = Screen.steps * FASTER
	Engine.max_fps = 0
	var worst: Array[float] = [0.0, 0.0, 0.0]
	for change in at:
		for i in range(change - 3, change + 20):
			worst[0] = maxf(worst[0], absf(eye.off(2, i)))
			worst[1] = maxf(worst[1], absf(eye.off(3, i)))
			worst[2] = maxf(worst[2], absf(eye.seen[i][4] - eye.seen[i - 1][4]))
	eye.free()
	t.check(Engine.physics_jitter_fix == 0.5, "and the engine evens out steps again")
	t.check(worst[0] < 0.25 and worst[1] < 0.25 and worst[2] < 0.5, "from sixty steps to thirty and back, %.2f into a step, the car is seen %.2f off its speed at most, the camera %.2f, and its speed changes by %.2f m/s a picture (no two pictures further apart than %.0f ms, %.2f off it before)" % ([place] + worst + [longest * 1000.0, uneven]))
	await _leave(car)


## Faster than any car goes, at a wall as thin as they come.
func _into_the_wall(out: Dictionary) -> void:
	var car := await _take("base.supercar", Vector3(300, 0.1, -60), 50.0)
	Input.action_press("move_forward")
	await _for(1.5)
	out["m past a thin wall at 50 m/s"] = [maxf(0.0, PAD.z - 100.0 - car.global_position.z), 0.0]
	t.check(car.global_position.z > PAD.z - 100.0, "a wall 0.3 m thick stops a car at 50 m/s, in %d steps a second" % Screen.steps)
	await _leave(car)


## Put down from 2 m up: on its springs, and still again.
func _off_a_ledge(out: Dictionary) -> void:
	var car := await _take("base.sedan", Vector3(0, 2.0, 200), 12.0)
	var lowest := 0.0
	for i in roundi(2.0 * Screen.steps):
		await t.frames(1)
		lowest = minf(lowest, car._model.position.y)
	out["m the springs give after a fall"] = [lowest, 0.05]
	out["m over the road after it"] = [car.global_position.y - PAD.y, 0.03]
	await _leave(car)


## Hit by a car: through the air, down, and up again. (Your body falls by itself, core/limp.gd, but
## goes where the steps take you. Whoever else falls does so by the picture: core/person.gd.)
func _thrown(out: Dictionary) -> void:
	player.global_position = PAD + Vector3(-50, 0.05, 200)
	player.velocity = Vector3.ZERO
	await _for(0.5)
	var from := player.global_position
	player.throw(Injury.toss(Vector3(0, 0, -12)))
	var fell: bool = player._model.is_limp()
	var steps := 0
	var still := 0
	var hips := Vector3.ZERO
	while player.thrown and steps < 10 * Screen.steps:
		await t.frames(1)
		steps += 1
		if player._model.is_limp():
			still = steps
			hips = player._model._pelvis.global_position - from
	t.check(fell and not player.thrown, "thrown, your body falls by itself, and you get up, in %d steps a second" % Screen.steps)
	out["m thrown by a car"] = [_gone(player, from), 0.7]
	out["s until you are up"] = [float(steps) / Screen.steps, 0.15]
	out["s your body falls by itself"] = [float(still) / Screen.steps, 0.3]
	out["m your hips are over the ground then"] = [hips.y, 0.1]
	out["m they are from where you stood"] = [Vector2(hips.x, hips.z).length(), 0.5]
	GameState.heal(GameState.MAX_HEALTH)


func _on_foot(out: Dictionary) -> void:
	main.camera_rig.yaw = 0.0
	player.global_position = PAD + Vector3(-50, 0.05, 200)
	player.velocity = Vector3.ZERO
	player.set_facing(0.0)
	await _for(0.5)
	var from := player.global_position
	Input.action_press("move_forward")
	await _for(2.0)
	out["m walked in 2 s"] = [_gone(player, from), 0.3]
	Input.action_press("run")
	from = player.global_position
	await _for(2.0)
	out["m run in 2 s"] = [_gone(player, from), 0.4]
	from = player.global_position
	Input.action_press("jump")
	var top := 0.0
	var up := 0
	for i in roundi(2.0 * Screen.steps):
		await t.frames(1)
		if i == 1:
			Input.action_release("jump")
		top = maxf(top, player.global_position.y - from.y)
		if up == 0 and i > 0.2 * Screen.steps and player.is_on_floor():
			up = i
	out["m high in a jump"] = [top, 0.12]
	out["s in the air"] = [float(up) / Screen.steps, 0.05]
	for key in KEYS:
		Input.action_release(key)
