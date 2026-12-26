extends Node3D
## The buses (region "world.buses"): lines that go round from stop to stop, by the game's
## clock, whether anyone looks or not. The other of the two services of core/transit.gd.
##
## Like a train (core/railway.gd) a bus is a number on the timetable (core/timetable.gd)
## until you are near. Then it is a car in the traffic like any other
## (core/traffic_car.gd), which keeps to its lane, stands at the red lights and behind whoever
## is ahead: where it really is says how `late` it is, and it does not leave a stop before
## its time. A number again, it is as late as it was, and makes that up a little at a time.
##
## Units and stops are numbered through all the lines, one after the other.

const BusLine := preload("res://core/bus_line.gd")
const Bus := preload("res://core/bus.gd")
const TrafficCar := preload("res://core/traffic_car.gd")
const Lanes := preload("res://core/lanes.gd")
const Passengers := preload("res://core/passengers.gd")
const Prop := preload("res://core/prop.gd")
const Screen := preload("res://core/screen.gd")
const Places := preload("res://core/places.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")
const StreetKit := preload("res://core/street_kit.gd")
const Shapes := preload("res://core/shapes.gd")
const Plates := preload("res://core/plates.gd")

const PAY_THE_DRIVER := true
const INSPECTED := false
const VEHICLE := "base.bus"

## Seen from here on, and let go again beyond the second (m); a stop's sign and shelter.
const SEEN_FROM := 170.0
const GONE_FROM := 210.0
const BODIES := 2
const STOP_FROM := 190.0
const LOOK := 0.25
## So near the stop it goes over to the kerb, so near it has got there (m). Held up behind
## someone who stands at the stop, it opens its doors where it is after a while (m, s).
const PULLS_IN := 32.0
const THERE := 1.6
const NEARLY := 21.0
const GIVES_UP := 3.5
## Doors: open this long after it stopped, shut this long before it goes, open at least so
## long (s).
const DOORS_AFTER := 0.4
const DOORS_BEFORE := 1.2
const STANDS_LEAST := 7.0
## Come by a jump of the clock, it waits this long at most for the people to be out (s).
const SERVES_BY := 3.0
const CATCHES_UP := 0.1
const JUMP := 1.0
## They are seen to this often (s): their driver drives them (core/traffic_car.gd), and that
## is every step. In every picture only the one you are on, and one whose doors move.
const EVERY := 0.1
const CRUISES := 10.0
## Waiting for it is within this of the stop's sign (m).
const AT_STOP := 7.5
## From the middle of the bus to the sign, where its front door is.
const SIGN_AHEAD := 4.6

var world: Node
var fare := 0
var fine := 0
var lines: Array[BusLine] = []
var crowd: Passengers
var bodies: Dictionary = {}  # unit -> core/bus.gd
var late := PackedFloat32Array()
var _expected := -1  # the unit you wait for, while the time goes by

var _units: Array[Array] = []  # [line, its unit there]
var _stops: Array[Array] = []  # [line, its stop there]
var _posts: Dictionary = {}  # stop -> its node
var _marks: Dictionary = {}  # stop -> where a bus stands at it
var _load := PackedInt32Array()
## Wrecked, or somebody drove off with it: not out again until you are far away.
var _lost: Dictionary = {}
var _side := 1.0
var _look := 0.0
var _last := 0.0
var _since := 0.0
var _moves := false  # does one of them have to be seen to in the next picture?
var _dice := RandomNumberGenerator.new()


func setup(p_world: Node) -> void:
	_dice.seed = randi()
	world = p_world
	var cfg: Dictionary = world.region.get("world", {}).get("buses", {})
	if cfg.is_empty() or world.lanes == null:
		set_process(false)
		return
	_side = world._driving_side()
	process_priority = -2  # (after the cars, before whoever is aboard)
	world.day_night.process_priority = -4
	fare = int(cfg.get("fare", 2))
	crowd = Passengers.new()
	crowd.name = "Passengers"
	add_child(crowd)
	crowd.setup(world, cfg.get("people", []))
	for one: Dictionary in cfg["lines"]:
		var line := BusLine.new()
		line.setup(world, one, _hour())
		for k in line.stops.size():
			_stops.append([line, k])
		for k in line.table.count:
			_units.append([line, k])
			_load.append(2 + (_units.size() * 5) % 6)
		lines.append(line)
	late.resize(_units.size())
	_last = now()
	# (What a stop is made of, while nobody waits for it.)
	_sign_mesh()
	Prop.mesh_of("shelter")


