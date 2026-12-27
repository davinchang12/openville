extends RefCounted
## The city from afar: for each square of blocks one mesh of its houses, a box or two each with
## the windows drawn on by core/facade.gdshader and the ground round them, one of what is small: its
## trees, its gardens and what stands on the roofs (core/rooftops.gd), and one that takes the place of
## that from very far away: a clump for each crown, what joins those along a street, and the largest
## of what lies on the ground, or a city far away would have no green in it. A block that stands there in full
## just now is folded away in it by the shader (its number is in the vertices): so nothing here is
## ever made anew, whatever comes and goes around you.

const CityPlan := preload("res://core/city_plan.gd")
const CityLots := preload("res://core/city_lots.gd")
const CityBlock := preload("res://core/city_block.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")
const Buildings := preload("res://core/city_buildings.gd")
const StreetTrees := preload("res://core/street_trees.gd")
const Rooftops := preload("res://core/rooftops.gd")
const Pieces := preload("res://core/city_pieces.gd")
const Shophouse := preload("res://core/shophouse.gd")
const SunShade := preload("res://core/sun_shade.gd")

## Blocks each way in a square.
const SQUARE := 4
## Buildings in one step.
const LOTS := 5
const PLAIN := 0
const ROOF := 7
## Where a browser draws it, the small things of a square are there up to so many metres, from its
## middle: beyond it they are a few pixels, and they are most of what there is to draw.
const TREES_UP_TO := 450.0
## From there on what lies on the ground is so much higher (m), or it flickers with the ground, and is
## not worth drawing if it is smaller than that (square metres).
const RAISED := 0.5
const WORTH_IT := 8.0
## Trees of a street that stand no further apart than this (m) are one row from there.
const A_ROW := 13.0
## A crown is so much wider and higher from there than it is: a tree by itself would be lost.
const FULLER := Vector3(1.35, 1.1, 1.35)
## Grass near by has blades and their shade, which make it darker than its color.
const IN_BLADES := 0.2
## The windows of a row of shops are counted from here, for core/facade.gdshader to know it by.
const SHOPS := 1000.0

static var _shapes := {}

var _lots: CityLots
var _blocks: Array[Dictionary] = []
var _next := 0
var _next_lot := 0
var _houses := Part.new()
var _trees := Part.new()
var _green := Part.new()
var _verges: Array


func _init(lots: CityLots, blocks: Array[Dictionary]) -> void:
	_lots = lots
	_blocks = blocks
	_verges = lots.cfg.get("streets", {}).get("verges", [])


## The city's blocks in squares, each to be made at one go.
static func squares(lots: CityLots) -> Array[Array]:
	var by_square := {}
	for b in lots.by_number:
		var at: Vector2i = b["at"]
		var square := Vector2i(floori(float(at.x) / SQUARE), floori(float(at.y) / SQUARE))
		if not by_square.has(square):
			by_square[square] = [] as Array[Dictionary]
		by_square[square].append(b)
	var out: Array[Array] = []
	for square: Vector2i in by_square:
		out.append(by_square[square])
	return out


## A few buildings more, and in the end the mesh of all their houses and then of the trees and of the
## green from very far away. True once that is there too. (Whether there is to be any goes by the
## renderer, and that is one and the same for as long as one plays: core/quality.gd.)
func step() -> bool:
	if _next < _blocks.size():
		var b := _blocks[_next]
		if _next_lot == 0:
			_add_ground(b)
		var lots: Array = b["lots"]
		for lot: Dictionary in lots.slice(_next_lot, _next_lot + LOTS):
			_add_lot(lot, b["number"])
		_next_lot += LOTS
		if _next_lot >= lots.size():
			_next_lot = 0
			_next += 1
		return false
	if _houses.mesh == null:
		_houses.make()
		return _trees.v.is_empty()
	if _trees.mesh == null:
		_trees.make()
		return _green.v.is_empty() or Materials.high_quality
	_green.make()
	return true


