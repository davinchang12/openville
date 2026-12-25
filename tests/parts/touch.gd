extends RefCounted
## core/touch_controls.gd: buttons a thumb can hit on any screen, the ones that mean
## something just now, and the actions they send.

const Touch := preload("res://core/touch_controls.gd")
const Board := preload("res://core/score_board.gd")

## Window (dp), as a phone, a small old phone, a tablet and a phone held upright have it.
const SCREENS := [Vector2(844, 390), Vector2(568, 320), Vector2(1024, 768), Vector2(390, 844), Vector2(360, 800), Vector2(1280, 720)]
## A screen (px), what its notch and round corners take of it (left, top, right, bottom), and
## whether it is used with a finger.
const HELD := [[Vector2i(360, 640), Vector4.ZERO, true], [Vector2i(360, 800), Vector4(0, 32, 0, 16), true], [Vector2i(390, 844), Vector4(0, 47, 0, 34), true],
	[Vector2i(430, 932), Vector4(0, 59, 0, 34), true], [Vector2i(844, 390), Vector4(47, 0, 47, 21), true], [Vector2i(640, 360), Vector4.ZERO, true], [Vector2i(960, 432), Vector4(59, 0, 59, 21), true],
	[Vector2i(768, 1024), Vector4.ZERO, true], [Vector2i(1024, 768), Vector4.ZERO, true], [Vector2i(1280, 720), Vector4.ZERO, true], [Vector2i(1280, 720), Vector4.ZERO, false], [Vector2i(2560, 1080), Vector4.ZERO, false]]
## What the game's systems add, as many as could ever be there at once, all but one
## where another button is already.
const ADDED: Array[Dictionary] = [{"action": "aim", "icon": "aim", "at": Vector2(-146, -48), "size": 60.0}, {"action": "crouch", "icon": "crouch", "at": Vector2(-60, -144), "size": 52.0},
	{"action": "reload", "icon": "reload"}, {"action": "ability", "icon": "ability", "at": Vector2(-300, -60), "size": 52.0}]



func run(t: Node) -> void:
	_layout(t)
	var world: Node = await t.world()
	t.get_tree().root.size = Vector2i(1280, 720)
	await t._input_frames()
	await _on_foot(t, world)
	await _in_the_hand(t, world)
	await _in_the_sea(t, world)
	await _drawn_ahead(t, world)
	await _at_the_wheel(t, world)
	await _words_beside(t, world)
	await _all_at_once(t, world)
	await _phone_away(t, world)


