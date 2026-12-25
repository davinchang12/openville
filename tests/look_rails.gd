extends RefCounted
## The pictures of the railway and the buses (tests/look.gd): a station by day and at
## night with its train in, the viaduct, a level crossing that is shut, what you see from a
## seat, a bus stop, and the line on the map.

const Passenger := preload("res://core/passenger.gd")

var _look: Node
var _main: Node
var _railway: Node
var _buses: Node
var _transit: Node


func run(look: Node) -> void:
	_look = look
	_main = look._main
	_railway = _main.systems["railway"]
	_buses = _main.systems["buses"]
	_transit = _main.systems["transit"]
	if _railway.line == null:
		return
	look._sky_now("clear", 0.0)
	_main.day_night.set_time(15.0)
	await _trains()
	await _riding()
	await _stops()
	_main.player.visible = true
	_main.day_night.set_time(16.0)


func _on(s: float, at: Vector3) -> Vector3:
	return _railway.line.frame(s) * at


## Unit 0 at a stop with its doors open: a moment of the day when it is, near an hour.
func _in_at(service: Node, stop: int, hour: float) -> int:
	_main.day_night.set_time(hour)
	var next: Dictionary = service.next_at(stop)
	service.on_time(next["unit"])
	Passenger.pass_time(_main.day_night, service.until(next["unit"], stop) + 1.5)
	await _look._wait(20)
	return next["unit"]


func _trains() -> void:
	var line: RefCounted = _railway.line
	var red: float = line.stations[2]["s"]
	await _look._go(_on(red, Vector3(30, 0, 40)))
	await _look._wait(60)
	await _in_at(_railway, 2, 15.0)
	await _look._shot("rails_station", _on(red, Vector3(-9.5, 4.6, 45)), _on(red, Vector3(1.0, 1.4, 12)), 60)
	await _look._shot("rails_platform", _on(red, Vector3(5.6, 2.6, 24)), _on(red, Vector3(2.6, 1.9, 0)), 65)
	await _look._shot("rails_train", _on(red, Vector3(-7.5, 2.4, -32)), _on(red, Vector3(1, 2.0, -14)), 55)
	await _look._shot("rails_station_far", _on(red, Vector3(90, 30, 90)), _on(red, Vector3(0, 0, 0)), 50)
	await _in_at(_railway, 2, 21.5)
	await _look._shot("rails_station_night", _on(red, Vector3(-9.5, 4.6, 45)), _on(red, Vector3(1.0, 1.4, 12)), 60)
	await _look._shot("rails_platform_night", _on(red, Vector3(5.6, 2.6, 24)), _on(red, Vector3(2.6, 1.9, 0)), 65)
	var middle: float = line.stations[1]["s"]
	await _look._go(_on(middle, Vector3(30, 0, 40)))
	await _look._wait(60)
	await _in_at(_railway, 1, 14.0)
	await _look._shot("rails_central", _on(middle, Vector3(6, 7, 72)), _on(middle, Vector3(0, 3.0, 10)), 55)
	await _look._shot("rails_central_inside", _on(middle, Vector3(4.6, 2.7, 34)), _on(middle, Vector3(1.0, 3.0, 0)), 68)
	# Over the water, with a train on it.
	var over := _longest_deck()
	await _look._go(_on(over, Vector3(60, 0, 0)))
	_main.day_night.set_time(17.0)
	_train_at(over + 10.0)
	await _look._wait(20)
	await _look._shot("rails_viaduct", _on(over, Vector3(46, 6, 60)), _on(over, Vector3(0, 0, -8)), 55)
	await _look._shot("rails_country", _on(over, Vector3(-9, 5, 70)), _on(over, Vector3(0, 1, 0)), 55)
	var crossing: Node3D = _railway.crossings[0]
	await _look._go(crossing.global_position + Vector3(20, 0, 20))
	_main.day_night.set_time(11.0)
	_train_at(crossing.s - 60.0)
	await _look._wait(300)
	var road: Vector3 = _railway.line.crossings[0]["road"]
	var beside := Vector3(-road.z, 0, road.x)
	await _look._shot("rails_crossing", crossing.global_position - road * 24.0 + beside * 5.0 + Vector3.UP * 3.0, crossing.global_position + Vector3.UP * 1.2, 60)


## The clock so far on that a train is there on the line.
func _train_at(s: float) -> void:
	var moment: float = _railway.table.moment_at(s - _railway.line.stations[0]["s"])
	Passenger.pass_time(_main.day_night, fposmod(moment - _railway.now(), _railway.table.every))


func _longest_deck() -> float:
	var line: RefCounted = _railway.line
	var best := 0
	var at := 0
	var run_ := 0
	for k in line.points.size():
		run_ = run_ + 1 if line.deck[k] else 0
		if run_ > best:
			best = run_
			at = k - run_ / 2
	return line.s_of(at)