func mesh() -> MeshInstance3D:
	var out := _houses.drawn("Far")
	if _trees.mesh:
		var trees := _trees.drawn("Trees")
		if not Materials.high_quality:
			trees.visibility_range_end = TREES_UP_TO
		if _green.mesh:
			var green := _green.drawn("Green")
			green.visibility_range_begin = TREES_UP_TO
			# (How far off a mesh is goes by the middle of its box: one box for both, or there is a
			# place from which neither is seen.)
			var room := _trees.mesh.get_aabb().merge(_green.mesh.get_aabb())
			trees.custom_aabb = room
			green.custom_aabb = room
			out.add_child(green)
		out.add_child(trees)
	return out


## What is to be one mesh.
class Part:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var codes := PackedFloat32Array()
	var mesh: ArrayMesh

	func make() -> void:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = n
		arrays[Mesh.ARRAY_COLOR] = c
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_CUSTOM0] = codes
		mesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, MeshBatcher.GLOW_FORMAT)
		mesh.surface_set_material(0, Materials.far_material())

	func drawn(called: String) -> MeshInstance3D:
		var out := MeshInstance3D.new()
		out.name = called
		out.mesh = mesh
		out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return out


# --- One block --------------------------------------------------------------------------------

## The ground of a block, and its trees.
func _add_ground(b: Dictionary) -> void:
	var number: int = b["number"]
	var plain := MeshBatcher.face_code(PLAIN, 0, number)
	_shape(CityBlock.patch(b["quad"], CityPlan.CURB_HEIGHT), Transform3D.IDENTITY, CityBlock.paving(), plain)
	for n in b["grounds"].size():
		var ground: Array = b["grounds"][n]
		var color: Color = ground[1]
		_shape(CityBlock.patch(ground[0], CityPlan.CURB_HEIGHT + 0.05 + 0.05 * CityBlock.level(ground, n)), Transform3D.IDENTITY, color.darkened(IN_BLADES) if ground[2] == "foliage" else color, plain)
	for piece: Dictionary in b["pieces"]:
		for part: Array in Pieces.from_afar(piece):
			_on_the_ground(part[0], part[1], part[2], plain)
	if b["shore"] == "" and _verges.has(b["district"]):
		var q: PackedVector2Array = b["quad"]
		for k in 4:
			# (Grass along the kerb, from near one corner to near the next.)
			var way := (q[(k + 1) % 4] - q[k]).normalized()
			var into := Vector2(-way.y, way.x)
			var a := q[k] + way * 4.0 + into * 0.24
			var c := q[(k + 1) % 4] - way * 4.0 + into * 0.24
			_on_the_ground(CityBlock.patch(PackedVector2Array([a, c, c + into, a + into]), CityPlan.CURB_HEIGHT + 0.1), Transform3D.IDENTITY, CityLots.GRASS.darkened(IN_BLADES), plain)
	if b.has("sea"):
		# (What holds the promenade up, seen from the water.)
		var piece: Dictionary = b["pieces"][0]
		var down := 1.6 if b["shore"] == "beach" else 7.6
		if b["shore"] != "verge":
			_shape(_unit("front"), (piece["at"] as Transform3D) * Transform3D(Basis.from_scale(Vector3(piece["length"], down, 1.0)), Vector3(float(piece["length"]) * 0.5, -down * 0.5, 0.5)), Color("a59c8c"), plain)
	var style := _lots.style_of(b["district"])
	var rows := {}  # which way a side of the block looks -> the crowns along it
	var behind := [[], []]  # the same of the trees along the hedges at the back, of the gardens on either side
	for tree: Array in b["trees"]:
		var crown := _tree(style, tree[0], tree[1], plain)
		if crown.basis == Basis():
			continue
		if tree[1] != Vector3.ZERO:
			rows.get_or_add(tree[1], []).append(crown)
		elif b["mode"] == "villas":
			var lot: Dictionary = b["lots"][0]
			behind[int(((lot["at"] as Transform3D).affine_inverse() * (tree[0] as Vector3)).z > float(lot["d"]))].append(crown)
	for out: Vector3 in rows:
		_row(rows[out], out, plain)
	if b["mode"] == "villas":
		for row: Array in behind:
			_row(row, (b["lots"][0]["at"] as Transform3D).basis.z, plain)
	for strip: Array in CityBlock.medians(_lots.plan, b["at"]):
		for tree: Array in CityBlock.palms_on(strip):
			_tree(style, tree[0], tree[1], plain)


