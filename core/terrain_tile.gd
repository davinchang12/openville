extends RefCounted
## One tile of the ground being worked out: its points, which of its cells can be seen, the
## faces you stand on, and where plants grow. It touches no node, so a worker thread can do
## it whole; where there are no threads (the browser) the game does a few pieces a frame.
## See advance().

const GroundShade := preload("res://core/ground_shade.gd")
const SunShade := preload("res://core/sun_shade.gd")
const Plants := preload("res://core/plants.gd")
const Trunks := preload("res://core/trunks.gd")
const WorldGen := preload("res://core/world_gen.gd")

## The sea is not see-through: ground this far under its surface is never drawn (m).
const UNSEEN_DEPTH := 0.5
## Trees stand about so far apart (m), and there are so many places for one along a side.
const PLANT_SPACING := 9.0
## Plants close by are drawn in squares, this many to a tile's side, and those further off (all
## kinds in one draw) and their shade in larger ones. Every square in sight is a draw for each
## kind in it: smaller ones cost more draws than they save triangles.
const PLANT_SQUARES := 4
const FAR_SQUARES := 2
## How far off the shade under a plant is seen (m).
const SHADES_FAR := 200.0
## Nearer than this to the city no tree stands, and none in gardens this near a road (m).
const OFF_CITY := 25.0
const OFF_STREET := 13.0
## The pattern of stands goes over from one kind to the next this gently.
const STANDS_BLEND := 0.08

## How far a ramp reaches from its foot, and to either side (m).
const RAMP := Vector2(18.0, 4.0)

## Into how many pieces a row goes where every point of it takes long.
const PIECES := 4

enum { HEIGHTS, POINTS, KEEPS, CELLS, PLANTS, DONE }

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
## The same plants as they are drawn from afar, one buffer for each larger square: the kind is
## in the color's alpha (Plants.stand_in).
var stand_ins: Array[PackedFloat32Array] = []
## What of them is in the way (core/trunks.gd says how it is kept), by its cells: of trunks in every
## one they come near to, and of all plants in the one they stand in.
var trunks: Dictionary = {}
var standing: Dictionary = {}
## For what grows low (core/undergrowth.gd), four numbers for each cell's first corner: how high
## it is, how far off anything that is kept clear (m), how thick the wood is, and how wet it is
## (less than 0: how sandy). Empty where nothing grows at all.
var card := PackedFloat32Array()
## What of that there is in each square of the tile, so many to a side.
enum { HAS_GROUND = 1, HAS_WOOD = 2, HAS_MUD = 4, HAS_SAND = 8 }
const CARD_SQUARES := 8
var has := PackedByteArray()
## One buffer for each square, of the shade under its plants (ground_shade.gd).
var shades: Array[PackedFloat32Array] = []
## The crowns of its trees for the shade the sun throws (core/sun_shade.gd): chunk -> of each.
var crowns: Dictionary = {}

var _gen: RefCounted
var _piece: Rect2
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
var _lands := PackedFloat32Array()  # how much of it is land there, and how much marsh
var _marshes := PackedFloat32Array()
var _clear := PackedFloat32Array()  # at each point of the tile, how far off what is kept clear
var _grows := false  # anything at all
var _growers: Array[Array] = []
var _kinds: Array[Plants.Grower] = []
var _highest := -INF
var _seen := PackedByteArray()
var _rng := RandomNumberGenerator.new()
var _settled := 0  # so many places were kept clear in the whole world
var _stage := HEIGHTS
var _row := 0


## `strides`: how many cells go into one, for each version of the tile, finest first.
## `skirt`: how far its edge hangs down, so nothing shows between it and a coarser
## neighbour. `solid`: with the faces you stand on, and the plants.
func _init(gen: RefCounted, p_key: Vector2i, size: float, cells: int, strides: Array, skirt: float, solid: bool) -> void:
	key = p_key
	_settled = gen.keeps.size()
	# (Every point that is asked about: one more all round for the normals, plants look 2 m on.)
	_piece = Rect2(Vector2(key) * size, Vector2.ONE * size).grow(size / cells + 2.0)
	_gen = gen.around(_piece)
	_size = size
	_cells = cells
	_step = size / cells
	_strides = strides
	_skirt = skirt
	_solid = solid
	_heights.resize((cells + 3) * (cells + 3))  # one extra on every side, for the normals
	_gaps.resize(_heights.size())
	_lands.resize(_heights.size())
	_marshes.resize(_heights.size())
	if solid:
		_clear.resize((cells + 1) * (cells + 1))
		has.resize(CARD_SQUARES * CARD_SQUARES)
		_growers = Plants.growers()
		_kinds = Plants.kinds()
	_floor.resize(_heights.size())
	_floor.fill(0)
	_seen.resize(cells * cells)
	_seen.fill(0)
	for stride in strides:
		indices.append(PackedInt32Array())


