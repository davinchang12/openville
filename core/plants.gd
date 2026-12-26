extends RefCounted
## What grows on the island (content/base/plants/): each kind of tree as one mesh with one
## material, so a MultiMesh draws a whole patch of wood in one call. A tree's crown is a
## single skin round several lobes, not a heap of balls: every triangle is on the outside,
## and the same crown can be made of 80 triangles or of 1000.
##
## From afar all kinds are one mesh and one draw (`stand_in`): rings one over the other, which
## the shader draws in to the outline its kind has in the file.
##
## A vertex's color is the plant's own color there (linear), and its alpha how far the wind
## blows it about: 0 at the root, 1 at the tip of a leaf. That is on top of how the whole of it
## bends, which goes by how high up it is (core/wind.gdshaderinc).

## The render layer of what grows: from a room with the street out of sight it is not drawn
## (core/rooms.gd). It would be, however short the sight: a square of trees is one draw, and in
## the picture as soon as any corner of it is.
const LAYER := 18

## Where a tree can grow, as core/terrain_tile.gd tells places apart.
const PLACES: Array[String] = ["marsh", "shore", "village", "wood", "edge", "meadow"]

## Rings of a stand-in, corners of each, and how many kinds there is room for.
const RINGS := 8  # (two of the trunk, five of the crown, its tip)
const SIDES := 6
const MOST_KINDS := 16
## A stand-in's color has its kind in it: its alpha is so many of these.
const KIND_STEP := 1.0 / 32.0

## Lobes of a crown: middle, then radius across and up (m, from the crown's own middle).
const ROUND_CROWN := [
	[Vector3(0, -0.1, 0), 1.8, 0.9], [Vector3(0.5, 1.2, -0.2), 1.25, 1.0], [Vector3(-0.7, 0.95, 0.4), 1.2, 0.95],
	[Vector3(1.86, -0.20, 0.38), 1.25, 1.06], [Vector3(0.22, 0.25, 1.89), 1.10, 0.94], [Vector3(-1.73, -0.35, 0.79), 1.30, 1.10],
	[Vector3(-1.28, -0.20, -1.40), 1.25, 1.06], [Vector3(0.93, 0.25, -1.65), 1.10, 0.94],
]
## Wide and low, on limbs that reach further out than the tree is high.
const OAK_CROWN := [
	[Vector3(0, 0.3, 0), 2.6, 1.3], [Vector3(0.7, 1.5, -0.5), 1.7, 1.0], [Vector3(-1.1, 1.3, 0.6), 1.6, 0.95],
	[Vector3(3.3, -0.35, 0.7), 1.7, 1.05], [Vector3(1.0, -0.1, 3.0), 1.65, 1.1], [Vector3(-2.5, -0.5, 2.1), 1.6, 1.0],
	[Vector3(-3.3, -0.1, -0.8), 1.7, 1.15], [Vector3(-0.7, -0.4, -3.2), 1.65, 1.05], [Vector3(2.3, 0.0, -2.2), 1.6, 1.0],
]
const MANGROVE_CROWN := [
	[Vector3(0, 0, 0), 1.7, 0.8], [Vector3(0.3, 0.55, -0.2), 1.4, 0.85], [Vector3(1.67, -0.10, 0.34), 1.20, 0.82],
	[Vector3(0.19, 0.20, 1.69), 1.05, 0.71], [Vector3(-1.55, -0.20, 0.71), 1.15, 0.78], [Vector3(-1.15, -0.10, -1.25), 1.20, 0.82],
	[Vector3(0.84, 0.20, -1.48), 1.05, 0.71],
]
## A steeple of soft shelves.
const CYPRESS_CROWN := [
	[Vector3(0, -2.4, 0), 1.5, 1.0], [Vector3(1.2, -2.7, 0.5), 1.1, 0.7], [Vector3(-1.0, -2.3, -0.8), 1.15, 0.75], [Vector3(-0.4, -2.0, 1.2), 1.05, 0.7],
	[Vector3(0.8, -0.8, -0.6), 1.05, 0.8], [Vector3(-0.8, -0.5, 0.4), 1.05, 0.8], [Vector3(0.1, 0.9, 0.1), 1.05, 1.2], [Vector3(0, 2.6, 0), 0.65, 1.5],
]
const BUSH_CROWN := [
	[Vector3(0, 0, 0), 1.0, 0.95], [Vector3(0.8, -0.2, 0.2), 0.75, 0.8], [Vector3(-0.6, -0.1, 0.6), 0.8, 0.9], [Vector3(-0.3, -0.25, -0.8), 0.8, 0.75], [Vector3(0.3, 0.5, -0.2), 0.7, 0.75],
]
const SAPLING_CROWN := [
	[Vector3(0, 0, 0), 0.7, 0.8], [Vector3(0.35, 0.5, 0.1), 0.5, 0.6], [Vector3(-0.35, 0.1, -0.3), 0.6, 0.6], [Vector3(0.05, 1.0, 0.0), 0.35, 0.55],
]
## Of moss in one place.
const STRANDS := 4
## A pine's clumps: how high up the trunk, how far out, which way (turns), how wide and high.
const PINE_CLUMPS := [
	[6.9, 1.35, 0.05, 1.15, 0.62], [7.6, 1.4, 0.42, 1.2, 0.66], [8.4, 1.2, 0.72, 1.1, 0.64], [9.2, 0.95, 0.18, 1.1, 0.66],
	[9.9, 0.8, 0.55, 1.0, 0.66], [10.7, 0.45, 0.88, 0.95, 0.7], [11.6, 0.05, 0.3, 0.8, 0.8],
]

const SHADER := """
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
//DEFINES

#include "res://core/screen_color.gdshaderinc"
#include "res://core/wind.gdshaderinc"
#ifdef SWAPS
#include "res://core/swaps.gdshaderinc"
#endif

uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
varying vec3 world_pos;
varying vec3 side;
varying float above;  // off the ground (m)

void vertex() {
	vec2 root = MODEL_MATRIX[3].xz;
	side = abs(mat3(MODEL_MATRIX) * NORMAL);
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	above = max(world_pos.y - MODEL_MATRIX[3].y, 0.0);
	vec3 push = bent(root, above) + blown(world_pos, root) * COLOR.a * COLOR.a;
	VERTEX += push * mat3(MODEL_MATRIX) / dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz);
	world_pos += push;
#ifdef SWAPS
	VERTEX *= step(distance(root, eye_now.xz), swaps_at(root));
#endif
}

void fragment() {
	// (Laid on from whichever side it mostly faces: from any other it would be drawn out in lines.)
	vec2 at = side.y > max(side.x, side.z) ? world_pos.xz : side.x > side.z ? world_pos.zy : world_pos.xy;
	float g = texture(grain, at * 0.5).r;
	// (And in clumps, a hand or two across: a crown is not one smooth thing.)
	float clump = texture(grain, at.yx * 0.09).r;
	vec3 color = COLOR.rgb * mix(0.62, 1.3, g) * mix(0.66, 1.26, smoothstep(0.76, 0.96, clump));
	color *= mix(0.42, 1.0, smoothstep(0.1, 1.0, above));  // (its foot is in its own shade: no edge where that begins)
	ALBEDO = to_screen(color);
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
	BACKLIGHT = color * 0.3;
	// (A leaf is lit as part of its crown, whichever side of it you see.)
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
}
"""

