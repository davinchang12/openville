extends RefCounted
## What a room is furnished with. A room's file (content/base/rooms) names a piece in "put",
## and the static function of that name builds it into the room's mesh (core/room_mesh.gd):
##
##   static func chair(m: RoomMesh, p: Dictionary) -> void
##
## A piece stands on the floor round the origin and looks to -Z. What goes against a wall has
## its back on z = 0. `p` is the piece as the file has it: "wide", "color" and so on, each
## with something sensible when it is left out. A piece also says what is solid, what it lights and
## what can be done with it (RoomMesh.spot): the room's guests take such places, and you take
## what they leave free (core/indoors.gd).

const RoomMesh := preload("res://core/room_mesh.gd")
const Shapes := preload("res://core/shapes.gd")
const CityShapes := preload("res://core/city_shapes.gd")
const Wares := preload("res://core/wares.gd")

const GOODS := [Color("c8503c"), Color("e0a83c"), Color("3f7f8c"), Color("6c9a4e"), Color("e6dccb"), Color("7b5a8c"), Color("d9774a"), Color("35506e"), Color("a9c7c0"), Color("b03a52")]
const CLOTHES := [Color("35506e"), Color("e6dccb"), Color("b0503c"), Color("2c2f36"), Color("7d8f6a"), Color("d6a24a"), Color("9a6b8a"), Color("5f8ea0"), Color("c9b79c")]
const WOOD := Color("8a5f3c")
const DARK_WOOD := Color("4b3324")
const STEEL := Color("aeb4b8")
const BLACK := Color("26272b")
const WHITE := Color("efebe2")
const CHROME := Color("d5d9dc")
const WARM := Color("ffd9a0")
## Where the seat of a chair carries whoever sits on it: how much higher than a bench (m).
const STOOL_LIFT := 0.27
const RoomLooks := RoomMesh.LOOKS


static func has(kind: String) -> bool:
	return _known().has(kind)


static func _known() -> Dictionary:
	if _kinds.is_empty():
		for method: Dictionary in (load("res://core/furniture.gd") as Script).get_script_method_list():
			_kinds[String(method["name"])] = true
	return _kinds


static var _kinds := {}


static func build(m: RoomMesh, p: Dictionary) -> void:
	var kind := String(p["put"])
	if has(kind):
		(load("res://core/furniture.gd") as Script).call(kind, m, p)
	else:
		push_warning("No such furniture: " + kind)


static func _color(p: Dictionary, key: String, fallback: Color) -> Color:
	if not p.has(key):
		return fallback
	var said := String(p[key])
	return Color(said) if said.begins_with("#") else Content.color(said)


static func _look(p: Dictionary, key: String, fallback: int) -> int:
	return RoomLooks.get(String(p.get(key, "")), fallback)


## Dice of the piece's own: the same thing in the same place always looks the same.
static func _dice(m: RoomMesh, p: Dictionary) -> RandomNumberGenerator:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([p.get("put"), p.get("own", 0), m.here().origin.snappedf(0.1)])
	return dice


# --- Seats and tables --------------------------------------------------------------------------

static func chair(m: RoomMesh, p: Dictionary) -> void:
	var frame := _color(p, "frame", DARK_WOOD)
	var seat := _color(p, "color", Color("9c4a36"))
	m.cushion(Vector3(0.42, 0.07, 0.42), Vector3(0, 0.40, 0), seat)
	m.put(CityShapes.keep(["chair back"], func() -> Array: return CityShapes.extrude(CityShapes.plan(0.42, 0.045, [0.02, 0.02, 0.02, 0.02]), 0.0, 0.26, true, true)),
			Transform3D(Basis(Vector3.RIGHT, 0.14), Vector3(0, 0.62, 0.2)), seat if p.has("color") else frame, RoomMesh.CLOTH)
	for x: float in [-1.0, 1.0]:
		m.rod(Vector3(x * 0.17, 0, -0.17), Vector3(x * 0.17, 0.38, -0.16), 0.032, frame, RoomMesh.WOOD)
		m.rod(Vector3(x * 0.17, 0, 0.21), Vector3(x * 0.175, 0.86, 0.21), 0.032, frame, RoomMesh.WOOD)
	m.foot(Vector2(0.36, 0.36), Vector2.ZERO)
	m.spot("sit", Vector3(0, 0, 0.02), 0.0, {"table": p.get("table", false)})


static func stool(m: RoomMesh, p: Dictionary) -> void:
	m.drum(Vector3(0.36, 0.08, 0.36), Vector3(0, 0.67, 0), _color(p, "color", Color("9c4a36")), RoomMesh.CLOTH)
	m.drum(Vector3(0.375, 0.025, 0.375), Vector3(0, 0.625, 0), CHROME, RoomMesh.METAL)
	m.turned([[0.0, 0.2], [0.03, 0.18], [0.06, 0.035], [0.62, 0.03]], Vector3.ZERO, CHROME, RoomMesh.METAL)
	m.pipe([Vector3(-0.14, 0.26, -0.06), Vector3(-0.1, 0.26, -0.15), Vector3(0.1, 0.26, -0.15), Vector3(0.14, 0.26, -0.06)], 0.025, CHROME)
	m.foot(Vector2(0.2, 0.2), Vector2.ZERO)
	m.spot("sit", Vector3(0, STOOL_LIFT, 0.02), 0.0, {"table": true})


## A table with "chairs" round it (0 to 4); "square", "tall" (standing at it), "cloth".
static func table(m: RoomMesh, p: Dictionary) -> void:
	var wide := float(p.get("wide", 0.78))
	var high := 1.06 if p.get("tall", false) else 0.74
	var top := _color(p, "color", WOOD)
	if p.get("square", false):
		m.box(Vector3(wide, 0.045, wide), Vector3(0, high - 0.022, 0), top, RoomMesh.WOOD)
	else:
		m.drum(Vector3(wide, 0.04, wide), Vector3(0, high - 0.02, 0), top, _look(p, "look", RoomMesh.WOOD), 0.0, 20)
	m.turned([[0.0, 0.24], [0.025, 0.22], [0.06, 0.05], [0.4, 0.035], [high - 0.05, 0.06], [high - 0.03, 0.14]], Vector3.ZERO, BLACK, RoomMesh.METAL)
	m.solid(Vector3(wide * 0.6, high, wide * 0.6), Vector3(0, high * 0.5, 0))
	if p.get("candle", false):
		m.turned([[high, 0.035], [high + 0.09, 0.04]], Vector3(0, 0, 0), Color("ffb060"), RoomMesh.PLAIN, 1.6)
	else:
		m.turned([[high, 0.03], [high + 0.07, 0.035], [high + 0.09, 0.02]], Vector3(0.05, 0, 0.04), WHITE)
		m.hard(Vector3(0.09, 0.11, 0.02), Vector3(-0.07, high + 0.055, 0.03), _color(p, "card", Color("a5402f")), RoomMesh.PLAIN, Vector3(0, 25, 0))
	var chairs := int(p.get("chairs", 0))
	for k in chairs:
		var turn := TAU * k / chairs + deg_to_rad(float(p.get("chairs_from", 90.0)))
		m.push(Transform3D(Basis(Vector3.UP, turn), Vector3(sin(turn), 0, cos(turn)) * (wide * 0.5 + 0.2)))
		chair(m, {"color": p["seats"], "table": true} if p.has("seats") else {"table": true})
		m.pop()


## Two padded benches with a table between them, across the piece: the backs along x.
static func booth(m: RoomMesh, p: Dictionary) -> void:
	var pad := _color(p, "color", Color("b23a35"))
	var deep := float(p.get("deep", 1.15))
	for side: float in [-1.0, 1.0]:
		m.box(Vector3(0.44, 0.32, deep), Vector3(side * 0.72, 0.16, 0), DARK_WOOD, RoomMesh.WOOD)
		m.cushion(Vector3(0.5, 0.15, deep), Vector3(side * 0.71, 0.385, 0), pad)
		m.cushion(Vector3(0.16, 0.66, deep), Vector3(side * 0.95, 0.72, 0), pad)
		for k in 3:
			m.rod(Vector3(side * 0.865, 0.48, (k - 1) * deep * 0.3), Vector3(side * 0.865, 1.0, (k - 1) * deep * 0.3), 0.02, pad.darkened(0.35), RoomMesh.CLOTH)
		m.solid(Vector3(0.62, 1.0, deep), Vector3(side * 0.82, 0.5, 0))
		m.spot("sit", Vector3(side * 0.66, 0.02, -0.2 * side), 90.0 * side, {"table": true, "out": Vector3(side * 0.5, 0, -deep * 0.5 - 0.35)})
	m.box(Vector3(0.66, 0.05, deep * 0.92), Vector3(0, 0.735, 0), _color(p, "top", WHITE), RoomMesh.STONE)
	m.box(Vector3(0.68, 0.03, deep * 0.94), Vector3(0, 0.72, 0), CHROME, RoomMesh.METAL)
	m.turned([[0.0, 0.2], [0.03, 0.18], [0.07, 0.04], [0.7, 0.04]], Vector3.ZERO, CHROME, RoomMesh.METAL)
	m.solid(Vector3(0.5, 0.74, deep * 0.85), Vector3(0, 0.37, 0))
	m.drum(Vector3(0.05, 0.13, 0.05), Vector3(0.05, 0.825, 0.36), Color("c23a2a"))
	m.drum(Vector3(0.05, 0.12, 0.05), Vector3(-0.05, 0.82, 0.38), Color("e2b13c"))
	m.hard(Vector3(0.15, 0.2, 0.02), Vector3(0.0, 0.86, 0.46), Color("e9dfc8"), RoomMesh.PLAIN, Vector3(-12, 0, 0))


## Against a wall. "seats": how many sit on it.
static func sofa(m: RoomMesh, p: Dictionary) -> void:
	var seats := int(p.get("seats", 3))
	var wide := seats * 0.62 + 0.36
	var pad := _color(p, "color", Color("5d6f78"))
	m.cushion(Vector3(wide, 0.28, 0.82), Vector3(0, 0.2, -0.45), pad.darkened(0.12))
	m.cushion(Vector3(wide, 0.5, 0.24), Vector3(0, 0.58, -0.14), pad)
	for side: float in [-1.0, 1.0]:
		m.cushion(Vector3(0.2, 0.46, 0.84), Vector3(side * (wide * 0.5 - 0.1), 0.38, -0.45), pad)
	for k in seats:
		var x := (k - (seats - 1) * 0.5) * 0.62
		m.cushion(Vector3(0.6, 0.16, 0.6), Vector3(x, 0.38, -0.54), pad.lightened(0.05))
		m.spot("sit", Vector3(x, 0.0, -0.44), 0.0)
	if p.has("pillow"):
		m.cushion(Vector3(0.38, 0.36, 0.14), Vector3(wide * 0.5 - 0.42, 0.62, -0.34), _color(p, "pillow", GOODS[1]), RoomMesh.CLOTH, Vector3(14, -20, 8))
	m.solid(Vector3(wide, 0.8, 0.84), Vector3(0, 0.4, -0.43))


static func armchair(m: RoomMesh, p: Dictionary) -> void:
	sofa(m, p.merged({"seats": 1}, true))


## A long padded bench along a wall.
static func bench(m: RoomMesh, p: Dictionary) -> void:
	var wide := float(p.get("wide", 1.8))
	m.box(Vector3(wide, 0.06, 0.42), Vector3(0, 0.40, -0.27), _color(p, "color", WOOD), _look(p, "look", RoomMesh.WOOD))
	for side: float in [-1.0, 1.0]:
		m.box(Vector3(0.06, 0.38, 0.36), Vector3(side * (wide * 0.5 - 0.16), 0.19, -0.27), BLACK, RoomMesh.METAL)
	m.solid(Vector3(wide, 0.44, 0.42), Vector3(0, 0.22, -0.27))
	for k in maxi(1, int(wide / 0.7)):
		m.spot("sit", Vector3((k + 0.5) * 0.7 - maxi(1, int(wide / 0.7)) * 0.35, 0, -0.26), 0.0, {"kind_of": "bench"})


static func low_table(m: RoomMesh, p: Dictionary) -> void:
	var wide := float(p.get("wide", 1.0))
	m.box(Vector3(wide, 0.05, 0.56), Vector3(0, 0.38, 0), _color(p, "color", WOOD), _look(p, "look", RoomMesh.WOOD))
	for x: float in [-1.0, 1.0]:
		m.box(Vector3(0.05, 0.36, 0.44), Vector3(x * (wide * 0.5 - 0.1), 0.18, 0), DARK_WOOD, RoomMesh.WOOD)
	m.hard(Vector3(0.24, 0.02, 0.17), Vector3(-0.14, 0.415, 0.05), GOODS[2], RoomMesh.PLAIN, Vector3(0, 18, 0))
	m.hard(Vector3(0.22, 0.02, 0.16), Vector3(-0.12, 0.435, 0.04), GOODS[1], RoomMesh.PLAIN, Vector3(0, -8, 0))
	m.turned([[0.405, 0.05], [0.46, 0.09], [0.5, 0.1]], Vector3(0.24, 0, 0), WHITE)
	m.solid(Vector3(wide, 0.42, 0.56), Vector3(0, 0.21, 0))


# --- Where one serves ----------------------------------------------------------------------------

## A counter: you stand before it (-z), whoever serves behind it. "wide", "panel", "top",
## "till" (where along it; false: none), "glass" (a lit case of what is sold in the front, "of":
## cakes, or cheese).
static func counter(m: RoomMesh, p: Dictionary) -> void:
	var wide := float(p.get("wide", 2.2))
	var body := _color(p, "color", WOOD)
	m.box(Vector3(wide, 0.98, 0.56), Vector3(0, 0.49, 0), body, _look(p, "look", RoomMesh.PANELS))
	m.box(Vector3(wide + 0.08, 0.05, 0.66), Vector3(0, 1.0, 0), _color(p, "top", DARK_WOOD), _look(p, "top_look", RoomMesh.WOOD))
	m.box(Vector3(wide, 0.09, 0.5), Vector3(0, 0.045, -0.01), BLACK)
	m.solid(Vector3(wide, 1.02, 0.6), Vector3(0, 0.51, 0))
	if p.get("glass", false):
		m.box(Vector3(wide - 0.3, 0.56, 0.02), Vector3(0, 0.62, -0.285), Color("fff0d0"), RoomMesh.PLAIN, Vector3.ZERO, 0.5)
		var dice := _dice(m, p)
		for row in 2:
			for k in int((wide - 0.4) / 0.17):
				var at := Vector3(-wide * 0.5 + 0.3 + k * 0.17, 0.42 + row * 0.25, -0.31)
				if p.get("of", "") == "cheese":
					_cheese(m, at, dice)
				else:
					_treat(m, at, dice)
			m.hard(Vector3(wide - 0.3, 0.014, 0.05), Vector3(0, 0.395 + row * 0.25, -0.305), CHROME, RoomMesh.METAL)
	if not (p.get("till", 0.5) is bool):
		_till(m, Vector3(float(p.get("till", 0.5)), 1.025, 0.04))


