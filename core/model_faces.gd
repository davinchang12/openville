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
## narrower than this (or this, a lamp) and no part smaller than this share of the whole
## model's length (but for lamps, and up to a car's).
const FAR_POINTS := 8
const FAR_BEND := 0.045
const FAR_BEND_NEAR := 0.12
const FAR_SECTIONS := 0.16
const FAR_PART := 0.18
const FAR_PART_MOST := 0.75
const FAR_MARK := 0.136
const FAR_LAMP := 0.036
## A grille is there down to this, and what a lamp is let into down to that: a car's face. What is
## round and narrower than the next is a box, and what a frame shows round by no more than the
## last is as large as the frame, which is not there.
const FAR_GRILLE := 0.11
const FAR_HOUSING := 0.06
const FAR_ROUND := 0.15
const FAR_FRAME := 0.03
const TYRE_POINTS := 28
const TYRE_POINTS_FURTHER := 16
const TYRE_POINTS_FAR := 12
const OPEN_POINTS := 36
const OPEN_POINTS_FURTHER := 16
## A wheel arch: so many steps round it, and how far in the dark goes behind it (m).
const ARCH_STEPS := 14
const ARCH_STEPS_FURTHER := 8
const ARCH_DEEP := 0.3
## From further off a skin has no mark narrower than this (m), a lamp's than that, and nothing
## in its cross-section that stands out by less than this share of it. Of other parts, what is
## rounded and no larger than that (m) is a box, and so is a rod no thicker than this.
const FURTHER_MARK := 0.06
const FURTHER_LAMP := 0.016
const FURTHER_BEND := 0.028
const FURTHER_PART := 0.8
const FURTHER_ROD := 0.07
## A face's finish is [color name, material kind, role], and where it matters a fourth: seen
## only from close by, or only from further off (a part's "seen"; which of them is drawn is
## the engine's choice, by how large they are in the picture: core/recipe.gd). A fifth is from
## how low to how high a number plate goes.
enum { SEEN_BOTH, SEEN_CLOSE, SEEN_FURTHER }
const SEEN := {"close": SEEN_CLOSE, "further": SEEN_FURTHER}
## Cross-sections with a shape of their own (a loft's "profile"), in place of a rounded
## rectangle: one half, from the underside out and up to the middle of the top, each point
## [share of the half width at that height, share of the height]. A body is drawn in under its
## doors, has a sill below that, and a shoulder that catches the light; a cabin leans in and
## bends over to the roof.
const PROFILES := {
	"soft": [[0.78, 0.0], [0.93, 0.02], [0.965, 0.065], [0.955, 0.15], [0.972, 0.34], [0.995, 0.55], [1.0, 0.655], [0.99, 0.71], [0.968, 0.79], [0.955, 0.88], [0.915, 0.95], [0.83, 0.985], [0.45, 0.999], [0.0, 1.0]],
	"crisp": [[0.78, 0.0], [0.935, 0.02], [0.97, 0.06], [0.972, 0.125], [0.947, 0.165], [0.957, 0.34], [0.985, 0.54], [1.0, 0.65], [0.997, 0.672], [0.968, 0.735], [0.958, 0.86], [0.928, 0.94], [0.85, 0.983], [0.45, 0.998], [0.0, 1.0]],
	"square": [[0.8, 0.0], [0.95, 0.015], [0.977, 0.05], [0.977, 0.19], [0.955, 0.225], [0.968, 0.45], [1.0, 0.64], [1.0, 0.715], [0.98, 0.752], [0.973, 0.9], [0.953, 0.96], [0.9, 0.99], [0.45, 1.0], [0.0, 1.0]],
	"low": [[0.8, 0.0], [0.95, 0.02], [0.985, 0.075], [0.97, 0.19], [0.93, 0.33], [0.945, 0.48], [1.0, 0.655], [0.997, 0.7], [0.958, 0.79], [0.9, 0.885], [0.8, 0.955], [0.6, 0.988], [0.3, 1.0], [0.0, 1.0]],
	"hips": [[0.78, 0.0], [0.94, 0.02], [0.965, 0.075], [0.938, 0.15], [0.942, 0.36], [0.985, 0.55], [1.0, 0.65], [0.995, 0.685], [0.957, 0.76], [0.946, 0.88], [0.915, 0.955], [0.84, 0.988], [0.45, 1.0], [0.0, 1.0]],
	"van": [[0.8, 0.0], [0.95, 0.007], [0.985, 0.028], [0.985, 0.09], [0.968, 0.108], [0.978, 0.3], [1.0, 0.425], [1.0, 0.45], [0.984, 0.472], [0.988, 0.8], [0.972, 0.92], [0.925, 0.97], [0.8, 0.992], [0.4, 1.0], [0.0, 1.0]],
	"cabin": [[1.0, 0.0], [1.0, 0.3], [0.995, 0.6], [0.975, 0.8], [0.93, 0.91], [0.84, 0.97], [0.55, 0.996], [0.0, 1.0]],
	"cabin_square": [[1.0, 0.0], [1.0, 0.68], [0.985, 0.85], [0.95, 0.94], [0.87, 0.985], [0.5, 1.0], [0.0, 1.0]],
}
## The same from afar: a body and a cabin.
const PROFILE_FAR := [[0.93, 0.0], [0.955, 0.3], [1.0, 0.67], [0.94, 0.92], [0.6, 1.0]]
const PROFILE_FAR_CABIN := [[1.0, 0.0], [0.99, 0.66], [0.9, 0.94], [0.5, 1.0]]
const PROFILE_FAR_VAN := [[0.95, 0.0], [1.0, 0.44], [0.985, 0.85], [0.8, 0.99], [0.4, 1.0]]
## The spokes of a wheel by its "style": those between one bolt and the next, each [off the
## middle at the hub, at the rim, half as wide as this at the hub, at the rim], as shares of
## the rim's radius.
const STYLES := {
	"star": [[0.0, 0.0, 0.17, 0.115]],
	"twin": [[-0.10, -0.15, 0.052, 0.055], [0.10, 0.15, 0.052, 0.055]],
	"fork": [[-0.045, -0.27, 0.06, 0.05], [0.045, 0.27, 0.06, 0.05]],
	"blade": [[-0.04, 0.2, 0.12, 0.075]],
	"slim": [[0.0, 0.0, 0.055, 0.045]],
}
## A mark is on the faces that look its way by this much; if it has a depth, by that.
const LOOKS := 0.2
const LOOKS_AT_ALL := 0.06
## Where a mark is seen from: [the axis it is projected along, the side it is put on
## (0: both), the axes its shape is drawn in].
const SEEN_FROM := {
	"front": [2, -1, 0, 1], "back": [2, 1, 0, 1], "top": [1, 1, 0, 2],
	"side": [0, 0, 2, 1], "left": [0, -1, 2, 1], "right": [0, 1, 2, 1],
}


