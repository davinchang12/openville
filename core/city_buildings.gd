extends RefCounted
## The bigger buildings of a city's districts, and the things you steer by. What a lot of
## the city (core/city_lots.gd) holds is said here twice:
##   masses(lot)     its big boxes: what is solid, what throws the shadow, and all there is
##                   of it from far away
##   build(kit, lot) what it looks like up close
## A lot's own space is a shophouse's: its front on z = 0 facing -Z, middled on x = 0,
## standing on y = 0, going back along +z.
##
## (`lot["own"]` seeds its dice; what both have to agree on is drawn first, or goes by it.)
##
## A mass: {size, at (the middle of its foot), color, look (of its windows, see
## core/facade.gdshaderinc), bay and floor (how wide and tall one window's share of the wall
## is), hip (how high a roof rises on it), roof (that roof's color), solid}, and for a few
## `tall` (how high it is solid, where that is not its own height) or `shape` (what it looks
## like from afar, where that is no box).

const CityShapes := preload("res://core/city_shapes.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")
const Shophouse := preload("res://core/shophouse.gd")
const SideWall := preload("res://core/side_wall.gd")
const Facade := preload("res://core/facade.gd")
const Posters := preload("res://core/posters.gd")
const MAIN := 0
const FINE := 1

const WHITE := Color("f6f3ea")
const IRON := Color("2f3136")
const GLASS := Color("4f7288")
const LEAF := Color("4c8a3d")
const POOL := Color("4fc4dc")
const PAVING := Color("cfc6b6")
const TILES := [Color("b9623f"), Color("a4543a"), Color("8a5a48"), Color("6e7378")]
const TOWER_GLASS := [Color("7fb0c9"), Color("8fb9b4"), Color("a8b8c8"), Color("b9a27c"), Color("6f93b8")]
const STEEL := [Color("8fa3ad"), Color("b7b2a4"), Color("7f97a6"), Color("a67a5b"), Color("9aa68f")]
const BOXES := [Color("b4472f"), Color("2f6d9e"), Color("3c7d5a"), Color("d09a35"), Color("8a8f94"), Color("6a4a7a"), Color("c9c4b8")]
const NEON := [Color("ff4fa8"), Color("2fe6e0"), Color("ffb13d"), Color("a86bff"), Color("6dff9a")]

## How deep a drive-in bay is, how wide its door, and how high (m).
const BAY_DEPTH := 9.0
const BAY_DOOR := 5.0
const BAY_TALL := 3.6


static func dice_of(lot: Dictionary) -> RandomNumberGenerator:
	var own := RandomNumberGenerator.new()
	own.seed = int(lot["own"])
	return own


# --- The masses ---------------------------------------------------------------------------

static func mass(size: Vector3, at: Vector3, color: Color, look := 0, bay := 3.0, tall := 3.4) -> Dictionary:
	return {"size": size, "at": at, "color": color, "look": look, "bay": bay, "floor": tall, "hip": 0.0, "roof": color.lerp(Color("bdb6a8"), 0.6), "solid": true}


## Something that shines at night, seen from afar; up close build() makes it.
static func _shine(size: Vector3, at: Vector3, color: Color) -> Dictionary:
	var out := mass(size, at, color, 6)
	out["solid"] = false
	out["roof"] = color
	return out


## A circle standing upright, its middle `up` metres above the ground.
static func _circle(radius: float, up: float, steps: int, z := 0.0) -> PackedVector3Array:
	var out := PackedVector3Array()
	for k in steps + 1:
		out.append(Vector3(cos(TAU * k / steps) * radius, up + sin(TAU * k / steps) * radius, z))
	return out


static func masses(lot: Dictionary) -> Array:
	var w: float = lot["w"]
	var d: float = lot["d"]
	var tall: float = lot["tall"]
	var color: Color = lot["color"]
	match String(lot["kind"]):
		"shop", "hall":
			return [mass(Vector3(w, tall, d), Vector3(0, 0, d * 0.5), color, 1, 2.8, 3.5)]
		"tower":
			return [mass(Vector3(w, tall, d), Vector3(0, 0, d * 0.5), color.lerp(GLASS, 0.3), 3, 3.2, 3.2)]
		"hotel":
			return [mass(Vector3(w, tall, d - 0.6), Vector3(0, 0, d * 0.5 + 0.3), color, 3, 3.2, 3.3),
				_shine(Vector3(0.5, tall - 4.0, 0.4), Vector3(0, 4.0, 0.3), NEON[int(lot["own"]) % NEON.size()])]
		"office":
			return [mass(Vector3(w, tall, d - 0.5), Vector3(0, 0, d * 0.5 + 0.25), color, int(lot["look"]), 1.6 if int(lot["look"]) == 2 else 2.6, 3.7)]
		"skyscraper":
			return _skyscraper_masses(lot)
		"club":
			var neon: Color = NEON[int(lot["own"]) % NEON.size()]
			return [mass(Vector3(w, tall, d - 0.4), Vector3(0, 0, d * 0.5 + 0.2), color), _shine(Vector3(w - 3.0, 0.5, 0.3), Vector3(0, tall - 1.2, 0.1), neon),
				_shine(Vector3(minf(w - 4.0, 8.0), 1.4, 0.3), Vector3(0, 4.2, -0.2), neon)]
		"villa":
			return _villa_masses(lot)
		"warehouse":
			var shed := mass(Vector3(w, tall, d), Vector3(0, 0, d * 0.5), color, 5, 4.0, tall)
			shed["hip"] = w * 0.12
			shed["ridge"] = true
			return [shed]
		"workshop":
			return [mass(Vector3(w, tall, d), Vector3(0, 0, d * 0.5), color, 4, 2.6, 3.6)]
		"showroom":
			return [mass(Vector3(w, tall, d), Vector3(0, 0, d * 0.5), color, 2, 3.0, tall)]
		"bay":
			return _bay_masses(lot)
		"containers":
			return _stacks(lot)
		"crane":
			var out := []
			for x: float in [-8.0, 8.0]:
				for z: float in [1.0, 11.0]:
					out.append(mass(Vector3(1.3, 27, 1.3), Vector3(x, 0, z), color))
			for part: Array in [[Vector3(2.4, 1.6, 58), Vector3(0, 27, -14)], [Vector3(17.4, 1.4, 1.4), Vector3(0, 26, 1)], [Vector3(17.4, 1.4, 1.4), Vector3(0, 26, 11)], [Vector3(1.2, 14, 1.2), Vector3(0, 27, 2)]]:
				var hung := mass(part[0], part[1], color)
				hung["solid"] = false
				out.append(hung)
			out.append(_shine(Vector3.ONE * 0.9, Vector3(0, 29, -42), Color("ff3a2a")))
			return out
		"tank":
			return [mass(Vector3(w, tall, w), Vector3(0, 0, w * 0.5), color)]
		"spire":
			return _spire_masses(lot)
		"lighthouse":
			return [mass(Vector3(5, 26, 5), Vector3(0, 0, 0), WHITE), _shine(Vector3(3, 2.6, 3), Vector3(0, 26, 0), Color("ffe2a0"))]
		"chimney":
			return [mass(Vector3(3.4, 44, 3.4), Vector3(0, 0, 0), color)]
		"wheel":
			var rim := _shine(Vector3(42, 42, 3), Vector3(0, 4, 0), Color("ff9fd0"))
			rim["shape"] = CityShapes.keep(["far wheel"], func() -> Array: return CityShapes.tube(_circle(21.0, 25.0, 32), PackedFloat32Array([0.5])))
			return [mass(Vector3(12, 1.2, 8), Vector3.ZERO, PAVING), mass(Vector3(1.2, 26, 9), Vector3(0, 0, 0), WHITE), rim]
	return []


