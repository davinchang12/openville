extends Node
## On a device that cannot keep up (core/screen.gd: StepJudge) what need not work in every picture
## takes turns: half of it works in one picture and half in the next, each time for all the time since
## its last. Elsewhere, and while the game stands still, the engine calls each of them itself.
##
## It is for what goes by a clock of its own and looks round now and then, and for what may be seen to
## move half as often: the small map, the bars, the wind. Not for what answers the player's hands or
## goes with the camera, nor for whoever goes about in the street, nor for what tells how fast this
## device is.

const Screen := preload("res://core/screen.gd")
## By their names on the world or among its systems, in the order they work in: the dear ones apart.
const WHO: Array[Array] = [
	["hud", "traffic", "taxi_fares", "route", "aftermath", "events", "businesses", "company", "completion", "finds", "gangs", "hunters", "saving", "scenarios"],
	["minimap", "highway", "gas_stations", "jobs", "district_name", "cash_van", "hunting", "missions", "pastimes", "races", "radio", "reactions", "response", "salvage", "sea_sites", "sea_traffic", "street_talk"],
]
## With the first half, but in every picture while it rains, which is seen to fall, or while the light
## asks for it. (These two together: the weather darkens in place what the first has just lit.)
const LIGHT: Array[String] = ["day_night", "weather"]


## Those who work in the same picture.
class Some:
	var who := []  # (not by their type: what is called is each one's own)
	var since := 0.0  # s that they have not had yet

	func go() -> void:
		var time := since
		since = 0.0
		for one in who:
			one._process(time)


var world: Node
var _halves: Array[Some] = [Some.new(), Some.new()]
var _light := Some.new()
var _on := false
var _half := 0  # whose turn it was last


func setup(p_world: Node) -> void:
	world = p_world
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	var paused := get_tree().paused
	var on := Screen.steps == Screen.STEPS_HALVED and not paused
	if not on and not _on:
		return
	if on and not _on:
		_take_over()  # (in this picture each of them has had its go)
		return
	if not paused:
		for some: Some in [_halves[0], _halves[1], _light]:
			some.since += delta
	if not on:
		_give_back(not paused)
		return
	_half = 1 - _half
	if _half == 0 or world.day_night.hurries or world.weather.raining():
		_light.go()
	_halves[_half].go()


func _take_over() -> void:
	_on = true
	_light.who = _all(LIGHT)
	for half in 2:
		_halves[half].who = _all(WHO[half])


## Whoever of these works at all just now.
func _all(names: Array) -> Array:
	var out := []
	for one: String in names:
		var node: Node = world.systems[one] if world.systems.has(one) else world.get(one)
		if node and node.is_processing() and node.can_process():
			node.set_process(false)
			out.append(node)
	return out


## (Where the game stands still what is left of their time waits until it goes on.)
func _give_back(at_once: bool) -> void:
	_on = false
	for some: Some in [_light, _halves[0], _halves[1]]:
		if at_once:
			some.go()
		for one in some.who:
			one.set_process(true)
		some.who = []
