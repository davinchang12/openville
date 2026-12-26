extends RefCounted
## What a house in a village or at the edge of a town looks like: boarded or plastered walls
## under a roof with eaves, a porch or a veranda, shutters, a path to the road.
## StreetKit.house() says how big it is, what color, which windows are lit, and keeps it
## solid; the rest goes by where it stands.

const CityShapes := preload("res://core/city_shapes.gd")
const MAIN := 0
const FINE := 1
const FAR := 2
const SHADE := 3

## The floor over the ground, and a storey (m).
const FOOT := 0.4
const FLOOR := 3.0
## How far a roof stands out over the walls: at its foot, and past its gables.
const EAVES := 0.45
const VERGE := 0.4
const THICK := 0.16

const WHITE := Color("f0ece0")
const STONE := Color("b9b2a4")
const LIT := Color("cca56e")
const GLASS := Color("4f7288")
const PAINTS := [Color("2f5d62"), Color("7a3b34"), Color("3c5a3e"), Color("35506e"), Color("8a5a2f"), Color("5b4a63")]
const BLOOMS := [Color("e0567a"), Color("f2b23c"), Color("f4f0e6"), Color("c84fa0"), Color("e8574f")]

var kit: RefCounted
var own: RandomNumberGenerator
var width := 0.0
var depth := 0.0
var high := 0.0  # where the roof sits
var wall: Color
var roof: Color
var paint: Color


## dice: {wall, roof, door (its middle along the front), front: [[x, y, lit]], sides: [[side,
## y, lit]], chimney}.
func build(p_kit: RefCounted, p_width: float, p_depth: float, floors: int, dice: Dictionary) -> void:
	kit = p_kit
	width = p_width
	depth = p_depth
	high = FOOT + floors * FLOOR
	wall = dice["wall"]
	roof = dice["roof"]
	own = kit.own_dice("cottage")
	paint = PAINTS[own.randi() % PAINTS.size()]
	var door: float = dice["door"]
	kit.add("box", Vector3(width + 0.24, FOOT, depth + 0.24), Vector3(0, FOOT * 0.5, depth * 0.5), STONE, "concrete")
	kit.add("box", Vector3(width, high - FOOT, depth), Vector3(0, (high + FOOT) * 0.5, depth * 0.5), wall)
	_boards()
	var rise := minf(width, depth) * own.randf_range(0.3, 0.4)
	match own.randi() % 3:
		0:  # its gable to the road
			_roof(Transform3D(Basis(), Vector3(0, high, depth * 0.5)), Vector2(width, depth), rise, true)
		1:  # its long side to the road, with a dormer or without
			_roof(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, high, depth * 0.5)), Vector2(depth, width), rise, true)
			if rise > 2.4:
				_dormer(-door * 0.9, rise)
		_:
			_hipped(rise * 0.9)
	var veranda := floors == 1 and own.randf() < 0.55
	if veranda:
		_veranda(door)
	else:
		_porch(door)
	_door(door)
	for one: Array in dice["front"]:
		_window(_front(one[0], one[1]), Vector2(1.2, 1.25), one[2], float(one[1]) < FOOT + FLOOR)
	for one: Array in dice["sides"]:
		_window(_side(one[0], one[1]), Vector2(1.1, 1.15), one[2], false)
	if dice["chimney"]:
		_chimney(rise)
	_garden(door, -1.75 if veranda else -0.6)


## Where on the walls a window is, looking out of it.
static func _front(x: float, y: float) -> Transform3D:
	return Transform3D(Basis(), Vector3(x, y, 0))


func _side(which: float, y: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, -PI * 0.5 * which), Vector3(which * width * 0.5, y, depth * 0.5))


func _box(place: Transform3D, size: Vector3, at: Vector3, color: Color, kind := "paint", layer := MAIN, glow := Color.BLACK) -> void:
	kit.put(kit.unit("box"), place * Transform3D(Basis.from_scale(size), at), color, kind, layer, glow)


## A box against a wall, without the back nobody sees.
func _on(place: Transform3D, size: Vector3, at: Vector3, color: Color, kind := "paint", layer := MAIN) -> void:
	kit.put(kit.unit("flush"), place * Transform3D(Basis.from_scale(size), at), color, kind, layer)


## A flat piece in front of a wall.
func _pane(place: Transform3D, size: Vector2, at: Vector3, color: Color, kind := "paint", layer := FINE, glow := Color.BLACK) -> void:
	kit.put(kit.unit("pane"), place * Transform3D(Basis.from_scale(Vector3(size.x, size.y, 1.0)), at), color, kind, layer, glow)


