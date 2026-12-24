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
	var meeting := {}  # where -> the faces with a point there
	for f in faces.size():
		looks.append(outward(faces[f]))
		flat.append(looks[f].normalized())
		for p in faces[f]:
			var where := Vector3i((p * 2000.0).round())
			if not meeting.has(where):
				meeting[where] = PackedInt32Array()
			if not meeting[where].has(f):
				meeting[where].append(f)
	var out: Array[PackedVector3Array] = []
	for f in faces.size():
		var normals := PackedVector3Array()
		for p in faces[f]:
			var sum := Vector3.ZERO
			for other in meeting[Vector3i((p * 2000.0).round())]:
				if flat[other].dot(flat[f]) >= least:
					sum += looks[other]
			normals.append(sum.normalized())
		out.append(normals)
	return out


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
