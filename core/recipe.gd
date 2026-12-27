extends RefCounted
## What a model's parts come to: its meshes, wheels, lamps, panels and seats, as Model.setup()
## (core/model.gd) takes them, in `out`. A vehicle takes tens of milliseconds, longer than a
## picture has: so it is worked out in small pieces, a few at a time where there is time for
## it (core/made_ready.gd) and the rest at once when somebody needs it. See advance(). In a game
## that was exported most of it was worked out then (core/kept_shapes.gd), and is only read.
##
## A model with `carpaint` in it is one skin: every finish in it comes from one material
## (core/car_paint.gd), and from afar one simpler mesh stands in for all of it.

const ModelFaces := preload("res://core/model_faces.gd")
const CarPaint := preload("res://core/car_paint.gd")

## The dark lining of a cabin, seen through its windows, lies this far in (m).
const LINING := 0.035
## How far the wheels stand out of the body in the stand-in for afar (m).
const WHEELS_OUT := 0.01
## Faces that go into a mesh in one piece of the work.
const AT_ONCE := 150
## Which of its faces a mesh is drawn with goes by how large it is in the picture: those only
## for close by (core/model_faces.gd, SEEN) give way to those only for further off where so much
## (m) is less than the few pixels of the viewport's `mesh_lod_threshold`. About 7 m off on a
## phone, 20 on a large screen.
const FINEST := 0.026
## While marks are painted on a skin from one side its faces lie in so many heaps, one behind
## the other along it, and those too long for one in a heap of their own: a mark looks only
## through those it reaches.
const HEAPS := 7
## A number plate lower than this (m) has small letters: a motorbike's.
const SMALL_PLATE := 0.075
## How far a cover (a lit signal, a broken window) stands off the faces it covers (m).
const COVER_OFF := 0.012
## What a skin is finished with: the color is in its points.
const SKIN := ["white", "carpaint"]

var out := {"drawn": [], "wheels": [], "roles": {}, "bounds": AABB(), "panels": {}, "seats": []}

var _model: Dictionary
var _parts: Array
var _side := 1.0  # -1: the driver sits on the right
var _skin: Material  # what the whole of it is finished with, null if each part has its own
var _todo: Array[Callable] = []
var _faces: Array = []  # of the part being worked on
var _aside: Array = []  # those of them that look another way than the marks being painted
var _heaps: Array[Array] = []  # and those that look that way (none: they are in _faces)
var _heaps_from := 0.0
var _heap_long := 1.0
var _bare := {}  # part -> its faces before anything is painted on it, where they are wanted again
var _further := {}  # part -> what stands in for it from further off
var _boxes := {}  # part -> the box round it, of those whose faces say it
var _near := {}  # material -> faces
var _names := {}  # material -> [color name, kind], of those in use
var _lamps := []  # the faces of the tail lamps
var _glass := []
var _roles := {}  # [role, side] -> faces
var _wheel_kinds := {}
var _far := []
var _detail := 0.0


## kept: what it came to before (to_keep()), if that is known.
func _init(model: Dictionary, side := 1.0, kept := PackedByteArray()) -> void:
	_model = model
	_side = side
	_parts = model.get("parts", [])
	if Content.bodywork(model) != "":
		_skin = _material_of(SKIN)
	out["seats"] = model.get("seats", [])
	if not kept.is_empty():
		_todo.append(_read.bind(kept))
		return
	for i in _parts.size():
		var other: Dictionary = ModelFaces.further(_parts[i]) if _skin else {}
		_todo.append(_begin.bind(i, false, _sort))
		if not other.is_empty():
			_further[i] = other
			_todo.append(_begin.bind(i, false, _sort_further, false, other))
	_todo.append_array([_line, _measure, _draw_near, _draw_far, _finish])


## Works until it is done (true) or, given one, until this time (Time.get_ticks_usec()).
func advance(until := 0) -> bool:
	while not _todo.is_empty():
		(_todo.pop_front() as Callable).call()
		if until > 0 and Time.get_ticks_usec() >= until:
			break
	return _todo.is_empty()


