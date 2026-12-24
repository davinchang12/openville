extends RefCounted
## A model part's JSON (see CONTRIBUTING.md) as faces: [points, normals, finish], where
## finish is [color name, material kind, role]. Points go clockwise seen from outside.

const Shapes := preload("res://core/shapes.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")

## An edge that bends more than this is drawn sharp.
const CREASE := 42.0
const CREASE_FAR := 75.0
## The stand-in for afar: this few points round a skin, no section that changes its shape
## by less than this (or this, so near to the one before it), no underside, no mark
## narrower than this (but for lamps) and no part smaller than this share of the whole
## model's length (but for lamps, and up to a car's).
const FAR_POINTS := 8
const FAR_BEND := 0.045
const FAR_BEND_NEAR := 0.12
const FAR_SECTIONS := 0.16
const FAR_PART := 0.18
const FAR_PART_MOST := 0.75
const FAR_MARK := 0.12
const TYRE_POINTS := 20
const TYRE_POINTS_FAR := 14
const OPEN_POINTS := 18
const ARCH_STEPS := 8
## Where a mark is seen from: [the axis it is projected along, the side it is put on
## (0: both), the axes its shape is drawn in].
const SEEN_FROM := {
	"front": [2, -1, 0, 1], "back": [2, 1, 0, 1], "top": [1, 1, 0, 2],
	"side": [0, 0, 2, 1], "left": [0, -1, 2, 1], "right": [0, 1, 2, 1],
}


static func finish_of(entry: Dictionary, role := "") -> Array:
	var color_name := String(entry.get("color", "white"))
	var kind := String(entry.get("material", ""))
	return [color_name, Materials.kind_for_color(color_name, "lacquer") if kind == "" else kind, role]


## Any part but a wheel, where the part puts it (and mirrored, if it says so). far: for
## the stand-in of a model this long (m), 0 for the model itself. (core/recipe.gd takes the
## same three steps one by one.)
static func of_part(part: Dictionary, far_length := 0.0) -> Array:
	var faces := bare(part, far_length > 0.0)
	for mark: Dictionary in marks_of(part):
		faces = paint(faces, mark, far_length > 0.0)
	return place(part, faces, far_length)


## The part's shape about its own middle, before anything is painted on it.
static func bare(part: Dictionary, far: bool) -> Array:
	var type := String(part.get("type", "box"))
	var size: Vector3 = Content.vec3(part.get("size", [1, 1, 1]))
	if type == "loft":
		return loft(part, loft_points(part, far), far)
	if far:
		return _plain(part, size)
	if type == "seat":
		var made := Shapes.seat(size, int(part.get("places", 1)))
		return _triangles(made[0], Vector3.ONE, finish_of(part)) + _triangles(made[1], Vector3.ONE, finish_of({"color": part.get("shell", part.get("color")), "material": "plastic"}))
	if type == "rounded":
		return _triangles(Shapes.rounded_box(size, float(part.get("radius", 0.05))), Vector3.ONE, finish_of(part))
	return _triangles(MeshBatcher.unit_arrays(type), unit_scale(type, size), finish_of(part))


## What is painted on a part. (Only skins can be painted on.) An open hull is hollowed out
## once it is painted: what is on its sides is not on the inside of them.
static func marks_of(part: Dictionary) -> Array:
	if part.get("type", "box") != "loft":
		return []
	var marks: Array = part.get("marks", [])
	return marks + [{"hollows": part}] if part.has("well") else marks


## Faces of `bare` where the part puts them; none of them if they are too small for the
## stand-in of a model `far_length` long.
static func place(part: Dictionary, faces: Array, far_length := 0.0) -> Array:
	if far_length > 0.0 and finish_of(part)[1] != "light" and box_round(faces).size.length() < minf(FAR_PART * far_length, FAR_PART_MOST):
		return []
	var at := placement(part)
	var out := []
	for face in faces:
		var points: PackedVector3Array = at * (face[0] as PackedVector3Array)
		var normals: PackedVector3Array = Transform3D(at.basis, Vector3.ZERO) * (face[1] as PackedVector3Array)
		out.append([points, normals, face[2]])
		if part.get("mirror", false):
			out.append([_mirrored(points), _mirrored(normals), face[2]])
	return out


