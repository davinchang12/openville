extends RefCounted
## Leaves, and what lies on the ground, drawn once at the start, a stroke at a time: single
## leaves, needles and blades of grass, laid over each other in many directions.
##
## A crown (core/plants.gd, CityShapes.crown()) is not modelled leaf by leaf. It is a dark, small
## core with sprays of leaves set round it, each two triangles with a picture of a few dozen leaves
## on them. The graphics card turns a spray to the eye, its tips out of the crown
## (leaves.gdshaderinc), so that a tree's edge is leaves from wherever you look, and there is sky
## between them.
##
## Which corner of which picture a vertex of a spray is, is in its UV, and how far the spray
## reaches in the whole part of UV.y (STEP each; 0: not a spray, but bark or a plain leaf).

## The sheet of leaves: four pictures side by side, beside them four of what they are together from
## afar (AFAR and the picture's own number: a whole lobe of a crown, light on top; for needles, which
## are seen one tuft at a time from anywhere, bare TWIGS instead), under them two strips of bark that repeat
## sideways, and last a line of one plain tone, with nothing between them: from afar what lies side by
## side runs together. Red is how light it is, green whether there is any.
enum { BROAD, SMALL, NEEDLES, FEATHERS, AFAR, TWIGS = 6 }
const CELL := 128
const CELLS := 8
const SHEET := Vector2i(CELL * CELLS, 256)
const BARK := 512  # points until it repeats
const FURROWED := Vector2(0.58, 0.73)
const RINGED := Vector2(0.77, 0.9)
const PLAIN := Vector2(0.5, 0.9375)
const STEP := 1.0 / 16.0
## A picture's leaves reach out to about this much of half its side.
const FILLS := 0.9
## Points of the ground's sheet to a side.
const GROUND := 256
const NOTHING := Color(0.5, 0.5, 0.5, 0.0)

static var _sheet: ImageTexture
static var _ground: ImageTexture


# --- The sheets -----------------------------------------------------------------------------------

## One leaf in sixteen directions, in every size and tone somebody asked for.
class Stamp:
	const TONES := 10.0
	const SIZES := 6.0
	var _turned: Array[Image] = []
	var _known: Dictionary = {}

	## So long and wide (points). rib: how dark the line down its middle is; fold: how much lighter
	## one half of it is than the other.
	func _init(long: float, wide: float, rib: float, fold: float) -> void:
		var quarter: Array[Image] = []
		for k in 4:
			quarter.append(_drawn(long, wide, k * PI / 8.0, rib, fold))
		for k in 16:
			var one: Image = quarter[k % 4].duplicate()
			for turn in k / 4:
				one.rotate_90(CLOCKWISE)
			_turned.append(one)

	static func _drawn(long: float, wide: float, turn: float, rib: float, fold: float) -> Image:
		var n := ceili(long) + 2
		var bytes := PackedByteArray()
		bytes.resize(n * n * 2)
		var along := Vector2.from_angle(turn)
		for y in n:
			for x in n:
				var i := (y * n + x) * 2
				bytes[i] = 150
				var at := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5)
				var a := at.dot(along) / long + 0.5
				if a <= 0.0 or a >= 1.0:
					continue
				var b := along.cross(at)
				var edge := sin(PI * pow(a, 0.75)) * wide * 0.5 - absf(b) + 0.5
				if edge <= 0.0:
					continue
				var tone := 0.64 + 0.24 * a + (fold if b > 0.0 else -fold) * 0.4 - (rib if absf(b) < 0.7 else 0.0)
				bytes[i] = clampi(int(tone * 255.0), 0, 255)
				bytes[i + 1] = int(minf(edge, 1.0) * 255.0)
		return Image.create_from_data(n, n, false, Image.FORMAT_LA8, bytes)

	func of(way: float, size: float, tone: float) -> Image:
		var k := posmod(roundi(way * 8.0 / PI), 16)
		var s := maxi(roundi(size * SIZES), 1)
		var t := maxi(roundi(tone * TONES), 1)
		var key := (k * 64 + s) * 64 + t
		var known: Variant = _known.get(key)
		if known == null:
			var one: Image = _turned[k].duplicate()
			var n := maxi(roundi(one.get_width() * s / SIZES), 2)
			one.resize(n, n, Image.INTERPOLATE_BILINEAR)
			one.adjust_bcs(t / TONES * 1.25, 1.0, 1.0)
			_known[key] = one
			known = one
		return known


