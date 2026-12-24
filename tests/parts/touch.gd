extends RefCounted
## core/touch_controls.gd: buttons a thumb can hit on any screen, the ones that mean
## something just now, and the actions they send.

const Touch := preload("res://core/touch_controls.gd")

## Window (dp), as a phone, a small old phone, a tablet and a phone held upright have it.
const SCREENS := [Vector2(844, 390), Vector2(568, 320), Vector2(1024, 768), Vector2(390, 844), Vector2(360, 800), Vector2(1280, 720)]
## What the game's systems add to them, as many as could ever be there at once, all but one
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
	await _at_the_wheel(t, world)
	await _words_beside(t, world)


## What somebody says, the speed, the minimap, the name of where you are and the thumb's
## buttons each have a place of their own, with a finger on a phone held either way and without.
func _words_beside(t: Node, world: Node) -> void:
	var hud: Node = world.hud
	var by_finger: bool = world.touch.visible
	var district: Node = world.systems["district_name"]
	for one: Array in [[Vector2i(844, 390), true], [Vector2i(568, 320), true], [Vector2i(390, 844), true], [Vector2i(1280, 720), true], [Vector2i(1280, 720), false], [Vector2i(844, 390), false]]:
		world.touch.visible = one[1]
		t.get_tree().root.size = one[0]
		await t._input_frames()
		await t.frames(3)
		hud.show_subtitle("Mara", "One door, one counter, one vault, and a sergeant's box in the middle of it.")
		district._say("Causeway Gardens")
		await t.frames(3)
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
