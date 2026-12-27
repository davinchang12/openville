extends RefCounted
## How far back the camera may stand for the vehicles about (core/camera_rig.gd). Whatever
## stands on the way to it, or keeps pace with you, brings it closer, gently: a truck pulled
## up behind you, a parked van, a bus at its stop. Whatever is gone again in a moment does
## not move it: a view that ducks for every passing car is worse than a car in it for a blink.
## But never one seen from inside: while the camera is in a vehicle it does not draw it.
##
## A vehicle is its `hull`, and is judged by how it moves past whoever is looked at.

const BODIES := 4 | 8  # vehicles; standing trains (among what lies about)
## Who is near is asked this often (s), this much further than the camera stands (m).
const LOOK := 0.12
const BEYOND := 2.5
## Narrower than this it hides nothing (m): a bicycle, a scooter.
const NARROW := 1.0
## Room between the camera and a vehicle's side (m).
const MARGIN := 0.3
## Skimming a roof lower than this (m), it is all you would see.
const OVER := 0.25
## Gone within this (s), it passes. What will be in the way so much later is in the way now.
const PASSES := 0.8
const SOON := 0.2
## Seen past less than this of it (m), a corner or a bonnet, you are still in view. Once the
## camera has given way it takes less to keep it there.
const CORNER := 1.2
const CORNER_STILL := 0.5
## Closer: a second's share, and never faster than (m/s). Out again after a wait (s), slower.
const IN := 14.0
const FASTEST := 16.0
const WAIT := 0.35
const OUT := 3.5

## The layer of what the camera is in the middle of, which it does not see (others do, and
## the light: it keeps its shadow); and so near its sides already (m).
const INSIDE_OF := 20
const SKIN := 0.12

## INF: nothing holds it.
var room := INF

var _near := {}  # vehicle -> has the camera given way to it
var _look := 0.0
var _free := 0.0
var _in := {}  # vehicle the camera is in -> {its parts -> their layers}


## from: where the arm to the camera begins, and `beside`, where it would without a step
## aside. along: the way from there to the camera. back: how far off it wants to be.
func update(target: Node3D, from: Vector3, beside: Vector3, along: Vector3, back: float, delta: float, at_once: bool) -> void:
	_look -= delta
	if _look <= 0.0 or at_once:
		_look = LOOK
		_ask(target, from, back + BEYOND)
	var least := back if _near.is_empty() else _least(target, from, beside, along, back)
	if at_once:
		room = least if least < back else INF
		_free = 0.0
		return
	if least >= back and room == INF:
		return
	var now := minf(room, back)
	if least < now:
		_free = 0.0
		room = maxf(lerpf(now, least, 1.0 - exp(-IN * delta)), now - FASTEST * delta)
		return
	_free += delta
	room = now if _free < WAIT else lerpf(now, least, 1.0 - exp(-OUT * delta))
	if least >= back and back - room < 0.02:
		room = INF


func forget() -> void:
	_near.clear()
	_look = 0.0
	room = INF
	for body: Variant in _in.keys():
		_draw_again(body)


## What the camera is inside of now is not drawn by it, and what it has come out of is again.
func see_past(camera: Camera3D) -> void:
	for body: Variant in _in.keys():
		if not is_instance_valid(body) or not _holds(body, camera.global_position):
			_draw_again(body)
	for body: Variant in _near:
		if _in.has(body) or not is_instance_valid(body) or not body.is_visible_in_tree() or not _holds(body, camera.global_position):
			continue
		var parts := {}
		for part: GeometryInstance3D in body.find_children("*", "GeometryInstance3D", true, false):
			parts[part] = part.layers
			part.layers = 1 << (INSIDE_OF - 1)
		_in[body] = parts


func _holds(body: Node3D, at: Vector3) -> bool:
	# (One that has just left the street is not gone yet, and nowhere.)
	return body.is_inside_tree() and body.hull.grow(SKIN).has_point(body.global_transform.affine_inverse() * at)


func _draw_again(body: Variant) -> void:
	for part: Variant in _in[body]:
		if is_instance_valid(part) and part.layers == 1 << (INSIDE_OF - 1):
			part.layers = _in[body][part]
	_in.erase(body)


func _ask(target: Node3D, from: Vector3, reach: float) -> void:
	var query := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = reach
	query.shape = ball
	query.transform.origin = from
	query.collision_mask = BODIES
	var found := {}
	for hit in target.get_world_3d().direct_space_state.intersect_shape(query, 32):
		var body: Object = hit["collider"]
		if body != target and body.has_method("moving") and body.get("hull") is AABB and body.hull.size.x > NARROW:
			found[body] = _near.get(body, false)
	# (A train pulling out is no body any more, but still there.)
	for body: Variant in _near:
		if is_instance_valid(body) and _near[body]:
			found[body] = true
	_near = found


func _least(target: Node3D, from: Vector3, beside: Vector3, along: Vector3, back: float) -> float:
	var going: Vector3 = target.moving() if target.has_method("moving") else target.get("velocity")
	var others: Array[Node3D] = []
	for body: Variant in _near:
		if not is_instance_valid(body) or not body.is_inside_tree() or not body.is_visible_in_tree():
			continue
		if body.hull.has_point(body.global_transform.affine_inverse() * from):
			going = body.moving()  # (you are in it, or on its bed)
		else:
			others.append(body)
	var least := back
	for body in others:
		var stands := _before(body, from, along, back, going)
		if beside != from:
			stands = minf(stands, _before(body, beside, along, back, going))
		_near[body] = stands < back
		least = minf(least, stands)
	return least


## How far along the arm one vehicle is in the way (`back`: it is not).
func _before(body: Node3D, from: Vector3, along: Vector3, back: float, going: Vector3) -> float:
	var into := body.global_transform.affine_inverse()
	var a := into * from
	var b := into * (from + along * back)
	var box: AABB = body.hull
	# (With your back to it you stand within the margin: then there is less of one.)
	var middle := box.get_center()
	var away := maxf(absf(a.x - middle.x) - box.size.x * 0.5, absf(a.z - middle.z) - box.size.z * 0.5)
	var margin := clampf(away - 0.01, 0.0, MARGIN)
	box.position -= Vector3(margin, 0.0, margin)
	box.size += Vector3(margin, 0.0, margin) * 2.0
	var over := box
	over.size.y += OVER
	var past: Vector3 = into.basis * (going - body.moving())
	var given: bool = _near[body]
	var least := back
	for later: float in [0.0, SOON]:
		var one := a + past * later
		var other := b + past * later
		var met := over if over.has_point(other) else box
		var enters: Variant = met.intersects_segment(one, other)
		var leaves: Variant = met.intersects_segment(other, one)
		if enters == null or leaves == null or enters == one:
			continue
		if leaves != other and enters.distance_to(leaves) < (CORNER_STILL if given else CORNER):
			continue
		if given or met.has_point((enters + leaves) * 0.5 + past * PASSES):
			least = minf(least, one.distance_to(enters))
	return least
