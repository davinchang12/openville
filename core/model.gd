extends Node3D
## A thing built from a definition's model parts, by Content.build_model(): what never
## moves is one mesh for each material, shared by every other thing of the kind; a
## vehicle's wheels, windows and brake lamps are apart. The "aabb" meta is its box.

const Body := preload("res://core/vehicle_body.gd")
const Humanoid := preload("res://core/humanoid.gd")
const Recipe := preload("res://core/recipe.gd")
const Plates := preload("res://core/plates.gd")

## Its wheels at rest: {"center": Vector3, "radius": float}, in the order of the parts,
## the left one of a pair first.
var wheels: Array[Dictionary] = []
## The tail lamps (null: it has none), with a material of their own to brighten.
var brake_lamps: MeshInstance3D
## A vehicle's windows, drawn from close by (null: it has none).
var glass: GeometryInstance3D
## Its bodywork, which bends and comes apart (core/vehicle_body.gd).
var body := Body.new()
## Where people sit in it, their hips: [x, y, z], the driver first. (x is for a car that
## keeps to the right; `sit` swaps the sides where they keep to the left.)
var seats: Array = []
## What is on its number plates (core/plates.gd).
var plate := "":
	set(value):
		plate = value
		if _skin:
			_skin.multimesh.set_instance_custom_data(0, Plates.packed(plate, dark))
## Nobody drives it: its lamps are off, whatever the hour.
var dark := false:
	set(value):
		if dark != value:
			dark = value
			plate = plate
var _skin: MultiMeshInstance3D
var _roles: Dictionary = {}
var _people: Dictionary = {}  # seat -> who is drawn there
var _flat := {}  # the wheels whose tyre is flat
var _finer: Array[GeometryInstance3D] = []  # what has fewer triangles from further off
var _close := true

## In this group are the models that have more to them close by (core/up_close.gd).
const FINER := &"finer"
## How much sooner than its size asks for a model gives up what is only seen close by, when
## another is the one that has it.
const NOT_CLOSE := 0.05

## Rolling and steering, worked out from how the model itself moves over the ground, so
## whatever drives it needs to know nothing about it.
const TELEPORT := 4.0       # m in a frame: put there, not driven there
const STEER_MOST := 0.6     # rad
## A flat tyre's wheel is this much smaller; people in a car lean back this much (rad).
const FLAT_SHARE := 0.17
const RECLINED := 0.22
const SLUMPED := 0.75
const ROLLS_WITHIN := 70.0  # m from the camera; further off nobody sees a wheel turn
var _turning: Array[MultiMesh] = []
var _slots: Array[Vector2i] = []  # for each wheel, which MultiMesh and which of its places
var _lift := PackedFloat32Array()
var _rolled := 0.0
var _steer := 0.0
var _axles := 0.0  # between the front ones and the rear ones
var _was := Transform3D()
var _moved := true


## recipe: what Content worked out for this definition (see `_recipe` there). Everything
## drawn has the bounds of the whole: how far off something is, is measured to the middle
## of its bounds, and a car whose wheels were nearer than its body lost one before the other.
func setup(recipe: Dictionary) -> void:
	name = "Model"
	set_meta("aabb", recipe["bounds"])
	_roles = recipe["roles"]
	seats = recipe.get("seats", [])
	for drawn in recipe["drawn"]:
		var instance: GeometryInstance3D
		if drawn["what"] == "skin":
			_skin = Plates.instance(drawn["mesh"])
			instance = _skin
		else:
			instance = MeshInstance3D.new()
			instance.mesh = drawn["mesh"]
		instance.material_override = drawn["material"]
		instance.visibility_range_begin = drawn["from"]
		instance.visibility_range_end = drawn["to"]
		instance.custom_aabb = recipe["bounds"]
		add_child(instance)
		if not Recipe.further_of(drawn["mesh"]).is_empty():
			_finer.append(instance)
		match drawn["what"]:
			"brakes":
				brake_lamps = instance
			"glass":
				glass = instance
				glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			"skin":
				body.setup(_skin, recipe["panels"])
	if Materials.high_quality:
		_throw_shade(recipe)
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
		instance.custom_aabb = recipe["bounds"]
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # (lost in the body's)
		add_child(instance)
		if not Recipe.further_of(kind["mesh"]).is_empty():
			_finer.append(instance)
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
	set_notify_transform(not wheels.is_empty())
	set_process(false)
	if not _finer.is_empty():
		add_to_group(FINER)


## What stands in for it from afar throws its shadow from close by too (shadows are only there on
## the high tier): in a shadow nobody finds the handles of its doors, and drawn whole it is ten
## times the triangles for each split of the light.
func _throw_shade(recipe: Dictionary) -> void:
	for drawn in recipe["drawn"]:
		if drawn["what"] != "" or drawn["from"] <= 0.0:
			continue
		for instance: GeometryInstance3D in get_children():
			if instance.visibility_range_begin <= 0.0:
				instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var shade := MeshInstance3D.new()
		shade.name = "Shade"
		shade.mesh = drawn["mesh"]
		shade.material_override = Materials.shade_within()
		shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		shade.visibility_range_end = drawn["from"]
		shade.custom_aabb = recipe["bounds"]
		add_child(shade)
		return


## Whether it may be drawn with all there is to it from close by, or as from a little further
## off however near it is.
func be_close(close: bool) -> void:
	if close == _close:
		return
	_close = close
	for instance in _finer:
		instance.lod_bias = 1.0 if close else NOT_CLOSE


