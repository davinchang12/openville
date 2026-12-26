extends RefCounted
## What the bigger buildings of a city are put together from: core/city_buildings.gd and the
## files beside it (villas.gd, yards.gd, office_towers.gd) are made of these.
##
## A mass is one volume of a building as everybody has it who asks: what is solid, what throws
## the shadow, what is seen from afar, and what the looks close by are hung on:
##   size, at        its measures and the middle of its foot
##   color, look     of its walls, and what is drawn on them (core/facade.gdshaderinc)
##   bay, floor      how wide and how tall one window's share of the wall is
##   roof            the color of its roof
##   solid           whether one can bump into it
## and, where it is not a plain box:
##   corners, cut    how far each corner is rounded, or cut off (CityShapes.plan, .cut)
##   lid, roof_look  {kind, rise, eaves}: the roof that rises on it (see lid_of), its stuff
##   ends            the color of the walls under that, if it is not the walls'
##   first           which of the building's floors its walls begin at
##   tall            how high it is solid, where that is not its own height
##   shape           what it looks like from afar, where it has a shape of its own
##   close           it is not worth drawing from afar

const CityShapes := preload("res://core/city_shapes.gd")
const Leaves := preload("res://core/leaves.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")
const Shophouse := preload("res://core/shophouse.gd")
const StreetKit := preload("res://core/street_kit.gd")
const MAIN := 0
const FINE := 1

# What a wall or a roof can have drawn on it (core/facade.gdshaderinc).
const PLAIN := 0
const ROOMS := 1
const GLAZED := 2
const BANDS := 3
const PIERS := 4
const CLAD := 5
const SHINES := 6
const CONTAINER := 8
const BOARDS := 9
const TILED := 10
const SEAMED := 11
const BRICK := 12

const WHITE := Color("f6f3ea")
const IRON := Color("2f3136")
const GLASS := Color("4f7288")
const LEAF := Color("4c8a3d")
const POOL := Color("4fc4dc")
const PAVING := Color("cfc6b6")
const DARK_ROOM := Color("0a0a12")
const LAMP := Color("ffe2a8")
const LAMPLIGHT := Color("ffd08a")
const TILES := [Color("b9623f"), Color("a4543a"), Color("8a5a48"), Color("6e7378")]
const TOWER_GLASS := [Color("7fb0c9"), Color("8fb9b4"), Color("a8b8c8"), Color("b9a27c"), Color("6f93b8")]
const STEEL := [Color("8fa3ad"), Color("b7b2a4"), Color("7f97a6"), Color("a67a5b"), Color("9aa68f")]
const BOXES := [Color("b4472f"), Color("2f6d9e"), Color("3c7d5a"), Color("d09a35"), Color("8a8f94"), Color("6a4a7a"), Color("c9c4b8")]
const PETALS := [Color("e0567a"), Color("f2b23c"), Color("f6f0e2"), Color("c65ab0"), Color("e8743b")]
const NEON := [Color("ff4fa8"), Color("2fe6e0"), Color("ffb13d"), Color("a86bff"), Color("6dff9a")]

## How thick a pitched roof is (m).
const THICK := 0.16


static func dice_of(lot: Dictionary) -> RandomNumberGenerator:
	var own := RandomNumberGenerator.new()
	own.seed = int(lot["own"])
	return own


## Dice for one thing, that no other thing shares.
static func _dice(from: int) -> RandomNumberGenerator:
	var own := RandomNumberGenerator.new()
	own.seed = from
	return own


# --- Masses -----------------------------------------------------------------------------------

static func mass(size: Vector3, at: Vector3, color: Color, look := PLAIN, bay := 3.0, tall := 3.4) -> Dictionary:
	return {"size": size, "at": at, "color": color, "look": look, "bay": bay, "floor": tall, "roof": color.lerp(Color("bdb6a8"), 0.6), "solid": true}


## Something that shines at night, seen from afar; up close build() makes it.
static func _shine(size: Vector3, at: Vector3, color: Color) -> Dictionary:
	var out := mass(size, at, color, SHINES)
	out["solid"] = false
	out["roof"] = color
	return out


## Only there to be bumped into: a wall, a post, a tank. Whoever builds it draws it.
static func _firm(size: Vector3, at: Vector3) -> Dictionary:
	var out := mass(size, at, WHITE)
	out["close"] = true
	return out


## A mass seen from above, so much bigger all round.
static func outline(m: Dictionary, grown := 0.0, steps := 4) -> Array:
	var size: Vector3 = m["size"]
	var corners: Array = m.get("corners", [0.0, 0.0, 0.0, 0.0])
	if m.get("cut", false):
		return CityShapes.cut(size.x + grown * 2.0, size.z + grown * 2.0, corners)
	return CityShapes.plan(size.x + grown * 2.0, size.z + grown * 2.0, corners, steps)