# --- By the clock -------------------------------------------------------------------------

func _hour() -> float:
	return world.day_night.day_length_minutes * 60.0 / 24.0


func now() -> float:
	return (world.day_night.day * 24.0 + world.day_night.time_of_day) * _hour()


## Where a unit is (Timetable.where), its stops by the numbers they have here.
func state(unit: int) -> Dictionary:
	var line: BusLine = _units[unit][0]
	var out := line.table.where(_units[unit][1], now() - late[unit])
	var first := _first_stop(line)
	if out["stop"] >= 0:
		out["stop"] += first
	out["next"] += first
	return out


func _first_stop(line: BusLine) -> int:
	var out := 0
	for one in lines:
		if one == line:
			break
		out += one.stops.size()
	return out


func has_unit(unit: int) -> bool:
	return unit >= 0 and unit < _units.size()


func stop_name(stop: int) -> String:
	var named: Variant = _stops[stop][0].stops[_stops[stop][1]]["name"]
	return Content.words(named) if named is Dictionary else String(named)


func bound_for(stop: int) -> String:
	var line: BusLine = _stops[stop][0]
	return stop_name(_first_stop(line) + (int(_stops[stop][1]) + 1) % line.stops.size())


func next_stop(unit: int) -> int:
	if bodies.has(unit):
		var bus: Node3D = bodies[unit]
		var line: BusLine = _units[unit][0]
		return _first_stop(line) + (bus.stop + (1 if bus.standing else 0)) % line.stops.size()
	return state(unit)["next"]


func open_at(unit: int) -> int:
	return _first_stop(_units[unit][0]) + bodies[unit].stop if bodies.has(unit) and bodies[unit].is_open() else -1


func until(unit: int, stop: int) -> float:
	return _units[unit][0].table.until(_units[unit][1], _stops[stop][1], now() - late[unit]) + DOORS_AFTER + Bus.OPENS_IN + 0.3


func on_time(unit: int) -> void:
	late[unit] = 0.0


## Somebody waits for this one, which goes in one go: it is then as late as it was, as `next_at`
## has it. (By the timetable it would have come and gone before they look up.)
func expect(unit: int) -> void:
	_expected = unit


## The next to come to a stop: {unit, wait}. (One that stands there is leaving.)
func next_at(stop: int) -> Dictionary:
	var line: BusLine = _stops[stop][0]
	var best := {"unit": 0, "wait": INF}
	for unit in _units.size():
		if _units[unit][0] != line or _lost.has(unit):
			continue
		var wait := line.table.until(_units[unit][1], _stops[stop][1], now() - late[unit])
		if wait == 0.0 and not (bodies.has(unit) and bodies[unit].is_open()):
			wait = line.table.round_time
		if wait < best["wait"]:
			best = {"unit": unit, "wait": wait}
	return best


## The stop whose sign you stand at, or -1.
func stop_near(at: Vector3) -> int:
	for stop: int in _posts:
		if _posts[stop].global_position.distance_to(at) < AT_STOP:
			return stop
	return -1


# --- As time goes by ----------------------------------------------------------------------

func _process(delta: float) -> void:
	_since += delta
	if _since < EVERY and not _moves:
		return
	delta = _since
	_since = 0.0
	_moves = false
	var time := now()
	var jumped := absf(time - _last) > JUMP
	_last = time
	_look -= delta
	var looking := _look <= 0.0 or jumped
	if looking:
		_look = LOOK
	if jumped:
		crowd.time_went_by()
	var here: Vector3 = world.player.vehicle.global_position if world.player.vehicle else world.player.global_position
	for unit in _units.size():
		if bodies.has(unit):
			_run(unit, delta, jumped, here)
			continue
		if late[unit] != 0.0:
			late[unit] = move_toward(late[unit], 0.0, delta * CATCHES_UP)
		if not looking:
			continue
		var far: float = _units[unit][0].point_at(state(unit)["at"]).distance_to(here)
		if far > GONE_FROM:
			_lost.erase(unit)
		elif far < SEEN_FROM and bodies.size() < BODIES and not _lost.has(unit):
			if Screen.my_turn():
				_bring_out(unit, false)
			else:
				_look = 0.0
	if jumped:
		_expected = -1
	if looking:
		for stop in _stops.size():
			if _mind_the_stop(stop, here):
				break  # (the next one at the next look)


