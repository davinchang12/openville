extends RefCounted
## What hangs in the frames outside clubs and cinemas, at bus stops and in shop windows:
## prints of a few flat colors, all invented (the films are those the game's own talk is of).
##
## A poster is WIDE by TALL, middled on the origin, and looks out over -Z. Each layer of ink
## is LAYER before the last, or they flicker from across the street.

const CityShapes := preload("res://core/city_shapes.gd")

const WIDE := 0.66
const TALL := 1.0
const LAYER := 0.007

## paper, and the words under the picture (what does not say them has bars in their place).
const PRINTS := [
	{"draws": "_cat", "paper": Color("22345c"), "words": "THE KEEPER'S CAT", "ink": Color("f3e3b0")},
	{"draws": "_tram", "paper": Color("f0a35c"), "words": "LAST TRAM TO THE SEA", "ink": Color("5b2338")},
	{"draws": "_moons", "paper": Color("4b2a52"), "words": "TWO MOONS FOR SUPPER", "ink": Color("f6d9a8")},
	{"draws": "_singer", "paper": Color("d8453a"), "words": "LIVE TONIGHT", "ink": Color("f6ecd2")},
	{"draws": "_record", "paper": Color("1f7a78"), "words": "ALL NIGHT LONG", "ink": Color("f7d25a")},
	{"draws": "_stage", "paper": Color("2b2733"), "words": "OPEN STAGE", "ink": Color("ef7fa8")},
]
## The first so many are films.
const FILMS := 3

var _parts: Array
var _place: Transform3D


## Puts a poster into `parts`, what StreetKit.joined() makes one shape of.
static func pin(parts: Array, which: int, place: Transform3D, words := false) -> void:
	var one: RefCounted = new()
	one._parts = parts
	one._place = place
	one._draw(PRINTS[which % PRINTS.size()], words)


## One poster with its words on it, as one shape with its colors in it.
static func sheet(kit: RefCounted, which: int) -> Array:
	return CityShapes.keep(["poster", which % PRINTS.size()], func() -> Array:
		var parts := []
		pin(parts, which, Transform3D.IDENTITY, true)
		return kit.joined(parts))


func _draw(print_of: Dictionary, words: bool) -> void:
	_rect(Vector2.ZERO, Vector2(WIDE, TALL), Color("efe8d8"), 0)
	_rect(Vector2.ZERO, Vector2(WIDE - 0.05, TALL - 0.05), print_of["paper"], 1)
	call(print_of["draws"])
	var ink: Color = print_of["ink"]
	if words:
		_title(print_of["words"], ink)
	else:
		_rect(Vector2(0, -0.335), Vector2(0.46, 0.05), ink, 4)
		_rect(Vector2(0, -0.41), Vector2(0.3, 0.035), ink, 4)


## In two lines, each as wide as the sheet lets it.
func _title(text: String, ink: Color) -> void:
	var said := text.split(" ")
	var half := ceili(said.size() * 0.5)
	for line: Array in [[" ".join(said.slice(0, half)), -0.335], [" ".join(said.slice(half)), -0.425]]:
		var letters := CityShapes.letters(line[0], 48)
		var wide := 0.01
		for p: Vector3 in letters[0]:
			wide = maxf(wide, absf(p.x) * 2.0)
		var size := minf(0.35, 0.54 / wide)
		_parts.append([letters, _place * Transform3D(Basis.from_scale(Vector3(size, size, 1.0)), Vector3(0, line[1], -LAYER * 4)), ink])


# --- Shapes ------------------------------------------------------------------------------------

func _put(shape: Array, at: Vector2, size: Vector2, ink: Color, layer: int, turn := 0.0) -> void:
	_parts.append([shape, _place * Transform3D(Basis(Vector3.BACK, deg_to_rad(turn)) * Basis.from_scale(Vector3(size.x, size.y, 1.0)), Vector3(at.x, at.y, -LAYER * layer)), ink])


