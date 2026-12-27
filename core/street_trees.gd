extends RefCounted
## The trees of streets, squares and parks: which one stands at a place, how big and which way
## round (at_place()), and what it is made of. The same words serve who draws it up close
## (core/street_kit.gd) and who draws it from across the city (core/city_far.gd), so that it is the
## same tree from both. A trunk with roots, that thins and forks; limbs that end in the lumps of the
## crown; and a crown that is wide and flat, tall and narrow, round, or in loose clumps with sky
## between them.

const CityShapes := preload("res://core/city_shapes.gd")
const Leaves := preload("res://core/leaves.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")

const BARK := Color("7a5c42")
const PALM_BARK := Color("a08d72")
const LEAF_DARK := Color("2c5a2a")
const LEAF_LIGHT := Color("6da545")
const FROND_LIGHT := Color("86b34e")

## Every kind but the palm, as it stands at its usual size (m). wide: the crown; at: how high its
## middle is; fork: how high the trunk parts; thick: half of the trunk at breast height; blossom:
## what is on top of some of them.
const KINDS := {
	"round": {"wide": 4.7, "at": 5.0, "fork": 2.7, "thick": 0.15, "dark": LEAF_DARK, "light": LEAF_LIGHT, "limbs": 3},
	"wide": {"wide": 6.0, "at": 4.7, "fork": 2.3, "thick": 0.19, "dark": Color("35602a"), "light": Color("86ab48"), "limbs": 4, "blossom": Color("d9622f")},
	"tall": {"wide": 3.3, "at": 5.4, "fork": 3.0, "thick": 0.13, "dark": Color("234f2c"), "light": Color("5c9446"), "limbs": 2},
	"loose": {"wide": 5.2, "at": 5.0, "fork": 2.5, "thick": 0.14, "dark": Color("315a35"), "light": Color("7ca356"), "limbs": 4},
}
const NAMES := ["round", "wide", "tall", "loose"]
## Each of them is drawn so many ways.
const WAYS := 3
## The trees along so much of a street (m) are mostly of one kind, as somebody planted them.
const PLANTED := 85.0
const SPRAYS := 78


# --- Which one stands where -------------------------------------------------------------------------

## What stands at a place, in a district's style (street_trees and park_trees: "palm", "shade").
## lean: along a street, which way it is to the light over the road; none in a park.
static func at_place(style: Dictionary, at: Vector3, lean := Vector3.ZERO) -> Dictionary:
	var own := RandomNumberGenerator.new()
	own.seed = hash(["tree", Vector3i((at * 10.0).round())])
	var kinds := "street_trees" if lean != Vector3.ZERO or not style.has("park_trees") else "park_trees"
	var options: Array = style.get(kinds, ["shade"])
	if String(options[own.randi() % options.size()]) == "palm":
		var tall := own.randf_range(6.2, 8.6)
		var way := lean.rotated(Vector3.UP, own.randf_range(-0.7, 0.7)) * own.randf_range(0.7, 1.5)
		return {"kind": "palm", "which": own.randi() % 3, "turn": own.randf() * TAU, "size": own.randf_range(0.85, 1.05), "top": way + Vector3(0, tall, 0), "way": way}
	var row := hash([kinds, Vector2i(floori(at.x / PLANTED), floori(at.z / PLANTED))])
	var kind: String = NAMES[(own.randi() if own.randf() < 0.3 else row) % NAMES.size()]
	var size := own.randf_range(0.84, 1.04) if lean != Vector3.ZERO else own.randf_range(0.92, 1.28)
	return {"kind": kind, "which": own.randi() % WAYS, "turn": own.randf() * TAU, "size": size}


## The room its crown takes over the place it stands on.
static func room_of(one: Dictionary) -> AABB:
	var size: float = one["size"]
	if one["kind"] == "palm":
		var top: Vector3 = one["top"]
		return AABB(top + Vector3(-2.6, -1.4, -2.6) * size, Vector3(5.2, 2.6, 5.2) * size)
	var kind: Dictionary = KINDS[one["kind"]]
	var box := AABB(Vector3(0, float(kind["at"]), 0) * size, Vector3.ZERO)
	for lobe: Array in lobes(one["kind"], one["which"]):
		var middle := (Vector3(0, float(kind["at"]), 0) + (lobe[0] as Vector3) * float(kind["wide"])).rotated(Vector3.UP, one["turn"]) * size
		var half := Vector3(lobe[1], lobe[2], lobe[1]) * float(kind["wide"]) * size
		box = box.merge(AABB(middle - half, half * 2.0))
	return box