static var _fewer := {}  # a profile -> as it is from further off


static func finish_of(entry: Dictionary, role := "") -> Array:
	var color_name := String(entry.get("color", "white"))
	var kind := String(entry.get("material", ""))
	return [color_name, Materials.kind_for_color(color_name, "lacquer") if kind == "" else kind, role]


## Any part but a wheel, where the part puts it (and mirrored, if it says so). far: for
## the stand-in of a model this long (m), 0 for the model itself. (core/recipe.gd takes the
## same three steps one by one.)
static func of_part(part: Dictionary, far_length := 0.0) -> Array:
	var faces := bare(part, far_length > 0.0)
	for mark: Dictionary in marks_of(part, far_length > 0.0):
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
	if type == "helm":
		return _triangles(Shapes.helm(size), Vector3.ONE, finish_of(part))
	if type == "ring":
		return _triangles(Shapes.hoop(size, float(part["hole"])), Vector3.ONE, finish_of(part))
	if type == "rounded":
		return _triangles(Shapes.rounded_box(size, float(part.get("radius", 0.05))), Vector3.ONE, finish_of(part))
	return _triangles(MeshBatcher.unit_arrays(type), unit_scale(type, size), finish_of(part))


## What is painted on a part. (Only skins can be painted on.) Its wheel arches are cut out
## after that, from afar not at all, and then an open hull is hollowed out: what is on its
## sides is not on the inside of them. lining: the inside is made from this, so of the marks only
## its windows count, but one by one.
static func marks_of(part: Dictionary, far: bool, lining := false) -> Array:
	if part.get("type", "box") != "loft":
		return []
	var out := []
	for mark: Dictionary in part.get("marks", []):
		# (From afar no pane in a frame that is dark anyway, no door in the color it is on, and nothing narrow.)
		if lining:
			if mark.get("color", "") == "glass":
				out.append(mark)
			continue
		if far and (mark.get("seen", "") == "close" or (Content.PANELS.has(mark.get("role", "")) and finish_of(mark) == finish_of(part))):
			continue
		if far:
			mark = _mark_afar(mark)
			if not out.is_empty() and _frames(out[-1], mark):
				mark["shape"] = out.pop_back()["shape"]
		out.append(mark)
	if far:
		out = range(out.size()).filter(func(i: int) -> bool: return _wide_enough_afar(out, i)).map(func(i: int) -> Dictionary: return out[i])
	if not far:
		for arch: Array in part.get("arches", []):
			out.append({"opens": part, "arch": arch})
	if part.has("well"):
		out.append({"hollows": part})
	if part.has("lip") and not far:
		out.append({"lips": part})
	return out


## What stands in for a part of a vehicle from further off ("seen"), if anything does: a skin
## with less on it, a box for a seat and for what is rounded.
static func further(part: Dictionary) -> Dictionary:
	if part.has("seen") or part.has("well") and part.get("profile", "") == "":
		return {}
	var out := part.duplicate()
	out["seen"] = "further"
	match String(part.get("type", "box")):
		"rounded":
			out["type"] = "box"
			return out if Content.vec3(part.get("size")).length() < FURTHER_PART else {}
		"cylinder":
			var across := float(part["size"][0])
			out.merge({"type": "box", "size": [across * 0.88, part["size"][1], across * 0.88]}, true)
			return out if across <= FURTHER_ROD else {}
		"seat":
			var size: Vector3 = Content.vec3(part.get("size"))
			var at: Vector3 = Content.vec3(part.get("offset", [0, 0, 0]))
			out.merge({"type": "box", "size": [size.x * 0.92, size.y * 0.72, 0.14], "offset": [at.x, at.y + size.y * 0.12, at.z + size.z * 0.36]}, true)
			return out if not part.has("rot") else {}
		"loft":
			var marks: Array = part.get("marks", [])
			if marks.is_empty() and not part.has("profile") and int(part.get("points", 16)) <= 10:
				return {}
			out.erase("lip")
			out["steps"] = ARCH_STEPS_FURTHER
			# (Glass is a mesh of its own, and stays as it is: so does what it is let into.)
			if not marks.any(func(mark: Dictionary) -> bool: return mark.get("color", "") == "glass"):
				out["fewer"] = true
				out["points"] = maxi(10, int(part.get("points", 16)) * 2 / 3)
				var sections: Array = part["sections"]
				if absf(float(sections[-1][0]) - float(sections[0][0])) < 0.25:  # (a mirror)
					out["points"] = 8
					out["sections"] = [sections[0], sections[sections.size() / 2], sections[-1]]
			out["marks"] = marks.filter(_worth_it_further.bind(finish_of(part))).map(_mark_further)
			return out
	return {}


