extends RefCounted
## Two vehicles touching: where, how deep, and what the blow does to each.
##
## A vehicle meets the world through the engine's physics and another vehicle through here.
## The engine knows no mass between bodies that are moved by script, and gets two that
## overlap apart by whichever way is shortest: often up, so that a car put down on another
## ended on its roof, or under the road. Here vehicles are boxes seen from above. They part
## along the ground, the lighter one giving way more, and the blow is an impulse with their
## masses in it, turning whoever is not hit square.
##
## Whoever touches (a Vehicle, a TrafficCar) has:
##   hull: AABB                its bodywork in its own space
##   mass: float               kg
##   moving() -> Vector3       how fast it goes along the ground (m/s)
##   spinning() -> float       how fast it turns (rad/s, + to the left)
##   shove(change, turn, by)   its velocity and spin are changed by this much
##   nudge(offset)             it is moved by this much, along the ground

## How much of the speed they met with they part with.
const BOUNCE := 0.15
## Overlapping, they are eased apart at most this fast (m/s), not in one jump.
const PART_AT := 6.0
## Overlap that is left alone (m): touching, not pushing.
const TOUCHING := 0.01


## Do two hulls overlap? {} or {"normal": the way from b to a, along the ground,
## "depth": how far they overlap that way (m), "at": where}.
static func touch(a: Transform3D, hull_a: AABB, b: Transform3D, hull_b: AABB) -> Dictionary:
	if a.origin.y + hull_a.end.y < b.origin.y + hull_b.position.y or b.origin.y + hull_b.end.y < a.origin.y + hull_a.position.y:
		return {}
	var corners_a := corners(a, hull_a)
	var corners_b := corners(b, hull_b)
	var middle_a := (corners_a[0] + corners_a[2]) * 0.5
	var middle_b := (corners_b[0] + corners_b[2]) * 0.5
	var least := INF
	var way := Vector2.ZERO
	for axis: Vector2 in [_flat(a.basis.x), _flat(a.basis.z), _flat(b.basis.x), _flat(b.basis.z)]:
		var range_a := _range(corners_a, axis)
		var range_b := _range(corners_b, axis)
		var over := minf(range_a.y, range_b.y) - maxf(range_a.x, range_b.x)
		if over <= 0.0:
			return {}
		if over < least:
			least = over
			way = axis if (middle_a - middle_b).dot(axis) >= 0.0 else -axis
	# Where: the middle of the corners that are inside the other.
	var sum := Vector2.ZERO
	var count := 0
	for pair in [[corners_a, corners_b], [corners_b, corners_a]]:
		for corner: Vector2 in pair[0]:
			if Geometry2D.is_point_in_polygon(corner, pair[1]):
				sum += corner
				count += 1
	var at := sum / count if count > 0 else (middle_a + middle_b) * 0.5
	return {"normal": Vector3(way.x, 0.0, way.y), "depth": least, "at": Vector3(at.x, (a.origin.y + b.origin.y) * 0.5, at.y)}


## Parts `one` from `other` and gives each its share of the blow. Returns what it was:
## {} if they do not touch, else touch()'s answer and
##   "closing"   how fast they came together (m/s; 0: they only leaned on each other)
##   "one", "other"   how hard each was hit, as the speed of a crash into a wall (m/s)
static func meet(one: Node3D, other: Node3D, delta: float) -> Dictionary:
	var hit := touch(one.global_transform, one.hull, other.global_transform, other.hull)
	if hit.is_empty():
		return hit
	var normal: Vector3 = hit["normal"]
	var whole: float = one.mass + other.mass
	var apart := minf(float(hit["depth"]) - TOUCHING, PART_AT * delta)
	if apart > 0.0:
		one.nudge(normal * apart * other.mass / whole)
		other.nudge(-normal * apart * one.mass / whole)
	var arm_one: Vector3 = hit["at"] - one.global_position
	var arm_other: Vector3 = hit["at"] - other.global_position
	var between: Vector3 = _at(one, arm_one) - _at(other, arm_other)
	var closing := -between.dot(normal)
	hit["closing"] = maxf(closing, 0.0)
	hit["one"] = 0.0
	hit["other"] = 0.0
	if closing <= 0.0:
		return hit
	var lever_one := arm_one.cross(normal).y
	var lever_other := arm_other.cross(normal).y
	var turns_one := inertia(one)
	var turns_other := inertia(other)
	var gives: float = 1.0 / one.mass + 1.0 / other.mass + lever_one * lever_one / turns_one + lever_other * lever_other / turns_other
	var impulse := (1.0 + BOUNCE) * closing / gives
	hit["one"] = impulse / one.mass / (1.0 + BOUNCE)
	hit["other"] = impulse / other.mass / (1.0 + BOUNCE)
	one.shove(normal * impulse / one.mass, impulse * lever_one / turns_one, other)
	other.shove(-normal * impulse / other.mass, -impulse * lever_other / turns_other, one)
	return hit


## The same for one that runs into something thin that does not move, a trunk, at `at`: hit with its
## middle it stops, with a corner it is turned round it and goes on. `normal` is away from it,
## `going` how it moved before. Returns how hard that was, as the speed of a crash into a wall (m/s).
static func post(one: Node3D, at: Vector3, normal: Vector3, going: Vector3, turns_most: float) -> float:
	var arm := at - one.global_position
	var turning: float = one.spinning()
	var closing := -(going + Vector3(turning * arm.z, 0.0, -turning * arm.x)).dot(normal)
	if closing <= 0.0:
		return 0.0
	var lever := arm.cross(normal).y
	var turns := inertia(one)
	var change: float = (1.0 + BOUNCE) * closing / (1.0 + one.mass * lever * lever / turns)
	var about: float = change * one.mass * lever / turns
	one.shove(normal * change, clampf(about, -turns_most, turns_most))
	return change / (1.0 + BOUNCE)


## How hard it is to turn (kg m²): that of a box this big, this heavy.
static func inertia(who: Node3D) -> float:
	var size: Vector3 = who.hull.size
	return who.mass * (size.x * size.x + size.z * size.z) / 12.0


## The four corners of a hull seen from above, going round.
static func corners(at: Transform3D, hull: AABB) -> PackedVector2Array:
	var out := PackedVector2Array()
	for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
		var p := at * Vector3(hull.position.x + hull.size.x * corner.x, 0.0, hull.position.z + hull.size.z * corner.y)
		out.append(Vector2(p.x, p.z))
	return out


static func _flat(axis: Vector3) -> Vector2:
	return Vector2(axis.x, axis.z).normalized()


static func _range(points: PackedVector2Array, axis: Vector2) -> Vector2:
	var out := Vector2(INF, -INF)
	for p in points:
		var along := p.dot(axis)
		out = Vector2(minf(out.x, along), maxf(out.y, along))
	return out


## How fast the point `arm` away from a vehicle's middle moves.
static func _at(who: Node3D, arm: Vector3) -> Vector3:
	var turning: float = who.spinning()
	return who.moving() + Vector3(turning * arm.z, 0.0, -turning * arm.x)
