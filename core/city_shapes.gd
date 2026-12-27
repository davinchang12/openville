extends RefCounted
## The shapes a street is made of, in the form core/shapes.gd has them: [vertices, normals],
## three to a triangle, and third the color of each vertex where a shape has several.
## A face of a building looks out over -Z: x along it, y up, what stands out of it at -z.
##
## Shapes repeat (most shophouses are as wide as their neighbours), so ask through keep().

const Shapes := preload("res://core/shapes.gd")
const Leaves := preload("res://core/leaves.gd")

static var _kept: Dictionary = {}


## The shape called `key` (anything that says all there is to say about it), made once.
static func keep(key: Array, make: Callable) -> Array:
	var kept: Variant = _kept.get(key)
	if kept == null:
		kept = make.call()
		_kept[key] = kept
	return kept


## Collects triangles. Quads may be given in either direction: their normals say which
## side is out.
class Sheet:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()

	func quad(p: Array[Vector3], facing: Array[Vector3], color := Color.TRANSPARENT) -> void:
		if (p[2] - p[0]).cross(p[1] - p[3]).dot(facing[0] + facing[1] + facing[2] + facing[3]) < 0.0:
			v.append_array([p[0], p[2], p[1], p[0], p[3], p[2]])
			n.append_array([facing[0], facing[2], facing[1], facing[0], facing[3], facing[2]])
		else:
			v.append_array([p[0], p[1], p[2], p[0], p[2], p[3]])
			n.append_array([facing[0], facing[1], facing[2], facing[0], facing[2], facing[3]])
		if color.a > 0.0:
			c.append_array([color, color, color, color, color, color])

	func triangle(a: Vector3, b: Vector3, d: Vector3, facing: Vector3, color := Color.TRANSPARENT) -> void:
		var flip := (d - a).cross(b - a).dot(facing) < 0.0
		v.append_array([a, d, b] if flip else [a, b, d])
		n.append_array([facing, facing, facing])
		if color.a > 0.0:
			c.append_array([color, color, color])

	func shape() -> Array:
		return [v, n] if c.is_empty() else [v, n, c]


## The cloth of a parasol, 2.7 m across, from its rim on y = 0 up to its top. Of the kind
## "parasol" it is shut in a great storm: how a point is turned says which way the pole is, and
## straight up or down that it is at the pole (core/built.gdshader).
static func parasol(color: Color, other: Color) -> Array:
	return keep(["parasol", color, other], func() -> Array:
		var sheet := Sheet.new()
		for k in 8:
			var a := Vector3(cos(TAU * k / 8.0) * 1.35, 0, sin(TAU * k / 8.0) * 1.35)
			var b := Vector3(cos(TAU * (k + 1) / 8.0) * 1.35, 0, sin(TAU * (k + 1) / 8.0) * 1.35)
			var tint: Color = color if k % 2 == 0 else other
			sheet.triangle(Vector3(0, 0.55, 0), a, b, Vector3.UP, tint)
			sheet.triangle(Vector3(0, 0.5, 0), a, b, Vector3.DOWN, tint.darkened(0.35))
		for k in sheet.v.size():
			sheet.n[k] = (sheet.n[k] + Vector3(sheet.v[k].x, 0, sheet.v[k].z).normalized() * 0.4).normalized()
		return sheet.shape())


# --- Plans: a building, a slab or a pole seen from above -----------------------------------

## A rectangle w (x) by d (z) round the origin with each corner rounded by its own radius
## (0 for a sharp one), as [points, normals] going round once. Corners in order: (-x, -z),
## (+x, -z), (+x, +z), (-x, +z).
static func plan(w: float, d: float, radii: Array, steps := 4) -> Array:
	var points := PackedVector2Array()
	var normals := PackedVector2Array()
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for i in 4:
		var r := minf(float(radii[i]), minf(w, d) * 0.5)
		var middle: Vector2 = corners[i] * (Vector2(w, d) * 0.5 - Vector2(r, r))
		var turns := steps if r > 0.0 else 1
		for k in turns + 1:
			var n := Vector2.from_angle(PI + (i + float(k) / turns) * PI * 0.5)
			points.append(middle + n * r)
			normals.append(n)
	return [points, normals]


