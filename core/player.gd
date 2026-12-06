extends CharacterBody3D
## The player: walks relative to the camera, runs (costs energy), jumps, uses the nearest
## interactable (which glows softly; there are no on-screen prompts), rides vehicles and
## carries one thing at a time in their hands.

const WALK_SPEED := 4.0
const RUN_SPEED := 8.0
const JUMP_VELOCITY := 6.5
const GRAVITY := 20.0
const INTERACT_RANGE := 2.6
const RUN_ENERGY_PER_SECOND := 4.0
const Humanoid := preload("res://core/humanoid.gd")

var camera_rig: Node3D
var vehicle: Node3D = null
var focus: Node3D = null

var _model: Node3D
var _collider: CollisionShape3D
var _held: Node3D
var _highlighted: Node3D
var _step_timer := 0.0
static var _glow: StandardMaterial3D


func _ready() -> void:
	add_to_group("player")
	collision_layer = 2
	collision_mask = 1 | 4 | 8
	floor_snap_length = 0.3

	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	_collider = CollisionShape3D.new()
	_collider.shape = capsule
	_collider.position.y = 0.9
	add_child(_collider)

	_model = Humanoid.new()
	_model.configure("blue", "denim", "skin_tan")
	GameState.health_changed.connect(func(amount: float) -> void:
		if amount < 0.0:
			_calm = 0.0)
	add_child(_model)
	GameState.changed.connect(func() -> void:
		var want := GameState.outfit if GameState.outfit != "" else "blue"
		if _model.shirt != want:
			_model.set_shirt(want))
	GameState.changed.connect(_refresh_held)


func _physics_process(delta: float) -> void:
	_tick_fists(delta)
	if vehicle:
		# Sit on the vehicle's seat (or ride hidden inside a car).
		var seat := Content.vec3(vehicle.def.get("seat", [0, 0, 0]))
		global_position = vehicle.global_transform * seat
		_model.rotation.y = vehicle.global_rotation.y
		focus = null
		return

	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var yaw: float = camera_rig.yaw if camera_rig else 0.0
	var direction := Vector3(input.x, 0, input.y).rotated(Vector3.UP, yaw)
	var moving := direction.length() > 0.1
	var running := moving and Input.is_action_pressed("run") and GameState.energy > 0.0 and GameState.carrying == ""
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
	var ground_speed := Vector2(velocity.x, velocity.z).length()
	_model.animate(ground_speed, delta)
	_footsteps(ground_speed, delta)
	update_focus()


func _footsteps(ground_speed: float, delta: float) -> void:
	if ground_speed < 0.5 or not is_on_floor():
		_step_timer = 0.0
		return
	_step_timer -= delta
	if _step_timer <= 0.0:
		_step_timer = 0.3 if ground_speed > WALK_SPEED + 0.5 else 0.48
		Audio.play_at("sounds/footstep_%d.wav" % randi_range(1, 3), global_position, -10.0, randf_range(0.9, 1.1))


## Finds the closest usable thing within reach and makes it glow softly.
func update_focus() -> void:
	var best: Node3D = null
	var best_distance := INTERACT_RANGE
	for node in get_tree().get_nodes_in_group("interactable"):
		if node.is_queued_for_deletion():
			continue
		var offset: Vector3 = node.global_position - global_position
		if absf(offset.y) > 3.0:
			continue  # on another floor (or fallen out of the world)
		offset.y = 0.0
		var distance := offset.length()
		if distance < best_distance and node.can_interact(self):
			best = node
			best_distance = distance
	focus = best
	_set_highlight(best)


func _set_highlight(node: Node3D) -> void:
	if node == _highlighted:
		return
	if is_instance_valid(_highlighted):
		_apply_overlay(_highlighted, null)
	_highlighted = node
	if node:
		if _glow == null:
			_glow = StandardMaterial3D.new()
			_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			_glow.albedo_color = Color(1.0, 0.92, 0.7, 0.16)
		_apply_overlay(node, _glow)


static func _apply_overlay(node: Node, material: Material) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			child.material_overlay = material
		_apply_overlay(child, material)


## Shows whatever the player carries in their hands.
func _refresh_held() -> void:
	var item_id := GameState.carrying
	if _held and String(_held.get_meta("item_id", "")) == item_id:
		return
	if _held:
		_held.queue_free()
		_held = null
	_model.carrying = item_id != ""
	if item_id == "":
		return
	_held = Content.build_model(Content.items.get(item_id, {}).get("model", {}))
	_held.set_meta("item_id", item_id)
	var bounds: AABB = _held.get_meta("aabb")
	_held.position = Vector3(0, 1.05 - bounds.get_center().y, -0.38)
	_model.add_child(_held)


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
	elif event.is_action_pressed("cycle"):
		if vehicle and vehicle.has_method("honk"):
			vehicle.honk()
		elif focus and focus.has_method("cycle"):
			focus.cycle()
	elif event.is_action_pressed("drop"):
		drop_carried()
	elif event.is_action_pressed("attack"):
		punch()


