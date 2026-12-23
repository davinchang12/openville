extends RefCounted
## What a tower looks like, in one of a few LOOKS: rounded, set back as it rises, with a
## crown. StreetKit.tower() keeps the solid box it stands in; nothing here leaves that box
## but its top. Which look goes by where it stands.

const CityShapes := preload("res://core/city_shapes.gd")
const MAIN := 0
const FINE := 1
const FAR := 2
const SHADE := 3
const FLOOR := 3.2

## body: how far the walls stand in from the box. corner: how round. tiers: [up to this
## share of the height, how much further in] from the ground up.
const LOOKS := {
	# Flats by the sea: a long rounded balcony round every floor.
	"balconies": {"body": 1.0, "corner": 1.8, "tiers": [[1.0, 0.0]]},
	# Offices: glass between upright piers.
	"piers": {"body": 0.3, "corner": 0.5, "tiers": [[1.0, 0.0]]},
	# The old kind: steps in twice, fins up the middle, a lantern on top.
	"stepped": {"body": 0.2, "corner": 1.0, "tiers": [[0.6, 0.0], [0.84, 0.9], [1.0, 1.9]]},
}

const WHITE := Color("f6f3ea")
const GLASS := Color("4f7288")
const LIT := [Color("ffcf8a"), Color("ffdba6"), Color("e8a860"), Color("bcd4ff")]
const DARK_ROOM := Color("0a0a12")

var kit: RefCounted
var size: Vector3
var wall: Color
var lit: Array
var own: RandomNumberGenerator
var look: Dictionary


func build(p_kit: RefCounted, p_size: Vector3, p_wall: Color, p_lit: Array) -> void:
	kit = p_kit
	size = p_size
	wall = p_wall
	lit = p_lit
	own = kit.own_dice("tower")
	var kinds: Array = kit.style.get("towers", ["piers"])
	var kind := String(kinds[own.randi() % kinds.size()])
	look = LOOKS[kind]
	var foot := 0.0
	for tier: Array in look["tiers"]:
		var top: float = roundf(size.y * float(tier[0]) / FLOOR) * FLOOR if tier != look["tiers"][-1] else size.y
		_tier(kind, float(look["body"]) + float(tier[1]), foot, top)
		foot = top
	_crown(kind, float(look["body"]) + float(look["tiers"][-1][1]))


func _put(shape: Array, y: float, color: Color, kind := "paint", layer := MAIN, glow := Color.BLACK) -> void:
	kit.put(shape, Transform3D(Basis(), Vector3(0, y, 0)), color, kind, layer, glow)


func _box(box_size: Vector3, pos: Vector3, color: Color, kind := "paint", layer := MAIN, glow := Color.BLACK) -> void:
	kit.put(kit.unit("box"), Transform3D(Basis.from_scale(box_size), pos), color, kind, layer, glow)


func _tier(kind: String, inset: float, y0: float, y1: float) -> void:
	var w := size.x - inset * 2.0
	var d := size.z - inset * 2.0
	var corner: float = look["corner"]
	var body := CityShapes.extrude(CityShapes.plan(w, d, [corner, corner, corner, corner], 3), y0, y1)
	var glassy := kind == "balconies"
	_put(body, 0.0, GLASS if glassy else wall, "window" if glassy else "paint", MAIN, DARK_ROOM)
	var middle := Vector3(0, (y0 + y1) * 0.5, 0)
	for layer: int in [SHADE, FAR]:
		_box(Vector3(w, y1 - y0, d), middle, GLASS.lerp(wall, 0.4) if glassy else wall, "paint", layer)
	# (Its corners are round and the box that hides things is not: well inside them.)
	kit.occluder(Vector3(w - corner * 0.6, y1 - y0, d - corner * 0.6), middle)
	match kind:
		"balconies":
			_balconies(w, d, y0, y1)
		"piers":
			_windows(w, d, y0, y1, 4, 0.84)
			_piers(w, d, y0, y1, 4)
		"stepped":
			_windows(w, d, y0, y1, 3 if w > 6.5 else 2, 0.55)
			var ledge := CityShapes.extrude(CityShapes.plan(w + 0.36, d + 0.36, [corner, corner, corner, corner], 3), 0.0, 0.35, true, true)
			_put(ledge, y1 - 0.1, WHITE)


func _lit_at(y: float) -> bool:
	var f := int(y / FLOOR) - 1
	return f >= 0 and f < lit.size() and lit[f]


func _glow(is_lit: bool) -> Color:
	return LIT[own.randi() % LIT.size()] if own.randf() < (0.7 if is_lit else 0.12) else DARK_ROOM


func _balconies(w: float, d: float, y0: float, y1: float) -> void:
	var corner: float = look["corner"] + 0.6
	var ring := CityShapes.plan(size.x, size.z, [corner, corner, corner, corner], 3)
	var slab := CityShapes.extrude(ring, 0.0, 0.26, true, true)
	var apron := CityShapes.extrude(CityShapes.plan(size.x - 0.06, size.z - 0.06, [corner, corner, corner, corner], 3), 0.26, 0.9, false)
	var y := y0 + FLOOR
	while y < y1 - 1.0:
		_put(slab, y, WHITE)
		_put(apron, y, wall)
		_box(Vector3(size.x, 0.9, size.z), Vector3(0, y + 0.45, 0), wall, "paint", FAR)
		var is_lit := _lit_at(y)
		for side in 4:
			var glow := _glow(is_lit)
			if glow != DARK_ROOM:
				var long := (w if side % 2 == 0 else d) - 2.0 * float(look["corner"])
				_pane(side, (d if side % 2 == 0 else w) * 0.5 + 0.06, own.randf_range(-0.2, 0.2) * long, long * 0.5, y + 0.9, y + 2.9, glow)
		y += FLOOR
	# Two walls run up the whole height and divide the balconies.
	var x := own.randf_range(-0.2, 0.2) * w
	_box(Vector3(w * 0.22, y1 - y0 + 0.6, size.z + 0.3), Vector3(x, (y0 + y1) * 0.5 + 0.3, 0), wall)


