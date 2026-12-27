extends RefCounted
## The city from afar: for each square of blocks one mesh of its houses, a box or two each with
## the windows drawn on by core/facade.gdshader, and one of its trees, a stem and a lump of
## green or a palm's few fronds. A block that stands there in full just now is folded away in
## it by the shader (its number is in the vertices): so nothing here is ever made anew,
## whatever comes and goes around you.

const CityPlan := preload("res://core/city_plan.gd")
const CityLots := preload("res://core/city_lots.gd")
const CityBlock := preload("res://core/city_block.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")
const Buildings := preload("res://core/city_buildings.gd")
const Shophouse := preload("res://core/shophouse.gd")
const SunShade := preload("res://core/sun_shade.gd")

## Blocks each way in a square.
const SQUARE := 4
const PLAIN := 0
const ROOF := 7
## Where a browser draws it, the trees of a square are there up to so many metres, from its
## middle: beyond it they are a few pixels, and they are most of what there is to draw.
const TREES_UP_TO := 600.0
## The windows of a row of shops are counted from here, for core/facade.gdshader to know it by.
const SHOPS := 1000.0

static var _shapes := {}

var _lots: CityLots
var _blocks: Array[Dictionary] = []
var _next := 0
var _houses := Part.new()
var _trees := Part.new()


func _init(lots: CityLots, blocks: Array[Dictionary]) -> void:
	_lots = lots
	_blocks = blocks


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


## One block more, and in the end the mesh of all their houses and then of the trees. True once
## that is there too.
func step() -> bool:
	if _next < _blocks.size():
		_add_block(_blocks[_next])
		_next += 1
		return false
	if _houses.mesh == null:
		_houses.make()
		return _trees.v.is_empty()
	_trees.make()
	return true


func mesh() -> MeshInstance3D:
	var out := _houses.drawn("Far")
	if _trees.mesh:
		var trees := _trees.drawn("Trees")
		if not Materials.high_quality:
			trees.visibility_range_end = TREES_UP_TO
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

func _add_block(b: Dictionary) -> void:
	var number: int = b["number"]
	var plain := MeshBatcher.face_code(PLAIN, 0, number)
	_shape(CityBlock.patch(b["quad"], CityPlan.CURB_HEIGHT), Transform3D.IDENTITY, CityBlock.paving(), plain)
	var lift := 0.05
	for ground: Array in b["grounds"]:
		_shape(CityBlock.patch(ground[0], CityPlan.CURB_HEIGHT + lift), Transform3D.IDENTITY, ground[1], plain)
		lift += 0.05
	if b.has("sea"):
		# (What holds the promenade up, seen from the water.)
		var piece: Dictionary = b["pieces"][0]
		var down := 1.6 if b["shore"] == "beach" else 7.6
		if b["shore"] != "verge":
			_shape(_unit("front"), (piece["at"] as Transform3D) * Transform3D(Basis.from_scale(Vector3(piece["length"], down, 1.0)), Vector3(float(piece["length"]) * 0.5, -down * 0.5, 0.5)), Color("a59c8c"), plain)
	for lot: Dictionary in b["lots"]:
		for m: Dictionary in Buildings.masses(lot):
			if not m.get("close", false):
				if SunShade.wanted:
					SunShade.add_mass(lot["at"], m)
				_mass(lot["at"], m, int(m.get("own", lot["own"])), number, String(lot["kind"]) in ["shop", "hall"])
		if SunShade.wanted:
			_over_the_door(lot, _lots.style_of(b["district"]))
	var palms: bool = "palm" in _lots.style_of(b["district"]).get("street_trees", []) or b["shore"] == "beach" or b["shore"] == "marina"
	var crown := Transform3D(Basis.from_scale(Vector3(4.6, 2.4, 4.6)), Vector3(0, 7.3, 0)) if palms else Transform3D(Basis.from_scale(Vector3(4.4, 4.6, 4.4)), Vector3(0, 4.9, 0))
	var stem := Transform3D(Basis.from_scale(Vector3(0.3, 7.4, 0.3) if palms else Vector3(0.36, 3.6, 0.36)), Vector3.ZERO)
	for tree: Array in b["trees"]:
		if SunShade.wanted:
			SunShade.add_tree(tree[0], palms)
		var at := Transform3D(Basis(), tree[0])
		_shape(_unit("stem"), at * stem, Color("a08d72") if palms else Color("7a5c42"), plain, Transform2D(), _trees)
		_shape(_unit("fronds" if palms else "lump"), at * crown, Color("5d8f3c") if palms else Color("4a7a38"), plain, Transform2D(), _trees)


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
	var foot := at * Transform3D(Basis(), m["at"])
	if m.has("shape"):
		_shape(m["shape"], foot, color, code)
		return
	var roof_code := code if look == Buildings.SHINES else MeshBatcher.face_code(ROOF, own, number)
	if m.has("corners"):
		_shape(Buildings.walls_of(m, 2), foot, color, code)
		if not m.has("lid"):
			_shape(_flat_roof(Buildings.outline(m, 0.0, 2)), foot * Transform3D(Basis(), Vector3(0, size.y, 0)), m["roof"], roof_code)
	else:
		var stand := foot * Transform3D(Basis.from_scale(size), Vector3(0, size.y * 0.5, 0))
		var first := float(m.get("first", 0))
		var up := maxf(1.0, roundf(size.y / float(m["floor"])))
		for side: Array in [["front", size.x], ["side", size.z]]:
			var wide := maxf(1.0, roundf(float(side[1]) / float(m["bay"])))
			_shape(_unit(side[0]), stand, color, code, Transform2D(Vector2(wide, 0), Vector2(0, up), Vector2(SHOPS if shops else 0.0, first)))
		if not m.has("lid"):
			_shape(_unit("top"), stand, m["roof"], roof_code, Transform2D(Vector2(size.z * 0.5, 0), Vector2(0, size.x * 0.5), Vector2.ZERO))
	if m.has("lid"):
		var lid := Buildings.lid_of(m, false)
		var on := foot * Transform3D(Basis(), Vector3(0, size.y, 0))
		_shape(lid[0], on, m["roof"], MeshBatcher.face_code(m.get("roof_look", PLAIN), own, number))
		if not lid[2][0].is_empty():
			_shape(lid[2], on, m.get("ends", color), MeshBatcher.face_code(PLAIN, own, number))