## A tree, and where its crown is; that of a palm is nothing one sees as part of a row.
func _tree(style: Dictionary, foot: Vector3, lean: Vector3, plain: float) -> Transform3D:
	var crown := Transform3D()
	var one := StreetTrees.at_place(style, foot, lean)
	if SunShade.wanted:
		SunShade.add_tree(foot, StreetTrees.room_of(one), one["kind"] == "palm")
	var parts := StreetTrees.from_afar(one)
	for k in parts.size():
		var part: Array = parts[k]
		var on := Transform3D(Basis(), foot) * (part[1] as Transform3D)
		if k == 0:
			_shape(_unit("clump"), on * Transform3D(Basis.from_scale(FULLER), Vector3.ZERO), part[2], plain, Transform2D(), _green)
			if part[0] != "fronds":
				crown = on
		_shape(_unit(part[0]), on, part[2], plain, Transform2D(), _trees)
	return crown


## From very far away the trees along a street grow together: leaves from each crown to the next, under
## a ridge, on the side of a block that looks `out`.
func _row(crowns: Array, out: Vector3, plain: float) -> void:
	var along := out.cross(Vector3.UP)
	crowns.sort_custom(func(one: Transform3D, other: Transform3D) -> bool: return one.origin.dot(along) < other.origin.dot(along))
	for n in crowns.size() - 1:
		var a: Transform3D = crowns[n]
		var c: Transform3D = crowns[n + 1]
		if a.origin.distance_to(c.origin) > A_ROW:
			continue
		var v := PackedVector3Array()
		var up := PackedVector3Array()
		for side: Vector3 in [out, -out]:
			# (Seen from its own side: left, then right.)
			var left := a if side.cross(Vector3.UP).dot(along) < 0.0 else c
			var right := c if side.cross(Vector3.UP).dot(along) < 0.0 else a
			var ends: Array[Vector3] = []
			for one: Transform3D in [left, right]:
				ends.append(one.origin + side * 1.5 - Vector3(0, one.basis.y.length() * 0.36, 0))
				ends.append(one.origin + Vector3(0, one.basis.y.length() * 0.24, 0))
			v.append_array([ends[0], ends[1], ends[3], ends[0], ends[3], ends[2]])
			for k in 6:
				up.append((side + Vector3.UP).normalized())
		_shape([v, up], Transform3D.IDENTITY, StreetTrees.LEAF_DARK.lerp(StreetTrees.LEAF_LIGHT, 0.35), plain, Transform2D(), _green)


## What lies on the ground: a little over it for as far as one sees the small things, and more beyond.
func _on_the_ground(shape: Array, at: Transform3D, color: Color, plain: float) -> void:
	_shape(shape, at, color, plain, Transform2D(), _trees)
	_shape(shape, Transform3D(Basis(), Vector3(0, RAISED, 0)) * at, color, plain, Transform2D(), _green)


