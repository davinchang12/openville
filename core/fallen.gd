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
## A way with a wall in it is as good as one that is so much longer (m).
const BLOCKED := 20.0

## Is there anybody to go round at all? (Whoever walks asks this first, in every picture.)
static var someone := false
static var _down: Dictionary = {}  # instance id -> who


static func lies(who: Node3D, yes: bool) -> void:
	if yes:
		_down[who.get_instance_id()] = who
	else:
		_down.erase(who.get_instance_id())
	someone = not _down.is_empty()


## A step along the ground of `who`, turned to lead round whoever lies in its way. `far`: how far
## they are going. (To somebody who lies there, to help: straight to them.)
static func past(who: Node3D, from: Vector3, step: Vector3, far: float) -> Vector3:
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
			someone = not _down.is_empty()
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
		var turned := _round(who, from, at, goal, middle, along, way) * long
		return Vector3(turned.x, step.y, turned.y)
	return step


## Which way to go for the shorter way round, or the one with no wall in it: along a line drawn
## tight round the body, `at` and `goal`.
static func _round(who: Node3D, from: Vector3, at: Vector2, goal: Vector2, middle: Vector2, along: Vector2, way: Vector2) -> Vector2:
	var off := at - Geometry2D.get_closest_point_to_segment(at, middle - along * HALF, middle + along * HALF)
	var gap := off.length()
	var out := off / gap if gap > 0.001 else along.orthogonal()
	var by := out.orthogonal() if out.orthogonal().dot(way) >= 0.0 else -out.orthogonal()
	if gap < ROOM:
		return (out + by * maxf(0.0, 1.0 - (ROOM - gap) * 4.0)).normalized()
	var points := PackedVector2Array([at, goal])
	for end: float in [1.0, -1.0]:
		for k in 5:
			points.append(middle + along * end * HALF + (along * end).rotated((k - 2) * PI * 0.25) * ROOM / cos(PI * 0.125))
	var line := Geometry2D.convex_hull(points)
	line.remove_at(line.size() - 1)  # (the first again)
	var here := line.find(at)
	var there := line.find(goal)
	if here < 0 or there < 0:
		return by
	var best := by
	var least := INF
	for turn: int in [1, -1]:
		var k := here
		var far := 0.0
		# (All of the way: one with a wall further on is no way either, and they would turn back.)
		var open := true
		while k != there:
			var next := posmod(k + turn, line.size())
			far += line[k].distance_to(line[next])
			open = open and not _walled(who, from.y, line[k], line[next])
			k = next
		if not open:
			far += BLOCKED
		if far < least:
			least = far
			best = (line[posmod(here + turn, line.size())] - at).normalized()
	return best


static func _gap(a: Vector2, b: Vector2, feet: Vector2, head: Vector2) -> float:
	if a.is_equal_approx(b):
		return a.distance_to(Geometry2D.get_closest_point_to_segment(a, feet, head))
	var points := Geometry2D.get_closest_points_between_segments(a, b, feet, head)
	return points[0].distance_to(points[1])


static func _walled(who: Node3D, height: float, from: Vector2, to: Vector2) -> bool:
	var up := height + 1.1
	return not who.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(from.x, up, from.y), Vector3(to.x, up, to.y), 1)).is_empty()