func _blossom(place: Transform3D, size: Vector3, at: Vector3, color: Color) -> void:
	kit.put(CityShapes.keep(["blossom"], func() -> Array: return CityShapes.ball(5, 2)), place * kit.sized(size, at), color, "paint", FINE)


## Something big: seen from afar and throwing a shadow, too.
func _big(shape: Array, place: Transform3D) -> void:
	for layer: int in [MAIN, FAR, SHADE]:
		kit.put(shape, place, Color.WHITE, "paint", layer)


# --- Walls ---------------------------------------------------------------------------------

## White boards up the corners, and the shadow under each board of the walls.
func _boards() -> void:
	for x: float in [-1.0, 1.0]:
		for z: float in [0.0, depth]:
			_box(Transform3D.IDENTITY, Vector3(0.2, high - FOOT, 0.2), Vector3(x * (width * 0.5 - 0.07), (high + FOOT) * 0.5, z + (0.07 if z == 0.0 else -0.07)), WHITE)
	_box(Transform3D.IDENTITY, Vector3(width + 0.1, 0.16, depth + 0.1), Vector3(0, FOOT + 0.08, depth * 0.5), WHITE)
	if own.randf() < 0.3 or not kit.takes(FINE):
		return  # (plaster)
	var lines := CityShapes.Sheet.new()
	var dark := wall.darkened(0.2)
	var y := FOOT + 0.42
	while y < high - 0.15:
		for face: Array in [[Vector3(-0.5, 0, 0), Vector3(0.5, 0, 0), Vector3.FORWARD], [Vector3(0.5, 0, 1), Vector3(-0.5, 0, 1), Vector3.BACK], [Vector3(-0.5, 0, 0), Vector3(-0.5, 0, 1), Vector3.LEFT], [Vector3(0.5, 0, 0), Vector3(0.5, 0, 1), Vector3.RIGHT]]:
			var out: Vector3 = face[2]
			var a: Vector3 = face[0] * Vector3(width, 0, depth) + out * 0.015 + Vector3(0, y, 0)
			var b: Vector3 = face[1] * Vector3(width, 0, depth) + out * 0.015 + Vector3(0, y, 0)
			lines.quad([a, b, b + Vector3(0, 0.035, 0), a + Vector3(0, 0.035, 0)], [out, out, out, out], dark)
		y += 0.3
	kit.put(lines.shape(), Transform3D.IDENTITY, Color.WHITE, "paint", FINE)


# --- Roofs ---------------------------------------------------------------------------------

## Two slopes with a ridge along z, `size` the walls under it, seated on y = 0: tiles above,
## boards round the edge, and in the gables the wall going on.
func _roof(place: Transform3D, size: Vector2, rise: float, vents: bool, eaves := EAVES, verge := VERGE) -> void:
	var half := size.x * 0.5
	var z := size.y * 0.5 + verge
	var low := Vector2(half + eaves, -rise / half * eaves)
	var up := Vector3(0, THICK, 0)
	var made := CityShapes.Sheet.new()
	for side: float in [-1.0, 1.0]:
		var out := Vector3(side * rise, half, 0).normalized()
		var foot_a := Vector3(side * low.x, low.y, -z)
		var foot_b := Vector3(side * low.x, low.y, z)
		var top_a := Vector3(0, rise, -z)
		var top_b := Vector3(0, rise, z)
		made.quad([foot_a + up, foot_b + up, top_b + up, top_a + up], [out, out, out, out], roof)
		made.quad([foot_a, foot_b, top_b, top_a], [-out, -out, -out, -out], WHITE.darkened(0.25))
		var away := Vector3(side, 0, 0)
		made.quad([foot_a, foot_b, foot_b + up, foot_a + up], [away, away, away, away], WHITE)
		made.quad([foot_a, top_a, top_a + up, foot_a + up], [Vector3.FORWARD, Vector3.FORWARD, Vector3.FORWARD, Vector3.FORWARD], WHITE)
		made.quad([foot_b, top_b, top_b + up, foot_b + up], [Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK], WHITE)
	for end: float in [-1.0, 1.0]:
		made.triangle(Vector3(-half, 0, end * size.y * 0.5), Vector3(half, 0, end * size.y * 0.5), Vector3(0, rise, end * size.y * 0.5), Vector3(0, 0, end), wall)
	_big(made.shape(), place)
	# A cap along the ridge, and something in the gables.
	_box(place, Vector3(0.26, 0.1, z * 2.0 + 0.04), Vector3(0, rise + THICK, 0), roof.darkened(0.18))
	if not vents:
		return
	for end: float in [-1.0, 1.0]:
		var gable := place * Transform3D(Basis(Vector3.UP, 0.0 if end < 0.0 else PI), Vector3(0, rise * 0.42, end * size.y * 0.5))
		kit.put(kit.unit("drum"), gable * Transform3D(Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3(0.78, 0.1, 0.78)), Vector3.ZERO), WHITE)
		kit.put(kit.unit("disc"), gable * Transform3D(Basis.from_scale(Vector3(0.58, 0.58, 1.0)), Vector3(0, 0, -0.07)), GLASS, "window", MAIN)