static func _worth_it_further(mark: Dictionary, on: Array) -> bool:
	var role := String(mark.get("role", ""))
	if role in ["tail_lamp", "driver_window"] or mark.get("color", "") == "glass":
		return true
	if Content.PANELS.has(role):
		return finish_of(mark) != on
	return _narrowest(_outline(mark["shape"])) >= (FURTHER_LAMP if role == "head_lamp" else FURTHER_MARK)


static func _mark_afar(mark: Dictionary) -> Dictionary:
	var out := mark.duplicate()
	var shape := _outline(mark["shape"])
	if shape.size() >= 8 and _narrowest(shape) < FAR_ROUND:
		var box := _box_of(shape)
		out["shape"] = [[box.position.x, box.position.y], [box.end.x, box.end.y]]
	return out


static func _wide_enough_afar(marks: Array, i: int) -> bool:
	var least := FAR_LAMP if marks[i].has("role") else FAR_GRILLE if marks[i].get("material", "") in ["bars", "net"] else FAR_MARK
	if i + 1 < marks.size() and marks[i + 1].get("role", "") == "head_lamp" and _within(marks[i + 1], marks[i]):
		least = FAR_HOUSING
	return _narrowest(_outline(marks[i]["shape"])) >= least


static func _within(mark: Dictionary, other: Dictionary) -> bool:
	return mark.get("from", "side") == other.get("from", "side") and mark.get("mirror", false) == other.get("mirror", false) \
			and _box_of(_outline(other["shape"])).encloses(_box_of(_outline(mark["shape"])))


## Whether a mark is no more than an edge round the one after it.
static func _frames(mark: Dictionary, next: Dictionary) -> bool:
	if mark.has("role") or not _within(next, mark):
		return false
	var edge := _box_of(_outline(mark["shape"])).size - _box_of(_outline(next["shape"])).size
	return maxf(edge.x, edge.y) <= FAR_FRAME * 2.0


static func _mark_further(mark: Dictionary) -> Dictionary:
	var out := mark.duplicate()
	out.erase("sunk")
	if Content.PANELS.has(out.get("role", "")):
		out.erase("role")
	if out["shape"].size() >= 8 and not out.get("role", "") == "tail_lamp":
		out["shape"] = range(0, out["shape"].size(), 2).map(func(i: int) -> Array: return mark["shape"][i])
	return out


## Faces of `bare` where the part puts them; none of them if they are too small for the
## stand-in of a model `far_length` long.
static func place(part: Dictionary, faces: Array, far_length := 0.0) -> Array:
	var seen: int = SEEN.get(part.get("seen", ""), SEEN_BOTH)
	if faces.is_empty() or (far_length > 0.0 and seen != SEEN_BOTH):
		return []
	if far_length > 0.0 and finish_of(part)[1] != "light" and box_round(faces).size.length() < minf(FAR_PART * far_length, FAR_PART_MOST):
		return []
	var at := placement(part)
	var turn := Transform3D(at.basis, Vector3.ZERO)
	var stays := at == Transform3D.IDENTITY
	var out := []
	var last := []  # (faces next to each other mostly have the same finish)
	var finish := []
	for face in faces:
		var points: PackedVector3Array = face[0] if stays else at * (face[0] as PackedVector3Array)
		var normals: PackedVector3Array = face[1] if stays else turn * (face[1] as PackedVector3Array)
		if not is_same(last, face[2]):
			last = face[2]
			finish = last if seen == SEEN_BOTH else [last[0], last[1], last[2], seen] + last.slice(4)
		out.append([points, normals, finish])
		if part.get("mirror", false):
			out.append([_mirrored(points), _mirrored(normals), finish])
	return out


static func box_round(faces: Array) -> AABB:
	var box := AABB(faces[0][0][0], Vector3.ZERO)
	for face in faces:
		for p: Vector3 in face[0]:
			box = box.expand(p)
	return box


## From afar anything that is not a skin is a box.
static func _plain(part: Dictionary, size: Vector3) -> Array:
	if part.get("type", "") in ["seat", "ring", "helm"]:  # (behind windows that are only painted on; a hole filled in)
		return []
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
	return Shapes.skin_faces(_rings(part, part.get("sections", []), far))


static func loft(part: Dictionary, points: Array[PackedVector3Array], far: bool) -> Array:
	var normals := Shapes.crease(points, CREASE_FAR if far else CREASE)
	var finish := finish_of(part)
	var out := []
	for f in points.size():
		if (far or part.get("open", false)) and Shapes.outward(points[f]).normalized().y < (-0.9 if far else -0.5):
			continue
		out.append([points[f], normals[f], finish])
	return out