func _riding() -> void:
	var player: Node3D = _main.player
	_transit.inspected = 1.0
	await _look._go(_on(_railway.line.stations[1]["s"], Vector3(12, 0, 0)))
	var unit := await _in_at(_railway, 1, 16.5)
	player.visible = true
	_transit.board(_railway, unit, _railway.body_of(unit).doorways[2])
	Passenger.pass_time(_main.day_night, 45.0)
	await _look._wait(90)
	await _inside(unit, "rails_inside", true)
	_main.day_night.set_time(11.0)
	await _look._wait(5)
	_railway.body_of(unit)
	await _look._wait(5)
	await _inside(unit, "rails_inside_day", false)
	_main.camera_rig._camera.make_current()
	await _look._wait(10)
	await _picture("rails_ride")
	_transit.skip()
	_transit.get_off()
	player.visible = false


func _inside(unit: int, called: String, window: bool) -> void:
	var player: Node3D = _main.player
	var car: Node3D = _railway.body_of(unit).cars[_transit.seat.x]
	var at := func(p: Vector3) -> Vector3: return car.global_transform * p
	var you: Vector3 = car.global_transform.affine_inverse() * player.global_position
	await _look._shot(called, at.call(Vector3(0.0, 2.35, you.z + 3.4)), at.call(Vector3(you.x * 0.6, 1.7, you.z)), 70)
	if window:
		await _look._shot("rails_window", at.call(Vector3(0.1, 2.0, you.z + 0.4)), at.call(Vector3(-6.0, 1.7, you.z - 3.0)), 70)


## What the player's own camera sees.
func _picture(called: String) -> void:
	if _look._only != "" and not called.begins_with(_look._only):
		return
	await _look._drawn(called)


## You at the station, with the map in the corner and the one on the phone.
func _maps() -> void:
	_main.hud.visible = true
	await _look._go(_railway.line.on_platform(2, _railway.side_of(2), 1.0, 2.6).origin + Vector3.UP * 0.2)
	_main.day_night.set_time(15.0)
	_main.camera_rig._camera.make_current()
	_main.camera_rig.snap_to_target()
	await _look._wait(60)
	await _picture("rails_hud")
	# (Somewhere the train is faster than walking: the phone says so.)
	GameState.money = 100
	_main.wanted.clear()
	_main.route.mark(_railway.calls()[0][0]["at"])
	_main.phone.toggle()
	_main.phone._show("map")
	await _look._wait(30)
	await _picture("rails_map")
	_main.phone.toggle()
	if not Materials.high_quality:
		_look.get_tree().root.size = Vector2i(390, 844)
		_main.touch.visible = true
		_main.phone.toggle()
		_main.phone._show("map")
		await _look._wait(30)
		await _picture("rails_map_upright")
		_main.phone.toggle()
		_main.touch.visible = false
		_look.get_tree().root.size = Vector2i(1280, 720)
	_main.route.mark(Vector3.INF)
	_main.hud.visible = false


func _stops() -> void:
	for one: Array in [["bus_stop", 2, 16.0, -4.0], ["bus_stop_night", 2, 21.0, -4.0], ["bus_country", 9, 10.0, 6.5]]:
		var stop: int = one[1]
		var line: RefCounted = _buses._stops[stop][0]
		var kerb: Transform3D = line.stops[_buses._stops[stop][1]]["at"]
		await _look._go(kerb.origin + kerb.basis.x * 5.0)
		_look._settle(kerb.origin)
		_main.day_night.set_time(one[2])
		await _look._wait(60)
		await _in_at(_buses, stop, one[2])
		await _look._shot(one[0], kerb * Vector3(one[3], 2.6, -13.0), kerb * Vector3(0, 1.3, -1.0), 58)
	_transit.inspected = 0.0
	var stop := 3
	var kerb: Transform3D = _buses.lines[0].stops[stop]["at"]
	await _look._go(kerb.origin + kerb.basis.x * 5.0)
	_look._settle(kerb.origin)
	_main.day_night.set_time(12.0)
	await _look._wait(60)
	var unit := await _in_at(_buses, stop, 12.0)
	GameState.money = 100
	_main.player.visible = true
	_transit.board(_buses, unit, _buses.body_of(unit).doorways[1])
	_main.day_night.paused = false
	await _look._wait(1500)
	_main.day_night.paused = true
	_main.camera_rig._camera.make_current()
	# (The blocks round it take over from what stood in for them: core/change_over.gd.)
	await _look._wait(40)
	await _picture("bus_ride")
	var car: Node3D = _buses.body_of(unit).car
	var you: Vector3 = car.global_transform.affine_inverse() * _main.player.global_position
	await _look._shot("bus_inside", car.global_transform * Vector3(0.1, 2.3, you.z + 2.6), car.global_transform * Vector3(you.x * 0.5, 1.7, you.z - 0.5), 72)
	_transit.skip()
	_transit.get_off()
	await _maps()
	_main.player.visible = false
	kerb = _buses.lines[0].stops[4]["at"]
	await _look._go(kerb.origin + kerb.basis.x * 5.0)
	_look._settle(kerb.origin)
	_main.day_night.set_time(9.0)
	await _look._wait(60)
	await _look._shot("bus_shelter", kerb * Vector3(-5.0, 2.0, -7.5), kerb * Vector3(2.5, 1.2, -1.0), 58)