## Four slopes.
func _hipped(rise: float) -> void:
	var x := width * 0.5 + EAVES
	var z := depth * 0.5 + EAVES
	var ridge := Vector3(maxf(x - z, 0.0), 0, maxf(z - x, 0.0)) if absf(x - z) > 0.4 else Vector3(0.4, 0, 0)
	var y := THICK - 0.1
	var made := CityShapes.Sheet.new()
	var corner: Array[Vector3] = [Vector3(-x, y, -z), Vector3(x, y, -z), Vector3(x, y, z), Vector3(-x, y, z)]
	var ends: Array[Vector3] = [Vector3(0, rise, 0) - ridge, Vector3(0, rise, 0) + ridge]
	# (Which end of the ridge each corner goes up to.)
	var tops: Array[Vector3] = [ends[0], ends[1], ends[1], ends[0]]
	if ridge.x <= 0.0:
		tops = [ends[0], ends[0], ends[1], ends[1]]
	for k in 4:
		var j := (k + 1) % 4
		var out := (corner[j] - corner[k]).cross(tops[k] - corner[k]).normalized()
		if out.y < 0.0:
			out = -out
		if tops[k].is_equal_approx(tops[j]):
			made.triangle(corner[k], corner[j], tops[k], out, roof)
		else:
			made.quad([corner[k], corner[j], tops[j], tops[k]], [out, out, out, out], roof)
		var away := (corner[k] + corner[j]) * Vector3(1, 0, 1)
		away = away.normalized()
		made.quad([corner[k], corner[j], corner[j] - Vector3(0, THICK, 0), corner[k] - Vector3(0, THICK, 0)], [away, away, away, away], WHITE)
	var under := Vector3.DOWN
	made.quad([corner[0] - Vector3(0, THICK, 0), corner[1] - Vector3(0, THICK, 0), corner[2] - Vector3(0, THICK, 0), corner[3] - Vector3(0, THICK, 0)], [under, under, under, under], WHITE.darkened(0.25))
	_big(made.shape(), Transform3D(Basis(), Vector3(0, high, depth * 0.5)))
	_box(Transform3D(Basis(), Vector3(0, high + rise, depth * 0.5)), Vector3(ridge.x * 2.0 + 0.24, 0.1, ridge.z * 2.0 + 0.24), Vector3.ZERO, roof.darkened(0.18))


## A window of its own in the slope to the road.
func _dormer(x: float, rise: float) -> void:
	x = clampf(x, -width * 0.25, width * 0.25)
	var back := depth * 0.5 * 0.62
	var size := Vector3(1.7, 1.15, back)
	var y := high + rise * 0.24
	_box(Transform3D.IDENTITY, size, Vector3(x, y + size.y * 0.5, depth * 0.12 + back * 0.5), wall)
	_roof(Transform3D(Basis(), Vector3(x, y + size.y, depth * 0.12 + back * 0.5)), Vector2(size.x, back), 0.7, false, 0.18, 0.2)
	_window(_front(x, y + 0.62) * Transform3D(Basis(), Vector3(0, 0, depth * 0.12)), Vector2(0.95, 0.75), own.randf() < 0.5, false)


# --- The way in ----------------------------------------------------------------------------

func _steps(x: float, wide: float, from: float) -> void:
	for k in 2:
		_box(Transform3D.IDENTITY, Vector3(wide, 0.13 * (2 - k), 0.32), Vector3(x, 0.065 * (2 - k), from - 0.16 - k * 0.32), STONE.lightened(0.1))


