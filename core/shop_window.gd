extends RefCounted
## What stands in a shop's window: what the shop sells, by the name over its door (the
## region's "city.buildings.sells"). A display is one shape with its colors in it, so that a
## window full of things is a few parts to put together and not a few dozen; each kind has a
## few of them, made once.
##
## A display is so wide (WIDE), middled on x = 0, and stands on y = 0, the window's sill, up
## to 1.65; the back of the window is at z = 0.08 and its glass at z = -0.06, so everything in
## it is flat: something round is its outline with the normals of a round thing (_flat), and
## what the street cannot see of anything, its back, is left out. Every function without an
## underscore, but for the first few, is a kind of goods.

const CityShapes := preload("res://core/city_shapes.gd")
const Posters := preload("res://core/posters.gd")

const VARIANTS := 4
## For a shop nobody has said anything of.
const PLAIN := "plants"

## How much of a window one display takes (m).
const WIDE := {
	"clothes": 0.62, "hangers": 0.8, "shoes": 0.72, "books": 0.72, "records": 0.8, "glasses": 0.66,
	"medicine": 0.7, "groceries": 0.74, "bread": 0.8, "flowers": 0.66, "plants": 0.55, "bikes": 1.7,
	"music": 0.95, "tools": 0.9, "tyres": 0.8, "phones": 0.62, "toys": 0.86, "washers": 0.76,
	"bar": 0.62, "cafe": 0.62, "noodles": 0.62, "sweets": 0.62, "arcade": 0.8, "ink": 0.66, "barber": 0.8,
	"pictures": 0.72, "posters": 0.95, "pots": 0.72, "ropes": 0.95, "boards": 0.6, "treasure": 0.8, "chairs": 0.95,
}
## Those that stand on shelves: how high each is over the sill (m).
const SHELVES := {
	"shoes": [0.1, 0.6, 1.1], "books": [0.04, 0.46, 0.88, 1.3], "records": [0.06, 0.6, 1.14], "glasses": [0.42, 0.84, 1.26],
	"medicine": [0.06, 0.58, 1.1], "groceries": [0.04, 0.58, 1.1], "bread": [0.12, 0.56, 1.0], "pots": [0.04, 0.6, 1.16],
	"treasure": [0.1, 1.05],
}
## A bar along the window, that one eats or drinks at.
const COUNTERS := ["bar", "cafe", "noodles", "sweets"]
const COUNTER_Y := 0.66
const ROW_Y := 0.5
## How far the back of a window is from the front of the house (m).
const BACK := 0.1

const WOOD := Color("a98560")
const DARK := Color("2f3136")
const STEEL := Color("a9aeb3")
const PAPER := Color("f3eee0")
const BRASS := Color("c9a24a")
const CLAY := Color("a5603f")
const LEAVES := [Color("4c8a3d"), Color("6da545"), Color("3f7a4a")]
const COLORS := [Color("d8695b"), Color("e9b45f"), Color("f1e3c6"), Color("6fa8a0"), Color("4f7ca3"), Color("8b5d7c"), Color("a9b97a"), Color("c98f6b")]
const BRIGHT := [Color("e8574f"), Color("2ea3a0"), Color("f0b429"), Color("3f7fc4"), Color("ef7fa8"), Color("7fa648")]
const CRUST := [Color("c98a45"), Color("b87433"), Color("d9a35c")]

var _kit: RefCounted  # (a StreetKit, for its shapes)
var _parts := []
var _lit := []
var _dice := RandomNumberGenerator.new()
var _next := 0  # which color is picked first: another for each variant (-1: that was it)


## What a shop of this name sells, by the region.
static func sold_at(style: Dictionary, shop_name: String) -> String:
	return String(style.get("sells", {}).get(shop_name, PLAIN))


## [what it looks like, what of it shines ([] for nothing), and in what color], for one of
## the VARIANTS.
static func display(kit: RefCounted, kind: String, which: int) -> Array:
	return CityShapes.keep(["display", kind, which], func() -> Array:
		return new()._made(kit, kind, which, func(one: RefCounted) -> void:
			if SHELVES.has(kind):
				for y: float in SHELVES[kind]:
					one.call(kind, y)
			else:
				one.call(kind)))


## The boards all that stands on, 1 m long from x = 0 ([] where it has none): along the whole
## of a window, and from its back (z = 0) out.
static func rack(kit: RefCounted, kind: String) -> Array:
	return CityShapes.keep(["rack", kind], func() -> Array:
		var parts := []
		for level: float in SHELVES.get(kind, [COUNTER_Y] if kind in COUNTERS else []):
			parts.append([kit.unit("rail"), kit.sized(Vector3(1.0, 0.04, 0.25 - BACK), Vector3(0.5, level - 0.025, -(0.25 + BACK) * 0.5)), Color.WHITE])
		return kit.joined(parts).slice(0, 2) if not parts.is_empty() else [])


## One shelf of it, ROW_Y high, for an open shop front: only of what stands on SHELVES.
static func row(kit: RefCounted, kind: String, which: int) -> Array:
	return CityShapes.keep(["row", kind, which], func() -> Array:
		return new()._made(kit, kind, which, func(one: RefCounted) -> void: one.call(kind, ROW_Y)))


func _made(kit: RefCounted, kind: String, which: int, work: Callable) -> Array:
	_kit = kit
	_dice.seed = hash([kind, which])
	for k in 4:  # (seeds this near each other begin alike)
		_dice.randi()
	_next = hash(kind) % 100 + which
	work.call(self)
	return [_front_of(_kit.joined(_parts)), _front_of(_kit.joined(_lit)) if not _lit.is_empty() else [], _lit[0][2] if not _lit.is_empty() else Color.BLACK]


## A shape without the triangles that look into the shop or straight down.
static func _front_of(shape: Array) -> Array:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	for i in range(0, shape[0].size(), 3):
		var out: Vector3 = (shape[0][i + 2] - shape[0][i]).cross(shape[0][i + 1] - shape[0][i]).normalized()
		if out.z > 0.25 or out.y < -0.85:
			continue
		for k in 3:
			v.append(shape[0][i + k])
			n.append(shape[1][i + k])
			c.append(shape[2][i + k])
	return [v, n, c]


# --- Putting things in it ----------------------------------------------------------------------

func _put(what: String, size: Vector3, at: Vector3, color: Color, rot := Vector3.ZERO) -> void:
	_parts.append([_flat(what), _kit.sized(size, at, rot), color])


## The kit's round shapes, as they are seen from the street; the others are the kit's own.
func _flat(what: String) -> Array:
	match what:
		"rod":
			return CityShapes.keep(["shown rod"], func() -> Array: return _outline([Vector2(0.5, -0.5), Vector2(0.5, 0.5)]))
		"jar", "pot":
			return CityShapes.keep(["shown", what], func() -> Array:
				var sheet := CityShapes.Sheet.new()
				_bands(sheet, [Vector2(0.36 if what == "pot" else 0.5, -0.5), Vector2(0.5, 0.5)], 0.35)
				var up := Vector3.UP
				sheet.quad([Vector3(-0.5, 0.5, -0.35), Vector3(0.5, 0.5, -0.35), Vector3(0.32, 0.5, 0.45), Vector3(-0.32, 0.5, 0.45)], [up, up, up, up])
				return sheet.shape())
		"cone":
			return CityShapes.keep(["shown cone"], func() -> Array:
				var sheet := CityShapes.Sheet.new()
				for side: float in [-1.0, 1.0]:
					CityShapes._smooth_triangle(sheet, Vector3(0, -0.5, -0.5), Vector3(side * 0.5, -0.5, 0), Vector3(0, 0.5, 0), Vector3(0, 0.2, -1), Vector3(side * 0.85, 0.2, -0.5), Vector3(side * 0.4, 0.2, -0.9))
				return sheet.shape())
		"dab":
			return CityShapes.keep(["shown dab"], func() -> Array: return _round(6, false))
		"disc":
			return CityShapes.keep(["shown disc"], func() -> Array: return _round(10, false, 0.0))
		"spot":  # a small one
			return CityShapes.keep(["shown spot"], func() -> Array: return _round(8, false, 0.0))
		"bloom":
			return CityShapes.keep(["shown bloom"], func() -> Array: return _round(6, true))
		"bead":
			return CityShapes.keep(["shown bead"], func() -> Array: return _round(8, true))
		"bush":
			return CityShapes.keep(["shown bush"], func() -> Array: return _round(12, true))
	return _kit.unit(what)