static func _skyscraper_masses(lot: Dictionary) -> Array:
	var w: float = lot["w"]
	var d: float = lot["d"]
	var tall: float = lot["tall"]
	var color: Color = lot["color"]
	var foot := 11.0
	var own := dice_of(lot)
	var base := mass(Vector3(w, foot, d), Vector3(0, 0, d * 0.5), WHITE.lerp(color, 0.25), 4, 3.0, 5.5)
	var out := [base]
	var tw := minf(w - 6.0, 27.0)
	var td := minf(d - 6.0, 25.0)
	var z := d * 0.5
	match int(lot["look"]):
		0:  # one shaft, two of its corners swept round
			out.append(mass(Vector3(tw, tall - foot, td), Vector3(0, foot, z), color, 2, 1.7, 3.8))
		1:  # stepping in as it goes up
			var up := foot
			for step: Array in [[0.5, 1.0], [0.3, 0.8], [0.2, 0.58]]:
				var rise := roundf((tall - foot) * float(step[0]) / 3.8) * 3.8
				out.append(mass(Vector3(tw * step[1], rise, td * step[1]), Vector3(0, up, z), color, 4, 2.4, 3.8))
				up += rise
		2:  # two slabs leaning on each other
			out.append(mass(Vector3(tw, tall - foot, td * 0.5), Vector3(0, foot, z - td * 0.25), color, 2, 1.7, 3.8))
			out.append(mass(Vector3(tw * 0.8, (tall - foot) * own.randf_range(0.72, 0.86), td * 0.5), Vector3(tw * 0.1, foot, z + td * 0.25), color.darkened(0.12), 2, 1.7, 3.8))
		_:  # a pair, one on each end of the block
			var each := minf(w * 0.5 - 5.0, 18.0)
			for side: float in [-1.0, 1.0]:
				var one := (tall - foot) * (1.0 if side < 0.0 else own.randf_range(0.66, 0.9))
				out.append(mass(Vector3(each, one, minf(td, 20.0)), Vector3(side * (w * 0.5 - each * 0.5 - 3.0), foot, z), color if side < 0.0 else color.lerp(WHITE, 0.25), 2 if side < 0.0 else 3, 1.8, 3.6))
	return out


static func _spire_masses(lot: Dictionary) -> Array:
	var color: Color = lot["color"]
	var out := [mass(Vector3(30, 9, 30), Vector3(0, 0, 0), WHITE, 4, 3.0, 4.5)]
	var up := 9.0
	for step: Array in [[24.0, 57.0], [20.0, 45.6], [15.5, 34.2], [10.0, 19.0]]:
		out.append(mass(Vector3(step[0], step[1], step[0]), Vector3(0, up, 0), color, 2, 1.6, 3.8))
		up += step[1]
	var mast := mass(Vector3(0.9, 28, 0.9), Vector3(0, up, 0), WHITE)
	mast["solid"] = false
	out.append(mast)
	out.append(_shine(Vector3.ONE * 1.6, Vector3(0, up + 27.0, 0), Color("ff3a2a")))
	return out


## A house in its garden: the lot's front is the pavement, the house stands back from it.
static func _villa_masses(lot: Dictionary) -> Array:
	var w: float = lot["w"]
	var own := dice_of(lot)
	var side := 1.0 if own.randf() < 0.5 else -1.0
	var modern := own.randf() < 0.45
	var color: Color = lot["color"]
	var tile: Color = TILES[own.randi() % TILES.size()]
	var floors := 2 if own.randf() < 0.6 else 1
	var wide := minf(w * 0.52, 9.6)
	var main := mass(Vector3(wide, floors * 3.1 + 0.3, 7.4), Vector3(-side * (w * 0.5 - wide * 0.5 - 1.6), 0, 7.6), color, 1, 3.1, 3.2)
	var wing_wide := minf(w - wide - 4.4, 6.4)
	var wing := mass(Vector3(wing_wide, 3.3, 6.0), main["at"] + Vector3(side * (wide + wing_wide) * 0.5, 0, 0.4), color.lerp(WHITE, 0.3) if modern else color, 1, 3.1, 3.3)
	for one: Dictionary in [main, wing]:
		one["hip"] = 0.0 if modern else minf(one["size"].x, one["size"].z) * 0.3
		one["roof"] = WHITE if modern else tile
	return [main, wing]


## Rows of containers, four high at most, with a lane between every other row.
static func _stacks(lot: Dictionary) -> Array:
	var own := dice_of(lot)
	var w: float = lot["w"]
	var d: float = lot["d"]
	var out := []
	var z := 1.4
	var row := 0
	while z + 2.5 < d:
		var x := -w * 0.5 + 3.2
		while x + 3.0 < w * 0.5:
			var high := own.randi_range(0, 4)
			for level in high:
				var one := mass(Vector3(6.06, 2.55, 2.44), Vector3(x, level * 2.6, z), BOXES[own.randi() % BOXES.size()])
				one["roof"] = (one["color"] as Color).lightened(0.12)
				one["solid"] = level == 0
				one["tall"] = high * 2.6
				out.append(one)
			x += 6.5
		row += 1
		z += 2.7 if row % 2 == 1 else 6.4
	return out


# --- A drive-in bay -------------------------------------------------------------------------

## Which side of the building the bay is on, and where the middle of its floor is.
static func bay_middle(lot: Dictionary) -> Vector3:
	return Vector3(-float(lot["w"]) * 0.5 + 0.4 + (BAY_DOOR + 1.2) * 0.5, 0, 4.4)


static func _bay_masses(lot: Dictionary) -> Array:
	var w: float = lot["w"]
	var d: float = lot["d"]
	var tall: float = lot["tall"]
	var color: Color = lot["color"]
	var middle := bay_middle(lot).x
	var room := BAY_DOOR + 1.2
	var left := middle - room * 0.5
	var out := [
		# Over the bay, behind it, the rest of the house beside it, and the wall on its far side.
		mass(Vector3(w, tall - BAY_TALL, d), Vector3(0, BAY_TALL, d * 0.5), color, 4, 2.8, tall - BAY_TALL),
		mass(Vector3(w, BAY_TALL, d - BAY_DEPTH), Vector3(0, 0, BAY_DEPTH + (d - BAY_DEPTH) * 0.5), color),
		mass(Vector3(w * 0.5 - middle - room * 0.5, BAY_TALL, BAY_DEPTH), Vector3((middle + room * 0.5 + w * 0.5) * 0.5, 0, BAY_DEPTH * 0.5), color),
		mass(Vector3(left + w * 0.5, BAY_TALL, BAY_DEPTH), Vector3((left - w * 0.5) * 0.5, 0, BAY_DEPTH * 0.5), color),
	]
	for side: float in [-1.0, 1.0]:  # (either side of the door)
		out.append(mass(Vector3(0.6, BAY_TALL, 0.3), Vector3(middle + side * (room * 0.5 - 0.3), 0, 0.15), color))
	return out


# --- Up close -------------------------------------------------------------------------------

static func build(kit: RefCounted, lot: Dictionary) -> void:
	var own := dice_of(lot)
	match String(lot["kind"]):
		"hotel": _hotel(kit, lot, own)
		"office": _office(kit, lot, own)
		"skyscraper": _skyscraper(kit, lot, own)
		"club": _club(kit, lot, own)
		"villa": _villa(kit, lot, own)
		"warehouse": _warehouse(kit, lot, own)
		"workshop": _workshop(kit, lot, own)
		"showroom": _showroom(kit, lot)
		"bay": _bay(kit, lot, own)
		"containers": _containers(kit, lot)
		"crane": _crane(kit, lot)
		"tank": _tank(kit, lot)
		"spire": _spire(kit, lot)
		"lighthouse": _lighthouse(kit)
		"chimney": _chimney(kit, lot)
		"wheel": _wheel(kit, own)


static func _box(kit: RefCounted, size: Vector3, at: Vector3, color: Color, kind := "paint", layer := MAIN, glow := Color.BLACK) -> void:
	kit.put(kit.unit("box"), Transform3D(Basis.from_scale(size), at), color, kind, layer, glow)


static func _on(at: Vector3) -> Transform3D:
	return Transform3D(Basis(), at)


## One mass as it is seen from near by: its walls, their corners as round as `radii` says,
## and a parapet round its roof.
static func _walls(kit: RefCounted, m: Dictionary, radii: Array, own: int, trim := WHITE, parapet := 0.7) -> void:
	var size: Vector3 = m["size"]
	var plan := CityShapes.plan(size.x, size.z, radii)
	var walls := CityShapes.walls(plan, 0.0, size.y, m["bay"], Vector2(0, maxf(1.0, roundf(size.y / float(m["floor"])))))
	kit.put_face(walls, _on(m["at"]), m["color"], m["look"], own)
	if parapet > 0.0:
		var grown := CityShapes.plan(size.x + 0.24, size.z + 0.24, radii)
		kit.put(CityShapes.extrude(grown, 0.0, parapet, true, true), _on(m["at"] + Vector3(0, size.y - 0.2, 0)), trim)


## Rounds of a thin ledge up a mass, one every so many metres.
static func _ledges(kit: RefCounted, m: Dictionary, radii: Array, every: float, out: float, thick: float, color: Color, from := 0.0) -> void:
	var size: Vector3 = m["size"]
	var ring := CityShapes.extrude(CityShapes.plan(size.x + out * 2.0, size.z + out * 2.0, radii), 0.0, thick, true, true)
	var y := from + every
	while y < size.y - 1.0:
		kit.put(ring, _on(m["at"] + Vector3(0, y - thick * 0.5, 0)), color)
		y += every


