extends Node3D
## A thing built from a definition's model parts, by Content.build_model(): what never
## moves is one mesh for each material, shared by every other thing of the kind; a
## vehicle's wheels and brake lamps are apart. The "aabb" meta is its box.

## Its wheels at rest: {"center": Vector3, "radius": float}, in the order of the parts,
## the left one of a pair first.
var wheels: Array[Dictionary] = []
## The tail lamps (null: it has none), with a material of their own to brighten.
var brake_lamps: MeshInstance3D
var _roles: Dictionary = {}

## Rolling and steering, worked out from how the model itself moves over the ground, so
## whatever drives it needs to know nothing about it.
const TELEPORT := 4.0       # m in a frame: put there, not driven there
const STEER_MOST := 0.6     # rad
const ROLLS_WITHIN := 70.0  # m from the camera; further off nobody sees a wheel turn
var _turning: Array[MultiMesh] = []
var _slots: Array[Vector2i] = []  # for each wheel, which MultiMesh and which of its places
var _lift := PackedFloat32Array()
var _rolled := 0.0
var _steer := 0.0
var _axles := 0.0  # between the front ones and the rear ones
var _was := Transform3D()
var _moved := true


## recipe: what Content worked out for this definition (see `_recipe` there).
func setup(recipe: Dictionary) -> void:
	name = "Model"
	set_meta("aabb", recipe["bounds"])
	_roles = recipe["roles"]
	for drawn in recipe["drawn"]:
		var instance := MeshInstance3D.new()
		instance.mesh = drawn["mesh"]
		instance.material_override = drawn["material"]
		instance.visibility_range_begin = drawn["from"]
		instance.visibility_range_end = drawn["to"]
		add_child(instance)
		if drawn["brakes"]:
			brake_lamps = instance
	for kind in recipe["wheels"]:
		var several := MultiMesh.new()
		several.transform_format = MultiMesh.TRANSFORM_3D
		several.mesh = kind["mesh"]
		several.instance_count = kind["centers"].size()
		several.custom_aabb = kind["box"]
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = several
		instance.material_override = kind["material"]
		instance.visibility_range_end = kind["to"]
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # (lost in the body's)
		add_child(instance)
		for center in kind["centers"]:
			_slots.append(Vector2i(_turning.size(), wheels.size() - _first_of(_turning.size())))
			wheels.append({"center": center, "radius": kind["radius"]})
			_lift.append(0.0)
		_turning.append(several)
	var ends := Vector2.ZERO
	for wheel in wheels:
		ends = Vector2(minf(ends.x, wheel["center"].z), maxf(ends.y, wheel["center"].z))
	_axles = ends.y - ends.x
	_place_wheels()
	set_process(not wheels.is_empty())


## Not drawn from further off than this (m), for what walls hide or is too small to miss.
func seen_within(metres: float) -> void:
	for instance: GeometryInstance3D in get_children():
		instance.visibility_range_end = minf(instance.visibility_range_end, metres)


func _first_of(kind: int) -> int:
	for i in _slots.size():
		if _slots[i].x == kind:
			return i
	return wheels.size()


## Moves a wheel up into the body, or down (its springs: core/vehicle_suspension.gd).
func lift_wheel(index: int, up: float) -> void:
	if not is_equal_approx(_lift[index], up):
		_lift[index] = up
		_moved = true


## Where a wheel is drawn, in the model's space.
func wheel_transform(index: int) -> Transform3D:
	var center: Vector3 = wheels[index]["center"]
	var basis := Basis(Vector3.RIGHT, -_rolled / float(wheels[index]["radius"]))
	if center.x < 0.0:
		basis = basis * Basis(Vector3.UP, PI)  # (the rim looks out)
	if center.z < 0.0:
		basis = Basis(Vector3.UP, _steer) * basis
	return Transform3D(basis, center + Vector3(0, _lift[index], 0))


func _place_wheels() -> void:
	_moved = false
	for i in wheels.size():
		_turning[_slots[i].x].set_instance_transform(_slots[i].y, wheel_transform(i))


func _process(delta: float) -> void:
	var here := global_transform
	var step := here.origin - _was.origin
	if step.length_squared() > 1e-8:
		var ahead := -here.basis.z.dot(step)
		var camera := get_viewport().get_camera_3d()
		if step.length() < TELEPORT and camera and camera.global_position.distance_to(here.origin) < ROLLS_WITHIN:
			_rolled += ahead
			if absf(ahead) > 0.005:
				var turned := wrapf(here.basis.get_euler().y - _was.basis.get_euler().y, -PI, PI)
				_steer = lerpf(_steer, clampf(atan(_axles * turned / ahead), -STEER_MOST, STEER_MOST), minf(1.0, 8.0 * delta))
			_moved = true
		_was = here
	if _moved:
		_place_wheels()


## The faces that have a role in the model ("head_lamp", "tail_lamp", "driver_window") on
## one side of it (-1 left, 1 right), a little proud of it: what is shown over them when
## that lamp is lit or that window broken. "reverse_lamp" is a tail lamp's inner half. Null: it has none there.
func cover(role: String, side: int) -> Mesh:
	return _roles.get([role, side])
