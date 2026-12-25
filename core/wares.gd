extends RefCounted
## What stands on the shelves of a shop you walk into, each thing with the shape of what it
## is: a shelf's "of" (core/furniture.gd) is one of KINDS, and that says which THINGS. They
## stand as they do in a shop, a few of the same make side by side and then the next.
##
## A thing stands round `at`, on it, with its front to -Z. Of a room as one sees it from the
## street (RoomMesh.plain) only what can be told from there is made.

const RoomMesh := preload("res://core/room_mesh.gd")

## Thing -> how wide its place on the shelf is (m).
const THINGS := {
	"tin": 0.095, "bottle": 0.09, "oil": 0.09, "jar": 0.105, "carton": 0.1, "packet": 0.17, "bag": 0.19, "can": 0.075, "loaf": 0.23, "sack": 0.22,
	"pillbox": 0.115, "flask": 0.085, "tub": 0.095,
	"rounds": 0.13, "muffs": 0.21, "kit": 0.28, "oilcan": 0.11, "clays": 0.14, "case": 0.94,
	"rope": 0.25, "lantern": 0.17, "float": 0.19,
	"vase": 0.17, "clock": 0.21, "hat": 0.29,
}
const KINDS := {
	"groceries": ["packet", "tin", "bottle", "carton", "jar", "tin", "packet"],
	"snacks": ["bag", "can", "bag", "packet"],
	"drinks": ["can", "bottle", "carton"],
	"bakery": ["loaf"],
	"deli": ["jar", "oil", "tin", "loaf", "jar"],
	"pantry": ["sack", "tin", "oil", "jar", "tin"],
	"medicine": ["pillbox", "flask", "pillbox", "tub"],
	"range": ["rounds", "muffs", "kit", "rounds", "oilcan", "clays"],
	"cases": ["case"],
	"harbour": ["rope", "lantern", "tin", "float", "can"],
	"bric": ["vase", "clock", "hat", "jar"],
}
const COLORS := [Color("c8503c"), Color("e0a83c"), Color("3f7f8c"), Color("6c9a4e"), Color("d9774a"), Color("35506e"), Color("b03a52"), Color("7b5a8c")]
const BOTTLES := [Color("4c7a3d"), Color("8f3a2a"), Color("c98a35"), Color("6fa8b8"), Color("7a4a2c")]
const CRUST := [Color("c98a45"), Color("b87433"), Color("d9a35c")]
const FELT := [Color("4a3a30"), Color("7d8f6a"), Color("a5603f"), Color("35506e")]
const GLAZES := [Color("2f6d8e"), Color("c98f6b"), Color("efe6d2"), Color("6fa8a0"), Color("8f4a35")]
const PAPER := Color("f3eee0")
const STEEL := Color("b4babd")
const BRASS := Color("c9a24a")
const DARK := Color("2b2d31")
const HEMP := Color("c4a873")
const GAP := 0.03


static func has(kind: String) -> bool:
	return KINDS.has(kind)


## A row of them on `at`, along x, with so much room over it (m).
static func row(m: RoomMesh, kind: String, wide: float, at: Vector3, high: float, dice: RandomNumberGenerator) -> void:
	var things: Array = KINDS[kind]
	var x := -wide * 0.5
	while true:
		var what: String = things[dice.randi() % things.size()]
		var color := _color_of(what, dice)
		var most := dice.randi_range(2, 5)
		var broad: float = THINGS[what]
		var room := int((wide * 0.5 - x) / broad)
		for k in mini(most, room):
			_one(m, what, at + Vector3(x + broad * 0.5, 0, 0), color, high)
			x += broad
		if room <= most:
			return
		x += GAP


static func _color_of(what: String, dice: RandomNumberGenerator) -> Color:
	var some: Array = COLORS
	match what:
		"bottle": some = BOTTLES
		"oil": some = [Color("b9a23a"), Color("8f9a3a")]
		"loaf": some = CRUST
		"sack": some = [Color("e9dfc6"), Color("dccba4")]
		"flask": some = [Color("8a5a34"), Color("d9e6e6"), Color("4f7ca3")]
		"pillbox", "tub": some = [Color("3c9a68"), Color("3f7fc4"), Color("d8695b"), Color("2ea3a0")]
		"kit": some = [Color("5f6b45"), Color("6b4a35")]
		"case": some = [DARK, Color("4a5240"), Color("5b4a3a")]
		"hat": some = FELT
		"vase": some = GLAZES
	return some[dice.randi() % some.size()]