## All kinds from afar. VERTEX.x is which corner, VERTEX.y which ring, VERTEX.z 1 in its middle.
const STAND_IN := """
shader_type spatial;
render_mode diffuse_lambert_wrap;

#include "res://core/screen_color.gdshaderinc"
#include "res://core/wind.gdshaderinc"
#include "res://core/swaps.gdshaderinc"

uniform vec4 outline[128];  // of each kind eight rings from the foot up: how wide, how high, in a fold (1)
uniform vec4 bark[16];     // its color, and how far every second corner is drawn in (a palm is a star)
uniform vec4 shaded[16];
uniform vec4 sunny[16];
uniform float reach = 400.0;  // nothing is seen of them beyond this (m)

uniform sampler2D grain : filter_linear_mipmap, repeat_enable;

varying vec3 tint;
varying vec2 on_it;
varying float leafy;

void vertex() {
	int kind = int(COLOR.a * 32.0 + 0.5);
	int ring = int(VERTEX.y + 0.5);
	float corner = VERTEX.x;
	vec2 root = MODEL_MATRIX[3].xz;
	float off = distance(root, eye_now.xz);
	// It comes up out of the ground at the far end, and is gone where the plant itself is.
	float grown = step(swaps_at(root), off) * (1.0 - smoothstep(reach * 0.84, reach, off));
	vec4 at = outline[kind * 8 + ring];
	float leaves = max(step(1.5, float(ring)), VERTEX.z);
	// (Each ring half a corner on from the one below: no edge runs down all of it.)
	float turn = (corner + 0.5 * float(ring) * step(bark[kind].a, 0.0)) * 1.0471976;
	float luck = fract(sin(corner * 12.9898 + float(ring) * 78.233 + root.x * 0.37) * 437.585);
	float wide = at.x * (1.0 - VERTEX.z) * mix(1.0, (0.84 + 0.32 * luck) * (1.0 - bark[kind].a * mod(corner, 2.0)), leaves);
	at.y += (fract(luck * 7.0) - 0.5) * 0.3 * at.x * leaves * (1.0 - VERTEX.z);
	VERTEX = vec3(cos(turn) * wide, at.y, sin(turn) * wide) * grown;
	float high = clamp(float(ring - 2) / 5.0, 0.0, 1.0);
	NORMAL = normalize(vec3(cos(turn) * wide, (high * 1.7 - 0.1 * leaves) * max(at.x, 0.1), sin(turn) * wide));
	tint = mix(bark[kind].rgb, mix(shaded[kind].rgb, sunny[kind].rgb, 0.12 + high * 0.88), leaves) * mix(1.0, 0.72, at.z) * COLOR.rgb;
	vec3 push = bent(root, at.y);
	VERTEX += push * mat3(MODEL_MATRIX) / dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz) * grown;
	leafy = leaves;
	on_it = vec2(abs(corner - 3.0) * at.x + root.x, at.y + root.y);  // (there and back again: no seam)
}

void fragment() {
	// (Clumps of leaves, as the crowns nearer by have them.)
	float clump = smoothstep(0.74, 0.96, texture(grain, on_it * 0.09).r);
	ALBEDO = to_screen(tint * mix(0.92, mix(0.68, 1.22, clump), leafy));
	ROUGHNESS = 0.9;
	SPECULAR = 0.15;
	BACKLIGHT = tint * 0.25;
}
"""

static var _meshes: Dictionary = {}
static var _materials: Dictionary = {}
## Of the region they are of: the kinds of trees by id, and for each of PLACES who grows there.
static var _of := ""
static var _trees: Dictionary = {}
static var _growers: Array[Array] = []
static var _kinds: Array[Grower] = []


## Who may grow in a place, one after the other, and all a tile must know of it (it asks from
## another thread, where nothing may be looked up).
class Grower extends RefCounted:
	var id := ""
	var nth := 0          # as its stand-in's color has it
	var from_afar := true
	var share := 0.0      # of the places it could stand in there
	var stand := Vector2(-2, 2)    # where in the pattern of stands (-1 to 1)
	var height := Vector2(-INF, INF)  # over the sea (m)
	var slope := Vector2(-1, 0.7)
	var size := Vector2.ONE
	var needs := 3.0      # so far from roads, rails and walls (m)
	var shade := 2.0
	var trunk := 0.0      # its radius (m)
	# What of it is in the way (core/trunks.gd), all of it for one as big as it is drawn (m):
	var solid := Vector2.ZERO  # how thick, and up to where; 0: nothing
	var lies := Vector2.ZERO   # a fallen one: from where to where along its x
	var gives := Vector2.ZERO  # one that gives way: how far round it, and what share of its speed it takes a car
	var stone := false
	var under := Vector3.ZERO  # its crown: how wide, where it begins and how high it is widest


## Every kind of tree there is, by id, in the order that counts them.
static func trees() -> Dictionary:
	_read()
	return _trees


## For each of PLACES its growers. The same two arrays for good: they are never added to.
static func growers() -> Array[Array]:
	_read()
	return _growers


## Each kind of tree once, by its `nth`.
static func kinds() -> Array[Grower]:
	_read()
	return _kinds


## The kinds of what grows low, by id (core/undergrowth.gd).
static func covers() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for def: Dictionary in Content.kinds("plants").values():
		if def["kind"] == "cover":
			out.append(def)
	return out