## A name in letters that shine, as wide as there is room for; `y` is their middle.
static func _name(kit: RefCounted, text: String, at: Vector3, room: float, size: int, color: Color, glow: Color) -> void:
	if text == "":
		return
	var words: Array = CityShapes.letters(text, size)
	var wide := 0.1
	for p: Vector3 in words[0]:
		wide = maxf(wide, absf(p.x) * 2.0)
	var scale := minf(1.0, room / wide)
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


## By the sea: a rounded front with a ledge over every floor, a fin up the middle with neon
## in it, its name on the canopy over the door.
static func _hotel(kit: RefCounted, lot: Dictionary, own: RandomNumberGenerator) -> void:
	var body: Dictionary = masses(lot)[0]
	var size: Vector3 = body["size"]
	var trim: Color = WHITE if (lot["color"] as Color).get_luminance() < 0.8 else kit.color_of("teal_dark")
	var neon: Color = NEON[int(lot["own"]) % NEON.size()]
	var r := minf(2.6, size.x * 0.2)
	var foot := 4.0
	var above := body.duplicate()
	above["size"] = Vector3(size.x, size.y - foot, size.z)
	above["at"] = (body["at"] as Vector3) + Vector3(0, foot, 0)
	_walls(kit, above, [r, r, 0.0, 0.0], own.randi() % 64, trim)
	_ledges(kit, above, [r, r, 0.0, 0.0], 3.3, 0.05, 0.16, trim)
	var lip := CityShapes.extrude(CityShapes.plan(size.x, 3.6, [r + 0.4, r + 0.4, 0.0, 0.0]), 0.0, 0.18, true, true)
	var y := foot + 3.3
	while y < size.y - 1.0:
		kit.put(lip, _on(Vector3(0, y - 0.2, 1.35)), trim)
		y += 3.3
	# The ground floor: columns, a terrace, the canopy.
	_box(kit, Vector3(size.x, foot, size.z - 1.6), Vector3(0, foot * 0.5, size.z * 0.5 + 1.0), lot["color"])
	_lobby(kit, size.x, foot, 1.15, 3.2, trim, Shophouse.LIT[0])
	var canopy := CityShapes.extrude(CityShapes.plan(size.x - 0.3, 3.0, [1.3, 1.3, 0.0, 0.0]), 0.0, 0.34, true, true)
	kit.put(canopy, _on(Vector3(0, foot - 0.34, 0.1)), trim)
	var edge := PackedVector3Array()
	for p: Vector2 in CityShapes.balcony_line(size.x - 0.3, 2.9, 1.3):
		edge.append(Vector3(p.x, 0, p.y))
	kit.put(CityShapes.tube(edge, PackedFloat32Array([0.05])), _on(Vector3(0, foot - 0.36, 1.5)), neon.lerp(Color.WHITE, 0.35), "light", MAIN, neon)
	_name(kit, lot["name"], Vector3(0, foot + 0.45, -1.1), size.x - 2.0, 96, IRON if trim == WHITE else WHITE, neon)
	# The fin, and what it carries over the roof.
	var x := own.randf_range(-0.12, 0.12) * size.x
	var fin := size.y + own.randf_range(2.6, 4.4)
	_box(kit, Vector3(1.7, fin - foot, 1.0), Vector3(x, foot + (fin - foot) * 0.5, 0.1), trim)
	for k in 3:
		_box(kit, Vector3(0.12, fin - foot - 1.0, 0.1), Vector3(x + (k - 1) * 0.5, foot + (fin - foot) * 0.5, -0.44), neon.lerp(Color.WHITE, 0.3), "light", MAIN, neon * (1.0 if k == 1 else 0.6))
	kit.put(kit.unit("ball"), Transform3D(Basis.from_scale(Vector3.ONE * 1.1), Vector3(x, fin + 0.5, 0.1)), trim)
	_box(kit, Vector3(size.x * 0.4, 2.4, size.z * 0.3), Vector3(size.x * 0.2, size.y + 1.4, size.z * 0.65), lot["color"])


static func _office(kit: RefCounted, lot: Dictionary, own: RandomNumberGenerator) -> void:
	var body: Dictionary = masses(lot)[0]
	var size: Vector3 = body["size"]
	var foot := 4.6
	var r := own.randf_range(0.2, 1.6)
	var above := body.duplicate()
	above["size"] = Vector3(size.x, size.y - foot, size.z)
	above["at"] = (body["at"] as Vector3) + Vector3(0, foot, 0)
	var trim: Color = WHITE.lerp(lot["color"], 0.3)
	_walls(kit, above, [r, r, 0.0, 0.0], own.randi() % 64, trim, 1.1)
	if int(lot["look"]) == 2:
		_ledges(kit, above, [r, r, 0.0, 0.0], 3.7 * 3.0, 0.1, 0.22, trim)
	else:
		for k in roundi(size.x / 5.2) + 1:
			var x := lerpf(-size.x * 0.5 + 0.3, size.x * 0.5 - 0.3, float(k) / roundi(size.x / 5.2))
			_box(kit, Vector3(0.5, size.y - foot, 0.5), Vector3(x, (size.y + foot) * 0.5, 0.3), trim)
	_box(kit, Vector3(size.x, foot, size.z - 1.2), Vector3(0, foot * 0.5, size.z * 0.5 + 0.85), trim.darkened(0.2))
	_lobby(kit, size.x, foot, 1.2, 4.0, trim, Shophouse.LIT[3])
	_box(kit, Vector3(4.4, 0.2, 2.6), Vector3(0, 3.1, -0.3), IRON, "plastic")
	_name(kit, lot["name"], Vector3(0, foot + 0.55, -0.12), size.x * 0.7, 72, WHITE, Color("cfe4ff"))
	_box(kit, Vector3(size.x * 0.42, 2.8, size.z * 0.36), Vector3(-size.x * 0.12, size.y + 1.8, size.z * 0.6), trim.darkened(0.1))
	_box(kit, Vector3(2.2, 1.4, 1.8), Vector3(size.x * 0.3, size.y + 1.2, size.z * 0.4), Color("bfc3c4"), "plastic")


## Glass from the roof of the shops at its foot to the crown. (The tallest take longer than
## a frame has: bit by bit, like the houses. The dice are thrown before, in their order.)
static func _skyscraper(kit: RefCounted, lot: Dictionary, own: RandomNumberGenerator) -> void:
	var all := masses(lot)
	var look := int(lot["look"])
	var base: Dictionary = all[0]
	var foot: Vector3 = base["size"]
	var trim: Color = WHITE.lerp(lot["color"], 0.2)
	var low := base.duplicate()
	low["size"] = Vector3(foot.x, foot.y - 5.0, foot.z)
	low["at"] = (base["at"] as Vector3) + Vector3(0, 5.0, 0)
	kit.in_turn(_walls.bind(kit, low, [2.4, 2.4, 2.4, 2.4], own.randi() % 64, trim))
	# All round at street level: glass between columns, and people's names for the place.
	for side in 4:
		var along := foot.x if side % 2 == 0 else foot.z
		var out := foot.z * 0.5 if side % 2 == 0 else foot.x * 0.5
		kit.push(_on(base["at"]) * Transform3D(Basis(Vector3.UP, -side * PI * 0.5), Vector3.ZERO) * _on(Vector3(0, 0, -out)))
		kit.in_turn(_skyscraper_side.bind(kit, lot, side, along, trim))
		kit.pop()
	_box(kit, Vector3(foot.x - 2.6, 5.0, foot.z - 2.6), (base["at"] as Vector3) + Vector3(0, 2.5, 0), trim.darkened(0.25))
	for i in range(1, all.size()):
		var shaft: Dictionary = all[i]
		var size: Vector3 = shaft["size"]
		var round_by := minf(size.x, size.z) * 0.5
		var radii := [round_by * 0.8, 0.8, round_by * 0.8, 0.8] if look == 0 else ([1.2, 1.2, 1.2, 1.2] if look != 3 else [round_by * 0.55, round_by * 0.55, round_by * 0.55, round_by * 0.55])
		kit.in_turn(_walls.bind(kit, shaft, radii, own.randi() % 64, trim, 1.2))
		kit.in_turn(_ledges.bind(kit, shaft, radii, 3.8 * (5.0 if look != 3 else 1.0), 0.12, 0.3, trim))
		var top: Vector3 = (shaft["at"] as Vector3) + Vector3(0, size.y, 0)
		if i == all.size() - 1 or look >= 2:
			# The crown: a screen round the machines, lit from below at night.
			var crown := CityShapes.plan(size.x * 0.72, size.z * 0.72, [1.0, 1.0, 1.0, 1.0])
			kit.put(CityShapes.extrude(crown, 0.0, 4.2), _on(top), lot["color"], "light", MAIN, Color("9fc4e8") * 0.35)
			kit.put(CityShapes.extrude(CityShapes.plan(size.x * 0.76, size.z * 0.76, [1.0, 1.0, 1.0, 1.0]), 4.2, 4.7, true, true), _on(top), trim)
	var last: Dictionary = all[1]
	var peak: Vector3 = (last["at"] as Vector3) + Vector3(0, last["size"].y + 4.6, 0) if look != 1 else (all[-1]["at"] as Vector3) + Vector3(0, all[-1]["size"].y + 4.6, 0)
	kit.segment(peak, peak + Vector3(0, 9, 0), 0.35, WHITE, "plastic")
	kit.put(kit.unit("ball"), Transform3D(Basis.from_scale(Vector3.ONE * 0.9), peak + Vector3(0, 9, 0)), Color("ff4a3a"), "light", MAIN, Color("ff2a1a"))