func _bring_out(unit: int, whatever_it_takes: bool) -> void:
	var line: BusLine = _units[unit][0]
	var where := state(unit)
	var there := line.leg_at(where["at"])
	var lane := line.legs[there["leg"]]
	var at: Vector3 = world.lanes.point_at(lane, there["along"])
	for car: Node3D in Nearby.around(&"on_wheels", at, 11.0):
		if not whatever_it_takes:
			return  # (a little later, then, and further on)
		if not car.police and not car.on_call:
			car.traffic.retire(car)
	var def: Dictionary = Content.vehicles[VEHICLE].duplicate()
	def["paints"] = [line.color]
	var traffic: Node = world.traffic if world.lanes.kinds[lane] == Lanes.STREET or world.highway == null else world.highway
	var car := TrafficCar.new()
	car.setup(traffic, VEHICLE, def, lane, mini(world.lanes.next_point(lane, at), world.lanes.lines[lane].size() - 1), at, CRUISES)
	car.plate = Plates.of("bus:%d" % unit)  # (the same bus, however often it is put there)
	car.on_call = true
	car.driver["fighter"] = false
	car.driver["locks"] = false
	car.rounds = line.legs
	car.round_turns = line.turns
	car.round_at = there["leg"]
	traffic.add_child(car)
	var bus := Bus.new()
	car.add_child(bus)
	bus.setup(car, _side)
	for door: Node3D in bus.doorways:
		door.use = func(_player: Node3D) -> void: world.systems["transit"].board(self, unit, door)
	bodies[unit] = bus
	bus.tree_exiting.connect(_leaves.bind(unit, bus))
	bus.leg = there["leg"]
	_as_the_clock_says(unit, where)
	_seat_them(unit)


## Puts it where the timetable has it: at a stop, by the kerb and with its doors open.
func _as_the_clock_says(unit: int, where: Dictionary) -> void:
	var bus: Node3D = bodies[unit]
	var line: BusLine = _units[unit][0]
	var there := line.leg_at(where["at"])
	var lane := line.legs[there["leg"]]
	bus.leg = there["leg"]
	bus.car.round_at = there["leg"]
	bus.car.put_on_lane(lane, world.lanes.point_at(lane, there["along"]))
	bus.car.mind.called_by = null
	bus.car.mind.aside = 0.0
	bus.held = 0.0
	bus.served = false
	bus.standing = where["stop"] >= 0
	bus.car.mind.holds = bus.standing
	if bus.standing:
		var k: int = _stops[where["stop"]][1]
		bus.stop = k
		bus.stood = _stands(line, k) - float(where["left"])
		var over: float = bus.car.mind.MAKES_ROOM * _side
		bus.car.mind.aside = over
		bus.car._aside = over
		bus.car._out = bus.car.global_basis.x * over
		bus.car.global_position += bus.car._out
	else:
		bus.stop = _stops[where["next"]][1]
		bus.stood = 0.0
		bus.car.speed = float(where["speed"])
	bus.doors(bus.standing and bus.stood > DOORS_AFTER, 0.0, true)


func _stands(line: BusLine, k: int) -> float:
	return fposmod(line.table.leaves[k] - line.table.arrives[k], line.table.round_time)


## The body of a unit whatever it takes, or null when it is wrecked or taken.
func body_of(unit: int) -> Node3D:
	if bodies.has(unit) and not _runs(unit):
		_lose(unit)
	if not bodies.has(unit) and not _lost.has(unit):
		if bodies.size() >= BODIES:
			_put_away(bodies.keys()[0])
		_bring_out(unit, true)
	return bodies.get(unit)


func _runs(unit: int) -> bool:
	var bus: Variant = bodies[unit]
	return is_instance_valid(bus) and bus.is_inside_tree() and not bus.car.is_queued_for_deletion() and bus.car.is_in_group(&"on_wheels")