# --- Up close -----------------------------------------------------------------------------------------

## Puts it up where the building being made stands (a StreetKit).
static func put(kit: RefCounted, one: Dictionary) -> void:
	if one["kind"] == "palm":
		_put_palm(kit, one)
		return
	var name: String = one["kind"]
	var which: int = one["which"]
	var on := Transform3D(Basis(Vector3.UP, one["turn"]).scaled(Vector3.ONE * float(one["size"])), Vector3.ZERO)
	var top := on * _crown_at(name)
	kit.put(CityShapes.keep(["trunk", name, which], _trunk.bind(name, which, 8)), on, BARK, "trunk")
	kit.put(CityShapes.keep(["crown", name, which], _crown_of.bind(name, which)), top, LEAF_LIGHT, "foliage")
	kit.put(CityShapes.keep(["crown's shade", name, which], _shade.bind(name, which)), on, LEAF_LIGHT, "paint", MeshBatcher.SHADE)
	kit.put(CityShapes.keep(["crown from afar", name, which], _crown_of.bind(name, which, true)), top, LEAF_LIGHT, "foliage", MeshBatcher.FAR)


static func _put_palm(kit: RefCounted, one: Dictionary) -> void:
	var way: Vector3 = one["way"]
	var top: Vector3 = one["top"]
	var points := PackedVector3Array([Vector3.ZERO])
	for k in 7:
		var t := maxf(k / 6.0, 0.04)
		points.append(way * t * t + Vector3(0, top.y * t, 0))
	kit.put(CityShapes.tube(points, PackedFloat32Array([0.29, 0.21, 0.165, 0.15, 0.14, 0.13, 0.125, 0.15]), 8), Transform3D.IDENTITY, PALM_BARK, "trunk")
	var kind: int = one["which"]
	var head: Array = CityShapes.keep(["fronds", kind], func() -> Array: return sways(CityShapes.fronds(kind, LEAF_DARK, FROND_LIGHT), 2.6))
	var on := Transform3D(Basis(Vector3.UP, one["turn"]).scaled(Vector3.ONE * float(one["size"])), top)
	kit.put(head, on, LEAF_LIGHT, "foliage")
	kit.put(CityShapes.keep(["fronds' shade", kind], func() -> Array: return CityShapes.fronds(kind, LEAF_DARK, LEAF_LIGHT, 13, 6)), on, LEAF_LIGHT, "paint", MeshBatcher.SHADE)
	if kit.takes(MeshBatcher.SHADE):
		kit.put(CityShapes.tube(PackedVector3Array([points[0], points[4], points[7]]), PackedFloat32Array([0.2, 0.15, 0.14]), 4), Transform3D.IDENTITY, PALM_BARK, "paint", MeshBatcher.SHADE)
	kit.put([head[0], head[1]], on, Color(LEAF_DARK.lerp(LEAF_LIGHT, 0.4), 0.6), "foliage", MeshBatcher.FAR)
	kit.put(kit.unit("bush"), Transform3D(Basis.from_scale(Vector3(0.5, 0.4, 0.5)), top - Vector3(0, 0.12, 0)), Color("7d5f35"), "trunk", MeshBatcher.FINE)


## Leaves that go with the trunk they are on (surface.gdshader): their colors say so, and how
## far out they are, `wide` being the furthest (m; 0: it is all one).
static func sways(shape: Array, wide := 0.0) -> Array:
	var colors: PackedColorArray = shape[2]
	for k in colors.size():
		colors[k].a = 0.6 - (0.5 * minf(shape[0][k].length() / wide, 1.0) if wide > 0.0 else 0.0)
	return [shape[0], shape[1], colors] + shape.slice(3)


## A small round crown 1 across, to stand `wide` (m): for a garden and a roof.
static func small_crown(which: int, wide: float) -> Array:
	return CityShapes.keep(["small crown", which % WAYS, wide], func() -> Array: return sways(crown(lobes("round", which % WAYS), LEAF_DARK, LEAF_LIGHT, wide)))


static func _crown_at(name: String) -> Transform3D:
	var kind: Dictionary = KINDS[name]
	return Transform3D(Basis.from_scale(Vector3.ONE * float(kind["wide"])), Vector3(0, kind["at"], 0))


