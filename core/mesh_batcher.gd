extends RefCounted
## Merges many primitive parts into one mesh with one surface per material.
## A whole city block (thousands of parts) becomes one node and a few draw calls.
##
## Parts are "unit" primitives (1 m box, 1 m diameter cylinder/sphere...) placed with a
## transform whose basis carries the size. Materials lay their textures on by position, so
## the merged mesh needs only positions and normals.
##
## A street is colorful, and a material for each color is a draw call for each: put() keeps
## the color in the vertices instead, so everything made of the same stuff is one surface
## however many colors it has. What it glows with at night (a window, a lamp, neon) is kept
## there too. And each part goes in the layers it is needed in:
##   MAIN   seen up to the range given to build_with_far()
##   FINE   small things, only drawn close by (FINE_RANGE)
##   FAR    what stands in for MAIN from further away
##   SHADE  the big masses, drawn only into the shadow map (nothing else casts a shadow)

const MAIN := 0
const FINE := 1
const FAR := 2
const SHADE := 3
## Measured to the middle of the batch, so a block's near side is about 20 m less.
const FINE_RANGE := 75.0

static var _unit: Dictionary = {}

var _surfaces: Dictionary = {}  # Material -> Surface (of add_shape(): {"v": the vertices of each part...}), of MAIN
var _layers: Array[Dictionary] = [_surfaces, {}, {}, {}]
var part_count := 0
## Whether bars and bits that are slight go to FINE by themselves, whatever they are put in.
var sorts := false
## The layers that are asked for (a bit for each): what is for another is not put together
## at all.
var layers := 1 << MAIN | 1 << FINE | 1 << FAR | 1 << SHADE
## About how many vertices a surface may have before the next one is begun; 0 for no end to
## it. Handing one over is a single piece of work, the longer the bigger it is.
var most := 0
## Whether parts are only noted down by put(), for whoever has them put together a few at a time
## (put_noted()): some hundred of a house at once are too long for a picture.
var notes := false

var _noted: Array[Array] = [[], [], [], []]  # by layer
var _next_noted := PackedInt32Array([0, 0, 0, 0])
var _full: Array[Array] = [[], [], [], []]  # by layer: [material, surface] of those
var _built_now: Array[Surface] = [null, null, null, null]  # by layer: the one of Materials.BUILT


## Kinds that look alike in a street are one kind there, and one surface.
const STUFF := {
	"concrete": "paint", "sign": "paint", "wood": "paint", "cloth": "paint", "rubber": "paint",
	"dark": "paint", "skin": "paint", "metal": "plastic", "glass": "window",
}


## How core/built.gdshader and Materials.kind_material() want what a part shines with, in
## Mesh.ARRAY_CUSTOM0: one float with a byte for each of red, green and blue, 255 for twice
## what a color can say. (Four bytes would do too, but the Compatibility renderer reads only
## the first of them.)
const GLOW_FORMAT := Mesh.ARRAY_CUSTOM_R_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
## Which of Materials.BUILT a point is, is in its UV.x, that far below this. (The windows of
## a face count up from zero there: see put_face().)
const MARKED := -1000.0


static func _glow_code(glow: Color) -> float:
	if glow == Color.BLACK:
		return 0.0  # (nearly all there is)
	var code := 0
	for k in 3:
		code += clampi(roundi(glow[k] * 127.5), 0, 255) << (k * 8)
	return code


## The points of one material in one layer. Parts of a color come in runs (the frames of all the
## windows of a house), so what a point has besides its place is written down for a whole run,
## when the next one begins or somebody asks: a street is thousands of parts.
class Surface:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	## Of what is one material (Materials.BUILT) only: the mark or the window, and the code.
	var coded := false
	var uv := PackedVector2Array()
	var glow := PackedFloat32Array()
	## Of what has sprays of leaves on it (core/leaves.gd): those say in their UV what they are.
	var leafy := false

	var _color := Color.WHITE
	var _mark := 0.0
	var _code := 0.0

	func add(shape: Array, xform: Transform3D, color: Color, mark := 0.0, code := 0.0) -> void:
		if color != _color or mark != _mark or code != _code:
			fill()
			_color = color
			_mark = mark
			_code = code
		if shape.size() > 2:
			leafy = leafy or shape.size() > 3 and not coded
			fill()
			if shape[2] is PackedColorArray:
				c.append_array(shape[2])
			elif shape[2] is PackedVector2Array:
				uv.append_array(shape[2])
			if shape.size() > 3:
				if coded:
					glow.append_array(shape[3])
				else:
					uv.append_array(shape[3])
		v.append_array(xform * (shape[0] as PackedVector3Array))
		n.append_array(Transform3D(xform.basis.inverse().transposed(), Vector3.ZERO) * (shape[1] as PackedVector3Array))

	## The run so far, written down. (Whichever a part brought itself is that much ahead.)
	func fill() -> void:
		var points := v.size()
		if c.size() < points:
			var colors := PackedColorArray()
			colors.resize(points - c.size())
			colors.fill(_color)
			c.append_array(colors)
		if leafy and uv.size() < points:
			uv.resize(points)  # (with nothing in it: no spray)
		if not coded:
			return
		if uv.size() < points:
			var marks := PackedVector2Array()
			marks.resize(points - uv.size())
			marks.fill(Vector2(_mark, 0.0))
			uv.append_array(marks)
		if glow.size() < points:
			var codes := PackedFloat32Array()
			codes.resize(points - glow.size())
			codes.fill(_code)
			glow.append_array(codes)


