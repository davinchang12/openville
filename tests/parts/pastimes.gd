extends RefCounted
## The rest of what there is to win and to find (the races are in games.gd), in the whole of
## Bayport: a robot shoots a round at the range and plays every pastime by the controls a
## player has, well and badly; picks up, photographs and jumps what there is; and the list
## of it all adds up to a hundred and pays.

const Places := preload("res://core/places.gd")
const Strangers := preload("res://core/strangers.gd")
const Darts := preload("res://core/pastime_darts.gd")
const Hoops := preload("res://core/pastime_hoops.gd")
const Fishing := preload("res://core/pastime_fishing.gd")

const RACES := "bayport.glasswater_loop"

var _t: Node
var _main: Node
var _rig: Node3D


func run(t: Node) -> void:
	_t = t
	_t.small_bayport(false)
	_main = await t.world()
	_main.weather.at_once("clear")
	_main.day_night.time_of_day = 12.0
	_rig = _main.camera_rig
	GameState.money = 100000
	await _the_range()
	await _pastimes()
	await _finds()
	await _jumps()
	await _all_of_it()


func _press(action: String, down: bool) -> void:
	if down:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _put(at: Vector3) -> void:
	var player: CharacterBody3D = _main.player
	if player.vehicle:
		player.exit_vehicle()
	_main.terrain.build_near_now(at)
	player.velocity = Vector3.ZERO
	player.global_position = at + Vector3.UP * 0.1
	_rig.snap_to_target()


func _no_card() -> void:
	var card: Control = _main.systems["missions"].card
	if card.asking():
		card.pick(card._buttons.size() - 1)
	await _t.frames(2)


# --- The range ------------------------------------------------------------------------------

func _the_range() -> void:
	var range_: Node3D = _main.systems["shooting_range"]
	_t.check(range_._yard != null and range_.all().size() == 5, "there is a shooting range, with a lane for each kind of gun")
	if range_._yard == null:
		return
	var gunplay: Node = _main.player.gunplay
	gunplay.carried.clear()
	gunplay.take("base.bat")
	gunplay.take("base.pistol", 7)
	_put(range_.stand_of("bayport.range_rifle").origin)
	await _t.frames(10)
	var store: Node = _main.systems["gun_store"]
	var before: int = store.price("base.pistol")
	var medals := {}
	var idle: Array = await _round(range_, "bayport.range_sniper", false)
	_t.check(idle[0] == 0 and idle[1] == "" and range_.medal_of("bayport.range_sniper") == "", "who hits nothing gets nothing")
	for course: Dictionary in range_.all():
		var id := String(course["id"])
		var skill: float = _main.systems["skills"].practice[&"shooting"]
		var came: Array = await _round(range_, id, true)
		medals[id] = came[1]
		_t.check(came[1] == "gold" and _main.systems["skills"].practice[&"shooting"] > skill, "a steady hand has gold in the %s, and gets better by it (%d points)" % [id, came[0]])
	_t.check(store.price("base.pistol") < before, "after which the rounds cost less ($%d, not $%d)" % [store.price("base.pistol"), before])
	_t.check(gunplay.carried.size() == 2 and gunplay.has("base.bat") and gunplay.carried[1].loaded == 7, "and what you came with is on you again, as it was")
	_t.check(_main.wanted.stars == 0, "nobody calls the police for it")
	var kept: Dictionary = JSON.parse_string(JSON.stringify(range_.save()))
	range_.restore({})
	var gone: bool = range_.medal_of("bayport.range_pistol") == ""
	range_.restore(kept)
	_t.check(gone and range_.medal_of("bayport.range_pistol") == medals["bayport.range_pistol"], "the medals are in the save")
	gunplay.carried.clear()


