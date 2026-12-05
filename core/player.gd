extends CharacterBody3D
## The player: walks relative to the camera, runs (costs energy), jumps, interacts with
## the nearest interactable, rides vehicles and uses inventory items.

const WALK_SPEED := 4.0
const RUN_SPEED := 8.0
const JUMP_VELOCITY := 6.5
const GRAVITY := 20.0
const INTERACT_RANGE := 2.6
const RUN_ENERGY_PER_SECOND := 4.0

var camera_rig: Node3D
var vehicle: Node3D = null
var focus: Node3D = null

var _model: Node3D
var _collider: CollisionShape3D


func _ready() -> void:
	add_to_group("player")
	collision_layer = 2
	collision_mask = 1 | 4
	floor_snap_length = 0.3

	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	_collider = CollisionShape3D.new()
	_collider.shape = capsule
	_collider.position.y = 0.9
	add_child(_collider)

	_model = Content.build_model({"parts": [
		{"type": "box", "size": [0.22, 0.8, 0.3], "color": "dark", "offset": [0, 0.4, 0]},
		{"type": "box", "size": [0.5, 0.65, 0.3], "color": "blue", "offset": [0, 1.15, 0]},
		{"type": "sphere", "size": [0.32, 0.36, 0.32], "color": "skin", "offset": [0, 1.65, 0]},
		{"type": "box", "size": [0.3, 0.08, 0.12], "color": "dark", "offset": [0, 1.78, -0.12]},
	]})
	add_child(_model)


func _physics_process(delta: float) -> void:
	if vehicle:
		global_position = vehicle.global_position
		focus = null
		return

	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var yaw: float = camera_rig.yaw if camera_rig else 0.0
	var direction := Vector3(input.x, 0, input.y).rotated(Vector3.UP, yaw)
	var moving := direction.length() > 0.1
	var running := moving and Input.is_action_pressed("run") and GameState.energy > 0.0
	var move_speed := RUN_SPEED if running else WALK_SPEED
	if running:
		GameState.drain_energy(RUN_ENERGY_PER_SECOND * delta)

	velocity.x = direction.x * move_speed
	velocity.z = direction.z * move_speed
	if is_on_floor():
		if Input.is_action_just_pressed("jump"):
			velocity.y = JUMP_VELOCITY
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()

	if moving:
		var target_angle := atan2(-direction.x, -direction.z)
		_model.rotation.y = lerp_angle(_model.rotation.y, target_angle, 12.0 * delta)
	update_focus()


## Finds the closest interactable within reach.
func update_focus() -> void:
	var best: Node3D = null
	var best_distance := INTERACT_RANGE
	for node in get_tree().get_nodes_in_group("interactable"):
		if node.is_queued_for_deletion():
			continue
		var offset: Vector3 = node.global_position - global_position
		offset.y = 0.0
		var distance := offset.length()
		if distance < best_distance and node.get_prompt(self) != "":
			best = node
			best_distance = distance
	focus = best


func facing() -> float:
	return _model.rotation.y


func set_facing(angle: float) -> void:
	_model.rotation.y = angle


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact"):
		if vehicle:
			exit_vehicle()
		elif focus:
			focus.interact(self)
	elif event.is_action_pressed("cycle") and focus and focus.has_method("cycle"):
		focus.cycle()
	elif event.is_action_pressed("use"):
		use_selected()
	elif event.is_action_pressed("drop"):
		drop_selected()
	else:
		for i in GameState.INVENTORY_SIZE:
			if event.is_action_pressed("slot_%d" % (i + 1)):
				GameState.select_slot(i)


# --- Vehicles ---------------------------------------------------------------------------

func enter_vehicle(v: Node3D) -> void:
	vehicle = v
	v.driver = self
	visible = false
	_collider.disabled = true
	velocity = Vector3.ZERO
	if camera_rig:
		camera_rig.target = v


func exit_vehicle() -> void:
	if vehicle == null:
		return
	var v := vehicle
	v.driver = null
	vehicle = null
	# Step off on the right-hand side of the vehicle.
	global_position = v.global_position + v.global_transform.basis.x * 1.6 + Vector3.UP * 0.2
	set_facing(v.rotation.y)
	visible = true
	_collider.disabled = false
	if camera_rig:
		camera_rig.target = self


# --- Inventory --------------------------------------------------------------------------

func use_selected() -> void:
	var slot := GameState.selected_slot
	if slot >= GameState.inventory.size():
		GameState.notify(Content.t("nothing_selected"))
		return
	var def: Dictionary = Content.items.get(GameState.inventory[slot], {})
	if "edible" in def.get("tags", []):
		var amount := float(def.get("effects", {}).get("energy", 0))
		GameState.remove_slot(slot)
		GameState.restore_energy(amount)
		GameState.notify(Content.t("ate", [Content.display_name(def), int(amount)]))
	else:
		GameState.notify(Content.t("cannot_use", [Content.display_name(def)]))


func drop_selected() -> void:
	if vehicle:
		return
	var slot := GameState.selected_slot
	if slot >= GameState.inventory.size():
		GameState.notify(Content.t("nothing_selected"))
		return
	var item_id := GameState.remove_slot(slot)
	var forward := Vector3(0, 0, -1).rotated(Vector3.UP, facing())
	var pos := global_position + forward * 0.9
	pos.y = 0.0
	get_tree().get_first_node_in_group("world_root").spawn_dropped_item(item_id, pos)
	GameState.notify(Content.t("dropped", [Content.display_name(Content.items.get(item_id, {}))]))