## The skin's rings, one for each section.
static func _rings(part: Dictionary, sections: Array, far: bool) -> Array[PackedVector3Array]:
	var out: Array[PackedVector3Array] = []
	var before: Array = []
	for i in sections.size():
		if far and i > 0 and i < sections.size() - 1:
			var bend := _bend(before, sections[i], sections[i + 1])
			if bend < (FAR_BEND_NEAR if float(sections[i][0]) - float(before[0]) < FAR_SECTIONS else FAR_BEND):
				continue
		before = sections[i]
		out.append(_ring(part, before, far))
	return out


static func _ring(part: Dictionary, s: Array, far := false) -> PackedVector3Array:
	var half := _profile(part, far)
	if half.is_empty():
		return Shapes.ring(s[0], s[1], s[2], s[3], s[4], float(part.get("corner", 0.4)), FAR_POINTS if far else int(part.get("points", 16)))
	var out := PackedVector3Array()
	for p: Array in half:
		out.append(Vector3(float(p[0]) * lerpf(s[1], s[2], p[1]), lerpf(s[3], s[4], p[1]), s[0]))
	for i in range(half.size() - 1, -1, -1):
		if out[i].x > 0.0:
			out.append(out[i] * Vector3(-1, 1, 1))
	return out


static func _profile(part: Dictionary, far := false) -> Array:
	var its := String(part.get("profile", ""))
	if its == "" or not (far or part.get("fewer", false)):
		return PROFILES.get(its, [])
	if not far:
		if not _fewer.has(its):
			_fewer[its] = _straightened(PROFILES[its])
		return _fewer[its]
	return PROFILE_FAR_VAN if its == "van" else PROFILE_FAR_CABIN if its.begins_with("cabin") else PROFILE_FAR


## A line of points without those that are next to straight between the ones that stay.
static func _straightened(line: Array) -> Array:
	var out := [line[0]]
	for i in range(1, line.size() - 1):
		var from := Vector2(out[-1][0], out[-1][1])
		var way := (Vector2(line[i + 1][0], line[i + 1][1]) - from).normalized()
		if absf(way.cross(Vector2(line[i][0], line[i][1]) - from)) > FURTHER_BEND:
			out.append(line[i])
	return out + [line[-1]]


## How far out a skin is `y` up, at a section of it.
static func _wide_at(part: Dictionary, s: Array, y: float) -> float:
	var half := _profile(part)
	if half.is_empty():
		return _half_at(s, y, float(part.get("corner", 0.4)))
	var up := clampf(inverse_lerp(s[3], s[4], y), 0.0, 1.0)
	for i in half.size() - 1:
		var a: Array = half[i]
		var b: Array = half[i + 1]
		if up <= float(b[1]):
			return lerpf(float(a[0]) * lerpf(s[1], s[2], a[1]), float(b[0]) * lerpf(s[1], s[2], b[1]), inverse_lerp(a[1], b[1], up) if b[1] > a[1] else 0.0)
	return 0.0


## How high it is so far out from its middle: the top of it.
static func _high_at(part: Dictionary, s: Array, x: float) -> float:
	var half := _profile(part)
	if half.is_empty():
		return _deck_at(s, x, float(part.get("corner", 0.4)))
	for i in range(half.size() - 1, 0, -1):
		var inner := float(half[i][0]) * lerpf(s[1], s[2], half[i][1])
		var outer := float(half[i - 1][0]) * lerpf(s[1], s[2], half[i - 1][1])
		if x <= outer and outer > inner:
			return lerpf(s[3], s[4], lerpf(half[i][1], half[i - 1][1], clampf(inverse_lerp(inner, outer, x), 0.0, 1.0)))
	return s[3]


# --- Wheel arches -----------------------------------------------------------------------

## The edge of an arch from the front of its foot up and over to the back: [z, y] of each, and
## which way is out of the arch there.
static func _arch_edge(part: Dictionary, arch: Array) -> Array:
	var line := PackedVector2Array()
	var ways := PackedVector2Array()
	var middle := Vector2(arch[0], arch[1])
	var radius := float(arch[2])
	var steps := int(part.get("steps", ARCH_STEPS))
	for k in steps + 1:
		var way := Vector2.from_angle(PI - PI * k / steps)
		line.append(middle + way * radius)
		ways.append(way)
	for side: float in [-1.0, 1.0]:
		var foot := Vector2(middle.x + side * radius, 0.0)
		foot.y = float(_section_at(part["sections"], foot.x)[3])
		if foot.y < middle.y - 0.01:
			line.insert(0 if side < 0.0 else line.size(), foot)
			ways.insert(0 if side < 0.0 else ways.size(), Vector2(side, 0.0))
	return [line, ways]


