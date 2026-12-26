extends Node3D
## The weather: one of the kinds of content/weather.json at a time. Which one is on at a date
## and hour is drawn, for each three hours, from the region's climate (by season and time of
## day) and the world seed. So a date always has the same weather, a save holds nothing of it,
## and a forecast (`forecast`) is only a look at what is drawn already.
##
## It does not change like a lamp. Cloud comes up from the sea and over the sky (`_front`),
## the wind freshens under it, the first drops fall, then the rain; afterwards the ground
## steams and dries in patches. What of it there is just now is in `_cloud`, `_rain`, `_fog`,
## `_heat` and `wet`, and the wind in core/wind.gd.
##
## Everything that cares reads this node (group "weather"); nothing else owns weather.

const Wind := preload("res://core/wind.gd")
const Swell := preload("res://core/swell.gd")
const InTheAir := preload("res://core/in_the_air.gd")
const NightLights := preload("res://core/night_lights.gd")

const KINDS_FILE := "res://content/weather.json"
const SLOT_HOURS := 3
## The first sign of what is coming is seen so long before it is there (h).
const AHEAD := 0.45
## Seconds a bank of cloud takes to cross the sky.
const FRONT_SECONDS := 26.0
## Fog, wind and thinning cloud take about so long to change (s).
const EASE_SECONDS := 10.0
## Rain by the second: the first drops, and once it has begun.
const FIRST_DROPS := 0.18
const RAIN_COMES := Vector2(0.022, 0.09)
const RAIN_GOES := 0.06
## The ground is soaked in so many seconds of the hardest rain.
const SOAKED_IN := 10.0
## From so much rain on, one gets wet in it.
const RAINS := 0.15
## From so wet on the ground mirrors what is on the screen, on the best devices.
const MIRRORS_FROM := 0.25
## Whoever is out in it is wet through in so many seconds, and dry again so long after.
const SOAKS_IN := 25.0
const DRIES_IN := 70.0
## Mist lies on the marshes about this hour, on calm mornings (its middle, and how long before
## and after): how thick, against fog, and how much more of it so near the ground (m over the sea).
const MIST := Vector2(6.4, 2.4)
const MIST_THICK := 0.8
const MIST_LOW := 0.25
const MIST_HIGH := 2.0
const LOOK_AROUND := 0.5
## What a city throws up at the sky by night, on a clear one and how many times as much under cloud,
## how far off it is all round you no more, and how far from it a third of it is left (m).
const TOWN_LIGHT := Vector3(0.05, 0.031, 0.031)
const TOWN_ON_CLOUD := 0.65
const TOWN_ROUND := 500.0
const TOWN_SEEN := 1100.0
## In a city as much of the light that is everywhere at night is gone: it has lamps.
const TOWN_DARKER := 0.15
## A great storm (`great` in the climate) floods the low streets in its first hours, and the
## water runs off in so many after it. What it broke off the trees lies there until the next day.
const FLOODS_IN := 5.0
const RUNS_OFF_IN := 12.0
const CLEARED_IN := Vector2(18.0, 28.0)
## The city shuts so long before one, with whatever has hours (h).
const SHUTS_BEFORE := 3.0
## A region that says nothing of its climate has this one.
const ANY_CLIMATE := {"always": {"clear": 5, "cloudy": 3, "rain": 2, "storm": 0.6, "fog": 1}}

static var _table: Dictionary = {}
## How far the low streets are under water, 0..1.
static var flood := 0.0

var day_night: Node
var climate: Dictionary = ANY_CLIMATE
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
var _heat := 0.0
var _breeze := 0.3
## How far over the sky the bank of cloud is that is coming, and how thick it is.
var _front := 0.0
var _front_cloud := 0.0
var _front_goes := 0.0  # so much of the sky a second
var _base_fog := 0.0
var _marshy := 0.0  # how much of a marsh it is round the camera
var _look_around := 0.0
var _town := Vector4(0.0, 1.0, 1.0, 1.0)  # which way the city is (x, z), how much it is all round, and how strong its light is here
var _town_in := 0.0
var _since := 0.0  # s that the light has not been made anew for
var _air: MeshInstance3D
var _told := Vector4.ZERO
var _flash := 0.0
var _thunder_in := INF
var _debris := 0.0
var _flood_told := -1.0
var _shut := -0.01
var _soaks := 0.0  # how wet those are who are out in it
var _soaks_told := 0.0
var _drawn := {}  # which three hours -> its kind
var _greats := {}  # which stretch of days -> its great storm, or {}
var _rng := RandomNumberGenerator.new()
var _sky_rng := RandomNumberGenerator.new()  # lightning; _rng is reseeded by scheduled()


