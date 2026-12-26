extends RefCounted
## core/going_down.gd: shot, run over or drowned you are seen to go down before the hospital has you,
## and arrested you are cuffed and led off before the station has: on foot, at the wheel, on two
## wheels, in the water, in the air, in a room, in a mission, whichever of the two you are. It costs
## what it always did, a key is enough to be done with it, and a load in the middle leaves nothing.

const JUN := "bayport.jun"
const DITA := "bayport.dita"

var _t: Node
var _main: Node
var _player: CharacterBody3D
var _moment: Node
var _street := Vector3.ZERO
var _effects := 0
var _built: Array[Node3D] = []


func run(t: Node) -> void:
	_t = t
	_main = await t.world()
	_player = _main.player
	_moment = _main.systems["going_down"]
	_main.traffic.set_process(false)
	_main.highway.set_process(false)
	_main.wanted._backup_check = INF
	_main.systems["response"].set_process(false)
	for one in t.get_tree().get_nodes_in_group("on_wheels"):
		one.traffic.retire(one)
	for one in t.get_tree().get_nodes_in_group("npc"):
		if not one.posted():
			one.free()
	_effects = AudioServer.get_bus_effect_count(0)
	_street = _player.global_position
	_moment.at_once = false
	await _shot_in_the_street()
	await _done_with_it()
	await _at_the_wheel()
	await _off_a_bike()
	await _in_the_water()
	await _in_the_air()
	await _in_a_room()
	await _in_a_mission()
	await _the_other_one()
	await _loaded_in_the_middle()
	await _taken_on_foot()
	await _taken_out_of_a_car()
	await _a_van_stops_behind()
	await _taken_at_sea()
	await _left_in_the_middle()
	_moment.at_once = true
	for one in _built:
		one.free()


# --- Helpers ---------------------------------------------------------------------------------------

## On your feet there with this much money and nobody after you.
func _afresh(at := _street, money := 1000) -> void:
	if _moment.on:
		_moment._over()
	await _until(6.0, func() -> bool: return not _player.away)
	if _player.vehicle:
		_player.exit_vehicle()
	_player.get_up()
	_main.wanted.clear()
	for cop in _t.get_tree().get_nodes_in_group("police"):
		cop.free()
	_player.global_position = at
	_player.velocity = Vector3.ZERO
	_player.set_facing(0.0)
	_main.camera_rig.yaw = 0.0
	_main.camera_rig.pitch = -0.35
	_main.camera_rig.snap_to_target()
	GameState.health = GameState.MAX_HEALTH
	GameState.armour = 0.0
	GameState.money = money
	await _t.frames(20)


func _until(seconds: float, there: Callable) -> bool:
	var from := Time.get_ticks_msec()
	while not there.call():
		if Time.get_ticks_msec() - from > seconds * 1000.0:
			return false
		await _t.get_tree().process_frame
	return true


## The moment is so far on (s of a clock), or over.
func _on_to(seconds: float) -> void:
	await _t.frames(3)  # (it begins at the end of the step you were hit in)
	await _until(12.0, func() -> bool: return not _moment.on or _moment.time >= seconds)


func _press(key := KEY_SPACE) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		Input.parse_input_event(event)
	await _t.get_tree().process_frame
	await _t.get_tree().process_frame


## Nothing of it is left: the clock, the sound, the colour, the camera, the screen and you.
func _what_is_left() -> Array[String]:
	var left: Array[String] = []
	if Engine.time_scale != 1.0 or AudioServer.playback_speed_scale != 1.0:
		left.append("time at %.2f" % Engine.time_scale)
	if AudioServer.get_bus_effect_count(0) != _effects:
		left.append("the sound")
	if absf(_main.day_night.environment.adjustment_saturation - 1.12) > 0.001:
		left.append("the colour")
	if not _main.camera_rig._camera.current or not _main.camera_rig.is_processing():
		left.append("the camera")
	if _main.hud._root.get_children().any(func(one: Control) -> bool: return one.visibility_layer != 1):
		left.append("the screen")
	if _player.thrown or _player.busy or _player.body().is_limp():
		left.append("your body")
	if _player.vehicle == null and _player.body().pose not in ["stand", "swim"]:
		left.append("the pose %s" % _player.body().pose)
	if _main.wanted.over or _main.wanted.held_by != null:
		left.append("the police")
	return left


