extends RefCounted
## What there is to win and to find, in the whole of Bayport: every race's course is laid
## and driven to its end by those who race on it; a robot at the wheel, on the saddle, in a
## boat and on foot wins some and loses some, by the same controls a player has; and what
## came of it is there again after a load.

const Hand := preload("res://core/race_hand.gd")
const Races := preload("res://core/races.gd")
const Places := preload("res://core/places.gd")

const KEYS: Array[String] = ["move_forward", "move_back", "move_left", "move_right", "handbrake", "run", "jump", "attack"]

var _t: Node
var _main: Node
var _races: Node
var _was := Vector3.ZERO  # where it was a step ago
var _mine: Node3D  # what the robot came in
var _furthest := 0.0
var _keeps := 0.0  # to the side of the line
var _stands := 0
var _backs := 0
var _held := 0  # steps it has got no further


func run(t: Node) -> void:
	_t = t
	_t.small_bayport(false)
	_main = await t.world()
	_main.weather.forced = "clear"
	_races = _main.systems["races"]
	GameState.money = 100000
	_courses()
	await _nothing_in_the_way()
	await _everyone_gets_home()
	await _a_robot_races()
	_let_go()


func _let_go() -> void:
	for key in KEYS:
		Input.action_release(key)


# --- Races ----------------------------------------------------------------------------------

func _courses() -> void:
	var all: Array = _races.all()
	var ways := {}
	_t.check(all.size() >= 8, "there are races to enter (%d)" % all.size())
	for race: Dictionary in all:
		var id := String(race["id"])
		var start: Transform3D = _races.start_of(id)
		var began := Time.get_ticks_msec()
		var course: RefCounted = _races.course_of(id)
		var took := Time.get_ticks_msec() - began
		_t.check(course != null and Places.known(start), "%s can be laid" % id)
		if course == null:
			continue
		for leg: Dictionary in course.legs:
			ways[leg["by"]] = true
		var wrong := 0
		var steepest := 0.0
		for k in range(1, course.line.size()):
			var p: Vector3 = course.line[k]
			var leg: Dictionary = course.leg_at(k * course.step)
			var bed: float = _main.world_gen.height(p.x, p.z)
			if leg["way"] == "water":
				wrong += int(bed > _main.world_gen.sea_level - 1.0)
			elif leg["way"] == "country":
				wrong += int(bed < _main.world_gen.sea_level + 0.2)
				steepest = maxf(steepest, absf(p.y - course.line[k - 1].y) / course.step)
			elif leg["way"] == "streets":
				var room: Vector2 = course.room(k * course.step)
				wrong += int(room.x > 0.0 or room.y < 0.0 or room.y - room.x < 1.2)
			elif leg["way"] == "air":
				wrong += int(p.y < maxf(bed, _main.world_gen.sea_level) + 8.0)
		var tightest := 0.0
		for k in range(4, course.line.size() - 4):
			tightest = maxf(tightest, course.ahead((k - 3) * course.step).angle_to(course.ahead((k + 3) * course.step)))
		_t.check(tightest < 2.7, "%s never doubles back on itself (%d° in 30 m at most)" % [id, rad_to_deg(tightest)])
		var far := Places.flat(start.origin, course.at(0.0))
		print("        %s: %d m, %d laps, %d gates, start %d m from the line, laid in %d ms" % [id, course.length, course.laps, course.gates.size(), far, took])
		_t.check(wrong == 0 and steepest < 0.6, "%s keeps to where it can be done (%d points off, steepest %.2f)" % [id, wrong, steepest])
		# (In the air they are twice as fast.)
		_t.check(course.total() > 300.0 and course.total() < (6000.0 if course.legs[0]["way"] == "air" else 4200.0) and far < 160.0, "%s is a race and begins near its ring" % id)
	_t.check(ways.size() == 8, "there is one for a car, a motorbike, a bicycle, a boat, a plane, a helicopter, and for your own feet and arms (%s)" % ", ".join(ways.keys()))


