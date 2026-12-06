extends RefCounted
## Suspension: every wheel follows the ground under it, and the body rides on the wheels.
##
## The data is `wheels`, one entry per wheel found in the vehicle's model:
##   rest: Vector3       where the tyre touches the ground, in the vehicle's space
##   nodes: Array        the model parts that make up the wheel (tyre, hub)
##   rest_y: Array       how high those parts sit in the model at rest
##   ground: float       world height of the ground under the wheel, as last probed
##   hit: bool           the probe found ground within reach
##   compression: float  how far the wheel is pushed up into the body (m; negative: hanging)
## Everything else derives from the wheels: `height` (where the vehicle's origin belongs),
## `pitch` and `roll` (the plane through the contact points).
##
## The vehicle's collision box is lifted off the ground by CLEARANCE, so a curb passes under
## it and only the wheels feel it. (Resting on the ground, the box's bottom edge caught the
## seam at the top of every curb, and physics reported that as hitting a wall.)

## The collision box starts this far above the ground: more than a curb (15 cm).
const CLEARANCE := 0.25
## A probe starts this far above the wheel's contact point and ends this far below it.
const REACH_UP := 0.5
const REACH_DOWN := 0.35
## How far a wheel moves up into the body, and how far it hangs down.
const BUMP := 0.1
const DROOP := 0.14
## The body is a mass on springs: it lags behind what the wheels do, then settles.
const STIFFNESS := 196.0  # 14 rad/s
const DAMPING := 19.6     # a little under critical: one small rebound
const BODY_TRAVEL := 0.09
const WORLD_LAYER := 1

var wheels: Array[Dictionary] = []
## Wheels that found ground at the last probe.
var hits := 0
## World height for the vehicle's origin, so that the wheels stand on the ground.
var height := 0.0
## The plane through the wheels: nose up is positive pitch; roll as Node3D.rotation.z.
var pitch := 0.0
var roll := 0.0
## Probes made so far (for the performance test).
var probes := 0
## How high the tallest wheel stands above the ground (m); 0 with no wheels to be seen.
## (Water over the wheels is too deep to drive through: see Vehicle.wade_depth.)
var wheel_top := 0.0

var _model: Node3D
var _query: PhysicsRayQueryParameters3D
var _bounce := 0.0
var _bounce_speed := 0.0
var _last_y := 0.0
var _last_rise := 0.0
var _fresh := true


func setup(model: Node3D, def: Dictionary) -> void:
	_model = model
	var parts: Array = def.get("model", {}).get("parts", [])
	var bounds: AABB = model.get_meta("aabb")
	var count := mini(parts.size(), model.get_child_count())
	var centers: Array[Vector3] = []
	for i in count:
		var part: Dictionary = parts[i]
		var offset := Content.vec3(part.get("offset", [0, 0, 0]))
		var radius := _wheel_radius(part)
		# A wheel is a cylinder on its side that touches the ground.
		if radius > 0.0 and offset.y - radius < bounds.position.y + 0.05:
			wheels.append({
				"rest": Vector3(offset.x, offset.y - radius, offset.z),
				"nodes": [model.get_child(i)], "rest_y": [offset.y],
				"ground": 0.0, "hit": false, "compression": 0.0,
			})
			centers.append(offset)
			wheel_top = maxf(wheel_top, 2.0 * radius)
	# Hubs and rims share a wheel's axle and move with it.
	for i in count:
		var offset := Content.vec3(parts[i].get("offset", [0, 0, 0]))
		for w in wheels.size():
			var node: Node3D = model.get_child(i)
			if node != wheels[w]["nodes"][0] and offset.distance_to(centers[w]) < 0.02:
				wheels[w]["nodes"].append(node)
				wheels[w]["rest_y"].append(offset.y)
	if wheels.is_empty():
		# No wheels to be seen (a sled, a crate on skids): stand on the corners.
		for x in [bounds.position.x + 0.1, bounds.end.x - 0.1]:
			for z in [bounds.position.z + 0.1, bounds.end.z - 0.1]:
				wheels.append({
					"rest": Vector3(x, bounds.position.y, z), "nodes": [], "rest_y": [],
					"ground": 0.0, "hit": false, "compression": 0.0,
				})
	_query = PhysicsRayQueryParameters3D.new()
	_query.collision_mask = WORLD_LAYER


## Radius of a cylinder part lying on its side (its axle level), or 0 for anything else.
static func _wheel_radius(part: Dictionary) -> float:
	if String(part.get("type", "box")) != "cylinder":
		return 0.0
	var axle := Basis.from_euler(Content.vec3(part.get("rot", [0, 0, 0])) * PI / 180.0).y
	if absf(axle.y) > 0.3:
		return 0.0
	var size := Content.vec3(part.get("size", [1, 1, 1]))
	return maxf(size.x, size.z) * 0.5


## The collision box for a model: its bounding box with the bottom lifted to CLEARANCE.
static func body_box(bounds: AABB) -> AABB:
	var bottom := clampf(CLEARANCE, bounds.position.y, bounds.end.y - 0.2)
	return AABB(Vector3(bounds.position.x, bottom, bounds.position.z), Vector3(bounds.size.x, bounds.end.y - bottom, bounds.size.z))


