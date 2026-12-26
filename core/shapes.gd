extends RefCounted
## Smooth shapes the engine's own primitives don't have: a skin drawn over rings (a car's
## body, a limb, a palm's trunk) and a box with rounded edges. A shape is one array pair,
## [vertices, normals], three to a triangle: what MeshBatcher merges and what mesh() wraps.
## Normals are shared between neighbouring faces, so few triangles still look round.
## Triangles wind the way the engine's primitives do (clockwise seen from outside).


## A closed ring in the plane z = `z`: `points` points round a rounded rectangle from
## `low` to `high` (y), `half_low` wide to each side at the bottom and `half_high` at the
## top. `corner` says how round: 1 is an ellipse, near 0 a rectangle.
static func ring(z: float, half_low: float, half_high: float, low: float, high: float, corner := 0.4, points := 16) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(points)
	var power := clampf(corner, 0.05, 1.0)
	var middle := (low + high) * 0.5
	var tall := (high - low) * 0.5
	for i in points:
		var angle := TAU * (i + 0.5) / points
		var x := signf(cos(angle)) * pow(absf(cos(angle)), power)
		var y := signf(sin(angle)) * pow(absf(sin(angle)), power)
		out[i] = Vector3(x * lerpf(half_low, half_high, y * 0.5 + 0.5), middle + y * tall, z)
	return out


## The skin over rings with the same number of points each, in order along the shape, with
## flat ends. Rings may be anywhere and any shape: going round the points as ring() does
## (from +X toward +Y) while the rings go toward +Z puts the outside outside.
static func loft(rings: Array[PackedVector3Array], cap_start := true, cap_end := true) -> Array:
	var around := rings[0].size()
	var points := PackedVector3Array()
	for r in rings:
		points.append_array(r)
	var normals := PackedVector3Array()
	normals.resize(points.size())
	var faces := PackedInt32Array()
	for r in rings.size() - 1:
		for i in around:
			var a := r * around + i
			var b := r * around + (i + 1) % around
			for face in [[a, b, a + around], [b, b + around, a + around]]:
				var p: Vector3 = points[face[0]]
				# (Not normalized: a bigger face counts for more.)
				var outward: Vector3 = (points[face[1]] - p).cross(points[face[2]] - p)
				if outward.length_squared() < 1e-14:
					continue
				for corner in face:
					normals[corner] += outward
				faces.append_array([face[0], face[2], face[1]])
	var out_v := PackedVector3Array()
	var out_n := PackedVector3Array()
	for index in faces:
		out_v.append(points[index])
		out_n.append(normals[index].normalized())
	for end in [[0, cap_start], [rings.size() - 1, cap_end]]:
		if not end[1]:
			continue
		var edge: PackedVector3Array = rings[end[0]]
		var hub := Vector3.ZERO
		for p in edge:
			hub += p / around
		var flat := Vector3.ZERO
		for i in around:
			flat += (edge[i] - hub).cross(edge[(i + 1) % around] - hub)
		if flat.length_squared() < 1e-14:
			continue  # (the ring is a point already)
		flat = flat.normalized()
		if end[0] == 0:
			flat = -flat
		for i in around:
			var one := edge[i]
			var two := edge[(i + 1) % around]
			out_v.append_array([hub, two, one] if end[0] != 0 else [hub, one, two])
			out_n.append_array([flat, flat, flat])
	return [out_v, out_n]


## The same skin as loft(), as faces to paint on or cut before they are drawn: one array of
## points each, clockwise seen from outside, a side of the skin or a third of an end.
static func skin_faces(rings: Array[PackedVector3Array]) -> Array[PackedVector3Array]:
	var out: Array[PackedVector3Array] = []
	var around := rings[0].size()
	for r in rings.size() - 1:
		for i in around:
			var next := (i + 1) % around
			keep_face(out, PackedVector3Array([rings[r][i], rings[r + 1][i], rings[r + 1][next], rings[r][next]]))
	for end in [0, rings.size() - 1]:
		var hub := Vector3.ZERO
		for p in rings[end]:
			hub += p / around
		for i in around:
			var one: Vector3 = rings[end][i]
			var two: Vector3 = rings[end][(i + 1) % around]
			keep_face(out, PackedVector3Array([hub, one, two] if end == 0 else [hub, two, one]))
	return out


