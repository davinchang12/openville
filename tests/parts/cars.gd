extends RefCounted
## Vehicles that weigh something, break and are driven by people: core/vehicle_contact.gd,
## vehicle_gears.gd, vehicle_wear.gd, driver_mind.gd and core/taxi_ride.gd. On a pad high
## over the sea where only the driving counts, and on a street with no traffic but the
## cars each check puts there.

const TrafficCar := preload("res://core/traffic_car.gd")
const FuelTrail := preload("res://core/fuel_trail.gd")
const Screen := preload("res://core/screen.gd")
const FASTER := 4
const PAD := Vector3(0, 400, -2600)

var t: Node
var main: Node
var player: Node3D
var said: Array[String] = []


func run(p_t: Node) -> void:
	t = p_t
	main = await t.world()
	player = main.player
	GameState.subtitle.connect(_on_said)
	_empty_the_town()
	_pad()
	# (Four of the game's seconds in one of ours, in the same steps of a sixtieth: drivers
	# take their time, and so would these checks.)
	Engine.time_scale = FASTER
	Engine.physics_ticks_per_second = 60 * FASTER
	await _weight()
	await _overlapping()
	await _gears()
	await _broken()
	await _tyres()
	await _fuel()
	await _shot_at()
	await _two_wheels()
	await _standing_in_the_lane()
	await _by_the_picture()
	await _comes_close()
	await _within_earshot()
	await _stopped_on_its_way_out()
	await _road_shut()
	await _boxed_in()
	await _boxed_in_by_two()
	await _boxed_in_at_a_light()
	await _junction()
	await _queue()
	await _on_foot_in_the_lane()
	await _siren()
	await _backing_off()
	await _crashed_out()
	await _tempers()
	await _taxi()
	await _trade()
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	await _what_it_takes()
	GameState.subtitle.disconnect(_on_said)
	for action in ["move_forward", "move_left", "run"]:
		Input.action_release(action)


func _on_said(_speaker: String, text: String) -> void:
	said.append(text)


func _empty_the_town() -> void:
	main.traffic.set_process(false)
	if main.highway:
		main.highway.set_process(false)
	for filler in ["events", "gangs", "scenarios", "emergency", "population"]:  # (who put people and cars out by themselves)
		main.systems[filler].set_process(false)
	for car in t.get_tree().get_nodes_in_group("on_wheels"):
		car.free()
	for person in _people() + main.quality._indoors:  # (on a phone's step some are kept in, and would come out later)
		person.free()
	main.quality._indoors.clear()
	for car in t.get_tree().get_nodes_in_group("vehicle"):
		car.free()


## Whoever is about, but for those who stand at a counter or wait to give you a job.
func _people() -> Array:
	return t.get_tree().get_nodes_in_group("npc").filter(func(one: Node) -> bool: return not one.posted() and one.role != &"cast" and not one.is_queued_for_deletion())


func _pad() -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(600, 1, 600)
	shape.position = Vector3(0, -0.5, 0)
	ground.add_child(shape)
	main.add_child(ground)
	ground.global_position = PAD


func _car(id: String, at: Vector3, yaw := 0.0) -> Node3D:
	var car: Node3D = main.spawn_vehicle(id, PAD + at, yaw, "test:%s:%s" % [id, at])
	return car


## The bus into the standing scooter, and the scooter into the standing bus.
func _weight() -> void:
	var moved := {}
	for pair: Array in [["base.bus", "base.scooter"], ["base.scooter", "base.bus"]]:
		var one := _car(pair[0], Vector3(0, 0.1, 12))
		var other := _car(pair[1], Vector3(0, 0.1, 12 - one.hull.size.z * 0.5 - _half(pair[1]) - 2.0))
		await t.frames(40)
		var from := other.global_position
		one.speed = 8.0
		one._speed_seen = 8.0
		await t.frames(90)
		moved[pair[1]] = Vector2(other.global_position.x - from.x, other.global_position.z - from.z).length()
		moved[pair[1] + " up"] = absf(other.global_position.y - PAD.y)
		one.free()
		other.free()
	t.check(moved["base.scooter"] > 2.0 and moved["base.scooter"] > moved["base.bus"] * 20.0,
			"a bus shoves a scooter aside, a scooter does not shove a bus (%.1f m against %.2f m)" % [moved["base.scooter"], moved["base.bus"]])
	t.check(moved["base.scooter up"] < 0.1 and moved["base.bus up"] < 0.1, "and neither leaves the road for it (%s)" % moved)


func _half(id: String) -> float:
	return float(Content.vehicles[id]["model"]["box"][1][2])


## Two put down in the same place part along the ground.
func _overlapping() -> void:
	var worst := 0.0
	var apart := INF
	for off: Vector3 in [Vector3.ZERO, Vector3(0.4, 0.3, 1.0), Vector3(0, 0.9, 0.1)]:
		var one := _car("base.hatchback", Vector3(0, 0.05, 0))
		var other := _car("base.van", Vector3(0, 0.05, 0) + off)
		await t.frames(150)
		worst = maxf(worst, maxf(absf(one.global_position.y - PAD.y), absf(other.global_position.y - PAD.y)))
		apart = minf(apart, Vector2(one.global_position.x - other.global_position.x, one.global_position.z - other.global_position.z).length())
		one.free()
		other.free()
	t.check(worst < 0.05 and apart > 1.7, "two vehicles put down in one place part along the ground: neither above nor below it (%.2f m at most, %.1f m apart)" % [worst, apart])


## The note climbs through a gear and drops at the change.
func _gears() -> void:
	var car := _car("base.sedan", Vector3(0, 0.1, 100))
	await t.frames(30)
	player.enter_vehicle(car)
	Input.action_press("move_forward")
	var drops := 0
	var top := 0.0
	var falling := false
	var was: float = car._engine.pitch_scale
	for i in 480:
		await t.get_tree().physics_frame
		var note: float = car._engine.pitch_scale
		if note > was:
			if falling:
				top = 0.0
			falling = false
			top = maxf(top, note)
		elif note < top * 0.85 and not falling:
			drops += 1
			falling = true
		was = note
	Input.action_release("move_forward")
	t.check(drops >= 3 and drops <= 4 and car.gears.gear == 4 and car.speed > 22.0, "through five gears the engine's note climbs and drops at each change (%d drops, in gear %d at %.0f m/s)" % [drops, car.gears.gear + 1, car.speed])
	player.exit_vehicle()
	car.free()
	# What each class is good for from standing: no two alike.
	var after := {}
	for id: String in ["base.supercar", "base.muscle", "base.sedan", "base.van", "base.truck", "base.bus"]:
		car = _car(id, Vector3(0, 0.1, 100))
		await t.frames(20)
		player.enter_vehicle(car)
		Input.action_press("move_forward")
		await t.frames(240)
		Input.action_release("move_forward")
		after[id] = snappedf(car.speed, 0.1)
		player.exit_vehicle()
		car.free()
	var order: Array = after.values()
	t.check(range(order.size() - 1).all(func(i: int) -> bool: return order[i] > order[i + 1] + 0.2), "four seconds from standing tell the classes apart (%s m/s)" % after)