func _add_lot(lot: Dictionary, number: int) -> void:
	var at: Transform3D = lot["at"]
	var shops := String(lot["kind"]) in ["shop", "hall"]
	for m: Dictionary in Buildings.masses(lot):
		if not m.get("close", false):
			if SunShade.wanted:
				_throws(at, m)
			_mass(at, m, int(m.get("own", lot["own"])), number, shops)
			shops = false  # (only the first of them stands on the street)
	var plain := MeshBatcher.face_code(PLAIN, 0, number)
	if lot["kind"] == "villa":
		for one: Array in Buildings.Villas.garden_from_afar(lot):
			var is_bar: bool = one[0] == "bar"
			var size := (one[1] as Transform3D).basis.get_scale()
			if one[0] == "mat" and not one[3] and size.x * size.z > WORTH_IT:
				_on_the_ground(_unit("mat"), at * (one[1] as Transform3D), one[2], plain)
				continue
			if one[3] or is_bar:
				_shape(_unit("mat"), at * (one[1] as Transform3D), (one[2] as Color).darkened(IN_BLADES) if one[3] and not is_bar else one[2], plain, Transform2D(), _houses if one[3] else _trees)
			if is_bar or not one[3]:
				_shape(_unit(one[0]), at * (one[1] as Transform3D), one[2], plain, Transform2D(), _trees)
	var atop := Buildings.atop(lot)
	if SunShade.wanted:
		_over_the_door(lot, _lots.style_of(_lots.by_number[number]["district"]))
		for thing: Array in atop:
			var box := Rooftops.box_of(thing)
			if box.size.y > TOLD:
				SunShade.add_box(at * Transform3D(Basis(), box.get_center() - Vector3(0, box.size.y * 0.5, 0)), box.size)
	for thing: Array in atop:
		var made := Rooftops.shape(thing[0], thing[2], 0)
		if not made[0].is_empty():
			_shape(made, at * (thing[1] as Transform3D), Color.WHITE, plain, Transform2D(), _trees)


## Lower than this over what it stands on (m) nothing of a roof is told apart in its shade.
const TOLD := 1.5
## A roof that rises to a ridge or a point: over so much of the way in from its edge it is a box so high,
## for its shade.
const INNER := 0.5
const UP_THERE := 0.65

## One of a building's boxes for its shade by day, with the roof on it, that rises to somewhere.
static func _throws(at: Transform3D, m: Dictionary) -> void:
	var size: Vector3 = m["size"]
	var foot := at * Transform3D(Basis(), m["at"])
	if not m["solid"] and foot.origin.y > 3.0 and minf(size.x, size.z) > 2.0 and size.y > TOLD and int(m["look"]) != Buildings.SHINES:
		SunShade.add_box(foot, size)  # (nobody gets there, but it is as much of a house as the rest)
	else:
		SunShade.add_mass(at, m)
	if not m.has("lid") or float(m["lid"]["rise"]) * UP_THERE < TOLD * 0.5:
		return
	var up := float(m["lid"]["rise"]) * UP_THERE
	var there := Vector3.ZERO
	match String(m["lid"]["kind"]):
		"up_right", "up_left":
			there.x = size.x * 0.25 * (1.0 if m["lid"]["kind"] == "up_right" else -1.0)
			size.x *= INNER
		"gable_x":
			size.z *= INNER
		"gables", "saw_x", "saw_z":
			pass  # (ridge after ridge: as if it were flat, so much higher)
		"hip":
			var off := minf(size.x, size.z) * INNER
			size -= Vector3(off, 0, off)
		"dome", "cone":
			size *= Vector3(INNER + 0.1, 1, INNER + 0.1)
		_:
			size.x *= INNER
	SunShade.add_box(foot * Transform3D(Basis(), there), size + Vector3(0, up, 0))


