extends RefCounted
## Trains and buses, and you aboard them: core/railway.gd, core/buses.gd, core/transit.gd.
## In the whole of Bayport, whose railway and lines these are.

const Passenger := preload("res://core/passenger.gd")
const Timetable := preload("res://core/timetable.gd")
const TrafficCar := preload("res://core/traffic_car.gd")
const RailLine := preload("res://core/rail_line.gd")

const REDCLIFF := 2

var t: Node
var main: Node
var player: Node3D
var railway: Node
var buses: Node
var transit: Node
var said: Array[String] = []


func run(p_t: Node) -> void:
	t = p_t
	t.small_bayport(false)
	main = await t.world()
	_meet()
	GameState.subtitle.connect(func(_who: String, text: String) -> void: said.append(text))
	main.day_night.set_time(9.0)
	_line()
	_by_the_clock()
	await _far_away()
	t.quickly()
	await _at_the_platform()
	await _aboard()
	await _saved()
	await _no_ticket()
	await _crossing()
	await _in_the_way()
	await _round_the_city()
	await _by_bus()
	await _the_faster_way()
	t.quickly(false)
	await _saved_on_a_platform()


func _meet() -> void:
	player = main.player
	railway = main.systems["railway"]
	buses = main.systems["buses"]
	transit = main.systems["transit"]


func _until(done: Callable, seconds: float) -> bool:
	var from := Engine.get_physics_frames()
	while Engine.get_physics_frames() - from < seconds * 60.0:
		if done.call():
			return true
		await t.frames(1)
	return done.call()


func _go(to: Vector3) -> void:
	player.global_position = to
	player.velocity = Vector3.ZERO
	main.terrain.build_near_now(to)
	await t.frames(20)


## The clock so far on that this unit gets to that stop in so many seconds. (By when it is
## due: one that stands there now is a whole round away.)
func _due(service: Node, unit: int, stop: int, seconds: float) -> void:
	service.on_time(unit)
	var table: Timetable = railway.table if service == railway else buses._units[unit][0].table
	var first := unit if service == railway else int(buses._units[unit][1])
	var arrives: float = table.arrives[stop if service == railway else int(buses._stops[stop][1])]
	var wait := fposmod(arrives - first * table.every - service.now(), table.round_time)
	if wait < seconds:
		wait += table.round_time
	load("res://core/passenger.gd").pass_time(main.day_night, wait - seconds)


# --- The line -----------------------------------------------------------------------------

func _line() -> void:
	var line: RefCounted = railway.line
	t.check(line != null and line.stations.size() == 6 and line.length > 5000.0, "a railway goes across the island, with six stations on it (%.1f km)" % (line.length / 1000.0))
	var steepest := 0.0
	var buried := 0.0
	var worst := Vector3.ZERO
	for k in range(1, line.points.size()):
		var a: Vector3 = line.points[k - 1]
		var b: Vector3 = line.points[k]
		steepest = maxf(steepest, absf(b.y - a.y) / maxf(Vector2(b.x - a.x, b.z - a.z).length(), 0.1))
		var under: float = main.world_gen.height(b.x, b.z) - b.y
		if under > buried:
			buried = under
			worst = b
	t.check(steepest < 0.07 and buried < 0.35, "no steeper than a train can climb, and nowhere under the ground (%.1f%%, %.2f m at %s)" % [steepest * 100.0, buried, worst.snappedf(1.0)])
	var closest := INF
	for house: Dictionary in main.settlements.get_meta("buildings", []):
		for corner: Vector2 in house["corners"]:
			closest = minf(closest, line.distance(corner.x, corner.y))
	t.check(closest > RailLine.HALF_WIDTH, "it goes through nobody's house (%.1f m from the nearest)" % closest)
	var level := 0.0
	for one: Dictionary in line.crossings:
		level = maxf(level, absf(main.world_gen.roads.road_height(one["at"].x, one["at"].z) - one["at"].y))
	t.check(line.crossings.size() == 2 and level < 0.25, "where it meets a road on the level, the two are as high (%d crossings, %.2f m)" % [line.crossings.size(), level])


## What anyone could see with a watch in their hand, asked of the timetable alone.
func _by_the_clock() -> void:
	var worst := 0.0
	var fastest := 0.0
	var off := 0.0
	for service: Array in [[railway.table, 0.9], [buses.lines[0].table, 1.0], [buses.lines[1].table, 1.0]]:
		var table: Timetable = service[0]
		var before := table.where(0, 1000.0)
		var calls := {}
		for k in range(1, int(table.round_time * 4.0) + 1):
			var now := table.where(0, 1000.0 + k * 0.25)
			worst = maxf(worst, absf(now["speed"] - before["speed"]) / 0.25 / float(service[1]))
			var went := fposmod(float(now["at"]) - float(before["at"]) + 1.0, table.metres) - 1.0
			off = maxf(off, absf(went - (now["speed"] + before["speed"]) * 0.125))
			fastest = maxf(fastest, now["speed"])
			if now["stop"] >= 0:
				calls[now["stop"]] = true
			before = now
		t.check(calls.size() == table.marks.size(), "round once, it has stood at every one of its %d stops" % table.marks.size())
	t.check(worst < 1.05 and off < 0.2, "it pulls away and brakes with its weight, and never jumps (%.2f of what it can, %.2f m)" % [worst, off])
	t.check(fastest > 20.0, "between stations a train gets up to %.0f m/s" % fastest)