## A blow bends the skin where it lands, tears panels off, and a save keeps it.
func _broken() -> void:
	var car := _car("base.sedan", Vector3(0, 0.1, 0))
	await t.frames(20)
	var whole: int = car.wear.panels().size()
	car.wear.blow(car.global_transform * Vector3(-0.6, 0.6, -2.3), Vector3.BACK, 12.0)
	var other := _car("base.sedan", Vector3(20, 0.1, 0))
	for picture in 30:  # (the metal gives over the next pictures)
		await t.get_tree().process_frame
		if car._model.body._waiting.is_empty():
			break
	await t.frames(1)
	t.check(car._model.body.dents.size() == 1 and other._model.body.dents.is_empty(), "a crash dents this car and no other of its kind (%d dents)" % car._model.body.dents.size())
	t.check(whole == 5 and car.wear.panels().size() == 4 and not car.wear.panels().has(["front_bumper", 0]) and not t.get_tree().get_nodes_in_group("loose_panel").is_empty(), "hard enough and the front bumper comes off and lies on the road (%s left)" % [car.wear.panels()])
	t.check(car.wear.lamps_out.has(["head_lamp", -1]) and not car.wear.lamps_out.has(["tail_lamp", -1]) and car.wear.glass_broken, "the lamp there is out and the glass broken (%s)" % [car.wear.lamps_out])
	var kept: Dictionary = JSON.parse_string(JSON.stringify(car.state_to_dict()))
	other.state_from_dict(kept)
	t.check(other._model.body.dents.size() == 1 and other.wear.panels().size() == 4 and other.wear.glass_broken and other.wear.lamps_out.size() == car.wear.lamps_out.size(), "a save brings it back as it was broken (%d letters)" % JSON.stringify(kept).length())
	car.repair()
	t.check(car._model.body.dents.is_empty() and car.wear.panels().size() == 5 and not car.wear.glass_broken and car.wear.lamps_out.is_empty() and car.state_to_dict().is_empty(), "repaired, it is whole again")
	car.free()
	other.free()
	for panel in t.get_tree().get_nodes_in_group("loose_panel"):
		panel.free()


## A burst tyre drags and pulls to its side.
func _tyres() -> void:
	var ends := []
	for flat in [-1, 0, 1]:
		var car := _car("base.hatchback", Vector3(0, 0.1, 60))
		await t.frames(20)
		player.enter_vehicle(car)
		if flat >= 0:
			car.burst_tyre(flat)
		car.speed = 18.0
		car._speed_seen = 18.0
		Input.action_press("move_forward")
		await t.frames(90)
		Input.action_release("move_forward")
		ends.append([snappedf(car.rotation.y, 0.01), snappedf(car.speed, 0.1)])
		player.exit_vehicle()
		car.free()
	t.check(absf(ends[0][0]) < 0.001 and ends[1][0] > 0.15 and ends[2][0] < -0.15 and ends[1][1] < ends[0][1] - 1.5,
			"on a burst front tyre it pulls to that side and is slower: whole, left, right (rad turned, m/s: %s)" % [ends])


## Out of a holed tank runs a trail, and fire runs along it to the car.
func _fuel() -> void:
	var car := _car("base.hatchback", Vector3(0, 0.1, 40))
	await t.frames(20)
	var full: float = car.fuel
	car.hole_tank()
	car.speed = 9.0
	car._speed_seen = 9.0
	await t.frames(240)
	var trail: Node = FuelTrail.of(t.get_tree())
	var spots: int = trail.spots.size()
	t.check(car.fuel < full - 1.0 and spots >= 5, "a holed tank empties onto the road (%.1f l gone, %d spots)" % [full - car.fuel, spots])
	var health: float = car.health
	trail.light(trail.spots[0], 2.0)
	var steps := 0
	while car.health >= health and steps < 1200:
		await t.get_tree().physics_frame
		steps += 1
	t.check(car.health < health, "lit at its far end the fire runs up the trail and the car burns (after %.1f s, %.0f health)" % [steps / 60.0, car.health])
	car.free()


## One round from a gun, 5 m off to the left of a car: at a point of it, in its own space.
func _round(car: Node3D, point: Vector3) -> Array:
	var aim: Vector3 = -car.global_basis.x * signf(point.x)
	var muzzle: Vector3 = car.global_transform * point - aim * 5.0
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	return main.systems["shots"].fire(player, Content.weapons["base.pistol"], muzzle, aim, 0.0, dice).map(func(hit: Dictionary) -> StringName: return hit["part"])


