extends Node3D
## A pedestrian. Walks laps around a block's sidewalk and now and then crosses the street to
## a neighbouring block at a zebra crossing, waiting until the cars on that road have a red
## light. No physics body: it just moves along waypoints, so dozens cost almost nothing.

const Humanoid := preload("res://core/humanoid.gd")
const CityBuilder := preload("res://core/city_builder.gd")

const SLEEP_DISTANCE := 90.0  # Beyond this, NPCs pause and hide (a cheap level of detail).
const CROSS_CHANCE := 0.45

var speed := 1.4
var direction := 1
var block := Vector2i.ZERO
var crossings := 0
var cross_chance := CROSS_CHANCE

var _cfg: Dictionary = {}
var _lane := 1.5
var _ring: Array[Vector3] = []
var _index := 0
var _path: Array[Vector3] = []  # crossing in progress: [curb, other side]
var _wait_axis := ""            # waiting at the curb for this traffic axis to be red
var _crossing_to := Vector2i.ZERO
var _check_timer := 0.0
var _body: Node3D


func setup(cfg: Dictionary, p_block: Vector2i, lane: float, start_index: int, p_speed: float, color_name: String, p_direction: int, skin := "skin", hijab := false) -> void:
	add_to_group("npc")
	_cfg = cfg
	block = p_block
	_lane = lane
	speed = p_speed
	direction = p_direction
	_ring = _ring_points(block)
	_index = start_index
	position = _ring[start_index]
	_index = wrapi(_index + direction, 0, 4)
	_body = Humanoid.new()
	_body.configure(color_name, "denim" if hash(color_name + skin) % 2 == 0 else "dark", skin, hijab)
	add_child(_body)


func _bounds(b: Vector2i) -> Rect2:
	var block_size := float(_cfg.get("block_size", 40.0))
	var road := float(_cfg.get("road_width", 12.0))
	var cell := block_size + road
	return Rect2(b.x * cell + road * 0.5, b.y * cell + road * 0.5, block_size, block_size)


## Corners of the walking loop: 0 = (min x, min z), 1 = (max x, min z), 2 = max, 3 = (min x, max z).
func _ring_points(b: Vector2i) -> Array[Vector3]:
	var r := _bounds(b)
	var y := CityBuilder.CURB_HEIGHT
	var x0 := r.position.x + _lane
	var z0 := r.position.y + _lane
	var x1 := r.end.x - _lane
	var z1 := r.end.y - _lane
	return [Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1)]


func _in_grid(b: Vector2i) -> bool:
	return b.x >= 0 and b.y >= 0 and b.x < int(_cfg.get("blocks_x", 3)) and b.y < int(_cfg.get("blocks_z", 3))


## Crossings reachable from a corner: [neighbour block, curb point, far point, traffic axis].
## Zebra crossings sit 2 m past each intersection, next to the blocks' low-x / low-z corners.
func _crossings_at(corner: int) -> Array:
	var r := _bounds(block)
	var road := float(_cfg.get("road_width", 12.0))
	var y := CityBuilder.CURB_HEIGHT
	var options := []
	var cz := r.position.y + 2.0
	var cx := r.position.x + 2.0
	match corner:
		0:
			options.append([block + Vector2i(-1, 0), Vector3(r.position.x + 0.4, y, cz), Vector3(r.position.x - road - 0.6, y, cz), "z"])
			options.append([block + Vector2i(0, -1), Vector3(cx, y, r.position.y + 0.4), Vector3(cx, y, r.position.y - road - 0.6), "x"])
		1:
			options.append([block + Vector2i(1, 0), Vector3(r.end.x - 0.4, y, cz), Vector3(r.end.x + road + 0.6, y, cz), "z"])
		3:
			options.append([block + Vector2i(0, 1), Vector3(cx, y, r.end.y - 0.4), Vector3(cx, y, r.end.y + road + 0.6), "x"])
	return options.filter(func(o): return _in_grid(o[0]))


## Start crossing toward a neighbouring block (direction: -1/+1 on x or z). Returns false if
## there is no crossing that way from the current corner.
func plan_crossing(option: Array) -> void:
	_crossing_to = option[0]
	_path = [option[1], option[2]]
	_wait_axis = option[3]


func is_crossing() -> bool:
	return not _path.is_empty()


func _arrive_on_new_block() -> void:
	block = _crossing_to
	crossings += 1
	_ring = _ring_points(block)
	# Continue from the nearest corner of the new block.
	var best := 0
	for i in 4:
		if _ring[i].distance_to(position) < _ring[best].distance_to(position):
			best = i
	_index = best


func _process(delta: float) -> void:
	_check_timer -= delta
	if _check_timer <= 0.0:
		_check_timer = 0.5
		var camera := get_viewport().get_camera_3d()
		visible = camera == null or camera.global_position.distance_to(global_position) < SLEEP_DISTANCE or is_crossing()
	if not visible:
		return

	var target: Vector3
	if is_crossing():
		target = _path[0]
		# At the curb: wait for the cars on this road to get a red light.
		if _wait_axis != "" and position.distance_to(target) < 0.15:
			var world := get_tree().get_first_node_in_group("world_root")
			var traffic: Node = world.traffic if world else null
			if traffic and traffic.signal_for(_wait_axis) != "red":
				_body.animate(0.0, delta)
				return
			_wait_axis = ""
			_path.pop_front()
			return
	else:
		target = _ring[_index]

	_body.animate(speed, delta)
	var to_target := target - position
	to_target.y = 0.0
	var step := speed * delta
	if to_target.length() <= step:
		position = Vector3(target.x, position.y, target.z)
		if is_crossing():
			if _wait_axis == "":
				_path.pop_front()
				if _path.is_empty():
					_arrive_on_new_block()
		else:
			var corner := _index
			_index = wrapi(_index + direction, 0, 4)
			var options := _crossings_at(corner)
			if not options.is_empty() and randf() < cross_chance:
				plan_crossing(options[randi() % options.size()])
	else:
		position += to_target.normalized() * step
		rotation.y = atan2(-to_target.x, -to_target.z)
	position.y = CityBuilder.ground_height(_cfg, position)
