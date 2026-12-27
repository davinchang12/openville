extends RefCounted
## Cars that have somewhere to go: into a bay and out of one, to a shop's door with a van, with
## somebody in the back of a taxi (core/trips.gd, trip.gd, errand.gd, into_bay.gd), and the kinds of
## driver there are. On one street of the city as it is played, emptied but for what each check
## puts there.

const IntoBay := preload("res://core/into_bay.gd")
const Trip := preload("res://core/trip.gd")
const Errand := preload("res://core/errand.gd")
const TrafficCar := preload("res://core/traffic_car.gd")
const PersonScript := preload("res://core/person.gd")
const VehicleContact := preload("res://core/vehicle_contact.gd")
const DriverMind := preload("res://core/driver_mind.gd")
const FASTER := 4

var _t: Node
var _main: Node
var _trips: Node
var _parked: Node3D
var _lane := -1
var _bays: Array[Dictionary] = []
var _said: Array[String] = []


func run(t: Node) -> void:
	_t = t
	_the_way_in_and_out()
	t.small_bayport(false)
	_main = await t.world()
	_trips = _main.systems["trips"]
	_parked = _main.systems["parked"]
	_main.weather.forced = "clear"
	_main.systems["population"].process_mode = Node.PROCESS_MODE_DISABLED
	_trips._next_in = INF
	_trips.process_mode = Node.PROCESS_MODE_INHERIT
	GameState.subtitle.connect(_on_said)
	await _find_a_street()
	if _lane >= 0:
		Engine.time_scale = FASTER
		Engine.physics_ticks_per_second = 60 * FASTER
		await _parks_and_leaves()
		await _in_forwards()
		await _somebody_behind()
		await _taken_by_you()
		await _brings_goods()
		await _in_the_back()
		await _kinds_of_driver()
		Engine.time_scale = 1.0
		Engine.physics_ticks_per_second = 60
		_says_no()
	GameState.subtitle.disconnect(_on_said)


func _on_said(_speaker: String, text: String) -> void:
	_said.append(text)


# --- The way itself ---------------------------------------------------------------------------

## Between two parked cars, for every width of street and every length of car: no part of it goes
## through either of them, the rear axle never slides sideways, and it ends in the lane.
func _the_way_in_and_out() -> void:
	var touched := 0
	var slid := 0.0
	var ends := 0.0
	var ways := 0
	var tight := INF
	for out: float in [2.2, 2.8, 3.6, 5.1]:
		for long: float in [3.9, 4.3, 4.7, 5.1]:
			for ahead: float in [1.0, -1.0]:
				var hull := AABB(Vector3(-0.9, 0.0, -long * 0.5), Vector3(1.8, 1.4, long))
				var bay := Transform3D(Basis(Vector3.UP, 0.02), Vector3(100, 0, 50))
				var way := IntoBay.between(bay, Vector3(100 - out, 0, 50), Vector3.FORWARD, hull, ahead > 0.0, ahead)
				if way == null:
					continue
				ways += 1
				tight = minf(tight, way._tight)
				var next := AABB(Vector3(-0.9, 0.0, -2.25), Vector3(1.8, 1.4, 4.5))
				var there: Array[Transform3D] = [Transform3D(Basis(), Vector3(100, 0, 44)), Transform3D(Basis(), Vector3(100, 0, 56 if ahead > 0.0 else 62))]
				var was := Vector3.INF
				for k in 101:
					var at: Transform3D = way.pose(way.long * k / 100.0)
					for other in there:
						touched += int(not VehicleContact.touch(at, hull, other, next).is_empty())
					var axle := at * Vector3(0, 0, long * IntoBay.AXLE)
					if was != Vector3.INF:
						slid = maxf(slid, absf((axle - was).normalized().dot(at.basis.x)))
					was = axle
				var last: Transform3D = way.pose(way.long)
				ends = maxf(ends, absf(last.origin.x - (100 - out)) + absf(last.basis.get_euler().y) + absf(last.origin.z - (50 - way.meets)))
				ends = maxf(ends, way.pose(0.0).origin.distance_to(bay.origin + Vector3(0, 0, way.back)))
	_t.check(ways >= 28 and touched == 0, "there is a way between a lane and a bay with a car before and behind it, and it touches neither (%d ways, %d touches, tightest %.1f m)" % [ways, touched, tight])
	_t.check(slid < 0.06 and ends < 0.05, "nothing slides sideways on it (%.3f), and it goes from the bay to the lane (%.3f m off)" % [slid, ends])


