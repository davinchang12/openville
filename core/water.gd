extends MeshInstance3D
## The sea (and the water in rivers and swamps, which are carved below sea level): one net of
## points, close round the camera and wide out to the horizon, that goes where the camera goes.
## Its shader lifts it by the swell (core/swell.gd) and paints it (water.gdshader). Where no
## water is close enough for a swell to be seen, in the middle of the city, it is a flat sheet
## of a few triangles.

const Swell := preload("res://core/swell.gd")

## The net: this close at the middle (m), out to NEAR, then each ring wider than the last by
## GROWS up to where the swell is lost to the eye, and by leaps from there to the horizon.
const CLOSE := 1.2
const NEAR := 24.0
const HORIZON := 5000.0
## Water this deep has a swell (m: swell.gdshaderinc), looked for every so many metres.
const DEEP := 1.0
const LOOKS := 40.0

var follow: Node3D
## The surface at rest. It is at the same height everywhere: a river or a swamp is ground
## carved below it, so "is this wet?" never needs more than this and the ground. What is seen
## to ride on the sea asks `swell` for how far over it (or under) the water stands just now.
var level := 0.0

var _gen: RefCounted
var _look := ShaderMaterial.new()
## Others who draw on the sea and need its depths and its swell (core/wakes.gd).
var _alike: Array[ShaderMaterial] = []
var _weather: Node
var _swells: ArrayMesh
var _flat: ArrayMesh
var _swells_to := 0.0  # (m) where the swell is lost to the eye
var _depths: Image
var _area := Rect2()


func setup(gen: RefCounted) -> void:
	_gen = gen
	level = gen.sea_level
	_swells_to = 230.0 if Materials.high_quality else 130.0
	_swells = _net(160, _rings(1.05, _swells_to)) if Materials.high_quality else _net(96, _rings(1.075, _swells_to))
	_flat = _net(48, [_swells_to, HORIZON])
	mesh = _swells
	custom_aabb = AABB(Vector3(-HORIZON, -4.0, -HORIZON), Vector3(HORIZON, 4.0, HORIZON) * 2.0)
	position.y = level
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_look.shader = load("res://core/water.gdshader")
	_look.set_shader_parameter("waves", Materials.waves())
	material_override = _look
	ride(_look)


## Lets a material lie on this sea as the sea itself does (it includes swell.gdshaderinc).
func ride(material: ShaderMaterial) -> void:
	_alike.append(material)
	material.set_shader_parameter("swell", Swell.table())
	material.set_shader_parameter("swell_reach", 1.8 if Materials.high_quality else 1.0)
	for name: String in ["depths", "depth_range", "depth_area"]:
		var known: Variant = _look.get_shader_parameter(name)
		if known != null:
			material.set_shader_parameter(name, known)


## How deep the water is, for its color and foam: Sheet.land_picture() measures it along
## with the map, coarse at first, finer once the finer map is there.
func set_depths(image: Image, area: Rect2) -> void:
	image.generate_mipmaps()
	_depths = image
	_area = area
	var map := ImageTexture.create_from_image(image)
	for material in _alike:
		material.set_shader_parameter("depths", map)
		material.set_shader_parameter("depth_range", _gen.DEPTH_RANGE)
		material.set_shader_parameter("depth_area", Vector4(area.position.x, area.position.y, 1.0 / area.size.x, 1.0 / area.size.y))


func _process(delta: float) -> void:
	Swell.clock = fposmod(Swell.clock + delta, Swell.ROUND)
	if _weather == null:
		_weather = get_tree().get_first_node_in_group("weather")
	if _weather:
		Swell.strength = Swell.FAIR + _weather._cloud * Swell.CLOUD + _weather._rain * Swell.RAIN
	RenderingServer.global_shader_parameter_set("sea_now", Vector2(Swell.clock, Swell.strength))
	var eye: Node3D = get_viewport().get_camera_3d()
	if eye == null:
		eye = follow
	if eye:
		var here := Vector3(snappedf(eye.global_position.x, 2.0), position.y, snappedf(eye.global_position.z, 2.0))
		if here != position:
			position = here
			mesh = _swells if _is_open(here) else _flat


## Is there water about that is deep enough to have a swell, as near as one can be seen?
func _is_open(here: Vector3) -> bool:
	if _depths == null:
		return true
	var across := Vector2(_depths.get_size()) / _area.size
	var least := sqrt(DEEP / _gen.DEPTH_RANGE)
	var rings := ceili(_swells_to / LOOKS)
	for ring in rings + 1:
		for i in (16 if ring > 0 else 1):
			var at := Vector2(here.x, here.z) + Vector2.from_angle(TAU * i / 16.0) * _swells_to * ring / rings
			var spot := Vector2i((at - _area.position) * across).clamp(Vector2i.ZERO, _depths.get_size() - Vector2i.ONE)
			if _depths.get_pixelv(spot).r > least:
				return true
	return false


## How far over its level the sea stands at a spot just now (y, m), and its slope there (x, z).
func swell(x: float, z: float) -> Vector3:
	return Swell.at(x, z, over_ground(x, z))


## How much water stands over the ground at a spot (m), 0 on dry land. For those who
## decide where to go (an officer who won't follow you in).
func over_ground(x: float, z: float) -> float:
	if _gen.in_city(x, z):
		return 0.0
	return maxf(0.0, level - _gen.height(x, z))


## How far under the surface a point is (m), 0 when it is dry: above the surface (on a
## bridge, a pier, a boat) or under dry land. For those who are already somewhere (your
## feet, a car's wheels). Costs nothing above the surface.
func depth(at: Vector3) -> float:
	if at.y >= level:
		return 0.0
	return minf(level - at.y, over_ground(at.x, at.z))


## How far out each ring of the net that swells is.
static func _rings(grows: float, swells_to: float) -> Array[float]:
	var out: Array[float] = []
	var far := 0.0
	while far < HORIZON:
		far = far + CLOSE if far < NEAR else far * grows if far < swells_to else minf(far * 1.5, HORIZON)
		out.append(far)
	return out


## Rings of points round a middle.
static func _net(around: int, rings: Array[float]) -> ArrayMesh:
	var points := PackedVector3Array([Vector3.ZERO])
	var indices := PackedInt32Array()
	for far in rings:
		var first := points.size()
		for i in around:
			var way := TAU * i / around
			points.append(Vector3(cos(way) * far, 0.0, sin(way) * far))
			var next := (i + 1) % around
			if first == 1:
				indices.append_array([0, first + i, first + next])
			else:
				var inner := first - around
				indices.append_array([inner + i, first + i, first + next, inner + i, first + next, inner + next])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = indices
	var net := ArrayMesh.new()
	net.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return net