## (Points on top of each other are one; what is left with no area is no face.)
static func keep_face(faces: Array[PackedVector3Array], face: PackedVector3Array) -> void:
	var kept := PackedVector3Array()
	for p in face:
		if kept.is_empty() or p.distance_squared_to(kept[kept.size() - 1]) > 4e-8:
			kept.append(p)
	if kept.size() > 1 and kept[0].distance_squared_to(kept[kept.size() - 1]) <= 4e-8:
		kept.resize(kept.size() - 1)
	if kept.size() > 2 and outward(kept).length_squared() > 1e-14:
		faces.append(kept)


## Which way a face looks, as long as twice its area.
static func outward(face: PackedVector3Array) -> Vector3:
	var out := Vector3.ZERO
	for k in range(1, face.size() - 1):
		out += (face[k + 1] - face[0]).cross(face[k] - face[0])
	return out


## A normal for every point of every face: smooth across an edge that bends less than
## `degrees`, sharp across one that bends more.
static func crease(faces: Array[PackedVector3Array], degrees: float) -> Array[PackedVector3Array]:
	var least := cos(deg_to_rad(degrees))
	var looks := PackedVector3Array()
	var flat := PackedVector3Array()
	var spots := {}  # where -> which of `meeting`
	var meeting: Array[PackedInt32Array] = []  # the faces with a point at each spot
	var corners := PackedInt32Array()  # the spot of every point of every face, one after another
	for f in faces.size():
		var look := outward(faces[f])
		looks.append(look)
		flat.append(look.normalized())
		for p in faces[f]:
			var where := Vector3i((p * 2000.0).round())
			var spot: int = spots.get(where, -1)
			if spot < 0:
				spot = meeting.size()
				spots[where] = spot
				meeting.append(PackedInt32Array([f]))
			elif not meeting[spot].has(f):
				meeting[spot].append(f)
			corners.append(spot)
	var out: Array[PackedVector3Array] = []
	var corner := 0
	for f in faces.size():
		var normals := PackedVector3Array()
		var way := flat[f]
		for k in faces[f].size():
			var sum := Vector3.ZERO
			for other in meeting[corners[corner]]:
				if flat[other].dot(way) >= least:
					sum += looks[other]
			normals.append(sum.normalized())
			corner += 1
		out.append(normals)
	return out


## A hoop round the z axis, size.x across and size.z deep, with a `hole` in it: its edge to
## the front and the back taken off a little.
static func hoop(size: Vector3, hole: float, steps := 40) -> Array:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var out := size.x * 0.5
	var deep := size.z * 0.5
	var cut := minf(0.02, minf(out - hole * 0.5, deep) * 0.3)
	# Once round the band: (how far from the middle, z), and which way each piece of it looks.
	var band := [Vector2(hole * 0.5, deep), Vector2(hole * 0.5, -deep), Vector2(out - cut, -deep), Vector2(out, cut - deep), Vector2(out, deep - cut), Vector2(out - cut, deep), Vector2(hole * 0.5, deep)]
	for k in steps:
		var a := Vector2.from_angle(TAU * k / steps)
		var b := Vector2.from_angle(TAU * (k + 1) / steps)
		for i in band.size() - 1:
			var p: Vector2 = band[i]
			var q: Vector2 = band[i + 1]
			var way := Vector2(q.y - p.y, p.x - q.x).normalized()  # (out of the band)
			var na := Vector3(a.x * way.x, a.y * way.x, way.y)
			var nb := Vector3(b.x * way.x, b.y * way.x, way.y)
			var pa := Vector3(a.x * p.x, a.y * p.x, p.y)
			var pb := Vector3(b.x * p.x, b.y * p.x, p.y)
			var qa := Vector3(a.x * q.x, a.y * q.x, q.y)
			var qb := Vector3(b.x * q.x, b.y * q.x, q.y)
			v.append_array([pa, qa, qb, pa, qb, pb])
			n.append_array([na, na, nb, na, nb, nb])
	return [v, n]