## Over the country the whole width there is beside the line is there to be driven: nothing solid
## stands in it. (A ramp for stunts did, the rail and the poles of a road that is crossed, and the
## wall of a railway bridge: whoever passed somebody there drove into it at full speed.)
func _nothing_in_the_way() -> void:
	const EACH := 40.0
	var ball := SphereShape3D.new()
	ball.radius = 1.0
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = ball
	ask.collision_mask = 1 | 8
	_t.quickly()
	for race: Dictionary in _races.all():
		var course: RefCounted = _races.course_of(race["id"])
		var found := {}
		var put := -INF
		var looked := 0
		for k in course.line.size():
			var metres: float = k * course.step
			var leg: Dictionary = course.leg_at(metres)
			if leg["way"] != "country":
				continue
			if metres > put + EACH:
				put = metres
				_put(course.at(metres))
				_main.roadside.settle(course.at(metres))
				await _t.frames(6)
			var room: Vector2 = leg["room"]
			for aside in range(int(room.x), int(room.y) + 1):
				var spot: Vector3 = course.beside(metres, aside)
				# (From knee to shoulder: over whatever the ground does in a step.)
				ask.transform = Transform3D(Basis.IDENTITY, Vector3(spot.x, _main.world_gen.height(spot.x, spot.z) + 1.4, spot.z))
				looked += 1
				for hit: Dictionary in _main.get_world_3d().direct_space_state.intersect_shape(ask, 4):
					var what: Node = hit["collider"]
					if not what.has_method("knock") and not _main.terrain.is_ancestor_of(what):
						found[String(what.get_path()).trim_prefix("/root/Main/")] = "%d m, %d aside" % [metres, aside]
		if looked > 0:
			_t.check(found.is_empty(), "nothing solid stands in the way of %s, on either side of the line (%d places looked at) %s" % [race["id"], looked, found])
	_t.quickly(false)


## Those you race against come home on every course, and the bolder of them mostly first.
## (Gone through step by step, with nobody near: how they drive with you among them is the
## robot's to find out.)
func _everyone_gets_home() -> void:
	for race: Dictionary in _races.all():
		var id := String(race["id"])
		if not _races.begin(id):
			_t.check(false, "%s begins" % id)
			continue
		await _t.frames(2)
		var others: Array = _races.rivals.duplicate()
		_races.set_physics_process(false)
		_put(_races.course.at(0.0) + Vector3(-900.0, 0.0, 0.0))
		await _t.frames(3)
		var total: float = _races.course.total()
		var home := {}
		for one: Node3D in others:
			one.set_physics_process(false)
			one.going = true
		var clock := 0.0
		# (What flies does so by its wings the whole way, wherever you are, and those go by the
		# engine's own steps.)
		var flown: bool = _races.course.legs[0]["way"] == "air"
		var step := 1.0 / (60.0 if flown else 30.0)
		while home.size() < others.size() and clock < 600.0:
			clock += step
			for one: Node3D in others:
				one._physics_process(step)
				if (one.hand.home() if flown else one.along >= total - 2.0) and not home.has(one):
					home[one] = clock
		var times: Array = home.values()
		_t.check(home.size() == others.size(), "all %d of them finish %s (%s s)" % [others.size(), id, ", ".join(times.map(func(s: float) -> String: return "%d" % s))])
		_races.set_physics_process(true)
		_races._clear()
		await _t.frames(2)


func _put(at: Vector3) -> void:
	var player: CharacterBody3D = _main.player
	if player.vehicle:
		player.exit_vehicle()
	_main.terrain.build_near_now(at)
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(at.x, Places.ground(_main, at) + 0.2, at.z)
	_main.camera_rig.snap_to_target()