func _next(steps: Array[Callable]) -> void:
	steps.append_array(_todo)
	_todo = steps


## A part, a mark at a time, and then what is to be done with its faces. other: in its place.
func _begin(index: int, far: bool, then: Callable, lining := false, other := {}) -> void:
	var part: Dictionary = _parts[index] if other.is_empty() else other
	if part.get("type", "box") == "wheel":
		then.call(index)
		return
	var steps: Array[Callable] = []
	if not other.is_empty() and _bare.has(index):
		_faces = _bare[index]
	elif part.get("type", "box") == "loft":
		var points := ModelFaces.loft_points(part, far)
		steps.append(_skin_over.bind(index, part, points, far))
	else:
		_faces = ModelFaces.bare(part, far)
	var from := ""
	for mark: Dictionary in ModelFaces.marks_of(part, far, lining):
		var side := String(mark.get("from", "side")) if mark.has("shape") else ""
		if side != from:
			steps.append(_turn_to.bind(side))
			from = side
		steps.append(_mark.bind(mark, far))
	if from != "":
		steps.append(_turn_to.bind(""))
	steps.append(then.bind(index))
	_next(steps)


func _skin_over(index: int, part: Dictionary, points: Array[PackedVector3Array], far: bool) -> void:
	_faces = ModelFaces.loft(part, points, far)
	if not far and _further.has(index) and not _further[index].has("fewer"):
		_bare[index] = _faces


## The next marks are from this side: the faces that look another way wait ("": all are back).
func _turn_to(side: String) -> void:
	for heap in _heaps:
		_faces += heap
	_heaps = []
	_faces += _aside
	_aside = []
	if side == "":
		return
	var split := ModelFaces.looking(_faces, side)
	_faces = []
	_aside = split[1]
	var along: int = ModelFaces.SEEN_FROM[side][2]
	var least := INF
	var most := -INF
	for face: Array in split[0]:
		var box: AABB = face[3]
		least = minf(least, box.position[along])
		most = maxf(most, box.end[along])
	_heaps_from = least
	_heap_long = maxf((most - least) / HEAPS, 0.01)
	for i in HEAPS + 1:
		_heaps.append([])
	for face: Array in split[0]:
		var box: AABB = face[3]
		var first := _heap_at(box.position[along])
		_heaps[first if first == _heap_at(box.end[along]) else HEAPS].append(face)


func _heap_at(place: float) -> int:
	return clampi(int((place - _heaps_from) / _heap_long), 0, HEAPS - 1)


func _mark(mark: Dictionary, far: bool) -> void:
	if _heaps.is_empty():
		_faces = ModelFaces.paint(_faces, mark, far)
		return
	var span := ModelFaces.span_of(mark)
	var first := _heap_at(span.x)
	var last := _heap_at(span.y)
	var mirrored: bool = mark.get("mirror", false)
	for i in _heaps.size():
		if _heaps[i].is_empty():
			continue
		if i == HEAPS or (i >= first and i <= last) or (mirrored and i >= _heap_at(-span.y) and i <= _heap_at(-span.x)):
			_heaps[i] = ModelFaces.paint(_heaps[i], mark, far)


func _sort(index: int) -> void:
	var part: Dictionary = _parts[index]
	var type := String(part.get("type", "box"))
	if type == "wheel":
		_add_wheels(part)
		return
	if _further.has(index):
		part = part.duplicate()
		part["seen"] = "close"
	var faces := ModelFaces.place(_on_its_side(part), _faces)
	if type in ["loft", "rounded"]:
		_boxes[index] = ModelFaces.box_round(faces)
	for face in faces:
		var role: String = face[2][2]
		if role != "" and not Content.PANELS.has(role):
			var place := [role, -1 if _middle(face[0]).x < 0.0 else 1]
			if not _roles.has(place):
				_roles[place] = []
			_roles[place].append(face)
		if role == "tail_lamp":
			_lamps.append(face)
		elif _skin and face[2][1] == "glass":
			_glass.append(face)
		else:
			_sort_face(face)