## A ball as one sees it: a corner at the top, lit from its middle to its edge as a ball is.
## domed: its middle stands out.
static func _round(corners: int, domed: bool, bent := 0.85) -> Array:
	var sheet := CityShapes.Sheet.new()
	var at := []
	var out := []
	for k in corners + 1:
		var way := Vector3(sin(TAU * k / corners), cos(TAU * k / corners), 0)
		at.append(way * 0.5)
		out.append(Vector3(way.x * bent, way.y * bent, -sqrt(1.0 - bent * bent)))
	for k in corners:
		if domed:
			CityShapes._smooth_triangle(sheet, Vector3(0, 0, -0.5), at[k], at[k + 1], Vector3.FORWARD, out[k], out[k + 1])
		elif k > 0 and k < corners - 1:
			CityShapes._smooth_triangle(sheet, at[0], at[k], at[k + 1], out[0], out[k], out[k + 1])
	return sheet.shape()


## Something turned on a lathe as one sees it, from (how wide to each side, how high) up.
static func _outline(points: Array) -> Array:
	var sheet := CityShapes.Sheet.new()
	_bands(sheet, points, 0.0)
	return sheet.shape()


static func _bands(sheet: CityShapes.Sheet, points: Array, before: float) -> void:
	var lean := []
	for k in points.size():
		var way: Vector2 = points[mini(k + 1, points.size() - 1)] - points[maxi(k - 1, 0)]
		lean.append(Vector2(way.y, -way.x).normalized())
	for k in points.size() - 1:
		var corners: Array[Vector3] = []
		var out: Array[Vector3] = []
		for corner: Array in [[-1.0, k], [1.0, k], [1.0, k + 1], [-1.0, k + 1]]:
			var p: Vector2 = points[corner[1]]
			var n: Vector2 = lean[corner[1]]
			corners.append(Vector3(corner[0] * p.x, p.y, -before))
			out.append(Vector3(corner[0] * n.x * 0.8, n.y, -maxf(n.x * 0.6, 0.15)).normalized())
		sheet.quad(corners, out)


## Something round and as small as a cherry or the head of a flower.
func _dab(size: Vector3, at: Vector3, color: Color) -> void:
	_put("dab", size, at - Vector3(0, 0, size.z * 0.3), color)


func _shape(shape: Array, at: Vector3, color: Color, size := Vector3.ONE, rot := Vector3.ZERO) -> void:
	_parts.append([shape, _kit.sized(size, at, rot), color])


func _glow(what: String, size: Vector3, at: Vector3, color: Color) -> void:
	_lit.append([_flat(what), _kit.sized(size, at), color])


func _pick(colors: Array) -> Color:
	var which := _next if _next >= 0 else _dice.randi()
	_next = -1
	return colors[which % colors.size()]


## Something round, turned about its middle: (how wide to each side, how high) from the foot up.
func _turned(called: String, outline: Array, at: Vector3, color: Color, size := 1.0) -> void:
	_shape(CityShapes.keep(["shown", called], func() -> Array: return _outline(outline)), at - Vector3(0, 0, 0.03), color, Vector3(size, size, size))


func _bottle(at: Vector3, color: Color, tall := 0.3) -> void:
	_turned("bottle", [Vector2(0.13, 0.0), Vector2(0.135, 0.6), Vector2(0.05, 0.78), Vector2(0.045, 1.0)], at, color, tall)
	_card(Vector2(tall * 0.035, tall * 0.4), at + Vector3(tall * 0.08, tall * 0.36, -0.034), color.lightened(0.45))


func _cup(at: Vector3, color: Color, size := 1.0) -> void:
	_turned("cup", [Vector2(0.032, 0.0), Vector2(0.048, 0.09)], at, color, size)


## A ring that looks at the street: a tyre, a wheel, a life buoy.
func _ring(outer: float, inner: float, at: Vector3, color: Color, steps := 14) -> void:
	_shape(CityShapes.keep(["shown ring", snappedf(inner / outer, 0.01), steps], func() -> Array:
		var sheet := CityShapes.Sheet.new()
		for k in steps:
			var a := Vector3(cos(TAU * k / steps), sin(TAU * k / steps), 0)
			var b := Vector3(cos(TAU * (k + 1) / steps), sin(TAU * (k + 1) / steps), 0)
			var front := Vector3.FORWARD
			sheet.quad([a, b, b * inner / outer, a * inner / outer], [(a + front).normalized(), (b + front).normalized(), (front - b * 0.6).normalized(), (front - a * 0.6).normalized()])
		return sheet.shape()), at - Vector3(0, 0, 0.02), color, Vector3(outer, outer, outer))


## A bar from one place to another, as thick as said.
func _rod(from: Vector3, to: Vector3, thick: float, color: Color) -> void:
	var way := to - from
	var side := way.cross(Vector3.BACK).normalized()
	_parts.append([_flat("rod"), Transform3D(Basis(side * thick, way, side.cross(way).normalized() * thick), (from + to) * 0.5), color])


func _card(size: Vector2, at: Vector3, color: Color) -> void:
	_put("pane", Vector3(size.x, size.y, 1.0), at, color)


## What stands side by side on a shelf, until it is full: `one` puts a thing down at x and
## says how much room it took.
func _along(kind: String, one: Callable) -> void:
	var end: float = WIDE[kind] * 0.5 - 0.03
	var x := -end
	while x < end - 0.1:
		x += one.call(x)


# --- To wear -----------------------------------------------------------------------------------

func clothes() -> void:
	var worn := _pick(COLORS)
	var below := _pick([Color("35506e"), Color("5b4a3f"), worn.darkened(0.12), Color("8a8f94")])
	_put("rod", Vector3(0.05, 0.1, 0.05), Vector3(0, 1.54, 0), Color("cbb79c"))
	_put("bead", Vector3(0.07, 0.05, 0.07), Vector3(0, 1.6, 0), Color("cbb79c"))
	_put("shirt", Vector3(0.42, 0.62, 0.15), Vector3(0, 1.22, 0), worn)
	if _dice.randf() < 0.5:
		_put("skirt", Vector3(0.44, 0.56, 0.16), Vector3(0, 0.68, 0), below)
		_put("rod", Vector3(0.035, 0.42, 0.035), Vector3(0, 0.21, 0), DARK)
	else:
		for side: float in [-1.0, 1.0]:
			_put("rod", Vector3(0.18, 0.78, 0.13), Vector3(side * 0.085, 0.55, 0), below, Vector3(0, 0, side * 2.0))
			# A sleeve, hanging.
			_put("rod", Vector3(0.12, 0.5, 0.1), Vector3(side * 0.235, 1.22, 0), worn.darkened(0.08), Vector3(0, 0, side * 9.0))
	if _dice.randf() < 0.5:
		_put("bloom", Vector3(0.22, 0.09, 0.17), Vector3(0, 1.5, 0), _pick(BRIGHT))
	_put("jar", Vector3(0.3, 0.025, 0.13), Vector3(0, 0.015, 0), DARK)