static func _till(m: RoomMesh, at: Vector3) -> void:
	m.box(Vector3(0.32, 0.1, 0.34), at + Vector3(0, 0.05, 0), BLACK, RoomMesh.METAL)
	m.box(Vector3(0.3, 0.22, 0.03), at + Vector3(0, 0.23, 0.06), BLACK, RoomMesh.PLAIN, Vector3(-18, 0, 0))
	m.picture(Vector2(0.26, 0.17), at + Vector3(0, 0.235, 0.085), Color("8fd0c8"), RoomMesh.PLAIN, 0.7, Vector3(18, 180, 0))
	m.spot("till", at + Vector3(0, 0, 0.02))


## A cake, a loaf, a roll: small and round.
static func _treat(m: RoomMesh, at: Vector3, dice: RandomNumberGenerator) -> void:
	var color: Color = [Color("c98a4a"), Color("8a4f2c"), Color("e8c98a"), Color("d9707a"), Color("f0e2c8")][dice.randi() % 5]
	if dice.randf() < 0.5:
		m.ball(Vector3(0.12, 0.085, 0.12), at + Vector3(0, 0.035, 0), color)
	else:
		m.drum(Vector3(0.12, 0.07, 0.12), at + Vector3(0, 0.035, 0), color, RoomMesh.PLAIN, 0.0, 8)
		m.ball(Vector3(0.03, 0.03, 0.03), at + Vector3(0, 0.085, 0), GOODS[0])


## A cheese, a piece of one, a ham.
static func _cheese(m: RoomMesh, at: Vector3, dice: RandomNumberGenerator) -> void:
	var color: Color = [Color("eec85a"), Color("f0dfae"), Color("d98a35")][dice.randi() % 3]
	match dice.randi() % 3:
		0:
			m.drum(Vector3(0.14, 0.08, 0.14), at + Vector3(0, 0.04, 0), color, RoomMesh.PLAIN, 0.0, 10)
		1:
			m.put(RoomMesh.StreetKit.unit("prism"), Transform3D(Basis.from_scale(Vector3(0.14, 0.1, 0.1)), at + Vector3(0, 0.05, 0)), color)
		_:
			m.ball(Vector3(0.15, 0.1, 0.12), at + Vector3(0, 0.045, 0), Color("d9857a"))


## A bar: a rounded wooden counter with a rail for the feet. "stools": how many before it.
static func bar(m: RoomMesh, p: Dictionary) -> void:
	var wide := float(p.get("wide", 3.4))
	var body := _color(p, "color", DARK_WOOD)
	var top := CityShapes.keep(["bar top", wide], func() -> Array: return CityShapes.extrude(CityShapes.plan(wide + 0.16, 0.66, [0.2, 0.2, 0.06, 0.06]), 0.0, 0.06, true, true))
	m.box(Vector3(wide, 1.02, 0.44), Vector3(0, 0.51, 0.04), body, RoomMesh.PANELS)
	m.put(top, Transform3D(Basis(), Vector3(0, 1.03, 0)), _color(p, "top", WOOD), _look(p, "top_look", RoomMesh.WOOD))
	m.rod(Vector3(-wide * 0.5, 0.2, -0.3), Vector3(wide * 0.5, 0.2, -0.3), 0.045, Color("c9a24a"), RoomMesh.METAL)
	if p.has("glow"):
		m.hard(Vector3(wide - 0.1, 0.03, 0.03), Vector3(0, 0.98, -0.2), _color(p, "glow", WARM), RoomMesh.PLAIN, Vector3.ZERO, 1.8)
	m.solid(Vector3(wide, 1.1, 0.6), Vector3(0, 0.55, 0))
	var stools := int(p.get("stools", 3))
	for k in stools:
		m.push(Transform3D(Basis(Vector3.UP, PI), Vector3((k - (stools - 1) * 0.5) * (wide - 0.7) / maxi(1, stools - 1), 0, -0.62)))
		stool(m, {"color": p["seats"]} if p.has("seats") else {})
		m.pop()
	# Taps, and glasses put ready.
	for k in 3:
		m.rod(Vector3(-wide * 0.5 + 0.5 + k * 0.12, 1.09, 0.08), Vector3(-wide * 0.5 + 0.5 + k * 0.12, 1.36, 0.08), 0.03, CHROME)
		m.rod(Vector3(-wide * 0.5 + 0.5 + k * 0.12, 1.34, 0.1), Vector3(-wide * 0.5 + 0.5 + k * 0.12, 1.5, 0.05), 0.035, GOODS[k])
		m.turned([[1.09, 0.025], [1.2, 0.034]], Vector3(0.1 + k * 0.1, 0, 0.12), Color("dfe8ea"), RoomMesh.GLASS)
	m.spot("till", Vector3(float(p.get("till", 0.3)), 1.09, 0.02))


## Shelves of bottles with the light behind them, against a wall.
static func bar_back(m: RoomMesh, p: Dictionary) -> void:
	var wide := float(p.get("wide", 3.0))
	var glow := _color(p, "glow", WARM)
	m.box(Vector3(wide, 0.9, 0.42), Vector3(0, 0.45, -0.21), _color(p, "color", DARK_WOOD), RoomMesh.PANELS)
	m.box(Vector3(wide + 0.06, 0.05, 0.46), Vector3(0, 0.92, -0.22), _color(p, "color", DARK_WOOD), RoomMesh.WOOD)
	m.solid(Vector3(wide, 0.95, 0.44), Vector3(0, 0.47, -0.22))
	m.picture(Vector2(wide - 0.1, 1.3), Vector3(0, 1.66, -0.02), glow.darkened(0.35), RoomMesh.PLAIN, 0.45)
	var dice := _dice(m, p)
	for row in 3:
		var y := 0.95 + row * 0.42
		if row > 0:
			m.box(Vector3(wide - 0.06, 0.03, 0.2), Vector3(0, y - 0.015, -0.13), _color(p, "color", DARK_WOOD), RoomMesh.WOOD)
		var x := -wide * 0.5 + 0.14
		while x < wide * 0.5 - 0.1:
			var tall := dice.randf_range(0.2, 0.31)
			var color: Color = [Color("6b8f3a"), Color("a8662a"), Color("c9d8dc"), Color("3f6f5c"), Color("8c2f38"), Color("d9b04a")][dice.randi() % 6]
			m.turned([[0.0, 0.036], [0.62, 0.038], [0.76, 0.014], [1.0, 0.014]].map(func(one: Array) -> Array: return [snappedf(one[0] * tall, 0.02), one[1]]), Vector3(x, y, -0.13), color, RoomMesh.GLASS, 0.18, 7)
			x += dice.randf_range(0.1, 0.16)


## Where a guest is taken in: a high desk with a lamp, and hooks behind.
static func reception(m: RoomMesh, p: Dictionary) -> void:
	var wide := float(p.get("wide", 2.6))
	var body := _color(p, "color", Color("7a5a3f"))
	var front := CityShapes.keep(["desk front", wide], func() -> Array: return CityShapes.extrude(CityShapes.plan(wide, 0.62, [0.3, 0.3, 0.05, 0.05]), 0.08, 1.06, true, true))
	var top := CityShapes.keep(["desk top", wide], func() -> Array: return CityShapes.extrude(CityShapes.plan(wide + 0.1, 0.74, [0.34, 0.34, 0.06, 0.06]), 1.06, 1.11, true, true))
	m.put(front, Transform3D.IDENTITY, body, _look(p, "look", RoomMesh.PANELS))
	m.put(top, Transform3D.IDENTITY, _color(p, "top", WHITE), _look(p, "top_look", RoomMesh.STONE))
	m.hard(Vector3(wide - 0.5, 0.03, 0.02), Vector3(0, 0.12, -0.32), WARM, RoomMesh.PLAIN, Vector3.ZERO, 1.4)
	if p.has("name"):
		m.words(String(p["name"]), Vector3(0, 0.66, -0.325), 0.2, wide - 0.7, _color(p, "name_color", Color("e8c98a")), 0.5)
	m.box(Vector3(0.44, 0.28, 0.03), Vector3(-0.5, 1.29, 0.16), BLACK, RoomMesh.PLAIN, Vector3(-8, 0, 0))
	m.turned([[1.11, 0.045], [1.13, 0.04], [1.15, 0.015], [1.17, 0.01]], Vector3(0.45, 0, -0.15), Color("d9b04a"), RoomMesh.METAL)
	m.solid(Vector3(wide, 1.1, 0.62), Vector3(0, 0.55, 0))
	m.spot("till", Vector3(float(p.get("till", 0.2)), 1.11, 0.0))


# --- Shelves and what is on them ------------------------------------------------------------------

## Against a wall. "of": books, jars, boxes, folded, shoes, records, mixed, or one of
## core/wares.gd's KINDS. "up": it hangs on the wall, so high.
static func shelf(m: RoomMesh, p: Dictionary) -> void:
	var wide := float(p.get("wide", 1.8))
	var tall := float(p.get("tall", 2.0))
	var deep := float(p.get("deep", 0.34))
	var wood := _color(p, "color", WOOD)
	m.push(Transform3D(Basis(), Vector3(0, float(p.get("up", 0.0)), 0)))
	m.box(Vector3(wide, tall, 0.03), Vector3(0, tall * 0.5, -0.02), wood.darkened(0.25), RoomMesh.WOOD)
	for side: float in [-1.0, 1.0]:
		m.box(Vector3(0.035, tall, deep), Vector3(side * wide * 0.5, tall * 0.5, -deep * 0.5), wood, RoomMesh.WOOD)
	_boards(m, p, wide, tall, deep, wood)
	m.pop()
	if not p.has("up"):
		m.solid(Vector3(wide, tall, deep), Vector3(0, tall * 0.5, -deep * 0.5))
		m.spot("look", Vector3(0, 0, -deep - 0.5), 180.0)


static func _boards(m: RoomMesh, p: Dictionary, wide: float, tall: float, deep: float, wood: Color) -> void:
	var dice := _dice(m, p)
	var of := String(p.get("of", "mixed"))
	var step: float = {"books": 0.33, "folded": 0.36, "shoes": 0.3, "records": 0.4}.get(of, 0.42)
	var rows := maxi(1, int((tall - 0.12) / step))
	for row in rows + 1:
		var y := 0.1 + row * step
		if y > tall:
			break
		m.box(Vector3(wide, 0.03, deep), Vector3(0, y - 0.015, -deep * 0.5), wood, RoomMesh.WOOD)
		if y + step * 0.75 <= tall + 0.12:
			_goods(m, of, wide - 0.1, Vector3(0, y, -deep * 0.55), step, dice)


## A row of goods standing on `at`, along x.
static func _goods(m: RoomMesh, of: String, wide: float, at: Vector3, high: float, dice: RandomNumberGenerator) -> void:
	if Wares.has(of):
		Wares.row(m, of, wide, at, high, dice)
		return
	var x := -wide * 0.5
	while x < wide * 0.5 - 0.05:
		var color: Color = GOODS[dice.randi() % GOODS.size()]
		var gap := 0.02
		var broad := 0.12
		match of:
			"books":
				broad = dice.randf_range(0.035, 0.07)
				gap = 0.12 if dice.randf() < 0.05 else 0.002
				var tall := dice.randf_range(0.2, 0.29)
				m.ware(Vector3(broad, tall, 0.2), at + Vector3(x + broad * 0.5, tall * 0.5, 0), color.lerp(DARK_WOOD, dice.randf() * 0.5))
			"records":
				broad = 0.32
				m.picture(Vector2(0.31, 0.31), at + Vector3(x + broad * 0.5, 0.17, -0.06), Color(dice.randf(), dice.randf(), dice.randf()), RoomMesh.POSTER, 0.0, Vector3(-10, 0, 0))
			"folded":
				broad = 0.3
				color = CLOTHES[dice.randi() % CLOTHES.size()]
				for k in dice.randi_range(2, 5):
					m.ware(Vector3(0.27, 0.045, 0.26), at + Vector3(x + broad * 0.5, 0.025 + k * 0.05, 0), color, RoomMesh.CLOTH)
			"shoes":
				broad = 0.26
				color = CLOTHES[dice.randi() % CLOTHES.size()]
				for side: float in [-0.05, 0.05]:
					_shoe(m, at + Vector3(x + broad * 0.5 + side, 0, 0), color)
			"jars":
				broad = 0.11
				m.turned([[0.0, 0.045], [0.12, 0.047], [0.14, 0.036], [0.17, 0.036]], at + Vector3(x + broad * 0.5, 0, 0), color, RoomMesh.GLASS, 0.0, 8)
			"bottles":
				broad = 0.1
				m.turned([[0.0, 0.035], [0.18, 0.037], [0.23, 0.014], [0.28, 0.014]], at + Vector3(x + broad * 0.5, 0, 0), color, RoomMesh.GLASS, 0.0, 7)
			"tins":
				broad = 0.1
				for k in 1 + int(high > 0.3 and dice.randf() < 0.6):
					m.turned([[0.0, 0.04], [0.11, 0.04]], at + Vector3(x + broad * 0.5, k * 0.115, 0), color, RoomMesh.METAL, 0.0, 8)
			_:
				broad = dice.randf_range(0.1, 0.2)
				var tall := dice.randf_range(0.16, high * 0.72)
				m.ware(Vector3(broad, tall, 0.17), at + Vector3(x + broad * 0.5, tall * 0.5, 0), color)
				m.picture(Vector2(broad * 0.7, tall * 0.3), at + Vector3(x + broad * 0.5, tall * 0.62, -0.087), WHITE, RoomMesh.PLAIN)
		x += broad + gap