static func sheet() -> Texture2D:
	if _sheet == null:
		var all := Image.create_empty(SHEET.x, SHEET.y, false, Image.FORMAT_LA8)
		all.fill(NOTHING)
		var dice := RandomNumberGenerator.new()
		dice.seed = 4127
		var needle := Stamp.new(26.0, 3.4, 0.0, 0.15)
		var cells: Array[Image] = [_spray(dice, Stamp.new(33.6, 16.2, 0.12, 0.22), 46, 55.0), _spray(dice, Stamp.new(20.4, 10.2, 0.12, 0.2), 118, 62.0),
			_tufts(dice, needle), _fronds(dice, needle)]
		for which: int in [BROAD, SMALL, NEEDLES, FEATHERS]:
			cells.append(_lobe(dice, cells[which]) if which != NEEDLES else _twigs(dice))
		for k in cells.size():
			all.blit_rect(cells[k], Rect2i(3, 3, CELL - 6, CELL - 6), Vector2i(k * CELL + 3, 3))
		var furrowed := _bark(Vector2i(BARK, 16), 0.06)
		var ringed := _bark(Vector2i(64, 64), 0.09)
		for x in range(0, SHEET.x, BARK):
			all.blit_rect(furrowed, Rect2i(0, 0, BARK, 48), Vector2i(x, 144))
			all.blit_rect(ringed, Rect2i(0, 0, BARK, 42), Vector2i(x, 193))
		all.fill_rect(Rect2i(0, 237, SHEET.x, 6), Color(0.55, 0.55, 0.55))
		var out := Image.create_from_data(SHEET.x, SHEET.y, false, Image.FORMAT_RG8, all.get_data())
		out.generate_mipmaps()
		_sheet = ImageTexture.create_from_image(out)
	return _sheet


static func _blank() -> Image:
	var out := Image.create_empty(CELL, CELL, false, Image.FORMAT_LA8)
	out.fill(NOTHING)
	return out


static func _lay(on: Image, what: Image, x: float, y: float) -> void:
	var size := what.get_size()
	on.blend_rect(what, Rect2i(Vector2i.ZERO, size), Vector2i(roundi(x - size.x * 0.5), roundi(y - size.y * 0.5)))


## A handful of twigs' ends seen from outside the crown: the outer leaves first, dark, and over them
## those that stand nearer to you.
static func _spray(dice: RandomNumberGenerator, leaf: Stamp, many: int, reach: float) -> Image:
	var out := _blank()
	var own := dice.randf() * TAU
	for k in many:
		var share := (k + 0.5) / many
		var turn := k * 2.39996 + dice.randf_range(-0.35, 0.35)
		# (In three lobes: a round one would be seen for what it is.)
		var far := reach * (0.8 + 0.2 * sin(turn * 3.0 + own)) * sqrt(1.0 - share) * dice.randf_range(0.86, 1.04)
		var way := Vector2(cos(turn), sin(turn) - 0.35).angle() + dice.randf_range(-0.6, 0.6)
		_lay(out, leaf.of(way, dice.randf_range(0.8, 1.15), 0.4 + 0.5 * share + dice.randf_range(-0.12, 0.12)), CELL * 0.5 + cos(turn) * far, CELL * 0.51 + sin(turn) * far * 0.95)
	return out