func _far_away() -> void:
	await _go(main.on_ground(Vector3(20, 0, 30)))
	await t.frames(40)
	var unit := 0
	var from: float = railway.state(unit)["s"]
	_due(railway, unit, 1, 30.0)
	var to: float = railway.state(unit)["s"]
	await t.frames(5)
	t.check(railway.bodies.is_empty() and absf(from - to) > 1.0 or railway.table.count > 1 and railway.bodies.is_empty(), "far from the line there is no train to draw, and they run all the same (%d of them, %.0f m on)" % [railway.table.count, absf(to - from)])


# --- By train -----------------------------------------------------------------------------

func _on_the_platform(stop: int) -> Transform3D:
	return railway.line.on_platform(railway.station_of(stop), railway.side_of(stop), 1.0, 2.6)


func _at_the_platform() -> void:
	var stop := REDCLIFF
	await _go(_on_the_platform(stop).origin + Vector3.UP * 0.3)
	await t.frames(60)
	var high: float = player.global_position.y - railway.line.stations[REDCLIFF]["at"].y
	t.check(player.is_on_floor() and absf(high - RailLine.PLATFORM_HIGH) < 0.15, "you stand on the platform (%.2f m over the track)" % high)
	t.check(railway.stop_near(player.global_position) >= 0 and transit.may_wait(), "and may wait there for the next train")
	_due(railway, 0, stop, 26.0)
	await t.frames(30)
	var waits: int = railway.crowd.waiting([railway.station_of(stop), railway.side_of(stop)])
	t.check(waits > 0, "with others who wait for it (%d)" % waits)
	var came := await _until(func() -> bool: return railway.bodies.has(0) and railway.bodies[0].speed > 3.0, 20.0)
	var body: Node3D = railway.body_of(0)
	var last := body.global_position
	var from_you := last.distance_to(player.global_position)
	t.check(from_you > 100.0 and body.aboard() == 0, "%.0f m off nobody could be seen in it, and nobody is (%d)" % [from_you, body.aboard()])
	await _until(func() -> bool: return body.global_position.distance_to(player.global_position) < 45.0, 30.0)
	await t.frames(30)
	var full: int = body.aboard()
	t.check(full > 0 and not body.is_open(), "coming in it has people on its seats (%d)" % full)
	var opened := await _until(func() -> bool: return railway.open_at(0) == stop, 40.0)
	t.check(came and opened and body.speed == 0.0, "it comes in, stops and opens its doors (%s, %s)" % [came, opened])
	t.check(last.distance_to(body.global_position) > 5.0, "having come in from out along the line (%.0f m)" % last.distance_to(body.global_position))
	var gap := 0.0
	var step := 0.0
	for door: Node3D in body.doorways:
		var floor_there: float = railway.line.floor_at(door.global_position.x, door.global_position.z)
		step = maxf(step, absf(door.global_position.y - floor_there) if not is_nan(floor_there) else INF)
		gap = maxf(gap, absf(railway.line.distance(door.global_position.x, door.global_position.z) - (RailLine.TRACK + RailLine.EDGE)))
	t.check(step < 0.25 and gap < 0.35, "every door at the platform: a step of %.2f m over a gap of %.2f m" % [step, gap])
	var fewest: int = body.aboard()
	var on_board := await _until(func() -> bool: return body.aboard() >= fewest + mini(waits, 2), 12.0)
	t.check(on_board, "some get off, and those who waited get on (%d aboard, then %d, then %d)" % [full, fewest, body.aboard()])