## Shots, out of a gun: a tyre goes flat, a tank leaks and the next one lights it, glass
## breaks, on a car standing there and on one somebody drives.
func _shot_at() -> void:
	player.global_position = Vector3(26, 0.3, 26)
	for id: String in ["base.sedan", "base.bus"]:
		var car := _car(id, Vector3(0, 0.1, 80))
		await t.frames(20)
		var tyre: Vector3 = car._model.wheels[-2]["center"]
		var hit := _round(car, Vector3(signf(tyre.x) * 1.0, tyre.y, tyre.z))
		t.check(hit == [&"tyre"] and car.wear.tyres.size() == 1 and car.wear.tyres.has(car._model.wheels.size() - 2), "a round in a tyre of a %s and that one is flat (%s, %s)" % [id, hit, car.wear.tyres.keys()])
		var pane := Vector2.ZERO
		for part: Dictionary in car.def["model"]["parts"]:
			for mark: Dictionary in part.get("marks", []):
				if mark["color"] == "glass" and mark["from"] == "side" and pane == Vector2.ZERO:
					for corner: Array in mark["shape"]:
						pane += Vector2(corner[0], corner[1]) / mark["shape"].size()
		hit = _round(car, Vector3(1.0, pane.y, pane.x))
		t.check(hit == [&"glass"] and car.wear.glass_broken and not car._model.glass.visible, "one through a window of a %s and the glass is gone (%s)" % [id, hit])
		var tank := Vector3(1.0, car.hull.position.y + car.hull.size.y * 0.25, car.hull.end.z - 0.45)
		hit = _round(car, tank)
		var full: float = car.fuel
		await t.frames(90)
		t.check(hit == [&"tank"] and car.wear.leaking and car.fuel < full, "one low in the back of a %s and the tank leaks (%s, %.2f l in 1.5 s)" % [id, hit, full - car.fuel])
		var health: float = car.health
		_round(car, tank)
		var steps := 0
		while car.health >= health - 20.0 and steps < 900:
			await t.get_tree().physics_frame
			steps += 1
		t.check(car.health < health - 20.0, "and the next one lights what has leaked: it burns (%.0f to %.0f health after %.1f s)" % [health, car.health, steps / 60.0])
		car.free()
	main.wanted.clear()
	# In the traffic, driving: out of it, and flat; from a shotgun, once and not nine times.
	for gun: String in ["base.pistol", "base.shotgun"]:
		var driven := _driver("base.sedan", 10.0)
		await t.frames(40)
		var wheel: Vector3 = driven._model.wheels[0]["center"]
		var aim: Vector3 = -driven.global_basis.x * signf(wheel.x)
		var dice := RandomNumberGenerator.new()
		dice.seed = 5
		var before := t.get_tree().get_nodes_in_group("vehicle").size()
		main.systems["shots"].fire(player, Content.weapons[gun], driven.global_transform * wheel - aim * 4.0, aim, 0.02, dice)
		var out: Node3D = driven.became
		t.check(out != null and out.wear.tyres.has(0) and t.get_tree().get_nodes_in_group("vehicle").size() == before + 1, "a %s at the wheel of a car driving by: one car out of the traffic, on a flat (%s)" % [gun.get_slice(".", 1), out.wear.tyres.keys() if out else "still driving"])
		await t.frames(5)
		if out:
			out.free()
		for person in _people():
			person.free()
		main.wanted.clear()


## Two wheels lean into a bend, come up under power, and go down; a bicycle tires you.
func _two_wheels() -> void:
	var bike := _car("base.motorbike", Vector3(0, 0.1, 60))
	await t.frames(20)
	player.enter_vehicle(bike)
	bike.speed = 12.0
	bike._speed_seen = 12.0
	Input.action_press("move_forward")
	Input.action_press("move_left")
	await t.frames(40)
	var lean: float = bike._model.rotation.z
	var rider: float = player._model.global_basis.y.x
	Input.action_release("move_left")
	t.check(lean > 0.3 and rider < -0.25 and player.visible, "a motorbike leans into the bend and its rider with it (%.0f degrees)" % rad_to_deg(lean))
	await t.frames(60)
	Input.action_press("run")
	await t.frames(30)
	var up: float = bike._model.rotation.x
	t.check(up > 0.2 and player.vehicle == bike, "with run held it comes up on its back wheel (%.0f degrees)" % rad_to_deg(up))
	await t.frames(90)
	Input.action_release("run")
	Input.action_release("move_forward")
	t.check(player.vehicle == null and bike.fallen, "held too long, it goes over and you with it")
	for i in 400:
		if not player.thrown:
			break
		await t.get_tree().physics_frame
	bike.free()
	GameState.health = GameState.MAX_HEALTH
	GameState.restore_energy(GameState.MAX_ENERGY)
	bike = _car("base.bicycle", Vector3(0, 0.1, 60))
	await t.frames(20)
	player.enter_vehicle(bike)
	Input.action_press("move_forward")
	await t.frames(300)
	var easy: float = GameState.MAX_ENERGY - GameState.energy
	var pace: float = bike.speed
	Input.action_press("run")
	await t.frames(240)
	var hard: float = GameState.MAX_ENERGY - GameState.energy - easy
	var sprint: float = bike.speed
	Input.action_release("run")
	Input.action_release("move_forward")
	t.check(easy > 1.0 and hard > easy and sprint > pace + 2.0 and bike._engine == null, "a bicycle goes by your legs: %.1f m/s for %.1f energy in 5 s, sprinting %.1f for %.1f in 4" % [pace, easy, sprint, hard])
	player.exit_vehicle()
	bike.free()
	GameState.restore_energy(GameState.MAX_ENERGY)


# --- On the street ------------------------------------------------------------------------

func _lane() -> int:
	return main.traffic.lanes.between(main.traffic.lanes.corner(1, 1), main.traffic.lanes.corner(1, 2))


## A car in the traffic, `metres` along that lane, that stops for no light.
func _driver(id: String, metres: float, cruise := 9.0) -> Node3D:
	var car: Node3D = TrafficCar.new()
	var lanes: RefCounted = main.traffic.lanes
	var at: Vector3 = lanes.point_at(_lane(), metres)
	car.setup(main.traffic, id, Content.vehicles[id], _lane(), lanes.next_point(_lane(), at), at, cruise)
	car.runs_reds = true
	main.traffic.add_child(car)
	return car


func _along(car: Node3D) -> float:
	var line: PackedVector3Array = main.traffic.lanes.lines[_lane()]
	return (car.global_position - line[0]).dot((line[1] - line[0]).normalized())


func _parked(id: String, metres: float, key := "test:parked") -> Node3D:
	var lanes: RefCounted = main.traffic.lanes
	var line: PackedVector3Array = lanes.lines[_lane()]
	var way := (line[1] - line[0]).normalized()
	return main.spawn_vehicle(id, lanes.point_at(_lane(), metres) + Vector3(0, 0.05, 0), atan2(-way.x, -way.z), key)


## A car left standing in the lane is gone round, not pushed.
func _standing_in_the_lane() -> void:
	player.global_position = Vector3(26, 0.3, 26)
	for id: String in ["base.hatchback", "base.bus"]:
		var standing := _parked("base.hatchback", 24.0)
		await t.frames(40)
		var spot := standing.global_position
		var car := _driver(id, 0.0 if id == "base.bus" else 2.0)
		var steps := 0
		while is_instance_valid(car) and _along(car) < 36.0 and steps < 1500:
			await t.get_tree().physics_frame
			steps += 1
		t.check(standing.global_position.distance_to(spot) < 0.02 and steps < 900 and is_instance_valid(car) and standing._model.body.dents.is_empty(),
				"a %s goes round a car standing in its lane and leaves it where it was (%.2f m moved, past it after %.1f s)" % [id, standing.global_position.distance_to(spot), steps / 60.0])
		if is_instance_valid(car):
			car.free()
		standing.free()
		await t.frames(2)