## The same with each corner cut off straight, so far from it along both sides.
static func cut(w: float, d: float, cuts: Array) -> Array:
	var points := PackedVector2Array()
	var normals := PackedVector2Array()
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for i in 4:
		var by := minf(float(cuts[i]), minf(w, d) * 0.45)
		var corner: Vector2 = corners[i] * Vector2(w, d) * 0.5
		var into := Vector2.from_angle(PI + i * PI * 0.5)
		var on := Vector2.from_angle(PI + (i + 1) * PI * 0.5)
		if by <= 0.0:
			points.append_array([corner, corner])
			normals.append_array([into, on])
			continue
		var slant := (into + on).normalized()
		points.append_array([corner - on * by, corner - on * by, corner - into * by, corner - into * by])
		normals.append_array([into, slant, slant, on])
	return [points, normals]


static func circle(diameter: float, sides: int) -> Array:
	var points := PackedVector2Array()
	var normals := PackedVector2Array()
	for k in sides:
		var n := Vector2.from_angle(TAU * k / sides)
		points.append(n * diameter * 0.5)
		normals.append(n)
	return [points, normals]


## A plan pulled up from y0 to y1.
static func extrude(outline: Array, y0: float, y1: float, top := true, bottom := false) -> Array:
	var sheet := Sheet.new()
	var points: PackedVector2Array = outline[0]
	var normals: PackedVector2Array = outline[1]
	for i in points.size():
		var j := (i + 1) % points.size()
		var a := points[i]
		var b := points[j]
		if a.distance_squared_to(b) < 1e-8:
			continue
		var na := Vector3(normals[i].x, 0, normals[i].y)
		var nb := Vector3(normals[j].x, 0, normals[j].y)
		sheet.quad([Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y)], [na, nb, nb, na])
		if top:
			sheet.triangle(Vector3(0, y1, 0), Vector3(a.x, y1, a.y), Vector3(b.x, y1, b.y), Vector3.UP)
		if bottom:
			sheet.triangle(Vector3(0, y0, 0), Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3.DOWN)
	return sheet.shape()


## The walls of a plan pulled up from y0 to y1, for windows drawn on them: third in the shape
## is how many windows along its side of the building and floors up each corner is. `bay`: how
## wide one is, about (each straight side has a whole number of them, a rounded corner of
## short steps goes on from where the last ended). floors: which the wall begins and ends at.
static func walls(outline: Array, y0: float, y1: float, bay: float, floors: Vector2) -> Array:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var points: PackedVector2Array = outline[0]
	var normals: PackedVector2Array = outline[1]
	var past := 0.0
	for i in points.size():
		var j := (i + 1) % points.size()
		var a := points[i]
		var b := points[j]
		var long := a.distance_to(b)
		if long < 0.0001:
			continue
		var wide := maxf(1.0, roundf(long / bay)) if long > bay * 0.8 else long / bay
		var na := Vector3(normals[i].x, 0, normals[i].y)
		var nb := Vector3(normals[j].x, 0, normals[j].y)
		var low_a := Vector3(a.x, y0, a.y)
		var low_b := Vector3(b.x, y0, b.y)
		var high_a := Vector3(a.x, y1, a.y)
		var high_b := Vector3(b.x, y1, b.y)
		# (A plan goes round clockwise seen from above, so this way round faces out.)
		v.append_array([low_a, low_b, high_b, low_a, high_b, high_a])
		n.append_array([na, nb, nb, na, nb, na])
		uv.append_array([Vector2(past, floors.x), Vector2(past + wide, floors.x), Vector2(past + wide, floors.y),
			Vector2(past, floors.x), Vector2(past + wide, floors.y), Vector2(past, floors.y)])
		past = past + wide if long <= bay * 0.8 else ceilf(past + wide)
	return [v, n, uv]


