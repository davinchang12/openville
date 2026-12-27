extends Node
## The car radio: four stations that are on the air whether anyone listens or not, so getting
## back in you are further into the song, not at its start. One key goes along the dial and off
## its end into silence. A car keeps the station it was left on, plays on when you get out,
## and is heard from where it stands, dull through its closed doors.
##
## Between songs, and when there is something to tell, the station's host says a line, as a
## subtitle: about the weather, the hour, and what you have been up to, as those who only
## heard about it would put it.
##
## The songs (tools/make_radio.py) are not part of the game's own download: they lie beside
## it and are fetched when a station is first tuned to.

const SONGS := "res://content/radio/"
## Seconds the songs run, so that a station's place in them is known before they are here.
const STATIONS := [
	{"name": "NEON TIDE 88.4", "host": "Marisol Vane", "songs": {"tide_1": 83.08, "tide_2": 83.48}},
	{"name": "PELICAN GOLD 94.1", "host": "Big Desmond", "songs": {"gold_1": 77.14, "gold_2": 73.22}},
	{"name": "LOW LAMP 101.9", "host": "Ines Quill", "songs": {"lamp_1": 72.0, "lamp_2": 84.32}},
	{"name": "RUST BELT STATIC 106.6", "host": "Kit Harrow", "songs": {"rust_1": 80.0, "rust_2": 76.19}},
]
const OFF := -1
## Seconds the host has between two songs.
const TALK := 7.0
const LOUD := -7.0  # dB
const TALKED_OVER := -9.0
const FROM_OUTSIDE := 24.0  # m
## Left behind this far off (m), it is switched off.
const LEFT := 45.0
const NEWS_EVERY := 45.0
## This big a fee, or this many stars, is worth a word on the air.
const NEWS_MONEY := 250
const NEWS_STARS := 2

var station := OFF
var _world: Node
var _player: CharacterBody3D
var _inside: AudioStreamPlayer
var _outside: AudioStreamPlayer3D
var _song := ""  # what the players have in them
var _streams := {}  # song -> AudioStreamMP3
var _fetching := {}
var _car: Node3D
var _air := 0.0  # seconds since the stations went on the air
var _news: Array[String] = []
var _said := {}
var _talked := NEWS_EVERY
var _talking := 0.0
var _between := false
var _others := 0.0  # seconds since anybody else said something
var _dice := RandomNumberGenerator.new()


func setup(world: Node) -> void:
	_dice.seed = randi()
	_world = world
	_player = world.player
	_air = 1000.0 * fposmod(world.day_night.time_of_day, 1.7)
	_inside = AudioStreamPlayer.new()
	_outside = AudioStreamPlayer3D.new()
	_outside.max_distance = FROM_OUTSIDE
	_outside.unit_size = 3.0
	_outside.attenuation_filter_cutoff_hz = 1100.0
	_outside.attenuation_filter_db = -18.0
	for player: Node in [_inside, _outside]:
		player.bus = &"Music" if AudioServer.get_bus_index(&"Music") >= 0 else &"Master"
		# (Decoded as it plays: a browser would want a whole song unpacked first.)
		player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
		player.finished.connect(func() -> void: _song = "")
		add_child(player)
	var button := {"action": "radio", "icon": "radio", "at": Vector2(-196, -176), "size": 46.0, "when": func() -> bool: return false}
	world.touch.buttons.append(button.merged({"wheel": button.merged({"when": has_radio}, true)}))
	GameState.money_changed.connect(func(by: int) -> void:
		if by >= NEWS_MONEY:
			_hear_of("news_money"))
	world.wanted.stars_changed.connect(func(stars: int) -> void:
		if stars >= NEWS_STARS:
			_hear_of("news_chase"))
	GameState.crime.connect(_on_crime)
	GameState.subtitle.connect(func(speaker: String, _text: String) -> void:
		if station == OFF or speaker != STATIONS[station]["host"]:
			_others = 0.0)


## In a car with a roof and doors.
func has_radio() -> bool:
	return _has_one(_player.vehicle)