## Shirts on their hangers, fresh from the press.
func hangers() -> void:
	_rod(Vector3(-0.42, 1.56, 0), Vector3(0.42, 1.56, 0), 0.03, STEEL)
	for k in 3:
		var x := (k - 1) * 0.26
		var color := _pick([PAPER, Color("cfe0ea"), Color("e9d3c4"), COLORS[4], COLORS[5]])
		_rod(Vector3(x, 1.56, 0), Vector3(x, 1.46, 0), 0.02, STEEL)
		_put("shirt", Vector3(0.3, 0.78, 0.1), Vector3(x, 1.08, -0.01 * k), color)
		for side: float in [-1.0, 1.0]:
			_put("rod", Vector3(0.08, 0.46, 0.07), Vector3(x + side * 0.13, 1.18, 0.01), color.darkened(0.1), Vector3(0, 0, side * 7.0))
	for k in 3:
		_put("packet", Vector3(0.34, 0.07, 0.12), Vector3(-0.18, 0.04 + k * 0.075, 0), _pick(COLORS))
		_put("packet", Vector3(0.3, 0.07, 0.12), Vector3(0.2, 0.04 + k * 0.075, 0), PAPER.darkened(0.06 * k))


func shoes(y: float) -> void:
	_along("shoes", func(x: float) -> float:
		var color := _pick([Color("8b4f33"), Color("2f3136"), Color("e8574f"), Color("3f7fc4"), PAPER, Color("a9764a")])
		var heel := _dice.randf() < 0.3
		_card(Vector2(0.2, 0.025), Vector3(x + 0.11, y + 0.012, -0.045), DARK if color != DARK else BRASS)
		_put("bloom", Vector3(0.15, 0.09, 0.085), Vector3(x + 0.075, y + 0.045, 0), color)
		_put("jar", Vector3(0.095, 0.15 if heel else 0.1, 0.08), Vector3(x + 0.165, y + (0.095 if heel else 0.07), 0), color)
		return 0.235)


func glasses(y: float) -> void:
	_along("glasses", func(x: float) -> float:
		var frame := _pick([DARK, Color("8b4f33"), BRASS, Color("e8574f"), Color("3f7fc4")])
		for side: float in [0.0, 1.0]:
			_put("spot", Vector3(0.105, 0.09, 1), Vector3(x + 0.06 + side * 0.115, y + 0.09, -0.01), frame)
			_put("spot", Vector3(0.08, 0.066, 1), Vector3(x + 0.06 + side * 0.115, y + 0.09, -0.014), Color("55707f") if frame != BRASS else Color("7fa395"))
		_card(Vector2(0.03, 0.014), Vector3(x + 0.1175, y + 0.1, -0.01), frame)
		return 0.29)


# --- On shelves --------------------------------------------------------------------------------

func books(y: float) -> void:
	_along("books", func(x: float) -> float:
		if _dice.randf() < 0.16:  # (one with its cover to the street)
			var cover := _pick(BRIGHT)
			_put("packet", Vector3(0.16, 0.24, 0.03), Vector3(x + 0.09, y + 0.12, -0.02), cover)
			_card(Vector2(0.11, 0.035), Vector3(x + 0.09, y + 0.18, -0.037), PAPER)
			_card(Vector2(0.08, 0.08), Vector3(x + 0.09, y + 0.09, -0.037), _pick(COLORS))
			return 0.19
		var broad := _dice.randf_range(0.034, 0.062)
		var tall := _dice.randf_range(0.19, 0.29)
		var color := _pick(COLORS + BRIGHT).darkened(_dice.randf_range(0.0, 0.35))
		_card(Vector2(broad, tall), Vector3(x + broad * 0.5, y + tall * 0.5, -0.03 - broad * 0.3), color)  # (its back is all one sees of it)
		if broad > 0.046:
			_card(Vector2(broad, 0.022), Vector3(x + broad * 0.5, y + tall * 0.8, -0.034 - broad * 0.3), PAPER if _dice.randf() < 0.6 else BRASS)
		return broad + 0.003)


## Sleeves with their fronts to the street, a record half out of one here and there.
func records(y: float) -> void:
	_along("records", func(x: float) -> float:
		var ground := _pick(COLORS + BRIGHT)
		var ink := _pick([PAPER, DARK, BRIGHT[2], BRIGHT[1]])
		var at := Vector3(x + 0.18, y + 0.17, -0.02)
		if _dice.randf() < 0.4:
			_put("disc", Vector3(0.3, 0.3, 1), at + Vector3(0.05, 0.05, 0.005), Color("18181b"))
			_put("disc", Vector3(0.1, 0.1, 1), at + Vector3(0.05, 0.05, 0.004), BRIGHT[0])
		_card(Vector2(0.33, 0.33), at + Vector3(0, 0, -0.008), ground)
		match _dice.randi() % 3:
			0:
				_put("disc", Vector3(0.21, 0.21, 1), at + Vector3(0, 0.01, -0.012), ink)
			1:
				for k in 3:
					_card(Vector2(0.27 - k * 0.06, 0.035), at + Vector3(0, -0.08 + k * 0.07, -0.012), ink)
			_:
				_put("disc", Vector3(0.14, 0.14, 1), at + Vector3(0.05, 0.06, -0.012), ink)
				_card(Vector2(0.33, 0.1), at + Vector3(0, -0.11, -0.012), ground.darkened(0.4))
		return 0.385)


## Bottles and packets with labels, a green cross on a few.
func medicine(y: float) -> void:
	_along("medicine", func(x: float) -> float:
		if _dice.randf() < 0.5:
			var tall := _dice.randf_range(0.17, 0.27)
			var glass := _pick([Color("8a5a34"), Color("d9e6e6"), Color("4f7ca3"), Color("e8d9c0")])
			_bottle(Vector3(x + 0.05, y, 0), glass, tall)
			_card(Vector2(0.062, tall * 0.3), Vector3(x + 0.05, y + tall * 0.32, -0.045), PAPER)
			return 0.1
		var size := Vector2(_dice.randf_range(0.1, 0.16), _dice.randf_range(0.12, 0.2))
		var band := _pick([Color("3c9a68"), Color("3f7fc4"), Color("d8695b"), Color("2ea3a0")])
		_put("packet", Vector3(size.x, size.y, 0.08), Vector3(x + size.x * 0.5, y + size.y * 0.5, 0), PAPER)
		_card(Vector2(size.x, size.y * 0.28), Vector3(x + size.x * 0.5, y + size.y * 0.2, -0.042), band)
		if _dice.randf() < 0.4:
			for turn: Vector2 in [Vector2(0.06, 0.02), Vector2(0.02, 0.06)]:
				_card(turn, Vector3(x + size.x * 0.5, y + size.y * 0.66, -0.042), band)
		return size.x + 0.02)


## Tins, cartons and bottles, a crate of fruit at the bottom.
func groceries(y: float) -> void:
	if y < 0.1 and _dice.randf() < 0.75:
		var fruit := _pick([Color("e2813a"), Color("c4473c"), Color("7fa648"), Color("e5c53f")])
		_put("packet", Vector3(0.66, 0.14, 0.12), Vector3(0, y + 0.07, 0), WOOD)
		_put("packet", Vector3(0.66, 0.012, 0.125), Vector3(0, y + 0.075, 0), WOOD.darkened(0.3))
		for k in 9:
			_dab(Vector3(0.12, 0.12, 0.1), Vector3((k % 5 - 2.0 + 0.5 * (k / 5)) * 0.125, y + 0.165 + 0.07 * (k / 5), -0.01 + 0.02 * (k / 5)), fruit.lightened(0.08 * (k % 3)))
		return
	_along("groceries", func(x: float) -> float:
		var color := _pick(BRIGHT + COLORS)
		match _dice.randi() % 4:
			0:  # tins, one on another
				for k in 1 + _dice.randi() % 2:
					_put("jar", Vector3(0.09, 0.115, 0.08), Vector3(x + 0.05, y + 0.06 + k * 0.12, 0), color)
					_card(Vector2(0.062, 0.05), Vector3(x + 0.05, y + 0.06 + k * 0.12, -0.041), PAPER)
				return 0.105
			1:  # a bottle
				var tall := _dice.randf_range(0.24, 0.32)
				_bottle(Vector3(x + 0.05, y, 0), _pick([Color("4c8a3d"), Color("8f2f2a"), Color("e9b45f"), Color("d9e6e6")]), tall)
				_card(Vector2(0.068, 0.07), Vector3(x + 0.05, y + tall * 0.32, -0.046), color.lightened(0.3))
				return 0.105
			2:  # a carton with a peaked top
				_put("packet", Vector3(0.095, 0.19, 0.08), Vector3(x + 0.055, y + 0.095, 0), PAPER)
				_put("prism", Vector3(0.095, 0.06, 0.08), Vector3(x + 0.055, y + 0.22, 0), color)
				_card(Vector2(0.095, 0.07), Vector3(x + 0.055, y + 0.06, -0.042), color)
				return 0.12
		var tall := _dice.randf_range(0.2, 0.3)
		_put("packet", Vector3(0.17, tall, 0.07), Vector3(x + 0.09, y + tall * 0.5, 0), color)
		_put("spot", Vector3(0.11, 0.11, 1), Vector3(x + 0.09, y + tall * 0.42, -0.037), color.lightened(0.55))
		_card(Vector2(0.13, 0.035), Vector3(x + 0.09, y + tall * 0.82, -0.037), PAPER)
		return 0.195)