func is_close() -> bool:
	return _close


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
		_wheels_moved()


## A tyre with no air in it, or whole again: the wheel stands lower, on its rim.
func flatten(index: int, flat := true) -> void:
	if flat:
		_flat[index] = true
	else:
		_flat.erase(index)
	_wheels_moved()


## Puts someone in a seat ("look": shirt, pants, skin...; {}: an officer), or takes them
## out with null. `side`: +1 where they drive on the right.
func sit(seat: int, look: Variant, side: float, pose := "drive") -> void:
	if _people.has(seat):
		_people[seat].queue_free()
		_people.erase(seat)
	if look == null or seat >= seats.size():
		return
	var person := _body_of(look)
	person.pose = pose
	add_child(person)
	person.transform = seat_at(seat, side)
	_people[seat] = person


static func _body_of(look: Dictionary) -> Humanoid:
	var person := Humanoid.new()
	person.configure(String(look.get("shirt", "navy")), String(look.get("pants", "denim" if look.has("shirt") else "navy")), String(look.get("skin", "skin_tan")), bool(look.get("hijab", false)))
	person.take_look(look)
	if not look.has("shirt"):
		person.cap = "navy"
	if look.has("dress"):  # (someone with a name: core/leads.gd)
		person.build = look["build"]
		person.dress(look["dress"])
	return person


## What someone who will `sit` here with that look is drawn with (core/bodies_ready.gd).
static func to_come(look: Dictionary) -> Humanoid.Body.Coming:
	var body := _body_of(look)
	var out := body.to_come()
	body.free()
	return out


## Whoever sits there goes over into the same seat of `to`, another of the same kind: the
## same person, and nobody new to be made.
func hand_over(seat: int, to: Node3D) -> void:
	var person: Humanoid = _people.get(seat)
	if person == null or to.who_sits(seat):
		return
	_people.erase(seat)
	remove_child(person)
	to.add_child(person)
	to._people[seat] = person


func seated() -> int:
	return _people.size()


func who_sits(seat: int) -> Humanoid:
	return _people.get(seat)


## Whoever sits there has fallen forward in the seat.
func slump(seat: int) -> void:
	var person: Humanoid = _people.get(seat)
	if person:
		var hips := person.transform * Vector3(0, Humanoid.LOW["drive"], 0)
		var bent := person.transform.basis * Basis(Vector3.RIGHT, -SLUMPED)
		person.transform = Transform3D(bent, hips - bent * Vector3(0, Humanoid.LOW["drive"], 0))


## Where someone in a seat has their feet and faces, in the model's space: as they stand
## in the pose "drive", leaning back a little.
func seat_at(seat: int, side: float) -> Transform3D:
	var hips: Vector3 = Content.vec3(seats[seat]) * Vector3(side, 1, 1)
	var back := Basis(Vector3.RIGHT, RECLINED)
	return Transform3D(back, hips - back * Vector3(0, Humanoid.LOW["drive"], 0))


## Where a wheel is drawn, in the model's space.
func wheel_transform(index: int) -> Transform3D:
	var center: Vector3 = wheels[index]["center"]
	var basis := Basis(Vector3.RIGHT, -_rolled / float(wheels[index]["radius"]))
	if center.x < 0.0:
		basis = basis * Basis(Vector3.UP, PI)  # (the rim looks out)
	if center.z < 0.0:
		basis = Basis(Vector3.UP, _steer) * basis
	if _flat.has(index):
		var radius: float = wheels[index]["radius"]
		basis = basis * Basis.from_scale(Vector3(1.1, 1.0 - FLAT_SHARE, 1.0 - FLAT_SHARE))
		center.y -= radius * FLAT_SHARE
	return Transform3D(basis, center + Vector3(0, _lift[index], 0))


func _place_wheels() -> void:
	_moved = false
	for i in wheels.size():
		_turning[_slots[i].x].set_instance_transform(_slots[i].y, wheel_transform(i))


## Most models stand still: only one that has moved looks at its wheels in the next picture. (And
## in the few after it: each that joins those who are called has the engine put all of them in
## order again, and a car that drives would in every picture.)
const STANDS := 12
var _stood := 0  # pictures


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED:
		set_process(true)


func _wheels_moved() -> void:
	_moved = true
	set_process(true)


func _process(delta: float) -> void:
	var here := get_global_transform()
	var step := here.origin - _was.origin
	_stood += 1
	if step.length_squared() > 1e-8:
		_stood = 0
		var ahead := -here.basis.z.dot(step)
		var camera := get_viewport().get_camera_3d()
		if step.length() < TELEPORT and camera and camera.get_global_position().distance_to(here.origin) < ROLLS_WITHIN:
			_rolled += ahead
			if absf(ahead) > 0.005:
				var turned := wrapf(here.basis.get_euler().y - _was.basis.get_euler().y, -PI, PI)
				_steer = lerpf(_steer, clampf(atan(_axles * turned / ahead), -STEER_MOST, STEER_MOST), minf(1.0, 8.0 * delta))
			_moved = true
		_was = here
	if _moved:
		_place_wheels()
	elif _stood > STANDS:
		set_process(false)


## The faces that have a role in the model ("head_lamp", "tail_lamp", "driver_window") on
## one side of it (-1 left, 1 right), a little proud of it: what is shown over them when
## that lamp is lit or that window broken. "reverse_lamp" is a tail lamp's inner half. Null: it has none there.
func cover(role: String, side: int) -> Mesh:
	return _roles.get([role, side])
