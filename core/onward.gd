extends RefCounted
## With one step of the game to a picture (core/screen.gd: STEPS_HALVED), a picture that comes
## half a step late can only show you where the last step left you: too short a way, and in the
## one after it twice as far. So what is seen of you, on foot or at the wheel, and the camera
## with it, are moved on by as much of a step as has gone by without having been taken, and so is
## what is seen of the traffic (core/traffic_car.gd). Nobody but the eye goes by that: before the
## next step all of it is back in its place.
##
## (Only as far as that differs from what it was of late: where pictures come evenly nothing is
## moved at all. Not in the air nor on the water, where a vehicle's look has its own way to lean.
## With sixty steps nothing is moved either, but it is known how far it would be: so the change to
## thirty shows in no picture, and after the one back it gives way little by little.)

const Screen := preload("res://core/screen.gd")
## Further than this in one step (m): put there, not gone there.
const PUT := 5.0
## How much of the difference is forgotten in each picture.
const FORGETS := 0.08
## So many pictures after a change back to sixty steps nothing is moved on any more.
const GIVES_WAY := 60.0

## Who is moved on in this picture, and how far (m, in the world).
static var who: Node3D
static var by := Vector3.ZERO
## How much of the game's time that is (s, less than nothing: back). None while nobody is moved on:
## carried, you would see the others shake.
static var ahead := 0.0

var _rig: Node3D
var _from := Vector3.ZERO  # where they stood before the last step
var _stepped := false
var _goes := Vector3.ZERO  # m/s, in that step
var _usual := 0.0  # s from the last step to a picture, of late
var _share := 0.0  # of what is missing that they are moved on by
var _looks := {}  # what of them is moved on now -> where it rests


func setup(rig: Node3D) -> void:
	_rig = rig
	var tree := rig.get_tree()
	tree.physics_frame.connect(_on_step)
	tree.process_frame.connect(_on_picture)


## How far on this is drawn from where it stands.
static func of(body: Node3D) -> Vector3:
	if body == who:
		return by
	return body.moved_on if ahead != 0.0 and "moved_on" in body else Vector3.ZERO


func _on_step() -> void:
	_put_back()
	if is_instance_valid(who):
		_from = who.global_position
		_stepped = true


## (After the steps, and before anyone has done anything for the picture.)
func _on_picture() -> void:
	var since := Engine.get_physics_interpolation_fraction() / Screen.steps
	_usual = lerpf(_usual, since, FORGETS)
	_share = 1.0 if Screen.steps == Screen.STEPS_HALVED else maxf(0.0, _share - 1.0 / GIVES_WAY)
	var target := _whom()
	if target != who:
		_put_back()
		who = target
		_stepped = false
		_goes = Vector3.ZERO
	ahead = (since - _usual) * _share if who else 0.0
	if who == null:
		return
	if _stepped:
		_stepped = false
		var went := (who.global_position - _from) * Vector3(1, 0, 1)
		_goes = went * Screen.steps if went.length() < PUT else Vector3.ZERO
	by = _goes * ahead
	if _share == 0.0:
		return
	# (Who sits in it is put there in the step, not carried by it.)
	for one: Variant in [who, who.get("driver")]:
		if not is_instance_valid(one) or not one.get("_model"):
			continue
		var look: Node3D = one._model
		var on: Vector3 = one.get_global_basis().inverse() * by
		if not _looks.has(look):
			_looks[look] = look.position
		look.position.x = _looks[look].x + on.x
		look.position.z = _looks[look].z + on.z


## Whoever the camera follows, if they go by steps: you on your own
## feet, or what you drive on wheels. (Not what carries you: that has its own way of going, and you
## would shake in your seat.)
func _whom() -> Node3D:
	if not is_instance_valid(_rig):
		return null
	var target: Variant = _rig.target
	if not is_instance_valid(target):
		return null
	if target.is_in_group("player"):
		return null if target._collider.disabled else target
	return target if target.get("handling") and is_instance_valid(target.driver) and target.driver.is_in_group("player") else null


func _put_back() -> void:
	by = Vector3.ZERO
	for look: Variant in _looks:
		if is_instance_valid(look):
			look.position.x = _looks[look].x
			look.position.z = _looks[look].z
	_looks.clear()
