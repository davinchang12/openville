extends RefCounted
## core/radio.gd: stations that go on whether anyone listens or not, their songs, and hosts
## who have heard about it.

const Radio := preload("res://core/radio.gd")


func run(t: Node) -> void:
	var weight := 0
	var right := true
	var lengths := []
	for station: Dictionary in Radio.STATIONS:
		for song: String in station["songs"]:
			var bytes := FileAccess.get_file_as_bytes(Radio.SONGS + song + ".mp3")
			weight += bytes.size()
			var stream := AudioStreamMP3.new()
			stream.data = bytes
			lengths.append(snappedf(stream.get_length(), 0.1))
			right = right and stream.get_length() > 60.0 and absf(stream.get_length() - station["songs"][song]) < 0.3
	t.check(Radio.STATIONS.size() >= 3 and right, "each station has its songs, a minute or more, as long as it thinks they are (%s)" % str(lengths))
	t.check(weight < 7_000_000, "all of them weigh %.1f MB" % (weight / 1e6))

	var main: Node = await t.world()
	var radio: Node = main.systems["radio"]
	var player: CharacterBody3D = main.player
	var spots := []
	for i in Radio.STATIONS.size():
		spots.append(radio.on_air(i, 500.0))
	var later: Dictionary = radio.on_air(0, 510.0)
	t.check(spots[0] != spots[1] and (later != spots[0]), "each is somewhere else in its songs, and further on ten seconds later")
	t.check(not radio.has_radio(), "on foot there is no radio")
	var car: Node3D = t._first_vehicle("base.hatchback")
	player.enter_vehicle(car)
	await t.frames(10)
	t.check(radio.station != Radio.OFF and radio.has_radio(), "in a car it is on (%s)" % Radio.STATIONS[radio.station]["name"])
	# To where a song is on: ten seconds into the first one of this station.
	for i in 400:
		if radio.on_air(radio.station).get("at", 0.0) > 5.0 and radio.on_air(radio.station).get("at", 0.0) < 40.0:
			break
		radio._air += 1.0
	await t.frames(10)
	t.check(radio._inside.playing and not radio._outside.playing, "and heard inside it")
	main.city.set("unseen", true)
	await t.frames(2)
	var silent: bool = not radio._inside.playing and not radio._outside.playing
	main.city.set("unseen", false)
	await t.frames(3)
	t.check(silent and radio._inside.playing, "silent while the dark is spent on long pictures, in which it would break up, and on again after them")
	player.exit_vehicle()
	await t.frames(10)
	t.check(radio._outside.playing and not radio._inside.playing and radio._outside.global_position.distance_to(car.global_position) < 2.0, "got out, it plays on where the car stands")
	player.global_position = car.global_position + Vector3(0, 0, 60)
	await t.frames(10)
	t.check(not radio._outside.playing, "left behind, it is off")
	player.enter_vehicle(car)
	await t.frames(3)
	var dial := []
	for i in 5:
		dial.append(radio.station)
		radio.tune(Radio.OFF if radio.station == Radio.STATIONS.size() - 1 else radio.station + 1)
	var all := dial.duplicate()
	all.sort()
	t.check(all == [-1, 0, 1, 2, 3], "one key goes through all of them and off (%s)" % str(dial))
	radio.tune(2)
	player.exit_vehicle()
	player.enter_vehicle(car)
	await t.frames(3)
	t.check(radio.station == 2, "a car stays on the station it was left on")

	radio._news.clear()
	GameState.crime.emit("car_theft", Vector3.ZERO, player)
	var line: String = radio.next_line()
	t.check(line in [Content.t("news_car"), Content.t("news_car_2")], "a stolen car is news: %s" % line)
	var small_talk: String = radio.next_line()
	t.check(small_talk != "" and not small_talk.begins_with("host_") and not small_talk.begins_with("news_"), "with no news there is something to say all the same: %s" % small_talk)
	var said := []
	for i in 4:
		said.append(radio._one_of("host_city"))
	t.check(said[0] != said[1] and said[1] != said[2] and said[2] != said[3], "and never the same twice running")
	player.exit_vehicle()
