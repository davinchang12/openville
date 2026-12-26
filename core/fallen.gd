extends RefCounted
## Who lies on the ground, for whoever walks there: nobody steps over them. People have no
## bodies for each other, so they ask for a step round them, as they do for a trunk
## (core/trunks.gd). With nobody down it costs nothing.

## Half of somebody lying, from the middle to the head or the feet, and how near anyone walks
## by (m), and from how far off they begin to go round.
const HALF := 0.8
const ROOM := 0.62
const LOOKS := 2.6
const NEAR := 4.0
## So much further to walk is a way with a wall in it.
const BLOCKED := 20.0

static var _down: Dictionary = {}  # instance id -> who


static func lies(who: Node3D, yes: bool) -> void:
	if yes:
		_down[who.get_instance_id()] = who
	else:
		_down.erase(who.get_instance_id())


## A step along the ground of `who`, turned to lead round whoever lies in its way. `far`: how far
## they are going. (To somebody who lies there, to help: straight to them.)
static func past(who: Node3D, from: Vector3, step: Vector3, far: float) -> Vector3:
	if _down.is_empty():
		return step
	var way := Vector2(step.x, step.z)
	var long := way.length()
	if long < 0.00001:
		return step
	way /= long
	var at := Vector2(from.x, from.z)
	for id: int in _down.keys():
		var one: Variant = _down[id]
		if not is_instance_valid(one):
			_down.erase(id)
			continue
		var lying: Vector3 = one.get_global_position()
		if one == who or not one.visible or absf(lying.y - from.y) > 1.0 or at.distance_squared_to(Vector2(lying.x, lying.z)) > NEAR * NEAR:
			continue
		var axis: Vector3 = one.global_basis.z
		var along := Vector2(axis.x, axis.z).normalized()
		var middle := Vector2(lying.x, lying.z)
		var head := middle + along * HALF
		var feet := middle - along * HALF
		var goal := at + way * minf(far, NEAR + LOOKS)
		if _gap(at, at + way * minf(far, LOOKS), feet, head) >= ROOM or _gap(goal, goal, feet, head) < ROOM:
			continue
		var best := Vector2.INF
		var least := INF
		for end: Vector2 in [head, feet]:
			var out := (end - middle).normalized()
			for side: float in [-1.0, 1.0]:
				var corner := end + (out * 0.75 + along.orthogonal() * side) * ROOM
				var walk := at.distance_to(corner)
				if walk < 0.2 or _gap(at, corner, feet, head) < minf(ROOM * 0.85, _gap(at, at, feet, head) - 0.02):
					continue
				walk += corner.distance_to(goal)
				if walk < least and walk + BLOCKED > least and _walled(who, from, corner):
					walk += BLOCKED
				if walk < least:
					least = walk
					best = corner
		if best != Vector2.INF:
			var turned := (best - at).normalized() * long
			return Vector3(turned.x, step.y, turned.y)
	return step


static func _gap(a: Vector2, b: Vector2, feet: Vector2, head: Vector2) -> float:
	if a.is_equal_approx(b):
		return a.distance_to(Geometry2D.get_closest_point_to_segment(a, feet, head))
	var points := Geometry2D.get_closest_points_between_segments(a, b, feet, head)
	return points[0].distance_to(points[1])


static func _walled(who: Node3D, from: Vector3, corner: Vector2) -> bool:
	var up := Vector3.UP * 1.1
	return not who.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from + up, Vector3(corner.x, from.y, corner.y) + up, 1)).is_empty()