## A flat shape by its corners, going round. (Who reads a poster has +x on the left.)
static func _fan(called: String, corners: PackedVector2Array) -> Array:
	return CityShapes.keep(["print", called], func() -> Array:
		var made := CityShapes.Sheet.new()
		for k in range(2, corners.size()):
			var at: Array[Vector3] = []
			for p: Vector2 in [corners[0], corners[k - 1], corners[k]]:
				at.append(Vector3(p.x, p.y, 0))
			made.triangle(at[0], at[1], at[2], Vector3.FORWARD)
		return made.shape())


func _rect(at: Vector2, size: Vector2, ink: Color, layer: int, turn := 0.0) -> void:
	_put(_fan("rect", PackedVector2Array([Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)])), at, size, ink, layer, turn)


## A round, or the upper half of one.
func _round(at: Vector2, across: float, ink: Color, layer: int, half := false) -> void:
	var line := PackedVector2Array()
	var sides := 8 if half else 14
	for k in sides + (1 if half else 0):
		line.append(Vector2.from_angle((PI if half else TAU) * k / sides) * 0.5)
	_put(_fan("half" if half else "round", line), at, Vector2(across, across), ink, layer)


## A slope: `top` as wide as that at its upper end, 1 below.
func _beam(at: Vector2, size: Vector2, top: float, ink: Color, layer: int, turn := 0.0) -> void:
	_put(_fan("beam %.2f" % top, PackedVector2Array([Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(top * 0.5, 0.5), Vector2(-top * 0.5, 0.5)])), at, size, ink, layer, turn)


# --- Prints ------------------------------------------------------------------------------------

## A lighthouse, its light, and who waits under it.
func _cat() -> void:
	_beam(Vector2(-0.125, 0.29), Vector2(0.24, 0.31), 0.08, Color("e8c667"), 2, 90.0)
	_round(Vector2(-0.19, -0.27), 0.46, Color("35507f"), 2, true)
	_beam(Vector2(0.12, 0.0), Vector2(0.17, 0.52), 0.62, Color("f1ead8"), 3)
	for y: float in [-0.14, 0.06]:
		_beam(Vector2(0.12, y), Vector2(0.155 - (y + 0.14) * 0.13, 0.08), 0.94, Color("d8453a"), 4)
	_rect(Vector2(0.12, 0.29), Vector2(0.09, 0.07), Color("ffe9a3"), 3)
	_round(Vector2(0.12, 0.325), 0.13, Color("d8453a"), 4, true)
	var cat := Color("10131f")
	_round(Vector2(-0.14, -0.27), 0.2, cat, 4, true)
	_beam(Vector2(-0.14, -0.15), Vector2(0.15, 0.16), 0.55, cat, 4)
	_round(Vector2(-0.14, -0.045), 0.12, cat, 4)
	for side: float in [-1.0, 1.0]:
		_beam(Vector2(-0.14 + side * 0.037, 0.02), Vector2(0.045, 0.06), 0.0, cat, 4)
		_round(Vector2(-0.14 + side * 0.024, -0.04), 0.018, Color("ffd95a"), 5)


## The sun half in the sea, and the tram that goes there.
func _tram() -> void:
	_round(Vector2(0, 0.12), 0.46, Color("fbe2a0"), 2, true)
	_rect(Vector2(0, -0.075), Vector2(WIDE - 0.05, 0.39), Color("2d6f86"), 2)
	for k in 3:
		_rect(Vector2(0, 0.075 - k * 0.055), Vector2(0.36 - k * 0.08, 0.016), Color("fbe2a0"), 3)
	_beam(Vector2(0, -0.2), Vector2(0.5, 0.15), 0.5, Color("e0c39a"), 3)
	_rect(Vector2(0, 0.0), Vector2(0.27, 0.3), Color("b8322f"), 4)
	_round(Vector2(0, 0.148), 0.27, Color("8f2430"), 4, true)
	_rect(Vector2(0, 0.055), Vector2(0.21, 0.12), Color("fff0c2"), 5)
	_rect(Vector2(0, 0.055), Vector2(0.014, 0.12), Color("8f2430"), 6)
	_rect(Vector2(0, -0.045), Vector2(0.27, 0.025), Color("f6ecd2"), 5)
	_round(Vector2(0, -0.1), 0.05, Color("fff0c2"), 5)
	_rect(Vector2(0, -0.165), Vector2(0.22, 0.035), Color("2a1a22"), 4)


