extends Node3D
## The trains (region "world.railway"): six stations, a double track between them laid when
## the world was made (core/rail_line.gd), and a train every so many hours by the game's
## clock, there and back, whether anyone looks or not.
##
## A train is a number on the timetable (core/timetable.gd) until you are near enough to see
## it. Then it has a body (core/train.gd), of which there are never more than two, put where
## the timetable says it is and as fast as it says. What holds a train up (something on the
## line ahead that it brakes for, someone in the door) makes it `late`, and it catches up a
## little at a time.
##
## This is one of the two services of core/transit.gd: that is who gets you on and off.

const RailLine := preload("res://core/rail_line.gd")
const RailTrack := preload("res://core/rail_track.gd")
const RailStation := preload("res://core/rail_station.gd")
const LevelCrossing := preload("res://core/level_crossing.gd")
const Timetable := preload("res://core/timetable.gd")
const Train := preload("res://core/train.gd")
const Passengers := preload("res://core/passengers.gd")
const Doorway := preload("res://core/doorway.gd")
const Screen := preload("res://core/screen.gd")

## Seen from here on, and let go again beyond the second (m).
const SEEN_FROM := 420.0
const GONE_FROM := 480.0
const BODIES := 2
const STATION_FROM := 560.0
## A station this near is put up at once, however long it takes: you may be about to stand on it (m).
const STATION_NOW := 120.0
const CROSSING_FROM := 380.0
const LOOK := 0.25
## A level crossing shuts this long before a train is there, and opens this long after (s).
const SHUTS_BEFORE := 17.0
const OPENS_AFTER := 2.5
## Braking for something on the track, and pulling away again after it (m/s²), as far ahead
## as it looks (m), and how near it stops. After so long it goes on at a walk and pushes it off (s, m/s).
const BRAKES := 2.4
const PULLS := 1.2
const LOOKS_AHEAD := 190.0
const MINDS_EVERY := 0.1
const STOPS_SHORT := 9.0
const PATIENCE := 40.0
const CREEPS := 1.6
## Late, it makes up this share of the time.
const CATCHES_UP := 0.15
## The clock has been set, not run, if it moved by more than this between two steps (s).
const JUMP := 1.0
## With none of them there to be seen, the clock is looked at this often (s).
const EVERY := 0.1
## The doors open this long after it stops and are shut this long before it goes (s).
const DOORS_AFTER := 0.6
const DOORS_BEFORE := 1.6
## Come by a jump of the clock, it waits this long at most for the people to be out (s).
const SERVES_BY := 3.0

## What core/transit.gd goes by: a ticket is bought at a window, and somebody may ask for it.
const PAY_THE_DRIVER := false
const INSPECTED := true

var world: Node
## Null in a region without a railway.
var line: RefCounted
var table: Timetable
var crowd: Passengers
var fare := 0
var fine := 0
var track: Node3D
var stations: Dictionary = {}  # number -> its node, those you have been near
var _building: Node3D  # the station that is being put up
var late := PackedFloat32Array()
## Unit -> its body, those near enough to be seen; and the bodies nobody needs.
var bodies: Dictionary = {}
var crossings: Array[Node3D] = []

var _spare: Array[Node3D] = []
var _side := 1.0
var _kinds: Dictionary = {}
var _rate := PackedFloat32Array()  # how much of the timetable's speed each goes at now
var _stood := PackedFloat32Array()  # how long each has stood for what is in its way
var _served := PackedInt32Array()  # the stop each opened its doors at last, or -1
var _looks_in := PackedFloat32Array()  # s until each looks ahead again
var _load := PackedInt32Array()  # how many are aboard each
var _look := 0.0
var _last := 0.0
var _since := 0.0
var _whistled := 0.0
var _said := -1
var _dice := RandomNumberGenerator.new()


func setup(p_world: Node) -> void:
	world = p_world
	var cfg: Dictionary = world.region.get("world", {}).get("railway", {})
	if world.world_gen == null or world.world_gen.rails == null:
		set_process(false)
		return
	line = world.world_gen.rails
	_side = world._driving_side()
	# (The clock first, then the trains by it, then whoever is aboard, then the camera.)
	world.day_night.process_priority = -4
	process_priority = -3
	fare = int(cfg.get("fare", 4))
	fine = int(cfg.get("fine", 40))
	table = _timetable(cfg)
	late.resize(table.count)
	_rate.resize(table.count)
	_rate.fill(1.0)
	_stood.resize(table.count)
	_looks_in.resize(table.count)
	_served.resize(table.count)
	_served.fill(-1)
	_load.resize(table.count)
	for unit in table.count:
		_load[unit] = 4 + (unit * 7) % 9
	_kinds = Content.kinds("trains")
	track = RailTrack.new()
	add_child(track)
	track.setup(line, world.world_gen, world.player.global_position)
	for one: Dictionary in line.crossings:
		var crossing := LevelCrossing.new()
		add_child(crossing)
		crossing.setup(line, one, _side)
		crossings.append(crossing)
	crowd = Passengers.new()
	crowd.name = "Passengers"
	add_child(crowd)
	crowd.setup(world, cfg.get("people", []))
	_last = now()
	_stations_near(world.player.global_position, true)