## Would it be the same worked out again? (What is kept clear of plants is known late.)
func is_as_it_would_be(gen: RefCounted) -> bool:
	return is_same(_gen.bare, gen.bare) and _settled == gen.keeps.size() and _gen.cut.size() == gen.cut_in(_piece).size()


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
				_next_row(_cells + 1)
			KEEPS:
				if _row < _gen.keeps.size() and _solid:
					_keep_clear(_gen.keeps[_row])
				elif _row < _gen.keeps.size() + _gen.bare.size() and _solid:
					_keep_clear(_strip(_gen.bare[_row - _gen.keeps.size()], -4.0, RAMP.x, RAMP.y))
				if _next_row(_gen.keeps.size() + _gen.bare.size() if _solid else 0):
					_hang_skirt()
			CELLS:
				_row_of_cells(_row)
				if _solid:
					_row_of_card(_row)
				if _next_row(_cells):
					_close_up()
					for strip: Dictionary in _gen.bare if _solid else []:
						_keep_clear(_strip(strip, strip["from"], strip["to"], strip["wide"]))
					for one: WorldGen.Keep in _gen.cut if _solid else []:
						_keep_clear(one)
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
	_grows = true
	for i in range(first, beyond):
		var h: float = _gen.height(key.x * _size + (i - 1) * _step, z)
		_heights[j * n + i] = h
		_gaps[j * n + i] = _gen.gap_was
		_lands[j * n + i] = _gen.land_was
		_marshes[j * n + i] = _gen.marsh_was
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
			colors.append(Color(0.0, 0.0, 0.0, 0.0))
			if _solid:
				_clear[j * (_cells + 1) + i] = -100.0
			continue
		var normal := Vector3(_heights[at - 1] - _heights[at + 1], 2.0 * _step, _heights[at - n] - _heights[at + n]).normalized()
		var x := key.x * _size + i * _step
		verts.append(Vector3(x, h, z))
		normals.append(normal)
		var made_of: Color = _gen.makeup(x, z, h - _gen.sea_level, _gaps[at], _lands[at], _marshes[at])
		colors.append(made_of)
		if _solid:
			_clear[j * (_cells + 1) + i] = made_of.a * (WorldGen.OFF - WorldGen.ONTO) + WorldGen.ONTO


## Of the way over a ramp, from so far to so far along it. (Grass grows there but for under the
## ramp itself; no tree does.)
static func _strip(over: Dictionary, from: float, to: float, wide: float) -> WorldGen.Keep:
	return WorldGen.Keep.new(over["at"] + over["ahead"] * (from + to) * 0.5, over["ahead"], Vector2((to - from) * 0.5, wide), -INF)


## One of the places that are kept clear, for the points of the tile it reaches.
func _keep_clear(one: WorldGen.Keep) -> void:
	var corner := Vector2(key) * _size
	var low := ((one.at - corner - Vector2.ONE * one.far) / _step).ceil().max(Vector2.ZERO)
	var high := ((one.at - corner + Vector2.ONE * one.far) / _step).floor().min(Vector2.ONE * _cells)
	for j in range(int(low.y), int(high.y) + 1):
		for i in range(int(low.x), int(high.x) + 1):
			var at := j * (_cells + 1) + i
			var off := one.off(corner + Vector2(i, j) * _step)
			if off < _clear[at]:
				_clear[at] = off
			if one.worn > -INF:
				# (Trodden, never paved: what is paved there lies on the ground.)
				var worn := WorldGen.paved_as(maxf(off + 1.6 - one.worn, 0.0))
				if worn < colors[at].a:
					var made_of := colors[at]
					made_of.a = worn
					colors[at] = made_of


func _row_of_card(j: int) -> void:
	if not _grows:
		return
	var from := j * (_cells + 1)
	for at in range(from, from + _cells):
		var made_of := colors[at]
		card.append_array([verts[at].y, _clear[at], made_of.g, made_of.b - made_of.r])
		if _clear[at] > 0.0 and verts[at].y > _gen.sea_level - 1.0:
			has[j * CARD_SQUARES / _cells * CARD_SQUARES + (at - from) * CARD_SQUARES / _cells] |= HAS_GROUND | (HAS_WOOD if made_of.g > 0.2 else 0) | (HAS_MUD if made_of.b > 0.3 else 0) | (HAS_SAND if made_of.r > 0.25 else 0)


