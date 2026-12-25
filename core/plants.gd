extends RefCounted
## What grows on the island: a broad tree, a palm and a mangrove, each as one mesh with one
## material, so a MultiMesh draws a whole patch of wood in one call. A tree's crown is a
## single skin round several lobes, not a heap of balls: every triangle is on the outside,
## and the same crown can be made of 80 triangles or of 1000.
##
## A vertex's color is the plant's own color there (linear), and its alpha how far the wind
## blows it about: 0 at the root, 1 at the tip of a leaf. That is on top of how the whole of it
## bends, which goes by how high up it is (core/wind.gdshaderinc).

const KINDS := ["palm", "tree", "mangrove"]

const BARK := [Color("6a5643"), Color("9b8468")]        # low, high
const PALM_BARK := [Color("85705a"), Color("b8a384")]
const LEAF := [Color("3c6a2e"), Color("7fa840")]        # in the shade, in the sun
const PALM_LEAF := [Color("437330"), Color("8fae46")]
const MANGROVE_LEAF := [Color("3b663d"), Color("6f9a4a")]

## Lobes of a crown: middle, then radius across and up (m, from the crown's own middle).
const TREE_CROWN := [
	[Vector3(0, -0.1, 0), 1.8, 0.9], [Vector3(0.5, 1.2, -0.2), 1.25, 1.0], [Vector3(-0.7, 0.95, 0.4), 1.2, 0.95],
	[Vector3(1.86, -0.20, 0.38), 1.25, 1.06], [Vector3(0.22, 0.25, 1.89), 1.10, 0.94], [Vector3(-1.73, -0.35, 0.79), 1.30, 1.10],
	[Vector3(-1.28, -0.20, -1.40), 1.25, 1.06], [Vector3(0.93, 0.25, -1.65), 1.10, 0.94],
]
const MANGROVE_CROWN := [
	[Vector3(0, 0, 0), 1.7, 0.8], [Vector3(0.3, 0.55, -0.2), 1.4, 0.85], [Vector3(1.67, -0.10, 0.34), 1.20, 0.82],
	[Vector3(0.19, 0.20, 1.69), 1.05, 0.71], [Vector3(-1.55, -0.20, 0.71), 1.15, 0.78], [Vector3(-1.15, -0.10, -1.25), 1.20, 0.82],
	[Vector3(0.84, 0.20, -1.48), 1.05, 0.71],
]

const SHADER := """
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;

#include "res://core/screen_color.gdshaderinc"
#include "res://core/wind.gdshaderinc"

uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
varying vec3 world_pos;

void vertex() {
	vec2 root = MODEL_MATRIX[3].xz;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 push = bent(root, max(world_pos.y - MODEL_MATRIX[3].y, 0.0)) + blown(world_pos, root) * COLOR.a * COLOR.a;
	VERTEX += push * mat3(MODEL_MATRIX) / dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz);
	world_pos += push;
}

void fragment() {
	float g = texture(grain, world_pos.xz * 0.5 + world_pos.y * vec2(0.43, 0.31)).r;
	vec3 color = COLOR.rgb * mix(0.62, 1.3, g);
	ALBEDO = to_screen(color);
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
	BACKLIGHT = color * 0.3;
	// (A leaf is lit as part of its crown, whichever side of it you see.)
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
}
"""

static var _meshes: Dictionary = {}
static var _shared_material: ShaderMaterial

var _verts := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()


## The plant as it looks from close by, or its stand-in for further off (under 100 triangles).
static func mesh(kind: String, near: bool) -> ArrayMesh:
	var key := kind + ("" if near else "_far")
	if not _meshes.has(key):
		var plant = new()
		plant._grow(kind, near, Materials.high_quality)
		_meshes[key] = plant._mesh()
	return _meshes[key]


static func material() -> ShaderMaterial:
	if _shared_material == null:
		_shared_material = ShaderMaterial.new()
		_shared_material.shader = Shader.new()
		_shared_material.shader.code = SHADER
		_shared_material.set_shader_parameter("grain", Materials.noise_texture("leaves", 256, 0.09, false))
	return _shared_material