func _lose(unit: int) -> void:
	bodies.erase(unit)
	_lost[unit] = true
	late[unit] = 0.0


## Taken or wrecked, another car stands where it was (core/traffic_car.gd: `became`), and
## whoever sat in it gets out of that.
func _leaves(unit: int, bus: Node3D) -> void:
	if bodies.get(unit) == bus:
		_everybody_out.call_deferred(unit, bus)


func _everybody_out(unit: int, bus: Variant) -> void:  # (put away, it is not there any more)
	if not is_instance_valid(bus) or not is_instance_valid(bus.car.became):
		return
	var doors: Array[Vector3] = []
	for door: Node3D in bus.doorways:
		doors.append(door.position * Vector3(1, 0, 1) + Vector3(_side * 0.8, 0.0, 0.0))
	crowd.all_out(bus.car.became, doors, _load[unit])
	_load[unit] = 0


func _put_away(unit: int) -> void:
	if _runs(unit):
		bodies[unit].car.traffic.retire(bodies[unit].car)
	bodies.erase(unit)


func _run(unit: int, delta: float, jumped: bool, here: Vector3) -> void:
	if not _runs(unit):
		_lose(unit)
		return
	var bus: Node3D = bodies[unit]
	var car: Node3D = bus.car
	var transit: Node = world.systems["transit"]
	var is_yours: bool = transit.aboard(self, unit)
	if jumped:
		late[unit] = late[unit] if is_yours or unit == _expected else 0.0
		_as_the_clock_says(unit, state(unit))
		_seat_them(unit)
		return
	if not is_yours and car.global_position.distance_to(here) > GONE_FROM:
		_put_away(unit)
		return
	var line: BusLine = _units[unit][0]
	var after := (int(bus.leg) + 1) % line.legs.size()
	if car._under != line.legs[bus.leg] and car._under == line.legs[after]:
		bus.leg = after
	if bus.standing:
		_stand(unit, bus, line, delta)
	else:
		_drive(unit, bus, line, delta)
	_seat_them(unit, false)
	_moves = _moves or is_yours or bus.doors_move()


## On the way: how late it is, and over to the kerb where the stop is near.
func _drive(unit: int, bus: Node3D, line: BusLine, delta: float) -> void:
	var car: Node3D = bus.car
	bus.doors(false, delta)
	car.mind.halts_in = INF
	var stop: Dictionary = line.stops[bus.stop]
	var at: float = line.starts[bus.leg] + world.lanes.along(line.legs[bus.leg], car.global_position)
	if not car._turning.is_empty() and car._turning[0]:  # (held up in the junction it is not at the start of its lane yet)
		at -= car.global_position.distance_to(world.lanes.lines[line.legs[bus.leg]][0])
	late[unit] = _behind_by(unit, line, line.table.moment_at(at))
	var left := wrapf(line.table.marks[bus.stop] - at, -line.metres * 0.5, line.metres * 0.5)
	# (Known from far off: or it would be beside somebody there, its doors to a parked car.)
	car.mind.halts_in = left if left > 0.0 else INF
	car.mind.may_halt_short = NEARLY
	if bus.leg != stop["leg"] or left > PULLS_IN:
		return
	car.mind.called_by = _mark(line, bus.stop)
	car.mind.halts_in = left
	bus.held = bus.held + delta if car.speed < 0.3 else 0.0
	if car.speed < 0.3 and (left < THERE or (left < NEARLY and bus.held > GIVES_UP)):
		car.mind.holds = true
		bus.standing = true
		bus.stood = 0.0
		bus.served = false