## What hangs over the pavement before a house, for its shade.
static func _over_the_door(lot: Dictionary, style: Dictionary) -> void:
	var at: Transform3D = lot["at"]
	var wide: float = lot["w"]
	match String(lot["kind"]):
		"shop", "hall":
			if Shophouse.look_at_place(style, at.origin)["canopy"] in ["slab", "awning"]:
				SunShade.add_box(at * Transform3D(Basis(), Vector3(0, 2.5, -0.7)), Vector3(wide, 0.7, 1.7), 2.5, 0.92)  # (a hand further out than it is: what lies at the wall's foot is narrower than a texel)
		"hotel":
			SunShade.add_box(at * Transform3D(Basis(), Vector3(0, 3.66, -1.2)), Vector3(wide - 0.3, 0.34, 3.0), 3.66, 0.92)
		"club":
			SunShade.add_box(at * Transform3D(Basis(), Vector3(0, 3.1, -0.9)), Vector3(6.4, 0.4, 2.4), 3.1, 0.92)
		"showroom":
			SunShade.add_box(at * Transform3D(Basis(), Vector3(0, float(lot["tall"]) - 1.3, -0.8)), Vector3(wide, 1.3, 1.8), float(lot["tall"]) - 1.3, 0.92)


func _mass(at: Transform3D, m: Dictionary, own: int, number: int, shops: bool) -> void:
	var size: Vector3 = m["size"]
	var look: int = m["look"]
	var color: Color = m["color"]
	var code := MeshBatcher.face_code(look, own, number)
	if m.has("out"):
		size += Vector3(m["out"], 0, m["out"]) * 2.0
		m["size"] = size
	var foot := at * Transform3D(Basis(), m["at"])
	if m.has("shape"):
		_shape(m["shape"], foot, color, code)
		return
	var roof_code := code if look == Buildings.SHINES else MeshBatcher.face_code(ROOF, own, number)
	var over: float = m.get("parapet", 0.0)
	var flat: bool = not m.has("lid") and not m.get("covered", false) and minf(size.x, size.z) > 0.6
	if size.y < 0.1:
		pass  # (nothing but a roof)
	elif m.has("corners"):
		_shape(Buildings.walls_of(m, 2, over), foot, color, code)
		if flat:
			_shape(_flat_roof(Buildings.outline(m, 0.0, 2)), foot * Transform3D(Basis(), Vector3(0, size.y, 0)), m["roof"], roof_code)
	else:
		var stand := foot * Transform3D(Basis.from_scale(size + Vector3(0, over, 0)), Vector3(0, (size.y + over) * 0.5, 0))
		var first := float(m.get("first", 0))
		var up := maxf(1.0, roundf(size.y / float(m["floor"])))
		for side: Array in [["front", size.x], ["side", size.z]]:
			var wide := maxf(1.0, roundf(float(side[1]) / float(m["bay"])))
			_shape(_unit(side[0]), stand, color, code, Transform2D(Vector2(wide, 0), Vector2(0, up), Vector2(SHOPS if shops else 0.0, first)))
		if flat:
			var on_top := foot * Transform3D(Basis(), Vector3(0, size.y, 0))
			_shape(_cover(size, m.get("brim", 0.0)), on_top, m["roof"], roof_code)
			if not m.has("brim"):  # (a roof on a roof has no low wall round it up close either)
				_shape(_edge(size), on_top, m["roof"], roof_code, Transform2D(), _trees)
	if m.has("lid"):
		var lid := Buildings.lid_of(m, false)
		var on := foot * Transform3D(Basis(), Vector3(0, size.y, 0))
		_shape(lid[0], on, m["roof"], MeshBatcher.face_code(m.get("roof_look", PLAIN), own, number))
		if not lid[2][0].is_empty():
			_shape(lid[2], on, m.get("ends", color), MeshBatcher.face_code(PLAIN, own, number))


## How far in from its edge a point of a roof is, in UV.x, for the low wall drawn there; no further
## than EDGE, or the shader draws machines on it, and those that stand there up close are other ones.
const EDGE := 1.39
## So far (m) over a roof its edge comes on the way in, or the two flicker.
const CLEAR := 0.25