## The four sides again (north, south, west, east), lower.
func _hang_skirt() -> void:
	for side in 4:
		for t in _cells + 1:
			var top := on_side(side, t, _cells)
			verts.append(verts[top] - Vector3(0, _skirt, 0))
			normals.append(normals[top])
			colors.append(colors[top])


static func on_side(side: int, t: int, cells: int) -> int:
	match side:
		0: return t
		1: return cells * (cells + 1) + t
		2: return t * (cells + 1)
	return t * (cells + 1) + cells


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
		_add_row(indices[k], j, _strides[k], _seen, _cells)


## The triangles of the cells that show in the row that ends with row `j`, for one that is so many
## cells high.
static func _add_row(to: PackedInt32Array, j: int, stride: int, seen: PackedByteArray, cells: int) -> void:
	if (j + 1) % stride != 0:
		return
	var size := cells + 1
	var top := (j + 1 - stride) * size
	for i in range(0, cells, stride):
		if _any_seen(i, j + 1 - stride, stride, seen, cells):
			var a := top + i
			var c := a + size * stride
			to.append_array([a, a + stride, c, a + stride, c + stride, c])


static func _any_seen(i0: int, j0: int, stride: int, seen: PackedByteArray, cells: int) -> bool:
	for j in range(j0, j0 + stride):
		for i in range(i0, i0 + stride):
			if seen[j * cells + i]:
				return true
	return false


func _close_up() -> void:
	for k in _strides.size():
		_add_skirt(indices[k], _strides[k], _seen, _cells)


## The skirt's triangles, facing out of the tile.
static func _add_skirt(to: PackedInt32Array, stride: int, seen: PackedByteArray, cells: int) -> void:
	var first := (cells + 1) * (cells + 1)
	for side in 4:
		for t in range(0, cells, stride):
			var across := 0 if side % 2 == 0 else cells - stride
			if not (_any_seen(t, across, stride, seen, cells) if side < 2 else _any_seen(across, t, stride, seen, cells)):
				continue
			var hem := first + side * (cells + 1) + t
			var a := on_side(side, t, cells)
			var b := on_side(side, t + stride, cells)
			if side == 0 or side == 3:
				to.append_array([b, a, hem + stride, a, hem, hem + stride])
			else:
				to.append_array([a, b, hem, b, hem + stride, hem])


## All of them, of a tile whose cells show or not as `seen` says.
static func triangles(seen: PackedByteArray, cells: int, strides: Array) -> Array[PackedInt32Array]:
	var out: Array[PackedInt32Array] = []
	for stride: int in strides:
		var one := PackedInt32Array()
		for j in cells:
			_add_row(one, j, stride, seen, cells)
		_add_skirt(one, stride, seen, cells)
		out.append(one)
	return out


## Where plants stand never changes: each place for one throws its own dice, always the same.
func _plants_of(j: int, piece: int) -> void:
	var n := int(_size / PLANT_SPACING)
	var apart := _size / n
	var first := n * piece / PIECES
	var beyond := n * (piece + 1) / PIECES
	if not _grows or _gen.is_floor(key.x * _size + first * apart, key.x * _size + beyond * apart, key.y * _size + (j + 0.5) * apart):
		return
	var wide := _cells + 1
	for i in range(first, beyond):
		_rng.seed = hash(Vector4i(key.x, key.y, i, j))
		var x := (i + _rng.randf()) * apart
		var z := (j + _rng.randf()) * apart
		var luck := _rng.randf()
		var turn := _rng.randf() * TAU
		var grown := _rng.randf()
		# The ground there as the tile has it: its cell, and how far across that.
		var ci := mini(int(x / _step), _cells - 1)
		var cj := mini(int(z / _step), _cells - 1)
		var u := x / _step - ci
		var v := z / _step - cj
		var at := cj * wide + ci
		var clear := lerpf(lerpf(_clear[at], _clear[at + 1], u), lerpf(_clear[at + wide], _clear[at + wide + 1], u), v)
		if clear < 2.0:
			continue
		var beside := verts[at + 1].y
		var below := verts[at + wide].y
		var rise := Vector2.ZERO
		var h := 0.0
		if u + v <= 1.0:
			rise = Vector2(beside - verts[at].y, below - verts[at].y) / _step
			h = verts[at].y + (rise.x * u + rise.y * v) * _step
		else:
			var across := verts[at + wide + 1].y
			rise = Vector2(across - below, across - beside) / _step
			h = across - (rise.x * (1.0 - u) + rise.y * (1.0 - v)) * _step
		var over: float = h - _gen.sea_level
		if over < -1.0:
			continue
		x += key.x * _size
		z += key.y * _size
		var gap := _gaps[(cj + 1) * (_cells + 3) + ci + 1]
		if gap < OFF_CITY or (gap < WorldGen.BEACH * 1.6 and _gen._shore(x, z, gap) != Vector2.ZERO):
			continue
		var made_of := colors[at].lerp(colors[at + 1], u).lerp(colors[at + wide].lerp(colors[at + wide + 1], u), v)
		var kind := _which(_place(made_of, x, z), luck, _gen.stand(x, z), over, absf(rise.x) + absf(rise.y), clear)
		if kind:
			_plant(kind, turn, lerpf(kind.size.x, kind.size.y, grown), Vector3(x, h - 0.12, z), rise)