static func _shoe(m: RoomMesh, at: Vector3, color: Color) -> void:
	if m.plain:
		m.ware(Vector3(0.08, 0.1, 0.25), at + Vector3(0, 0.05, 0), color)
		return
	m.hard(Vector3(0.08, 0.03, 0.25), at + Vector3(0, 0.015, 0), WHITE)
	# (Not the balls of the bigger things: there are a hundred of these on a wall.)
	for part: Array in [[Vector3(0.09, 0.07, 0.17), -0.045], [Vector3(0.09, 0.12, 0.12), 0.06]]:
		m.push(Transform3D(Basis.from_scale(part[0]), at + Vector3(0, 0.03, part[1])))
		m.turned([[0.0, 0.5], [0.55, 0.44], [1.0, 0.16]], Vector3.ZERO, color, RoomMesh.PLAIN, 0.0, 7)
		m.pop()


## Shelves back to back down the middle of a shop, along z. "long", "of".
static func gondola(m: RoomMesh, p: Dictionary) -> void:
	var long := float(p.get("long", 2.8))
	var tall := float(p.get("tall", 1.55))
	var metal := _color(p, "color", Color("d8d6cf"))
	m.box(Vector3(0.04, tall, long), Vector3(0, tall * 0.5, 0), metal, RoomMesh.METAL)
	for side: float in [-1.0, 1.0]:
		m.push(Transform3D(Basis(Vector3.UP, -PI * 0.5 * side), Vector3.ZERO))
		_boards(m, p.merged({"own": side}, true), long, tall, 0.32, metal)
		m.hard(Vector3(long, 0.05, 0.02), Vector3(0, tall + 0.03, -0.02), GOODS[0])
		m.spot("look", Vector3(0, 0, -0.85), 180.0)
		m.pop()
	m.solid(Vector3(0.66, tall, long), Vector3(0, tall * 0.5, 0))


## Fruit and vegetables on a slope, against a wall.
static func produce(m: RoomMesh, p: Dictionary) -> void:
	var wide := float(p.get("wide", 2.4))
	m.box(Vector3(wide, 0.62, 0.8), Vector3(0, 0.31, -0.42), _color(p, "color", Color("5c7350")), RoomMesh.PANELS)
	var dice := _dice(m, p)
	for k in int(wide / 0.48):
		for row in 2:
			var at := Vector3(-wide * 0.5 + 0.28 + k * 0.48, 0.72 + row * 0.16, -0.62 + row * 0.38)
			m.box(Vector3(0.44, 0.14, 0.34), at, WOOD, RoomMesh.WOOD, Vector3(-18, 0, 0))
			var color: Color = [Color("d2452f"), Color("e79a2e"), Color("6fa03c"), Color("ecd04a"), Color("7a3f63"), Color("b7cf6a")][dice.randi() % 6]
			if m.plain:
				m.hard(Vector3(0.4, 0.08, 0.26), at + Vector3(0, 0.09, 0), color, RoomMesh.PLAIN, Vector3(-18, 0, 0))
				continue
			for n in 8:
				m.put(RoomMesh.StreetKit.unit("bloom"), Transform3D(Basis.from_scale(Vector3.ONE * 0.105), at + Vector3((n % 4 - 1.5) * 0.1, 0.09, (n / 4 - 0.5) * 0.13)), color)
	m.solid(Vector3(wide, 1.0, 0.82), Vector3(0, 0.5, -0.42))
	m.spot("look", Vector3(0, 0, -1.35), 180.0)


## A tall fridge with glass doors and its own light, against a wall.
static func fridge(m: RoomMesh, p: Dictionary) -> void:
	var wide := float(p.get("wide", 1.4))
	m.box(Vector3(wide, 2.05, 0.6), Vector3(0, 1.025, -0.3), _color(p, "color", Color("3a4550")), RoomMesh.METAL)
	m.picture(Vector2(wide - 0.1, 1.7), Vector3(0, 1.05, -0.603), Color("dff0f4"), RoomMesh.PLAIN, 0.55)
	var dice := _dice(m, p)
	for row in 4:
		m.hard(Vector3(wide - 0.12, 0.02, 0.04), Vector3(0, 0.3 + row * 0.41, -0.62), CHROME, RoomMesh.METAL)
		for k in int((wide - 0.2) / 0.105):
			m.turned([[0.0, 0.034], [0.17, 0.036], [0.22, 0.014], [0.26, 0.014]], Vector3(-wide * 0.5 + 0.15 + k * 0.105, 0.31 + row * 0.41, -0.625), GOODS[(row + dice.randi() % 3) % GOODS.size()], RoomMesh.GLASS, 0.25, 6)
	m.lamp(Vector3(0, 1.2, -1.1), 1.9, Color("d8eef4"), 0.5)
	m.solid(Vector3(wide, 2.05, 0.64), Vector3(0, 1.02, -0.32))
	m.spot("look", Vector3(0, 0, -1.15), 180.0)


## A rail of clothes on hangers. "long": along x.
static func rack(m: RoomMesh, p: Dictionary) -> void:
	var long := float(p.get("long", 1.5))
	for x: float in [-1.0, 1.0]:
		m.rod(Vector3(x * long * 0.5, 0.02, 0), Vector3(x * long * 0.5, 1.5, 0), 0.03, CHROME)
		m.rod(Vector3(x * long * 0.5, 0.03, -0.22), Vector3(x * long * 0.5, 0.03, 0.22), 0.03, CHROME)
	m.rod(Vector3(-long * 0.5, 1.5, 0), Vector3(long * 0.5, 1.5, 0), 0.03, CHROME)
	var dice := _dice(m, p)
	var shirt := CityShapes.keep(["hung shirt", m.plain], func() -> Array: return _hung(m.plain))
	var count := int(long / 0.085)
	var color: Color = CLOTHES[0]
	for k in count:
		if k % 3 == 0:
			color = CLOTHES[dice.randi() % CLOTHES.size()]
		m.put(shirt, Transform3D(Basis(Vector3.UP, dice.randf_range(-0.12, 0.12)) * Basis.from_scale(Vector3(1, dice.randf_range(0.86, 1.12), 1)), Vector3((k + 0.5) * long / count - long * 0.5, 1.46, 0)), color, RoomMesh.CLOTH)
	m.solid(Vector3(long, 1.5, 0.45), Vector3(0, 0.75, 0))
	m.spot("look", Vector3(0, 0, -0.72), 180.0)


## A shirt on a hanger, seen from its side: shoulders along z, its hem 0.8 m down.
static func _hung(plain: bool) -> Array:
	var rings: Array[PackedVector3Array] = []
	var rows := [[0.0, 0.05, 0.012], [-0.05, 0.17, 0.022], [-0.12, 0.22, 0.028], [-0.45, 0.19, 0.03], [-0.8, 0.21, 0.036]]
	var round_it := 8
	if plain:
		rows = [rows[0], rows[2], rows[4]]
		round_it = 4
	for row: Array in rows:
		var ring := PackedVector3Array()
		for k in round_it:
			var turn := TAU * k / round_it
			ring.append(Vector3(cos(turn) * float(row[2]), float(row[0]), sin(turn) * float(row[1])))
		rings.append(ring)
	return _around(rings)


## A skin over rings one above the other, however they are wound.
static func _around(rings: Array[PackedVector3Array]) -> Array:
	var sheet := CityShapes.Sheet.new()
	for i in rings.size() - 1:
		var middle := Vector3.ZERO
		for p in rings[i]:
			middle += p / rings[i].size()
		for k in rings[i].size():
			var j := (k + 1) % rings[i].size()
			var corners: Array[Vector3] = [rings[i][k], rings[i][j], rings[i + 1][j], rings[i + 1][k]]
			var facing: Array[Vector3] = []
			for p in corners:
				facing.append((Vector3(p.x, 0, p.z) - Vector3(middle.x, 0, middle.z)).normalized())
			sheet.quad(corners, facing)
	return sheet.shape()


## A dressed figure on a stand: "top", "bottom".
static func mannequin(m: RoomMesh, p: Dictionary) -> void:
	var skin := Color("d9d2c6")
	var top := _color(p, "top", CLOTHES[2])
	var bottom := _color(p, "bottom", CLOTHES[3])
	m.drum(Vector3(0.52, 0.12, 0.52), Vector3(0, 0.06, 0), WHITE, RoomMesh.PLAIN, 0.0, 18)
	for side: float in [-1.0, 1.0]:
		m.turned([[0.12, 0.05], [0.5, 0.062], [0.95, 0.092]], Vector3(side * 0.09, 0, 0), bottom, RoomMesh.CLOTH)
		m.pipe([Vector3(side * 0.2, 1.48, 0), Vector3(side * 0.27, 1.2, 0.02), Vector3(side * 0.24, 0.95, -0.07)], 0.09, top, RoomMesh.CLOTH)
		m.ball(Vector3(0.07, 0.12, 0.05), Vector3(side * 0.24, 0.89, -0.09), skin)
	m.put(CityShapes.keep(["torso"], func() -> Array: return CityShapes.tube(PackedVector3Array([Vector3(0, 0.9, 0), Vector3(0, 1.08, 0), Vector3(0, 1.36, 0), Vector3(0, 1.5, 0), Vector3(0, 1.56, 0)]), PackedFloat32Array([0.17, 0.155, 0.2, 0.15, 0.06]), 14, true)),
			Transform3D(Basis.from_scale(Vector3(1, 1, 0.66)), Vector3.ZERO), top, RoomMesh.CLOTH)
	m.turned([[1.52, 0.055], [1.6, 0.05]], Vector3.ZERO, skin)
	m.ball(Vector3(0.17, 0.25, 0.2), Vector3(0, 1.72, 0), skin)
	m.solid(Vector3(0.5, 1.8, 0.5), Vector3(0, 0.9, 0))


## Sloping boxes of records to go through, standing free along x.
static func bins(m: RoomMesh, p: Dictionary) -> void:
	var wide := float(p.get("wide", 1.6))
	var wood := _color(p, "color", WOOD)
	m.box(Vector3(wide, 0.6, 0.6), Vector3(0, 0.3, 0), wood, RoomMesh.PANELS)
	var dice := _dice(m, p)
	var count := maxi(1, int(wide / 0.4))
	for k in count:
		var x := (k + 0.5) * wide / count - wide * 0.5
		m.box(Vector3(0.38, 0.2, 0.62), Vector3(x, 0.7, 0), wood.lightened(0.08), RoomMesh.WOOD, Vector3(8, 0, 0))
		for n in 9:
			m.hard(Vector3(0.31, 0.3, 0.012), Vector3(x, 0.82, -0.22 + n * 0.052), GOODS[dice.randi() % GOODS.size()], RoomMesh.PLAIN, Vector3(-14, 0, 0))
		m.picture(Vector2(0.31, 0.31), Vector3(x, 0.835, -0.27), Color(dice.randf(), dice.randf(), dice.randf()), RoomMesh.POSTER, 0.0, Vector3(-14, 0, 0))
	m.solid(Vector3(wide, 0.95, 0.64), Vector3(0, 0.47, 0))
	m.spot("look", Vector3(0, 0, -0.72), 180.0)


## A round or square table of folded clothes or books.
static func display(m: RoomMesh, p: Dictionary) -> void:
	var wide := float(p.get("wide", 1.2))
	m.box(Vector3(wide, 0.06, 0.75), Vector3(0, 0.72, 0), _color(p, "color", WOOD), RoomMesh.WOOD)
	for x: float in [-1.0, 1.0]:
		m.box(Vector3(0.05, 0.7, 0.62), Vector3(x * (wide * 0.5 - 0.12), 0.35, 0), BLACK, RoomMesh.METAL)
	var dice := _dice(m, p)
	for row: float in [-0.18, 0.18]:
		if String(p.get("of", "folded")) == "books":
			var x := -wide * 0.5 + 0.16
			while x < wide * 0.5 - 0.1:
				for k in dice.randi_range(1, 5):
					m.hard(Vector3(0.17, 0.035, 0.24), Vector3(x, 0.77 + k * 0.036, row), GOODS[dice.randi() % GOODS.size()], RoomMesh.PLAIN, Vector3(0, dice.randf_range(-8, 8), 0))
				x += 0.24
		else:
			_goods(m, "folded", wide - 0.16, Vector3(0, 0.74, row), 0.3, dice)
	m.solid(Vector3(wide, 0.9, 0.75), Vector3(0, 0.45, 0))
	m.spot("look", Vector3(0, 0, -0.8), 180.0)


# --- Hair and ink ----------------------------------------------------------------------------------

## A mirror with lights round it, against a wall, to see yourself in. "of": what is chosen
## at it (core/mirrors.gd): clothes, hair, ink; without it, only a mirror.
static func mirror(m: RoomMesh, p: Dictionary) -> void:
	var size := Vector2(float(p.get("wide", 0.9)), float(p.get("tall", 1.5)))
	var middle := float(p.get("up", 1.25))
	m.box(Vector3(size.x + 0.09, size.y + 0.09, 0.04), Vector3(0, middle, -0.02), _color(p, "color", DARK_WOOD), RoomMesh.WOOD)
	m.picture(size, Vector3(0, middle, -0.045), Color("b9cdd2"), RoomMesh.MIRROR)
	if p.get("bulbs", false):
		for side: float in [-1.0, 1.0]:
			for k in 5:
				m.ball(Vector3.ONE * 0.06, Vector3(side * (size.x * 0.5 + 0.02), middle + (k - 2) * size.y * 0.22, -0.06), Color("ffe3b8"), RoomMesh.PLAIN, 1.8)
	if p.has("of"):
		m.spot("mirror", Vector3(0, 0, -float(p.get("before", 1.0))), 180.0, {"of": p["of"]})


