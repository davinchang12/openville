extends MeshInstance3D
## The sky, in two halves. The one you see (sky.gdshader) is a ball drawn round the camera
## after everything else, so only open sky costs anything, and its clouds may move as they
## like. The one that lights the world (sky_light.gdshader) becomes pictures the engine has
## to blur anew at every change, so it is only told when the sky really looks different: a
## few times a minute by day, about once a second while the sun sets.
##
## DayNight sets the values below afresh, Weather then clouds them over, and this node, later
## in the frame, shows what they came to.

const Wind := preload("res://core/wind.gd")

## How far a color channel (0..1) moves before the light is made again.
const LIGHT_STEP := 0.02
## The same for the sun's way across the sky (radians).
const LIGHT_TURN := 0.05

var zenith := Color.BLACK
var horizon := Color.BLACK
## The sky round the sun.
var glow := Color.BLACK
var cloud_lit := Color.WHITE
var cloud_dark := Color.GRAY
## Light that comes back up off the ground.
var ground := Color.BLACK
var sun_dir := Vector3.UP
var moon_dir := Vector3.UP
## 0..1 each.
var stars := 0.0
var cover := 0.0
var haze := 0.0
## A bank of cloud that is coming up from the sea: how far over the sky it is (0 to 1), and
## how thick.
var front := 0.0
var front_cover := 0.0
## The light of a city on it by night, which way that is (x, z), and how much it is all round you.
var town_light := Vector3.ZERO
var town_way := Vector2.ZERO
var town_round := 0.0
## Lightning, and which way it is (radians).
var flash := 0.0
var bolt := 0.0
## Something here was set since it was last shown.
var changed := true
## How much brighter than its colors the sky you see is.
var gain := 1.0

## The light and mirror images, for the Environment.
var light := Sky.new()
## How often the light has been made (for tests).
var light_made := 0

var _seen := ShaderMaterial.new()
var _gives := ShaderMaterial.new()
var _given: Array[Color] = []
var _given_sun := Vector3.ZERO


func _init() -> void:
	name = "Sky"
	process_priority = 1
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ignore_occlusion_culling = true
	custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)  # (it is round the camera)
	var ball := SphereMesh.new()
	ball.radial_segments = 24
	ball.rings = 12
	mesh = ball
	_seen.shader = load("res://core/sky.gdshader")
	_seen.render_priority = Material.RENDER_PRIORITY_MIN  # behind all else that is see-through
	_seen.set_shader_parameter("clouds", Materials.clouds())
	var sea := -Wind.way(0.0)
	_seen.set_shader_parameter("front_from", Vector2(sea.x, sea.z))
	material_override = _seen
	_gives.shader = load("res://core/sky_light.gdshader")
	light.sky_material = _gives
	light.process_mode = Sky.PROCESS_MODE_QUALITY
	light.radiance_size = Sky.RADIANCE_SIZE_128 if Materials.high_quality else Sky.RADIANCE_SIZE_64


func _process(_delta: float) -> void:
	if changed:
		changed = false
		show_now()


## Only where the bank of cloud is by now.
func put_front(to: float) -> void:
	front = to
	_seen.set_shader_parameter("front", to)


func show_now() -> void:
	for value in ["zenith", "horizon", "glow", "cloud_lit", "cloud_dark", "sun_dir", "moon_dir", "stars", "cover", "front", "front_cover", "haze", "flash", "bolt", "gain", "town_light", "town_way", "town_round"]:
		_seen.set_shader_parameter(value, get(value))
	var gives: Array[Color] = [zenith, horizon, glow, ground]
	if not _given.is_empty() and _given_sun.angle_to(sun_dir) < LIGHT_TURN and _near(gives, _given):
		return
	_given = gives
	_given_sun = sun_dir
	light_made += 1
	_gives.set_shader_parameter("zenith", zenith)
	_gives.set_shader_parameter("horizon", horizon)
	_gives.set_shader_parameter("glow", glow)
	_gives.set_shader_parameter("ground", ground)
	_gives.set_shader_parameter("sun_dir", sun_dir)


static func _near(a: Array[Color], b: Array[Color]) -> bool:
	for i in a.size():
		if maxf(absf(a[i].r - b[i].r), maxf(absf(a[i].g - b[i].g), absf(a[i].b - b[i].b))) > LIGHT_STEP:
			return false
	return true