## An opening in the skin for a wheel, on both sides, and the dark of the inside of it.
static func _opened(faces: Array, part: Dictionary, arch: Array) -> Array:
	var line: PackedVector2Array = _arch_edge(part, arch)[0]
	var shape := line.duplicate()
	shape.append(Vector2(line[line.size() - 1].x, line[0].y - 1.0))
	shape.append(Vector2(line[0].x, line[0].y - 1.0))
	if _area(shape) < 0.0:
		shape.reverse()
	var gone := ["dark", "dark", "gone"]
	var out := _paint_shape(faces, shape, SEEN_FROM["side"], [], gone).filter(func(face: Array) -> bool: return face[2] != gone)
	var edge := PackedVector3Array()
	var least := INF
	for at in line:
		edge.append(Vector3(_wide_at(part, _section_at(part["sections"], at.x), at.y), at.y, at.x))
		least = minf(least, edge[edge.size() - 1].x)
	var inside: Array[PackedVector3Array] = []
	var middle := Vector3(0.0, arch[1], arch[0])
	for side: float in [1.0, -1.0]:
		var wall := PackedVector3Array()
		for i in edge.size():
			var a := edge[i] * Vector3(side, 1, 1)
			var a_in := Vector3(maxf(0.05, least - ARCH_DEEP) * side, a.y, a.z)
			wall.append(a_in)
			if i + 1 < edge.size():
				var b := edge[i + 1] * Vector3(side, 1, 1)
				inside.append(_facing(PackedVector3Array([a, b, Vector3(a_in.x, b.y, b.z), a_in]), (middle - a) * Vector3(0, 1, 1)))
		inside.append(_facing(wall, Vector3(side, 0, 0)))
	_append(out, inside, ["dark", "dark", ""])
	return out


## The edge of each arch turned outwards a little, or a strip of plastic round it: a part's
## "lip" is [how wide, how far it stands out], and a color and a material if not its own.
static func _lipped(faces: Array, part: Dictionary) -> Array:
	var lip: Array = part["lip"]
	var wide := float(lip[0])
	var proud := float(lip[1])
	var own := finish_of(part) if lip.size() < 4 else [lip[2], lip[3], ""]
	var round_it: Array[PackedVector3Array] = []
	for arch: Array in part.get("arches", []):
		var edge := _arch_edge(part, arch)
		var strips: Array[PackedVector3Array] = []
		for i in edge[0].size():
			var at: Vector2 = edge[0][i]
			var way: Vector2 = edge[1][i]
			var strip := PackedVector3Array()
			for step: Array in [[1.0, 0.0], [0.6, proud], [0.12, proud * 1.1], [0.0, proud * 0.6], [0.0, 0.0]]:
				var p: Vector2 = at + way * wide * float(step[0])
				strip.append(Vector3(_wide_at(part, _section_at(part["sections"], p.x), p.y) + float(step[1]), p.y, p.x))
			strips.append(strip)
		for side: float in [1.0, -1.0]:
			for i in strips.size() - 1:
				for k in strips[i].size() - 1:
					var face := PackedVector3Array([strips[i][k], strips[i + 1][k], strips[i + 1][k + 1], strips[i][k + 1]])
					var toward := Vector3(1, 0, 0) if k < 3 else Vector3(0, float(arch[1]), float(arch[0])) - face[0] * Vector3(0, 1, 1)
					Shapes.keep_face(round_it, Transform3D(Basis.from_scale(Vector3(side, 1, 1)), Vector3.ZERO) * (_facing(face, toward) if side > 0.0 else _turned_over(_facing(face, toward))))
	var out := faces.duplicate()
	_append(out, round_it, [own[0], own[1], "", SEEN_CLOSE])
	return out


static func _turned_over(face: PackedVector3Array) -> PackedVector3Array:
	var out := face.duplicate()
	out.reverse()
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


# --- Open hulls -------------------------------------------------------------------------

## A boat is open on top. Its "well" goes from one z to another, `wall` in from the skin and
## down to `floor`: the deck over it is cut away, and sides, a floor and a rim round it are put
## in. From afar it is only painted on.
static func _hollowed(faces: Array, part: Dictionary, far: bool) -> Array:
	if far and part.has("profile"):  # (a car, whose cabin is over it)
		return faces
	var sections: Array = part["sections"]
	var well: Dictionary = part["well"]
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
			above.append(Vector3(side * half, _high_at(part, s, half), z))
			below.append(Vector3(side * maxf(0.05, _wide_at(part, s, bottom) - wall), bottom, z))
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
	if mark.has("opens"):
		return _opened(faces, mark["opens"], mark["arch"])
	if mark.has("lips"):
		return _lipped(faces, mark["lips"])
	var seen: Array = SEEN_FROM[String(mark.get("from", "side"))]
	var shape := _outline(mark.get("shape", []))
	var finish := finish_of(mark, String(mark.get("role", "")))
	if finish[1] == "plate":
		var box := _box_of(shape)
		finish.append_array([SEEN_BOTH, Vector2(box.position.y, box.end.y)])
	var sunk := 0.0 if far else float(mark.get("sunk", 0.0))
	faces = _paint_shape(faces, shape, seen, mark.get("depth", []), finish, sunk)
	if mark.get("mirror", false):
		var other := PackedVector2Array()
		for i in range(shape.size() - 1, -1, -1):
			other.append(shape[i] * Vector2(-1, 1))
		faces = _paint_shape(faces, other, seen, mark.get("depth", []), finish, sunk)
	return faces


## Of these faces those that may take a mark from this side, and the rest. (It is done once for
## all marks that follow each other from one side: a car has fifty.)
static func looking(faces: Array, side: String) -> Array:
	var seen: Array = SEEN_FROM[side]
	var out := [[], []]
	for face in faces:
		_measured(face)
		var look: float = face[4][seen[0]]
		out[0 if (absf(look) if seen[1] == 0 else look * float(seen[1])) >= LOOKS_AT_ALL else 1].append(face)
	return out