static func _read() -> void:
	if _of == GameState.region_id and not _trees.is_empty():
		return
	_of = GameState.region_id
	_meshes.clear()
	_materials.erase("stand_in")
	var found := {}
	var by_place: Array[Array] = []
	var once: Array[Grower] = []
	for place in PLACES:
		by_place.append([])
	var all := Content.kinds("plants")
	var ids := all.keys()
	ids.sort()  # (whatever order the files come in: the same luck picks the same kind)
	for id: String in ids:
		var def: Dictionary = all[id]
		if def["kind"] != "tree" or found.size() == MOST_KINDS:
			continue
		for how: Dictionary in def["grows"]:
			var one := Grower.new()
			one.id = id
			one.nth = found.size()
			one.from_afar = def.has("outline")
			one.share = how["share"]
			one.stand = _pair(how, "stand", one.stand)
			one.height = _pair(how, "height", one.height)
			one.slope = _pair(how, "slope", one.slope)
			one.size = _pair(def, "size", one.size)
			one.needs = def["needs"]
			one.shade = def["shade"]
			one.trunk = def["trunk"]
			one.solid = _pair(def, "solid", one.solid)
			one.lies = _pair(def, "lies", one.lies)
			one.gives = _pair(def, "gives", one.gives)
			one.stone = def["shape"] == "boulder"
			if def.has("outline") and one.lies == Vector2.ZERO:
				one.under = _crown_of(def["outline"])
			if once.size() == one.nth:
				once.append(one)
			by_place[PLACES.find(how["in"])].append(one)
		found[id] = def
	_trees = found
	_growers = by_place
	_kinds = once


## Of the rings of an outline those of its crown: the widest, the lowest, and the widest's height.
static func _crown_of(rings: Array) -> Vector3:
	var out := Vector3(0.0, rings[2][1], rings[2][1])
	for k in range(2, rings.size()):
		if rings[k][0] > out.x:
			out = Vector3(rings[k][0], out.y, rings[k][1])
	return out


static func _pair(from: Dictionary, key: String, otherwise: Vector2) -> Vector2:
	return Vector2(from[key][0], from[key][1]) if from.has(key) else otherwise


## The plant as it looks from close by, or as its stand-in looks from further off (for a few
## of one kind: a whole country of them is drawn with `stand_in`).
static func mesh(id: String, near: bool) -> ArrayMesh:
	var key := id + ("" if near else "_far")
	if not _meshes.has(key):
		var def: Dictionary = Content.kinds("plants")[id]
		var plant = new()
		if near:
			plant._grow(def, Materials.high_quality)
		else:
			plant._outlined(def)
		_meshes[key] = plant._mesh(material())
	return _meshes[key]


static func material() -> ShaderMaterial:
	return _material("plain", SHADER)


## The same for plants that give way to their stand-ins further off.
static func near_material() -> ShaderMaterial:
	return _material("near", SHADER.replace("//DEFINES", "#define SWAPS"))


static func _material(called: String, code: String) -> ShaderMaterial:
	if not _materials.has(called):
		var made := ShaderMaterial.new()
		made.shader = Shader.new()
		made.shader.code = code
		made.set_shader_parameter("grain", Materials.noise_texture("leaves", 256, 0.09, false))
		_materials[called] = made
	return _materials[called]


static func stand_in_material() -> ShaderMaterial:
	if _materials.has("stand_in"):
		return _materials["stand_in"]
	var outlines := PackedVector4Array()
	var bark := PackedVector4Array()
	var shaded := PackedVector4Array()
	var sunny := PackedVector4Array()
	outlines.resize(MOST_KINDS * RINGS)
	bark.resize(MOST_KINDS)
	shaded.resize(MOST_KINDS)
	sunny.resize(MOST_KINDS)
	var nth := 0
	for def: Dictionary in trees().values():
		var rings: Array = def.get("outline", [])
		for k in rings.size():
			var fold: bool = k > 2 and k < RINGS - 1 and rings[k][0] < rings[k - 1][0] and rings[k][0] < rings[k + 1][0]
			outlines[nth * RINGS + k] = Vector4(rings[k][0], rings[k][1], float(fold), 0.0)
		var barks := _colors_of(def, "bark")
		var leaves := _colors_of(def, "leaf")
		bark[nth] = _four(_shade(barks, 0.5), def.get("star", 0.0))
		shaded[nth] = _four(_shade(leaves, 0.0), 0.0)
		sunny[nth] = _four(_shade(leaves, 1.0), 0.0)
		nth += 1
	var made := _material("stand_in", STAND_IN)
	made.set_shader_parameter("outline", outlines)
	made.set_shader_parameter("bark", bark)
	made.set_shader_parameter("shaded", shaded)
	made.set_shader_parameter("sunny", sunny)
	return made


static func _four(color: Color, more: float) -> Vector4:
	return Vector4(color.r, color.g, color.b, more)


## The one mesh of all stand-ins, for a MultiMesh whose colors say which kind each is.
static func stand_in() -> ArrayMesh:
	if not _meshes.has("stand_in"):
		var all = new()
		all._ringed(func(ring: int, corner: int, middle: bool) -> void: all._point(Vector3(corner, ring, float(middle)), Vector3.UP, Color.WHITE, 1.0))
		var made: ArrayMesh = all._mesh(stand_in_material())
		made.custom_aabb = AABB(Vector3(-5, 0, -5), Vector3(10, 13, 10))
		_meshes["stand_in"] = made
	return _meshes["stand_in"]


static func _colors_of(def: Dictionary, what: String) -> Array:
	return (def[what] as Array).map(func(code: String) -> Color: return Color(code))


var _verts := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()
var _bark: Array = []
var _leaf: Array = []


func _grow(def: Dictionary, fine: bool) -> void:
	_bark = _colors_of(def, "bark") if def.has("bark") else []
	_leaf = _colors_of(def, "leaf")
	match String(def["shape"]):
		"oak":
			_oak(def, fine)
		"round":
			_stem([Vector3.ZERO, Vector3(0.05, 0.5, 0), Vector3(0.12, 2.2, 0.05), Vector3(0, 4.2, 0)], [0.36, 0.23, 0.18, 0.12], 6, _bark, 0.0, 0.2)
			_stem([Vector3(0.1, 2.0, 0), Vector3(1.0, 3.6, 0.4)], [0.12, 0.07], 4, _bark, 0.1, 0.2)
			_stem([Vector3(0.1, 2.3, 0), Vector3(-0.9, 3.8, -0.5)], [0.11, 0.06], 4, _bark, 0.1, 0.2)
			_crown(ROUND_CROWN, Vector3(0, 5.2, 0), 5 if fine else 4, _leaf)
			_sprays(ROUND_CROWN, Vector3(0, 5.2, 0), 170 if fine else 120, _leaf)
		"pine":
			_pine(fine)
		"cypress":
			_cypress(def, fine)
		"palm":
			_palm(fine)
		"sabal":
			_sabal(fine)
		"mangrove":
			for k in 6:
				var out := Vector3(cos(k * TAU / 6 + 0.3), 0, sin(k * TAU / 6 + 0.3))
				_stem([out * 1.5 - Vector3(0, 0.5, 0), out * 0.75 + Vector3(0, 1.1, 0), Vector3(0, 1.6, 0)], [0.07, 0.08, 0.1], 3, _bark, 0.0, 0.05)
			_stem([Vector3(0, 1.4, 0), Vector3(0.1, 2.9, 0)], [0.17, 0.1], 5, _bark, 0.05, 0.2)
			_crown(MANGROVE_CROWN, Vector3(0.1, 3.4, 0), 5 if fine else 4, _leaf)
			_sprays(MANGROVE_CROWN, Vector3(0.1, 3.4, 0), 120 if fine else 90, _leaf)
		"bush":
			_crown(BUSH_CROWN, Vector3(0, 1.0, 0), 3, _leaf)
			_sprays(BUSH_CROWN, Vector3(0, 1.0, 0), 70 if fine else 46, _leaf)
		"sapling":
			_stem([Vector3(0, -0.1, 0), Vector3(0.06, 1.2, 0.03), Vector3(0, 2.4, 0)], [0.06, 0.05, 0.03], 4, _bark, 0.0, 0.35)
			_crown(SAPLING_CROWN, Vector3(0, 2.2, 0), 2, _leaf)
			_sprays(SAPLING_CROWN, Vector3(0, 2.2, 0), 60 if fine else 44, _leaf)
		"snag":
			_snag()
		"log":
			_log()
		"boulder":
			_boulder()
		_:
			_low(String(def["shape"]))