## (Its windows and its brake lamps are meshes of their own, the same from close by.)
func _sort_further(index: int) -> void:
	for face in ModelFaces.place(_on_its_side(_further[index]), _faces):
		if face[2][2] != "tail_lamp" and face[2][1] != "glass":
			_sort_face(face)


## What is the driver's goes to the side the driver sits on.
func _on_its_side(part: Dictionary) -> Dictionary:
	if not part.get("driver", false) or _side > 0.0:
		return part
	var out := part.duplicate()
	out["offset"] = [-float(part["offset"][0]), part["offset"][1], part["offset"][2]]
	return out


## The inside of a part with windows in it, as its simpler stand-in has it: what is not
## window, dark (or in the part's "lining", and lit at night), a little further in and turned
## to look inward.
func _line() -> void:
	if _glass.is_empty():
		return
	var steps: Array[Callable] = []
	for i in _parts.size():
		if _parts[i].get("marks", []).any(func(mark: Dictionary) -> bool: return mark.get("color", "") == "glass"):
			steps.append(_begin.bind(i, true, _add_lining, true))
	_next(steps)


func _add_lining(index: int) -> void:
	var looks := [_parts[index]["lining"], "cabin", ""] if _parts[index].has("lining") else ["dark", "cloth", ""]
	for face in ModelFaces.place(_parts[index], _faces, 0.01):
		if face[2][1] == "glass" or face[2][1] == "light":
			continue
		var points := PackedVector3Array()
		var normals := PackedVector3Array()
		for i in range(face[0].size() - 1, -1, -1):
			points.append(face[0][i] - face[1][i] * LINING)
			normals.append(-face[1][i])
		_sort_face([points, normals, looks])


func _measure() -> void:
	var bounds := _bounds()
	out["bounds"] = bounds
	_detail = _seen_from_close_by(bounds)


## Up to how far off it is drawn as it is (m).
func _seen_from_close_by(bounds: AABB) -> float:
	return Content.vehicle_detail() if _skin else clampf(bounds.size.length() * Content.ITEM_VISIBLE_SIZES, 40.0, Content.MODEL_VISIBLE_UP_TO)


func _draw_near() -> void:
	var steps: Array[Callable] = []
	for material_used: Material in _near:
		_near[material_used] = in_order(_near[material_used])
		steps.append(_draw.bind(_near[material_used], material_used, _skin != null, _detail, "skin" if _skin else ""))
		if _skin:
			steps.append(_name_panels.bind(_near[material_used]))
	if not _glass.is_empty():
		steps.append(_draw.bind(_glass, Materials.car_glass(), false, _detail, "glass"))
	if not _lamps.is_empty():
		var lamp: Array = _lamps[0][2]
		steps.append(_draw.bind(_lamps, _material_of([lamp[0], lamp[1]]), false, Content.BRAKES_SEEN_UP_TO, "brakes"))
	_next(steps)


func _draw(faces: Array, material_used: Material, finished: bool, to: float, what: String) -> void:
	_draw_in_pieces(faces, {"material": material_used, "from": 0.0, "to": to, "what": what}, finished)


## `drawn` is what goes into out["drawn"], but for its mesh.
func _draw_in_pieces(faces: Array, drawn: Dictionary, finished: bool) -> void:
	var points := _no_points()
	var steps: Array[Callable] = []
	for from in range(0, faces.size(), AT_ONCE):
		steps.append(_gather.bind(points, faces.slice(from, from + AT_ONCE), finished))
	steps.append(func() -> void:
		drawn["mesh"] = _joined(points, finished, _counts(faces))
		out["drawn"].append(drawn))
	if finished:
		steps.append(func() -> void: drawn["bodywork"] = _bodywork(drawn["mesh"]))
	_next(steps)