static func _one(m: RoomMesh, what: String, at: Vector3, color: Color, high: float) -> void:
	match what:
		"tin":
			for k in 2 if high > 0.3 else 1:
				_tin(m, at + Vector3(0, k * 0.116, 0), color)
		"can":
			for k in 2 if high > 0.3 else 1:
				m.turned([[0.0, 0.027], [0.012, 0.032], [0.108, 0.032], [0.12, 0.026]], at + Vector3(0, k * 0.122, 0), color, RoomMesh.METAL, 0.0, 8)
		"bottle", "oil":
			_bottle(m, at, color, 0.27)
		"flask":
			_bottle(m, at, color, 0.17)
		"jar":
			m.turned([[0.0, 0.04], [0.012, 0.045], [0.105, 0.045], [0.125, 0.036]], at, color, RoomMesh.GLASS, 0.0, 8)
			if not m.plain:
				m.turned([[0.125, 0.04], [0.15, 0.04]], at, PAPER, RoomMesh.METAL, 0.0, 8)
				_label(m, Vector2(0.05, 0.05), at + Vector3(0, 0.06, -0.047), PAPER)
		"carton":
			m.ware(Vector3(0.085, 0.16, 0.085), at + Vector3(0, 0.08, 0), PAPER)
			_label(m, Vector2(0.085, 0.07), at + Vector3(0, 0.05, -0.044), color)
			if not m.plain:
				m.put(RoomMesh.StreetKit.unit("prism"), Transform3D(Basis.from_scale(Vector3(0.085, 0.05, 0.085)), at + Vector3(0, 0.185, 0)), color)
		"packet":
			m.ware(Vector3(0.155, 0.235, 0.065), at + Vector3(0, 0.1175, 0), color)
			_label(m, Vector2(0.125, 0.035), at + Vector3(0, 0.195, -0.034), PAPER)
			_disc(m, 0.1, at + Vector3(0, 0.095, -0.034), color.lightened(0.5))
		"bag":
			_bag(m, at, color)
		"loaf":
			if m.plain:
				m.ware(Vector3(0.2, 0.12, 0.13), at + Vector3(0, 0.06, 0), color)
				return
			m.put(RoomMesh.StreetKit.unit("bush"), Transform3D(Basis.from_scale(Vector3(0.215, 0.17, 0.14)), at + Vector3(0, 0.062, 0)), color)
			for x: float in [-0.05, 0.0, 0.05]:
				m.hard(Vector3(0.012, 0.008, 0.09), at + Vector3(x, 0.143 - absf(x) * 0.16, -0.01), color.lightened(0.45), RoomMesh.PLAIN, Vector3(0, 28, 0))
		"sack":
			m.cushion(Vector3(0.19, 0.25, 0.14), at + Vector3(0, 0.125, 0), color)
			_label(m, Vector2(0.12, 0.1), at + Vector3(0, 0.12, -0.072), Color("a5402f"))
		"pillbox":
			m.ware(Vector3(0.1, 0.14, 0.06), at + Vector3(0, 0.07, 0), PAPER)
			_label(m, Vector2(0.1, 0.035), at + Vector3(0, 0.03, -0.031), color)
			_label(m, Vector2(0.045, 0.015), at + Vector3(0, 0.095, -0.031), color)
			_label(m, Vector2(0.015, 0.045), at + Vector3(0, 0.095, -0.0315), color)
		"tub":
			m.turned([[0.0, 0.034], [0.06, 0.038]], at, PAPER, RoomMesh.PLAIN, 0.0, 8)
			if not m.plain:
				m.turned([[0.06, 0.041], [0.082, 0.041]], at, color, RoomMesh.PLAIN, 0.0, 8)
		"rounds":
			for k in 3:
				var up := at + Vector3(0, 0.0305 + k * 0.062, 0)
				m.ware(Vector3(0.112, 0.058, 0.08), up, color)
				_label(m, Vector2(0.07, 0.034), up + Vector3(-0.014, 0, -0.041), PAPER)
				_disc(m, 0.022, up + Vector3(0.04, 0, -0.041), BRASS)
		"muffs":
			_muffs(m, at, color)
		"kit":
			_box_with_handle(m, Vector3(0.25, 0.14, 0.11), at, color)
		"case":
			_box_with_handle(m, Vector3(0.9, 0.24, 0.13), at, color)
			for x: float in [-0.36, 0.36]:
				m.hard(Vector3(0.035, 0.244, 0.134), at + Vector3(x, 0.12, 0), color.lightened(0.14))
		"oilcan":
			m.turned([[0.0, 0.042], [0.085, 0.042], [0.12, 0.012], [0.135, 0.01]], at, color, RoomMesh.METAL, 0.0, 8)
			if not m.plain:
				m.rod(at + Vector3(0, 0.13, 0), at + Vector3(0.03, 0.21, -0.03), 0.01, STEEL)
		"clays":
			for k in 5 if not m.plain else 1:
				m.turned([[0.0, 0.055], [0.014, 0.05], [0.022, 0.03]] if not m.plain else [[0.0, 0.055], [0.12, 0.055]], at + Vector3(0, k * 0.024, 0), Color("e0702c"), RoomMesh.PLAIN, 0.0, 9)
		"rope":
			m.turned([[0.0, 0.1], [0.03, 0.112], [0.06, 0.104], [0.09, 0.112], [0.12, 0.1]], at, HEMP, RoomMesh.CLOTH, 0.0, 10)
			if not m.plain:
				m.drum(Vector3(0.1, 0.004, 0.1), at + Vector3(0, 0.121, 0), HEMP.darkened(0.55), RoomMesh.PLAIN, 0.0, 10)
		"lantern":
			m.turned([[0.0, 0.06], [0.035, 0.055], [0.05, 0.035]], at, color, RoomMesh.METAL, 0.0, 8)
			m.turned([[0.05, 0.038], [0.1, 0.048], [0.15, 0.036]], at, Color("ffe2a8"), RoomMesh.GLASS, 0.35, 8)
			m.turned([[0.15, 0.05], [0.18, 0.026], [0.2, 0.026]], at, color, RoomMesh.METAL, 0.0, 8)
			if not m.plain:
				m.push(Transform3D(Basis(), at))
				m.pipe([Vector3(-0.055, 0.04, 0), Vector3(-0.062, 0.2, 0), Vector3(0, 0.27, 0), Vector3(0.062, 0.2, 0), Vector3(0.055, 0.04, 0)], 0.008, STEEL)
				m.pop()
		"float":
			m.ball(Vector3(0.17, 0.17, 0.17), at + Vector3(0, 0.085, 0), color)
			if not m.plain:
				m.turned([[0.07, 0.087], [0.1, 0.087]], at, PAPER, RoomMesh.PLAIN, 0.0, 10)
		"vase":
			m.turned([[0.0, 0.035], [0.03, 0.05], [0.1, 0.07], [0.18, 0.045], [0.22, 0.026], [0.25, 0.038]], at, color, RoomMesh.GLASS, 0.0, 10)
		"clock":
			m.box(Vector3(0.17, 0.2, 0.09), at + Vector3(0, 0.1, 0), Color("6b4a35"), RoomMesh.WOOD)
			_disc(m, 0.13, at + Vector3(0, 0.11, -0.046), PAPER)
			_label(m, Vector2(0.008, 0.045), at + Vector3(0, 0.13, -0.048), DARK)
			_label(m, Vector2(0.035, 0.008), at + Vector3(-0.015, 0.11, -0.048), DARK)
		"hat":
			m.turned([[0.0, 0.135], [0.012, 0.13], [0.02, 0.08], [0.1, 0.072], [0.12, 0.045]], at, color, RoomMesh.CLOTH, 0.0, 12)
			if not m.plain:
				m.turned([[0.022, 0.0815], [0.045, 0.079]], at, color.darkened(0.45), RoomMesh.CLOTH, 0.0, 12)