static func barber_chair(m: RoomMesh, p: Dictionary) -> void:
	var pad := _color(p, "color", Color("7c2f2c"))
	m.turned([[0.0, 0.3], [0.04, 0.28], [0.08, 0.09], [0.32, 0.07]], Vector3.ZERO, CHROME, RoomMesh.METAL)
	m.cushion(Vector3(0.54, 0.16, 0.54), Vector3(0, 0.38, 0), pad)
	m.cushion(Vector3(0.5, 0.62, 0.14), Vector3(0, 0.78, 0.28), pad, RoomMesh.CLOTH, Vector3(8, 0, 0))
	m.cushion(Vector3(0.26, 0.16, 0.1), Vector3(0, 1.2, 0.33), pad)
	for side: float in [-1.0, 1.0]:
		m.cushion(Vector3(0.09, 0.07, 0.46), Vector3(side * 0.31, 0.64, 0.02), pad)
		m.pipe([Vector3(side * 0.31, 0.6, -0.12), Vector3(side * 0.31, 0.42, 0.0), Vector3(side * 0.24, 0.36, 0.1)], 0.04, CHROME)
	m.box(Vector3(0.4, 0.03, 0.2), Vector3(0, 0.12, -0.44), CHROME, RoomMesh.METAL)
	m.foot(Vector2(0.5, 0.5), Vector2.ZERO)
	m.spot("chair" if p.has("of") else "sit", Vector3(0, 0.02, 0.0), 0.0, {"of": p.get("of", "")})


## A shelf with a basin and bottles, against a wall under a mirror.
static func basin(m: RoomMesh, p: Dictionary) -> void:
	var wide := float(p.get("wide", 1.1))
	m.box(Vector3(wide, 0.09, 0.36), Vector3(0, 0.82, -0.18), _color(p, "color", WHITE), RoomMesh.STONE)
	m.box(Vector3(wide - 0.1, 0.5, 0.3), Vector3(0, 0.52, -0.16), _color(p, "body", WOOD), RoomMesh.PANELS)
	m.turned([[0.8, 0.12], [0.87, 0.19], [0.9, 0.2]], Vector3(0, 0, -0.2), Color("f6f4ee"))
	m.pipe([Vector3(0, 0.86, -0.04), Vector3(0, 1.04, -0.05), Vector3(0, 1.05, -0.17)], 0.025, CHROME)
	var dice := _dice(m, p)
	for k in 6:
		var x := (-0.42 + k * 0.08) if k < 3 else (0.26 + (k - 3) * 0.08)
		m.turned([[0.0, 0.025], [0.11, 0.026], [0.14, 0.01], [0.17, 0.01]], Vector3(x * wide / 1.1, 0.865, -0.12), GOODS[dice.randi() % GOODS.size()], RoomMesh.GLASS, 0.0, 7)
	m.solid(Vector3(wide, 0.9, 0.36), Vector3(0, 0.45, -0.18))


## A padded couch for whoever is tattooed, along x, and the lamp over it.
static func couch(m: RoomMesh, p: Dictionary) -> void:
	var pad := _color(p, "color", BLACK)
	m.box(Vector3(1.6, 0.1, 0.5), Vector3(0, 0.34, 0), STEEL, RoomMesh.METAL)
	m.cushion(Vector3(1.24, 0.14, 0.6), Vector3(0.24, 0.45, 0), pad)
	m.cushion(Vector3(0.62, 0.14, 0.6), Vector3(-0.62, 0.62, 0), pad, RoomMesh.CLOTH, Vector3(0, 0, -36))
	m.turned([[0.0, 0.32], [0.04, 0.3], [0.08, 0.1], [0.3, 0.08]], Vector3.ZERO, STEEL, RoomMesh.METAL)
	m.pipe([Vector3(-0.7, 0.0, 0.42), Vector3(-0.7, 1.5, 0.42), Vector3(-0.35, 1.75, 0.1)], 0.03, STEEL)
	m.turned([[0.0, 0.12], [0.08, 0.05]], Vector3(-0.32, 1.66, 0.06), WHITE, RoomMesh.PLAIN, 0.8)
	m.lamp(Vector3(-0.3, 1.6, 0.0), 2.4, Color("fff4e0"), 1.0)
	m.solid(Vector3(1.8, 0.6, 0.62), Vector3(0, 0.3, 0))


## Drawings pinned up in rows, against a wall: what a tattoo studio has to show.
static func flash(m: RoomMesh, p: Dictionary) -> void:
	var dice := _dice(m, p)
	for row in int(p.get("rows", 3)):
		for k in int(p.get("across", 5)):
			var at := Vector3((k - (int(p.get("across", 5)) - 1) * 0.5) * 0.42, 1.0 + row * 0.48, -0.012)
			m.picture(Vector2(0.34, 0.42), at, Color("efe8d8"), RoomMesh.PLAIN)
			var ink := Color("2a2f38")
			match dice.randi() % 4:
				0: m.words("*", at + Vector3(0, -0.05, -0.006), 0.3, 0.26, ink)
				1:
					for n in 3:
						m.drum(Vector3(0.2 - n * 0.06, 0.004, 0.2 - n * 0.06), at + Vector3(0, 0.02, -0.004 - n * 0.002), ink if n % 2 == 0 else Color("efe8d8"))
				2:
					for n in 4:
						m.hard(Vector3(0.2, 0.012, 0.004), at + Vector3(0, -0.09 + n * 0.06, -0.006), ink, RoomMesh.PLAIN, Vector3(0, 0, 24 if n % 2 == 0 else -24))
				_: m.words("~", at + Vector3(0, 0, -0.006), 0.35, 0.28, Color("8c3a34"))


# --- To play and to move ----------------------------------------------------------------------------

static func arcade(m: RoomMesh, p: Dictionary) -> void:
	var dice := _dice(m, p)
	var color := _color(p, "color", [Color("6a3fa0"), Color("20708c"), Color("b03a52"), Color("d2822e"), Color("2f6f4a")][dice.randi() % 5])
	var side := CityShapes.keep(["cabinet"], func() -> Array: return _profile([Vector2(-0.36, 0.0), Vector2(-0.36, 0.86), Vector2(-0.52, 0.94), Vector2(-0.30, 1.04), Vector2(-0.18, 1.52), Vector2(-0.40, 1.62), Vector2(-0.40, 1.84), Vector2(0.0, 1.84), Vector2(0.0, 0.0)], 0.6))
	m.put(side, Transform3D.IDENTITY, color)
	m.picture(Vector2(0.5, 0.42), Vector3(0, 1.29, -0.265), Color(dice.randf(), dice.randf(), dice.randf()), RoomMesh.GAME, 1.0, Vector3(-14, 0, 0))
	m.picture(Vector2(0.54, 0.18), Vector3(0, 1.73, -0.405), color.lightened(0.45), RoomMesh.PLAIN, 0.9)
	m.rod(Vector3(-0.13, 0.98, -0.42), Vector3(-0.13, 1.07, -0.43), 0.02, BLACK)
	m.ball(Vector3.ONE * 0.05, Vector3(-0.13, 1.09, -0.43), GOODS[0])
	for k in 3:
		m.drum(Vector3(0.035, 0.03, 0.035), Vector3(0.05 + k * 0.07, 1.0, -0.42), GOODS[(k * 2 + 1) % GOODS.size()], RoomMesh.PLAIN, 0.4, 8)
	m.solid(Vector3(0.64, 1.84, 0.5), Vector3(0, 0.92, -0.25))
	if p.get("lights", false):
		m.lamp(Vector3(0, 1.3, -0.7), 1.5, color.lightened(0.4), 0.35)
	m.spot("play", Vector3(0, 0, -0.86), 180.0)


## A flat outline (z, y), clockwise from below in front, drawn `wide` along x with its ends closed.
static func _profile(outline: Array, wide: float) -> Array:
	var sheet := CityShapes.Sheet.new()
	var half := wide * 0.5
	var middle := Vector2.ZERO
	for p: Vector2 in outline:
		middle += p / outline.size()
	for k in outline.size():
		var a: Vector2 = outline[k]
		var b: Vector2 = outline[(k + 1) % outline.size()]
		var out := Vector2(-(b - a).y, (b - a).x).normalized()
		var facing := Vector3(0, out.y, out.x)
		sheet.quad([Vector3(-half, a.y, a.x), Vector3(half, a.y, a.x), Vector3(half, b.y, b.x), Vector3(-half, b.y, b.x)], [facing, facing, facing, facing])
	var flat := PackedVector2Array(outline)
	var cut := Geometry2D.triangulate_polygon(flat)
	for side: float in [-1.0, 1.0]:
		for i in range(0, cut.size(), 3):
			sheet.triangle(Vector3(side * half, flat[cut[i]].y, flat[cut[i]].x), Vector3(side * half, flat[cut[i + 1]].y, flat[cut[i + 1]].x), Vector3(side * half, flat[cut[i + 2]].y, flat[cut[i + 2]].x), Vector3(side, 0, 0))
	return sheet.shape()


## A table for pool, along z, with a lamp over it.
static func pool_table(m: RoomMesh, p: Dictionary) -> void:
	var cloth := _color(p, "color", Color("2f6f55"))
	m.box(Vector3(1.24, 0.26, 2.2), Vector3(0, 0.68, 0), DARK_WOOD, RoomMesh.WOOD)
	m.box(Vector3(1.04, 0.02, 2.0), Vector3(0, 0.815, 0), cloth, RoomMesh.CLOTH)
	for x: float in [-1.0, 1.0]:
		m.box(Vector3(0.1, 0.06, 2.2), Vector3(x * 0.57, 0.835, 0), WOOD, RoomMesh.WOOD)
		m.box(Vector3(1.24, 0.06, 0.1), Vector3(0, 0.835, x * 1.05), WOOD, RoomMesh.WOOD)
		for z: float in [-1.0, 1.0]:
			m.turned([[0.0, 0.06], [0.1, 0.05], [0.55, 0.08]], Vector3(x * 0.48, 0, z * 0.92), DARK_WOOD, RoomMesh.WOOD)
			m.drum(Vector3(0.11, 0.012, 0.11), Vector3(x * 0.5, 0.828, z * 0.98), BLACK, RoomMesh.PLAIN, 0.0, 10)
	var dice := _dice(m, p)
	for k in 9:
		m.ball(Vector3.ONE * 0.056, Vector3(dice.randf_range(-0.4, 0.4), 0.853, dice.randf_range(-0.85, 0.85)), WHITE if k == 0 else GOODS[k % GOODS.size()])
	m.rod(Vector3(-0.3, 0.86, -0.7), Vector3(0.75, 0.9, 0.5), 0.024, Color("d9b98a"), RoomMesh.WOOD)
	for z: float in [-0.55, 0.55]:
		m.turned([[1.78, 0.22], [1.9, 0.07], [1.94, 0.02]], Vector3(0, 0, z), Color("2f6f55"), RoomMesh.METAL)
		m.drum(Vector3(0.36, 0.02, 0.36), Vector3(0, 1.785, z), WARM, RoomMesh.PLAIN, 1.6)
		m.rod(Vector3(0, 1.94, z), Vector3(0, 2.9, z), 0.012, BLACK)
	m.lamp(Vector3(0, 1.7, 0), 2.6, WARM, 1.5)
	m.solid(Vector3(1.24, 0.86, 2.2), Vector3(0, 0.43, 0))
	m.spot("look", Vector3(0.95, 0, 0.6), 90.0)


static func treadmill(m: RoomMesh, p: Dictionary) -> void:
	m.box(Vector3(0.74, 0.16, 1.6), Vector3(0, 0.1, 0), BLACK, RoomMesh.METAL)
	m.box(Vector3(0.5, 0.02, 1.4), Vector3(0, 0.185, 0.05), Color("3a3c40"), RoomMesh.CLOTH)
	for x: float in [-1.0, 1.0]:
		m.pipe([Vector3(x * 0.34, 0.15, -0.72), Vector3(x * 0.34, 1.12, -0.82), Vector3(x * 0.33, 1.1, -0.3)], 0.05, STEEL)
	m.box(Vector3(0.7, 0.3, 0.06), Vector3(0, 1.24, -0.84), BLACK, RoomMesh.PLAIN, Vector3(-18, 0, 0))
	m.picture(Vector2(0.4, 0.18), Vector3(0, 1.25, -0.80), Color("7be0b0"), RoomMesh.PLAIN, 0.9, Vector3(18, 180, 0))
	m.solid(Vector3(0.74, 1.2, 0.2), Vector3(0, 0.6, -0.8))
	m.foot(Vector2(0.74, 1.6), Vector2.ZERO)
	m.spot("run", Vector3(0, 0.2, 0.1), 0.0)


## A bench to press a bar on, its head at +z.
static func press(m: RoomMesh, p: Dictionary) -> void:
	var pad := _color(p, "color", Color("9c2f2c"))
	m.cushion(Vector3(0.3, 0.1, 1.2), Vector3(0, 0.42, 0), pad)
	m.box(Vector3(0.1, 0.36, 1.0), Vector3(0, 0.19, 0), BLACK, RoomMesh.METAL)
	for x: float in [-1.0, 1.0]:
		m.rod(Vector3(x * 0.52, 0, 0.42), Vector3(x * 0.52, 1.12, 0.42), 0.06, BLACK)
	m.rod(Vector3(-0.52, 0.06, 0.42), Vector3(0.52, 0.06, 0.42), 0.06, BLACK)
	m.solid(Vector3(0.36, 0.48, 1.2), Vector3(0, 0.24, 0))
	m.spot("press", Vector3(0, 0.0, -0.42), 0.0)


## A rack of dumb-bells, against a wall.
static func weights(m: RoomMesh, p: Dictionary) -> void:
	var wide := float(p.get("wide", 1.8))
	for row in 2:
		m.box(Vector3(wide, 0.05, 0.36), Vector3(0, 0.38 + row * 0.42, -0.24 + row * 0.08), BLACK, RoomMesh.METAL, Vector3(-14, 0, 0))
		for k in int(wide / 0.26):
			var at := Vector3((k + 0.5) * 0.26 - wide * 0.5, 0.47 + row * 0.42, -0.24 + row * 0.08)
			var size := 0.11 + 0.012 * k
			for z: float in [-1.0, 1.0]:
				m.put(RoomMesh.StreetKit.unit("drum"), Transform3D(Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3(size, 0.08, size)), at + Vector3(0, 0, z * 0.1)), Color("3b3d42"))
			m.rod(at - Vector3(0, 0, 0.08), at + Vector3(0, 0, 0.08), 0.03, CHROME)
	for x: float in [-1.0, 1.0]:
		m.box(Vector3(0.06, 0.95, 0.42), Vector3(x * wide * 0.5, 0.47, -0.22), BLACK, RoomMesh.METAL)
	m.solid(Vector3(wide, 0.95, 0.46), Vector3(0, 0.47, -0.23))
	m.spot("look", Vector3(0, 0, -0.95), 180.0)


