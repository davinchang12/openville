extends RefCounted
## What a shophouse looks like: its walls, windows, shop front, canopy, sign and roof, in one
## of a few LOOKS. StreetKit.ruko() says what it is (how wide, how many floors, what the
## city's dice said) and keeps everything solid; here nothing is but what you see.
##
## Which look, and every choice the dice did not make, goes by where the building stands.

const CityShapes := preload("res://core/city_shapes.gd")
const Facade := preload("res://core/facade.gd")
const MAIN := 0
const FINE := 1
const FAR := 2
const SHADE := 3

const FLOOR := 3.5
const DEPTH := 12.0
## How far the walls stand out before the glass, upstairs and at the shop front.
const SKIN := 0.26
const FRONT_SKIN := 0.32
## How far before the body the glass is: less than this and the two flicker from afar.
const PANE := 0.1
## The top of the shop front, where the floors above begin.
const FRONT_TOP := 3.45
const SIGN_Y := 3.9
const SIGN_TALL := 0.6

## windows: across a front (one more when it is wide). window: [width, height]; 0 wide: as
## wide as the front lets it. sill: above the floor. rise: how far its top is arched.
## panes: [across, up]. corner: how round, where the building stands on one.
const LOOKS := {
	# By the sea: rounded, banded, shaded by eyebrows, a stepped top.
	"deco": {"windows": 2, "window": [1.8, 1.4], "sill": 1.0, "rise": 0.0, "panes": [3, 2], "corner": 2.4,
		"front": "wide", "canopy": "slab", "top": "stepped", "eyebrows": true, "bands": true},
	# Arches, louvred shutters and a tiled eave.
	"arcade": {"windows": 3, "window": [0.95, 1.9], "sill": 0.8, "rise": 0.47, "panes": [2, 3], "corner": 1.0,
		"front": "arches", "canopy": "none", "top": "tiles", "shutters": true},
	# A brick store: tall windows between piers under a heavy cornice.
	"loft": {"windows": 2, "window": [1.75, 1.95], "sill": 0.95, "rise": 0.2, "panes": [3, 3], "corner": 1.2,
		"front": "middle", "canopy": "awning", "top": "cornice", "piers": true},
	# One long window to a floor, long balconies, a terrace on the roof.
	"modern": {"windows": 1, "window": [0.0, 2.0], "sill": 0.55, "rise": 0.0, "panes": [5, 1], "corner": 2.6,
		"front": "wide", "canopy": "slab", "top": "rail"},
	# A ruko: grilles and a concrete hood over every window, a sign as wide as the shop.
	"ruko": {"windows": 2, "window": [1.4, 1.5], "sill": 1.0, "rise": 0.0, "panes": [2, 1], "corner": 0.6,
		"front": "wide", "canopy": "awning", "top": "plain", "grilles": true, "hoods": true},
}

const WHITE := Color("f6f3ea")
const FRAME := Color("f0efe9")
const IRON := Color("2f3136")
const GLASS := Color("4f7288")
const TILE := Color("b9623f")
## What a window shows at night, most of them warm. (Materials.set_night lights them 1.6
## times over: brighter than this and every one burns out to the same cream.)
const LIT := [Color("cca56e"), Color("c2965a"), Color("b37f45"), Color("d0b283"), Color("8f9fbe")]
const DARK_ROOM := Color("0a0a12")
const FRUIT := [Color("e2813a"), Color("d8b23c"), Color("7fa648"), Color("c4473c"), Color("b9c46a")]
const GOODS := [Color("d8695b"), Color("e9b45f"), Color("f1e3c6"), Color("6fa8a0"), Color("4f7ca3"), Color("8b5d7c"), Color("a9b97a"), Color("c98f6b")]
## What stands in a shop's windows, and what in those of a shop with a room of its own (its
## file in content/base/rooms). Whatever is not named has plants.
enum { WORN, SHELVES, PLANTS, LAMPS }
const SHOWN := {
	"base.clothes_beach": WORN, "base.clothes_cheap": WORN, "base.clothes_second": WORN, "base.clothes_smart": WORN, "base.gym": WORN,
	"base.pharmacy": SHELVES, "base.supermarket": SHELVES, "base.books": SHELVES, "base.records": SHELVES, "base.shoes": SHELVES, "base.eyewear": SHELVES,
	"base.coffee": LAMPS, "base.bar": LAMPS, "base.pool_bar": LAMPS, "base.diner": LAMPS, "base.canteen": LAMPS,
}

var kit: RefCounted
var dice: Dictionary
var look: Dictionary
var own: RandomNumberGenerator

var width := 0.0
var half := 0.0
var floors := 1
var h := 0.0
var wall: Color
var trim: Color
var accent: Color
## Which side stands on a street corner: -1 left, 1 right, 0 neither.
var corner := 0
## Which end of the front has a sign standing out of it (see _fin()): -1, 1 or 0.
var fin := 0
var is_home := false
var interior := false
var shown := PLANTS  # behind the glass beside the door of one you can walk into
var upper: Facade
var ground: Facade
# The windows of the floors above, as they are laid out, and the holes they are in the wall.
var _bays := []
var _openings := []


func build(p_kit: RefCounted, p_width: float, p_floors: int, shop_name: String, p_corner: int, p_interior: bool, home_plate: String, p_dice: Dictionary) -> void:
	kit = p_kit
	width = p_width
	half = width * 0.5
	floors = p_floors
	h = floors * FLOOR + 0.5
	corner = p_corner
	interior = p_interior
	is_home = not home_plate.is_empty()
	dice = p_dice
	own = kit.own_dice("shophouse")
	look = LOOKS[choose(kit.style.get("facades", ["ruko"]))]
	wall = dice["wall"]
	trim = kit.color_of(choose(kit.style.get("trim_colors", ["wall_white"])))
	if trim.is_equal_approx(wall) or absf(trim.get_luminance() - wall.get_luminance()) < 0.06:
		trim = wall.darkened(0.2)
	accent = kit.color_of(dice["awning"]) if dice["awning"] != "stripe" else kit.color_of("red")

	var round_up: float = look["corner"] if corner != 0 else 0.0
	upper = _face(round_up)
	ground = _face(minf(round_up, 0.7))
	if look.get("bands", false) and floors >= 3 and not is_home and own.randf() < 0.6:
		fin = -1 if own.randf() < 0.5 else 1
	kit.in_turn(_mass.bind(round_up, minf(round_up, 0.7)))
	kit.in_turn(_lay_out)
	for f in range(1, floors):
		kit.in_turn(_floor.bind(f))
	kit.in_turn(_walls_above)
	kit.in_turn(_top)
	kit.in_turn(_roof.bind(round_up))
	if is_home:
		kit.in_turn(_home_front.bind(home_plate))
	else:
		kit.in_turn(_shop_front)
		kit.in_turn(_canopy)
		kit.in_turn(_sign.bind(shop_name))


