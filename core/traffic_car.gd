extends AnimatableBody3D
## One car in city traffic. It follows waypoints planned by core/traffic.gd, eases its speed
## toward a target (slower in turns, zero when something is in the way) and can be taken over.

const Humanoid := preload("res://core/humanoid.gd")

var traffic: Node
var vehicle_id := ""
var def: Dictionary = {}
var cruise := 9.0
var speed := 0.0
## Some drivers ignore red lights (region "traffic_light_compliance").
var runs_reds := false

var _previous: Vector2i
var _current: Vector2i  # the intersection we are driving toward
var _waypoints: Array[Vector3] = []
var _turning: Array[bool] = []
var _stuck := 0.0
var _impatient := 0.0
var _blocked_by_player := 0.0
var _complain_cooldown := 0.0
var _stunned := 0.0
var _engine: AudioStreamPlayer3D


func setup(p_traffic: Node, p_vehicle_id: String, p_def: Dictionary, from: Vector2i, to: Vector2i, pos: Vector3, p_cruise: float) -> void:
	traffic = p_traffic
	vehicle_id = p_vehicle_id
	def = p_def
	cruise = p_cruise
	speed = cruise * 0.6
	_previous = from
	_current = to
	add_to_group("traffic")
	add_to_group("interactable")
	collision_layer = 4
	collision_mask = 0
	# We place the car ourselves every frame; don't let physics sync overwrite it.
	sync_to_physics = false
	var model := Content.build_model(def.get("model", {}))
	add_child(model)
	var bounds: AABB = model.get_meta("aabb")
	var shape := BoxShape3D.new()
	shape.size = bounds.size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = bounds.get_center()
	add_child(collider)
	if def.get("rider_visible", false):
		var rider := Humanoid.new()
		rider.configure(["red", "navy", "white", "green"][randi() % 4], "denim", "skin_tan")
		rider.pose = "ride"
		rider.position = Content.vec3(def.get("seat", [0, 0, 0]))
		add_child(rider)
	if def.has("engine_sound"):
		_engine = Audio.loop_player(String(def["engine_sound"]), -10.0, 35.0)
		_engine.autoplay = true
		add_child(_engine)
	position = pos
	_start(from, to, pos)


## First waypoint: the end of the lane we start on. Highway cars plan their own route.
func _start(from: Vector2i, to: Vector2i, pos: Vector3) -> void:
	var ends: Array[Vector3] = traffic.lane(from, to)
	_push(ends[1], false)
	look_at_direction(ends[1] - pos)


func look_at_direction(dir: Vector3) -> void:
	if dir.length() > 0.01:
		rotation.y = atan2(-dir.x, -dir.z)


func display_name() -> String:
	return Content.display_name(def)


func can_interact(_player: Node) -> bool:
	return true


## The player takes the car: it becomes a normal drivable vehicle.
func interact(player: Node) -> void:
	var world := get_tree().get_first_node_in_group("world_root")
	GameState.say(Content.t("driver"), Content.t("carjacked"))
	# Leave the world before the replacement appears: for one physics step the two would
	# overlap, and the drivable car could be pushed down through the road.
	var spot := global_transform
	remove_from_group("traffic")
	remove_from_group("interactable")
	get_parent().remove_child(self)
	queue_free()
	var taken: Node3D = world.spawn_taken_vehicle(vehicle_id, spot.origin, spot.basis.get_euler().y)
	if taken:
		player.enter_vehicle(taken)


func _push(point: Vector3, turning: bool) -> void:
	_waypoints.append(point)
	_turning.append(turning)


func _plan_next() -> void:
	var next: Vector2i = traffic.pick_next(_previous, _current)
	for p in traffic.turn_points(_previous, _current, next):
		_push(p, true)
	var ends: Array[Vector3] = traffic.lane(_current, next)
	_push(ends[1], false)
	_previous = _current
	_current = next


