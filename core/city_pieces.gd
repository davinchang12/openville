extends RefCounted
## What a city has besides buildings: parks' paths and ponds, pools, strings of lanterns, a
## pitch, and what the sea side is made of: a promenade with a low wall and parasols on the
## sand, a quay's wall and bollards, a marina's pontoons and boats. Each is built twice by
## core/city_block.gd, once for what is solid and once for what it looks like; the kit
## leaves out the half that is not asked for.
##
## A piece is a Dictionary from core/city_lots.gd: {what, at: Transform3D or quad, ...}. A
## shore's `at` has x along the water's edge and -z out over the water.

const CityPlan := preload("res://core/city_plan.gd")
const CityShapes := preload("res://core/city_shapes.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")
const MAIN := MeshBatcher.MAIN
const FINE := MeshBatcher.FINE
const SHADE := MeshBatcher.SHADE

const STONE := Color("e6dfd0")
const GRAVEL := Color("d9c7a0")
const WATER := Color("3f7f96")
const POOL := Color("4fc4dc")
const PLANK := Color("a98560")
const IRON := Color("2f3136")
const WHITE := Color("f6f3ea")
const WARM := Color("ffd9a0")
const STRIPES := [Color("e8574f"), Color("2ea3a0"), Color("f0b429"), Color("3f7fc4"), Color("ef7fa8")]
const FRUIT := [Color("e2813a"), Color("c4473c"), Color("7fa648"), Color("e5c53f"), Color("8b5d7c")]
const HULLS := [Color("f6f3ea"), Color("24365c"), Color("f6f3ea"), Color("8f2f2a"), Color("2f6d6a")]

## How high the land is under the city's level where nobody has said (m).
const SEA := -1.0
## How far a pontoon goes out, and how far its planks are over the water (m).
const PONTOON := 26.0
const PLANKS := 0.62
const QUAY_FOOT := -7.5


static func build(kit: RefCounted, piece: Dictionary) -> void:
	match String(piece["what"]):
		"pool": _pool(kit, piece["at"], piece["size"])
		"paths": _paths(kit, piece["quad"], piece["round"])
		"bed": _bed(kit, piece["at"])
		"pond": _pond(kit, piece["at"])
		"rings": _rings(kit, piece["at"])
		"lanterns": _lanterns(kit, piece["quad"])
		"stall": _stall(kit, piece["at"], piece["own"])
		"pitch": _pitch(kit, piece["quad"])
		"beach": _beach(kit, piece)
		"quay": _quay(kit, piece)
		"marina": _marina(kit, piece)


static func _on(at: Vector3, turn := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, turn), at)


static func _box(kit: RefCounted, size: Vector3, at: Vector3, color: Color, kind := "paint", layer := MAIN) -> void:
	kit.put(kit.unit("box"), Transform3D(Basis.from_scale(size), at), color, kind, layer)


static func _disc(kit: RefCounted, across: float, y0: float, y1: float, at: Transform3D, color: Color, kind := "paint", sides := 28) -> void:
	kit.put(CityShapes.keep(["disc of", across, y0, y1, sides], func() -> Array: return CityShapes.extrude(CityShapes.circle(across, sides), y0, y1)), at, color, kind)


static func _flat(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)


static func _in(q: PackedVector2Array, across: float, down: float) -> Vector2:
	return q[0].lerp(q[1], across).lerp(q[3].lerp(q[2], across), down)


# --- Parks and squares ------------------------------------------------------------------------

static func _pool(kit: RefCounted, at: Transform3D, size: Vector2) -> void:
	kit.push(at)
	var r := size.y * 0.45
	kit.put(CityShapes.extrude(CityShapes.plan(size.x + 2.4, size.y + 2.4, [r, r, r, r]), 0.0, 0.07), Transform3D.IDENTITY, STONE)
	kit.put(CityShapes.extrude(CityShapes.plan(size.x, size.y, [r, r, r, r]), 0.0, 0.09), Transform3D.IDENTITY, POOL, "window")
	for k in 6:
		var spot := Vector3((k - 2.5) * size.x / 6.0, 0, (size.y * 0.5 + 2.0) * (1.0 if k % 2 == 0 else -1.0))
		_lounger(kit, _on(spot, 0.0 if k % 2 == 0 else PI))
		if k % 3 == 0:
			_parasol(kit, _on(spot + Vector3(1.3, 0, 0)), STRIPES[k % STRIPES.size()])
	kit.pop()


static func _lounger(kit: RefCounted, at: Transform3D) -> void:
	kit.push(at)
	_box(kit, Vector3(0.62, 0.06, 1.2), Vector3(0, 0.3, 0.3), WHITE, "paint", FINE)
	_box(kit, Vector3(0.54, 0.05, 1.1), Vector3(0, 0.345, 0.32), Color("9fd0cc"), "paint", FINE)
	kit.put(kit.unit("box"), Transform3D(Basis(Vector3.RIGHT, 0.7) * Basis.from_scale(Vector3(0.62, 0.06, 0.75)), Vector3(0, 0.52, -0.55)), WHITE, "paint", FINE)
	for z: float in [-0.2, 0.75]:
		_box(kit, Vector3(0.56, 0.28, 0.05), Vector3(0, 0.14, z), IRON, "plastic", FINE)
	kit.pop()