## The windows of a mass's walls from floor to floor: its corners as they are.
static func walls_of(m: Dictionary, steps := 4) -> Array:
	var size: Vector3 = m["size"]
	var first := float(m.get("first", 0))
	return CityShapes.walls(outline(m, 0.0, steps), 0.0, size.y, m["bay"], Vector2(first, first + maxf(1.0, roundf(size.y / float(m["floor"])))))


## How much of a mass's corners is missing (m): what is solid, and what hides things, are boxes.
static func missing(m: Dictionary) -> float:
	var most := 0.0
	for corner: float in m.get("corners", []):
		most = maxf(most, corner)
	return minf(most, minf(m["size"].x, m["size"].z) * 0.5) * (0.5 if m.get("cut", false) else 0.3)


# --- Roofs ------------------------------------------------------------------------------------

## Flat pieces of a roof or of a wall under it, with where on it (m) a point is: along it, and
## up it.
class Slopes:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()

	## p: its corners, going round; facing: about which way it looks.
	func add(p: Array, facing: Vector3) -> void:
		var out: Vector3 = (p[2] - p[0]).cross(p[1] - p[0]).normalized()
		var turned := out.dot(facing) < 0.0
		if turned:
			out = -out
		var up := Vector3.UP - out * out.y
		up = up.normalized() if up.length_squared() > 0.0001 else Vector3.BACK
		var along := up.cross(out)
		for k in range(2, p.size()):
			for q: Vector3 in ([p[0], p[k], p[k - 1]] if turned else [p[0], p[k - 1], p[k]]):
				v.append(q)
				n.append(out)
				uv.append(Vector2(q.dot(along), q.dot(up)))

	## The edge of a roof from a to b, as thick as a roof is.
	func edge(a: Vector3, b: Vector3, facing: Vector3) -> void:
		var down := Vector3(0, THICK, 0)
		add([a, b, b - down, a - down], facing)

	func shape(quarter := false) -> Array:
		if quarter:
			var turn := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)
			return [turn * v, turn * n, uv]
		return [v, n, uv]


## The roof of a mass, by its "lid": [its slopes, its edges and underside, the walls under its
## gables], each standing on the top of the walls. near: with the edges. Kinds:
##   hip          four slopes, over a square one a pyramid
##   gable_x _z   two slopes, the ridge along x or z
##   up_right     one slope, that rises toward +x (up_left: toward -x)
##   arch         a barrel along z
##   saw_z, saw_x teeth one behind the other, each with an upright side toward -z (+x)
##   gables       several along z, side by side
static func lid_of(m: Dictionary, near: bool) -> Array:
	var size: Vector3 = m["size"]
	var lid: Dictionary = m["lid"]
	var x := snappedf(size.x, 0.02)
	var z := snappedf(size.z, 0.02)
	var many := int(lid.get("many", 1))
	return CityShapes.keep(["lid", lid["kind"], x, z, lid["rise"], lid["eaves"], many, near], _lid.bind(String(lid["kind"]), x, z, float(lid["rise"]), float(lid["eaves"]), many, near))


static func _lid(kind: String, x: float, z: float, rise: float, eaves: float, many: int, near: bool) -> Array:
	var roof := Slopes.new()
	var trim := Slopes.new()
	var ends := Slopes.new()
	match kind:
		"hip":
			_hip(roof, trim, x, z, rise, eaves, near)
		"gable_x":
			_gable(roof, trim, ends, 0.0, z, x, rise, eaves, near)
			return [roof.shape(true), trim.shape(true), ends.shape(true)]
		"gables":
			for k in many:
				_gable(roof, trim, ends, ((k + 0.5) / many - 0.5) * x, x / many, z, rise, eaves, near)
		"up_right", "up_left":
			_lean(roof, trim, ends, 1.0 if kind == "up_right" else -1.0, x, z, rise, eaves, near)
		"arch":
			_arch(roof, trim, ends, x, z, rise, eaves, near)
		"saw_z":
			_saw(roof, ends, x, z, rise, many)
		"saw_x":
			_saw(roof, ends, z, x, rise, many)
			return [roof.shape(true), trim.shape(true), ends.shape(true)]
		_:
			_gable(roof, trim, ends, 0.0, x, z, rise, eaves, near)
	return [roof.shape(), trim.shape(), ends.shape()]