func bread(y: float) -> void:
	if y < 0.2:  # sticks of it in a basket
		_put("packet", Vector3(0.66, 0.2, 0.12), Vector3(0, y + 0.1, 0), Color("b98d55"))
		for k in 3:
			_put("packet", Vector3(0.67, 0.014, 0.125), Vector3(0, y + 0.045 + k * 0.06, 0), Color("8a6238"))
		for k in 6:
			_put("bloom", Vector3(0.085, 0.36, 0.08), Vector3((k - 2.5) * 0.1, y + 0.24, 0.01 * (k % 2)), _pick(CRUST), Vector3(0, 0, -14 + k * 6))
		return
	if y > 0.9:  # cakes on stands
		for x: float in [-0.19, 0.19]:
			var icing := _pick([Color("f6e6ea"), Color("ef9fb8"), Color("6b4230"), Color("f3e3b0")])
			_turned("cake stand", [Vector2(0.07, 0.0), Vector2(0.015, 0.02), Vector2(0.015, 0.09), Vector2(0.16, 0.1), Vector2(0.155, 0.115)], Vector3(x, y, 0), PAPER)
			_put("jar", Vector3(0.24, 0.12, 0.11), Vector3(x, y + 0.175, 0), icing.darkened(0.12))
			_put("jar", Vector3(0.25, 0.03, 0.12), Vector3(x, y + 0.24, 0), icing)
			for k in 3:
				_dab(Vector3(0.045, 0.045, 0.045), Vector3(x + (k - 1) * 0.07, y + 0.268, -0.02), BRIGHT[0])
		return
	for k in 4:  # loaves, scored across
		var x := (k - 1.5) * 0.185
		var crust := _pick(CRUST)
		_put("bloom", Vector3(0.17, 0.19, 0.12), Vector3(x, y + 0.075, 0), crust)
		for cut: float in [-0.035, 0.03]:
			_card(Vector2(0.075, 0.012), Vector3(x + cut, y + 0.11, -0.055), Color("f0d9ac"))


## Vases and bowls.
func pots(y: float) -> void:
	_along("pots", func(x: float) -> float:
		var glaze := _pick([Color("2f6d8e"), Color("c98f6b"), PAPER, Color("6fa8a0"), Color("8f4a35"), Color("3b3f46")])
		match _dice.randi() % 3:
			0:
				_turned("vase", [Vector2(0.06, 0.0), Vector2(0.105, 0.13), Vector2(0.08, 0.24), Vector2(0.035, 0.31), Vector2(0.055, 0.36)], Vector3(x + 0.11, y, 0), glaze)
			1:
				_turned("bowl", [Vector2(0.045, 0.0), Vector2(0.05, 0.02), Vector2(0.12, 0.12)], Vector3(x + 0.11, y, 0), glaze)
				_put("jar", Vector3(0.21, 0.02, 0.17), Vector3(x + 0.11, y + 0.112, 0), glaze.darkened(0.35))
			_:
				_turned("jug", [Vector2(0.075, 0.0), Vector2(0.1, 0.08), Vector2(0.07, 0.2), Vector2(0.075, 0.26)], Vector3(x + 0.11, y, 0), glaze)
				_ring(0.06, 0.042, Vector3(x + 0.19, y + 0.14, 0.02), glaze, 8)
		return 0.235)


## A pawn shop's window: a guitar over a tray of watches, a camera, a clock.
func treasure(y: float) -> void:
	if y > 0.5:
		_guitar(Vector3(0.2, y - 0.72, 0.03), 0.92)
		_ring(0.13, 0.105, Vector3(-0.2, y + 0.3, 0), BRASS, 12)
		_put("disc", Vector3(0.22, 0.22, 1), Vector3(-0.2, y + 0.3, 0), PAPER)
		_rod(Vector3(-0.2, y + 0.3, -0.01), Vector3(-0.2, y + 0.38, -0.01), 0.012, DARK)
		_rod(Vector3(-0.2, y + 0.3, -0.01), Vector3(-0.14, y + 0.28, -0.01), 0.012, DARK)
		return
	_put("packet", Vector3(0.38, 0.12, 0.12), Vector3(-0.18, y + 0.06, 0), Color("5b2f45"))
	for k in 4:
		_ring(0.032, 0.02, Vector3(-0.31 + k * 0.09, y + 0.15, -0.03), BRASS if k % 2 == 0 else STEEL, 6)
	_put("packet", Vector3(0.2, 0.13, 0.08), Vector3(-0.2, y + 0.29, 0.02), DARK)
	_ring(0.05, 0.03, Vector3(-0.2, y + 0.29, -0.03), STEEL, 10)
	_put("packet", Vector3(0.07, 0.03, 0.06), Vector3(-0.2, y + 0.37, 0.02), STEEL)


# --- Things that stand by themselves -----------------------------------------------------------

func plants() -> void:
	var leaf := _pick(LEAVES)
	var tall := _dice.randf_range(0.5, 0.95)
	_put("pot", Vector3(0.28, 0.28, 0.13), Vector3(0, 0.14, 0), CLAY if _dice.randf() < 0.6 else _pick([PAPER, Color("4f7ca3")]))
	match _dice.randi() % 3:
		0:  # long leaves, bending out
			tall = minf(tall, 0.66)
			for k in 7:
				var lean := (k - 3) * 11.0
				var up := Vector3(sin(deg_to_rad(lean)), cos(deg_to_rad(lean)), 0)
				_put("bloom", Vector3(0.09, tall * (1.0 - absf(lean) * 0.005), 0.03), Vector3(0, 0.26, 0.01 * (k % 3)) + up * tall * 0.45, leaf.lightened(0.05 * (k % 3)), Vector3(0, 0, -lean))
		1:  # a small tree, clipped round
			_rod(Vector3(0, 0.27, 0), Vector3(0, 0.6, 0), 0.04, Color("7a5c42"))
			_put("bush", Vector3(0.42, 0.42, 0.15), Vector3(0, 0.78, 0), leaf)
			_put("bloom", Vector3(0.26, 0.24, 0.13), Vector3(0.02, 1.05, 0), leaf.lightened(0.08))
		_:  # a bush in flower
			for k in 5:
				_put("bloom", Vector3(0.24, 0.24, 0.13), Vector3(cos(k * 1.3) * 0.11, 0.4 + (k % 3) * 0.12, 0), leaf.lightened(0.04 * k))
			for k in 6:
				_dab(Vector3(0.075, 0.075, 0.05), Vector3(cos(k * 2.4) * 0.15, 0.36 + (k % 4) * 0.12, -0.05), BRIGHT[4])