## What a kind is marked with in the one material of Materials.BUILT; above zero: it has a
## material of its own.
static var _marks := {}


static func _mark_of(kind: String) -> float:
	var stuff: String = STUFF.get(kind, kind)
	_marks[kind] = MARKED - Materials.BUILT[stuff] if Materials.BUILT.has(stuff) else 1.0
	return _marks[kind]


## A shape ([vertices, normals], and with colors, and with the UVs of its leaves) of a kind and
## a color in one of the layers. glow: what it shines with at night, for a "window" or a "light"; above 1
## for what is brighter than a sign.
func put(shape: Array, xform: Transform3D, color: Color, kind: String, layer := MAIN, glow := Color.BLACK) -> void:
	if sorts and layer == MAIN:
		if layers & (1 << MAIN | 1 << FINE) == 0:
			return
		if _is_one_wide(shape) and _slight(xform.basis):
			layer = FINE
	if layers & 1 << layer == 0:
		return
	if notes:
		_noted[layer].append([shape, xform, color, kind, glow])
	else:
		_put(shape, xform, color, kind, layer, glow)


## Puts together so many of the parts that were noted down for a layer.
func put_noted(layer: int, many: int) -> void:
	var noted := _noted[layer]
	var until := mini(_next_noted[layer] + many, noted.size())
	for k in range(_next_noted[layer], until):
		var part: Array = noted[k]
		_put(part[0], part[1], part[2], part[3], layer, part[4])
	_next_noted[layer] = until
	if until == noted.size():
		noted.clear()
		_next_noted[layer] = 0


func has_noted(layer: int) -> bool:
	return not _noted[layer].is_empty()


## What was put together for a layer is a mesh somewhere, and not needed here any more.
func forget(layer: int) -> void:
	_layers[layer].clear()
	_full[layer].clear()
	_built_now[layer] = null


func _put(shape: Array, xform: Transform3D, color: Color, kind: String, layer: int, glow: Color) -> void:
	part_count += 1
	if layer == SHADE:
		_surface(Materials.shade_material(), layer, shape[0].size()).add(shape, xform, color)
		return
	var known: Variant = _marks.get(kind)
	var mark: float = known if known != null else _mark_of(kind)
	if mark < 0.0:
		_coded(layer, shape[0].size()).add(shape, xform, color, mark, _glow_code(glow))
	else:
		_surface(Materials.kind_material(STUFF.get(kind, kind)), layer, shape[0].size()).add(shape, xform, color)


## A bar thinner than this (m), or a box no bigger than that any way: from where the small
## things stop being drawn it is a pixel or two.
const THIN := 0.13
const SMALL := 0.6

## The shapes that are 1 m across, so that how big a part is can be told from its transform.
static var _ones: Array[Array] = []


static func one_wide(shape: Array) -> Array:
	_ones.append(shape)
	return shape


static func _is_one_wide(shape: Array) -> bool:
	for one in _ones:
		if is_same(one, shape):
			return true
	return false


static func _slight(size: Basis) -> bool:
	var x := size.x.length()
	var y := size.y.length()
	var z := size.z.length()
	var long := maxf(x, maxf(y, z))
	if y > 2.5 and y == long:
		return false  # (a post: what is on top of it would hang in the air)
	return long < SMALL or x + y + z - long - minf(x, minf(y, z)) < THIN


func takes(layer: int) -> bool:
	return layers & 1 << layer != 0


## The surface of that material that so many vertices more go into.
func _surface(material: Material, layer: int, more: int) -> Surface:
	var surfaces := _layers[layer]
	var surface: Surface = surfaces.get(material)
	if surface != null and most > 0 and surface.v.size() + more > most:
		_full[layer].append([material, surface])
		surfaces.erase(material)
		surface = null
	if surface == null:
		surface = Surface.new()
		surfaces[material] = surface
	return surface


