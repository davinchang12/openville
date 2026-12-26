extends RefCounted
## What did this shot touch? One question about a straight line, answered with where, who
## and which part of them: `ray(world, from, to, except)`.
##
## Buildings, the ground and street furniture are the physics engine's. People and vehicles
## are asked here, out of what they are drawn from: a person is a few capsules on the bones
## as they are bent this moment, a vehicle the skins, windows and wheels of its model. So
## nobody carries bodies about for a shot that may never come: someone asleep or out of the
## line costs nothing, and someone lying down is hit lying down.

const Body := preload("res://core/body_mesh.gd")
const Trunks := preload("res://core/trunks.gd")

## Buildings, terrain and items; what stands on the pavement; trunks.
const SOLID := 1 | 8 | Trunks.LAYER
## [the bone, from and to along it (m), how thick, which part of someone that is].
const CAPSULES := [
	[Body.HEAD, Vector3(0, 0.055, -0.004), Vector3(0, 0.185, -0.002), 0.108, &"head"],
	[Body.SPINE, Vector3(0, 0.04, 0), Vector3(0, 0.31, 0), 0.158, &"torso"],
	[Body.HIPS, Vector3(0, 0.0, 0), Vector3(0, 0.12, 0), 0.152, &"torso"],
	[Body.THIGH_L, Vector3.ZERO, Vector3(0, -0.41, 0), 0.085, &"limb"],
	[Body.THIGH_R, Vector3.ZERO, Vector3(0, -0.41, 0), 0.085, &"limb"],
	[Body.SHIN_L, Vector3.ZERO, Vector3(0, -0.42, 0), 0.062, &"limb"],
	[Body.SHIN_R, Vector3.ZERO, Vector3(0, -0.42, 0), 0.062, &"limb"],
	[Body.ARM_L, Vector3.ZERO, Vector3(0, -0.27, 0), 0.056, &"limb"],
	[Body.ARM_R, Vector3.ZERO, Vector3(0, -0.27, 0), 0.056, &"limb"],
	[Body.FORE_L, Vector3.ZERO, Vector3(0, -0.38, 0), 0.047, &"limb"],
	[Body.FORE_R, Vector3.ZERO, Vector3(0, -0.38, 0), 0.047, &"limb"],
]
## Nobody's hand is further than this from their middle (m), and no vehicle's bumper.
const PERSON_REACH := 1.25
const VEHICLE_REACH := 5.2  # (a bus)
## Along the inside of a vehicle's outline a shot is followed in steps of this (m).
const STEP := 0.08

static var _shapes: Dictionary = {}


## The first thing on the way from one place to another: {"at", "far" (m), "normal", "who"
## (the person or vehicle; null for anything else), "part" (`head`, `torso`, `limb`,
## `tyre`, `tank`, `glass`, `body`; &"" otherwise) and "surface" (what it is made of: see
## core/shots.gd)}. Empty: nothing in the way. `except`: whose shot it is, and what they
## sit in.
static func ray(world: Node3D, from: Vector3, to: Vector3, except: Array = []) -> Dictionary:
	var way := to - from
	var far := way.length()
	if far < 0.001:
		return {}
	var aim := way / far
	var found := {}
	var solid := world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, SOLID))
	if not solid.is_empty():
		far = from.distance_to(solid["position"])
		found = {"at": solid["position"], "far": far, "normal": solid["normal"], "who": null, "part": &"", "surface": surface_of(world, solid)}
	if Trunks.hide(from, from + aim * far):  # (one so far off that it has no shape)
		far = Trunks.first(from, from + aim * far)
		found = {"at": from + aim * far, "far": far, "normal": -aim, "who": null, "part": &"", "surface": &"wood"}
	var sea: Node3D = world.get("water")
	if sea and aim.y < 0.0 and from.y > sea.level:
		var down: float = (from.y - sea.level) / -aim.y
		var at := from + aim * down
		if down < far and sea.over_ground(at.x, at.z) > 0.05:
			far = down
			found = {"at": at, "far": far, "normal": Vector3.UP, "who": null, "part": &"", "surface": &"water"}
	var end := from + aim * far
	for someone: Node3D in Nearby.along(&"npc", from, end, PERSON_REACH):
		if someone.visible and not except.has(someone):
			var hit := person(someone, from, aim, far)
			if not hit.is_empty():
				far = hit["far"]
				found = hit
	for one: Node3D in Nearby.along(&"animal", from, end, PERSON_REACH):
		if not except.has(one):
			var hit: Dictionary = one.hit(from, aim, far)
			if not hit.is_empty():
				far = hit["far"]
				found = hit
	var player: Node3D = world.get("player")
	if player and player.visible and not except.has(player):
		var hit := person(player, from, aim, far)
		if not hit.is_empty():
			far = hit["far"]
			found = hit
	for group: StringName in [&"vehicle", &"on_wheels"]:
		for car: Node3D in Nearby.along(group, from, end, VEHICLE_REACH):
			if not except.has(car):
				var hit := vehicle(car, from, aim, far)
				if not hit.is_empty():
					far = hit["far"]
					found = hit
				var rider: Variant = car.get("rider")
				if is_instance_valid(rider):
					hit = _on_bones(rider._pelvis, car, from, aim, far)
					if not hit.is_empty():
						far = hit["far"]
						found = hit.merged({"rider": true})
	return found


