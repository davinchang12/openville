extends RefCounted
## The bones and the skin of a kind of animal, out of its "body" in content/**/animals: one
## mesh with one surface bent by a skeleton, so an animal is one draw, as a person is
## (core/body_mesh.gd). It is made of parts, each a tube over rings along a line; a ring goes
## with the bone it lies at, and between two of them where it is about a joint.
##
## A point carries what core/animal.gdshader paints it by: where it is on an animal standing
## still (UV and UV2.x), and in its color which of the coat's colors it has (red and green,
## numbers in COLORS, 128 more where the belly is pale and the back dark), how far from the
## first to the second (blue), and how far up it faced (alpha).
##
## It is built a part at a time (`make_next`), because a whole one in a frame would be felt:
## all of them ahead of need, by core/made_ready.gd.
## tools/draw_animals.py does the same sums, to look at an animal without the game.
##
## Measures are meters on a grown one that faces -Z, feet on y = 0.

const COLORS := ["coat", "back", "belly", "leg", "ear", "tip", "nose", "hoof", "horn", "mane", "udder", "wing", "tail", "tailtip", "beak", "beaktip", "crest", "pouch"]
const PAIRS := ["front", "hind", "ear", "wing", "folded"]
const SPLIT := 2  # rings drawn for each written
## How long an edge may go missing before the coarser triangles do, for each meter of animal.
const COARSER := [0.010, 0.032]

static var _made: Dictionary = {}
## A kind -> do its sexes differ (horns, an udder)?
static var _differ: Dictionary = {}
## Those there is no skin of yet, the next to be made first, and how much time is left for it
## (µs; below nothing: used up ahead).
static var _waiting: Array[RefCounted] = []
static var _left := 0.0

var names: Array[StringName] = []
var parents := PackedInt32Array()
## Where each bone turns, standing.
var at := PackedVector3Array()
## Each {"front": bool, "side": -1.0 or 1.0, "on": bone it hangs from, "bones": [3], "points": [4]}.
var legs: Array[Dictionary] = []
## Each {"side", "bones": [2], "folded": bone}.
var wings: Array[Dictionary] = []
var tail := PackedInt32Array()
var spine := PackedInt32Array()
var ears := PackedInt32Array()
var chest := 0
var mouth := Vector3.ZERO
## Half as wide as the trunk is, how long and how tall the whole is (m).
var girth := 0.1
var length := 1.0
var height := 1.0

var mesh: ArrayMesh
var skin: Skin

var _parts: Array[Dictionary] = []
var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _uv := PackedVector2Array()
var _uv2 := PackedVector2Array()
var _colors := PackedColorArray()
var _bones := PackedInt32Array()
var _weights := PackedFloat32Array()
var _faces: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]


## The skin of a kind, its bones known at once and its mesh when its turn has come.
static func of(id: String, body: Dictionary, male: bool) -> RefCounted:
	if not _differ.has(id):
		_differ[id] = body["parts"].any(func(part: Dictionary) -> bool: return part.has("only"))
	var key := id + ("m" if male and _differ[id] else "")
	if not _made.has(key):
		var made: RefCounted = new()
		made._lay_bones(body["joints"])
		made._list_parts(body, male)
		_made[key] = made
		_waiting.append(made)
	return _made[key]


## A picture's share of the work, `time` µs. A part that took longer is made good by the
## pictures after it. True when there is nothing left to make.
static func make_next(time: float) -> bool:
	_left = minf(_left + time, time)
	while _left > 0.0 and not _waiting.is_empty():
		var from := Time.get_ticks_usec()
		var one: RefCounted = _waiting[0]
		one._part_more()
		if one.mesh:
			_waiting.pop_front()
		_left -= Time.get_ticks_usec() - from
	return _waiting.is_empty()


## Someone is about to be seen in it: before all others.
func hurry() -> void:
	if mesh == null and _waiting[0] != self:
		_waiting.erase(self)
		_waiting.push_front(self)


## All of it now.
func finish() -> void:
	while mesh == null:
		_part_more()
	_waiting.erase(self)


func bone(called: StringName) -> int:
	return names.find(called)