## One round: [points, medal].
func _round(range_: Node3D, id: String, well: bool) -> Array:
	var came: Array = []
	var over := func(_id: String, points: int, medal: String) -> void: came.append_array([points, medal])
	range_.ended.connect(over)
	var gunplay: Node = _main.player.gunplay
	range_.begin(id)
	gunplay.device = &"mouse"
	_t.quickly()
	var steps := 0
	var held := 0
	var was := {}  # where each plate was a step ago: a good shot leads what moves
	var missed: Array[String] = []
	var shots: Array[String] = []  # by how much of a plate each went past the nearest
	var fired := func(_by: Node3D, muzzle: Vector3, hits: Array[Dictionary]) -> void:
		var off := INF
		for one: Dictionary in range_._shown:
			var to: Vector3 = range_.middle(one) - muzzle
			for hit in hits:
				off = minf(off, ((hit["at"] as Vector3) - muzzle).cross(to.normalized()).length() * to.length() / ((hit["at"] as Vector3) - muzzle).length() / 0.3)
		shots.append("%.1f" % off)
	_main.get_node("Shots").fired.connect(fired)
	while came.is_empty() and steps < 60 * 150:
		steps += 1
		gunplay.hold_aim(well)
		if well and gunplay.raised:
			var sight: Array[Vector3] = gunplay._sight()
			var least := INF
			var to := Vector3.ZERO
			var far := 1.0
			var goes := Vector2.ZERO  # (as fast as it moves, the aim moves with it)
			for one: Dictionary in range_._shown:
				var here: Vector3 = range_.middle(one)
				var way := here - sight[0]
				var before: Vector3 = was.get(one["at"], here) - sight[0]
				was[one["at"]] = here
				if not one["down"] and float(one["until"]) - range_.time < 0.03:
					missed.append("%s at %d m" % [one["kind"], one["far"]])
				if not one["down"] and float(one["until"]) < least:
					least = one["until"]
					to = way.normalized()
					far = way.length()
					goes = Vector2(angle_difference(atan2(-before.x, -before.z), atan2(-way.x, -way.z)), asin(to.y) - asin(before.normalized().y))
			if to != Vector3.ZERO:
				var aside := angle_difference(atan2(-sight[1].x, -sight[1].z), atan2(-to.x, -to.z))
				var up := asin(to.y) - asin(sight[1].y)
				_rig.turn(-Vector2(aside, up) * 0.35 - goes)
				held = held + 1 if sight[1].angle_to(to) < 0.07 / far and gunplay.steady > 0.98 and gunplay.weapon().bloom < 0.4 else 0
				gunplay.pull(held > 1 and gunplay.weapon()._cool <= 0.0)
			else:
				gunplay.pull(false)
			if gunplay.weapon() and gunplay.weapon().loaded == 0:
				gunplay.reload()
		await _t.frames(1)
	_t.quickly(false)
	gunplay.pull(false)
	gunplay.hold_aim(false)
	range_.ended.disconnect(over)
	_main.get_node("Shots").fired.disconnect(fired)
	print("        %s: %s, %d of %d hit; missed: %s; the shots: %s" % [id, came, range_._hit, range_._coming.size(), ", ".join(missed), " ".join(shots)])
	await _no_card()
	return came if came.size() == 2 else [0, "-"]


# --- Pastimes -------------------------------------------------------------------------------

func _pastimes() -> void:
	var games: Node3D = _main.systems["pastimes"]
	var rules := {}
	for one: Dictionary in games.all():
		rules[one["rules"]] = true
		_t.check(games.table(one["id"]) != null, "%s has its place" % one["id"])
	_t.check(rules.size() >= 5, "there are five pastimes and more (%s)" % ", ".join(rules.keys()))
	for one: Array in [["bayport.marina_darts", _darts], ["bayport.heron_hoops", _hoops], ["bayport.boardwalk_arms", _arms], ["bayport.pier_fishing", _fish], ["bayport.quay_fishing", _fish], ["bayport.links_golf", _golf]]:
		if games.table(one[0]) == null:
			continue
		var money := GameState.money
		var won: int = await _play(games, one[0], one[1], true)
		_t.check(won == 1 and GameState.money >= money + 100, "%s can be won, and pays ($%d)" % [one[0], GameState.money - money])
		money = GameState.money
		var lost: int = await _play(games, one[0], one[1], false)
		_t.check(lost == -1 and GameState.money == money - 100, "and lost, with the stake")
	_t.check(games.caught.size() > 0, "what was landed is in the book (%s)" % ", ".join(games.caught.keys()))
	var kept: Dictionary = JSON.parse_string(JSON.stringify(games.save()))
	games.restore({})
	var gone: bool = games.records.is_empty() and games.caught.is_empty()
	games.restore(kept)
	_t.check(gone and int(games.records["bayport.marina_darts"]["won"]) == 1 and int(games.records["bayport.marina_darts"]["played"]) == 2 and not games.caught.is_empty() and games.may_save(), "who won how often is in the save, and so are the fish")