func choose(options: Array) -> Variant:
	return options[own.randi() % options.size()]


## The front, and on a corner the street side with it, as one face.
func _face(r: float) -> Facade:
	var length := width + DEPTH - r * 2.0 + r * PI * 0.5
	if corner > 0:
		return Facade.new(kit, kit.at(Vector3(-half, 0, 0)), length, width - r, r)
	if corner < 0:
		return Facade.new(kit, kit.at(Vector3(-half, 0, DEPTH), 90.0), length, DEPTH - r, r)
	return Facade.new(kit, kit.at(Vector3(-half, 0, 0)), width)


## Where the front's own x (from its left end) is along a face.
func _front(face: Facade, x: float) -> float:
	return face.length - width + x if corner < 0 else x


## The flat part of the front, and of the street side: [x0, x1] along a face.
func _front_span(face: Facade) -> Vector2:
	if corner < 0:
		return Vector2(face.from + face.arc(), face.length)
	return Vector2(0.0, width - face.radius)


func _side_span(face: Facade) -> Vector2:
	return Vector2(0.0, face.from) if corner < 0 else Vector2(face.from + face.arc(), face.length)


# --- The body ------------------------------------------------------------------------------

func _mass(round_up: float, round_down: float) -> void:
	var bottom: float = kit.SHOP_ROOM_HEIGHT if interior or is_home else FLOOR
	var middle: Transform3D = kit.at(Vector3(0, 0, DEPTH * 0.5))
	var make := func(r: float, y0: float, y1: float) -> Array:
		var radii := [r if corner < 0 else 0.0, r if corner > 0 else 0.0, 0.0, 0.0]
		return CityShapes.keep(["mass", width, radii, y0, y1], func() -> Array:
			return CityShapes.extrude(CityShapes.plan(width, DEPTH, radii, Facade.BEND_STEPS), y0, y1, true, y0 > 0.0))
	var above: Array = make.call(round_up, bottom, h)
	kit.put(above, middle, wall)
	kit.put(above, middle, wall, "paint", SHADE)
	if bottom == FLOOR:
		var below: Array = make.call(round_down, 0.0, FLOOR)
		kit.put(below, middle, wall)
		kit.put(below, middle, wall, "paint", SHADE)
	var whole := Transform3D(Basis.from_scale(Vector3(width, h + 0.4, DEPTH)), Vector3(0, (h + 0.4) * 0.5, DEPTH * 0.5))
	kit.put(kit.unit("box"), whole, wall, "paint", FAR)
	# The back looks into the block: plain windows.
	var back: Facade = Facade.new(kit, kit.at(Vector3(half, 0, DEPTH), 180.0), width)
	for f in range(1, floors):
		for k in 2:
			var x := width * (k + 0.5) / 2.0
			var y := f * FLOOR + 1.0
			back.pane(x - 0.62, x + 0.62, y - 0.07, y + 1.47, -0.06, FRAME)
			back.pane(x - 0.55, x + 0.55, y, y + 1.4, -0.12, GLASS, "window", MAIN, _glow(0.3))


func _glow(chance: float) -> Color:
	return choose(LIT) if own.randf() < chance else DARK_ROOM


# --- The floors above the shop --------------------------------------------------------------

func _lay_out() -> void:
	var size := Vector2(look["window"][0], look["window"][1])
	var span := _front_span(upper)
	# Each window: its middle along the face, how wide, and whether the dice lit it.
	var count := int(look["windows"]) + (1 if width >= 6.5 and int(look["windows"]) > 1 else 0)
	if corner != 0:
		count = clampi(int((span.y - span.x) / (size.x + 0.5)), 1, count)
	for k in count:
		var wide := minf(size.x if size.x > 0.0 else 99.0, (span.y - span.x) / count - 0.6)
		_bays.append([span.x + (span.y - span.x) * (k + 0.5) / count, wide, -1])
	if corner != 0:
		if upper.radius > 1.5:
			_bays.append([upper.from + upper.arc() * 0.5, upper.arc() * 0.78, 1])
		var side := _side_span(upper)
		for k in 3:
			var wide := minf(size.x if size.x > 0.0 else 2.4, (side.y - side.x) / 3.0 - 0.7)
			_bays.append([side.x + (side.y - side.x) * (k + 0.5) / 3.0, wide, k])


func _floor(f: int) -> void:
	var y: float = f * FLOOR + float(look["sill"])
	for bay: Array in _bays:
		var hole := {"x0": bay[0] - bay[1] * 0.5, "x1": bay[0] + bay[1] * 0.5, "y0": y, "y1": y + float(look["window"][1]), "rise": minf(float(look["rise"]), bay[1] * 0.5)}
		_openings.append(hole)
		var storey: Dictionary = dice["storeys"][f - 1]
		var lit: bool = storey["lit"] if bay[2] < 0 else dice["side_lit"][(f - 1) * 3 + mini(bay[2], 2)]
		_window(hole, _glow(0.8 if lit else 0.12))
	_storey(f, _bays)


func _walls_above() -> void:
	var bottom: float = FRONT_TOP if not is_home else float(kit.SHOP_ROOM_HEIGHT)
	upper.wall(0.0, upper.length, bottom, h, _openings, -SKIN, SKIN, wall, wall.darkened(0.28))
	for x: float in [0.0, upper.length - 0.03]:
		upper.box(x, x + 0.03, bottom, h, -SKIN, 0.0, wall)
	if look.get("piers", false):
		for x: float in [0.0, upper.length - 0.4]:
			upper.box(x, x + 0.4, bottom, h - 0.3, -SKIN - 0.1, -SKIN, wall.darkened(0.08))
	# The course the floors stand on.
	upper.moulding(_course(FRONT_TOP - 0.05, 0.16, SKIN + 0.12), 0.0, upper.length, trim)


## A plain band `tall` high standing `out` from the building's line at height y.
static func _course(y: float, tall: float, out: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(0, y), Vector2(-out + 0.04, y), Vector2(-out, y + 0.05), Vector2(-out, y + tall), Vector2(0, y + tall)])