## What is on top of walls that go round `outline`: UV as on a "top" (see _unit).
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
		var side := (b - a).normalized()
		v.append_array([Vector3(a.x, 0, a.y), Vector3(b.x, 0, b.y), Vector3.ZERO])
		n.append_array([Vector3.UP, Vector3.UP, Vector3.UP])
		uv.append_array([Vector2.ZERO, Vector2.ZERO, Vector2(absf(a.cross(side)), 0)])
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
	var colors := PackedColorArray()
	colors.resize(count)
	colors.fill(color)
	to.c.append_array(colors)
	var codes := PackedFloat32Array()
	codes.resize(count)
	codes.fill(code)
	to.codes.append_array(codes)


## Pieces of a box 1 m each way round its middle, with windows from (0, 0) to (1, 1): the
## walls facing along z ("front"), those along x ("side"), and what is on "top"; and for
## a tree its "stem" (from the ground up) and a "lump" or "fronds".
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
		"top":
			# (Four sides that meet in the middle: UV has how far in from its edge a point is, for
			# the roof drawn there; one of the two is 0.)
			var corners := [Vector3(-0.5, 0.5, -0.5), Vector3(0.5, 0.5, -0.5), Vector3(0.5, 0.5, 0.5), Vector3(-0.5, 0.5, 0.5)]
			for k in 4:
				v.append_array([corners[k], corners[(k + 1) % 4], Vector3(0, 0.5, 0)])
				n.append_array([Vector3.UP, Vector3.UP, Vector3.UP])
				uv.append_array([Vector2.ZERO, Vector2.ZERO, Vector2(1, 0) if k % 2 == 0 else Vector2(0, 1)])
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
		"stem":
			for k in 3:
				var a := Vector3(cos(k * TAU / 3.0), 0, sin(k * TAU / 3.0)) * 0.5
				var b := Vector3(cos((k + 1) * TAU / 3.0), 0, sin((k + 1) * TAU / 3.0)) * 0.5
				v.append_array([a, b, a + Vector3.UP, a + Vector3.UP, b, b + Vector3.UP])
				for m in 6:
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
