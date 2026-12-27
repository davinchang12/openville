extends "res://core/city_masses.gd"
## What the bigger buildings of a city are put together from, up close: core/city_buildings.gd
## and the files beside it (villas.gd, yards.gd, office_towers.gd) are made of these, hung on
## the masses that everybody has of them (core/city_masses.gd).

const Leaves := preload("res://core/leaves.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")
const Shophouse := preload("res://core/shophouse.gd")
const StreetKit := preload("res://core/street_kit.gd")
const StreetTrees := preload("res://core/street_trees.gd")
const MAIN := 0
const FINE := 1


# --- Up close ---------------------------------------------------------------------------------

static func _box(kit: RefCounted, size: Vector3, at: Vector3, color: Color, kind := "paint", layer := MAIN, glow := Color.BLACK) -> void:
	kit.put(kit.unit("box"), Transform3D(Basis.from_scale(size), at), color, kind, layer, glow)


static func _on(at: Vector3) -> Transform3D:
	return Transform3D(Basis(), at)


## Side k of a mass (the front, +x, the back, -x) as a face of its own: x along it from its
## middle, y up from its foot, what stands out of it at -z.
static func _side(m: Dictionary, k: int) -> Transform3D:
	var size: Vector3 = m["size"]
	return _on(m["at"]) * Transform3D(Basis(Vector3.UP, -k * PI * 0.5), Vector3.ZERO) * _on(Vector3(0, 0, -(size.z if k % 2 == 0 else size.x) * 0.5))


## How long that side is.
static func _long(m: Dictionary, k: int) -> float:
	var size: Vector3 = m["size"]
	return size.x if k % 2 == 0 else size.z


## One part of a thing made as one shape: a unit of StreetKit's, its size, place and color.
static func _part(what: String, size: Vector3, at: Vector3, color: Color, turned := Vector3.ZERO) -> Array:
	return [StreetKit.unit(what), StreetKit.sized(size, at, turned), color]


## A thing of many parts, made once and put down whole wherever there is one: `parts` lists
## them (_part). It takes the time of one box.
static func _made(key: Array, parts: Callable) -> Array:
	return CityShapes.keep(key, func() -> Array: return StreetKit.joined(parts.call()))


## The walls of a mass, of some stuff: plaster, or what is drawn on them by the metre.
static func _clad(kit: RefCounted, m: Dictionary, stuff: int, own: int) -> void:
	var size: Vector3 = m["size"]
	if stuff != PLAIN:
		kit.put_face(CityShapes.walls(outline(m), 0.0, size.y, 1.0, Vector2(0, size.y)), _on(m["at"]), m["color"], stuff, own)
	elif m.has("corners"):
		kit.put(CityShapes.extrude(outline(m), 0.0, size.y, false), _on(m["at"]), m["color"])
	else:
		_box(kit, size, (m["at"] as Vector3) + Vector3(0, size.y * 0.5, 0), m["color"])


## The pitched roof of a mass, and its gables of the same stuff as the walls.
static func _roofed(kit: RefCounted, m: Dictionary, stuff: int, own: int, trim: Color) -> void:
	var made := lid_of(m, true)
	var on := _on((m["at"] as Vector3) + Vector3(0, m["size"].y, 0))
	kit.put_face(made[0], on, m["roof"], m.get("roof_look", PLAIN), own)
	if not made[1][0].is_empty():
		kit.put([made[1][0], made[1][1]], on, trim)
	if not made[2][0].is_empty():
		if stuff == PLAIN:
			kit.put([made[2][0], made[2][1]], on, m.get("ends", m["color"]))
		else:
			kit.put_face(made[2], on, m["color"], stuff, own)


## One mass as it is seen from near by: its walls, its roof and a parapet round that. (From
## afar its walls go up as high: the mass's "parapet".)
static func _walls(kit: RefCounted, m: Dictionary, own: int, trim := WHITE, parapet := 0.7) -> void:
	var size: Vector3 = m["size"]
	kit.put_face(walls_of(m), _on(m["at"]), m["color"], m["look"], own)
	if parapet > 0.0:
		kit.put(CityShapes.parapet(outline(m, 0.12), 0.42, 0.0, parapet), _on(m["at"] + Vector3(0, size.y - 0.2, 0)), trim)
		kit.put(CityShapes.level(outline(m), 0.04), _on(m["at"] + Vector3(0, size.y, 0)), m["roof"])


## Rounds of a thin ledge up a mass, one every so many metres.
static func _ledges(kit: RefCounted, m: Dictionary, every: float, out: float, thick: float, color: Color, from := 0.0) -> void:
	var size: Vector3 = m["size"]
	var ring := CityShapes.extrude(outline(m, out), 0.0, thick, true, true)
	var y := from + every
	while y < size.y - 1.0:
		kit.put(ring, _on(m["at"] + Vector3(0, y - thick * 0.5, 0)), color)
		y += every


