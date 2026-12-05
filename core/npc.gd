extends Node3D
## A pedestrian that walks laps around a block's sidewalk. No physics body: it just moves
## along waypoints, which keeps dozens of them almost free to simulate.

const SLEEP_DISTANCE := 90.0  # Beyond this, NPCs pause and hide (a cheap level of detail).

var waypoints: Array[Vector3] = []
var speed := 1.4
var direction := 1

var _index := 0
var _check_timer := 0.0


func setup(p_waypoints: Array[Vector3], start_index: int, p_speed: float, color_name: String, p_direction: int) -> void:
	add_to_group("npc")
	waypoints = p_waypoints
	_index = start_index
	speed = p_speed
	direction = p_direction
	position = waypoints[start_index]
	add_child(Content.build_model({"parts": [
		{"type": "box", "size": [0.22, 0.8, 0.28], "color": "dark", "offset": [0, 0.4, 0]},
		{"type": "box", "size": [0.46, 0.6, 0.28], "color": color_name, "offset": [0, 1.1, 0]},
		{"type": "sphere", "size": [0.3, 0.34, 0.3], "color": "skin", "offset": [0, 1.6, 0]},
	]}))
	_index = wrapi(_index + direction, 0, waypoints.size())


func _process(delta: float) -> void:
	_check_timer -= delta
	if _check_timer <= 0.0:
		_check_timer = 0.5
		var camera := get_viewport().get_camera_3d()
		visible = camera == null or camera.global_position.distance_to(global_position) < SLEEP_DISTANCE
	if not visible:
		return
	var target := waypoints[_index]
	var to_target := target - position
	to_target.y = 0.0
	var step := speed * delta
	if to_target.length() <= step:
		position = Vector3(target.x, position.y, target.z)
		_index = wrapi(_index + direction, 0, waypoints.size())
	else:
		position += to_target.normalized() * step
		rotation.y = atan2(-to_target.x, -to_target.z)