func _a_robot_races() -> void:
	# (Without the police, who are asked about further on: an arrest is not a lost race.)
	for race: Dictionary in _races.all():
		race["police"] = false
	# In a car that holds the road, by somebody who can drive and may try again: first.
	# (They drive a hatchback at the most that a good player gets out of it: at that same most the
	# coupe came home a second before the first of them or a second after, as the dice had it.)
	var place := await _best_of(3, 1, "bayport.port_run", "base.coupe", 1.12)
	_t.check(place == 1, "a race through the streets can be won (place %d)" % place)
	_t.check(_won("bayport.port_run") and float(_races.records["bayport.port_run"]["best"]) > 40.0, "and the time is kept")
	# Dawdling, last. (Once more where it did not get home at all: who is run into, or shot
	# at, on the way has not lost by being slow.)
	place = await _best_of(3, 5, "bayport.port_run", "base.hatchback", 0.6)
	_t.check(place > 3, "and lost by whoever dawdles (place %d)" % place)
	place = await _race("bayport.pier_regatta", "", 1.0)
	_t.check(place >= 1 and place <= 3, "a boat gets round the buoys (place %d)" % place)
	place = await _best_of(3, 3, "bayport.ashby_scramble", "base.motorbike", 1.0)
	_t.check(place >= 1 and place <= 3, "a motorbike gets round the village (place %d)" % place)
	place = await _best_of(2, 5, "bayport.redcliff_rally", "base.suv", 1.0)
	_t.check(place >= 1, "a car gets round the town, twice over the railway (place %d)" % place)
	place = await _race("bayport.promenade_dash", "", 1.0)
	_t.check(place >= 1, "the promenade can be run (place %d)" % place)
	place = await _race("bayport.heron_triathlon", "", 1.0)
	_t.check(place >= 1, "swim, ride and run: the triathlon can be done (place %d)" % place)
	await _dead_in_the_way()
	# Out of it halfway, and with someone who minds.
	Content.kinds("races")["bayport.port_run"]["police"] = true
	var minded: Array[String] = []
	var note := func(kind: String, _where: Vector3, _by: Node) -> void: minded.append(kind)
	GameState.crime.connect(note)
	_races.begin("bayport.port_run")
	await _until_off()
	await _t.frames(3)
	GameState.crime.disconnect(note)
	_t.check("street_race" in minded, "racing in the streets is an offence, for whoever sees it")
	_main.player.vehicle.health = 0.0
	_main.player.vehicle.wrecked = true
	await _t.frames(3)
	_t.check(_races.state == Races.OVER and _races.goal() == Vector3.INF, "wrecked, you are out of it")
	await _answer(1)
	_races._clear()
	var kept: Dictionary = _races.save()
	_races.restore({})
	_t.check(_races.records.is_empty(), "a new game has no records")
	_races.restore(JSON.parse_string(JSON.stringify(kept)))
	_t.check(_won("bayport.port_run") and _races.may_save(), "and what was won is won after a load")


## You stand in a street too narrow to get by in, with nothing in the tank: whoever comes up
## behind tries, and is past you in the end. (They went back and forth there for good, and as
## the race is only over once they are home, so did it.)
func _dead_in_the_way() -> void:
	var player: CharacterBody3D = _main.player
	_put(_races.start_of("bayport.port_run").origin)
	_main.wanted.clear()
	await _t.frames(3)
	var car: Node3D = _main.spawn_taken_vehicle("base.coupe", player.global_position + Vector3.UP * 0.2, 0.0)
	await _t.frames(2)
	player.enter_vehicle(car)
	_races.begin("bayport.port_run")
	await _until_off()
	var course: RefCounted = _races.course
	var there := 300.0
	for metres in range(300, 800, 5):
		var room: Vector2 = course.room(metres)
		var least: Vector2 = course.room(there)
		if room.y - room.x < least.y - least.x:
			there = metres
	_main.terrain.build_near_now(course.at(there))
	car.global_transform = course.place(there).translated(Vector3.UP * 0.1)
	car.speed = 0.0
	car.velocity = Vector3.ZERO
	car.fuel = 0.0
	_races.along = there
	_races.passed = Array(course.gates).filter(func(gate: float) -> bool: return gate < there).size()
	_main.camera_rig.snap_to_target()
	_t.quickly()
	var steps := 0
	var first := -1
	var past := func(one: Node3D) -> bool: return one.along > _races.along + 8.0
	while _races.state == Races.RACING and steps < 60 * 150 and not _races.rivals.all(past):
		await _t.frames(1)
		steps += 1
		if first < 0 and _races.rivals.any(func(one: Node3D) -> bool: return one.along > there - 15.0):
			first = steps
	_t.quickly(false)
	_t.check(_races.state == Races.RACING and _races.rivals.all(past),
			"with you dead in a narrow street the others get by in the end (%.1f m wide, %d m on; the last %.0f s after the first came; they are at %s)" % [course.room(there).y - course.room(there).x, there, (steps - first) / 60.0, _races.rivals.map(func(one: Node3D) -> int: return int(one.along))])
	_races.call_off()


