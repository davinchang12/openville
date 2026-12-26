extends RefCounted
## How you go down and how you are taken, as strips (tests/look.gd): what is on the screen, all of it,
## in eight moments of one, read from left to right, the upper row first. (Drawn on an older core/
## too: there you are outside the hospital in the second of them.)

const TrafficCar := preload("res://core/traffic_car.gd")

const SIZE := Vector2i(960, 600)
const TILE := Vector2i(480, 300)
## Seconds since it began.
const DOWN := [0.05, 0.35, 0.7, 1.2, 2.0, 3.2, 4.3, 5.4]
const TAKEN := [0.1, 1.0, 1.7, 2.6, 3.4, 4.6, 5.6, 7.2]
const AFLOAT := [0.1, 0.5, 1.0, 1.5, 2.2, 2.7, 3.1, 4.4]

var _look: Node
var _main: Node
var _player: CharacterBody3D
var _street := Vector3.ZERO
var _along := Vector3.FORWARD
var _left: Array[Node3D] = []


func run(look: Node) -> void:
	_look = look
	_main = look._main
	_player = _main.player
	var was := _player.global_position
	look.get_tree().root.size = SIZE
	_main.traffic.set_process(false)
	_main.highway.set_process(false)
	_main.systems["response"].set_process(false)
	_find_a_street()
	await _on_the_street("street", 15.5)
	await _on_the_street("night", 21.5)
	await _thrown_by_a_car()
	await _in_a_vehicle("wheel", "base.sedan")
	await _in_a_vehicle("bike", "base.motorbike")
	await _in_the_water()
	await _by_a_wall()
	await _taken("foot", "", true)
	await _taken("way", "", false)
	await _taken("car", "base.sedan", true)
	await _taken_afloat()
	_main.hud.visible = false
	_main.traffic.set_process(true)
	_main.highway.set_process(true)
	_main.systems["response"].set_process(true)
	_player.global_position = was
	look.get_tree().root.size = Vector2i(1280, 720)
	look._camera.make_current()


## A wide street in town, and which way it goes.
func _find_a_street() -> void:
	var lanes: RefCounted = _main.lanes
	for lane: int in lanes.streets_near(Vector3(-100, 0, -100), 400.0):
		if lanes.street_width(lane) >= 12.0 and lanes.lengths[lane] > 45.0:
			_street = lanes.point_at(lane, lanes.lengths[lane] * 0.5)
			_along = (lanes.point_at(lane, lanes.lengths[lane] * 0.5 + 3.0) - _street).normalized()
			return


## You are there, facing along the street, the game's own camera behind you, and all of it built.
func _put(at: Vector3, yaw: float, hour := 15.5) -> void:
	for one in _left:
		if is_instance_valid(one):
			one.queue_free()
	_left.clear()
	_main.wanted.clear()
	if _player.vehicle:
		_player.exit_vehicle()
	_player.away = false
	_player.get_up()
	_main.day_night.set_time(hour)
	GameState.health = GameState.MAX_HEALTH
	GameState.money = 1200
	_player.global_position = at + Vector3.UP * 0.1
	_player.velocity = Vector3.ZERO
	_player.set_facing(yaw)
	_look._settle(at)
	_main.camera_rig.yaw = yaw
	_main.camera_rig.pitch = -0.25
	_main.camera_rig.snap_to_target()
	_main.camera_rig._camera.make_current()
	_main.hud.visible = true
	await _look._wait(70)


func _yaw() -> float:
	return atan2(-_along.x, -_along.z)


func _wants(shot_name: String) -> bool:
	return _look._only == "" or ("going_" + shot_name).begins_with(_look._only)


func _strip(shot_name: String, moments: Array, blow: Callable) -> void:
	var strip := Image.create(TILE.x * 4, TILE.y * 2, false, Image.FORMAT_RGB8)
	var gone := 0.0
	blow.call()
	for k in moments.size():
		while gone < moments[k]:
			# (By pictures: a physics step comes less often once time is slow.)
			RenderingServer.render_loop_enabled = Materials.high_quality
			_look.get_viewport().disable_3d = Materials.high_quality
			await _look.get_tree().process_frame
			gone += 1.0 / 60.0
		RenderingServer.render_loop_enabled = false
		_look.get_viewport().disable_3d = false
		await _look._draws(1)
		gone += 1.0 / 60.0
		var picture: Image = _look.get_viewport().get_texture().get_image()
		picture.convert(Image.FORMAT_RGB8)
		picture.resize(TILE.x, TILE.y, Image.INTERPOLATE_BILINEAR)
		strip.blit_rect(picture, Rect2i(Vector2i.ZERO, TILE), Vector2i(k % 4 * TILE.x, k / 4 * TILE.y))
	strip.save_png("%s/going_%s.png" % [_look._out, shot_name])
	_look._pictures += 1
	print("TOOK going_%s" % shot_name)
	await _look._wait(20)