## The box round a face and the way it looks are kept with it.
static func _measured(face: Array) -> void:
	if face.size() < 5:
		face.resize(5)
		face[3] = box_round([face])
		face[4] = Shapes.outward(face[0]).normalized()


## From where to where a mark goes along the skin it is on.
static func span_of(mark: Dictionary) -> Vector2:
	var span := Vector2(INF, -INF)
	for at: Array in mark["shape"]:
		span = Vector2(minf(span.x, at[0]), maxf(span.y, at[0]))
	return span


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
	var box := _box_of(shape)
	return minf(minf(box.size.x, box.size.y), absf(_area(shape)) / maxf(box.size.x, box.size.y))


static func _box_of(shape: PackedVector2Array) -> Rect2:
	var box := Rect2(shape[0], Vector2.ZERO)
	for p in shape:
		box = box.expand(p)
	return box


## sunk: so far into the skin (m; less than nothing: out of it), with its sides round it. What
## hardly looks that way is left out, unless a depth says where the shape ends, or it is to be
## "gone" altogether.
static func _paint_shape(faces: Array, shape: PackedVector2Array, seen: Array, depth: Array, finish: Array, sunk := 0.0) -> Array:
	var along: int = seen[0]
	var u: int = seen[2]
	var v: int = seen[3]
	var box := _box_of(shape)
	var edges := []  # [direction into the shape, how far along it the edge is]
	for i in shape.size():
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
	var end := box.end
	var least_look := -1.0 if finish[2] == "gone" and seen[1] == 0 else LOOKS if depth.is_empty() else LOOKS_AT_ALL
	for face in faces:
		_measured(face)
		var from: Vector3 = face[3].position
		var to: Vector3 = face[3].end
		if to[u] <= box.position.x or to[v] <= box.position.y or from[u] >= end.x or from[v] >= end.y or (not depth.is_empty() and (to[along] <= float(depth[0]) or from[along] >= float(depth[1]))):
			out.append(face)
			continue
		var look: float = face[4][along]
		if (absf(look) if seen[1] == 0 else look * float(seen[1])) < least_look:
			out.append(face)
			continue
		var inside := _cut(face, edges, out)
		if inside.is_empty():
			continue
		var own := finish
		if finish[2] == "" and Content.PANELS.has(face[2][2]):
			own = finish.duplicate()
			own[2] = face[2][2]  # (a handle painted on a door goes with the door)
		if sunk == 0.0:
			out.append([inside[0], inside[1], own])
		else:
			var by := Vector3.ZERO
			by[along] = -sunk * signf(look)
			_sink(out, inside, by, edges, own, sunk > 0.0)
	return out


## A piece of a skin moved into it (or out), and its sides, along those of its edges that are
## edges of what was painted.
static func _sink(out: Array, piece: Array, by: Vector3, edges: Array, finish: Array, inward: bool) -> void:
	var points: PackedVector3Array = piece[0]
	out.append([Transform3D(Basis.IDENTITY, by) * points, piece[1], finish])
	var beside: Array = ["dark", "plastic", finish[2]] if inward else [finish[0], finish[1], finish[2]]
	for i in points.size():
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		if a.distance_squared_to(b) < 1e-7:
			continue
		for edge: Array in edges:
			var way: Vector3 = edge[0]
			var near := 0.0002 * way.length()
			if absf(way.dot(a) - float(edge[1])) < near and absf(way.dot(b) - float(edge[1])) < near:
				var side := _facing(PackedVector3Array([a, b, b + by, a + by]), way if inward else -way)
				var flat := Shapes.outward(side).normalized()
				out.append([side, PackedVector3Array([flat, flat, flat, flat]), beside])
				break


## The piece of a face inside all the edges, as [points, normals] (nothing if there is none);
## the rest of it goes into `out` as it was.
static func _cut(face: Array, edges: Array, out: Array) -> Array:
	var points: PackedVector3Array = face[0]
	var normals: PackedVector3Array = face[1]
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
			return []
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
	for piece in rest:
		if _is_something(piece[0]):
			out.append(piece)
	return [points, normals] if _is_something(points) else []


static func _is_something(points: PackedVector3Array) -> bool:
	return points.size() > 2 and Shapes.outward(points).length_squared() > 1e-14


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
	var out := []
	for face in lamp:
		var half := _cut(face, [[inward, inward.x * middle]], [])
		if not half.is_empty():
			out.append(half + [["white", "light", "reverse_lamp"]])
	return out


# --- Wheels -----------------------------------------------------------------------------

