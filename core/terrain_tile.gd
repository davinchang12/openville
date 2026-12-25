extends RefCounted
## One tile of the ground being worked out: its points, which of its cells can be seen, the
## faces you stand on, and where plants grow. It touches no node, so a worker thread can do
## it whole; where there are no threads (the browser) the game does a few pieces a frame.
## See advance().

const GroundShade := preload("res://core/ground_shade.gd")

## The sea is not see-through: ground this far under its surface is never drawn (m).
const UNSEEN_DEPTH := 0.5
const PLANT_SPACING := 9.0
## Plants are drawn in squares, this many to a tile's side. Every square in sight is a draw
## for each kind in it: smaller ones cost more draws than they save triangles.
const PLANT_SQUARES := 2
## How far the shade under a plant reaches from its trunk (m), and how far off it is seen.
const PLANT_SHADES := {"palm": 1.9, "tree": 3.3, "mangrove": 3.2}
const SHADES_FAR := 200.0

## Into how many pieces a row goes where every point of it takes long.
const PIECES := 4

enum { HEIGHTS, POINTS, CELLS, PLANTS, DONE }

var key: Vector2i
var verts := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
## One list of triangles for each of `strides`: every cell, every second one, ...
var indices: Array[PackedInt32Array] = []
var faces := PackedVector3Array()
## kind -> one buffer for each square of the tile, as MultiMesh.buffer wants it (16 numbers
## a plant: where it stands, and its own shade of the plant's color).
var plants: Dictionary = {}
## One buffer for each square, of the shade under its plants (ground_shade.gd).
var shades: Array[PackedFloat32Array] = []

var _gen: RefCounted
var _size: float
var _cells: int
var _step: float
var _strides: Array
var _skirt: float
var _solid: bool
var _heights := PackedFloat32Array()
## For each of them: it is on the level floor well inside the city, which has streets of its
## own on it. There is next to nothing to work out there, and nothing to see.
var _floor := PackedByteArray()
var _gaps := PackedFloat64Array()  # how far from the city, at each of the heights
var _highest := -INF
var _seen := PackedByteArray()
var _rng := RandomNumberGenerator.new()
var _stage := HEIGHTS
var _row := 0


## `strides`: how many cells go into one, for each version of the tile, finest first.
## `skirt`: how far its edge hangs down, so nothing shows between it and a coarser
## neighbour. `solid`: with the faces you stand on, and the plants.
func _init(gen: RefCounted, p_key: Vector2i, size: float, cells: int, strides: Array, skirt: float, solid: bool) -> void:
	key = p_key
	# (Every point that is asked about: one more all round for the normals, plants look 2 m on.)
	_gen = gen.around(Rect2(Vector2(key) * size, Vector2.ONE * size).grow(size / cells + 2.0))
	_size = size
	_cells = cells
	_step = size / cells
	_strides = strides
	_skirt = skirt
	_solid = solid
	_heights.resize((cells + 3) * (cells + 3))  # one extra on every side, for the normals
	_gaps.resize(_heights.size())
	_floor.resize(_heights.size())
	_floor.fill(0)
	_seen.resize(cells * cells)
	_seen.fill(0)
	for stride in strides:
		indices.append(PackedInt32Array())


## Would it be the same worked out again? (What is kept clear of plants is known late.)
func is_as_it_would_be(gen: RefCounted) -> bool:
	return is_same(_gen.bare, gen.bare)


## Works until it is done (true) or, given one, until this time (Time.get_ticks_usec()).
func advance(until := 0) -> bool:
	while _stage != DONE:
		match _stage:
			HEIGHTS:
				_heights_of(_row / PIECES, _row % PIECES)
				if _next_row((_cells + 3) * PIECES) and _highest < _gen.sea_level - UNSEEN_DEPTH and not _solid:
					_stage = DONE  # all of it under the sea
			POINTS:
				_row_of_points(_row)
				if _next_row(_cells + 1):
					_hang_skirt()
			CELLS:
				_row_of_cells(_row)
				if _next_row(_cells):
					_close_up()
					if not _solid:
						_stage = DONE
			PLANTS:
				_plants_of(_row / PIECES, _row % PIECES)
				_next_row(int(_size / PLANT_SPACING) * PIECES)
		if until > 0 and Time.get_ticks_usec() >= until:
			break
	return _stage == DONE