## One side of its shops, at street level.
static func _skyscraper_side(kit: RefCounted, lot: Dictionary, side: int, along: float, trim: Color) -> void:
	_lobby(kit, along - 2.6, 5.0, 1.2, 5.0, trim, Shophouse.LIT[side % Shophouse.LIT.size()])
	if side % 2 == 0:
		_box(kit, Vector3(7.0, 0.3, 3.4), Vector3(0, 3.9, -0.2), trim)
		_name(kit, lot["name"], Vector3(0, 6.2, -0.12), along * 0.5, 110, WHITE, Color("d9ecff"))


## Music behind a dark front: its name in a frame of neon, a marquee of bulbs over the door,
## slits of colored light.
## Where the front of a club stands, behind the line of the row (m).
const CLUB_FRONT := 0.4


## The ground floor of a building of this kind that one can walk into (core/room.gd): walls
## round an empty room, a front with a way in, and the floors above. What is solid too.
static func ground_floor(kit: RefCounted, lot: Dictionary) -> void:
	var size: Vector3 = masses(lot)[0]["size"]
	var room_h: float = kit.SHOP_ROOM_HEIGHT
	var wall: Color = lot["color"]
	kit.push(_on(Vector3(0, 0, CLUB_FRONT)))
	kit._hall_room(size.x, size.z, size.y, wall, false)
	var beside: float = (size.x - kit.SHOP_DOOR_WIDTH) * 0.5
	for side: float in [-1.0, 1.0]:
		kit.add("box", Vector3(beside, room_h, 0.22), Vector3(side * (size.x - beside) * 0.5, room_h * 0.5, 0.09), wall)  # (before the ends of the room's ceiling and walls)
		kit.add("box", Vector3(0.02, room_h, size.z), Vector3(side * size.x * 0.5, room_h * 0.5, size.z * 0.5), wall)  # (the room's own walls are lighter)
	kit.add("box", Vector3(kit.SHOP_DOOR_WIDTH, room_h - 2.65, 0.2), Vector3(0, (room_h + 2.65) * 0.5, 0.1), wall)
	var above := Vector3(size.x, size.y - room_h, size.z)
	kit.occluder(above, Vector3(0, room_h + above.y * 0.5, size.z * 0.5), 0.6)
	kit.put(kit.unit("box"), kit.sized(above * Vector3(0.98, 1.0, 0.98), Vector3(0, room_h + above.y * 0.5, size.z * 0.5)), Color.WHITE, "paint", kit.SHADE)
	kit.pop()


static func _club(kit: RefCounted, lot: Dictionary, own: RandomNumberGenerator) -> void:
	var body: Dictionary = masses(lot)[0]
	var size: Vector3 = body["size"]
	if lot.has("room"):
		body = body.duplicate()
		body["at"] = body["at"] + Vector3(0, kit.SHOP_ROOM_HEIGHT, 0)
		body["size"] = size - Vector3(0, kit.SHOP_ROOM_HEIGHT, 0)
	var neon: Color = NEON[int(lot["own"]) % NEON.size()]
	var other: Color = NEON[(NEON.find(neon) + 1 + own.randi() % 3) % NEON.size()]
	_walls(kit, body, [1.4, 1.4, 0.0, 0.0], 0, (lot["color"] as Color).lightened(0.15))
	var tube := func(from: Vector3, to: Vector3, color: Color) -> void:
		_box(kit, (to - from).abs() + Vector3.ONE * 0.09, (from + to) * 0.5, color.lerp(Color.WHITE, 0.3), "light", MAIN, color)
	# Lines of light round the front, floor by floor.
	for k in 3:
		var y := size.y - 0.55 - k * 0.32
		tube.call(Vector3(-size.x * 0.5 + 1.5, y, 0.12), Vector3(size.x * 0.5 - 1.5, y, 0.12), neon if k != 1 else other)
		if lot.get("corner", 0) != 0:
			var side := float(lot["corner"]) * (size.x * 0.5 + 0.04)
			tube.call(Vector3(side, y, 1.5), Vector3(side, y, size.z - 0.5), neon if k != 1 else other)
	if lot.get("corner", 0) != 0:
		_mural(kit, float(lot["corner"]), size, neon.lerp(Color("ff8a4a"), 0.35), other, own)
	var slits := roundi(size.x / 1.5)
	for k in slits:
		var x := lerpf(-size.x * 0.5 + 1.8, size.x * 0.5 - 1.8, (k + 0.5) / slits)
		if absf(x) > 2.6:
			_box(kit, Vector3(0.34, size.y * 0.32, 0.1), Vector3(x, size.y * 0.62, 0.16), other.darkened(0.4), "light", MAIN, other * (0.25 + 0.5 * own.randf()))
	# The name, framed.
	var board := Vector3(minf(size.x - 3.0, 9.0), 2.1, 0.35)
	var at := Vector3(0, 5.0, -0.25)
	_box(kit, board, at, Color("15131c"))
	for y: float in [-1.0, 1.0]:
		tube.call(at + Vector3(-board.x * 0.5, y * board.y * 0.5, -0.2), at + Vector3(board.x * 0.5, y * board.y * 0.5, -0.2), neon)
	for x: float in [-1.0, 1.0]:
		tube.call(at + Vector3(x * board.x * 0.5, -board.y * 0.5, -0.2), at + Vector3(x * board.x * 0.5, board.y * 0.5, -0.2), neon)
	_name(kit, lot["name"], at + Vector3(0, 0, -0.24), board.x - 0.8, 150, other.lerp(Color.WHITE, 0.4), other)
	# The marquee and the doors under it.
	kit.put(CityShapes.extrude(CityShapes.plan(6.4, 2.4, [0.9, 0.9, 0.0, 0.0]), 0.0, 0.4, true, true), _on(Vector3(0, 3.1, -0.9)), Color("23202c"))
	for k in 13:
		kit.put(kit.unit("bead"), Transform3D(Basis.from_scale(Vector3.ONE * 0.14), Vector3(lerpf(-2.9, 2.9, k / 12.0), 3.05, -1.95)), Color("ffe2a8"), "light", FINE, Color("ffd08a"))
	if lot.has("room"):
		for x: float in [-0.88, 0.88]:
			_box(kit, Vector3(0.14, 2.8, 0.5), Vector3(x, 1.4, 0.2), IRON, "plastic")
			tube.call(Vector3(x * 1.12, 0.1, -0.02), Vector3(x * 1.12, 2.8, -0.02), other)
	else:
		_box(kit, Vector3(3.2, 2.7, 0.12), Vector3(0, 1.35, 0.12), other.darkened(0.5), "light", MAIN, other * 0.5)
		for x: float in [-1.65, 0.0, 1.65]:
			_box(kit, Vector3(0.14, 2.8, 0.16), Vector3(x, 1.4, 0.06), IRON, "plastic")
	# What is on, and the rope for the queue.
	var films := String(lot.get("room", "")).contains("cinema") or String(lot["name"]).contains("PICTURES")
	var first := own.randi() % Posters.FILMS
	for side: float in [-1.0, 1.0]:
		var here := Vector3(side * (size.x * 0.5 - 2.4), 1.65, 0.0)
		_box(kit, Vector3(1.36, 2.02, 0.1), here + Vector3(0, 0, CLUB_FRONT - 0.05), IRON, "plastic", FINE)
		_box(kit, Vector3(1.0, 0.06, 0.2), here + Vector3(0, 1.08, CLUB_FRONT - 0.12), Color("ffe2a8"), "light", FINE, Color("ffd08a"))
		var bill := first + int(side > 0.0) if films else Posters.FILMS + (first + int(side > 0.0)) % (Posters.PRINTS.size() - Posters.FILMS)
		kit.put(Posters.sheet(kit, bill), _on(here + Vector3(0, 0, CLUB_FRONT - 0.11)) * Transform3D(Basis.from_scale(Vector3(1.9, 1.9, 1.0)), Vector3.ZERO), Color.WHITE, "light", FINE, Color("3a342c"))
		for z: float in [-0.7, -2.1]:
			kit.segment(Vector3(side * 2.4, 0, z), Vector3(side * 2.4, 0.95, z), 0.06, Color("c9b27a"), "plastic", FINE)
		kit.cable(Vector3(side * 2.4, 0.9, -0.7), Vector3(side * 2.4, 0.9, -2.1), 0.2, 0.05)