## Which of Plants.PLACES it is, or -1: too near a street of a town, or a yard.
func _place(made_of: Color, x: float, z: float) -> int:
	if _gen.roads:
		if _gen.roads.on_yard(x, z, 5.0):
			return -1
		for i in range(0, _gen.roads._towns.size(), 4):
			var reach: float = _gen.roads._towns[i + 2] + 18.0
			if Vector2(x, z).distance_squared_to(Vector2(_gen.roads._towns[i], _gen.roads._towns[i + 1])) < reach * reach:
				return 2 if _gen.road_distance(x, z) > OFF_STREET else -1
	if made_of.b > 0.45:
		return 0
	if made_of.r > 0.3:
		return 1
	return 3 if made_of.g > 0.5 else 4 if made_of.g > 0.12 else 5


## Who has the luck there, or null.
func _which(place: int, luck: float, stand: float, over: float, slope: float, clear: float) -> Plants.Grower:
	if place < 0:
		return null
	var so_far := 0.0
	for one: Plants.Grower in _growers[place]:
		if over < one.height.x or over > one.height.y or slope < one.slope.x or slope > one.slope.y:
			continue
		so_far += one.share * smoothstep(one.stand.x - STANDS_BLEND, one.stand.x + STANDS_BLEND, stand) * (1.0 - smoothstep(one.stand.y - STANDS_BLEND, one.stand.y + STANDS_BLEND, stand))
		if luck < so_far:
			return one if clear >= one.needs else null
	return null


func _plant(kind: Plants.Grower, turned: float, big: float, at: Vector3, rise: Vector2) -> void:
	if not plants.has(kind.id):
		plants[kind.id] = _buffers(PLANT_SQUARES)
	if shades.is_empty():
		shades = _buffers(FAR_SQUARES)
		stand_ins = _buffers(FAR_SQUARES)
	# No two alike: a little taller or wider, yellower or bluer, by where they stand.
	var one := absf(fposmod(at.x * 0.731 + at.z * 0.379, 1.0))
	var two := absf(fposmod(at.x * 0.417 - at.z * 0.863, 1.0))
	var tall := lerpf(0.88, 1.18, one)
	var b := Basis(Vector3.UP, turned).scaled(Vector3(big, big * tall, big))
	var shade := lerpf(0.78, 1.14, two)
	var square := _square(at, PLANT_SQUARES)
	var far := _square(at, FAR_SQUARES)
	var wide := kind.shade * big
	shades[far].append_array(GroundShade.patch(at + Vector3.UP * 0.17, Vector3(1, rise.x, 0) * wide * 0.15,
			Vector3(0, rise.y, 1) * wide * 0.15, wide * 0.85, 0.5, SHADES_FAR, minf(kind.trunk * 1.5 / kind.shade, 0.55)))
	if SunShade.wanted and kind.under.x * big > 0.7:
		var chunk := SunShade.chunk_of(at)
		if not crowns.has(chunk):
			crowns[chunk] = PackedFloat32Array()
		crowns[chunk].append_array(SunShade.crown(at, wide, kind.under.y * big * tall, (kind.under.z * 2.0 - kind.under.y) * big * tall))
	var how := PackedFloat32Array([
		b.x.x, b.y.x, b.z.x, at.x, b.x.y, b.y.y, b.z.y, at.y, b.x.z, b.y.z, b.z.z, at.z,
		shade * lerpf(0.88, 1.2, one), shade, shade * 0.95, 1.0])
	_in_the_way(kind, at, big, tall, turned, square, plants[kind.id][square].size() / 16)
	plants[kind.id][square].append_array(how)
	if kind.from_afar:
		how[15] = kind.nth * Plants.KIND_STEP
		stand_ins[far].append_array(how)


