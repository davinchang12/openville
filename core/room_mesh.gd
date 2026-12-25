extends RefCounted
## Gathers everything a room is made of (core/furniture.gd puts it here) into meshes of one
## material (core/room.gdshader), and writes down what comes with it: what is solid, the
## places someone can use ("spots"), the lamps, and what stands on the floor and keeps the
## light from it.

const Shapes := preload("res://core/shapes.gd")
const CityShapes := preload("res://core/city_shapes.gd")
const StreetKit := preload("res://core/street_kit.gd")

## What core/room.gdshader calls what a thing is made of.
enum { PLAIN, WOOD, TILES, CHECKS, CARPET, PLANKS, BRICK, MIRROR, DANCE, GAME, POSTER, METAL, CLOTH, FILM, PANELS, STONE, GLASS }
const LOOKS := {"plain": PLAIN, "wood": WOOD, "tiles": TILES, "checks": CHECKS, "carpet": CARPET, "planks": PLANKS, "brick": BRICK,
	"dance": DANCE, "metal": METAL, "cloth": CLOTH, "panels": PANELS, "stone": STONE, "glass": GLASS}
## In a room as one sees it from the street, what is no bigger than the first is left out, and
## what is round and no bigger than the second is a flat card with its front to you (m).
const TRIFLE := 0.1
const TRINKET := Vector2(0.2, 0.4)
## What is narrower than this stands too close to the next for its side to show (m).
const SLIM := 0.07
## Softer than this a box's edges are rounded, smaller than this nobody sees it (m).
const SMALL := 0.09

## Made of few pieces, to be seen from the street: everything in its place and in its colour.
var plain := false
## [Transform3D, size]: what is in your way.
var solids: Array[Array] = []
## {kind, at (Transform3D: where someone stands or sits, looking to -Z), and more of the kind's own}
var spots: Array[Dictionary] = []
## {at, reach, color, bright, kind}: see lamp_shine in core/room.gdshader.
var lamps: Array[Dictionary] = []
## [middle, half its size, the turn of it]: what stands on the floor.
var feet: Array[Array] = []

var _at: Array[Transform3D] = [Transform3D.IDENTITY]
var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _uv := PackedVector2Array()
var _uv2 := PackedVector2Array()

static var _corners := PackedVector3Array()
static var _facing := PackedVector3Array()


func push(at: Transform3D) -> void:
	_at.append(_at[-1] * at)


func pop() -> void:
	_at.pop_back()


func here() -> Transform3D:
	return _at[-1]


func triangles() -> int:
	return _v.size() / 3


# --- Shapes ------------------------------------------------------------------------------

## A shape of core/shapes.gd or core/city_shapes.gd, where it stands in the piece being made.
func put(shape: Array, at: Transform3D, color: Color, look := PLAIN, glow := 0.0) -> void:
	var whole := _at[-1] * at
	var points: PackedVector3Array = shape[0]
	_v.append_array(whole * points)
	_n.append_array(Transform3D(whole.basis.inverse().transposed(), Vector3.ZERO) * (shape[1] as PackedVector3Array))
	_fill(points.size(), color, look, glow)
	_uv2.resize(_v.size())


func _fill(count: int, color: Color, look: int, glow: float) -> void:
	var colors := PackedColorArray()
	colors.resize(count)
	colors.fill(Color(color, 1.0))
	_c.append_array(colors)
	var made_of := PackedVector2Array()
	made_of.resize(count)
	made_of.fill(Vector2(look, glow))
	_uv.append_array(made_of)


## A box with soft edges, its middle at `at`.
func box(size: Vector3, at: Vector3, color: Color, look := PLAIN, turn := Vector3.ZERO, glow := 0.0) -> void:
	if plain or (minf(size.x, minf(size.y, size.z)) < SMALL and size.length() < 0.6):
		hard(size, at, color, look, turn, glow)
	else:
		put(_soft(size, 0.022), _placed(at, turn), color, look, glow)


## The same with its edges as round as a cushion's.
func cushion(size: Vector3, at: Vector3, color: Color, look := CLOTH, turn := Vector3.ZERO) -> void:
	if plain:
		hard(size, at, color, look, turn)
	else:
		put(_soft(size, 0.07), _placed(at, turn), color, look)