## A trunk as wide as a door that forks low into limbs, and moss hanging from under its crown.
func _oak(def: Dictionary, fine: bool) -> void:
	_stem([Vector3(0, -0.2, 0), Vector3(0.05, 0.45, 0), Vector3(0.1, 1.5, 0.05), Vector3(0.0, 2.3, 0)], [0.78, 0.5, 0.42, 0.4], 7, _bark, 0.0, 0.05)
	for limb: Array in [[0.1, 3.0, 3.4], [0.38, 2.7, 3.7], [0.66, 3.1, 3.3], [0.88, 2.2, 4.1]]:
		var out := Vector3(cos(limb[0] * TAU), 0, sin(limb[0] * TAU))
		_stem([Vector3(0, 1.9, 0), out * limb[1] * 0.5 + Vector3(0, lerpf(1.9, limb[2], 0.7), 0), out * limb[1] + Vector3(0, limb[2], 0)], [0.27, 0.2, 0.1], 4, _bark, 0.02, 0.15)
	_crown(OAK_CROWN, Vector3(0, 4.7, 0), 5, _leaf)
	_sprays(OAK_CROWN, Vector3(0, 4.7, 0), 170 if fine else 140, _leaf)
	_moss(OAK_CROWN, Vector3(0, 4.7, 0), 22 if fine else 17, _colors_of(def, "moss"), 1.0)


## A bare mast, stubs of dead branches on it, and tufted clumps on the ends of the live ones.
func _pine(fine: bool) -> void:
	_stem([Vector3(0, -0.2, 0), Vector3(0.04, 0.5, 0), Vector3(0.12, 6.0, 0.05), Vector3(0, 11.6, 0)], [0.36, 0.25, 0.18, 0.05], 6, _bark, 0.0, 0.3)
	for k in 4:
		var way := Vector3(cos(k * 2.3), 0.25, sin(k * 2.3))
		_stem([Vector3(0.1, 4.2 + k * 0.6, 0), Vector3(0.1, 4.2 + k * 0.6, 0) + way * (0.5 + 0.12 * k)], [0.05, 0.02], 3, _bark, 0.0, 0.05)
	for clump: Array in PINE_CLUMPS:
		var out := Vector3(cos(clump[2] * TAU), 0, sin(clump[2] * TAU))
		var middle: Vector3 = out * clump[1] + Vector3(0.05, clump[0], 0)
		if clump[1] > 0.5:
			_stem([Vector3(0.08, clump[0] - 0.55, 0), middle], [0.07, 0.04], 3, _bark, 0.1, 0.25)
		var lobes := [[Vector3.ZERO, clump[3], clump[4]], [Vector3(clump[3] * 0.45, 0.12, 0.2), clump[3] * 0.66, clump[4] * 0.9], [Vector3(-clump[3] * 0.4, -0.08, -0.3), clump[3] * 0.7, clump[4] * 0.8]]
		_crown(lobes, middle, 2, _leaf)
		_sprays(lobes, middle, 26 if fine else 17, _leaf, 1.5)


## A trunk that spreads into the water like a skirt, its knees round it, feathery shelves to a
## point, and a little moss.
func _cypress(def: Dictionary, fine: bool) -> void:
	_stem([Vector3(0, -0.8, 0), Vector3(0, 0.3, 0), Vector3(0.02, 1.5, 0), Vector3(0.08, 5.0, 0), Vector3(0, 10.8, 0)], [1.15, 0.78, 0.36, 0.26, 0.05], 7, _bark, 0.0, 0.25)
	for k in 5:
		var out := Vector3(cos(k * 1.9 + 0.4), 0, sin(k * 1.9 + 0.4)) * (1.35 + 0.35 * sin(k * 2.7))
		_stem([out - Vector3(0, 0.6, 0), out + Vector3(0, 0.45 + 0.25 * sin(k * 1.3), 0)], [0.17, 0.03], 4, _bark, 0.0, 0.0)
	_crown(CYPRESS_CROWN, Vector3(0, 7.2, 0), 5 if fine else 4, _leaf)
	_sprays(CYPRESS_CROWN, Vector3(0, 7.2, 0), 170 if fine else 120, _leaf, 1.25)
	_moss(CYPRESS_CROWN, Vector3(0, 7.2, 0), 11 if fine else 8, _colors_of(def, "moss"), 0.8)


## A straight trunk and a round head of folded fans, the old ones hanging brown under it.
func _sabal(fine: bool) -> void:
	_stem([Vector3(0, -0.2, 0), Vector3(0.05, 0.4, 0), Vector3(0.12, 2.6, 0), Vector3(0.05, 5.3, 0)], [0.3, 0.21, 0.19, 0.25], 7, _bark, 0.0, 0.2)
	var top := Vector3(0.05, 5.4, 0)
	var fans := 22 if fine else 17
	for k in fans:
		var up := 0.95 - 1.45 * (k + 0.5) / fans
		var turn := k * 2.39996
		var way := Vector3(cos(turn) * sqrt(1.0 - up * up), up, sin(turn) * sqrt(1.0 - up * up))
		_fan(top, way, 0.95, 1.05, 6, _leaf, 0.25 + 0.5 * maxf(up, 0.0))
	for k in 6:
		var way := Vector3(cos(k * 1.05), -1.5, sin(k * 1.05)).normalized()
		_fan(top - Vector3(0, 0.2, 0), way, 0.4, 0.75, 3, [Color("6e5436"), Color("a98d5c")], 0.4)


