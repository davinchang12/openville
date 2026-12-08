extends Node3D
## Brake, reverse and turn-signal lights for any vehicle model, plus a headlight beam for
## the car the player drives at night.
##
## The brake lights are the model's own tail lights: parts with material "light", colour
## "red", in the rear part of the model and below 1.2 m (so a police light bar doesn't
## count). They get their own material so they can flare when braking. Signals (amber, at
## the four corners) and reverse lights (white, at the back) are small boxes added here, so
## no vehicle file needs to change.

const SIGNAL_COLOR := Color(1.0, 0.62, 0.1)
const BLINK_HZ := 1.6
const BRAKE_GLOW := 9.0
## A turn signal keeps blinking this long after the wheel straightens.
const SIGNAL_HOLD := 0.6

var braking := false
var reversing := false
## -1 left, 0 off, +1 right.
var signal_dir := 0
## Both sides blinking: the hazard lights (a car's alarm going off).
var hazards := false
## The car the player drives: a headlight beam after dark.
var beam := false

var _brake_materials: Array[StandardMaterial3D] = []
var _left: Array[MeshInstance3D] = []
var _right: Array[MeshInstance3D] = []
var _reverse: Array[MeshInstance3D] = []
var _blink := 0.0
var _held_dir := 0
var _hold := 0.0
var _spot: SpotLight3D


func setup(model: Node3D, def: Dictionary) -> void:
	name = "Lights"
	var parts: Array = def.get("model", {}).get("parts", [])
	var bounds: AABB = model.get_meta("aabb")
	var tail_y := 0.7
	for i in mini(parts.size(), model.get_child_count()):
		var part: Dictionary = parts[i]
		var offset := Content.vec3(part.get("offset", [0, 0, 0]))
		var rear := offset.z > bounds.end.z * 0.6
		if String(part.get("material", "")) == "light" and String(part.get("color", "")) == "red" and rear and offset.y < 1.2:
			var mi := model.get_child(i) as MeshInstance3D
			var own: StandardMaterial3D = mi.material_override.duplicate()
			mi.material_override = own
			_brake_materials.append(own)
			tail_y = offset.y
	var half_x := bounds.size.x * 0.5 - 0.06
	var narrow := bounds.size.x < 1.0  # scooters and bikes: signals stick out on stalks
	if narrow:
		half_x = 0.32
	for front in [true, false]:
		var z := bounds.position.z - 0.02 if front else bounds.end.z + 0.02
		var y := tail_y if not front else maxf(0.55, tail_y - 0.05)
		for dir in [-1, 1]:
			var lamp := _box(Vector3(0.2, 0.12, 0.05), Vector3(dir * half_x, y + 0.12, z), SIGNAL_COLOR)
			(_left if dir < 0 else _right).append(lamp)
	if not narrow:
		for dir in [-1, 1]:
			_reverse.append(_box(Vector3(0.12, 0.08, 0.04), Vector3(dir * 0.3, tail_y, bounds.end.z + 0.02), Color(1, 1, 0.95)))


func _box(size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mi.material_override = mat
	mi.position = pos
	mi.visible = false
	mi.visibility_range_end = 120.0
	add_child(mi)
	return mi


func _process(delta: float) -> void:
	_blink += delta
	if signal_dir != 0:
		_held_dir = signal_dir
		_hold = SIGNAL_HOLD
	else:
		_hold -= delta
		if _hold <= 0.0:
			_held_dir = 0
	var on := fmod(_blink * BLINK_HZ, 1.0) < 0.5
	for lamp in _left:
		lamp.visible = (_held_dir < 0 or hazards) and on
	for lamp in _right:
		lamp.visible = (_held_dir > 0 or hazards) and on
	for lamp in _reverse:
		lamp.visible = reversing
	var tail := 0.3 + Materials.night * 2.5
	for m in _brake_materials:
		m.emission_energy_multiplier = BRAKE_GLOW if braking else tail
	_update_beam()


## One spotlight for the player's car after dark (lights are costly: only one car gets it).
func _update_beam() -> void:
	var want := beam and Materials.night > 0.35
	if want and _spot == null:
		_spot = SpotLight3D.new()
		_spot.position = Vector3(0, 0.75, -2.0)
		_spot.rotation.x = deg_to_rad(-8)
		_spot.spot_range = 40.0
		_spot.spot_angle = 32.0
		_spot.light_energy = 3.0
		_spot.light_color = Color(1.0, 0.95, 0.85)
		add_child(_spot)
	if _spot:
		_spot.visible = want


## The way the signals are blinking: -1 left, +1 right, 0 off.
func signalling() -> int:
	return _held_dir


## Is any signal lamp lit right now (for tests).
func signal_lit() -> int:
	for lamp in _left:
		if lamp.visible:
			return -1
	for lamp in _right:
		if lamp.visible:
			return 1
	return 0


func brake_glow() -> float:
	return _brake_materials[0].emission_energy_multiplier if not _brake_materials.is_empty() else 0.0