func _timetable(cfg: Dictionary) -> Timetable:
	var marks := PackedFloat32Array()
	var from: float = line.stations[0]["s"]
	var span: float = line.stations[-1]["s"] - from
	for station: Dictionary in line.stations:
		marks.append(station["s"] - from)
	for k in range(line.stations.size() - 2, 0, -1):
		marks.append(span * 2.0 - (float(line.stations[k]["s"]) - from))
	return Timetable.new(marks, span * 2.0, float(cfg.get("speed", 26.0)), float(cfg.get("gain", 0.9)), float(cfg.get("stands", 14.0)),
		float(cfg.get("every", 3.0)) * hour_long(), [0, line.stations.size() - 1] as Array[int])


# --- By the clock -------------------------------------------------------------------------

## Seconds of play in an hour of the game's.
func hour_long() -> float:
	return world.day_night.day_length_minutes * 60.0 / 24.0


func now() -> float:
	return (world.day_night.day * 24.0 + world.day_night.time_of_day) * hour_long()


## Where a unit is: what the timetable says (Timetable.where), and `s` along the line, `way`
## (1: towards the last station) and `station`, the one it stands at, or -1.
func state(unit: int) -> Dictionary:
	var out := table.where(unit, now() - late[unit])
	var span := table.metres * 0.5
	var from: float = line.stations[0]["s"]
	var back: bool = out["at"] > span or out["stop"] == line.stations.size() - 1
	out["way"] = -1.0 if back else 1.0
	out["s"] = from + (table.metres - float(out["at"]) if back else float(out["at"]))
	out["station"] = station_of(out["stop"])
	return out


## Which station a stop of the round trip is at.
func station_of(stop: int) -> int:
	return stop if stop < line.stations.size() else table.marks.size() - stop


func stop_name(stop: int) -> String:
	return line.stations[station_of(stop)]["name"]


## Where a train that calls at a stop is bound for.
func bound_for(stop: int) -> String:
	return line.stations[-1 if stop < line.stations.size() - 1 else 0]["name"]


## The side of the line the platform of a stop is on.
func side_of(stop: int) -> float:
	return RailTrack.side_at(line, line.stations[station_of(stop)]["s"], 1.0 if stop < line.stations.size() - 1 else -1.0) * _side


## "14:36", so many seconds from now.
func time_text(wait: float) -> String:
	var minutes := roundi(fposmod(world.day_night.time_of_day + wait / hour_long(), 24.0) * 60.0) % 1440
	return "%02d:%02d" % [minutes / 60, minutes % 60]


# --- Every step ---------------------------------------------------------------------------

## Once a picture, as the clock itself: a train is where that says, however many steps of
## the game went by.
func _process(delta: float) -> void:
	if _building:
		_stations_near(_eye())
	_since += delta
	if bodies.is_empty() and _since < EVERY:
		return
	delta = _since
	_since = 0.0
	var time := now()
	var jumped := absf(time - _last) > JUMP
	_last = time
	_look -= delta
	var looking := _look <= 0.0 or jumped
	if looking:
		_look = LOOK
	if jumped:
		crowd.time_went_by()
	var here := _eye()
	for unit in table.count:
		if bodies.has(unit):
			_run(unit, delta, not jumped, here)
		else:
			late[unit] = maxf(0.0, late[unit] - delta * CATCHES_UP)
			if looking and bodies.size() < BODIES and _off(unit, here) < SEEN_FROM:
				_bring_out(unit, jumped)
	if looking:
		_look_round(_eye())


## Where you are. (Aboard one: where that has gone, for core/transit.gd takes you along only after it.)
func _eye() -> Vector3:
	var transit: Node = world.systems.get("transit")
	if transit and transit.riding and transit.service == self and bodies.has(transit.unit):
		return seat_at(transit.unit, transit.seat).origin
	return world.player.vehicle.global_position if world.player.vehicle else world.player.global_position


func _off(unit: int, here: Vector3) -> float:
	return line.frame(state(unit)["s"]).origin.distance_to(here)