static func _has_one(car: Node3D) -> bool:
	return car != null and not car.def.get("rider_visible", false) and not car.get("water")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("radio") and has_radio() and not _player.aiming and not (_player.phone and _player.phone.has_the_pad()):
		tune(OFF if station == STATIONS.size() - 1 else station + 1)


func tune(to: int) -> void:
	station = to
	if _car:
		_car.set_meta("station", to)
	_song = ""
	_inside.stop()
	_outside.stop()
	if to != OFF:
		Audio.play_ui("sounds/tuning.wav", -14.0)
	GameState.notify(STATIONS[to]["name"] if to != OFF else Content.t("radio_off"))


## What a station has on now: {"song", "at" (seconds into it)}, or {"talk": seconds into it}
## between two songs.
func on_air(which: int, when := _air) -> Dictionary:
	var songs: Dictionary = STATIONS[which]["songs"]
	var cycle := 0.0
	for song: String in songs:
		cycle += songs[song] + TALK
	# (No two stations are at the same place in their round.)
	var at := fposmod(when + which * 37.0, cycle)
	for song: String in songs:
		if at < songs[song]:
			return {"song": song, "at": at}
		at -= songs[song]
		if at < TALK:
			return {"talk": at}
		at -= TALK
	return {"talk": 0.0}


func _process(delta: float) -> void:
	_air += delta
	_talked += delta
	_others += delta
	_talking = maxf(0.0, _talking - delta)
	var car: Node3D = _player.vehicle
	if car and car != _car:
		_get_in(car)
	if _car and (not is_instance_valid(_car) or not _car.is_inside_tree() or _car.wrecked or _car.sunk or _car.global_position.distance_to(_player.global_position) > LEFT):
		_car = null
	# (The engine mixes the songs itself, 93 ms ahead in a browser: in the long pictures the city makes
	# while the screen is dark they would break up. They go on from where they are by then.)
	var broken_up: bool = _world.city != null and _world.city.get("unseen") == true
	if _car == null or station == OFF or not _has_one(_car) or broken_up:
		if _inside.playing or _outside.playing:
			_inside.stop()
			_outside.stop()
			_song = ""
		return
	var in_it := car == _car
	var now := on_air(station)
	if now.has("talk"):
		if not _between:
			_between = true
			_speak(in_it)
	else:
		_between = false
		if _news.size() > 0 and _talked > NEWS_EVERY and in_it:
			_speak(true)
		_play(now["song"], now["at"], in_it)
	_fetch_next()
	var loud := LOUD + (TALKED_OVER if _talking > 0.0 else 0.0)
	_inside.volume_db = move_toward(_inside.volume_db, loud, delta * 24.0)
	_outside.volume_db = loud + 4.0
	_outside.global_position = _car.global_position + Vector3.UP


func _get_in(car: Node3D) -> void:
	_car = car
	if not _has_one(car):
		return
	# Whoever drove it last liked something: always the same, for the same car.
	if not car.has_meta("station"):
		car.set_meta("station", absi(hash(car.key + car.vehicle_id)) % STATIONS.size())
	station = car.get_meta("station")
	_song = ""
	if station != OFF:
		GameState.notify(STATIONS[station]["name"])


func _play(song: String, at: float, in_it: bool) -> void:
	var player: Node = _inside if in_it else _outside
	var other: Node = _outside if in_it else _inside
	if _song == song and player.playing:
		return
	other.stop()
	var stream: AudioStreamMP3 = _streams.get(song)
	if stream == null:
		_fetch(song)
		return
	if at > stream.get_length() - 0.3:
		return  # (as good as over)
	_song = song
	player.stream = stream
	player.play(at)


# --- Getting the songs ----------------------------------------------------------------------

func _fetch_next() -> void:
	# (The other song of the station, so that there is no wait when it comes round.)
	for song: String in STATIONS[station]["songs"]:
		_fetch(song)