## One game, played `well` against somebody who has a bad day, or badly against one who has
## a good one: what a rule allows is asked here, not who is lucky.
func _play(games: Node3D, id: String, how: Callable, well: bool) -> int:
	var table: Node3D = games.table(id)
	var true_skill: float = table.def["rival"]["skill"]
	table.def["rival"]["skill"] = 0.35 if well else 1.0
	_put(table.global_position)
	await _t.frames(5)
	var came: Array = []
	var over := func(_id: String, result: int) -> void: came.append(result)
	games.ended.connect(over)
	if not games.begin(id, 100):
		_t.check(false, "%s begins" % id)
		games.ended.disconnect(over)
		return 0
	_t.quickly()
	var steps := 0
	while came.is_empty() and steps < 60 * 420:
		steps += 1
		if games.game != null and games._after < 0.0:
			how.call(table, well)
		await _t.frames(1)
	_t.quickly(false)
	_press("attack", false)
	games.ended.disconnect(over)
	table.def["rival"]["skill"] = true_skill
	print("        %s, %s: %s after %d s; %s" % [id, "well" if well else "badly", came, steps / 60 * 3, table.board.lines])
	await _no_card()
	if games.game != null:
		games._stop()
	return came[0] if not came.is_empty() else 0


## Look so far to the right and up (radians), as a mouse would.
func _look(by: Vector2) -> void:
	_rig.turn(Vector2(by.x, -by.y))


func _darts(game: Node3D, well: bool) -> void:
	if not game.yours or game._flying >= 0.0 or game._pause > 0.0:
		_press("attack", false)
		return
	var goal := Darts.goes_for(game.left[0]) if well else Vector2(0.0, -0.4)
	_look((goal - game.aim) * 0.6)
	var near: bool = game.point().distance_to(goal) < 0.009
	_press("attack", not (game._held > (0.9 if well else 0.1) and (near or not well or game._held > 2.3)))


func _hoops(game: Node3D, well: bool) -> void:
	if not game.yours or game._flying:
		_press("attack", false)
		return
	_press("attack", game._power < (Hoops.CLEAN - 0.025 if well else 0.15))


func _arms(game: Node3D, well: bool) -> void:
	_press("attack", well and absf(game._needle() - 0.5) < game._good() * 0.5)


func _fish(game: Node3D, well: bool) -> void:
	match game.state:
		Fishing.READY:
			_press("attack", game._filling < 0.9)
		Fishing.BITE:
			_press("attack", well)
		Fishing.FIGHT:
			_press("attack", game.tight < (0.3 if game._run > 0.0 else 0.7))
		_:
			_press("attack", false)


func _golf(game: Node3D, well: bool) -> void:
	if not game.yours or game._moving or game._swing >= 0.0:
		_press("attack", false)
		return
	_press("attack", game._filling < (game._ideal - 0.013 if well else 0.12))


# --- Things to find -------------------------------------------------------------------------