func _aboard() -> void:
	GameState.money = 100
	GameState.health = GameState.MAX_HEALTH
	transit.inspected = 0.0
	var stop := REDCLIFF
	await _go(_on_the_platform(stop).origin + Vector3.UP * 0.3)
	_due(railway, 0, stop, 3.0)
	await _until(func() -> bool: return railway.open_at(0) == stop, 30.0)
	transit.buy_ticket(player)
	t.check(GameState.money == 100 - railway.fare and transit.ticket, "a ticket costs %d at the window" % railway.fare)
	var body: Node3D = railway.body_of(0)
	var door: Node3D = body.door_nearest(player.global_position)
	player.global_position = railway.way_off(0, door.global_position).origin
	await t.frames(3)
	var glows: bool = player.focus != null and body.doorways.has(player.focus)
	if player.focus:
		player.focus.interact(player)
	await t.frames(60)
	t.check(glows and transit.aboard(railway, 0) and transit.paid and not transit.ticket, "through the open door, and you are aboard with a ticket (%s)" % glows)
	var car: Node3D = body.cars[transit.seat.x]
	var inside: Vector3 = car.global_transform.affine_inverse() * player.global_position
	t.check(absf(inside.x) < 1.2 and absf(inside.z) < 7.8 and player._model.pose == "aboard" and player.visible, "in a seat by the door (%s)" % inside.snappedf(0.1))
	transit.stand_or_sit()
	await t.frames(60)
	inside = car.global_transform.affine_inverse() * player.global_position
	t.check(player._model.pose == "stand" and absf(inside.y - 0.82) < 0.1, "or on your feet, as you like (%.2f)" % inside.y)
	transit.stand_or_sit()
	var worst := [0.0]
	var from := player.global_position
	var left := await _until(func() -> bool:
		worst[0] = maxf(worst[0], player.global_position.distance_to(railway.seat_at(0, transit.seat).origin) if transit._settled >= 1.0 else 0.0)
		return body.speed > 12.0, 60.0)
	t.check(left and player.global_position.distance_to(from) > 30.0 and worst[0] < 0.05, "it goes, and takes you along (%.0f m, never more than %.2f m from your seat)" % [player.global_position.distance_to(from), worst[0]])
	t.check(body.is_open() == false and railway.open_at(0) < 0, "with its doors shut")
	var hour: float = main.day_night.time_of_day
	var next: int = railway.next_stop(0)
	transit.skip()
	await t.frames(5)
	t.check(railway.open_at(0) == next and next == stop + 1 and transit.riding, "press on, and it stands at the next station")
	t.check(main.day_night.time_of_day > hour or main.day_night.time_of_day < 1.0, "as much later as it takes to get there (%.0f minutes)" % ((main.day_night.time_of_day - hour) * 60.0))
	transit.get_off()
	await t.frames(30)
	var ground: float = railway.line.floor_at(player.global_position.x, player.global_position.z)
	t.check(not transit.riding and player.is_on_floor() and not is_nan(ground) and absf(player.global_position.y - ground) < 0.15 and player.global_position.distance_to(railway.line.stations[next]["at"]) < 40.0, "you get off on the platform of %s" % railway.stop_name(next))
	t.check(player._model.pose == "stand" and not player._collider.disabled and main.wanted.stars == 0, "on your own feet, and nobody has anything against you")


func _saved() -> void:
	_due(railway, 0, REDCLIFF + 1, 3.0)
	await _until(func() -> bool: return railway.open_at(0) >= 0, 30.0)
	transit.board(railway, 0, railway.body_of(0).doorways[0])
	await _until(func() -> bool: return railway.state(0)["stop"] < 0 and railway.state(0)["speed"] > 5.0, 60.0)
	var seat: Vector2i = transit.seat
	railway.late[0] += 5.0  # (held up on the way, as by someone on the track)
	await t.frames(3)
	t.check(main.systems["saving"].trouble() == "", "the game can be saved on the way (%s)" % main.systems["saving"].trouble())
	var data: Dictionary = main.build_save_data()
	var at := player.global_position
	transit.skip()
	transit.get_off()
	await _go(main.on_ground(Vector3(20, 0, 30)))
	main.apply(JSON.parse_string(JSON.stringify(data)))
	await t.frames(6)
	t.check(transit.aboard(railway, 0) and transit.seat == seat and not transit.paid and player.global_position.distance_to(at) < 25.0, "loaded again, you sit where you sat, on the same stretch of the line (%.0f m on)" % player.global_position.distance_to(at))
	var next: int = railway.next_stop(0)
	var there: int = railway.station_of(next)
	var was_up: bool = railway.stations.has(there)
	transit.skip()
	await t.frames(3)
	var opened: int = railway.open_at(0)
	transit.get_off()
	var low := await _lowest(20, _track_at(there))
	t.check(not was_up and opened == next and not transit.riding and player.is_on_floor() and low > RailLine.PLATFORM_HIGH - 0.05,
		"and get off as you would have, on a platform nobody had been near (%s; %.2f m over the track at the lowest; doors open at %d of %d, riding %s, on a floor %s, its station up %s)" % [railway.stop_name(next), low, opened, next, transit.riding, player.is_on_floor(), railway.stations.has(there)])


