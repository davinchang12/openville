extends RefCounted
## The way to where you are going: a place marked on the phone's map, a job's goal, and
## the line the maps draw to it (core/route.gd, core/phone_map.gd).

const Lanes := preload("res://core/lanes.gd")

var _t: Node
var _main: Node
var _route: Node


func run(t: Node) -> void:
	_t = t
	_one_way()
	_main = await t.world()
	_route = _main.route
	_route.set_process(false)  # (looked at when these checks say, not by the clock)
	_main.weather.forced = "clear"
	_goes_by_the_road()
	_goes_and_comes_back()
	_costs()
	_work_leads()
	await _marks_on_the_phone()
	await _by_the_pad()
	await _fits_the_screen()
	await _is_kept()


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _length(line: PackedVector3Array) -> float:
	var total := 0.0
	for k in range(1, line.size()):
		total += line[k - 1].distance_to(line[k])
	return total


## How far a place is from a line, across the ground.
func _off(line: PackedVector3Array, at: Vector3) -> float:
	var least := INF
	for k in range(1, line.size()):
		least = minf(least, Vector2(at.x, at.z).distance_to(Geometry2D.get_closest_point_to_segment(Vector2(at.x, at.z), Vector2(line[k - 1].x, line[k - 1].z), Vector2(line[k].x, line[k].z))))
	return least


## A block with a one-way street all round it, 100 m a side: to a place 20 m behind you is
## the other way round the block.
func _one_way() -> void:
	var lanes: RefCounted = Lanes.new()
	var corners: Array[Vector3] = [Vector3(0, 0, 0), Vector3(100, 0, 0), Vector3(100, 0, 100), Vector3(0, 0, 100)]
	var ids := corners.map(func(at: Vector3) -> int: return lanes.add_junction(at, Lanes.TOWN))
	for k in 4:
		lanes.add_lane(ids[k], ids[(k + 1) % 4], Lanes.ROAD, PackedVector3Array([corners[k], corners[(k + 1) % 4]]))
	var here := Vector3(60, 0, 1)
	var lane: int = lanes.lane_for(here, Vector3.RIGHT)
	var on: PackedVector3Array = lanes.route(lane, here, Vector3(90, 0, 5))
	var behind: PackedVector3Array = lanes.route(lane, here, Vector3(40, 0, 5))
	_t.check(absf(_length(on) - 30.0) < 0.1 and absf(_length(behind) - 380.0) < 0.1 and _off(behind, Vector3(100, 0, 50)) < 0.1 and _off(behind, Vector3(0, 0, 50)) < 0.1,
			"a one-way street is not driven the wrong way: 30 m on is %.0f m, and 20 m behind is %.0f m round the block" % [_length(on), _length(behind)])


func _hatchback() -> Node3D:
	for car in _t.get_tree().get_nodes_in_group("vehicle"):
		if car.vehicle_id == "base.hatchback":
			return car
	return null


## The town furthest from a place by the way there.
func _furthest_town(from: Vector3) -> Dictionary:
	var best: Dictionary = {}
	for town: Dictionary in _main.world_gen.roads.settlements:
		if best.is_empty() or town["center"].distance_to(Vector2(from.x, from.z)) > best["center"].distance_to(Vector2(from.x, from.z)):
			best = town
	return best