func _finds() -> void:
	var finds: Node3D = _main.systems["finds"]
	var sets: Array = finds.all()
	var began := Time.get_ticks_msec()
	var spots: Array = finds.places()
	print("        %d things placed in %d ms" % [spots.size(), Time.get_ticks_msec() - began])
	var meant := 0
	for one: Dictionary in sets:
		meant += one["places"].size()
	_t.check(sets.size() >= 3 and spots.size() == meant, "all %d things to find have a place (%d)" % [meant, spots.size()])
	var wrong: Array[String] = []
	for k in spots.size():
		var at: Vector3 = spots[k]["at"].origin
		if at.y < _main.world_gen.sea_level + 0.1 or absf(at.y - Places.ground(_main, at)) > 1.6:
			wrong.append("%s %d" % [spots[k]["set"], spots[k]["nth"]])
		for other in k:
			if Places.flat(at, spots[other]["at"].origin) < 3.0:
				wrong.append("%s %d by another" % [spots[k]["set"], spots[k]["nth"]])
	_t.check(wrong.is_empty(), "dry, on the ground, and none on another (%s)" % ", ".join(wrong))
	var money := GameState.money
	var part := _first(spots, "bayport.radio_parts")
	var at_it: Transform3D = spots[part]["at"]
	_put(at_it * Vector3(0, 0, -1.2))
	await _t.frames(40)
	_t.check(finds._near.has(part) and finds._chime.playing, "near a lost part there is a chime")
	_main.player.update_focus()
	_t.check(_main.player.focus == finds._near.get(part), "and it is within reach")
	if finds._near.has(part):
		finds._near[part].interact(_main.player)
	_t.check(finds.count("bayport.radio_parts") == 1 and GameState.money > money, "picked up, it is yours")
	await _t.frames(3)
	var tag := _first(spots, "bayport.painted_boxes")
	var wall: Transform3D = spots[tag]["at"]
	_put(wall * Vector3(0, 0, -5.0))
	await _t.frames(40)
	_main.phone.camera.open()
	_rig.yaw = wall.basis.get_euler().y
	await _t.frames(8)
	_main.phone.camera.take()
	_t.check(not finds.has("bayport.painted_boxes", spots[tag]["nth"]), "a picture of the other side of the street is none of the box")
	_rig.yaw = wall.basis.get_euler().y + PI
	_rig.pitch = -0.1
	await _t.frames(8)
	_main.phone.camera.take()
	_t.check(finds.has("bayport.painted_boxes", spots[tag]["nth"]), "one of the box is")
	_main.phone.camera.close()
	# The last of a set.
	var bottle := _first(spots, "bayport.bottles")
	finds.have["bayport.bottles"] = range(12).filter(func(k: int) -> bool: return k != spots[bottle]["nth"])
	money = GameState.money
	_put(spots[bottle]["at"] * Vector3(0, 0, 1.2))
	await _t.frames(40)
	if finds._near.has(bottle):
		finds._near[bottle].interact(_main.player)
	_t.check(finds.count("bayport.bottles") == 12 and GameState.money >= money + 9000, "and the last of a set is worth something ($%d)" % (GameState.money - money))
	var kept: Dictionary = JSON.parse_string(JSON.stringify(finds.save()))
	finds.restore({})
	var gone: bool = finds.count("bayport.bottles") == 0
	finds.restore(kept)
	_t.check(gone and finds.count("bayport.bottles") == 12 and finds.has("bayport.painted_boxes", spots[tag]["nth"]), "what was found is found after a load")


func _first(spots: Array, id: String) -> int:
	for k in spots.size():
		if spots[k]["set"] == id and (id == "bayport.bottles" or _main.world_gen.in_city(spots[k]["at"].origin.x, spots[k]["at"].origin.z)):
			return k
	return 0


# --- Jumps ----------------------------------------------------------------------------------

func _jumps() -> void:
	var jumps: Node3D = _main.systems["stunt_jumps"]
	var came := {}
	var note := func(id: String, metres: float, good: bool) -> void: came[id] = [metres, good]
	jumps.flown.connect(note)
	var stops := _stops_on_the_way(jumps)
	_t.check(stops[0].is_empty() and stops[1] > 0, "nobody stops to talk on the run-up of a ramp, or where you come down (%d places by the shore's; on the way: %s)" % [stops[1], stops[0]])
	var good := 0
	for one: Dictionary in jumps.all():
		var id := String(one["id"])
		var ramp: Node3D = jumps.ramp(id)
		if ramp == null:
			_t.check(false, "%s has its place" % id)
			continue
		var at := ramp.global_transform
		var rise: Array[String] = []
		for metres: float in [-40.0, -20.0, -6.0, 6.0, 16.0, 28.0, 40.0]:
			var there := at * Vector3(0, 0, -metres)
			rise.append("%d:%.1f" % [metres, Places.ground(_main, there) - at.origin.y])
		await _off_it(at, 30.0)
		var how: Array = came.get(id, [0.0, false])
		good += int(how[1])
		print("        %s: %.1f m of %.0f, %s; the ground %s" % [id, how[0], one["needs"], "good" if how[1] else "not", " ".join(rise)] + ("" if how[1] else "; " + _last))
	_t.check(jumps.all().size() >= 10 and good == jumps.all().size(), "every ramp can be jumped as it asks, in a fast car (%d of %d)" % [good, jumps.all().size()])
	var first := String(jumps.all()[0]["id"])
	came.clear()
	var best := float(jumps.done.get(first, 0.0))
	await _off_it(jumps.ramp(first).global_transform, 17.0)
	_t.check(came.has(first) and not came[first][1] and float(jumps.done.get(first, 0.0)) == best, "too slowly, it does not count (%s)" % [came.get(first)])
	jumps.flown.disconnect(note)
	await _off_the_line(jumps.ramp(first).global_transform)
	_t.check(jumps.all_paid, "all of them jumped, there is a machine in it")
	var kept: Dictionary = JSON.parse_string(JSON.stringify(jumps.save()))
	jumps.restore({})
	var gone: bool = jumps.done.is_empty()
	jumps.restore(kept)
	_t.check(gone and jumps.done.size() == good and jumps.all_paid, "and they are in the save")


