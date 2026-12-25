extends RefCounted
## The weather (core/weather.gd) as you would notice it: a date has its own and the forecast
## knows it, a storm is seen coming before it is felt, wet streets cost grip until they have
## dried, one wind moves whatever there is to move, and people go in out of the rain.

const Weather := preload("res://core/weather.gd")
const Wind := preload("res://core/wind.gd")
const Swell := preload("res://core/swell.gd")

var _t: Node
var _main: Node
var _sky: Node
var _clock: Node


func run(t: Node) -> void:
	_t = t
	_main = await t.world()
	_sky = _main.weather
	_clock = _main.day_night
	_clock.paused = true
	_the_same_again()
	_by_the_season()
	await _the_great_storm()
	await _what_the_phone_says()
	t.quickly()
	await _it_comes()
	await _it_goes()
	await _one_wind()
	t.quickly(false)
	await _under_a_roof()
	_what_it_takes()
	await _people_mind_it()
	await _they_leave_the_beach()


## Until `what` is so, or so many seconds of the game have gone by: how long it took, or -1.
func _until(what: Callable, seconds: float) -> float:
	var gone := 0.0
	while gone < seconds:
		if what.call():
			return gone
		await _t.get_tree().process_frame
		gone += _t.get_process_delta_time()
	return gone if what.call() else -1.0


# --- When it is what ------------------------------------------------------------------------

func _at(hours: float) -> String:
	_clock.day = floori(hours / 24.0)
	_clock.set_time(fposmod(hours, 24.0))
	_sky.settle()
	return _sky.state


func _the_same_again() -> void:
	_sky.forced = ""
	var year := {}
	for slot in 365 * 8:
		var kind: String = _sky.kind_at(slot * 3.0 + 1.0)
		year[kind] = year.get(kind, 0) + 1
	var climate: Dictionary = _main.region["climate"]
	var missing := Weather.kinds().keys().filter(func(kind: String) -> bool: return not year.has(kind) and climate.values().any(func(one: Variant) -> bool: return one is Dictionary and one.has(kind)))
	_t.check(missing.is_empty() and year.size() >= 9, "in a year there is every kind of weather the climate names: %s %s" % [year, missing])
	# Another game begun in the same region, on whatever day: the same weather on the same dates.
	var other := Weather.new()
	other.day_night = _clock
	other.climate = climate
	other.world_seed = _sky.world_seed
	var differs := 0
	for slot in range(400, 0, -7):
		if other.kind_at(slot * 3.0) != _sky.kind_at(slot * 3.0):
			differs += 1
	other.free()
	_t.check(differs == 0, "a date has the same weather in every game (%d differ)" % differs)
	# What is forecast is what comes.
	_at(5 * 24.0 + 7.0)
	var said: Array = _sky.forecast(24)
	var word: String = _sky.day_in_a_word(7)
	var wrong := 0
	var on_the_day := []
	for one: Dictionary in said:
		var came := _at(one["hour"] + 1.5)
		if came != one["kind"]:
			wrong += 1
		if _clock.day == 7 and _clock.time_of_day > 6.0 and _clock.time_of_day < 21.0:
			on_the_day.append(came)
	_t.check(wrong == 0 and said.size() == 24, "three days of forecast, and it is right every time (%d wrong)" % wrong)
	_t.check(on_the_day.has(word), "the word for a day is something that comes on it (%s of %s)" % [word, on_the_day])
	_at(9.0)


func _by_the_season() -> void:
	var summer: Dictionary = _sky.chances("summer", 14.0)
	var winter: Dictionary = _sky.chances("winter", 14.0)
	_t.check(summer.has("hot") and summer.has("downpour") and not winter.has("hot") and not winter.has("downpour"), "it is hot on a summer's afternoon, with sudden rain, and not in winter")
	_t.check(_sky.chances("winter", 6.0).get("fog", 0.0) > 0.0 and not winter.has("fog"), "fog is a thing of the early morning")