func setup(p_day_night: Node, region: Dictionary) -> void:
	add_to_group("weather")
	_sky_rng.seed = randi()
	day_night = p_day_night
	climate = region.get("climate", ANY_CLIMATE)
	world_seed = int(region.get("world", {}).get("seed", 1))
	_base_fog = day_night.environment.fog_density
	day_night.environment.fog_height = float(region.get("world", {}).get("sea_level", -1.0)) + MIST_HIGH
	_air = InTheAir.new()
	add_child(_air)
	_air.night_lights = NightLights.new()
	add_child(_air.night_lights)
	settle()


## Every kind of weather there is: name -> what it is like.
static func kinds() -> Dictionary:
	if _table.is_empty():
		_table = JSON.parse_string(FileAccess.get_file_as_string(KINDS_FILE))
		_table.erase("_about")
	return _table


static func what_of(kind: String, what: String) -> float:
	return float(kinds()[kind].get(what, 0.0))


## The weather as it is once it has settled in, now (another day, another game).
func settle() -> void:
	state = forced if forced != "" else scheduled()
	_cloud = what_of(state, "cloud")
	_rain = what_of(state, "rain")
	_fog = what_of(state, "fog")
	_heat = what_of(state, "heat")
	_breeze = what_of(state, "wind")
	_front = 0.0
	if _rain >= RAINS:
		wet = 1.0
	elif forced == "" and what_of(kind_at(hours() - SLOT_HOURS), "rain") >= RAINS:
		wet = 1.0 - fposmod(hours(), SLOT_HOURS) / SLOT_HOURS
	else:
		wet = 0.0
	_shut = 1.01 if shuts() else -0.01  # (told in the next frame)
	flood = _flooding()
	_town_in = 0.0
	_soaks = float(_rain >= RAINS)
	_debris = _broken_off()
	Swell.strength = Swell.raised_by(_breeze)
	_blow(0.0)
	day_night.hurries = true


## Has it be so from now on, all at once: for a story, a picture or a test ("" gives it back
## to the schedule).
func at_once(kind: String, how_wet := -1.0) -> void:
	forced = kind
	settle()
	if how_wet >= 0.0:
		wet = how_wet


# --- When it is what -------------------------------------------------------------------------

## Hours since the first day began.
func hours() -> float:
	return day_night.day * 24.0 + day_night.time_of_day


## The weather the schedule gives for the current date and time.
func scheduled() -> String:
	return kind_at(hours())


## The weather the schedule gives for an hour, counted from the first day.
func kind_at(hour: float) -> String:
	var slot := floori(hour / SLOT_HOURS)
	if not _drawn.has(slot):
		if _drawn.size() > 64:
			_drawn.clear()
		_drawn[slot] = _draw_for(slot)
	return _drawn[slot]


func _draw_for(slot: int) -> String:
	var great := _great_makes(slot * SLOT_HOURS)
	if great != "":
		return great
	var day := floori(slot * SLOT_HOURS / 24.0)
	var likely := chances(day_night.season_on(day), (slot + 0.5) * SLOT_HOURS - day * 24.0)
	var total := 0.0
	for kind: String in likely:
		total += likely[kind]
	_rng.seed = hash([world_seed, "weather", slot])
	var pick := _rng.randf() * total
	for kind: String in likely:
		pick -= likely[kind]
		if pick <= 0.0:
			return kind
	return "clear"


## How often each kind comes at an hour of a day in a season, against the others: what the
## climate says of it for that season, or else for "always". A number, or a number and from
## which hour to which.
func chances(season: String, hour: float) -> Dictionary:
	var out := {}
	var likely: Dictionary = (climate.get("always", {}) as Dictionary).merged(climate.get(season, {}), true)
	for kind: String in likely:
		var one: Variant = likely[kind]
		if one is Array:
			var from := float(one[1])
			if fposmod(hour - from, 24.0) < fposmod(float(one[2]) - from, 24.0):
				out[kind] = float(one[0])
		else:
			out[kind] = float(one)
	return out