## At a stop: the doors, who gets on and off, and off again when it is time.
func _stand(unit: int, bus: Node3D, line: BusLine, delta: float) -> void:
	bus.stood += delta
	var k: int = bus.stop
	var table := line.table
	var leaves: float = table.leaves[k] if k > 0 else table.round_time
	var arrives: float = table.arrives[k]
	var moment := fposmod(now() + int(_units[unit][1]) * table.every, table.round_time)
	var over := wrapf(moment - leaves, -table.round_time * 0.5, table.round_time * 0.5)  # s past its time
	late[unit] = maxf(over, 0.0) if over > arrives - leaves else over - (arrives - leaves)
	var goes: bool = over >= 0.0 and bus.stood > STANDS_LEAST + DOORS_BEFORE
	var shuts: bool = over > -DOORS_BEFORE and bus.stood > STANDS_LEAST
	if goes and bus._open == 0.0:
		bus.standing = false
		bus.held = 0.0
		bus.stop = (k + 1) % line.stops.size()
		bus.car.mind.called_by = null
		bus.car.mind.holds = false
		return
	bus.doors(bus.stood > DOORS_AFTER and not shuts, delta)
	if bus.is_open() and not bus.served and (bus.stood > SERVES_BY or crowd.is_here(_first_stop(line) + k)):
		bus.served = true
		_call(unit, bus, _first_stop(line) + k)


func _behind_by(unit: int, line: BusLine, moment: float) -> float:
	var table := line.table
	return wrapf(now() + int(_units[unit][1]) * table.every - moment, -table.round_time * 0.5, table.round_time * 0.5)


func _call(unit: int, bus: Node3D, stop: int) -> void:
	var doors: Array[Dictionary] = []
	for door: Node3D in bus.doorways:
		var out: Vector3 = bus.car.global_basis.x * _side
		var before: Vector3 = door.global_position + out * 0.8
		before.y = Places.ground(world, before)
		doors.append({"out": before, "in": door.global_position - out * 0.7 + Vector3.UP * 0.3})
	var off := mini(_dice.randi_range(0, 2), _load[unit])
	_load[unit] = maxi(0, _load[unit] - off)
	_seat_them(unit)
	crowd.call_at(stop, doors, bus.car._model.seats.size() - 2 - _load[unit], off, func() -> void:
		_load[unit] += 1
		if bodies.has(unit) and _runs(unit):
			_seat_them(unit))


func _seat_them(unit: int, at_once := true) -> void:
	var transit: Node = world.systems.get("transit")
	var yours: bool = transit != null and transit.aboard(self, unit)
	crowd.seat(bodies[unit], _load[unit], _dice, yours, transit.seat if yours else Vector2i(-1, -1), at_once)


# --- What core/transit.gd asks of it ------------------------------------------------------

## Where they call, line by line: {stop, at (where you wait), table and k (its number there)}.
func calls() -> Array[Array]:
	var out: Array[Array] = []
	for line in lines:
		var first := _first_stop(line)
		var theirs: Array[Dictionary] = []
		for k in line.stops.size():
			var kerb: Transform3D = line.stops[k]["at"]
			theirs.append({"stop": first + k, "at": kerb.origin - kerb.basis.z * SIGN_AHEAD + kerb.basis.x * _side * 2.2, "table": line.table, "k": k})
		out.append(theirs)
	return out


func way_off(unit: int, from: Vector3) -> Transform3D:
	var bus: Node3D = bodies[unit]
	var out: Vector3 = bus.car.global_basis.x * _side
	var at: Vector3 = bus.door_nearest(from).global_position + out * 0.9
	at.y = Places.ground(world, at) + 0.05
	return Transform3D(Basis.looking_at(Vector3(out.x, 0, out.z).normalized(), Vector3.UP), at)


func seat_near(unit: int, door: Node3D) -> Vector2i:
	return bodies[unit].seat_by(door)


func seat_at(unit: int, seat: Vector2i) -> Transform3D:
	return bodies[unit].seat_at(seat)


# --- The stops ----------------------------------------------------------------------------

## Where a bus stands at a stop: what its driver steers for.
func _mark(line: BusLine, k: int) -> Node3D:
	var stop := _first_stop(line) + k
	if not _marks.has(stop):
		var mark := Node3D.new()
		add_child(mark)
		mark.global_transform = line.stops[k]["at"]
		_marks[stop] = mark
	return _marks[stop]


## True when that is all for this picture: it was put up, or somebody else has the turn.
func _mind_the_stop(stop: int, here: Vector3) -> bool:
	var one: Dictionary = _stops[stop][0].stops[_stops[stop][1]]
	var far: float = (one["at"] as Transform3D).origin.distance_to(here)
	if _posts.has(stop) or far >= STOP_FROM:
		return false
	if not Screen.my_turn():
		_look = 0.0
		return true
	_posts[stop] = _build_stop(stop, one["at"])
	return true


