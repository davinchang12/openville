extends Node
## Day/night cycle: moves the sun and the moon, blends sky and light colors through dawn,
## day, golden hour, dusk and night, and tells Materials when windows should glow. The sky
## itself is core/sky.gd's; this script says what it is like.

const Screen := preload("res://core/screen.gd")

signal day_changed(day: int)
signal hour_changed(hour: int)

## One in-game day lasts this many real minutes.
@export var day_length_minutes := 24.0

var time_of_day := 16.5  # hours, 0..24
## Whole days since the game started; the calendar date derives from it (see date()).
var day := 0
## Calendar date of day 0, as "YYYY-MM-DD" (region "start_date").
var start_date := "2027-06-01"
var paused := false

var sun: DirectionalLight3D
var sky: Node3D
var environment: Environment

## Set anew just now: Weather then clouds it over and the sky shows it, once each. Where the
## device has little to spare that is only every so often (EVERY), and nobody can tell: the sun
## goes round by a fifth of a degree a second. Weather says when it has to be every picture.
var fresh := false
var hurries := false
const EVERY := 0.1  # s
var _waited := INF

var _last_hour := -1
var _mirrored := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _adds_on_screen := RenderingServer.get_current_rendering_method() == "gl_compatibility"  # (see settle_sun)
var _ambience_day: AudioStreamPlayer
var _ambience_night: AudioStreamPlayer

## The sun is above the horizon between these hours; it is highest halfway.
const SUNRISE := 5.9
const SUNSET := 18.7
## The hours in between, when neither sun nor moon lights the ground: the one light the two
## share can cross the sky then without a shadow jumping.
const MOON_FROM := 18.85
const MOON_UNTIL := 5.7

# hour -> [zenith, horizon, the sky round the sun, light color, light energy,
#          fill (what the sky and the walls around give the shadows), fill energy]
const NIGHT_CLOUD := Color("2a3354")
const KEYS := [
	[0.0, Color("080e24"), Color("202848"), Color("202848"), Color("a9bdf0"), 0.26, Color("626e9a"), 0.95],
	[4.9, Color("0b1330"), Color("243058"), Color("2a325c"), Color("a9bdf0"), 0.24, Color("626e9a"), 1.0],
	[5.7, Color("24407c"), Color("c98a92"), Color("f0966e"), Color("ffa878"), 0.0, Color("7b7fa6"), 0.95],
	[6.6, Color("3a6db4"), Color("f0bda2"), Color("ffcf94"), Color("ffc392"), 1.05, Color("b3b2bf"), 1.0],
	[8.3, Color("2470c8"), Color("a8d4ec"), Color("fff0d2"), Color("ffecd0"), 1.92, Color("c9d2db"), 1.18],
	[12.5, Color("1b64c2"), Color("a6d6f0"), Color("fff8ea"), Color("fff3dd"), 2.08, Color("cdd6df"), 1.22],
	[16.0, Color("2268c0"), Color("b8d9e8"), Color("ffeccb"), Color("ffeac4"), 2.08, Color("d0d3d5"), 1.17],
	[17.4, Color("3b68a8"), Color("efcda6"), Color("ffc983"), Color("ffd096"), 1.9, Color("c8bcb4"), 1.1],
	[18.3, Color("3b4f8e"), Color("f3a184"), Color("ffa258"), Color("ffa566"), 1.2, Color("a893a4"), 1.05],
	[18.8, Color("2b3a78"), Color("dc7788"), Color("ff8450"), Color("ff8a58"), 0.0, Color("8a7fa6"), 1.0],
	[19.6, Color("152150"), Color("644c82"), Color("a05a80"), Color("a9bdf0"), 0.16, Color("6c709c"), 1.0],
	[20.6, Color("080e24"), Color("202848"), Color("202848"), Color("a9bdf0"), 0.26, Color("626e9a"), 0.95],
	[24.0, Color("080e24"), Color("202848"), Color("202848"), Color("a9bdf0"), 0.26, Color("626e9a"), 0.95],
]


## How many have gone to bed at an hour: from half past nine on more and more, until those who get
## up early have their lamps on again.
static func lateness(hour: float) -> float:
	return smoothstep(21.5, 26.0, hour + (24.0 if hour < 12.0 else 0.0)) * (1.0 - 0.7 * smoothstep(4.5, 6.2, hour if hour < 12.0 else 0.0))


