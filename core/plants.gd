extends RefCounted
## What grows on the island (content/base/plants/): each kind of tree as one mesh with one
## material, so a MultiMesh draws a whole patch of wood in one call. A tree's crown is a few
## lobes at the ends of its limbs: one small dark core for all of them, and round each its
## sprays of leaves, which turn to the eye (core/leaves.gd). So its edge is leaves and not a
## skin, and the sky is seen between them.
##
## From afar all kinds are one mesh and one draw (`stand_in`): a stem, and for each lobe of the
## crown (`_lobes_of`) one spray as large as the lobe. It is the same tree with less to it.
##
## A vertex's color is the plant's own color there (linear), and its alpha how far the wind
## blows it about: 0 at the root, 1 at the tip of a leaf. That is on top of how the whole of it
## bends, which goes by how high up it is (core/wind.gdshaderinc).

const Leaves := preload("res://core/leaves.gd")

## The render layer of what grows: from a room with the street out of sight it is not drawn
## (core/rooms.gd). It would be, however short the sight: a square of trees is one draw, and in
## the picture as soon as any corner of it is.
const LAYER := 18

## Where a tree can grow, as core/terrain_tile.gd tells places apart.
const PLACES: Array[String] = ["marsh", "shore", "village", "wood", "edge", "meadow"]

## How many kinds there is room for, how many sprays a stand-in has, and how many sides its stem.
const MOST_KINDS := 16
const MOST_LOBES := 12
const SIDES := 4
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
	[Vector3(0.75, -1.0, -0.6), 0.95, 0.6], [Vector3(-0.8, -0.6, 0.4), 0.9, 0.6], [Vector3(0.35, 0.3, 0.55), 0.75, 0.6], [Vector3(-0.3, 1.0, -0.4), 0.7, 0.65],
	[Vector3(0.1, 0.4, 0.0), 0.8, 1.2], [Vector3(0, 2.5, 0), 0.5, 1.35],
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

## How each is covered: where its lobes are (from its own middle), where that is (m), with which
## leaves, about how many sprays, how far each reaches (m), and how many sides the core has
## (20 times the square of that).
const CROWNS := {
	"oak": {"lobes": OAK_CROWN, "middle": Vector3(0, 4.7, 0), "leaves": Leaves.SMALL, "sprays": 136, "half": 0.58, "core": 3},
	"round": {"lobes": ROUND_CROWN, "middle": Vector3(0, 5.2, 0), "leaves": Leaves.BROAD, "sprays": 100, "half": 0.52, "core": 3},
	"mangrove": {"lobes": MANGROVE_CROWN, "middle": Vector3(0.1, 3.4, 0), "leaves": Leaves.BROAD, "sprays": 84, "half": 0.45, "core": 2},
	"cypress": {"lobes": CYPRESS_CROWN, "middle": Vector3(0, 7.2, 0), "leaves": Leaves.FEATHERS, "sprays": 124, "half": 0.64, "core": 3},
	"bush": {"lobes": BUSH_CROWN, "middle": Vector3(0, 1.0, 0), "leaves": Leaves.SMALL, "sprays": 46, "half": 0.37, "core": 2},
	"sapling": {"lobes": SAPLING_CROWN, "middle": Vector3(0, 2.2, 0), "leaves": Leaves.BROAD, "sprays": 18, "half": 0.35, "core": 1},
}
## A core is so much smaller than the crown, and so dark.
const CORE := 0.62
const CORE_DARK := 0.6
## From afar, by shape: how thick the stem is below and above, how high its flare goes and how high
## it is, and how far to the side it ends (m).
const STEMS := {
	"oak": [0.72, 0.4, 0.5, 3.4, 0.0], "round": [0.36, 0.16, 0.5, 4.8, 0.0], "mangrove": [0.75, 0.15, 1.3, 3.2, 0.0],
	"cypress": [1.05, 0.22, 1.4, 9.0, 0.0], "bush": [0.1, 0.05, 0.2, 0.8, 0.0], "sapling": [0.07, 0.04, 0.6, 2.2, 0.0],
	"pine": [0.34, 0.12, 0.6, 11.4, 0.0], "palm": [0.32, 0.14, 3.6, 7.3, 1.1], "sabal": [0.29, 0.2, 0.5, 5.3, 0.05],
	"snag": [0.36, 0.05, 2.6, 7.0, 0.1], "boulder": [1.2, 0.62, 0.7, 1.15, 0.0],
}