# A great storm comes a few times a year, in the months it can: in each stretch of `every` days
# there may be one, and the seed says whether, and when. It has its time before it and after.

## Of a stretch of days: {"from", "until"} (as `hours` counts), or {}.
func _great_in(stretch: int) -> Dictionary:
	if _greats.has(stretch):
		return _greats[stretch]
	var how: Dictionary = climate.get("great", {})
	var out := {}
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([world_seed, "great", stretch])
	if not how.is_empty() and dice.randf() < float(how["chance"]):
		var every := int(how["every"])
		var day := stretch * every + dice.randi_range(3, every - 4)
		var month: int = day_night.date_on(day)["month"]
		if day >= int(how.get("not_before", 0)) and month >= int(how["months"][0]) and month <= int(how["months"][1]):
			var from := day * 24.0 + dice.randi_range(0, 7) * SLOT_HOURS
			out = {"from": from, "until": from + snappedf(dice.randf_range(how["lasts"][0], how["lasts"][1]), SLOT_HOURS)}
	_greats[stretch] = out
	return out


## The great storm that is on, or begins within so many hours of one ({}: none).
func great_storm(hour: float, within: float) -> Dictionary:
	if not climate.has("great"):
		return {}
	var every := int(climate["great"]["every"]) * 24.0
	for stretch in range(floori(hour / every), floori((hour + within) / every) + 1):
		var one := _great_in(stretch)
		if not one.is_empty() and hour < one["until"] and hour + within >= one["from"]:
			return one
	return {}


## The kind that a great storm makes of the three hours from there on ("": none is near).
func _great_makes(hour: float) -> String:
	if not climate.has("great"):
		return ""
	var before: Array = climate["great"].get("before", [])
	var after: Array = climate["great"].get("after", [])
	var one := great_storm(hour - after.size() * SLOT_HOURS, (before.size() + after.size()) * SLOT_HOURS)
	if one.is_empty():
		return ""
	if hour < one["from"]:
		return before[before.size() - roundi((one["from"] - hour) / SLOT_HOURS)]
	if hour < one["until"]:
		return climate["great"]["kind"]
	return after[roundi((hour - one["until"]) / SLOT_HOURS)]


## Is the city shut for it?
func shuts() -> bool:
	if forced != "":
		return what_of(forced, "flood") > 0.0
	return not great_storm(hours(), SHUTS_BEFORE).is_empty()


## How far the low streets are under water by now, and how much lies about.
func _flooding() -> float:
	if forced != "":
		return what_of(forced, "flood")
	var one := great_storm(hours() - RUNS_OFF_IN, RUNS_OFF_IN)
	if one.is_empty():
		return 0.0
	return clampf((hours() - one["from"]) / FLOODS_IN, 0.0, 1.0) * clampf(1.0 - (hours() - one["until"]) / RUNS_OFF_IN, 0.0, 1.0)


func _broken_off() -> float:
	if forced != "":
		return what_of(forced, "flood")
	var one := great_storm(hours() - CLEARED_IN.y, CLEARED_IN.y)
	return 0.0 if one.is_empty() else clampf((hours() - one["from"]) / FLOODS_IN, 0.0, 1.0) * smoothstep(CLEARED_IN.y, CLEARED_IN.x, hours() - one["until"])


## How deep the water stands in a street there, 0 to 1. (wet.gdshaderinc draws the same.)
static func flooded_at(at: Vector3) -> float:
	if flood < 0.01:
		return 0.0
	var low := 0.5 + 0.5 * sin(at.x * 0.021 + 1.3 * sin(at.z * 0.013)) * cos(at.z * 0.019)
	return flood * smoothstep(0.52, 0.72, low) * smoothstep(2.0, 0.6, at.y)