func _in_the_way(kind: Plants.Grower, at: Vector3, big: float, tall: float, turned: float, square: int, nth: int) -> void:
	var home := Vector2i(floori(at.x / Trunks.CELL), floori(at.z / Trunks.CELL))
	if not standing.has(home):
		standing[home] = PackedFloat32Array()
	standing[home].append_array([at.x, at.z, at.y, big, tall, turned, kind.nth, square, nth])
	if kind.solid.x <= 0.0:
		return
	var from := Vector2(at.x, at.z)
	var to := from
	if kind.lies != Vector2.ZERO:
		var along := Vector2(cos(turned), -sin(turned)) * big
		to = from + along * kind.lies.y
		from += along * kind.lies.x
	var thick := kind.solid.x * big
	var reach := thick + Trunks.NEAR
	var one := PackedFloat32Array([from.x, from.y, to.x, to.y, thick, at.y, at.y + kind.solid.y * big * tall])
	var low := ((from.min(to) - Vector2.ONE * reach) / Trunks.CELL).floor()
	var high := ((from.max(to) + Vector2.ONE * reach) / Trunks.CELL).floor()
	for i in range(int(low.x), int(high.x) + 1):
		for j in range(int(low.y), int(high.y) + 1):
			var cell := Vector2i(i, j)
			if not trunks.has(cell):
				trunks[cell] = PackedFloat32Array()
			trunks[cell].append_array(one)


func kind_of(nth: int) -> Plants.Grower:
	return _kinds[nth]


## A plant that gave way: it is so from now on, and is in nobody's way. `i`: where it is in its cell.
## Gives where it is among the stand-ins, which lie there like it: which square, and the how manieth
## (less than 0: from afar nothing of it is seen).
func laid_over(cell: Vector2i, i: int, how: Transform3D) -> Vector2i:
	var of: PackedFloat32Array = standing[cell]
	var id := _kinds[int(of[i + 6])].id
	plants[id][int(of[i + 7])] = _lying(plants[id][int(of[i + 7])], int(of[i + 8]), how)
	of[i + 3] = 0.0
	standing[cell] = of
	var far := _square(Vector3(of[i], 0.0, of[i + 1]), FAR_SQUARES)
	for k in range(0, stand_ins[far].size(), 16):
		if stand_ins[far][k + 3] == of[i] and stand_ins[far][k + 11] == of[i + 1]:
			stand_ins[far] = _lying(stand_ins[far], k / 16, how)
			return Vector2i(far, k / 16)
	return Vector2i(-1, -1)


static func _lying(square: PackedFloat32Array, nth: int, how: Transform3D) -> PackedFloat32Array:
	for row in 3:
		for column in 3:
			square[nth * 16 + row * 4 + column] = how.basis[column][row]
	return square


## Does any tree on it stand within so many metres of a place?
func has_tree(at: Vector2, within: float) -> bool:
	var low := ((at - Vector2.ONE * within) / _size - Vector2(key)) * PLANT_SQUARES
	var high := ((at + Vector2.ONE * within) / _size - Vector2(key)) * PLANT_SQUARES
	for j in range(maxi(floori(low.y), 0), mini(floori(high.y) + 1, PLANT_SQUARES)):
		for i in range(maxi(floori(low.x), 0), mini(floori(high.x) + 1, PLANT_SQUARES)):
			for id: String in plants:
				var square: PackedFloat32Array = plants[id][j * PLANT_SQUARES + i]
				for k in range(0, square.size(), 16):
					if at.distance_squared_to(Vector2(square[k + 3], square[k + 11])) < within * within:
						return true
	return false


static func _buffers(side: int) -> Array[PackedFloat32Array]:
	var out: Array[PackedFloat32Array] = []
	for k in side * side:
		out.append(PackedFloat32Array())
	return out


## Which square of so many to a side a place is in.
func _square(at: Vector3, side: int) -> int:
	var across := clampi(int((at.x / _size - key.x) * side), 0, side - 1)
	return clampi(int((at.z / _size - key.y) * side), 0, side - 1) * side + across
