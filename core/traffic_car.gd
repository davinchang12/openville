extends AnimatableBody3D
## One car in city traffic. It follows waypoints planned by core/traffic.gd, eases its speed
## toward a target (slower in turns, zero when something is in the way) and can be taken over.

const Humanoid := preload("res://core/humanoid.gd")

var traffic: Node
var vehicle_id := ""
var def: Dictionary = {}
var cruise := 9.0
var speed := 0.0

var _previous: Vector2i
var _current: Vector2i  # the intersection we are driving toward
var _waypoints: Array[Vector3] = []
var _turning: Array[bool] = []
var _stuck := 0.0
var _impatient := 0.0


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
	position = pos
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
	var taken: Node3D = world.spawn_taken_vehicle(vehicle_id, global_position, rotation.y)
	queue_free()
	remove_from_group("traffic")
	remove_from_group("interactable")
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
	if _blocked():
		target_speed = 0.0
	if target_speed == 0.0 and speed < 0.3:
		_stuck += delta
		if _stuck > 4.0:
			_impatient = 2.0  # Two cars waiting for each other: one goes.
			_stuck = 0.0
	else:
		_stuck = 0.0
	_impatient = maxf(0.0, _impatient - delta)

	var rate := 10.0 if target_speed < speed else 3.5
	speed = move_toward(speed, target_speed, rate * delta)
	var step := minf(speed * delta, to_target.length())
	var dir := to_target.normalized()
	global_position += dir * step
	var heading := atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, heading, minf(1.0, 8.0 * delta))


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
	return false


static func _ahead(origin: Vector3, forward: Vector3, point: Vector3, distance: float) -> bool:
	var offset := point - origin
	offset.y = 0.0
	var along := offset.dot(forward)
	if along < 0.5 or along > distance:
		return false
	var lateral := (offset - forward * along).length()
	return lateral < 1.9