## What goes round a flat roof x by z just inside its walls: from very far away it is less than a pixel.
static func _edge(size: Vector3) -> Array:
	var x := size.x * 0.5
	var z := size.z * 0.5
	var inner := minf(EDGE, minf(x, z) * 0.5)
	var out := [Vector3(-x, 0, -z), Vector3(x, 0, -z), Vector3(x, 0, z), Vector3(-x, 0, z)]
	var on := [Vector3(inner - x, CLEAR, inner - z), Vector3(x - inner, CLEAR, inner - z), Vector3(x - inner, CLEAR, z - inner), Vector3(inner - x, CLEAR, z - inner)]
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var in_there := Vector2(inner, 0)
	for k in 4:
		var j := (k + 1) % 4
		v.append_array([out[k], out[j], on[j], out[k], on[j], on[k]])
		uv.append_array([Vector2.ZERO, Vector2.ZERO, in_there, Vector2.ZERO, in_there, in_there])
	var n := PackedVector3Array()
	n.resize(v.size())
	n.fill(Vector3.UP)
	return [v, n, uv]


## A flat roof x by z, so much wider all round.
static func _cover(size: Vector3, brim: float) -> Array:
	var x := size.x * 0.5 + brim
	var z := size.z * 0.5 + brim
	var in_there := Vector2(EDGE, 0)
	return [PackedVector3Array([Vector3(-x, 0, -z), Vector3(x, 0, -z), Vector3(x, 0, z), Vector3(-x, 0, -z), Vector3(x, 0, z), Vector3(-x, 0, z)]),
		PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP]), PackedVector2Array([in_there, in_there, in_there, in_there, in_there, in_there])]


## What is on top of walls that go round `outline`, with nothing drawn along its edge.
static func _flat_roof(outline: Array) -> Array:
	var points: PackedVector2Array = outline[0]
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	for i in points.size():
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		if a.distance_squared_to(b) < 0.0001:
			continue
		v.append_array([Vector3(a.x, 0, a.y), Vector3(b.x, 0, b.y), Vector3.ZERO])
		n.append_array([Vector3.UP, Vector3.UP, Vector3.UP])
		uv.append_array([Vector2(EDGE, 0), Vector2(EDGE, 0), Vector2(EDGE, 0)])
	return [v, n, uv]


func _shape(shape: Array, at: Transform3D, color: Color, code: float, windows := Transform2D(), to := _houses) -> void:
	var from := to.v.size()
	to.v.append_array(at * (shape[0] as PackedVector3Array))
	to.n.append_array(Transform3D(at.basis.inverse().transposed(), Vector3.ZERO) * (shape[1] as PackedVector3Array))
	if shape.size() > 2 and shape[2] is PackedVector2Array:
		to.uv.append_array(windows * (shape[2] as PackedVector2Array))
	else:
		to.uv.resize(to.v.size())
	var count := to.v.size() - from
	if shape.size() > 2 and shape[2] is PackedColorArray:
		to.c.append_array(shape[2])
	else:
		var colors := PackedColorArray()
		colors.resize(count)
		colors.fill(color)
		to.c.append_array(colors)
	var codes := PackedFloat32Array()
	codes.resize(count)
	codes.fill(code)
	to.codes.append_array(codes)