## Somebody has left a towel, a bag and a ball: they are in the water.
static func _towel(kit: RefCounted, at: Transform3D, own: RandomNumberGenerator) -> void:
	var color: Color = STRIPES[own.randi() % STRIPES.size()]
	kit.push(at)
	_box(kit, Vector3(0.95, 0.03, 1.9), Vector3.ZERO, color, "paint", FINE)
	for z: float in [-0.62, 0.0, 0.62]:
		_box(kit, Vector3(0.95, 0.032, 0.16), Vector3(0, 0.001, z), WHITE, "paint", FINE)
	kit.put(kit.unit("ball"), Transform3D(Basis.from_scale(Vector3(0.34, 0.3, 0.44)), Vector3(-0.75, 0.13, -0.6)), color.darkened(0.35), "paint", FINE)
	if own.randf() < 0.5:
		kit.put(kit.unit("ball"), Transform3D(Basis.from_scale(Vector3.ONE * 0.36), Vector3(0.95, 0.17, 0.7)), WHITE if own.randf() < 0.5 else STRIPES[own.randi() % STRIPES.size()], "plastic", FINE)
	kit.pop()


## A ribbon of stone that winds along a promenade `long` long, `swing` to either side of z,
## from `near` to `far` off the line it follows.
static func _wave(long: float, z: float, near: float, far: float, swing: float) -> Array:
	var turns := maxf(1.0, roundf(long / 13.0))
	var steps := int(turns) * 22
	var v := PackedVector3Array()
	for k in steps:
		var ends: Array[Vector3] = []
		for at: int in [k, k + 1]:
			var turn := TAU * turns * at / steps
			var on := Vector3(long * at / steps, 0.0, z + sin(turn) * swing)
			var out := Vector3(-cos(turn) * swing * TAU * turns / long, 0, 1).normalized()
			ends.append_array([on + out * near, on + out * far])
		v.append_array([ends[0], ends[2], ends[3], ends[0], ends[3], ends[1]])
	var n := PackedVector3Array()
	n.resize(v.size())
	n.fill(Vector3.UP)
	return [v, n]


static func _parasol(kit: RefCounted, at: Transform3D, color: Color) -> void:
	kit.put(CityShapes.keep(["parasol's shade"], func() -> Array: return CityShapes.extrude(CityShapes.circle(2.7, 8), 0.0, 0.3)), at * _on(Vector3(0, 2.0, 0)), Color.WHITE, "paint", SHADE)
	kit.put(kit.unit("rod"), at * Transform3D(Basis.from_scale(Vector3(0.06, 2.3, 0.06)), Vector3(0, 1.15, 0)), WHITE, "plastic", FINE)
	kit.put(CityShapes.parasol(color, WHITE), at * _on(Vector3(0, 2.0, 0)), Color.WHITE, "parasol")
	# The sand in its shade.
	kit.put(CityShapes.keep(["sand in the shade"], func() -> Array:
		var sheet := CityShapes.Sheet.new()
		for k in 10:
			sheet.triangle(Vector3.ZERO, Vector3(cos(TAU * k / 10.0) * 1.7, 0, sin(TAU * k / 10.0) * 1.3), Vector3(cos(TAU * (k + 1) / 10.0) * 1.7, 0, sin(TAU * (k + 1) / 10.0) * 1.3), Vector3.UP, Color("c2aa82"))
		return sheet.shape()), at * _on(Vector3(0.2, 0.06, 0.1)), Color.WHITE, "paint", FINE)


## A piece as it is seen from across the city: [[shape, where, color]], for what lies flat on the
## ground there. `sides`: of what is round.
static func from_afar(piece: Dictionary, sides := 10) -> Array:
	const OVER := 0.25
	var y := CityPlan.CURB_HEIGHT + OVER
	match String(piece["what"]):
		"paths":
			var q: PackedVector2Array = piece["quad"]
			var out := []
			for k in 2:
				out.append([_strip(q[k].lerp(q[k + 1], 0.5), q[k + 2].lerp(q[(k + 3) % 4], 0.5), 1.4, y + k * 0.02), Transform3D.IDENTITY, GRAVEL])
			if not (piece["round"] as PackedVector2Array).is_empty():
				out.append([_round(piece["round"], 1.1, y + 0.04, 2), Transform3D.IDENTITY, GRAVEL])
			return out
		"pond":
			return [[_plate(40.0, OVER + 0.1, sides * 2), piece["at"], GRAVEL], [_plate(32.6, OVER + 0.35, sides * 2), piece["at"], WATER]]
		"bed":
			return [[_plate(11.0, OVER + 0.1, sides), piece["at"], GRAVEL], [_plate(3.6, OVER + 0.35, 6), piece["at"], Color("4c8a3d")]]
		"pool":
			var size: Vector2 = piece["size"]
			return [[_plate(1.0, OVER, 4), (piece["at"] as Transform3D) * Transform3D(Basis.from_scale(Vector3(size.x * 1.3, 1, size.y * 1.3)), Vector3.ZERO), POOL]]
		"pitch":
			var q: PackedVector2Array = piece["quad"]
			var lines := []
			for k in 4:
				lines.append([_strip(_in(q, [0.06, 0.94, 0.94, 0.06][k], [0.08, 0.08, 0.92, 0.92][k]), _in(q, [0.94, 0.94, 0.06, 0.06][k], [0.08, 0.92, 0.92, 0.08][k]), 0.12, y), Transform3D.IDENTITY, WHITE])
			return lines
	return []