func _at(role: String) -> bool:
	var spot: Dictionary = _main.landmark(role)
	return ((_player.global_position - spot["pos"]) * Vector3(1, 0, 1)).length() < 3.0


## It is over, and you stand outside the hospital with so much less.
func _woke_up(what: String, money: int, hour: float) -> void:
	await _until(12.0, func() -> bool: return not _moment.on)
	var fee := int(_main.region.get("hospital_fee", 50))
	var later := fposmod(_main.day_night.time_of_day - hour, 24.0)
	var left := _what_is_left()
	_t.check(_at("hospital") and GameState.money == money - fee and GameState.health == GameState.MAX_HEALTH and later > 1.99 and later < 2.3 and _main.wanted.stars == 0 and _player.vehicle == null and left.is_empty(),
			"%s, you wake up outside the hospital: $%d less, two hours later (%.2f), nothing of it left %s" % [what, money - GameState.money, later, left])


# --- Going down -------------------------------------------------------------------------------------

func _shot_in_the_street() -> void:
	await _afresh()
	var hour: float = _main.day_night.time_of_day
	var rig_at: Vector3 = _main.camera_rig._camera.global_position
	var who := Node3D.new()
	_t.add_child(who)
	who.global_position = _player.global_position + Vector3(0, 0, 9)
	GameState.health = 5.0
	_player.struck_by_shot(&"torso", 60.0, who, _player.global_position + Vector3.UP * 1.3)
	who.free()
	await _t.frames(3)
	_t.check(_moment.on and _player.away and GameState.money == 1000 and not _at("hospital") and _player.body().is_limp(), "shot dead you go down where you stand, and nothing is paid yet")
	_t.check(not _moment.may_save() and _main.systems["saving"].trouble() != "", "nothing can be saved meanwhile (%s)" % _main.systems["saving"].trouble())
	var hips := INF
	var jumps := 0.0
	var last: Vector3 = _moment._camera.global_position
	var began := last
	var blocked := 0
	while _moment.on and _moment.time < 3.8:
		await _t.get_tree().process_frame
		if not _moment.on:
			break
		var eye: Vector3 = _moment._camera.global_position
		jumps = maxf(jumps, eye.distance_to(last))
		last = eye
		hips = minf(hips, _player.body()._pelvis.global_position.y - _street.y)
		blocked += 0 if _clear(_player.body()._pelvis.global_position + Vector3.UP * 0.3, eye) else 1
	var slow := Engine.time_scale
	var colour: float = _main.day_night.environment.adjustment_saturation
	_t.check(began.distance_to(rig_at) < 1.2 and jumps < 0.6, "the camera goes on from where it was (%.2f m off), without a jump (%.2f m in a picture)" % [began.distance_to(rig_at), jumps])
	_t.check(last.y > rig_at.y + 1.0 and last.distance_to(_player.global_position) > rig_at.distance_to(_street) and blocked == 0, "and draws back and up (from %.1f m high to %.1f), nothing between it and you" % [rig_at.y - _street.y, last.y - _street.y])
	_t.check(hips < 0.3, "you lie on the ground (hips at %.2f m)" % hips)
	_t.check(slow < 0.7 and slow > 0.3 and colour < 0.4 and AudioServer.get_bus_effect_count(0) == _effects + 1, "time is slow (%.2f), the colour gone (%.2f), the sound dull" % [slow, colour])
	_t.check(_moment._said.text == Content.t("going_down") and _moment._said.modulate.a > 0.9 and _moment._layer.get_viewport().get_visible_rect().encloses(_moment._said.get_global_rect()), "one line is said of it (%s)" % _moment._said.text)
	await _until(4.0, func() -> bool: return not _moment.on or _moment._dark.color.a > 0.95)
	_t.check(_moment.on and GameState.money == 1000, "then it is dark before you are anywhere else")
	await _woke_up("shot", 1000, hour)
	_t.check(_player.away and _main.systems["menu"]._veil.color.a > 0.9, "and still dark until the place is there")
	await _until(6.0, func() -> bool: return not _player.away)
	_t.check(not _player.away, "and you are yourself again")