## So many tries at a place that good, as a player has them. (0: not home at all.)
func _best_of(tries: int, good: int, id: String, vehicle: String, nerve: float) -> int:
	var best := 0
	for k in tries:
		var place := await _race(id, vehicle, nerve)
		if place > 0 and (best == 0 or place < best):
			best = place
		if best > 0 and best <= good:
			break
	return best


func _won(id: String) -> bool:
	return int(_races.records.get(id, {}).get("place", 0)) == 1


func _until_off() -> void:
	for k in 600:
		if _races.state == Races.RACING:
			return
		await _t.frames(1)


## The card at the end, answered.
func _answer(k: int) -> void:
	var card: Control = _main.systems["missions"].card
	for wait in 900:
		if _races.state == Races.IDLE:
			break
		await _t.frames(1)
	if card.asking():
		card.pick(k)
	await _t.frames(2)


## One race by the robot, in this or in what is lent. Returns its place, 0 for none.
func _race(id: String, vehicle: String, nerve: float) -> int:
	var player: CharacterBody3D = _main.player
	var start: Transform3D = _races.start_of(id)
	_put(start.origin)
	_main.wanted.clear()
	GameState.heal(100.0)
	GameState.restore_energy(100.0)
	await _t.frames(3)
	if vehicle != "":
		var car: Node3D = _main.spawn_taken_vehicle(vehicle, start.origin + Vector3.UP * 0.2, start.basis.get_euler().y)
		await _t.frames(2)
		player.enter_vehicle(car)
	if not _races.begin(id):
		return 0
	var came := [-1]
	var over := func(_id: String, place: int) -> void: came[0] = place
	_races.ended.connect(over)
	_t.quickly()
	var course: RefCounted = _races.course
	var paces := {}
	var steps := 0
	var apart := 0.0
	var tale: Array[String] = []  # what befell the robot
	var hurt := func(amount: float) -> void:
		if amount < 0.0:
			tale.append("%d hurt at %d m going %d" % [-amount, _races.along, player.vehicle.speed if player.vehicle else 0.0])
	var gone := func(how: String) -> void:
		var near: Array = Nearby.around(&"vehicle", _was, 12.0) + Nearby.around(&"on_wheels", _was, 12.0)
		tale.append("%s, by %s" % [how, near.map(func(one: Node3D) -> String: return "%s %s going %d" % [one.def.get("id", ""), one.global_position - _was, one.speed])])
	GameState.health_changed.connect(hurt)
	GameState.taken_out.connect(gone)
	_mine = player.vehicle
	_furthest = 0.0
	_held = 0
	_keeps = 0.0
	_backs = 0
	_stands = 0
	var sound: float = player.vehicle.health if player.vehicle else 0.0
	var trace: Array[String] = []
	var minded: bool = Content.kinds("races")[id].get("police", false)
	while came[0] < 0 and steps < 60 * 420:
		steps += 1
		# (A race without the police is one: driving like this past an officer brings them all the
		# same, with a road block and shots at the tank, and it stood with no fuel until the end.)
		if steps % 30 == 0 and not minded:
			_main.wanted.clear()
		_drive(course, paces, nerve)
		var you: CharacterBody3D = player.vehicle if player.vehicle else player
		if player.vehicle and player.vehicle.health < sound - 0.5:
			tale.append("%d dents at %d m going %d, %s" % [sound - player.vehicle.health, _races.along, player.vehicle.speed, _what_holds(you)])
		_was = you.global_position
		sound = player.vehicle.health if player.vehicle else sound
		if _held == 180:
			tale.append("held at %d m by %s: %s" % [_races.along, _what_holds(you), "; ".join(trace.slice(-8))])
		if steps % 30 == 0:
			trace.append("%d m %s %.1f m/s, %.1f aside%s" % [_races.along, (you.global_position * 10.0).round() / 10.0, you.velocity.length(), course.off(you.global_position, _races.along), "" if player.vehicle else ", " + player.body().pose + (" busy" if player.busy else "")])
		for one: Node3D in _races.rivals:
			if one is CharacterBody3D and not one.hand.unseen():
				apart = maxf(apart, absf(course.off(one.global_position, one.along)))
		await _t.frames(1)
	_t.quickly(false)
	_let_go()
	_races.ended.disconnect(over)
	GameState.health_changed.disconnect(hurt)
	GameState.taken_out.disconnect(gone)
	var behind: Array = _races.rivals.map(func(one: Node3D) -> String: return "%d" % (one.time if one.time > 0.0 else one.along - course.total()))
	print("        %s: %.1f s, place %d; the others %s; furthest off the line near you %.1f m; energy %d, wanted %d; %s; %s" % [id, _races.time, came[0], " ".join(behind), apart, GameState.energy, _main.wanted.stars, "" if came[0] > 0 else "%s at %d of %d, gate %d" % [_races._went_wrong, _races.along, course.total(), _races.passed], "\n          ".join(tale)])
	if came[0] < 1:
		print("          " + "\n          ".join(trace.slice(0, 16) + trace.slice(maxi(16, trace.size() - 16))))
	await _answer(1)
	# (What it came in is not left standing at the finish for the next one.)
	if vehicle != "" and is_instance_valid(_mine):
		if player.vehicle == _mine:
			player.exit_vehicle()
		_mine.queue_free()
	return maxi(came[0], 0)


