extends Node3D
## The weather: one current state (clear, cloudy, rain, storm, fog), eased in over half a
## minute. Each 3-hour slot of each day gets its weather from the region's climate weights
## and the world seed, so a given date always has the same weather (saves need nothing).
##
## It dims the sun and sky, thickens fog, makes it rain around the camera, flashes
## lightning in storms, and wets the roads (wet: 0..1), which costs vehicles grip.
## Everything that cares reads this node (group "weather"); nothing else owns weather.

const STATES := ["clear", "cloudy", "rain", "storm", "fog"]
## cloud cover, rain, fog thickness, for each state
const LOOK := {
	"clear": [0.0, 0.0, 0.0],
	"cloudy": [0.6, 0.0, 0.15],
	"rain": [0.8, 0.7, 0.35],
	"storm": [1.0, 1.0, 0.5],
	"fog": [0.4, 0.0, 1.0],
}
const SLOT_HOURS := 3
const EASE_SECONDS := 30.0

var day_night: Node
var climate: Dictionary = {"clear": 5, "cloudy": 3, "rain": 2, "storm": 0.6, "fog": 1}
var world_seed := 1
var state := "clear"
## Set by tests or story moments; "" follows the schedule.
var forced := ""
## How wet the roads are, 0..1: rises in rain, dries slowly after.
var wet := 0.0
## The camera is under water (core/diving.gd): no rain falls there.
var under_water := false

var _cloud := 0.0
var _rain := 0.0
var _fog := 0.0
var _base_fog := 0.0
var _rain_fx: CPUParticles3D
var _flash := 0.0
var _rng := RandomNumberGenerator.new()
var _sky_rng := RandomNumberGenerator.new()  # lightning; _rng is reseeded by scheduled()


func setup(p_day_night: Node, region: Dictionary) -> void:
	add_to_group("weather")
	day_night = p_day_night
	climate = region.get("climate", climate)
	world_seed = int(region.get("world", {}).get("seed", 1))
	_base_fog = day_night.environment.fog_density
	_rain_fx = CPUParticles3D.new()
	_rain_fx.amount = 900 if Materials.high_quality else 500
	_rain_fx.lifetime = 0.9
	_rain_fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain_fx.emission_box_extents = Vector3(22, 1, 22)
	_rain_fx.direction = Vector3(0.1, -1, 0)
	_rain_fx.spread = 4.0
	_rain_fx.gravity = Vector3(0, -30, 0)
	_rain_fx.initial_velocity_min = 14.0
	_rain_fx.initial_velocity_max = 18.0
	var drop := QuadMesh.new()
	drop.size = Vector2(0.022, 0.5)
	var drop_mat := StandardMaterial3D.new()
	drop_mat.albedo_color = Color(0.8, 0.85, 0.95, 0.35)
	drop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop_mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	drop.material = drop_mat
	_rain_fx.mesh = drop
	_rain_fx.emitting = false
	add_child(_rain_fx)
	settle()


## The weather as it is once it has settled in, now (another day, another game).
func settle() -> void:
	state = forced if forced != "" else scheduled()
	var look: Array = LOOK[state]
	_cloud = look[0]
	_rain = look[1]
	_fog = look[2]


## The weather the schedule gives for the current date and time.
func scheduled() -> String:
	_rng.seed = hash([world_seed, day_night.day, int(day_night.time_of_day) / SLOT_HOURS])
	var total := 0.0
	for s in STATES:
		total += float(climate.get(s, 0.0))
	var pick := _rng.randf() * total
	for s in STATES:
		pick -= float(climate.get(s, 0.0))
		if pick <= 0.0:
			return s
	return "clear"


func label() -> String:
	return Content.t("weather_" + state)


func _process(delta: float) -> void:
	state = forced if forced != "" else scheduled()
	var look: Array = LOOK[state]
	var rate := minf(1.0, delta / EASE_SECONDS) * 3.0
	_cloud = lerpf(_cloud, look[0], rate)
	_rain = lerpf(_rain, look[1], rate)
	_fog = lerpf(_fog, look[2], rate)
	if _rain > 0.05:
		wet = minf(1.0, wet + delta * _rain * 0.1)
	else:
		wet = maxf(0.0, wet - delta * 0.004)
	_apply(delta)


## Runs after DayNight has set this frame's sun and sky, and darkens them for the weather.
func _apply(delta: float) -> void:
	var sun: DirectionalLight3D = day_night.sun
	var sky: Node3D = day_night.sky
	var env: Environment = day_night.environment
	sun.light_energy *= pow(1.0 - _cloud, 1.5)  # (no hard shadows in the rain)
	env.ambient_light_energy *= 1.0 + _cloud * 0.25
	# Under cloud the whole sky is the color of the cloud, paler low down.
	var grey := Color(0.6, 0.64, 0.69) * lerpf(1.0, 0.3, Materials.night)
	var dull := _cloud * 0.85
	sky.zenith = sky.zenith.lerp(grey * 0.8, dull)
	sky.horizon = sky.horizon.lerp(grey * 1.15, dull)
	sky.glow = sky.glow.lerp(sky.horizon, dull)
	sky.ground = sky.ground.lerp(grey * 0.6, dull)
	sky.cloud_lit = sky.cloud_lit.lerp(grey * 1.15, dull)
	sky.cloud_dark = sky.cloud_dark.lerp(grey * (0.75 - _rain * 0.3), dull)
	sky.cover = _cloud
	sky.stars *= 1.0 - _cloud
	sky.haze = maxf(_fog, _rain * 0.6)
	env.ambient_light_color = env.ambient_light_color.lerp(grey * 1.1, dull * 0.7)
	env.fog_light_color = env.fog_light_color.lerp(sky.horizon, maxf(dull, _fog))
	env.background_color = sky.horizon
	env.fog_density = _base_fog + _fog * _fog * 0.012
	Materials.set_wet(wet)
	var camera := get_viewport().get_camera_3d()
	if camera:
		_rain_fx.global_position = camera.global_position + Vector3(0, 12, 0)
	_rain_fx.emitting = _rain > 0.2
	_rain_fx.visible = _rain > 0.0 and not under_water  # (in dry weather it is not even an empty draw)
	# Lightning in storms: a sudden flash that fades.
	if state == "storm" and _sky_rng.randf() < delta * 0.08:
		_flash = 1.0
	if _flash > 0.0:
		sun.light_energy += _flash * 4.0
		env.ambient_light_energy += _flash * 1.5
		_flash = maxf(0.0, _flash - delta * 4.0)
	sky.flash = _flash
	day_night.settle_sun()


## How far anyone can see right now, as a share of a clear day's: fog takes up to 40 %,
## rain up to 15 % of what is left (a storm 0.68, rain 0.77, fog 0.6).
func sight() -> float:
	return (1.0 - _fog * 0.4) * (1.0 - _rain * 0.15)


## How much grip tyres have on the road right now, 1 when dry.
func grip() -> float:
	return 1.0 - wet * 0.35