func _goes_by_the_road() -> void:
	var player: Node3D = _main.player
	var town := _furthest_town(_main.pier.get_meta("end"))
	var there: Vector3 = _main.surface_at(town["center"].x + 6.0, town["center"].y + 6.0)
	# On foot from the end of the pier: over the water only on the pier and the bridges.
	player.global_position = _main.pier.get_meta("end")
	_route.mark(there)
	var gen: RefCounted = _main.world_gen
	var wet := 0
	var over := 0
	var line: PackedVector3Array = _route.ahead
	for k in range(1, line.size()):
		for step in 4:
			var at := line[k - 1].lerp(line[k], step / 4.0)
			if gen.city_rect.has_point(Vector2(at.x, at.z)) or gen.height(at.x, at.z) > gen.sea_level:
				continue
			over += 1
			if gen.road_distance(at.x, at.z) > 4.5 and _off(PackedVector3Array([_main.pier.get_meta("start"), _main.pier.get_meta("end")]), at) > 3.0:
				wet += 1
	_t.check(_route.kind == _route.Kind.WAYPOINT and line.size() > 50 and _flat(line[line.size() - 1], there) < 12.0 and wet == 0 and over > 0,
			"on foot from the pier's end to %s: %.0f m, %d points, over water %d times and never off a bridge or the pier (%d)" % [town["name"], _route.metres, line.size(), over, wet])
	_t.check(absf(_route.metres - _length(line) - _flat(line[line.size() - 1], there)) < 1.0, "the metres left are the line's own, and from its end to the mark (%.0f m)" % _route.metres)

	# At the wheel, all of it on the lanes, going their way.
	var car := _hatchback()
	player.global_position = car.global_position + Vector3(1.5, 0, 0)
	player.enter_vehicle(car)
	_route.follow(0.1)
	line = _route.ahead
	var lanes: RefCounted = _main.lanes
	var wrong := 0
	var looked := 0
	for k in range(2, line.size()):
		var way := line[k] - line[k - 1]
		if way.length() < 7.0:
			continue  # (through a junction)
		looked += 1
		var middle := (line[k - 1] + line[k]) * 0.5
		var lane: int = lanes.lane_for(middle, way)
		var beside: Vector3 = lanes.point_at(lane, lanes.along(lane, middle))
		var on: Vector3 = lanes.point_at(lane, lanes.along(lane, middle) + 1.0) - beside
		if _flat(beside, middle) > 1.0 or on.normalized().dot(way.normalized()) < 0.8:
			wrong += 1
	_t.check(looked > 50 and wrong == 0, "at the wheel the same goal is asked of the lanes at once: %.0f m, every stretch of it along a lane and the way it goes (%d of %d are not)" % [_route.metres, wrong, looked])
	player.exit_vehicle()
	_route.mark(Vector3.INF)
	_t.check(_route.kind == _route.Kind.NONE and _route.ahead.is_empty() and _route.metres == 0.0, "the mark taken off, there is no line")


func _goes_and_comes_back() -> void:
	var player: Node3D = _main.player
	var cell := 52.0
	player.global_position = Vector3(4, 0, 30)
	_route.mark(Vector3(cell * 2 + 4, 0, 78))
	var first: PackedVector3Array = _route.ahead
	var whole: float = _route.metres
	_t.check(whole > 120.0 and whole < 190.0, "two streets over and one down is %.0f m on foot" % whole)
	# Along it, half of the way: what is passed is gone and the metres with it.
	var gone := 0.0
	var at := first[0]
	for k in range(1, first.size()):
		while gone < whole * 0.5 and at.distance_to(first[k]) > 2.0:
			at = at.move_toward(first[k], 2.0)
			gone += 2.0
			player.global_position = at
			_route.follow(0.1)
	_t.check(absf(_route.metres - (whole - gone)) < 4.0 and _off(_route.ahead, first[0]) > 20.0 and _flat(_route.ahead[0], at) < 1.0,
			"after %.0f m of it %.0f m are left, and the line begins where you are" % [gone, _route.metres])
	# Off it: nothing for a moment, then another line, once.
	var asked := [0]
	var count := func() -> void: asked[0] += 1
	_route.changed.connect(count)
	var aside := at + (Vector3(0, 0, 60) if at.z < 60.0 else Vector3(0, 0, -60))
	player.global_position = aside
	for k in 10:
		_route.follow(0.1)
	var soon: int = asked[0]
	for k in 20:
		_route.follow(0.1)
	_t.check(soon == 0 and asked[0] == 1 and _flat(_route.ahead[0], aside) < 1.0, "60 m off the line it is asked again after a moment, once: %d times in the first second, %d in three" % [soon, asked[0]])
	_route.changed.disconnect(count)
	# There.
	var told: Array = []
	var hear := func(text: String) -> void: told.append(text)
	GameState.notice.connect(hear)
	player.global_position = _route.goal + Vector3(3, 0, 0)
	_route.follow(0.1)
	GameState.notice.disconnect(hear)
	_t.check(_route.kind == _route.Kind.NONE and _route.waypoint == Vector3.INF and told == [Content.t("route_arrived")], "getting there takes the mark and the line off, and says so")
	# In the middle of a block nobody walks to: the end of the way beside it is there.
	player.global_position = Vector3(4, 0, 30)
	_route.mark(Vector3(cell * 1.5, 0, cell * 1.5))
	var beside: Vector3 = _route.ahead[_route.ahead.size() - 1]
	player.global_position = beside
	_route.follow(0.1)
	_t.check(_route.waypoint == Vector3.INF and _flat(beside, Vector3(cell * 1.5, 0, cell * 1.5)) > 20.0, "a mark in the middle of a block is reached in the street beside it")