## Everything a mission at the wheel, and then a race, can have on the screen at the same
## moment: nothing over anything else, nothing off the screen or under the notch, no button too
## small for a finger, on every kind of screen, held either way.
func _all_at_once(t: Node, world: Node) -> void:
	var hud: Node = world.hud
	var card: Control = world.systems["missions"].card
	var district: Node = world.systems["district_name"]
	var board: Control = Board.of(world)
	var by_finger: bool = world.touch.visible
	var route: Node = world.route
	card.set_process(false)
	world.wanted.set_process(false)
	district.set_process(false)
	world.wanted.stars = 3
	world.player.enter_vehicle(t._first_vehicle("base.hatchback"))
	route.mark(Vector3(90, 0, -60))
	for one: Array in HELD:
		world.touch.visible = one[2]
		t.get_tree().root.size = one[0]
		await t._input_frames()
		hud.keep_clear(one[1])
		await t._input_frames()
		var over := []
		for racing: bool in [false, true]:
			board.lines = [["Place", "2 / 6"], ["Lap", "1 / 3"], ["Time", "1:42.6"]] if racing else []
			board.meter = 0.5 if racing else -1.0
			card._task_was = "" if racing else "Take the van to the yard behind the old cannery, and lose whoever follows you."
			card._task.visible = not racing
			card._clock_text.text = "4:35"
			card._clock.visible = not racing
			card._bar.visible = not racing
			card._place()
			GameState.money = 12345678
			hud._on_money_changed(2500000)
			hud._notice_time = 0.0
			hud._notice.modulate.a = 0.0
			hud.show_notice("Saved." if hud.is_small() else "Hauled in. The fine is $450. They kept your weapons. Your pickup is by the station: $300 to have it back.")
			hud.show_subtitle("Mara", "One door, one counter, one vault, and a sergeant's box in the middle of it.")
			district._label.modulate.a = 1.0
			district._say("Causeway Gardens")
			for bar: Control in [hud._health, hud._energy, hud._fuel, hud._armour]:
				bar.modulate.a = 1.0
			await _settled(t)
			hud._corner_time = 3.0
			var there := {"map": world.minimap.get_global_rect(), "way": hud._way.get_global_rect(), "money": hud._corner.get_global_rect(), "stars": hud._stars.get_global_rect(),
				"speed": hud._speed.get_global_rect(), "notice": hud._notice.get_global_rect(), "words": hud._subtitle.get_global_rect()}
			for bar: Control in [hud._health, hud._energy, hud._fuel, hud._armour]:
				there["bar %d" % there.size()] = bar.get_global_rect()
			if district._label.self_modulate.a > 0.0:
				there["name"] = district._label.get_global_rect()
			if racing:
				there["board"] = Rect2(board.global_position + board.box().position, board.box().size)
				there["meter"] = Rect2(board.global_position + board.meter_box().position, board.meter_box().size)
			else:
				if not hud.waiting(card._task):
					there["task"] = card._task.get_global_rect()
				there["clock"] = card._clock.get_global_rect()
				there["share"] = card._bar.get_global_rect()
			if one[2]:
				for i: int in world.touch._arranged():
					var button: Rect2 = world.touch._button_rect(i)
					there["button " + String(world.touch._button(i)["action"])] = button
					if button.size.x / world.touch.Screen.dp(t.get_tree().root) < 43.9:
						over.append("%s only %.0f dp" % [world.touch._button(i)["action"], button.size.x])
			var clear: Rect2 = hud._root.get_global_rect().grow(0.5)
			var names := there.keys()
			for i in names.size():
				if not clear.encloses(there[names[i]]):
					over.append("%s off the screen %s" % [names[i], there[names[i]]])
				for j in i:
					# (Buttons are round.)
					if names[i].begins_with("button") and names[j].begins_with("button"):
						var one_of: Rect2 = there[names[i]]
						var other: Rect2 = there[names[j]]
						if one_of.get_center().distance_to(other.get_center()) < (one_of.size.x + other.size.x) * 0.5:
							over.append("%s on %s" % [names[i], names[j]])
						continue
					if (there[names[i]] as Rect2).grow(-0.5).intersects(there[names[j]]):
						over.append("%s %s over %s %s" % [names[i], there[names[i]], names[j], there[names[j]]])
			if not racing and not there.has("task"):
				# (On the smallest there is no room for what there is to do while somebody speaks.)
				hud._subtitle_time = 0.0
				await _settled(t)
				there.erase("words")
				# (Those that come and go may have gone, or moved up.)
				for passing: Array in [["notice", hud._notice], ["name", district._label], ["clock", card._clock]]:
					there.erase(passing[0])
					if hud._shows(passing[1]) and passing[1].self_modulate.a > 0.0:
						there[passing[0]] = passing[1].get_global_rect()
				var task: Rect2 = card._task.get_global_rect()
				var under := there.keys().filter(func(other: String) -> bool: return (there[other] as Rect2).intersects(task.grow(-0.5))).map(func(other: String) -> String: return "%s %s" % [other, there[other]])
				if hud.waiting(card._task) or card._task.modulate.a < 1.0 or not clear.encloses(task) or not under.is_empty():
					over.append("task %s, waiting %s, once nobody speaks, over %s" % [task, hud.waiting(card._task), under])
				print("  (the task waits for what is said on a screen of %s)" % one[0])
		t.check(over.is_empty(), "on a screen of %s with %s kept clear, %s, everything there can be at once has a place of its own %s" % [one[0], one[1], "by finger" if one[2] else "by keys", over])
	hud.keep_clear(Vector4.ZERO)
	board.clear()
	route.mark(Vector3.INF)
	world.wanted.clear()
	card._task.visible = false
	card._clock.visible = false
	for node: Node in [card, world.wanted, district]:
		node.set_process(true)
	world.player.exit_vehicle()
	world.touch.visible = by_finger
	t.get_tree().root.size = Vector2i(1280, 720)
	await t._input_frames()