## Cut flowers in buckets, two rows of them.
func flowers() -> void:
	for level in 2:
		var y := 0.04 + level * 0.62
		_put("packet", Vector3(0.62, 0.04, 0.12), Vector3(0, y - 0.01, 0.02), WOOD)
		for k in 2 + level % 2:
			var x := (k - (1.0 if level == 1 else 0.5)) * (0.2 if level == 1 else 0.29)
			_put("pot", Vector3(0.17, 0.2, 0.1), Vector3(x, y + 0.11, 0), STEEL if _dice.randf() < 0.5 else _pick(COLORS))
			var bloom := _pick([Color("e0567a"), Color("f2b23c"), Color("f4f0e6"), Color("c84fa0"), Color("e8574f"), Color("8f7fd0")])
			_put("bloom", Vector3(0.24, 0.17, 0.1), Vector3(x, y + 0.27, 0.02), LEAVES[k % 3])
			for n in 5:
				_dab(Vector3(0.105, 0.1, 0.07), Vector3(x + cos(n * 1.257) * 0.075, y + 0.35 + sin(n * 1.257) * 0.06, -0.01 - 0.002 * n), bloom.lightened(0.06 * (n % 3)))


## A bicycle, seen from the side.
func bikes() -> void:
	var paint := _pick(BRIGHT)
	var hub := 0.35
	for x: float in [-0.5, 0.5]:
		_ring(0.33, 0.295, Vector3(x, hub, 0), Color("1c1c1f"), 18)
		_put("spot", Vector3(0.06, 0.06, 1), Vector3(x, hub, -0.02), STEEL)
		for k in 4:
			var out := Vector3(cos(k * PI / 4.0), sin(k * PI / 4.0), 0) * 0.3
			_rod(Vector3(x, hub, 0) - out, Vector3(x, hub, 0) + out, 0.007, STEEL)
	var low := Vector3(0.05, 0.31, 0)
	var seat := Vector3(0.17, 0.82, 0)
	var head := Vector3(-0.35, 0.8, 0)
	for bar: Array in [[low, seat], [low, head + Vector3(0.01, -0.06, 0)], [seat - Vector3(0.015, 0.06, 0), head], [low, Vector3(0.5, hub, 0)], [seat - Vector3(0.015, 0.06, 0), Vector3(0.5, hub, 0)], [head, Vector3(-0.5, hub, 0)]]:
		_rod(bar[0], bar[1], 0.036, paint)
	_rod(head, head + Vector3(0.03, 0.14, 0), 0.03, STEEL)
	_rod(head + Vector3(-0.07, 0.16, 0), head + Vector3(0.08, 0.13, 0), 0.035, DARK)
	_put("bloom", Vector3(0.26, 0.07, 0.11), seat + Vector3(0.03, 0.03, 0), DARK)
	_ring(0.09, 0.06, low + Vector3(0, 0, -0.03), STEEL, 10)
	_rod(low + Vector3(-0.09, -0.12, -0.04), low + Vector3(0.09, 0.12, -0.04), 0.025, DARK)
	# On the wall over it, two tyres and a sign.
	for x: float in [-0.55, -0.35]:
		_ring(0.2, 0.17, Vector3(x, 1.36, 0.06), Color("1c1c1f"), 14)
	_card(Vector2(0.62, 0.3), Vector3(0.32, 1.38, 0.06), paint.darkened(0.25))
	for x: float in [0.18, 0.46]:
		_ring(0.075, 0.055, Vector3(x, 1.34, 0.06), PAPER, 10)
	for bar: Array in [[Vector2(0.18, 1.34), Vector2(0.25, 1.43)], [Vector2(0.25, 1.43), Vector2(0.39, 1.43)], [Vector2(0.39, 1.45), Vector2(0.46, 1.34)], [Vector2(0.25, 1.42), Vector2(0.31, 1.34)], [Vector2(0.31, 1.34), Vector2(0.39, 1.43)]]:
		_rod(Vector3(bar[0].x, bar[0].y, 0.035), Vector3(bar[1].x, bar[1].y, 0.035), 0.016, PAPER)


func _guitar(at: Vector3, size: float) -> void:
	var wood := _pick([Color("b5652f"), Color("8f2f2a"), Color("d9a35c"), Color("2f5a6e")])
	for part: Array in [[0.34, 0.2], [0.26, 0.42]]:
		_put("disc", Vector3(part[0] * size, part[0] * size, 1), at + Vector3(0, float(part[1]) * size, -0.015), wood.darkened(0.45))
		_put("disc", Vector3((part[0] - 0.03) * size, (part[0] - 0.03) * size, 1), at + Vector3(0, float(part[1]) * size, -0.03), wood)
	_put("spot", Vector3(0.1 * size, 0.1 * size, 1), at + Vector3(0, 0.33 * size, -0.034), DARK)
	_put("packet", Vector3(0.05 * size, 0.58 * size, 0.03), at + Vector3(0, 0.78 * size, -0.025), Color("4b3324"))
	_put("packet", Vector3(0.09 * size, 0.13 * size, 0.03), at + Vector3(0, 1.11 * size, -0.02), wood.darkened(0.3))
	_put("packet", Vector3(0.13 * size, 0.03 * size, 0.02), at + Vector3(0, 0.15 * size, -0.036), DARK)


## A guitar on a stand, a microphone on its own, a loudspeaker under it.
func music() -> void:
	_guitar(Vector3(-0.24, 0.14, 0), 1.0)
	_rod(Vector3(-0.38, 0, 0), Vector3(-0.24, 0.3, 0.03), 0.025, DARK)
	_rod(Vector3(-0.1, 0, 0), Vector3(-0.24, 0.3, 0.03), 0.025, DARK)
	_put("packet", Vector3(0.4, 0.46, 0.13), Vector3(0.24, 0.23, 0.01), Color("26272b"))
	_ring(0.14, 0.1, Vector3(0.24, 0.23, -0.055), STEEL, 12)
	_put("disc", Vector3(0.12, 0.12, 1), Vector3(0.24, 0.23, -0.06), Color("4a4d52"))
	_rod(Vector3(0.24, 0.46, 0.02), Vector3(0.24, 1.36, 0.02), 0.022, STEEL)
	_rod(Vector3(0.24, 1.34, 0.02), Vector3(0.14, 1.45, -0.01), 0.022, STEEL)
	_put("bloom", Vector3(0.085, 0.1, 0.08), Vector3(0.115, 1.48, -0.01), DARK)


## Tools on a board, paint in tins under it.
func tools() -> void:
	_put("packet", Vector3(0.86, 0.86, 0.02), Vector3(0, 1.12, 0.06), Color("cdb68c"))
	var handle := _pick([BRIGHT[0], BRIGHT[2], BRIGHT[3]])
	# A hammer, a spanner, a saw, a screwdriver.
	_rod(Vector3(-0.32, 0.8, 0.02), Vector3(-0.32, 1.26, 0.02), 0.045, WOOD.darkened(0.2))
	_put("packet", Vector3(0.2, 0.07, 0.06), Vector3(-0.32, 1.29, 0.01), Color("5a5d62"))
	_rod(Vector3(-0.13, 0.86, 0.02), Vector3(-0.13, 1.24, 0.02), 0.04, STEEL)
	_ring(0.06, 0.03, Vector3(-0.13, 1.3, 0.02), STEEL, 6)
	_ring(0.045, 0.022, Vector3(-0.13, 0.83, 0.02), STEEL, 8)
	_put("prism", Vector3(0.16, 0.46, 0.012), Vector3(0.1, 1.2, 0.02), Color("c7cbce"))
	_put("packet", Vector3(0.17, 0.13, 0.05), Vector3(0.1, 0.91, 0.01), handle)
	_rod(Vector3(0.32, 1.06, 0.02), Vector3(0.32, 1.32, 0.02), 0.02, STEEL)
	_rod(Vector3(0.32, 0.88, 0.02), Vector3(0.32, 1.06, 0.02), 0.055, handle)
	for k in 7:
		var up := k / 4
		var at := Vector3((k % 4 - 1.5 + 0.5 * up) * 0.21, 0.1 + up * 0.21, 0)
		_put("jar", Vector3(0.19, 0.19, 0.12), at, STEEL)
		_put("jar", Vector3(0.194, 0.09, 0.125), at, _pick(BRIGHT))