## Is there nothing solid between two places: no wall, no car, nothing on the pavement?
## (`except`: but for these. `trunks`: not so for whoever walks there, and goes round them.)
static func clear(world: Node3D, from: Vector3, to: Vector3, except: Array = [], trunks := true) -> bool:
	var past: Array[RID] = []
	for one: Variant in except:
		if one is CollisionObject3D:
			past.append(one.get_rid())
	return world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, SOLID | 4 if trunks else SOLID & ~Trunks.LAYER | 4, past)).is_empty() and not (trunks and Trunks.hide(from, to))


## Someone's middle, as they stand, crouch or lie: what others aim at.
static func chest(someone: Node3D) -> Vector3:
	if someone.has_method("middle"):
		return someone.middle()  # (an animal)
	if someone.has_method("driver_spot"):
		return someone.driver_spot()  # (whoever sits in it)
	var sits_in: Node3D = someone.get("vehicle")
	if sits_in and someone.is_in_group("player") and not sits_in.def.get("rider_visible", false):
		return sits_in.driver_spot()
	var bones := _bones(someone)
	if bones == null:
		return someone.global_position + Vector3.UP * 0.9
	return bones.global_transform * bones.get_bone_global_pose(Body.SPINE) * Vector3(0, 0.18, 0)


static func _bones(someone: Node3D) -> Skeleton3D:
	var body: Node3D = someone.get("_body")
	if body == null:
		body = someone.get("_model")
	return body.get("_pelvis") if body else null


## Where a line meets a person within `far` metres: as `ray` answers, or empty.
static func person(someone: Node3D, from: Vector3, aim: Vector3, far: float) -> Dictionary:
	var middle := someone.global_position + Vector3.UP * 0.9
	var along := clampf((middle - from).dot(aim), 0.0, far)
	if (from + aim * along).distance_squared_to(middle) > PERSON_REACH * PERSON_REACH:
		return {}
	var bones := _bones(someone)
	return _on_bones(bones, someone, from, aim, far) if bones else {}


static func _on_bones(bones: Skeleton3D, someone: Node3D, from: Vector3, aim: Vector3, far: float) -> Dictionary:
	var into := bones.global_transform.affine_inverse()
	var start := into * from
	var way := into.basis * aim
	var scale := way.length()
	way /= scale
	var nearest := far
	var part := &""
	for capsule: Array in CAPSULES:
		var pose := bones.get_bone_global_pose(capsule[0])
		var t := _capsule(start, way, pose * (capsule[1] as Vector3), pose * (capsule[2] as Vector3), capsule[3]) / scale
		if t >= 0.0 and t < nearest:
			nearest = t
			part = capsule[4]
	if part == &"":
		return {}
	return {"at": from + aim * nearest, "far": nearest, "normal": -aim, "who": someone, "part": part, "surface": &"cloth"}


