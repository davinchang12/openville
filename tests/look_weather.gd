extends RefCounted
## The pictures of the weather (tests/look.gd): one street in every kind of it by day and by
## night, a front coming in from the sea, the beach in a storm, streets that dry, a road that
## shimmers, mist on the marsh in the morning, and the forecast. (A base from before has five
## kinds and none of the rest: it draws what it has.)

const BEFORE := ["clear", "cloudy", "rain", "storm", "fog"]

var _look: Node
var _main: Node
var _sky: Node


func run(look: Node) -> void:
	_look = look
	_main = look._main
	_sky = _main.weather
	_main.day_night.paused = true
	await _streets()
	if _main.world_gen:
		await _by_the_sea()
		await _marsh()
	if _new():
		await _forecast()
	look._sky_now("clear", 0.0)


func _new() -> bool:
	return _sky.has_method("at_once")


## [picture, kind, how wet the ground is, hour, both tiers]. (Without a graphics card the high
## tier takes half a minute for each.)
func _streets() -> void:
	for one: Array in [
			["hot", "hot", 0.0, 13.0, true],
			["windy", "windy", 0.0, 15.0, false],
			["overcast", "overcast", 0.0, 15.0, false],
			["drizzle", "drizzle", 0.5, 10.0, false],
			["rain", "rain", 1.0, 15.0, true],
			["downpour", "downpour", 1.0, 15.0, false],
			["storm", "storm", 1.0, 15.0, true],
			["fog", "fog", 0.0, 7.5, false],
			["drying", "clear", 0.45, 15.0, true],
			["storm_night", "storm", 1.0, 21.0, true],
			["wet_night", "clear", 0.8, 21.0, false]]:
		if (Materials.high_quality and not one[4]) or not (_new() or BEFORE.has(one[1])):
			continue
		_main.day_night.set_time(one[3])
		_look._sky_now(one[1], one[2])
		await _look._shot("weather_" + one[0], Vector3(47.5, 2.4, 61), Vector3(66, 4.0, 40), 70)
	# Down a long street, low over the ground: where a hot road looks wet, and a wet one lies in puddles.
	_main.day_night.set_time(13.5)
	if _new():
		_look._sky_now("hot", 0.0)
		await _look._shot("weather_mirage", Vector3(-1.5, 1.5, 46), Vector3(-1.5, 1.0, -60), 45)
	_look._sky_now("clear", 0.6)
	await _look._shot("weather_puddles", Vector3(2.5, 1.6, 44), Vector3(5.0, 0.0, 34), 60)


func _by_the_sea() -> void:
	var shore: Vector3 = _look._shore()
	var eye := shore + Vector3(0, 3.0, 0)
	await _look._go(shore)
	_main.day_night.set_time(15.0)
	_look._sky_now("clear", 0.0)
	if _new():
		# (Half a minute later it is there: this is on its way.)
		_sky.forced = "storm"
		_sky._front = 0.5
		_sky._front_cloud = 0.95
		await _look._shot("weather_front", eye, eye + Vector3(60, 14, 28), 75)
	_look._sky_now("storm", 1.0)
	await _look._shot("weather_storm_sea", eye, eye + Vector3(60, -1, 60), 65)
	await _look._shot("weather_storm_beach", eye, shore + Vector3(-40, 3, 60), 65)


func _marsh() -> void:
	var wild: Node = _main.systems.get("wildlife")
	if wild == null:
		return
	var marsh := Vector3.INF
	for ring in range(4, 120):
		for k in 32:
			var at := Vector3(cos(k * TAU / 32.0), 0.0, sin(k * TAU / 32.0)) * ring * 30.0
			if marsh == Vector3.INF and [Vector3.ZERO, Vector3.LEFT * 14, Vector3.RIGHT * 14, Vector3.FORWARD * 14, Vector3.BACK * 14].all(func(off: Vector3) -> bool: return wild.habitat(at.x + off.x, at.z + off.z) == &"marsh"):
				marsh = Vector3(at.x, wild.ground(at.x, at.z), at.z)
	if marsh == Vector3.INF:
		_look._not_drawn("weather_marsh", "no marsh")
		return
	_look._sky_now("clear", 0.0)
	_main.day_night.set_time(6.6)
	await _look._go(marsh)
	_look._camera.global_position = marsh + Vector3(0, 2.6, 0)
	_look._camera.make_current()
	await _look._wait(400)
	await _look._shot("weather_marsh", marsh + Vector3(0, 2.6, 0), marsh + Vector3(40, 1.0, 10), 65)


func _forecast() -> void:
	_look._sky_now("windy", 0.0)
	_main.day_night.set_time(10.0)
	await _look._go(Vector3(2.5, 0.1, 40))
	_main.hud.visible = true
	_main.phone.toggle()
	_main.phone._open_app("weather")
	await _look._screen("weather_phone")
	_main.phone.toggle()
	_main.hud.visible = false