const SHADER := """
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, world_vertex_coords/*LIT*/;
//DEFINES

#include "res://core/screen_color.gdshaderinc"
#include "res://core/wind.gdshaderinc"
#include "res://core/leaves.gdshaderinc"
#ifdef SWAPS
#include "res://core/swaps.gdshaderinc"
#endif

varying float above;  // off the ground (m)
varying float cut;

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	vec3 middle = VERTEX;
	above = max(middle.y - foot.y, 0.0);
	VERTEX += bent(foot.xz, above) + blown(middle, foot.xz) * COLOR.a * COLOR.a;
	float steps = floor(UV.y);
	UV.y -= steps;
	if (steps > 0.0) {
		float luck = fract(dot(middle, vec3(0.731, 0.417, 0.379)));
		VERTEX += drawn_out(UV, steps * 0.0625 * length(MODEL_MATRIX[0].xyz), luck, VERTEX, normalize(NORMAL), CAMERA_POSITION_WORLD);
	}
	ROUGHNESS = 0.85;
	cut = UV.y < 0.5 ? cut_at(distance(middle, CAMERA_POSITION_WORLD)) : -1.0;  // (there are no holes in bark)
#ifdef SWAPS
	VERTEX = mix(foot, VERTEX, step(distance(foot.xz, eye_now.xz), swaps_at(foot.xz)));
#endif
}

void fragment() {
	vec2 leaf = texture(leaves, UV).rg;
	if (leaf.g < cut) {
		discard;
	}
	vec3 color = COLOR.rgb * leaf_light(leaf.r);
	color *= mix(0.42, 1.0, smoothstep(0.1, 1.0, above));  // (its foot is in its own shade: no edge where that begins)
	ALBEDO = to_screen(color);
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
	BACKLIGHT = color * 0.3;
	// (A leaf is lit as part of its crown, whichever side of it you see.)
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
}
"""

