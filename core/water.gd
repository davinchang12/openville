extends MeshInstance3D
## The sea (and the water in rivers and swamps, which are carved below sea level).
## One large plane that follows the player. What it looks like is water.gdshader's work: it
## stays flat, and its waves are only light on it.

var follow: Node3D
## The surface. It is flat and at the same height everywhere: a river or a swamp is
## ground carved below it, so "is this wet?" never needs more than this and the ground.
var level := 0.0

var _gen: RefCounted
var _look := ShaderMaterial.new()


func setup(gen: RefCounted) -> void:
	_gen = gen
	level = gen.sea_level
	var plane := PlaneMesh.new()
	plane.size = Vector2(9000, 9000)
	mesh = plane
	position.y = level
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_look.shader = load("res://core/water.gdshader")
	_look.set_shader_parameter("waves", Materials.waves())
	material_override = _look


## How deep the water is, for its color and foam: world_gen's map_image() measures it along
## with the map, coarse at first, finer once the finer map is there.
func set_depths(image: Image, area: Rect2) -> void:
	image.generate_mipmaps()
	_look.set_shader_parameter("depths", ImageTexture.create_from_image(image))
	_look.set_shader_parameter("depth_range", _gen.DEPTH_RANGE)
	_look.set_shader_parameter("depth_area", Vector4(area.position.x, area.position.y, 1.0 / area.size.x, 1.0 / area.size.y))


func _process(_delta: float) -> void:
	if follow:
		position.x = snappedf(follow.global_position.x, 64.0)
		position.z = snappedf(follow.global_position.z, 64.0)


## How much water stands over the ground at a spot (m), 0 on dry land. For those who
## decide where to go (an officer who won't follow you in).
func over_ground(x: float, z: float) -> float:
	if _gen.city_rect.has_point(Vector2(x, z)):
		return 0.0
	return maxf(0.0, level - _gen.height(x, z))


## How far under the surface a point is (m), 0 when it is dry: above the surface (on a
## bridge, a pier, a boat) or under dry land. For those who are already somewhere (your
## feet, a car's wheels). Costs nothing above the surface.
func depth(at: Vector3) -> float:
	if at.y >= level:
		return 0.0
	return minf(level - at.y, over_ground(at.x, at.z))
