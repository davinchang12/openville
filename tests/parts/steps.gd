extends RefCounted
## Where pictures come thirty a second the game takes thirty steps instead of sixty
## (core/screen.gd: STEPS_HALVED). Nobody is to feel that in their hands: the same drive and
## the same run, taken both ways, end in the same place.

const Screen := preload("res://core/screen.gd")
const PAD := Vector3(0, 400, -2600)
const FASTER := 4
const KEYS: Array[String] = ["move_forward", "move_back", "move_left", "move_right", "run", "jump", "crouch", "handbrake"]
const CARS: Array[String] = ["base.sedan", "base.supercar", "base.bus", "base.scooter"]



## Comes last in every picture, and writes down where things are drawn in it.
class Eye extends Node:
	var car: Node3D
	var rig: Node3D
	var seen: Array[Array] = []  # [s since the last, where the car stands, is drawn, the camera]

	func _process(delta: float) -> void:
		seen.append([delta, car.global_position, car._model.global_position, rig.global_position])


var t: Node
var main: Node
var player: CharacterBody3D


func run(p_t: Node) -> void:
	t = p_t
	_which_it_takes()
	main = await t.world()
	player = main.player
	_slab(Vector3(0, -0.5, 0), Vector3(900, 1, 900))
	var wall := _slab(Vector3(300, 3, -100), Vector3(40, 6, 0.3))
	var ends := {}
	for rate: int in [Screen.STEPS, Screen.STEPS_HALVED]:
		Screen.steps = rate
		Engine.time_scale = FASTER
		Engine.physics_ticks_per_second = rate * FASTER
		ends[rate] = await _all_of_it(rate)
	await _evenly()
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


func _which_it_takes() -> void:
	var was := Screen.between
	var took := []
	for apart: float in [1.0 / 120.0, 1.0 / 60.0, 1.0 / 45.0, 1.0 / 36.0, 1.0 / 30.0, 1.0 / 28.8]:
		Screen.between = apart
		Screen.step_by_the_picture()
		took.append(Engine.physics_ticks_per_second)
	Screen.between = was
	Screen.step_by_the_picture()
	t.check(took == [60, 60, 60, 30, 30, 30], "sixty steps a second, and thirty where there are no more pictures than that (%s)" % [took])


## name -> [what came of it, how far apart the two may be].
func _all_of_it(rate: int) -> Dictionary:
	var out := {}
	for id in CARS:
		await _drive(id, out)
	await _into_the_wall(out)
	await _off_a_ledge(out)
	await _on_foot(out)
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
	var off: Array[float] = []
	for what: int in [1, 2, 3]:
		var sum := 0.0
		var many := 0
		for i in range(pictures / 3, pictures - 2):
			var went := func(k: int) -> float: return Vector2(eye.seen[k][what].x - eye.seen[k - 1][what].x, eye.seen[k][what].z - eye.seen[k - 1][what].z).length()
			var way := 0.0
			var time := 0.0
			for k in range(i - 2, i + 3):
				way += went.call(k)
				time += eye.seen[k][0]
			sum += pow(went.call(i) / eye.seen[i][0] / (way / time) - 1.0, 2.0)
			many += 1
		off.append(sqrt(sum / maxi(many, 1)))
	eye.free()
	t.check(off[0] > 0.2 and off[1] < 0.1 and off[2] < 0.1, "with three steps to two pictures the car goes %.2f off its speed from one to the next, what is seen of it %.2f and the camera %.2f (rms)" % off)
	await _leave(car)
	t.check(main.player._model.position.x == 0.0 and main.player._model.position.z == 0.0, "and out of it you are drawn where you stand")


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
