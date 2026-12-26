extends MeshInstance3D
## Where a mission wants you: a ring of warm light on the ground that fades upwards. Seen
## from across the street, gone when you stand in it.

const TALL := 1.7
const SIDES := 40

var _time := 0.0
var _paint: StandardMaterial3D


func _init() -> void:
	name = "MissionMarker"
	mesh = _ring()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_paint = StandardMaterial3D.new()
	_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	_paint.vertex_color_use_as_albedo = true
	_paint.albedo_color = Color(1.0, 0.76, 0.3, 0.62)
	material_override = _paint
	visibility_range_end = 160.0


## An open tube of radius 1, bright at its foot and clear at its top.
static func _ring() -> ArrayMesh:
	var points := PackedVector3Array()
	var tints := PackedColorArray()
	var faces := PackedInt32Array()
	for k in SIDES + 1:
		var out := Vector3(cos(TAU * k / SIDES), 0.0, sin(TAU * k / SIDES))
		for level: Array in [[0.02, 0.9], [0.16, 0.5], [1.0, 0.0]]:
			points.append(out + Vector3.UP * level[0] * TALL)
			tints.append(Color(1, 1, 1, level[1]))
	for k in SIDES:
		for level in 2:
			var a := k * 3 + level
			faces.append_array(PackedInt32Array([a, a + 3, a + 1, a + 1, a + 3, a + 4]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = tints
	arrays[Mesh.ARRAY_INDEX] = faces
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return made


## Another color than a mission's.
func tint(color: Color) -> void:
	_paint.albedo_color = Color(color, _paint.albedo_color.a)


## at: on the ground, or Vector3.INF for nowhere. radius: how near is there.
func show_at(at: Vector3, radius: float) -> void:
	visible = at != Vector3.INF
	if visible:
		global_position = at
		scale = Vector3(radius, 1.0, radius)


func _process(delta: float) -> void:
	_time += delta
	_paint.albedo_color.a = 0.55 + 0.12 * sin(_time * 2.4)