## A small roof on two posts over the door.
func _porch(door: float) -> void:
	_box(Transform3D.IDENTITY, Vector3(2.3, FOOT - 0.02, 1.3), Vector3(door, FOOT * 0.5 - 0.01, -0.65), STONE)
	_steps(door, 1.6, -1.3)
	for x: float in [-1.0, 1.0]:
		_post(door + x, -1.15, 2.75)
	_box(Transform3D.IDENTITY, Vector3(2.35, 0.18, 1.3), Vector3(door, 2.82, -0.62), WHITE)
	_roof(Transform3D(Basis(), Vector3(door, 2.9, -0.62)), Vector2(2.2, 1.25), 0.72, false, 0.2, 0.14)


func _post(x: float, z: float, top: float) -> void:
	_box(Transform3D.IDENTITY, Vector3(0.15, top - FOOT, 0.15), Vector3(x, (top + FOOT) * 0.5, z), WHITE)
	_box(Transform3D.IDENTITY, Vector3(0.21, 0.12, 0.21), Vector3(x, top - 0.02, z), WHITE, "paint", FINE)


## Boards the whole width of the house under a roof of their own, a rail along them.
func _veranda(door: float) -> void:
	const OUT := 1.35
	var half := width * 0.5
	_box(Transform3D.IDENTITY, Vector3(width, 0.1, OUT), Vector3(0, FOOT - 0.06, -OUT * 0.5), Color("a98560"), "wood")
	_box(Transform3D.IDENTITY, Vector3(width - 0.1, FOOT - 0.1, 0.06), Vector3(0, (FOOT - 0.1) * 0.5, -OUT + 0.08), WHITE.darkened(0.3))
	_steps(door, 1.5, -OUT)
	var made := CityShapes.Sheet.new()
	var back := Vector3(half + 0.2, 3.28, 0.02)
	var front := Vector3(half + 0.2, 2.78, -OUT - 0.32)
	var over := Vector3(0, THICK * 0.7, 0)
	var out := Vector3(0, -front.z, -0.5).normalized()
	var left := Vector3(-1, 1, 1)
	made.quad([front + over, front * left + over, back * left + over, back + over], [out, out, out, out], roof)
	made.quad([front, front * left, back * left, back], [-out, -out, -out, -out], WHITE.darkened(0.15))
	made.quad([front, front * left, front * left + over, front + over], [Vector3.FORWARD, Vector3.FORWARD, Vector3.FORWARD, Vector3.FORWARD], WHITE)
	for side: float in [1.0, -1.0]:
		var which := Vector3(side, 1, 1)
		var away := Vector3(side, 0, 0)
		made.quad([front * which, back * which, back * which + over, front * which + over], [away, away, away, away], WHITE)
	_big(made.shape(), Transform3D.IDENTITY)
	_box(Transform3D.IDENTITY, Vector3(width + 0.1, 0.16, 0.12), Vector3(0, 2.74, -OUT + 0.08), WHITE)
	# Posts, one either side of the steps, and rails between those that are not.
	var posts: Array[float] = [-half + 0.1, door - 0.85, door + 0.85, half - 0.1]
	for x in posts:
		_post(x, -OUT + 0.08, 2.7)
	for gap: Array in [[posts[0], posts[1]], [posts[2], posts[3]]]:
		var long: float = gap[1] - gap[0]
		if long < 0.5:
			continue
		var x: float = (gap[0] + gap[1]) * 0.5
		for y: float in [FOOT + 0.16, FOOT + 0.88]:
			_box(Transform3D.IDENTITY, Vector3(long, 0.07, 0.07), Vector3(x, y, -OUT + 0.08), WHITE)
		var count := int(long / 0.17)
		for k in range(1, count):
			kit.put(kit.unit("rod"), kit.sized(Vector3(0.045, 0.72, 0.045), Vector3(lerpf(gap[0], gap[1], float(k) / count), FOOT + 0.52, -OUT + 0.08)), WHITE, "paint", FINE)