# --- The street -------------------------------------------------------------------------------

## The nearest lane with a row of bays long enough, all of them empty, and nobody driving.
func _find_a_street() -> void:
	var city: Node3D = _main.city
	var middles: Dictionary = city.lots.district_middles()
	var on: Vector2 = city.plan.pavement(middles["heron_beach"])
	_main.day_night.set_time(13.0)
	_main.player.global_position = Vector3(on.x, 0.2, on.y)
	_main.camera_rig.snap_to_target()
	city.settle(_main.player.global_position)
	await _t.frames(20)
	var most := 0
	for lane: int in _main.lanes.streets_near(_main.player.global_position, 160.0):
		var bays: Array[Dictionary] = _trips.bays_of(lane, 24.0, _main.lanes.lengths[lane] - 16.0)
		var shop: bool = not bays.is_empty() and _trips.shop_by((bays[bays.size() / 2]["at"] as Transform3D).origin, lane, 20.0) != Vector3.INF
		var good := bays.size() + (100 if shop else 0)
		if bays.size() >= 6 and good > most:
			most = good
			_lane = lane
			_bays = bays
	_t.check(_lane >= 0, "there is a street with bays to try it on (%d bays, %.0f m)" % [_bays.size(), _main.lanes.lengths[_lane] if _lane >= 0 else 0.0])
	if _lane < 0:
		return
	var middle: Vector3 = (_bays[_bays.size() / 2]["at"] as Transform3D).origin
	_main.player.global_position = _main.on_ground(middle + _to_kerb() * 9.0 - Vector3.UP * middle.y)
	_main.camera_rig.snap_to_target()
	city.settle(_main.player.global_position)
	await _t.frames(20)
	_clear()


func _to_kerb() -> Vector3:
	var way := Errand.lane_way(_main.lanes, _lane)
	return Vector3(-way.z, 0.0, way.x) * _main._driving_side()


func _clear() -> void:
	for car: Node3D in _main.get_tree().get_nodes_in_group(&"on_wheels"):
		car.get_parent().remove_child(car)
		car.free()
	for number: int in _parked._real.keys():
		_parked._real[number].free()
	_parked._real.clear()
	_parked._gone.clear()
	for bay in _bays:
		_parked._kept.erase(bay["number"])
		_parked._tell(bay["number"], false)
		var near: PackedInt32Array = _parked.bays_by((bay["at"] as Transform3D).origin, (bay["at"] as Transform3D).origin, 30.0)
		for number in near:
			_parked._tell(number, false)
	for person: Node3D in _main.npc_root.get_children():
		if person.passing or person.needed:
			person.free()
	_said.clear()


## A car somebody has left in that bay.
func _left_in(k: int, id := "base.sedan", paint := "navy") -> Node3D:
	var number: int = _bays[k]["number"]
	var bay: Transform3D = _parked.bay_at(number)
	return _parked.take_in(number, id, {"model": Content.build_model(Content.vehicles[id]["model"], paint), "paint": paint, "plate": "AB#%04d" % number}, bay, "bay:test%d" % k)


func _drives(id: String, along: float, cruise := 9.0) -> Node3D:
	var car: Node3D = TrafficCar.new()
	var at: Vector3 = _main.lanes.point_at(_lane, along)
	car.setup(_main.traffic, id, Content.vehicles[id], _lane, _main.lanes.next_point(_lane, at), at, cruise)
	car.runs_reds = true
	_main.traffic.add_child(car)
	return car