## How far along a line (`way` one long) a capsule begins, or less than nothing.
static func _capsule(from: Vector3, way: Vector3, a: Vector3, b: Vector3, radius: float) -> float:
	var axis := b - a
	var off := from - a
	var axis2 := axis.length_squared()
	var axis_way := axis.dot(way)
	var axis_off := axis.dot(off)
	var way_off := way.dot(off)
	var qa := maxf(axis2 - axis_way * axis_way, 1e-9)
	var qb := axis2 * way_off - axis_off * axis_way
	var qc := axis2 * off.length_squared() - axis_off * axis_off - radius * radius * axis2
	var h := qb * qb - qa * qc
	if h < 0.0:
		return -1.0
	var t := (-qb - sqrt(h)) / qa
	var y := axis_off + t * axis_way
	if y > 0.0 and y < axis2:
		return t
	var round_end := off if y <= 0.0 else from - b
	var eb := way.dot(round_end)
	h = eb * eb - round_end.length_squared() + radius * radius
	return -eb - sqrt(h) if h > 0.0 else -1.0


# --- Vehicles ----------------------------------------------------------------------------

## Where a line meets a vehicle's model within `far` metres: as `ray` answers, or empty.
static func vehicle(car: Node3D, from: Vector3, aim: Vector3, far: float) -> Dictionary:
	var shape := shape_of(car.def)
	var into := car.global_transform.affine_inverse()
	var start := into * from
	var way := into.basis * aim
	var nearest := far
	var part := &""
	for wheel: Array in shape["wheels"]:
		# (A tyre is as good as a ball pressed flat.)
		var flat := Vector3(wheel[2] / wheel[1], 1.0, 1.0)
		var off: Vector3 = (start - wheel[0]) * flat
		var w := way * flat
		var qa := w.length_squared()
		var qb := w.dot(off)
		var h: float = qb * qb - qa * (off.length_squared() - wheel[2] * wheel[2])
		if h > 0.0:
			var t := (-qb - sqrt(h)) / qa
			if t >= 0.0 and t < nearest:
				nearest = t
				part = &"tyre"
	var box: AABB = shape["box"]
	var span := _within(box, start, way, nearest)
	if span.y > span.x:
		var t := span.x
		while t <= span.y:
			if _inside(shape, start + way * t):
				nearest = t
				part = _part_at(shape, start + way * t)
				break
			t += STEP
	if part == &"":
		return {}
	var made_of: StringName = {&"tyre": &"rubber", &"glass": &"glass"}.get(part, &"metal")
	return {"at": from + aim * nearest, "far": nearest, "normal": -aim, "who": car, "part": part, "surface": made_of}


## What a kind of vehicle's outline is, out of its model, worked out once: {"skins":
## [sections, offset], "solids": [boxes], "glass": [the side it is on, its outline],
## "wheels": [middle, half its width, radius], "box"}.
static func shape_of(def: Dictionary) -> Dictionary:
	var key := String(def.get("id", ""))
	if _shapes.has(key):
		return _shapes[key]
	var out := {"skins": [], "solids": [], "glass": [], "wheels": [], "box": AABB()}
	var box := AABB()
	for part: Dictionary in def.get("model", {}).get("parts", []):
		var at := Content.vec3(part.get("offset", [0, 0, 0]))
		var places: Array[Vector3] = [at]
		if part.get("mirror", false) and absf(at.x) > 0.01:
			places.append(at * Vector3(-1, 1, 1))
		var type := String(part.get("type", "box"))
		for place in places:
			if type == "wheel":
				var size := Content.vec3(part["size"])
				out["wheels"].append([place, size.x * 0.5, size.y * 0.5])
			elif type == "loft":
				out["skins"].append([part["sections"], place])
				for s: Array in part["sections"]:
					var wide := maxf(s[1], s[2])
					var ring := AABB(place + Vector3(-wide, s[3], s[0]), Vector3(wide * 2.0, s[4] - s[3], 0.001))
					box = ring if box.size == Vector3.ZERO else box.merge(ring)
			elif type != "seat" and not part.has("rot"):  # (a seat is soft: who sits on it is hit)
				var size := Content.vec3(part.get("size", [1, 1, 1]))
				var solid := AABB(place - size * 0.5, size)
				out["solids"].append(solid)
				box = solid if box.size == Vector3.ZERO else box.merge(solid)
		for mark: Dictionary in part.get("marks", []):
			if mark.get("color", "") == "glass":
				var points := PackedVector2Array()
				for p: Array in mark["shape"]:
					points.append(Vector2(p[0], p[1]))
				if points.size() == 2:
					points = PackedVector2Array([points[0], Vector2(points[1].x, points[0].y), points[1], Vector2(points[0].x, points[1].y)])
				out["glass"].append([String(mark["from"]), points])
	out["box"] = box
	_shapes[key] = out
	return out