# --- Fists ------------------------------------------------------------------------------

const PUNCH_REACH := 1.7
const PUNCH_CONE := 0.5  # cos(60°): anyone within ±60° of where the player faces.
const PUNCH_DAMAGE := 34.0
const PUNCH_COOLDOWN := 0.45
const HEALTH_REGEN := 2.0  # per second, after a few calm seconds
var _punch_cool := 0.0
var _calm := 0.0


## Throws a punch; returns whoever it landed on (or null).
func punch() -> Node3D:
	if vehicle or _punch_cool > 0.0:
		return null
	_punch_cool = PUNCH_COOLDOWN
	_model.punch()
	var forward := Vector3(0, 0, -1).rotated(Vector3.UP, facing())
	var target: Node3D = null
	var best := PUNCH_REACH
	for npc in get_tree().get_nodes_in_group("npc"):
		var to: Vector3 = npc.global_position - global_position
		to.y = 0.0
		var distance := to.length()
		if distance < best and distance > 0.01 and forward.dot(to / distance) > PUNCH_CONE and npc.visible and npc.has_method("take_hit"):
			best = distance
			target = npc
	if target:
		target.take_hit(PUNCH_DAMAGE, self)
		GameState.report_crime("assault_cop" if target.is_in_group("police") else "assault", global_position, self)
	return target


func _tick_fists(delta: float) -> void:
	_punch_cool -= delta
	_calm += delta
	if GameState.health < GameState.MAX_HEALTH and _calm > 5.0:
		GameState.heal(HEALTH_REGEN * delta)


# --- Vehicles ---------------------------------------------------------------------------

func enter_vehicle(v: Node3D) -> void:
	vehicle = v
	v.driver = self
	visible = bool(v.def.get("rider_visible", false))
	_model.set_pose("ride")
	_collider.disabled = true
	velocity = Vector3.ZERO
	if camera_rig:
		camera_rig.target = v


func exit_vehicle() -> void:
	if vehicle == null:
		return
	var v := vehicle
	var step_off: Vector3 = v.global_position + v.global_transform.basis.x * 1.6 + Vector3.UP * 0.2
	if v.get("water"):
		# Off a boat only where there is something to stand on: a pier or the shore.
		step_off = _landing_near(v)
		if step_off == Vector3.INF:
			GameState.notify(Content.t("boat_no_landing"))
			return
	v.driver = null
	vehicle = null
	# Step off on the right-hand side of the vehicle.
	global_position = step_off
	set_facing(v.rotation.y)
	_model.set_pose("stand")
	visible = true
	_collider.disabled = false
	if camera_rig:
		camera_rig.target = self


## Somewhere dry within a few meters of a boat (pier deck or shore), or INF.
func _landing_near(v: Node3D) -> Vector3:
	var world := get_tree().get_first_node_in_group("world_root")
	var sea: float = world.world_gen.sea_level if world and world.world_gen else 0.0
	var space := get_world_3d().direct_space_state
	var right: Vector3 = v.global_transform.basis.x
	var ahead: Vector3 = -v.global_transform.basis.z
	for offset in [right * 2.2, -right * 2.2, right * 3.5, -right * 3.5, ahead * 4.0, -ahead * 4.0, right * 5.0, -right * 5.0]:
		var p: Vector3 = v.global_position + offset
		var query := PhysicsRayQueryParameters3D.create(p + Vector3(0, 4, 0), p - Vector3(0, 6, 0))
		query.exclude = [v.get_rid()]
		var hit := space.intersect_ray(query)
		if not hit.is_empty() and hit["position"].y > sea + 0.15:
			return hit["position"] + Vector3.UP * 0.2
	return Vector3.INF


# --- Carrying ---------------------------------------------------------------------------

## Puts down whatever is in the player's hands, just in front of them.
func drop_carried() -> void:
	if vehicle or GameState.carrying == "":
		return
	var job := GameState.carrying_job
	var item_id := GameState.put_down()
	var forward := Vector3(0, 0, -1).rotated(Vector3.UP, facing())
	var pos := global_position + forward * 0.9
	pos.y = global_position.y
	var world := get_tree().get_first_node_in_group("world_root")
	var dropped: Node3D = world.spawn_dropped_item(item_id, pos, facing())
	if job and dropped:
		dropped.set_meta("job_parcel", true)
		world.jobs.track_parcel(dropped)
