extends RefCounted
## The helicopter as you fly it (core/helicopter.gd): from its pad, by the same actions a
## keyboard, a pad and a touch screen send.

const Description := preload("res://core/description.gd")
const Touch := preload("res://core/touch_controls.gd")

var t: Node
var main: Node
var player: Node3D
var craft: Node3D


func run(p_t: Node) -> void:
	t = p_t
	main = await t.world()
	player = main.player
	main.wanted._backup_check = INF
	for one in t.get_tree().get_nodes_in_group("vehicle"):
		if one.key == "helipad:0":
			craft = one
	t.check(craft != null and not main.landmark("helipad").is_empty(), "a helicopter stands on a pad, and the map shows where")
	if craft == null:
		return
	player.global_position = craft.global_position + Vector3(2.5, 0.5, 0)
	main.camera_rig.snap_to_target()
	await t.frames(60)
	t.check(craft.landed and craft.spin == 0.0 and absf(craft.global_position.y - craft.home.origin.y) < 0.15, "it stands on its skids where it was put, its rotor still (%.2f m off)" % (craft.global_position.y - craft.home.origin.y))
	t.quickly()
	await _by_touch()
	await _takes_off()
	await _hovers()
	await _flies()
	await _turns()
	await _lands()
	await _saved()
	await _saved_in_the_air()
	await _hits_a_wall()
	await _in_the_sea()
	_let_go()


func _let_go() -> void:
	for action: String in ["rise", "sink", "move_forward", "move_back", "move_left", "move_right"]:
		Input.action_release(action)


## Holds these actions for so many seconds, and nothing else.
func _hold(actions: Array, seconds: float) -> void:
	_let_go()
	for action: String in actions:
		Input.action_press(action)
	await t.frames(int(seconds * 60.0))


func _over_ground() -> float:
	return craft.global_position.y - main.surface_at(craft.global_position.x, craft.global_position.z).y


func _pace() -> float:
	return Vector2(craft.velocity.x, craft.velocity.z).length()


func _by_touch() -> void:
	var up := -1
	var down := -1
	for i in main.touch.buttons.size():
		match main.touch.buttons[i]["action"]:
			"rise": up = i
			"sink": down = i
	var before: bool = main.touch._shown(up) or main.touch._shown(down)
	player.enter_vehicle(craft)
	await t._input_frames()
	t.check(not before and main.touch._shown(up) and main.touch._shown(down), "at its controls a touch screen has a button for up and one for down, and not before")
	for action: String in ["rise", "sink"]:
		var events := InputMap.action_get_events(action)
		t.check(events.any(func(e: InputEvent) -> bool: return e is InputEventKey) and events.any(func(e: InputEvent) -> bool: return e is InputEventJoypadMotion or e is InputEventJoypadButton), "'%s' is on the keyboard and on a pad" % action)


func _takes_off() -> void:
	await _hold(["rise"], 1.0)
	var at_first := _over_ground()
	var turning: float = craft.spin
	await _hold(["rise"], 6.0)
	t.check(at_first < 0.3 and turning > 0.1 and turning < 0.85 and craft.spin == 1.0 and _over_ground() > 12.0 and not craft.wrecked, "the rotor winds up before it lifts (%.1f m up and %.0f %% after a second), then it climbs (%.0f m)" % [at_first, turning * 100.0, _over_ground()])


func _hovers() -> void:
	await _hold([], 2.0)
	var from := craft.global_position
	await _hold([], 4.0)
	t.check(absf(craft.global_position.y - from.y) < 1.5 and Vector2(craft.global_position.x - from.x, craft.global_position.z - from.z).length() < 1.5, "hands off, it hangs where it is (%.1f m in 4 s)" % craft.global_position.distance_to(from))


func _flies() -> void:
	await _hold(["rise"], 5.0)
	await _hold(["move_forward"], 1.0)
	var soon := _pace()
	var nose: float = craft.lean.x
	await _hold(["move_forward"], 9.0)
	var fast := _pace()
	var level: float = craft.velocity.y
	await _hold([], 1.0)
	var on := _pace()
	await _hold([], 10.0)
	t.check(nose > 0.15 and soon > 1.0 and soon < 8.0 and fast > 30.0 and fast < 46.0 and absf(level) < 3.0, "nose down it gathers way: %.0f m/s after a second, %.0f after ten, and holds its height (%.1f m/s)" % [soon, fast, level])
	t.check(on > fast * 0.6 and _pace() < 3.0, "let go, it carries on (%.0f m/s a second later) and slows to a hover (%.1f)" % [on, _pace()])