func _grow(kind: String, near: bool, fine: bool) -> void:
	match kind:
		"palm":
			_palm(near, fine)
		"mangrove":
			var roots := 6 if near else 3
			for k in roots:
				var out := Vector3(cos(k * TAU / roots + 0.3), 0, sin(k * TAU / roots + 0.3))
				_stem([out * 1.5, out * 0.75 + Vector3(0, 1.1, 0), Vector3(0, 1.6, 0)] if near else [out * 1.5, Vector3(0, 3.0, 0)],
						[0.07, 0.08, 0.1] if near else [0.09, 0.1], 3, BARK, 0.0, 0.05)
			if near:
				_stem([Vector3(0, 1.4, 0), Vector3(0.1, 2.9, 0)], [0.17, 0.1], 5, BARK, 0.05, 0.2)
			_crown(MANGROVE_CROWN, Vector3(0.1, 3.4, 0), 5 if near else 2, MANGROVE_LEAF)
			if near:
				_sprays(MANGROVE_CROWN, Vector3(0.1, 3.4, 0), 110, MANGROVE_LEAF)
		_:
			_stem([Vector3.ZERO, Vector3(0.05, 0.5, 0), Vector3(0.12, 2.2, 0.05), Vector3(0, 4.2, 0)] if near else [Vector3.ZERO, Vector3(0, 4.2, 0)],
					[0.36, 0.23, 0.18, 0.12] if near else [0.26, 0.14], 6 if near else 3, BARK, 0.0, 0.2)
			if near:
				_stem([Vector3(0.1, 2.0, 0), Vector3(1.0, 3.6, 0.4)], [0.12, 0.07], 4, BARK, 0.1, 0.2)
				_stem([Vector3(0.1, 2.3, 0), Vector3(-0.9, 3.8, -0.5)], [0.11, 0.06], 4, BARK, 0.1, 0.2)
			_crown(TREE_CROWN, Vector3(0, 5.2, 0), 5 if near else 2, LEAF)
			if near:
				_sprays(TREE_CROWN, Vector3(0, 5.2, 0), 170, LEAF)


## A palm: a trunk that leans and curves, and two tiers of arching fronds, each a rib with
## leaflets to both sides.
func _palm(near: bool, fine: bool) -> void:
	var steps := 5 if near else 2
	var path: Array = []
	var radii: Array = []
	for s in steps + 1:
		var t := float(s) / steps
		path.append(Vector3(1.15 * pow(t, 1.8), 7.4 * t, 0.15 * sin(t * PI)))
		radii.append(lerpf(0.2, 0.13, t) + 0.14 * pow(1.0 - t, 6.0))
	_stem(path, radii, 6 if near else 3, PALM_BARK, 0.0, 0.35)
	var top: Vector3 = path[-1]
	var fronds := 7 if not near else (12 if fine else 10)
	for k in fronds:
		var upper := k % 2 == 0
		# (An uneven crown: none of the fronds is quite where the next one would expect.)
		var angle := (k + 0.28 * sin(k * 2.4)) * TAU / fronds
		var reach := (3.0 if upper else 3.5) + 0.3 * sin(k * 1.7)
		_frond(top, Vector3(cos(angle), 0, sin(angle)), reach, 1.9 if upper else 0.7, 2.6 if upper else 2.9, near, 14 if fine else 11)
	if near and fine:
		for k in 4:
			_crown([[Vector3.ZERO, 0.15, 0.17]], top + Vector3(cos(k * 1.7) * 0.22, -0.22, sin(k * 1.7) * 0.22), 1, PALM_BARK)


## One frond from `from` going `out`: up by `rise`, then over and down by `fall`.
func _frond(from: Vector3, out: Vector3, reach: float, rise: float, fall: float, near: bool, leaflets: int) -> void:
	var side := Vector3(-out.z, 0, out.x)
	var rib := func(s: float) -> Vector3:
		return from + out * reach * (s - 0.14 * s * s) + Vector3.UP * (rise * s * 1.3 - fall * s * s)
	if not near:
		var waist: Vector3 = rib.call(0.5)
		var a := _point(from, Vector3.UP, _shade(PALM_LEAF, 0.2), 0.3)
		var b := _point(waist + side * 0.42 - Vector3.UP * 0.15, (Vector3.UP + side * 0.4).normalized(), _shade(PALM_LEAF, 0.6), 0.6)
		var c := _point(waist - side * 0.42 - Vector3.UP * 0.15, (Vector3.UP - side * 0.4).normalized(), _shade(PALM_LEAF, 0.6), 0.6)
		var d := _point(rib.call(1.0), Vector3.UP, _shade(PALM_LEAF, 1.0), 1.0)
		_indices.append_array([a, c, b, b, c, d])
		return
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
			var a := _point(here, up, _shade(PALM_LEAF, 0.15 + 0.35 * s0), 0.3 + 0.6 * s0)
			var b := _point(next, up, _shade(PALM_LEAF, 0.15 + 0.35 * s1), 0.3 + 0.6 * s1)
			var c := _point(tip, up, _shade(PALM_LEAF, 0.65 + 0.35 * s1), 0.4 + 0.6 * s1)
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
func _sprays(lobes: Array, middle: Vector3, count: int, leaf: Array) -> void:
	for k in count:
		# (Spread evenly, each a little off its place.)
		var up := 0.97 - 1.4 * (k + 0.5) / count
		var turn := k * 2.39996 + 0.5 * sin(k * 7.3)
		var way := Vector3(cos(turn) * sqrt(1.0 - up * up), up, sin(turn) * sqrt(1.0 - up * up))
		var foot := middle + way * _reach(lobes, way).x * 0.95
		var long := 0.27 + 0.1 * sin(k * 3.1)
		var out := (way + Vector3(0.3 * sin(k * 5.7), 0.25, 0.3 * cos(k * 4.3))).normalized()
		var side := out.cross(Vector3.UP).normalized().rotated(out, k * 1.9) * long * 0.4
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


func _mesh() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	out.surface_set_material(0, material())
	return out