func _the_great_storm() -> void:
	var great: Array[Dictionary] = []
	for stretch in 13:
		var one: Dictionary = _sky._great_in(stretch)
		if not one.is_empty():
			great.append(one)
	_t.check(great.size() >= 2 and great.size() <= 6, "a tropical storm comes a few times a year (%d in the first)" % great.size())
	if great.is_empty():
		return
	var from: float = great[0]["from"]
	var until: float = great[0]["until"]
	_t.check(from >= 6 * 24.0 and _clock.date_on(floori(from / 24.0))["month"] in range(6, 12), "in its season, and not in your first days")
	_t.check(_at(from - 60.0) != "tropical_storm" and _sky.great_storm(_sky.hours(), 72.0).get("from") == from and not _sky.shuts(), "it is told of days ahead, and the city goes about its day")
	var shop := [9, 21]
	_t.check(_at(from + 1.0) == "tropical_storm" and _sky.shuts() and not _main.open_now(shop) and _main.open_now([0, 24]), "when it is there the shops are shut, and what never shuts is open")
	_t.check(Wind.hard() > 1.0 and _sky.who_goes_out() < 0.2, "it blows harder than any other storm (%.1f), and hardly anybody is out" % Wind.hard())
	var low := Vector3.ZERO
	_at(minf(from + 6.0, until - 1.0))
	for k in 60:
		if Weather.flooded_at(Vector3(k * 7.0, 0.0, 26.0)) > Weather.flooded_at(low):
			low = Vector3(k * 7.0, 0.0, 26.0)
	_t.check(Weather.flooded_at(low) > 0.9 and _sky._debris > 0.9, "low streets are under water, and branches lie about (%s)" % low)
	_at(until + 14.0)
	_t.check(Weather.flood == 0.0 and _sky._debris > 0.5 and not _sky.shuts(), "half a day later the water has gone, and the branches are still there")
	_at(until + 40.0)
	_t.check(_sky._debris == 0.0, "the day after they are cleared away")
	_at(9.0)
	await _t.frames(1)


func _what_the_phone_says() -> void:
	var phone: Control = _main.phone
	_main.hud._root.size = Vector2(1280, 720)
	_at(3 * 24.0 + 10.0)
	phone.toggle()
	phone._open_app("weather")
	for k in 4:
		await _t.get_tree().process_frame
	var words := PackedStringArray()
	for label: Label in phone._screens["weather"].find_children("*", "Label", true, false):
		words.append(label.text)
	var next: Dictionary = _sky.forecast(2)[1]
	_t.check(words.has(_sky.label()) and words.has("%02d:00" % (int(next["hour"]) % 24)) and words.has(Content.t("weather_" + next["kind"])) and words.has(Content.t("weekday_%d" % _clock.date_on(4)["weekday"])),
			"the phone has the weather of now, of the hours to come and of the next days")
	phone.toggle()


# --- As it comes and goes -------------------------------------------------------------------

func _it_comes() -> void:
	_clock.set_time(12.0)
	_sky.at_once("clear", 0.0)
	await _t.frames(2)
	var sun: float = _clock.sun.light_energy
	var car: Node3D = _main.get_tree().get_first_node_in_group("vehicle")
	_sky.forced = "storm"
	await _until(func() -> bool: return _sky._front > 0.25, 40.0)
	_t.check(_clock.sky.front > 0.2 and _sky._rain == 0.0 and _clock.sun.light_energy > sun * 0.8, "a storm shows first as a bank of cloud over the sea, while the sun still shines on you")
	await _until(func() -> bool: return _sky.raining(), 60.0)
	var dark: float = _clock.sun.light_energy
	_t.check(dark < sun * 0.4 and Wind.hard() > 0.5 and _sky._cloud > 0.8, "before you get wet the sky is dark and the wind is up (%.2f)" % Wind.hard())
	_t.check(_sky.wet < 0.35 and car._road_grip() > 0.85, "the first drops do not soak the road (%.2f)" % _sky.wet)
	var soaked := await _until(func() -> bool: return _sky.wet > 0.95, 40.0)
	_t.check(soaked >= 0.0 and car._road_grip() < 0.68 and _sky._air.visible, "then it pours, and tyres have lost a third of their grip (%.2f)" % car._road_grip())
	_t.check(_sky.sight() < 0.75, "and nobody sees as far as before (%.2f)" % _sky.sight())