static func _crown_of(name: String, which: int, far := false) -> Array:
	var kind: Dictionary = KINDS[name]
	return sways(crown(lobes(name, which), kind["dark"], kind["light"], kind["wide"], far, blossom_of(name, which)))


## What is on top of it: clear where nothing is.
static func blossom_of(name: String, which: int) -> Color:
	return KINDS[name].get("blossom", Color.TRANSPARENT) if which == WAYS - 1 else Color.TRANSPARENT


# --- The crown ------------------------------------------------------------------------------------------

## The lumps of a crown 1 across: [middle, half as wide, half as high] each.
static func lobes(name: String, which: int) -> Array:
	return CityShapes.keep(["lobes", name, which], _lobes.bind(name, which))


static func _lobes(name: String, which: int) -> Array:
	var own := RandomNumberGenerator.new()
	own.seed = hash([name, which])
	var out := []
	var ring := func(count: int, r: float, low: float, high: float, small: float, large: float, flat: float) -> void:
		var from := own.randf() * TAU
		for k in count:
			var angle := from + TAU * (k + own.randf_range(-0.28, 0.28)) / count
			var size := own.randf_range(small, large)
			var out_by := minf(r * own.randf_range(0.82, 1.12), 0.5 - size * 0.8)
			out.append([Vector3(cos(angle) * out_by, own.randf_range(low, high), sin(angle) * out_by), size, size * flat])
	match name:
		"wide":
			out.append([Vector3(0.04, 0.02, 0), 0.22, 0.09])
			ring.call(6, 0.35, -0.05, 0.02, 0.14, 0.19, 0.55)
			ring.call(2, 0.15, 0.06, 0.1, 0.17, 0.21, 0.5)
		"tall":
			for k in 7:
				var t := k / 6.0
				var round_it := sin(PI * (0.2 + 0.68 * t))
				var angle := k * 2.4 + which
				out.append([Vector3(cos(angle) * 0.17 * round_it, lerpf(-0.52, 0.62, t), sin(angle) * 0.17 * round_it), 0.36 * round_it * own.randf_range(0.88, 1.06), 0.25 * maxf(round_it, 0.75)])
		"loose":
			ring.call(4, 0.33, -0.16, 0.06, 0.15, 0.2, 0.68)
			ring.call(3, 0.17, 0.18, 0.34, 0.15, 0.19, 0.68)
		_:
			out.append([Vector3(own.randf_range(-0.05, 0.05), 0.0, own.randf_range(-0.05, 0.05)), 0.29, 0.23])
			ring.call(5, 0.31, -0.14, 0.05, 0.16, 0.24, 0.78)
			ring.call(3, 0.15, 0.14, 0.26, 0.16, 0.22, 0.8)
	return out


## A crown of such lumps: a dark core, lit as one mass (each normal leans toward straight out of the
## middle), and sprays of leaves round each of them (core/leaves.gd). `wide`: how big it will stand
## there (m), for its leaves are as large on any tree. `far`: as it is from down the street, one
## spray for each lump.
static func crown(all: Array, dark: Color, light: Color, wide: float, far := false, blossom := Color.TRANSPARENT) -> Array:
	var out := [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedVector2Array()]
	if far:
		for lobe: Array in all:
			var at: Vector3 = lobe[0]
			var half: float = (sqrt(lobe[1] * lobe[2]) + 0.075) / Leaves.FILLS * wide
			var up := clampf(0.45 + at.y * 1.5, 0.0, 1.0)
			Leaves.put(out, at, (at * 0.6 + Vector3(0, 0.4, 0)).normalized(), _leaf(dark.lerp(light, up), blossom, up * 0.8), Leaves.AFAR + Leaves.BROAD, half)
		return out
	var unit := CityShapes.ball(6, 3)
	var area := 0.0
	for lobe: Array in all:
		area += lobe[1] * lobe[2]
		for i in range(0, unit[0].size(), 3):
			var points := PackedVector3Array()
			var normals := PackedVector3Array()
			for k in 3:
				var p: Vector3 = unit[0][i + k] * Vector3(lobe[1], lobe[2], lobe[1]) * 1.15 + lobe[0] * 0.85
				points.append(p)
				normals.append((unit[1][i + k] + (p + Vector3(0, 0.15, 0)).normalized()).normalized())
			# (What looks into the crown nobody sees.)
			if (points[2] - points[0]).cross(points[1] - points[0]).normalized().dot(normals[0] + normals[1] + normals[2]) <= 0.2:
				continue
			out[0].append_array(points)
			out[1].append_array(normals)
			for k in 3:
				out[2].append(dark.darkened(0.34))
	out[3].resize(out[0].size())
	var sprays := Leaves.round_about(all, SPRAYS)
	var half := wide * sqrt(area / SPRAYS) * 1.63
	for k in sprays.size():
		var at: Vector3 = sprays[k][0]
		var up := clampf(0.2 + at.y * 0.9 + 0.5 * float(sprays[k][2]), 0.0, 1.0)
		var leaf := dark.lerp(light, clampf(up + 0.12 * sin(k * 4.7), 0.0, 1.0)).darkened(0.3 * (1.0 - up))
		Leaves.put(out, at, sprays[k][1], _leaf(leaf, blossom, up + 0.25 * sin(k * 2.3)), Leaves.BROAD, half * (1.0 + 0.22 * sin(k * 3.1)))
	return out