## Where along a line a box begins and ends, up to `far` (nothing: x is not below y).
static func _within(box: AABB, from: Vector3, way: Vector3, far: float) -> Vector2:
	var low := 0.0
	var high := far
	for axis in 3:
		if absf(way[axis]) < 1e-6:
			if from[axis] < box.position[axis] or from[axis] > box.end[axis]:
				return Vector2(1, 0)
			continue
		var one: float = (box.position[axis] - from[axis]) / way[axis]
		var two: float = (box.end[axis] - from[axis]) / way[axis]
		low = maxf(low, minf(one, two))
		high = minf(high, maxf(one, two))
	return Vector2(low, high)


static func _inside(shape: Dictionary, p: Vector3) -> bool:
	for solid: AABB in shape["solids"]:
		if solid.has_point(p):
			return true
	for skin: Array in shape["skins"]:
		var at: Vector3 = p - skin[1]
		var sections: Array = skin[0]
		if at.z < sections[0][0] or at.z > sections[-1][0]:
			continue
		var i := 0
		while i < sections.size() - 2 and at.z > sections[i + 1][0]:
			i += 1
		var one: Array = sections[i]
		var two: Array = sections[i + 1]
		var share := (at.z - float(one[0])) / (float(two[0]) - float(one[0]))
		var low := lerpf(one[3], two[3], share)
		var high := lerpf(one[4], two[4], share)
		if at.y < low or at.y > high:
			continue
		var up := (at.y - low) / maxf(high - low, 0.001)
		if absf(at.x) <= lerpf(lerpf(one[1], two[1], share), lerpf(one[2], two[2], share), up):
			return true
	return false


## The windows are where they are drawn. The tank is low down behind the rear wheels'
## front edge, as it is in most cars.
static func _part_at(shape: Dictionary, p: Vector3) -> StringName:
	var box: AABB = shape["box"]
	for pane: Array in shape["glass"]:
		var side: String = pane[0]
		if side == "front" or side == "back":
			if (p.z < box.get_center().z) != (side == "front") or absf(p.x) > box.size.x * 0.4:
				continue
			if Geometry2D.is_point_in_polygon(Vector2(p.x, p.y), pane[1]):
				return &"glass"
		elif side != "top" and Geometry2D.is_point_in_polygon(Vector2(p.z, p.y), pane[1]):
			return &"glass"
	if p.z > box.position.z + box.size.z * 0.72 and p.y < box.position.y + box.size.y * 0.45:
		return &"tank"
	return &"body"


## What the ground or a wall is made of, as far as anyone can tell from outside.
static func surface_of(world: Node3D, solid: Dictionary) -> StringName:
	if solid["collider"] is RigidBody3D:
		return &"metal"
	if solid["collider"] and (solid["collider"] as Object).has_meta(&"trunks"):
		return &"stone" if solid["collider"].get_meta(&"trunks").has(solid["shape"]) else &"wood"
	var at: Vector3 = solid["position"]
	var gen: RefCounted = world.get("world_gen")
	if gen and not gen.in_city(at.x, at.z) and (solid["normal"] as Vector3).y > 0.6:
		return &"earth"
	return &"stone"