## One pane of a side (0 and 2 look along z, 1 and 3 along x), `at` along it.
func _pane(side: int, out: float, at: float, wide: float, y0: float, y1: float, glow: Color, layer := MAIN) -> void:
	var turn := Transform3D(Basis(Vector3.UP, side * PI * 0.5), Vector3.ZERO)
	kit.put(kit.unit("pane"), turn * Transform3D(Basis.from_scale(Vector3(wide, y1 - y0, 1)), Vector3(at, (y0 + y1) * 0.5, -out)), GLASS, "window", layer, glow)


func _windows(w: float, d: float, y0: float, y1: float, across: int, share: float) -> void:
	var y := maxf(y0, FLOOR)
	while y < y1 - 1.6:
		var is_lit := _lit_at(y)
		for side in 4:
			var long := (w if side % 2 == 0 else d) - float(look["corner"]) * 1.4
			for k in across:
				_pane(side, (d if side % 2 == 0 else w) * 0.5 + 0.08, long * ((k + 0.5) / across - 0.5), long / across * share, y + 0.55, y + 2.35, _glow(is_lit))
			_pane(side, (d if side % 2 == 0 else w) * 0.5 + 0.08, 0.0, long * share, y + 0.6, y + 2.2, _glow(is_lit) * 0.6, FAR)
		y += FLOOR


func _piers(w: float, d: float, y0: float, y1: float, across: int) -> void:
	var pale := wall.lerp(Color.WHITE, 0.35)
	for side in 4:
		var turn := Transform3D(Basis(Vector3.UP, side * PI * 0.5), Vector3.ZERO)
		var long := (w if side % 2 == 0 else d) - float(look["corner"]) * 1.4
		for k in across + 1:
			kit.put(kit.unit("box"), turn * Transform3D(Basis.from_scale(Vector3(0.28, y1 - y0 + 0.8, 0.36)), Vector3(long * (float(k) / across - 0.5), (y0 + y1) * 0.5 + 0.4, -(d if side % 2 == 0 else w) * 0.5 - 0.1)), pale)


func _crown(kind: String, inset: float) -> void:
	var w := size.x - inset * 2.0
	var d := size.z - inset * 2.0
	var top := size.y
	var corner: float = look["corner"]
	var accent: Color = kit.color_of(kit.pick_own(own, "trim_colors", ["wall_white"]))
	match kind:
		"stepped":
			_put(CityShapes.extrude(CityShapes.circle(w * 0.5, 12), 0.0, 2.2), top, WHITE)
			_put(CityShapes.extrude(CityShapes.circle(w * 0.58, 12), 0.0, 0.3, true, true), top + 2.2, accent)
			for side in 4:
				# A fin up the middle of each face, over the top.
				var turn := Transform3D(Basis(Vector3.UP, side * PI * 0.5), Vector3.ZERO)
				var out := (size.z if side % 2 == 0 else size.x) * 0.5 - float(look["body"])
				kit.put(kit.unit("box"), turn * Transform3D(Basis.from_scale(Vector3(0.5, size.y * 0.6 + 1.6, 0.5)), Vector3(0, (size.y * 0.6 + 1.6) * 0.5, -out - 0.1)), accent)
			kit.segment(Vector3(0, top + 2.4, 0), Vector3(0, top + 6.5, 0), 0.12, WHITE, "plastic")
		"balconies":
			var roof := CityShapes.extrude(CityShapes.plan(size.x, size.z, [corner, corner, corner, corner], 3), 0.0, 0.4, true, true)
			_put(roof, top, WHITE)
			_put(CityShapes.extrude(CityShapes.plan(w * 0.55, d * 0.5, [1.0, 1.0, 1.0, 1.0], 3), 0.4, 2.8), top, wall)
			_put(CityShapes.extrude(CityShapes.plan(w * 0.7, d * 0.62, [1.3, 1.3, 1.3, 1.3], 3), 2.8, 3.05, true, true), top, WHITE)
		_:
			_put(CityShapes.extrude(CityShapes.plan(w - 1.0, d - 1.0, [corner, corner, corner, corner], 3), 0.0, 0.05), top, Color("b9b4a8"))
			_box(Vector3(w * 0.45, 2.2, d * 0.4), Vector3(w * 0.12, top + 1.1, d * 0.1), wall.lerp(Color.WHITE, 0.3))
			_box(Vector3(1.6, 1.0, 1.2), Vector3(-w * 0.28, top + 0.5, -d * 0.2), Color("bfc3c4"), "plastic")
	if size.y > 24.0:
		var lamp_y := top + (6.6 if kind == "stepped" else 3.4)
		kit.put(kit.unit("ball"), Transform3D(Basis.from_scale(Vector3.ONE * 0.45), Vector3(0, lamp_y, 0)), Color("ff4a3a"), "light", MAIN, Color("ff2a1a"))