func _walker(k: int, far := 12.0) -> Node3D:
	var bay: Transform3D = _parked.bay_at(_bays[k]["number"])
	var way := Errand.lane_way(_main.lanes, _lane)
	var at: Vector3 = _main.on_ground((bay.origin + _to_kerb() * 3.0 - way * far) * Vector3(1, 0, 1))
	var one: Node3D = _trips.put_down({"shirt": "yellow", "pants": "dark", "skin": "skin_dark", "speed": 1.5}, at, 0.0)
	one.needed = false
	one._back_to_walking()
	return one


func _what(does: String) -> Dictionary:
	return Content.kinds("trips")["base." + does]


func _parks(car: Node3D, k: int) -> Trip:
	var bay := _bays[k]
	var way: IntoBay = _trips.way_between(bay["number"], _lane, bay["along"], car.hull, true)
	if way == null:
		return null
	var trip := Trip.new(_trips, _what("park").merged({"back": 0.0}, true))
	_trips.on.append(trip)
	trip.parks(car, _lane, bay["number"], way, bay["along"])
	return trip


# --- What is seen of it -----------------------------------------------------------------------

## Between two parked cars, in backwards; the same car stands there, to the millimetre and with the
## same body, whoever drove it is on the pavement, and later somebody drives it off again.
func _parks_and_leaves() -> void:
	var before := _left_in(2)
	var after := _left_in(4, "base.hatchback", "red")
	await _t.frames(30)
	var car := _drives("base.sedan", _bays[3]["along"] - 36.0)
	car.driver["look"] = {"shirt": "yellow", "pants": "dark", "skin": "skin_dark"}
	var plate: String = car.plate
	var model: Node3D = car._model
	var trip := _parks(car, 3)
	_t.check(trip != null and trip._errand._way.ahead > 0.0, "between two parked cars it goes in backwards")
	var steps := 0
	var touched := 0
	var at := Transform3D()
	var signalled := false
	var reversed := false
	while is_instance_valid(car) and car.is_inside_tree() and steps < 3600:
		await _t.get_tree().physics_frame
		steps += 1
		if is_instance_valid(car) and car.is_inside_tree():
			at = car.global_transform
			signalled = signalled or car.lights.signal_dir == int(_main._driving_side()) and trip._errand.step == Errand.COMES
			reversed = reversed or car.lights.reversing and car.speed < -0.5
			for other: Node3D in [before, after]:
				touched += int(not VehicleContact.touch(at, car.hull, other.global_transform, other.hull).is_empty())
	var bay: Transform3D = _parked.bay_at(_bays[3]["number"])
	var there: Node3D = _parked.car_in(_bays[3]["number"])
	_t.check(there != null and signalled and reversed and touched == 0, "a car signals, backs in between them without touching either and stops there (%.1f s, %d touches)" % [steps / 60.0, touched])
	if there == null:
		_clear()
		return
	_t.check(there._model == model and there.plate == plate and there.global_transform.origin.distance_to(at.origin) < 0.001 and absf(angle_difference(there.global_rotation.y, at.basis.get_euler().y)) < 0.001 and not there.lights.lit,
			"what stands there is the same car: its body, its plate %s, its place to the millimetre, its lamps out" % there.plate)
	await _t.frames(60)
	_t.check(there._resting and there.global_position.distance_to(at.origin) < 0.05 and there.health >= 100.0, "and it comes to rest where it stood (%.3f m off)" % there.global_position.distance_to(at.origin))
	var who := trip.who
	_t.check(who != null and who._body.shirt == "yellow" and there._model.who_sits(0) == null, "whoever drove it is out of it, the one who sat at the wheel")
	var inside := 0
	steps = 0
	while not trip.over and trip._looks_back < 0.0 and steps < 3600:
		await _t.get_tree().physics_frame
		steps += 1
		for other: Node3D in [before, after, there]:
			var spot: Vector3 = other.global_transform.affine_inverse() * who.global_position
			inside += int(absf(spot.x) < other.hull.size.x * 0.5 - 0.05 and absf(spot.z) < other.hull.size.z * 0.5 - 0.05)
	_t.check(inside == 0 and _main._plan().ground_height(who.global_position) > 0.0, "they walk round the tail of it to the pavement and through no car (%d steps inside one, %.1f s)" % [inside, steps / 60.0])
	trip._end("done")
	# And off again.
	var owner := _walker(3)
	var leaves := Trip.new(_trips, _what("leave"))
	_trips.on.append(leaves)
	leaves.leaves(owner, _bays[3]["number"])
	steps = 0
	touched = 0
	var flashed := false
	var signals := false
	while not leaves.over and steps < 6000:
		await _t.get_tree().physics_frame
		steps += 1
		flashed = flashed or is_instance_valid(there) and there.is_inside_tree() and there.lights.hazards
		if is_instance_valid(leaves.car):
			signals = signals or leaves.car.lights.signal_dir == -int(_main._driving_side())
			for other: Node3D in [before, after]:
				touched += int(not VehicleContact.touch(leaves.car.global_transform, leaves.car.hull, other.global_transform, other.hull).is_empty())
	var off := leaves.car
	_t.check(leaves.how == "done" and is_instance_valid(off) and off._model == model and off.plate == plate and flashed and signals and touched == 0,
			"somebody walks up to it, its lights flash, and it drives off signalling, the same car still (%s after %.1f s, %d touches)" % [leaves.how, steps / 60.0, touched])
	_t.check(not is_instance_valid(owner) and _parked.car_in(_bays[3]["number"]) == null and not _parked.has_car(_bays[3]["number"]), "who got in is in it, and the bay is empty")
	if is_instance_valid(off):
		await _t.frames(40)
		var off_lane: float = off.global_position.distance_to(_main.lanes.point_at(_lane, _main.lanes.along(_lane, off.global_position)))
		_t.check(off_lane < 0.3 and off.speed > 1.0 and off.lights.lit and off.errand == null, "it is in its lane with its lamps on, a car like any other (%.2f m off, %.1f m/s)" % [off_lane, off.speed])
	_clear()