## A few pictures more: what comes and goes gets its place between two of them.
func _settled(t: Node) -> void:
	for k in 4:
		await t._input_frames()


## Out and away again with a finger alone, on phones held upright too.
func _phone_away(t: Node, world: Node) -> void:
	var by_finger: bool = world.touch.visible
	world.touch.visible = true
	for screen: Vector2i in [Vector2i(360, 640), Vector2i(390, 844), Vector2i(844, 390)]:
		t.get_tree().root.size = screen
		await t._input_frames()
		var ways := []
		for way: String in ["button", "bar"]:
			world.phone.toggle()
			await t.frames(20)
			if screen.x > screen.y and way == "button":
				world.hud.show_notice("Message from Mara Okonjo")
				await _settled(t)
				t.check(not world.hud._notice.get_global_rect().intersects(world.phone.get_global_rect()) and not world.hud._notice.get_global_rect().intersects(world.minimap.get_global_rect()), "on a screen of %s a notice is not on the phone in your hand (%s, %s)" % [screen, world.hud._notice.get_global_rect(), world.phone.get_global_rect()])
			var button: Rect2 = world.touch._button_rect(_index(world.touch, "phone"))
			var at: Vector2 = button.get_center() if way == "button" else world.phone.get_global_rect().end - Vector2(world.phone.size.x * 0.5, 16)
			if way == "button" and button.size.x == 0.0 and screen.y <= 640:
				world.phone.toggle()  # (no room for it there: the bar has to do)
				continue
			await _finger(t, 0, at, true)
			await _finger(t, 0, at, false)
			ways.append(not world.phone.visible)
			if world.phone.visible:
				world.phone.toggle()
		t.check(not ways.is_empty() and not ways.has(false), "on a screen of %s a finger puts the phone away, by its button and by the bar at its foot %s" % [screen, ways])
	world.touch.visible = by_finger
	t.get_tree().root.size = Vector2i(1280, 720)
	await t._input_frames()


## What somebody says, the speed, the minimap, the name of where you are and the thumb's
## buttons each have a place of their own, with a finger on a phone held either way and without.
func _words_beside(t: Node, world: Node) -> void:
	var hud: Node = world.hud
	var by_finger: bool = world.touch.visible
	var district: Node = world.systems["district_name"]
	world.player.enter_vehicle(t._first_vehicle("base.hatchback"))  # (on foot there is no speed to keep clear of)
	for one: Array in [[Vector2i(844, 390), true], [Vector2i(568, 320), true], [Vector2i(390, 844), true], [Vector2i(1280, 720), true], [Vector2i(1280, 720), false], [Vector2i(844, 390), false]]:
		world.touch.visible = one[1]
		t.get_tree().root.size = one[0]
		await t._input_frames()
		await t.frames(3)
		hud.show_subtitle("Mara", "One door, one counter, one vault, and a sergeant's box in the middle of it.")
		district._say("Causeway Gardens")
		await t.frames(3)
		await _settled(t)
		var words: Rect2 = hud._subtitle.get_global_rect()
		var others: Array = [world.minimap.get_global_rect(), Rect2(hud._speed.global_position, Vector2(hud.SPEED_WIDE, 44))]
		if one[1]:
			others.append_array(world.touch._arranged().values())
		var name_at: Rect2 = district._label.get_global_rect()
		var over := others.filter(func(place: Rect2) -> bool: return place.intersects(words) or place.intersects(name_at))
		if words.intersects(name_at) or not hud._root.get_global_rect().encloses(name_at):
			over.append(name_at)
		t.check(hud._subtitle.visible and words.size.x > 200.0 and hud._root.get_global_rect().encloses(words) and over.is_empty(),
				"on a screen of %s, %s, what is said and the name of where you are are clear of the buttons, the map, the speed and each other (%s, over %s)" % [one[0], "by finger" if one[1] else "by keys", words, over])
	world.player.exit_vehicle()
	world.touch.visible = by_finger
	t.get_tree().root.size = Vector2i(1280, 720)


