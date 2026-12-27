extends RefCounted
## A skin being made: tubes over rings of points, sheets and strands, for bodies that are bent
## by a skeleton (core/body_mesh.gd). Whole rings are placed at once by the engine and not
## point by point, and what is made once is kept and put together with the rest, so that a
## body is a matter of a few milliseconds.
##
## A row of a tube: [y, x, z, half width, depth to the front, depth to the back, place on the
## chain of bones (1.5: half the second, half the third), the last of the three sets of
## triangles that keeps the row, tilt (m up for a meter back), shade, lean (m up for a meter
## outwards)]. What is left out at the end is 0, 0, 1, 0.

enum { Y, X, Z, WIDE, FRONT, BACK, ALONG, KEEPS, TILT, SHADE, LEAN, ROW }

var points := PackedVector3Array()
var normals := PackedVector3Array()
## Beside each point: the part of the body + 0.05 to 0.95 for how shaded it is, and what else is
## to be known of it there (core/person.gdshader).
var marks := PackedVector2Array()
var bones := PackedInt32Array()
var weights := PackedFloat32Array()
## The triangles, each a Vector3 of the three points it joins: to move them all on by as many
## points as came before is one step for the engine. Three sets, for near, further off and far.
var sets: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
## What is noted beside each point from here on.
var note := 0.0

## The middle of the end that was closed last, at the bottom and at the top.
var _hubs: Array[int] = [0, 0]

static var _rings: Dictionary = {}
static var _strips: Dictionary = {}
static var _counting := PackedVector2Array()


## A row with all that may be left out, and what the options of its tube do to it.
static func full(row: Array) -> Array:
	if row.size() == ROW:
		return row
	return row + [0, 0.0, 1.0, 0.0].slice(row.size() - KEEPS)


## Twice as many rows, the new ones on a curve through those there are.
static func finer(rows: Array) -> Array:
	var out: Array = []
	var last := rows.size() - 1
	for i in rows.size():
		var b := full(rows[i])
		out.append(b)
		if i == last:
			break
		var a := full(rows[maxi(i - 1, 0)])
		var c := full(rows[i + 1])
		var d := full(rows[mini(i + 2, last)])
		var mid: Array = []
		for k in ROW:
			if k == ALONG or k == SHADE:
				mid.append((float(b[k]) + float(c[k])) * 0.5)
			elif k == KEEPS:
				mid.append(0)
			else:
				mid.append((9.0 * (float(b[k]) + float(c[k])) - float(a[k]) - float(d[k])) / 16.0)
		# (How far up its outer edge is, and not how steep: a steep narrow row between two others
		# would stand out like a horn.)
		mid[LEAN] = 0.0 if mid[WIDE] <= 0.0 else (9.0 * (float(b[LEAN]) * float(b[WIDE]) + float(c[LEAN]) * float(c[WIDE])) - float(a[LEAN]) * float(a[WIDE]) - float(d[LEAN]) * float(d[WIDE])) / 16.0 / float(mid[WIDE])
		out.append(mid)
	return out


## Only the rows a body keeps from further off: the ends, and what the second set of triangles
## has.
static func fewer(rows: Array) -> Array:
	var out: Array = []
	for i in rows.size():
		if i == 0 or i == rows.size() - 1 or int(rows[i][KEEPS]) > 0:
			out.append(rows[i])
	return out


## Points round a circle from the front (-Z) by +X, as three runs: the front to the right, the
## back, and the left to the front. power: under 1 is squarer.
static func _ring(around: int, power: float) -> Array[PackedVector3Array]:
	var key := around + int(power * 1000.0) * 100
	if not _rings.has(key):
		var runs: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
		for i in around:
			var turn := TAU * i / around
			var s := sin(turn)
			var c := cos(turn)
			if power != 1.0:
				s = signf(s) * pow(absf(s), power)
				c = signf(c) * pow(absf(c), power)
			runs[0 if i * 4 <= around else (1 if i * 4 < around * 3 else 2)].append(Vector3(s, 0.0, -c))
		_rings[key] = runs
	return _rings[key]