## A plain box, for what is small and there is much of.
func hard(size: Vector3, at: Vector3, color: Color, look := PLAIN, turn := Vector3.ZERO, glow := 0.0) -> void:
	if not (plain and maxf(size.x, maxf(size.y, size.z)) < TRIFLE):
		put(StreetKit.unit("box"), _placed(at, turn) * Transform3D(Basis.from_scale(size), Vector3.ZERO), color, look, glow)


## One of many on a shelf, its front to -Z: a plain box, of which one sees no more from afar
## than what shows from the door.
func ware(size: Vector3, at: Vector3, color: Color, look := PLAIN) -> void:
	if plain:
		_card(size, at, color, look)
	else:
		hard(size, at, color, look)


## The front of a box, and if that looks along the street (on a shelf down the middle of a
## shop) the side to the door as well: the front alone is edge on to who looks in, and the
## shelf seems bare.
func _card(size: Vector3, at: Vector3, color: Color, look: int, glow := 0.0) -> void:
	picture(Vector2(size.x, size.y), at - Vector3(0, 0, size.z * 0.5), color, look, glow)
	var to_door := (_at[-1].basis.inverse() * Vector3.FORWARD).normalized()
	if size.x > SLIM and absf(to_door.x) > 0.7:
		var side := signf(to_door.x)
		picture(Vector2(size.z, size.y), at + Vector3(size.x * 0.5 * side, 0, 0), color, look, glow, Vector3(0, -90.0 * side, 0))


## Round and upright: wide, tall, wide.
func drum(size: Vector3, at: Vector3, color: Color, look := PLAIN, glow := 0.0, sides := 14) -> void:
	if plain:
		if maxf(size.x, size.y) < TRINKET.x:
			if maxf(size.x, size.y) > TRIFLE:
				ware(size, at, color, look)
			return
		sides = mini(sides, 8)
	var shape := CityShapes.keep(["room drum", sides], func() -> Array: return CityShapes.extrude(CityShapes.circle(1.0, sides), -0.5, 0.5, true, true))
	put(shape, Transform3D(Basis.from_scale(size), at), color, look, glow)


## Round, by its outline: [height, half its width] from the bottom up.
func turned(outline: Array, at: Vector3, color: Color, look := PLAIN, glow := 0.0, sides := 12) -> void:
	if plain:
		if _as_cards(outline, at, color, look, glow):
			return
		sides = mini(sides, 6)
	var shape := CityShapes.keep(["turned", sides, outline], func() -> Array:
		var points := PackedVector3Array()
		var radii := PackedFloat32Array()
		for one: Array in outline:
			points.append(Vector3(0, one[0], 0))
			radii.append(one[1])
		return CityShapes.tube(points, radii, sides, true))
	put(shape, Transform3D(Basis(), at), color, look, glow)


## A jar, a tin, a glass: flat, and if it has a neck that is narrower. False: it is too big.
func _as_cards(outline: Array, at: Vector3, color: Color, look: int, glow: float) -> bool:
	var half := 0.0
	for one: Array in outline:
		half = maxf(half, one[1])
	var low: float = outline[0][0]
	var top: float = outline[-1][0]
	if half * 2.0 > TRINKET.x or top - low > TRINKET.y:
		return false
	if maxf(half * 2.0, top - low) < TRIFLE:
		return true
	var neck := top
	for one: Array in outline:
		if float(one[1]) > half * 0.6:
			neck = one[0]
	if top - neck < 0.03:
		neck = top
	_card(Vector3(half * 2.0, neck - low, half * 2.0), at + Vector3(0, (low + neck) * 0.5, 0), color, look, glow)
	if neck < top:
		picture(Vector2(float(outline[-1][1]) * 2.0, top - neck), at + Vector3(0, (neck + top) * 0.5, -half), color, look, glow)
	return true


## A bar from one place to another.
func rod(from: Vector3, to: Vector3, thick: float, color: Color, look := METAL, glow := 0.0) -> void:
	var along := to - from
	var up := Vector3.UP if absf(along.normalized().y) < 0.99 else Vector3.RIGHT
	var basis := Basis.looking_at(along, up) * Basis(Vector3.RIGHT, PI * 0.5)
	var shape := CityShapes.keep(["room rod"], func() -> Array: return CityShapes.tube(PackedVector3Array([Vector3(0, -0.5, 0), Vector3(0, 0.5, 0)]), PackedFloat32Array([0.5]), 6))
	put(shape, Transform3D(basis * Basis.from_scale(Vector3(thick, along.length(), thick)), (from + to) * 0.5), color, look, glow)