func _clear(from: Vector3, to: Vector3) -> bool:
	return _main.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1)).is_empty()


func _done_with_it() -> void:
	await _afresh()
	var hour: float = _main.day_night.time_of_day
	GameState.hurt(500.0)
	await _on_to(0.3)
	await _press()
	var too_soon: float = _moment.time
	await _on_to(1.3)
	await _press()
	var from := Time.get_ticks_msec()
	var on_by_then: bool = _moment.on and _moment.time > _moment._whole - 0.5
	await _woke_up("a key pressed", 1000, hour)
	_t.check(too_soon < 1.0 and on_by_then and Time.get_ticks_msec() - from < 900, "a key has it over with, but not in its first moment (%.2f s, then in %.1f s)" % [too_soon, (Time.get_ticks_msec() - from) / 1000.0])


func _hurry() -> void:
	await _on_to(1.05)
	_moment.skip()


func _at_the_wheel() -> void:
	await _afresh()
	var car: Node3D = _main.spawn_vehicle("base.hatchback", _street + Vector3(0, 0.3, 0), 0.0, "test:down")
	_player.enter_vehicle(car)
	await _t.frames(20)
	car.speed = 12.0
	var hour: float = _main.day_night.time_of_day
	GameState.hurt(500.0)
	Input.action_press("move_forward")
	await _on_to(0.5)
	var fast: float = car.speed
	await _on_to(1.5)
	var seat: Transform3D = car.saddle()
	_t.check(_moment.on and _player.vehicle == car and _player.body().pose.begins_with("slumped") and _player.global_position.distance_to(seat.origin) < 0.5, "at the wheel you slump in your seat and stay in it (%s)" % _player.body().pose)
	_t.check(car.speed <= fast, "and your foot is off the pedal, whatever is pressed (%.1f, then %.1f m/s)" % [fast, car.speed])
	Input.action_release("move_forward")
	_moment.skip()
	await _woke_up("killed at the wheel", 1000, hour)
	await _afresh()
	car.free()


func _off_a_bike() -> void:
	await _afresh()
	var bike: Node3D = _main.spawn_vehicle("base.motorbike", _street + Vector3(0, 0.3, 0), 0.0, "test:down_bike")
	_player.enter_vehicle(bike)
	await _t.frames(20)
	var hour: float = _main.day_night.time_of_day
	bike.speed = 9.0
	GameState.hurt(500.0)
	await _on_to(1.6)
	var from_it := _player.global_position.distance_to(bike.global_position)
	_t.check(_moment.on and _player.vehicle == null and _player.body().is_limp() and _player.body()._pelvis.global_position.y - _street.y < 0.6, "off two wheels you go, onto the road (%.1f m from it)" % from_it)
	_moment.skip()
	await _woke_up("shot off a motorbike", 1000, hour)
	await _afresh()
	bike.free()


## Deep enough, off the shore.
func _deep() -> Vector3:
	var gen: RefCounted = _main.world_gen
	for far in range(60, 1500, 20):
		for k in 12:
			var at := _street + Vector3(sin(k * TAU / 12), 0, cos(k * TAU / 12)) * far
			if gen.height(at.x, at.z) < gen.sea_level - 5.0:
				return Vector3(at.x, gen.sea_level, at.z)
	return Vector3.INF


func _in_the_water() -> void:
	var sea := _deep()
	await _afresh(sea - Vector3.UP * 1.35)
	await _until(2.0, func() -> bool: return _player.swimming)
	var hour: float = _main.day_night.time_of_day
	GameState.energy = 0.0
	GameState.health = 0.5
	await _until(3.0, func() -> bool: return _moment.on)
	var drowned: bool = _moment.on
	var said: String = _moment._said.text
	var least := INF
	while _moment.on and _moment.time < 2.6:
		await _t.get_tree().process_frame
		if _moment.on:
			least = minf(least, _moment._camera.global_position.y - sea.y)
	var hips: float = _player.body()._pelvis.global_position.y - sea.y
	_t.check(drowned and said == Content.t("going_under") and hips < 0.2 and hips > -1.2 and least > 0.0, "drowned you hang in the water (%.2f m), seen from over it (%.2f m); %s" % [hips, least, said])
	_moment.skip()
	await _woke_up("drowned", 1000, hour)
	GameState.energy = 100.0