func _layout(t: Node) -> void:
	for screen: Vector2 in SCREENS:
		var dp := Touch.fit(screen, 1.0)
		var smallest := INF
		var clear := true
		for wheel in [false, true]:
			var asked: Array[Dictionary] = []
			for button: Dictionary in Touch.BUTTONS:
				var now: Dictionary = button.get("wheel", {}) if wheel else button
				if not now.is_empty():
					asked.append(now)
			var all := Rect2(Vector2.ZERO, screen)
			for k in asked.size():
				clear = clear and Touch.arrange(asked, all, dp)[k] == Touch.rect_of(asked[k], all, dp)
			asked.append_array(ADDED)
			var rects := Touch.arrange(asked, all, dp).filter(func(r: Rect2) -> bool: return r.size.x > 0.0)
			clear = clear and rects.size() == Touch.MOST + 1
			for i in rects.size():
				smallest = minf(smallest, rects[i].size.x)
				clear = clear and Rect2(Vector2.ZERO, screen).encloses(rects[i])
				for j in i:
					clear = clear and rects[i].get_center().distance_to(rects[j].get_center()) > (rects[i].size.x + rects[j].size.x) * 0.5
		t.check(clear and smallest >= 44.0, "on a screen of %d by %d dp every button is on it where it should be, what the game's systems add beside them, all apart and no smaller than a finger (%.0f dp)" % [screen.x, screen.y, smallest])


func _index(touch: Control, action: String) -> int:
	return touch.BUTTONS.map(func(b: Dictionary) -> String: return b["action"]).find(action)