func _window(hole: Dictionary, glow: Color) -> void:
	var x0: float = hole["x0"]
	var x1: float = hole["x1"]
	var y0: float = hole["y0"]
	var y1: float = hole["y1"]
	upper.pane(x0, x1, y0, y1, -PANE, GLASS, "window", MAIN, glow)
	if x1 <= upper.from:
		upper.pane(x0, x1, y0, y1, -0.25, GLASS, "window", FAR, glow)
	var frame := FRAME if wall.get_luminance() < 0.75 else trim
	upper.moulding(PackedVector2Array([Vector2(0, y0 - 0.12), Vector2(-SKIN - 0.1, y0 - 0.12), Vector2(-SKIN - 0.1, y0), Vector2(0, y0)]), x0 - 0.1, x1 + 0.1, trim)
	# Frame and glazing bars, before the glass and behind the wall's face.
	var panes: Array = look["panes"]
	for k in range(1, int(panes[0])):
		var x := lerpf(x0, x1, float(k) / int(panes[0]))
		upper.bar("stud", x - 0.025, x + 0.025, y0, y1, -PANE - 0.05, -PANE, frame)
	for k in range(1, int(panes[1])):
		var y := lerpf(y0, y1, float(k) / int(panes[1]))
		upper.bar("rail", x0, x1, y - 0.025, y + 0.025, -PANE - 0.045, -PANE, frame)
	for x: float in [x0, x1 - 0.06]:
		upper.bar("stud", x, x + 0.06, y0, y1, -PANE - 0.08, -PANE, frame)
	if look.get("eyebrows", false):
		upper.moulding(PackedVector2Array([Vector2(0, y1 + 0.16), Vector2(-SKIN - 0.42, y1 + 0.18), Vector2(-SKIN - 0.48, y1 + 0.23), Vector2(-SKIN - 0.42, y1 + 0.28), Vector2(0, y1 + 0.32)]),
			x0 - 0.18, x1 + 0.18, trim)
	if look.get("hoods", false):
		upper.box(x0 - 0.15, x1 + 0.15, y1 + 0.12, y1 + 0.2, -SKIN - 0.45, -SKIN, trim)
	if look.get("shutters", false) and x1 <= upper.from + 0.01:
		var shutter := accent.lerp(Color.WHITE, 0.15)
		for side: float in [-1.0, 1.0]:
			var x := x0 - 0.24 if side < 0.0 else x1 + 0.24
			upper.box(x - 0.2, x + 0.2, y0, y1 - 0.25, -SKIN - 0.05, -SKIN, shutter)
			for k in 5:
				var y := lerpf(y0, y1 - 0.25, (k + 0.5) / 5.0)
				upper.pane(x - 0.15, x + 0.15, y - 0.06, y + 0.03, -SKIN - 0.075, shutter.darkened(0.3), "paint", FINE)
	if look.get("grilles", false):
		for k in 5:
			var x := lerpf(x0, x1, (k + 0.5) / 5.0)
			upper.bar("stud", x - 0.012, x + 0.012, y0, y1, -SKIN + 0.02, -SKIN + 0.045, IRON)


## What a floor has besides windows: a balcony where the dice gave it one (over the sign,
## boxes of flowers under the windows instead), an air conditioner, the painted bands.
func _storey(f: int, bays: Array) -> void:
	var storey: Dictionary = dice["storeys"][f - 1]
	var y0 := f * FLOOR
	var span := _front_span(upper)
	if look.get("bands", false):
		for k in 3:
			var y := y0 + 2.98 + k * 0.13
			upper.pane(0.0, upper.length, y, y + 0.055, -SKIN - 0.04, accent if k != 1 else trim)
	if storey["balcony"]:
		if f == 1:
			for bay: Array in bays:
				if bay[2] < 0:
					_flowers(bay[0], minf(bay[1], 1.6), y0 + float(look["sill"]) - 0.16)
		else:
			var room := 0.35 if fin == 0 else 0.7
			_balcony(y0 + 0.02, (span.x + span.y) * 0.5 - fin * room * 0.3, span.y - span.x - room, storey)
	if storey["ac"] != 0.0:
		var x := span.x + 0.5 if storey["ac"] < 0.0 else span.y - 0.5
		var y := y0 + 0.32
		if f == 1 and String(look["canopy"]) != "none" and not look.get("bands", false):
			y = y0 + float(look["sill"]) + float(look["window"][1]) + (0.24 if look.get("hoods", false) else 0.1)  # clear of the sign
		upper.box(x - 0.38, x + 0.38, y, y + 0.55, -SKIN - 0.32, -SKIN, Color("e4e4e0"), "plastic", FINE)
		kit.put(kit.unit("disc"), upper.at(x + 0.1, y + 0.28, -SKIN - 0.33) * Transform3D(Basis.from_scale(Vector3(0.42, 0.42, 1)), Vector3.ZERO), Color("4a4d52"), "plastic", FINE)


func _flowers(x: float, wide: float, y: float) -> void:
	upper.box(x - wide * 0.5, x + wide * 0.5, y - 0.12, y + 0.1, -SKIN - 0.34, -SKIN - 0.08, Color("a5603f"), "paint", FINE)
	var blooms := [Color("e0567a"), Color("f2b23c"), Color("f4f0e6"), Color("c84fa0")]
	var bloom: Color = choose(blooms)
	var count := int(wide / 0.38)
	for k in count:
		var at_x := x + wide * ((k + 0.5) / count - 0.5)
		var s := own.randf_range(0.36, 0.48)
		kit.put(kit.unit("bead"), upper.at(at_x, y + 0.16, -SKIN - 0.22) * Transform3D(Basis.from_scale(Vector3(s, s * 0.8, s)), Vector3.ZERO),
			Color("4c8a3d") if k % 2 == 0 else bloom, "foliage", FINE)