## A heavy bag hung from the ceiling.
static func punch_bag(m: RoomMesh, p: Dictionary) -> void:
	m.turned([[0.62, 0.12], [0.66, 0.16], [1.72, 0.16], [1.78, 0.1]], Vector3.ZERO, _color(p, "color", Color("8c2f2a")), RoomMesh.CLOTH, 0.0, 14)
	m.turned([[1.05, 0.163], [1.13, 0.163]], Vector3.ZERO, WHITE, RoomMesh.CLOTH, 0.0, 14)
	m.rod(Vector3(0, 1.78, 0), Vector3(0, 2.92, 0), 0.02, STEEL)
	m.solid(Vector3(0.3, 1.2, 0.3), Vector3(0, 1.2, 0))
	m.foot(Vector2(0.2, 0.2), Vector2.ZERO)
	m.spot("bag", Vector3(0, 0, 0.78), 0.0)


static func mat(m: RoomMesh, p: Dictionary) -> void:
	m.box(Vector3(float(p.get("wide", 1.8)), 0.04, float(p.get("long", 1.4))), Vector3(0, 0.02, 0), _color(p, "color", Color("3f6f8c")), RoomMesh.CLOTH)


# --- Shows ---------------------------------------------------------------------------------------------

## Rows of folding seats that look to +z, for a film. "across", "rows".
static func seats(m: RoomMesh, p: Dictionary) -> void:
	var pad := _color(p, "color", Color("8c2430"))
	var across := int(p.get("across", 4))
	for row in int(p.get("rows", 4)):
		var lift := 0.0
		for k in across:
			var at := Vector3((k - (across - 1) * 0.5) * 0.6, lift, -row * 0.98)
			m.push(Transform3D(Basis(Vector3.UP, PI), at))
			m.cushion(Vector3(0.5, 0.14, 0.46), Vector3(0, 0.38, 0), pad)
			m.cushion(Vector3(0.5, 0.62, 0.12), Vector3(0, 0.72, 0.26), pad, RoomMesh.CLOTH, Vector3(9, 0, 0))
			m.box(Vector3(0.07, 0.56, 0.44), Vector3(-0.3, 0.3, 0.05), BLACK)
			if k == across - 1:
				m.box(Vector3(0.07, 0.56, 0.44), Vector3(0.3, 0.3, 0.05), BLACK)
			m.spot("sit", Vector3(0, 0, 0.02), 0.0, {"watches": true})
			m.pop()
		m.solid(Vector3(across * 0.6, 0.5, 0.5), Vector3(0, 0.25, -row * 0.98 - 0.05))


## A cinema's screen, against a wall: what it shows is core/film.gd's.
static func screen(m: RoomMesh, p: Dictionary) -> void:
	var wide := float(p.get("wide", 3.8))
	var tall := wide * 0.5
	m.box(Vector3(wide + 0.24, tall + 0.24, 0.04), Vector3(0, 0.72 + tall * 0.5, -0.02), BLACK)
	m.picture(Vector2(wide, tall), Vector3(0, 0.72 + tall * 0.5, -0.05), Color.BLACK, RoomMesh.FILM)
	for side: float in [-1.0, 1.0]:
		curtain(m, {"at_x": side * (wide * 0.5 + 0.3), "color": p.get("curtain", "#7a1f2a"), "wide": 0.5})
	m.lamp(Vector3(0, 1.6, -1.2), 5.0, Color("c8d4ea"), 0.35)


## Cloth hanging in folds against a wall.
static func curtain(m: RoomMesh, p: Dictionary) -> void:
	var wide := float(p.get("wide", 1.2))
	var color := _color(p, "color", Color("7a1f2a"))
	for k in maxi(2, int(wide / 0.13)):
		m.rod(Vector3(float(p.get("at_x", 0.0)) - wide * 0.5 + (k + 0.5) * 0.13, 0.03, -0.08), Vector3(float(p.get("at_x", 0.0)) - wide * 0.5 + (k + 0.5) * 0.13, 2.8, -0.08), 0.15, color if k % 2 == 0 else color.darkened(0.12), RoomMesh.CLOTH)


static func dance_floor(m: RoomMesh, p: Dictionary) -> void:
	var wide := float(p.get("wide", 4.5))
	var long := float(p.get("long", 4.5))
	m.box(Vector3(wide + 0.16, 0.05, long + 0.16), Vector3(0, 0.02, 0), Color("55585e"), RoomMesh.METAL)
	m.put(RoomMesh.StreetKit.unit("slab"), Transform3D(Basis.from_scale(Vector3(wide, 1, long)), Vector3(0, 0.05, 0)), BLACK, RoomMesh.DANCE)
	for k in int(p.get("room_for", 7)):
		var turn := k * 2.4
		var far := 0.3 + 0.16 * k
		m.spot("dance", Vector3(cos(turn) * minf(far, 0.42 * 1.0) * wide * 0.9, 0.05, sin(turn) * minf(far, 0.42) * long * 0.9), rad_to_deg(turn) + 90.0)


## Where the records are played: a desk with two turntables. Whoever plays stands behind it.
static func decks(m: RoomMesh, p: Dictionary) -> void:
	m.box(Vector3(1.9, 1.0, 0.7), Vector3(0, 0.5, 0), _color(p, "color", BLACK), RoomMesh.PANELS)
	m.hard(Vector3(1.7, 0.05, 0.02), Vector3(0, 0.8, -0.36), _color(p, "glow", Color("ff4fa0")), RoomMesh.PLAIN, Vector3.ZERO, 2.0)
	m.hard(Vector3(1.7, 0.05, 0.02), Vector3(0, 0.25, -0.36), _color(p, "glow", Color("ff4fa0")), RoomMesh.PLAIN, Vector3.ZERO, 2.0)
	for x: float in [-1.0, 1.0]:
		m.box(Vector3(0.5, 0.06, 0.42), Vector3(x * 0.58, 1.03, 0.02), Color("4a4c52"), RoomMesh.METAL)
		m.drum(Vector3(0.34, 0.02, 0.34), Vector3(x * 0.6, 1.07, 0.02), BLACK, RoomMesh.METAL, 0.0, 18)
		m.drum(Vector3(0.1, 0.024, 0.1), Vector3(x * 0.6, 1.07, 0.02), GOODS[1 if x < 0.0 else 0], RoomMesh.PLAIN)
	m.box(Vector3(0.42, 0.08, 0.4), Vector3(0, 1.04, 0.02), Color("3a3c40"), RoomMesh.METAL)
	for k in 5:
		m.drum(Vector3(0.03, 0.03, 0.03), Vector3(-0.15 + k * 0.075, 1.09, 0.08), GOODS[k], RoomMesh.PLAIN, 1.0, 6)
	m.solid(Vector3(1.9, 1.1, 0.7), Vector3(0, 0.55, 0))


static func speaker(m: RoomMesh, p: Dictionary) -> void:
	for k in int(p.get("high", 2)):
		var y := 0.36 + k * 0.72
		m.box(Vector3(0.62, 0.7, 0.5), Vector3(0, y, -0.26), BLACK, RoomMesh.CLOTH)
		for part: Array in [[0.44, -0.08], [0.17, 0.24]]:
			m.put(RoomMesh.StreetKit.unit("disc"), Transform3D(Basis.from_scale(Vector3(part[0], part[0], 1)), Vector3(0, y + float(part[1]), -0.516)), Color("55575d"))
			m.put(RoomMesh.StreetKit.unit("disc"), Transform3D(Basis.from_scale(Vector3(part[0], part[0], 1) * Vector3(0.5, 0.5, 1)), Vector3(0, y + float(part[1]), -0.52)), Color("17181b"))
	m.solid(Vector3(0.62, 0.72 * int(p.get("high", 2)), 0.5), Vector3(0, 0.36 * int(p.get("high", 2)), -0.26))


## The ball of little mirrors over a dance floor.
static func mirror_ball(m: RoomMesh, _p: Dictionary) -> void:
	m.ball(Vector3.ONE * 0.5, Vector3(0, 2.45, 0), Color("cfd8e6"), RoomMesh.MIRROR)
	m.rod(Vector3(0, 2.7, 0), Vector3(0, 2.92, 0), 0.03, BLACK)


## Two lift doors in a wall; "roof": it goes up.
static func lift(m: RoomMesh, p: Dictionary) -> void:
	m.box(Vector3(1.5, 2.35, 0.08), Vector3(0, 1.175, -0.03), _color(p, "color", Color("8d8a84")), RoomMesh.STONE)
	for side: float in [-1.0, 1.0]:
		m.box(Vector3(0.52, 2.08, 0.04), Vector3(side * 0.265, 1.06, -0.075), STEEL, RoomMesh.METAL)
	m.box(Vector3(0.09, 0.2, 0.03), Vector3(0.68, 1.15, -0.08), BLACK, RoomMesh.METAL)
	m.ball(Vector3(0.045, 0.045, 0.02), Vector3(0.68, 1.15, -0.1), WARM, RoomMesh.PLAIN, 1.6)
	m.hard(Vector3(0.3, 0.09, 0.02), Vector3(0, 2.24, -0.08), Color("ff8a4a"), RoomMesh.PLAIN, Vector3.ZERO, 0.9)
	m.lamp(Vector3(0, 2.2, -0.7), 2.4, Color("fff0d8"), 0.7)
	if p.get("roof", false):
		m.spot("lift", Vector3(0, 0, -0.65), 0.0)


# --- Homes, offices, wards -------------------------------------------------------------------------------

## Its head at a wall.
static func bed(m: RoomMesh, p: Dictionary) -> void:
	var wide := float(p.get("wide", 1.5))
	m.box(Vector3(wide + 0.1, 0.24, 2.05), Vector3(0, 0.16, -1.05), _color(p, "frame", WOOD), RoomMesh.WOOD)
	m.cushion(Vector3(wide, 0.24, 1.96), Vector3(0, 0.38, -1.04), WHITE)
	m.cushion(Vector3(wide + 0.06, 0.2, 1.3), Vector3(0, 0.44, -1.38), _color(p, "color", Color("55748a")))
	m.box(Vector3(wide + 0.14, 0.95, 0.07), Vector3(0, 0.48, -0.035), _color(p, "frame", WOOD), RoomMesh.PANELS)
	for x: float in ([-1.0, 1.0] if wide > 1.2 else [0.0]):
		m.cushion(Vector3(0.58, 0.15, 0.36), Vector3(x * wide * 0.24, 0.56, -0.3), Color("f4f0e6"), RoomMesh.CLOTH, Vector3(-10, 0, 0))
	m.solid(Vector3(wide + 0.1, 0.55, 2.05), Vector3(0, 0.275, -1.05))
	if p.get("sleeps", false):
		m.spot("bed", Vector3(wide * 0.5 + 0.4, 0, -1.2), 90.0)


static func nightstand(m: RoomMesh, p: Dictionary) -> void:
	m.box(Vector3(0.42, 0.5, 0.36), Vector3(0, 0.25, -0.2), _color(p, "color", WOOD), RoomMesh.PANELS)
	m.turned([[0.5, 0.07], [0.52, 0.02], [0.72, 0.02]], Vector3(0, 0, -0.2), BLACK, RoomMesh.METAL)
	m.turned([[0.68, 0.14], [0.9, 0.09]], Vector3(0, 0, -0.2), Color("f2d7a4"), RoomMesh.CLOTH, 0.9)
	m.lamp(Vector3(0, 1.0, -0.35), 2.6, WARM, 0.8)


static func wardrobe(m: RoomMesh, p: Dictionary) -> void:
	m.box(Vector3(1.2, 2.05, 0.56), Vector3(0, 1.03, -0.28), _color(p, "color", WOOD), RoomMesh.PANELS)
	m.box(Vector3(1.26, 0.06, 0.6), Vector3(0, 2.08, -0.29), _color(p, "color", WOOD).darkened(0.2), RoomMesh.WOOD)
	for x: float in [-0.05, 0.05]:
		m.rod(Vector3(x, 0.95, -0.58), Vector3(x, 1.15, -0.58), 0.02, CHROME)
	m.solid(Vector3(1.2, 2.05, 0.58), Vector3(0, 1.02, -0.29))
	if p.get("yours", false):
		m.spot("mirror", Vector3(0, 0, -1.15), 180.0, {"of": "yours"})


## Cupboards, a sink and a stove along a wall.
static func kitchen(m: RoomMesh, p: Dictionary) -> void:
	var wide := float(p.get("wide", 2.2))
	var front := _color(p, "color", Color("6f8a80"))
	m.box(Vector3(wide, 0.86, 0.58), Vector3(0, 0.43, -0.29), front, RoomMesh.PANELS)
	m.box(Vector3(wide + 0.04, 0.05, 0.62), Vector3(0, 0.885, -0.31), _color(p, "top", WHITE), RoomMesh.STONE)
	m.box(Vector3(wide, 0.66, 0.32), Vector3(0, 1.85, -0.16), front, RoomMesh.PANELS)
	m.box(Vector3(0.5, 0.02, 0.42), Vector3(-wide * 0.25, 0.915, -0.31), BLACK, RoomMesh.GLASS)
	for k in 4:
		m.drum(Vector3(0.15, 0.012, 0.15), Vector3(-wide * 0.25 + (k % 2 - 0.5) * 0.23, 0.93, -0.31 + (k / 2 - 0.5) * 0.19), Color("4a4c50"), RoomMesh.METAL, 0.0, 10)
	m.turned([[0.93, 0.1], [1.06, 0.1], [1.07, 0.02], [1.1, 0.02]], Vector3(-wide * 0.25 - 0.11, 0, -0.22), Color("b0503c"), RoomMesh.METAL)
	m.box(Vector3(0.5, 0.03, 0.36), Vector3(wide * 0.24, 0.905, -0.3), STEEL, RoomMesh.METAL)
	m.pipe([Vector3(wide * 0.24, 0.9, -0.07), Vector3(wide * 0.24, 1.18, -0.07), Vector3(wide * 0.24, 1.2, -0.25)], 0.028, CHROME)
	m.hard(Vector3(wide - 0.2, 0.02, 0.05), Vector3(0, 1.51, -0.2), Color("fff0d0"), RoomMesh.PLAIN, Vector3.ZERO, 1.6)
	m.lamp(Vector3(0, 1.45, -0.5), 2.2, Color("fff0d0"), 0.7)
	m.solid(Vector3(wide, 0.9, 0.6), Vector3(0, 0.45, -0.3))