## What is solid of a roof one could stand on, or fly into: the corners of each hump of it.
static func humps(m: Dictionary) -> Array[PackedVector3Array]:
	var out: Array[PackedVector3Array] = []
	if float(m["lid"]["rise"]) < 1.2:
		return out  # (a step: the walls under it will do)
	var made := lid_of(m, false)
	var kind: String = m["lid"]["kind"]
	if kind == "gables" or kind.begins_with("saw"):
		# (Of these each hump has twelve points to itself: _gable() and _saw() lay them down in turn.)
		var points: PackedVector3Array = made[0 if kind == "gables" else 2][0]
		for k in range(0, points.size(), 12):
			out.append(points.slice(k, k + 12))
	else:
		# (One slope alone is as flat as a sheet: with the walls under it there is something of it.)
		out.append(made[0][0] + made[2][0])
	return out


static func _hip(roof: Slopes, trim: Slopes, x: float, z: float, rise: float, eaves: float, near: bool) -> void:
	var hx := x * 0.5 + eaves
	var hz := z * 0.5 + eaves
	var pitch := rise / (minf(x, z) * 0.5)
	var low := THICK - eaves * pitch
	var top := low + pitch * minf(hx, hz)
	var a := Vector3(-hx, low, -hz)
	var b := Vector3(hx, low, -hz)
	var c := Vector3(hx, low, hz)
	var e := Vector3(-hx, low, hz)
	var p := Vector3(-maxf(hx - hz, 0.0), top, -maxf(hz - hx, 0.0))
	var q := Vector3(-p.x, top, -p.z)
	var wide := hx > hz + 0.01
	var deep := hz > hx + 0.01
	roof.add([a, b, q, p] if wide else [a, b, p], Vector3(0, 1, -1))
	roof.add([c, e, p, q] if wide else [c, e, q], Vector3(0, 1, 1))
	roof.add([e, a, p, q] if deep else [e, a, p], Vector3(-1, 1, 0))
	roof.add([b, c, q, p] if deep else [b, c, q], Vector3(1, 1, 0))
	if near:
		var down := Vector3(0, THICK, 0)
		trim.add([a - down, b - down, c - down, e - down], Vector3.DOWN)
		trim.edge(a, b, Vector3.FORWARD)
		trim.edge(b, c, Vector3.RIGHT)
		trim.edge(c, e, Vector3.BACK)
		trim.edge(e, a, Vector3.LEFT)


static func _gable(roof: Slopes, trim: Slopes, ends: Slopes, at: float, x: float, z: float, rise: float, eaves: float, near: bool) -> void:
	var half := x * 0.5
	var pitch := rise / half
	var hx := half + eaves
	var hz := z * 0.5 + eaves * 0.8
	var low := THICK - eaves * pitch
	var top := rise + THICK
	var down := Vector3(0, THICK, 0)
	for s: float in [-1.0, 1.0]:
		var a := Vector3(at + s * hx, low, -hz)
		var b := Vector3(at + s * hx, low, hz)
		var c := Vector3(at, top, hz)
		var e := Vector3(at, top, -hz)
		roof.add([a, b, c, e], Vector3(s * pitch, 1, 0))
		if near:
			trim.add([a - down, b - down, c - down, e - down], Vector3(-s * pitch, -1, 0))
			trim.edge(a, b, Vector3(s, 0, 0))
			trim.edge(a, e, Vector3.FORWARD)
			trim.edge(b, c, Vector3.BACK)
		ends.add([Vector3(at - half, 0, s * z * 0.5), Vector3(at + half, 0, s * z * 0.5), Vector3(at, rise, s * z * 0.5)], Vector3(0, 0, s))


static func _lean(roof: Slopes, trim: Slopes, ends: Slopes, s: float, x: float, z: float, rise: float, eaves: float, near: bool) -> void:
	var half := x * 0.5
	var pitch := rise / x
	var hx := half + eaves
	var hz := z * 0.5 + eaves
	var low := THICK - eaves * pitch
	var top := THICK + rise + eaves * pitch
	var a := Vector3(-s * hx, low, -hz)
	var b := Vector3(-s * hx, low, hz)
	var c := Vector3(s * hx, top, hz)
	var e := Vector3(s * hx, top, -hz)
	roof.add([a, b, c, e], Vector3(-s * pitch, 1, 0))
	if near:
		var down := Vector3(0, THICK, 0)
		trim.add([a - down, b - down, c - down, e - down], Vector3(s * pitch, -1, 0))
		trim.edge(a, b, Vector3(-s, 0, 0))
		trim.edge(b, c, Vector3.BACK)
		trim.edge(c, e, Vector3(s, 0, 0))
		trim.edge(e, a, Vector3.FORWARD)
	for end: float in [-0.5, 0.5]:
		ends.add([Vector3(-s * half, 0, end * z), Vector3(s * half, 0, end * z), Vector3(s * half, rise, end * z)], Vector3(0, 0, end))
	ends.add([Vector3(s * half, 0, -z * 0.5), Vector3(s * half, 0, z * 0.5), Vector3(s * half, rise, z * 0.5), Vector3(s * half, rise, -z * 0.5)], Vector3(s, 0, 0))