## Saved on your feet on a platform, and loaded in a city whose railway nobody has seen yet.
func _saved_on_a_platform() -> void:
	var stop := REDCLIFF + 2
	await _go(_on_the_platform(stop).origin + Vector3.UP * 0.3)
	await t.frames(30)
	var data: Dictionary = JSON.parse_string(JSON.stringify(main.build_save_data()))
	main = await t.world()
	_meet()
	await t.frames(30)
	var was_up: bool = railway.stations.has(railway.station_of(stop))
	main.apply(data)
	var low := await _lowest(20, _track_at(railway.station_of(stop)))
	t.check(not was_up and player.is_on_floor() and low > RailLine.PLATFORM_HIGH - 0.05, "saved on a platform, you stand on it when that is loaded (%.2f m over the track at the lowest, on a floor %s)" % [low, player.is_on_floor()])


func _track_at(station: int) -> float:
	return railway.line.stations[station]["at"].y


## How low over a height your feet get in so many steps.
func _lowest(steps: int, over: float) -> float:
	var low := INF
	for k in steps:
		await t.frames(1)
		low = minf(low, player.global_position.y - over)
	return low


func _no_ticket() -> void:
	transit.inspected = 1.0
	GameState.money = 100
	main.wanted.clear()
	_due(railway, 0, 1, 2.0)
	await _until(func() -> bool: return railway.open_at(0) == 1 or railway.state(0)["stop"] == 1, 5.0)
	transit.board(railway, 0, railway.body_of(0).doorways[2])
	said.clear()
	var asked := await _until(func() -> bool: return said.has(Content.t("inspector_ticket")), 90.0)
	t.check(asked, "aboard without a ticket, somebody comes through and asks for it")
	var fined := await _until(func() -> bool: return GameState.money < 100, 15.0)
	t.check(fined and GameState.money == 100 - railway.fine and transit.paid and main.wanted.stars == 0, "that is a fine of %d, and the ride is paid" % railway.fine)
	transit.paid = false
	GameState.money = 3
	transit.skip()
	await _until(func() -> bool: return railway.open_at(0) < 0, 40.0)
	said.clear()
	asked = await _until(func() -> bool: return said.has(Content.t("inspector_police")), 120.0)
	t.check(asked and main.wanted.stars == 1 and GameState.money == 3, "with nothing to pay it with it is a matter for the police (%d stars)" % main.wanted.stars)
	await _until(func() -> bool: return not transit.riding or t.get_tree().paused, 200.0)
	t.check(not t.get_tree().paused, "and nothing you pass on the way asks you anything")
	t.check(not transit.riding, "and you are put off at the next station")
	main.wanted.clear()
	transit.inspected = 0.0
	GameState.money = 100


# --- The road and the line ----------------------------------------------------------------

func _crossing() -> void:
	main.wanted.clear()
	var crossing: Node3D = railway.crossings[0]
	var there: Vector3 = crossing.global_position
	await _go(main.on_ground(there + Vector3(16, 0, 22)))
	var lanes: RefCounted = main.lanes
	var lane: int = lanes.nearest_lane(there)
	var over: float = lanes.along(lane, there)
	for car in Nearby.around(&"on_wheels", there, 200.0):
		car.free()
	var moment: float = railway.table.moment_at(railway.crossings[0].s - railway.line.stations[0]["s"])
	railway.on_time(0)
	load("res://core/passenger.gd").pass_time(main.day_night, fposmod(moment - 24.0 - railway.now(), railway.table.round_time))
	await t.frames(10)
	t.check(not crossing.shut, "with no train near, the crossing is open")
	var car := TrafficCar.new()
	var at: Vector3 = lanes.point_at(lane, over - 95.0)
	car.setup(main.highway, "base.sedan", Content.vehicles["base.sedan"], lane, lanes.next_point(lane, at), at, 10.0)
	main.highway.add_child(car)
	var shut := await _until(func() -> bool: return crossing.shut, 20.0)
	t.check(shut, "it shuts before one comes")
	var stopped := await _until(func() -> bool: return car.speed < 0.2 and railway.bodies.has(0) and railway.bodies[0].global_position.distance_to(there) < 90.0, 25.0)
	var off: float = over - lanes.along(lane, car.global_position)
	t.check(stopped and off > 5.0 and off < 22.0, "a driver waits before the barrier (%.0f m from the line)" % off)
	var body: Node3D = railway.body_of(0)
	var through := await _until(func() -> bool: return body.s - 30.0 > crossing.s, 30.0)
	t.check(through and car.is_inside_tree() and lanes.along(lane, car.global_position) < over, "the train goes by before them")
	var on := await _until(func() -> bool: return not is_instance_valid(car) or lanes.along(lane, car.global_position) > over + 10.0, 30.0)
	t.check(on and not crossing.shut, "it opens, and they drive on")
	if is_instance_valid(car):
		car.free()