func _on_the_street(shot_name: String, hour: float) -> void:
	if not _wants(shot_name):
		return
	await _put(_street, _yaw(), hour)
	await _strip(shot_name, DOWN, func() -> void:
		var who := Node3D.new()
		_main.add_child(who)
		who.global_position = _player.global_position + _along * 9.0
		GameState.health = 5.0
		_player.struck_by_shot(&"torso", 60.0, who, _player.global_position + Vector3.UP * 1.3)
		who.queue_free())


func _thrown_by_a_car() -> void:
	if not _wants("thrown"):
		return
	await _put(_street, _yaw() + PI * 0.5)
	await _strip("thrown", DOWN, func() -> void:
		GameState.health = 3.0
		_player.struck(_along * 11.0, null))


func _in_a_vehicle(shot_name: String, id: String) -> void:
	if not _wants(shot_name):
		return
	await _put(_street - _along * 6.0, _yaw())
	var car: Node3D = _main.spawn_vehicle(id, _street - _along * 6.0 + Vector3.UP * 0.3, _yaw(), "look:going")
	_left.append(car)
	_player.enter_vehicle(car)
	await _look._wait(40)
	car.speed = 9.0
	await _strip(shot_name, DOWN, func() -> void: GameState.hurt(500.0))


func _in_the_water() -> void:
	if not _wants("water"):
		return
	await _put(Vector3(262, _main.world_gen.sea_level - 1.35, 90), 1.9)
	await _strip("water", DOWN, func() -> void: GameState.hurt(500.0))


## Your back to a house, as close as one stands: where there is least room for a camera.
func _by_a_wall() -> void:
	if not _wants("wall"):
		return
	var space := _player.get_world_3d().direct_space_state
	await _put(_street, _yaw())
	var hit := {}
	for side: Vector3 in [_along.cross(Vector3.UP), -_along.cross(Vector3.UP)]:
		for on in range(-30, 31, 6):
			var from := _street + _along * on + Vector3.UP * 1.4
			if hit.is_empty():
				hit = space.intersect_ray(PhysicsRayQueryParameters3D.create(from + side * 9.0, from + side * 45.0, 1))
	if hit.is_empty():
		_look._not_drawn("going_wall", "no house there")
		return
	var normal: Vector3 = hit["normal"]
	var at: Vector3 = hit["position"] + normal * 0.6 - Vector3.UP * 1.2
	await _put(at, atan2(-normal.x, -normal.z))
	await _strip("wall", DOWN, func() -> void: GameState.hurt(500.0))


func _taken(shot_name: String, id: String, by_a_car: bool) -> void:
	if not _wants("taken_" + shot_name):
		return
	await _put(_street, _yaw())
	var side := _along.cross(Vector3.UP)
	if id != "":
		var car: Node3D = _main.spawn_vehicle(id, _street + Vector3.UP * 0.3, _yaw(), "look:going")
		_left.append(car)
		_player.enter_vehicle(car)
		await _look._wait(30)
	if by_a_car:
		var lanes: RefCounted = _main.lanes
		var at := _street - _along * 7.0 - side * 0.3
		var lane: int = lanes.streets_near(at, 60.0)[0]
		var patrol: Node3D = TrafficCar.new()
		patrol.sent = true
		patrol.setup(_main.traffic, "base.police_car", Content.vehicles["base.police_car"], lane, lanes.next_point(lane, at), at, 0.0)
		_main.traffic.add_child(patrol)
		patrol.global_position = at
		patrol.look_at_direction(_along)
		patrol.set_physics_process(false)
		patrol.set_process(false)
		patrol.speed = 0.0
		_left.append(patrol)
	var cop: Node3D = _main.spawn_cop_at(_player.global_position - _along * 2.2 - side * 1.6)
	_left.append(cop)
	_main.wanted.heat = 3.0
	_main.wanted.spotted()
	_main.wanted._set_stars(1)
	await _look._wait(25)
	await _strip("taken_" + shot_name, TAKEN, func() -> void:
		if _main.has_method("_taken_by"):
			_main.busted(cop)
		else:
			_main.busted())


func _taken_afloat() -> void:
	if not _wants("taken_afloat"):
		return
	var sea: float = _main.world_gen.sea_level
	await _put(Vector3(262, sea - 1.35, 90), 1.9)
	var boat: Node3D = _main.spawn_vehicle("base.boat", Vector3(262, sea + 0.2, 86), 1.9, "look:going")
	_left.append(boat)
	_player.enter_vehicle(boat)
	_main.wanted.heat = 3.0
	_main.wanted.spotted()
	_main.wanted._set_stars(1)
	await _look._wait(40)
	await _strip("taken_afloat", AFLOAT, func() -> void: _main.busted())