## Pieces of a box 1 m each way round its middle, with windows from (0, 0) to (1, 1): the
## walls facing along z ("front") and those along x ("side"); and for
## a tree its "stem" (from the ground up) and a "lump" or "fronds", with what there is of either from
## very far away, a "clump"; and a "mat" and a "bar" for gardens.
static func _unit(what: String) -> Array:
	if _shapes.has(what):
		return _shapes[what]
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	match what:
		"front", "side":
			for out: float in [-1.0, 1.0]:
				# (Seen from outside: left, then right.)
				var left := Vector3(-out * 0.5, 0, out * 0.5) if what == "front" else Vector3(out * 0.5, 0, out * 0.5)
				var right := Vector3(out * 0.5, 0, out * 0.5) if what == "front" else Vector3(out * 0.5, 0, -out * 0.5)
				var low := Vector3(0, -0.5, 0)
				var high := Vector3(0, 0.5, 0)
				v.append_array([left + low, left + high, right + high, left + low, right + high, right + low])
				uv.append_array([Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(1, 0)])
				for k in 6:
					n.append(Vector3(0, 0, out) if what == "front" else Vector3(out, 0, 0))
		"lump":
			# (Two rounds of five, one turned against the other, and a top. No underside: this far
			# off nobody is under it.)
			var at := func(k: int, low: int) -> Vector3:
				var turn := (k + low * 0.5) * TAU / 5.0
				return Vector3(cos(turn) * (0.42 if low else 0.46), -0.30 if low else 0.20, sin(turn) * (0.42 if low else 0.46))
			for k in 5:
				for p: Vector3 in [Vector3(0, 0.5, 0), at.call(k, 0), at.call(k + 1, 0), at.call(k, 0), at.call(k, 1), at.call(k + 1, 0), at.call(k + 1, 0), at.call(k, 1), at.call(k + 1, 1)]:
					v.append(p)
					n.append((p + Vector3(0, 0.1, 0)).normalized())
					uv.append(Vector2.ZERO)
		"clump":
			# (Nobody is under it here either.)
			for k in 4:
				for p: Vector3 in [Vector3(0, 0.42, 0), Vector3(cos(k * TAU / 4.0) * 0.5, -0.24, sin(k * TAU / 4.0) * 0.5), Vector3(cos((k + 1) * TAU / 4.0) * 0.5, -0.24, sin((k + 1) * TAU / 4.0) * 0.5)]:
					v.append(p)
					n.append((p + Vector3(0, 0.4, 0)).normalized())
					uv.append(Vector2.ZERO)
		"mat", "bar":
			# (A piece of ground, or the top of a hedge or a fence along x; and that one's two sides.)
			if what == "mat":
				v.append_array([Vector3(-0.5, 1, -0.5), Vector3(0.5, 1, -0.5), Vector3(0.5, 1, 0.5), Vector3(-0.5, 1, -0.5), Vector3(0.5, 1, 0.5), Vector3(-0.5, 1, 0.5)])
				for k in 6:
					n.append(Vector3.UP)
			else:
				for out: float in [-1.0, 1.0]:
					var a := Vector3(out * 0.5, 0, out * 0.5)
					var b := Vector3(-out * 0.5, 0, out * 0.5)
					v.append_array([b, b + Vector3.UP, a + Vector3.UP, b, a + Vector3.UP, a])
					for k in 6:
						n.append(Vector3(0, 0, out))
			uv.resize(v.size())
		"stem":
			for k in 3:
				var a := Vector3(cos(k * TAU / 3.0), 0, sin(k * TAU / 3.0)) * 0.5
				var b := Vector3(cos((k + 1) * TAU / 3.0), 0, sin((k + 1) * TAU / 3.0)) * 0.5
				v.append_array([a * 1.3, b * 1.3, Vector3.UP])  # (its end is lost in the crown)
				for m in 3:
					n.append((a + b).normalized())
					uv.append(Vector2.ZERO)
		"fronds":
			# (Each a blade that hangs, seen from both sides.)
			for k in 7:
				var out := Vector3(cos(k * TAU / 7.0), 0, sin(k * TAU / 7.0))
				var side := Vector3(-out.z, 0, out.x) * 0.14
				var blade := [out * 0.06 + side + Vector3(0, 0.12, 0), out * 0.06 - side + Vector3(0, 0.12, 0), out * 0.5 - Vector3(0, 0.34, 0)]
				for corner: int in [0, 1, 2, 0, 2, 1]:
					v.append(blade[corner])
					n.append((Vector3.UP + out * 0.4).normalized())
					uv.append(Vector2.ZERO)
	_shapes[what] = [v, n, uv]
	return _shapes[what]