## The triangles between two rings, the second `up` points on, every `step`th point of them, and
## none over the columns in `open`.
static func _strip(around: int, step: int, up: int, open: Array) -> PackedVector3Array:
	var key := "%d %d %d %s" % [around, step, up, open]
	if not _strips.has(key):
		var made := PackedVector3Array()
		for a in range(0, around, step):
			if a in open:
				continue
			var b := (a + step) % around
			made.append(Vector3(a, b, a + up))
			made.append(Vector3(b, b + up, a + up))
		_strips[key] = made
	return _strips[key]


static func on_by(faces: PackedVector3Array, many: int) -> PackedVector3Array:
	return Transform3D(Basis.IDENTITY, Vector3.ONE * many) * faces


## The bones a place on a chain goes with: [bone, bone, 0, 0] and how much of each.
static func hold(chain: Array, along: float) -> Array:
	var low := mini(int(along), chain.size() - 2)
	var share := clampf(along - low, 0.0, 1.0)
	return [PackedInt32Array([chain[low], chain[low + 1], 0, 0]), PackedFloat32Array([1.0 - share, share, 0.0, 0.0])]


## As many points as were just put down, all with the same bones, part and shade.
func _mark(many: int, part: float, shade: float, held: Array) -> void:
	var some := PackedVector2Array()
	some.resize(many)
	some.fill(Vector2(part + 0.05 + 0.9 * shade, note))
	marks.append_array(some)
	var which: PackedInt32Array = (held[0] as PackedInt32Array).duplicate()
	var share: PackedFloat32Array = (held[1] as PackedFloat32Array).duplicate()
	while which.size() < many * 4:
		which.append_array(which.duplicate())
		share.append_array(share.duplicate())
	bones.append_array(which.slice(0, many * 4))
	weights.append_array(share.slice(0, many * 4))


func point(p: Vector3, part: float, shade: float, held: Array) -> int:
	points.append(p)
	marks.append(Vector2(part + 0.05 + 0.9 * shade, note))
	bones.append_array(held[0])
	weights.append_array(held[1])
	return points.size() - 1


func face(a: int, b: int, c: int, coarse := 0) -> void:
	sets[coarse].append(Vector3(a, b, c))


## A skin over rows of `around` points, from the lowest up; returns its first point. options:
##   "side"      -1: the row's x to the left; "in": m nearer the middle
##   "power"     under 1: squarer
##   "low", "high"  how an end is closed: "round", "blunt" as it is, "flat" with an edge, or
##               "hollow", an opening with its edge turned in
##   "sets"      in how many of the three sets of triangles it is
##   "least"     points round it in the sets for further off, and no fewer
##   "open"      [the first row, the last, the columns that are left out between them]
##   "lap"       [bones]: a skirt, hung from the hips and both legs
func tube(rows: Array, around: int, part: float, chain: Array, options := {}) -> int:
	var side: float = options.get("side", 1.0)
	var nearer: float = options.get("in", 0.0)
	var runs := _ring(around, options.get("power", 1.0))
	var many_sets: int = options.get("sets", 3)
	var least: int = options.get("least", 0)
	var open: Array = options.get("open", [])
	var lap: Array = options.get("lap", [])
	var first := points.size()
	var last := rows.size() - 1
	var ends: Array = [full(rows[0]), full(rows[last])]
	for given: Array in rows:
		var row := full(given)
		var x := 0.0 if row[X] == 0 else (float(row[X]) - nearer) * side
		var across := Vector3(row[WIDE], row[LEAN] * side * row[WIDE], 0.0)
		var at := Vector3(x, row[Y], row[Z])
		var ahead := Transform3D(across, Vector3.UP, Vector3(0.0, row[TILT] * row[FRONT], row[FRONT]), at)
		var behind := Transform3D(across, Vector3.UP, Vector3(0.0, row[TILT] * row[BACK], row[BACK]), at)
		points.append_array(ahead * runs[0])
		points.append_array(behind * runs[1])
		points.append_array(ahead * runs[2])
		if lap.is_empty():
			_mark(around, part, row[SHADE], hold(chain, row[ALONG]))
		else:
			for i in around:
				marks.append(Vector2(part + 0.05 + 0.9 * row[SHADE], note))
				_hang(points[points.size() - around + i].x, row[ALONG], lap)
	for coarse in many_sets:
		var step := 1 if coarse == 0 else maxi(1, around / least) if least > 0 else (2 if coarse == 1 or around <= 8 else around / 4)
		var kept: Array[int] = []
		for r in rows.size():
			if r == 0 or r == last or int(full(rows[r])[KEEPS]) >= coarse:
				kept.append(r)
		for k in kept.size() - 1:
			# (A sleeve just goes into the shirt in the sets for far off.)
			var left_out: Array = open[2] if not open.is_empty() and coarse == 0 and kept[k] >= open[0] and kept[k] < open[1] else []
			sets[coarse].append_array(on_by(_strip(around, step, (kept[k + 1] - kept[k]) * around, left_out), first + kept[k] * around))
		for top in 2:
			_close(options.get(["low", "high"][top], ""), ends[top], first + (last * around if top else 0), around, step, top == 1, part, chain, lap, coarse)
	return first


