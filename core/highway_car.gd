extends "res://core/traffic_car.gd"
## A car on the roads between towns. It drives like a city car (brakes for whatever is
## ahead, honks at the player, can be taken with E) on the lanes of those roads, with its
## own traffic picking a road at every town (core/highway_traffic.gd), and keeps to the
## road surface as it climbs and dips.


func _init() -> void:
	_among = &"highway_traffic"


## No traffic lights out on the highway.
func _red_light_ahead(_distance_to_stop_line: float) -> bool:
	return false


func _physics_process(delta: float) -> void:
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