## A flat strip so much to either side of the line between two places.
static func _strip(from: Vector2, to: Vector2, half: float, y: float) -> Array:
	var side := (to - from).orthogonal().normalized() * half
	return _patch([from + side, to + side, to - side, from - side], y)


## A flat piece of ground between four places that go round it as the hands of a clock do.
static func _patch(q: Array, y: float) -> Array:
	var v := PackedVector3Array()
	for n: int in [0, 1, 2, 0, 2, 3]:
		v.append(_flat(q[n], y))
	var up := PackedVector3Array()
	up.resize(6)
	up.fill(Vector3.UP)
	return [v, up]


## A flat way along a line that comes back to where it began, by every `each`th of its places.
static func _round(line: PackedVector2Array, half: float, y: float, each := 1) -> Array:
	var middle := Vector2.ZERO
	for place in line:
		middle += place / line.size()
	var out := [PackedVector3Array(), PackedVector3Array()]
	for n in range(0, line.size(), each):
		var a := line[n]
		var b := line[(n + each) % line.size()]
		var from := (a - middle).normalized() * half
		var to := (b - middle).normalized() * half
		var piece := _patch([a - from, a + from, b + to, b - to], y)
		out[0].append_array(piece[0])
		out[1].append_array(piece[1])
	return out


## Something flat and round (or square, with four sides).
static func _plate(across: float, y: float, sides: int) -> Array:
	var v := PackedVector3Array()
	var r := across * (0.5 if sides > 4 else 0.7071)
	for k in sides:
		var a := (k + 0.5) * TAU / sides
		var b := (k + 1.5) * TAU / sides
		v.append_array([Vector3(0, y, 0), Vector3(cos(a) * r, y, sin(a) * r), Vector3(cos(b) * r, y, sin(b) * r)])
	var up := PackedVector3Array()
	up.resize(v.size())
	up.fill(Vector3.UP)
	return [v, up]


## A way in from the middle of each side, and one round the middle by those places, if there are any.
static func _paths(kit: RefCounted, q: PackedVector2Array, round_it: PackedVector2Array) -> void:
	var middle := _in(q, 0.5, 0.5)
	if not round_it.is_empty():
		kit.put(_round(round_it, 1.1, CityPlan.CURB_HEIGHT + 0.052), Transform3D.IDENTITY, GRAVEL)
	for k in 4:
		var from := q[k].lerp(q[(k + 1) % 4], 0.5)
		var way := middle - from
		var side := Vector2(-way.y, way.x).normalized() * 1.4
		var strip := PackedVector2Array([from - side, middle - side, middle + side, from + side])
		var v := PackedVector3Array()
		for n: int in [0, 1, 2, 0, 2, 3]:
			v.append(_flat(strip[n], CityPlan.CURB_HEIGHT + 0.042 + k * 0.002))
		var up := PackedVector3Array()
		up.resize(6)
		up.fill(Vector3.UP)
		kit.put([v, up], Transform3D.IDENTITY, GRAVEL)


static func _bed(kit: RefCounted, at: Transform3D) -> void:
	kit.push(at)
	_disc(kit, 11.0, 0.0, 0.065, Transform3D.IDENTITY, GRAVEL)
	_disc(kit, 3.6, 0.0, 0.42, Transform3D.IDENTITY, STONE, "paint", 16)
	kit.solid(Vector3(2.8, 0.42, 2.8), Vector3(0, 0.21, 0))
	for k in 7:
		var out := Vector3(cos(k * TAU / 7.0), 0, sin(k * TAU / 7.0)) * 1.05
		kit.put(kit.unit("shrub"), Transform3D(Basis.from_scale(Vector3(1.1, 0.9, 1.1)), out + Vector3(0, 0.55, 0)), [Color("4c8a3d"), Color("e0567a"), Color("5a9a45")][k % 3], "foliage")
	kit.pop()


static func _pond(kit: RefCounted, at: Transform3D) -> void:
	kit.push(at)
	_disc(kit, 40.0, 0.0, 0.06, Transform3D.IDENTITY, GRAVEL, "paint", 40)
	_disc(kit, 33.0, 0.0, 0.34, Transform3D.IDENTITY, STONE, "paint", 40)
	_disc(kit, 32.2, 0.0, 0.36, Transform3D.IDENTITY, WATER, "window", 40)
	for k in 12:  # (a low wall round it, solid)
		var a := TAU * k / 12.0
		kit.push(Transform3D(Basis(Vector3.UP, -a), Vector3(cos(a) * 16.0, 0, sin(a) * 16.0)))
		kit.solid(Vector3(0.9, 0.5, 8.6), Vector3(0, 0.25, 0))
		kit.pop()
	# In the middle, a bowl on a bowl, and the water coming down from it.
	for ring: Array in [[4.6, 0.36, 1.0], [2.6, 1.0, 2.1], [1.2, 2.1, 2.9]]:
		_disc(kit, ring[0], ring[1], ring[1] + 0.22, Transform3D.IDENTITY, STONE, "paint", 20)
		_disc(kit, ring[0] * 0.24, ring[1] - 0.7, ring[2] + 0.1, Transform3D.IDENTITY, STONE, "paint", 10)
	for k in 10:
		var a := TAU * k / 10.0
		var out := Vector3(cos(a), 0, sin(a))
		kit.put(CityShapes.tube(PackedVector3Array([out * 0.2 + Vector3(0, 3.0, 0), out * 1.4 + Vector3(0, 3.5, 0), out * 2.5 + Vector3(0, 2.3, 0), out * 3.2 + Vector3(0, 0.36, 0)]), PackedFloat32Array([0.05])),
			Transform3D.IDENTITY, Color("e8f4f8"), "plastic", FINE)
	kit.solid(Vector3(1.6, 3.0, 1.6), Vector3(0, 1.5, 0))
	kit.pop()