## A desk with a screen, whoever works at it sits behind (+z).
static func desk(m: RoomMesh, p: Dictionary) -> void:
	var wide := float(p.get("wide", 1.4))
	m.box(Vector3(wide, 0.05, 0.7), Vector3(0, 0.735, 0), _color(p, "color", WOOD), RoomMesh.WOOD)
	m.box(Vector3(wide - 0.1, 0.5, 0.03), Vector3(0, 0.46, -0.3), _color(p, "color", WOOD).darkened(0.15), RoomMesh.PANELS)
	for x: float in [-1.0, 1.0]:
		m.box(Vector3(0.05, 0.71, 0.6), Vector3(x * (wide * 0.5 - 0.05), 0.355, 0), BLACK, RoomMesh.METAL)
	m.box(Vector3(0.52, 0.32, 0.03), Vector3(0.12, 1.05, -0.1), BLACK)
	m.picture(Vector2(0.48, 0.28), Vector3(0.12, 1.05, -0.08), Color("7fb4d0"), RoomMesh.PLAIN, 0.6, Vector3(0, 180, 0))
	m.rod(Vector3(0.12, 0.76, -0.1), Vector3(0.12, 0.92, -0.1), 0.04, BLACK)
	m.hard(Vector3(0.36, 0.015, 0.13), Vector3(0.12, 0.768, 0.14), Color("3a3c40"))
	m.hard(Vector3(0.21, 0.03, 0.29), Vector3(-0.42, 0.775, 0.02), WHITE, RoomMesh.PLAIN, Vector3(0, 12, 0))
	m.solid(Vector3(wide, 0.76, 0.7), Vector3(0, 0.38, 0))
	m.push(Transform3D(Basis(), Vector3(0.05, 0, 0.62)))
	chair(m, {"color": p.get("seat", "#3a4450"), "frame": "#2a2c30", "table": true})
	m.pop()


## A bed on wheels with a rail and a drip beside it.
static func ward_bed(m: RoomMesh, p: Dictionary) -> void:
	m.box(Vector3(0.9, 0.08, 1.95), Vector3(0, 0.46, -1.0), STEEL, RoomMesh.METAL)
	m.cushion(Vector3(0.86, 0.16, 1.9), Vector3(0, 0.57, -1.0), WHITE)
	m.cushion(Vector3(0.88, 0.1, 1.1), Vector3(0, 0.64, -1.38), _color(p, "color", Color("8fc0bd")))
	m.cushion(Vector3(0.6, 0.13, 0.34), Vector3(0, 0.71, -0.28), Color("f7f5ef"))
	for x: float in [-1.0, 1.0]:
		m.pipe([Vector3(x * 0.46, 0.48, -0.5), Vector3(x * 0.46, 0.82, -0.52), Vector3(x * 0.46, 0.82, -1.3), Vector3(x * 0.46, 0.48, -1.32)], 0.03, CHROME)
		for z: float in [-0.12, -1.88]:
			m.rod(Vector3(x * 0.38, 0.05, z), Vector3(x * 0.38, 0.45, z), 0.04, STEEL)
	m.rod(Vector3(0.66, 0, -0.2), Vector3(0.66, 1.9, -0.2), 0.028, CHROME)
	m.box(Vector3(0.12, 0.2, 0.05), Vector3(0.66, 1.72, -0.2), Color("dfeef0"), RoomMesh.GLASS)
	m.solid(Vector3(0.95, 0.7, 1.95), Vector3(0, 0.35, -1.0))


## Bars from floor to ceiling, along x.
static func cell(m: RoomMesh, p: Dictionary) -> void:
	var wide := float(p.get("wide", 2.4))
	for k in int(wide / 0.14) + 1:
		m.rod(Vector3(k * 0.14 - wide * 0.5, 0, 0), Vector3(k * 0.14 - wide * 0.5, 2.9, 0), 0.032, Color("5a6068"))
	for y: float in [0.1, 1.1, 2.1]:
		m.box(Vector3(wide, 0.06, 0.05), Vector3(0, y, 0), Color("5a6068"), RoomMesh.METAL)
	m.solid(Vector3(wide, 2.9, 0.1), Vector3(0, 1.45, 0))


## A row of steel lockers against a wall.
static func lockers(m: RoomMesh, p: Dictionary) -> void:
	var count := int(p.get("count", 5))
	var color := _color(p, "color", Color("5f8296"))
	for k in count:
		var x := (k - (count - 1) * 0.5) * 0.38
		m.box(Vector3(0.36, 1.85, 0.44), Vector3(x, 0.96, -0.22), color, RoomMesh.METAL)
		for n in 3:
			m.hard(Vector3(0.18, 0.012, 0.01), Vector3(x, 1.6 + n * 0.05, -0.446), color.darkened(0.5))
		m.hard(Vector3(0.025, 0.1, 0.02), Vector3(x + 0.12, 1.05, -0.45), CHROME, RoomMesh.METAL)
	m.solid(Vector3(count * 0.38, 1.9, 0.46), Vector3(0, 0.95, -0.23))


# --- Round about ---------------------------------------------------------------------------------------------

static func plant(m: RoomMesh, p: Dictionary) -> void:
	var tall := float(p.get("tall", 1.4))
	m.turned([[0.0, 0.13], [0.3, 0.18], [0.34, 0.19]], Vector3.ZERO, _color(p, "color", Color("c9b8a0")), RoomMesh.PLAIN, 0.0, 14)
	m.drum(Vector3(0.33, 0.02, 0.33), Vector3(0, 0.32, 0), Color("3b2a1e"))
	var dice := _dice(m, p)
	var leaf := CityShapes.keep(["room leaf"], func() -> Array: return _leaf())
	for k in 11:
		var turn := k * 2.4 + dice.randf() * 0.4
		var tip := lerpf(1.15, 0.12, k / 10.0)
		var size := (tall - 0.3) * lerpf(0.62, 1.0, k / 10.0)
		m.put(leaf, Transform3D(Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, -tip) * Basis.from_scale(Vector3(size * 0.34, size, size)), Vector3(0, 0.3, 0)), Color("3f6b38").lerp(Color("86a95a"), dice.randf() * 0.7))
	m.solid(Vector3(0.34, 0.8, 0.34), Vector3(0, 0.4, 0))


## A long leaf that bends over, one high, to be seen from both sides.
static func _leaf() -> Array:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var rows := [[0.0, 0.05, 0.0], [0.35, 0.42, -0.04], [0.7, 0.5, -0.16], [0.92, 0.28, -0.32], [1.0, 0.0, -0.42]]
	for i in rows.size() - 1:
		var a: Array = rows[i]
		var b: Array = rows[i + 1]
		var corners := [Vector3(-a[1], a[0], a[2]), Vector3(-b[1], b[0], b[2]), Vector3(b[1], b[0], b[2]), Vector3(a[1], a[0], a[2])]
		for order: Array in [[0, 1, 2, 0, 2, 3], [0, 2, 1, 0, 3, 2]]:
			for k: int in order:
				v.append(corners[k])
				n.append(Vector3(0, 0.8, 0.6))
	return [v, n]


static func rug(m: RoomMesh, p: Dictionary) -> void:
	var wide := float(p.get("wide", 2.0))
	var long := float(p.get("long", 1.4))
	var color := _color(p, "color", Color("8c4a3a"))
	for k in 3:
		var less := k * 0.18
		var shape := CityShapes.keep(["rug", wide - less, long - less, p.get("round", false)], func() -> Array:
			return CityShapes.extrude(CityShapes.circle(wide - less, 24) if p.get("round", false) else CityShapes.plan(wide - less, long - less, [0.05, 0.05, 0.05, 0.05]), 0.0, 0.012))
		m.put(shape, Transform3D(Basis(), Vector3(0, 0.004 + k * 0.003, 0)), color if k != 1 else color.lerp(Color("ecd9b0"), 0.6), RoomMesh.CARPET)


## A picture in a frame, against a wall. "of": three numbers from 0 to 1 that draw it.
static func poster(m: RoomMesh, p: Dictionary) -> void:
	var size := Vector2(float(p.get("wide", 0.6)), float(p.get("tall", 0.85)))
	var up := float(p.get("up", 1.6))
	var dice := _dice(m, p)
	var of: Array = p.get("of", [dice.randf(), dice.randf(), dice.randf()])
	m.box(Vector3(size.x + 0.05, size.y + 0.05, 0.025), Vector3(0, up, -0.013), _color(p, "color", BLACK), RoomMesh.WOOD)
	m.picture(size, Vector3(0, up, -0.03), Color(of[0], of[1], of[2]), RoomMesh.POSTER, float(p.get("glow", 0.0)))


## Words on a wall. "glow": lit like a tube of neon.
static func words(m: RoomMesh, p: Dictionary) -> void:
	m.words(String(p["say"]), Vector3(0, float(p.get("up", 2.1)), -0.03), float(p.get("tall", 0.26)), float(p.get("wide", 3.0)), _color(p, "color", Color("ffb060")), float(p.get("glow", 0.0)))


## Posts with a rope between them, along x.
static func rope(m: RoomMesh, p: Dictionary) -> void:
	var wide := float(p.get("wide", 1.4))
	for x: float in [-1.0, 1.0]:
		m.turned([[0.0, 0.14], [0.03, 0.12], [0.05, 0.022], [0.92, 0.022], [0.96, 0.04], [1.0, 0.01]], Vector3(x * wide * 0.5, 0, 0), Color("c9a24a"), RoomMesh.METAL)
	m.pipe([Vector3(-wide * 0.5, 0.9, 0), Vector3(-wide * 0.2, 0.68, 0), Vector3(wide * 0.2, 0.68, 0), Vector3(wide * 0.5, 0.9, 0)], 0.04, _color(p, "color", Color("8c2430")), RoomMesh.CLOTH)
	m.solid(Vector3(wide, 0.95, 0.12), Vector3(0, 0.47, 0))


## A wall inside the room, along x. "tall".
static func wall(m: RoomMesh, p: Dictionary) -> void:
	var size := Vector3(float(p.get("wide", 1.6)), float(p.get("tall", 2.94)), 0.12)
	m.box(size, Vector3(0, size.y * 0.5, 0), _color(p, "color", WHITE), _look(p, "look", RoomMesh.PLAIN))
	m.solid(size, Vector3(0, size.y * 0.5, 0))


## An espresso machine and a grinder: put it on a counter with "up".
static func espresso(m: RoomMesh, p: Dictionary) -> void:
	var y := float(p.get("up", 1.02))
	m.box(Vector3(0.7, 0.4, 0.42), Vector3(0, y + 0.24, 0), _color(p, "color", Color("b0503c")), RoomMesh.METAL)
	m.box(Vector3(0.72, 0.05, 0.46), Vector3(0, y + 0.45, 0), CHROME, RoomMesh.METAL)
	for x: float in [-0.18, 0.18]:
		m.drum(Vector3(0.08, 0.07, 0.08), Vector3(x, y + 0.2, 0.24), CHROME, RoomMesh.METAL)
		m.rod(Vector3(x, y + 0.18, 0.26), Vector3(x, y + 0.17, 0.42), 0.025, BLACK)
	for k in 5:
		m.turned([[0.0, 0.028], [0.06, 0.038]], Vector3(-0.24 + k * 0.12, y + 0.48, 0), WHITE)
	m.drum(Vector3(0.16, 0.3, 0.16), Vector3(0.52, y + 0.16, 0), BLACK, RoomMesh.METAL)
	m.turned([[0.0, 0.05], [0.16, 0.1]], Vector3(0.52, y + 0.3, 0), Color("6b4a34"), RoomMesh.GLASS)


## A board of what there is, over a counter, against a wall: lines of chalk.
static func menu_board(m: RoomMesh, p: Dictionary) -> void:
	var wide := float(p.get("wide", 1.8))
	m.box(Vector3(wide, 0.72, 0.04), Vector3(0, 2.2, -0.02), DARK_WOOD, RoomMesh.WOOD)
	m.picture(Vector2(wide - 0.08, 0.64), Vector3(0, 2.2, -0.045), _color(p, "color", Color("23302b")), RoomMesh.PLAIN, 0.2)
	var dice := _dice(m, p)
	for column in int(wide / 0.6):
		for row in 5:
			var long := dice.randf_range(0.2, 0.36)
			m.hard(Vector3(long, 0.018, 0.004), Vector3(wide * 0.5 - 0.12 - column * 0.6 - long * 0.5, 2.42 - row * 0.11, -0.05), Color("e8e2d0"), RoomMesh.PLAIN, Vector3.ZERO, 0.4)
			m.hard(Vector3(0.05, 0.018, 0.004), Vector3(wide * 0.5 - 0.12 - column * 0.6 - 0.44, 2.42 - row * 0.11, -0.05), Color("e8c060"), RoomMesh.PLAIN, Vector3.ZERO, 0.4)


# --- What a shop has besides ------------------------------------------------------------------------

## A board with holes to hang things on, against a wall. "wide", "tall", "up" (its middle).
static func pegboard(m: RoomMesh, p: Dictionary) -> void:
	var size := Vector2(float(p.get("wide", 3.3)), float(p.get("tall", 1.5)))
	var up := float(p.get("up", 2.05))
	var color := _color(p, "color", Color("33363a"))
	m.box(Vector3(size.x, size.y, 0.02), Vector3(0, up, -0.01), color)
	for side: float in [-1.0, 1.0]:
		m.hard(Vector3(size.x + 0.08, 0.04, 0.045), Vector3(0, up + side * size.y * 0.5, -0.022), WOOD, RoomMesh.WOOD)
		m.hard(Vector3(0.04, size.y + 0.04, 0.045), Vector3(side * (size.x * 0.5 + 0.02), up, -0.022), WOOD, RoomMesh.WOOD)
	if m.plain:
		return
	const APART := 0.14
	for row in int(size.y / APART):
		for k in int(size.x / APART):
			m.picture(Vector2(0.014, 0.014), Vector3((k + 0.5) * APART - size.x * 0.5, up - size.y * 0.5 + (row + 0.5) * APART, -0.022), color.darkened(0.6), RoomMesh.PLAIN)


