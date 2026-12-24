extends Node
## A game kept before the city was as it is now: whatever stood where there is a house today
## is put on the street beside it, once, when that game is loaded, and whatever is under the
## land outside (a village may be somewhere else now) on top of it. The city's shape has a
## number (SHAPE); a save says which it was kept in.

const CityPlan := preload("res://core/city_plan.gd")

const SHAPE := 2
## Nothing else within this far of where something is put down (m).
const ROOM := 6.0

var _world: Node


func setup(world: Node) -> void:
	_world = world


func save() -> Dictionary:
	return {"shape": SHAPE} if _world.city.has_method("settle") else {}


func restore(data: Dictionary) -> void:
	if int(data.get("shape", 1)) == SHAPE or not _world.city.has_method("settle"):
		return
	var plan: CityPlan = _world.city.plan
	var player: Node3D = _world.player
	if _misplaced(player.global_position):
		var on := plan.pavement(Vector2(player.global_position.x, player.global_position.z))
		player.global_position = Vector3(on.x, CityPlan.CURB_HEIGHT + 0.05, on.y)
	_out_of_the_ground(player)
	for thing: Node3D in _world.dynamic_root.get_children():
		var key := String(thing.get("key"))
		if thing.is_in_group("vehicle"):
			if not thing.water and not thing.sunk and _misplaced(thing.global_position):
				_to_the_kerb(thing)
		elif key.begins_with("dyn:") and _misplaced(thing.global_position):
			var on := plan.pavement(Vector2(thing.global_position.x, thing.global_position.z))
			thing.global_position = Vector3(on.x, CityPlan.CURB_HEIGHT, on.y)
		if key.begins_with("dyn:") or (thing.is_in_group("vehicle") and not thing.water and not thing.sunk):
			_out_of_the_ground(thing)


func _out_of_the_ground(thing: Node3D) -> void:
	var at := thing.global_position
	if not _world.world_gen.in_city(at.x, at.z):
		thing.global_position.y = maxf(at.y, _world.world_gen.height(at.x, at.z) + 0.05)


## In the city, and in a house that is not yours, in the ground or in the air.
func _misplaced(at: Vector3) -> bool:
	if not _world.world_gen.in_city(at.x, at.z):
		return false
	if _world.home and _world.home.holds(at):
		return false
	return _world.city.lots.inside_building(at) or absf(at.y - _world.city.plan.ground_height(at)) > 1.5


func _to_the_kerb(vehicle: Node3D) -> void:
	var lanes: RefCounted = _world.lanes
	var lane: int = lanes.nearest_lane(vehicle.global_position)
	var along: float = clampf(lanes.along(lane, vehicle.global_position), 4.0, lanes.lengths[lane] - 4.0)
	var line: PackedVector3Array = lanes.lines[lane]
	var way := (line[line.size() - 1] - line[0]).normalized()
	var out: Vector3 = Vector3(-way.z, 0, way.x) * _world._driving_side() * 0.8
	var spot := Vector3.ZERO
	for n in 12:
		spot = lanes.point_at(lane, fposmod(along + n * ROOM, lanes.lengths[lane])) + out
		if not _taken(spot, vehicle):
			break
	vehicle.global_position = spot + Vector3.UP * 0.05
	vehicle.rotation.y = atan2(-way.x, -way.z)


func _taken(spot: Vector3, by: Node3D) -> bool:
	return get_tree().get_nodes_in_group("vehicle").any(func(one: Node3D) -> bool: return one != by and one.global_position.distance_to(spot) < ROOM)