## Of a pine: needles in tufts, each tuft at the end of its twig.
static func _tufts(dice: RandomNumberGenerator, needle: Stamp) -> Image:
	const TUFTS := 16
	const RAYS := 12
	var out := _blank()
	for k in TUFTS:
		var share := (k + 0.5) / TUFTS
		var turn := k * 2.39996
		var far := 40.0 * sqrt(1.0 - share * 0.95)
		var foot := Vector2(CELL * 0.5 + cos(turn) * far, CELL * 0.53 + sin(turn) * far * 0.8)
		var head := Vector2(cos(turn), sin(turn) * 0.5 - 1.0).angle()
		for n in RAYS:
			var way := head + (float(n) / (RAYS - 1) - 0.5) * 3.6 + dice.randf_range(-0.08, 0.08)
			var size := dice.randf_range(0.8, 1.05)
			var tip := foot + Vector2.from_angle(way) * 13.0 * size
			_lay(out, needle.of(way, size, 0.42 + 0.45 * share + dice.randf_range(-0.12, 0.12)), tip.x, tip.y)
	return out


## Of a cypress or a palm: a few feathers from one stalk, spread like a hand.
static func _fronds(dice: RandomNumberGenerator, leaflet: Stamp) -> Image:
	const FRONDS := 8
	const PAIRS := 12
	var out := _blank()
	for f in FRONDS:
		var share := (f + 0.5) / FRONDS
		var side := -1.0 if f % 2 else 1.0
		var way := -PI * 0.5 + side * (1.0 - share) * 1.75 + dice.randf_range(-0.1, 0.1)
		var foot := Vector2(CELL * 0.5 + dice.randf_range(-5.0, 5.0), 96.0 - share * 14.0)
		var long := 66.0 * dice.randf_range(0.85, 1.0) * (0.75 + 0.25 * (1.0 - 0.5 * (1.0 - share)))
		for k in PAIRS:
			var s := (k + 0.5) / PAIRS
			var at := foot + Vector2.from_angle(way) * long * s + Vector2(0, s * s * long * 0.18)
			for hand: float in [-1.0, 1.0]:
				var to := way + side * s * s * 0.55 + hand * 0.85
				var size := maxf(0.82 * sin(PI * (0.18 + 0.75 * s)), 0.17)
				var tip := at + Vector2.from_angle(to) * 11.5 * size
				_lay(out, leaflet.of(to, size, 0.42 + 0.42 * share + 0.14 * s), tip.x, tip.y)
	return out


## Many sprays as one from afar, each with its tips outward: the lower ones darker, as they are lit.
static func _lobe(dice: RandomNumberGenerator, spray: Image) -> Image:
	const MANY := 14
	var small: Image = spray.duplicate()
	small.resize(58, 58, Image.INTERPOLATE_BILINEAR)
	var turned: Array[Image] = [small]
	for k in 3:
		var next: Image = turned[k].duplicate()
		next.rotate_90(CLOCKWISE)
		turned.append(next)
	var out := _blank()
	for k in MANY:
		var share := (k + 0.5) / MANY
		var turn := k * 2.39996 + dice.randf_range(-0.2, 0.2)
		var at := Vector2.from_angle(turn) * 36.0 * sqrt(1.0 - share * 0.96)
		var one: Image = turned[posmod(roundi(turn / (PI * 0.5)) + 1, 4)].duplicate()
		one.adjust_bcs(clampf(0.88 - at.y / 36.0 * 0.32 + dice.randf_range(-0.27, 0.27), 0.4, 1.4), 1.0, 1.0)
		_lay(out, one, CELL * 0.5 + at.x, CELL * 0.5 + at.y)
	return out


## What branches of a dead tree part into, to both sides of its stem.
static func _twigs(dice: RandomNumberGenerator) -> Image:
	var twig := Stamp.new(26.0, 3.2, 0.0, 0.1)
	var out := _blank()
	for k in 7:
		var side := -1.0 if k % 2 else 1.0
		var at := Vector2(CELL * 0.5, 112.0 - k * 13.5)
		var way := -PI * 0.5 + side * dice.randf_range(0.75, 1.15)
		for part in 4 - k / 3:
			var size := 0.95 - 0.17 * part
			for fork: float in ([0.0] if part == 0 else [0.0, side * -0.75]):
				_lay(out, twig.of(way + fork, size if fork == 0.0 else size * 0.7, 0.75), at.x + cos(way + fork) * 11.0 * size, at.y + sin(way + fork) * 11.0 * size)
			at += Vector2.from_angle(way) * 20.0 * size
			way = lerpf(way, -PI * 0.5, 0.25) + dice.randf_range(-0.2, 0.2)
	return out