## A four-sided piece of ground seen from above as a plan, its corners rounded by `radius`.
static func rounded(corners: PackedVector2Array, radii: Array, steps := 4) -> Array:
	var points := PackedVector2Array()
	var normals := PackedVector2Array()
	for k in 4:
		var into := (corners[k] - corners[(k + 3) % 4]).normalized()
		var on := (corners[(k + 1) % 4] - corners[k]).normalized()
		var out_in := Vector2(into.y, -into.x)
		var out_on := Vector2(on.y, -on.x)
		var r := float(radii[k])
		if r <= 0.0:
			points.append_array([corners[k], corners[k]])
			normals.append_array([out_in, out_on])
			continue
		var turn := into.angle_to(on)
		var back := r * tan(absf(turn) * 0.5)
		var middle := corners[k] - into * back - out_in * r
		for s in steps + 1:
			var n := out_in.rotated(turn * s / steps)
			points.append(middle + n * r)
			normals.append(n)
	return [points, normals]


## The strip between a plan and the same plan `inset` further in, at height y (the top of a
## kerb), and its outer side down to y0. stripes: colors in turn, one for each step round.
static func rim(outline: Array, inset: float, y0: float, y1: float, stripes: Array) -> Array:
	var sheet := Sheet.new()
	var points: PackedVector2Array = outline[0]
	var normals: PackedVector2Array = outline[1]
	var step := 0
	for i in points.size():
		var j := (i + 1) % points.size()
		var a := points[i]
		var b := points[j]
		if a.distance_squared_to(b) < 1e-8:
			continue
		var na := Vector3(normals[i].x, 0, normals[i].y)
		var nb := Vector3(normals[j].x, 0, normals[j].y)
		var a0 := Vector3(a.x, y0, a.y)
		var b0 := Vector3(b.x, y0, b.y)
		var a1 := Vector3(a.x, y1, a.y) - na * 0.03
		var b1 := Vector3(b.x, y1, b.y) - nb * 0.03
		var color: Color = stripes[step % stripes.size()]
		sheet.quad([a0, b0, b1, a1], [na, nb, nb, na], color)
		sheet.quad([a1, b1, b1 - nb * inset, a1 - na * inset], [Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP], color)
		step += 1
	return sheet.shape()