## A sun going down over the sea by night, painted on the wall round the corner of a club: it
## has no windows there, and half a street would look at bare plaster.
static func _mural(kit: RefCounted, side: float, size: Vector3, sun: Color, sea: Color, own: RandomNumberGenerator) -> void:
	var frame := Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(size.x * 0.5, 0, CLUB_FRONT)) if side > 0.0 else Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-size.x * 0.5, 0, CLUB_FRONT + size.z))
	var night := Color("2b2350")
	SideWall._sun_and_sea(Facade.new(kit, frame, size.z), 0.3, size.y - 1.5, [night, sun, sea.lerp(night, 0.35), Color("4a2f6b"), sea.lerp(night, 0.65)], own)


## A roof on a box: four slopes up to a ridge, with eaves. ridge: straight ends instead,
## the ridge along z.
static func hip_roof(size: Vector3, rise: float, eaves: float, ridge := false) -> Array:
	var x := size.x * 0.5 + eaves
	var z := size.z * 0.5 + eaves
	var a := Vector3(-x, 0, -z)
	var b := Vector3(x, 0, -z)
	var c := Vector3(x, 0, z)
	var e := Vector3(-x, 0, z)
	var top_a: Vector3
	var top_b: Vector3
	if ridge:
		top_a = Vector3(0, rise, -z)
		top_b = Vector3(0, rise, z)
	elif x > z:
		top_a = Vector3(-(x - z), rise, 0)
		top_b = Vector3(x - z, rise, 0)
	else:
		top_a = Vector3(0, rise, -(z - x))
		top_b = Vector3(0, rise, z - x)
	var sheet := CityShapes.Sheet.new()
	var slope := func(p: Array) -> void:
		var out: Vector3 = (p[2] - p[0]).cross(p[1] - p[0]).normalized()
		if out.y < 0.0:
			out = -out
		for k in range(2, p.size()):
			sheet.triangle(p[0], p[k - 1], p[k], out)
	if ridge or x <= z:
		slope.call([a, top_a, top_b, e])
		slope.call([b, c, top_b, top_a])
		slope.call([a, b, top_a])
		slope.call([e, top_b, c])
	else:
		slope.call([a, b, top_b, top_a])
		slope.call([e, top_a, top_b, c])
		slope.call([a, top_a, e])
		slope.call([b, c, top_b])
	return sheet.shape()


static func _villa(kit: RefCounted, lot: Dictionary, own: RandomNumberGenerator) -> void:
	var w: float = lot["w"]
	var d: float = lot["d"]
	var both := masses(lot)
	var main: Dictionary = both[0]
	var wing: Dictionary = both[1]
	var side := signf((wing["at"] as Vector3).x - (main["at"] as Vector3).x)
	var trim: Color = WHITE if (lot["color"] as Color).get_luminance() < 0.82 else Color("6c5a4a")
	for one: Dictionary in both:
		var size: Vector3 = one["size"]
		_box(kit, size, (one["at"] as Vector3) + Vector3(0, size.y * 0.5, 0), one["color"])
		var top: Vector3 = (one["at"] as Vector3) + Vector3(0, size.y, 0)
		if float(one["hip"]) > 0.0:
			_box(kit, Vector3(size.x + 1.0, 0.14, size.z + 1.0), top + Vector3(0, 0.02, 0), trim)
			kit.put(hip_roof(size, one["hip"], 0.55), _on(top + Vector3(0, 0.09, 0)), one["roof"])
		else:
			kit.put(CityShapes.extrude(CityShapes.plan(size.x + 0.9, size.z + 0.9, [0.4, 0.4, 0.4, 0.4]), -0.1, 0.3, true, true), _on(top), one["roof"])
	# Windows on every floor, a door under a porch, the garage in the wing.
	var size: Vector3 = main["size"]
	var front: float = (main["at"] as Vector3).z - size.z * 0.5
	var mx: float = (main["at"] as Vector3).x
	var door := mx + side * (size.x * 0.5 - 1.5)
	for f in int(size.y / 3.1):
		var y := f * 3.1 + 1.65
		for k in 2:
			var x := mx - side * (size.x * 0.5 - 1.7 - k * (size.x - 3.4) * (1.0 if f > 0 else 0.55))
			var glow: Color = Shophouse.LIT[own.randi() % 4] if own.randf() < 0.6 else Color("0a0a12")
			for face: Array in [[front - 0.05, 1.0], [front + size.z + 0.05, -1.0]]:
				_box(kit, Vector3(1.9, 1.5, 0.08), Vector3(x, y, face[0]), trim)
				kit.put(kit.unit("pane"), Transform3D(Basis(Vector3.UP, 0.0 if face[1] > 0.0 else PI) * Basis.from_scale(Vector3(1.66, 1.28, 1)), Vector3(x, y, float(face[0]) - 0.05 * float(face[1]))), GLASS, "window", MAIN, glow)
				_box(kit, Vector3(0.06, 1.28, 0.05), Vector3(x, y, float(face[0]) - 0.07 * float(face[1])), trim, "plastic", FINE)
	_box(kit, Vector3(1.1, 2.2, 0.1), Vector3(door, 1.1, front - 0.05), kit.color_of(kit.pick_own(own, "awning_colors", ["teal_dark"])) if own.randf() < 0.7 else Color("6b4a35"))
	kit.put(CityShapes.extrude(CityShapes.plan(2.8, 2.0, [0.5, 0.5, 0.0, 0.0]), 0.0, 0.16, true, true), _on(Vector3(door, 2.65, front - 0.9)), trim)
	for x: float in [-1.15, 1.15]:
		kit.put(kit.unit("drum"), Transform3D(Basis.from_scale(Vector3(0.18, 2.65, 0.18)), Vector3(door + x, 1.32, front - 1.65)), trim)
	kit.put(kit.unit("bead"), Transform3D(Basis.from_scale(Vector3.ONE * 0.22), Vector3(door - 0.8, 2.1, front - 0.2)), Color("ffe2a8"), "light", MAIN, Color("ffd08a"))
	var wing_at: Vector3 = wing["at"]
	var gate: float = wing_at.z - (wing["size"] as Vector3).z * 0.5
	var gate_wide := minf((wing["size"] as Vector3).x - 0.9, 4.6)
	_box(kit, Vector3(gate_wide, 2.3, 0.1), Vector3(wing_at.x, 1.15, gate - 0.04), Color("e4e1d8"))
	for k in 4:
		_box(kit, Vector3(gate_wide, 0.04, 0.04), Vector3(wing_at.x, 0.55 + k * 0.52, gate - 0.1), Color("b9b5aa"), "paint", FINE)
	# The garden: a lawn, a drive to the garage, a path to the door, a hedge round it.
	_box(kit, Vector3(w - 0.1, 0.05, d), Vector3(0, 0.02, d * 0.5), Color("6f9f4d"), "foliage")
	_box(kit, Vector3(gate_wide, 0.03, gate + 0.2), Vector3(wing_at.x, 0.055, gate * 0.5), PAVING)
	_box(kit, Vector3(1.3, 0.03, front), Vector3(door, 0.055, front * 0.5), PAVING.darkened(0.08))
	var hedge := LEAF.lerp(Color("35652f"), own.randf())
	var openings := [Vector2(wing_at.x - gate_wide * 0.5 - 0.2, wing_at.x + gate_wide * 0.5 + 0.2), Vector2(door - 0.9, door + 0.9)]
	openings.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.x < q.x)
	var from := -w * 0.5 + 0.35
	for gap: Vector2 in openings + [Vector2(w * 0.5 - 0.35, INF)]:
		if gap.x - from > 0.5:
			kit.put(CityShapes.keep(["hedge", snappedf(gap.x - from, 0.1)], func() -> Array: return CityShapes.extrude(CityShapes.plan(gap.x - from, 0.6, [0.2, 0.2, 0.2, 0.2], 2), 0.0, 0.95)), _on(Vector3((from + gap.x) * 0.5, 0, 0.45)), hedge, "foliage")
		from = maxf(from, gap.y)
	_box(kit, Vector3(0.5, 1.3, d - 1.0), Vector3(-w * 0.5 + 0.3, 0.65, d * 0.5 + 0.4), hedge, "foliage")
	_box(kit, Vector3(w - 0.4, 1.5, 0.5), Vector3(0, 0.75, d - 0.3), hedge, "foliage")
	# Behind the house, a pool with something to lie on, or a table under a parasol.
	var back := front + size.z
	var yard := d - back - 1.0
	if own.randf() < 0.65 and yard > 3.0:
		var pool := Vector2(minf(w - 6.0, own.randf_range(6.5, 9.0)), minf(yard - 1.2, 4.2))
		var middle := Vector3(own.randf_range(-1.0, 1.0), 0, back + 0.6 + yard * 0.5)
		kit.put(CityShapes.extrude(CityShapes.plan(pool.x + 1.6, pool.y + 1.0, [1.2, 1.2, 1.2, 1.2]), 0.0, 0.09), _on(middle), PAVING.lightened(0.2))
		kit.put(CityShapes.extrude(CityShapes.plan(pool.x, pool.y, [0.9, 0.9, 0.9, 0.9]), 0.0, 0.1), _on(middle), POOL, "light", MAIN, POOL * 0.35)
		for k in 2:
			_box(kit, Vector3(0.6, 0.28, 1.7), middle + Vector3(pool.x * 0.5 + 0.9, 0.2, k * 1.3 - 0.6), WHITE, "plastic", FINE)
	else:
		var table := Vector3(own.randf_range(-3.0, 3.0), 0, back + yard * 0.5 + 0.5)
		kit.segment(table, table + Vector3(0, 2.4, 0), 0.07, WHITE, "plastic")
		kit.put(kit.unit("cone"), Transform3D(Basis.from_scale(Vector3(2.8, 0.6, 2.8)), table + Vector3(0, 2.4, 0)), Shophouse.GOODS[own.randi() % Shophouse.GOODS.size()])
		kit.put(kit.unit("drum"), Transform3D(Basis.from_scale(Vector3(1.2, 0.07, 1.2)), table + Vector3(0, 0.75, 0)), WHITE, "plastic", FINE)
	for k in own.randi_range(3, 6):
		var at := Vector3(own.randf_range(-w * 0.5 + 1.2, w * 0.5 - 1.2), 0.4, own.randf_range(1.6, 2.8))
		if absf(at.x - door) > 1.4 and absf(at.x - wing_at.x) > gate_wide * 0.5 + 0.7:
			var s := own.randf_range(0.7, 1.2)
			kit.put(kit.unit("bush"), Transform3D(Basis.from_scale(Vector3(s, s * 0.8, s)), at), [LEAF, Color("e0567a"), Color("f2b23c"), Color("6da545")][k % 4], "foliage")
	_box(kit, Vector3(0.24, 0.3, 0.45), Vector3(door - side * 1.3, 1.1, 0.25), WHITE, "plastic", FINE)
	kit.segment(Vector3(door - side * 1.3, 0, 0.25), Vector3(door - side * 1.3, 1.0, 0.25), 0.07, IRON, "plastic", FINE)