func _balcony(y: float, x: float, wide: float, storey: Dictionary) -> void:
	var out := 0.98
	var r := 0.12 if look.get("grilles", false) else 0.6
	var place := upper.at(x, y, -SKIN + 0.05)
	var line := CityShapes.keep(["line", wide, out, r], func() -> Array: return [CityShapes.balcony_line(wide, out, r)])[0] as PackedVector2Array
	kit.put(CityShapes.keep(["slab", wide, out, r], func() -> Array:
		return CityShapes.extrude(CityShapes.plan(wide, out, [r, r, 0.0, 0.0]), 0.0, 0.16, true, true)), place * Transform3D(Basis(), Vector3(0, 0, -out * 0.5)), trim)
	kit.put(kit.unit("box"), place * Transform3D(Basis.from_scale(Vector3(wide, 0.16, out)), Vector3(0, 0.08, -out * 0.5)), trim, "paint", SHADE)
	if look.get("bands", false):
		# A solid front with two rails over it, like a ship's.
		kit.put(CityShapes.keep(["apron", wide, out, r], func() -> Array: return _apron(line, 0.16, 0.66)), place, wall.lerp(Color.WHITE, 0.25))
		for y_rail: float in [0.82, 1.02]:
			kit.put(CityShapes.keep(["rail", wide, out, r, y_rail], func() -> Array: return CityShapes.tube(CityShapes.at_height(line, y_rail), PackedFloat32Array([0.025]))), place, WHITE, "plastic")
	else:
		kit.put(CityShapes.keep(["rail", wide, out, r, 1.02], func() -> Array: return CityShapes.tube(CityShapes.at_height(line, 1.02), PackedFloat32Array([0.03]))), place, IRON, "plastic")
		kit.put(CityShapes.keep(["bars", wide, out, r], func() -> Array: return CityShapes.bars(line, 0.2, 0.16, 1.02)), place, IRON, "plastic", FINE)
	if storey["laundry"].is_empty():
		for side: float in [-1.0, 1.0]:
			var pot := place * Transform3D(Basis(), Vector3(side * (wide * 0.5 - 0.55), 0.16, -0.5))
			kit.put(kit.unit("pot"), pot * Transform3D(Basis.from_scale(Vector3(0.36, 0.34, 0.36)), Vector3(0, 0.17, 0)), Color("a5603f"), "paint", FINE)
			kit.put(kit.unit("bead"), pot * Transform3D(Basis.from_scale(Vector3(0.62, 0.7, 0.62)), Vector3(0, 0.6, 0)), Color("4c8a3d"), "foliage", FINE)
	for k in storey["laundry"].size():
		var piece: Array = storey["laundry"][k]
		kit.put(kit.unit("box"), place * Transform3D(Basis.from_scale(Vector3(piece[0], piece[1], 0.02)), Vector3(-wide * 0.5 + 0.55 + k * 0.85, 1.0 - piece[1] * 0.5, -out - 0.03)), piece[2], "cloth", FINE)


static func _apron(line: PackedVector2Array, y0: float, y1: float) -> Array:
	var sheet := CityShapes.Sheet.new()
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		if a.distance_squared_to(b) < 1e-6:
			continue
		var along := (b - a).normalized()
		var n := Vector3(along.y, 0, -along.x)
		for side: float in [1.0, -1.0]:  # (seen from the street and from the window)
			sheet.quad([Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y)], [n * side, n * side, n * side, n * side])
	return sheet.shape()


# --- The top --------------------------------------------------------------------------------

func _top() -> void:
	var full := upper.length
	match String(look["top"]):
		"stepped":
			upper.box(0.0, full, h, h + 0.55, -SKIN, 0.1, wall)
			upper.moulding(_course(h + 0.55, 0.12, SKIN + 0.1), 0.0, full, trim)
			# It steps up in the middle of a front, and at the corner of a corner house.
			var middle := width * 0.5 if corner == 0 else upper.from + upper.arc() * 0.5
			for step: Array in [[2.5, 0.62], [1.5, 1.05]]:
				upper.box(middle - step[0] * 0.5, middle + step[0] * 0.5, h, h + 0.55 + step[1], -SKIN - 0.06, 0.06, wall)
				upper.moulding(_course(h + 0.55 + step[1], 0.1, SKIN + 0.14), middle - step[0] * 0.5 - 0.05, middle + step[0] * 0.5 + 0.05, trim)
			for k in 3:
				var x := middle + (k - 1) * 0.36
				upper.box(x - 0.07, x + 0.07, h - 0.35, h + 1.45, -SKIN - 0.16, -SKIN - 0.06, accent)
		"tiles":
			upper.moulding(PackedVector2Array([Vector2(0, h - 0.12), Vector2(-SKIN - 0.62, h - 0.02), Vector2(-SKIN - 0.68, h + 0.1), Vector2(0.35, h + 0.72), Vector2(0.35, h)]), -0.02, full + 0.02, TILE)
			for k in int(full / 0.5):
				var x := (k + 0.5) * 0.5
				upper.box(x - 0.06, x + 0.06, h - 0.24, h - 0.06, -SKIN - 0.45, -SKIN, trim, "paint", FINE)
		"cornice":
			upper.box(0.0, full, h, h + 0.35, -SKIN, 0.1, wall)
			upper.moulding(PackedVector2Array([Vector2(0, h - 0.3), Vector2(-SKIN - 0.06, h - 0.3), Vector2(-SKIN - 0.12, h - 0.1), Vector2(-SKIN - 0.4, h + 0.08), Vector2(-SKIN - 0.42, h + 0.26), Vector2(0, h + 0.34)]), -0.02, full + 0.02, trim)
			for k in int(full / 0.42):
				var x := (k + 0.5) * full / int(full / 0.42)
				upper.box(x - 0.09, x + 0.09, h - 0.28, h - 0.06, -SKIN - 0.22, -SKIN - 0.06, trim, "paint", FINE)
		"rail":
			upper.moulding(_course(h - 0.12, 0.3, SKIN + 0.16), 0.0, full, trim)
			for y: float in [0.5, 0.85]:
				upper.box(0.05, full - 0.05, h + y, h + y + 0.04, -SKIN + 0.02, -SKIN + 0.06, WHITE, "plastic")
			for k in int(full / 1.1) + 1:
				var x := 0.08 + k * (full - 0.2) / int(full / 1.1)
				upper.box(x, x + 0.04, h + 0.15, h + 0.85, -SKIN + 0.02, -SKIN + 0.06, WHITE, "plastic", FINE)
		_:
			upper.box(0.0, full, h, h + 0.6, -SKIN, 0.05, wall)
			upper.moulding(_course(h + 0.6, 0.14, SKIN + 0.1), 0.0, full, trim)
			upper.pane(0.0, full, h + 0.12, h + 0.4, -SKIN - 0.04, accent)


