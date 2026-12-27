extends SceneTree
## What becomes of the cars of a street, in numbers: how many park, drive off, deliver, set
## somebody down in an hour of play, how long a car is about, and how often one stands still for
## longer than a minute with nothing that explains it (JAM). The player is stood in one district
## after the other and nobody plays.
##
##   godot --headless --fixed-fps 60 --path . -s tests/traffic_life.gd -- --seed=1 [--minutes=4]
##
## It runs on a build without core/trips.gd too, so two builds can be put side by side.

const Screen := preload("res://core/screen.gd")
## district, hour
const STANDS := [["heron_beach", 13.0], ["glasswater", 8.5], ["glasswater", 17.5], ["banyan_gardens", 6.5], ["banyan_gardens", 19.0], ["heron_beach", 22.0]]
const JAM := 60.0
const STILL := 0.3

var _since := {}  # car -> [first seen, still since, told]
var _lives := PackedFloat32Array()
var _jams := 0
var _longest := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var dice := 1
	var minutes := 4.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			dice = int(arg.trim_prefix("--seed="))
		elif arg.begins_with("--minutes="):
			minutes = float(arg.trim_prefix("--minutes="))
	seed(dice)
	Screen.by_the_clock = false
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	main.weather.forced = "clear"
	main.day_night.paused = true
	var player: Node3D = main.player
	player.set_physics_process(false)
	player.set_process(false)
	var middles: Dictionary = main.city.lots.district_middles()
	var trips: Node = main.systems.get("trips")
	for stand: Array in STANDS:
		if not middles.has(stand[0]):
			print("LIFE no district %s, there are %s" % [stand[0], middles.keys()])
			continue
		var on: Vector2 = main.city.plan.pavement(middles[stand[0]])
		main.day_night.set_time(stand[1])
		player.global_position = Vector3(on.x, 0.2, on.y)
		main.camera_rig.snap_to_target()
		main.city.settle(player.global_position)
		_since.clear()
		for k in 1800:
			await physics_frame
		_since.clear()
		_lives.clear()
		_jams = 0
		_longest = 0.0
		var was: Dictionary = trips.counts.duplicate() if trips else {}
		var ends: Dictionary = trips.ends.duplicate() if trips else {}
		var cars := 0.0
		var looks := 0
		for k in int(minutes * 3600.0):
			await physics_frame
			if k % 30 == 0:
				cars += _look(k / 60.0)
				looks += 1
		var hour := 60.0 / minutes
		var parts := PackedStringArray()
		if trips:
			for what: String in trips.counts:
				parts.append("%s=%.0f" % [what, (int(trips.counts[what]) - int(was.get(what, 0))) * hour])
			var how := PackedStringArray()
			for what: String in trips.ends:
				how.append("%s x%d" % [what, int(trips.ends[what]) - int(ends.get(what, 0))])
			print("ENDS seed=%d %s@%.1f %s" % [dice, stand[0], stand[1], ", ".join(how)])
		_lives.sort()
		print("LIFE seed=%d %s@%.1f cars=%.1f jams_an_hour=%.0f longest=%.0fs life=%.0fs (of %d) %s" % [dice, stand[0], stand[1], cars / looks, _jams * hour, _longest,
				_lives[_lives.size() / 2] if not _lives.is_empty() else 0.0, _lives.size(), " ".join(parts)])
	print("DONE")
	quit()


## How many cars there are. (Whoever stands there on purpose is in no jam.)
func _look(now: float) -> int:
	var there := {}
	for car: Node3D in get_nodes_in_group("traffic"):
		there[car] = true
		if not _since.has(car):
			_since[car] = [now, now, false]
		var known: Array = _since[car]
		var errand: Variant = car.get("errand")
		if car.speed > STILL or car.speed < -STILL or (errand != null and errand.stands()):
			known[1] = now
			known[2] = false
		var still: float = now - float(known[1])
		_longest = maxf(_longest, still)
		if still > JAM and not known[2]:
			known[2] = true
			_jams += 1
			print("JAM %s at %s, %s, waits for %s" % [car.vehicle_id, car.global_position.round(), "errand step %d" % errand.step if errand != null else "no errand", car.mind.who])
	for car: Variant in _since.keys():
		if not there.has(car):
			_lives.append(now - float(_since[car][0]))
			_since.erase(car)
	return there.size()