## Comes last in every picture: where everything is then is what would be seen.
class Picture extends Node:
	signal made

	func _ready() -> void:
		process_priority = 1000

	func _process(_delta: float) -> void:
		made.emit()


## Three steps of the game to a picture, on a device with little to spare and with you far
## off: a car drives as one that takes every step, goes round what stands there as well, and
## is somewhere new in every picture.
func _by_the_picture() -> void:
	player.global_position = PAD + Vector3(0, 0.3, 0)
	Engine.max_fps = 60 * FASTER / 3
	var picture := Picture.new()
	t.add_child(picture)
	var took := []
	var waited := []
	var stood := []
	var bumped := 0.0
	var before := t.get_viewport().get_camera_3d()
	var eye := Camera3D.new()
	t.add_child(eye)
	eye.make_current()
	var line: PackedVector3Array = main.traffic.lanes.lines[_lane()]
	var way := (line[1] - line[0]).normalized()
	for how: String in ["every step", "in view", "behind you"]:
		Screen.sparing = how != "every step"
		var stands := line[0] + way * (70.0 if how == "behind you" else -20.0) + Vector3.UP * 12.0
		eye.look_at_from_position(stands, stands + way * 30.0 + Vector3.DOWN * 5.0)
		var standing := _parked("base.hatchback", 24.0)
		await t.frames(40)
		var spot := standing.global_position
		var car := _driver("base.hatchback", 2.0)
		var from := Engine.get_physics_frames()
		var was := car.global_position
		waited.append(0)
		stood.append(0)
		while is_instance_valid(car) and _along(car) < 40.0 and Engine.get_physics_frames() - from < 1500:
			await picture.made
			if not is_instance_valid(car):
				break
			waited[-1] += 1 if car._waits else 0
			stood[-1] += 1 if waited[-1] > 1 and car.speed > 2.0 and car.global_position.distance_to(was) < 0.01 else 0
			was = car.global_position
		took.append((Engine.get_physics_frames() - from) / 60.0)
		bumped = maxf(bumped, standing.global_position.distance_to(spot))
		if is_instance_valid(car):
			car.free()
		standing.free()
		await t.frames(2)
	Screen.sparing = false
	Engine.max_fps = 0
	picture.queue_free()
	before.make_current()
	eye.queue_free()
	player.global_position = Vector3(26, 0.3, 26)
	t.check(waited[0] == 0 and waited[1] > 10 and stood[1] == 0 and absf(took[1] - took[0]) < took[0] * 0.1 and bumped < 0.02,
			"a car that only drives for the picture gets there as one that takes every step (%s s; %s pictures waited for, in %s it stood still, %.2f m)" % [took, waited, stood, bumped])
	t.check(stood[2] > 10 and absf(took[2] - took[0]) < took[0] * 0.1,
			"and so does one behind you, that drives for every second picture or third (%.1f s; it stood still in %d)" % [took[2], stood[2]])


## An engine runs for whoever can hear it: on as a car comes, off as it goes, and before it is
## near enough to be heard at all.
func _within_earshot() -> void:
	var before := t.get_viewport().get_camera_3d()
	var ear := Camera3D.new()
	t.add_child(ear)
	ear.make_current()
	var car := _driver("base.hatchback", 2.0, 9.0)
	var runs := []
	for far: float in [200.0, TrafficCar.AUDIBLE - 2.0, 200.0, 5.0]:
		ear.global_position = car.global_position + Vector3.UP * far
		await t.frames(30)
		runs.append(car._engine.playing)
	t.check(runs == [false, true, false, true], "a car's engine runs while you can hear it, and only then (%s)" % [runs])
	car.free()
	before.make_current()
	ear.free()


## You sit in a car in the lane, and one behind another comes up to you from where they only
## drive for the picture to where they take every step. In no picture does either go further
## than its speed takes it, and neither runs into the one before it.
func _comes_close() -> void:
	var mine := _parked("base.hatchback", 37.0)
	await t.frames(40)
	player.enter_vehicle(mine)
	Screen.sparing = true
	Engine.max_fps = 60 * FASTER / 3
	var picture := Picture.new()
	t.add_child(picture)
	var cars: Array[Node3D] = [_driver("base.hatchback", 10.0, 13.0), _driver("base.hatchback", 1.0, 13.0)]
	var seen: Array[Vector2i] = [Vector2i.ZERO, Vector2i.ZERO]  # pictures it was far off in, and near
	await picture.made  # (from one picture on: a step that is half over would count for none)
	# (Where each was in the picture it last moved in, how fast it went, and when that was: far
	# off behind you one moves in every second picture. How long it had waited the first time
	# nobody knows.)
	var was := cars.map(func(car: Node3D) -> Array: return [car.global_position, car.speed, 0])
	var jumped := 0.0  # m further in a picture than its speed takes it
	var least := INF
	var shown := Engine.get_physics_frames()
	var from := shown
	while shown - from < 420:
		await picture.made
		var step := Engine.get_physics_frames()
		for k in cars.size():
			var car := cars[k]
			var went: float = car.global_position.distance_to(was[k][0])
			if went > 0.001 or not car._waits:
				jumped = maxf(jumped, went - maxf(car.speed, was[k][1]) * (step - was[k][2]) / 60.0)
				was[k] = [car.global_position, car.speed, step]
			seen[k] += Vector2i(1, 0) if car._waits else Vector2i(0, 1)
		var gaps := [_along(mine) - _along(cars[0]) - (mine.hull.size.z + cars[0].hull.size.z) * 0.5, _along(cars[0]) - _along(cars[1]) - cars[0].hull.size.z]
		least = minf(least, gaps.min())
		shown = step
	Screen.sparing = false
	Engine.max_fps = 0
	picture.queue_free()
	t.check(seen.all(func(one: Vector2i) -> bool: return one.x > 3 and one.y > 3) and jumped < 0.05 and least > 1.0,
			"two cars come up to you from far off: neither jumps where it begins to take every step (%.2f m too far), and they stop %.1f m apart (pictures far and near: %s)" % [jumped, least, seen])
	player.exit_vehicle()
	for car: Variant in cars + [mine]:
		if is_instance_valid(car):
			car.free()
	player.global_position = Vector3(26, 0.3, 26)
	await t.frames(2)


## Stopped as it swings out round somebody (you are at its door), a car stands still.
func _stopped_on_its_way_out() -> void:
	var car := _driver("base.hatchback", 10.0)
	await t.frames(4)
	car._aside = 2.2
	car._way = car.rotation.y + 0.1
	car._out = Basis(Vector3.UP, car._way).x * car._aside
	car.global_position += car._out
	car.speed = 0.0
	car._stunned = 5.0
	var spot := car.global_position
	await t.frames(60)
	t.check(car.global_position.distance_to(spot) < 0.005, "a car stopped as it swings out stands still (moved %.3f m in a second)" % car.global_position.distance_to(spot))
	car.free()
	await t.frames(2)


