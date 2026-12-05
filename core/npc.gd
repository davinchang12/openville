extends Node3D
## A pedestrian that walks laps around a block's sidewalk. No physics body: it just moves
## along waypoints, which keeps dozens of them almost free to simulate.

const Humanoid := preload("res://core/humanoid.gd")

const SLEEP_DISTANCE := 90.0  # Beyond this, NPCs pause and hide (a cheap level of detail).

var waypoints: Array[Vector3] = []
var speed := 1.4
var direction := 1

var _index := 0
var _check_timer := 0.0
var _body: Node3D


func setup(p_waypoints: Array[Vector3], start_index: int, p_speed: float, color_name: String, p_direction: int, skin := "skin", hijab := false) -> void:
	add_to_group("npc")
	waypoints = p_waypoints
	_index = start_index
	speed = p_speed
	direction = p_direction
	position = waypoints[start_index]
	_body = Humanoid.new()
	_body.configure(color_name, "denim" if hash(color_name + skin) % 2 == 0 else "dark", skin, hijab)
	add_child(_body)
	_index = wrapi(_index + direction, 0, waypoints.size())


func _process(delta: float) -> void:
	_check_timer -= delta
	if _check_timer <= 0.0:
		_check_timer = 0.5
		var camera := get_viewport().get_camera_3d()
		visible = camera == null or camera.global_position.distance_to(global_position) < SLEEP_DISTANCE
	if not visible:
		return
	_body.animate(speed, delta)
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