## A wheel round its own middle: the tyre, and a rim that looks to +X, or both ways
## (`both`: a scooter's, seen from either side). Twice, but for the one from afar: as it is
## seen from close by, and with less of it from further off.
static func wheel(part: Dictionary, both: bool, far := false) -> Array:
	var size: Vector3 = Content.vec3(part.get("size", [0.2, 0.6, 0.6]))
	var wide := size.x * 0.5
	var tall := size.y * 0.5
	var out := []
	if part.get("open", false):
		if far:
			return _open_wheel(part, wide, tall, SEEN_BOTH, true)
		return _open_wheel(part, wide, tall, SEEN_CLOSE) + _open_wheel(part, wide, tall, SEEN_FURTHER)
	if far:
		# (Of the tread only the lower half: the rest is in the body.)
		_turned(out, [Vector2(0 if both else -wide, tall), Vector2(wide, tall)], TYRE_POINTS_FAR, ["rubber", "rubber", ""], 0 if both else TYRE_POINTS_FAR / 2)
		_turned(out, [Vector2(wide, tall), Vector2(wide, tall * 0.66)], TYRE_POINTS_FAR, ["rubber", "rubber", ""])
		_turned(out, [Vector2(wide, tall * 0.66), Vector2(wide, 0)], TYRE_POINTS_FAR, _rim_of(part))
	else:
		_wheel_close(out, part, wide, tall, both)
		_wheel_further(out, part, wide, tall, both)
	if both:
		var turn := Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
		for face in out.duplicate():
			out.append([turn * (face[0] as PackedVector3Array), turn * (face[1] as PackedVector3Array), face[2]])
	return out


static func _rim_of(part: Dictionary) -> Array:
	return ["silver", "metal", ""] if not part.has("color") else [String(part["color"]), String(part.get("material", "metal")), ""]


## A tyre with a tread, shoulders and a wall that bulges; in it a rim as deep as the tyre is
## wide, with the brake's disc behind its spokes.
static func _wheel_close(out: Array, part: Dictionary, wide: float, tall: float, both: bool) -> void:
	var rim := tall * float(part.get("rim", 0.68))
	var tint := _rim_of(part)
	var rubber := ["rubber", "rubber", "", SEEN_CLOSE]
	var metal := [tint[0], tint[1], "", SEEN_CLOSE]
	var inner := [String(part.get("inside", "gunmetal")), "metal", "", SEEN_CLOSE]
	var dark := ["dark", "dark", "", SEEN_CLOSE]
	var tyre := [Vector2(wide * 0.78, tall), Vector2(wide * 0.96, tall * 0.955), Vector2(wide, tall * 0.87), Vector2(wide * 0.9, rim)]
	if both:
		tyre.push_front(Vector2(0, tall))
	else:
		tyre = [Vector2(-wide, tall * 0.9), Vector2(-wide * 0.78, tall)] + tyre
		_turned(out, [Vector2(-wide, 0), Vector2(-wide, tall * 0.9)], 16, dark)
	_turned(out, tyre, TYRE_POINTS, rubber)
	if int(part.get("spokes", 5)) == 0:  # a pressed steel wheel: a dish with holes round it
		_turned(out, [Vector2(wide * 0.9, rim), Vector2(wide * 0.95, rim * 0.95), Vector2(wide * 0.42, rim * 0.86), Vector2(wide * 0.38, rim * 0.74), Vector2(wide * 0.68, rim * 0.5), Vector2(wide * 0.74, rim * 0.3), Vector2(wide * 0.62, rim * 0.27)], 24, metal)
		_turned(out, [Vector2(wide * 0.62, rim * 0.27), Vector2(wide * 0.78, rim * 0.2), Vector2(wide * 0.78, 0)], 12, inner)
		var holes: Array[PackedVector3Array] = []
		for k in 10:
			var turn := Basis(Vector3.RIGHT, TAU * k / 10)
			var hole := PackedVector3Array()
			for corner: Array in [[0.42, 0.73, 0.055], [0.42, 0.73, -0.055], [0.6, 0.585, -0.045], [0.6, 0.585, 0.045]]:
				hole.append(turn * Vector3(wide * float(corner[0]) + 0.004, rim * float(corner[1]), rim * float(corner[2])))
			holes.append(_facing(hole, Vector3.RIGHT))
		_append(out, holes, dark)
		return
	var deep := wide * (0.12 if both else 0.2)
	_turned(out, [Vector2(wide * 0.9, rim), Vector2(wide * 0.95, rim * 0.945)], TYRE_POINTS, metal)
	_turned(out, [Vector2(wide * 0.95, rim * 0.945), Vector2(deep, rim * 0.9)], TYRE_POINTS, inner)
	_turned(out, [Vector2(deep, rim * 0.9), Vector2(deep, 0)], TYRE_POINTS / 2, dark)
	_turned(out, [Vector2(wide * 0.36, rim * 0.68), Vector2(wide * 0.36, rim * 0.3)], 24, ["chrome", "metal", "", SEEN_CLOSE])
	_spokes(out, part, wide, rim, metal, inner)
	_turned(out, [Vector2(wide * 0.6, rim * 0.27), Vector2(wide * 0.84, rim * 0.22), Vector2(wide * 0.87, rim * 0.13)], 12, metal)
	_turned(out, [Vector2(wide * 0.87, rim * 0.13), Vector2(wide * 0.9, 0)], 12, ["dark", "plastic", "", SEEN_CLOSE])


