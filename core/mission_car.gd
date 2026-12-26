extends "res://core/traffic_car.gd"
## A car with somewhere to be: one you follow, race or keep away from. It drives as traffic
## does (lanes, lights, whoever is in its way), only it knows where it is going and stops
## when it is there. Nobody takes it: its doors stay shut.

## At the place it was driving to.
signal arrived

## Slower than this (m/s) and further than this (m) from where it is going, it is waiting.
const NEAR_ENOUGH := 14.0
const SPOT_EVERY := 0.4

var there := false
## Where it is going: a place, or someone (they are followed as they move).
var destination := Vector3.INF
var after: Node3D
var pace := 9.0
var _spot := 0.0


## Puts one on the road: on the lane nearest `at`, headed for nowhere yet (it waits).
static func on_the_road(world: Node, id: String, at: Vector3, p_pace: float, tint := "") -> Node3D:
	var car: Node3D = (load("res://core/mission_car.gd") as GDScript).new()
	var def: Dictionary = Content.vehicles[id].duplicate()
	if tint != "":
		def["paints"] = [tint]
	var lane: int = world.lanes.nearest_lane(at)
	var along := clampf(world.lanes.along(lane, at), 1.0, maxf(world.lanes.lengths[lane] - 8.0, 1.0))
	var spot: Vector3 = world.lanes.point_at(lane, along)
	var whose: Node = world.highway if world.highway and world.lanes.kinds[lane] == Lanes.ROAD else world.traffic
	car.setup(whose, id, def, lane, world.lanes.next_point(lane, spot), spot, p_pace)
	# (Not one of the cars the streets ask for, nor one to be got into.)
	car.remove_from_group(whose.CARS)
	car.remove_from_group("interactable")
	car.pace = p_pace
	car.cruise = 0.0
	car.speed = 0.0
	world.add_child(car)
	return car


func drive_to(where: Vector3, p_pace := -1.0) -> void:
	destination = where
	after = null
	_go(p_pace)


func drive_after(who: Node3D, p_pace := -1.0) -> void:
	after = who
	_go(p_pace)


func _go(p_pace: float) -> void:
	if p_pace > 0.0:
		pace = p_pace
	there = false
	cruise = pace


func wait_here() -> void:
	destination = Vector3.INF
	after = null
	cruise = 0.0


func can_interact(_player: Node) -> bool:
	return false


func _heading_for() -> Vector3:
	if is_instance_valid(after):
		var car: Node3D = after.get("vehicle")
		return car.global_position if car else after.global_position
	return destination


func _drive(delta: float) -> void:
	mind.holds = cruise <= 0.0  # (it waits where it is, and for nobody)
	_look_at_the_way(delta)
	_spot -= delta
	if _spot <= 0.0:
		_spot = SPOT_EVERY
		_see_if_there()
	super(delta)


## There where the lanes lead no nearer, or beside the place already.
func _see_if_there() -> void:
	var where := _heading_for()
	if where == Vector3.INF or there or after:
		return
	if _there or Vector2(where.x - global_position.x, where.z - global_position.z).length() < NEAR_ENOUGH * 0.5:
		there = true
		cruise = 0.0
		arrived.emit()


## Through a gate the traffic on the other side takes it over, but it is still nobody's
## count and keeps its own pace.
func _now_on(lane: int) -> void:
	super(lane)
	if is_in_group(traffic.CARS):
		remove_from_group(traffic.CARS)
	cruise = 0.0 if there or (destination == Vector3.INF and after == null) else pace


func _chasing() -> bool:
	return false


## Whatever goes on around it, its driver has somewhere to be.
func _frighten(_where: Vector3) -> void:
	pass


func _hits_back() -> bool:
	return false


func _presses_on() -> bool:
	return true


## In a hurry it takes its corners as a patrol car does.
func _turn_speed() -> float:
	return CHASE_TURN_SPEED if pace > 12.0 else TURN_SPEED