## Bands of darker stone round the tower, and light let into the ground.
static func _rings(kit: RefCounted, at: Transform3D) -> void:
	kit.push(at)
	for k in 3:
		var r := 22.0 + k * 5.0
		var line := PackedVector3Array()
		for n in 49:
			line.append(Vector3(cos(TAU * n / 48.0) * r, 0.02, sin(TAU * n / 48.0) * r * 0.95))
		kit.put(CityShapes.tube(line, PackedFloat32Array([0.09])), Transform3D.IDENTITY, Color("bfe0ff"), "light", MAIN, Color("bfe0ff") * 0.7)
	kit.pop()


## Four masts and strings of lanterns between them, over everyone's heads.
static func _lanterns(kit: RefCounted, q: PackedVector2Array) -> void:
	var y := CityPlan.CURB_HEIGHT
	var masts: Array[Vector3] = []
	for k in 8:
		var spot: Vector2 = _in(q, [0.12, 0.5, 0.88, 0.88, 0.88, 0.5, 0.12, 0.12][k], [0.12, 0.12, 0.12, 0.5, 0.88, 0.88, 0.88, 0.5][k])
		var at := _flat(spot, y)
		masts.append(at + Vector3(0, 5.6, 0))
		kit.put(kit.unit("rod"), Transform3D(Basis.from_scale(Vector3(0.16, 5.8, 0.16)), at + Vector3(0, 2.9, 0)), IRON, "plastic")
		kit.solid(Vector3(0.25, 5.8, 0.25), at + Vector3(0, 2.9, 0))
	var middle := _flat(_in(q, 0.5, 0.5), y + 7.2)
	kit.put(kit.unit("rod"), Transform3D(Basis.from_scale(Vector3(0.2, 7.2, 0.2)), middle - Vector3(0, 3.6, 0)), IRON, "plastic")
	for k in masts.size():
		_string(kit, masts[k], middle, k)
		_string(kit, masts[k], masts[(k + 1) % masts.size()], k + 3)


static func _string(kit: RefCounted, a: Vector3, b: Vector3, which: int) -> void:
	kit.cable(a, b, 0.9, 0.03)
	var count := maxi(3, int(a.distance_to(b) / 2.4))
	for n in range(1, count):
		var t := float(n) / count
		var at := a.lerp(b, t) - Vector3(0, 0.9 * 4.0 * t * (1.0 - t) + 0.22, 0)
		var color: Color = [WARM, Color("ff9a5a"), WARM, Color("ffd9a0"), Color("ff7f9f")][(n + which) % 5]
		kit.put(kit.unit("bead"), Transform3D(Basis.from_scale(Vector3(0.34, 0.4, 0.34)), at), color, "light", MAIN, color * 1.1)


## A market stall: boxes of fruit sloping to who comes by, under a striped awning.
static func _stall(kit: RefCounted, at: Transform3D, own: int) -> void:
	kit.push(at)
	kit.solid(Vector3(3.2, 1.0, 1.6), Vector3(0, 0.5, 0))
	kit.put(CityShapes.keep(["stall", own % STRIPES.size()], func() -> Array: return _stall_shape(kit, own % STRIPES.size())), Transform3D.IDENTITY, Color.WHITE)
	kit.put(CityShapes.keep(["stall's fruit", own % STRIPES.size()], func() -> Array: return _stall_fruit(kit, own % STRIPES.size())), Transform3D.IDENTITY, Color.WHITE, "paint", FINE)
	kit.put(CityShapes.keep(["stall's awning", own % STRIPES.size()], func() -> Array: return _awning(STRIPES[own % STRIPES.size()])), Transform3D.IDENTITY, Color.WHITE, "canvas")
	kit.put(kit.unit("box"), kit.sized(Vector3(3.4, 0.3, 2.4), Vector3(0, 2.5, 0)), Color.WHITE, "paint", SHADE)
	kit.put(kit.unit("box"), kit.sized(Vector3(3.0, 1.0, 1.4), Vector3(0, 0.5, 0)), Color.WHITE, "paint", SHADE)
	for x: float in [-0.8, 0.8]:
		kit.put(kit.unit("bead"), kit.sized(Vector3.ONE * 0.16, Vector3(x, 2.12, -0.5)), WARM, "light", FINE, WARM)
	kit.pop()


