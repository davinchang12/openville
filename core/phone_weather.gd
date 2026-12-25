extends "res://core/phone_app.gd"
## The weather on the phone: how it is, the next day of it by three hours, and a word for each
## of the days after. It says what core/weather.gd has drawn already, so it is never wrong.

const Hunting := preload("res://core/hunting.gd")
const Wind := preload("res://core/wind.gd")

const SLOTS := 8
const DAYS := 4
## A great storm is told of so long before (h).
const WARNS := 96.0

var _of := ""


func _process(_delta: float) -> void:
	# (Written anew when the three hours are over, or what there is changes.)
	if is_visible_in_tree() and _now() != _of:
		refresh()


func _now() -> String:
	return "%s/%d" % [world.weather.state, floori(world.weather.hours() / world.weather.SLOT_HOURS)]


func fill() -> void:
	_of = _now()
	var sky: Node = world.weather
	words(sky.label(), Style.TEXT, 30)
	words(Hunting.wind_words(Wind.now), Style.MUTED, 14)
	var great: Dictionary = sky.great_storm(sky.hours(), WARNS)
	if not great.is_empty():
		var day: int = world.day_night.date_on(floori(great["from"] / 24.0))["weekday"]
		words(Content.t("forecast_great", [Content.t("weekday_%d" % day), "%02d:00" % posmod(int(great["from"]), 24)]) if sky.hours() < great["from"] else Content.t("forecast_great_now"), Style.WORK, 14)
	note(Content.t("forecast_next"))
	for one: Dictionary in sky.forecast(SLOTS).slice(1):
		row(StringName("sky_" + String(one["kind"])), "%02d:00" % posmod(int(one["hour"]), 24), Content.t("weather_" + String(one["kind"])), _blows(one["wind"]), Style.MUTED)
	note(Content.t("forecast_days"))
	var clock: Node = world.day_night
	for k in range(1, DAYS + 1):
		var kind: String = sky.day_in_a_word(clock.day + k)
		row(StringName("sky_" + kind), Content.t("weekday_%d" % clock.date_on(clock.day + k)["weekday"]), Content.t("weather_" + kind))


## "4 E": how hard, as sailors count it (0 to 12), and from where.
static func _blows(wind: Vector3) -> String:
	var from := Hunting.compass(-wind)
	return "%s %d" % [from, sailors(wind.length())]


## A storm, a wind of 1, is a 9 of theirs.
static func sailors(hard: float) -> int:
	return clampi(roundi(9.0 * pow(hard, 0.75)), 0, 12)