## A steering wheel that looks along +Z: a rim, a boss and three spokes, in a box of this size.
static func helm(size: Vector3) -> Array:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var thick := size.z * 0.5
	var middle := size.x * 0.5 - thick
	const ROUND := 18
	const ACROSS := 5
	for k in ROUND:
		for i in ACROSS:
			var points: Array[Vector3] = []
			var normals: Array[Vector3] = []
			for corner: Vector2i in [Vector2i(k, i), Vector2i(k + 1, i), Vector2i(k + 1, i + 1), Vector2i(k, i + 1)]:
				var out := Vector3(cos(TAU * corner.x / ROUND), sin(TAU * corner.x / ROUND), 0.0)
				var turn := TAU * corner.y / ACROSS
				var way := out * cos(turn) + Vector3.BACK * sin(turn)
				points.append(out * middle + way * thick)
				normals.append(way)
			_patch([v, n], points, normals)
	for angle: float in [0.0, PI, -PI * 0.5]:
		var along := Vector3(cos(angle), sin(angle), 0.0)
		var across := Vector3(-along.y, along.x, 0.0) * middle * 0.13
		_patch([v, n], [across, -across, along * middle - across, along * middle + across], [Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	var boss: Array[Vector3] = []
	for k in 8:
		boss.append(Vector3(cos(TAU * k / 8.0) * middle * 0.36, sin(TAU * k / 8.0) * middle * 0.3, thick))
	_patch([v, n], boss, boss.map(func(_at: Vector3) -> Vector3: return Vector3.BACK))
	return [v, n]


## A box of this size centered on the origin with its edges rounded `radius` deep: 108
## triangles, for what you see from close by (a plain box is 12).
static func rounded_box(size: Vector3, radius: float) -> Array:
	var half := size * 0.5
	var r := clampf(radius, 0.001, minf(half.x, minf(half.y, half.z)))
	var out_v := PackedVector3Array()
	var out_n := PackedVector3Array()
	for axis in 3:
		for side in [-1.0, 1.0]:
			var u := (axis + 1) % 3
			var v := (axis + 2) % 3
			var steps_u := [-half[u], -half[u] + r, half[u] - r, half[u]]
			var steps_v := [-half[v], -half[v] + r, half[v] - r, half[v]]
			for i in 3:
				for j in 3:
					var quad: Array[Vector3] = []
					var facing: Array[Vector3] = []
					for c in [[0, 0], [1, 0], [1, 1], [0, 1]]:
						var p := Vector3.ZERO
						p[axis] = half[axis] * side
						p[u] = steps_u[i + c[0]]
						p[v] = steps_v[j + c[1]]
						var core := p.clamp(-(half - Vector3.ONE * r), half - Vector3.ONE * r)
						var n := (p - core).normalized()
						quad.append(core + n * r)
						facing.append(n)
					for k in ([0, 2, 1, 0, 3, 2] if side > 0.0 else [0, 1, 2, 0, 2, 3]):
						out_v.append(quad[k])
						out_n.append(facing[k])
	return [out_v, out_n]


## The upper edge of a seat's back, from its middle to its side, for one and for two: how far
## out (1: the side), and how high (1: the top). It goes up round each head.
const SEAT_EDGE := {
	1: [Vector2(0, 1), Vector2(0.22, 0.99), Vector2(0.40, 0.95), Vector2(0.52, 0.86), Vector2(0.67, 0.78), Vector2(0.86, 0.71), Vector2(0.97, 0.60), Vector2(1, 0.42), Vector2(0.96, 0)],
	2: [Vector2(0, 0.80), Vector2(0.09, 0.82), Vector2(0.19, 0.91), Vector2(0.31, 0.98), Vector2(0.47, 1), Vector2(0.63, 0.98), Vector2(0.75, 0.91), Vector2(0.87, 0.80), Vector2(0.96, 0.67), Vector2(1, 0.48), Vector2(0.97, 0)],
}
const SEAT_THICK := 0.10
const SEAT_LEANS := 0.13  # m back for a meter up

## A seat for one, or for two side by side, that looks along -Z: its back, leaning, and what
## you sit on, in a box of this size round the origin. Returns [the cushions, the shell behind
## them]: 130 triangles for one, 162 for two.
static func seat(size: Vector3, places: int) -> Array:
	var half := size * 0.5
	# (A curve through those points: twice as many of them, but for the straight side.)
	var given: Array = SEAT_EDGE[places]
	var edge: Array[Vector2] = []
	for i in given.size() - 1:
		edge.append(given[i])
		if i < given.size() - 2:
			var before: Vector2 = given[i - 1] if i > 0 else Vector2(-given[1].x, given[1].y)
			edge.append((given[i] as Vector2).cubic_interpolate(given[i + 1], before, given[i + 2], 0.5))
	edge.append(given[-1])
	var outline := PackedVector2Array()
	for i in range(edge.size() - 1, 0, -1):
		outline.append(edge[i] * Vector2(-1, 1))
	outline.append_array(edge)
	for i in outline.size():
		outline[i] = Vector2(outline[i].x * half.x, lerpf(-half.y + 0.05, half.y, outline[i].y))
	# Two rounds of it: whole at the front, drawn in at the back, so that its edge is soft.
	var rounds: Array = [PackedVector3Array(), PackedVector3Array()]
	var facing: Array = [PackedVector3Array(), PackedVector3Array()]
	var count := outline.size()
	for i in count:
		var along := outline[(i + 1) % count] - outline[(i + count - 1) % count]
		var out := Vector2(-along.y, along.x).normalized()
		for k in 2:
			var p := outline[i] - out * SEAT_THICK * 0.4 * k
			rounds[k].append(Vector3(p.x, p.y, half.z - SEAT_THICK * (1.0 - k) - SEAT_LEANS * (half.y - p.y)))
			facing[k].append(Vector3(out.x, out.y, 0.9 * k).normalized())
	var cushions := [PackedVector3Array(), PackedVector3Array()]
	var shell := [PackedVector3Array(), PackedVector3Array()]
	for i in count:
		var j := (i + 1) % count
		_patch(shell, [rounds[0][i], rounds[0][j], rounds[1][j], rounds[1][i]], [facing[0][i], facing[0][j], facing[1][j], facing[1][i]])
	var cut := Geometry2D.triangulate_polygon(outline)
	for i in range(0, cut.size(), 3):
		for k in 2:
			var flat := Vector3(0, 0, k * 2.0 - 1.0)
			_patch(shell if k == 1 else cushions, [rounds[k][cut[i]], rounds[k][cut[i + 1]], rounds[k][cut[i + 2]]], [flat, flat, flat])
	# What you sit on, seen from the side: a round front edge.
	var back := half.z - SEAT_THICK - SEAT_LEANS * size.y + 0.02
	var side := [Vector2(back, -half.y + 0.15), Vector2(-half.z + 0.07, -half.y + 0.17), Vector2(-half.z, -half.y + 0.11), Vector2(-half.z + 0.05, -half.y), Vector2(back, -half.y + 0.03)]
	var ways := [Vector2(0.05, 1), Vector2(-0.35, 1), Vector2(-1, 0.1), Vector2(-0.3, -1), Vector2(0, -1)]
	var across := half.x * 0.95
	for i in 4:
		var points: Array[Vector3] = []
		var normals: Array[Vector3] = []
		for corner: Vector2i in [Vector2i(-1, i), Vector2i(1, i), Vector2i(1, i + 1), Vector2i(-1, i + 1)]:
			points.append(Vector3(across * corner.x, side[corner.y].y, side[corner.y].x))
			normals.append(Vector3(0, ways[corner.y].y, ways[corner.y].x).normalized())
		_patch(cushions, points, normals)
	for x: float in [-1.0, 1.0]:
		var out := Vector3(x, 0, 0)
		_patch(cushions, side.map(func(at: Vector2) -> Vector3: return Vector3(across * x, at.y, at.x)), [out, out, out, out, out])
	return [cushions, shell]


## Three or four corners with their normals, put the way round that these look out.
static func _patch(to: Array, points: Array, normals: Array) -> void:
	for k in range(2, points.size()):
		var a: Vector3 = points[0]
		var out: Vector3 = normals[0] + normals[k - 1] + normals[k]
		var order := [0, k - 1, k] if (points[k] - a).cross(points[k - 1] - a).dot(out) > 0.0 else [0, k, k - 1]
		for i: int in order:
			to[0].append(points[i])
			to[1].append(normals[i])


## The shape as a mesh of its own.
static func mesh(shape: Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = shape[0]
	arrays[Mesh.ARRAY_NORMAL] = shape[1]
	var tool := SurfaceTool.new()
	tool.create_from_arrays(arrays)
	tool.index()  # (points shared again: less to draw and to keep)
	return tool.commit()