## Which points of a mesh are bodywork in the color the model is drawn in: what another
## paint changes (Content.build_model()). [from, until, from, until...]: they are next to each
## other (in_order()).
func _bodywork(mesh: ArrayMesh) -> PackedInt32Array:
	var found := PackedInt32Array()
	var inside := false
	var arrays := points_of(mesh)
	var tints: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var finishes: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var finish := CarPaint.uv("carpaint", "")
	var was: Color = Content.color(Content.bodywork(_model))
	for i in tints.size():
		if inside != (finishes[i].x == finish.x and absf(tints[i].r - was.r) + absf(tints[i].g - was.g) + absf(tints[i].b - was.b) < 0.02):
			inside = not inside
			found.append(i)
	if inside:
		found.append(tints.size())
	return found


func _name_panels(faces: Array) -> void:
	out["panels"] = _panels(faces)


func _draw_far() -> void:
	if not _skin:
		return
	var steps: Array[Callable] = []
	for i in _parts.size():
		steps.append(_begin.bind(i, true, _add_far))
	steps.append(_draw_stand_in)
	_next(steps)


func _add_far(index: int) -> void:
	var part: Dictionary = _parts[index]
	if part.get("type", "box") != "wheel":
		for face in ModelFaces.place(part, _faces, out["bounds"].size.z):
			if part.has("lining") and face[2][1] == "glass":
				face = [face[0], face[1], [face[2][0], "lit_glass", ""]]
			_far.append(face)
		return
	for center in _wheel_centers(part):
		# (A body seen from afar has no arches cut in it: the wheels are just outside it.)
		var out_by := maxf(0.0, _half_wide() + WHEELS_OUT - absf(center.x) - float(part["size"][0]) * 0.5) if absf(center.x) > 0.01 else 0.0
		var turn := Transform3D(Basis(Vector3.UP, PI if center.x < 0.0 else 0.0), center + Vector3(signf(center.x) * out_by, 0, 0))
		for face in ModelFaces.wheel(part, absf(center.x) < 0.01, true):
			_far.append([turn * (face[0] as PackedVector3Array), Transform3D(turn.basis, Vector3.ZERO) * (face[1] as PackedVector3Array), face[2]])


func _draw_stand_in() -> void:
	_draw_in_pieces(in_order(_far), {"material": _skin, "from": _detail, "to": Content.MODEL_VISIBLE_UP_TO, "what": ""}, true)


func _finish() -> void:
	var steps: Array[Callable] = []
	for place: Array in _roles:
		steps.append(_cover.bind(place))
	for kind: Dictionary in _wheel_kinds.values():
		steps.append(_draw_wheels.bind(kind))
	_next(steps)


func _cover(place: Array) -> void:
	out["roles"][place] = _mesh(_roles[place], false, COVER_OFF)
	if place[0] == "tail_lamp":  # (over a signal lit there too)
		out["roles"][["reverse_lamp", place[1]]] = _mesh(ModelFaces.inner_half(_roles[place]), false, COVER_OFF * 1.4)


func _draw_wheels(kind: Dictionary) -> void:
	var radius: float = Content.vec3(kind["part"].get("size")).y * 0.5
	var box := AABB(kind["centers"][0], Vector3.ZERO)
	for center in kind["centers"]:
		box = box.expand(center)
	out["wheels"].append({"mesh": _mesh(ModelFaces.wheel(kind["part"], kind["both"]), true), "material": _material_of(SKIN), "centers": kind["centers"],
			"radius": radius, "box": box.grow(radius * 1.5), "to": _detail})


## Which triangles of a mesh made of these faces are which panel: [role, side] -> their
## numbers. (side: 0 for one that goes right across, else -1 left, 1 right.)
static func _panels(faces: Array) -> Dictionary:
	var found := {}
	var triangle := 0
	for face in faces:
		var role: String = face[2][2]
		var count: int = face[0].size() - 2
		if Content.PANELS.has(role):
			var panel := [role, 0 if not Content.PANELS[role] else (-1 if _middle(face[0]).x < 0.0 else 1)]
			if not found.has(panel):
				found[panel] = PackedInt32Array()
			for k in count:
				found[panel].append(triangle + k)
		triangle += count
	return found