static func box_round(faces: Array) -> AABB:
	var box := AABB(faces[0][0][0], Vector3.ZERO)
	for face in faces:
		for p: Vector3 in face[0]:
			box = box.expand(p)
	return box


## From afar anything that is not a skin is a box.
static func _plain(part: Dictionary, size: Vector3) -> Array:
	if part.get("type", "") == "seat":  # (of a seat, its back)
		var back := []
		for face in _triangles(MeshBatcher.unit_arrays("box"), Vector3(size.x, size.y, Shapes.SEAT_THICK), finish_of(part)):
			back.append([Transform3D(Basis(), Vector3(0, 0, (size.z - Shapes.SEAT_THICK) * 0.5)) * (face[0] as PackedVector3Array), face[1], face[2]])
		return back
	return _triangles(MeshBatcher.unit_arrays("box"), size, finish_of(part))


static func placement(part: Dictionary) -> Transform3D:
	return Transform3D(Basis.from_euler(Content.vec3(part.get("rot", [0, 0, 0])) * PI / 180.0), Content.vec3(part.get("offset", [0, 0, 0])))


static func unit_scale(type: String, size: Vector3) -> Vector3:
	return Vector3(size.x, size.y * 0.5, size.z) if type == "capsule" else size


static func _mirrored(points: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in range(points.size() - 1, -1, -1):
		out.append(points[i] * Vector3(-1, 1, 1))
	return out


static func _triangles(shape: Array, scale: Vector3, finish: Array) -> Array:
	var out := []
	var points: PackedVector3Array = shape[0]
	for i in range(0, points.size(), 3):
		var normals := PackedVector3Array()
		for k in 3:
			normals.append((shape[1][i + k] / scale).normalized())
		out.append([PackedVector3Array([points[i] * scale, points[i + 1] * scale, points[i + 2] * scale]), normals, finish])
	return out


# --- Skins ------------------------------------------------------------------------------

## The faces of a "loft" part as nothing but their points, which loft() makes faces of.
## (Each of the two takes long enough to be done on its own: core/recipe.gd.)
static func loft_points(part: Dictionary, far: bool) -> Array[PackedVector3Array]:
	var arches: Array = [] if far else part.get("arches", [])
	return _split_at_arches(Shapes.skin_faces(_rings(part, part.get("sections", []), arches, far)), arches)


static func loft(part: Dictionary, points: Array[PackedVector3Array], far: bool) -> Array:
	var arches: Array = [] if far else part.get("arches", [])
	var normals := Shapes.crease(points, CREASE_FAR if far else CREASE)
	var finish := finish_of(part)
	var out := []
	for f in points.size():
		var own := finish
		if _in_arch(points[f], arches):
			own = ["dark", "dark", ""]
		elif (far or part.get("open", false)) and Shapes.outward(points[f]).normalized().y < (-0.9 if far else -0.5):
			continue
		out.append([points[f], normals[f], own])
	return out


## A face of four points that is half the inside of an arch and half the skin beside it
## bends along the arch's edge: there it is two.
static func _split_at_arches(faces: Array[PackedVector3Array], arches: Array) -> Array[PackedVector3Array]:
	if arches.is_empty():
		return faces
	var out: Array[PackedVector3Array] = []
	for face in faces:
		var whole := true
		if face.size() == 4 and not _in_arch(face, arches):
			for k in 2:
				var one := PackedVector3Array([face[k], face[k + 1], face[k + 2]])
				var two := PackedVector3Array([face[k + 2], face[(k + 3) % 4], face[k]])
				if _in_arch(one, arches) != _in_arch(two, arches):
					Shapes.keep_face(out, one)
					Shapes.keep_face(out, two)
					whole = false
					break
		if whole:
			out.append(face)
	return out


## The inside of a wheel arch: every point of it on the arch or below.
static func _in_arch(face: PackedVector3Array, arches: Array) -> bool:
	for arch in arches:
		var inside := true
		for p in face:
			var off := absf(p.z - float(arch[0]))
			var radius := float(arch[2])
			if off > radius + 0.0001 or p.y > float(arch[1]) + sqrt(maxf(0.0, radius * radius - off * off)) + 0.001:
				inside = false
				break
		if inside:
			return true
	return false


## The skin's rings: one for each section, and a few along each wheel arch, whose lower
## edge is lifted to the arch.
static func _rings(part: Dictionary, sections: Array, arches: Array, far: bool) -> Array[PackedVector3Array]:
	var corner := float(part.get("corner", 0.4))
	var count := FAR_POINTS if far else int(part.get("points", 16))
	var cuts := []  # [z, the arch's height there]
	for i in sections.size():
		var z := float(sections[i][0])
		var inside := arches.any(func(arch: Array) -> bool: return absf(z - float(arch[0])) < float(arch[2]) + 0.02)
		var spare := false
		if far and i > 0 and i < sections.size() - 1:
			var bend := _bend(_section_at(sections, cuts[-1][0]), sections[i], sections[i + 1])
			spare = bend < (FAR_BEND_NEAR if z - float(cuts[-1][0]) < FAR_SECTIONS else FAR_BEND)
		if not inside and not spare:
			cuts.append([z, -INF])
	for arch in arches:
		for k in ARCH_STEPS + 1:
			var angle := PI * k / ARCH_STEPS
			var z := float(arch[0]) - float(arch[2]) * cos(angle)
			cuts.append([z, float(arch[1]) + float(arch[2]) * sin(angle)])
			if k == 0 or k == ARCH_STEPS:
				cuts.append([z + (-0.00001 if k == 0 else 0.00001), -INF])  # (the arch's upright edge)
	cuts.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out: Array[PackedVector3Array] = []
	for cut in cuts:
		var s := _section_at(sections, cut[0])
		var ring := Shapes.ring(cut[0], s[1], s[2], s[3], s[4], corner, count)
		out.append(_lift(ring, cut[1]) if cut[1] > s[3] else ring)
	return out


## How far the section `at` is from what goes straight from the one before it to the one after.
static func _bend(before: Array, at: Array, after: Array) -> float:
	var t := inverse_lerp(float(before[0]), float(after[0]), float(at[0]))
	var most := 0.0
	for k in range(1, 5):
		most = maxf(most, absf(lerpf(before[k], after[k], t) - float(at[k])))
	return most


static func _section_at(sections: Array, z: float) -> Array:
	for i in sections.size() - 1:
		var a: Array = sections[i]
		var b: Array = sections[i + 1]
		if z >= float(a[0]) and z <= float(b[0]):
			var t := inverse_lerp(float(a[0]), float(b[0]), z)
			return range(5).map(func(k: int) -> float: return lerpf(a[k], b[k], t))
	return sections[0] if z < float(sections[0][0]) else sections[-1]


## A ring with everything below `height` lifted to it, its new edge still on the skin.
static func _lift(ring: PackedVector3Array, height: float) -> PackedVector3Array:
	var out := ring.duplicate()
	var count := ring.size()
	var edge := 0.0
	for i in count:
		var a := ring[i]
		var b := ring[(i + 1) % count]
		if (a.y < height) != (b.y < height):
			edge = maxf(edge, absf(lerpf(a.x, b.x, inverse_lerp(a.y, b.y, height))))
	for i in count:
		if ring[i].y < height:
			var beside := maxf(ring[(i + 1) % count].y, ring[(i + count - 1) % count].y) >= height
			out[i] = Vector3(signf(ring[i].x) * (edge if beside else minf(absf(ring[i].x), edge)), height, ring[i].z)
	return out


# --- Open hulls -------------------------------------------------------------------------

## A boat is open on top. Its "well" goes from one z to another, `wall` in from the skin and
## down to `floor`: the deck over it is cut away, and sides, a floor and a rim round it are put
## in. From afar it is only painted on.
static func _hollowed(faces: Array, part: Dictionary, far: bool) -> Array:
	var sections: Array = part["sections"]
	var well: Dictionary = part["well"]
	var corner := float(part.get("corner", 0.4))
	var wall := float(well["wall"])
	var bottom := float(well["floor"])
	var cuts := [float(well["from"])]
	for s: Array in sections:
		if float(s[0]) > cuts[0] + 0.05 and float(s[0]) < float(well["to"]) - 0.05:
			cuts.append(float(s[0]))
	cuts.append(float(well["to"]))
	# Round it once: along the right side toward the stern, and back along the left.
	var above := PackedVector3Array()
	var below := PackedVector3Array()
	for side: float in [1.0, -1.0]:
		for z: float in cuts:
			var s := _section_at(sections, z)
			var half := float(s[2]) - wall
			above.append(Vector3(side * half, _deck_at(s, half, corner), z))
			below.append(Vector3(side * maxf(0.05, _half_at(s, bottom, corner) - wall), bottom, z))
		cuts.reverse()
	var shape := PackedVector2Array()
	for p in above:
		shape.append(Vector2(p.x, p.z))
	if _area(shape) < 0.0:
		shape.reverse()
	var finish := finish_of(well)
	if far:
		return _paint_shape(faces, shape, SEEN_FROM["top"], [], finish)
	var gone := ["dark", "dark", "gone"]
	var out := _paint_shape(faces, shape, SEEN_FROM["top"], [], gone).filter(func(face: Array) -> bool: return face[2] != gone)
	var inside: Array[PackedVector3Array] = [_facing(below, Vector3.UP)]
	var round_it: Array[PackedVector3Array] = []
	var middle := Vector3(0.0, 0.0, (cuts[0] + cuts[-1]) * 0.5)
	var rim: Array = well.get("rim", [])
	var count := above.size()
	for i in count:
		var next := (i + 1) % count
		var across := (above[next] - above[i]).cross(Vector3.UP)
		var inward := across if across.dot(middle - above[i]) > 0.0 else -across
		inside.append(_facing(PackedVector3Array([above[i], above[next], below[next], below[i]]), inward))
		if rim.is_empty():
			continue
		var a := _rim_at(above, i, float(rim[0]), float(rim[1]))
		var b := _rim_at(above, next, float(rim[0]), float(rim[1]))
		round_it.append(_facing(PackedVector3Array([a[0], b[0], b[1], a[1]]), inward))
		round_it.append(_facing(PackedVector3Array([a[1], b[1], b[2], a[2]]), Vector3.UP))
		round_it.append(_facing(PackedVector3Array([a[2], b[2], b[3], a[3]]), -inward))
	_append(out, inside, finish)
	if not rim.is_empty():
		_append(out, round_it, finish_of({"color": rim[2], "material": rim[3]}))
	return out


## The rim's outline at a corner of the well: up its inside, over, and down outside.
static func _rim_at(edge: PackedVector3Array, i: int, wide: float, high: float) -> PackedVector3Array:
	var before := (edge[i] - edge[posmod(i - 1, edge.size())]).cross(Vector3.UP).normalized()
	var after := (edge[(i + 1) % edge.size()] - edge[i]).cross(Vector3.UP).normalized()
	var out_by := (before + after) * wide / (1.0 + before.dot(after))
	if out_by.dot(edge[i] * Vector3(1, 0, 0)) < 0.0:
		out_by = -out_by
	return PackedVector3Array([edge[i], edge[i] + Vector3(0, high, 0), edge[i] + out_by + Vector3(0, high, 0), edge[i] + out_by - Vector3(0, 0.06, 0)])


static func _facing(face: PackedVector3Array, way: Vector3) -> PackedVector3Array:
	var out := face.duplicate()
	if Shapes.outward(out).dot(way) < 0.0:
		out.reverse()
	return out


## How high a section's skin stands `half` out from its middle, and how far out it is at a height.
static func _deck_at(s: Array, half: float, corner: float) -> float:
	var across := pow(clampf(half / maxf(float(s[2]), 0.01), 0.0, 1.0), 1.0 / corner)
	return lerpf(s[3], s[4], 0.5 + 0.5 * pow(sqrt(1.0 - across * across), corner))


static func _half_at(s: Array, height: float, corner: float) -> float:
	var up := clampf(inverse_lerp(s[3], s[4], height) * 2.0 - 1.0, -1.0, 1.0)
	var tilt := pow(absf(up), 1.0 / corner)
	return lerpf(s[1], s[2], up * 0.5 + 0.5) * pow(sqrt(1.0 - tilt * tilt), corner)


# --- Marks ------------------------------------------------------------------------------

## Paints a mark (a window, a lamp, a door's edge) on the faces that look its way: they
## are cut along its outline, and what is inside takes its finish.
static func paint(faces: Array, mark: Dictionary, far: bool) -> Array:
	if mark.has("hollows"):
		return _hollowed(faces, mark["hollows"], far)
	var seen: Array = SEEN_FROM[String(mark.get("from", "side"))]
	var shape := _outline(mark.get("shape", []))
	if far and not mark.has("role") and _narrowest(shape) < FAR_MARK:
		return faces
	var finish := finish_of(mark, String(mark.get("role", "")))
	faces = _paint_shape(faces, shape, seen, mark.get("depth", []), finish)
	if mark.get("mirror", false):
		var other := PackedVector2Array()
		for i in range(shape.size() - 1, -1, -1):
			other.append(shape[i] * Vector2(-1, 1))
		faces = _paint_shape(faces, other, seen, mark.get("depth", []), finish)
	return faces


## Two points are the corners of a rectangle. Always counter-clockwise.
static func _outline(raw: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in raw:
		out.append(Vector2(p[0], p[1]))
	if out.size() == 2:
		out = PackedVector2Array([out[0], Vector2(out[1].x, out[0].y), out[1], Vector2(out[0].x, out[1].y)])
	if _area(out) < 0.0:
		out.reverse()
	return out


static func _area(shape: PackedVector2Array) -> float:
	var twice := 0.0
	for i in shape.size():
		twice += shape[i].cross(shape[(i + 1) % shape.size()])
	return twice * 0.5


static func _narrowest(shape: PackedVector2Array) -> float:
	var box := Rect2(shape[0], Vector2.ZERO)
	for p in shape:
		box = box.expand(p)
	return minf(box.size.x, box.size.y)


static func _paint_shape(faces: Array, shape: PackedVector2Array, seen: Array, depth: Array, finish: Array) -> Array:
	var along: int = seen[0]
	var u: int = seen[2]
	var v: int = seen[3]
	var box := Rect2(shape[0], Vector2.ZERO)
	var edges := []  # [direction into the shape, how far along it the edge is]
	for i in shape.size():
		box = box.expand(shape[i])
		var way := shape[(i + 1) % shape.size()] - shape[i]
		var inward := Vector3.ZERO
		inward[u] = -way.y
		inward[v] = way.x
		var on := Vector3.ZERO
		on[u] = shape[i].x
		on[v] = shape[i].y
		edges.append([inward, inward.dot(on)])
	if not depth.is_empty():
		var inward := Vector3.ZERO
		inward[along] = 1.0
		edges.append([inward, float(depth[0])])
		edges.append([-inward, -float(depth[1])])
	var out := []
	for face in faces:
		var points: PackedVector3Array = face[0]
		var least := Vector2(INF, INF)
		var most := -least
		for p in points:
			var flat := Vector2(p[u], p[v])
			least = least.min(flat)
			most = most.max(flat)
		if most.x <= box.position.x or most.y <= box.position.y or least.x >= box.end.x or least.y >= box.end.y:
			out.append(face)
			continue
		var look: float = Shapes.outward(points).normalized()[along]
		if (absf(look) if seen[1] == 0 else look * float(seen[1])) < 0.2:
			out.append(face)
			continue
		_cut(face, edges, finish, out)
	return out


## Appends to `out` the pieces of a face inside all the edges, with `finish`, and the
## rest as they were.
static func _cut(face: Array, edges: Array, finish: Array, out: Array) -> void:
	var points: PackedVector3Array = face[0]
	var normals: PackedVector3Array = face[1]
	if finish[2] == "" and Content.PANELS.has(face[2][2]):
		finish = [finish[0], finish[1], face[2][2]]  # (a handle painted on a door goes with the door)
	var rest := []
	for edge in edges:
		var way: Vector3 = edge[0]
		var over := PackedFloat32Array()
		var most := -INF
		var least := INF
		for p in points:
			var by := way.dot(p) - float(edge[1])
			over.append(by)
			most = maxf(most, by)
			least = minf(least, by)
		if least >= -0.000001:
			continue
		if most <= 0.000001:
			out.append(face)
			return
		var inside := [PackedVector3Array(), PackedVector3Array()]
		var outside := [PackedVector3Array(), PackedVector3Array()]
		for i in points.size():
			var next := (i + 1) % points.size()
			if over[i] >= 0.0:
				inside[0].append(points[i])
				inside[1].append(normals[i])
			if over[i] <= 0.0:  # (a point right on the edge is a corner of both)
				outside[0].append(points[i])
				outside[1].append(normals[i])
			if (over[i] > 0.0 and over[next] < 0.0) or (over[i] < 0.0 and over[next] > 0.0):
				var t := over[i] / (over[i] - over[next])
				for half in [inside, outside]:
					half[0].append(points[i].lerp(points[next], t))
					half[1].append(normals[i].lerp(normals[next], t).normalized())
		rest.append([outside[0], outside[1], face[2]])
		points = inside[0]
		normals = inside[1]
	for piece in rest + [[points, normals, finish]]:
		if piece[0].size() > 2 and Shapes.outward(piece[0]).length_squared() > 1e-14:
			out.append(piece)


## The half of a lamp toward the middle of the car (its faces are all on one side of it).
static func inner_half(lamp: Array) -> Array:
	var least := INF
	var most := -INF
	for face in lamp:
		for p: Vector3 in face[0]:
			least = minf(least, p.x)
			most = maxf(most, p.x)
	var middle := (least + most) * 0.5
	var inward := Vector3(-signf(middle), 0, 0)
	var finish := ["white", "light", "reverse_lamp"]
	var out := []
	for face in lamp:
		_cut(face, [[inward, inward.x * middle]], finish, out)
	return out.filter(func(face: Array) -> bool: return face[2] == finish)


# --- Wheels -----------------------------------------------------------------------------

## A wheel round its own middle: the tyre, and a rim that looks to +X, or both ways
## (`both`: a scooter's, seen from either side).
static func wheel(part: Dictionary, both: bool, far := false) -> Array:
	var size: Vector3 = Content.vec3(part.get("size", [0.2, 0.6, 0.6]))
	var wide := size.x * 0.5
	var tall := size.y * 0.5
	var count := TYRE_POINTS_FAR if far else TYRE_POINTS
	var spokes := int(part.get("spokes", 5))
	var rubber := ["rubber", "rubber", ""]
	var metal := ["silver", "metal", ""] if not part.has("color") else [String(part["color"]), String(part.get("material", "metal")), ""]
	var inner := [Vector2(0, tall)] if both else ([Vector2(-wide, tall)] if far else [Vector2(-wide, 0), Vector2(-wide, tall)])
	var out := []
	if part.get("open", false):
		return _open_wheel(wide, tall, spokes, rubber, metal, far)
	if far:
		# (Of the tread only the lower half: the rest is in the body.)
		_turned(out, inner + [Vector2(wide, tall)], count, rubber, 0 if both else count / 2)
		_turned(out, [Vector2(wide, tall), Vector2(wide, tall * 0.62)], count, rubber)
		var disc := PackedVector3Array()
		for i in count:
			disc.append(Vector3(wide, tall * 0.62 * sin(TAU * i / count), tall * 0.62 * cos(TAU * i / count)))
		_append(out, [disc], metal)
	else:
		_turned(out, inner + [Vector2(wide * 0.72, tall), Vector2(wide, tall * 0.9), Vector2(wide, tall * 0.66)], count, rubber)
		if spokes == 0:  # a plain steel wheel
			_turned(out, [Vector2(wide, tall * 0.66), Vector2(wide * 0.6, tall * 0.56), Vector2(wide * 0.85, tall * 0.3), Vector2(wide * 0.85, 0)], count, metal)
		else:
			_turned(out, [Vector2(wide, tall * 0.66), Vector2(wide * 0.45, tall * 0.58)], count, metal)
			_turned(out, [Vector2(wide * 0.45, tall * 0.58), Vector2(wide * 0.45, 0)], count, ["dark", "dark", ""])
			_spokes(out, wide, tall, spokes, metal)
			_turned(out, [Vector2(wide * 0.8, tall * 0.17), Vector2(wide * 0.95, tall * 0.13), Vector2(wide * 0.95, 0)], 6, metal)
	if both:
		var turn := Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
		for face in out.duplicate():
			out.append([turn * (face[0] as PackedVector3Array), turn * (face[1] as PackedVector3Array), face[2]])
	return out


## A motorbike's or a bicycle's wheel: a round tyre on a thin rim, and what is between the
## spokes is air. Seen alike from both sides.
static func _open_wheel(wide: float, tall: float, spokes: int, rubber: Array, metal: Array, far: bool) -> Array:
	var out := []
	var deep := minf(wide * 2.0, tall * 0.3) if wide > 0.04 else wide * 1.6
	if far:
		_turned(out, [Vector2(-wide, tall - deep), Vector2(-wide * 0.7, tall), Vector2(wide * 0.7, tall), Vector2(wide, tall - deep), Vector2(-wide, tall - deep)], 12, rubber)
		return out
	_turned(out, [Vector2(-wide, tall - deep * 0.6), Vector2(-wide * 0.6, tall - deep * 0.1), Vector2(0, tall), Vector2(wide * 0.6, tall - deep * 0.1), Vector2(wide, tall - deep * 0.6)], OPEN_POINTS, rubber)
	_turned(out, [Vector2(wide, tall - deep * 0.6), Vector2(wide * 0.8, tall - deep * 1.15), Vector2(-wide * 0.8, tall - deep * 1.15), Vector2(-wide, tall - deep * 0.6)], OPEN_POINTS, metal)
	var faces: Array[PackedVector3Array] = []
	var thick := clampf(tall * 0.35 / maxf(spokes, 1.0), 0.004, 0.02)
	var along := wide * (0.3 if spokes > 9 else 0.55)
	for k in spokes:
		var turn := Basis(Vector3.RIGHT, TAU * k / spokes)
		var ends: Array[PackedVector3Array] = []
		for at: float in [tall * 0.1, tall - deep * 1.1]:
			ends.append(PackedVector3Array([turn * Vector3(along, thick, at), turn * Vector3(-along, thick, at), turn * Vector3(-along, -thick, at), turn * Vector3(along, -thick, at)]))
		var hub := (ends[0][0] + ends[0][2] + ends[1][0] + ends[1][2]) * 0.25
		for i in 4:
			var next := (i + 1) % 4
			var side := PackedVector3Array([ends[0][i], ends[1][i], ends[1][next], ends[0][next]])
			if Shapes.outward(side).dot((side[0] + side[2]) * 0.5 - hub) < 0.0:
				side.reverse()
			faces.append(side)
	_append(out, faces, metal)
	_turned(out, [Vector2(-wide * 1.1, 0), Vector2(-wide * 1.1, tall * 0.12), Vector2(wide * 1.1, tall * 0.12), Vector2(wide * 1.1, 0)], 8, metal)
	return out


## A line of [along the axle, away from it] points, turned round the axle. (from: the first of
## `count` steps there is, up from the front.)
static func _turned(out: Array, line: Array, count: int, finish: Array, from := 0) -> void:
	var faces: Array[PackedVector3Array] = []
	for k in line.size() - 1:
		for i in range(from, count):
			var face := PackedVector3Array()
			for corner in [[k, i], [k, i + 1], [k + 1, i + 1], [k + 1, i]]:
				var at: Vector2 = line[corner[0]]
				var angle: float = TAU * corner[1] / count
				face.append(Vector3(at.x, at.y * sin(angle), at.y * cos(angle)))
			Shapes.keep_face(faces, face)
	_append(out, faces, finish)


static func _spokes(out: Array, wide: float, tall: float, count: int, finish: Array) -> void:
	var faces: Array[PackedVector3Array] = []
	for k in count:
		var turn := Basis(Vector3.RIGHT, TAU * k / count)
		var front := PackedVector3Array()
		var back := PackedVector3Array()
		for corner in [[0.78, 0.10, -0.115], [0.78, 0.10, 0.115], [0.86, 0.60, 0.085], [0.86, 0.60, -0.085]]:
			front.append(turn * Vector3(wide * corner[0], tall * corner[1], tall * corner[2]))
			back.append(turn * Vector3(wide * 0.4, tall * corner[1], tall * corner[2]))
		faces.append(front)
		faces.append(PackedVector3Array([front[0], front[3], back[3], back[0]]))
		faces.append(PackedVector3Array([front[2], front[1], back[1], back[2]]))
	_append(out, faces, finish)


static func _append(out: Array, faces: Array[PackedVector3Array], finish: Array) -> void:
	var normals := Shapes.crease(faces, CREASE)
	for f in faces.size():
		out.append([faces[f], normals[f], finish])