## A strip of it, from a small picture drawn out: up the trunk, or round it.
static func _bark(from: Vector2i, frequency: float) -> Image:
	var noise := FastNoiseLite.new()
	noise.seed = 31
	noise.frequency = frequency
	noise.fractal_octaves = 3
	var out := noise.get_seamless_image(from.x, from.y)
	out.resize(BARK, 64, Image.INTERPOLATE_CUBIC)
	out.convert(Image.FORMAT_LA8)
	return out


## What lies on the ground, some two metres of it that repeat without a seam. Red: grass, the blades
## of it that stand higher the lighter. Green: fallen leaves, each of one tone of its own (or none, 0):
## whoever wants half as many takes those over a half. Blue: grit and pebbles.
static func ground() -> Texture2D:
	if _ground == null:
		var dice := RandomNumberGenerator.new()
		dice.seed = 77
		var blade := Stamp.new(18.0, 2.5, 0.0, 0.1)
		var grass := _bare(0.26)
		const TUFTS := 400
		for k in TUFTS:
			var at := Vector2(dice.randf(), dice.randf()) * GROUND
			var lean := dice.randf() * TAU
			for n in 5:
				var way := lean + (n - 2) * 0.34 + dice.randf_range(-0.2, 0.2)
				var size := dice.randf_range(0.5, 1.05)
				_strew(grass, blade.of(way, size, 0.3 + 0.56 * k / TUFTS + dice.randf_range(-0.1, 0.14)), at + Vector2.from_angle(way) * 9.0 * size)
		var leaf := Stamp.new(13.0, 6.4, 0.08, 0.12)
		var litter := _bare(0.0)
		const LEAVES := 760
		for k in LEAVES:
			_strew(litter, leaf.of(dice.randf() * TAU, dice.randf_range(0.62, 1.1), 0.14 + 0.86 * k / LEAVES), Vector2(dice.randf(), dice.randf()) * GROUND)
		var pebble := Stamp.new(7.0, 6.6, 0.0, 0.3)
		var grit := _bare(0.36)
		const STONES := 700
		for k in STONES:
			var size := dice.randf()
			_strew(grit, pebble.of(dice.randf() * TAU, 0.45 + 0.65 * size * size, 0.28 + 0.6 * k / STONES + dice.randf_range(-0.1, 0.1)), Vector2(dice.randf(), dice.randf()) * GROUND)
		var out := three(grass, litter, grit)
		out.generate_mipmaps()
		_ground = ImageTexture.create_from_image(out)
	return _ground


static func _bare(tone: float) -> Image:
	var out := Image.create_empty(GROUND, GROUND, false, Image.FORMAT_LA8)
	out.fill(Color(tone, tone, tone))
	return out


## What runs out over one edge comes in at the other.
static func _strew(on: Image, what: Image, at: Vector2) -> void:
	var half := what.get_width() * 0.5
	if at.x > half and at.y > half and at.x < GROUND - half and at.y < GROUND - half:
		_lay(on, what, at.x, at.y)
		return
	for x: float in [at.x, at.x - GROUND if at.x > GROUND * 0.5 else at.x + GROUND]:
		if x < -half or x > GROUND + half:
			continue
		for y: float in [at.y, at.y - GROUND if at.y > GROUND * 0.5 else at.y + GROUND]:
			if y >= -half and y <= GROUND + half:
				_lay(on, what, x, y)