static func _stall_shape(kit: RefCounted, which: int) -> Array:
	var parts := []
	var add := func(what: String, size: Vector3, place: Vector3, color: Color, rot := Vector3.ZERO) -> void:
		parts.append([kit.unit(what), kit.sized(size, place, rot), color])
	for x: float in [-1.5, 1.5]:
		for z: float in [-0.75, 0.75]:
			add.call("box", Vector3(0.08, 2.4 if z < 0.0 else 2.75, 0.08), Vector3(x, 1.2 if z < 0.0 else 1.375, z), PLANK.darkened(0.35))
	# Planks across the front of it, and a table that slopes.
	for k in 4:
		add.call("box", Vector3(3.1, 0.17, 0.04), Vector3(0, 0.14 + k * 0.2, -0.72), PLANK.darkened(0.06 * (k % 2)))
		add.call("box", Vector3(0.04, 0.17, 1.4), Vector3(-1.52, 0.14 + k * 0.2, 0), PLANK.darkened(0.06 * (k % 2)))
		add.call("box", Vector3(0.04, 0.17, 1.4), Vector3(1.52, 0.14 + k * 0.2, 0), PLANK.darkened(0.06 * (k % 2)))
	add.call("box", Vector3(3.2, 0.06, 1.6), Vector3(0, 0.98, 0), PLANK, Vector3(-9, 0, 0))
	for k in 5:
		var x := (k - 2) * 0.62
		add.call("box", Vector3(0.56, 0.16, 1.2), Vector3(x, 1.08, -0.05), PLANK.lightened(0.2), Vector3(-9, 0, 0))
		# (What is in it, seen from too far off for one fruit and the next.)
		add.call("slab", Vector3(0.48, 1.0, 1.0), Vector3(x, 1.168, -0.05), FRUIT[(k + which) % FRUIT.size()].darkened(0.12), Vector3(-9, 0, 0))
	return kit.joined(parts)


static func _stall_fruit(kit: RefCounted, which: int) -> Array:
	var parts := []
	for k in 5:
		for n in 8:
			var at := Vector3((k - 2) * 0.62 + (n % 2 - 0.5) * 0.25, 1.1 + 0.043 * (n / 2), -0.5 + 0.29 * (n / 2))
			parts.append([kit.unit("bloom"), kit.sized(Vector3(0.25, 0.2, 0.25), at), FRUIT[(k + which) % FRUIT.size()].lightened(0.07 * (n % 3))])
	return kit.joined(parts)


## Cloth in stripes, sloping down to the front, its edge cut in rounds.
static func _awning(color: Color) -> Array:
	const BANDS := 9
	var sheet := CityShapes.Sheet.new()
	var out := Vector3(0, 2.5, -0.38).normalized()
	for k in BANDS:
		var tint := color if k % 2 == 0 else WHITE
		var x0 := lerpf(-1.75, 1.75, float(k) / BANDS)
		var x1 := lerpf(-1.75, 1.75, float(k + 1) / BANDS)
		var back0 := Vector3(x0, 2.78, 1.0)
		var back1 := Vector3(x1, 2.78, 1.0)
		var front0 := Vector3(x0, 2.4, -1.25)
		var front1 := Vector3(x1, 2.4, -1.25)
		sheet.quad([front0, front1, back1, back0], [out, out, out, out], tint)
		sheet.quad([front0, front1, back1, back0], [-out, -out, -out, -out], tint.darkened(0.3))
		for face: Vector3 in [Vector3.FORWARD, Vector3.BACK]:
			var middle := (front0 + front1) * 0.5 - Vector3(0, 0.12, 0)
			var low0 := front0 - Vector3(0, 0.12, 0)
			var low1 := front1 - Vector3(0, 0.12, 0)
			sheet.quad([front0, front1, low1, low0], [face, face, face, face], tint)
			for n in 4:
				var from := low0 + Vector3((1.0 - cos(PI * n / 4.0)) * (x1 - x0) * 0.5, -sin(PI * n / 4.0) * 0.12, 0)
				var to := low0 + Vector3((1.0 - cos(PI * (n + 1) / 4.0)) * (x1 - x0) * 0.5, -sin(PI * (n + 1) / 4.0) * 0.12, 0)
				sheet.triangle(middle, from, to, face, tint)
	return sheet.shape()