## A van across the lane and another in the lane beside it: nobody gets through, and nobody
## stands there for ever either. And someone who was backing away goes on once the way is free.
func _road_shut() -> void:
	var across := _parked("base.van", 24.0)
	across.rotation.y += PI * 0.5
	var beside := _parked("base.van", 24.0, "test:beside")
	beside.global_position -= beside.global_basis.x * 6.0 * main._driving_side()
	beside.rotation.y += PI * 0.5
	await t.frames(20)
	var car := _driver("base.hatchback", 6.0)
	var steps := 0
	while is_instance_valid(car) and steps < 3600 and car._under == _lane():
		await t.get_tree().physics_frame
		steps += 1
	t.check(steps < 3600 and across._model.body.dents.is_empty(), "with the road shut a driver turns round and leaves (after %.0f s, %s)" % [steps / 60.0, [car.speed, car.mind.gap, car.mind.waited, car.mind.backing(), car._turning.slice(0, 3)] if is_instance_valid(car) else "gone"])
	if is_instance_valid(car):
		car.free()
	beside.free()
	car = _driver("base.hatchback", 24.0 - 5.0)
	await t.frames(30)
	car.mind._backing = true
	across.free()
	var from := _along(car)
	await t.frames(180)
	t.check(_along(car) > from + 3.0, "backing away from a car that drives off, it stops that and drives on (%.1f m)" % (_along(car) - from))
	car.free()
	await t.frames(2)


## Boxed in between cars left standing, no way round and none back: in the end the driver
## leans on the one ahead and is through, and it is moved aside, not wrecked.
func _boxed_in() -> void:
	var ahead := _parked("base.hatchback", 24.0)
	var beside := _parked("base.van", 24.0, "test:beside")
	beside.global_position -= beside.global_basis.x * 6.0 * main._driving_side()
	beside.rotation.y += PI * 0.5
	var behind := _parked("base.van", 10.5, "test:behind")
	await t.frames(20)
	var spot := ahead.global_position
	var car := _driver("base.hatchback", 17.5)
	var steps := 0
	while is_instance_valid(car) and steps < 4800 and _along(car) < 36.0:
		await t.get_tree().physics_frame
		steps += 1
	await t.frames(120)
	t.check(steps > 1200 and steps < 4800, "boxed in between cars left standing, a driver waits, and then shoulders the one ahead over and drives on (after %.0f s, %s)" % [steps / 60.0, [_along(car), car.speed, car.mind.gap, car.mind.waited, car.mind.backing()] if is_instance_valid(car) else "gone"])
	t.check(ahead.global_position.distance_to(spot) > 0.5 and ahead.health == 100.0 and ahead._model.body.dents.is_empty() and absf(ahead.global_position.y - spot.y) < 0.4,
			"which is moved over and none the worse for it (%.1f m, health %.0f, %.2f m up)" % [ahead.global_position.distance_to(spot), ahead.health, ahead.global_position.y - spot.y])
	for one: Variant in [car, ahead, beside, behind]:
		if is_instance_valid(one):
			one.free()
	await t.frames(2)


## Two of them side by side ahead, each half in the lane: leaning on the one it does not stop for
## the other, and by turns for good. Nor when only the right one is in the lane, and the left one
## in the way round it.
func _boxed_in_by_two() -> void:
	for off: Vector2 in [Vector2(1.15, -1.15), Vector2(1.2, -2.7)]:
		var right: float = main._driving_side()
		var two: Array[Node3D] = [_parked("base.hatchback", 24.0), _parked("base.hatchback", 24.0, "test:the_other")]
		for k in 2:
			two[k].global_position += two[k].global_basis.x * off[k] * right
		var beside := _parked("base.van", 24.0, "test:beside")
		beside.global_position -= beside.global_basis.x * 6.6 * right
		beside.rotation.y += PI * 0.5
		var behind := _parked("base.van", 10.5, "test:behind")
		await t.frames(20)
		var car := _driver("base.hatchback", 17.5)
		var steps := 0
		while is_instance_valid(car) and steps < 4800 and _along(car) < 36.0:
			await t.get_tree().physics_frame
			steps += 1
		t.check(steps > 1200 and steps < 60 * 50, "boxed in by two left side by side, %s, a driver moves over what bars the way (after %.0f s, %s)" % [off, steps / 60.0,
				[_along(car), car.speed, car.mind.gap, car.mind.waited, car.mind.backing()] if is_instance_valid(car) else "gone"])
		t.check(two.all(func(one: Node3D) -> bool: return one.health == 100.0 and one._model.body.dents.is_empty()), "and neither is the worse for it")
		for one: Variant in [car, beside, behind] + two:
			if is_instance_valid(one):
				one.free()
		await t.frames(2)