## What a body that gets nowhere is up against.
func _what_holds(body: CharacterBody3D) -> String:
	var out: Array[String] = []
	for k in body.get_slide_collision_count():
		var hit := body.get_slide_collision(k)
		if hit.get_normal().y < 0.98 and hit.get_collider():
			out.append("%s at %s, facing %s" % [hit.get_collider().get_path(), hit.get_position().snappedf(0.1), hit.get_normal().snappedf(0.1)])
	for group: StringName in [&"vehicle", &"on_wheels"]:
		for one: Node3D in Nearby.around(group, body.global_position, 6.0):
			var off := one.global_position - body.global_position
			if one != body and off.length() < 6.0:
				out.append("%s%s %s away" % [one.def.get("id", ""), " (one of them)" if one in _races.rivals else "", off.snappedf(0.1)])
	return ", ".join(out) if not out.is_empty() else "nothing solid"


## The robot's hands: what a player would press now.
func _drive(course: RefCounted, paces: Dictionary, nerve: float) -> void:
	var player: CharacterBody3D = _main.player
	var car: Node3D = player.vehicle
	var by := String(_races._leg()["by"])
	if _races.state != Races.RACING:
		_let_go()
		return
	_held += 1
	if _races.along > _furthest + 0.5:
		_held = 0
		_furthest = _races.along
	if car and by in ["foot", "swim"]:
		player.exit_vehicle()
		return
	if car == null and not by in ["foot", "swim"]:
		# (Off it, or not on it yet: on, as soon as you are on your feet.)
		for one: Variant in _races._lent + [_mine]:
			if is_instance_valid(one) and one.driver == null and Races.kind_of(one) == by and Places.flat(one.global_position, player.global_position) < 14.0 and not player.busy and not player.thrown and one.velocity.length() < 2.0:
				if "fallen" in one:
					one.fallen = false
				player.enter_vehicle(one)
				return
	if car:
		if not paces.has(by):
			paces[by] = Hand.paces_of(car, course, nerve, minf(nerve, 28.0 / car.fittings.top_speed) if by == "car" else nerve * 1.15 if by == "motorbike" else nerve)
		var past := _way_past(car, course)
		var wish := minf(past.y, course.pace_at(paces[by], _races.along + absf(car.speed) * 0.12))
		# (Still wide of the way after passing somebody, and it gets narrow: slower.)
		var room: Vector2 = Hand.room_for(course, _races.along, car.speed)
		var off: float = course.off(car.global_position, _races.along)
		if off < room.x - 0.4 or off > room.y + 0.4:
			wish *= 0.7
		# (Right off it: the shortest way back, not through whatever stands at the corner.)
		var lost: bool = course.leg_at(_races.along)["way"] == "streets" and absf(off) > 7.0
		var hands: Vector3 = Hand.hands(car, course, _races.along - (8.0 if lost else 0.0), 0.0 if lost else past.x, minf(wish, 7.0) if lost else wish)
		# (Up against something: back, the wheel the other way, and on.)
		_stands = _stands + 1 if absf(car.speed) < 1.0 and _backs <= 0 else 0
		_backs = 80 if _stands > 50 else _backs - 1
		if _backs > 0:
			hands = Vector3(-1.0 if _backs > 12 else 1.0, -hands.y, 0.0)
		_press("move_forward", hands.x)
		_press("move_back", -hands.x)
		_press("move_left", hands.y)
		_press("move_right", -hands.y)
		return
	var to: Vector3 = course.at(_races.along + 6.0) - player.global_position
	# (Up against something: round it, on one side or on the other.)
	_main.camera_rig.yaw = atan2(-to.x, -to.z) + (0.0 if _held < 40 else 1.2 if _held % 160 < 80 else -1.2)
	# (Braking when it got off, or came off: that key is still down, and holds you to the spot.)
	for key: String in ["move_back", "move_left", "move_right"]:
		_press(key, 0.0)
	_press("move_forward", 1.0)
	_press("jump", 1.0 if not player.swimming and _held % 90 > 60 else 0.0)
	_press("run", 1.0 if by == "foot" and GameState.energy > 4.0 or by == "swim" and GameState.energy > 40.0 else 0.0)