func _roof(round_up: float) -> void:
	var place := func(size: Vector3, pos: Vector3, color: Color, kind := "paint", layer := MAIN) -> void:
		kit.put(kit.unit("box"), Transform3D(Basis.from_scale(size), pos), color, kind, layer)
	var inset := 0.1 + round_up * 0.3
	var roof := Color("cbc4b6")
	place.call(Vector3(width - inset, 0.04, DEPTH - inset), Vector3(-corner * inset * 0.5, h + 0.02, DEPTH * 0.5 + inset * 0.5), roof)
	place.call(Vector3(width, 0.04, DEPTH), Vector3(0, h + 0.42, DEPTH * 0.5), roof, "paint", FAR)
	# A low edge along the neighbours and the back.
	for x: float in [-half + 0.08, half - 0.08]:
		if signf(x) != corner:
			place.call(Vector3(0.16, 0.3, DEPTH), Vector3(x, h + 0.15, DEPTH * 0.5), wall)
	place.call(Vector3(width, 0.3, 0.16), Vector3(0, h + 0.15, DEPTH - 0.08), wall)
	# The stairs up, the machines, and on some a place to sit.
	var stairs := Vector3(half * 0.4 * (1.0 if own.randf() < 0.5 else -1.0), h, DEPTH - 1.6)
	place.call(Vector3(2.0, 2.1, 2.4), stairs + Vector3(0, 1.05, 0), wall.lerp(roof, 0.55))
	place.call(Vector3(2.3, 0.14, 2.75), stairs + Vector3(0, 2.17, 0), trim)
	place.call(Vector3(0.85, 1.8, 0.04), stairs + Vector3(-0.35, 0.95, -1.21), accent, "paint", FINE)
	for k in own.randi_range(0, 2):
		var at := Vector3(own.randf_range(-half + 0.9, half - 0.9), h, own.randf_range(6.0, 8.6))
		place.call(Vector3(1.1, 0.75, 0.9), at + Vector3(0, 0.42, 0), Color("bfc3c4"), "plastic")
		kit.put(kit.unit("drum"), Transform3D(Basis.from_scale(Vector3(0.7, 0.08, 0.7)), at + Vector3(0, 0.83, 0)), Color("55585c"), "plastic", FINE)
	if String(look["top"]) in ["rail", "stepped"] and own.randf() < 0.6:
		_terrace()
	if dice["tank"] != "":
		var at := Vector3(half * 0.4, h, 4.0)
		place.call(Vector3(1.1, 0.5, 1.1), at + Vector3(0, 0.25, 0), Color("6b6f75"), "plastic")
		kit.put(kit.unit("drum"), Transform3D(Basis.from_scale(Vector3(1.05, 1.2, 1.05)), at + Vector3(0, 1.1, 0)), kit.color_of(dice["tank"]), "plastic")
		kit.put(kit.unit("ball"), Transform3D(Basis.from_scale(Vector3(1.05, 0.4, 1.05)), at + Vector3(0, 1.7, 0)), kit.color_of(dice["tank"]), "plastic")
	if dice["antenna"]:
		var foot := Vector3(-half * 0.5, h, 3.0)
		kit.segment(foot, foot + Vector3(0, 2.4, 0), 0.04, Color("8a8f96"), "metal", FINE)
		for k in 3:
			var y := 1.7 + k * 0.28
			kit.segment(foot + Vector3(-0.6 + k * 0.12, y, 0), foot + Vector3(0.6 - k * 0.12, y, 0), 0.025, Color("8a8f96"), "metal", FINE)


## A deck with a pergola or a parasol, a table and something green.
func _terrace() -> void:
	var put := func(what: String, size: Vector3, pos: Vector3, color: Color, kind := "paint", layer := MAIN) -> void:
		kit.put(kit.unit(what), Transform3D(Basis.from_scale(size), pos + Vector3(0, h, 0)), color, kind, layer)
	put.call("box", Vector3(width - 1.2, 0.08, 3.4), Vector3(0, 0.08, 2.6), Color("a87b52"))
	if own.randf() < 0.5:
		for x: float in [-1.0, 1.0]:
			for z: float in [1.2, 3.9]:
				put.call("box", Vector3(0.12, 2.3, 0.12), Vector3(x * (half - 1.1), 1.15, z), WHITE)
		for k in 6:
			put.call("box", Vector3(width - 1.8, 0.1, 0.1), Vector3(0, 2.35, 1.2 + k * 0.54), WHITE)
	else:
		var shade: Color = accent
		put.call("rod", Vector3(0.06, 2.3, 0.06), Vector3(0.4, 1.15, 2.4), WHITE, "plastic", FINE)
		put.call("cone", Vector3(2.7, 0.55, 2.7), Vector3(0.4, 2.35, 2.4), shade)
	put.call("drum", Vector3(0.9, 0.06, 0.9), Vector3(0.4, 0.78, 2.4), WHITE, "plastic", FINE)
	for x: float in [-half + 0.9, half - 0.9]:
		put.call("pot", Vector3(0.6, 0.5, 0.6), Vector3(x, 0.35, 1.0), WHITE, "paint", FINE)
		put.call("bush", Vector3(0.95, 1.1, 0.95), Vector3(x, 0.95, 1.0), Color("4c8a3d"), "foliage", FINE)


# --- The shop front ------------------------------------------------------------------------