## All kinds from afar. UV2 says which lobe a spray is (and -1), or which corner of the stem, in
## which of its three rings.
const STAND_IN := """
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, world_vertex_coords/*LIT*/;

#include "res://core/screen_color.gdshaderinc"
#include "res://core/wind.gdshaderinc"
#include "res://core/swaps.gdshaderinc"
#include "res://core/leaves.gdshaderinc"

uniform vec4 lobe_at[192];    // twelve of each kind: its middle (m), and which picture of leaves
uniform vec4 lobe_wide[192];  // how far it reaches across and up (m; 0: there is none), how light it is, 1 where its tips point out of the crown
uniform vec4 stem[16];        // how thick below and above, how high up its flare goes, and it (m)
uniform vec4 bark[16];        // its color, and how far to the side it ends (m)
uniform vec4 shaded[16];
uniform vec4 sunny[16];
uniform float reach = 400.0;  // nothing is seen of them beyond this (m)

varying vec3 tint;
varying float cut;

void vertex() {
	int kind = int(COLOR.a * 32.0 + 0.5);
	vec3 foot = MODEL_MATRIX[3].xyz;
	float off = distance(foot.xz, eye_now.xz);
	// It comes up out of the ground at the far end, and is gone where the plant itself is.
	float grown = step(swaps_at(foot.xz), off) * (1.0 - smoothstep(reach * 0.84, reach, off));
	mat3 stands = mat3(MODEL_MATRIX) * grown;
	if (UV2.y < 0.0) {
		vec4 lobe = lobe_at[kind * 12 + int(UV2.x + 0.5)];
		vec4 wide = lobe_wide[kind * 12 + int(UV2.x + 0.5)];
		vec3 middle = foot + stands * lobe.xyz + bent(foot.xz, lobe.y);
		vec3 out_to = normalize(mat3(MODEL_MATRIX) * vec3(lobe.x, 0.05, lobe.z));
		vec3 way = normalize(middle - CAMERA_POSITION_WORLD);
		float luck = fract(UV2.x * 0.618 + foot.x * 0.37 + foot.z * 0.53);
		vec2 corner = vec2(UV.x < 0.0625 ? -1.0 : 1.0, UV.y < 1.25 ? 1.0 : -1.0);
		corner.x *= luck < 0.5 ? -1.0 : 1.0;
		vec3 up = mix(vec3(0.0, 1.0, 0.0), out_to, wide.w);
		up = normalize(up - way * dot(up, way) + vec3(0.001));
		vec3 right = cross(way, up);
		float turn = (fract(luck * 7.0) - 0.5) * 0.5 * (1.0 - wide.w);
		corner = vec2(corner.x * cos(turn) - corner.y * sin(turn), corner.x * sin(turn) + corner.y * cos(turn));
		// (From above a lobe is as deep as it is wide. A bush that was run down is pressed flat.)
		wide.y *= length(MODEL_MATRIX[1].xyz) / length(MODEL_MATRIX[0].xyz);
		vec3 to = right * corner.x * wide.x + up * corner.y * mix(wide.y, max(wide.x, wide.y), abs(way.y));
		// (Its leaves are round it, not in its middle: they stand before the stem.)
		VERTEX = middle + (to - way * wide.x * 0.55) * length(MODEL_MATRIX[0].xyz) * grown;
		NORMAL = normalize(out_to * 0.6 + to / max(wide.x, 0.1) * 0.7 - way * 0.2 + vec3(0.0, 0.3, 0.0));
		tint = mix(shaded[kind].rgb, sunny[kind].rgb, clamp(wide.z + corner.y * 0.2 * (1.0 - wide.w), 0.0, 1.0)) * (0.72 + 0.28 * wide.z);
		UV = vec2(UV.x + lobe.w * 0.125, UV.y - 1.0);
		cut = cut_at(off);
	} else {
		vec4 how = stem[kind];
		float high = UV2.y < 0.5 ? -0.1 : UV2.y < 1.5 ? how.z : how.w;
		float thick = UV2.y < 0.5 ? how.x : UV2.y < 1.5 ? mix(how.y, how.x, 0.3) : how.y;
		float turn = UV2.x * 1.5707963;
		vec3 out_to = vec3(cos(turn), 0.0, sin(turn));
		float aside = high / how.w;
		vec3 at = out_to * thick + vec3(bark[kind].a * aside * abs(aside), high, 0.0);
		VERTEX = foot + stands * at + bent(foot.xz, max(high, 0.0)) * grown;
		NORMAL = normalize(mat3(MODEL_MATRIX) * (out_to + vec3(0.0, 0.2, 0.0)));
		tint = bark[kind].rgb * mix(0.55, 1.0, smoothstep(0.0, 1.2, high));
		cut = -1.0;
	}
	tint *= COLOR.rgb;
	ROUGHNESS = 0.9;
}

void fragment() {
	vec2 leaf = texture(leaves, UV).rg;
	if (leaf.g < cut) {
		discard;
	}
	vec3 color = tint * leaf_light(leaf.r);
	ALBEDO = to_screen(color);
	ROUGHNESS = 0.9;
	SPECULAR = 0.15;
	BACKLIGHT = color * 0.3;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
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
			plant._from_afar(def)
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
		# (A spray is lit as one thing: on phones that is worked out for its corners, not for every
		# pixel of it. Not where shadows fall into the crowns.)
		var by_corner := RenderingServer.get_current_rendering_method() == "gl_compatibility"
		made.shader.code = code.replace("/*LIT*/", ", vertex_lighting, specular_disabled" if by_corner else "")
		made.set_shader_parameter("leaves", Leaves.sheet())
		_materials[called] = made
	return _materials[called]


static func stand_in_material() -> ShaderMaterial:
	if _materials.has("stand_in"):
		return _materials["stand_in"]
	var places := PackedVector4Array()
	var wides := PackedVector4Array()
	var stem := PackedVector4Array()
	var bark := PackedVector4Array()
	var shaded := PackedVector4Array()
	var sunny := PackedVector4Array()
	places.resize(MOST_KINDS * MOST_LOBES)
	wides.resize(MOST_KINDS * MOST_LOBES)
	stem.resize(MOST_KINDS)
	bark.resize(MOST_KINDS)
	shaded.resize(MOST_KINDS)
	sunny.resize(MOST_KINDS)
	var nth := 0
	for def: Dictionary in trees().values():
		var lobes := _lobes_of(def)
		for k in lobes.size():
			var at: Vector3 = lobes[k][0]
			places[nth * MOST_LOBES + k] = Vector4(at.x, at.y, at.z, lobes[k][3])
			wides[nth * MOST_LOBES + k] = Vector4(lobes[k][1], lobes[k][2], lobes[k][4], lobes[k][5])
		var stands: Array = STEMS.get(def["shape"], [0.0, 0.0, 0.1, 0.1, 0.0])
		stem[nth] = Vector4(stands[0], stands[1], stands[2], stands[3])
		bark[nth] = _four(_shade(_colors_of(def, "bark"), 0.5), stands[4])
		shaded[nth] = _four(_shade(_colors_of(def, "leaf"), 0.0), 0.0)
		sunny[nth] = _four(_shade(_colors_of(def, "leaf"), 1.0), 0.0)
		nth += 1
	var made := _material("stand_in", STAND_IN)
	made.set_shader_parameter("lobe_at", places)
	made.set_shader_parameter("lobe_wide", wides)
	made.set_shader_parameter("stem", stem)
	made.set_shader_parameter("bark", bark)
	made.set_shader_parameter("shaded", shaded)
	made.set_shader_parameter("sunny", sunny)
	return made


## What of a crown is seen from afar, MOST_LOBES at most: [middle (m, from the plant's foot), how far
## it reaches across and up (m), which leaves, how light it is (0 to 1), 1 where its tips point out of
## the crown] each.
static func _lobes_of(def: Dictionary) -> Array[Array]:
	var out: Array[Array] = []
	var shape := String(def["shape"])
	match shape:
		"pine":
			for clump: Array in PINE_CLUMPS:
				var turn: float = clump[2] * TAU
				out.append([Vector3(cos(turn) * clump[1] + 0.05, clump[0], sin(turn) * clump[1]), clump[3] * 1.24, clump[4] * 1.46, Leaves.AFAR + Leaves.SMALL, _pine_light(clump) * 0.85, 0.0])
		"palm":
			for k in 10:
				var way := Vector3(cos(k * TAU / 10.0), 0, sin(k * TAU / 10.0))
				var upper := k % 2 == 0
				out.append([Vector3(1.15, 7.5 if upper else 6.9, 0) + way * 1.75, 1.0, 1.9, Leaves.FEATHERS, 0.75 if upper else 0.4, 1.0])
		"sabal":
			for k in 9:
				var up := 0.8 - 1.2 * (k + 0.5) / 9.0
				var way := Vector3(cos(k * 2.4) * sqrt(1.0 - up * up), up, sin(k * 2.4) * sqrt(1.0 - up * up))
				out.append([Vector3(0.05, 5.5, 0) + way * 1.3, 0.68, 1.25, Leaves.FEATHERS, 0.4 + 0.3 * up, 1.0])
		"snag":
			out.append([Vector3(0.05, 4.8, 0), 1.9, 2.6, Leaves.TWIGS, 0.4, 0.0])
		_:
			if CROWNS.has(shape):
				var crown: Dictionary = CROWNS[shape]
				var low := INF
				var high := -INF
				for lobe: Array in crown["lobes"]:
					low = minf(low, lobe[0].y)
					high = maxf(high, lobe[0].y)
				for lobe: Array in crown["lobes"]:
					var more: float = crown["half"] * 0.7
					out.append([crown["middle"] + lobe[0], (lobe[1] * 0.9 + more) / Leaves.FILLS, (lobe[2] * 0.9 + more) / Leaves.FILLS, Leaves.AFAR + int(crown["leaves"]), 0.25 + 0.45 * (lobe[0].y - low) / maxf(high - low, 0.1), 0.0])
	return out


static func _four(color: Color, more: float) -> Vector4:
	return Vector4(color.r, color.g, color.b, more)


## The one mesh of all stand-ins, for a MultiMesh whose colors say which kind each is.
static func stand_in() -> ArrayMesh:
	if not _meshes.has("stand_in"):
		var all = new()
		var made: ArrayMesh = all._of_every_kind()
		made.custom_aabb = AABB(Vector3(-6, 0, -6), Vector3(12, 13, 12))
		_meshes["stand_in"] = made
	return _meshes["stand_in"]


static func _colors_of(def: Dictionary, what: String) -> Array:
	return (def[what] as Array).map(func(code: String) -> Color: return Color(code))


var _verts := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()
var _uvs := PackedVector2Array()
var _second := PackedVector2Array()  # (of the stand-ins alone: UV2)
var _spread := AABB()  # what the sprays reach once they are drawn out
var _strip := Leaves.FURROWED
var _bark: Array = []
var _leaf: Array = []


func _grow(def: Dictionary, fine: bool) -> void:
	_bark = _colors_of(def, "bark") if def.has("bark") else []
	_leaf = _colors_of(def, "leaf")
	match String(def["shape"]):
		"oak":
			_oak(def, fine)
		"round":
			_stem([Vector3.ZERO, Vector3(0.05, 0.5, 0), Vector3(0.12, 2.2, 0.05), Vector3(0.0, 4.6, 0)], [0.38, 0.23, 0.18, 0.1], 7, _bark, 0.0, 0.2)
			_limbs("round", Vector3(0.1, 2.3, 0.02), 0.11)
			_canopy("round", fine)
		"pine":
			_pine(fine)
		"cypress":
			_cypress(def, fine)
		"palm":
			_strip = Leaves.RINGED
			_palm(fine)
		"sabal":
			_strip = Leaves.RINGED
			_sabal(fine)
		"mangrove":
			for k in 6:
				var out := Vector3(cos(k * TAU / 6 + 0.3), 0, sin(k * TAU / 6 + 0.3))
				_stem([out * 1.5 - Vector3(0, 0.5, 0), out * 0.75 + Vector3(0, 1.1, 0), Vector3(0, 1.6, 0)], [0.07, 0.08, 0.1], 3, _bark, 0.0, 0.05)
			_stem([Vector3(0, 1.4, 0), Vector3(0.1, 2.9, 0)], [0.17, 0.1], 5, _bark, 0.05, 0.2)
			_limbs("mangrove", Vector3(0.05, 2.2, 0), 0.08)
			_canopy("mangrove", fine)
		"bush":
			for k in 4:
				var way := Vector3(cos(k * 1.9), 1.3, sin(k * 1.9)).normalized()
				_stem([Vector3.ZERO, way * 1.0], [0.05, 0.02], 3, _bark, 0.0, 0.1)
			_canopy("bush", fine)
		"sapling":
			_stem([Vector3(0, -0.1, 0), Vector3(0.06, 1.2, 0.03), Vector3(0, 2.4, 0)], [0.06, 0.05, 0.03], 4, _bark, 0.0, 0.35)
			_canopy("sapling", fine)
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
		_stem([Vector3(0, 1.9, 0), out * limb[1] * 0.5 + Vector3(0, lerpf(1.9, limb[2], 0.7), 0), out * limb[1] + Vector3(0, limb[2], 0)], [0.27, 0.2, 0.1], 5, _bark, 0.02, 0.15)
		# (Each parts again, up into the leaves.)
		var fork: Vector3 = out * limb[1] * 0.55 + Vector3(0, lerpf(1.9, limb[2], 0.74), 0)
		_stem([fork, fork + out.rotated(Vector3.UP, 0.9) * 1.1 + Vector3(0, 1.2, 0)], [0.13, 0.05], 3, _bark, 0.05, 0.2)
	_canopy("oak", fine)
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
		var light := _pine_light(clump)
		_covered(lobes, middle, 1, Leaves.NEEDLES, 13 if fine else 10, 0.62, light - 0.16, light + 0.24)


## How light a clump of a pine is (0 to 1): from near as from afar.
static func _pine_light(clump: Array) -> float:
	return clampf((clump[0] - 6.5) / 7.5, 0.05, 0.65)


## A trunk that spreads into the water like a skirt, its knees round it, feathery shelves to a
## point, and a little moss.
func _cypress(def: Dictionary, fine: bool) -> void:
	_stem([Vector3(0, -0.8, 0), Vector3(0, 0.3, 0), Vector3(0.02, 1.5, 0), Vector3(0.08, 5.0, 0), Vector3(0, 10.8, 0)], [1.15, 0.78, 0.36, 0.26, 0.05], 7, _bark, 0.0, 0.25)
	for k in 5:
		var out := Vector3(cos(k * 1.9 + 0.4), 0, sin(k * 1.9 + 0.4)) * (1.35 + 0.35 * sin(k * 2.7))
		_stem([out - Vector3(0, 0.6, 0), out + Vector3(0, 0.45 + 0.25 * sin(k * 1.3), 0)], [0.17, 0.03], 4, _bark, 0.0, 0.0)
	_canopy("cypress", fine)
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
	for limb: Array in [[2.6, 0.1, 1.5, 1.1], [3.1, 0.6, 1.6, 1.5], [3.6, 0.38, 1.8, 1.4], [4.2, 0.85, 1.4, 1.3], [4.7, 0.16, 1.2, 1.4], [5.2, 0.55, 1.0, 1.2], [5.9, 0.95, 0.7, 0.9]]:
		var foot := Vector3(0.1, limb[0], 0.05)
		var out: Vector3 = Vector3(cos(limb[1] * TAU), 0, sin(limb[1] * TAU)) * limb[2]
		var elbow: Vector3 = foot + out * 0.55 + Vector3(0, limb[3] * 0.35, 0)
		_stem([foot, elbow, foot + out + Vector3(0, limb[3], 0)], [0.08, 0.05, 0.012], 4, _bark, 0.0, 0.12)
		for fork: float in [-0.9, 0.8]:
			var from := elbow.lerp(foot + out + Vector3(0, limb[3], 0), 0.1 if fork < 0.0 else 0.45)
			_stem([from, from + out.rotated(Vector3.UP, fork) * 0.42 + Vector3(0, 0.55, 0)], [0.04, 0.01], 3, _bark, 0.02, 0.1)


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
		var way := (_verts[i] - Vector3(0, 0.38, 0)).normalized()
		_uvs[i] = Vector2(absf(atan2(way.z, way.x)) / TAU, lerpf(Leaves.RINGED.x, Leaves.RINGED.y, 0.5 + 0.5 * way.y))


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

## One alone as it is from afar: what the stand-ins' shader draws out, laid down here.
func _from_afar(def: Dictionary) -> void:
	_bark = _colors_of(def, "bark") if def.has("bark") else []
	_leaf = _colors_of(def, "leaf")
	if not CROWNS.has(def["shape"]) and _lobes_of(def).is_empty():
		_grow(def, false)
		return
	var how: Array = STEMS[def["shape"]]
	var lean := Vector3(how[4], 0, 0)
	_stem([Vector3.ZERO, lean * pow(how[2] / how[3], 2.0) + Vector3(0, how[2], 0), lean + Vector3(0, how[3], 0)], [how[0], lerpf(how[1], how[0], 0.3), how[1]], SIDES, _bark, 0.0, 0.0)
	for lobe: Array in _lobes_of(def):
		var out: Vector3 = Vector3(lobe[0].x, 0.4, lobe[0].z).normalized()
		_spray(lobe[0], out, _shade(_leaf, lobe[4]) * (0.72 + 0.28 * float(lobe[4])), 0.0, lobe[3], sqrt(float(lobe[1]) * float(lobe[2])))


## The stand-in of all kinds: a stem's corners and as many sprays as any has, all in one point.
func _of_every_kind() -> ArrayMesh:
	for ring in 3:
		for corner in SIDES:
			_point(Vector3.ZERO, Vector3.UP, Color.WHITE, 1.0, Vector2(0.1 * (corner % 2), lerpf(Leaves.FURROWED.x, Leaves.FURROWED.y, ring % 2)))
			_second.append(Vector2(corner, ring))
	_lace(0, 3, SIDES)
	_indices.append_array([SIDES * 2, SIDES * 2 + 2, SIDES * 2 + 1, SIDES * 2, SIDES * 2 + 3, SIDES * 2 + 2])
	for k in MOST_LOBES:
		_spray(Vector3.ZERO, Vector3.UP, Color.WHITE, 1.0, 0, Leaves.STEP)
		for corner in 4:
			_second.append(Vector2(k, -1.0))
	return _mesh(stand_in_material())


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
	# (Its bark goes half way round and back again: no seam. No two stems have the same piece of it.)
	var piece := clampf(float(radii[0]) * 1.5, 0.04, 0.25)
	var from := fposmod(first * 0.137, 1.0)
	for r in path.size():
		var t := float(r) / (path.size() - 1)
		for k in sides:
			var out := Vector3(sin(k * TAU / sides), 0, cos(k * TAU / sides))
			_point(path[r] + out * radii[r], out, _shade(bark, t), lerpf(sway_low, sway_high, t * t),
					Vector2(from + (1.0 - absf(2.0 * k / sides - 1.0)) * piece, _strip.x if r % 2 == 0 else _strip.y))
	for r in path.size() - 1:
		for k in sides:
			var a := first + r * sides + k
			var b := first + r * sides + (k + 1) % sides
			_indices.append_array([a, a + sides, b, b, a + sides, b + sides])


## Limbs from where the trunk forks into the lobes of a crown that lie to the side.
func _limbs(shape: String, fork: Vector3, thick: float) -> void:
	var crown: Dictionary = CROWNS[shape]
	for lobe: Array in crown["lobes"]:
		if Vector2(lobe[0].x, lobe[0].z).length() < 1.2:
			continue
		var to: Vector3 = crown["middle"] + lobe[0] * 0.9
		var foot := fork + Vector3(0, 0.25 * sin(lobe[0].x * 3.0), 0)
		_stem([foot, foot.lerp(to, 0.5) + Vector3(0, -0.12, 0), to], [thick, thick * 0.75, thick * 0.35], 3, _bark, 0.1, 0.25)


## The crown of a shape: its core and its leaves.
func _canopy(shape: String, fine: bool) -> void:
	var how: Dictionary = CROWNS[shape]
	_covered(how["lobes"], how["middle"], how["core"], how["leaves"], roundi(float(how["sprays"]) * (1.25 if fine else 1.0)), how["half"])


## `sides`: of the core, as _crown() has it; `leaves`: which picture; `half`: how far a spray reaches (m);
## `shaded` to `sunny`: how light its leaves are, from below to the top.
func _covered(lobes: Array, middle: Vector3, sides: int, leaves: int, many: int, half: float, shaded := 0.08, sunny := 0.88) -> void:
	var first := _verts.size()
	_crown(lobes, Vector3.ZERO, sides, [_leaf[0], _leaf[0]])
	var reach := 0.0
	for i in range(first, _verts.size()):
		reach += _verts[i].length() / (_verts.size() - first)
	var under := 0.0
	for i in range(first, _verts.size()):
		_uvs[i] = Leaves.within(leaves, _verts[i])
		# (Rounder than the crown: what of it goes far out would be a bare corner between the leaves.)
		_verts[i] *= CORE * minf(sqrt(reach / maxf(_verts[i].length(), 0.01)), 1.0)
		# (Flat below: from under a tree you see its leaves.)
		_verts[i].y *= 0.45 if _verts[i].y < 0.0 else 1.0
		under = minf(under, _verts[i].y)
		_verts[i] += middle
		_colors[i] = Color(_colors[i] * CORE_DARK, 0.3)
	var low := INF
	var high := -INF
	for lobe: Array in lobes:
		low = minf(low, lobe[0].y - lobe[2])
		high = maxf(high, lobe[0].y + lobe[2])
	var made := Leaves.round_about(lobes, many)
	for k in made.size():
		var at: Vector3 = made[k][0]
		# (Lightest at the top of the tree, and on top of each lobe.)
		var up := 0.45 * (at.y - low) / (high - low) + 0.55 * float(made[k][2])
		var tone := clampf(lerpf(shaded, sunny, up) + 0.14 * sin(k * 4.7), 0.0, 1.0)
		_spray(at + middle, made[k][1], _shade(_leaf, tone) * (0.58 + 0.42 * up), 0.45 + 0.3 * float(made[k][2]), leaves, half * float(made[k][3]) * (1.0 + 0.24 * sin(k * 3.1)))
	# And some in the dark under the core, for whoever stands there and looks up.
	var below := many / 9
	for k in below:
		var turn := k * 2.39996
		var way := Vector3(cos(turn), 0.0, sin(turn)) * sqrt((k + 0.5) / below)
		_spray(middle + way * reach * CORE + Vector3(0, under * (1.1 - 0.5 * way.length()), 0), (way * 0.7 + Vector3.DOWN).normalized(), _shade(_leaf, 0.1 + 0.12 * sin(k * 4.7)) * 0.62, 0.35, leaves, half * (1.15 + 0.2 * sin(k * 3.1)))


## One spray: four points in one place, which its shader draws apart (leaves.gdshaderinc).
func _spray(at: Vector3, out: Vector3, color: Color, sway: float, leaves: int, half: float) -> void:
	var first := _verts.size()
	var reaches := AABB(at - Vector3.ONE * half, Vector3.ONE * half * 2.0)
	_spread = reaches if _spread.size == Vector3.ZERO else _spread.merge(reaches)
	for k in 4:
		_point(at, out, color, sway, Leaves.corner(leaves, k, half))
	_indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])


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


func _point(at: Vector3, normal: Vector3, color: Color, sway: float, uv := Leaves.PLAIN) -> int:
	_verts.append(at)
	_normals.append(normal)
	color.a = sway
	_colors.append(color)
	_uvs.append(uv)
	return _verts.size() - 1


func _mesh(look: Material) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	if not _second.is_empty():
		arrays[Mesh.ARRAY_TEX_UV2] = _second
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	out.custom_aabb = out.get_aabb() if _spread.size == Vector3.ZERO else out.get_aabb().merge(_spread)
	out.surface_set_material(0, look)
	return out