## A van left on the track, and someone who will not get off it.
func _in_the_way() -> void:
	var line: RefCounted = railway.line
	var s: float = line.stations[3]["s"] - 330.0
	var side: float = load("res://core/rail_track.gd").side_at(line, s, 1.0) * main._driving_side()
	var on: Vector3 = line.frame(s) * Vector3(RailLine.TRACK * side, 0.4, 0)
	await _go(line.frame(s) * Vector3(26, 1.0, 0))
	var van: Node3D = main.spawn_vehicle("base.van", on, 0.7, "taken:rails")
	var moment: float = railway.table.moment_at(s - line.stations[0]["s"])
	railway.on_time(0)
	load("res://core/passenger.gd").pass_time(main.day_night, fposmod(moment - 17.0 - railway.now(), railway.table.round_time))
	await t.frames(10)
	var body: Node3D = railway.body_of(0)
	var stood := await _until(func() -> bool: return body.speed < 0.1, 40.0)
	var short: float = s - body.s - 24.0
	t.check(stood and short > 1.0 and van.global_position.distance_to(on) < 2.5, "a train brakes for a van on the track, and stops short of it (%.0f m)" % short)
	van.free()
	var goes := await _until(func() -> bool: return body.speed > 5.0, 30.0)
	t.check(goes and railway.late[0] > 3.0, "the track free again it goes on, late (%.0f s)" % railway.late[0])
	GameState.health = GameState.MAX_HEALTH
	await _until(func() -> bool: return body.speed > 11.0, 30.0)
	player.global_position = line.frame(body.s + 38.0) * Vector3(RailLine.TRACK * side, 0.5, 0)
	var hit := await _until(func() -> bool: return player.thrown or GameState.health < GameState.MAX_HEALTH, 8.0)
	t.check(hit, "step out right in front of one and it hits you (%.0f health left)" % GameState.health)
	GameState.health = GameState.MAX_HEALTH
	player.get_up()
	railway.on_time(0)


# --- By bus -------------------------------------------------------------------------------

func _round_the_city() -> void:
	for line: RefCounted in buses.lines:
		var worst := 0.0
		var turns := 0
		for k in line.legs.size():
			var lanes: RefCounted = main.lanes
			var before: int = line.legs[k - 1]
			if lanes.to[before] != lanes.from[line.legs[k]]:
				worst = INF
			turns += 1 if lanes.back(before) == line.legs[k] else 0
		t.check(worst == 0.0 and turns == (0 if line == buses.lines[0] else 2), "%s goes round on the lanes from stop to stop (%.1f km, %d minutes by its clock, turning back %d times)" % [Content.display_name({"name": line.name}), line.metres / 1000.0, roundi(line.table.round_time), turns])
	var off := 0.0
	for k in buses.lines[0].stops.size():
		var stop: Dictionary = buses.lines[0].stops[k]
		off = maxf(off, buses.lines[0].point_at(buses.lines[0].table.marks[k]).distance_to(stop["at"].origin))
	# (The lanes run nearer to the middle where cars are parked: the stops are where they were.)
	t.check(off < 4.6 + main.lanes.in_by, "each stop is at the side of its way (%.1f m)" % off)