## In blossom where it is high enough up.
static func _leaf(leaf: Color, blossom: Color, up: float) -> Color:
	return leaf.lerp(Color(blossom, 1.0), 0.85) if blossom.a > 0.0 and up > 0.62 else leaf


# --- The trunk --------------------------------------------------------------------------------------------

## The trunk and its limbs, from the ground up into the crown.
static func _trunk(name: String, which: int, sides: int) -> Array:
	var kind: Dictionary = KINDS[name]
	var own := RandomNumberGenerator.new()
	own.seed = hash(["trunk", name, which])
	var fork: float = kind["fork"]
	var thick: float = kind["thick"]
	var bend := Vector3(own.randf_range(-0.09, 0.09), 0, own.randf_range(-0.09, 0.09))
	var sheet := CityShapes.Sheet.new()
	var parts := Vector3(0, fork, 0) + bend
	_limb(sheet, [Vector3.ZERO, Vector3(0, 0.16, 0), Vector3(0, 0.5, 0) + bend * 0.2, Vector3(0, fork * 0.6, 0) - bend * 0.5, parts], [thick * 1.9, thick * 1.3, thick, thick * 0.88, thick * 0.9], sides)
	# (To the lumps that are furthest apart, each a bow that leaves the trunk upward.)
	var middle := Vector3(0, kind["at"], 0)
	var ends: Array = lobes(name, which).slice(1) if name != "loose" else lobes(name, which)
	var limbs: int = kind["limbs"]
	if name == "tall":
		_limb(sheet, [parts - Vector3(0, 0.1, 0), middle + Vector3(0, float(kind["wide"]) * 0.45, 0)], [thick * 0.85, thick * 0.3], sides - 3)
	for k in limbs:
		var end: Vector3 = middle + (ends[int(float(k) * mini(ends.size(), 6) / limbs)][0] as Vector3) * float(kind["wide"]) * 0.85
		var from := parts - Vector3(0, 0.12 + 0.1 * (k % 2), 0)
		var knee := from.lerp(end, 0.45) + Vector3(0, (end.y - from.y) * 0.16, 0)
		_limb(sheet, [from, knee, end], [thick * 0.66, thick * 0.46, thick * 0.2], sides - 3)
	return sheet.shape()


