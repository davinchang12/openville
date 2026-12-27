extends RefCounted
## What there is of the game besides playing it: the title, the pause, the settings and the
## player's own keys (core/menu.gd, core/settings.gd, core/input_setup.gd), worked the way a
## player works them: with keys, a pad and a finger.

const Settings := preload("res://core/settings.gd")
const InputSetup := preload("res://core/input_setup.gd")
const SaveFile := preload("res://core/save_file.gd")

var _t: Node
var _world: Node
var _menu: Node


func run(t: Node) -> void:
	_t = t
	var folder := SaveFile.folder
	var kept_at := GameState.save_path
	SaveFile.folder = "user://saves/front_%d" % OS.get_process_id()
	_choices()
	_own_keys()
	_world = await t.world()
	_menu = _world.systems["menu"]
	t.get_tree().root.size = Vector2i(1280, 720)
	await t._input_frames()
	t.check(not _menu.is_open(), "a world stood in someone else's scene has no title in front of it")
	await _title()
	await _paused()
	await _by_the_pad()
	await _by_the_finger()
	await _new_key()
	await _in_other_words()
	await _looked_about()
	for slot in SaveFile.SLOTS + 1:
		SaveFile.remove(SaveFile.path(slot))
	DirAccess.remove_absolute(SaveFile.folder)
	Settings.forget("choices")
	Settings.forget("controls")
	Settings.apply()
	SaveFile.folder = folder
	GameState.save_path = kept_at


# --- Without a world ----------------------------------------------------------------------

func _choices() -> void:
	Settings.choose("music", 0.5)
	Settings.choose("effects", 0.0)
	Settings.again()  # (as the next time the game is started)
	var music := AudioServer.get_bus_index("Music")
	var effects := AudioServer.get_bus_index("Effects")
	_t.check(Settings.value("music") == 0.5 and Settings.value("effects") == 0.0, "how loud things are is kept from one time to the next")
	_t.check(music > 0 and AudioServer.get_bus_volume_db(music) < -6.0 and not AudioServer.is_bus_mute(music) and AudioServer.is_bus_mute(effects), "each kind of sound has a bus: the music softer, the city silent")
	var horn := Audio.loop_player("sounds/engine_car.wav")
	_t.check(horn.bus == &"Effects", "what the city sounds like goes through the city's")
	horn.free()
	Settings.keep("choices", "music", "loud")
	Settings.keep("choices", "language", 7)
	Settings.keep("choices", "touch_size", 900.0)
	_t.check(Settings.value("music") == 1.0 and Settings.value("language") == "auto" and is_equal_approx(Settings.value("touch_size"), 1.4), "nonsense in the file counts as nothing chosen, too much as the most there is")
	Settings.forget("choices")
	Settings.apply()
	_t.check(not AudioServer.is_bus_mute(effects), "and with nothing chosen everything is heard")


func _own_keys() -> void:
	InputSetup.ensure_actions()
	var in_the_way := []
	var nameless := []
	for action: String in InputSetup.WHEN:
		if not InputSetup.in_the_way(action).is_empty():
			in_the_way.append(action)
		for language in Content.languages():
			if not Content.strings[language].has("control_" + action):
				nameless.append("%s (%s)" % [action, language])
	_t.check(in_the_way.is_empty(), "to begin with no two actions are on one key while both are possible %s" % [in_the_way])
	_t.check(nameless.is_empty(), "every action that can be moved has a name in every language %s" % [nameless])
	for row in Settings.ROWS:
		for language in Content.languages():
			for name: String in ["set_" + row["key"]] + (Settings.options(row).map(func(one: String) -> String: return row["key"] + "_" + one) if row["kind"] == "choice" else []):
				if not Content.strings[language].has(name):
					nameless.append("%s (%s)" % [name, language])
	_t.check(nameless.is_empty(), "and so has every setting, and everything it can be %s" % [nameless])

	InputSetup.bind("interact", "key:%d" % KEY_R)
	var now := _key(KEY_R)
	_t.check(now.is_action("interact") and not _key(KEY_E).is_action("interact") and InputSetup.codes("interact", "pad") == ["pad:%d" % JOY_BUTTON_X], "an action put on another key is on that, no longer on the old one, and where it was on the pad")
	_t.check(InputSetup.in_the_way("interact") == ["reload", "radio"] and InputSetup.in_the_way("reload") == ["interact"], "and is said to be in the way of what was there (%s)" % [InputSetup.in_the_way("interact")])
	Settings.again()
	InputMap.erase_action("save_game")
	InputSetup.ensure_actions()
	_t.check(_key(KEY_R).is_action("interact"), "it is still there the next time")
	InputSetup.reset()
	_t.check(_key(KEY_E).is_action("interact") and not _key(KEY_R).is_action("interact") and InputSetup.in_the_way("interact").is_empty(), "and one line puts everything back")