func _physics_process(delta: float) -> void:
	if _waypoints.size() < 3:
		_plan_next()
	var target := _waypoints[0]
	var to_target := target - global_position
	to_target.y = 0.0
	if to_target.length() < 0.6:
		_waypoints.pop_front()
		_turning.pop_front()
		return

	var target_speed := cruise
	if _turning[0] or (_turning.size() > 1 and _turning[1] and to_target.length() < 10.0):
		target_speed = minf(cruise, 4.5)
	var stop_at := INF
	if _red_light_ahead(to_target.length()):
		# Roll up to the stop line and wait there.
		target_speed = minf(target_speed, sqrt(2.0 * 3.0 * maxf(0.0, to_target.length() - 1.0)))
		stop_at = to_target.length()
	if _blocked():
		target_speed = 0.0
	_react_to_player(delta)
	if _stunned > 0.0:
		_stunned -= delta
		target_speed = 0.0
	if target_speed == 0.0 and speed < 0.3:
		_stuck += delta
		if _stuck > 4.0:
			_impatient = 2.0  # Two cars waiting for each other: one goes.
			_stuck = 0.0
	else:
		_stuck = 0.0
	_impatient = maxf(0.0, _impatient - delta)

	var rate := 10.0 if target_speed < speed - 1.0 else 3.5
	speed = move_toward(speed, target_speed, rate * delta)
	if stop_at != INF:
		speed = minf(speed, target_speed + 0.3)
	var step := minf(speed * delta, to_target.length())
	if stop_at != INF:
		step = minf(step, maxf(0.0, stop_at - 0.9))
	if _engine:
		_engine.pitch_scale = float(def.get("engine_pitch", 1.0)) * (0.7 + speed / 14.0)
	var dir := to_target.normalized()
	global_position += dir * step
	var heading := atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, heading, minf(1.0, 8.0 * delta))


## True while we are on a straight lane approaching an intersection whose light is not ours.
func _red_light_ahead(distance_to_stop_line: float) -> bool:
	if runs_reds or _turning[0] or _turning.size() < 2 or not _turning[1]:
		return false
	# The light that counts is the one for the way we are driving now. (_previous and
	# _current already describe the road after this junction.)
	var to_line := _waypoints[0] - global_position
	var axis := "x" if absf(to_line.x) > absf(to_line.z) else "z"
	var state: String = traffic.signal_for(axis)
	if state == "green":
		return false
	var braking_distance := speed * speed / (2.0 * 8.0) + 1.0
	if state == "yellow" and distance_to_stop_line < braking_distance:
		return false  # Too close to stop: go through.
	return distance_to_stop_line < maxf(braking_distance + 6.0, 12.0)


## Honk at a player standing in the way, and complain when the player rams us.
func _react_to_player(delta: float) -> void:
	_complain_cooldown = maxf(0.0, _complain_cooldown - delta)
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	var forward := -global_transform.basis.z
	var p: Vector3 = player.vehicle.global_position if player.vehicle else player.global_position
	if _ahead(global_position, forward, p, 7.0):
		_blocked_by_player += delta
	else:
		_blocked_by_player = 0.0
	if _blocked_by_player > 1.5 and _complain_cooldown == 0.0:
		honk()
		GameState.say(Content.t("driver"), Content.t("driver_move"))
		_complain_cooldown = 5.0
	if player.vehicle and _complain_cooldown == 0.0:
		var gap := Vector2(p.x - global_position.x, p.z - global_position.z).length()
		if gap < 3.4 and absf(player.vehicle.speed) > 4.0:
			honk()
			GameState.say(Content.t("driver"), Content.t("driver_watch"))
			_complain_cooldown = 5.0
			_stunned = 2.5
			speed = 0.0


func honk() -> void:
	if def.has("horn_sound"):
		Audio.play_at(String(def["horn_sound"]), global_position, 0.0, randf_range(0.95, 1.05))


## Something close in front of us: another car, the player, or the player's vehicle.
func _blocked() -> bool:
	if _impatient > 0.0:
		return false
	var forward := -global_transform.basis.z
	var origin := global_position
	var look := 6.0 + speed * 0.9
	for car in traffic.cars():
		if car != self and _ahead(origin, forward, car.global_position, look):
			return true
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player:
		var p: Vector3 = player.vehicle.global_position if player.vehicle else player.global_position
		if _ahead(origin, forward, p, look):
			return true
	# Pedestrians on the road (crossing at a zebra).
	for npc in get_tree().get_nodes_in_group("npc"):
		if npc.global_position.y < 0.1 and _ahead(origin, forward, npc.global_position, look):
			return true
	return false


static func _ahead(origin: Vector3, forward: Vector3, point: Vector3, distance: float) -> bool:
	var offset := point - origin
	offset.y = 0.0
	var along := offset.dot(forward)
	if along < 0.5 or along > distance:
		return false
	var lateral := (offset - forward * along).length()
	return lateral < 1.9