## A bent pipe through some places.
func pipe(points: Array, thick: float, color: Color, look := METAL, glow := 0.0) -> void:
	if plain and thick < 0.05:
		return
	var shape := CityShapes.keep(["pipe", points, thick], func() -> Array: return CityShapes.tube(PackedVector3Array(points), PackedFloat32Array([thick * 0.5]), 6, true))
	put(shape, Transform3D.IDENTITY, color, look, glow)


func ball(size: Vector3, at: Vector3, color: Color, look := PLAIN, glow := 0.0) -> void:
	var most := maxf(size.x, maxf(size.y, size.z))
	if not plain or most > TRINKET.x:
		put(StreetKit.unit("bloom" if plain else "ball"), Transform3D(Basis.from_scale(size), at), color, look, glow)
	elif most > TRIFLE:
		ware(size, at, color, look)


## The corners of a picture 1 m each way (looking at it, x runs to the left), and where on it.
static var PICTURE := PackedVector3Array([Vector3(0.5, -0.5, 0), Vector3(0.5, 0.5, 0), Vector3(-0.5, 0.5, 0), Vector3(0.5, -0.5, 0), Vector3(-0.5, 0.5, 0), Vector3(-0.5, -0.5, 0)])
static var ACROSS := PackedVector2Array([Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(1, 0)])


## A picture, flat, looking to -Z: a mirror, a poster, a screen (UV2 goes across it as you
## look at it, from the bottom left).
func picture(size: Vector2, at: Vector3, color: Color, look: int, glow := 0.0, turn := Vector3.ZERO) -> void:
	var whole := _at[-1] * _placed(at, turn)
	_v.append_array(whole * Transform3D(Basis.from_scale(Vector3(size.x, size.y, 1.0)), Vector3.ZERO) * PICTURE)
	var out := whole.basis * Vector3.FORWARD
	_n.append_array(PackedVector3Array([out, out, out, out, out, out]))
	_uv2.append_array(ACROSS)
	_fill(6, color, look, glow)


## Words that shine or are painted, looking to -Z, no wider than `room`.
func words(text: String, at: Vector3, tall: float, room: float, color: Color, glow := 0.0, turn := Vector3.ZERO) -> void:
	var shape := CityShapes.letters(text, 48)
	var wide := 0.05
	for p: Vector3 in shape[0]:
		wide = maxf(wide, absf(p.x) * 2.0)
	var size := minf(tall / 0.19, room / wide)
	put(shape, _placed(at, turn) * Transform3D(Basis.from_scale(Vector3(size, size, 1.0)), Vector3.ZERO), color, PLAIN, glow)


static func _placed(at: Vector3, turn: Vector3) -> Transform3D:
	return Transform3D(Basis.from_euler(turn * PI / 180.0) if turn != Vector3.ZERO else Basis.IDENTITY, at)


## Shapes.rounded_box, but the work of finding its corners is done once for every size: a
## room has a hundred different ones.
static func _soft(size: Vector3, radius: float) -> Array:
	return CityShapes.keep(["soft", size.snappedf(0.001), radius], func() -> Array:
		if _corners.is_empty():
			var one := Shapes.rounded_box(Vector3.ONE * 2.0, 1.0)  # (a ball: every corner at the middle)
			var other := Shapes.rounded_box(Vector3.ONE * 4.0, 1.0)
			_facing = one[1]
			for i in _facing.size():
				_corners.append((other[0][i] as Vector3) - (one[0][i] as Vector3))
		var r := minf(radius, minf(size.x, minf(size.y, size.z)) * 0.5)
		var core := size * 0.5 - Vector3.ONE * r
		var out := PackedVector3Array()
		out.resize(_corners.size())
		for i in out.size():
			out[i] = _corners[i] * core + _facing[i] * r
		return [out, _facing])


# --- What comes with it ---------------------------------------------------------------------

## In your way, its middle at `at`. What stands on the floor has a soft shade under it.
func solid(size: Vector3, at: Vector3) -> void:
	solids.append([_at[-1] * Transform3D(Basis(), at), size])
	if at.y - size.y * 0.5 < 0.3:
		foot(Vector2(size.x, size.z), Vector2(at.x, at.z))


