extends RefCounted
## How a system hangs on the world (core/systems.gd): started, saved, restored, and given a
## step of the player's and a button on a touch screen. (core/systems.gd's own are checked in
## their own parts; here there is one made up for it.)

const Systems := preload("res://core/systems.gd")



func run(t: Node) -> void:
	var main: Node = await t.world()
	var started := Systems.start(main, {"made_up": "res://tests/made_system.gd"})
	var made: Node = started["made_up"]
	t.check(made.world == main and made.is_inside_tree(), "a system is in the world and has been given it")

	made.count = 3
	var kept: Dictionary = JSON.parse_string(JSON.stringify(Systems.save(started)))
	made.count = 9
	Systems.restore(started, kept)
	t.check(made.count == 3, "what a system saves it gets back (%d)" % made.count)
	Systems.restore(started, {})
	t.check(made.count == 0, "a save from before there was such a system starts it afresh")
	t.check(Systems.save(started).is_empty(), "a system with nothing to keep is not in the save")

	var player: Node3D = main.player
	player.movers.append(made)
	made.lift = true
	var from := player.global_position
	await t.frames(10)
	t.check(player.global_position.y > from.y + 0.5, "a system can move the player in its own way (%.2f m up)" % (player.global_position.y - from.y))
	made.lift = false
	await t.frames(60)
	t.check(player.is_on_floor(), "and gives them back to their feet")

	var touch: Control = main.touch
	touch.visible = true
	touch.buttons.append({"action": "crouch", "icon": "slower", "at": Vector2(-300, -60), "size": 50.0, "when": func() -> bool: return made.offers})
	var i: int = touch.buttons.size() - 1
	t.check(not touch._shown(i), "its touch button is not there while it has nothing to offer")
	made.offers = true
	t.check(touch._shown(i) and touch._button_rect(i).size.x > 0.0, "and is when it has")

	for action: String in ["aim", "reload", "next_weapon", "crouch", "cover", "ability", "look_behind", "view", "radio", "menu"]:
		var pad := InputMap.action_get_events(action).any(func(e: InputEvent) -> bool: return e is InputEventJoypadButton or e is InputEventJoypadMotion)
		var desk := InputMap.action_get_events(action).any(func(e: InputEvent) -> bool: return e is InputEventKey or e is InputEventMouseButton)
		t.check(pad and desk, "%s is on a keyboard or mouse and on a pad" % action)
