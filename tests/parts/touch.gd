extends RefCounted
## core/touch_controls.gd: buttons a thumb can hit on any screen, the ones that mean
## something just now, and the actions they send.

const Touch := preload("res://core/touch_controls.gd")

## Window (dp), as a phone, a small old phone, a tablet and a phone held upright have it.
const SCREENS := [Vector2(844, 390), Vector2(568, 320), Vector2(1024, 768), Vector2(390, 844), Vector2(1280, 720)]


func run(t: Node) -> void:
	_layout(t)
	var world: Node = await t.world()
	t.get_tree().root.size = Vector2i(1280, 720)
	await t._input_frames()
	await _on_foot(t, world)
	await _at_the_wheel(t, world)


func _layout(t: Node) -> void:
	for screen: Vector2 in SCREENS:
		var dp := Touch.fit(screen, 1.0)
		var smallest := INF
		var clear := true
		for wheel in [false, true]:
			var rects: Array[Rect2] = []
			for button: Dictionary in Touch.BUTTONS:
				var now: Dictionary = button.get("wheel", {}) if wheel else button
				if not now.is_empty():
					rects.append(Touch.rect_of(now, screen, dp))
			for i in rects.size():
				smallest = minf(smallest, rects[i].size.x)
				clear = clear and Rect2(Vector2.ZERO, screen).encloses(rects[i])
				for j in i:
					clear = clear and rects[i].get_center().distance_to(rects[j].get_center()) > (rects[i].size.x + rects[j].size.x) * 0.5
		t.check(clear and smallest >= 44.0, "on a screen of %d by %d dp every button is on it, apart from the others and no smaller than a finger (%.0f dp)" % [screen.x, screen.y, smallest])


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