## Lines, two goals and a fence with a way in at each long side.
static func _pitch(kit: RefCounted, q: PackedVector2Array) -> void:
	var y := CityPlan.CURB_HEIGHT + 0.05
	var lines := [[_in(q, 0.06, 0.08), _in(q, 0.94, 0.08)], [_in(q, 0.94, 0.08), _in(q, 0.94, 0.92)], [_in(q, 0.94, 0.92), _in(q, 0.06, 0.92)], [_in(q, 0.06, 0.92), _in(q, 0.06, 0.08)]]
	var long_ways := q[0].distance_to(q[1]) > q[1].distance_to(q[2])
	lines.append([_in(q, 0.5, 0.08), _in(q, 0.5, 0.92)] if long_ways else [_in(q, 0.06, 0.5), _in(q, 0.94, 0.5)])
	for line: Array in lines:
		var way: Vector2 = line[1] - line[0]
		kit.put(kit.unit("slab"), Transform3D(Basis(Vector3.UP, atan2(way.x, way.y)) * Basis.from_scale(Vector3(0.12, 1, way.length())), _flat((line[0] + line[1]) * 0.5, y)), WHITE)
	for end: float in [0.06, 0.94]:
		var goal := _in(q, end, 0.5) if long_ways else _in(q, 0.5, end)
		var into := (_in(q, 0.5, 0.5) - goal).normalized()
		kit.push(Transform3D(Basis(Vector3.UP, atan2(into.x, into.y)), _flat(goal, y)))
		for x: float in [-3.0, 3.0]:
			_box(kit, Vector3(0.12, 2.3, 0.12), Vector3(x, 1.15, 0), WHITE, "plastic")
			kit.solid(Vector3(0.14, 2.3, 0.14), Vector3(x, 1.15, 0))
		_box(kit, Vector3(6.1, 0.12, 0.12), Vector3(0, 2.3, 0), WHITE, "plastic")
		kit.pop()
	for k in 4:
		var a := q[k]
		var b := q[(k + 1) % 4]
		for half: Array in [[0.0, 0.44], [0.56, 1.0]]:
			var from := a.lerp(b, half[0])
			var to := a.lerp(b, half[1])
			var way := to - from
			kit.push(Transform3D(Basis(Vector3.UP, atan2(way.x, way.y)), _flat((from + to) * 0.5, CityPlan.CURB_HEIGHT)))
			for rail: float in [0.1, 1.2, 2.4]:
				_box(kit, Vector3(0.05, 0.05, way.length()), Vector3(0, rail, 0), Color("5c7a64"), "plastic", MAIN if rail > 1.0 else FINE)
			for n in int(way.length() / 3.0) + 1:
				_box(kit, Vector3(0.07, 2.4, 0.07), Vector3(0, 1.2, -way.length() * 0.5 + n * 3.0), Color("5c7a64"), "plastic", FINE)
			kit.solid(Vector3(0.08, 2.4, way.length()), Vector3(0, 1.2, 0))
			kit.pop()


# --- The water's edge -----------------------------------------------------------------------------

static func _land(kit: RefCounted, at: Vector3) -> float:
	return kit.ground_at.call(at.x, at.z) if kit.ground_at.is_valid() else 0.0


## A promenade: patterned stone, a low wall with gaps for the steps down, parasols and
## loungers on the sand, a lifeguard's hut now and then.
static func _beach(kit: RefCounted, piece: Dictionary) -> void:
	var long: float = piece["length"]
	var deep: float = piece["deep"]
	var own := RandomNumberGenerator.new()
	own.seed = int(piece["own"])
	var y := CityPlan.CURB_HEIGHT
	kit.push(piece["at"])
	# Waves of colored stone run along its middle, slabs lie across it.
	var swing := deep * 0.13
	for one: Array in [[-1.5, 0.95, Color("c9907a")], [-0.45, 0.5, WHITE], [0.35, 0.95, Color("84aaa5")]]:
		kit.put(_wave(long, deep * 0.5, one[0], float(one[0]) + float(one[1]), swing), _on(Vector3(0, 0.024, 0)), one[2])
	for k in range(1, int(long / 1.8)):
		kit.flat(Vector2(0.03, deep - 1.6), Vector3(k * 1.8, 0.017, deep * 0.5 + 0.4), Color("bfb096"), FINE)
	for k in range(1, int(deep / 1.8)):
		kit.flat(Vector2(long, 0.03), Vector3(long * 0.5, 0.017, k * 1.8), Color("bfb096"), FINE)
	var open: Array[float] = piece["open"]
	for k in open.size() + 1:
		var from := 0.0 if k == 0 else open[k - 1] + 2.2
		var wide := (long if k == open.size() else open[k] - 2.2) - from
		if wide > 1.0:
			var middle := Vector3(from + wide * 0.5, 0.28, 0.35)
			_box(kit, Vector3(wide, 0.56, 0.5), middle, STONE)
			_box(kit, Vector3(wide, 0.1, 0.66), middle + Vector3(0, 0.3, 0), WHITE)
			kit.solid(Vector3(wide, 0.7, 0.5), middle)
	# The face of it toward the sand, and steps down.
	_box(kit, Vector3(long, 1.4, 0.3), Vector3(long * 0.5, -0.71, 0.14), STONE.darkened(0.08))
	for k in 3:
		_box(kit, Vector3(3.8, 0.12, 0.5), Vector3(long * 0.5, -0.03 - k * 0.1, -0.2 - k * 0.45), STONE)
	# (Underfoot they are a slope, as every kerb is: nobody is stopped by them on the way up.)
	kit.solid(Vector3(3.8, 0.4, 2.46), Vector3(long * 0.5, -0.461, -1.157), Basis(Vector3.RIGHT, -0.219))
	kit.solid(Vector3(3.8, 0.4, 0.5), Vector3(long * 0.5, -0.2, 0.25))
	# On the sand.
	var frame: Transform3D = piece["at"]
	for row in 2:
		for k in int(long / 5.2):
			var spare := own.randf() < 0.42
			var at := Vector3(2.6 + k * 5.2 + own.randf_range(-0.8, 0.8), 0, -7.0 - row * 6.5 + own.randf_range(-1.0, 1.0))
			var land := _land(kit, frame * at) - y
			var by_pier := open.any(func(x: float) -> bool: return x != long * 0.5 and absf(x - at.x) < 5.0)
			if by_pier or land < SEA - y + 0.25 or land > 1.5:
				continue
			at.y = land
			var turn := own.randf_range(-0.3, 0.3)
			if spare:
				if own.randf() < 0.6:
					_towel(kit, _on(at + Vector3(0, 0.02, 0), turn * 4.0), own)
				continue
			_parasol(kit, _on(at, turn), STRIPES[own.randi() % STRIPES.size()])
			for side: float in [-0.95, 0.95]:
				_lounger(kit, _on(at + Vector3(side, 0, 0.2), turn + PI))
	if own.randf() < 0.4:
		_hut(kit, frame, Vector3(long * own.randf_range(0.2, 0.8), 0, -19.0), STRIPES[own.randi() % STRIPES.size()])
	kit.pop()