func tyres() -> void:
	for k in 3:
		_put("jar", Vector3(0.66, 0.15, 0.14), Vector3(0, 0.085 + k * 0.165, 0), Color("232326"))
		_put("jar", Vector3(0.67, 0.02, 0.145), Vector3(0, 0.085 + k * 0.165, 0), Color("4a4d52"))
	_ring(0.31, 0.19, Vector3(0, 0.84, 0), Color("232326"), 18)
	_ring(0.19, 0.14, Vector3(0, 0.84, 0), STEEL, 12)
	for k in 5:
		var out := Vector3(cos(k * TAU / 5.0 + 0.3), sin(k * TAU / 5.0 + 0.3), 0)
		_rod(Vector3(0, 0.84, 0) + out * 0.02, Vector3(0, 0.84, 0) + out * 0.17, 0.045, STEEL)
	_card(Vector2(0.6, 0.2), Vector3(0, 1.4, 0.06), _pick(BRIGHT))
	_card(Vector2(0.44, 0.05), Vector3(0, 1.4, 0.055), PAPER)


func phones() -> void:
	for level in 2:
		var y := 0.42 + level * 0.44
		_put("packet", Vector3(0.6, 0.03, 0.12), Vector3(0, y, 0.02), PAPER)
		for k in 3:
			var at := Vector3((k - 1) * 0.19, y + 0.14, 0)
			_put("packet", Vector3(0.11, 0.21, 0.02), at, DARK)
			_glow("pane", Vector3(0.095, 0.18, 1), at + Vector3(0, 0, -0.013), [Color("6fc4ff"), Color("ff9f6f"), Color("8fe0b0"), Color("b89aff")][_dice.randi() % 4])
	var ground := _pick(BRIGHT)
	_card(Vector2(0.56, 0.34), Vector3(0, 1.45, 0.05), ground)
	_put("packet", Vector3(0.12, 0.24, 0.02), Vector3(-0.14, 1.45, 0.03), PAPER)
	_card(Vector2(0.095, 0.17), Vector3(-0.14, 1.46, 0.015), DARK)
	for k in 3:
		_card(Vector2(0.2 - k * 0.04, 0.03), Vector3(0.12 - k * 0.02, 1.52 - k * 0.07, 0.045), PAPER)


## A bear, a ball, bricks, a kite over them.
func toys() -> void:
	var fur := _pick([Color("a9764a"), Color("d9b98a"), Color("7d8f9a")])
	_put("bead", Vector3(0.3, 0.34, 0.14), Vector3(-0.22, 0.19, 0), fur)
	_put("bead", Vector3(0.24, 0.22, 0.14), Vector3(-0.22, 0.43, 0), fur)
	_put("bloom", Vector3(0.1, 0.08, 0.05), Vector3(-0.22, 0.4, -0.06), fur.lightened(0.35))
	for side: float in [-1.0, 1.0]:
		_put("bloom", Vector3(0.09, 0.09, 0.06), Vector3(-0.22 + side * 0.09, 0.54, 0), fur)
		_put("bloom", Vector3(0.12, 0.13, 0.12), Vector3(-0.22 + side * 0.12, 0.06, -0.02), fur.lightened(0.1))
		_dab(Vector3(0.034, 0.034, 0.03), Vector3(-0.22 + side * 0.045, 0.46, -0.065), DARK)
	_put("bead", Vector3(0.26, 0.26, 0.14), Vector3(0.1, 0.13, 0), _pick(BRIGHT))
	_put("bead", Vector3(0.265, 0.07, 0.145), Vector3(0.1, 0.13, 0), PAPER)
	for k in 4:
		_put("packet", Vector3(0.13, 0.13, 0.12), Vector3(0.33 - (k / 3) * 0.02, 0.065 + (k % 3) * 0.135, 0) if k < 3 else Vector3(0.1, 0.33, 0.02), BRIGHT[(k + 1) % 6])
	var kite := Vector3(0.06, 1.2, 0.04)
	var paint := _pick(BRIGHT)
	for half: Array in [[Vector3(0, 0.3, 0), Vector3(-0.2, 0.05, 0), paint], [Vector3(0, 0.3, 0), Vector3(0.2, 0.05, 0), PAPER], [Vector3(0, -0.3, 0), Vector3(-0.2, 0.05, 0), PAPER], [Vector3(0, -0.3, 0), Vector3(0.2, 0.05, 0), paint]]:
		var sheet := CityShapes.Sheet.new()
		sheet.triangle(Vector3(0, 0.05, 0), half[0], half[1], Vector3.FORWARD)
		_shape(sheet.shape(), kite, half[2])
	for k in 3:
		_put("prism", Vector3(0.08, 0.05, 0.01), kite + Vector3(0.03 * (k % 2), -0.36 - k * 0.09, 0), BRIGHT[k])


## Washing machines, one on another.
func washers() -> void:
	for level in 2:
		var y := 0.03 + level * 0.8
		_put("packet", Vector3(0.7, 0.76, 0.12), Vector3(0, y + 0.38, 0.01), Color("eceeec"))
		_card(Vector2(0.66, 0.12), Vector3(0, y + 0.67, -0.052), Color("b9c6cc"))
		_put("disc", Vector3(0.05, 0.05, 1), Vector3(0.24, y + 0.67, -0.056), DARK)
		_ring(0.25, 0.195, Vector3(0, y + 0.31, -0.045), STEEL, 16)
		_put("disc", Vector3(0.4, 0.4, 1), Vector3(0, y + 0.31, -0.052), Color("38505c"))
		if level == 0 or _dice.randf() < 0.5:  # (somebody's washing in it)
			for k in 3:
				_put("disc", Vector3(0.17, 0.12, 1), Vector3((k - 1) * 0.08, y + 0.22 + 0.03 * (k % 2), -0.056), _pick(COLORS))


## A cabinet with its screen on.
func arcade() -> void:
	var side := _pick([Color("5b3fa0"), Color("c4344f"), Color("1f7a8c"), Color("e08a2a")])
	_put("packet", Vector3(0.62, 1.56, 0.12), Vector3(0, 0.78, 0.02), side)
	_card(Vector2(0.52, 0.2), Vector3(0, 1.42, -0.045), DARK)
	_glow("pane", Vector3(0.46, 0.13, 1), Vector3(0, 1.42, -0.05), _pick([Color("ffd24a"), Color("ff6fc0"), Color("6fe6e0")]))
	_card(Vector2(0.52, 0.46), Vector3(0, 1.03, -0.045), Color("121218"))
	var spark := _pick([Color("5fe08a"), Color("6fc4ff"), Color("ff8a5a")])
	for k in 9:  # (whatever is coming down in rows on it)
		_glow("pane", Vector3(0.05, 0.035, 1), Vector3((k % 3 - 1) * 0.12 + 0.03 * (k / 3), 1.16 - (k / 3) * 0.08, -0.05), spark)
	_glow("pane", Vector3(0.08, 0.03, 1), Vector3(0.05, 0.85, -0.05), PAPER)
	_put("packet", Vector3(0.62, 0.07, 0.17), Vector3(0, 0.74, -0.02), DARK)
	_put("bead", Vector3(0.05, 0.05, 0.05), Vector3(-0.14, 0.84, -0.06), BRIGHT[0])
	_rod(Vector3(-0.14, 0.77, -0.06), Vector3(-0.14, 0.83, -0.06), 0.015, STEEL)
	for k in 3:
		_put("bloom", Vector3(0.045, 0.03, 0.045), Vector3(0.05 + k * 0.08, 0.785, -0.07), BRIGHT[k + 1])
	_card(Vector2(0.3, 0.3), Vector3(0, 0.36, -0.045), side.darkened(0.4))
	_card(Vector2(0.06, 0.1), Vector3(-0.06, 0.38, -0.05), STEEL)
	_card(Vector2(0.06, 0.1), Vector3(0.06, 0.38, -0.05), STEEL)


# --- Over a bar --------------------------------------------------------------------------------