## Wheels alike are drawn together, whatever parts they come from.
func _add_wheels(part: Dictionary) -> void:
	var centers := _wheel_centers(part)
	var both := absf(centers[0].x) < 0.01
	var kind := ["size", "spokes", "color", "material", "open", "style", "rim", "inside", "disc"].map(func(what: String) -> Variant: return part.get(what)) + [both]
	if not _wheel_kinds.has(kind):
		_wheel_kinds[kind] = {"part": part, "both": both, "centers": []}
	_wheel_kinds[kind]["centers"].append_array(centers)


## Half the width of a vehicle's body, its mirrors aside.
func _half_wide() -> float:
	var most := 0.0
	for part: Dictionary in _parts:
		if not part.has("offset"):
			for section: Array in part.get("sections", []):
				most = maxf(most, section[1])
	return most


static func _wheel_centers(part: Dictionary) -> Array[Vector3]:
	var center: Vector3 = Content.vec3(part.get("offset", [0, 0, 0]))
	if not part.get("mirror", false):
		return [center]
	return [Vector3(-absf(center.x), center.y, center.z), Vector3(absf(center.x), center.y, center.z)]


func _sort_face(face: Array) -> void:
	var used: Material = _skin if _skin else _material_of([face[2][0], face[2][1]])
	if not _near.has(used):
		_near[used] = []
	_near[used].append(face)


static func _middle(points: PackedVector3Array) -> Vector3:
	var sum := Vector3.ZERO
	for p in points:
		sum += p
	return sum / points.size()


## One mesh of faces. finished: with each point's color and finish in it (for the skin's
## material). off: moved this far the way it looks, all of it together.
static func _mesh(faces: Array, finished: bool, off := 0.0) -> ArrayMesh:
	faces = in_order(faces)
	var out_by := Vector3.ZERO
	if off > 0.0:
		for face in faces:
			for normal: Vector3 in face[1]:
				out_by += normal
		out_by = out_by.normalized() * off
	var points := _no_points()
	_gather(points, faces, finished, out_by)
	return _joined(points, finished, _counts(faces))


## First the faces that are always there, then those for close by, then those for further off; of
## each the bodywork first.
static func in_order(faces: Array) -> Array:
	var out: Array[Array] = [[], [], [], [], [], []]
	for face in faces:
		var seen: int = ModelFaces.SEEN_BOTH if face[2].size() < 4 else face[2][3]
		out[seen * 2 + (0 if face[2][1] == "carpaint" else 1)].append(face)
	return out[0] + out[1] + out[2] + out[3] + out[4] + out[5]


## How many corners of triangles there are of each (see in_order).
static func _counts(faces: Array) -> PackedInt32Array:
	var out := PackedInt32Array([0, 0, 0])
	for face in faces:
		out[ModelFaces.SEEN_BOTH if face[2].size() < 4 else face[2][3]] += (face[0].size() - 2) * 3
	return out


## [points, normals, colors, finishes], to be filled by _gather and made a mesh by _joined.
static func _no_points() -> Array:
	return [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedVector2Array()]


static func _gather(into: Array, faces: Array, finished: bool, out_by := Vector3.ZERO) -> void:
	var points: PackedVector3Array = into[0]
	var normals: PackedVector3Array = into[1]
	var tints: PackedColorArray = into[2]
	var finishes: PackedVector2Array = into[3]
	var last := []  # (faces next to each other mostly have the same finish)
	var tint := Color.WHITE
	var finish := Vector2.ZERO
	var span := Vector2.ZERO
	for face in faces:
		if finished and not is_same(last, face[2]):
			last = face[2]
			tint = Content.color(last[0])
			finish = CarPaint.uv(last[1], last[0])
			span = last[4] if last.size() > 4 else Vector2.ZERO
		var p: PackedVector3Array = face[0]
		var n: PackedVector3Array = face[1]
		if out_by != Vector3.ZERO:
			p = Transform3D(Basis.IDENTITY, out_by) * p
		for k in range(1, p.size() - 1):
			points.append_array(PackedVector3Array([p[0], p[k], p[k + 1]]))
			normals.append_array(PackedVector3Array([n[0], n[k], n[k + 1]]))
			if not finished:
				continue
			tints.append_array(PackedColorArray([tint, tint, tint]))
			if span == Vector2.ZERO:
				finishes.append_array(PackedVector2Array([finish, finish, finish]))
			else:
				for i: int in [0, k, k + 1]:
					finishes.append(Vector2(finish.x, inverse_lerp(span.x, span.y, p[i].y) + (2.0 if span.y - span.x < SMALL_PLATE else 0.0)))