func _part_more() -> void:
	if _parts.is_empty():
		_close()
	else:
		var part: Dictionary = _parts.pop_front()
		_tube(part["what"], part["side"])


# --- Bones -----------------------------------------------------------------------------------

static func _point(p: Array) -> Vector3:
	return Vector3(0.0, p[0], p[1]) if p.size() == 2 else Vector3(p[0], p[1], p[2])


func _add(called: String, parent: int, where: Vector3) -> int:
	names.append(StringName(called))
	parents.append(parent)
	at.append(where)
	return names.size() - 1


func _lay_bones(joints: Dictionary) -> void:
	_add("body", -1, _point(joints["body"]))
	var last := 0
	for p: Array in joints.get("spine", []):
		last = _add("spine_%d" % (spine.size() + 1), last, _point(p))
		spine.append(last)
	if joints.has("chest"):
		last = _add("chest", 0, _point(joints["chest"]))
	chest = last
	for part: String in ["neck", "throat", "head"]:
		if joints.has(part):
			last = _add(part, last, _point(joints[part]))
	var behind := 0
	for p: Array in joints.get("tail", []):
		behind = _add("tail_%d" % (tail.size() + 1), behind, _point(p))
		tail.append(behind)
	for side: float in [-1.0, 1.0]:
		var letter := "_l" if side < 0.0 else "_r"
		var over := Vector3(side, 1.0, 1.0)
		if joints.has("ear"):
			ears.append(_add("ear" + letter, bone(&"head"), _point(joints["ear"]) * over))
		for kind: String in ["front", "hind"]:
			if not joints.has(kind):
				continue
			var on := chest if kind == "front" else 0
			var points: Array[Vector3] = []
			for p: Array in joints[kind]:
				points.append(_point(p) * over)
			var hung: Array[int] = []
			var from := on
			for k in 3:
				from = _add("%s_%d%s" % [kind, k + 1, letter], from, points[k])
				hung.append(from)
			legs.append({"kind": kind, "front": kind == "front", "side": side, "on": on, "bones": hung, "points": points})
		if joints.has("wing"):
			var shoulder := _point(joints["wing"][0]) * over
			var upper := _add("wing_1" + letter, 0, shoulder)
			var outer := _add("wing_2" + letter, upper, _point(joints["wing"][1]) * over)
			wings.append({"side": side, "bones": [upper, outer], "folded": _add("folded" + letter, 0, shoulder)})
	mouth = _point(joints["mouth"])


## The bones a part "on" something lies along.
func _chain(on: String, side: float) -> PackedInt32Array:
	var letter := "_l" if side < 0.0 else "_r"
	var chain := PackedInt32Array()
	match on:
		"trunk":
			chain.append(0)
			chain.append_array(spine)
			for part: StringName in [&"chest", &"neck", &"throat", &"head"]:
				if bone(part) >= 0:
					chain.append(bone(part))
		"tail":
			chain.append(0)
			chain.append_array(tail)
		"head":
			chain.append(bone(&"head"))
		"ear", "folded":
			chain.append(bone(StringName(on + letter)))
		"wing":
			for part: String in ["wing_1", "wing_2"]:
				chain.append(bone(StringName(part + letter)))
			chain.insert(0, 0)
		_:
			for leg in legs:
				if leg["kind"] == on and leg["side"] == side:
					chain.append(leg["on"])
					for b: int in leg["bones"]:
						chain.append(b)
	return chain


## Where the last bone of a chain points.
func _end(on: String, side: float, chain: PackedInt32Array) -> Vector3:
	if on == "trunk" or on == "head":
		return mouth
	for leg in legs:
		if leg["kind"] == on and leg["side"] == side:
			return leg["points"][3]
	var last := at[chain[-1]]
	return last + (last - at[chain[-2]] if chain.size() > 1 else Vector3.BACK)


# --- Skin ------------------------------------------------------------------------------------