func _hang(x: float, along: float, lap: Array) -> void:
	# Hips to thighs to shins, and each side with its own leg.
	var right := smoothstep(-0.09, 0.09, x)
	var upper := along if along <= 1.0 else 2.0 - along
	var other := 1.0 - upper
	bones.append_array([lap[1], lap[2], lap[0] if along <= 1.0 else lap[3], lap[0] if along <= 1.0 else lap[4]])
	weights.append_array([upper * (1.0 - right), upper * right, other * (1.0 - right), other * right])


func _close(kind: String, row: Array, rim: int, around: int, step: int, top: bool, part: float, chain: Array, lap: Array, coarse: int) -> void:
	if kind == "":
		return
	if kind == "blunt":
		if coarse == 0:
			for i in range(1, around - 1):
				face(rim, rim + i if top else rim + i + 1, rim + i + 1 if top else rim + i)
		return
	if coarse == 0:
		var out := 1.0 if top else -1.0
		var ring := points.slice(rim, rim + around)
		var middle := Vector3.ZERO
		for p in ring:
			middle += p / around
		var shade: float = row[SHADE]
		var held := hold(chain, row[ALONG]) if lap.is_empty() else []
		if kind == "round":
			# (Over a small last row nearly flat, or the crown has a point.)
			middle.y += out * minf(row[WIDE], minf(row[FRONT], row[BACK])) * (0.12 if row[WIDE] < 0.025 else 0.28)
		else:
			# (An edge: the row again, a hair's breadth on, with normals of its own.)
			if kind == "hollow":
				shade = 0.25
				middle.y -= out * 0.03
			points.append_array(Transform3D(Basis.IDENTITY, Vector3(0, -out * 0.0004, 0)) * ring)
			if lap.is_empty():
				_mark(around, part, shade, held)
			else:
				for p in ring:
					marks.append(Vector2(part + 0.05 + 0.9 * shade, note))
					_hang(p.x, row[ALONG], lap)
		points.append(middle)
		marks.append(Vector2(part + 0.05 + 0.9 * shade, note))
		if lap.is_empty():
			bones.append_array(held[0])
			weights.append_array(held[1])
		else:
			_hang(middle.x, row[ALONG], lap)
		_hubs[int(top)] = points.size() - 1
	var hub := _hubs[int(top)]
	var edge := rim if kind == "round" else hub - around
	for a in range(0, around, step):
		var b := (a + step) % around
		face(edge + (a if top else b), edge + (b if top else a), hub, coarse)


## A sheet over rows of points that are each given, as many in every row: what is not round
## (a collar, a lapel). Seen from both sides if `both`: its back is put down as well.
func sheet(rows: Array[PackedVector3Array], part: float, shade: float, held: Array, both := false) -> int:
	var first := points.size()
	var wide := rows[0].size()
	for row in rows:
		points.append_array(row)
		_mark(wide, part, shade, held)
	for r in rows.size() - 1:
		for i in wide - 1:
			var a := first + r * wide + i
			face(a, a + 1, a + wide)
			face(a + 1, a + wide + 1, a + wide)
	if both:
		var back := points.size()
		var under := points.slice(first, back)
		points.append_array(Transform3D(Basis.IDENTITY, Vector3(0, -0.0006, 0)) * under)
		_mark(under.size(), part, shade * 0.55, held)
		for r in rows.size() - 1:
			for i in wide - 1:
				var a := back + r * wide + i
				face(a, a + wide, a + 1)
				face(a + 1, a + wide, a + wide + 1)
	return first


