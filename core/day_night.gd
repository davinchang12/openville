extends Node
## Day/night cycle: moves the sun (and a dim moon), blends sky and light colors through
## dawn, day, golden hour, dusk and night, and tells Materials when windows should glow.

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
var sky_material: ProceduralSkyMaterial
var environment: Environment

var _last_hour := -1
var _ambience_day: AudioStreamPlayer
var _ambience_night: AudioStreamPlayer

# hour -> [sky top, sky horizon, light color, light energy, ambient energy]
const KEYS := [
	[0.0, Color("0b1530"), Color("1d2b4c"), Color("8fa6d8"), 0.12, 0.25],
	[5.0, Color("0f1c3d"), Color("2a3558"), Color("8fa6d8"), 0.12, 0.25],
	[6.2, Color("4a6fa5"), Color("f2a477"), Color("ffb47a"), 0.9, 0.4],
	[8.5, Color("3f77c4"), Color("bfd8ea"), Color("fff1dc"), 2.0, 0.55],
	[15.0, Color("3f77c4"), Color("c9dff0"), Color("fff1dc"), 2.1, 0.55],
	[17.3, Color("3e6fae"), Color("f2b98a"), Color("ffcf9e"), 2.3, 0.55],
	[18.4, Color("2a3a6a"), Color("e07a5f"), Color("ff9f6e"), 1.0, 0.4],
	[19.4, Color("111c3a"), Color("33395e"), Color("8fa6d8"), 0.15, 0.28],
	[24.0, Color("0b1530"), Color("1d2b4c"), Color("8fa6d8"), 0.12, 0.25],
]


func setup(p_sun: DirectionalLight3D, p_sky: ProceduralSkyMaterial, p_env: Environment) -> void:
	sun = p_sun
	sky_material = p_sky
	environment = p_env
	_ambience_day = _ambience("sounds/ambience_day.wav")
	_ambience_night = _ambience("sounds/ambience_night.wav")
	apply()


func _ambience(path: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = Audio.stream(path, true)
	player.volume_db = -80.0
	player.autoplay = true
	add_child(player)
	return player


func _process(delta: float) -> void:
	if paused:
		# The clock stands still, the light does not go stale: Weather darkens this frame's
		# sun and sky in place, so they must be set afresh every frame or its changes pile up
		# (a cloudy sky grew brighter each frame until the whole picture was white).
		apply()
		return
	var next := time_of_day + delta * 24.0 / (day_length_minutes * 60.0)
	if next >= 24.0:
		day += 1
		day_changed.emit(day)
	time_of_day = fposmod(next, 24.0)
	apply()


func set_time(hour: float) -> void:
	time_of_day = fposmod(hour, 24.0)
	apply()


## The calendar date today: {year, month, day, weekday (0 = Sunday)}.
func date() -> Dictionary:
	var start := Time.get_unix_time_from_datetime_string(start_date + "T12:00:00")
	return Time.get_datetime_dict_from_unix_time(start + day * 86400)


## "Mon 1 Jun"
func date_text() -> String:
	var d := date()
	return "%s %d %s" % [Content.t("weekday_%d" % d["weekday"]), d["day"], Content.t("month_%d" % d["month"])]


## Northern-hemisphere season name key for today.
func season() -> String:
	var m: int = date()["month"]
	return ["winter", "winter", "spring", "spring", "spring", "summer", "summer", "summer", "autumn", "autumn", "autumn", "winter"][m - 1]


func clock_text() -> String:
	var minutes := int(time_of_day * 60.0)
	return "%02d:%02d" % [minutes / 60, minutes % 60]


func apply() -> void:
	if sun == null:
		return
	var k := _sample(time_of_day)
	sky_material.sky_top_color = k[0]
	sky_material.sky_horizon_color = k[1]
	sky_material.ground_horizon_color = k[1]
	sun.light_color = k[2]
	sun.light_energy = k[3]
	environment.ambient_light_energy = k[4]

	# The sun rises in the east (+X) at 6:00 and sets in the west at 18:00. At night the
	# same light becomes a dim, bluish moon on the opposite side of the sky.
	var day_t := (time_of_day - 6.0) / 12.0
	var is_day := day_t >= 0.0 and day_t <= 1.0
	var t := day_t if is_day else fposmod(day_t, 1.0)
	var elevation := sin(t * PI) * 62.0 + 4.0
	var azimuth := lerpf(100.0, -100.0, t)
	sun.rotation_degrees = Vector3(-elevation, azimuth, 0.0)

	var night := 1.0 - smoothstep(5.6, 7.0, time_of_day) + smoothstep(17.8, 19.2, time_of_day)
	Materials.set_night(clampf(night, 0.0, 1.0))
	if _ambience_day:
		var n := clampf(night, 0.0, 1.0)
		_ambience_day.volume_db = linear_to_db(maxf(0.001, (1.0 - n) * 0.55))
		_ambience_night.volume_db = linear_to_db(maxf(0.001, n * 0.6 + 0.05))
	if is_inside_tree():
		for light in get_tree().get_nodes_in_group("street_light"):
			light.light_energy = clampf(night, 0.0, 1.0) * 4.0

	var hour := int(time_of_day)
	if hour != _last_hour:
		_last_hour = hour
		hour_changed.emit(hour)


static func _sample(hour: float) -> Array:
	for i in KEYS.size() - 1:
		var a: Array = KEYS[i]
		var b: Array = KEYS[i + 1]
		if hour >= a[0] and hour <= b[0]:
			var t: float = (hour - float(a[0])) / maxf(0.001, float(b[0]) - float(a[0]))
			t = t * t * (3.0 - 2.0 * t)
			return [
				(a[1] as Color).lerp(b[1], t), (a[2] as Color).lerp(b[2], t), (a[3] as Color).lerp(b[3], t),
				lerpf(a[4], b[4], t), lerpf(a[5], b[5], t),
			]
	var last: Array = KEYS[-1]
	return [last[1], last[2], last[3], last[4], last[5]]