## What asking costs, from the harbour to the furthest town.
func _costs() -> void:
	var player: Node3D = _main.player
	var car := _hatchback()
	player.global_position = _main.pier.get_meta("start")
	var town := _furthest_town(player.global_position)
	_route.mark(_main.surface_at(town["center"].x, town["center"].y))
	var foot: Array[float] = []
	for k in 9:
		var began := Time.get_ticks_usec()
		_route.plan(player.global_position)
		foot.append((Time.get_ticks_usec() - began) / 1000.0)
	var kept: Transform3D = car.global_transform
	player.global_position = car.global_position + Vector3(1.5, 0, 0)
	player.enter_vehicle(car)
	_route.follow(0.1)
	var first: Array[float] = []
	var again: Array[float] = []
	for k in 9:
		_main.lanes._ways_to.clear()
		_main.lanes._asked = Vector3.INF
		var began := Time.get_ticks_usec()
		_route.plan(car.global_position)
		first.append((Time.get_ticks_usec() - began) / 1000.0)
		began = Time.get_ticks_usec()
		_route.plan(car.global_position)
		again.append((Time.get_ticks_usec() - began) / 1000.0)
	for times: Array[float] in [foot, first, again]:
		times.sort()
	print("ROUTE_COST foot=%.2f ms, wheels=%.2f ms the first time to a place and %.2f ms after (middle of 9; %.2f to %.2f the first time), %d lanes, %.0f m" % [foot[4], first[4], again[4], first[0], first[8], _main.lanes.from.size(), _route.metres])
	_t.check(foot[4] < 2.0 and first[4] < 2.0, "the way from the harbour to %s is worked out within a frame: %.2f ms on foot, %.2f ms at the wheel" % [town["name"], foot[4], first[4]])
	player.exit_vehicle()
	car.global_transform = kept
	_route.mark(Vector3.INF)


func _work_leads() -> void:
	var player: Node3D = _main.player
	var jobs: Node = _main.jobs
	player.global_position = Vector3(4, 0, 30)
	# Whichever street a shop is on, the way goes round the corner and up to it.
	var short := 0.0
	var short_of := ""
	for shop: Dictionary in jobs.shops:
		_route.mark(shop["pos"])
		var left := _flat(_route.ahead[_route.ahead.size() - 1], shop["pos"])
		if left > short:
			short = left
			short_of = "%s at %s" % [shop["name"], shop["pos"]]
	_t.check(jobs.shops.size() > 10 and short < 15.0, "the way to any of %d shops ends in the street in front of it (%.0f m from it at most: %s)" % [jobs.shops.size(), short, short_of])
	var place := Vector3(160, 0, 160)
	_route.mark(place)
	jobs.accept(0)
	var pickup: Vector3 = jobs.parcel_node().global_position
	_route.follow(0.1)
	_t.check(_route.kind == _route.Kind.JOB and _flat(_route.goal, pickup) < 0.1 and _flat(_route.ahead[_route.ahead.size() - 1], pickup) < 20.0, "a job taken on leads to its parcel, over the mark that was there")
	player.global_position = pickup + Vector3(-1, 0, 0)
	player.update_focus()
	player.focus.interact(player)
	_route.follow(0.1)
	_t.check(GameState.carrying_job and _flat(_route.goal, jobs.dropoff_node().global_position) < 0.1, "with the parcel in hand, to where it goes")
	_route.mark(place)
	_t.check(_route.kind == _route.Kind.WAYPOINT and _route.goal == place, "a place marked since leads")
	_route.mark(Vector3.INF)
	_t.check(_route.kind == _route.Kind.JOB, "and taken off, the job is back")
	jobs.cancel()
	_route.follow(0.1)
	_t.check(_route.kind == _route.Kind.NONE and _route.ahead.is_empty(), "a job called off leaves no line")