## Looks for the ground under every wheel, with the vehicle standing upright at `at`
## (where it is about to be). Sets hits, height, pitch and roll.
func probe(space: PhysicsDirectSpaceState3D, at: Transform3D) -> void:
	hits = 0
	var n := wheels.size()
	var mean_x := 0.0
	var mean_z := 0.0
	var mean_g := 0.0
	for wheel in wheels:
		var rest: Vector3 = wheel["rest"]
		var contact := at * rest
		_query.from = contact + Vector3(0, REACH_UP, 0)
		_query.to = contact - Vector3(0, REACH_DOWN, 0)
		var found := space.intersect_ray(_query)
		probes += 1
		wheel["hit"] = not found.is_empty()
		if wheel["hit"]:
			hits += 1
			wheel["ground"] = found["position"].y
		else:
			wheel["ground"] = contact.y - REACH_DOWN  # nothing there: the wheel hangs
		mean_x += rest.x / n
		mean_z += rest.z / n
		mean_g += (wheel["ground"] - rest.y) / n
	# The plane through the contact points, by least squares: y = h + a*x + b*z in the
	# vehicle's own (upright) axes. Wheels are laid out symmetrically, so x and z separate.
	var var_x := 0.0
	var var_z := 0.0
	var cov_x := 0.0
	var cov_z := 0.0
	for wheel in wheels:
		var rest: Vector3 = wheel["rest"]
		var g: float = wheel["ground"] - rest.y - mean_g
		var_x += (rest.x - mean_x) * (rest.x - mean_x)
		var_z += (rest.z - mean_z) * (rest.z - mean_z)
		cov_x += (rest.x - mean_x) * g
		cov_z += (rest.z - mean_z) * g
	var a := cov_x / var_x if var_x > 0.01 else 0.0  # two wheels in line don't roll
	var b := cov_z / var_z if var_z > 0.01 else 0.0
	height = mean_g - a * mean_x - b * mean_z
	pitch = -atan(b)
	roll = atan(a)


## Moves what you see: the body eases toward the plane of the wheels and bobs on its
## springs; each wheel is put back on its own patch of ground. `body_y` is the vehicle's
## world height after it moved.
func animate(body_y: float, delta: float) -> void:
	if _fresh or absf(body_y - _last_y) > 2.0:
		_fresh = false  # just spawned or moved by hand: no jolt
		_last_y = body_y
		_last_rise = 0.0
	var rise := (body_y - _last_y) / delta
	var accel := (rise - _last_rise) / delta
	_last_y = body_y
	_last_rise = rise
	_bounce_speed += (-STIFFNESS * _bounce - DAMPING * _bounce_speed - accel) * delta
	_bounce += _bounce_speed * delta
	if absf(_bounce) > BODY_TRAVEL:
		_bounce = signf(_bounce) * BODY_TRAVEL  # bump stops
		_bounce_speed = 0.0
	var rate := minf(1.0, 10.0 * delta)
	_model.rotation.x = lerp_angle(_model.rotation.x, pitch, rate)
	_model.rotation.z = lerp_angle(_model.rotation.z, roll, rate)
	_model.position.y = _bounce
	_place_wheels(body_y)


## True once nothing is moving any more (the vehicle may stop updating).
func settled() -> bool:
	return absf(_bounce) < 0.001 and absf(_bounce_speed) < 0.01 \
			and absf(_model.rotation.x - pitch) < 0.001 and absf(_model.rotation.z - roll) < 0.001


## Stops all motion where it would end up (for a vehicle that goes to rest).
func rest(body_y: float) -> void:
	_bounce = 0.0
	_bounce_speed = 0.0
	_last_y = body_y
	_last_rise = 0.0
	_model.rotation.x = pitch
	_model.rotation.z = roll
	_model.position.y = 0.0
	_place_wheels(body_y)


## Each wheel's parts slide up or down in the model so the tyre meets its ground.
func _place_wheels(body_y: float) -> void:
	var tilt := _model.basis
	for wheel in wheels:
		var rest_at: Vector3 = wheel["rest"]
		var squeeze := -DROOP
		if wheel["hit"]:
			# World height of a model point p is body_y + bounce + (tilt * p).y; solve for
			# the p.y that puts the contact point on the ground.
			var contact_y: float = (wheel["ground"] - body_y - _bounce - tilt.x.y * rest_at.x - tilt.z.y * rest_at.z) / tilt.y.y
			squeeze = clampf(contact_y - rest_at.y, -DROOP, BUMP)
		wheel["compression"] = squeeze
		var nodes: Array = wheel["nodes"]
		for k in nodes.size():
			nodes[k].position.y = wheel["rest_y"][k] + squeeze


## World position of a wheel's contact point as drawn (for tests and effects).
func contact_point(index: int) -> Vector3:
	var wheel := wheels[index]
	var rest_at: Vector3 = wheel["rest"]
	return _model.global_transform * Vector3(rest_at.x, rest_at.y + wheel["compression"], rest_at.z)