static func _hut(kit: RefCounted, frame: Transform3D, at: Vector3, color: Color) -> void:
	at.y = _land(kit, frame * at) - CityPlan.CURB_HEIGHT
	kit.push(_on(at))
	for x: float in [-1.1, 1.1]:
		for z: float in [-1.1, 1.1]:
			_box(kit, Vector3(0.14, 1.9, 0.14), Vector3(x, 0.65, z), WHITE)
	_box(kit, Vector3(3.4, 0.14, 3.6), Vector3(0, 1.55, 0), PLANK, "wood")
	_box(kit, Vector3(2.4, 1.9, 2.2), Vector3(0, 2.55, 0.4), color)
	kit.put(kit.unit("pane"), Transform3D(Basis.from_scale(Vector3(1.9, 1.0, 1)), Vector3(0, 2.75, -0.72)), Color("4f7288"), "window")
	kit.put(kit.unit("prism"), Transform3D(Basis.from_scale(Vector3(3.2, 0.8, 3.6)), Vector3(0, 3.9, 0)), WHITE)
	for k in 5:
		_box(kit, Vector3(1.0, 0.08, 0.3), Vector3(0, 0.2 + k * 0.3, 3.2 - k * 0.32), PLANK, "wood", FINE)
	kit.solid(Vector3(3.4, 4.0, 3.6), Vector3(0, 2.0, 0))
	kit.pop()


## A quay: its wall down into deep water, a stone edge, bollards, tyres, rails for the crane.
static func _quay(kit: RefCounted, piece: Dictionary) -> void:
	var long: float = piece["length"]
	kit.push(piece["at"])
	_sea_wall(kit, long)
	for k in int(long / 9.0):
		var x := (k + 0.5) * 9.0
		kit.put(kit.unit("drum"), Transform3D(Basis.from_scale(Vector3(0.42, 0.5, 0.42)), Vector3(x, 0.25, 0.7)), IRON, "plastic")
		kit.put(kit.unit("drum"), Transform3D(Basis.from_scale(Vector3(0.62, 0.14, 0.62)), Vector3(x, 0.52, 0.7)), Color("d09a35"), "plastic")
		kit.solid(Vector3(0.5, 0.6, 0.5), Vector3(x, 0.3, 0.7))
		kit.put(kit.unit("drum"), Transform3D(Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3(1.1, 0.3, 1.1)), Vector3(x + 4.0, -0.75, -0.14)), Color("1c1c1f"), "plastic", FINE)
	for z: float in [1.6, 11.6]:
		_box(kit, Vector3(long, 0.05, 0.14), Vector3(long * 0.5, 0.05, z), Color("8a8f95"), "plastic", FINE)
	kit.pop()


static func _sea_wall(kit: RefCounted, long: float) -> void:
	_box(kit, Vector3(long, -QUAY_FOOT, 0.6), Vector3(long * 0.5, QUAY_FOOT * 0.5 - 0.02, 0.3), Color("8d867a"))
	_box(kit, Vector3(long, 0.22, 0.9), Vector3(long * 0.5, 0.03, 0.42), Color("bdb5a6"))
	kit.solid(Vector3(long, -QUAY_FOOT, 0.6), Vector3(long * 0.5, QUAY_FOOT * 0.5, 0.3))


## Where along a marina's front its pontoons go out (m). What lies at their ends is not
## scenery (core/harbour.gd).
static func pontoons(long: float) -> Array[float]:
	var out: Array[float] = []
	var count := maxi(1, int(long / 22.0))
	for k in count:
		out.append((k + 0.5) * long / count)
	return out