func _list_parts(body: Dictionary, male: bool) -> void:
	var low := Vector3.INF
	var high := -Vector3.INF
	girth = 0.0
	for part: Dictionary in body["parts"]:
		if part.get("only", "male" if male else "female") != ("male" if male else "female"):
			continue
		for row: Array in part["rows"]:
			low = low.min(Vector3(row[0], row[1], row[2]))
			high = high.max(Vector3(row[0], row[1], row[2]))
			if part["on"] == "trunk":
				girth = maxf(girth, row[3])
		if PAIRS.has(part["on"]) or part.get("pair", false):
			_parts.append({"what": part, "side": -1.0})
			_parts.append({"what": part, "side": 1.0})
		else:
			_parts.append({"what": part, "side": 0.0})
	length = high.z - low.z
	height = high.y


## More rings between those written, on a smooth line through them: [x, y, z, half across,
## half up, how far to the second color].
static func _smooth(rows: Array) -> Array[PackedFloat32Array]:
	var all: Array[PackedFloat32Array] = []
	for row: Array in rows:
		var one := PackedFloat32Array(row)
		if one.size() < 6:
			one.append(0.0)
		all.append(one)
	var out: Array[PackedFloat32Array] = []
	for i in all.size() - 1:
		var a := all[maxi(i - 1, 0)]
		var b := all[i]
		var c := all[i + 1]
		var d := all[mini(i + 2, all.size() - 1)]
		for k in SPLIT:
			var t := float(k) / SPLIT
			var row := PackedFloat32Array()
			row.resize(6)
			for n in 6:
				row[n] = 0.5 * (2.0 * b[n] + (c[n] - a[n]) * t + (2.0 * a[n] - 5.0 * b[n] + 4.0 * c[n] - d[n]) * t * t + (3.0 * b[n] - a[n] - 3.0 * c[n] + d[n]) * t * t * t)
			row[3] = maxf(row[3], minf(b[3], c[3]) * 0.8)
			row[4] = maxf(row[4], minf(b[4], c[4]) * 0.8)
			out.append(row)
	out.append(all[-1])
	return out


func _tube(part: Dictionary, side: float) -> void:
	var on: String = part["on"]
	var chain := _chain(on, side)
	var joints := PackedVector3Array()
	for b in chain:
		joints.append(at[b])
	joints.append(_end(on, side, chain))
	var rows := _smooth(part["rows"])
	var around: int = part.get("around", 12)
	var over := Vector3(side if side != 0.0 else 1.0, 1.0, 1.0)
	var hint := Vector3.RIGHT if part.get("across", "x") == "x" else Vector3.BACK
	hint = hint.rotated(Vector3.BACK, deg_to_rad(part.get("lean", 0.0)) * over.x)
	var color := COLORS.find(part.get("color", "coat"))
	var second := COLORS.find(part.get("to", part.get("color", "coat")))
	if part.get("shaded", on == "trunk" or on == "head"):
		color += 128
	var first := _points.size()
	var middles := PackedVector3Array()
	for row in rows:
		middles.append(Vector3(row[0], row[1], row[2]) * over)
	var up := Vector3.ZERO
	for i in rows.size():
		var row := rows[i]
		var way := (middles[mini(i + 1, rows.size() - 1)] - middles[maxi(i - 1, 0)]).normalized()
		var across := (hint - way * hint.dot(way)).normalized()
		var next := across.cross(way)
		# A ring keeps the turn of the one before it; the first has its back up.
		if (next.dot(up) if i > 0 else next.y - next.z * 0.001) < 0.0:
			next = -next
		up = next
		var shares := _shares(middles[i], joints, maxf(row[3], row[4]))
		var tint := Color(color / 255.0, second / 255.0, clampf(row[5], 0.0, 1.0))
		for k in around:
			var turn := TAU * k / around
			_add_point(middles[i] + across * row[3] * sin(turn) + up * row[4] * cos(turn), tint, chain, shares)
	var hubs := PackedInt32Array()
	for end: int in [0, rows.size() - 1]:
		var out := (middles[end] - middles[1 if end == 0 else end - 1]).normalized()
		hubs.append(_points.size())
		_add_point(middles[end] + out * minf(rows[end][3], rows[end][4]) * 0.5,
				Color(color / 255.0, second / 255.0, clampf(rows[end][5], 0.0, 1.0)), chain, _shares(middles[end], joints, 0.01))
	var sets: Array[PackedInt32Array] = []
	for coarse in 3:
		sets.append(_cover(first, rows.size(), around, hubs, [1, SPLIT, SPLIT * 2][coarse], 2 if coarse == 2 and around % 2 == 0 else 1))
	# Which way round is outside: the way that holds room.
	var room := 0.0
	var inner := middles[0]
	var fine := sets[0]
	for i in range(0, fine.size(), 3):
		room += (_points[fine[i]] - inner).dot((_points[fine[i + 2]] - inner).cross(_points[fine[i + 1]] - inner))
	for coarse in 3:
		var faces := sets[coarse]
		if room < 0.0:
			for i in range(0, faces.size(), 3):
				var b := faces[i + 1]
				faces[i + 1] = faces[i + 2]
				faces[i + 2] = b
		_faces[coarse].append_array(faces)
	fine = sets[0]
	for i in range(0, fine.size(), 3):
		var a := fine[i]
		var b := fine[i + 1]
		var c := fine[i + 2]
		var out := (_points[c] - _points[a]).cross(_points[b] - _points[a])
		_normals[a] += out
		_normals[b] += out
		_normals[c] += out
	for i in range(first, _points.size()):
		_normals[i] = _normals[i].normalized()
		_colors[i].a = _normals[i].y * 0.5 + 0.5


