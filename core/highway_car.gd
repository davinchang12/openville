extends "res://core/traffic_car.gd"
## A car on the roads between towns. It drives like a city car (brakes for whatever is
## ahead, honks at the player, can be taken with E) but follows the RoadNetwork's lanes,
## picks a road at every town, and keeps to the road surface as it climbs and dips.

var _edge := -1
var _forward := true
var _next_index := 0


## Call before adding the car to the tree. index: the lane point to drive toward first.
func setup_route(highway: Node, vehicle: String, vehicle_def: Dictionary, edge: int, forward: bool, index: int, pos: Vector3, p_cruise: float) -> void:
	_edge = edge
	_forward = forward
	_next_index = index
	setup(highway, vehicle, vehicle_def, Vector2i.ZERO, Vector2i.ZERO, pos, p_cruise)
	remove_from_group("traffic")
	add_to_group("highway_traffic")
	_among = &"highway_traffic"


func _start(_from: Vector2i, _to: Vector2i, pos: Vector3) -> void:
	var lane: PackedVector3Array = traffic.lane_points(_edge, _forward)
	look_at_direction(lane[_next_index] - pos)
	_plan_next()


## Queue the next stretch of lane; at the end of a road, turn onto another one.
func _plan_next() -> void:
	var lane: PackedVector3Array = traffic.lane_points(_edge, _forward)
	if _next_index >= lane.size():
		var next: Dictionary = traffic.next_road(_edge, _forward, global_position)
		if next.is_empty():
			traffic.retire(self)
			return
		_edge = next["edge"]
		_forward = next["forward"]
		_next_index = 1
		lane = traffic.lane_points(_edge, _forward)
		# Ease through the junction.
		_push(lane[0], true)
	var stop := mini(_next_index + 6, lane.size())
	for k in range(_next_index, stop):
		_push(lane[k], false)
	_next_index = stop


## No traffic lights out on the highway.
func _red_light_ahead(_distance_to_stop_line: float) -> bool:
	return false


func _physics_process(delta: float) -> void:
	if _waypoints.is_empty():
		_plan_next()
		if _waypoints.is_empty():
			return
	super._physics_process(delta)
	# Follow the road up and down, nose tilted with the slope.
	var forward := -global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var p := global_position
	var ahead: float = traffic.ground(p.x + forward.x * 1.8, p.z + forward.z * 1.8)
	var behind: float = traffic.ground(p.x - forward.x * 1.8, p.z - forward.z * 1.8)
	global_position.y = (ahead + behind) * 0.5
	rotation.x = atan2(ahead - behind, 3.6)
