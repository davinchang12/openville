extends CharacterBody3D
const VehicleLights := preload("res://core/vehicle_lights.gd")
## Arcade vehicle driven by values from its JSON definition:
## max_speed (m/s), acceleration, braking, steering. Models face -Z.

const GRAVITY := 20.0
## Boats need at least this much water (m below sea level) under the bow.
const SHALLOW := 0.6

var vehicle_id := ""
var def: Dictionary = {}
var key := ""
var driver: Node = null
var speed := 0.0
var _engine: AudioStreamPlayer3D
## The visual model leans with the ground (pitch and roll); the body stays upright so
## driving and collisions behave the same on any slope.
var _model: Node3D
## Boats ("water": true) float at sea level and stop where the water gets shallow.
var water := false
## Litres in the tank; vehicles with "fuel_capacity" burn "fuel_per_km" as they drive
## (scaled for the game: a tank lasts tens of kilometres) and won't pull when empty.
var fuel := 0.0
var fuel_capacity := 0.0
var _bob_time := 0.0
var lights: Node3D


func setup(p_vehicle_id: String, p_def: Dictionary, p_key: String) -> void:
	vehicle_id = p_vehicle_id
	def = p_def
	key = p_key
	add_to_group("vehicle")
	add_to_group("interactable")
	collision_layer = 4
	collision_mask = 1 | 4
	floor_snap_length = 0.3
	water = bool(def.get("water", false))
	fuel_capacity = float(def.get("fuel_capacity", 0.0))
	fuel = fuel_capacity
	if water:
		floor_snap_length = 0.0
	var model := Content.build_model(def.get("model", {}))
	add_child(model)
	_model = model
	if not water:
		lights = VehicleLights.new()
		lights.setup(model, def)
		model.add_child(lights)
	var bounds: AABB = model.get_meta("aabb")
	var shape := BoxShape3D.new()
	shape.size = bounds.size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = bounds.get_center()
	add_child(collider)
	if def.has("engine_sound"):
		_engine = Audio.loop_player(String(def["engine_sound"]), -4.0)
		add_child(_engine)


func honk() -> void:
	if def.has("horn_sound"):
		Audio.play_at(String(def["horn_sound"]), global_position, 2.0)


func _update_engine_sound(max_speed: float) -> void:
	if _engine == null:
		return
	var running := driver != null or absf(speed) > 0.3
	if running and not _engine.playing:
		_engine.play()
	elif not running and _engine.playing:
		_engine.stop()
	var load_factor := absf(speed) / maxf(1.0, max_speed)
	_engine.pitch_scale = float(def.get("engine_pitch", 1.0)) * (0.75 + load_factor * 1.1)
	_engine.volume_db = -8.0 + load_factor * 6.0


## Boats: hold the water line with a gentle bob, and run aground before reaching land.
func _sail(delta: float, forward: Vector3) -> void:
	var world := get_tree().get_first_node_in_group("world_root")
	var gen: RefCounted = world.world_gen if world else null
	if gen == null:
		return
	_bob_time += delta
	if absf(speed) > 0.1:
		var bow: Vector3 = global_position + forward * signf(speed) * 3.2 + forward * speed * delta
		if gen.height(bow.x, bow.z) > gen.sea_level - SHALLOW:
			speed = 0.0  # too shallow ahead: the boat stops short of the shore
	var level: float = gen.sea_level + float(def.get("float_height", 0.0)) + sin(_bob_time * 1.4) * 0.05
	velocity = forward * speed
	velocity.y = (level - global_position.y) * 4.0
	move_and_slide()
	# Nose lifts a little with speed; the hull rocks on the swell.
	_model.rotation.x = -absf(speed) * 0.006 + sin(_bob_time * 1.1) * 0.02
	_model.rotation.z = sin(_bob_time * 0.9) * 0.03


## 1 on a dry road, less in the wet (see Weather.grip()).
func _road_grip() -> float:
	var weather := get_tree().get_first_node_in_group("weather")
	return weather.grip() if weather else 1.0


## Ease the model toward the slope under the vehicle.
func _lean(delta: float) -> void:
	if not is_on_floor():
		return
	var n := global_transform.basis.inverse() * get_floor_normal()
	var pitch := atan2(n.z, n.y)
	var roll := atan2(-n.x, n.y)
	var rate := minf(1.0, 10.0 * delta)
	_model.rotation.x = lerp_angle(_model.rotation.x, pitch, rate)
	_model.rotation.z = lerp_angle(_model.rotation.z, roll, rate)


func display_name() -> String:
	return Content.display_name(def)


func can_interact(_player: Node) -> bool:
	return driver == null


func interact(player: Node) -> void:
	if driver == null:
		player.enter_vehicle(self)


## Below anything in the world (the sea floor is around -30 m): something pushed us
## through the ground. Put the vehicle back on it rather than let it fall forever.
const FELL_OUT_Y := -120.0


func _rescue_if_fallen() -> bool:
	if global_position.y > FELL_OUT_Y:
		return false
	var world := get_tree().get_first_node_in_group("world_root")
	if world == null:
		return false
	global_position = world.surface_at(global_position.x, global_position.z) + Vector3.UP
	velocity = Vector3.ZERO
	speed = 0.0
	return true


func _physics_process(delta: float) -> void:
	if _rescue_if_fallen():
		return
	var max_speed := float(def.get("max_speed", 15.0))
	var acceleration := float(def.get("acceleration", 6.0))
	var braking := float(def.get("braking", 12.0)) * _road_grip()
	var steering := float(def.get("steering", 2.0))

	var throttle := 0.0
	var turn := 0.0
	if driver:
		throttle = Input.get_axis("move_back", "move_forward")
		turn = Input.get_axis("move_right", "move_left")

	if fuel_capacity > 0.0 and fuel <= 0.0:
		throttle = minf(throttle, 0.0) if speed > 0.5 else 0.0  # out of fuel: brakes still work
	if throttle > 0.0:
		speed = move_toward(speed, max_speed * throttle, acceleration * delta)
	elif throttle < 0.0:
		if speed > 0.5:
			speed = move_toward(speed, 0.0, braking * delta)
		else:
			speed = move_toward(speed, -max_speed * 0.3, acceleration * 0.6 * delta)
	else:
		speed = move_toward(speed, 0.0, acceleration * 0.4 * delta)

	if lights:
		lights.braking = driver != null and ((throttle < 0.0 and speed > 0.5) or (throttle > 0.0 and speed < -0.5))
		lights.reversing = speed < -0.3
		lights.signal_dir = (-1 if turn > 0.0 else 1) if driver != null and absf(turn) > 0.3 and absf(speed) > 1.0 else 0
		lights.beam = driver != null

	# Steering only bites when moving, and flips when reversing (like a real car).
	var grip := clampf(absf(speed) / 4.0, 0.0, 1.0) * _road_grip()
	rotation.y += turn * steering * grip * signf(speed) * delta

	if fuel_capacity > 0.0 and driver:
		fuel = maxf(0.0, fuel - absf(speed) * delta / 1000.0 * float(def.get("fuel_per_km", 2.0)) * (0.4 + 0.6 * absf(throttle)))
	_update_engine_sound(max_speed)
	var forward := -global_transform.basis.z
	if water:
		_sail(delta, forward)
		return
	velocity.x = forward.x * speed
	velocity.z = forward.z * speed
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= GRAVITY * delta

	_lean(delta)
	if driver == null and is_zero_approx(speed) and is_on_floor():
		return  # Parked: skip physics work entirely.
	move_and_slide()
	if is_on_wall():
		speed *= 0.6