func _shop_front() -> void:
	var plinth := wall.darkened(0.35)
	var span := _front_span(ground)
	var holes := []
	var glass_front: bool = dice["glass"]
	var arches := String(look["front"]) == "arches"
	var top := 2.95 if arches else 2.75
	if interior:
		# The door is main.gd's, in the middle; a pane either side of it.
		var x := _front(ground, half)
		var gap: float = kit.SHOP_DOOR_WIDTH * 0.5
		var pane: float = half - gap - 0.2
		holes.append({"x0": x - gap - pane, "x1": x - gap - 0.06, "y0": 0.42, "y1": 2.65, "rise": 0.0, "what": "beside"})
		holes.append({"x0": x - gap, "x1": x + gap, "y0": 0.0, "y1": 2.65, "rise": 0.0, "what": ""})
		holes.append({"x0": x + gap + 0.06, "x1": x + gap + pane, "y0": 0.42, "y1": 2.65, "rise": 0.0, "what": "beside"})
		holes = holes.filter(func(hole: Dictionary) -> bool: return hole["x0"] >= span.x and hole["x1"] <= span.y)
	elif not glass_front:
		holes.append({"x0": span.x + 0.35, "x1": span.y - 0.35, "y0": 0.02, "y1": 2.92, "rise": 0.0, "what": "open"})
	else:
		var a := span.x + 0.36
		var b := span.y - 0.36
		var door_wide := 1.1
		if arches or String(look["front"]) == "middle":
			var each := (b - a - 0.64) / 3.0
			var door := 1 if not arches else (0 if dice["door_side"] < 0.0 else 2)
			for k in 3:
				var x := a + k * (each + 0.32)
				holes.append({"x0": x, "x1": x + each, "y0": 0.0 if k == door else 0.42, "y1": top, "rise": each * 0.5 if arches else 0.16, "what": "door" if k == door else "show"})
		elif dice["door_side"] < 0.0:
			holes.append({"x0": a, "x1": a + door_wide, "y0": 0.0, "y1": top, "rise": 0.0, "what": "door"})
			holes.append({"x0": a + door_wide + 0.3, "x1": b, "y0": 0.42, "y1": top, "rise": 0.0, "what": "show"})
		else:
			holes.append({"x0": a, "x1": b - door_wide - 0.3, "y0": 0.42, "y1": top, "rise": 0.0, "what": "show"})
			holes.append({"x0": b - door_wide, "x1": b, "y0": 0.0, "y1": top, "rise": 0.0, "what": "door"})
	if corner != 0:
		var side := _side_span(ground)
		var each := (side.y - side.x - 1.2) / 3.0
		for k in 3:
			var x := side.x + 0.3 + k * (each + 0.3)
			holes.append({"x0": x, "x1": x + each, "y0": 0.42, "y1": top, "rise": minf(each * 0.5, 0.75) if arches else 0.0, "what": "show" if glass_front or interior else "shut"})
	var cut := holes.map(func(hole: Dictionary) -> Dictionary: return {"x0": hole["x0"], "x1": hole["x1"], "y0": hole["y0"], "y1": hole["y1"], "rise": hole["rise"]})
	var face := wall.lerp(Color.WHITE, 0.3) if look.get("bands", false) else wall
	ground.wall(0.0, ground.length, 0.0, FRONT_TOP, cut, -FRONT_SKIN, FRONT_SKIN, face, face.darkened(0.3))
	for x: float in [0.0, ground.length - 0.03]:
		ground.box(x, x + 0.03, 0.0, FRONT_TOP, -FRONT_SKIN, 0.0, face)
	# A darker foot, broken by the doors.
	var from := 0.0
	var doors := holes.filter(func(hole: Dictionary) -> bool: return hole["y0"] < 0.1)
	doors.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return p["x0"] < q["x0"])
	for hole: Dictionary in doors + [{"x0": ground.length, "x1": 0.0}]:
		if hole["x0"] - from > 0.05:
			ground.moulding(PackedVector2Array([Vector2(-FRONT_SKIN, 0.0), Vector2(-FRONT_SKIN - 0.04, 0.0), Vector2(-FRONT_SKIN - 0.04, 0.32), Vector2(-FRONT_SKIN, 0.36)]), from, hole["x0"], plinth)
		from = hole["x1"]
	for hole: Dictionary in holes:
		match hole["what"]:
			"show": _show_window(hole)
			"door": _door(hole)
			"beside":
				# (The dice are put back: whatever comes after is as it would be without.)
				var before := own.state
				_show_window(hole, shown)
				own.state = before
			"open": _open_front(hole)
			"shut": _shutter(hole, hole["y0"])


## A lit window with something in it. (Its back is drawn, there is no room behind.)
func _show_window(hole: Dictionary, goods := -1) -> void:
	var x0: float = hole["x0"]
	var x1: float = hole["x1"]
	var y0: float = hole["y0"]
	var y1: float = hole["y1"]
	var lit: bool = dice["front_lit"]
	var frame := IRON if wall.get_luminance() > 0.45 else WHITE
	var back: Color = choose([Color("8fb3bd"), Color("d9c6a5"), Color("7e93a8"), Color("c9a08c"), Color("9db8a4")])
	ground.pane(x0, x1, y0, y1, -PANE, back, "light", MAIN, back.lerp(Color("ffce88"), 0.6) * (0.36 if lit else 0.06))
	ground.pane(x0, x1, y1 - 0.5, y1, -PANE - 0.04, back.darkened(0.45))
	ground.box(x0, x1, y1 - 0.56, y1 - 0.5, -0.28, -0.22, frame, "plastic", FINE)
	var parts := maxi(1, roundi((x1 - x0) / 1.4))
	for k in parts + 1:
		var x := lerpf(x0 + 0.03, x1 - 0.03, float(k) / parts)
		ground.box(x - 0.03, x + 0.03, y0, y1, -0.28, -0.22, frame, "plastic", FINE)
	if x1 > ground.from and x0 < ground.from + ground.arc():
		return
	if goods == -1:
		goods = own.randi_range(WORN, LAMPS)
	var count := maxi(2, int((x1 - x0) / (0.62 if goods != SHELVES else 0.36)))
	var put := func(what: String, size: Vector3, x: float, y: float, color: Color, kind := "paint", glow := Color.BLACK) -> void:
		kit.put(kit.unit(what), ground.at(x, y0 + y, -0.18) * Transform3D(Basis.from_scale(size), Vector3.ZERO), color, kind, FINE, glow)
	if goods == SHELVES:
		for level in 3:
			ground.box(x0, x1, y0 + 0.06 + level * 0.52, y0 + 0.1 + level * 0.52, -0.22, -PANE, Color("b99570"), "paint", FINE)
	elif goods == LAMPS:
		ground.box(x0, x1, y0 + 0.62, y0 + 0.68, -0.27, -PANE, Color("8a6248"), "paint", FINE)
	for k in count:
		var x := lerpf(x0, x1, (k + 0.5) / count)
		match goods:
			WORN:  # and someone to wear it
				var worn: Color = choose(GOODS)
				put.call("bead", Vector3(0.14, 0.21, 0.14), x, 1.61, Color("e6ddd0"))
				put.call("shirt", Vector3(0.42, 0.6, 0.16), x, 1.21, worn)
				put.call("skirt", Vector3(0.42, 0.5, 0.17), x, 0.7, worn.darkened(0.3) if k % 2 else worn.darkened(0.08))
				put.call("rod", Vector3(0.04, 0.5, 0.04), x, 0.25, Color("5a5d62"))
			SHELVES:
				for level in 3:
					var tall := own.randf_range(0.14, 0.32)
					put.call("box" if own.randf() < 0.6 else "jar", Vector3(own.randf_range(0.14, 0.26), tall, 0.1), x, 0.1 + level * 0.52 + tall * 0.5, choose(GOODS))
			PLANTS:
				var tall := own.randf_range(0.45, 0.95)
				put.call("pot", Vector3(0.28, 0.3, 0.13), x, 0.15, Color("a5603f"))
				put.call("bead", Vector3(0.44, tall, 0.16), x, 0.26 + tall * 0.5, Color("4c8a3d") if k % 2 == 0 else Color("6da545"))
			LAMPS:  # over a bar
				put.call("rod", Vector3(0.015, 0.45, 0.015), x, 1.62, Color("2f3136"))
				put.call("cone", Vector3(0.3, 0.16, 0.14), x, 1.36, choose(GOODS))
				put.call("bead", Vector3(0.12, 0.1, 0.1), x, 1.27, Color("ffe2a8"), "light", Color("ffd08a"))
				put.call("jar", Vector3(0.11, 0.16, 0.1), x + 0.16, 0.76, choose(GOODS))