## A round bar through points, thick as the radii say; its corners run straight along it.
static func _limb(sheet: CityShapes.Sheet, points: Array, radii: Array, sides: int) -> void:
	var whole: Vector3 = (points[-1] - points[0]).normalized()
	var across := whole.cross(Vector3.RIGHT if absf(whole.y) > 0.8 else Vector3.UP).normalized()
	var rings: Array[PackedVector3Array] = []
	var outs: Array[PackedVector3Array] = []
	for i in points.size():
		var along: Vector3 = (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		var side := (across - along * across.dot(along)).normalized()
		var other := side.cross(along)
		var ring := PackedVector3Array()
		var facing := PackedVector3Array()
		for k in sides:
			var n := side * cos(TAU * k / sides) + other * sin(TAU * k / sides)
			ring.append(points[i] + n * float(radii[i]))
			facing.append(n)
		rings.append(ring)
		outs.append(facing)
	for i in points.size() - 1:
		for k in sides:
			var j := (k + 1) % sides
			sheet.quad([rings[i][k], rings[i][j], rings[i + 1][j], rings[i + 1][k]], [outs[i][k], outs[i][j], outs[i + 1][j], outs[i + 1][k]])


## What throws its shade: the lumps a little smaller, and leaves that stick out all round them, or
## the shade would have the straight edges of the few sides of a lump.
static func _shade(name: String, which: int) -> Array:
	var kind: Dictionary = KINDS[name]
	var wide: float = kind["wide"]
	var middle := Vector3(0, kind["at"], 0)
	var all := lobes(name, which)
	var sheet := CityShapes.Sheet.new()
	var fork: float = kind["fork"]
	_limb(sheet, [Vector3.ZERO, Vector3(0, fork, 0), middle], [float(kind["thick"]) * 1.2, float(kind["thick"]), float(kind["thick"]) * 0.6], 4)
	var out := sheet.shape()
	var unit := CityShapes.ball(6, 4)
	for lobe: Array in all:
		var size := Vector3(lobe[1], lobe[2], lobe[1]) * wide * 1.55
		for p: Vector3 in unit[0]:
			out[0].append(middle + (lobe[0] as Vector3) * wide + p * size)
		out[1].append_array(unit[1])
	var leaves := CityShapes.Sheet.new()
	var sprays := Leaves.round_about(all, SPRAYS)
	for k in sprays.size():
		var at: Vector3 = middle + (sprays[k][0] as Vector3) * wide
		var facing := ((sprays[k][1] as Vector3) * 0.5 + Vector3.UP).normalized()
		var long := facing.cross(Vector3(cos(k * 2.4), 0, sin(k * 2.4))).normalized() * 0.42
		var broad := facing.cross(long.normalized()) * 0.2
		leaves.quad([at - long, at + broad, at + long, at - broad], [facing, facing, facing, facing])
	var ragged := leaves.shape()
	out[0].append_array(ragged[0])
	out[1].append_array(ragged[1])
	return [out[0], out[1]]


# --- From across the city ------------------------------------------------------------------------------------

## The same tree in a few triangles: [[which of core/city_far.gd's shapes, where, color]], the most
## of its crown first.
static func from_afar(one: Dictionary) -> Array:
	var size: float = one["size"]
	if one["kind"] == "palm":
		var top: Vector3 = one["top"]
		var high := 2.3 * size
		return [["fronds", Transform3D(Basis(Vector3.UP, one["turn"]) * Basis.from_scale(Vector3(4.9 * size, high, 4.9 * size)), top), LEAF_DARK.lerp(FROND_LIGHT, 0.5)],
			["stem", Transform3D(Basis(Vector3(0.3, 0, 0), top, Vector3(0, 0, 0.3)), Vector3.ZERO), PALM_BARK]]
	var kind: Dictionary = KINDS[one["kind"]]
	var on := Transform3D(Basis(Vector3.UP, one["turn"]).scaled(Vector3.ONE * size), Vector3.ZERO)
	var wide: float = kind["wide"]
	var out := []
	var blossom := blossom_of(one["kind"], one["which"])
	var box: Array = _bounds(one["kind"], one["which"])
	for k in box.size():
		var part: AABB = box[k]
		var leaf := (kind["dark"] as Color).lerp(kind["light"], 0.42 + 0.16 * k)
		if blossom.a > 0.0:
			leaf = leaf.lerp(Color(blossom, 1.0), 0.45)
		out.append(["lump", on * Transform3D(Basis.from_scale(part.size * wide), Vector3(0, kind["at"], 0) + part.get_center() * wide), leaf])
	out.append(["stem", on * Transform3D(Basis.from_scale(Vector3(float(kind["thick"]) * 2.2, kind["at"], float(kind["thick"]) * 2.2)), Vector3.ZERO), BARK])
	return out


## The lumps of a crown in two, the lower ones and those on top of them (a flat one is all one).
static func _bounds(name: String, which: int) -> Array:
	return CityShapes.keep(["bounds", name, which], func() -> Array:
		var parts := [AABB(), AABB()]
		var begun := [false, false]
		for lobe: Array in lobes(name, which):
			var half := Vector3(lobe[1], lobe[2], lobe[1])
			var box := AABB((lobe[0] as Vector3) - half, half * 2.0)
			var k := 1 if (lobe[0] as Vector3).y > 0.1 and name != "wide" else 0
			parts[k] = (parts[k] as AABB).merge(box) if begun[k] else box
			begun[k] = true
		return parts if begun[1] else [parts[0]])
