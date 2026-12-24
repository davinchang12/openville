extends Node3D
## Third-person camera that follows a target (the player or the vehicle being driven).

const MOUSE_SENSITIVITY := 0.0035

var target: Node3D
var far_distance := 350.0:
	set(value):
		far_distance = value
		if _camera:
			_camera.far = value
var yaw := 0.0
var pitch := -0.35
## The camera stays above this height (the world sets it just over the sea's surface, so
## looking up at a swimmer doesn't put the camera under water).
var min_height := -INF

var _spring: SpringArm3D
var _camera: Camera3D
var _mouse_idle := 10.0


func _ready() -> void:
	add_to_group("camera_rig")
	_spring = SpringArm3D.new()
	_spring.collision_mask = 1  # Only buildings/ground push the camera in, not people or cars.
	_spring.margin = 0.2
	_spring.spring_length = 5.0
	add_child(_spring)
	_camera = Camera3D.new()
	_camera.fov = 70.0
	_camera.far = far_distance
	_spring.add_child(_camera)
	_camera.make_current()


func snap_to_target() -> void:
	if target:
		global_position = target.global_position + Vector3.UP * 1.5


## Turns the camera (radians), e.g. from a touch drag.
func look(delta: Vector2) -> void:
	yaw -= delta.x
	pitch = clampf(pitch - delta.y, -1.2, 0.35)
	_mouse_idle = 0.0


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.screen_relative.x * MOUSE_SENSITIVITY
		pitch = clampf(pitch - event.screen_relative.y * MOUSE_SENSITIVITY, -1.2, 0.35)
		_mouse_idle = 0.0
	elif event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("release_mouse"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## A jolt (a crash): 0..1, fades out in about half a second.
func shake(strength: float) -> void:
	_shake = maxf(_shake, strength)


var _shake := 0.0


func _process(delta: float) -> void:
	if target == null:
		return
	if _camera:
		_shake = maxf(0.0, _shake - delta * 2.0)
		_camera.h_offset = randf_range(-1.0, 1.0) * _shake * 0.25
		_camera.v_offset = randf_range(-1.0, 1.0) * _shake * 0.25
	_mouse_idle += delta
	var driving := target.is_in_group("vehicle")
	var focus_point := target.global_position + Vector3.UP * (1.8 if driving else 1.5)
	global_position = global_position.lerp(focus_point, minf(1.0, 14.0 * delta))
	# While driving, swing back behind the vehicle when the mouse is left alone.
	if driving and _mouse_idle > 1.0:
		yaw = lerp_angle(yaw, target.global_rotation.y, 3.0 * delta)
	rotation = Vector3(0, yaw, 0)
	# Looking up swings the camera down behind the target: only as far as min_height.
	var lowest := asin(clampf((global_position.y - min_height) / maxf(_spring.spring_length, 0.1), -1.0, 1.0))
	_spring.rotation.x = minf(pitch, lowest)
	_spring.spring_length = lerpf(_spring.spring_length, float(target.def.get("camera", 7.5)) if driving else 5.0, 4.0 * delta)