## The same for what is one material (Materials.BUILT), which is nearly everything.
func _coded(layer: int, more: int) -> Surface:
	var surface := _built_now[layer]
	if surface == null or most > 0 and surface.v.size() + more > most:
		surface = _surface(Materials.built_material(), layer, more)
		surface.coded = true
		_built_now[layer] = surface
	return surface


## The code a piece of facade.gdshaderinc's carries: the block it stands on (its number in the
## city, only for what stands in from afar), the look of its windows, and dice of its own.
static func face_code(style: int, own: int, block := 0) -> float:
	return block * 1024 + style * 64 + posmod(own, 64)


## A wall with its windows drawn on it (core/facade.gdshaderinc): a shape of CityShapes.walls().
func put_face(shape: Array, xform: Transform3D, color: Color, style: int, own: int, layer := MAIN) -> void:
	if takes(layer):
		_coded(layer, shape[0].size()).add(shape, xform, color, 0.0, face_code(style, own))


## A lamp of a traffic light: which of the six it is.
func put_signal(shape: Array, xform: Transform3D, color: Color, which: int) -> void:
	if takes(MAIN):
		_coded(MAIN, shape[0].size()).add(shape, xform, color, MARKED - Materials.SIGNAL, which)


## Cloth that flies from a pole at `at`: a shape of core/wind_cloth.gd.
func put_cloth(shape: Array, at: Vector3, color: Color, layer := MAIN) -> void:
	if not takes(layer):
		return
	var marks := PackedVector2Array()
	for out: float in shape[2]:
		marks.append(Vector2(MARKED - Materials.FLIES, out))
	part_count += 1
	_coded(layer, shape[0].size()).add([shape[0], shape[1], marks, shape[3]], Transform3D(Basis.IDENTITY, at), color)


static func unit_arrays(type: String) -> Array:
	if not _unit.has(type):
		var mesh: PrimitiveMesh
		match type:
			"cylinder", "cone":
				var c := CylinderMesh.new()
				c.top_radius = 0.0 if type == "cone" else 0.5
				c.bottom_radius = 0.5
				c.height = 1.0
				c.radial_segments = 12
				c.rings = 1
				mesh = c
			"sphere":
				var s := SphereMesh.new()
				s.radius = 0.5
				s.height = 1.0
				s.radial_segments = 14
				s.rings = 7
				mesh = s
			"prism":
				var prism := PrismMesh.new()
				prism.size = Vector3.ONE
				mesh = prism
			"capsule":
				var cap := CapsuleMesh.new()
				cap.radius = 0.5
				cap.height = 2.0
				cap.radial_segments = 12
				cap.rings = 4
				mesh = cap
			_:
				mesh = BoxMesh.new()
		var arrays := mesh.get_mesh_arrays()
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		# Expand to a non-indexed triangle list once, so appending later is a single
		# native array operation instead of a per-index GDScript loop.
		var ev := PackedVector3Array()
		var en := PackedVector3Array()
		ev.resize(indices.size())
		en.resize(indices.size())
		for i in indices.size():
			ev[i] = verts[indices[i]]
			en[i] = normals[indices[i]]
		_unit[type] = one_wide([ev, en]) if type == "box" else [ev, en]
	return _unit[type]


func add(type: String, xform: Transform3D, material: Material) -> void:
	add_shape(unit_arrays(type), xform, material, (xform.basis.x + xform.basis.y + xform.basis.z).length())


## Any shape of core/shapes.gd ([vertices, normals], three to a triangle), at its own size.
## `across`: how big it is (m); from afar only parts of FAR_MIN_SIZE and up are drawn.
func add_shape(unit: Array, xform: Transform3D, material: Material, across: float) -> void:
	if not _surfaces.has(material):
		_surfaces[material] = {"v": [], "n": [], "size": PackedFloat32Array()}
	var surface: Dictionary = _surfaces[material]
	surface["v"].append(xform * (unit[0] as PackedVector3Array))
	surface["size"].append(across)
	var normal_xform := Transform3D(xform.basis.inverse().transposed(), Vector3.ZERO)
	surface["n"].append(normal_xform * (unit[1] as PackedVector3Array))
	part_count += 1


func is_empty() -> bool:
	return _surfaces.is_empty()


func has_layer(layer: int) -> bool:
	return not _layers[layer].is_empty()


## One mesh holds at most MAX_SURFACES surfaces (a renderer limit); a batch with more
## materials than that gets extra child meshes for the rest.
const MAX_SURFACES := 256