## A table laid under two of them.
func _moons() -> void:
	_round(Vector2(-0.12, 0.27), 0.25, Color("f6d9a8"), 2)
	_round(Vector2(-0.075, 0.3), 0.21, Color("4b2a52"), 3)
	_round(Vector2(0.15, 0.18), 0.19, Color("ef8f6b"), 2)
	for p: Vector2 in [Vector2(0.23, 0.4), Vector2(0.03, 0.4), Vector2(-0.25, 0.12), Vector2(0.03, 0.08)]:
		_rect(p, Vector2(0.016, 0.016), Color("f6ecd2"), 2, 45.0)
	_beam(Vector2(0, -0.2), Vector2(0.58, 0.14), 0.78, Color("f1ead8"), 3)
	for k in 4:
		_beam(Vector2((k - 1.5) * 0.13, -0.2), Vector2(0.05, 0.14), 0.8, Color("c4344f"), 4, (k - 1.5) * 6.0)
	_round(Vector2(-0.11, -0.13), 0.2, Color("2fa39a"), 5, true)
	_rect(Vector2(0.13, -0.06), Vector2(0.012, 0.13), Color("f6d9a8"), 5)
	_round(Vector2(0.13, 0.01), 0.075, Color("d8453a"), 5)
	_rect(Vector2(0.13, 0.03), Vector2(0.075, 0.036), Color("4b2a52"), 6)


## Rays out of a microphone.
func _singer() -> void:
	for k in 7:
		var way := -72.0 + k * 24.0
		var up := Vector2(-sin(deg_to_rad(way)), cos(deg_to_rad(way)))
		_beam(Vector2(0, 0.03) + up * 0.17, Vector2(0.075, 0.27), 0.0 if k % 2 == 0 else 0.4, Color("f0b429") if k % 2 == 0 else Color("a32a30"), 2, way)
	_rect(Vector2(0, -0.15), Vector2(0.032, 0.24), Color("1d1a22"), 3)
	_beam(Vector2(0, -0.03), Vector2(0.075, 0.13), 1.6, Color("1d1a22"), 3)
	_round(Vector2(0, 0.095), 0.2, Color("f6ecd2"), 4)
	for y: float in [0.06, 0.095, 0.13]:
		_rect(Vector2(0, y), Vector2(0.17, 0.01), Color("8a8078"), 5)
	_rect(Vector2(0, -0.27), Vector2(0.24, 0.025), Color("1d1a22"), 3)


## A record, half of it in stripes.
func _record() -> void:
	_round(Vector2(0, 0.1), 0.54, Color("15161a"), 2)
	for part: Array in [[0.44, Color("2c2e36")], [0.42, Color("15161a")], [0.19, Color("ef7f4a")], [0.035, Color("15161a")]]:
		_round(Vector2(0, 0.1), part[0], part[1], 3 + [0.44, 0.42, 0.19, 0.035].find(part[0]))
	for k in 4:
		_rect(Vector2(0, -0.27 + k * 0.032), Vector2(WIDE - 0.05, 0.018), [Color("f7d25a"), Color("ef7f4a"), Color("d8453a"), Color("8f2f5a")][k], 2)


## Two spotlights that meet on an empty stool.
func _stage() -> void:
	_beam(Vector2(-0.1, 0.1), Vector2(0.07, 0.7), 4.6, Color("5a4a78"), 2, 162.0)
	_beam(Vector2(0.1, 0.1), Vector2(0.07, 0.7), 4.6, Color("7a4a70"), 3, 198.0)
	_beam(Vector2(0, -0.23), Vector2(0.5, 0.07), 0.8, Color("f3d9a0"), 4)
	for side: float in [-1.0, 1.0]:
		_rect(Vector2(side * 0.045, -0.12), Vector2(0.016, 0.22), Color("17141c"), 5, side * 8.0)
	_rect(Vector2(0, -0.13), Vector2(0.09, 0.012), Color("17141c"), 5)
	_round(Vector2(0, -0.015), 0.15, Color("ef7fa8"), 5, true)
	for side: float in [-1.0, 1.0]:
		_beam(Vector2(side * 0.26, 0.1), Vector2(0.09, 0.72), 1.4, Color("a32a4a"), 4)