## From beside the game: a file on disk, or on the web a file on the page's own server.
func _fetch(song: String) -> void:
	if _streams.has(song) or _fetching.has(song):
		return
	_fetching[song] = true
	var file := SONGS + song + ".mp3"
	if FileAccess.file_exists(file):
		_keep(song, FileAccess.get_file_as_bytes(file))
		return
	if not OS.has_feature("web"):
		return
	var page := String(JavaScriptBridge.eval("new URL('radio/%s.mp3', window.location.href).href" % song, true))
	var request := HTTPRequest.new()
	add_child(request)
	request.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		request.queue_free()
		if result == HTTPRequest.RESULT_SUCCESS and code == 200:
			_keep(song, body)
		else:
			get_tree().create_timer(30.0).timeout.connect(func() -> void: _fetching.erase(song)))
	if request.request(page) != OK:
		request.queue_free()


func _keep(song: String, bytes: PackedByteArray) -> void:
	var stream := AudioStreamMP3.new()
	stream.data = bytes
	# (Two stations' songs at most stay unpacked in memory.)
	if _streams.size() >= 4:
		for old: String in _streams.keys():
			if not STATIONS[station]["songs"].has(old):
				_streams.erase(old)
				_fetching.erase(old)
	_streams[song] = stream


# --- The host ---------------------------------------------------------------------------------

func _on_crime(kind: String, _where: Vector3, by: Node) -> void:
	if by != _player:
		return
	if kind in ["car_theft", "carjack", "carjack_cop"]:
		_hear_of("news_car")
	elif kind in ["run_over", "hit_and_run", "run_over_cop"]:
		_hear_of("news_road")
	elif kind in ["gunfire", "shooting"]:
		_hear_of("news_shots")
	elif kind in ["assault", "assault_cop"]:
		_hear_of("news_fight")


## Something to tell: for other systems too (a job done, a race won). `key` is a line in
## content/ui/strings.json, with as many ways to say it as there are "key_2", "key_3"...
func _hear_of(key: String) -> void:
	if not _news.has(key):
		_news.append(key)
	if _news.size() > 4:
		_news.pop_front()


## The host's next line: news if there is any, else the weather or the hour, and never the
## same twice running.
func next_line() -> String:
	if not _news.is_empty():
		return _one_of(_news.pop_front())
	var hour: float = _world.day_night.time_of_day
	var about := ["host_weather_" + _world.weather.state, "host_night" if hour < 5.5 or hour > 21.0 else "host_morning" if hour < 11.0 else "host_day", "host_city"]
	if _dice.randi() % (2 if _great().has("from") else 4) == 0:
		return _forecast()
	return _one_of(about[_dice.randi() % about.size()])


## A great storm that is on or will be within three days.
func _great() -> Dictionary:
	return _world.weather.great_storm(_world.weather.hours(), 72.0)


## What tomorrow will be like: it will.
func _forecast() -> String:
	var great := _great()
	if great.has("from") and _world.weather.hours() < great["from"]:
		return Content.t("host_great", [Content.t("weekday_%d" % _world.day_night.date_on(floori(great["from"] / 24.0))["weekday"])])
	var kind: String = _world.weather.day_in_a_word(_world.day_night.day + 1)
	return Content.t("host_tomorrow", [Content.t("weather_" + kind).to_lower()])


func _one_of(key: String) -> String:
	var ways := 1
	while Content.t("%s_%d" % [key, ways + 1]) != "%s_%d" % [key, ways + 1]:
		ways += 1
	var way: int = (_said.get(key, _dice.randi() % ways) + 1) % ways
	_said[key] = way
	return Content.t(key if way == 0 else "%s_%d" % [key, way + 1])


func _speak(in_it: bool) -> void:
	if not in_it or _others < 5.0:
		return  # (never over somebody who matters)
	_talked = 0.0
	_talking = 5.0
	GameState.say(STATIONS[station]["host"], next_line())


func save() -> Dictionary:
	return {"news": _news} if not _news.is_empty() else {}


func restore(data: Dictionary) -> void:
	_news.assign(data.get("news", []))
	_car = null
	_song = ""
	_inside.stop()
	_outside.stop()