## A sheet of paper with rings to aim at, pinned to a wall. "up": its middle; "hit": somebody has.
static func target(m: RoomMesh, p: Dictionary) -> void:
	var wide := float(p.get("wide", 0.45))
	var middle := Vector3(0, float(p.get("up", 2.35)), -0.008)
	m.hard(Vector3(wide, wide * 1.16, 0.01), middle, WHITE)
	var disc: Array = RoomMesh.StreetKit.unit("disc")
	for k in 5:
		var across := wide * (0.86 - 0.19 * k)
		m.put(disc, Transform3D(Basis.from_scale(Vector3(across, across, 1.0)), middle - Vector3(0, 0, 0.007 + k * 0.001)), [BLACK, WHITE, BLACK, WHITE, Color("c23a2a")][k])
	if p.get("hit", false) and not m.plain:
		var dice := _dice(m, p)
		for k in 6:
			m.put(disc, Transform3D(Basis.from_scale(Vector3(0.018, 0.018, 1.0)), middle + Vector3(dice.randf_range(-0.3, 0.3) * wide, dice.randf_range(-0.3, 0.3) * wide, -0.013)), Color("7a7468"))


## A safe as tall as you, its back to a wall.
static func safe(m: RoomMesh, p: Dictionary) -> void:
	var color := _color(p, "color", Color("35483f"))
	m.cushion(Vector3(0.78, 1.55, 0.56), Vector3(0, 0.8, -0.29), color, RoomMesh.METAL)
	m.box(Vector3(0.64, 1.38, 0.03), Vector3(0, 0.81, -0.575), color.lightened(0.1), RoomMesh.METAL)
	m.put(RoomMesh.StreetKit.unit("disc"), Transform3D(Basis.from_scale(Vector3(0.11, 0.11, 1.0)), Vector3(0.16, 1.12, -0.594)), BLACK, RoomMesh.METAL)
	m.put(RoomMesh.StreetKit.unit("disc"), Transform3D(Basis.from_scale(Vector3(0.05, 0.05, 1.0)), Vector3(0.16, 1.12, -0.597)), CHROME, RoomMesh.METAL)
	for k in 3:
		var out := Vector3(cos(k * PI / 3.0), sin(k * PI / 3.0), 0) * 0.13
		m.rod(Vector3(-0.08, 0.88, -0.62) - out, Vector3(-0.08, 0.88, -0.62) + out, 0.02, CHROME)
	m.ball(Vector3(0.06, 0.06, 0.05), Vector3(-0.08, 0.88, -0.625), CHROME, RoomMesh.METAL)
	m.solid(Vector3(0.78, 1.58, 0.6), Vector3(0, 0.79, -0.3))


## An oven of brick with a round roof and a fire in it, its back to a wall.
static func oven(m: RoomMesh, p: Dictionary) -> void:
	var wide := float(p.get("wide", 1.1))
	var color := _color(p, "color", Color("a8583e"))
	m.box(Vector3(wide, 0.96, 0.8), Vector3(0, 0.48, -0.42), color, RoomMesh.BRICK)
	m.box(Vector3(wide + 0.06, 0.05, 0.86), Vector3(0, 0.98, -0.43), _color(p, "top", Color("d8cdb8")), RoomMesh.STONE)
	m.ball(Vector3(wide, 1.2, 0.82), Vector3(0, 0.98, -0.42), _color(p, "body", Color("e4d3b4")))
	# Its mouth, an arch of bricks round the fire.
	for k in 7:
		var turn := PI * k / 6.0
		m.hard(Vector3(0.13, 0.09, 0.12), Vector3(cos(turn) * 0.26, 1.03 + sin(turn) * 0.2, -0.79), color.darkened(0.06 * (k % 2)), RoomMesh.PLAIN, Vector3(0, 0, rad_to_deg(turn) - 90.0))
	m.put(RoomMesh.StreetKit.unit("disc"), Transform3D(Basis.from_scale(Vector3(0.42, 0.26, 1.0)), Vector3(0, 1.135, -0.84)), Color("2a1510"), RoomMesh.PLAIN, 0.2)
	for k in 3:
		m.ball(Vector3(0.13, 0.16 - 0.04 * absf(k - 1.0), 0.04), Vector3((k - 1) * 0.09, 1.08, -0.845), [Color("ff9a3a"), Color("ffd06a"), Color("ff7a2a")][k], RoomMesh.PLAIN, 1.8)
	m.drum(Vector3(0.2, 1.4, 0.2), Vector3(0, 2.22, -0.3), Color("3a3c40"), RoomMesh.METAL)
	# Wood for it, under the stone.
	m.picture(Vector2(wide - 0.4, 0.46), Vector3(0, 0.42, -0.823), Color("2a1a14"), RoomMesh.PLAIN)
	if not m.plain:
		for k in 7:
			var at := Vector3((k % 4 - 1.5 + 0.5 * (k / 4)) * 0.15, 0.27 + (k / 4) * 0.13, -0.826)
			m.put(RoomMesh.StreetKit.unit("disc"), Transform3D(Basis.from_scale(Vector3(0.145, 0.145, 1.0)), at), Color("6b4a30"))
			m.put(RoomMesh.StreetKit.unit("disc"), Transform3D(Basis.from_scale(Vector3(0.115, 0.115, 1.0)), at - Vector3(0, 0, 0.002)), Color("d2a878"))
	m.lamp(Vector3(0, 1.1, -1.15), 2.2, Color("ff9a4a"), 0.8)
	m.solid(Vector3(wide, 1.6, 0.84), Vector3(0, 0.8, -0.42))


## Pizzas on their stands: put them on a counter with "up".
static func pizzas(m: RoomMesh, p: Dictionary) -> void:
	for k in 2:
		var at := Vector3((k - 0.5) * 0.44, float(p.get("up", 1.03)), 0)
		var high := 0.12 + 0.1 * k
		m.turned([[0.0, 0.09], [0.012, 0.08], [0.024, 0.016], [high, 0.016], [high + 0.008, 0.18], [high + 0.016, 0.18]], at, CHROME, RoomMesh.METAL, 0.0, 14)
		m.drum(Vector3(0.35, 0.022, 0.35), at + Vector3(0, high + 0.026, 0), Color("c98a45"), RoomMesh.PLAIN, 0.0, 16)
		m.drum(Vector3(0.31, 0.012, 0.31), at + Vector3(0, high + 0.036, 0), [Color("e8b64a"), Color("d9562f")][k], RoomMesh.PLAIN, 0.0, 16)
		if m.plain:
			continue
		for n in 8:
			var out := Vector3(cos(n * 2.4), 0, sin(n * 2.4)) * (0.03 + 0.012 * n)
			m.drum(Vector3(0.05, 0.008, 0.05), at + out + Vector3(0, high + 0.045, 0), [Color("a8322a"), Color("f4ead0")][k], RoomMesh.PLAIN, 0.0, 7)


## Hams and sausages on a rail along x. "wide", "up": how high the rail is.
static func hams(m: RoomMesh, p: Dictionary) -> void:
	var wide := float(p.get("wide", 2.2))
	var up := float(p.get("up", 2.6))
	m.rod(Vector3(-wide * 0.5, up, 0), Vector3(wide * 0.5, up, 0), 0.025, CHROME)
	for side: float in [-1.0, 1.0]:
		m.rod(Vector3(side * wide * 0.5, up, 0), Vector3(side * wide * 0.5, 2.93, 0), 0.02, CHROME)
	var count := int(wide / 0.2)
	for k in count:
		var at := Vector3((k + 0.5) * wide / count - wide * 0.5, up - 0.06, 0)
		m.rod(at, at + Vector3(0, 0.06, 0), 0.008, Color("e0d2b0"), RoomMesh.CLOTH)
		match k % 4:
			0: m.turned([[-0.42, 0.03], [-0.38, 0.085], [-0.26, 0.105], [-0.12, 0.06], [-0.02, 0.022], [0.0, 0.01]], at, Color("b5624a"), RoomMesh.PLAIN, 0.0, 9)
			2: m.turned([[-0.3, 0.02], [-0.27, 0.06], [-0.18, 0.075], [-0.06, 0.05], [0.0, 0.01]], at, Color("e6cf8a"), RoomMesh.PLAIN, 0.0, 9)
			_: m.turned([[-0.44, 0.012], [-0.41, 0.034], [-0.05, 0.034], [0.0, 0.008]], at, Color("7c2f2a") if k % 4 == 1 else Color("9c4a32"), RoomMesh.PLAIN, 0.0, 8)


## The keys of the rooms, on a board against a wall; a few are out. "wide", "up".
static func keys(m: RoomMesh, p: Dictionary) -> void:
	var across := int(p.get("across", 6))
	var up := float(p.get("up", 1.75))
	var tag := _color(p, "color", Color("b03a35"))
	m.box(Vector3(across * 0.15 + 0.14, 0.78, 0.03), Vector3(0, up, -0.015), DARK_WOOD, RoomMesh.WOOD)
	m.box(Vector3(across * 0.15 + 0.2, 0.05, 0.07), Vector3(0, up + 0.41, -0.035), WOOD, RoomMesh.WOOD)
	var dice := _dice(m, p)
	for row in 3:
		for k in across:
			var at := Vector3((k - (across - 1) * 0.5) * 0.15, up + 0.27 - row * 0.24, -0.036)
			m.picture(Vector2(0.05, 0.03), at, Color("d9b04a"), RoomMesh.PLAIN)
			if dice.randf() < 0.3:
				continue
			m.picture(Vector2(0.018, 0.07), at + Vector3(0, -0.05, -0.006), CHROME, RoomMesh.METAL)
			m.picture(Vector2(0.05, 0.075), at + Vector3(0, -0.115, -0.01), tag, RoomMesh.PLAIN)


## What lies on a desk where one is taken in: the book and a pen. On a counter with "up".
static func desk_things(m: RoomMesh, p: Dictionary) -> void:
	var y := float(p.get("up", 1.03))
	for side: float in [-1.0, 1.0]:
		m.hard(Vector3(0.2, 0.022, 0.29), Vector3(side * 0.1, y + 0.014, 0), WHITE, RoomMesh.PLAIN, Vector3(0, 0, side * -3.0))
		for k in 6 if not m.plain else 0:
			m.hard(Vector3(0.15, 0.002, 0.006), Vector3(side * 0.1, y + 0.027, -0.1 + k * 0.04), Color("7f8ca0"), RoomMesh.PLAIN, Vector3(0, 0, side * -3.0))
	m.rod(Vector3(0.24, y + 0.012, -0.08), Vector3(0.28, y + 0.012, 0.07), 0.012, Color("35506e"), RoomMesh.PLAIN)


## What lies ready where one pays, on and beside the thing itself (the shop's "counter" item: a
## mat, a board, a plate, a bag, a shirt or a bell). "of": which; "up": as high as that lies.
static func on_sale(m: RoomMesh, p: Dictionary) -> void:
	if m.plain:
		return
	var disc: Array = RoomMesh.StreetKit.unit("disc")
	m.push(Transform3D(Basis(), Vector3(0, float(p.get("up", 1.024)), 0)))
	match String(p.get("of", "")):
		"sweets":
			m.hard(Vector3(0.085, 0.045, 0.16), Vector3(0.17, 0.035, -0.02), BLACK, RoomMesh.PLAIN, Vector3(-14, 0, 0))
			m.hard(Vector3(0.062, 0.006, 0.045), Vector3(0.17, 0.069, 0.03), Color("9fdcc8"), RoomMesh.PLAIN, Vector3(-14, 0, 0), 0.4)
			for k in 4:
				m.drum(Vector3(0.024, 0.005, 0.024), Vector3(-0.12 + k * 0.03, 0.015, -0.05 + (k % 2) * 0.028), [Color("d9b04a"), CHROME][k % 2], RoomMesh.METAL, 0.0, 10)
			for k in 3:
				m.hard(Vector3(0.14, 0.03, 0.04), Vector3([0.0, -0.01, -0.16][k], [0.015, 0.045, 0.015][k], 0.095), [GOODS[0], GOODS[1], GOODS[2]][k], RoomMesh.PLAIN, Vector3(0, [0, 8, -5][k], 0))
		"sandwich":
			for k in 2:
				m.ball(Vector3(0.3, 0.062, 0.095), Vector3(0, 0.047 + k * 0.058, 0), Color("d29a58"))
			m.hard(Vector3(0.26, 0.012, 0.112), Vector3(0, 0.063, 0), Color("6fa03c"))
			m.hard(Vector3(0.25, 0.012, 0.1), Vector3(0, 0.075, 0), Color("c8503c"))
			m.hard(Vector3(0.24, 0.01, 0.108), Vector3(0, 0.086, 0), Color("ecc95a"))
			m.rod(Vector3(0.05, 0.12, 0), Vector3(0.05, 0.19, 0), 0.006, WOOD, RoomMesh.WOOD)
			m.ball(Vector3.ONE * 0.024, Vector3(0.05, 0.195, 0), Color("7d8f4a"))
		"slice":
			for k in 2:
				m.put(RoomMesh.StreetKit.unit("prism"), Transform3D(Basis(Vector3.RIGHT, -PI * 0.5) * Basis.from_scale(Vector3(0.18 - k * 0.02, 0.21 - k * 0.02, 0.012)), Vector3(0, 0.02 + k * 0.009, 0.0)), [Color("c98a45"), Color("eec058")][k])
			m.rod(Vector3(-0.09, 0.032, 0.1), Vector3(0.09, 0.032, 0.1), 0.034, Color("b5763a"), RoomMesh.PLAIN)
			for at: Vector2 in [Vector2(-0.035, 0.06), Vector2(0.03, 0.045), Vector2(-0.004, 0.0)]:
				m.drum(Vector3(0.036, 0.006, 0.036), Vector3(at.x, 0.038, at.y), Color("a8322a"), RoomMesh.PLAIN, 0.0, 9)
		"medicine":
			m.hard(Vector3(0.07, 0.022, 0.004), Vector3(-0.07, 0.115, -0.032), Color("2f9a5f"))
			m.hard(Vector3(0.022, 0.07, 0.004), Vector3(-0.07, 0.115, -0.032), Color("2f9a5f"))
			m.turned([[0.0, 0.026], [0.075, 0.026]], Vector3(0.09, 0, -0.02), Color("d9772a"), RoomMesh.GLASS)
			m.turned([[0.02, 0.0275], [0.055, 0.0275]], Vector3(0.09, 0, -0.02), WHITE)
			m.turned([[0.075, 0.029], [0.1, 0.029]], Vector3(0.09, 0, -0.02), WHITE)
			m.hard(Vector3(0.1, 0.035, 0.05), Vector3(0.09, 0.018, -0.1), Color("8fc4dc"), RoomMesh.PLAIN, Vector3(0, 12, 0))
		"shirts":
			for k in 2:
				m.cushion(Vector3(0.28, 0.042, 0.24), Vector3(0.004 * k, 0.059 + k * 0.038, 0), [Color("5a9a62"), GOODS[0]][k], RoomMesh.CLOTH, Vector3(0, 3 - 5 * k, 0))
			m.put(disc, Transform3D(Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3(0.09, 0.075, 1.0)), Vector3(0, 0.1195, -0.06)), GOODS[0].darkened(0.45), RoomMesh.CLOTH)
			m.hard(Vector3(0.055, 0.003, 0.085), Vector3(0.08, 0.1195, 0.03), Color("d8c9a8"), RoomMesh.PLAIN, Vector3(0, 24, 0))
		"key":
			m.hard(Vector3(0.05, 0.012, 0.11), Vector3(0.09, 0.007, -0.03), Color("b03a35"), RoomMesh.PLAIN, Vector3(0, 18, 0))
			m.drum(Vector3(0.034, 0.005, 0.034), Vector3(0.075, 0.004, 0.045), CHROME, RoomMesh.METAL, 0.0, 10)
			m.hard(Vector3(0.01, 0.005, 0.07), Vector3(0.1, 0.004, 0.075), CHROME, RoomMesh.METAL, Vector3(0, 40, 0))
			m.hard(Vector3(0.022, 0.005, 0.012), Vector3(0.125, 0.004, 0.1), CHROME, RoomMesh.METAL, Vector3(0, 40, 0))
	m.pop()