## Where the bay behind is free too it goes in with its nose first.
func _in_forwards() -> void:
	_left_in(4)
	await _t.frames(10)
	var car := _drives("base.hatchback", _bays[3]["along"] - 40.0)
	var trip := _parks(car, 3)
	var forwards := trip != null and trip._errand._way.ahead < 0.0
	var backed := false
	var steps := 0
	while is_instance_valid(car) and car.is_inside_tree() and steps < 3000:
		await _t.get_tree().physics_frame
		steps += 1
		backed = backed or is_instance_valid(car) and car.speed < -0.1
	_t.check(forwards and not backed and _parked.car_in(_bays[3]["number"]) != null, "with the bay behind it free it drives straight in (%.1f s)" % (steps / 60.0))
	_clear()


## Whoever comes up behind one that backs in leaves it room and is soon by; one that wants out lets
## whoever comes by first.
func _somebody_behind() -> void:
	_left_in(2)
	_left_in(4)
	await _t.frames(10)
	var car := _drives("base.sedan", _bays[3]["along"] - 30.0)
	var trip := _parks(car, 3)
	var next := _drives("base.hatchback", maxf(_bays[3]["along"] - 46.0, 1.0))
	var steps := 0
	var touched := 0
	var past := -1
	while steps < 3600 and (past < 0 or not trip._at_stands):
		await _t.get_tree().physics_frame
		steps += 1
		if is_instance_valid(car) and car.is_inside_tree() and is_instance_valid(next):
			touched += int(not VehicleContact.touch(car.global_transform, car.hull, next.global_transform, next.hull).is_empty())
		if past < 0 and (not is_instance_valid(next) or next._under != _lane or _main.lanes.along(_lane, next.global_position) > _bays[3]["along"] + 9.0):
			past = steps
	_t.check(trip._at_stands and past > 0 and past < 2400 and touched == 0, "somebody close behind waits for it, touches it nowhere and is by after %.1f s" % (past / 60.0))
	trip._end("done")
	for one: Node3D in _main.get_tree().get_nodes_in_group(&"on_wheels"):
		one.free()
	# (One in the bay that wants out, and one who comes.)
	var driver := {"role": &"pedestrian", "look": {"shirt": "red", "skin": "skin"}, "fighter": false, "locks": false}
	var way: Dictionary = _trips.way_out(_bays[3]["number"])
	var out: Node3D = _main.traffic.out_of_a_bay(_parked.let_out(_bays[3]["number"]), way["lane"], driver, 8.0)
	out.errand = Errand.from_bay(out, way["lane"], way["way"], way["along"])
	var comes := _drives("base.sedan", maxf(_bays[3]["along"] - 34.0, 1.0), 10.0)
	var slowest := INF
	steps = 0
	while steps < 2400 and is_instance_valid(comes) and comes._under == _lane and _main.lanes.along(_lane, comes.global_position) < _bays[3]["along"] + 4.0:
		await _t.get_tree().physics_frame
		steps += 1
		if steps > 60:
			slowest = minf(slowest, comes.speed)
	_t.check(slowest > 4.0 and out.errand != null, "whoever pulls out lets somebody who comes go by first (they never went slower than %.1f m/s)" % slowest)
	while steps < 3000 and out.errand != null:
		await _t.get_tree().physics_frame
		steps += 1
	_t.check(out.errand == null, "and is then on its way (%.1f s)" % (steps / 60.0))
	_clear()


