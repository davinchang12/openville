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

## Fights: walk -> flee (runs along its own sidewalk), fight (only "fighter"s hit back),
## down (knocked out for a while, then gets up).
var health := 100.0
var state := "walk"
var fighter := false
var _state_time := 0.0
var _foe: Node3D
var _punch_cool := 0.0
const FLEE_SECONDS := 12.0
## Nobody but the player goes into the water: up to the knees, no further.
const WADE_DEPTH := 0.4
var _world_node: Node
const DOWN_SECONDS := 25.0
const FIGHT_SECONDS := 12.0
const WITNESS_RANGE := 20.0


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
	fighter = hash(str(position) + color_name) % 4 == 0
	GameState.crime.connect(_on_crime)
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


## Hit by someone: hurts, then runs, fights back or goes down.
func take_hit(damage: float, from: Node3D) -> void:
	if state == "down":
		return
	health -= damage
	Audio.play_at("sounds/punch.wav", global_position + Vector3.UP)
	_path.clear()
	_wait_axis = ""
	if health <= 0.0:
		state = "down"
		_state_time = DOWN_SECONDS
		_body.set_pose("down")
	elif fighter and from.is_in_group("player"):
		state = "fight"
		_foe = from
		_state_time = FIGHT_SECONDS
	else:
		flee(from.global_position)


## Runs away along its own sidewalk, in whichever direction leads away from the danger.
func flee(danger: Vector3) -> void:
	if state == "down":
		return
	state = "flee"
	_state_time = FLEE_SECONDS
	var ahead := _ring[_index]
	var behind := _ring[wrapi(_index - direction * 2, 0, 4)]
	if ahead.distance_to(danger) < behind.distance_to(danger):
		direction = -direction
		_index = wrapi(_index + direction, 0, 4)


func _on_crime(_kind: String, where: Vector3, by: Node) -> void:
	if state == "walk" and by != self and global_position.distance_to(where) < WITNESS_RANGE:
		flee(where)


## Fight states. Returns true when the normal walk shouldn't run this frame.
func _brawl(delta: float) -> bool:
	_state_time -= delta
	match state:
		"down":
			if _state_time <= 0.0:
				_body.set_pose("stand")
				health = 60.0
				state = "walk"
			return true
		"fight":
			_punch_cool -= delta
			var gone: bool = not is_instance_valid(_foe) or _foe.get("vehicle") != null
			if gone or _state_time <= 0.0 or _foe.global_position.distance_to(global_position) > 15.0:
				_back_to_walking()
				return false
			var to_foe := _foe.global_position - global_position
			to_foe.y = 0.0
			look_at(global_position + to_foe.normalized(), Vector3.UP)
			rotate_y(PI)
			if to_foe.length() > 1.1:
				var next := position + to_foe.normalized() * 3.5 * delta
				var y := _footing(next)
				if is_nan(y):
					_body.animate(0.0, delta)  # the water's edge: shout from here
					return true
				position = Vector3(next.x, y, next.z)
				_body.animate(3.5, delta)
			elif _punch_cool <= 0.0:
				_punch_cool = 1.0
				_body.punch()
				Audio.play_at("sounds/punch.wav", global_position + Vector3.UP)
				if _foe.is_in_group("player"):
					GameState.hurt(10.0)
			return true
		"flee":
			if _state_time <= 0.0:
				state = "walk"
	return false


## Height of the city's walkable surface at a spot: sidewalks are raised, roads are not.
func _ground_y(p: Vector3) -> float:
	return CityBuilder.ground_height(_cfg, p)


## Where someone on foot can stand at a spot: the height of the ground there (or of a
## pier or a bridge over water), or NAN where there is only water deeper than the knees.
## In the city this is _ground_y and costs nothing more; outside it, one height lookup,
## and one ray only over water (is there a deck?).
func _footing(p: Vector3) -> float:
	if _world_node == null:
		_world_node = get_tree().get_first_node_in_group("world_root")
	var gen: RefCounted = _world_node.get("world_gen") if _world_node else null
	if gen == null or gen.city_rect.has_point(Vector2(p.x, p.z)):
		return _ground_y(p)
	var h: float = gen.height(p.x, p.z)
	var sea: Node3D = _world_node.get("water")
	if sea == null or h >= sea.level - WADE_DEPTH:
		return h
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, sea.level + 4.0, p.z), Vector3(p.x, sea.level, p.z), 1))
	return hit["position"].y if not hit.is_empty() else NAN


## Back to a sidewalk loop: the block they ended up next to, from its nearest corner.
func _back_to_walking() -> void:
	state = "walk"
	_path.clear()
	_wait_axis = ""
	var cell := float(_cfg.get("block_size", 40.0)) + float(_cfg.get("road_width", 12.0))
	block = Vector2i(floori(position.x / cell), floori(position.z / cell)).clamp(
			Vector2i.ZERO, Vector2i(int(_cfg.get("blocks_x", 3)) - 1, int(_cfg.get("blocks_z", 3)) - 1))
	_ring = _ring_points(block)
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
		visible = camera == null or camera.global_position.distance_to(global_position) < SLEEP_DISTANCE or is_crossing() or state != "walk"
	if not visible:
		return
	if state != "walk" and _brawl(delta):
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

	var pace := speed * (3.2 if state == "flee" else 1.0)
	_body.animate(pace, delta)
	var to_target := target - position
	to_target.y = 0.0
	var step := pace * delta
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