func _turns() -> void:
	await _hold(["move_forward"], 5.0)
	var way: float = craft.rotation.y
	await _hold(["move_forward", "move_left"], 1.5)
	var bank: float = craft.lean.y
	var turned := wrapf(craft.rotation.y - way, -PI, PI)
	var aside := absf(craft.global_basis.x.dot(craft.velocity))
	t.check(turned > 0.4 and absf(bank) > 0.15 and aside < _pace() * 0.35, "turning at speed it banks (%.0f degrees) and goes round (%.0f degrees in 1.5 s), sliding little (%.1f of %.0f m/s)" % [rad_to_deg(bank), rad_to_deg(turned), aside, _pace()])
	await _hold([], 8.0)


## Back over its pad, and down.
func _lands() -> void:
	craft.global_position = craft.home.origin + Vector3.UP * 25.0
	craft.velocity = Vector3.ZERO
	main.camera_rig.snap_to_target()
	var whole: float = craft.health
	var hardest := 0.0
	_let_go()
	Input.action_press("sink")
	var seconds := INF
	for step in 60 * 20:
		await t.frames(1)
		if craft.landed:
			seconds = step / 60.0
			break
		hardest = -craft.velocity.y
	await _hold([], 1.0)
	t.check(seconds < 12.0 and hardest < 3.0 and craft.health == whole and craft.landed, "sinking all the way it settles on the pad (%.1f m/s at the last) and is unhurt, after %.0f s" % [hardest, seconds])
	player.exit_vehicle()
	await t.frames(60 * 8)
	t.check(player.vehicle == null and craft.spin == 0.0 and player.is_on_floor() and GameState.health > 99.0, "you get out, and the rotor runs down")


func _saved() -> void:
	craft.global_position += Vector3(4, 0, 0)
	await t.frames(5)
	var at := craft.global_position
	main.save_game()
	main.load_game()
	await t.frames(30)
	craft = null
	for one in t.get_tree().get_nodes_in_group("vehicle"):
		if one.key == "helipad:0" and not one.is_queued_for_deletion():
			craft = one
	t.check(craft != null and craft.global_position.distance_to(at) < 0.5, "a save keeps it where you left it (%s)" % ["gone" if craft == null else "%.2f m off" % craft.global_position.distance_to(at)])


func _saved_in_the_air() -> void:
	player.enter_vehicle(craft)
	craft.spin = 1.0
	craft.global_position.y += 30.0
	craft.velocity = Vector3.ZERO
	await t.frames(5)
	main.save_game()
	main.load_game()
	for one in t.get_tree().get_nodes_in_group("vehicle"):
		if one.key == "helipad:0" and not one.is_queued_for_deletion():
			craft = one
	var from: float = craft.global_position.y
	await t.frames(120)
	t.check(player.vehicle == craft and absf(craft.global_position.y - from) < 3.0 and not craft.wrecked, "saved in the air, it is flying when you come back (%.1f m lower)" % (from - craft.global_position.y))
	player.exit_vehicle()
	player.get_up()
	GameState.health = GameState.MAX_HEALTH


## Straight at the front of a building.
func _hits_a_wall() -> void:
	player.enter_vehicle(craft)
	craft.spin = 1.0
	# West along a street, into the first block's side: 8 m up.
	craft.global_position = Vector3(26, 9.0, 0)
	craft.rotation.y = PI
	craft.velocity = Vector3(0, 0, 18)
	main.camera_rig.snap_to_target()
	await t.frames(2)
	var whole: float = craft.health
	Input.action_press("move_forward")
	await t.frames(90)
	_let_go()
	t.check(craft.health < whole - 20.0 and craft.global_position.z < 20.0, "flown into a building it is badly hurt and does not go through (%.0f of %.0f left, at %s)" % [craft.health, whole, craft.global_position])


func _in_the_sea() -> void:
	craft.repair()
	var gen: RefCounted = main.world_gen
	var bridge: Vector3 = t._bridge_middle(gen.roads)
	craft.spin = 1.0
	craft.global_position = Vector3(bridge.x, gen.sea_level + 6.0, bridge.z) + Vector3(20, 0, 20)
	craft.velocity = Vector3.ZERO
	if player.vehicle != craft:
		player.enter_vehicle(craft)
	main.camera_rig.snap_to_target()
	await _hold(["sink"], 8.0)
	_let_go()
	t.check(gen.height(craft.global_position.x, craft.global_position.z) < gen.sea_level - 1.0 and craft.sunk and player.vehicle == null, "set down on the water it is lost, and you swim (%s, sunk: %s)" % [craft.global_position, craft.sunk])