func _finger(t: Node, index: int, at: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = at
	event.pressed = down
	Input.parse_input_event(event)
	await t._input_frames()


func _pull(t: Node, index: int, from: Vector2, by: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = from + by
	event.relative = by
	Input.parse_input_event(event)
	await t._input_frames()


func _on_foot(t: Node, world: Node) -> void:
	var touch: Control = world.touch
	var player: CharacterBody3D = world.player
	var use := _index(touch, "interact")
	player.global_position = Vector3(0, 0, 26)  # the middle of a street, nothing within reach
	await t.frames(10)
	t.check(player.focus == null and not touch._shown(use) and touch._shown(_index(touch, "jump")), "with nothing within reach there is no button to use it")
	var cart: Node3D = t._first_item("bayport.hotdog_cart")
	player.global_position = cart.global_position + Vector3(-1.4, 0, 0)
	await t.frames(10)
	t.check(touch._shown(use) and touch._use_icon() == "buy", "by a seller there is, and it says buy")
	t.check(not touch._shown(_index(touch, "drop")), "with empty hands there is nothing to put down")

	var spot := Vector2(200, 500)
	await _finger(t, 0, spot, true)
	await _pull(t, 0, spot, Vector2(0, -60))
	var walking := Input.is_action_pressed("move_forward") and not Input.is_action_pressed("run")
	await _pull(t, 0, spot, Vector2(0, -130))
	t.check(walking and Input.is_action_pressed("run"), "the stick to its rim walks, pulled well past it runs")
	touch.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await t._input_frames()
	t.check(not Input.is_action_pressed("move_forward") and not Input.is_action_pressed("run"), "a call comes in: nobody walks on by themselves")


## A gun makes the button that punches the one that fires, in the same place.
func _in_the_hand(t: Node, world: Node) -> void:
	var touch: Control = world.touch
	world.player.global_position = Vector3(0, 0, 26)  # (nobody within a fist's reach)
	await t.frames(10)
	var armed := [false]
	var punch := _index(touch, "attack")
	var place: Rect2 = touch._button_rect(punch)
	touch.buttons.append({"action": "attack", "icon": "fire", "size": 60.0, "hold": true, "when": func() -> bool: return armed[0]})
	var fire: int = touch.buttons.size() - 1
	var before: bool = touch._shown(punch) and not touch._shown(fire)
	armed[0] = true
	t.check(before and touch._shown(fire) and not touch._shown(punch) and touch._button_rect(fire) == place, "a second button for the same action takes the first one's place while it is there")
	await _finger(t, 2, place.get_center(), true)
	var held := Input.is_action_pressed("attack")
	await _finger(t, 2, place.get_center(), false)
	t.check(held and not Input.is_action_pressed("attack"), "and works in its own way: held for as long as the finger is down")
	touch.buttons.pop_back()


func _in_the_sea(t: Node, world: Node) -> void:
	var touch: Control = world.touch
	var player: CharacterBody3D = world.player
	var ashore := player.global_position
	var at := Vector3(world.world_gen.city_rect.end.x, 0.0, 60.0)
	while world.water.over_ground(at.x, at.z) < 3.0:
		at.x += 5.0
	player.global_position = at
	await t.frames(60)
	t.check(player.swimming and touch._icon(_index(touch, "run")) == "swim" and not touch._shown(_index(touch, "jump")) and not touch._shown(_index(touch, "attack")), "in the sea the button that runs is for swimming, and there is none to jump or punch")
	player.global_position = ashore
	await t.frames(30)


## Cutting a button's sign into triangles takes a phone long, and getting into a car asks for
## half a dozen at once: every one is there before anybody needs it, also under a finger.
func _drawn_ahead(t: Node, world: Node) -> void:
	var touch: Control = world.touch
	var player: CharacterBody3D = world.player
	var calls := 1
	while not touch.make_next() and calls < 500:
		calls += 1
	var there: Dictionary = Touch._kept.duplicate()
	var shown := {}
	player.enter_vehicle(t._first_vehicle("base.hatchback"))
	await t._input_frames()
	await t.frames(Touch.LOOK_EVERY * 2)
	for i: int in touch._arranged().keys():
		if touch._button(i)["action"] in ["move_forward", "move_back", "handbrake"]:
			await _finger(t, 3, touch._button_rect(i).get_center(), true)
			shown[touch._icon(i)] = touch._faces.size()
			await _finger(t, 3, touch._button_rect(i).get_center(), false)
	player.exit_vehicle()
	await t.frames(10)
	var late := Touch._kept.keys().filter(func(face: Array) -> bool: return not there.has(face))
	t.check(calls < 500 and shown.size() == 3 and shown.values().min() >= 5 and late.is_empty(),
			"the buttons at the wheel were drawn before you got in, pressed ones too (%d drawn ahead; %s; late: %s)" % [there.size(), shown, late])


func _at_the_wheel(t: Node, world: Node) -> void:
	var touch: Control = world.touch
	var player: CharacterBody3D = world.player
	var car: Node3D = t._first_vehicle("base.hatchback")
	player.enter_vehicle(car)
	await t._input_frames()
	t.check(touch._shown(_index(touch, "interact")) and touch._icon(_index(touch, "cycle")) == "horn", "at the wheel there is a way out and a horn")
	var pedal: Vector2 = touch._button_rect(_index(touch, "run")).get_center()
	var spot := Vector2(200, 500)
	await _finger(t, 1, pedal, true)
	var pushed := Input.get_action_strength("move_forward")
	await _finger(t, 0, spot, true)
	await _pull(t, 0, spot, Vector2(50, 12))
	t.check(pushed == 1.0 and Input.get_action_strength("move_forward") == 1.0 and Input.is_action_pressed("move_right"), "one thumb on the pedal and the other steering: both count")
	await _finger(t, 1, pedal, false)
	t.check(not Input.is_action_pressed("move_forward") and Input.is_action_pressed("move_right"), "off the pedal it no longer drives, and still steers")
	await _finger(t, 0, spot, false)
	t.check(not Input.is_action_pressed("move_right"), "and with both thumbs up it goes straight")
	player.exit_vehicle()
