extends RefCounted
## On a device that cannot keep up what need not work in every picture takes turns (core/in_turns.gd).
## Nobody is to lose any time by it, nothing waits for longer than one picture, and rain falls in each.

const Screen := preload("res://core/screen.gd")
const PICTURES := 120
enum {GONE, LAMPS, CLOCK, BAR, MAP, RAIN}


## Comes last in every picture, writes down how far each has got, and turns the view.
class Eye extends Node:
	var main: Node
	var gone := 0.0
	var seen: Array[Array] = []

	func _process(delta: float) -> void:
		gone += delta
		seen.append([gone, main.traffic.signal_time, main.day_night.time_of_day + 24.0 * main.day_night.day, main.hud._health_time, main.minimap._shown, main.weather._air._fallen])
		main.camera_rig.yaw += 0.02

	## In so many of the pictures it was not where it was in the one before.
	func moves(what: int) -> int:
		var out := 0
		for i in range(1, seen.size()):
			out += int(seen[i][what] != seen[i - 1][what])
		return out

	## The most pictures in a row in which it stood still.
	func rests(what: int) -> int:
		var most := 0
		var now := 0
		for i in range(1, seen.size()):
			now = now + 1 if seen[i][what] == seen[i - 1][what] else 0
			most = maxi(most, now)
		return most

	func went(what: int) -> float:
		return seen[-1][what] - seen[0][what]

	## The longest that two pictures took (s): so much may be owed at the end, or have been at the start.
	func two() -> float:
		var most := 0.0
		for i in range(1, seen.size()):
			most = maxf(most, seen[i][GONE] - seen[i - 1][GONE])
		return most * 2.0


var t: Node
var main: Node


func run(p_t: Node) -> void:
	t = p_t
	main = await t.world()
	main.day_night.paused = false
	var whole := await _watch(Screen.STEPS)
	var turns := await _watch(Screen.STEPS_HALVED)
	for what: Array in [[LAMPS, "the traffic lights", 1.0], [CLOCK, "the clock", main.day_night.day_length_minutes * 60.0 / 24.0], [BAR, "a bar that runs down", -1.0]]:
		t.check(whole.moves(what[0]) == PICTURES - 1, "%s goes on in each of %d pictures (%d)" % [what[1], PICTURES - 1, whole.moves(what[0])])
		t.check(absi(turns.moves(what[0]) - PICTURES / 2) <= 1 and turns.rests(what[0]) == 1, "and in every other one where the device cannot keep up (%d, %d without at most)" % [turns.moves(what[0]), turns.rests(what[0])])
		var off: float = turns.went(what[0]) * what[2] - turns.went(GONE)
		t.check(absf(off) <= turns.two() + 0.001, "with no time lost: %.3f s off after %.2f s" % [off, turns.went(GONE)])
	t.check(whole.moves(MAP) > PICTURES * 0.9 and absi(turns.moves(MAP) - whole.moves(MAP) / 2) <= 6 and turns.rests(MAP) <= 2, "the small map turns with you in %d pictures, and in %d where they take turns" % [whole.moves(MAP), turns.moves(MAP)])
	main.weather.forced = "rain"
	main.weather._cloud = 1.0
	main.weather._rain = 1.0
	var wet := await _watch(Screen.STEPS_HALVED)
	t.check(main.weather.raining() and wet.moves(RAIN) == PICTURES - 1, "rain falls in every picture all the same (%d of %d)" % [wet.moves(RAIN), PICTURES - 1])
	main.weather.forced = "clear"
	for eye: Eye in [whole, turns, wet]:
		eye.free()
	await _stands_still()


func _watch(steps: int) -> Eye:
	Screen.steps = steps
	for i in 4:
		await t.get_tree().process_frame
	main.hud._health_time = 30.0
	var eye := Eye.new()
	eye.main = main
	eye.process_priority = 1000
	main.add_child(eye)
	while eye.seen.size() < PICTURES:
		await t.get_tree().process_frame
	main.remove_child(eye)
	return eye


## Under a menu the engine calls them all, as ever, and those that rest under one do.
func _stands_still() -> void:
	Screen.steps = Screen.STEPS_HALVED
	await t.get_tree().process_frame
	await t.get_tree().process_frame
	var by_turns: bool = main.hud.is_processing()
	t.get_tree().paused = true
	await t.get_tree().process_frame
	await t.get_tree().process_frame
	var under_menu: bool = main.hud.is_processing() and main.traffic.is_processing()
	var lamps: float = main.traffic.signal_time
	for i in 10:
		await t.get_tree().process_frame
	var stood: bool = main.traffic.signal_time == lamps
	t.get_tree().paused = false
	await t.get_tree().process_frame
	await t.get_tree().process_frame
	t.check(not by_turns and under_menu and stood and not main.hud.is_processing(), "while the game stands still nobody takes turns, and the lights stand still with it")
	Screen.steps = Screen.STEPS
	await t.get_tree().process_frame
	await t.get_tree().process_frame
	t.check(main.hud.is_processing() and main.traffic.is_processing() and main.weather.is_processing(), "and once the device keeps up, all of them work in every picture again")