static func _joined(points: Array, finished: bool, counts: PackedInt32Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points[0]
	arrays[Mesh.ARRAY_NORMAL] = points[1]
	if finished:
		arrays[Mesh.ARRAY_COLOR] = points[2]
		arrays[Mesh.ARRAY_TEX_UV] = points[3]
	var tool := SurfaceTool.new()
	tool.create_from_arrays(arrays)
	tool.index()
	var made := tool.commit_to_arrays()
	if not finished or counts[ModelFaces.SEEN_CLOSE] + counts[ModelFaces.SEEN_FURTHER] == 0:
		return made_of(made)
	var all: PackedInt32Array = made[Mesh.ARRAY_INDEX]
	var both := counts[ModelFaces.SEEN_BOTH]
	var close := both + counts[ModelFaces.SEEN_CLOSE]
	made[Mesh.ARRAY_INDEX] = all.slice(0, close)
	return made_of(made, all.slice(0, both) + all.slice(close))


## A mesh of these points that also remembers them (`points_of`). further: the triangles it has
## from further off, if not the same (`further_of`).
static func made_of(arrays: Array, further := PackedInt32Array()) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {} if further.is_empty() else {FINEST: further})
	mesh.set_meta(&"points", arrays)
	mesh.set_meta(&"further", further)
	return mesh


static func further_of(mesh: Mesh) -> PackedInt32Array:
	return mesh.get_meta(&"further", PackedInt32Array())


## The points of a mesh, to make another of. (To ask the graphics card for them is to wait
## until it has done all it was given, which in a browser takes longer than a picture has.)
static func points_of(mesh: Mesh) -> Array:
	return mesh.get_meta(&"points") if mesh.has_meta(&"points") else mesh.surface_get_arrays(0)


## The model's own "box" if it gives one, else the box round its parts.
func _bounds() -> AABB:
	if _model.has("box"):
		var from: Vector3 = Content.vec3(_model["box"][0])
		return AABB(from, Content.vec3(_model["box"][1]) - from)
	var all := AABB()
	for i in _parts.size():
		var part: Dictionary = _parts[i]
		var type := String(part.get("type", "box"))
		var at := ModelFaces.placement(part)
		var box: AABB
		if _boxes.has(i):
			box = _boxes[i]
		else:
			var size: Vector3 = Content.vec3(part.get("size", [1, 1, 1]))
			if type != "wheel":
				at = at * Transform3D(Basis.from_scale(ModelFaces.unit_scale(type, size)), Vector3.ZERO)
			box = at * (AABB(-size * 0.5, size) if type == "wheel" else Content.unit_mesh(type).get_aabb())
			if part.get("mirror", false):
				box = box.merge(AABB(Vector3(-box.end.x, box.position.y, box.position.z), box.size))
		all = box if i == 0 else all.merge(box)
	return all


# --- Worked out before ------------------------------------------------------------------------

## How finely the points and the normals of a kept shape are written: a power of two, so that
## many of their bits are nothing, which takes little room. (Points no coarser than this: where one
## lies on the edge of another face, the ground shows through between them.)
const KEPT_POINT := 1.0 / 32768.0
const KEPT_NORMAL := 1.0 / 256.0
## The numbers of a kept shape's points stand in rows of so many, as a picture (_as_picture()).
const KEPT_ROW := 96
## In place of a distance that goes by the quality of the picture (_seen_from_close_by()).
const CLOSE_BY := -1.0