func _by_bus() -> void:
	main.wanted.clear()
	GameState.money = 50
	GameState.health = GameState.MAX_HEALTH
	var stop := 2
	var kerb: Transform3D = buses.lines[0].stops[stop]["at"]
	await _go(main.on_ground(kerb.origin + kerb.basis.x * 2.4 - kerb.basis.z * 3.0))
	# (Put down out of nowhere: the signs near you go up one at each look round, this one last.)
	await _until(func() -> bool: return transit.may_wait(), 5.0)
	await t.frames(60)
	t.check(buses.stop_near(player.global_position) == stop and transit.may_wait(), "at a bus stop you may wait for the bus")
	# (One that is late, and further off than you can see.)
	var tardy: int = buses.next_at(stop)["unit"]
	_due(buses, tardy, stop, 60.0)
	await t.frames(3)
	buses.late[tardy] = 40.0
	var says: float = buses.next_at(stop)["wait"]
	transit.wait_here()
	await t.frames(3)
	var then: Dictionary = buses.next_at(stop)
	t.check(says > 80.0 and then["unit"] == tardy and then["wait"] < 9.0, "a bus that is 40 s late is there when you have waited for it, and not gone by (%.0f s to wait, and then %.0f)" % [says, then["wait"]])
	var next: Dictionary = buses.next_at(stop)
	transit.wait_here()
	t.check(next["wait"] < 9.0 or buses.next_at(stop)["wait"] < 9.0, "and wait as long as it takes in one go (%.0f s)" % next["wait"])
	var unit: int = next["unit"]
	main.day_night.set_time(8.0)  # (when people go to work)
	_due(buses, unit, stop, 14.0)
	await t.frames(60)
	# (They take their places one a picture.)
	await _until(func() -> bool: return buses.crowd.waiting(stop) > 0 and buses.crowd._to_fill.is_empty(), 5.0)
	var waits: int = buses.crowd.waiting(stop)
	t.check(waits > 0, "others wait at the stop (%d)" % waits)
	# (Behind someone who stands at the stop it opens its doors where it is: core/buses.gd.)
	var before_it := [""]
	var came := await _until(func() -> bool:
		if not buses.bodies.has(unit):
			return false
		var one: Node3D = buses.body_of(unit).car
		if one.speed < 0.3 and is_instance_valid(one.mind.who) and one.mind.gap < 4.0:
			before_it[0] = "%s at %.1f m" % [one.mind.who.vehicle_id if one.mind.who.get("vehicle_id") else one.mind.who.name, one.mind.gap]
		return buses.open_at(unit) == stop, 60.0)
	var coming: Node3D = buses.bodies.get(unit)
	t.check(came, "it drives up through the traffic and opens its doors (%s)" % [[transit.riding, buses.late[unit]] if coming == null or came else
			"%.0f s late, %.0f m off, %.1f m/s, behind %s at %.1f m, red %s, held %.1f s, for stop %d" % [buses.late[unit], coming.car.global_position.distance_to(kerb.origin), coming.car.speed, coming.car.mind.who, coming.car.mind.gap, coming.car.mind.at_red, coming.held, coming.stop]])
	if not came:
		return
	var bus: Node3D = buses.body_of(unit)
	var pole: Vector3 = buses._posts[stop].global_position
	var off: float = bus.doorways[0].global_position.distance_to(pole)
	var kept_short: bool = bus.held > buses.GIVES_UP and before_it[0] != ""
	t.check(off < (buses.NEARLY + 3.0 if kept_short else 4.0) and bus.car.speed < 0.1, "at the sign, or behind whoever stands there (%.1f m from the front door; %.1f m out of its lane; held up for %.1f s by %s)" % [off, bus.car._aside, bus.held, before_it[0] if before_it[0] else "nobody"])
	var got_on := await _until(func() -> bool: return buses.crowd.waiting(stop) < waits, 6.0)
	t.check(got_on, "those who waited get on (%d waited)" % waits)
	player.global_position = buses.way_off(unit, bus.doorways[0].global_position).origin
	await t.frames(3)
	t.check(bus.doorways.has(player.focus), "its door is there to go in at")
	transit.board(buses, unit, bus.doorways[0])
	await t.frames(50)
	t.check(transit.aboard(buses, unit) and GameState.money == 50 - buses.fare, "the driver takes %d for the ride" % buses.fare)
	var from := player.global_position
	var drove := await _until(func() -> bool: return bus.car.speed > 4.0 and player.global_position.distance_to(from) > 25.0, 60.0)
	t.check(drove and player.global_position.distance_to(bus.car.global_position) < 5.5, "it drives, and you with it (%.0f m)" % player.global_position.distance_to(from))
	var data: Dictionary = main.build_save_data()
	main.apply(JSON.parse_string(JSON.stringify(data)))
	await t.frames(6)
	t.check(transit.aboard(buses, unit), "saved and loaded on the way, you are still on it")
	bus = buses.body_of(unit)
	# (Somebody has left a van at the next one.)
	var line: RefCounted = buses.lines[0]
	var leg: int = line.legs[line.stops[stop + 1]["leg"]]
	var along: float = line.table.marks[stop + 1] - line.starts[line.stops[stop + 1]["leg"]] + 7.0
	var way: Vector3 = main.lanes.point_at(leg, along + 1.0) - main.lanes.point_at(leg, along)
	var van: Node3D = main.spawn_vehicle("base.van", main.lanes.point_at(leg, along) + Vector3(0, 0.05, 0), atan2(-way.x, -way.z), "test:at_the_stop")
	# (And two abreast where that short street begins, which hold it up in the junction. Past one
	# alone it swung out in one go of five, never stopped, and stood at its stop with the doors
	# open, as it should. Not before it is nearly there: whoever waits behind an empty van for half
	# a minute shoves it along.)
	var mouth_at: Vector3 = main.lanes.point_at(leg, 1.5) + Vector3(0, 0.05, 0)
	await _until(func() -> bool: return bus.car.global_position.distance_to(mouth_at) < 60.0, 200.0)
	for other: Node3D in main.traffic.cars():
		if other != bus.car and other.global_position.distance_to(mouth_at) < 14.0:
			main.traffic.retire(other)
	await t.frames(2)
	var mouth: Node3D = main.spawn_vehicle("base.van", mouth_at, atan2(-way.x, -way.z), "test:in_the_mouth")
	var abreast: Node3D = main.spawn_vehicle("base.van", mouth.global_position - mouth.global_basis.x * main._driving_side() * 3.0, atan2(-way.x, -way.z), "test:beside_it")
	var held := await _until(func() -> bool:
		# (Whoever has got in between is stuck there first, and the bus behind them, outside.)
		var ahead: Variant = bus.car.mind.who
		if is_instance_valid(ahead) and ahead.is_in_group("traffic") and ahead.global_position.distance_to(mouth_at) < 30.0:
			main.traffic.retire(ahead)
		return bus.car._under == leg and bus.car.speed < 0.1 and ahead in [mouth, abreast], 200.0)
	var opened := await _until(func() -> bool: return bus.is_open(), buses.GIVES_UP + 1.5)
	t.check(held and not opened, "held up in the junction before it, it keeps its doors shut (%.1f m from the sign; held up %s)" % [bus.doorways[0].global_position.distance_to(buses._posts[stop + 1].global_position), held])
	mouth.free()
	abreast.free()
	var there := await _until(func() -> bool: return buses.open_at(unit) == stop + 1, 200.0)
	t.check(there, "it gets to the next stop by itself and opens its doors (%.0f s late)" % buses.late[unit])
	var beside: float = (bus.car.global_position - van.global_position).dot(van.global_basis.x) * main._driving_side()
	t.check(absf(bus.car._aside) < 1.6 + main.lanes.in_by and beside > -1.0 and bus.doorways[0].global_position.distance_to(buses._posts[stop + 1].global_position) < buses.NEARLY + 3.0,
			"behind the van that somebody left there, and at the kerb, not beside it (%.1f m from the sign, %.1f m out of its lane)" % [bus.doorways[0].global_position.distance_to(buses._posts[stop + 1].global_position), bus.car._aside])
	van.free()
	# (So late that on time it would be about to leave the one after: that is no reason to come
	# to it with the doors shut, as it did in one go of twenty-five.)
	var so_late: float = line.table.leaves[stop + 2] - line.table.leaves[stop + 1] - 1.0
	for i in 400:
		if buses.late[unit] >= so_late:
			break
		Passenger.pass_time(main.day_night, 0.4)
		await main.get_tree().process_frame
	var how_late: float = buses.late[unit]
	transit.skip()
	# (The clock moves it, once a picture; five steps can all go by in one on a busy machine.)
	for i in 5:
		await main.get_tree().process_frame
	await t.frames(1)
	t.check(buses.open_at(unit) == stop + 2, "press on, and it stands at the one after (%.0f s late, and on time it would leave there with %.0f)" % [how_late, so_late + 1.0])
	transit.get_off()
	await t.frames(30)
	var at: Vector3 = buses.lines[0].stops[stop + 2]["at"].origin
	t.check(not transit.riding and player.is_on_floor() and player.global_position.distance_to(at) < 8.0, "and you get off there (%.1f m from the stop)" % player.global_position.distance_to(at))
	transit.board(buses, unit, buses.body_of(unit).doorways[0])
	await t.frames(20)
	buses._load[unit] = 5
	var wreck: Vector3 = buses.body_of(unit).car.global_position
	buses.body_of(unit).car.take_damage(1.0)
	await t.frames(10)
	t.check(not transit.riding and not player._collider.disabled, "a bus that crashes out of the traffic lets you out")
	await _all_out(5, wreck, "and the five others in it")
	# Driven off with, by you.
	var other: int = (unit + 1) % buses._units.size()
	bus = buses.body_of(other)
	player.global_position = buses.way_off(other, bus.doorways[0].global_position).origin
	main.terrain.build_near_now(player.global_position)
	buses._load[other] = 4
	wreck = bus.car.global_position
	bus.car.got_in(player)
	t.check(player.vehicle != null, "a bus can be taken")
	await _all_out(4, wreck, "and the four who sat in it")
	player.exit_vehicle()
	main.wanted.clear()