func _door(hole: Dictionary) -> void:
	var x0: float = hole["x0"]
	var x1: float = hole["x1"]
	var top := minf(2.15, float(hole["y1"]) - 0.1)
	var leaf := accent.darkened(0.15)
	ground.pane(x0, x1, 0.0, hole["y1"], -PANE, GLASS, "window", MAIN, LIT[0] * (0.7 if dice["front_lit"] else 0.05))
	ground.box(x0, x1, top, top + 0.09, -0.2, -PANE, leaf)
	for x: float in [x0, x1 - 0.12]:
		ground.box(x, x + 0.12, 0.0, top, -0.16, -PANE, leaf)
	ground.box(x0 + 0.12, x1 - 0.12, 0.0, 0.34, -0.15, -PANE, leaf)
	ground.box(x1 - 0.24, x1 - 0.2, 0.85, 1.35, -0.22, -0.16, Color("c9b27a"), "plastic", FINE)
	ground.box(x0 - 0.05, x1 + 0.05, 0.0, 0.05, -FRONT_SKIN - 0.18, 0.0, Color("b5afa3"), "paint", FINE)


## A shop open to the street under its half-raised shutter: dark, with crates of goods.
func _open_front(hole: Dictionary) -> void:
	var x0: float = hole["x0"]
	var x1: float = hole["x1"]
	ground.pane(x0, x1, 0.0, hole["y1"], -PANE, Color("3a322b"), "light", MAIN, Color("5c4526"))
	ground.box(x0, x1, 2.12, 2.18, -0.22, -PANE, Color("fff3c4"), "light", MAIN, Color("fff3c4"))
	_shutter(hole, 2.2)
	# Two shelves of jars, tins and packets.
	for level: float in [1.0, 1.56]:
		ground.box(x0 + 0.1, x1 - 0.1, level, level + 0.05, -0.28, -PANE, Color("8a6f52"), "paint", FINE)
		var x := x0 + 0.26
		while x < x1 - 0.2:
			var tall := own.randf_range(0.18, 0.4)
			var wide := own.randf_range(0.16, 0.26)
			kit.put(kit.unit("box" if own.randf() < 0.55 else "jar"), ground.at(x, level + 0.05 + tall * 0.5, -0.19) * Transform3D(Basis.from_scale(Vector3(wide, tall, 0.14)), Vector3.ZERO), choose(GOODS), "plastic", FINE)
			x += wide + own.randf_range(0.03, 0.14)
	for crate: Array in dice["crates"]:
		var x := _front(ground, clampf(crate[0] + half, 0.8, width - 0.8))
		if x - 0.45 < x0 or x + 0.45 > x1:
			continue
		var tall := minf(crate[1], 0.85)
		ground.box(x - 0.45, x + 0.45, 0.0, tall, -0.3, -PANE, Color("7d6951"), "wood", FINE)
		for j in 3:
			kit.put(kit.unit("bloom"), ground.at(x - 0.28 + j * 0.28, tall + 0.06, -0.2) * Transform3D(Basis.from_scale(Vector3(0.24, 0.2, 0.22)), Vector3.ZERO), choose(FRUIT), "plastic", FINE)


func _shutter(hole: Dictionary, from_y: float) -> void:
	var y1: float = hole["y1"]
	ground.box(hole["x0"], hole["x1"], from_y, y1, -0.17, -PANE, Color("9ea3a8"), "plastic")
	for k in int((y1 - from_y) / 0.18):
		ground.pane(hole["x0"], hole["x1"], from_y + k * 0.18, from_y + k * 0.18 + 0.03, -0.19, Color("7d8288"), "paint", FINE)


## A home has no shop: posts either side of what StreetKit builds there, and its number.
func _home_front(plate: String) -> void:
	for x in [-half + 0.12, half - 0.12]:
		kit.put(kit.unit("box"), Transform3D(Basis.from_scale(Vector3(0.24, 3.0, 0.2)), Vector3(x, 1.5, -0.08)), trim)
	var plate_at := Transform3D(Basis(), Vector3(half - 0.2, 1.9, -0.195))
	kit.put(kit.unit("box"), plate_at * Transform3D(Basis.from_scale(Vector3(0.34, 0.24, 0.03)), Vector3.ZERO), Color("1f3a5f"))
	kit.put(CityShapes.letters(plate, 36), plate_at * Transform3D(Basis(), Vector3(0, 0, -0.02)), Color.WHITE, "paint", FINE)
	# A small roof over the way in.
	upper.moulding(_course(FRONT_TOP - 0.1, 0.12, 0.7), 0.0, upper.length, trim)


# --- Shade and signs -----------------------------------------------------------------------

func _canopy() -> void:
	var a := 0.0
	var b := ground.length
	if corner != 0:
		# Round the corner, but not all the way back along the side.
		a = 1.5 if corner < 0 else 0.0
		b = ground.length if corner < 0 else ground.length - 1.5
	var z := -FRONT_SKIN
	match String(look["canopy"]):
		"slab":
			ground.moulding(PackedVector2Array([Vector2(0, 2.98), Vector2(z - 1.0, 3.0), Vector2(z - 1.1, 3.04), Vector2(z - 1.14, 3.11), Vector2(z - 1.1, 3.18), Vector2(z - 1.0, 3.22), Vector2(0, 3.26)]), a, b, WHITE)
			var neon := _neon()
			if neon.a > 0.0:
				ground.moulding(PackedVector2Array([Vector2(z - 0.98, 2.99), Vector2(z - 1.0, 2.95), Vector2(z - 1.04, 2.96), Vector2(z - 1.04, 3.01)]), a + 0.05, b - 0.05, neon.lerp(Color.WHITE, 0.35), "light", MAIN, false, [], neon)
		"awning":
			var curve := PackedVector2Array([Vector2(0, 3.24)])
			for k in 6:
				var t := k / 5.0
				curve.append(Vector2(z - 1.18 * sin(t * PI * 0.5), 2.62 + 0.62 * cos(t * PI * 0.5)))
			# (Under it first, out to the lip, then back over the top.)
			var under := curve.duplicate()
			under.append(Vector2(z - 1.2, 2.42))
			var over := PackedVector2Array([Vector2(z - 1.23, 2.42)])
			for k in range(curve.size() - 1, -1, -1):
				over.append(curve[k] + Vector2(-0.03 if k > 0 else 0.0, 0.03))
			under.append_array(over)
			var stripes := [kit.color_of("red") if dice["awning"] == "stripe" else accent, WHITE] if dice["awning"] == "stripe" or own.randf() < 0.45 else []
			ground.moulding(under, a + 0.08, b - 0.08, accent, "cloth", MAIN, false, stripes)
		_:
			ground.moulding(_course(3.12, 0.18, FRONT_SKIN + 0.2), 0.0, ground.length, trim)
			return
	var middle := ground.at(_front(ground, half), 3.0, z - 0.55)
	kit.put(kit.unit("box"), middle * Transform3D(Basis.from_scale(Vector3(width - 0.2, 0.2, 1.1)), Vector3.ZERO), accent, "paint", SHADE)
	kit.put(kit.unit("box"), middle * Transform3D(Basis.from_scale(Vector3(width - 0.2, 0.2, 1.1)), Vector3.ZERO), accent if String(look["canopy"]) == "awning" else WHITE, "paint", FAR)