static func _warehouse(kit: RefCounted, lot: Dictionary, own: RandomNumberGenerator) -> void:
	var body: Dictionary = masses(lot)[0]
	var size: Vector3 = body["size"]
	var trim: Color = (lot["color"] as Color).darkened(0.35)
	kit.in_turn(_walls.bind(kit, body, [0.0, 0.0, 0.0, 0.0], own.randi() % 64, trim, 0.0))
	# An arched roof, end to end, and the walls under it at either end.
	var arc := PackedVector2Array()
	var rise: float = body["hip"]
	for k in 9:
		var t := k / 8.0 * 2.0 - 1.0
		arc.append(Vector2(t * (size.x * 0.5 + 0.4), rise * (1.0 - t * t)))
	var sheet := CityShapes.Sheet.new()
	for k in arc.size() - 1:
		var p := arc[k]
		var q := arc[k + 1]
		var up_p := Vector3(p.x * 2.0 * rise / pow(size.x * 0.5, 2.0), 1, 0).normalized()
		var up_q := Vector3(q.x * 2.0 * rise / pow(size.x * 0.5, 2.0), 1, 0).normalized()
		var z := size.z * 0.5 + 0.4
		sheet.quad([Vector3(p.x, p.y, -z), Vector3(q.x, q.y, -z), Vector3(q.x, q.y, z), Vector3(p.x, p.y, z)], [up_p, up_q, up_q, up_p])
		for end: float in [-1.0, 1.0]:
			sheet.triangle(Vector3(0, 0, end * size.z * 0.5), Vector3(p.x, p.y, end * size.z * 0.5), Vector3(q.x, q.y, end * size.z * 0.5), Vector3(0, 0, end))
	kit.put(sheet.shape(), _on(Vector3(0, size.y, size.z * 0.5)), Color("a9adac").lerp(lot["color"], 0.25), "plastic")
	for k in int(size.z / 6.0):
		_box(kit, Vector3(1.4, 0.5, 1.4), Vector3(own.randf_range(-0.5, 0.5), size.y + rise + 0.15, 3.0 + k * 6.0), Color("d8dcdb"), "plastic")
	# Doors a lorry goes in at, a dock before them, their numbers over them.
	var doors := maxi(1, int(size.x / 7.0))
	for k in doors:
		var x := lerpf(-size.x * 0.5, size.x * 0.5, (k + 0.5) / doors)
		var leaf := Color("d3cfc2") if own.randf() < 0.6 else trim
		kit.in_turn(_warehouse_door.bind(kit, x, leaf, trim, "%d" % (own.randi() % 80 + 1)))
	_name(kit, lot["name"], Vector3(0, minf(size.y - 0.7, 6.8), -0.1), size.x * 0.8, 170, WHITE.lerp(lot["color"], 0.1), Color("3a3a36"))


static func _warehouse_door(kit: RefCounted, x: float, leaf: Color, trim: Color, number: String) -> void:
	_box(kit, Vector3(4.2, 4.0, 0.14), Vector3(x, 2.0, -0.05), leaf)
	for rib in 6:
		_box(kit, Vector3(4.2, 0.06, 0.05), Vector3(x, 0.5 + rib * 0.62, -0.14), trim, "paint", FINE)
	for side: float in [-1.0, 1.0]:
		_box(kit, Vector3(0.22, 1.0, 0.4), Vector3(x + side * 2.35, 0.5, -0.25), Color("e8b923"))
	_name(kit, number, Vector3(x, 4.8, -0.1), 2.0, 110, WHITE, Color("4a4a44"))
	kit.put(kit.unit("bead"), Transform3D(Basis.from_scale(Vector3(0.5, 0.24, 0.4)), Vector3(x, 5.5, -0.3)), Color("ffe2a8"), "light", MAIN, Color("ffd9a0"))


## A brick workshop under a roof of saw teeth, with north light in each.
static func _workshop(kit: RefCounted, lot: Dictionary, own: RandomNumberGenerator) -> void:
	var body: Dictionary = masses(lot)[0]
	var size: Vector3 = body["size"]
	var trim: Color = (lot["color"] as Color).lerp(WHITE, 0.55)
	_walls(kit, body, [0.0, 0.0, 0.0, 0.0], own.randi() % 64, trim, 0.0)
	var teeth := maxi(2, roundi(size.z / 4.5))
	var deep := size.z / teeth
	for k in teeth:
		var z := k * deep
		var tooth := CityShapes.keep(["tooth", snappedf(deep, 0.05), snappedf(size.x, 0.05)], func() -> Array:
			return CityShapes.sweep(PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.0, 2.1), Vector2(deep, 0.12), Vector2(deep, 0.0)]), PackedFloat32Array([-size.x * 0.5, size.x * 0.5])))
		kit.put(tooth, _on(Vector3(0, size.y, z)), Color("8d9295"), "plastic")
		kit.put(kit.unit("pane"), Transform3D(Basis.from_scale(Vector3(size.x - 0.6, 1.5, 1)), Vector3(0, size.y + 1.1, z - 0.04)), GLASS, "window", MAIN, Shophouse.LIT[k % 4] if own.randf() < 0.5 else Color("0a0a12"))
	for k in 3:
		_box(kit, Vector3(0.5, size.y, 0.3), Vector3((k - 1) * (size.x * 0.5 - 0.25), size.y * 0.5, -0.12), lot["color"])
	_box(kit, Vector3(size.x, 0.35, 0.5), Vector3(0, size.y - 0.1, -0.1), trim)
	var x := own.randf_range(-0.2, 0.2) * size.x
	_box(kit, Vector3(3.6, 3.2, 0.16), Vector3(x, 1.6, -0.08), kit.color_of(kit.pick_own(own, "awning_colors", ["teal_dark"])))
	for k in 3:
		_box(kit, Vector3(0.06, 3.1, 0.06), Vector3(x + (k - 1) * 1.2, 1.6, -0.18), IRON, "plastic", FINE)
	_box(kit, Vector3(size.x * 0.7, 1.0, 0.12), Vector3(0, 4.3, -0.12), IRON)
	_name(kit, lot["name"], Vector3(0, 4.3, -0.22), size.x * 0.62, 90, WHITE, Color("ffe9c4"))