## Whatever is this near `center` (in its own `size` each way) swells out by `by`, the nearest
## most; on both sides alike where `both`. first: the first point it may be.
func swell(first: int, center: Vector3, size: Vector3, by: Vector3, both := true) -> void:
	for i in range(first, points.size()):
		var p := points[i]
		var side := -1.0 if both and p.x < 0.0 else 1.0
		var off := (Vector3(p.x * side, p.y, p.z) - center) / size
		var far := off.length_squared()
		if far < 5.0:
			points[i] = p + Vector3(by.x * side, by.y, by.z) * exp(-far)


## The same on the left of the body, of something on its right (whose bones are even numbers from
## 4 on: core/body_mesh.gd).
func mirrored() -> RefCounted:
	var out: RefCounted = get_script().new()
	var flip := Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3.ZERO)
	out.points = flip * points
	out.normals = flip * normals
	out.marks = marks.duplicate()
	for bone in bones:
		out.bones.append(bone - 1 if bone >= 4 else bone)
	out.weights = weights.duplicate()
	var round_the_other_way := Transform3D(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3.ZERO)
	for coarse in 3:
		out.sets[coarse] = round_the_other_way * sets[coarse]
	return out


## Every point's normal out of the triangles that share it; two points in the same place have
## the same one.
func smooth() -> void:
	var many := points.size()
	normals.resize(many)
	if many == 0:
		return
	while _counting.size() < many:
		_counting.append(Vector2(_counting.size(), 0))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = _counting.slice(0, many)
	arrays[Mesh.ARRAY_INDEX] = _numbers(sets[0])
	var tool := SurfaceTool.new()
	tool.create_from_arrays(arrays)
	tool.generate_normals()
	var made := tool.commit_to_arrays()
	var which: PackedVector2Array = made[Mesh.ARRAY_TEX_UV]
	var out: PackedVector3Array = made[Mesh.ARRAY_NORMAL]
	for k in which.size():
		normals[int(which[k].x)] = out[k]
	for i in many:
		if normals[i].length_squared() < 0.5:
			# (In the middle of an armhole there are no triangles: that point is for far off only.)
			normals[i] = Vector3(signf(points[i].x), 0, 0) if points[i].x != 0.0 else Vector3.FORWARD


## All of another after what is there.
func add(other: RefCounted) -> void:
	var first := points.size()
	points.append_array(other.points)
	normals.append_array(other.normals)
	marks.append_array(other.marks)
	bones.append_array(other.bones)
	weights.append_array(other.weights)
	for coarse in 3:
		sets[coarse].append_array(on_by(other.sets[coarse], first))


## As whole numbers. (A float of n times the least there is above nothing has the bits of the
## whole number n: so the engine makes all of them in one step, where one by one they were the
## longest part of a body. A processor that takes such small ones for nothing does it the long way.)
const LEAST := 1.401298464324817e-45
static var _exact := _in_one_step(PackedVector3Array([Vector3(1, 2, 70001)])) == PackedInt32Array([1, 2, 70001])


static func _numbers(faces: PackedVector3Array) -> PackedInt32Array:
	return _in_one_step(faces) if _exact else PackedInt32Array(Array(faces.to_byte_array().to_float32_array()))


static func _in_one_step(faces: PackedVector3Array) -> PackedInt32Array:
	return (Transform3D(Basis.from_scale(Vector3.ONE * LEAST), Vector3.ZERO) * faces).to_byte_array().to_int32_array()


## coarser: how long an edge may go missing (m) before the second and the third set are drawn
## instead of the first; []: there is only the first.
func mesh(coarser: Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = marks
	# (Where each point is on a body standing still, for the paint: the bones move the other one.)
	arrays[Mesh.ARRAY_CUSTOM0] = points.to_byte_array().to_float32_array()
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = _numbers(sets[0])
	var further := {}
	for k in coarser.size():
		further[coarser[k]] = _numbers(sets[k + 1])
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], further, Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return out