## You come up at a ramp, and people are crossing before it: off the line in time, and they look.
func _off_the_line(at: Transform3D) -> void:
	var from := at * Vector3(0, 0, 42.0)
	_put(Vector3(from.x, Places.ground(_main, from), from.z))
	_main.terrain.build_near_now(at.origin)
	_keep_free(at)
	await _t.frames(3)
	var dice := RandomNumberGenerator.new()
	dice.seed = 3
	var people: Array[Node3D] = []
	for k in 3:
		var there := at * Vector3(1.6 * (k - 1), 0, 4.0 + 3.0 * k)
		there.y = Places.ground(_main, there)
		var one := Strangers.make(_main, _main.npc_root, dice, there)
		one.position = there
		one.do({"seconds": 600.0})
		people.append(one)
	var car: Node3D = _main.spawn_taken_vehicle("base.supercar", _main.player.global_position + Vector3.UP * 0.2, at.basis.get_euler().y)
	await _t.frames(3)
	_main.player.enter_vehicle(car)
	await _t.frames(6)
	car.speed = 13.0
	var on_it: Array[String] = []
	var looked := 0
	for k in 60 * 6:
		car.speed = maxf(car.speed, 13.0)
		await _t.frames(1)
		var gap := (at.affine_inverse() * car.global_position).z
		if gap < 13.0:
			for one in people:
				var there: Vector3 = at.affine_inverse() * one.global_position
				if absf(there.x) < 1.6 or not one.state in ["busy", "walk", "flee"]:
					on_it.append("%s %.1f aside" % [one.state, there.x])
				looked += int(one.job.get("face") is Node3D and one.job["face"] == car)
			break
	_t.check(on_it.is_empty() and looked == 3, "whoever is on the run-up of a ramp is off it as you come, and looks (%d of 3; %s)" % [looked, on_it])
	for one in people:
		one.queue_free()
	_main.player.exit_vehicle()
	car.queue_free()
	await _t.frames(3)


var _last := ""  # where the car of `_off_it` last had its wheels down, and what happened to it


## Nobody on it for as long as the run takes: a free ramp is what is asked for. (Whoever is
## run over costs the car as much as they do anywhere, and three of them wreck it.)
func _keep_free(at: Transform3D) -> void:
	for other: Node3D in Nearby.around(&"on_wheels", at.origin, 60.0):
		if other.get("traffic") != null:
			other.traffic.retire(other)
	for one: Node3D in Nearby.around(&"npc", at.origin, 60.0):
		if absf((at.affine_inverse() * one.global_position).x) < 6.0 and not one.is_queued_for_deletion():
			one.queue_free()


## How many places to stop and talk, sit or wait round the blocks by the shore's ramps are on
## the way of one, and how many there are in all.
func _stops_on_the_way(jumps: Node3D) -> Array:
	var scenarios: Node = _main.systems["scenarios"]
	var someone: Node3D
	for one: Node3D in _t.get_tree().get_nodes_in_group("npc"):
		if one.get("role") == &"pedestrian" and one._own_round.is_empty() and not one.is_queued_for_deletion():
			someone = one
			break
	if someone == null:
		return [["nobody about to ask"], 0]
	var on: Array[String] = []
	var count := 0
	var was: Vector2i = someone.block
	for one: Dictionary in jumps.all():
		if not one["at"].has("shore"):
			continue
		var ramp: Transform3D = jumps.ramp(String(one["id"])).global_transform
		someone.block = someone.CityPlan.of(someone._cfg).nearest_block(Vector2(ramp.origin.x, ramp.origin.z))
		for spot: Dictionary in scenarios._look_round(someone):
			var to: Vector3 = ramp.affine_inverse() * (spot["at"] as Vector3)
			count += 1
			if absf(to.x) < 3.0 and absf(to.z) < 40.0:
				on.append("%s: a %s %.0f m on, %.1f aside" % [one["id"], spot["place"], -to.z, to.x])
	someone.block = was
	return [on, count]


