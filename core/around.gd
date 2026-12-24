extends RefCounted
## Where a place is, for whoever is sent somewhere: in the city or out in the country, what
## height the ground has there, and whether anyone would see something appear.


static func in_city(world: Node, at: Vector3) -> bool:
	var gen: RefCounted = world.get("world_gen")
	if gen == null:
		return true
	return gen.in_city(at.x, at.z)


## The road's surface, a deck's or the ground's, whether or not it is solid there now.
static func ground(world: Node, at: Vector3) -> float:
	var highway: Node = world.get("highway")
	if highway == null or in_city(world, at):
		return world.on_ground(Vector3(at.x, 0.0, at.z)).y
	return highway.ground(at.x, at.z)


## Nothing over it: not inside a house. (From above: a ray that begins inside a wall does not
## see it.)
static func open_sky(world: Node, at: Vector3) -> bool:
	return world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 260.0, at + Vector3.UP * 0.4, 1)).is_empty()


## No wall between two places, at the height of a chest.
static func open_way(world: Node, from: Vector3, to: Vector3) -> bool:
	return world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from + Vector3.UP * 1.1, to + Vector3.UP * 1.1, 1)).is_empty()


## Would the player see something this size appear or go at `at`? Further than `far` (m)
## nobody would notice; nearer, only what the camera points at with nothing in between.
static func in_view(world: Node, at: Vector3, far: float) -> bool:
	var camera: Camera3D = world.get_viewport().get_camera_3d()
	if camera == null or not camera.is_position_in_frustum(at):
		return false
	var from := camera.global_position
	if from.distance_to(at) > far:
		return false
	return world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, at, 1)).is_empty()