static func _showroom(kit: RefCounted, lot: Dictionary) -> void:
	var w: float = lot["w"]
	var tall: float = lot["tall"]
	var d: float = lot["d"]
	var trim := WHITE
	_box(kit, Vector3(w, tall - 1.4, d - 2.2), Vector3(0, (tall - 1.4) * 0.5, d * 0.5 + 1.1), (lot["color"] as Color))
	_lobby(kit, w, tall - 1.2, 1.4, 4.2, trim, Color("f2e6c8"))
	kit.put(CityShapes.extrude(CityShapes.plan(w, d + 1.6, [2.4, 2.4, 0.0, 0.0]), 0.0, 1.3, true, true), _on(Vector3(0, tall - 1.3, d * 0.5 - 0.8)), trim)
	_box(kit, Vector3(w - 4.0, 0.14, 0.12), Vector3(0, tall - 1.15, -1.62), Color("9fd8ff"), "light", MAIN, Color("6fc4ff"))
	_name(kit, lot["name"], Vector3(0, tall - 0.62, -1.66), w * 0.7, 130, IRON, Color("bfe6ff"))
	# What it sells, turning its good side to the street.
	for k in 3:
		var x := (k - 1) * w * 0.3
		kit.put(CityShapes.extrude(CityShapes.circle(4.4, 20), 0.0, 0.12), _on(Vector3(x, 0, -0.1 + 1.0)), Color("d9d5ca"))


static func _bay(kit: RefCounted, lot: Dictionary, own: RandomNumberGenerator) -> void:
	var w: float = lot["w"]
	var d: float = lot["d"]
	var tall: float = lot["tall"]
	var color: Color = lot["color"]
	var middle := bay_middle(lot).x
	var room := BAY_DOOR + 1.2
	var accent: Color = kit.color_of(kit.pick_own(own, "awning_colors", ["awning_orange"]))
	for m: Dictionary in masses(lot):
		var size: Vector3 = m["size"]
		if int(m["look"]) > 0:
			_walls(kit, m, [0.0, 0.0, 0.0, 0.0], own.randi() % 64, WHITE)
		else:
			_box(kit, size, (m["at"] as Vector3) + Vector3(0, size.y * 0.5, 0), color)
	# Over the door: a shutter rolled up, a stripe, the name.
	_box(kit, Vector3(BAY_DOOR, 0.5, 0.5), Vector3(middle, BAY_TALL - 0.2, 0.35), Color("9ea3a8"), "plastic")
	_box(kit, Vector3(w, 0.9, 0.3), Vector3(0, BAY_TALL + 0.3, -0.1), accent)
	_name(kit, lot["name"], Vector3(0, BAY_TALL + 0.3, -0.27), w * 0.8, 105, WHITE, Color("ffe9c4"))
	# Inside: a clean floor with a pit's edge painted on it, lamps, shelves on the back wall.
	_box(kit, Vector3(room, 0.02, BAY_DEPTH), Vector3(middle, 0.01, BAY_DEPTH * 0.5), Color("8f8d88"))
	for side: float in [-1.0, 1.0]:
		_box(kit, Vector3(0.14, 0.012, 6.0), Vector3(middle + side * 1.5, 0.026, 4.4), Color("e8b923"))
		_box(kit, Vector3(0.18, 0.08, 5.0), Vector3(middle + side * 1.6, BAY_TALL - 0.08, 4.4), Color("f4f6ff"), "light", MAIN, Color("e6edff"))
	for k in 6:
		var x := middle + (k - 2.5) * 0.85
		kit.put(kit.unit("drum"), Transform3D(Basis.from_scale(Vector3(0.5, 0.75, 0.5)), Vector3(x, 0.4, BAY_DEPTH - 0.45)), BOXES[own.randi() % BOXES.size()], "plastic", FINE)
		kit.put(kit.unit("jar"), Transform3D(Basis.from_scale(Vector3(0.3, 0.36, 0.3)), Vector3(x, 1.75, BAY_DEPTH - 0.35)), NEON[own.randi() % NEON.size()], "plastic", FINE)
	_box(kit, Vector3(room - 0.6, 0.06, 0.5), Vector3(middle, 1.55, BAY_DEPTH - 0.3), Color("8a6f52"), "paint", FINE)
	# The office beside it.
	var x0 := middle + room * 0.5
	var wide := w * 0.5 - x0
	kit.put(kit.unit("pane"), Transform3D(Basis.from_scale(Vector3(wide - 1.6, 1.7, 1)), Vector3(x0 + wide * 0.5 - 0.35, 1.75, -0.06)), GLASS, "window", MAIN, Shophouse.LIT[0])
	_box(kit, Vector3(0.95, 2.2, 0.1), Vector3(w * 0.5 - 0.75, 1.1, -0.05), accent.darkened(0.2))


static func _containers(kit: RefCounted, lot: Dictionary) -> void:
	for m: Dictionary in _stacks(lot):
		var size: Vector3 = m["size"]
		var at: Vector3 = (m["at"] as Vector3) + Vector3(0, size.y * 0.5, 0)
		var color: Color = m["color"]
		_box(kit, size, at, color)
		kit.put(CityShapes.keep(["container"], _ribs), _on(at), color.darkened(0.16), "paint", FINE)


## Ribs along a container's sides, its frame, and the bars of its doors.
static func _ribs() -> Array:
	var parts := []
	var bar := func(size: Vector3, at: Vector3) -> void:
		parts.append([MeshBatcher.unit_arrays("box"), Transform3D(Basis.from_scale(size), at), Color.WHITE])
	for side: float in [-1.0, 1.0]:
		for k in 9:
			bar.call(Vector3(0.2, 2.25, 0.05), Vector3((k - 4) * 0.66, 0, side * 1.22))
			bar.call(Vector3(0.2, 0.04, 2.3), Vector3((k - 4) * 0.66, side * 1.28, 0))
	for k in 4:
		bar.call(Vector3(0.05, 2.25, 0.05), Vector3(3.05, 0, (k - 1.5) * 0.5))
	var all: Array = load("res://core/street_kit.gd").joined(parts)
	return [all[0], all[1]]


## A gantry on rails, its boom out over the water.
static func _crane(kit: RefCounted, lot: Dictionary) -> void:
	var color: Color = lot["color"]
	var far := WHITE
	for x: float in [-8.0, 8.0]:
		for z: float in [1.0, 11.0]:
			_box(kit, Vector3(1.1, 27, 1.1), Vector3(x, 13.5, z), color)
			_box(kit, Vector3(1.7, 1.2, 3.0), Vector3(x, 0.7, z), IRON, "plastic")
		kit.segment(Vector3(x, 4, 1), Vector3(x, 25, 11), 0.6, color, "paint")
		_box(kit, Vector3(0.9, 0.9, 10), Vector3(x, 4, 6), color)
		_box(kit, Vector3(1.0, 1.2, 12), Vector3(x, 26.5, 6), color)
	for z: float in [1.0, 11.0]:
		_box(kit, Vector3(17, 1.4, 1.1), Vector3(0, 26.7, z), color)
	# The boom: two beams with a lattice between, stayed from a mast.
	for x: float in [-1.5, 1.5]:
		_box(kit, Vector3(0.5, 1.4, 58), Vector3(x, 28, -14), color)
	for k in 15:
		var z := 14.0 - k * 4.0
		kit.segment(Vector3(-1.5, 28.5, z), Vector3(1.5, 28.5, z - 4.0), 0.22, far, "paint")
	kit.segment(Vector3(0, 27, 2), Vector3(0, 41, 2), 1.0, color, "paint")
	for z: float in [-40.0, -20.0, 14.0]:
		kit.segment(Vector3(0, 40.5, 2), Vector3(0, 28.6, z), 0.18, far, "paint")
	_box(kit, Vector3(2.4, 2.2, 2.6), Vector3(0, 26, -9), far)
	kit.put(kit.unit("pane"), Transform3D(Basis.from_scale(Vector3(2.0, 1.2, 1)), Vector3(0, 26, -10.36)), GLASS, "window", MAIN, Shophouse.LIT[0])
	for z: float in [-42.0, 2.0]:
		kit.put(kit.unit("ball"), Transform3D(Basis.from_scale(Vector3.ONE * 0.7), Vector3(0, 29.4 if z < 0.0 else 41.4, z)), Color("ff4a3a"), "light", MAIN, Color("ff2a1a"))