static func _arch(roof: Slopes, trim: Slopes, ends: Slopes, x: float, z: float, rise: float, eaves: float, near: bool) -> void:
	var steps := 8 if near else 5
	var hx := x * 0.5 + eaves
	var hz := z * 0.5 + eaves
	var past := 0.0
	for k in steps:
		var t := float(k) / steps * 2.0 - 1.0
		var u := float(k + 1) / steps * 2.0 - 1.0
		var p := Vector3(t * hx, rise * (1.0 - t * t) + THICK, 0)
		var q := Vector3(u * hx, rise * (1.0 - u * u) + THICK, 0)
		var up_p := Vector3(2.0 * t * rise / hx, 1, 0).normalized()
		var up_q := Vector3(2.0 * u * rise / hx, 1, 0).normalized()
		var on := past + p.distance_to(q)
		var back := Vector3(0, 0, hz)
		roof.v.append_array([p - back, q - back, q + back, p - back, q + back, p + back])
		roof.n.append_array([up_p, up_q, up_q, up_p, up_q, up_p])
		roof.uv.append_array([Vector2(-hz, past), Vector2(-hz, on), Vector2(hz, on), Vector2(-hz, past), Vector2(hz, on), Vector2(hz, past)])
		past = on
		var share := x * 0.5 / hx
		for end: float in [-0.5, 0.5]:
			if near:
				trim.edge(p + back * signf(end), q + back * signf(end), Vector3(0, 0, end))
			ends.add([Vector3(0, 0, end * z), Vector3(p.x * share, p.y - THICK, end * z), Vector3(q.x * share, q.y - THICK, end * z)], Vector3(0, 0, end))


static func _saw(roof: Slopes, ends: Slopes, x: float, z: float, rise: float, teeth: int) -> void:
	var half := x * 0.5
	var deep := z / teeth
	for k in teeth:
		var from := k * deep - z * 0.5
		var to := from + deep
		roof.add([Vector3(-half - 0.2, rise + THICK, from - 0.25), Vector3(half + 0.2, rise + THICK, from - 0.25), Vector3(half + 0.2, 0.06, to), Vector3(-half - 0.2, 0.06, to)], Vector3(0, deep, rise))
		ends.add([Vector3(-half, 0, from), Vector3(half, 0, from), Vector3(half, rise, from), Vector3(-half, rise, from)], Vector3.FORWARD)
		for s: float in [-1.0, 1.0]:
			ends.add([Vector3(s * half, 0, from), Vector3(s * half, 0, to), Vector3(s * half, rise, from)], Vector3(s, 0, 0))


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


## One mass as it is seen from near by: its walls, and a parapet round its roof.
static func _walls(kit: RefCounted, m: Dictionary, own: int, trim := WHITE, parapet := 0.7) -> void:
	var size: Vector3 = m["size"]
	kit.put_face(walls_of(m), _on(m["at"]), m["color"], m["look"], own)
	if parapet > 0.0:
		kit.put(CityShapes.extrude(outline(m, 0.12), 0.0, parapet, true, true), _on(m["at"] + Vector3(0, size.y - 0.2, 0)), trim)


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


## Water on four legs.
static func _roof_tank() -> Array:
	var parts := [_part("drum", Vector3(2.5, 2.2, 2.5), Vector3(0, 2.7, 0), Color("b98a5e")), _part("cone", Vector3(2.9, 0.9, 2.9), Vector3(0, 4.25, 0), Color("6e6258"))]
	for y: float in [1.9, 2.7, 3.5]:
		parts.append(_part("drum", Vector3(2.58, 0.09, 2.58), Vector3(0, y, 0), IRON))
	for x: float in [-0.8, 0.8]:
		for z: float in [-0.8, 0.8]:
			parts.append(_part("box", Vector3(0.14, 1.7, 0.14), Vector3(x, 0.8, z), IRON))
	return parts


static func _sun_panels() -> Array:
	var parts := [_part("box", Vector3(1.9, 0.06, 1.5), Vector3(0, 0.42, 0), Color("1f2f4d"), Vector3(-18, 0, 0)), _part("box", Vector3(1.8, 0.5, 0.05), Vector3(0, 0.3, 0.6), Color("9aa0a6"))]
	for x: float in [-0.32, 0.32]:
		parts.append(_part("box", Vector3(0.03, 0.07, 1.5), Vector3(x, 0.43, 0), Color("c4ccd4"), Vector3(-18, 0, 0)))
	return parts