func _look_round(here: Vector3) -> void:
	_stations_near(here)
	for crossing in crossings:
		if crossing.global_position.distance_to(here) < CROSSING_FROM:
			crossing.close(_train_near(crossing.s))
		elif crossing.shut:
			crossing.close(false)
	var minute := int(now())
	if minute != _said:
		_said = minute
		for number: int in stations:
			if line.stations[number]["at"].distance_to(here) < 140.0:
				_write_the_boards(number)


## Is a train about to cross this place on the line, or on it?
func _train_near(s: float) -> bool:
	var from: float = line.stations[0]["s"]
	var time := now()
	for at: float in [s - from, table.metres - (s - from)]:
		var moment := table.moment_at(at)
		for unit in table.count:
			var until := fposmod(moment - (time - late[unit]) - unit * table.every, table.round_time)
			if until < SHUTS_BEFORE or table.round_time - until < OPENS_AFTER:
				return true
	return false


## The next bit of the station you come near, or all of it where it is late: whatever else
## was being put up waits for that.
func _stations_near(here: Vector3, whatever_it_takes := false) -> void:
	for number in line.stations.size():
		var off: float = line.stations[number]["at"].distance_to(here)
		if stations.has(number) or off > (STATION_FROM if whatever_it_takes else STATION_NOW):
			continue
		var station := _building if _building and _building.number == number else _begin_station(number)
		while not station.step():
			pass
		_open_station(station)
	if _building == null:
		for number in line.stations.size():
			if not stations.has(number) and line.stations[number]["at"].distance_to(here) < STATION_FROM:
				_building = _begin_station(number)
				break
	if _building and Screen.my_turn() and _building.step():
		_open_station(_building)


func _begin_station(number: int) -> Node3D:
	var station := RailStation.new()
	add_child(station)
	station.setup(line, number, world.world_gen)
	return station


func _open_station(station: Node3D) -> void:
	if station == _building:
		_building = null
	var number: int = station.number
	stations[number] = station
	var share := 1.0 if line.stations[number]["town"] == "" else 0.55
	for side: float in [-1.0, 1.0]:
		crowd.add_stop([number, side], line.stations[number]["at"], station.waiting_spots(side), station.way_out(side), share)
	var till := Doorway.new()
	station.add_child(till)
	till.global_transform = station.window
	till.use = func(player: Node3D) -> void: world.systems["transit"].buy_ticket(player)
	till.may = func(_player: Node3D) -> bool: return not world.systems["transit"].ticket
	till.open(true)


func _write_the_boards(number: int) -> void:
	for side: float in [-1.0, 1.0]:
		var best := {}
		for stop in table.marks.size():
			if station_of(stop) == number and side_of(stop) == side:
				var next := table.next_at(stop, now())
				if best.is_empty() or next["wait"] < best["wait"]:
					best = next
					best["stop"] = stop
		stations[number].say(side, "" if best.is_empty() else "%s  %s" % [bound_for(best["stop"]), time_text(best["wait"])])


# --- One you can see ----------------------------------------------------------------------

## The first one takes some working out: a little at a time while it is still far off, all of
## it in one go where the clock has just jumped and it may stand right before you.
func _bring_out(unit: int, whatever_it_takes: bool) -> void:
	var body: Node3D
	if _spare.is_empty():
		for def: Dictionary in _kinds.values():
			if not Content.make_ready(def["model"], 0 if whatever_it_takes else Time.get_ticks_usec() + 3000):
				_look = 0.0
				return
		body = Train.new()
		add_child(body)
		body.setup(_kinds, _side)
		for door: Node3D in body.doorways:
			door.use = func(_player: Node3D) -> void: world.systems["transit"].board(self, body.get_meta(&"unit"), door)
	else:
		body = _spare.pop_back()
	body.set_meta(&"unit", unit)
	bodies[unit] = body
	_served[unit] = -1
	_rate[unit] = 1.0
	body.bring_out()
	_dice.seed = hash([unit, int(now() / table.round_time)])
	_run(unit, 0.0, false, _eye())


## The body of a unit whatever it takes: you are about to be in it.
func body_of(unit: int) -> Node3D:
	if not bodies.has(unit):
		if bodies.size() >= BODIES:
			_put_away(bodies.keys()[0])
		_bring_out(unit, true)
	return bodies[unit]


func _put_away(unit: int) -> void:
	bodies[unit].put_away()
	bodies[unit].fill(0, crowd.look, _dice)
	bodies[unit].seated = 0
	_spare.append(bodies[unit])
	bodies.erase(unit)