## The two stops of one line between which the bus gains most on whoever walks: [buses, its
## calls, from, to]. (Round a few corners it gains nothing: it waits at every stop.)
func _worth_a_bus() -> Array:
	var best := []
	var gains := -INF
	var ways: RefCounted = main.ways_on_foot
	for calls: Array in buses.calls():
		var table: Timetable = calls[0]["table"]
		for a in calls.size():
			for b in calls.size():
				if a == b:
					continue
				var from: Vector3 = calls[a]["at"]
				var to: Vector3 = calls[b]["at"]
				var gain: float = ways.length(from, ways.route(from, to), to) / player.WALK_SPEED - fposmod(table.arrives[b] - table.arrives[a], table.round_time)
				if gain > gains:
					gains = gain
					best = [buses, calls, a, b]
	print("  between two stops a bus gains up to %.0f s on whoever walks" % gains)
	return best


## A place marked a long walk off, with a station or a stop near you and near it: the phone
## offers the way by train or bus, and the line goes there, and on from where you get off.
func _the_faster_way() -> void:
	var route: Node = main.route
	GameState.money = 100
	main.wanted.clear()
	for one: Array in [[railway, railway.calls()[0], 0, 2], _worth_a_bus()]:
		var service: Node = one[0]
		var from: Dictionary = one[1][one[2]]
		var to: Dictionary = one[1][one[3]]
		var beside: Vector3 = to["at"] + Vector3(12, 0, 12)
		await _go(from["at"] + Vector3.UP * 0.2)
		# (One that has just left is not faster than walking, everywhere: here one comes.)
		var next: Dictionary = service.next_at(from["stop"])
		service.on_time(next["unit"])
		Passenger.pass_time(main.day_night, maxf(service.until(next["unit"], from["stop"]) - 10.0, 0.0))
		await t.frames(5)
		route.mark(beside)
		var ride: Dictionary = route.ride
		var called: String = service.stop_name(from["stop"])
		t.check(not ride.is_empty() and float(ride["seconds"]) < float(ride["on_foot"]) - 10.0, "from %s to %s there is something faster than walking (%s; %.0f m on foot, the next in %.0f s, there in %.0f s)" % [called, service.stop_name(to["stop"]), ride, route.metres, service.until(next["unit"], from["stop"]), service.until(next["unit"], to["stop"])])
		if ride.is_empty():
			continue
		var walk: float = route.metres
		t.check(not route.by_ride and absf(float(ride["on_foot"]) - walk / player.WALK_SPEED) < 1.0, "until you take it the line is the way on foot (%.0f m)" % walk)
		main.phone._show("map")
		t.check(main.phone._ride_button.visible, "the phone's map offers it (%s)" % main.phone._ride_button.text)
		var times := RegEx.create_from_string("\\d+(:\\d+)?").search_all(main.phone._ride_button.text.get_slice(": ", 1))
		t.check(times.size() == 2 and times[0].get_string() != times[1].get_string(), "and says how much sooner you are there")
		main.phone._ride_button.pressed.emit()
		t.check(route.by_ride and Vector2(route.ahead[-1].x - ride["at"].x, route.ahead[-1].z - ride["at"].z).length() < 60.0, "taken, the line goes to where it stops")
		main.phone._ride_button.pressed.emit()
		t.check(not route.by_ride and absf(route.metres - walk) < 1.0, "or you walk after all")
		route.take_ride(true)
		service = ride["service"]
		# (As if you had got on there: what comes before is in the checks above.)
		var unit: int = service.next_at(ride["from"])["unit"]
		for k in 600:
			if service.body_of(unit):
				break
			await t.frames(1)
		transit._sit_down(service, unit, Vector2i(0, -1))
		await t.frames(15)
		t.check(route.by_ride and route.ahead[0].distance_to(ride["off"]) < 60.0 and route.metres < walk * 0.5, "aboard, it is the way from where you get off (%.0f m)" % route.metres)
		said.clear()
		var told: Array[String] = []
		var hear := func(text: String) -> void: told.append(text)
		GameState.notice.connect(hear)
		for k in 30:
			if service.open_at(unit) == ride["to"]:
				break
			transit.skip()
			await t.frames(12)
		await t.frames(20)
		GameState.notice.disconnect(hear)
		t.check(told.has(Content.t("ride_off_here", [service.stop_name(ride["to"])])), "at your stop you are told (%s)" % [told.slice(-3)])
		transit.get_off()
		await t.frames(20)
		t.check(not transit.riding and not route.by_ride and route.kind == route.Kind.WAYPOINT and route.metres < walk * 0.5, "and from there you walk on (%.0f m)" % route.metres)
		route.mark(Vector3.INF)
	var here: Vector3 = railway.calls()[0][0]["at"]
	await _go(here + Vector3.UP * 0.2)
	route.mark(here + Vector3(150, 0, 40))
	t.check(route.ride.is_empty(), "nothing is offered for a place round the corner")
	GameState.money = 0
	route.mark(railway.calls()[0][2]["at"])
	t.check(route.ride.is_empty(), "nor without the money for it")
	GameState.money = 100
	route.mark(Vector3.INF)


## So many get out of a bus that was there, and away from it.
func _all_out(many: int, from: Vector3, who: String) -> void:
	var seen := {}
	var out := func() -> int:
		for one: Node3D in main.get_tree().get_nodes_in_group("passengers"):
			if one.backup and not seen.has(one):
				seen[one] = [one.state, one.global_position.distance_to(from)]
		return seen.size()
	await _until(func() -> bool: return out.call() >= many, 6.0)
	await _until(func() -> bool: return false, 3.0)
	var away := seen.keys().filter(func(one: Variant) -> bool: return is_instance_valid(one) and one.global_position.distance_to(from) > 8.0).size()
	t.check(out.call() == many and seen.values().all(func(one: Array) -> bool: return one[0] == "flee" and one[1] < 9.0) and away == many, "%s get out at its doors and run (%s; %d of them more than 8 m off 3 s later)" % [who, seen.values(), away])
	for one: Variant in seen:
		if is_instance_valid(one):
			one.free()