## A low wall that stands on a plan's edge, `thick`: what is under it comes up to y0 inside.
static func parapet(outline: Array, thick: float, y0: float, y1: float) -> Array:
	var sheet := Sheet.new()
	var points: PackedVector2Array = outline[0]
	var normals: PackedVector2Array = outline[1]
	for i in points.size():
		var j := (i + 1) % points.size()
		if points[i].distance_squared_to(points[j]) < 1e-8:
			continue
		var na := Vector3(normals[i].x, 0, normals[i].y)
		var nb := Vector3(normals[j].x, 0, normals[j].y)
		var a := Vector3(points[i].x, y0, points[i].y)
		var b := Vector3(points[j].x, y0, points[j].y)
		var up := Vector3(0, y1 - y0, 0)
		sheet.quad([a, b, b + up, a + up], [na, nb, nb, na])
		sheet.quad([a + up, b + up, b + up - nb * thick, a + up - na * thick], [Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
		sheet.quad([a - na * thick, b - nb * thick, b + up - nb * thick, a + up - na * thick], [-na, -nb, -nb, -na])
	return sheet.shape()


## A plan as a flat piece at height y, seen from above.
static func level(outline: Array, y := 0.0) -> Array:
	var sheet := Sheet.new()
	var points: PackedVector2Array = outline[0]
	for i in points.size():
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		if a.distance_squared_to(b) > 1e-8:
			sheet.triangle(Vector3(0, y, 0), Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Vector3.UP)
	return sheet.shape()


## The same plan with a point at least every `every` metres along its straight sides.
static func divided(outline: Array, every: float) -> Array:
	var points := PackedVector2Array()
	var normals := PackedVector2Array()
	for i in outline[0].size():
		var j: int = (i + 1) % outline[0].size()
		var a: Vector2 = outline[0][i]
		var b: Vector2 = outline[0][j]
		var steps := maxi(1, roundi(a.distance_to(b) / every))
		for k in steps:
			points.append(a.lerp(b, float(k) / steps))
			normals.append((outline[1][i] as Vector2).lerp(outline[1][j], float(k) / steps).normalized())
	return [points, normals]


# --- Faces: a wall and what runs along it --------------------------------------------------

## A wall from x0 to x1 and y0 to y1 on z = 0 with holes in it `depth` deep. Each opening
## is {x0, x1, y0, y1, rise}: rise, how far its top is arched (0: straight). `cuts`: more
## places along x where the wall is divided, so that bend() can turn it there.
## Returns [the wall, the inner sides of its openings].
static func wall(x0: float, x1: float, y0: float, y1: float, openings: Array, depth: float, cuts := PackedFloat32Array()) -> Array:
	const ARCH_STEPS := 6
	var xs: Array[float] = [x0, x1]
	for x in cuts:
		if x > x0 and x < x1:
			xs.append(x)
	for hole: Dictionary in openings:
		var steps := ARCH_STEPS if float(hole.get("rise", 0.0)) > 0.0 else 1
		for k in steps + 1:
			xs.append(lerpf(hole["x0"], hole["x1"], float(k) / steps))
	xs.sort()
	var face := Sheet.new()
	var sides := Sheet.new()
	var out: Array[Vector3] = [Vector3.FORWARD, Vector3.FORWARD, Vector3.FORWARD, Vector3.FORWARD]
	for k in xs.size() - 1:
		var a := xs[k]
		var b := xs[k + 1]
		if b - a < 0.001:
			continue
		var middle := (a + b) * 0.5
		var here := openings.filter(func(hole: Dictionary) -> bool: return hole["x0"] < middle and hole["x1"] > middle)
		here.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return p["y0"] < q["y0"])
		var from_a := y0
		var from_b := y0
		for hole: Dictionary in here:
			var low: float = hole["y0"]
			if low - from_a > 0.001 or low - from_b > 0.001:
				face.quad([Vector3(a, from_a, 0), Vector3(b, from_b, 0), Vector3(b, low, 0), Vector3(a, low, 0)], out)
			from_a = _arch(hole, a)
			from_b = _arch(hole, b)
			var up := Vector3(from_a - from_b, b - a, 0).normalized()
			sides.quad([Vector3(a, low, 0), Vector3(b, low, 0), Vector3(b, low, depth), Vector3(a, low, depth)], [Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
			sides.quad([Vector3(a, from_a, 0), Vector3(b, from_b, 0), Vector3(b, from_b, depth), Vector3(a, from_a, depth)], [-up, -up, -up, -up])
		if y1 - from_a > 0.001 or y1 - from_b > 0.001:
			face.quad([Vector3(a, from_a, 0), Vector3(b, from_b, 0), Vector3(b, y1, 0), Vector3(a, y1, 0)], out)
	for hole: Dictionary in openings:
		for side: Array in [[hole["x0"], Vector3.RIGHT], [hole["x1"], Vector3.LEFT]]:
			var x: float = side[0]
			var low: float = hole["y0"]
			var high := _arch(hole, x)
			sides.quad([Vector3(x, low, 0), Vector3(x, high, 0), Vector3(x, high, depth), Vector3(x, low, depth)], [side[1], side[1], side[1], side[1]])
	return [face.shape(), sides.shape()]


static func _arch(hole: Dictionary, x: float) -> float:
	var rise := float(hole.get("rise", 0.0))
	if rise <= 0.0:
		return hole["y1"]
	var t := clampf((x - float(hole["x0"])) / (float(hole["x1"]) - float(hole["x0"])) * 2.0 - 1.0, -1.0, 1.0)
	return float(hole["y1"]) - rise + rise * sqrt(1.0 - t * t)


## A moulding: the outline `profile`, points (z, y) from the wall's foot out, up and back to
## the wall, drawn along x through `xs` (its two ends, and between them any places to divide
## it). smooth: round rather than edged. stripes: colors in turn, one for each division.
static func sweep(profile: PackedVector2Array, xs: PackedFloat32Array, smooth := false, stripes := []) -> Array:
	var sheet := Sheet.new()
	var facing := PackedVector2Array()
	for i in profile.size() - 1:
		var d := profile[i + 1] - profile[i]
		facing.append(Vector2(-d.y, d.x).normalized())
	for k in xs.size() - 1:
		var color: Color = stripes[k % stripes.size()] if not stripes.is_empty() else Color.TRANSPARENT
		for i in facing.size():
			var low := facing[i]
			var high := facing[i]
			if smooth:
				low = (facing[maxi(i - 1, 0)] + facing[i]).normalized()
				high = (facing[mini(i + 1, facing.size() - 1)] + facing[i]).normalized()
			var p := profile[i]
			var q := profile[i + 1]
			var nl := Vector3(0, low.y, low.x)
			var nh := Vector3(0, high.y, high.x)
			sheet.quad([Vector3(xs[k], p.y, p.x), Vector3(xs[k + 1], p.y, p.x), Vector3(xs[k + 1], q.y, q.x), Vector3(xs[k], q.y, q.x)], [nl, nl, nh, nh], color)
	var closed := profile[0].is_equal_approx(profile[-1])
	var cap := Geometry2D.triangulate_polygon(profile.slice(0, -1) if closed else profile)
	for end: Array in [[xs[0], Vector3.LEFT, 0], [xs[-1], Vector3.RIGHT, xs.size() - 2]]:
		var color: Color = stripes[int(end[2]) % stripes.size()] if not stripes.is_empty() else Color.TRANSPARENT
		for i in range(0, cap.size(), 3):
			var corner: Array[Vector3] = []
			for j in 3:
				var p := profile[cap[i + j]]
				corner.append(Vector3(end[0], p.y, p.x))
			sheet.triangle(corner[0], corner[1], corner[2], end[1], color)
	return sheet.shape()


## Turns what lies along x round a corner: up to x = `from` it stays, then the face z = 0
## goes round an arc of `radius` until it looks along +X, and on straight along +Z.
static func bend(shape: Array, from: float, radius: float) -> Array:
	var v: PackedVector3Array = shape[0].duplicate()
	var n: PackedVector3Array = shape[1].duplicate()
	var turns := {}  # (a face is divided at a few places along x: each is worked out once)
	for i in v.size():
		var p := v[i]
		if p.x <= from:
			continue
		var known: Variant = turns.get(p.x)
		if known == null:
			known = bent(p.x, from, radius)
			turns[p.x] = known
		var turn: Transform3D = known
		v[i] = turn.origin + Vector3(0, p.y, 0) + turn.basis.z * p.z
		n[i] = turn.basis * n[i]
	var out := shape.duplicate()
	out[0] = v
	out[1] = n
	return out


## Where x along such a face is, and which way it looks there.
static func bent(x: float, from: float, radius: float) -> Transform3D:
	if x <= from:
		return Transform3D(Basis(), Vector3(x, 0, 0))
	var angle := minf((x - from) / radius, PI * 0.5)
	var past := maxf(x - from - radius * PI * 0.5, 0.0)
	return Transform3D(Basis(Vector3.UP, -angle), Vector3(from + radius * sin(angle), 0, radius - radius * cos(angle) + past))


# --- Rods, rails and round things ----------------------------------------------------------

## A bar through `points`, `radii` thick at each (or the one radius all along).
static func tube(points: PackedVector3Array, radii: PackedFloat32Array, sides := 3, cap := false) -> Array:
	var sheet := Sheet.new()
	var rings: Array[PackedVector3Array] = []
	var outs: Array[PackedVector3Array] = []
	for i in points.size():
		var along := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		var side := along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
		var other := side.cross(along)
		var ring := PackedVector3Array()
		var facing := PackedVector3Array()
		for k in sides:
			var n := side * cos(TAU * k / sides) + other * sin(TAU * k / sides)
			ring.append(points[i] + n * radii[mini(i, radii.size() - 1)])
			facing.append(n)
		rings.append(ring)
		outs.append(facing)
	for i in points.size() - 1:
		for k in sides:
			var j := (k + 1) % sides
			sheet.quad([rings[i][k], rings[i][j], rings[i + 1][j], rings[i + 1][k]], [outs[i][k], outs[i][j], outs[i + 1][j], outs[i + 1][k]])
	if cap:
		var end := (points[-1] - points[-2]).normalized()
		for k in sides:
			sheet.triangle(points[-1], rings[-1][k], rings[-1][(k + 1) % sides], end)
	return sheet.shape()


## Upright bars every `every` metres along a line of (x, z) points, from y0 to y1.
static func bars(line: PackedVector2Array, every: float, y0: float, y1: float, radius := 0.012) -> Array:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var one: Array = tube(PackedVector3Array([Vector3(0, y0, 0), Vector3(0, y1, 0)]), PackedFloat32Array([radius]))
	for i in line.size() - 1:
		var steps := maxi(1, roundi(line[i].distance_to(line[i + 1]) / every))
		for k in steps:
			var at := line[i].lerp(line[i + 1], float(k) / steps)
			v.append_array(Transform3D(Basis(), Vector3(at.x, 0, at.y)) * (one[0] as PackedVector3Array))
			n.append_array(one[1])
	return [v, n]


## The outer edge of a balcony `width` wide standing `depth` out of a face, its corners
## rounded by `radius`: points (x, z) from one end at the wall round to the other.
static func balcony_line(width: float, depth: float, radius: float, steps := 4) -> PackedVector2Array:
	var line := PackedVector2Array([Vector2(-width * 0.5, 0)])
	for side: float in [-1.0, 1.0]:
		for k in steps + 1:
			var angle := PI + (k * 0.5 * PI / steps) if side < 0.0 else PI * 1.5 + (k * 0.5 * PI / steps)
			line.append(Vector2(side * (width * 0.5 - radius), -(depth - radius)) + Vector2.from_angle(angle) * radius)
	line.append(Vector2(width * 0.5, 0))
	return line


static func at_height(line: PackedVector2Array, y: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for p in line:
		out.append(Vector3(p.x, y, p.y))
	return out


## A ball of diameter 1.
static func ball(around := 10, down := 6) -> Array:
	var sheet := Sheet.new()
	for j in down:
		for i in around:
			var p: Array[Vector3] = []
			for step: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
				var turn := TAU * (i + step.x) / around
				var fall := PI * (j + step.y) / down
				p.append(Vector3(cos(turn) * sin(fall), cos(fall), sin(turn) * sin(fall)))
			var half: Array[Vector3] = [p[0] * 0.5, p[1] * 0.5, p[2] * 0.5, p[3] * 0.5]
			if j == 0:
				_smooth_triangle(sheet, half[0], half[2], half[3], p[0], p[2], p[3])
			elif j == down - 1:
				_smooth_triangle(sheet, half[0], half[1], half[2], p[0], p[1], p[2])
			else:
				sheet.quad(half, p)
	return sheet.shape()


static func _smooth_triangle(sheet: Sheet, a: Vector3, b: Vector3, d: Vector3, na: Vector3, nb: Vector3, nd: Vector3) -> void:
	var flip := (d - a).cross(b - a).dot(na + nb + nd) < 0.0
	sheet.v.append_array([a, d, b] if flip else [a, b, d])
	sheet.n.append_array([na, nd, nb] if flip else [na, nb, nd])


# --- Plants --------------------------------------------------------------------------------

## The crown of a tree 1 across: a dark core of a few lumps, lit as one mass (each normal leans
## toward straight out of the middle), and sprays of leaves round each of them (core/leaves.gd).
## `wide`: how big it will stand there (m), for its leaves are as large on any tree. `far`: as it is
## from down the street, one spray for each lump.
static func crown(seed_value: int, dark: Color, light: Color, wide: float, far := false) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var lobes: Array = [[Vector3(0, 0.02, 0), 0.31, 0.25]]
	for k in 6:
		var angle := TAU * (k + rng.randf_range(-0.25, 0.25)) / 6.0
		var size := rng.randf_range(0.18, 0.25)
		lobes.append([Vector3(cos(angle) * 0.29, rng.randf_range(-0.1, 0.08), sin(angle) * 0.29), size, size * 0.8])
	for k in 2:
		var size := rng.randf_range(0.19, 0.23)
		lobes.append([Vector3(rng.randf_range(-0.14, 0.14), 0.2, rng.randf_range(-0.14, 0.14)), size, size * 0.8])
	var out := [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedVector2Array()]
	if far:
		for lobe: Array in lobes:
			var at: Vector3 = lobe[0]
			var half: float = (sqrt(lobe[1] * lobe[2]) + 0.075) / Leaves.FILLS * wide
			Leaves.put(out, at, (at * 0.6 + Vector3(0, 0.4, 0)).normalized(), dark.lerp(light, clampf(0.45 + at.y * 1.5, 0.0, 1.0)), Leaves.AFAR + Leaves.BROAD, half)
		return out
	var unit := ball(5, 3)
	for lobe: Array in lobes:
		for i in range(0, unit[0].size(), 3):
			var points := PackedVector3Array()
			var normals := PackedVector3Array()
			for k in 3:
				var p: Vector3 = unit[0][i + k] * Vector3(lobe[1], lobe[2], lobe[1]) * 1.3 + lobe[0] * 0.66
				points.append(p)
				normals.append((unit[1][i + k] + (p + Vector3(0, 0.15, 0)).normalized()).normalized())
			# (What looks into the crown nobody sees.)
			if (points[2] - points[0]).cross(points[1] - points[0]).normalized().dot(normals[0] + normals[1] + normals[2]) <= 0.2:
				continue
			out[0].append_array(points)
			out[1].append_array(normals)
			for k in 3:
				out[2].append(dark.darkened(0.42))
	out[3].resize(out[0].size())
	var sprays := Leaves.round_about(lobes, SPRAYS)
	for k in sprays.size():
		var at: Vector3 = sprays[k][0]
		var up := clampf(0.2 + at.y * 0.9 + 0.5 * float(sprays[k][2]), 0.0, 1.0)
		Leaves.put(out, at, sprays[k][1], dark.lerp(light, clampf(up + 0.12 * sin(k * 4.7), 0.0, 1.0)).darkened(0.3 * (1.0 - up)), Leaves.BROAD, wide * 0.112 * (1.0 + 0.22 * sin(k * 3.1)))
	return out


const SPRAYS := 78


## A bush 1 across and 1 high, of whatever color it is put in: a small core, and twigs all round.
static func bush() -> Array:
	var core := ball(6, 3)
	var out := [PackedVector3Array(), core[1], PackedColorArray(), PackedVector2Array()]
	for p: Vector3 in core[0]:
		out[0].append(p * 0.8)
	out[3].resize(out[0].size())
	for k in 18:
		var up := 0.95 - 1.3 * (k + 0.5) / 18.0
		var way := Vector3(cos(k * 2.4) * sqrt(1.0 - up * up), up, sin(k * 2.4) * sqrt(1.0 - up * up))
		Leaves.put(out, way * 0.4, way, Color.WHITE, Leaves.SMALL, 0.185 + 0.04 * sin(k * 2.9))
	return [out[0], out[1], null, out[3]]

## Leaves climbing a wall behind them (at z = 0), one wide and one high from the ground up:
## a few stems that wander and part, with single leaves over a ragged darker mat. Stretched
## to about 5 by 8 meters on a wall, a leaf is a hand or two across.
static func ivy(seed_value: int, dark: Color, light: Color) -> Array:
	const ROWS := 9
	const LEAVES := 190
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var piece := func(corners: Array, out: Vector3, color: Color) -> void:
		for i in range(2, corners.size()):
			for p: Vector3 in [corners[0], corners[i - 1], corners[i]]:
				v.append(p)
				n.append(out)
				c.append(color)
	# Its edges, left and right, row by row.
	var left := PackedFloat32Array()
	var right := PackedFloat32Array()
	var middle := 0.0
	for k in ROWS + 1:
		var spread := lerpf(0.4, 0.04, pow(float(k) / ROWS, 0.7))
		middle += rng.randf_range(-0.06, 0.06)
		left.append(middle - spread * rng.randf_range(0.55, 1.25))
		right.append(middle + spread * rng.randf_range(0.55, 1.25))
	for k in ROWS:
		var y0 := float(k) / ROWS
		var y1 := float(k + 1) / ROWS
		# (Clockwise as seen from the street, which looks along +z.)
		piece.call([Vector3(right[k] * 0.8, y0, -0.05), Vector3(right[k + 1] * 0.8, y1, -0.05), Vector3(left[k + 1] * 0.8, y1, -0.05), Vector3(left[k] * 0.8, y0, -0.05)], Vector3.FORWARD, dark.darkened(0.15))
	for k in LEAVES:
		var up := pow(rng.randf(), 1.35) * 0.99
		var row := int(up * ROWS)
		var part := up * ROWS - row
		var x := lerpf(lerpf(left[row], left[row + 1], part), lerpf(right[row], right[row + 1], part), rng.randf_range(-0.12, 1.12))
		var turn := rng.randf_range(-0.9, 0.9)
		var size := rng.randf_range(0.7, 1.25)
		var place := func(along: float, across: float, out: float) -> Vector3:
			# Pointing down, more or less, and standing off the wall at the tip.
			return Vector3(x + (across * cos(turn) + along * sin(turn)) * 0.085 * size, up + (across * sin(turn) - along * cos(turn)) * 0.06 * size, out)
		var lift := rng.randf_range(-0.3, -0.12)
		var tilt := Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(0.1, 0.7), -1.0).normalized()
		piece.call([place.call(-0.45, 0.0, lift), place.call(0.05, -0.5, lift), place.call(0.62, 0.0, lift - 0.25), place.call(0.05, 0.5, lift)], tilt, dark.lerp(light, rng.randf_range(0.2, 1.0)))
	return [v, n, c]


## A palm's head of arching fronds round the origin, each a rib of leaflets. Seen from both
## sides (the foliage material has no back). Fewer of either will do for its shade.
static func fronds(seed_value: int, dark: Color, light: Color, count := 13, leaflets := 9) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var sheet := Sheet.new()
	for f in count:
		var angle := TAU * (f * 0.382 + rng.randf_range(-0.03, 0.03))
		var out := Vector3(cos(angle), 0, sin(angle))
		var side := Vector3(-out.z, 0, out.x)
		# The young ones stand up in the middle, the old ones hang.
		var age := float(f) / (count - 1)
		var length := lerpf(2.1, 2.9, age) * rng.randf_range(0.9, 1.1)
		var rise := lerpf(1.7, 0.45, age)
		var fall := lerpf(1.5, 2.3, age)
		var rib := func(t: float) -> Vector3: return out * length * sin(t * 1.25) / sin(1.25) + Vector3(0, rise * t - fall * t * t, 0)
		for k in leaflets:
			var t0 := float(k) / leaflets
			var t1 := float(k + 1.25) / leaflets
			var a: Vector3 = rib.call(t0)
			var b: Vector3 = rib.call(minf(t1, 1.0))
			var reach := 0.62 * pow(sin(PI * clampf(0.16 + 0.8 * t0, 0.0, 1.0)), 0.8)
			var color := dark.lerp(light, clampf(0.35 + t0 * 0.5 + (1.0 - age) * 0.3, 0.0, 1.0))
			for s: float in [-1.0, 1.0]:
				var tip: Vector3 = b + (b - a) * 0.9 + side * s * reach - Vector3(0, reach * 0.5, 0)
				sheet.triangle(a, b, tip, (Vector3.UP + side * s * 0.5).normalized(), color)
	return sheet.shape()


# --- Writing -------------------------------------------------------------------------------

## The size of a shop's name over its door.
const OVER_A_SHOP := 66

## What writes in each size. It keeps the shape of every letter it has written, and that is
## most of the work: the next name has the same ones in it.
static var _pens := {}


## Words as flat shapes, facing -Z as a face of a building does, middled on the origin.
static func letters(text: String, font_size: int) -> Array:
	return keep(["letters", text, font_size], func() -> Array:
		var pen: TextMesh = _pens.get(font_size)
		if pen == null:
			pen = TextMesh.new()
			pen.font_size = font_size
			pen.pixel_size = 0.0055
			pen.depth = 0.0
			pen.curve_step = 8.0
			_pens[font_size] = pen
		pen.text = text
		var arrays := pen.get_mesh_arrays()
		var points: PackedVector3Array = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO) * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
		var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var v := PackedVector3Array()
		v.resize(order.size())
		for k in order.size():
			v[k] = points[order[k]]
		var n := PackedVector3Array()
		n.resize(order.size())
		n.fill(Vector3.FORWARD)
		return [v, n])


static var _wide := {}


## How wide such words are (m).
static func letters_wide(text: String, font_size: int) -> float:
	var key := [text, font_size]
	var known: Variant = _wide.get(key)
	if known == null:
		var half := 0.0
		for p: Vector3 in letters(text, font_size)[0]:
			half = maxf(half, absf(p.x))
		known = half * 2.0
		_wide[key] = known
	return known