func foot(size: Vector2, at: Vector2) -> void:
	var middle := _at[-1] * Vector3(at.x, 0, at.y)
	feet.append([Vector2(middle.x, middle.z), size * 0.5, _at[-1].basis.get_euler().y, pow(size.length() * 0.5 + SOFT_SHADE, 2.0)])


## Somewhere to be: `turn` degrees round from the way the piece looks.
func spot(kind: String, at: Vector3, turn := 0.0, more := {}) -> void:
	spots.append({"kind": kind, "at": _at[-1] * Transform3D(Basis(Vector3.UP, deg_to_rad(turn)), at)}.merged(more))


## kind: 0 a lamp, 1 daylight, 2 and up a club's that wanders.
func lamp(at: Vector3, reach: float, color: Color, bright: float, kind := 0) -> void:
	lamps.append({"at": _at[-1] * at, "reach": reach, "color": color, "bright": bright, "kind": kind})


## How far out from what stands there the floor is darker (m).
const SOFT_SHADE := 0.45

## How much of the light gets to a place on the floor (1: all of it).
func open_floor(at: Vector2) -> float:
	var out := 1.0
	for one: Array in feet:
		if at.distance_squared_to(one[0]) > one[3]:
			continue  # (nearly all of them)
		var local: Vector2 = (at - (one[0] as Vector2)).rotated(one[2])
		var off := (local.abs() - (one[1] as Vector2)).max(Vector2.ZERO).length()
		if off < SOFT_SHADE:
			out = minf(out, lerpf(0.62, 1.0, smoothstep(0.0, SOFT_SHADE, off)))
	return out


# --- The walls ---------------------------------------------------------------------------------

## A flat piece in small squares, so that light and shade can fall on it softly: from
## `corner` along `u` and `v` (what it looks towards is u x v). `shade`: how much light gets
## to a place on it. `strip` of `strips`: only that share of it, along `v`.
func sheet(corner: Vector3, u: Vector3, v: Vector3, every: float, color: Color, look: int, shade: Callable, strip := 0, strips := 1) -> void:
	var across := maxi(1, ceili(u.length() / every))
	var up := maxi(1, ceili(v.length() / every))
	var from := up * strip / strips
	var rows := up * (strip + 1) / strips - from
	var lights := PackedColorArray()
	for j in range(from, from + rows + 1):
		for i in across + 1:
			lights.append(Color(color, shade.call(corner + u * (float(i) / across) + v * (float(j) / up))))
	# (The corners of a row of squares, counted in squares, are those of the next one row on:
	# all of them are put in their place at once.)
	var row := PackedVector3Array()
	for i in across:
		row.append_array([Vector3(i, 0, 0), Vector3(i, 1, 0), Vector3(i + 1, 1, 0), Vector3(i, 0, 0), Vector3(i + 1, 1, 0), Vector3(i + 1, 0, 0)])
	var squares := PackedVector3Array()
	for j in rows:
		squares.append_array(Transform3D(Basis(), Vector3(0, from + j, 0)) * row)
		for i in across:
			var a := j * (across + 1) + i
			var b := a + across + 1
			_c.append_array([lights[a], lights[b], lights[b + 1], lights[a], lights[b + 1], lights[a + 1]])
	_v.append_array(Transform3D(Basis(u / across, v / up, Vector3.ZERO), corner) * squares)
	var facing := PackedVector3Array()
	facing.resize(squares.size())
	facing.fill(u.cross(v).normalized())
	_n.append_array(facing)
	var made_of := PackedVector2Array()
	made_of.resize(squares.size())
	made_of.fill(Vector2(look, 0.0))
	_uv.append_array(made_of)
	_uv2.resize(_v.size())


# --- Out of here --------------------------------------------------------------------------------

## What has been put in so far as a mesh, and an empty hand again.
func take() -> ArrayMesh:
	if _v.is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _v
	arrays[Mesh.ARRAY_NORMAL] = _n
	arrays[Mesh.ARRAY_COLOR] = _c
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_TEX_UV2] = _uv2
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_v = PackedVector3Array()
	_n = PackedVector3Array()
	_c = PackedColorArray()
	_uv = PackedVector2Array()
	_uv2 = PackedVector2Array()
	return mesh