## You take a car whose owner is on the way to it.
func _taken_by_you() -> void:
	var car := _left_in(3)
	await _t.frames(20)
	var owner := _walker(3, 14.0)
	var trip := Trip.new(_trips, _what("leave"))
	_trips.on.append(trip)
	trip.leaves(owner, _bays[3]["number"])
	await _t.frames(30)
	var player: Node3D = _main.player
	var was: Vector3 = player.global_position
	player.global_position = car.door().origin
	player.enter_vehicle(car)
	for k in 90:
		await _t.get_tree().physics_frame
	_t.check(trip.over and trip.how == "taken" and _said.has(Content.t("carjacked")) and owner.job.get("after") == player,
			"whoever is on the way to their car and sees you in it shouts and comes after you (%s, %s)" % [trip.how, _said])
	var called := false
	for k in 1800:
		await _t.get_tree().physics_frame
		called = called or not is_instance_valid(owner) or not owner.reports.is_empty() or owner.state == "call"
		if called:
			break
	_t.check(called, "and then rings the police")
	_t.check(car.get_parent() == _main.dynamic_root and not _parked.has_car(_bays[3]["number"]), "the car is one you took, as any other")
	player.exit_vehicle()
	car.free()
	_main.wanted.clear()
	player.global_position = was
	_clear()


## A van at the kerb, its driver to and fro with crates, and on.
func _brings_goods() -> void:
	var van := _drives("base.van", maxf(_bays[2]["along"] - 34.0, 1.0))
	var trip := Trip.new(_trips, _what("goods"))
	var found: bool = _trips._stop_of(trip, van)
	_t.check(found, "a van finds a place at the kerb by a shop")
	if not found:
		_clear()
		return
	var steps := 0
	var carried := 0
	var hazards := false
	var in_lane := 0.0
	while not trip.over and steps < 9000:
		await _t.get_tree().physics_frame
		steps += 1
		if is_instance_valid(trip.who):
			carried += int(trip.who._body.get_meta(&"prop", "") == "crate")
			hazards = hazards or van.lights.hazards
			in_lane = absf(van._aside)
	_t.check(trip.how == "done" and carried > 60 and hazards and in_lane > 1.8 and _trips._lying.size() >= 2,
			"it stands out of the lane with its hazard lights on, its driver carries crates to the shop, and it drives on (%s after %.0f s, %.1f m aside, %d put down)" % [trip.how, steps / 60.0, in_lane, _trips._lying.size()])
	_t.check(is_instance_valid(van) and not van.driver.get("out", false) and van.errand == null, "with its driver at the wheel")
	_clear()