func build(node_name := "Batch", layer := MAIN) -> MeshInstance3D:
	var instance: MeshInstance3D = null
	var mesh := ArrayMesh.new()
	for piece in pieces(layer):
		if mesh.get_surface_count() == MAX_SURFACES:
			instance = _attach(instance, mesh, node_name)
			mesh = ArrayMesh.new()
		add_piece(mesh, piece)
	return _attach(instance, mesh, node_name)


## What a layer's mesh is made of, for whoever hands it over bit by bit: [material, surface].
func pieces(layer: int) -> Array:
	return _full[layer] + _layers[layer].keys().map(func(material: Material) -> Array: return [material, _layers[layer][material]])


static func add_piece(mesh: ArrayMesh, piece: Array) -> void:
	var coded: bool = piece[1] is Surface and piece[1].coded
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arrays(piece[1]), [], {}, GLOW_FORMAT if coded else 0)
	mesh.surface_set_material(mesh.get_surface_count() - 1, piece[0])


static func _arrays(of: Variant) -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	if of is Surface:
		var surface: Surface = of
		surface.fill()
		arrays[Mesh.ARRAY_VERTEX] = surface.v
		arrays[Mesh.ARRAY_NORMAL] = surface.n
		arrays[Mesh.ARRAY_COLOR] = surface.c
		if surface.coded:
			arrays[Mesh.ARRAY_CUSTOM0] = surface.glow
		if surface.coded or surface.leafy:
			arrays[Mesh.ARRAY_TEX_UV] = surface.uv
		return arrays
	# Of add_shape(): in the parts they came in, for build_far().
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	for chunk in of["v"]:
		verts.append_array(chunk)
	for chunk in of["n"]:
		normals.append_array(chunk)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	return arrays


## The first mesh becomes the batch's node; any further mesh is a child of it.
static func _attach(instance: MeshInstance3D, mesh: ArrayMesh, node_name: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	if instance == null:
		node.name = node_name
		return node
	node.name = "%s_%d" % [node_name, instance.get_child_count() + 1]
	instance.add_child(node)
	return instance


## The big parts merged into one surface, colored per vertex with each material's base
## color: a single draw call standing in for the whole batch when it is far away. Parts
## smaller than FAR_MIN_SIZE (trims, cables, letters) are left out.
const FAR_MIN_SIZE := 2.0

func build_far(node_name := "BatchFar") -> MeshInstance3D:
	if not _layers[FAR].is_empty():
		return build(node_name, FAR)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	for material in _surfaces:
		if _surfaces[material] is Surface:
			continue  # (of put(): what is to be seen from afar was put in FAR)
		var color: Color = Materials.color_of(material)
		var start := verts.size()
		var sizes: PackedFloat32Array = _surfaces[material]["size"]
		for k in sizes.size():
			if sizes[k] >= FAR_MIN_SIZE:
				verts.append_array(_surfaces[material]["v"][k])
				normals.append_array(_surfaces[material]["n"][k])
		colors.resize(verts.size())
		for i in range(start, verts.size()):
			colors[i] = color
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	if not verts.is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, _far_material())
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	return instance


## A detailed mesh up close and the plain stand-in beyond `detail_range` meters; with the
## small things in FINE only close by, and shadows cast by SHADE alone when it has anything.
## How far a mesh is, is how far the middle of its box is: all of them get the same box, or
## there are places from where neither the detail nor the stand-in shows.
func build_with_far(node_name: String, detail_range: float) -> Node3D:
	var root := Node3D.new()
	root.name = node_name
	var near := build("Detail")
	var far := build_far("Far")
	far.visibility_range_begin = detail_range
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var parts: Array[MeshInstance3D] = [near]
	if not _layers[FINE].is_empty():
		var fine := build("Fine", FINE)
		fine.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parts.append(fine)
	if not _layers[SHADE].is_empty():
		for part in [near] + near.get_children():
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var shade := build("Shade", SHADE)
		shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		parts.append(shade)
	parts.append(far)
	var box := near.mesh.get_aabb()
	for part in parts:
		box = box.merge(part.mesh.get_aabb())
	for part in parts:
		for mesh in [part] + part.get_children():
			mesh.custom_aabb = box
			if part != far:
				mesh.visibility_range_end = FINE_RANGE if part.name == "Fine" else detail_range
		root.add_child(part)
	return root


static var _shared_far_material: StandardMaterial3D

static func _far_material() -> StandardMaterial3D:
	if _shared_far_material == null:
		_shared_far_material = StandardMaterial3D.new()
		_shared_far_material.vertex_color_use_as_albedo = true
		_shared_far_material.vertex_color_is_srgb = true  # (or the far city is paler than the near)
		_shared_far_material.roughness = 0.9
	return _shared_far_material