func _touch(finger: int, at: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = at
	event.pressed = down
	Input.parse_input_event(event)


func _slide(finger: int, from: Vector2, to: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = finger
	event.position = to
	event.relative = to - from
	Input.parse_input_event(event)


func _click(at: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = down
		Input.parse_input_event(event)


func _do(action: String) -> void:
	for down in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = down
		Input.parse_input_event(event)


func _seen() -> void:
	for k in 4:
		await _t.get_tree().process_frame


func _marks_on_the_phone() -> void:
	var player: Node3D = _main.player
	player.global_position = Vector3(4, 0, 30)
	_t.get_tree().root.size = Vector2i(1280, 720)
	await _seen()
	_main.phone.toggle()
	_main.phone._show("map")
	for k in 20:
		await _seen()  # (it slides up)
	var map: Control = _main.phone.map
	var spot: Vector2 = map.size * 0.5 + Vector2(40, 30)
	var on_screen: Vector2 = map.get_global_rect().position + spot
	var meant: Vector2 = map.to_world(spot)
	_click(on_screen)
	await _seen()
	var marked: Vector3 = _route.waypoint
	_t.check(marked != Vector3.INF and Vector2(marked.x, marked.z).distance_to(meant) < 3.0 and not _route.ahead.is_empty(), "a click on the phone's map marks that place and draws the way there (%s)" % marked)
	_click(on_screen)
	await _seen()
	_t.check(_route.waypoint == Vector3.INF, "a click on the mark takes it off")

	_touch(0, on_screen, true)
	_touch(0, on_screen, false)
	await _seen()
	_t.check(_route.waypoint != Vector3.INF, "a tap marks it too")
	_route.mark(Vector3.INF)
	var middle: Vector2 = map.to_world(map.size * 0.5)
	_touch(0, on_screen, true)
	for k in 5:
		_slide(0, on_screen - Vector2(k * 12, 0), on_screen - Vector2(k * 12 + 12, 0))
	_touch(0, on_screen - Vector2(60, 0), false)
	await _seen()
	var moved: Vector2 = map.to_world(map.size * 0.5) - middle
	_t.check(_route.waypoint == Vector3.INF and moved.x > 60.0 and absf(moved.y) < 1.0, "a finger that slides moves the map and marks nothing (%.0f m)" % moved.x)
	var before: Vector2 = map.to_world(map.size * 0.5 + Vector2(100, 0)) - map.to_world(map.size * 0.5)
	_touch(0, on_screen, true)
	_touch(1, on_screen + Vector2(40, 0), true)
	_slide(1, on_screen + Vector2(40, 0), on_screen + Vector2(80, 0))
	_touch(0, on_screen, false)
	_touch(1, on_screen + Vector2(80, 0), false)
	await _seen()
	var after: Vector2 = map.to_world(map.size * 0.5 + Vector2(100, 0)) - map.to_world(map.size * 0.5)
	_t.check(_route.waypoint == Vector3.INF and absf(before.x / after.x - 2.0) < 0.05, "two fingers twice as far apart bring it twice as close (%.2f), and mark nothing" % (before.x / after.x))

	middle = map.to_world(map.size * 0.5)
	Input.action_press("map_right")
	for k in 5:
		await _seen()
	Input.action_release("map_right")
	await _seen()
	_t.check(map.to_world(map.size * 0.5).x > middle.x, "the stick's action moves the map under its cross")
	var under: Vector2 = map.to_world(map._clear().get_center())
	_do("map_mark")
	await _seen()
	_t.check(_route.waypoint != Vector3.INF and Vector2(_route.waypoint.x, _route.waypoint.z).distance_to(under) < 3.0, "and its button marks what the cross is on")
	_route.mark(Vector3.INF)
	_main.phone.toggle()
	_do("map_mark")
	await _seen()
	_t.check(_route.waypoint == Vector3.INF, "with the phone away the same button marks nothing")


func _pad(button: JoyButton) -> void:
	for down in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		Input.parse_input_event(event)
	await _seen()


## The phone with a gamepad alone: out, into the map, a place marked, back and away.
func _by_the_pad() -> void:
	await _pad(JOY_BUTTON_DPAD_UP)
	_t.check(_main.phone.visible, "the pad takes the phone out")
	var stood: float = _main.player.global_position.y
	await _pad(JOY_BUTTON_A)
	_t.check(_main.phone.map.is_visible_in_tree(), "and opens the first app on it, the map")
	_t.check(absf(_main.player.global_position.y - stood) < 0.05 and _main.player.velocity.y < 1.0, "with a button that is for the phone then, not for jumping (%.2f m up)" % (_main.player.global_position.y - stood))
	await _pad(JOY_BUTTON_X)
	_t.check(_route.waypoint != Vector3.INF, "marks the place under the cross")
	await _pad(JOY_BUTTON_B)
	_t.check(_main.phone.visible and not _main.phone.map.is_visible_in_tree(), "goes back to the home screen")
	await _pad(JOY_BUTTON_B)
	_t.check(not _main.phone.visible, "and puts the phone away")
	_route.mark(Vector3.INF)


## The longest there is, on being arrested: every word of it on the screen, held either way.
func _a_long_notice() -> void:
	var window: Window = _t.get_tree().root
	var screen := window.size
	var hud: CanvasLayer = _main.hud
	for held: Vector2i in [Vector2i(844, 390), Vector2i(390, 844)]:
		window.size = held
		await _seen()
		var wide := []
		for text: String in ["Saved.", "Hauled in. The fine is $450. They kept your weapons. Your pickup is by the station: $300 to have it back."]:
			hud.show_notice(text)
			await _seen()
			var card: Rect2 = hud._notice.get_global_rect()
			wide.append(card.size)
			_t.check(Rect2(Vector2.ZERO, Vector2(held)).encloses(card) and card.encloses(hud._notice_text.get_global_rect()), "at %d by %d a notice of %d letters is on the screen (%s)" % [held.x, held.y, text.length(), card])
		_t.check(wide[0].x < 140.0 and wide[1].y > wide[0].y * 1.5 and wide[1].y < 170.0, "a short one on one line, a long one on a few (%s)" % [wide])
	window.size = screen
	await _seen()


## On a laptop's screen and on a phone's: all of it on the screen, clear of the thumbs.
func _fits_the_screen() -> void:
	var touch: Control = _main.touch
	var was: bool = touch.visible
	touch.visible = true
	for screen: Vector2i in [Vector2i(1280, 720), Vector2i(844, 390), Vector2i(740, 360)]:
		_t.get_tree().root.size = screen
		await _seen()
		var all := Rect2(Vector2.ZERO, Vector2(screen))
		var bad: Array[String] = []
		for out in [false, true]:
			if _main.phone.visible != out:
				_main.phone.toggle()
			await _seen()
			var things := {"minimap": _main.minimap.get_global_rect(), "speed": Rect2(_main.hud._speed.global_position, Vector2(110, 40))}
			if out:
				things = {"phone": _main.phone.get_global_rect()}
			for thing: String in things:
				if not all.encloses(things[thing]):
					bad.append("%s off the screen" % thing)
				for i in touch.BUTTONS.size():
					if things[thing].intersects(touch._button_rect(i)):
						bad.append("%s over %s" % [thing, touch.BUTTONS[i]["action"]])
			for i in touch.BUTTONS.size():
				if not all.encloses(touch._button_rect(i)):
					bad.append("%s off the screen" % touch.BUTTONS[i]["action"])
		_t.check(bad.is_empty(), "at %d by %d the minimap, the phone and every button are on the screen and clear of each other %s" % [screen.x, screen.y, bad])
	await _a_long_notice()
	# (On that last, small screen the phone is still out.)
	var left: Array = range(touch.BUTTONS.size()).filter(touch._shown).map(func(i: int) -> String: return touch.BUTTONS[i]["action"])
	var punch: int = touch.BUTTONS.map(func(b: Dictionary) -> String: return b["action"]).find("attack")
	var there: Rect2 = touch.get_global_rect()
	there.end.x = _main.phone.get_global_rect().position.x
	var at: Vector2 = touch.rect_of(touch.BUTTONS[punch], there, touch._dp()).get_center()
	_touch(0, at, true)
	await _seen()
	var held: Array = touch._button_fingers.values()
	_touch(0, at, false)
	await _seen()
	_t.check(left == ["phone"] and held.is_empty() and not _main.hud._subtitle.visible, "beside an open phone there is only the button that puts it away, no subtitle, and no punch where its button was (%s, %s)" % [left, held])
	# A real phone's screen, three dots to the point: laid out as at 844 by 390, and a tap
	# lands where the finger is.
	var window: Window = _t.get_tree().root
	_main.hud.dots = 3.0
	window.size = Vector2i(2532, 1170)
	await _seen()
	_main.phone._show("map")
	for k in 15:
		await _seen()
	var map: Control = _main.phone.map
	var spot: Vector2 = map.get_global_rect().position + map.size * 0.5
	var meant: Vector2 = map.to_world(map.size * 0.5)
	_touch(0, spot * 3.0, true)
	_touch(0, spot * 3.0, false)
	await _seen()
	_t.check(touch.get_viewport_rect().size == Vector2(844, 390) and _route.waypoint != Vector3.INF and Vector2(_route.waypoint.x, _route.waypoint.z).distance_to(meant) < 3.0,
			"on a phone of 2532 by 1170 dots everything is as big as at 844 by 390, and a tap marks what is under the finger (%s)" % touch.get_viewport_rect().size)
	window.size = Vector2i(1280, 720)
	await _seen()
	_t.check(touch.get_viewport_rect().size == Vector2(640, 360), "a small screen that says three dots to the point still has room for it all (%s)" % touch.get_viewport_rect().size)
	_main.hud.dots = 0.0
	window.size = Vector2i(3840, 2160)
	await _seen()
	_t.check(touch.get_viewport_rect().size.is_equal_approx(Vector2(1600, 900)), "a 4K screen's HUD grows with it (%s)" % touch.get_viewport_rect().size)
	_route.mark(Vector3.INF)
	_main.phone.toggle()
	touch.visible = was
	_t.get_tree().root.size = Vector2i(1280, 720)
	await _seen()


func _is_kept() -> void:
	var place := Vector3(108, 0, 78)
	_main.player.global_position = Vector3(4, 0.2, 30)
	_route.mark(place)
	_main.save_game()
	_route.mark(Vector3(20, 0, 20))
	_main.load_game()
	_t.check(_route.waypoint.distance_to(place) < 0.1 and _route.goal.distance_to(place) < 0.1, "the mark is in the save")
	_route.mark(Vector3.INF)
	_main.save_game()
	_route.mark(place)
	_main.load_game()
	_t.check(_route.waypoint == Vector3.INF and _route.ahead.is_empty(), "and so is there being none")
	var old: Dictionary = GameState.read_save()
	old.erase("waypoint")
	GameState.write_save(old)
	_route.mark(place)
	_main.load_game()
	_t.check(_route.waypoint == Vector3.INF, "a save from before there were marks has none")
	DirAccess.remove_absolute(GameState.save_path)
	await _seen()
