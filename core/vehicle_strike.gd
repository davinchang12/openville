extends RefCounted
## What a moving vehicle runs into that has no collider to stop it: people.
##
## The question is asked by the vehicle, once a physics frame, and only while it moves:
## who stands where my body now is, and did not a frame ago? That is someone the vehicle
## moved onto. Someone who walks into its side, or runs into the back of a car that is
## driving away, was inside both times and is not run over. The answer is given once per
## pass for the same reason: a frame later they were already inside.

## A person's half-width and what keeps two bodies apart. It has to cover where the
## player's own collider (radius 0.35) comes to rest against a car that pushes them along:
## measured, 0.25 to 0.4 m off the bodywork. Any less and each push is a new hit.
const PERSON_RADIUS := 0.45
const PERSON_HEIGHT := 1.8


## The space a vehicle's body takes up, in its own frame, widened by a person's radius.
static func reach(model_bounds: AABB) -> AABB:
	return model_bounds.grow(PERSON_RADIUS)


## Further than this from the vehicle's origin nobody is in reach, whichever way it points.
static func radius(p_reach: AABB) -> float:
	var far := p_reach.position.abs().max(p_reach.end.abs())
	return Vector2(far.x, far.z).length()


## `at` is where the person's feet are, in the vehicle's frame.
static func inside(p_reach: AABB, at: Vector3) -> bool:
	return (at.x > p_reach.position.x and at.x < p_reach.end.x
			and at.z > p_reach.position.z and at.z < p_reach.end.z
			and at.y < p_reach.end.y and at.y + PERSON_HEIGHT > p_reach.position.y)


## Did the vehicle move onto someone standing at `at` (world) during this step?
## `to_before` and `to_now` are the inverses of where the vehicle was and is.
static func moved_onto(p_reach: AABB, to_before: Transform3D, to_now: Transform3D, at: Vector3) -> bool:
	return inside(p_reach, to_now * at) and not inside(p_reach, to_before * at)


## How fast the part of the vehicle that is at `at` now was moving: forward, backward, or
## sideways when the tail swings round.
static func velocity_at(before: Transform3D, to_now: Transform3D, at: Vector3, delta: float) -> Vector3:
	return (at - before * (to_now * at)) / delta