func _it_goes() -> void:
	var car: Node3D = _main.get_tree().get_first_node_in_group("vehicle")
	_sky.forced = "clear"
	await _until(func() -> bool: return _sky._rain == 0.0, 60.0)
	_t.check(_sky.wet > 0.8 and car._road_grip() < 0.75, "the rain is over and the street is still wet")
	var dries := await _until(func() -> bool: return _sky.wet == 0.0, 400.0)
	_t.check(dries > 60.0 and car._road_grip() == 1.0, "it dries in some minutes, and grips again (%.0f s)" % dries)


# --- The wind -------------------------------------------------------------------------------

func _one_wind() -> void:
	_sky.at_once("clear")
	var fair := Swell.strength
	_t.check(Wind.rough() == 0.0 and Wind.carries() == Vector3.ZERO and _sky.fair(), "in a breeze nothing in the air is thrown about, and planes go up for fun")
	_sky.at_once("storm")
	_t.check(Swell.strength > fair * 2.0 and not _sky.fair(), "in a storm the sea runs high (%.1f times, %.1f in a breeze)" % [Swell.strength, fair])
	var out := deg_to_rad(Swell.WAVES[0][0])
	var worst := 0.0
	for day in 60:
		worst = maxf(worst, absf(angle_difference(out, atan2(Wind.way(day * 24.0 + 9.0).z, Wind.way(day * 24.0 + 9.0).x))))
	_t.check(worst > 0.1 and worst < 0.7, "the wind comes off the sea, not from the same quarter every day (%.0f degrees at most)" % rad_to_deg(worst))
	# Under a canopy it takes you along.
	var player: CharacterBody3D = _main.player
	var chute: Node = _main.systems["parachute"]
	chute.process_mode = Node.PROCESS_MODE_INHERIT
	var was := player.global_position
	var went := {}
	for kind: String in ["clear", "storm"]:
		_sky.at_once(kind)
		player.global_position = was + Vector3(0, 320, 0)
		player.velocity = Vector3(0, -20, 0)
		player.set_facing(0.0)
		chute.packed = true
		await _until(func() -> bool: return chute.state == &"fall", 4.0)
		chute.open()
		await _until(func() -> bool: return chute._filled >= 1.0, 6.0)
		var from := player.global_position
		var ahead := Vector3.FORWARD.rotated(Vector3.UP, chute._heading)
		await _until(func() -> bool: return false, 4.0)
		var moved := player.global_position - from
		went[kind] = (moved - ahead * moved.dot(ahead)).dot(Wind.now.normalized())
		chute.cut_away()
		await _t.frames(2)
		if chute.state != &"":
			chute._done(player, Vector3.ZERO)
	_t.check(went["storm"] > went["clear"] + 3.0, "a storm carries a parachute along with it (%.1f m in four seconds, %.1f in a breeze)" % [went["storm"], went["clear"]])
	player.global_position = was
	player.velocity = Vector3.ZERO
	_sky.at_once("clear", 0.0)


func _under_a_roof() -> void:
	var roof := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(4, 0.2, 4)
	roof.add_child(shape)
	_main.add_child(roof)
	roof.global_position = Vector3(40, 303, 40)
	await _t.frames(3)
	_t.check(_sky._air._how_dry(Vector3(40, 300, 40)) > 2.0 and _sky._air._how_dry(Vector3(50, 300, 40)) == 0.0, "under a roof no drop falls beside you, next to it they do")
	roof.queue_free()


# --- People ---------------------------------------------------------------------------------

## Those of the street that have the rain in mind: under an umbrella, a paper or a roof.
func _minding() -> Array:
	return _walkers().filter(func(p: Node3D) -> bool: return p.job.get("scenario", {}).get("wet", false))


func _walkers() -> Array:
	return _main.npc_root.get_children().filter(func(p: Node3D) -> bool: return p.role == &"pedestrian" and p.state in ["walk", "busy"])