## A pole with the sign, where the front door comes to stand, and a shelter behind it.
func _build_stop(stop: int, at: Transform3D) -> Node3D:
	var post := Node3D.new()
	post.name = "BusStop%d" % stop
	add_child(post)
	var out := at.basis.x * _side
	var on := func(along: float, aside: float) -> Vector3:
		var p := at.origin - at.basis.z * along + out * aside
		p.y = Places.ground(world, p)
		return p
	post.global_transform = Transform3D(at.basis, on.call(SIGN_AHEAD, 1.75))
	var sign_ := MeshInstance3D.new()
	sign_.mesh = _sign_mesh()
	sign_.visibility_range_end = 150.0
	post.add_child(sign_)
	var shelter := StaticBody3D.new()
	shelter.collision_layer = 1
	shelter.collision_mask = 0
	var looks := MeshInstance3D.new()
	looks.mesh = Prop.mesh_of("shelter")
	looks.visibility_range_end = 220.0
	shelter.add_child(looks)
	var back := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.0, 2.3, 0.2)
	back.shape = box
	back.position = Vector3(0, 1.15, 0.12)
	shelter.add_child(back)
	post.add_child(shelter)
	# (Its open side, -Z, to the road.)
	shelter.global_transform = Transform3D(Basis(Vector3.UP, atan2(out.x, out.z)), on.call(0.6, 3.15))
	var spots: Array[Transform3D] = []
	for spot: Array in [[2.6, 1.9], [0.9, 2.0], [-0.4, 2.1], [3.5, 2.5], [-1.6, 2.2], [1.7, 2.6]]:
		spots.append(Transform3D(Basis.looking_at(-out, Vector3.UP), on.call(spot[0], spot[1])))
	var way: Array[Vector3] = [on.call(-3.5, 2.3), on.call(-14.0, 2.4)]
	crowd.add_stop(stop, at.origin, spots, way, 1.0)
	return post


static var _sign: Mesh

static func _sign_mesh() -> Mesh:
	if _sign == null:
		var batch := MeshBatcher.new()
		var put := func(size: Vector3, at: Vector3, color: String, round_by := 0.02) -> void:
			batch.put(Shapes.rounded_box(size, round_by), Transform3D(Basis(), at), Color(color), "plastic")
		batch.put(StreetKit.unit("rod"), StreetKit.sized(Vector3(0.08, 2.9, 0.08), Vector3(0, 1.45, 0)), Color("c9ccd1"), "plastic")
		# A round plate across the way it comes, with a bus on it.
		for face: float in [-1.0, 1.0]:
			batch.put(StreetKit.unit("disc"), StreetKit.sized(Vector3(0.66, 0.66, 1.0), Vector3(0, 2.62, face * 0.028), Vector3(0, 0.0 if face < 0.0 else 180.0, 0)), Color("1c7f7a"), "plastic")
		put.call(Vector3(0.36, 0.25, 0.075), Vector3(0, 2.65, 0), "fbfaf5", 0.03)
		put.call(Vector3(0.29, 0.09, 0.085), Vector3(0, 2.69, 0), "1c7f7a", 0.015)
		for x: float in [-0.1, 0.1]:
			put.call(Vector3(0.06, 0.05, 0.075), Vector3(x, 2.51, 0), "fbfaf5", 0.015)
		put.call(Vector3(0.42, 0.62, 0.04), Vector3(0, 1.55, 0), "fbfaf5", 0.03)
		for k in 5:
			put.call(Vector3(0.3, 0.03, 0.05), Vector3(0, 1.74 - k * 0.09, 0), "5b6b78", 0.005)
		_sign = batch.build("Sign").mesh
	return _sign


func signs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for one in _stops:
		out.append({"sign": &"bus", "at": one[0].stops[one[1]]["at"].origin, "pin": &""})
	return out


func restore(_data: Dictionary) -> void:
	if lines.is_empty():
		return
	late.fill(0.0)
	_lost.clear()
	for unit: int in bodies.keys():
		_put_away(unit)
	crowd.clear()
	_last = now()