## The same before a light: how long the empty car has stood there counts at red too, though it is
## not moved until the way beyond it is free.
func _boxed_in_at_a_light() -> void:
	const PATIENCE := 32.0
	var line: PackedVector3Array = main.traffic.lanes.lines[_lane()]
	var way := (line[-1] - line[0]).normalized()
	var here: float = line[0].distance_to(line[-1])
	var clock: float = main.traffic.signal_time
	var lit := {}  # (what the light is for that lane -> a time when it is; the traffic's clock stands here)
	for k in 26:
		main.traffic.signal_time = k + 0.5
		lit.get_or_add(main.traffic.signal_for("x" if absf(way.x) > absf(way.z) else "z"), k + 0.5)
	# Somebody at the wheel ahead only waits for the light: behind them one waits as well.
	main.traffic.signal_time = lit["red"]
	var waits: Array[Node3D] = [_driver("base.hatchback", here - 12.0), _driver("base.hatchback", here - 20.0)]
	for car: Node3D in waits:
		car.runs_reds = false
	var out := 0.0
	var shoved := false
	for k in int(PATIENCE * 60.0) + 600:
		await t.get_tree().physics_frame
		out = maxf(out, absf(waits[1]._aside))
		shoved = shoved or waits[1].mind.shoulders != null or waits[1].mind.passing != null
	var gap: float = _along(waits[0]) - _along(waits[1]) - waits[0].hull.size.z
	t.check(waits[0].mind.at_red and not shoved and out < 0.3 and gap > 1.0 and gap < 5.0, "behind somebody who waits at a red light a driver keeps their place, however long it takes (%.1f m behind, %.2f m aside at the most, %s)" % [gap, out, "pushing past" if shoved else "waiting"])
	for car: Node3D in waits:
		car.free()
	await t.frames(2)
	var ahead := _parked("base.hatchback", here - 10.0)
	var beside := _parked("base.van", here - 10.0, "test:beside")
	beside.global_position -= beside.global_basis.x * 6.0 * main._driving_side()
	beside.rotation.y += PI * 0.5
	var behind := _parked("base.van", here - 23.5, "test:behind")
	await t.frames(20)
	var spot := ahead.global_position
	main.traffic.signal_time = lit["red"]
	var car := _driver("base.hatchback", here - 16.5)
	car.runs_reds = false
	for k in int(PATIENCE * 60.0):
		await t.get_tree().physics_frame
	var stood: bool = is_instance_valid(car) and car.mind.at_red and ahead.global_position.distance_to(spot) < 0.05
	main.traffic.signal_time = lit["green"]
	var steps := 0
	while is_instance_valid(car) and steps < 4800 and car._under == _lane():
		await t.get_tree().physics_frame
		steps += 1
	t.check(stood and steps < 60 * 25, "behind an empty car at a red light a driver waits, and need not find out all over again at the green one that it does not drive (waited %s, through after %.0f s of green, %s)" % [stood, steps / 60.0,
			[_along(car), car.speed, car.mind.gap, car.mind._held_up] if is_instance_valid(car) else "gone"])
	main.traffic.signal_time = clock
	for one: Variant in [car, ahead, beside, behind]:
		if is_instance_valid(one):
			one.free()
	await t.frames(2)


## A car left in the middle of a junction: whichever way they go on, they get past it, and
## to the right, where it is ahead of them but not on their turn, it does not hold them up.
func _junction() -> void:
	var lanes: RefCounted = main.traffic.lanes
	var line: PackedVector3Array = lanes.lines[_lane()]
	var way := (line[-1] - line[0]).normalized()
	var here: float = line[0].distance_to(line[-1])
	var left := _parked("base.hatchback", 0.0, "test:junction")
	left.global_position = line[-1] + way * 7.0 + Vector3(0, 0.05, 0)
	await t.frames(20)
	var spot := left.global_position
	for k in 3:
		var car := _driver("base.hatchback", here - 14.0)
		car.sent_to = [spot + way * 45.0, spot + way.cross(Vector3.UP) * 45.0, spot - way.cross(Vector3.UP) * 45.0][k]
		var steps := 0
		while is_instance_valid(car) and steps < 3600 and (car._under == _lane() or car.global_position.distance_to(spot) < 9.0):
			await t.get_tree().physics_frame
			steps += 1
		t.check(is_instance_valid(car) and steps < 3600 and left.global_position.distance_to(spot) < 0.02, "a car left in the middle of a junction is got past, going %s (after %.0f s)" % [["straight on", "right", "left"][k], steps / 60.0])
		if k == (1 if main._driving_side() > 0.0 else 2):
			t.check(steps < 1200, "and does not hold up whoever turns off before it (%.0f s)" % (steps / 60.0))
		if is_instance_valid(car):
			car.free()
		await t.frames(2)
	left.free()
	# The driver's door of a bus is by its driver, and clear of its side.
	var bus := _driver("base.bus", 10.0)
	var door: Vector3 = bus.global_transform.affine_inverse() * bus.door().origin
	t.check(door.z < -3.0 and absf(door.x) > bus._half_wide + 0.5, "you get into a bus by its driver, not halfway along it (%.1v)" % door)
	bus.free()


## You stand in the lane at the wheel: they queue behind you, and then go round.
func _queue() -> void:
	var mine := _parked("base.hatchback", 30.0)
	await t.frames(20)
	player.enter_vehicle(mine)
	var first := _driver("base.sedan", 14.0)
	var second := _driver("base.van", 3.0)
	await t.frames(290)
	var gaps := [_along(mine) - _along(first) - (mine.hull.size.z + first.hull.size.z) * 0.5, _along(first) - _along(second) - (first.hull.size.z + second.hull.size.z) * 0.5]
	t.check(first.speed < 0.5 and second.speed < 0.5 and gaps.min() > 1.0 and gaps.max() < 5.0, "two cars queue behind you standing in the lane, nose to tail and not touching (%.1f and %.1f m between them)" % gaps)
	var steps := 0
	var by := {}
	while steps < 2400 and by.size() < 2:
		await t.get_tree().physics_frame
		steps += 1
		for car in [first, second]:
			if is_instance_valid(car) and _along(car) > 34.0:
				by[car] = steps / 60.0
	t.check(by.size() == 2 and mine._model.body.dents.is_empty(), "and when they have had enough they go round, one after the other: no queue for ever (after %s s; now %.1f and %.1f m along, waited %.1f and %.1f)" % [by.values(), _along(first), _along(second), first.mind.waited, second.mind.waited])
	for car in [first, second]:
		if is_instance_valid(car):
			car.free()
	player.exit_vehicle()
	mine.free()


## You stand in the lane on foot and the other lane is taken: they wait, and then ease on.
func _on_foot_in_the_lane() -> void:
	var beside := _parked("base.hatchback", 24.0)
	beside.global_position -= beside.global_basis.x * 3.5 * main._driving_side()
	var spot: Vector3 = main.traffic.lanes.point_at(_lane(), 24.0)
	player.global_position = spot + Vector3(0, 0.1, 0)
	player.velocity = Vector3.ZERO
	GameState.health = GameState.MAX_HEALTH
	var car := _driver("base.hatchback", 8.0)
	await t.frames(300)
	var left: float = 24.0 - _along(car) - car._front
	t.check(car.speed < 0.3 and left > 1.0 and left < 5.0, "a driver stops for you on foot in the lane (%.1f m off)" % left)
	var steps := 300
	while steps < 1500 and _along(car) < 32.0:
		await t.get_tree().physics_frame
		steps += 1
	t.check(_along(car) >= 32.0 and GameState.health == GameState.MAX_HEALTH, "nobody stands there for ever: after %.0f s they have eased past you, and you are unhurt (%.1f m on)" % [steps / 60.0, _along(car) - 24.0])
	car.free()
	beside.free()
	player.global_position = Vector3(26, 0.3, 26)
	await t.frames(5)