func _add_point(p: Vector3, tint: Color, chain: PackedInt32Array, shares: PackedFloat32Array) -> void:
	_points.append(p)
	_normals.append(Vector3.ZERO)
	_uv.append(Vector2(p.x, p.y))
	_uv2.append(Vector2(p.z, 0.0))
	_colors.append(tint)
	# (A ring lies between two bones, three where they are close together.)
	var from := 0
	while from < shares.size() - 1 and shares[from] < 0.001:
		from += 1
	var whole := 0.0
	for k in 4:
		var share := shares[from + k] if from + k < shares.size() else 0.0
		_bones.append(chain[from + k] if share > 0.0 else 0)
		_weights.append(share)
		whole += share
	for k in 4:
		_weights[_weights.size() - 4 + k] /= whole


## How much a ring goes with each bone of its chain: bent about a joint, it is shared.
static func _shares(p: Vector3, joints: PackedVector3Array, thick: float) -> PackedFloat32Array:
	var count := joints.size() - 1
	var past := PackedFloat32Array([1.0])
	for i in range(1, count):
		var before := joints[i] - joints[i - 1]
		var way := (before.normalized() + (joints[i + 1] - joints[i]).normalized()).normalized()
		var soft := minf(maxf(thick * 0.8, 0.01), 0.5 * before.length() + 0.001)
		past.append(minf(past[-1], smoothstep(-soft, soft, (p - joints[i]).dot(way))))
	var out := PackedFloat32Array()
	for i in count:
		out.append(past[i] - (past[i + 1] if i + 1 < count else 0.0))
	return out


## The triangles over every `row_step`-th ring and `step`-th point of a ring.
static func _cover(first: int, rows: int, around: int, hubs: PackedInt32Array, row_step: int, step: int) -> PackedInt32Array:
	var faces := PackedInt32Array()
	var rings := PackedInt32Array(range(0, rows - 1, row_step))
	rings.append(rows - 1)
	for i in rings.size() - 1:
		var low := first + rings[i] * around
		var high := first + rings[i + 1] * around
		for k in range(0, around, step):
			var next := (k + step) % around
			faces.append_array([low + k, low + next, high + k, low + next, high + next, high + k])
	var last := first + (rows - 1) * around
	for k in range(0, around, step):
		var next := (k + step) % around
		faces.append_array([first + next, first + k, hubs[0], last + k, last + next, hubs[1]])
	return faces


func _close() -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_TEX_UV2] = _uv2
	arrays[Mesh.ARRAY_BONES] = _bones
	arrays[Mesh.ARRAY_WEIGHTS] = _weights
	arrays[Mesh.ARRAY_INDEX] = _faces[0]
	mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {COARSER[0] * length: _faces[1], COARSER[1] * length: _faces[2]})
	skin = Skin.new()
	for b in names.size():
		skin.add_bind(b, Transform3D(Basis.IDENTITY, -at[b]))
	for spent: Variant in [_points, _normals, _colors, _uv, _uv2, _bones, _weights]:
		spent.clear()
	_faces.clear()