func setup(p_sun: DirectionalLight3D, p_sky: Node3D, p_env: Environment) -> void:
	sun = p_sun
	sky = p_sky
	environment = p_env
	_ambience_day = _ambience("sounds/ambience_day.wav")
	_ambience_night = _ambience("sounds/ambience_night.wav")
	apply()


func _ambience(path: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = &"Effects"
	player.stream = Audio.stream(path, true)
	player.volume_db = -80.0
	player.autoplay = true
	add_child(player)
	return player


## (In a browser every set is a call out of the engine: only when there is a change to hear.)
static func _sounds(player: AudioStreamPlayer, loud: float) -> void:
	var db := linear_to_db(maxf(0.001, loud))
	if absf(db - player.volume_db) >= 0.05:
		player.volume_db = db


func _process(delta: float) -> void:
	if paused:
		# The clock stands still, the light does not go stale: Weather darkens this frame's
		# sun and sky in place, so they must be set afresh every frame or its changes pile up
		# (a cloudy sky grew brighter each frame until the whole picture was white).
		_in_turn(delta)
		return
	var next := time_of_day + delta * 24.0 / (day_length_minutes * 60.0)
	if next >= 24.0:
		day += 1
		day_changed.emit(day)
	time_of_day = fposmod(next, 24.0)
	_in_turn(delta)


func _in_turn(delta: float) -> void:
	_waited += delta
	if hurries or not Screen.sparing or _waited >= EVERY:
		apply()


func set_time(hour: float) -> void:
	time_of_day = fposmod(hour, 24.0)
	apply()


## The calendar date today: {year, month, day, weekday (0 = Sunday)}.
func date() -> Dictionary:
	return date_on(day)


## The same of a day so many after the first.
func date_on(which: int) -> Dictionary:
	var start := Time.get_unix_time_from_datetime_string(start_date + "T12:00:00")
	return Time.get_datetime_dict_from_unix_time(start + which * 86400)


## "Mon 1 Jun"
func date_text() -> String:
	var d := date()
	return "%s %d %s" % [Content.t("weekday_%d" % d["weekday"]), d["day"], Content.t("month_%d" % d["month"])]


## Northern-hemisphere season name key for today.
func season() -> String:
	return season_on(day)


func season_on(which: int) -> String:
	var m: int = date_on(which)["month"]
	return ["winter", "winter", "spring", "spring", "spring", "summer", "summer", "summer", "autumn", "autumn", "autumn", "winter"][m - 1]


func clock_text() -> String:
	var minutes := int(time_of_day * 60.0)
	return "%02d:%02d" % [minutes / 60, minutes % 60]


func apply() -> void:
	if sun == null:
		return
	fresh = true
	sky.changed = true
	_waited = 0.0
	var k := _sample(time_of_day)
	sky.zenith = k[0]
	sky.horizon = k[1]
	sky.glow = k[2]
	sun.light_color = k[3]
	sun.light_energy = k[4]
	environment.ambient_light_color = k[5]
	environment.ambient_light_energy = k[6]
	var bright := clampf(sun.light_energy / 1.95, 0.0, 1.0)
	sky.gain = 1.0 + bright * 0.6
	# Sunlit streets and sand throw warm light back up.
	sky.ground = (k[5] as Color).darkened(0.45).lerp(Color("c9ab86"), bright * 0.7)
	sky.cloud_lit = (k[1] as Color).lerp(k[3], 0.6).lightened(bright * 0.5)
	sky.cloud_dark = (k[0] as Color).lerp(k[1], 0.6).lerp(k[5], 0.4)
	# (By night there is only the moon to light them: they are darker than the sky round it.)
	var dim := 0.8 * smoothstep(19.0, 20.6, time_of_day) + 0.8 * (1.0 - smoothstep(4.2, 5.6, time_of_day))
	sky.cloud_lit = sky.cloud_lit.lerp(NIGHT_CLOUD, dim)
	sky.cloud_dark = sky.cloud_dark.lerp(NIGHT_CLOUD.darkened(0.45), dim)
	environment.fog_light_color = (k[1] as Color).lerp(k[5], 0.35)
	environment.background_color = k[1]

	# The sun rises in the east (+X) and sets in the west; the moon comes up as it goes.
	sky.sun_dir = _on_arc((time_of_day - SUNRISE) / (SUNSET - SUNRISE), 66.0, 0.0)
	sky.moon_dir = _on_arc(fposmod(time_of_day - MOON_FROM, 24.0) / (24.0 - MOON_FROM + MOON_UNTIL), 40.0, 24.0)  # (high: a low light has half the city to draw for its shadows)
	var by_moon := time_of_day > MOON_FROM or time_of_day < MOON_UNTIL
	var from: Vector3 = sky.moon_dir if by_moon else sky.sun_dir
	from.y = maxf(from.y, 0.05)  # (light from below the horizon lights nothing)
	sun.basis = Basis.looking_at(-from)

	var night := 1.0 - smoothstep(5.6, 7.0, time_of_day) + smoothstep(17.8, 19.2, time_of_day)
	# (The first come out when the glow in the west is nearly gone, and the last go before the sun is up.)
	sky.stars = 1.0 - smoothstep(4.7, 5.7, time_of_day) + smoothstep(18.8, 20.2, time_of_day)
	Materials.set_night(clampf(night, 0.0, 1.0))
	Materials.set_late(lateness(time_of_day))
	if _ambience_day:
		var n := clampf(night, 0.0, 1.0)
		_sounds(_ambience_day, (1.0 - n) * 0.55)
		_sounds(_ambience_night, n * 0.6 + 0.05)
	if is_inside_tree():
		for light in get_tree().get_nodes_in_group("street_light"):
			light.light_energy = clampf(night, 0.0, 1.0) * 4.0

	var hour := int(time_of_day)
	if hour != _last_hour:
		_last_hour = hour
		hour_changed.emit(hour)


## The last word on the sun's strength, after the weather's. Where a light throws shadows the
## Compatibility renderer does not add its light to the rest but how bright the two look, and
## a wall that has both comes out white. So it gets what makes a wall look as it should.
func settle_sun() -> void:
	_show_in_mirrors()
	if not _adds_on_screen or not sun.shadow_enabled or sun.light_energy <= 0.0:
		return
	# A wall half as bright as white, turned 45 degrees to the sun.
	var shade := environment.ambient_light_color.srgb_to_linear().get_luminance() * environment.ambient_light_energy * 0.4
	var lit := sun.light_energy * 0.35
	var both := Color(shade + lit, shade, 0.0).linear_to_srgb()
	sun.light_energy *= Color(both.r - both.g, 0.0, 0.0).srgb_to_linear().r / lit


## What a car or a window mirrors (core/mirrored.gdshaderinc): the sky as it is now.
func _show_in_mirrors() -> void:
	var gain: float = sky.gain
	var now := [_light(sky.zenith, gain), _light(sky.horizon, gain), _light(sun.light_color, sun.light_energy), sun.basis.z]
	for k in 4:
		if not (now[k] as Vector3).is_equal_approx(_mirrored[k]):
			RenderingServer.global_shader_parameter_set(["sky_high", "sky_low", "sun_glint", "sun_way"][k], now[k])
	_mirrored = now


static func _light(color: Color, strength: float) -> Vector3:
	var light := color.srgb_to_linear() * strength
	return Vector3(light.r, light.g, light.b)


## Where in the sky something is that rises in the east at t = 0 and sets in the west at 1,
## `high` degrees up at its highest and `least` when it rises.
static func _on_arc(t: float, high: float, least: float) -> Vector3:
	var up := deg_to_rad(sin(t * PI) * high + least)
	var heading := deg_to_rad(lerpf(100.0, -100.0, t))
	return Vector3(sin(heading) * cos(up), sin(up), cos(heading) * cos(up))


static func _sample(hour: float) -> Array:
	for i in KEYS.size() - 1:
		var a: Array = KEYS[i]
		var b: Array = KEYS[i + 1]
		if hour >= a[0] and hour <= b[0]:
			var t: float = (hour - float(a[0])) / maxf(0.001, float(b[0]) - float(a[0]))
			t = t * t * (3.0 - 2.0 * t)
			var out := []
			for k in range(1, a.size()):
				out.append(lerp(a[k], b[k], t))
			return out
	return (KEYS[-1] as Array).slice(1)