## A fan on a stalk: `rays` points of a star about its end, folded along the middle.
func _fan(from: Vector3, way: Vector3, stalk: float, wide: float, rays: int, leaf: Array, tone: float) -> void:
	var side := way.cross(Vector3.UP if absf(way.y) < 0.95 else Vector3.RIGHT).normalized()
	var up := side.cross(way).normalized()
	var hand := from + way * stalk + Vector3(0, -0.12 * stalk, 0)
	var facing := (up + way * 0.5 + Vector3.UP * 0.5).normalized()
	var a := _point(from - side * 0.03, facing, _shade(leaf, 0.1), 0.1)
	var b := _point(from + side * 0.03, facing, _shade(leaf, 0.1), 0.1)
	var c := _point(hand, facing, _shade(leaf, tone * 0.6), 0.35)
	_indices.append_array([a, b, c])
	for k in rays:
		var turn := (float(k) + 0.5) / rays * 4.2 - 2.1
		var out := (way * cos(turn) + side * sin(turn)).normalized()
		var long := wide * (1.0 - 0.12 * absf(turn)) * (0.92 + 0.12 * sin(k * 5.1 + from.x))
		var tip := hand + out * long - Vector3(0, 0.22 * long * long, 0)
		var broad := (side * cos(turn) - way * sin(turn)) * long * 0.2
		var p := _point(hand + out * long * 0.5 + broad + up * 0.05, facing, _shade(leaf, tone), 0.5)
		var q := _point(hand + out * long * 0.5 - broad + up * 0.05, facing, _shade(leaf, tone), 0.5)
		var r := _point(tip, facing, _shade(leaf, minf(tone + 0.35, 1.0)), 1.0)
		_indices.append_array([c, p, r, c, r, q])


## Grey and bare, broken off at the top.
func _snag() -> void:
	_stem([Vector3(0, -0.8, 0), Vector3(0.05, 0.4, 0), Vector3(0.2, 3.0, 0.1), Vector3(-0.05, 5.4, 0.05), Vector3(0.2, 7.2, -0.1)], [0.42, 0.26, 0.19, 0.12, 0.02], 6, _bark, 0.0, 0.1)
	for limb: Array in [[2.6, 0.1, 1.5, 1.1], [3.5, 0.45, 1.9, 1.3], [4.4, 0.75, 1.3, 1.2], [5.2, 0.25, 1.0, 0.9], [5.9, 0.6, 0.7, 0.8]]:
		var foot := Vector3(0.1, limb[0], 0.05)
		var out: Vector3 = Vector3(cos(limb[1] * TAU), 0, sin(limb[1] * TAU)) * limb[2]
		var elbow: Vector3 = foot + out * 0.55 + Vector3(0, limb[3] * 0.35, 0)
		_stem([foot, elbow, foot + out + Vector3(0, limb[3], 0)], [0.08, 0.05, 0.012], 4, _bark, 0.0, 0.12)
		_stem([elbow, elbow + out.rotated(Vector3.UP, 0.8) * 0.45 + Vector3(0, 0.1, 0)], [0.04, 0.01], 3, _bark, 0.02, 0.1)


## Fallen long ago: the trunk, what is left of its roots, green along its back.
func _log() -> void:
	var first := _verts.size()
	_stem([Vector3(-2.7, 0.42, 0), Vector3(-2.5, 0.44, 0), Vector3(-0.6, 0.4, 0.12), Vector3(1.4, 0.36, 0.05), Vector3(2.9, 0.28, -0.12), Vector3(2.95, 0.28, -0.12)],
			[0.02, 0.34, 0.3, 0.26, 0.19, 0.01], 7, _bark, 0.0, 0.0)
	for i in range(first, _verts.size()):
		if _normals[i].y > 0.55:
			_colors[i] = _shade(_leaf, 0.35)
			_colors[i].a = 0.0
	for k in 6:
		var way := Vector3(-0.5, cos(k * 1.05 + 0.3), sin(k * 1.05 + 0.3)).normalized()
		_stem([Vector3(-2.45, 0.44, 0), Vector3(-2.45, 0.44, 0) + way * (0.75 + 0.15 * sin(k * 2.1))], [0.11, 0.02], 3, _bark, 0.0, 0.0)
	_stem([Vector3(0.9, 0.5, 0.1), Vector3(1.2, 1.15, 0.5)], [0.09, 0.02], 4, _bark, 0.0, 0.0)


func _boulder() -> void:
	var first := _verts.size()
	_crown([[Vector3(0, 0, 0), 1.0, 0.72], [Vector3(0.45, 0.1, 0.3), 0.75, 0.75], [Vector3(-0.4, -0.05, 0.35), 0.8, 0.55], [Vector3(-0.1, 0.05, -0.5), 0.75, 0.62]], Vector3(0, 0.38, 0), 3, _bark)
	for i in range(first, _verts.size()):
		_colors[i].a = 0.0  # (no wind moves it)


# --- What grows low (core/undergrowth.gd): a few triangles each --------------------------------