## Out of the back of a taxi, and into it.
func _in_the_back() -> void:
	var cab := _drives("bayport.taxi", maxf(_bays[2]["along"] - 34.0, 1.0))
	var people: int = _main.npc_root.get_child_count()
	var trip := Trip.new(_trips, _what("set_down"))
	var found: bool = _trips._stop_of(trip, cab)
	var had: int = cab.crew.people.size()
	var steps := 0
	while found and not trip.over and steps < 5000:
		await _t.get_tree().physics_frame
		steps += 1
	_t.check(found and trip.how == "done" and had == 1 and cab.crew.people.is_empty() and _main.npc_root.get_child_count() == people + 1, "a taxi stops, and who sat in the back gets out (%s after %.0f s)" % [trip.how, steps / 60.0])
	_clear()
	cab = _drives("bayport.taxi", maxf(_bays[2]["along"] - 36.0, 1.0))
	var who := _walker(3, 0.0)
	trip = Trip.new(_trips, _what("pick_up"))
	found = _trips._stop_of(trip, cab, who.global_position)
	if found:
		trip.waves(who)
	steps = 0
	while found and not trip.over and steps < 6000:
		await _t.get_tree().physics_frame
		steps += 1
	_t.check(found and trip.how == "done" and cab.crew.people.size() == 1 and not is_instance_valid(who), "and somebody who waves for one gets in and is driven off (%s after %.0f s)" % [trip.how, steps / 60.0])
	_clear()


func _kinds_of_driver() -> void:
	var kinds := Content.kinds("drivers")
	var over := {}
	for id: String in ["base.hurried", "base.careful"]:
		var car := _drives("base.sedan", 2.0, 9.0)
		car.mind.take_after(kinds[id])
		var steps := 0
		while car._under == _lane and _main.lanes.along(_lane, car.global_position) < 50.0 and steps < 3000:
			await _t.get_tree().physics_frame
			steps += 1
		over[id] = steps / 60.0
		_clear()
	_t.check(over["base.hurried"] < over["base.careful"] - 0.8, "who is in a hurry is down the street before who is careful (%.1f s and %.1f s)" % [over["base.hurried"], over["base.careful"]])
	var car := _drives("base.sedan", 20.0)
	var behind := _drives("base.sedan", 12.0)
	car.mind.take_after(kinds["base.on_the_phone"])
	car.mind.at_red = true
	car.speed = 0.0
	behind.speed = 0.0
	var steps := 0
	while car.speed < 0.5 and steps < 900:
		await _t.get_tree().physics_frame
		steps += 1
	_t.check(steps > 60 and steps < 240, "who is on the phone does not see that it is green until somebody honks (%.1f s)" % (steps / 60.0))
	_clear()


## The one place that says no.
func _says_no() -> void:
	var at: Vector3 = (_bays[3]["at"] as Transform3D).origin
	var may: bool = not _trips.says_no(at)
	_main.wanted._set_stars(2)
	var chased: bool = _trips.says_no(at)
	_main.wanted._set_stars(0)
	var mark := Node3D.new()
	_main.add_child(mark)
	mark.global_position = at + Vector3(20, 0, 0)
	mark.add_to_group("objective")
	var by_a_goal: bool = _trips.says_no(at)
	mark.free()
	_t.check(may and chased and by_a_goal, "nobody parks or delivers near a mission's goal or while the police are after you (%s, %s, %s)" % [may, chased, by_a_goal])