## Three pictures of one size as the red, the green and the blue of one. (Point by point in a script
## that takes longer than drawing them: so each is drawn out threefold, and of the second and the
## third every third column goes over the first.)
static func three(red: Image, green: Image, blue: Image) -> Image:
	var size := red.get_size()
	var wide := Vector2i(size.x * 3, size.y)
	var parts: Array[Image] = []
	for part: Image in [red, green, blue]:
		var one: Image = part.duplicate()
		one.convert(Image.FORMAT_L8)
		one.resize(wide.x, wide.y, Image.INTERPOLATE_NEAREST)
		parts.append(one)
	for k: int in [1, 2]:
		var mask := Image.create_empty(wide.x, 1, false, Image.FORMAT_LA8)
		for x in size.x:
			mask.set_pixel(x * 3 + k, 0, Color.WHITE)
		mask.resize(wide.x, wide.y, Image.INTERPOLATE_NEAREST)
		parts[0].blit_rect_mask(parts[k], mask, Rect2i(Vector2i.ZERO, wide), Vector2i.ZERO)
	return Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGB8, parts[0].get_data())


# --- Sprays round a crown -------------------------------------------------------------------------

## Where the sprays of a crown sit, about `many` of them: [where, which way out, how high up on its
## lobe (0 to 1), how large they are there (1: as most)] each. `lobes`: [middle, radius across, radius up] each, round (0, 0, 0). Lobe by lobe,
## and none inside another: so each is a mass of leaves of its own, light on top and dark below.
static func round_about(lobes: Array, many: int, out := 0.86) -> Array[Array]:
	var across := 0.0
	for lobe: Array in lobes:
		across += lobe[1] / lobes.size()
	# (On a small one they are smaller, and it takes the more of them.)
	var large: Array[float] = []
	var area := 0.0
	for lobe: Array in lobes:
		large.append(clampf(lobe[1] / across, 0.6, 1.1))
		area += lobe[1] * lobe[2] / (large[-1] * large[-1])
	var made: Array[Array] = []
	for i in lobes.size():
		var middle: Vector3 = lobes[i][0]
		var size := Vector3(lobes[i][1], lobes[i][2], lobes[i][1])
		var count := maxi(3, roundi(many * 1.45 * size.x * size.y / (large[i] * large[i]) / area))
		for k in count:
			var up := 0.96 - 1.8 * (k + 0.5) / count
			var turn := k * 2.39996 + i * 1.7
			var way := Vector3(cos(turn) * sqrt(1.0 - up * up), up, sin(turn) * sqrt(1.0 - up * up))
			var at := middle + way * size * out * (1.0 + 0.1 * sin(k * 5.1 + i))
			if not _within_another(lobes, i, at):
				made.append([at, (way + at.normalized()).normalized(), (up + 1.0) * 0.5, large[i]])
	return made


static func _within_another(lobes: Array, but: int, at: Vector3) -> bool:
	for k in lobes.size():
		if k != but:
			var off: Vector3 = (at - (lobes[k][0] as Vector3)) / Vector3(lobes[k][1], lobes[k][2], lobes[k][1])
			if off.length_squared() < 0.62:
				return true
	return false


## The UV of a spray's corner (0 to 3, going round), of one of the pictures; `half`: how far it
## reaches (m).
static func corner(which: int, nth: int, half: float) -> Vector2:
	const IN := 1.0 / 256.0
	var right := nth == 1 or nth == 2
	return Vector2((which + (1.0 - IN * 2.0 if right else IN * 2.0)) / CELLS, (0.5 - IN if nth > 1 else IN) + maxf(roundf(half / STEP), 1.0))


## The UV of a point of a crown's core, so that leaves are seen on that as well: somewhere in the thick
## of a picture.
static func within(which: int, at: Vector3) -> Vector2:
	return Vector2((which + 0.5 + 0.22 * sin(at.x * 2.1 + at.z * 1.3)) / CELLS, 0.26 + 0.11 * sin(at.y * 2.3 + at.z * 0.9 - at.x * 0.7))


## A spray for a shape of a street (CityShapes): `to` is its [vertices, normals, colors, UVs].
static func put(to: Array, at: Vector3, out: Vector3, color: Color, which: int, half: float) -> void:
	for nth: int in [0, 1, 2, 0, 2, 3]:
		to[0].append(at)
		to[1].append(out)
		to[2].append(color)
		to[3].append(corner(which, nth, half))