# --- With what a player has in their hands ------------------------------------------------

func _key(code: Key, down := true) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	return event


func _tap_key(code: Key) -> void:
	for down in [true, false]:
		Input.parse_input_event(_key(code, down))
	await _t._input_frames()


func _tap_pad(button: JoyButton) -> void:
	for down in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		Input.parse_input_event(event)
	await _t._input_frames()


## `at`: where on the screen as things are laid out on it.
func _tap(at: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = _t.get_tree().root.get_final_transform() * at
		event.pressed = down
		Input.parse_input_event(event)
	await _t._input_frames()


func _line(text: String) -> Control:
	for line: Control in _menu._list.get_children():
		if line.row.get("text", "") == Content.t(text):
			return line
	return null


func _on() -> String:
	var line: Control = _t.get_viewport().gui_get_focus_owner()
	return line.row.get("text", "") if line else ""


## Until the menu has let you into the game, or out of it.
func _until(page: String) -> bool:
	for i in 300:
		if _menu.page() == page and _menu.is_open() == (page != ""):
			return true
		await _t.get_tree().process_frame
	return false


# --- With one -----------------------------------------------------------------------------

func _title() -> void:
	GameState.earn(5000)
	_world.player.global_position = Vector3(60, 0, 40)
	_menu.open_title()
	await _t._input_frames()
	var clock: float = _world.day_night.time_of_day
	var cars := _cars()
	await _t.frames(40)
	_t.check(_menu.page() == "title" and not _world.hud.visible and not _world.player.visible and _t.get_viewport().get_camera_3d() == _menu._eye, "the title is over the city, seen from its own place, with nothing of the game on it")
	_t.check(_cars() != cars and _world.day_night.time_of_day == clock, "the city goes on behind it, at one hour of the day")
	_t.check(_line("menu_continue") == null and _line("menu_load_game") == null and _on() == Content.t("menu_new_game"), "with nothing saved there is nothing to carry on with: you are on New game")
	await _tap_key(KEY_ENTER)
	var fresh := GameState.money
	_t.check(await _until("") and _world.hud.visible and _world.player.visible and GameState.money == int(Content.regions[GameState.region_id].get("start_money", fresh)) and GameState.money < 5000, "Enter, and you are in a new game")
	_t.check(_t.get_viewport().get_camera_3d() == _world.camera_rig._camera and _world.systems["saving"].slot == 1, "behind yourself, in the first free slot")


func _cars() -> Vector3:
	var sum := Vector3.ZERO
	for car: Node3D in _t.get_tree().get_nodes_in_group("traffic"):
		sum += car.global_position
	return sum


func _paused() -> void:
	await _t.frames(30)
	Input.action_press("move_forward")
	await _t.frames(20)
	await _tap_key(KEY_ESCAPE)
	var cars := _cars()
	var clock: float = _world.day_night.time_of_day
	var you: Vector3 = _world.player.global_position
	await _t.frames(30)
	_t.check(_menu.page() == "pause" and _cars() == cars and _world.day_night.time_of_day == clock and _world.player.global_position == you, "Esc, and everything stands still: you, the traffic and the clock")
	await _tap_key(KEY_DOWN)
	_t.check(_on() == Content.t("menu_save_game"), "the arrows go from line to line (%s)" % _on())
	await _tap_key(KEY_ENTER)
	_t.check(_menu.page() == "save" and _menu._list.get_child_count() == SaveFile.SLOTS, "Enter opens the one you are on: a card for every slot")
	await _tap_key(KEY_ENTER)
	var card: Dictionary = _menu.Saving.card(1)
	_t.check(_menu.page() == "pause" and card["state"] == "fine" and card["place"] != "" and card["when"] != "", "and the game is saved in the first, with where and when on its card (%s, %s)" % [card["place"], card["when"]])
	await _tap_key(KEY_ESCAPE)
	await _t.frames(30)
	_t.check(not _menu.is_open() and _cars() != cars and _world.day_night.time_of_day != clock and not Input.is_action_pressed("move_forward"), "Esc again and it all goes on, with nothing held down that was before")


func _by_the_pad() -> void:
	await _tap_pad(JOY_BUTTON_START)
	var opened: String = _menu.page()
	await _tap_pad(JOY_BUTTON_DPAD_DOWN)
	await _tap_pad(JOY_BUTTON_DPAD_DOWN)
	await _tap_pad(JOY_BUTTON_DPAD_DOWN)
	await _tap_pad(JOY_BUTTON_DPAD_DOWN)
	await _tap_pad(JOY_BUTTON_A)
	var settings: String = _menu.page()
	await _tap_pad(JOY_BUTTON_RIGHT_SHOULDER)
	var tab: String = _menu._tab
	await _tap_pad(JOY_BUTTON_DPAD_LEFT)
	var softer: float = Settings.value("master")
	await _tap_pad(JOY_BUTTON_B)
	var back: String = _on()
	await _tap_pad(JOY_BUTTON_START)
	_t.check(opened == "pause" and settings == "settings" and tab == "sound" and is_equal_approx(softer, 0.9) and back == Content.t("menu_settings") and not _menu.is_open(),
			"a pad alone pauses, turns the sound down a step, goes back to the line it came from and plays on (%s)" % [[opened, settings, tab, softer, back]])


func _by_the_finger() -> void:
	var touch: Control = _world.touch
	touch.visible = true
	await _t._input_frames()
	var button: int = touch.buttons.map(func(b: Dictionary) -> String: return b["action"]).find("menu")
	await _tap(touch._button_rect(button).get_center())
	var opened: String = _menu.page()
	await _t.frames(20)
	await _tap(_line("menu_settings").get_global_rect().get_center())
	var settings: String = _menu.page()
	await _t.frames(20)
	await _tap(_menu._heads["tabs"].get_child(0).get_global_rect().get_center())
	await _t.frames(20)
	_t.check(_line("set_touch_size") != null and Settings.row_of("touch_size")["touch"], "who plays with a finger can choose how big its buttons are")
	await _tap(_menu._heads["back"].get_global_rect().get_center())
	await _t.frames(20)
	await _tap(_line("menu_resume").get_global_rect().get_center())
	_t.check(opened == "pause" and settings == "settings" and not _menu.is_open(), "a finger alone pauses, looks at the settings, goes back and plays on (%s)" % [[opened, settings, _menu.page()]])
	var whole := Vector2(touch.get_viewport_rect().size)
	var off := []
	for screen: Vector2i in [Vector2i(360, 800), Vector2i(844, 390), Vector2i(1280, 720)]:
		_t.get_tree().root.size = screen
		_menu.open_title()
		for page: String in ["title", "settings", "load", "ask"]:
			if page == "ask":
				_menu._ask("ask_title", "menu_to_title", _menu.back)
			elif page != "title":
				_menu._go_to(page)
			await _t.frames(20)
			whole = touch.get_viewport_rect().size
			var parts: Array = _menu._heads.values() + [_menu._scroll]
			for k in parts.size():
				if not Rect2(Vector2.ZERO, whole).grow(1.0).encloses(parts[k].get_global_rect()):
					off.append("%s at %s: %s" % [page, screen, parts[k].get_global_rect()])
				for j in k:
					if not parts[j].get_global_rect().grow(-1.0).intersects(parts[k].get_global_rect()):
						continue
					off.append("%s at %s: %d on %d" % [page, screen, j, k])
	_t.check(off.is_empty(), "every page is on the screen whole, nothing on it over anything else, upright, sideways and on a laptop %s" % [off])
	_menu._play(func() -> void: _world.apply({}))
	await _until("")
	touch.visible = false
	await _dark_for_two()


## Put down somewhere else while the dark after the title lasts: it gets light when both are done.
func _dark_for_two() -> void:
	while _menu._busy:
		await _t.frames(1)
	_menu._dark = 1
	await _menu._through_the_dark(func() -> void: pass)
	await _t.frames(40)
	var stayed: Array = [_menu._veil.color.a, _world.city.get("unseen")]
	_menu._dark = 0
	_menu._seen_again()
	_menu._get_light()
	await _t.frames(60)
	_t.check(stayed == [1.0, true] and _menu._veil.color.a < 0.05 and _world.city.get("unseen") == false, "it stays dark for whoever is put down elsewhere meanwhile, and gets light after that (%s, %.2f)" % [stayed, _menu._veil.color.a])


## An action put on a key of the player's own, on the page for it.
func _new_key() -> void:
	await _tap_key(KEY_H)
	_t.check(_menu.page() == "settings" and _menu._tab == "controls", "H shows what every key does")
	_line("control_drop").grab_focus()
	await _tap_key(KEY_ENTER)
	await _tap_key(KEY_E)
	_t.check(InputSetup.codes("drop", "desk") == ["key:%d" % KEY_E] and _line("control_drop").row.get("warn", false) and _line("control_interact").row.get("warn", false), "Enter and then a key puts the action there, and both that now share it say so")
	_line("control_drop").grab_focus()
	await _tap_key(KEY_ENTER)
	await _tap_key(KEY_ESCAPE)
	_t.check(_menu.page() == "settings" and InputSetup.codes("drop", "desk") == ["key:%d" % KEY_E], "Esc while it waits leaves it where it is")
	_line("keys_reset").grab_focus()
	await _tap_key(KEY_ENTER)
	_t.check(InputSetup.codes("drop", "desk") == ["key:%d" % KEY_G] and not _line("control_drop").row.get("warn", false), "and the last line puts them all back")
	_menu.resume()


## Another language, while you play.
func _in_other_words() -> void:
	Settings.choose("language", "en")
	var sign := Label3D.new()
	_world.add_child(sign)
	Content.write(sign, "shop_closed")
	var before := sign.text
	_menu.pause()
	_menu._tab = "game"
	_menu._go_to("settings")
	await _t._input_frames()
	_line("set_language").grab_focus()
	await _tap_key(KEY_RIGHT)
	_t.check(Content.language == "id" and before == "CLOSED" and sign.text == "TUTUP" and _line("set_language").row["text"] == "Bahasa", "a press to the right and the game speaks Indonesian: the page you are on, and the signs in the street (%s)" % sign.text)
	Settings.forget("choices")
	Settings.apply()
	sign.queue_free()
	_menu.resume()


## The right stick, at the player's own speed and the right way round for them.
func _looked_about() -> void:
	var rig: Node3D = _world.camera_rig
	var turned := []
	for speed: float in [1.0, 2.0]:
		Settings.choose("look_speed", speed)
		rig.yaw = 0.0
		rig.pitch = -0.3
		Input.action_press("look_right")
		Input.action_press("look_up")
		await _t.frames(20)
		Input.action_release("look_right")
		Input.action_release("look_up")
		turned.append(-rig.yaw)
		turned.append(rig.pitch + 0.3)
	_t.check(turned[0] > 0.2 and turned[1] > 0.0 and turned[2] > turned[0] * 1.5, "the right stick turns the camera and lifts it, twice as fast for who wants that %s" % [turned])
	Settings.choose("look_speed", 1.0)
	Settings.choose("look_invert", true)
	rig.pitch = -0.3
	Input.action_press("look_up")
	await _t.frames(10)
	Input.action_release("look_up")
	_t.check(rig.pitch < -0.3, "and the other way up for who is used to that")