func _next_row(rows: int) -> bool:
	_row += 1
	if _row < rows:
		return false
	_row = 0
	_stage += 1
	return true


func _heights_of(j: int, piece: int) -> void:
	var n := _cells + 3
	var z := key.y * _size + (j - 1) * _step
	var first := n * piece / PIECES
	var beyond := n * (piece + 1) / PIECES
	if _gen.is_floor(key.x * _size + (first - 1) * _step, key.x * _size + (beyond - 2) * _step, z):
		for i in range(first, beyond):
			_heights[j * n + i] = _gen.city_height
			_floor[j * n + i] = 1
		_highest = maxf(_highest, _gen.city_height)
		return
	for i in range(first, beyond):
		var h: float = _gen.height(key.x * _size + (i - 1) * _step, z)
		_heights[j * n + i] = h
		_gaps[j * n + i] = _gen.gap_was
		_highest = maxf(_highest, h)


func _row_of_points(j: int) -> void:
	var n := _cells + 3
	var z := key.y * _size + j * _step
	for i in _cells + 1:
		var at := (j + 1) * n + i + 1
		var h := _heights[at]
		if _floor[at]:
			verts.append(Vector3(key.x * _size + i * _step, h, z))
			normals.append(Vector3.UP)
			colors.append(_gen.PAVED)
			continue
		var normal := Vector3(_heights[at - 1] - _heights[at + 1], 2.0 * _step, _heights[at - n] - _heights[at + n]).normalized()
		var x := key.x * _size + i * _step
		verts.append(Vector3(x, h, z))
		normals.append(normal)
		colors.append(_gen.ground_color(x, z, h, (1.0 - normal.y) * 4.0, _gaps[at]))


## The four sides again (north, south, west, east), lower.
func _hang_skirt() -> void:
	for side in 4:
		for t in _cells + 1:
			var top := _on_side(side, t)
			verts.append(verts[top] - Vector3(0, _skirt, 0))
			normals.append(normals[top])
			colors.append(colors[top])


func _on_side(side: int, t: int) -> int:
	match side:
		0: return t
		1: return _cells * (_cells + 1) + t
		2: return t * (_cells + 1)
	return t * (_cells + 1) + _cells


func _row_of_cells(j: int) -> void:
	var size := _cells + 1
	var surface: float = _gen.sea_level - UNSEEN_DEPTH
	var city: Rect2 = _gen.city_rect
	var z := key.y * _size + j * _step
	var by_city: bool = z >= city.position.y and z + _step <= city.end.y
	var n := _cells + 3
	var level := -1  # where the floor in this row begins
	for i in _cells + 1:
		var at := (j + 1) * n + i + 1
		if i < _cells and _floor[at] and _floor[at + 1] and _floor[at + n] and _floor[at + n + 1]:
			if level < 0:
				level = i
			continue
		if level >= 0 and _solid:  # (two triangles for all of it)
			var from := verts[j * size + level]
			var to := verts[j * size + i]
			var below := Vector3(0, 0, _step)
			faces.append_array([from, to, from + below, to, to + below, from + below])
		level = -1
		if i == _cells:
			break
		var a := j * size + i
		var p := verts[a]
		var q := verts[a + 1]
		var r := verts[a + size]
		var s := verts[a + size + 1]
		if _solid:
			faces.append_array([p, q, r, q, s, r])
		# The city stands on a floor of its own.
		var under_city: bool = by_city and p.x >= city.position.x and q.x <= city.end.x and _gen.city_gap(p.x + _step * 0.5, z + _step * 0.5) < -_step * 0.72
		_seen[j * _cells + i] = int(not under_city and (p.y > surface or q.y > surface or r.y > surface or s.y > surface))
	for k in _strides.size():
		var stride: int = _strides[k]
		if (j + 1) % stride != 0:
			continue
		var top := (j + 1 - stride) * size
		for i in range(0, _cells, stride):
			if _any_seen(i, j + 1 - stride, stride):
				var a := top + i
				var c := a + size * stride
				indices[k].append_array([a, a + stride, c, a + stride, c + stride, c])


func _any_seen(i0: int, j0: int, stride: int) -> bool:
	for j in range(j0, j0 + stride):
		for i in range(i0, i0 + stride):
			if _seen[j * _cells + i]:
				return true
	return false