## Who and what is within 4 m of the line over a ramp.
func _by_the_line(at: Transform3D, but: Node3D) -> Array[String]:
	var out: Array[String] = []
	for group: StringName in [&"on_wheels", &"vehicle", &"npc", &"animal"]:
		for one: Node3D in Nearby.around(group, at * Vector3(0, 0, -10.0), 45.0):
			var there: Vector3 = at.affine_inverse() * one.global_position
			if one != but and absf(there.x) < 4.0:
				out.append("%s %.0f m on, %.1f aside, %.1f up" % [one.get("vehicle_id") if one.get("vehicle_id") else "%s, %s," % [one.get("role"), one.get("state")], -there.z, there.x, there.y])
	return out


## A run at a ramp, from 30 m before it and already going so fast (m/s).
func _off_it(at: Transform3D, speed: float) -> void:
	var from := at * Vector3(0, 0, 30.0)
	_put(Vector3(from.x, Places.ground(_main, from), from.z))
	_main.terrain.build_near_now(at.origin)
	_keep_free(at)
	await _t.frames(3)
	var car: Node3D = _main.spawn_taken_vehicle("base.supercar", _main.player.global_position + Vector3.UP * 0.2, at.basis.get_euler().y)
	await _t.frames(3)
	_main.player.enter_vehicle(car)
	await _t.frames(6)
	car.speed = speed
	var jumps: Node3D = _main.systems["stunt_jumps"]
	var ended := [false]
	var over := func(_id: String, _metres: float, _good: bool) -> void: ended[0] = true
	jumps.flown.connect(over)
	_last = "never got there"
	var touched: Array[String] = []
	var way: Array[String] = []
	var by_it := _by_the_line(at, car)
	var hurt: Array[String] = []
	var health: float = car.health
	for k in 60 * 9:
		if k % 6 == 0:
			_keep_free(at)
		var here: Vector3 = at.affine_inverse() * car.global_position
		for i in car.get_slide_collision_count():
			var hit: KinematicCollision3D = car.get_slide_collision(i)
			if hit.get_normal().y < 0.6 and touched.size() < 6 and hit.get_collider() is Node:
				var what: Node = hit.get_collider()
				touched.append("%s %s at %.0f m on" % [what.get_parent().name, what.get("vehicle_id") if what.get("vehicle_id") else what.name, -(at.affine_inverse() * hit.get_position()).z])
		if here.z < 2.0 and here.z > -40.0 and (k % 4 == 0 or here.z < -6.0 and here.z > -14.0):
			way.append("%.0f:%.1f%s" % [-here.z, here.y, "" if car.on_ground else "^"])
		if car.health < health and hurt.size() < 8:
			hurt.append("%.0f at %.0f m on" % [health - car.health, -here.z])
		health = car.health
		if ended[0] == false and car.on_ground:
			_last = "last on the ground %.0f m on, %.1f aside, %.1f up, at %.0f m/s" % [-here.z, here.x, here.y, car.speed]
		if here.z > -14.0:
			if speed > 20.0:
				car.speed = maxf(car.speed, speed)
			_press("move_left", here.x > 0.25)
			_press("move_right", here.x < -0.25)
		else:
			_press("move_left", false)
			_press("move_right", false)
		_press("move_forward", here.z > -14.0 and car.speed < speed)
		if ended[0]:
			break
		await _t.frames(1)
	for key: String in ["move_left", "move_right", "move_forward"]:
		_press(key, false)
	jumps.flown.disconnect(over)
	_last += "; touched %s; by the line %s, then %s; its way %s; at the end %.0f health, impact %.0f, wrecked %s, fallen %s, sunk %s, you %s, jump on %s" % [touched, by_it, _by_the_line(at, car), " ".join(way), car.health, car.last_impact, car.wrecked, car.fallen, car.sunk, "in it" if _main.player.vehicle == car else "out of it", jumps._up.get("id", "none")] + "; %d stars; hurt by %s" % [_main.wanted.stars, hurt]
	_main.player.exit_vehicle()
	car.queue_free()
	GameState.heal(100.0)
	await _t.frames(3)