## What is coming: for each three hours from now on, so many of them, {"hour" it begins (as
## `hours` counts), "kind", "wind"}. Those of now come first.
func forecast(slots: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var first := floori(hours() / SLOT_HOURS)
	for k in slots:
		var from := (first + k) * SLOT_HOURS
		var kind := kind_at(from)
		out.append({"hour": from, "kind": kind, "wind": Wind.way(from + 1.5) * what_of(kind, "wind")})
	return out


## The one word for a day: the worst of what falls between breakfast and night, or what there
## is most of.
func day_in_a_word(day: int) -> String:
	var count := {}
	var best := ""
	for slot in range(2, 7):
		var kind := kind_at(day * 24.0 + slot * SLOT_HOURS)
		count[kind] = count.get(kind, 0) + 1 + what_of(kind, "rain") * 10.0 + what_of(kind, "lightning") * 5.0
		if best == "" or count[kind] > count[best]:
			best = kind
	return best


func label() -> String:
	return Content.t("weather_" + state)


# --- As it goes ------------------------------------------------------------------------------

## The weather goes on with each new light (DayNight.fresh), for all the time since the last.
## Only the gusts, what falls and the edge of a bank of cloud are seen to move from picture to
## picture.
func _process(delta: float) -> void:
	_since += delta
	if day_night.fresh:
		day_night.fresh = false
		_go_on(_since, delta)
		_since = 0.0
	else:
		_blow(delta)
		if _front > 0.0:  # (its edge is seen to move)
			day_night.sky.put_front(clampf(_front + _front_goes * _since, 0.0, 1.0))
	_air.show_now(delta, 0.0 if under_water else _rain, 0.0 if under_water or _rain > 0.02 else smoothstep(0.15, 0.6, wet) * clampf(_sunny() * 1.5, 0.0, 1.0))


func _go_on(delta: float, picture: float) -> void:
	state = forced if forced != "" else scheduled()
	var looming := forced if forced != "" else kind_at(hours() + AHEAD)
	var soon := 1.0 - exp(-delta / EASE_SECONDS)
	_cloud_over(what_of(looming, "cloud"), delta, soon)
	_breeze = lerpf(_breeze, what_of(looming, "wind"), soon)
	_fog = lerpf(_fog, what_of(state, "fog"), soon)
	_heat = lerpf(_heat, what_of(state, "heat"), soon)
	# (No rain out of a blue sky: it waits for its cloud.)
	var falls := what_of(state, "rain") if _cloud > what_of(state, "cloud") - 0.15 else 0.0
	if falls > _rain:
		_rain = move_toward(_rain, falls, (RAIN_COMES.x if _rain < FIRST_DROPS else RAIN_COMES.y) * delta)
	else:
		_rain = move_toward(_rain, falls, RAIN_GOES * delta)
	if _rain > 0.05:
		wet = minf(1.0, wet + delta * _rain / SOAKED_IN)
	else:
		wet = maxf(0.0, wet - delta * (0.0025 + 0.003 * _sunny() + 0.002 * Wind.hard()))
	flood = move_toward(flood, _flooding(), delta * 0.03)
	_debris = move_toward(_debris, _broken_off(), delta * 0.03)
	_blow(picture)
	_apply(delta)


## More cloud comes over the sky as a bank, and only what is under it is dark; less of it
## thins out everywhere.
func _cloud_over(much: float, delta: float, soon: float) -> void:
	_front_goes = -1.0 / FRONT_SECONDS
	if much > _cloud + (0.02 if _front > 0.0 else 0.12):
		_front_cloud = much
		_front_goes = 1.0 / FRONT_SECONDS
		_front = minf(1.0, _front + delta / FRONT_SECONDS)
		_cloud = move_toward(_cloud, much, delta / FRONT_SECONDS * 2.2 * smoothstep(0.3, 0.8, _front))
	elif _front >= 1.0:
		_front = 0.0  # (it is over all of the sky: the sky is like that now)
		_cloud = much
	else:
		_front = move_toward(_front, 0.0, delta / FRONT_SECONDS)
		_cloud = lerpf(_cloud, much, soon)


func _blow(delta: float) -> void:
	var now := hours()
	Wind.blow(Wind.way(now) * _breeze * (1.0 + 0.2 * sin(now * 0.77 + 2.0) + 0.1 * sin(now * 1.9)), delta)


## How much the sun has to say, 0 to 1.
func _sunny() -> float:
	return (1.0 - Materials.night) * (1.0 - _cloud) * (1.0 + _heat)


## Mist over a marsh, of a calm morning.
func _mist(delta: float) -> float:
	var off := absf(day_night.time_of_day - MIST.x) / MIST.y
	if under_water or off >= 1.0:
		_marshy = 0.0
		return 0.0
	_look_around -= delta
	if _look_around <= 0.0:
		_look_around = LOOK_AROUND
		_marshy = lerpf(_marshy, _is_marsh(), 0.3)
	return (1.0 - off * off) * smoothstep(0.6, 0.35, Wind.hard()) * (1.0 - _rain) * _marshy


## What the city throws up at the sky and into the haze, and how much darker it is between its lamps.
func _light_of_the_town(delta: float, sky: Node3D, env: Environment) -> void:
	if Materials.night < 0.01:
		sky.town_light = Vector3.ZERO
		return
	_look_for_town(delta)
	var strong := Materials.night * _town.w * (1.0 - 0.35 * Materials.late)
	var thrown := TOWN_LIGHT * strong * (1.0 + _cloud * TOWN_ON_CLOUD)
	sky.town_light = thrown
	sky.town_way = Vector2(_town.x, _town.y)
	sky.town_round = _town.z
	env.ambient_light_energy *= 1.0 - TOWN_DARKER * strong * _town.z
	var haze := env.fog_light_color.srgb_to_linear()
	thrown *= 0.3 * _town.z
	env.fog_light_color = Color(haze.r + thrown.x, haze.g + thrown.y, haze.b + thrown.z).linear_to_srgb()


## Where the city is from the camera, now and then.
func _look_for_town(delta: float) -> void:
	_town_in -= delta
	if _town_in > 0.0:
		return
	_town_in = LOOK_AROUND
	var world := get_tree().get_first_node_in_group("world_root")
	var gen: RefCounted = world.world_gen if world else null
	var camera := get_viewport().get_camera_3d()
	if gen == null or camera == null:
		return
	var at := Vector2(camera.global_position.x, camera.global_position.z)
	var gap: float = maxf(gen.city_gap(at.x, at.y), 0.0)
	var way: Vector2 = ((gen.city_rect as Rect2).get_center() - at).normalized()
	_town = Vector4(way.x, way.y, 1.0 - smoothstep(0.0, TOWN_ROUND, gap), exp(-gap / TOWN_SEEN))


func _is_marsh() -> float:
	var world := get_tree().get_first_node_in_group("world_root")
	var gen: RefCounted = world.world_gen if world else null
	var camera := get_viewport().get_camera_3d()
	if gen == null or camera == null:
		return 0.0
	var at := camera.global_position
	return smoothstep(0.1, 0.5, gen.swamp(at.x, at.z, gen.height(at.x, at.z), gen.land(at.x, at.z))) * smoothstep(0.0, 40.0, gen.city_gap(at.x, at.z))


## Runs after DayNight has set this frame's sun and sky, and darkens them for the weather.
func _apply(delta: float) -> void:
	var sun: DirectionalLight3D = day_night.sun
	var sky: Node3D = day_night.sky
	var env: Environment = day_night.environment
	if _heat > 0.01:
		# A hard white light, and a sky bleached by it.
		var glare := _heat * _sunny() * 0.5
		sun.light_color = sun.light_color.lerp(Color.WHITE, glare)
		sun.light_energy *= 1.0 + glare * 0.16
		sky.zenith = sky.zenith.lerp(Color("6fa3d4"), glare * 0.55)
		sky.horizon = sky.horizon.lerp(Color("e9f0ee"), glare * 0.6)
	sun.light_energy *= pow(1.0 - _cloud, 1.5)  # (no hard shadows in the rain)
	env.ambient_light_energy *= 1.0 + _cloud * 0.25
	# Under cloud the whole sky is the color of the cloud, paler low down.
	var grey := Color(0.6, 0.64, 0.69) * lerpf(1.0, 0.3, Materials.night) * (1.0 - _rain * 0.28)
	var dull := _cloud * 0.85
	sky.zenith = sky.zenith.lerp(grey * 0.8, dull)
	sky.horizon = sky.horizon.lerp(grey * 1.15, dull)
	sky.glow = sky.glow.lerp(sky.horizon, dull)
	sky.ground = sky.ground.lerp(grey * 0.6, dull)
	sky.cloud_lit = sky.cloud_lit.lerp(grey * 1.1, _cloud)
	sky.cloud_dark = sky.cloud_dark.lerp(grey * (0.8 - _rain * 0.2), _cloud)
	sky.cover = _cloud
	sky.front = _front
	sky.front_cover = _front_cloud
	sky.stars *= 1.0 - _cloud
	var mist := _mist(delta) * MIST_THICK
	var fog := maxf(_fog, mist)
	sky.haze = maxf(maxf(fog, _rain * 0.6), _heat * 0.3)
	# (By night there is little to take away: more, and a road in the rain is a black hole.)
	env.ambient_light_color = env.ambient_light_color.lerp(grey * 1.1, dull * lerpf(0.7, 0.3, Materials.night))
	env.fog_light_color = env.fog_light_color.lerp(sky.horizon, maxf(dull, fog))
	_light_of_the_town(delta, sky, env)
	env.background_color = sky.horizon
	env.fog_density = _base_fog + fog * fog * 0.012
	mist *= MIST_LOW
	if absf(mist - env.fog_height_density) > 0.002 or (mist == 0.0 and env.fog_height_density != 0.0):
		env.fog_height_density = mist
	Materials.set_wet(wet)
	# (Where there is time for soft corners there is for what stands about to be seen in a wet street.)
	var mirrors := env.ssao_enabled and wet > MIRRORS_FROM and not under_water
	if env.ssr_enabled != mirrors:
		env.ssr_enabled = mirrors
	Materials.gloom = maxf(smoothstep(0.1, 0.4, _rain), smoothstep(0.5, 0.9, _fog))
	var air := Vector4(_rain, _heat * _sunny() * (1.0 - wet), _cloud, Materials.gloom)
	if not air.is_equal_approx(_told):
		_told = air
		RenderingServer.global_shader_parameter_set("air_now", air)
	var shut := move_toward(_shut, 1.0 if shuts() else 0.0, delta * 0.2)
	if shut != _shut:
		_shut = shut
		RenderingServer.global_shader_parameter_set("city_shut", shut)
	if absf(flood - _flood_told) > 0.003 or (flood == 0.0) != (_flood_told == 0.0):
		_flood_told = flood
		RenderingServer.global_shader_parameter_set("city_flood", flood)
	_soaks = move_toward(_soaks, float(_rain >= RAINS), delta / (SOAKS_IN if _rain >= RAINS else DRIES_IN))
	var soaks := 0.0 if _air.in_a_room() else _soaks
	if absf(soaks - _soaks_told) > 0.01 or (soaks == 0.0) != (_soaks_told == 0.0):
		_soaks_told = soaks
		RenderingServer.global_shader_parameter_set("city_soaks", soaks)
	_air.branches = _debris
	var flashed := _flash > 0.0
	_lightning(delta, sun, sky, env)
	# (Lightning, and what core/diving.gd does to the light under water, are of every picture.)
	day_night.hurries = flashed or _flash > 0.0 or under_water
	sky.changed = true
	day_night.settle_sun()


## In storms: a sudden flash that fades, and the thunder after it, the later the further off.
func _lightning(delta: float, sun: DirectionalLight3D, sky: Node3D, env: Environment) -> void:
	if _sky_rng.randf() < delta * 0.08 * what_of(state, "lightning") * smoothstep(0.5, 0.9, _rain):
		_flash = 1.0
		sky.bolt = _sky_rng.randf() * TAU
		_thunder_in = _sky_rng.randf_range(0.6, 5.0)
	if _flash > 0.0:
		sun.light_energy += _flash * 4.0
		env.ambient_light_energy += _flash * 1.5
		_flash = maxf(0.0, _flash - delta * 4.0)
	sky.flash = _flash
	_thunder_in -= delta
	if _thunder_in <= 0.0:
		_thunder_in = INF
		if not under_water:
			_air.thunder(_sky_rng.randf())


# --- What it does to those who are out in it -------------------------------------------------

## Does one get wet out there?
func raining() -> bool:
	return _rain >= RAINS


## How many of those who would be out on a dry day still are, on foot and at the wheel.
func who_goes_out() -> float:
	return 0.12 if shuts() else 1.0 - 0.5 * smoothstep(RAINS, 1.0, _rain)


func who_drives() -> float:
	return 0.35 if shuts() else 1.0


## So hard that a stall in the street packs up.
func pours() -> bool:
	return _rain > 0.85


## A day to fly a small plane for the fun of it.
func fair() -> bool:
	return _rain < 0.05 and _fog < 0.5 and Wind.rough() < 0.4


## How far anyone can see right now, as a share of a clear day's: fog takes up to 40 %,
## rain up to 15 % of what is left (a storm 0.68, rain 0.77, fog 0.6).
func sight() -> float:
	return (1.0 - _fog * 0.4) * (1.0 - _rain * 0.15)


## How much grip tyres have on the road right now, 1 when dry.
func grip() -> float:
	return 1.0 - wet * 0.35