static func _tank(kit: RefCounted, lot: Dictionary) -> void:
	var w: float = lot["w"]
	var tall: float = lot["tall"]
	var at := Vector3(0, 0, w * 0.5)
	kit.put(CityShapes.extrude(CityShapes.circle(w, 24), 0.0, tall), _on(at), lot["color"], "plastic")
	kit.put(CityShapes.extrude(CityShapes.circle(w + 0.4, 24), 0.0, 0.3, true, true), _on(at + Vector3(0, tall - 0.2, 0)), (lot["color"] as Color).darkened(0.2))
	kit.put(CityShapes.extrude(CityShapes.circle(w + 0.12, 24), 0.0, 1.1, false), _on(at + Vector3(0, tall * 0.62, 0)), Color("2f6d9e"))
	for k in 8:  # a stair climbing round it
		var a := k * 0.28
		var p := at + Vector3(sin(a) * (w * 0.5 + 0.35), (k + 0.5) * tall / 8.0, -cos(a) * (w * 0.5 + 0.35))
		_box(kit, Vector3(0.7, 0.12, 0.7), p, IRON, "plastic", FINE)


## The tallest thing in the city: it narrows to a mast you can see from any street.
static func _spire(kit: RefCounted, lot: Dictionary) -> void:
	var all := masses(lot)
	for i in all.size() - 2:  # (the last two are what it comes down to from afar)
		var m: Dictionary = all[i]
		var size: Vector3 = m["size"]
		var r := size.x * (0.2 if i == 0 else 0.34)
		var radii := [r, r, r, r]
		kit.in_turn(_walls.bind(kit, m, radii, 11 + i, WHITE, 1.0))
		if i > 0:
			kit.in_turn(_ledges.bind(kit, m, radii, 19.0, 0.16, 0.35, WHITE))
			for side in 4:  # ribs up its rounded corners, lit at night
				var a := (side + 0.5) * PI * 0.5
				var p: Vector3 = (m["at"] as Vector3) + Vector3(cos(a), 0, sin(a)) * (sqrt(2.0) * (size.x * 0.5 - r) + r)
				_box(kit, Vector3(0.5, size.y, 0.5), p + Vector3(0, size.y * 0.5, 0), WHITE, "light", MAIN, Color("bfe0ff") * 0.5)
	for side in 4:
		kit.push(Transform3D(Basis(Vector3.UP, -side * PI * 0.5), Vector3.ZERO) * _on(Vector3(0, 0, -15)))
		_box(kit, Vector3(8, 0.4, 3.2), Vector3(0, 4.4, -1.2), WHITE)
		_box(kit, Vector3(5.0, 4.0, 0.2), Vector3(0, 2.0, -0.05), Color("b89a5e"), "light", MAIN, Color("ffd9a0") * 0.7)
		_name(kit, lot["name"], Vector3(0, 6.6, -0.12), 14.0, 130, IRON, Color("ffe9c4"))
		kit.pop()
	var top: Vector3 = all[-2]["at"]
	kit.put(CityShapes.tube(PackedVector3Array([top, top + Vector3(0, 4, 0), top + Vector3(0, 28, 0)]), PackedFloat32Array([2.4, 0.8, 0.12]), 8), Transform3D.IDENTITY, WHITE, "plastic")
	for y: float in [9.0, 18.0, 28.0]:
		kit.put(kit.unit("ball"), Transform3D(Basis.from_scale(Vector3.ONE * 1.1), top + Vector3(0, y, 0)), Color("ff4a3a"), "light", MAIN, Color("ff2a1a"))


static func _lighthouse(kit: RefCounted) -> void:
	var red := Color("c8382f")
	var foot := 0.0
	for k in 5:
		var low := lerpf(2.9, 1.9, k / 5.0)
		var high := lerpf(2.9, 1.9, (k + 1) / 5.0)
		kit.put(CityShapes.tube(PackedVector3Array([Vector3(0, foot, 0), Vector3(0, foot + 5.2, 0)]), PackedFloat32Array([low, high]), 16), Transform3D.IDENTITY, WHITE if k % 2 == 0 else red)
		foot += 5.2
	kit.put(CityShapes.extrude(CityShapes.circle(6.0, 16), 0.0, 0.3, true, true), _on(Vector3(0, 26, 0)), WHITE)
	var rail := PackedVector3Array()
	for k in 17:
		rail.append(Vector3(cos(TAU * k / 16.0) * 2.8, 27.3, sin(TAU * k / 16.0) * 2.8))
	kit.put(CityShapes.tube(rail, PackedFloat32Array([0.05])), Transform3D.IDENTITY, IRON, "plastic")
	kit.put(CityShapes.extrude(CityShapes.circle(3.2, 12), 0.0, 2.6), _on(Vector3(0, 26.3, 0)), Color("ffe9b0"), "light", MAIN, Color("ffe2a0") * 1.8)
	kit.put(kit.unit("cone"), Transform3D(Basis.from_scale(Vector3(4.4, 2.0, 4.4)), Vector3(0, 29.9, 0)), red)
	_box(kit, Vector3(1.2, 2.3, 0.3), Vector3(0, 1.15, -2.85), red)


static func _chimney(kit: RefCounted, lot: Dictionary) -> void:
	var color: Color = lot["color"]
	kit.put(CityShapes.tube(PackedVector3Array([Vector3.ZERO, Vector3(0, 4, 0), Vector3(0, 41, 0), Vector3(0, 42, 0), Vector3(0, 44, 0)]), PackedFloat32Array([2.4, 2.1, 1.3, 1.65, 1.6]), 14, true), Transform3D.IDENTITY, color)
	for y: float in [30.0, 34.0]:
		kit.put(CityShapes.extrude(CityShapes.circle(3.4 - (y - 30.0) * 0.06, 14), 0.0, 1.4, false), _on(Vector3(0, y, 0)), WHITE)
	# The name of the yard, down its side.
	for side: float in [-1.0, 1.0]:
		var turned := Basis(Vector3.UP, 0.0 if side < 0.0 else PI) * Basis(Vector3.FORWARD, PI * 0.5)
		kit.put(CityShapes.letters(lot["name"], 220), Transform3D(turned, Vector3(0, 19, side * 1.98)), WHITE)
	kit.put(kit.unit("ball"), Transform3D(Basis.from_scale(Vector3.ONE * 0.7), Vector3(0, 44.6, 0)), Color("ff4a3a"), "light", MAIN, Color("ff2a1a"))


## The big wheel: a rim, spokes, cabins in every color, bulbs all the way round.
static func _wheel(kit: RefCounted, own: RandomNumberGenerator) -> void:
	const RADIUS := 21.0
	const HUB := 25.0
	const CABINS := 20
	kit.put(CityShapes.extrude(CityShapes.plan(12, 8, [1.5, 1.5, 1.5, 1.5]), 0.0, 1.2), Transform3D.IDENTITY, PAVING.lightened(0.15))
	for z: float in [-3.4, 3.4]:
		for x: float in [-7.0, 7.0]:
			kit.segment(Vector3(x, 0, z * 1.4), Vector3(0, HUB, z * 0.55), 0.9, WHITE, "plastic")
	kit.segment(Vector3(0, HUB, -2.4), Vector3(0, HUB, 2.4), 1.8, Color("2ea3a0"), "plastic")
	var turn := own.randf() * TAU
	for z: float in [-1.5, 1.5]:
		kit.put(CityShapes.tube(_circle(RADIUS, HUB, 48, z), PackedFloat32Array([0.22]), 5), Transform3D.IDENTITY, WHITE, "plastic")
		kit.put(CityShapes.tube(_circle(RADIUS - 0.5, HUB, 48, z), PackedFloat32Array([0.09])), Transform3D.IDENTITY, Color("ffd6ee"), "light", MAIN, Color("ff6fc0"))
	for k in CABINS:
		var a := turn + TAU * k / CABINS
		var out := Vector3(cos(a), sin(a), 0)
		var at := Vector3(0, HUB, 0) + out * RADIUS
		for z: float in [-1.5, 1.5]:
			kit.segment(Vector3(0, HUB, z), at + Vector3(0, 0, z), 0.1, WHITE, "plastic")
		kit.segment(at + Vector3(0, 0, -1.5), at + Vector3(0, 0, 1.5), 0.2, IRON, "plastic")
		var color: Color = Shophouse.GOODS[k % Shophouse.GOODS.size()]
		kit.put(kit.unit("ball"), Transform3D(Basis.from_scale(Vector3(2.4, 2.5, 2.2)), at + Vector3(0, -1.6, 0)), color)
		kit.put(kit.unit("ball"), Transform3D(Basis.from_scale(Vector3(2.48, 1.1, 2.28)), at + Vector3(0, -1.35, 0)), GLASS, "window", MAIN, Shophouse.LIT[k % 4])