## What this came to, once it is done, for another to be made of (see _init()).
func to_keep() -> PackedByteArray:
	var drawn: Array = out["drawn"].map(func(one: Dictionary) -> Array:
		return [_kept(one["mesh"]), _names.get(one["material"], []), _kept_distance(one["from"]), _kept_distance(one["to"]), one["what"], one.get("bodywork", PackedInt32Array())])
	var wheels: Array = out["wheels"].map(func(kind: Dictionary) -> Array: return [_kept(kind["mesh"]), kind["centers"], kind["radius"], kind["box"]])
	return var_to_bytes([out["bounds"], out["panels"], drawn, wheels, out["roles"].keys(), out["roles"].values().map(_kept)])


static func _kept(mesh: Mesh) -> Array:
	var arrays: Array = points_of(mesh).duplicate(true)
	var numbers: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	arrays[Mesh.ARRAY_INDEX] = null
	for one: Array in [[Mesh.ARRAY_VERTEX, KEPT_POINT], [Mesh.ARRAY_NORMAL, KEPT_NORMAL]]:
		var points: PackedVector3Array = arrays[one[0]]
		for i in points.size():
			points[i] = points[i].snappedf(one[1])
		arrays[one[0]] = points
	return [arrays, _as_picture(numbers + further_of(mesh)), numbers.size(), further_of(mesh).size()]


## Numbers that are mostly near the one before them, as a PNG: that keeps how one differs from the
## next, which takes little room, and is read as fast as a picture. (_from_picture(): the other way.)
static func _as_picture(numbers: PackedInt32Array) -> PackedByteArray:
	var rows := ceili(float(numbers.size()) / KEPT_ROW)
	numbers.resize(rows * KEPT_ROW)
	return Image.create_from_data(KEPT_ROW, rows, false, Image.FORMAT_RGBA8, numbers.to_byte_array()).save_png_to_buffer()


static func _from_picture(kept: PackedByteArray) -> PackedInt32Array:
	var picture := Image.new()
	picture.load_png_from_buffer(kept)
	return picture.get_data().to_int32_array()


func _kept_distance(metres: float) -> float:
	return CLOSE_BY if metres == _detail else metres


func _read(kept: PackedByteArray) -> void:
	var its: Array = bytes_to_var(kept)
	out["bounds"] = its[0]
	out["panels"] = its[1]
	_detail = _seen_from_close_by(its[0])
	var steps: Array[Callable] = []
	for one: Array in its[2]:
		steps.append(_read_drawn.bind(one))
	for kind: Array in its[3]:
		steps.append(_read_wheels.bind(kind))
	for i in its[4].size():
		steps.append(func() -> void: out["roles"][its[4][i]] = _remade(its[5][i]))
	_next(steps)


func _read_drawn(one: Array) -> void:
	var drawn := {"mesh": _remade(one[0]), "material": Materials.car_glass() if one[1].is_empty() else _material_of(one[1]), "from": _read_distance(one[2]), "to": _read_distance(one[3]), "what": one[4]}
	if not one[5].is_empty():
		drawn["bodywork"] = one[5]
	out["drawn"].append(drawn)


func _read_wheels(kind: Array) -> void:
	out["wheels"].append({"mesh": _remade(kind[0]), "material": _material_of(SKIN), "centers": kind[1], "radius": kind[2], "box": kind[3], "to": _detail})


func _read_distance(metres: float) -> float:
	return _detail if metres == CLOSE_BY else metres


static func _remade(kept: Array) -> ArrayMesh:
	var numbers := _from_picture(kept[1])
	var arrays: Array = kept[0]
	arrays[Mesh.ARRAY_INDEX] = numbers.slice(0, kept[2])
	return made_of(arrays, numbers.slice(kept[2], kept[2] + kept[3]))


func _material_of(names: Array) -> Material:
	var its: Material = Content.material(names[0], names[1])
	_names[its] = names
	return its