func _door(x: float) -> void:
	_on(Transform3D.IDENTITY, Vector3(1.28, 2.26, 0.08), Vector3(x, FOOT + 1.13, -0.03), WHITE)
	_on(Transform3D.IDENTITY, Vector3(1.0, 2.1, 0.08), Vector3(x, FOOT + 1.05, -0.07), paint)
	_pane(Transform3D.IDENTITY, Vector2(0.66, 0.6), Vector3(x, FOOT + 1.6, -0.125), GLASS, "window", FINE, LIT * 0.7)
	for y: float in [0.35, 0.85]:
		_pane(Transform3D.IDENTITY, Vector2(0.66, 0.38), Vector3(x, FOOT + y, -0.125), paint.lightened(0.12))
	kit.put(kit.unit("bead"), kit.sized(Vector3.ONE * 0.09, Vector3(x + 0.41, FOOT + 1.02, -0.14)), Color("c9a24a"), "plastic", FINE)


func _window(place: Transform3D, size: Vector2, lit: bool, flowers: bool) -> void:
	_on(place, Vector3(size.x + 0.22, size.y + 0.22, 0.08), Vector3(0, 0, -0.02), WHITE)
	_pane(place, size, Vector3(0, 0, -0.07), GLASS, "window", MAIN, LIT if lit else Color.BLACK)
	_pane(place, Vector2(0.05, size.y), Vector3(0, 0, -0.085), WHITE)
	_pane(place, Vector2(size.x, 0.06), Vector3(0, size.y * 0.06, -0.085), WHITE)
	_on(place, Vector3(size.x + 0.36, 0.09, 0.2), Vector3(0, -size.y * 0.5 - 0.12, -0.08), WHITE)
	for side: float in [-1.0, 1.0]:
		_on(place, Vector3(0.36, size.y + 0.16, 0.05), Vector3(side * (size.x * 0.5 + 0.31), 0, -0.05), paint)
		for k in 5:
			_pane(place, Vector2(0.28, 0.06), Vector3(side * (size.x * 0.5 + 0.31), (k - 2) * size.y * 0.19, -0.085), paint.lightened(0.14))
	if not flowers:
		return
	_box(place, Vector3(size.x + 0.1, 0.2, 0.24), Vector3(0, -size.y * 0.5 - 0.27, -0.16), paint)
	var bloom: Color = BLOOMS[own.randi() % BLOOMS.size()]
	for k in 7:
		_blossom(place, Vector3(0.26, 0.22, 0.22), Vector3((k - 3) * size.x * 0.155, -size.y * 0.5 - 0.12 + 0.05 * (k % 2), -0.18), Color("4c8a3d") if k % 2 == 0 else bloom)


# --- Round it ------------------------------------------------------------------------------

func _chimney(rise: float) -> void:
	var top := high + rise + 0.75
	var at := Vector3(width * 0.25, 0, depth * 0.7)
	kit.add("box", Vector3(0.62, top - high, 0.62), at + Vector3(0, (top + high) * 0.5, 0), Color("a4543a"))
	_box(Transform3D.IDENTITY, Vector3(0.78, 0.14, 0.78), at + Vector3(0, top, 0), STONE)
	kit.put(kit.unit("pot"), kit.sized(Vector3(0.3, 0.42, 0.3), at + Vector3(0, top + 0.26, 0)), Color("b9623f"))


## Slabs from the steps to the road, low bushes along the front, a letter box.
func _garden(door: float, bushes: float) -> void:
	for k in 4:
		_box(Transform3D.IDENTITY, Vector3(1.15, 0.06, 0.66), Vector3(door + 0.06 * (k % 2), 0.02, -2.35 - k * 0.78), STONE.darkened(0.06))
	var bloom: Color = BLOOMS[own.randi() % BLOOMS.size()]
	var x := -width * 0.5 + 0.4
	while x < width * 0.5 - 0.2:
		if absf(x - door) > 1.6:
			var tall := own.randf_range(0.45, 0.75)
			kit.put(kit.unit("shrub"), kit.sized(Vector3(1.3, tall, 0.75), Vector3(x, tall * 0.4, bushes)), Color("4c8a3d").lerp(Color("6da545"), own.randf()), "foliage")
			for k in 3:
				_blossom(Transform3D.IDENTITY, Vector3.ONE * 0.13, Vector3(x + (k - 1) * 0.36, tall * (0.7 + 0.12 * (k % 2)), bushes - 0.25 + 0.12 * (k % 2)), bloom)
		x += own.randf_range(1.05, 1.35)
	var box := Vector3(door + 0.95, 0, -4.75)
	_box(Transform3D.IDENTITY, Vector3(0.09, 1.0, 0.09), box + Vector3(0, 0.5, 0), WHITE)
	_box(Transform3D.IDENTITY, Vector3(0.22, 0.22, 0.42), box + Vector3(0, 1.1, 0), paint)