# --- All of it ------------------------------------------------------------------------------

func _all_of_it() -> void:
	var sum: Node = _main.systems["completion"]
	var names: Array = sum.lines().map(func(line: Dictionary) -> String: return sum.title(line))
	print("        %d%%: %s" % [sum.percent(), ", ".join(sum.lines().map(func(line: Dictionary) -> String: return "%s %s" % [sum.title(line), sum.amount(line)]))])
	_t.check(names.size() >= 12 and sum.percent() > 0 and sum.percent() < 60, "there is a list of everything, and how much of it is done (%d lines, %d%%)" % [names.size(), sum.percent()])
	_main.phone.toggle()
	_main.phone._open_app("progress")
	await _t.frames(6)
	_t.check(_main.phone._screens["progress"]._list.get_child_count() == names.size() + 1, "the phone has a page of it")
	_main.phone.toggle()
	var menu: Node = _main.systems["menu"]
	_t.check(menu._progress_lines().size() == names.size() + 1, "and the pause menu has another")
	var before: int = sum.percent()
	var races: Node = _main.systems["races"]
	races.records[RACES] = {"best": 60.0, "place": 1, "won": 1, "runs": 1}
	_t.check(sum.share() * 100.0 > before, "one race won, and it is a little more")
	for race: Dictionary in races.all():
		races.records[race["id"]] = {"best": 60.0, "place": 1, "won": 1, "runs": 1}
	for course: Dictionary in _main.systems["shooting_range"].all():
		_main.systems["shooting_range"].records[course["id"]] = {"best": 999, "medal": "gold"}
	for game: Dictionary in _main.systems["pastimes"].all():
		_main.systems["pastimes"].records[game["id"]] = {"played": 1, "won": 1}
		for fish: Dictionary in game.get("fish", []):
			_main.systems["pastimes"].caught[fish["id"]] = 1.0
	for one: Dictionary in _main.systems["finds"].all():
		_main.systems["finds"].have[one["id"]] = range(one["places"].size())
	for jump: Dictionary in _main.systems["stunt_jumps"].all():
		_main.systems["stunt_jumps"].done[jump["id"]] = 30.0
	for skill: StringName in _main.systems["skills"].practice:
		_main.systems["skills"].practice[skill] = 5000.0
	for mission: Dictionary in _main.systems["missions"].all():
		_main.systems["missions"].done[mission["id"]] = "gold"
	for shop: Dictionary in _main.systems["businesses"].all():
		_main.systems["businesses"].owned[shop["id"]] = {"since": 0, "paid": 0, "made": 0}
	for lesson: Dictionary in _main.systems["flight_school"].lessons:
		_main.systems["flight_school"].medals[lesson["id"]] = "gold"
	var sea: Node = _main.systems["sea_sites"]
	for i in sea._places.size():
		for n in Content.kinds("sites")[sea._places[i]["site"]].get("relics", []).size():
			sea.taken["%d:%d" % [i, n]] = true
	var short: Array = sum.lines().filter(func(line: Dictionary) -> bool: return float(line["done"]) < float(line["of"])).map(func(line: Dictionary) -> String: return sum.title(line))
	_t.check(sum.percent() == 100, "with everything done it is a hundred (%d%%; short of it: %s)" % [sum.percent(), ", ".join(short)])
	var money := GameState.money
	for k in 5:
		sum._look = 0.0
		await _t.frames(3)
	_t.check(sum.paid == [25, 50, 75, 100] and GameState.money >= money + 300000, "and that is worth something ($%d)" % (GameState.money - money))
	var kept: Dictionary = JSON.parse_string(JSON.stringify(sum.save()))
	sum.restore(kept)
	sum._look = 0.0
	await _t.frames(3)
	_t.check(sum.paid == [25, 50, 75, 100], "once")
