extends RefCounted
## The land as it is seen from afar, all of it: how high it is and what it is made of at a point
## every `step` metres, and which cells between those show. That is the same each time
## (core/worked_out.gd). Out of it the far tiles of core/terrain.gd come in no time.

const TerrainTile := preload("res://core/terrain_tile.gd")
const WorkedOut := preload("res://core/worked_out.gd")

var _first: Vector2i
var _across: int  # tiles
var _cells: int  # to a side of a tile
var _step: float
var _strides: Array
var _skirt: float
## One value for each point there is to a side of the land and one more all round, for the normals.
var _heights := PackedFloat32Array()
var _made_of := PackedColorArray()  # (none all round)
var _seen := PackedByteArray()  # by cells
var _whole: Array[PackedInt32Array] = []  # the triangles of a tile that shows everywhere


## A tile as TerrainTile has it, with only what is drawn.
class FarTile extends RefCounted:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices: Array[PackedInt32Array] = []
	var is_whole := false  # all of its cells show


func _init(gen: RefCounted, first: Vector2i, across: int, size: float, cells: int, strides: Array, skirt: float) -> void:
	_first = first
	_across = across
	_cells = cells
	_step = size / cells
	_strides = strides
	_skirt = skirt
	var kept: Dictionary = WorkedOut.of(&"far land", gen.about, _work_out.bind(gen, size))
	var points := across * cells + 3
	_heights = _unpacked(kept["heights"], points, Image.FORMAT_RH, Image.FORMAT_RF).to_float32_array()
	_made_of = _unpacked(kept["made_of"], points - 2, Image.FORMAT_RGBA8, Image.FORMAT_RGBAF).to_color_array()
	_seen = kept["seen"]


static func _unpacked(bytes: PackedByteArray, side: int, from: Image.Format, to: Image.Format) -> PackedByteArray:
	var image := Image.create_from_data(side, side, false, from, bytes)
	image.convert(to)
	return image.get_data()


func _work_out(gen: RefCounted, size: float) -> Dictionary:
	var points := _across * _cells + 3
	var heights := Image.create(points, points, false, Image.FORMAT_RH)
	var made_of := Image.create(points - 2, points - 2, false, Image.FORMAT_RGBA8)
	var seen := PackedByteArray()
	seen.resize(_across * _cells * _across * _cells)
	for ix in _across:
		for iz in _across:
			var tile := TerrainTile.new(gen, _first + Vector2i(ix, iz), size, _cells, [1], _skirt, false)
			tile.advance()
			if tile.indices[0].is_empty():
				continue
			var corner := Vector2i(ix, iz) * _cells
			for j in _cells + 3:
				for i in _cells + 3:
					heights.set_pixel(corner.x + i, corner.y + j, Color(tile._heights[j * (_cells + 3) + i], 0, 0))
			for j in _cells + 1:
				for i in _cells + 1:
					made_of.set_pixel(corner.x + i, corner.y + j, tile.colors[j * (_cells + 1) + i])
			for j in _cells:
				for i in _cells:
					seen[(corner.y + j) * _across * _cells + corner.x + i] = tile._seen[j * _cells + i]
	return {"heights": heights.get_data(), "made_of": made_of.get_data(), "seen": seen}


## The tile there, or null where there is nothing to see of it.
func tile(key: Vector2i) -> FarTile:
	var corner := (key - _first) * _cells
	var seen := PackedByteArray()
	for j in _cells:
		var from := (corner.y + j) * _across * _cells + corner.x
		seen.append_array(_seen.slice(from, from + _cells))
	var showing := seen.count(1)
	if showing == 0:
		return null
	var out := FarTile.new()
	var across := _across * _cells + 3
	var up := 2.0 * _step
	var x0 := (key.x * _cells) * _step
	for j in _cells + 1:
		var z := (key.y * _cells + j) * _step
		var at := (corner.y + j + 1) * across + corner.x + 1
		for i in _cells + 1:
			out.verts.append(Vector3(x0 + i * _step, _heights[at], z))
			out.normals.append(Vector3(_heights[at - 1] - _heights[at + 1], up, _heights[at - across] - _heights[at + across]).normalized())
			at += 1
		var from := (corner.y + j) * (across - 2) + corner.x
		out.colors.append_array(_made_of.slice(from, from + _cells + 1))
	for side in 4:
		for t in _cells + 1:
			var top := TerrainTile.on_side(side, t, _cells)
			out.verts.append(out.verts[top] - Vector3(0, _skirt, 0))
			out.normals.append(out.normals[top])
			out.colors.append(out.colors[top])
	if showing < _cells * _cells:
		out.indices = TerrainTile.triangles(seen, _cells, _strides)
	else:
		if _whole.is_empty():
			_whole = TerrainTile.triangles(seen, _cells, _strides)
		out.indices = _whole
		out.is_whole = true
	return out