func _lamp_over() -> void:
	var shade := _pick(COLORS)
	_rod(Vector3(0, 1.38, 0), Vector3(0, 1.8, 0), 0.014, DARK)
	_put("cone", Vector3(0.3, 0.16, 0.14), Vector3(0, 1.32, 0), shade)
	_glow("bead", Vector3(0.12, 0.1, 0.1), Vector3(0, 1.24, 0), Color("ffe2a8"))


func _stool(x: float) -> void:
	_rod(Vector3(x, 0.0, -0.02), Vector3(x, 0.36, -0.02), 0.03, STEEL)
	_put("jar", Vector3(0.24, 0.05, 0.12), Vector3(x, 0.38, -0.01), Color("8f2f2a"))


func bar() -> void:
	_lamp_over()
	_stool(0.0)
	var glasses := [Color("4c8a3d"), Color("8f2f2a"), Color("c98a35"), Color("4f7ca3"), Color("d9e6e6")]
	for k in 4:
		var tall := _dice.randf_range(0.27, 0.36)
		_bottle(Vector3(-0.22 + k * 0.1, COUNTER_Y, 0.03), glasses[_dice.randi() % 5], tall)
	_turned("wine glass", [Vector2(0.035, 0.0), Vector2(0.008, 0.01), Vector2(0.008, 0.09), Vector2(0.042, 0.14), Vector2(0.034, 0.19)], Vector3(0.22, COUNTER_Y, -0.01), Color("e6eeee"))


func cafe() -> void:
	_lamp_over()
	_stool(0.0)
	var china := _pick(COLORS)
	for k in 2:
		_put("jar", Vector3(0.13, 0.012, 0.1), Vector3(-0.17 + k * 0.17, COUNTER_Y + 0.006, 0), PAPER)
		_cup(Vector3(-0.17 + k * 0.17, COUNTER_Y + 0.01, 0), china)
	# Something under a glass cover, or the pot it came from.
	if _dice.randf() < 0.5:
		_turned("coffee pot", [Vector2(0.065, 0.0), Vector2(0.075, 0.08), Vector2(0.045, 0.19), Vector2(0.05, 0.21), Vector2(0.012, 0.25)], Vector3(0.2, COUNTER_Y, 0.01), STEEL)
		_ring(0.045, 0.03, Vector3(0.275, COUNTER_Y + 0.11, 0.02), DARK, 8)
	else:
		_put("jar", Vector3(0.2, 0.02, 0.11), Vector3(0.2, COUNTER_Y + 0.06, 0), PAPER)
		_rod(Vector3(0.2, COUNTER_Y, 0), Vector3(0.2, COUNTER_Y + 0.06, 0), 0.03, PAPER)
		for k in 3:
			_put("bloom", Vector3(0.075, 0.07, 0.07), Vector3(0.14 + k * 0.06, COUNTER_Y + 0.095, 0), _pick(CRUST + [Color("6b4230")]))


## Bowls that steam, with their sticks across them, under a paper lantern.
func noodles() -> void:
	var red := _pick([Color("d8453a"), Color("e8903a"), Color("f0e2c4"), Color("f2c14e")])
	_rod(Vector3(0, 1.5, 0), Vector3(0, 1.8, 0), 0.012, DARK)
	_glow("bush", Vector3(0.28, 0.32, 0.14), Vector3(0, 1.33, 0), red)
	for y: float in [1.18, 1.49]:
		_put("jar", Vector3(0.12, 0.03, 0.09), Vector3(0, y, 0), DARK)
	_stool(0.0)
	for k in 2:
		var x := -0.14 + k * 0.29
		var glaze := _pick([Color("2f4a7a"), Color("b8382f"), DARK])
		_turned("noodle bowl", [Vector2(0.04, 0.0), Vector2(0.045, 0.015), Vector2(0.11, 0.09)], Vector3(x, COUNTER_Y, 0), glaze)
		_put("bloom", Vector3(0.18, 0.05, 0.09), Vector3(x, COUNTER_Y + 0.095, 0), Color("ecc77a"))
		_put("bloom", Vector3(0.05, 0.035, 0.04), Vector3(x + 0.04, COUNTER_Y + 0.12, -0.02), Color("6da545"))
		_rod(Vector3(x - 0.1, COUNTER_Y + 0.11, -0.03), Vector3(x + 0.13, COUNTER_Y + 0.17, -0.03), 0.011, WOOD)


## Ice cream: cones in a rack, and a big one over them.
func sweets() -> void:
	var tastes := [Color("f3b6c8"), Color("f6ecd2"), Color("8a5a3c"), Color("a8dcc0"), Color("f2c14e")]
	_put("cone", Vector3(0.26, 0.46, 0.13), Vector3(0, 1.16, 0), Color("d9a35c"), Vector3(0, 0, 180))
	for k in 3:
		_put("bush", Vector3(0.24, 0.22, 0.14), Vector3([-0.08, 0.08, 0.0][k], [1.44, 1.44, 1.56][k], 0), tastes[(k + _dice.randi()) % 5])
	for k in 4:
		var x := (k - 1.5) * 0.14
		_put("cone", Vector3(0.09, 0.17, 0.08), Vector3(x, COUNTER_Y + 0.09, 0), Color("d9a35c"), Vector3(0, 0, 180))
		_put("bloom", Vector3(0.11, 0.1, 0.09), Vector3(x, COUNTER_Y + 0.2, 0), tastes[(k + _dice.randi()) % 5])
	_stool(0.0)


# --- On the wall behind the glass --------------------------------------------------------------

## A tattooist's drawings: sheets of them, pinned up.
func ink() -> void:
	for k in 4:
		var at := Vector3((k % 2 - 0.5) * 0.32, 0.5 + (k / 2) * 0.56, 0.05)
		var line := _pick([Color("23364f"), Color("8f2f2a"), Color("2f5a45")])
		_put("packet", Vector3(0.29, 0.5, 0.012), at, PAPER.darkened(0.03 * (k % 2)))
		match (k + _dice.randi()) % 4:
			0:  # an anchor
				_rod(at + Vector3(0, -0.12, -0.01), at + Vector3(0, 0.12, -0.01), 0.02, line)
				_rod(at + Vector3(-0.055, 0.07, -0.01), at + Vector3(0.055, 0.07, -0.01), 0.02, line)
				_ring(0.03, 0.018, at + Vector3(0, 0.14, -0.005), line, 8)
				for side: float in [-1.0, 1.0]:
					_rod(at + Vector3(0, -0.12, -0.01), at + Vector3(side * 0.09, -0.05, -0.01), 0.022, line)
			1:  # a sun
				_put("disc", Vector3(0.11, 0.11, 1), at + Vector3(0, 0, -0.012), Color("e0a03a"))
				for n in 8:
					var out := Vector3(cos(n * PI / 4.0), sin(n * PI / 4.0), 0)
					_rod(at + out * 0.07 + Vector3(0, 0, -0.01), at + out * 0.12 + Vector3(0, 0, -0.01), 0.014, line)
			2:  # a rose
				_put("bloom", Vector3(0.13, 0.12, 0.03), at + Vector3(0, 0.05, -0.005), Color("c4344f"))
				_put("bloom", Vector3(0.06, 0.05, 0.03), at + Vector3(0, 0.06, -0.014), Color("8f2f2a"))
				_rod(at + Vector3(0, 0, -0.01), at + Vector3(0.02, -0.16, -0.01), 0.014, LEAVES[0])
				_put("bloom", Vector3(0.08, 0.035, 0.02), at + Vector3(0.05, -0.07, -0.01), LEAVES[0], Vector3(0, 0, 25))
			_:  # waves
				for n in 3:
					for step in 6:
						var from := Vector3((step - 3) * 0.036, 0.08 - n * 0.08 + 0.014 * (step % 2), -0.01)
						_rod(at + from, at + Vector3(from.x + 0.036, 0.08 - n * 0.08 + 0.014 * ((step + 1) % 2), -0.01), 0.014, line)


