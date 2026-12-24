extends Node3D
## A gate on a race's course (core/races.gd): two tall flags on floats, one to each side of
## the line, and a low band of light between them. It stands on a road, a beach or the
## water. The one to go through next burns orange, the one after it is pale, and the last of
## all is chequered.

const MeshBatcher := preload("res://core/mesh_batcher.gd")
const Shapes := preload("res://core/shapes.gd")

const NEXT := Color("ff9a3d")
const AFTER := Color("f3ead6")
const INK := Color("20242b")
const POLE := Color("c9cdd0")
const TALL := 4.1
const FOOT := 0.55
const ROWS := 14
const COLUMNS := 3
const BAND := 1.5
const SEEN := 420.0

static var _flags := {}  # look -> Mesh
static var _band_mesh: ArrayMesh

var _pair: Array[MeshInstance3D] = []
var _band: MeshInstance3D
var _paint: StandardMaterial3D
var _look := ""
var _time := 0.0


func _init() -> void:
	name = "RaceGate"
	for k in 2:
		var flag := MeshInstance3D.new()
		flag.visibility_range_end = SEEN
		flag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(flag)
		_pair.append(flag)
	_paint = StandardMaterial3D.new()
	_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	_paint.vertex_color_use_as_albedo = true
	_band = MeshInstance3D.new()
	if _band_mesh == null:
		_band_mesh = _light_band()
	_band.mesh = _band_mesh
	_band.material_override = _paint
	_band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_band.visibility_range_end = SEEN
	add_child(_band)
	visible = false


## look: "next", "after" or "last". at: the middle of the way there, facing along it.
## half: how far to each side the flags stand (m).
func stand(at: Transform3D, half: float, look: String) -> void:
	visible = true
	global_transform = at
	if look != _look:
		_look = look
		if not _flags.has(look):
			_flags[look] = _flag(AFTER if look == "after" else NEXT, look == "last")
		for flag in _pair:
			flag.mesh = _flags[look]
		_paint.albedo_color = Color(AFTER if look == "after" else NEXT, 0.2 if look == "after" else 0.6)
	_pair[0].transform = Transform3D(Basis.IDENTITY, Vector3(-half, 0.0, 0.0))
	_pair[1].transform = Transform3D(Basis(Vector3.UP, PI), Vector3(half, 0.0, 0.0))
	_band.transform = Transform3D(Basis.from_scale(Vector3(half * 2.0, 1.0, 1.0)), Vector3.ZERO)


func _process(delta: float) -> void:
	if visible and _look != "after":
		_time += delta
		_paint.albedo_color.a = 0.5 + 0.16 * sin(_time * 3.2)


## A strip across, bright at its foot and clear at its top.
static func _light_band() -> ArrayMesh:
	var points := PackedVector3Array()
	var tints := PackedColorArray()
	var faces := PackedInt32Array()
	for level: Array in [[0.02, 0.8], [0.12, 0.42], [1.0, 0.0]]:
		for x: float in [-0.5, 0.5]:
			points.append(Vector3(x, level[0] * BAND, 0.0))
			tints.append(Color(1, 1, 1, level[1]))
	for k in 2:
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


## Where the mast is at a height: straight up, and over in a bow at the top.
static func _mast(y: float) -> float:
	return pow(maxf(y - 2.4, 0.0) / 1.7, 2.0) * 0.75


## A flag on its float: +X is where the cloth flies.
static func _flag(color: Color, chequered: bool) -> Mesh:
	var batch := MeshBatcher.new()
	var body: Array[PackedVector3Array] = []
	for level: Array in [[0.0, 0.34], [0.06, 0.46], [0.3, 0.5], [0.46, 0.36], [0.5, 0.12]]:
		body.append(_hoop(Vector3(0, level[0], 0), level[1], 18))
	batch.put(Shapes.loft(body), Transform3D(), color, "paint")
	var mast: Array[PackedVector3Array] = []
	for k in 11:
		var y := 0.4 + (TALL - 0.4) * k / 10.0
		mast.append(_hoop(Vector3(_mast(y), y, 0), lerpf(0.045, 0.02, k / 10.0), 8))
	batch.put(Shapes.loft(mast), Transform3D(), POLE, "metal")
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var tints := PackedColorArray()
	for row in ROWS:
		for column in COLUMNS:
			var corners: Array[Vector3] = []
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var share := float(row + corner.y) / ROWS
				var y := lerpf(FOOT + 0.25, TALL, share)
				var wide := 0.95 * sqrt(maxf(1.0 - pow(share, 3.0), 0.0))
				var out := float(column + corner.x) / COLUMNS
				corners.append(Vector3(_mast(y) + 0.04 + wide * out, y, 0.09 * sin(out * PI * 1.4 + share * 3.0) * out))
			var tint := color
			if chequered:
				tint = AFTER if (row / 2 + column) % 2 == 0 else INK
			for side: Array in [[0, 1, 2, 0, 2, 3], [0, 2, 1, 0, 3, 2]]:
				var facing := Vector3(0, 0, -1.0 if side[1] == 1 else 1.0)
				for k: int in side:
					points.append(corners[k])
					normals.append(facing)
					tints.append(tint)
	batch.put([points, normals, tints], Transform3D(), color, "light", MeshBatcher.MAIN, color * 0.55)
	var made := batch.build()
	var mesh := made.mesh
	made.free()
	return mesh


## A ring lying flat, the way round Shapes.loft wants it for rings that go up.
static func _hoop(middle: Vector3, radius: float, points: int) -> PackedVector3Array:
	var ring := PackedVector3Array()
	for k in points:
		var a := TAU * k / points
		ring.append(middle + Vector3(sin(a), 0.0, cos(a)) * radius)
	return ring