## A siren behind: over to the kerb and slow, and on again once it has gone by.
func _siren() -> void:
	player.global_position = Vector3(26, 0.3, 26)
	var car := _driver("base.sedan", 14.0, 7.0)
	var police := _parked("base.police_car", 2.0)
	await t.frames(10)
	var kerb: Vector3 = car.global_basis.x * main._driving_side()
	var from := car.global_position
	police.siren.switch(true)
	var most := 0.0
	var slowest := 99.0
	for i in 60:
		police.speed = 9.0
		police._speed_seen = 9.0
		await t.get_tree().physics_frame
		most = maxf(most, (car.global_position - from).dot(kerb))
		slowest = minf(slowest, car.speed)
	police.siren.switch(false)
	police.free()
	await t.frames(150)
	t.check(most > 0.7 and slowest < 3.5, "a driver makes room for a siren behind: %.1f m over to the kerb, down to %.1f m/s" % [most, slowest])
	t.check(is_instance_valid(car) and car.speed > 3.0 and absf(car._aside) < 0.1, "and drives on in its lane when it has gone")
	car.free()
	# Coming up to a junction and through it: on, and out of the siren's way there.
	var line: PackedVector3Array = main.traffic.lanes.lines[_lane()]
	var here: float = line[0].distance_to(line[-1])
	car = _driver("base.sedan", here - 10.0, 7.0)
	police = _parked("base.police_car", here - 20.0)
	await t.frames(5)
	police.siren.switch(true)
	slowest = 99.0
	for i in 150:
		police.speed = 4.0
		police._speed_seen = 4.0
		await t.get_tree().physics_frame
		if car._turning[0]:
			slowest = minf(slowest, car.speed)
	police.free()
	t.check(slowest < 99.0 and slowest > 3.0, "in a junction nobody stands still for a siren behind them (%.1f m/s at the least)" % slowest)
	car.free()


## A driver backing off to go round someone stands still once you are at their door.
func _backing_off() -> void:
	player.global_position = Vector3(26, 0.3, 26)
	var truck := _parked("base.truck", 24.0)
	var car := _driver("base.sedan", 15.0, 8.0)
	var went: Array[float] = []
	for stunned: float in [0.0, 5.0]:
		car.speed = 0.0
		car._stunned = stunned
		var from := car.global_position
		for i in 40:
			car.mind._backing = true
			await t.get_tree().physics_frame
		went.append(car.global_position.distance_to(from))
	t.check(went[0] > 0.3 and went[1] < 0.02, "a driver who backs off to go round stops for whoever is at their door (%.2f m, then %.2f m)" % went)
	for one: Variant in [truck, car]:
		if is_instance_valid(one):
			one.free()


## Hit hard, a car leaves the traffic: loose, dented, and its driver gets out once it stands.
func _crashed_out() -> void:
	player.global_position = Vector3(26, 0.3, 26)
	var car := _driver("base.sedan", 10.0, 8.0)
	car.driver["fighter"] = false
	await t.frames(20)
	car.mind.holds = true  # (or it goes round the truck)
	var truck := _parked("base.truck", 30.0)
	await t.frames(5)
	# (Drawn at the wheel, wherever the camera is.)
	car._model.sit(0, car.driver["look"], 1.0)
	var at_the_wheel: Node3D = car._model.who_sits(0)
	var loose: Node3D = null
	for i in 240:
		truck.speed = -10.0
		truck._speed_seen = -10.0
		await t.get_tree().physics_frame
		for one in t.get_tree().get_nodes_in_group("vehicle"):
			if one != truck and one.left_behind:
				loose = one
		if loose:
			break
	t.check(loose != null and not loose.dazed.is_empty() and loose.health < 100.0 and not loose._model.body.dents.is_empty(), "a car a truck runs into is out of the traffic, bent, with its driver dazed in it")
	t.check(loose != null and is_instance_valid(at_the_wheel) and loose._model.who_sits(0) == at_the_wheel and at_the_wheel.is_visible_in_tree(), "and it is the same person you saw at the wheel before")
	var waited := 0
	while loose and not loose.dazed.is_empty() and waited < 600:
		await t.get_tree().physics_frame
		waited += 1
	t.check(loose and loose.dazed.is_empty() and _people().size() == 1 and absf(loose.global_position.y) < 0.2, "who gets out once it stands still on the road (after %.1f s; %s about, car at %.2f m)" % [waited / 60.0, _people().map(func(one: Node) -> String: return "%s %s" % [one.role, one.state]), loose.global_position.y if loose else NAN])
	for one in _people() + [truck, loose]:
		if one:
			one.free()


## Shots make a driver run for it; a dent makes one who hits back come after you.
func _tempers() -> void:
	player.global_position = Vector3(26, 0.3, 26)
	var car := _driver("base.sedan", 2.0, 8.0)
	await t.frames(5)
	car._on_crime("gunfire", car.global_position + car.global_basis.z * 12.0, player)
	await t.frames(120)
	t.check(is_instance_valid(car) and car.speed > 10.5, "a driver who hears shots behind drives for it (%.1f m/s, 8 before)" % car.speed)
	car.take_hit(10.0, player)
	t.check(car.mind.fright > 10.0, "and so does one who is shot at")
	car.burst_tyre(0)
	await t.frames(5)
	var loose: Array = t.get_tree().get_nodes_in_group("vehicle").filter(func(one: Node) -> bool: return one.left_behind)
	t.check(loose.size() == 1 and loose[0].wear.tyres.has(0) and loose[0].speed > 5.0, "with a tyre shot out it is out of the traffic, still rolling, on the rim")
	for one in loose:
		one.free()
	car = _driver("base.sedan", 6.0, 8.0)
	car.driver["fighter"] = true
	var mine := _parked("base.hatchback", 20.0)
	player.enter_vehicle(mine)
	await t.frames(5)
	said.clear()
	car._complain_cooldown = 0.0
	car.knocked(2.0, car.global_position - car.global_basis.z * 2.0, car.global_basis.z, mine)
	t.check(car.mind.rage > 10.0 and said.has(Content.t("driver_rage")), "dent the car of someone who hits back and they are after you")
	await t.frames(300)
	t.check(is_instance_valid(car) and car.speed < 0.1 and car.global_position.distance_to(mine.global_position) < 9.0 and car.mind.rage < 14.0, "they come up behind you and wait there for you to get out")
	player.exit_vehicle()
	await t.frames(5)
	var out: Array = _people().filter(func(one: Node) -> bool: return one.state == "fight")
	t.check(not is_instance_valid(car) and out.size() == 1, "then they get out too, and settle it on foot (%s)" % [_people().map(func(one: Node) -> String: return one.state) if not is_instance_valid(car) else [car.mind.rage, car.speed, car.global_position.distance_to(player.global_position)]])
	for one in t.get_tree().get_nodes_in_group("vehicle") + _people():
		one.free()


