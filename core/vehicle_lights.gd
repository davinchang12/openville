extends Node3D
## Brake, reverse and turn-signal lights for any vehicle model, plus a headlight beam for
## the car the player drives at night.
##
## They are the model's own lamps (the marks with the role "tail_lamp" and "head_lamp"). The
## tail lamps get their own material so they can flare when braking. A signal is the lamps
## of its side, front and rear, lit amber, and the reverse lights are the tail lamps' inner
## part lit white. A lamp in the middle (a scooter's) has no side: there the signals stick
## out on stalks.

const SIGNAL_COLOR := Color(1.0, 0.62, 0.1)
const BLINK_HZ := 1.6
const BRAKE_GLOW := 9.0
## What there is of green and blue in a tail lamp's light, of what is in the lamp's own color:
## as bright as it gets, more of them would make it white.
const RED_ONLY := 0.1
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

## Somebody is at the wheel: after dark, and where one sees badly, its lamps light the road
## (core/night_lights.gd draws what they throw).
var lit := false:
	set(value):
		lit = value
		if _model:
			_model.dark = not value
var _model: Node3D
## How strong a tail lamp is when they brake, against when they do not.
const BRAKING := 3.2

## The lamps that are broken: ["head_lamp" or "tail_lamp", side] (core/vehicle_wear.gd).
var out: Array = []
var _brake_materials: Array[StandardMaterial3D] = []
var _left: Array[MeshInstance3D] = []
var _right: Array[MeshInstance3D] = []
var _reverse: Array[MeshInstance3D] = []
var _blink := 0.0
var _held_dir := 0
var _hold := 0.0
var _spot: SpotLight3D
var _lit_now := -1  # which lamps are lit (a bit each for left, right and reverse), and how many are broken
var _glow_now := -1.0
## Its lamps in pairs, those ahead and those behind: how far apart (half), how high and how far along.
var _pairs := {"head_lamp": Vector3.ZERO, "tail_lamp": Vector3.ZERO}
var _of_each := {"head_lamp": 0, "tail_lamp": 0}  # how many there are


func setup(model: Node3D) -> void:
	name = "Lights"
	_model = model
	_model.dark = not lit
	var bounds: AABB = model.get_meta("aabb")
	if model.brake_lamps:
		var own: StandardMaterial3D = model.brake_lamps.material_override.duplicate()
		own.emission = Color(own.emission.r, own.emission.g * RED_ONLY, own.emission.b * RED_ONLY)
		model.brake_lamps.material_override = own
		_brake_materials.append(own)
	for side in [-1, 1]:
		var signals := _left if side < 0 else _right
		for role in ["head_lamp", "tail_lamp"]:
			var lamp: Mesh = model.cover(role, side)
			if lamp:
				var middle := lamp.get_aabb().get_center()
				_pairs[role] += Vector3(absf(middle.x), middle.y, middle.z)
				_of_each[role] += 1
			if lamp and bounds.size.x > 1.0:
				signals.append(_lit(lamp, SIGNAL_COLOR))
				signals[-1].set_meta("lamp", [role, side])
		var reverse: Mesh = model.cover("reverse_lamp", side)
		if reverse and bounds.size.x > 1.0:
			_reverse.append(_lit(reverse, Color(1, 1, 0.95)))
			_reverse[-1].set_meta("lamp", ["tail_lamp", side])
		if signals.is_empty():
			for z in [bounds.position.z + 0.12, bounds.end.z - 0.05]:
				var stalk := BoxMesh.new()
				stalk.size = Vector3(0.1, 0.07, 0.07)
				signals.append(_lit(stalk, SIGNAL_COLOR))
				signals[-1].position = Vector3(side * 0.2, 0.78, z)


## Are its lamps on, if it is dark enough for them?
func is_lit() -> bool:
	return lit and is_visible_in_tree()


## Its headlamps as core/night_lights.gdshader has them: how far apart (half), how high, how far
## along, how strong. (Less than nothing: they are your own. The spotlight shows what stands before
## you, but falls on the road too flat to light it.)
func ahead() -> Color:
	return _pack("head_lamp", -1.0 if _spot and _spot.visible else 1.0)


func behind() -> Color:
	return _pack("tail_lamp", BRAKING if braking else 1.0)


func _pack(role: String, strong: float) -> Color:
	var many: int = _of_each[role]
	if many == 0:
		return Color(0, 0, 0, 0)
	var middle: Vector3 = _pairs[role] / many
	if not out.is_empty():
		strong *= 1.0 - float(int(out.has([role, -1])) + int(out.has([role, 1]))) / 2.0
	return Color(middle.x, middle.y, middle.z, strong)


func _is_out(lamp: MeshInstance3D) -> bool:
	return not out.is_empty() and out.has(lamp.get_meta("lamp", []))


static var _glows := {}

## A lamp's shape over the lamp itself, shown while it is lit.
func _lit(mesh: Mesh, color: Color) -> MeshInstance3D:
	if not _glows.has(color):
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.albedo_color = color
		_glows[color] = glow
	var lamp := MeshInstance3D.new()
	lamp.mesh = mesh
	lamp.material_override = _glows[color]
	lamp.visible = false
	lamp.visibility_range_end = 120.0
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lamp)
	return lamp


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
	var left := (_held_dir < 0 or hazards) and on
	var right := (_held_dir > 0 or hazards) and on
	# (Mostly nothing has changed, and to set a material's value again is not free.)
	var lit_now := int(left) + 2 * int(right) + 4 * int(reversing) + 8 * out.size()
	if lit_now != _lit_now:
		_lit_now = lit_now
		for lamp in _left:
			lamp.visible = left and not _is_out(lamp)
		for lamp in _right:
			lamp.visible = right and not _is_out(lamp)
		for lamp in _reverse:
			lamp.visible = reversing and not _is_out(lamp)
	var glow: float = BRAKE_GLOW if braking else Materials.lamp_energy(maxf(Materials.night, Materials.gloom * 0.7) if lit else 0.0)
	if glow != _glow_now:
		_glow_now = glow
		for m in _brake_materials:
			m.emission_energy_multiplier = glow
	if beam or _spot:
		_update_beam()


## Shows what is on now and rests, unless something blinks. (Whoever says so says it again.)
func nap() -> void:
	if visible:
		_process(0.0)
		set_process(hazards or _hold > 0.0)


## One spotlight for the player's car after dark (lights are costly: only one car gets it).
func _update_beam() -> void:
	var want := beam and Materials.night > 0.35 and not (out.has(["head_lamp", -1]) and out.has(["head_lamp", 1]))
	if want and _spot == null:
		_spot = SpotLight3D.new()
		_spot.position = Vector3(0, 0.75, -2.0)
		_spot.rotation.x = deg_to_rad(-8)
		_spot.spot_range = 40.0
		_spot.spot_angle = 32.0
		_spot.light_energy = 3.0
		_spot.light_specular = 0.0  # (what a wet road shows of the lamps is drawn: core/night_lights.gdshader)
		_spot.spot_angle_attenuation = 1.7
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