func _in_the_air() -> void:
	await _afresh()
	_player.global_position = _street + Vector3(0, 60, 0)
	_player.velocity = Vector3(3, 0, 0)
	await _t.frames(5)
	var hour: float = _main.day_night.time_of_day
	GameState.hurt(500.0)
	await _on_to(0.6)
	var high := _player.global_position.y
	await _on_to(1.4)
	var off: float = _moment._camera.global_position.distance_to(_player.body()._pelvis.global_position) if _moment.on else INF
	_t.check(_moment.on and _player.body().is_limp() and _player.global_position.y < high - 1.0 and off < 14.0, "killed in the air you fall on, and are not lost sight of (%.1f m, %.1f m off)" % [high - _player.global_position.y, off])
	_moment.skip()
	await _woke_up("killed in the air", 1000, hour)


## Four walls and a ceiling, low and close: the camera stays in there with you.
func _in_a_room() -> void:
	var here := _street + Vector3(0, 40, 0)
	for one: Array in [[Vector3(0, -0.5, 0), Vector3(8, 1, 8)], [Vector3(0, 3.1, 0), Vector3(8, 1, 8)], [Vector3(2.5, 1.3, 0), Vector3(1, 3.6, 8)], [Vector3(-2.5, 1.3, 0), Vector3(1, 3.6, 8)], [Vector3(0, 1.3, 2.5), Vector3(8, 3.6, 1)], [Vector3(0, 1.3, -2.5), Vector3(8, 3.6, 1)]]:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = one[1]
		shape.shape = box
		body.add_child(shape)
		_main.add_child(body)
		body.global_position = here + one[0]
		_built.append(body)
	await _afresh(here + Vector3(0.8, 0.05, 0.6))
	var hour: float = _main.day_night.time_of_day
	GameState.hurt(500.0)
	await _t.frames(2)
	var out := 0
	var least := INF
	while _moment.on and _moment.time < 4.0:
		await _t.get_tree().process_frame
		if not _moment.on:
			break
		var eye: Vector3 = _moment._camera.global_position - here
		out += 0 if absf(eye.x) < 1.97 and absf(eye.z) < 1.97 and eye.y > 0.0 and eye.y < 2.57 else 1
		least = minf(least, _moment._camera.global_position.distance_to(_player.body()._pelvis.global_position))
	_t.check(out == 0 and least > 0.6, "in a small room the camera stays in the room (outside it in %d pictures) and off you (%.1f m)" % [out, least])
	await _woke_up("killed in a room", 1000, hour)


func _in_a_mission() -> void:
	await _afresh()
	var missions: Node = _main.systems["missions"]
	var told := []
	var listens := func(how: String) -> void: told.append(how)
	GameState.taken_out.connect(listens)
	missions.start("bayport.first_of_the_month")
	await _t.frames(6)
	GameState.health = GameState.MAX_HEALTH
	var run: Node = missions.run
	GameState.hurt(500.0)
	await _on_to(1.1)
	_t.check(_moment.on and missions.run == run and run._taken_out == "" and told.is_empty(), "in the middle of a mission it waits for you to be down")
	_moment.skip()
	await _until(3.0, func() -> bool: return not _moment.on)
	await _t.frames(6)
	_t.check(told == ["wasted"] and _what_is_left().is_empty() and missions.card.asking(), "then it is failed, once, and asks what now (%s, %s)" % [told, _what_is_left()])
	GameState.taken_out.disconnect(listens)
	missions.restore({})
	await _t.frames(3)


func _the_other_one() -> void:
	await _afresh()
	var leads: Node = _main.systems["leads"]
	leads.be(DITA)
	await _afresh(_street, 700)
	var hour: float = _main.day_night.time_of_day
	GameState.hurt(500.0)
	await _hurry()
	await _woke_up("the other one of the two, killed as well", 700, hour)
	leads.be(JUN)
	await _afresh()