## A taxi you wave down takes you to the place marked on the map, and is paid.
func _taxi() -> void:
	var ride: Node = main.systems["taxi_ride"]
	var lanes: RefCounted = main.traffic.lanes
	GameState.health = GameState.MAX_HEALTH
	main.wanted.clear()
	GameState.money = 500
	main.day_night.set_time(12.0)  # (or midnight falls into the ride, and the hour is a smaller one)
	var cab := _driver("bayport.taxi", 2.0, 8.0)
	cab.runs_reds = false
	var line: PackedVector3Array = lanes.lines[_lane()]
	var way := (line[1] - line[0]).normalized()
	player.global_position = lanes.point_at(_lane(), 24.0) + way.cross(Vector3.UP) * float(main._driving_side()) * 3.6 + Vector3.UP * 0.2
	player.velocity = Vector3.ZERO
	player.focus = null
	await t.frames(3)
	var waved: bool = ride.hail()
	var steps := 0
	while waved and cab.speed > 0.1 and steps < 600:
		await t.get_tree().physics_frame
		steps += 1
	var gap: float = cab.global_position.distance_to(player.global_position)
	t.check(waved and gap < 4.5 and cab.speed < 0.2, "a taxi you wave at stops beside you (%.1f m, %.1f s)" % [gap, steps / 60.0])
	cab.interact(player)
	await t.frames(3)
	t.check(ride.riding and player.vehicle == null and player.visible and main.camera_rig.target == cab and player.global_position.distance_to(cab.global_position) < 1.8, "and you sit in the back of it")
	main.route.mark(Vector3(130, 0, 52))
	var from: Vector3 = cab.global_position
	await t.frames(300)
	t.check(ride.riding and cab.global_position.distance_to(from) > 8.0, "it drives off to the place you marked (%.0f m in 5 s)" % cab.global_position.distance_to(from))
	var hour: float = main.day_night.time_of_day
	ride.skip()
	await t.frames(5)
	var beside: float = player.global_position.distance_to(main.route.waypoint) if main.route.waypoint != Vector3.INF else 0.0
	t.check(not ride.riding and beside < 45.0 and GameState.money < 500 - ride.START and main.day_night.time_of_day > hour and player._model.pose == "stand", "press on and you are there, the way paid and the clock moved on (%d paid, %.0f m from the mark, from %.2f to %.2f, %s)" % [500 - GameState.money, beside, hour, main.day_night.time_of_day, player._model.pose])
	if is_instance_valid(cab):
		cab.free()


## The workshop and the dealer, both at the kerb of a street.
func _trade() -> void:
	var trade: Node = main.systems["car_trade"]
	var garage: Node3D = trade.open(&"garage", main.on_ground(Vector3(7.5, 0, 26)), PI * 0.5)
	GameState.money = 1000
	main.wanted.clear()
	player.global_position = garage.global_position + Vector3(-1.2, 0.2, 0)
	player.velocity = Vector3.ZERO
	await t.frames(30)
	t.check(said.has(Content.t("garage_bring")), "with no car in front the mechanic asks for one")
	var car := main.spawn_vehicle("base.sedan", Vector3(4.6, 0.1, 26), 0.0, "") as Node3D
	await t.frames(20)
	car.wear.burst(1)
	car.set_condition(60.0)
	var offers: Array = trade.offers(&"garage")
	garage._at = 0
	garage.interact(player)
	t.check(offers.size() == 5 and car.health == 100.0 and car.wear.tyres.is_empty() and GameState.money == 1000 - offers[0]["price"], "the workshop mends a car with a flat and a dent for %d" % offers[0]["price"])
	GameState.money = 700
	var pull: float = car.fittings.pull
	var first: Dictionary = trade.offers(&"garage")[0]
	garage.interact(player)
	t.check(first["slot"] == "engine" and car.fittings.pull > pull and GameState.money < 700 and trade.offers(&"garage")[0]["price"] > first["price"], "it tunes the engine, and what it offers next is better and dearer")
	garage._at = 0
	garage.interact(player)
	t.check(car.fittings.fitted["engine"] == 1 and GameState.money >= 0, "with too little money nothing is fitted")
	var kept: Dictionary = car.state_to_dict()
	car.free()
	var again := main.spawn_vehicle("base.sedan", Vector3(4.6, 0.1, 26), 0.0, "") as Node3D
	again.state_from_dict(kept)
	t.check(is_equal_approx(again.fittings.pull, 5.6 * 1.12), "a saved car keeps what was fitted")
	again.free()
	garage.free()
	trade.counters.clear()

	var dealer: Node3D = trade.open(&"dealer", main.on_ground(Vector3(7.5, 0, 26)), PI * 0.5)
	dealer._at = trade.sold.find("base.scooter")
	GameState.money = trade.price_of("base.scooter") + 5
	dealer.interact(player)
	await t.frames(10)
	var bought: Array = t.get_tree().get_nodes_in_group("vehicle").filter(func(one: Node) -> bool: return one.yours)
	t.check(bought.size() == 1 and GameState.money == 5 and bought[0].vehicle_id == "base.scooter" and bought[0].global_position.distance_to(dealer.global_position) < 8.0, "a scooter bought at the dealer's stands at the kerb")
	main._take_cars_back()
	t.check(is_instance_valid(bought[0]) and bought[0].is_inside_tree() and bought[0].state_to_dict().get("yours", false), "it is still yours after a night's sleep, and in a save")
	bought[0].free()
	dealer.free()
	trade.counters.clear()


## What a step costs: a car you drive, and one in the traffic.
func _what_it_takes() -> void:
	var car := _car("base.sedan", Vector3(0, 0.1, 100))
	await t.frames(20)
	player.enter_vehicle(car)
	Input.action_press("move_forward")
	await t.frames(30)
	var from := Time.get_ticks_usec()
	for i in 600:
		car._physics_process(1.0 / 60.0)
	var mine := (Time.get_ticks_usec() - from) / 600.0
	Input.action_release("move_forward")
	player.exit_vehicle()
	car.free()
	player.global_position = Vector3(26, 0.3, 26)
	var driver := _driver("base.sedan", 0.0, 8.0)
	from = Time.get_ticks_usec()
	for i in 1200:
		driver._physics_process(1.0 / 60.0)
	var theirs := (Time.get_ticks_usec() - from) / 1200.0
	driver.free()
	t.check(mine < 800.0 and theirs < 90.0, "a step of the car you drive takes %.0f µs, of one in the traffic %.0f µs" % [mine, theirs])