func _low(shape: String) -> void:
	match shape:
		"tuft":
			for k in 9:  # (short ones that lie over outside, long ones that stand inside)
				var turn := k * 2.39996 + 0.4 * sin(k * 5.3)
				var out := sqrt((k + 0.5) / 9.0)
				_bent_blade(Vector3(cos(turn), 0, sin(turn)), 0.15 * out, 0.35 - 0.13 * out + 0.05 * sin(k * 2.7), 0.07 + 0.17 * out + 0.04 * sin(k * 1.9), 0.5 + 0.5 * sin(k * 4.1))
		"fan":
			for k in 6:
				var turn := k * 2.39996
				var way := Vector3(cos(turn), 0.75 + 0.3 * sin(k * 1.9), sin(turn)).normalized()
				_fan(Vector3(way.x, 0, way.z) * 0.12, way, 0.42 + 0.12 * sin(k * 2.3), 0.54, 4, _leaf, 0.35 + 0.2 * sin(k * 3.7))
		"fern":
			for k in 8:
				var turn := k * TAU / 8.0 + 0.3 * sin(k * 2.2)
				_arch(Vector3(cos(turn), 0, sin(turn)), 0.62 + 0.12 * sin(k * 1.7), 0.42 + 0.1 * sin(k * 2.9))
		"flowers":
			for k in 5:
				var turn := k * 2.39996
				var foot := Vector3(cos(turn), 0, sin(turn)) * 0.3 * sqrt((k + 0.3) / 5.0)
				var high := 0.34 + 0.14 * sin(k * 2.1)
				var top := foot * 1.25 + Vector3(0, high, 0)
				var stalk := [_leaf[0], _leaf[0]]
				for way: float in [0.0, 1.6]:
					var side := Vector3(cos(way), 0, sin(way)) * 0.018
					_three(foot - side, foot + side, top, Vector3.UP, stalk, 0.4, 0.0, 0.7)
				_three(foot, foot + Vector3(cos(turn + 1.0), 0.6, sin(turn + 1.0)) * 0.16, foot + Vector3(cos(turn + 1.6), 0.4, sin(turn + 1.6)) * 0.15, Vector3.UP, stalk, 0.6, 0.0, 0.3)
				# (A head of four petals about its middle, tilted to the light.)
				var middle := _point(top + Vector3(0, 0.012, 0), Vector3.UP, Color("7a4a1e").srgb_to_linear(), 0.8)
				var rim: Array[int] = []
				for p in 5:
					var a := p * TAU / 5.0 + k
					rim.append(_point(top + Vector3(cos(a) * 0.068, 0.02 + 0.02 * sin(a), sin(a) * 0.068), Vector3.UP, (_leaf[1] as Color).srgb_to_linear(), 0.8))
				for p in 5:
					_indices.append_array([middle, rim[p], rim[(p + 1) % 5]])
		"reeds":
			for k in 9:
				var turn := k * 2.39996
				var out := Vector3(cos(turn), 0, sin(turn))
				var foot := out * 0.34 * sqrt((k + 0.3) / 9.0) - Vector3(0, 0.3, 0)
				_blade(foot, out * (0.12 + 0.1 * sin(k * 1.3)) + Vector3(0, 1.55 + 0.35 * sin(k * 2.2), 0), 0.035, 0.45 + 0.4 * sin(k * 3.3))
			for k in 2:
				var foot := Vector3(0.12 - 0.26 * k, -0.3, 0.08 * k)
				var top := foot + Vector3(0.05, 1.9 + 0.2 * k, 0.04)
				_three(foot - Vector3(0.012, 0, 0), foot + Vector3(0.012, 0, 0), top, Vector3.UP, _leaf, 0.5, 0.0, 0.8)
				_stem([top - Vector3(0, 0.27, 0), top - Vector3(0, 0.08, 0), top], [0.021, 0.021, 0.002], 3, [Color("49301e"), Color("654529")], 0.6, 0.8)
		"stones":
			for one: Array in [[Vector3(0, 0.05, 0), 0.2, 0.15], [Vector3(0.36, 0.03, 0.14), 0.12, 0.1]]:
				var first := _verts.size()
				_crown([[Vector3.ZERO, one[1], one[2]], [Vector3(one[1] * 0.4, 0, one[1] * 0.2), one[1] * 0.75, one[2] * 0.7]], one[0], 1, _leaf)
				for i in range(first, _verts.size()):
					_colors[i].a = 0.0


## A blade of grass that goes up from its foot, `off` its tuft's middle, and bends over: two narrow
## triangles, widest where it bends.
func _bent_blade(out: Vector3, off: float, high: float, over: float, tone: float) -> void:
	var side := Vector3(-out.z, 0, out.x) * 0.021
	var facing := (Vector3.UP * 1.6 + out * 0.5).normalized()
	var bend := out * (off + over * 0.32) + Vector3(0, high * 0.62, 0)
	var foot := _point(out * off, facing, _shade(_leaf, 0.0), 0.0)
	var a := _point(bend - side, facing, _shade(_leaf, 0.3 + 0.4 * tone), 0.5)
	var b := _point(bend + side, facing, _shade(_leaf, 0.3 + 0.4 * tone), 0.5)
	var tip := _point(out * (off + over) + Vector3(0, high * (0.84 + 0.16 * tone), 0), facing, _shade(_leaf, 0.35 + 0.65 * tone), 1.0)
	_indices.append_array([foot, a, b, a, tip, b])


## A straight one, from its foot to its tip.
func _blade(foot: Vector3, up: Vector3, half: float, tone: float) -> void:
	var side := Vector3(-up.z, 0, up.x).normalized() * half
	var facing := (Vector3.UP * 1.6 + Vector3(up.x, 0, up.z).normalized() * 0.5).normalized()
	_three(foot - side, foot + side, foot + up, facing, _leaf, 0.0, 0.0, 1.0, 0.35 + 0.65 * tone)


func _three(a: Vector3, b: Vector3, c: Vector3, facing: Vector3, pair: Array, tone: float, sway: float, sway_top: float, tone_top := -1.0) -> void:
	var low := _shade(pair, tone)
	_indices.append_array([_point(a, facing, low, sway), _point(b, facing, low, sway), _point(c, facing, _shade(pair, tone if tone_top < 0.0 else tone_top), sway_top)])


## A fern's frond: out and over, broad in the middle.
func _arch(out: Vector3, long: float, high: float) -> void:
	var side := Vector3(-out.z, 0, out.x)
	var facing := (Vector3.UP + out * 0.35).normalized()
	var a := _point(Vector3.ZERO, facing, _shade(_leaf, 0.0), 0.0)
	var one := out * long * 0.42 + Vector3(0, high * 0.8, 0)
	var two := out * long * 0.75 + Vector3(0, high * 0.86, 0)
	var b := _point(one + side * 0.1, facing, _shade(_leaf, 0.45), 0.3)
	var c := _point(one - side * 0.1, facing, _shade(_leaf, 0.45), 0.3)
	var d := _point(two + side * 0.075, facing, _shade(_leaf, 0.7), 0.6)
	var e := _point(two - side * 0.075, facing, _shade(_leaf, 0.7), 0.6)
	var f := _point(out * long * 1.05 + Vector3(0, high * 0.5, 0), facing, _shade(_leaf, 1.0), 1.0)
	_indices.append_array([a, b, c, b, d, c, c, d, e, d, f, e])


