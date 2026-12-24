extends Node3D
## The sea floor round whoever is under water. The ground's own tiles leave it out, because
## the sea is not see-through from above (core/terrain_tile.gd); down there it is laid out
## square by square from the nearest on, a few points a frame, on the same grid as the faces
## a diver touches down on.

const Tile := preload("res://core/terrain_tile.gd")
const CELL := 4.0  # m, as the ground close by has it
const CELLS := 8
const SQUARE := CELL * CELLS
## No further than the water lets anyone see, and dropped this far off (m).
const SEEN := 58.0
const DROPPED := 120.0
const ROWS := 2  # of points a frame

var _gen: RefCounted
var _squares := {}  # Vector2i -> MeshInstance3D, or null where all of it is drawn already
var _paint: ShaderMaterial
var _now := Vector2i.ZERO  # the one being worked out
var _heights := PackedFloat32Array()  # its points so far, with one more all round


func setup(gen: RefCounted) -> void:
	_gen = gen
	_paint = ShaderMaterial.new()
	_paint.shader = preload("res://core/sea_bed.gdshader")
	_paint.set_shader_parameter(&"surface", gen.sea_level)
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	noise.frequency = 0.035
	noise.seed = 5
	var net := NoiseTexture2D.new()
	net.width = 256
	net.height = 256
	net.seamless = true
	net.invert = true
	net.generate_mipmaps = true
	net.noise = noise
	_paint.set_shader_parameter(&"net", net)


## A step further with what is to be seen from `at`. Call it every frame somebody is in the
## water, before they dive too: then it lies there when they do.
func lay_round(at: Vector3) -> void:
	if _heights.is_empty():
		var next := _nearest_missing(at)
		if next == Vector2i.MAX:
			return
		_now = next
	var wide := CELLS + 3
	for row in ROWS:
		var j := _heights.size() / wide - 1
		for i in wide:
			_heights.append(_gen.height(_now.x * SQUARE + (i - 1) * CELL, _now.y * SQUARE + j * CELL))
		if _heights.size() >= wide * wide:
			_squares[_now] = _build()
			_heights.clear()
			_drop_beyond(at)
			return


func _middle(square: Vector2i) -> Vector2:
	return (Vector2(square) + Vector2.ONE * 0.5) * SQUARE


func _nearest_missing(at: Vector3) -> Vector2i:
	var here := Vector2(at.x, at.z)
	var best := Vector2i.MAX
	var least := SEEN + SQUARE * 0.5
	var around := ceili(SEEN / SQUARE)
	var own := Vector2i((here / SQUARE).floor())
	for x in range(-around, around + 1):
		for z in range(-around, around + 1):
			var square := own + Vector2i(x, z)
			var far := _middle(square).distance_to(here)
			if far < least and not _squares.has(square):
				least = far
				best = square
	return best


func _drop_beyond(at: Vector3) -> void:
	for square: Vector2i in _squares.keys():
		if _middle(square).distance_to(Vector2(at.x, at.z)) > DROPPED:
			if _squares[square]:
				_squares[square].queue_free()
			_squares.erase(square)


## Only the cells the ground itself leaves out, so the two meet and never lie on each other.
func _build() -> MeshInstance3D:
	var wide := CELLS + 3
	var drawn_to: float = _gen.sea_level - Tile.UNSEEN_DEPTH
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	for j in CELLS + 1:
		for i in CELLS + 1:
			var n := (j + 1) * wide + i + 1
			points.append(Vector3(i * CELL, _heights[n], j * CELL))
			normals.append(Vector3(_heights[n - 1] - _heights[n + 1], 2.0 * CELL, _heights[n - wide] - _heights[n + wide]).normalized())
	var indices := PackedInt32Array()
	for j in CELLS:
		for i in CELLS:
			var a := j * (CELLS + 1) + i
			var c := a + CELLS + 1
			if maxf(maxf(points[a].y, points[a + 1].y), maxf(points[c].y, points[c + 1].y)) <= drawn_to:
				indices.append_array([a, a + 1, c, a + 1, c + 1, c])
	if indices.is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var square := MeshInstance3D.new()
	square.mesh = mesh
	square.material_override = _paint
	square.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	square.position = Vector3(_now.x * SQUARE, 0.0, _now.y * SQUARE)
	add_child(square)
	return square
