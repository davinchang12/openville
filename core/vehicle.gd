extends CharacterBody3D
## Arcade vehicle driven by values from its JSON definition:
## max_speed (m/s), acceleration, braking, steering. Models face -Z.

const GRAVITY := 20.0

var vehicle_id := ""
var def: Dictionary = {}
var key := ""
var driver: Node = null
var speed := 0.0


func setup(p_vehicle_id: String, p_def: Dictionary, p_key: String) -> void:
	vehicle_id = p_vehicle_id
	def = p_def
	key = p_key
	add_to_group("vehicle")
	add_to_group("interactable")
	collision_layer = 4
	collision_mask = 1 | 4
	floor_snap_length = 0.3
	var model := Content.build_model(def.get("model", {}))
	add_child(model)
	var bounds: AABB = model.get_meta("aabb")
	var shape := BoxShape3D.new()
	shape.size = bounds.size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = bounds.get_center()
	add_child(collider)


func display_name() -> String:
	return Content.display_name(def)


func get_prompt(_player: Node) -> String:
	if driver:
		return ""
	return "[E] " + Content.t("ride", [display_name()])


func interact(player: Node) -> void:
	if driver == null:
		player.enter_vehicle(self)


func _physics_process(delta: float) -> void:
	var max_speed := float(def.get("max_speed", 15.0))
	var acceleration := float(def.get("acceleration", 6.0))
	var braking := float(def.get("braking", 12.0))
	var steering := float(def.get("steering", 2.0))

	var throttle := 0.0
	var turn := 0.0
	if driver:
		throttle = Input.get_axis("move_back", "move_forward")
		turn = Input.get_axis("move_right", "move_left")

	if throttle > 0.0:
		speed = move_toward(speed, max_speed * throttle, acceleration * delta)
	elif throttle < 0.0:
		if speed > 0.5:
			speed = move_toward(speed, 0.0, braking * delta)
		else:
			speed = move_toward(speed, -max_speed * 0.3, acceleration * 0.6 * delta)
	else:
		speed = move_toward(speed, 0.0, acceleration * 0.4 * delta)

	# Steering only bites when moving, and flips when reversing (like a real car).
	var grip := clampf(absf(speed) / 4.0, 0.0, 1.0)
	rotation.y += turn * steering * grip * signf(speed) * delta

	var forward := -global_transform.basis.z
	velocity.x = forward.x * speed
	velocity.z = forward.z * speed
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= GRAVITY * delta

	if driver == null and is_zero_approx(speed) and is_on_floor():
		return  # Parked: skip physics work entirely.
	move_and_slide()
	if is_on_wall():
		speed *= 0.6