## The color of this building's neon, or none (see "neon_colors").
func _neon() -> Color:
	var colors: Array = kit.style.get("neon_colors", [])
	if colors.is_empty():
		return Color.TRANSPARENT
	return kit.color_of(colors[absi(hash(Vector3i((kit.here().origin * 10.0).round()))) % colors.size()])


func _sign(shop_name: String) -> void:
	var words: Array = CityShapes.letters(shop_name, 66)
	var span := _front_span(ground)
	_name_board(words, (span.x + span.y) * 0.5, span.y - span.x)
	if corner != 0:
		var side := _side_span(ground)
		_name_board(words, side.x + (side.y - side.x) * (0.6 if corner < 0 else 0.4), side.y - side.x)
	if fin != 0:
		_fin(shop_name)


func _name_board(words: Array, x: float, room: float) -> void:
	var wide := 0.0
	for p: Vector3 in words[0]:
		wide = maxf(wide, absf(p.x) * 2.0)
	var scale := minf(1.0, (room - 0.7) / wide)
	var board: Color = kit.color_of(dice["sign"][0])
	var ink: Color = kit.color_of(dice["sign"][1])
	var bright := ink.get_luminance() > board.get_luminance()
	if look.get("bands", false) or String(look["top"]) == "rail":
		# Letters on their own along the edge of the canopy, neon where there is some.
		var neon := _neon()
		# (By day it is paint that has to show on the wall behind it.)
		var color := Color("2b3a4e") if wall.get_luminance() > 0.35 else WHITE
		var place := ground.at(x, 3.52, -FRONT_SKIN - 0.95)
		kit.put(words, place * Transform3D(Basis.from_scale(Vector3(scale, scale, 1) * 1.12), Vector3.ZERO), color, "light", MAIN, neon if neon.a > 0.0 else Color("ffe9c4"))
		ground.box(x - wide * scale * 0.56, x + wide * scale * 0.56, 3.25, 3.29, -FRONT_SKIN - 0.98, -FRONT_SKIN - 0.93, IRON, "plastic", FINE)
		return
	var w := room - 0.5 if look.get("grilles", false) else wide * scale + 0.7
	# (Over the awning; with none, on the band over the arches.)
	var y := SIGN_Y
	var z := -SKIN - 0.06
	if String(look["canopy"]) == "none":
		y = 3.3
		z = -FRONT_SKIN - 0.16
	elif floors == 1 and String(look["top"]) == "cornice":
		z = -SKIN - 0.46  # (a low shop's cornice is right there: before it, not behind)
	var plate := CityShapes.keep(["board", snappedf(w, 0.01)], func() -> Array:
		return CityShapes.extrude(CityShapes.plan(w, SIGN_TALL, [0.16, 0.16, 0.16, 0.16], 3), 0.0, 0.1))
	# (Laid flat it looks up; stood on edge, out over the street.)
	var stood := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO)
	var glow := board * 0.35 if not bright else board * 0.08
	kit.put(plate, ground.at(x, y, z) * stood, board, "light", MAIN, glow)
	kit.put(words, ground.at(x, y, z - 0.12) * Transform3D(Basis.from_scale(Vector3(scale, scale, 1)), Vector3.ZERO), ink, "light" if bright else "paint", MAIN, ink * 0.8)
	if x <= ground.from:
		ground.box(x - w * 0.5, x + w * 0.5, y - SIGN_TALL * 0.5, y + SIGN_TALL * 0.5, z - 0.1, z, board, "paint", FAR)


## A sign standing out from the front from the first floor to over the roof, its name
## running up both sides and a line of neon round its edge.
func _fin(shop_name: String) -> void:
	var span := _front_span(upper)
	var x := span.x + 0.28 if fin < 0 else span.y - 0.28
	var y0 := FLOOR + 0.5
	var y1 := h + 1.3
	var out := 1.75  # (past the balconies, or they hide the name from along the street)
	var blade := CityShapes.keep(["fin", y0, y1], func() -> Array:
		return CityShapes.extrude(CityShapes.plan(y1 - y0, out, [0.05, 0.05, 0.45, 0.3], 5), -0.09, 0.09, true, true))
	# Its plan's long side goes up, its short side out over the street, its height along x.
	var stood := Basis(Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1))
	var place := upper.at(x, (y0 + y1) * 0.5, -SKIN - out * 0.5 + 0.05)
	kit.put(blade, place * Transform3D(stood, Vector3.ZERO), accent.darkened(0.1))
	var neon := _neon()
	if neon.a > 0.0:
		var edge := CityShapes.keep(["fin edge", y0, y1], func() -> Array:
			var plan: Array = CityShapes.plan(y1 - y0, out, [0.05, 0.05, 0.45, 0.3], 5)
			var line: PackedVector3Array = CityShapes.at_height(plan[0], 0.0)
			line.append(line[0])
			return CityShapes.tube(line, PackedFloat32Array([0.035])))
		for side: float in [-0.1, 0.1]:
			kit.put(edge, place * Transform3D(stood, Vector3(side, 0, 0)), neon.lerp(Color.WHITE, 0.4), "light", MAIN, neon)
	var words: Array = CityShapes.letters(shop_name, 72)
	var long := 0.0
	for p: Vector3 in words[0]:
		long = maxf(long, absf(p.x) * 2.0)
	var scale := minf(1.5, (y1 - y0 - 0.9) / long)
	for side: float in [-1.0, 1.0]:
		# Read from either side, the name climbs.
		var turned := Basis(Vector3.DOWN, Vector3(0, 0, side), Vector3(-side, 0, 0))
		kit.put(words, place * Transform3D(turned * Basis.from_scale(Vector3(scale, scale, 1)), Vector3(side * 0.1, 0, -0.45)), WHITE, "light", MAIN, Color("fff0d0"))