## Moss from under a crown, all round: in each place a few thin strands, no two as long, that hang
## in a bow, dark where they begin.
func _moss(lobes: Array, middle: Vector3, count: int, moss: Array, long: float) -> void:
	for k in count:
		var turn := k * 2.39996
		var up := -0.18 - 0.3 * fposmod(k * 0.618, 1.0)
		var way := Vector3(cos(turn) * sqrt(1.0 - up * up), up, sin(turn) * sqrt(1.0 - up * up))
		var foot := middle + way * _reach(lobes, way).x * (0.72 + 0.24 * fposmod(k * 0.382, 1.0))
		var side := Vector3(-way.z, 0, way.x).normalized()
		var out := Vector3(way.x, 0.25, way.z).normalized()
		for n in STRANDS:
			var luck := fposmod((k * STRANDS + n) * 0.618, 1.0)
			var hangs := long * (0.35 + 1.25 * luck * luck + 0.3 * fposmod(k * 0.271, 1.0))
			var from := foot + side * (n - 1.5) * 0.085 + out * 0.07 * sin(k * 2.3 + n * 2.1)
			var half := side.rotated(Vector3.UP, sin(k * 1.7 + n * 2.6)) * (0.026 + 0.022 * fposmod(luck * 5.0, 1.0))
			var bow := (side * sin(k * 1.3 + n * 1.9) + out * 0.5 * sin(k * 2.9 + n)) * hangs * 0.11
			var a := _point(from - half * 0.6, out, _shade(moss, 0.0), 0.25)
			var b := _point(from + half * 0.6, out, _shade(moss, 0.0), 0.25)
			var c := _point(from - half + bow - Vector3(0, hangs * 0.5, 0), out, _shade(moss, 0.3 + 0.3 * luck), 0.55)
			var d := _point(from + half + bow - Vector3(0, hangs * 0.56, 0), out, _shade(moss, 0.3 + 0.3 * luck), 0.55)
			var e := _point(from + bow * 0.2 - Vector3(0, hangs, 0), out, _shade(moss, 0.6 + 0.4 * luck), 0.95)
			_indices.append_array([a, b, d, a, d, c, c, d, e])


# --- From afar -----------------------------------------------------------------------------------

## The rings of its outline, as the stand-in's shader draws them in.
func _outlined(def: Dictionary) -> void:
	var barks := _colors_of(def, "bark")
	var leaves := _colors_of(def, "leaf")
	var rings: Array = def["outline"]
	var star: float = def.get("star", 0.0)
	_ringed(func(ring: int, corner: int, middle: bool) -> void:
		var in_leaf := ring > 1 or middle
		var turn := (corner + (0.0 if star > 0.0 else 0.5 * ring)) * TAU / SIDES
		var wide: float = 0.0 if middle else rings[ring][0] * (1.0 - star * (corner % 2) * int(in_leaf))
		var high := clampf((ring - 2) / 5.0, 0.0, 1.0)
		var facing := Vector3(cos(turn) * wide, (high * 1.7 - (0.1 if in_leaf else 0.0)) * maxf(rings[ring][0], 0.1), sin(turn) * wide).normalized()
		_point(Vector3(cos(turn) * wide, rings[ring][1], sin(turn) * wide), facing, _shade(leaves, 0.12 + high * 0.88) if in_leaf else _shade(barks, 0.5), 0.0))


## The net of a stand-in: a trunk of three sides, the crown closed underneath, its rings, its tip.
## `put` adds the point of a ring's corner, or of its middle.
func _ringed(put: Callable) -> void:
	for ring in 2:
		for corner in range(0, SIDES, 2):
			put.call(ring, corner, false)
	_lace(0, 2, SIDES / 2)
	var under := _verts.size()
	put.call(1, 0, true)
	for ring in range(2, RINGS - 1):
		for corner in SIDES:
			put.call(ring, corner, false)
	var tip := _verts.size()
	put.call(RINGS - 1, 0, true)
	_lace(under + 1, RINGS - 3, SIDES)
	for corner in SIDES:
		var next := (corner + 1) % SIDES
		_indices.append_array([under, under + 1 + next, under + 1 + corner, tip - SIDES + corner, tip - SIDES + next, tip])


## Triangles between rings of so many corners, facing out.
func _lace(first: int, rings: int, sides: int) -> void:
	for ring in rings - 1:
		for corner in sides:
			var a := first + ring * sides + corner
			var b := first + ring * sides + (corner + 1) % sides
			_indices.append_array([a, b, a + sides, b, b + sides, a + sides])


## A palm: a trunk that leans and curves, and two tiers of arching fronds, each a rib with
## leaflets to both sides.
func _palm(fine: bool) -> void:
	var steps := 5
	var path: Array = []
	var radii: Array = []
	for s in steps + 1:
		var t := float(s) / steps
		path.append(Vector3(1.15 * pow(t, 1.8), 7.4 * t, 0.15 * sin(t * PI)))
		radii.append(lerpf(0.2, 0.13, t) + 0.14 * pow(1.0 - t, 6.0))
	_stem(path, radii, 6, _bark, 0.0, 0.35)
	var top: Vector3 = path[-1]
	var fronds := 12 if fine else 10
	for k in fronds:
		var upper := k % 2 == 0
		# (An uneven crown: none of the fronds is quite where the next one would expect.)
		var angle := (k + 0.28 * sin(k * 2.4)) * TAU / fronds
		var reach := (3.0 if upper else 3.5) + 0.3 * sin(k * 1.7)
		_frond(top, Vector3(cos(angle), 0, sin(angle)), reach, 1.9 if upper else 0.7, 2.6 if upper else 2.9, 14 if fine else 11)
	if fine:
		for k in 4:
			_crown([[Vector3.ZERO, 0.15, 0.17]], top + Vector3(cos(k * 1.7) * 0.22, -0.22, sin(k * 1.7) * 0.22), 1, _bark)


## One frond from `from` going `out`: up by `rise`, then over and down by `fall`.
func _frond(from: Vector3, out: Vector3, reach: float, rise: float, fall: float, leaflets: int) -> void:
	var side := Vector3(-out.z, 0, out.x)
	var rib := func(s: float) -> Vector3:
		return from + out * reach * (s - 0.14 * s * s) + Vector3.UP * (rise * s * 1.3 - fall * s * s)
	for k in leaflets:
		var s0 := 0.06 + 0.94 * k / leaflets
		var s1 := 0.06 + 0.94 * (k + 1) / leaflets
		var here: Vector3 = rib.call(s0)
		var next: Vector3 = rib.call(s1)
		# Longest a third of the way out, short at the tip; hanging a little.
		var long := 0.88 * pow(sin(PI * (0.2 + 0.72 * s0)), 0.8)
		for way: float in [1.0, -1.0]:
			var tip: Vector3 = here.lerp(next, 0.5) + side * way * long + out * 0.45 * long - Vector3.UP * (0.42 * long)
			var up := (Vector3.UP + side * way * 0.45).normalized()
			var a := _point(here, up, _shade(_leaf, 0.15 + 0.35 * s0), 0.3 + 0.6 * s0)
			var b := _point(next, up, _shade(_leaf, 0.15 + 0.35 * s1), 0.3 + 0.6 * s1)
			var c := _point(tip, up, _shade(_leaf, 0.65 + 0.35 * s1), 0.4 + 0.6 * s1)
			_indices.append_array([a, b, c] if way > 0.0 else [a, c, b])