static func _wheel_further(out: Array, part: Dictionary, wide: float, tall: float, both: bool) -> void:
	var rim := tall * float(part.get("rim", 0.68))
	var tint := _rim_of(part)
	var rubber := ["rubber", "rubber", "", SEEN_FURTHER]
	var metal := [tint[0], tint[1], "", SEEN_FURTHER]
	if not both:
		_turned(out, [Vector2(-wide, 0), Vector2(-wide, tall)], 8, ["dark", "dark", "", SEEN_FURTHER])
	_turned(out, [Vector2(0 if both else -wide, tall), Vector2(wide * 0.9, tall), Vector2(wide * 0.95, rim)], TYRE_POINTS_FURTHER, rubber)
	if int(part.get("spokes", 5)) == 0:
		_turned(out, [Vector2(wide * 0.95, rim), Vector2(wide * 0.45, rim * 0.8), Vector2(wide * 0.7, rim * 0.4)], 12, metal)
		_turned(out, [Vector2(wide * 0.7, rim * 0.4), Vector2(wide * 0.75, 0)], 6, metal)
		return
	_turned(out, [Vector2(wide * 0.95, rim), Vector2(wide * 0.7, rim * 0.9)], TYRE_POINTS_FURTHER, metal)
	_turned(out, [Vector2(wide * 0.5, rim * 0.92), Vector2(wide * 0.5, 0)], TYRE_POINTS_FURTHER / 2, ["dark", "dark", "", SEEN_FURTHER])
	_spokes(out, part, wide, rim, metal, [])


## inner: what their sides are made of (none: only their faces, from further off).
static func _spokes(out: Array, part: Dictionary, wide: float, rim: float, metal: Array, inner: Array) -> void:
	var count := int(part.get("spokes", 5))
	var fronts: Array[PackedVector3Array] = []
	var sides: Array[PackedVector3Array] = []
	for k in count:
		var turn := Basis(Vector3.RIGHT, TAU * k / count)
		for spoke: Array in STYLES[String(part.get("style", "star"))]:
			var front := PackedVector3Array()
			var back := PackedVector3Array()
			for corner: Array in [[0.12, 0, -1.0], [0.12, 0, 1.0], [0.95, 1, 1.0], [0.95, 1, -1.0]]:
				var end := int(corner[1])
				var off := rim * (float(spoke[end]) + float(corner[2]) * float(spoke[2 + end]))
				front.append(turn * Vector3(wide * (0.86 if end == 0 else 0.92), rim * float(corner[0]), off))
				back.append(turn * Vector3(wide * 0.42, rim * float(corner[0]), off))
			fronts.append(_facing(front, Vector3.RIGHT))
			if not inner.is_empty():
				var middle := (front[0] + front[1] + front[2] + front[3]) * 0.25
				for pair: Array in [[0, 3], [1, 2]]:
					var side := PackedVector3Array([front[pair[0]], front[pair[1]], back[pair[1]], back[pair[0]]])
					sides.append(_facing(side, ((front[pair[0]] + front[pair[1]]) * 0.5 - middle) * Vector3(0, 1, 1)))
	_append(out, fronts, metal)
	if not inner.is_empty():
		_append(out, sides, inner)


## A motorbike's or a bicycle's wheel: a round tyre on a thin rim, and what is between the
## spokes is air. Seen alike from both sides. "disc": the brake's, as a share of the wheel.
static func _open_wheel(part: Dictionary, wide: float, tall: float, seen: int, far := false) -> Array:
	var out := []
	var spokes := int(part.get("spokes", 5))
	var tint := _rim_of(part)
	var rubber := ["rubber", "rubber", "", seen]
	var metal := [tint[0], tint[1], "", seen]
	var count := OPEN_POINTS if seen == SEEN_CLOSE else OPEN_POINTS_FURTHER
	var deep := minf(wide * 2.0, tall * 0.3) if wide > 0.04 else wide * 1.6
	if far:
		_turned(out, [Vector2(-wide, tall - deep), Vector2(-wide * 0.7, tall), Vector2(wide * 0.7, tall), Vector2(wide, tall - deep), Vector2(-wide, tall - deep)], 12, rubber)
		return out
	_turned(out, [Vector2(-wide, tall - deep * 0.6), Vector2(-wide * 0.6, tall - deep * 0.1), Vector2(0, tall), Vector2(wide * 0.6, tall - deep * 0.1), Vector2(wide, tall - deep * 0.6)], count, rubber)
	_turned(out, [Vector2(wide, tall - deep * 0.6), Vector2(wide * 0.8, tall - deep * 1.15), Vector2(-wide * 0.8, tall - deep * 1.15), Vector2(-wide, tall - deep * 0.6)], count, metal)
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
			faces.append(_facing(side, (side[0] + side[2]) * 0.5 - hub))
	_append(out, faces, metal)
	_turned(out, [Vector2(-wide * 1.1, 0), Vector2(-wide * 1.1, tall * 0.12), Vector2(wide * 1.1, tall * 0.12), Vector2(wide * 1.1, 0)], 8, metal)
	if part.has("disc") and seen == SEEN_CLOSE:
		var disc := tall * float(part["disc"])
		_turned(out, [Vector2(-wide * 0.95, disc * 0.62), Vector2(-wide * 0.95, disc), Vector2(-wide * 0.9, disc), Vector2(-wide * 0.9, disc * 0.62)], 28, ["silver", "metal", "", seen])
		_turned(out, [Vector2(wide * 0.9, disc * 0.62), Vector2(wide * 0.9, disc), Vector2(wide * 0.95, disc), Vector2(wide * 0.95, disc * 0.62)], 28, ["silver", "metal", "", seen])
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


static func _append(out: Array, faces: Array[PackedVector3Array], finish: Array) -> void:
	var normals := Shapes.crease(faces, CREASE)
	for f in faces.size():
		out.append([faces[f], normals[f], finish])