## The skirt's triangles, facing out of the tile.
func _close_up() -> void:
	var first := (_cells + 1) * (_cells + 1)
	for k in _strides.size():
		var stride: int = _strides[k]
		for side in 4:
			for t in range(0, _cells, stride):
				var across := 0 if side % 2 == 0 else _cells - stride
				if not (_any_seen(t, across, stride) if side < 2 else _any_seen(across, t, stride)):
					continue
				var hem := first + side * (_cells + 1) + t
				var a := _on_side(side, t)
				var b := _on_side(side, t + stride)
				if side == 0 or side == 3:
					indices[k].append_array([b, a, hem + stride, a, hem, hem + stride])
				else:
					indices[k].append_array([a, b, hem, b, hem + stride, hem])


## Where plants stand never changes: the dice are the tile's own, thrown in the same order.
func _plants_of(j: int, piece: int) -> void:
	if j == 0 and piece == 0:
		_rng.seed = hash(key)
	var n := int(_size / PLANT_SPACING)
	var first := n * piece / PIECES
	var beyond := n * (piece + 1) / PIECES
	if _gen.is_floor(key.x * _size + first * PLANT_SPACING, key.x * _size + beyond * PLANT_SPACING, key.y * _size + (j + 0.5) * PLANT_SPACING):
		for i in (beyond - first) * 2:
			_rng.randf()  # (the dice thrown for them all the same)
		return
	for i in range(first, beyond):
		var x := key.x * _size + (i + _rng.randf()) * PLANT_SPACING
		var z := key.y * _size + (j + _rng.randf()) * PLANT_SPACING
		var h: float = _gen.height(x, z)
		var gap: float = _gen.gap_was
		if _gen.vegetation(x, z, h, 0.0, gap) == "":
			continue  # (nor on a slope, and that takes two more heights to know)
		var rise_x: float = (_gen.height(x + 2.0, z) - h) * 0.5
		var rise_z: float = (_gen.height(x, z + 2.0) - h) * 0.5
		var slope := absf(rise_x) + absf(rise_z)
		var kind: String = _gen.vegetation(x, z, h, slope, gap)
		if kind == "" or (kind == "palm" and _rng.randf() > 0.25) or (kind == "mangrove" and _rng.randf() > 0.45):
			continue
		var turn := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.8, 1.25))
		_plant(kind, turn, Vector3(x, h - 0.2, z), Vector2(rise_x, rise_z))


func _plant(kind: String, turn: Basis, at: Vector3, rise: Vector2) -> void:
	if not plants.has(kind):
		var squares := []
		for k in PLANT_SQUARES * PLANT_SQUARES:
			squares.append(PackedFloat32Array())
		plants[kind] = squares
	# No two alike: a little taller or wider, yellower or bluer, by where they stand.
	var one := absf(fposmod(at.x * 0.731 + at.z * 0.379, 1.0))
	var two := absf(fposmod(at.x * 0.417 - at.z * 0.863, 1.0))
	var b := turn.scaled(Vector3(1.0, lerpf(0.88, 1.18, one), 1.0))
	var shade := lerpf(0.8, 1.12, two)
	var across := clampi(int((at.x / _size - key.x) * PLANT_SQUARES), 0, PLANT_SQUARES - 1)
	var down := clampi(int((at.z / _size - key.y) * PLANT_SQUARES), 0, PLANT_SQUARES - 1)
	var square := down * PLANT_SQUARES + across
	if shades.is_empty():
		shades.resize(PLANT_SQUARES * PLANT_SQUARES)
	var wide: float = PLANT_SHADES[kind] * turn.x.length()
	shades[square].append_array(GroundShade.patch(at + Vector3.UP * 0.25, Vector3(1, rise.x, 0) * wide * 0.15,
			Vector3(0, rise.y, 1) * wide * 0.15, wide * 0.85, 0.5, SHADES_FAR))
	plants[kind][square].append_array([
		b.x.x, b.y.x, b.z.x, at.x, b.x.y, b.y.y, b.z.y, at.y, b.x.z, b.y.z, b.z.z, at.z,
		shade * lerpf(0.9, 1.15, one), shade, shade * 0.95, 1.0])