## Where across the road to be, and how fast at most, as anyone sees it who looks ahead:
## the place nearest to the line where nobody is met within a few seconds, oncoming or not;
## and behind whoever is in front where there is none.
func _way_past(car: Node3D, course: RefCounted) -> Vector2:
	var way: Vector3 = course.ahead(_races.along)
	var room: Vector2 = Hand.room_for(course, _races.along, car.speed) * 0.85  # (none too close to a kerb)
	var pace := absf(car.speed)
	# (Nobody begins to pass with a bend three seconds off.)
	var then: Vector2 = course.room(_races.along + pace * 3.0) * 0.85
	room = Vector2(maxf(room.x, then.x), minf(room.y, then.y))
	var reach := 14.0 + pace * 5.0
	var streets: bool = course.leg_at(_races.along)["way"] == "streets"
	var others: Array[Vector4] = []  # so far on, so far to the side, so fast the same way, so much room they need
	for group: StringName in [&"vehicle", &"on_wheels"]:
		for other: Node3D in Nearby.around(group, car.global_position, reach):
			var far := way.dot(other.global_position - car.global_position)
			if other != car and far > -3.0:
				others.append(Vector4(far, course.off(other.global_position, _races.along + far), way.dot(other.moving()), 2.5))
	# (Nor over whoever crosses the street: that brings the police, with a road block and shots
	# at the tank, and a race lost to them says nothing about the race.)
	if streets:
		for person: Node3D in Nearby.around(&"npc", car.global_position, reach):
			var far := way.dot(person.global_position - car.global_position)
			if far > -1.0 and person.global_position.y < 0.1 and person.visible:
				others.append(Vector4(far, course.off(person.global_position, _races.along + far), 0.0, 1.9))
	var best := Vector2(0.0, INF)
	var longest := -1.0
	# (Where they are, first: nobody weaves for the sake of it.)
	for aside: float in [_keeps, 0.0, room.y, room.x * 0.5, room.x]:
		aside = clampf(aside, room.x, room.y)
		var free := 9.0
		var behind := INF
		for other in others:
			if absf(other.y - aside) < other.w:
				var meets := maxf(other.x - 6.0, 0.0) / maxf(pace - other.z, 0.5)
				if meets < free:
					free = meets
					behind = maxf(other.z, 0.0) + maxf(other.x - 9.0, 0.0) * 0.6
		if free > (5.0 if streets and absf(aside) > 2.5 else 2.2):
			_keeps = move_toward(aside, 0.0, 0.03) if free > 6.0 else aside
			return Vector2(aside, INF)
		if free > longest:
			longest = free
			best = Vector2(aside, behind)
	_keeps = best.x
	return best


func _press(action: String, strength: float) -> void:
	if strength > 0.02:
		Input.action_press(action, minf(strength, 1.0))
	else:
		Input.action_release(action)