func _run(unit: int, delta: float, drove: bool, here: Vector3) -> void:
	var body: Node3D = bodies[unit]
	var is_yours: bool = world.systems.has("transit") and world.systems["transit"].aboard(self, unit)
	if not is_yours and body.global_position.distance_to(here) > GONE_FROM and drove and delta > 0.0:
		_put_away(unit)
		return
	if drove:
		_mind_the_line(unit, body, delta)
	else:
		_rate[unit] = 1.0
		late[unit] = 0.0 if delta > 0.0 and not is_yours else late[unit]
	var at := state(unit)
	body.place(line, at["s"], at["way"], float(at["speed"]) * _rate[unit], drove, delta)
	body.man_the_cab(body.global_position.distance_to(here) < 60.0)
	body.light_up(here)
	_seat_them(unit, body, not drove)
	_call(unit, body, at, delta, drove)


## At a station: the doors, and who gets on and off.
func _call(unit: int, body: Node3D, at: Dictionary, delta: float, drove: bool) -> void:
	var stop: int = at["stop"]
	if stop < 0:
		_served[unit] = -1
		body.doors(0.0, delta, not drove)
		return
	var left: float = at["left"]
	var stood: float = _stands(stop) - left
	var is_open: bool = left > DOORS_BEFORE and stood > DOORS_AFTER
	body.doors(side_of(stop) if is_open else 0.0, delta, not drove)
	var platform := [station_of(stop), side_of(stop)]
	if not body.is_open() or _served[unit] == stop or (stood < SERVES_BY and not crowd.is_here(platform)):
		return
	_served[unit] = stop
	var doors: Array[Dictionary] = []
	for door: Node3D in body.doorways:
		var out: Vector3 = door.global_basis.x * (1.0 if door.global_basis.x.dot(door.global_position - body.cars[door.get_meta(&"car")].global_position) > 0.0 else -1.0)
		doors.append({"out": door.global_position + out * 0.9, "in": door.global_position - out * 0.55})
	var off := mini(_dice.randi_range(1, 5), _load[unit])
	_load[unit] = maxi(0, _load[unit] - off)
	_seat_them(unit, body)
	crowd.call_at(platform, doors, 24 - _load[unit], off if left > 6.0 else 0, func() -> void:
		_load[unit] += 1
		if bodies.has(unit):
			_seat_them(unit, bodies[unit]))


func _seat_them(unit: int, body: Node3D, at_once := true) -> void:
	var transit: Node = world.systems.get("transit")
	var yours: bool = transit != null and transit.aboard(self, unit)
	crowd.seat(body, _load[unit], _dice, yours, transit.seat if yours else Vector2i(-1, -1), at_once)


## How long a train stands at a stop (s).
func _stands(stop: int) -> float:
	return fposmod(table.leaves[stop] - table.arrives[stop], table.round_time)


## Something on the track ahead: the horn, and the brakes. It is late by what it lost.
func _mind_the_line(unit: int, body: Node3D, delta: float) -> void:
	var usual: float = table.where(unit, now() - late[unit])["speed"]
	if usual < 0.1:
		_rate[unit] = 1.0
	else:
		_looks_in[unit] -= delta
		if _looks_in[unit] <= 0.0:
			_looks_in[unit] = MINDS_EVERY
			var free := _free_ahead(body)
			body.set_meta(&"free", free)
			if free < LOOKS_AHEAD and now() - _whistled > 4.0:
				_whistled = now()
				body.whistle()
		var free: float = body.get_meta(&"free", INF)
		var going := usual * _rate[unit]
		var wanted := 1.0 + (CATCHES_UP if late[unit] > 0.0 else 0.0)
		if free - STOPS_SHORT < going * going / (2.0 * BRAKES) + 4.0:
			wanted = 0.0
		if going < 0.3 and wanted == 0.0:
			_stood[unit] += delta
		elif wanted > 0.0:
			_stood[unit] = 0.0
		if _stood[unit] > PATIENCE:
			wanted = minf(1.0, CREEPS / usual)
		# (By how fast it goes itself: the timetable may be pulling away meanwhile.)
		var goes := move_toward(body.speed, usual * wanted, (BRAKES if usual * wanted < body.speed else PULLS) * delta)
		_rate[unit] = goes / usual
	late[unit] = maxf(0.0, late[unit] + (1.0 - _rate[unit]) * delta)