## The menu can be had while it lasts, and with it a save from before.
func _loaded_in_the_middle() -> void:
	await _afresh(_street + Vector3(2, 0, 3), 640)
	GameState.health = 72.0
	var kept: Dictionary = _main.build_save_data()
	kept = JSON.parse_string(JSON.stringify(kept))
	var stood := _player.global_position
	GameState.hurt(500.0)
	await _on_to(1.6)
	var was_on: bool = _moment.on
	_main.apply(kept)
	await _t.frames(4)
	var left := _what_is_left()
	_t.check(was_on and not _moment.on and left.is_empty() and GameState.money == 640 and GameState.health == 72.0 and not _player.away, "a save loaded in the middle of it is what it was, and nothing is left of it (%d, %.0f) %s" % [GameState.money, GameState.health, left])
	await _t.frames(330)
	_t.check(_player.global_position.distance_to(stood) < 1.0 and GameState.money == 640, "nor does the hospital come after you (%.1f m from where you were)" % _player.global_position.distance_to(stood))


# --- Taken ------------------------------------------------------------------------------------------

func _wanted_for(stars: int) -> void:
	_main.wanted.heat = 3.0
	_main.wanted.spotted()
	_main.wanted._set_stars(stars)
	_main.wanted._backup_check = INF


func _taken_on_foot() -> void:
	await _afresh()
	var hour: float = _main.day_night.time_of_day
	var cop: Node3D = _main.spawn_cop_at(_street + Vector3(0.4, 0, -3.0))
	_wanted_for(2)
	await _until(8.0, func() -> bool:
		_main.wanted.unseen_time = 0.0
		return _moment.on)
	_t.check(_moment.on and _main.wanted.held_by == cop and _player.body().pose == "hands_up" and GameState.money == 1000, "an officer who has you: your hands go up (%s)" % _player.body().pose)
	var from := _player.global_position
	var poses := []
	var nearest := INF
	var health := GameState.health
	var behind := 0.0
	while _moment.on and _moment.time < 5.4:
		await _t.get_tree().process_frame
		if not _moment.on:
			break
		var pose: String = _player.body().pose
		if poses.is_empty() or poses[-1] != pose:
			poses.append(pose)
		if _moment._stage == &"led":
			var off := (cop.global_position - _player.global_position) * Vector3(1, 0, 1)
			nearest = minf(nearest, off.length())
			behind = off.normalized().dot(Vector3.BACK.rotated(Vector3.UP, _player.facing()))
	var went := ((_player.global_position - from) * Vector3(1, 0, 1)).length()
	_t.check(poses == ["hands_up", "cuffed"] and went > 1.2 and nearest < 0.9 and nearest > 0.35 and behind > 0.5, "then behind your back, and you are led off with them behind you (%s, %.1f m, they %.2f m off)" % [poses, went, nearest])
	_t.check(GameState.health == health and _moment._said.text == Content.t("going_taken"), "nobody lays a hand on you for it (%.0f of %.0f)" % [GameState.health, health])
	await _until(4.0, func() -> bool: return not _moment.on)
	var fine := 2 * int(_main.region["police"]["fine_per_star"])
	var later := fposmod(_main.day_night.time_of_day - hour, 24.0)
	_t.check(_at("police_station") and GameState.money == 1000 - fine and _main.wanted.stars == 0 and later > 0.99 and later < 1.3 and _what_is_left().is_empty(), "and stand outside the station, $%d the poorer, an hour later (%.2f) %s" % [1000 - GameState.money, later, _what_is_left()])
	_t.check(not is_instance_valid(cop) or (not cop.needed and cop._body.pose != "holds_arm"), "whoever had you is an officer like any other again")