## Mirrors, and the pole that turns outside every barber's.
func barber() -> void:
	_put("packet", Vector3(0.13, 0.1, 0.13), Vector3(-0.27, 0.42, 0), STEEL)
	_glow("jar", Vector3(0.12, 0.72, 0.12), Vector3(-0.27, 0.83, 0), PAPER)
	for k in 6:
		var y := 0.52 + k * 0.115
		var band := CityShapes.Sheet.new()
		band.quad([Vector3(-0.06, y, 0), Vector3(0.06, y + 0.05, 0), Vector3(0.06, y + 0.09, 0), Vector3(-0.06, y + 0.04, 0)], [Vector3(-0.8, 0, -0.6), Vector3(0.8, 0, -0.6), Vector3(0.8, 0, -0.6), Vector3(-0.8, 0, -0.6)])
		_shape(band.shape(), Vector3(-0.27, 0, -0.05), Color("c4344f") if k % 2 == 0 else Color("2f5a9a"))
	_put("bead", Vector3(0.14, 0.12, 0.13), Vector3(-0.27, 1.24, 0), STEEL)
	_ring(0.23, 0.2, Vector3(0.12, 1.15, 0.03), BRASS, 16)
	_put("disc", Vector3(0.41, 0.41, 1), Vector3(0.12, 1.15, 0.03), Color("b9ced6"))
	_put("packet", Vector3(0.5, 0.04, 0.12), Vector3(0.12, 0.68, 0), WOOD)
	for k in 4:
		_bottle(Vector3(-0.05 + k * 0.11, 0.7, 0), _pick([Color("3f7fc4"), Color("4c8a3d"), Color("e9b45f"), PAPER]), 0.16 + 0.03 * (k % 2))


## Frames: a landscape, a face, what the shop prints, paints or has to let.
func pictures() -> void:
	for k in 3:
		var size: Vector2 = [Vector2(0.62, 0.44), Vector2(0.28, 0.38), Vector2(0.28, 0.38)][k]
		var at: Vector3 = [Vector3(0, 1.3, 0.04), Vector3(-0.17, 0.78, 0.04), Vector3(0.17, 0.78, 0.04)][k]
		_put("packet", Vector3(size.x, size.y, 0.03), at, _pick([BRASS, DARK, WOOD]))
		var inside := size - Vector2(0.06, 0.06)
		var sky := _pick([Color("bfe0ea"), Color("f7c59f"), Color("d9d2ee")])
		_card(inside, at + Vector3(0, 0, -0.017), sky)
		_put("disc", Vector3(0.1, 0.1, 1), at + Vector3(inside.x * 0.2, inside.y * 0.18, -0.019), _pick([Color("ffd76a"), Color("ef6f6c")]))
		_card(Vector2(inside.x, inside.y * 0.36), at + Vector3(0, -inside.y * 0.32, -0.021), _pick([Color("2ec4b6"), Color("4c8a3d"), Color("35506b")]))
		_put("prism", Vector3(inside.x * 0.5, inside.y * 0.4, 0.004), at + Vector3(-inside.x * 0.18, inside.y * 0.04, -0.019), _pick([Color("8b5d7c"), Color("6d7f8a"), Color("a4543a")]))
	_put("packet", Vector3(0.6, 0.26, 0.1), Vector3(0, 0.14, 0.01), WOOD)
	for k in 5:
		_put("jar", Vector3(0.05, 0.34, 0.05), Vector3(-0.2 + k * 0.1, 0.3, 0), _pick([PAPER, PAPER, COLORS[4]]), Vector3(0, 0, (k - 2) * 4.0))


## What is on tonight, or this week: core/posters.gd draws it.
func posters() -> void:
	Posters.pin(_parts, _next, Transform3D(Basis.from_scale(Vector3(1.25, 1.25, 1.0)), Vector3(0, 0.86, 0.05)))


# --- By the harbour ----------------------------------------------------------------------------

## A life buoy, a coil of rope, an anchor.
func ropes() -> void:
	_ring(0.27, 0.16, Vector3(-0.17, 1.24, 0.02), PAPER, 16)
	for k in 4:
		var out := Vector3(cos(k * PI * 0.5 + 0.78), sin(k * PI * 0.5 + 0.78), 0)
		_put("packet", Vector3(0.11, 0.13, 0.05), Vector3(-0.17, 1.24, -0.015) + out * 0.215, BRIGHT[0], Vector3(0, 0, 45 + k * 90))
	for k in 5:
		_put("jar", Vector3(0.42 - 0.02 * (k % 2), 0.075, 0.14), Vector3(-0.2, 0.04 + k * 0.078, 0), Color("cdb27c") if k % 2 == 0 else Color("b4975f"))
	var at := Vector3(0.24, 0.12, 0)
	var iron := _pick([DARK, Color("35506b"), BRASS, Color("8f2f2a")])
	_rod(at, at + Vector3(0, 0.95, 0), 0.06, iron)
	_rod(at + Vector3(-0.15, 0.74, 0), at + Vector3(0.15, 0.74, 0), 0.05, iron)
	_ring(0.075, 0.045, at + Vector3(0, 1.0, 0), iron, 10)
	for side: float in [-1.0, 1.0]:
		_rod(at, at + Vector3(side * 0.14, 0.05, 0), 0.06, iron)
		_rod(at + Vector3(side * 0.14, 0.05, 0), at + Vector3(side * 0.22, 0.2, 0), 0.05, iron)
		_put("prism", Vector3(0.12, 0.1, 0.04), at + Vector3(side * 0.225, 0.23, 0), iron, Vector3(0, 0, -side * 18.0))


## A surfboard on end, a mask and a snorkel by it.
func boards() -> void:
	var paint := _pick(BRIGHT)
	_put("bush", Vector3(0.4, 1.66, 0.09), Vector3(-0.06, 0.83, 0.03), PAPER)
	_put("bush", Vector3(0.3, 1.3, 0.09), Vector3(-0.06, 0.83, 0.015), paint)
	_card(Vector2(0.035, 1.3), Vector3(-0.06, 0.83, -0.032), PAPER)
	_put("packet", Vector3(0.17, 0.1, 0.06), Vector3(0.19, 0.28, -0.01), DARK)
	_card(Vector2(0.13, 0.065), Vector3(0.19, 0.28, -0.042), Color("7fc4d6"))
	_rod(Vector3(0.28, 0.22, 0), Vector3(0.28, 0.55, 0), 0.03, _pick(BRIGHT))


## An armchair, new covers on it.
func chairs() -> void:
	var cloth := _pick([Color("2f6d6a"), Color("c98f6b"), Color("8b5d7c"), Color("d9a83c"), Color("4f7ca3")])
	for x: float in [-0.26, 0.26]:
		_rod(Vector3(x, 0, 0), Vector3(x * 0.95, 0.14, 0), 0.04, Color("6b4a35"))
	_put("bush", Vector3(0.66, 0.92, 0.13), Vector3(0, 0.56, 0.04), cloth)
	_put("packet", Vector3(0.56, 0.17, 0.13), Vector3(0, 0.24, 0), cloth.darkened(0.1))
	_put("bloom", Vector3(0.52, 0.16, 0.13), Vector3(0, 0.36, 0), cloth.lightened(0.1))
	for x: float in [-0.33, 0.33]:
		_put("jar", Vector3(0.15, 0.36, 0.14), Vector3(x, 0.32, 0), cloth.darkened(0.06))
		_put("bloom", Vector3(0.17, 0.13, 0.14), Vector3(x, 0.52, 0), cloth)
	_put("bead", Vector3(0.24, 0.24, 0.08), Vector3(0.04, 0.5, -0.05), _pick(BRIGHT), Vector3(0, 0, 20))
	# Rolls of cloth on a rail over it.
	for k in 4:
		_put("jar", Vector3(0.15, 0.48, 0.11), Vector3((k - 1.5) * 0.2, 1.36, 0.02), _pick(COLORS))
		_put("jar", Vector3(0.05, 0.54, 0.05), Vector3((k - 1.5) * 0.2, 1.36, 0.02), WOOD)