## A marina: a quay with pontoons out from it, a boat or a yacht on either side of each.
static func _marina(kit: RefCounted, piece: Dictionary) -> void:
	var long: float = piece["length"]
	var own := RandomNumberGenerator.new()
	own.seed = int(piece["own"])
	kit.push(piece["at"])
	_sea_wall(kit, long)
	var water := SEA - CityPlan.CURB_HEIGHT
	var deck := water + PLANKS
	for x in pontoons(long):
		var out := PONTOON
		_box(kit, Vector3(2.2, 0.24, out), Vector3(x, deck - 0.12, -out * 0.5), PLANK, "wood")
		_box(kit, Vector3(2.0, 0.5, out - 0.4), Vector3(x, deck - 0.45, -out * 0.5), Color("5e5a52"))
		kit.solid(Vector3(2.2, 0.8, out), Vector3(x, deck - 0.4, -out * 0.5))
		# Steps from the quay down to it, sloped to walk on.
		for n in 4:
			_box(kit, Vector3(2.0, 0.1, 0.42), Vector3(x, deck + 0.13 + n * 0.13, -1.5 + n * 0.4), PLANK, "wood", FINE)
		var slope := Transform3D(Basis(Vector3.RIGHT, -atan2(-deck, 2.6)), Vector3(x, deck * 0.5 - 0.06, -1.25))
		kit.push(slope)
		kit.solid(Vector3(2.0, 0.12, 2.8), Vector3.ZERO)
		kit.pop()
		for n in 4:
			var z := -4.0 - n * 6.6
			kit.put(kit.unit("rod"), Transform3D(Basis.from_scale(Vector3(0.24, 3.6, 0.24)), Vector3(x + 1.2, deck - 0.6, z)), Color("6b5a45"), "wood")
			for side: float in [-1.0, 1.0]:
				if n < 3 and own.randf() < 0.72:
					_boat(kit, _on(Vector3(x + side * 4.4, water, z - 2.6), -PI * 0.5 * side), own)
	for k in int(long / 11.0):  # a rail along the edge, open where the pontoons are
		var at := Vector3((k + 0.5) * 11.0, 0.5, 0.5)
		if absf(fposmod(at.x, long / maxi(1, int(long / 22.0))) - long / maxi(1, int(long / 22.0)) * 0.5) > 3.0:
			_box(kit, Vector3(4.0, 0.06, 0.06), at + Vector3(0, 0.4, 0), WHITE, "plastic", FINE)
			for x: float in [-2.0, 0.0, 2.0]:
				_box(kit, Vector3(0.06, 0.9, 0.06), at + Vector3(x, 0, 0), WHITE, "plastic", FINE)
	kit.pop()


## A moored boat, its bow toward -z: a hull drawn in to a point, a deck, a cabin, maybe a mast.
static func _boat(kit: RefCounted, at: Transform3D, own: RandomNumberGenerator) -> void:
	var hull: Color = HULLS[own.randi() % HULLS.size()]
	var long := own.randf_range(5.6, 8.0)
	var sail := own.randf() < 0.55
	kit.push(at)
	var shape: Array = CityShapes.keep(["moored hull"], func() -> Array:
		# (Half its outline from stern to bow: how far along, how wide.)
		var half := [Vector2(0.5, 0.36), Vector2(0.2, 0.5), Vector2(-0.12, 0.46), Vector2(-0.34, 0.27), Vector2(-0.5, 0.02)]
		var sheet := CityShapes.Sheet.new()
		for side: float in [-1.0, 1.0]:
			for k in half.size() - 1:
				var a: Vector2 = half[k]
				var b: Vector2 = half[k + 1]
				var facing := Vector3(side * (a.x - b.x + 0.2), 0.12, -(a.y - b.y)).normalized()
				sheet.quad([Vector3(a.y * 0.72 * side, -0.4, a.x), Vector3(b.y * 0.72 * side, -0.4, b.x), Vector3(b.y * side, 0.5, b.x), Vector3(a.y * side, 0.5, a.x)], [facing, facing, facing, facing])
				sheet.quad([Vector3(0, 0.42, a.x), Vector3(0, 0.42, b.x), Vector3(b.y * side, 0.42, b.x), Vector3(a.y * side, 0.42, a.x)], [Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP], Color.TRANSPARENT)
		sheet.quad([Vector3(-0.26, -0.4, 0.5), Vector3(0.26, -0.4, 0.5), Vector3(0.36, 0.5, 0.5), Vector3(-0.36, 0.5, 0.5)], [Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
		return sheet.shape())
	var wide := long * 0.34
	kit.put(shape, Transform3D(Basis.from_scale(Vector3(wide, 1.5, long)), Vector3(0, 0.12, 0)), hull, "plastic")
	kit.solid(Vector3(wide * 0.8, 1.6, long * 0.85), Vector3(0, 0.1, 0))
	kit.put(CityShapes.keep(["cabin"], func() -> Array: return CityShapes.extrude(CityShapes.plan(1.0, 1.0, [0.4, 0.4, 0.12, 0.12]), 0.0, 1.0)),
		Transform3D(Basis.from_scale(Vector3(wide * 0.62, 0.75, long * 0.36)), Vector3(0, 0.72, long * 0.02)), WHITE, "plastic")
	_box(kit, Vector3(wide * 0.64, 0.24, long * 0.28), Vector3(0, 1.16, long * 0.02), Color("2d4454"), "plastic")
	if sail:
		var tall := long * 1.35
		kit.put(kit.unit("rod"), Transform3D(Basis.from_scale(Vector3(0.12, tall, 0.12)), Vector3(0, tall * 0.5 + 0.7, -long * 0.1)), WHITE, "plastic")
		kit.put(kit.unit("rod"), Transform3D(Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3(0.2, long * 0.42, 0.2)), Vector3(0, 1.95, long * 0.12)), Color("3f7fc4"), "cloth")
	kit.pop()