## A round stem along a path, open at both ends (nobody sees them).
func _stem(path: Array, radii: Array, sides: int, bark: Array, sway_low: float, sway_high: float) -> void:
	var first := _verts.size()
	for r in path.size():
		var t := float(r) / (path.size() - 1)
		for k in sides:
			var out := Vector3(sin(k * TAU / sides), 0, cos(k * TAU / sides))
			_point(path[r] + out * radii[r], out, _shade(bark, t), lerpf(sway_low, sway_high, t * t))
	for r in path.size() - 1:
		for k in sides:
			var a := first + r * sides + k
			var b := first + r * sides + (k + 1) % sides
			_indices.append_array([a, a + sides, b, b, a + sides, b + sides])


## One skin round all the lobes, seen from the crown's middle: in every direction as far
## out as the furthest lobe reaches. 20 triangles times the square of `frequency`. Darker low down and in the folds between two lobes.
func _crown(lobes: Array, middle: Vector3, frequency: int, leaf: Array) -> void:
	var first := _verts.size()
	var known: Dictionary = {}  # direction, rounded -> point
	var low := INF
	var high := -INF
	var fold := PackedFloat32Array()
	for way in _sphere(frequency):
		var key := Vector3i((way * 1000.0).round())
		if not known.has(key):
			var reach := _reach(lobes, way)
			known[key] = _point(way * reach.x, Vector3.ZERO, Color.WHITE, 0.0)
			fold.append(clampf((reach.x - reach.y) / (reach.x * 0.35), 0.0, 1.0))
			low = minf(low, way.y * reach.x)
			high = maxf(high, way.y * reach.x)
		_indices.append(known[key])
	for i in range(_indices.size() - 60 * frequency * frequency, _indices.size(), 3):
		var a := _indices[i]
		var b := _indices[i + 1]
		var c := _indices[i + 2]
		var outward := (_verts[c] - _verts[a]).cross(_verts[b] - _verts[a])
		for at in [a, b, c]:
			_normals[at] += outward
	for i in range(first, _verts.size()):
		var p := _verts[i]
		# (Mostly the surface's own direction, so the lobes show; a little upward, as leaves lie.)
		_normals[i] = (_normals[i].normalized() + p.normalized() * 0.3 + Vector3.UP * 0.25).normalized()
		var light := (p.y - low) / (high - low)
		_colors[i] = _shade(leaf, light * 0.55 + fold[i - first] * 0.45)
		_colors[i].a = 0.25 + 0.35 * light
		_verts[i] = p + middle


## Sprays of leaves that stand out of a crown all round, so that its edge is a tree's and
## not a balloon's: two triangles each, bent along the middle.
func _sprays(lobes: Array, middle: Vector3, count: int, leaf: Array, longer := 1.0) -> void:
	for k in count:
		# (Spread evenly, each a little off its place.)
		var up := 0.97 - 1.4 * (k + 0.5) / count
		var turn := k * 2.39996 + 0.5 * sin(k * 7.3)
		var way := Vector3(cos(turn) * sqrt(1.0 - up * up), up, sin(turn) * sqrt(1.0 - up * up))
		var foot := middle + way * _reach(lobes, way).x * 0.95
		var long := (0.27 + 0.1 * sin(k * 3.1)) * longer
		var out := (way + Vector3(0.3 * sin(k * 5.7), 0.25, 0.3 * cos(k * 4.3))).normalized()
		var side := out.cross(Vector3.UP).normalized().rotated(out, k * 1.9) * long * 0.4 / longer
		var tone := clampf(0.45 + up * 0.35 + 0.25 * sin(k * 9.1), 0.0, 1.0)
		var facing := (way + Vector3(0, 0.3, 0)).normalized()
		var a := _point(foot, facing, _shade(leaf, tone * 0.7), 0.4)
		var b := _point(foot + out * long * 0.45 + side, facing, _shade(leaf, tone), 0.7)
		var c := _point(foot + out * long * 0.45 - side, facing, _shade(leaf, tone), 0.7)
		var d := _point(foot + out * long, facing, _shade(leaf, minf(tone + 0.25, 1.0)), 1.0)
		_indices.append_array([a, b, d, a, d, c])


## How far the lobes reach in a direction, and how far without the one that reaches furthest.
static func _reach(lobes: Array, way: Vector3) -> Vector2:
	var furthest := Vector2.ZERO
	for lobe: Array in lobes:
		var squash := Vector3(1.0 / lobe[1], 1.0 / lobe[2], 1.0 / lobe[1])
		var d := way * squash
		var c: Vector3 = lobe[0] * squash
		var along := d.dot(c) / d.length_squared()
		var inside := along * along - (c.length_squared() - 1.0) / d.length_squared()
		if inside < 0.0:
			continue
		var out := along + sqrt(inside)
		if out > furthest.x:
			furthest = Vector2(out, furthest.x)
		elif out > furthest.y:
			furthest.y = out
	return furthest


## Directions all round, three to a triangle, clockwise from outside: an icosahedron with
## each side cut in `frequency`.
static func _sphere(frequency: int) -> PackedVector3Array:
	var g := (1.0 + sqrt(5.0)) / 2.0
	var p := [Vector3(-1, g, 0), Vector3(1, g, 0), Vector3(-1, -g, 0), Vector3(1, -g, 0), Vector3(0, -1, g), Vector3(0, 1, g),
		Vector3(0, -1, -g), Vector3(0, 1, -g), Vector3(g, 0, -1), Vector3(g, 0, 1), Vector3(-g, 0, -1), Vector3(-g, 0, 1)]
	var out := PackedVector3Array()
	for face: Array in [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
			[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]:
		var a: Vector3 = p[face[0]]
		var u: Vector3 = (p[face[2]] - a) / frequency
		var v: Vector3 = (p[face[1]] - a) / frequency
		for i in frequency:
			for j in frequency - i:
				var here := a + u * i + v * j
				out.append_array([here.normalized(), (here + u).normalized(), (here + v).normalized()])
				if i + j < frequency - 1:
					out.append_array([(here + u).normalized(), (here + u + v).normalized(), (here + v).normalized()])
	return out


static func _shade(pair: Array, amount: float) -> Color:
	return (pair[0] as Color).srgb_to_linear().lerp((pair[1] as Color).srgb_to_linear(), amount)


func _point(at: Vector3, normal: Vector3, color: Color, sway: float) -> int:
	_verts.append(at)
	_normals.append(normal)
	color.a = sway
	_colors.append(color)
	return _verts.size() - 1


func _mesh(look: Material) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	out.surface_set_material(0, look)
	return out