func _people_mind_it() -> void:
	_main = await _t.world(true)
	_sky = _main.weather
	_clock = _main.day_night
	_clock.paused = true
	_clock.set_time(13.0)
	_sky.at_once("clear", 0.0)
	_main.systems["events"].process_mode = Node.PROCESS_MODE_DISABLED
	var scenarios: Node = _main.systems["scenarios"]
	await _until(func() -> bool: return not scenarios._starting, 3.0)
	_t.check(_minding().is_empty(), "nobody has an umbrella up under a blue sky")
	var car: Node3D = _main.traffic.cars()[0]
	var fair: float = car.mind.cruise(10.0)
	# Someone with a shop to stand at on their side of the block.
	var one: Node3D = null
	var spot := {}
	for person: Node3D in _walkers():
		for place: Dictionary in scenarios.spots(person) if one == null else []:
			if place["place"] == "front":
				one = person
				spot = place
	_t.check(one != null, "somebody has a shop on their round")
	_t.quickly()
	_sky.at_once("rain")
	await _until(func() -> bool: return _minding().size() * 2 > _walkers().size(), 20.0)
	_t.check(_minding().size() * 2 > _walkers().size(), "it rains, and most of them do something about it (%d of %d)" % [_minding().size(), _walkers().size()])
	var dressed := _minding().all(func(p: Node3D) -> bool: return p.job["scenario"]["place"] != "round" or (p._body.pose in ["umbrella", "shield"] and p._body.get_meta(&"prop", "") != ""))
	_t.check(dressed, "whoever walks on has something over the head")
	_t.check(car.mind.cruise(10.0) < fair * 0.85 and _sky.who_goes_out() < 0.8, "drivers go slower, and fewer people come out")
	if one:
		one.position = spot["at"] + (one._ring[one._index] - spot["at"]).limit_length(3.0)
		one.job = {}
		one.state = "walk"
		one.visible = true
		one.needed = true  # (far from you as they are, they would stand still)
		var goes: bool = scenarios.begin(Content.kinds("scenarios")["base.wait_under_awning"].merged({"people": [1, 1]}, true), spot, one, false)
		var there := await _until(func() -> bool: return one._arrived, 15.0)
		# (To within a stride: time runs ten times as fast here.)
		_t.check(goes and there >= 0.0 and one.position.distance_to(spot["at"]) < 1.0, "someone runs for a shop's awning and stands under it (%.0f s, %.2f m off, %s)" % [there, one.position.distance_to(spot["at"]), one.state])
		one.needed = false
	_sky.at_once("clear", 0.0)
	var over := await _until(func() -> bool: return _minding().is_empty(), 20.0)
	_t.check(over >= 0.0 and (one == null or one._body.get_meta(&"prop", "") == ""), "it stops, and they come out again with nothing in their hands (%.0f s)" % over)


func _they_leave_the_beach() -> void:
	var scenarios: Node = _main.systems["scenarios"]
	var start: Vector3 = _main.pier.get_meta("start")
	_main.player.global_position = start + Vector3.UP * 0.3
	_main.player.velocity = Vector3.ZERO
	await _until(func() -> bool: return scenarios._visitors.size() >= 3, 20.0)
	_t.check(scenarios._visitors.size() >= 3, "there are people on the beach")
	_sky.at_once("rain")
	var gone := await _until(func() -> bool: return scenarios._visitors.all(func(v: Variant) -> bool: return not is_instance_valid(v) or v.is_queued_for_deletion() or v.job.has("home")), 10.0)
	await _until(func() -> bool: return false, 3.0)
	_t.check(gone >= 0.0 and scenarios._visitors.all(func(v: Variant) -> bool: return not is_instance_valid(v) or v.job.has("home")), "it rains, and all of them leave it")
	_t.quickly(false)


## What a picture's worth of it takes. (Said, not held against anything: machines differ.)
func _what_it_takes() -> void:
	for kind: String in ["clear", "storm"]:
		_sky.at_once(kind)
		var from := Time.get_ticks_usec()
		for k in 2000:
			_sky._process(0.0001)
		print("WEATHER takes %.3f ms a picture in %s" % [(Time.get_ticks_usec() - from) / 2000.0 / 1000.0, kind])
	_sky.at_once("clear", 0.0)