## What is printed on it, flat, just before its front.
static func _label(m: RoomMesh, size: Vector2, at: Vector3, color: Color) -> void:
	if not m.plain:
		m.picture(size, at, color, RoomMesh.PLAIN)


static func _disc(m: RoomMesh, wide: float, at: Vector3, color: Color) -> void:
	if not m.plain:
		m.put(RoomMesh.StreetKit.unit("disc"), Transform3D(Basis.from_scale(Vector3(wide, wide, 1.0)), at), color)


static func _tin(m: RoomMesh, at: Vector3, color: Color) -> void:
	if m.plain:
		m.ware(Vector3(0.085, 0.112, 0.085), at + Vector3(0, 0.056, 0), color)
		return
	m.turned([[0.0, 0.041], [0.112, 0.041]], at, STEEL, RoomMesh.METAL, 0.0, 8)
	m.turned([[0.012, 0.0425], [0.1, 0.0425]], at, color, RoomMesh.PLAIN, 0.0, 8)


static func _bottle(m: RoomMesh, at: Vector3, color: Color, tall: float) -> void:
	var wide := 0.0365 if tall > 0.2 else 0.033
	m.turned([[0.0, wide], [snappedf(tall * 0.62, 0.01), wide], [snappedf(tall * 0.8, 0.01), 0.014], [tall, 0.014]], at, color, RoomMesh.GLASS, 0.0, 8)
	if not m.plain:
		m.turned([[snappedf(tall * 0.16, 0.01), wide + 0.0015], [snappedf(tall * 0.5, 0.01), wide + 0.0015]], at, PAPER, RoomMesh.PLAIN, 0.0, 8)
		m.turned([[tall, 0.016], [tall + 0.018, 0.016]], at, color.darkened(0.5), RoomMesh.PLAIN, 0.0, 6)


