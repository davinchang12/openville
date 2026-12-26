extends Node3D
## A gate of a race in the air (core/races.gd): a hoop of sailcloth blown up like a tyre, that
## three balloons hold up and a bag of sand on a line keeps from drifting off. It stands on
## nothing and is in nobody's way: whoever flies into its side goes through the cloth.
##
## The colours say the same as those of the gates on the ground (core/race_gate.gd): the one to
## go through next is orange, the one after it pale, and the last of all chequered.

const Gate := preload("res://core/race_gate.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")
const Shapes := preload("res://core/shapes.gd")

const PANELS := 16
const PIECES := 3
const AROUND := 8
## How thick the hoop is at a seam and between two (m), and how far in from it its glow goes.
const THICK := Vector2(0.55, 0.78)
const GLOWS := 2.6
const BALLOONS := [-0.34, 0.0, 0.34]  # (rad off the top of it)
const LINE := 4.6
const BALLOON := 1.5
const SEEN := 1100.0
const SWAYS := 0.035  # rad

static var _made := {}  # [look, half] -> [the hoop, its glow]

var _hoop: MeshInstance3D
var _glow: MeshInstance3D
var _paint: StandardMaterial3D
var _look := ""
var _time := 0.0
var _at := Transform3D.IDENTITY


func _init() -> void:
	name = "RaceRing"
	_paint = StandardMaterial3D.new()
	_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	_paint.vertex_color_use_as_albedo = true
	_hoop = MeshInstance3D.new()
	_glow = MeshInstance3D.new()
	_glow.material_override = _paint
	for part: MeshInstance3D in [_hoop, _glow]:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.visibility_range_end = SEEN
		add_child(part)
	visible = false


## look: "next", "after" or "last". at: the middle of it, facing the way it is flown through.
## half: from there to the middle of the cloth (m).
func stand(at: Transform3D, half: float, look: String) -> void:
	visible = true
	_at = at
	global_transform = at
	if look == _look:
		return
	_look = look
	var key := [look, half]
	if not _made.has(key):
		_made[key] = [_cloth(half, look), _light(half)]
	_hoop.mesh = _made[key][0]
	_glow.mesh = _made[key][1]
	_paint.albedo_color = Color(Gate.AFTER if look == "after" else Gate.NEXT, 0.16 if look == "after" else 0.5)


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	global_transform = _at * Transform3D(Basis.from_euler(Vector3(sin(_time * 0.7) * 0.5, sin(_time * 0.45), 0.0) * SWAYS), Vector3(0.0, 0.25 * sin(_time * 0.9), 0.0))
	if _look != "after":
		_paint.albedo_color.a = 0.42 + 0.14 * sin(_time * 3.2)


## Inwards from the cloth, bright beside it and clear further in.
static func _light(half: float) -> ArrayMesh:
	const STEPS := 40
	var points := PackedVector3Array()
	var tints := PackedColorArray()
	var faces := PackedInt32Array()
	for k in STEPS + 1:
		var t := TAU * k / STEPS
		for edge: Vector2 in [Vector2(half - THICK.x, 0.75), Vector2(half - THICK.x - GLOWS, 0.0)]:
			points.append(Vector3(sin(t), cos(t), 0.0) * edge.x)
			tints.append(Color(1, 1, 1, edge.y))
		if k < STEPS:
			var a := k * 2
			faces.append_array(PackedInt32Array([a, a + 2, a + 1, a + 1, a + 2, a + 3]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = tints
	arrays[Mesh.ARRAY_INDEX] = faces
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return made


static func _cloth(half: float, look: String) -> Mesh:
	var batch := MeshBatcher.new()
	var color: Color = Gate.AFTER if look == "after" else Gate.NEXT
	var other: Color = Gate.INK if look == "last" else Gate.AFTER.darkened(0.12) if look == "after" else Gate.AFTER
	if look == "last":
		color = Gate.AFTER
	for panel in PANELS:
		var rings: Array[PackedVector3Array] = []
		for k in PIECES + 1:
			var share := float(k) / PIECES
			rings.append(_round(half, TAU * (panel + share) / PANELS, lerpf(THICK.x, THICK.y, sin(share * PI))))
		var tint := color if panel % 2 == 0 else other
		batch.put(Shapes.loft(rings, false, false), Transform3D(), tint, "light", MeshBatcher.MAIN, tint * 0.5)
	for angle: float in BALLOONS:
		var foot := Vector3(sin(angle), cos(angle), 0.0) * (half + THICK.x)
		var top := foot + Vector3(sin(angle) * 2.0, LINE, 0.0)
		batch.put(Shapes.loft(_line(foot, top)), Transform3D(), Gate.POLE, "metal")
		batch.put(Shapes.loft(_balloon(top)), Transform3D(), Gate.NEXT if angle != 0.0 else Gate.AFTER, "light", MeshBatcher.MAIN, Gate.NEXT * 0.35)
	var low := Vector3(0.0, -half - THICK.x, 0.0)
	batch.put(Shapes.loft(_line(low - Vector3(0.0, LINE * 0.6, 0.0), low)), Transform3D(), Gate.POLE, "metal")
	batch.put(Shapes.rounded_box(Vector3(0.6, 0.8, 0.6), 0.22), Transform3D(Basis.IDENTITY, low - Vector3(0.0, LINE * 0.6 + 0.35, 0.0)), Gate.INK, "cloth")
	var made := batch.build()
	var mesh := made.mesh
	made.free()
	return mesh


## Round the cloth, where the hoop is at an angle (0: at its right, then up and over).
static func _round(half: float, t: float, thick: float) -> PackedVector3Array:
	var out := Vector3(cos(t), sin(t), 0.0)
	var ring := PackedVector3Array()
	for k in AROUND:
		var a := TAU * k / AROUND
		ring.append(out * (half + sin(a) * thick) + Vector3(0.0, 0.0, cos(a) * thick))
	return ring


static func _line(from: Vector3, to: Vector3) -> Array[PackedVector3Array]:
	return [Gate._hoop(from, 0.035, 5), Gate._hoop(to, 0.035, 5)]


## A balloon by its knot.
static func _balloon(knot: Vector3) -> Array[PackedVector3Array]:
	var rings: Array[PackedVector3Array] = []
	for level: Vector2 in [Vector2(0.0, 0.05), Vector2(0.12, 0.2), Vector2(0.45, 0.62), Vector2(0.95, 0.94), Vector2(1.4, 1.0), Vector2(1.85, 0.86), Vector2(2.2, 0.52), Vector2(2.34, 0.14)]:
		rings.append(Gate._hoop(knot + Vector3.UP * level.x * BALLOON, level.y * BALLOON, 12))
	return rings