## A name in letters that shine, as wide as there is room for; `y` is their middle.
static func _name(kit: RefCounted, text: String, at: Vector3, room: float, size: int, color: Color, glow: Color) -> void:
	if text == "":
		return
	var words: Array = CityShapes.letters(text, size)
	var scale := minf(1.0, room / maxf(CityShapes.letters_wide(text, size), 0.1))
	kit.put(words, _on(at) * Transform3D(Basis.from_scale(Vector3(scale, scale, 1.0)), Vector3.ZERO), color, "light", MAIN, glow)


## A ground floor of glass between columns, set back under what stands on it.
static func _lobby(kit: RefCounted, w: float, tall: float, z: float, every: float, column: Color, glow: Color) -> void:
	var count := maxi(2, roundi(w / every))
	kit.put(kit.unit("pane"), Transform3D(Basis.from_scale(Vector3(w - 0.6, tall - 0.3, 1)), Vector3(0, tall * 0.5, z)), GLASS, "window", MAIN, glow)
	for k in count + 1:
		var x := lerpf(-w * 0.5 + 0.4, w * 0.5 - 0.4, float(k) / count)
		kit.put(kit.unit("drum"), Transform3D(Basis.from_scale(Vector3(0.5, tall, 0.5)), Vector3(x, tall * 0.5, z - 0.7)), column)
		if k < count:
			_box(kit, Vector3(0.07, tall - 0.3, 0.06), Vector3(x + w / count * 0.5, tall * 0.5, z - 0.03), IRON, "plastic", FINE)
	_box(kit, Vector3(w - 0.6, 0.08, 0.06), Vector3(0, 2.5, z - 0.04), IRON, "plastic", FINE)


## Three or four lumps of green with flowers on them, a metre across.
static func _shrub(which: int) -> Array:
	return CityShapes.keep(["shrub", which], func() -> Array:
		var own := _dice(which * 71 + 9)
		var parts := []
		var petal: Color = PETALS[which % PETALS.size()]
		var lobes := []
		for k in 3:
			var at := Vector3(cos(k * 2.2 + which) * 0.34, 0.26 + 0.1 * (k % 2), sin(k * 2.2 + which) * 0.26)
			var size := Vector3(0.75, 0.62, 0.7) * own.randf_range(0.85, 1.15)
			parts.append(_part("bloom", size * 0.8, at, LEAF.darkened(0.25)))
			lobes.append([at, size.x * 0.5, size.y * 0.5])
		var out: Array = StreetKit.joined(parts) + [PackedVector2Array()]
		out[3].resize(out[0].size())
		var sprays := Leaves.round_about(lobes, 20)
		for k in sprays.size():
			var light := LEAF.lerp(Color("6da545"), clampf(float(sprays[k][2]) + own.randf_range(-0.2, 0.2), 0.0, 1.0))
			var blooms: bool = k % 4 == 1 and sprays[k][0].y > 0.2
			Leaves.put(out, sprays[k][0], sprays[k][1], petal.lerp(WHITE, own.randf() * 0.3) if blooms else light, Leaves.SMALL, 0.11 if blooms else 0.21)
		return out)


## What cools a room, on the wall outside.
static func _cooler() -> Array:
	return [_part("box", Vector3(0.95, 0.75, 0.36), Vector3(0, 0.4, -0.2), Color("d9d9d4")), _part("disc", Vector3(0.6, 0.6, 1), Vector3(-0.12, 0.42, -0.39), Color("55595c")), _part("disc", Vector3(0.16, 0.16, 1), Vector3(-0.12, 0.42, -0.4), Color("b9bcbc"))]


## What keeps a building cool, on its roof: two fans in a box, and a smaller box beside it.
static func _machines() -> Array:
	var parts := [_part("box", Vector3(3.0, 1.3, 1.7), Vector3(0, 0.85, 0), Color("c4c8c7")), _part("box", Vector3(1.3, 1.0, 1.2), Vector3(2.4, 0.7, 0.2), Color("adb2b2")), _part("box", Vector3(1.2, 0.3, 0.3), Vector3(1.6, 0.9, 0.2), Color("8f9596"))]
	for x: float in [-0.75, 0.75]:
		parts.append(_part("jar", Vector3(1.15, 0.18, 1.15), Vector3(x, 1.58, 0), Color("8f9596")))
		parts.append(_part("jar", Vector3(0.95, 0.04, 0.95), Vector3(x, 1.67, 0), Color("35393c")))
	for k in 3:
		parts.append(_part("pane", Vector3(2.7, 0.16, 1), Vector3(0, 0.55 + k * 0.3, -0.86), Color("7d8384")))
	return parts


static func _sun_panels() -> Array:
	var parts := [_part("box", Vector3(1.9, 0.06, 1.5), Vector3(0, 0.42, 0), Color("1f2f4d"), Vector3(-18, 0, 0)), _part("box", Vector3(1.8, 0.5, 0.05), Vector3(0, 0.3, 0.6), Color("9aa0a6"))]
	for x: float in [-0.32, 0.32]:
		parts.append(_part("box", Vector3(0.03, 0.07, 1.5), Vector3(x, 0.43, 0), Color("c4ccd4"), Vector3(-18, 0, 0)))
	return parts