## Glass jars of sweets: on a counter with "up".
static func sweet_jars(m: RoomMesh, p: Dictionary) -> void:
	var y := float(p.get("up", 1.03))
	for k in 3:
		var at := Vector3((k - 1) * 0.16, y, 0.03 * (k % 2))
		var color: Color = [Color("d9455a"), Color("e8b43a"), Color("5fae6a")][k]
		m.turned([[0.0, 0.058], [0.015, 0.066], [0.15, 0.066], [0.185, 0.045]], at, color.lerp(WHITE, 0.45), RoomMesh.GLASS, 0.0, 12)
		m.turned([[0.185, 0.052], [0.21, 0.052], [0.215, 0.012], [0.235, 0.014]], at, CHROME, RoomMesh.METAL, 0.0, 10)
		for n in 9 if not m.plain else 0:
			var turn := PI + n * 0.72 - 1.4
			m.put(RoomMesh.StreetKit.unit("bloom"), Transform3D(Basis.from_scale(Vector3.ONE * 0.036), at + Vector3(sin(turn) * 0.056, 0.03 + (n * 5 % 9) * 0.013, cos(turn) * 0.056)), color)


## Scales with a pan: on a counter with "up".
static func scales(m: RoomMesh, p: Dictionary) -> void:
	var y := float(p.get("up", 1.03))
	m.box(Vector3(0.28, 0.1, 0.26), Vector3(0, y + 0.05, 0), _color(p, "color", WHITE), RoomMesh.METAL)
	m.turned([[0.1, 0.03], [0.125, 0.035], [0.13, 0.13], [0.155, 0.15]], Vector3(0, y, 0), CHROME, RoomMesh.METAL, 0.0, 14)
	m.picture(Vector2(0.13, 0.05), Vector3(0, y + 0.055, -0.132), Color("8fd0c8"), RoomMesh.PLAIN, 0.6)


## A chest of ice cream, open at the top, against a wall.
static func freezer(m: RoomMesh, p: Dictionary) -> void:
	var wide := float(p.get("wide", 1.3))
	var color := _color(p, "color", Color("f2f4f2"))
	m.cushion(Vector3(wide, 0.76, 0.66), Vector3(0, 0.42, -0.35), color, RoomMesh.PLAIN)
	m.hard(Vector3(wide - 0.12, 0.02, 0.5), Vector3(0, 0.81, -0.35), Color("cfe6ee"), RoomMesh.PLAIN, Vector3.ZERO, 0.25)
	var dice := _dice(m, p)
	for k in int((wide - 0.2) / 0.15):
		for row in 3:
			var color_of: Color = [Color("f3b6c8"), Color("8a5a3c"), Color("a8dcc0"), Color("f2c14e"), Color("5f9ed0")][dice.randi() % 5]
			m.hard(Vector3(0.125, 0.045, 0.13), Vector3(-wide * 0.5 + 0.175 + k * 0.15, 0.835, -0.53 + row * 0.165), color_of, RoomMesh.PLAIN, Vector3(0, dice.randf_range(-7, 7), 0))
	for side: float in [-1.0, 1.0]:
		m.box(Vector3(wide, 0.09, 0.06), Vector3(0, 0.85, -0.35 + side * 0.3), CHROME, RoomMesh.METAL)
		m.box(Vector3(0.06, 0.09, 0.62), Vector3(side * (wide * 0.5 - 0.03), 0.85, -0.35), CHROME, RoomMesh.METAL)
	# On its front a wave of colour and a cone.
	m.picture(Vector2(wide - 0.2, 0.2), Vector3(0, 0.3, -0.683), Color("5fb0c4"), RoomMesh.PLAIN)
	m.put(RoomMesh.StreetKit.unit("cone"), Transform3D(Basis(Vector3.BACK, PI) * Basis.from_scale(Vector3(0.13, 0.24, 0.03)), Vector3(wide * 0.26, 0.4, -0.69)), Color("d9a35c"))
	m.ball(Vector3(0.17, 0.16, 0.05), Vector3(wide * 0.26, 0.56, -0.69), Color("f3b6c8"))
	m.solid(Vector3(wide, 0.9, 0.68), Vector3(0, 0.45, -0.35))
	m.spot("look", Vector3(0, 0, -1.2), 180.0)


## Baskets to fill, one in another.
static func baskets(m: RoomMesh, p: Dictionary) -> void:
	var color := _color(p, "color", Color("c23a35"))
	for k in 5:
		m.hard(Vector3(0.44, 0.028, 0.31), Vector3(0, 0.08 + k * 0.055, 0), color.darkened(0.12 * (k % 2)))
	for side: float in [-1.0, 1.0]:
		m.hard(Vector3(0.42, 0.2, 0.012), Vector3(0, 0.38, side * 0.145), color, RoomMesh.PLAIN, Vector3(side * 6.0, 0, 0))
		m.hard(Vector3(0.012, 0.2, 0.29), Vector3(side * 0.21, 0.38, 0), color, RoomMesh.PLAIN, Vector3(0, 0, side * -6.0))
	m.pipe([Vector3(-0.21, 0.47, 0), Vector3(-0.15, 0.6, 0.04), Vector3(0.15, 0.6, 0.04), Vector3(0.21, 0.47, 0)], 0.02, BLACK, RoomMesh.PLAIN)
	m.solid(Vector3(0.46, 0.5, 0.33), Vector3(0, 0.25, 0))


## Papers and magazines on a sloping rack against a wall. "wide".
static func magazines(m: RoomMesh, p: Dictionary) -> void:
	var wide := float(p.get("wide", 0.9))
	var wood := _color(p, "color", WOOD)
	for side: float in [-1.0, 1.0]:
		m.box(Vector3(0.03, 1.4, 0.3), Vector3(side * wide * 0.5, 0.7, -0.15), wood, RoomMesh.WOOD)
	m.box(Vector3(wide, 1.4, 0.025), Vector3(0, 0.7, -0.02), wood.darkened(0.2), RoomMesh.WOOD)
	var dice := _dice(m, p)
	var across := int((wide - 0.06) / 0.23)
	for tier in 3:
		var y := 0.24 + tier * 0.4
		m.box(Vector3(wide, 0.05, 0.12), Vector3(0, y, -0.23 + tier * 0.05), wood, RoomMesh.WOOD)
		for k in across:
			m.picture(Vector2(0.2, 0.28), Vector3((k - (across - 1) * 0.5) * 0.23, y + 0.165, -0.23 + tier * 0.05), Color(dice.randf(), dice.randf(), dice.randf()), RoomMesh.POSTER, 0.0, Vector3(-14, 0, 0))
	m.solid(Vector3(wide, 1.4, 0.32), Vector3(0, 0.7, -0.16))


## A cross of green light on a wall, as over every pharmacy. "up", "wide".
static func cross(m: RoomMesh, p: Dictionary) -> void:
	var wide := float(p.get("wide", 0.4))
	var at := Vector3(0, float(p.get("up", 2.5)), -0.05)
	var color := _color(p, "color", Color("3fc07a"))
	m.box(Vector3(wide, wide * 0.34, 0.05), at, color, RoomMesh.PLAIN, Vector3.ZERO, 1.3)
	m.box(Vector3(wide * 0.34, wide, 0.05), at, color, RoomMesh.PLAIN, Vector3.ZERO, 1.3)


# --- Lamps -----------------------------------------------------------------------------------------------------

## A shade on a wire. "down": how far from the ceiling.
static func pendant(m: RoomMesh, p: Dictionary) -> void:
	var y := 2.92 - float(p.get("down", 0.7))
	var color := _color(p, "light", WARM)
	m.rod(Vector3(0, y + 0.16, 0), Vector3(0, 2.93, 0), 0.012, BLACK)
	m.turned([[0.0, 0.2], [0.08, 0.17], [0.15, 0.06], [0.18, 0.02]], Vector3(0, y, 0), _color(p, "color", BLACK), RoomMesh.METAL, 0.0, 16)
	m.ball(Vector3(0.13, 0.11, 0.13), Vector3(0, y + 0.02, 0), color, RoomMesh.PLAIN, 2.2)
	if not p.get("dim", false):
		m.lamp(Vector3(0, y - 0.05, 0), float(p.get("reach", 3.6)), color, float(p.get("bright", 1.0)))


## A flat panel of light in the ceiling. "wide", "long".
static func panel(m: RoomMesh, p: Dictionary) -> void:
	var color := _color(p, "light", Color("fff3dd"))
	m.box(Vector3(float(p.get("wide", 1.2)), 0.05, float(p.get("long", 0.4))), Vector3(0, 2.9, 0), color, RoomMesh.PLAIN, Vector3.ZERO, 1.5)
	if not p.get("dim", false):
		m.lamp(Vector3(0, 2.75, 0), float(p.get("reach", 5.0)), color, float(p.get("bright", 1.0)))


## A small light in the ceiling that throws a pool on the floor under it.
static func spotlight(m: RoomMesh, p: Dictionary) -> void:
	var color := _color(p, "light", WARM)
	m.turned([[2.78, 0.07], [2.93, 0.05]], Vector3.ZERO, BLACK, RoomMesh.METAL)
	m.drum(Vector3(0.11, 0.01, 0.11), Vector3(0, 2.777, 0), color, RoomMesh.PLAIN, 2.4)
	if not p.get("dim", false):
		m.lamp(Vector3(0, 2.6, 0), float(p.get("reach", 3.2)), color, float(p.get("bright", 1.1)))


static func floor_lamp(m: RoomMesh, p: Dictionary) -> void:
	var color := _color(p, "light", WARM)
	m.turned([[0.0, 0.15], [0.025, 0.14], [0.04, 0.015], [1.45, 0.015]], Vector3.ZERO, BLACK, RoomMesh.METAL)
	m.turned([[1.4, 0.21], [1.7, 0.13]], Vector3.ZERO, color, RoomMesh.CLOTH, 1.0, 16)
	m.lamp(Vector3(0, 1.75, 0), float(p.get("reach", 3.4)), color, float(p.get("bright", 1.0)))


## A tube of coloured light along a wall. "wide", "up".
static func neon(m: RoomMesh, p: Dictionary) -> void:
	var color := _color(p, "color", Color("ff4fa0"))
	var wide := float(p.get("wide", 2.0))
	m.rod(Vector3(-wide * 0.5, float(p.get("up", 2.6)), -0.06), Vector3(wide * 0.5, float(p.get("up", 2.6)), -0.06), 0.035, color, RoomMesh.PLAIN, 2.4)
	if p.has("bright"):
		m.lamp(Vector3(0, float(p.get("up", 2.6)) - 0.2, -0.5), float(p.get("reach", 3.5)), color, float(p["bright"]))


## Lamps of a club that wander over the floor and change colour ("beat": each its own).
static func party_lamp(m: RoomMesh, p: Dictionary) -> void:
	m.turned([[2.6, 0.1], [2.75, 0.12], [2.93, 0.05]], Vector3.ZERO, BLACK, RoomMesh.METAL)
	m.drum(Vector3(0.18, 0.01, 0.18), Vector3(0, 2.597, 0), Color("ffd0f0"), RoomMesh.PLAIN, 2.0)
	m.lamp(Vector3(0, 2.4, 0), float(p.get("reach", 4.4)), Color.WHITE, float(p.get("bright", 1.8)), 2 + int(p.get("beat", 0)))


## A lantern of paper on a wire. "down": how far from the ceiling, "wide".
static func paper_lamp(m: RoomMesh, p: Dictionary) -> void:
	var y := 2.92 - float(p.get("down", 0.5))
	var wide := float(p.get("wide", 0.42))
	var color := _color(p, "light", Color("ffb46a"))
	m.rod(Vector3(0, y, 0), Vector3(0, 2.93, 0), 0.012, BLACK)
	m.turned([[-0.42, 0.24], [-0.36, 0.36], [-0.2, 0.47], [0.0, 0.5], [0.2, 0.47], [0.36, 0.36], [0.42, 0.24]].map(func(one: Array) -> Array: return [snappedf(one[0] * wide, 0.005), snappedf(one[1] * wide, 0.005)]), Vector3(0, y, 0), color, RoomMesh.CLOTH, 0.95, 14)
	for side: float in [-1.0, 1.0]:
		m.drum(Vector3(wide * 0.5, 0.03, wide * 0.5), Vector3(0, y + side * wide * 0.43, 0), DARK_WOOD, RoomMesh.WOOD)
	if not p.get("dim", false):
		m.lamp(Vector3(0, y - 0.1, 0), float(p.get("reach", 4.0)), color, float(p.get("bright", 1.0)))