func _taken_out_of_a_car() -> void:
	await _afresh()
	var car: Node3D = _main.spawn_taken_vehicle("base.coupe", _street + Vector3(0, 0.3, 0), 0.0, "")
	_player.enter_vehicle(car)
	await _t.frames(10)
	var cop: Node3D = _main.spawn_cop_at(_street + Vector3(-3.0, 0, 0))
	var plate: String = car.plate
	_wanted_for(1)
	_main.busted(cop)
	await _on_to(1.0)
	var beside: float = car.to_local(_player.global_position).x
	var facing := Vector3.FORWARD.rotated(Vector3.UP, _player.facing())
	var to_it := ((car.global_position - _player.global_position) * Vector3(1, 0, 1)).normalized()
	_t.check(_moment.on and _player.vehicle == null and _player.body().pose == "against" and beside < 0.0 and facing.dot(to_it) > 0.5, "out of a car it is hands on the roof, on the side they come from (%s, %.1f m)" % [_player.body().pose, beside])
	await _on_to(3.0)
	_t.check(_moment._stage in [&"cuffs", &"led"] or not _moment.on, "and cuffed there (%s)" % _moment._stage)
	_moment.skip()
	await _until(4.0, func() -> bool: return not _moment.on)
	_t.check(_at("police_station") and _main.systems["impound"].held() == [car] and car.plate == plate and plate != "" and _what_is_left().is_empty(), "the car is towed as ever, with its plate on (%s) %s" % [plate, _what_is_left()])
	_main.systems["impound"].restore({})


## A van stops at your back while they have you: the camera looks over it, not into your shirt.
func _a_van_stops_behind() -> void:
	await _afresh()
	var cop: Node3D = _main.spawn_cop_at(_street + Vector3(0.4, 0, -2.0))
	_wanted_for(1)
	_main.busted(cop)
	await _on_to(1.5)
	var here: Vector3 = _player.global_position
	var to_eye: Vector3 = ((_moment._camera.global_position - here) * Vector3(1, 0, 1)).normalized()
	var van := StaticBody3D.new()
	van.collision_layer = 4
	van.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.2, 2.0, 4.0)
	shape.shape = box
	van.add_child(shape)
	_main.add_child(van)
	_built.append(van)
	var least := INF
	var side := Basis(Vector3.UP, atan2(to_eye.x, to_eye.z))
	while _moment.on and _moment.time < 5.2:
		var stops := 3.6 + 4.0 * clampf(2.3 - _moment.time, 0.0, 0.8)
		van.global_transform = Transform3D(side, _player.global_position + to_eye * stops + Vector3.UP * 1.0)
		await _t.get_tree().physics_frame
		if _moment.on:
			least = minf(least, _moment._camera.global_position.distance_to(_player.body()._pelvis.global_position))
	_t.check(least > 1.8, "a van that stops at your back does not push the camera into you (%.1f m off at the least)" % least)
	_moment.skip()
	await _until(4.0, func() -> bool: return not _moment.on)
	_t.check(_at("police_station") and _what_is_left().is_empty(), "and it ends as ever %s" % [_what_is_left()])


func _taken_at_sea() -> void:
	var sea := _deep()
	await _afresh(sea - Vector3.UP * 1.35)
	await _until(2.0, func() -> bool: return _player.swimming)
	_wanted_for(1)
	_main.busted()
	await _on_to(1.2)
	var kept_up: bool = _moment.on and _player.global_position.y > sea.y - 2.0
	await _until(4.0, func() -> bool: return not _moment.on)
	_t.check(kept_up and _at("police_station") and _what_is_left().is_empty(), "taken out of the water you are ashore without a walk %s" % [_what_is_left()])
	await _until(6.0, func() -> bool: return not _player.away)
	await _t.frames(3)
	_t.check(not _player.swimming and _player.body().pose == "stand", "and dry (%s)" % _player.body().pose)


## Quit to somewhere else in the middle of it: the clock and the sound are everybody's.
func _left_in_the_middle() -> void:
	await _afresh()
	GameState.hurt(500.0)
	await _on_to(1.2)
	var slow := Engine.time_scale
	_moment._exit_tree()
	_t.check(slow < 0.7 and Engine.time_scale == 1.0 and AudioServer.get_bus_effect_count(0) == _effects, "left in the middle, the clock and the sound are as they were")
	_moment._muffle = AudioEffectLowPassFilter.new()
	if _moment.on:
		_moment._put_back()
	_main._wake_up()
	await _until(6.0, func() -> bool: return not _player.away)
