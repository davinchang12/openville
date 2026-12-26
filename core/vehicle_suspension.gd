extends RefCounted
## Suspension: every wheel follows the ground under it, and the body rides on the wheels.
##
## The data is `wheels`, one entry per wheel of the vehicle's model, in the same order:
##   rest: Vector3       where the tyre touches the ground, in the vehicle's space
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
## A two-wheeler on its side lies this high (m): on its handlebar and its pedal.
const LYING := 0.14

var wheels: Array[Dictionary] = []
## Wheels that found ground at the last probe.
var hits := 0
## World height for the vehicle's origin, so that the wheels stand on the ground.
var height := 0.0
## The plane through the wheels: nose up is positive pitch; roll as Node3D.rotation.z.
var pitch := 0.0
var roll := 0.0
## What the body leans by itself, on top of the ground's slope (radians, as pitch and
## roll): back when it pulls away, out of a bend, or into it on two wheels.
var lean := Vector2.ZERO
## Two wheels: how far behind the middle the rear one stands (m). The front lifts round it.
var rears_round := 0.0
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


func setup(model: Node3D) -> void:
	_model = model
	var bounds: AABB = model.get_meta("aabb")
	for wheel in model.wheels:
		var radius: float = wheel["radius"]
		_add_wheel(wheel["center"] - Vector3(0, radius, 0))
		wheel_top = maxf(wheel_top, 2.0 * radius)
	if wheels.is_empty():
		# No wheels to be seen (a sled, a crate on skids): stand on the corners.
		for x in [bounds.position.x + 0.1, bounds.end.x - 0.1]:
			for z in [bounds.position.z + 0.1, bounds.end.z - 0.1]:
				_add_wheel(Vector3(x, bounds.position.y, z))
	_query = PhysicsRayQueryParameters3D.new()
	_query.collision_mask = WORLD_LAYER


func _add_wheel(rest_at: Vector3) -> void:
	wheels.append({"rest": rest_at, "foot": rest_at.y, "ground": 0.0, "hit": false, "compression": 0.0})


## A wheel with a flat tyre stands this much lower (0: on its tyre again).
func sag(index: int, by: float) -> void:
	var rest_at: Vector3 = wheels[index]["rest"]
	rest_at.y = wheels[index]["foot"] + by
	wheels[index]["rest"] = rest_at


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
	# (One turn, not one round each axis: all that is on the model is told of each.)
	var turned := _model.get_rotation()
	turned.x = lerp_angle(turned.x, pitch + lean.x, rate)
	turned.z = lerp_angle(turned.z, roll + lean.y, rate)
	_model.rotation = turned
	_model.position.y = _bounce + _reared()
	_place_wheels(body_y)


## True once nothing is moving any more (the vehicle may stop updating).
func settled() -> bool:
	return absf(_bounce) < 0.001 and absf(_bounce_speed) < 0.01 \
			and absf(_model.get_rotation().x - pitch - lean.x) < 0.001 and absf(_model.get_rotation().z - roll - lean.y) < 0.001


## How far a two-wheeler is lifted so that its rear wheel stays on the road while the front
## one is in the air, or its side while it lies there.
func _reared() -> float:
	if rears_round <= 0.0:
		return 0.0
	return rears_round * maxf(0.0, sin(_model.rotation.x - pitch)) + LYING * maxf(0.0, absf(sin(_model.rotation.z - roll)) - 0.75) * 4.0


## Stops all motion where it would end up (for a vehicle that goes to rest).
func rest(body_y: float) -> void:
	_bounce = 0.0
	_bounce_speed = 0.0
	_last_y = body_y
	_last_rise = 0.0
	_model.rotation.x = pitch + lean.x
	_model.rotation.z = roll + lean.y
	_model.position.y = _reared()
	_place_wheels(body_y)


## Each wheel slides up or down in the model so the tyre meets its ground.
func _place_wheels(body_y: float) -> void:
	var tilt := _model.get_basis()
	for i in wheels.size():
		var wheel := wheels[i]
		var rest_at: Vector3 = wheel["rest"]
		var squeeze := -DROOP
		if wheel["hit"]:
			# World height of a model point p is body_y + bounce + (tilt * p).y; solve for
			# the p.y that puts the contact point on the ground.
			var contact_y: float = (wheel["ground"] - body_y - _model.get_position().y - tilt.x.y * rest_at.x - tilt.z.y * rest_at.z) / tilt.y.y
			squeeze = clampf(contact_y - rest_at.y, -DROOP, BUMP)
		wheel["compression"] = squeeze
		if i < _model.wheels.size():
			_model.lift_wheel(i, squeeze)


## World position of a wheel's contact point as drawn (for tests and effects).
func contact_point(index: int) -> Vector3:
	var wheel := wheels[index]
	var rest_at: Vector3 = wheel["rest"]
	return _model.global_transform * Vector3(rest_at.x, rest_at.y + wheel["compression"], rest_at.z)
