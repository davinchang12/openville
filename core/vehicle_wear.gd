extends RefCounted
## What is broken on a vehicle beyond its health: burst tyres, a tank with a hole in it,
## its glass, its lamps, and the bodywork (core/vehicle_body.gd). One of these belongs to a
## vehicle; what it means for the driving is the vehicle's business (core/vehicle.gd).

const LoosePanel := preload("res://core/loose_panel.gd")

## How hard a blow has to be (m/s into a wall) to bend the skin, to break the lamps and the
## glass at that end, and to tear off the bumper or the door it met.
const BENDS := 3.0
const BREAKS_LAMPS := 6.0
const TEARS_OFF := 9.0
const BREAKS_GLASS := 11.0

## The wheels (as in the model's `wheels`) with no air in them.
var tyres := {}
var leaking := false
var glass_broken := false
## The lamps that are out: ["head_lamp" or "tail_lamp", side].
var lamps_out: Array = []

var _vehicle: Node3D
var _model: Node3D
var _dead: Dictionary = {}  # lamp -> what is drawn over it


func setup(vehicle: Node3D, model: Node3D) -> void:
	_vehicle = vehicle
	_model = model


## A blow of `speed` m/s at `where`, pushing the metal along `way` (both in the world).
func blow(where: Vector3, way: Vector3, speed: float) -> void:
	if speed < BENDS:
		return
	var here := _model.global_transform.affine_inverse()
	var hull: AABB = _model.get_meta("aabb")
	var at := (here * where).clamp(hull.position, hull.end)
	at.y = clampf(at.y, 0.45, maxf(0.5, hull.end.y - 0.4))  # (a wall is met by the bumper, not by its foot)
	var push := here.basis * way
	push.y = 0.0
	_model.body.hit(at, push, speed)
	var end_on := absf(push.z) > absf(push.x)
	var side := -1 if at.x < 0.0 else 1
	if speed > BREAKS_LAMPS and end_on:
		var lamp := "head_lamp" if at.z < 0.0 else "tail_lamp"
		for s in ([-1, 1] if absf(at.x) < 0.35 * hull.size.x * 0.5 else [side]):
			put_out([lamp, s])
	if speed > TEARS_OFF:
		tear_off([("front_bumper" if at.z < 0.0 else "rear_bumper"), 0] if end_on else ["door", side])
	if speed > BREAKS_GLASS:
		break_glass()


## A panel comes off and falls on the road.
func tear_off(panel: Array) -> void:
	var mesh: ArrayMesh = _model.body.take_off(panel)
	if mesh:
		LoosePanel.drop(_vehicle, mesh, _model.global_transform, _vehicle.moving())


## The panels it still has.
func panels() -> Array:
	return Content.PANELS.keys().map(func(role: String) -> Array:
		return [[role, -1], [role, 1]] if Content.PANELS[role] else [[role, 0]]).reduce(
			func(all: Array, some: Array) -> Array: return all + some, []).filter(_model.body.has_piece)


func put_out(lamp: Array) -> void:
	if lamps_out.has(lamp):
		return
	var over: Mesh = _model.cover(lamp[0], lamp[1])
	if over == null:
		return
	lamps_out.append(lamp)
	var lights: Node3D = _vehicle.get("lights")
	if lights:
		lights.out = lamps_out
	var dead := MeshInstance3D.new()
	dead.mesh = over
	dead.material_override = Content.material("dark", "plastic")
	dead.visibility_range_end = Content.BRAKES_SEEN_UP_TO
	dead.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_model.add_child(dead)
	_dead[lamp] = dead


func break_glass(quietly := false) -> bool:
	if glass_broken or _model.glass == null:
		return false
	glass_broken = true
	_model.glass.visible = false
	if not quietly:
		Audio.play_at("sounds/glass_break.wav", _vehicle.global_position + Vector3.UP)
	return true


func burst(wheel: int) -> bool:
	if tyres.has(wheel) or wheel < 0 or wheel >= _model.wheels.size():
		return false
	tyres[wheel] = true
	_model.flatten(wheel)
	return true


func mend() -> void:
	for wheel: int in tyres:
		_model.flatten(wheel, false)
	tyres.clear()
	leaking = false
	glass_broken = false
	if _model.glass:
		_model.glass.visible = true
	for lamp in _dead:
		_dead[lamp].queue_free()
	_dead.clear()
	lamps_out.clear()
	_model.body.mend()


## What of a vehicle a point (in the world) is: for a shot that hit its box.
static func part_at(model: Node3D, where: Vector3) -> StringName:
	var at := model.global_transform.affine_inverse() * where
	if wheel_near(model, where, 1.15) >= 0:
		return &"tyre"
	var hull: AABB = model.get_meta("aabb")
	if at.y > hull.position.y + hull.size.y * 0.62 and model.glass != null:
		return &"glass"
	if at.z > hull.end.z - hull.size.z * 0.28 and at.y < hull.position.y + hull.size.y * 0.45:
		return &"tank"
	return &"body"


## The wheel whose tyre is at a point (within so many of its radius), or -1.
static func wheel_near(model: Node3D, where: Vector3, within: float) -> int:
	var at := model.global_transform.affine_inverse() * where
	var best := -1
	var least := INF
	for i in model.wheels.size():
		var center: Vector3 = model.wheels[i]["center"]
		var off := Vector2(at.z - center.z, at.y - center.y).length() / float(model.wheels[i]["radius"])
		var beside := absf(at.x - center.x) if model.wheels.size() > 2 else 0.0
		if off <= within and beside < 0.5 and off + beside < least:
			least = off + beside
			best = i
	return best


## How many things on it are broken or gone.
func pieces() -> int:
	return tyres.size() + lamps_out.size() + _model.body.off.size() + int(leaking) + int(glass_broken)


## For a save, and for the vehicle a car in traffic becomes: {} with nothing broken.
func to_dict() -> Dictionary:
	var out := {}
	if not _model.body.dents.is_empty():
		out["dents"] = _model.body.to_list()
	if not _model.body.off.is_empty():
		out["off"] = _model.body.off.duplicate(true)
	if not tyres.is_empty():
		out["tyres"] = tyres.keys()
	if leaking:
		out["leaking"] = true
	if glass_broken:
		out["glass"] = true
	if not lamps_out.is_empty():
		out["lamps"] = lamps_out.duplicate(true)
	return out


func from_dict(data: Dictionary) -> void:
	mend()
	if data.has("dents") or data.has("off"):
		_model.body.from_list(data.get("dents", []), data.get("off", []))
	for wheel in data.get("tyres", []):
		burst(int(wheel))
	leaking = bool(data.get("leaking", false))
	if data.get("glass", false):
		break_glass(true)
	for lamp: Array in data.get("lamps", []):
		put_out([String(lamp[0]), int(lamp[1])])