## A bag of crisps: full in the middle, pinched at both ends.
static func _bag(m: RoomMesh, at: Vector3, color: Color) -> void:
	var size := Vector3(0.17, 0.23, 0.075)
	if m.plain:
		m.ware(size, at + Vector3(0, size.y * 0.5, 0), color)
		return
	m.push(Transform3D(Basis.from_scale(size), at))
	m.turned([[0.0, 0.46], [0.06, 0.42], [0.3, 0.5], [0.72, 0.48], [0.93, 0.4], [1.0, 0.45]], Vector3.ZERO, color, RoomMesh.PLAIN, 0.0, 8)
	m.pop()
	_disc(m, 0.095, at + Vector3(0, 0.105, -0.039), color.lightened(0.55))
	_label(m, Vector2(0.11, 0.022), at + Vector3(0, 0.178, -0.038), PAPER)


## Ear defenders: a cup for each ear and the band over your head.
static func _muffs(m: RoomMesh, at: Vector3, color: Color) -> void:
	if m.plain:
		m.ware(Vector3(0.17, 0.16, 0.08), at + Vector3(0, 0.08, 0), color)
		return
	for side: float in [-1.0, 1.0]:
		m.put(RoomMesh.StreetKit.unit("bush"), Transform3D(Basis.from_scale(Vector3(0.05, 0.1, 0.08)), at + Vector3(side * 0.068, 0.05, 0)), color)
		m.put(RoomMesh.StreetKit.unit("bush"), Transform3D(Basis.from_scale(Vector3(0.035, 0.088, 0.07)), at + Vector3(side * 0.046, 0.05, 0)), DARK)
	m.push(Transform3D(Basis(), at))
	m.pipe([Vector3(-0.073, 0.07, 0), Vector3(-0.071, 0.13, 0), Vector3(-0.045, 0.175, 0), Vector3(0, 0.19, 0), Vector3(0.045, 0.175, 0), Vector3(0.071, 0.13, 0), Vector3(0.073, 0.07, 0)], 0.018, DARK, RoomMesh.PLAIN)
	m.pop()


static func _box_with_handle(m: RoomMesh, size: Vector3, at: Vector3, color: Color) -> void:
	if m.plain:
		m.ware(size, at + Vector3(0, size.y * 0.5, 0), color)
		return
	m.box(size, at + Vector3(0, size.y * 0.5, 0), color)
	m.hard(Vector3(size.x * 1.004, 0.006, size.z * 1.02), at + Vector3(0, size.y * 0.62, 0), color.darkened(0.5))
	m.hard(Vector3(0.1, 0.018, 0.02), at + Vector3(0, size.y * 0.5, -size.z * 0.5 - 0.012), DARK)
	for x: float in [-0.3, 0.3]:
		m.hard(Vector3(0.022, 0.034, 0.012), at + Vector3(x * size.x, size.y * 0.62, -size.z * 0.5 - 0.004), BRASS, RoomMesh.METAL)