## Metres of track free of vehicles and people before its front.
func _free_ahead(body: Node3D) -> float:
	var ahead: float = body.speed * body.speed / (2.0 * BRAKES) + 30.0
	var least := INF
	var front: float = body.s + body.way * Train.HALF
	var step := 9.0
	var reach := minf(ahead, LOOKS_AHEAD)
	var near: Array = []
	var middle: Vector3 = line.frame(front + body.way * reach * 0.5).origin
	for group: StringName in [&"vehicle", &"on_wheels", &"npc", &"animal"]:
		near.append_array(Nearby.around(group, middle, reach * 0.5 + 12.0))
	if world.player.vehicle == null and not world.player.busy:
		near.append(world.player)
	if near.is_empty():
		return INF
	var off := step * 0.5
	while off < reach:
		var s: float = front + body.way * off
		var here: Transform3D = line.frame(s) * Transform3D(Basis(), Vector3(RailTrack.side_at(line, s, body.way) * RailLine.TRACK * _side, 0, 0))
		var inverse := here.affine_inverse()
		for one: Node3D in near:
			var there: Vector3 = inverse * one.global_position
			var wide := 1.4 if one.get("hull") == null else 1.3 + (one.hull as AABB).size.x * 0.5
			if absf(there.z) <= step * 0.5 + 0.1 and absf(there.x) < wide and absf(there.y) < 2.5:
				least = minf(least, off - body.way * there.z - 0.5)
		if least < INF:
			return maxf(least, 0.0)
		off += step
	return INF


# --- What core/transit.gd asks of it ------------------------------------------------------

## Where they call, as core/buses.gd has it: at a station once for each way.
func calls() -> Array[Array]:
	var theirs: Array[Dictionary] = []
	if line:
		for stop in table.marks.size():
			theirs.append({"stop": stop, "at": line.on_platform(station_of(stop), side_of(stop), 1.0, 2.6).origin, "table": table, "k": stop})
	return [theirs]


func has_unit(unit: int) -> bool:
	return line != null and unit >= 0 and unit < table.count


## Not behind any more: the clock is about to be moved on for this one.
func on_time(unit: int) -> void:
	late[unit] = 0.0


## Somebody waits for this one: it comes by the timetable, as `next_at` has it.
func expect(unit: int) -> void:
	on_time(unit)


## The next to come to a stop: {unit, wait}.
func next_at(stop: int) -> Dictionary:
	return table.next_at(stop, now())


## The stop a unit stands at with its doors open, or -1.
func open_at(unit: int) -> int:
	return state(unit)["stop"] if bodies.has(unit) and bodies[unit].is_open() else -1


func next_stop(unit: int) -> int:
	return state(unit)["next"]


## Seconds until a unit has its doors open at a stop.
func until(unit: int, stop: int) -> float:
	return table.until(unit, stop, now() - late[unit]) + DOORS_AFTER + Train.DOORS_IN + 0.3


## Out of the door nearest to where you sat: before it, facing away from the train.
func way_off(unit: int, from: Vector3) -> Transform3D:
	var body: Node3D = bodies[unit]
	var door: Node3D = body.door_nearest(from)
	var car: Node3D = body.cars[door.get_meta(&"car")]
	var out: Vector3 = car.global_basis.x * signf(car.global_basis.x.dot(door.global_position - car.global_position))
	return Transform3D(Basis.looking_at(Vector3(out.x, 0, out.z).normalized(), Vector3.UP), door.global_position + out * 0.8 + Vector3.UP * 0.12)


func seat_near(unit: int, door: Node3D) -> Vector2i:
	return bodies[unit].seat_by(door)


func seat_at(unit: int, seat: Vector2i) -> Transform3D:
	return bodies[unit].seat_at(seat)


## The platform you stand on, as a stop trains call at: the one that has the next train, or
## -1.
func stop_near(at: Vector3) -> int:
	if line == null:
		return -1
	for number in line.stations.size():
		var station: Dictionary = line.stations[number]
		if station["at"].distance_to(at) > RailLine.PLATFORM_HALF + 6.0 or is_nan(line.floor_at(at.x, at.z)):
			continue
		var side := signf((line.frame(station["s"]).affine_inverse() * at).x)
		var best := -1
		var least := INF
		for stop in table.marks.size():
			if station_of(stop) == number and side_of(stop) == side:
				var wait: float = table.next_at(stop, now())["wait"]
				if wait < least:
					least = wait
					best = stop
		return best
	return -1


## On the maps: the stations.
func signs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if line:
		for station: Dictionary in line.stations:
			out.append({"sign": &"train", "at": station["at"], "pin": &""})
	return out


## Another game is loaded: the trains are where its clock has them.
func restore(_data: Dictionary) -> void:
	if line == null:
		return
	late.fill(0.0)
	_rate.fill(1.0)
	for unit: int in bodies.keys():
		_put_away(unit)
	crowd.clear()
	_last = now()
	_stations_near(world.player.global_position)  # (you may stand on its platform)
