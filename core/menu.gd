extends CanvasLayer
## Everything there is of the game besides playing it: the title over the living city, the
## pause, saved games and settings. One page at a time (PAGES), each a heading and lines
## (core/menu_row.gd); pages lie on each other, and back is always the one before.
##
## The title opens by itself where the world is what the program was started with, which is
## a player. A test or a picture stands the world in a scene of its own and has none, unless
## it asks (`open_title`).

const Style := preload("res://core/ui_style.gd")
const Screen := preload("res://core/screen.gd")
const Settings := preload("res://core/settings.gd")
const InputSetup := preload("res://core/input_setup.gd")
const SaveFile := preload("res://core/save_file.gd")
const Saving := preload("res://core/saving.gd")
const Row := preload("res://core/menu_row.gd")
const Card := preload("res://core/menu_card.gd")
const Wordmark := preload("res://core/wordmark.gd")
const CityBuilder := preload("res://core/city_builder.gd")

## lines  the function that says what is on it
## wide   how wide it may get
## shade  how much of the game is still seen behind it: 0 all, 1 nothing
const PAGES := {
	"title": {"lines": "_title_lines", "wide": 460.0, "shade": 0.0},
	"pause": {"lines": "_pause_lines", "wide": 460.0, "shade": 0.48},
	"progress": {"lines": "_progress_lines", "wide": 620.0, "shade": 0.8},
	"load": {"lines": "_card_lines", "wide": 1040.0, "shade": 0.8, "cards": true},
	"save": {"lines": "_card_lines", "wide": 1040.0, "shade": 0.8, "cards": true},
	"new": {"lines": "_card_lines", "wide": 1040.0, "shade": 0.8, "cards": true},
	"settings": {"lines": "_settings_lines", "wide": 760.0, "shade": 0.8},
	"ask": {"lines": "_ask_lines", "wide": 560.0, "shade": 0.8},
}
const CARD_WIDTH := 210.0
## The hour the title is at: the sun just over the hills behind the city.
const TITLE_HOUR := 18.15
## How long it waits for the key an action is to go on (s).
const WAITS := 6.0
## How long it may stay dark for the street you come out in (ms).
const LONGEST_DARK := 4000
## And after the title, for all that would be felt in the first minute: whoever stayed there for some
## seconds has it by then, and waits for none of it.
const LONGEST_AFTER_TITLE := 6000
## How long it takes to get dark (s).
const GETS_DARK := 0.25
## A device that makes fewer pictures a second than that builds in long ones while it is dark because you
## were put down elsewhere. (Any other has the street in half a second as it is, with none of them late.)
const IN_LONG_ONES_BELOW := 40.0

var _world: Node
var _shade: Control
var _page: Control
var _list: Container
var _scroll: ScrollContainer
var _heads: Dictionary = {}  # "mark", "head", "under", "back", "tabs": what of them the page has
var _veil: ColorRect
## Pages open, the one you see last: {"name", "at" (the line you were on)} and, for "ask",
## what is asked.
var _open: Array[Dictionary] = []
var _tab: String = Settings.PAGES[0]
var _by := "keys"  # "finger", "mouse", "keys" or "pad": what was used last
var _busy := false  # the screen is dark between two places
var _light: Tween  # it gets light again
var _dark := 0  # or because you have been put down somewhere: how many times over
var _picture: Image  # the game as it was when you paused
var _mouse_was_ours := false
var _taking := {}  # an action waiting for its new key: {"action", "left"}
var _eye: Camera3D
var _drift := 0.0
var _coming: Tween  # the page, in from the side
var _settling := false  # you are put on a line, you did not go there


func setup(world: Node) -> void:
	_world = world
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_shade = _full(Control.new(), self)
	_shade.mouse_filter = Control.MOUSE_FILTER_STOP  # (nothing under a menu is for the pointer)
	_shade.draw.connect(_draw_shade)
	_page = _full(Control.new(), self)
	_page.theme = Style.theme()
	_page.resized.connect(_lay_out)
	_veil = _full(ColorRect.new(), self)
	_veil.color = Color(Style.DUSK, 0.0)
	_shade.visible = false
	_page.visible = false
	get_tree().root.size_changed.connect(_fit)
	_fit()
	if DisplayServer.is_touchscreen_available():
		_by = "finger"
		Row.by_finger = true
	if get_tree().current_scene == world:
		world.ready.connect(func() -> void:
			world.untouched = world.laid_out()
			open_title(), CONNECT_ONE_SHOT)


func _full(made: Control, into: Node) -> Control:
	made.set_anchors_preset(Control.PRESET_FULL_RECT)
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	into.add_child(made)
	return made


## Clear of the notch and the round corners, as the hud is.
func _fit() -> void:
	var clear := Screen.margins(get_tree().root)
	_page.offset_left = clear.x
	_page.offset_top = clear.y
	_page.offset_right = -clear.z
	_page.offset_bottom = -clear.w


## A menu has the screen: nothing that is pressed is for the game.
func is_open() -> bool:
	return _busy or not _open.is_empty()


## Somebody plays: no menu has the screen, and it is not dark.
func is_played() -> bool:
	return not is_open() and _dark == 0


## The page you see, "" while you play.
func page() -> String:
	return "" if _open.is_empty() else String(_open[-1]["name"])


# --- Into the game and out of it ----------------------------------------------------------

## The title: the city goes on by itself, at sundown and without you in it, seen from the sea.
func open_title() -> void:
	get_tree().paused = false
	_saving().by_itself = false
	if _world.player.vehicle:
		_world.player.exit_vehicle()
	_world.wanted.clear()
	_leave_out_the_player(true)
	_world.weather.forced = "clear"
	_world.weather.settle()
	_world.day_night.paused = true
	_world.day_night.set_time(TITLE_HOUR)
	if _eye == null:
		_eye = Camera3D.new()
		_eye.fov = 48.0
		_eye.far = 6000.0
		_world.add_child(_eye)
	_look_at_the_city()
	_eye.make_current()
	if _world.water:
		_world.water.follow = _eye
	_go_to("title")


func _close_title() -> void:
	_leave_out_the_player(false)
	_world.weather.forced = ""
	_world.day_night.paused = false
	if _world.water:
		_world.water.follow = _world.player
	(_world.camera_rig.find_children("*", "Camera3D", true, false)[0] as Camera3D).make_current()


func _leave_out_the_player(out: bool) -> void:
	for one: Node in [_world.player, _world.hud]:
		one.process_mode = Node.PROCESS_MODE_DISABLED if out else Node.PROCESS_MODE_INHERIT
		one.visible = not out
	_world.touch.let_go()


## From over the sea, looking a little to the left of where the sun goes down. (Where the
## region has no sea there: from higher up, over whatever there is.)
func _look_at_the_city() -> void:
	var city: Rect2 = _world.world_gen.city_rect if _world.world_gen else CityBuilder.footprint(_world.city_cfg)
	# (Of a long shore a stretch: farther out its houses would be a line along the water.)
	var stretch := minf(city.size.y, 320.0)
	var off := maxf(125.0, stretch * 0.5)
	var sway := sin(_drift * 0.04) * stretch * 0.22
	var middle := Vector2(city.end.x - off, float(_world.city_cfg.get("plan", {}).get("title_at", city.get_center().y)))
	var from := Vector3(city.end.x + off, 0.0, middle.y + sway)
	var at_sea: bool = _world.water != null and _world.water.over_ground(from.x, from.z) > 0.0
	from.y = (19.0 if at_sea else 60.0) + sin(_drift * 0.027) * 4.0
	_eye.global_position = from
	_eye.look_at(Vector3(middle.x, from.y + (9.0 if at_sea else -40.0), middle.y + sway * 0.4 + off * 0.42))


func pause() -> void:
	if is_open():
		return
	_picture = _last_picture()
	_mouse_was_ours = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_world.touch.let_go()
	get_tree().paused = true
	_world.hud.visible = false
	_go_to("pause")


func resume() -> void:
	if page() == "" or _open[0]["name"] == "title":
		return
	_close()
	get_tree().paused = false
	_world.hud.visible = true
	if _mouse_was_ours:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_mouse_was_ours = false  # (a browser gives it a little later, or not at all)
	# (What closed the menu is still down, and would be a jump.)
	for action: String in InputSetup.WHEN:
		Input.action_release(action)


## Into a game: dark, `into` puts the world as it is there, and light again.
func _play(into: Callable) -> void:
	await _through_the_dark(func() -> void:
		var from_title: bool = _open[0]["name"] == "title"
		_close()
		get_tree().paused = false
		if from_title:
			_close_title()
		into.call()
		_world.hud.visible = true
		_saving().by_itself = true)


func _through_the_dark(change: Callable) -> void:
	if _busy:
		return
	_busy = true
	await _get_dark()
	if _world.city:
		_world.city.set("unseen", true)
	change.call()
	await _until_it_is_there(true)
	_busy = false
	_seen_again()
	if _dark == 0:  # (or it stays dark for you to wake up elsewhere, which sees to the light itself)
		_get_light()


## In GETS_DARK by the clock, however few pictures that is. (A tween's time is the game's, which counts
## no more than a few steps for a long picture: a phone took five of them to get dark, two seconds.)
func _get_dark() -> void:
	if _light:
		_light.kill()
	var before := Time.get_ticks_usec()
	while _veil.color.a < 1.0:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var gone := maxf((now - before) / 1e6, get_process_delta_time())
		_veil.color.a = minf(1.0, _veil.color.a + gone / GETS_DARK)
		before = now


func _get_light() -> void:
	if _light:
		_light.kill()
	_light = create_tween()
	_light.tween_property(_veil, "color:a", 0.0, 0.5)


func _seen_again() -> void:
	if _world.city and _dark == 0 and not _busy:
		_world.city.set("unseen", false)


## Three pictures, and then until what is right in front of you stands there and the street is
## full, and after the title until nothing is left to be made that would be felt (core/made_ready.gd).
func _until_it_is_there(from_title := false) -> void:
	_world.systems["population"]._look_in = 0.0
	for i in 3:
		await get_tree().process_frame
	var until := Time.get_ticks_msec() + (LONGEST_AFTER_TITLE if from_title else LONGEST_DARK)
	while _world.city and _world.city.has_method("wanting") and Time.get_ticks_msec() < until \
			and (_world.city.wanting() or _world.systems["population"].filling or (from_title and _world.systems["made_ready"].is_at_work())):
		await get_tree().process_frame


## You are put down somewhere else now, by an arrest or an ambulance: dark at once, and light
## when that place is there, or after LONGEST_DARK. The game goes on, without you till then.
func wake_up_elsewhere() -> void:
	_dark += 1
	if _light:
		_light.kill()
	_veil.color.a = 1.0
	if _world.city:
		_world.city.set("unhurried", true)
		if Screen.between > 1.0 / IN_LONG_ONES_BELOW:
			_world.city.set("unseen", true)
	_world.player.away = true
	await _until_it_is_there()
	_dark -= 1
	_seen_again()
	if _dark == 0:
		_world.player.away = false
	if _dark == 0 and not _busy:
		_get_light()


## What was on the screen a moment ago, small, for the card of a save.
func _last_picture() -> Image:
	if DisplayServer.get_name() == "headless":
		return null
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		return null
	var whole := image.get_size()
	var part := Vector2i(mini(whole.x, whole.y * 16 / 9), mini(whole.y, whole.x * 9 / 16))
	image = image.get_region(Rect2i((whole - part) / 2, part))
	image.resize(Saving.PICTURE.x, Saving.PICTURE.y, Image.INTERPOLATE_BILINEAR)
	image.convert(Image.FORMAT_RGB8)
	return image


func _saving() -> Node:
	return _world.systems["saving"]


# --- Pages --------------------------------------------------------------------------------

func _go_to(name: String, about := {}) -> void:
	if name == "title" or name == "pause":
		_open.clear()
	elif not _open.is_empty():
		_open[-1]["at"] = _line_you_are_on()
	_open.append({"name": name, "at": 0}.merged(about))
	_show(true)


func back() -> void:
	if _open.size() > 1:
		_open.pop_back()
		_show(true)
	elif page() == "pause":
		resume()


func _close() -> void:
	_open.clear()
	_taking = {}
	_page.visible = false
	_shade.visible = false
	_tell_the_page()


## Makes the page that is open anew (`moving`: and it comes in from the side).
func _show(moving := false) -> void:
	for child in _page.get_children():
		_page.remove_child(child)
		child.queue_free()
	_heads.clear()
	_taking = {}
	var now := _open[-1]
	var kind: Dictionary = PAGES[now["name"]]
	if now["name"] == "title":
		_heads["mark"] = Wordmark.new()
	else:
		_heads["head"] = Style.label(_heading(now), 40, Style.CREAM, true)
		_heads["head"].autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_heads["head"].clip_text = true  # (else it is as high as it would be a word to a line)
		if now["name"] == "pause":
			_heads["under"] = Style.label(_where_you_are(), 18, Color(Style.CREAM, 0.8))
			_heads["under"].clip_text = true
	if _open.size() > 1:
		_heads["back"] = _line({"kind": "back", "text": "", "do": back})
	if now["name"] == "settings":
		_heads["tabs"] = HBoxContainer.new()
		_heads["tabs"].add_theme_constant_override("separation", 0)
		for tab: String in Settings.PAGES:
			_heads["tabs"].add_child(_line({"kind": "tab", "text": Content.t("settings_" + tab), "on": tab == _tab, "do": _turn_to.bind(tab)}))
	for name: String in _heads:
		_page.add_child(_heads[name])

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.follow_focus = true
	_scroll.scroll_deadzone = 10
	_page.add_child(_scroll)
	_list = GridContainer.new() if kind.get("cards", false) else VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.mouse_filter = Control.MOUSE_FILTER_PASS
	_scroll.add_child(_list)
	for row: Dictionary in call(kind["lines"]):
		_list.add_child(_line(row))
	_page.visible = true
	_shade.visible = true
	if _coming:
		_coming.kill()
	_fit()
	_page.modulate.a = 1.0
	_lay_out()
	_put_you_on(int(now["at"]))
	if moving:
		var x := _page.position.x
		_page.modulate.a = 0.0
		_page.position.x = x + 26.0
		_coming = create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		_coming.tween_property(_page, "modulate:a", 1.0, 0.16)
		_coming.tween_property(_page, "position:x", x, 0.22)
	_tell_the_page.call_deferred()


func _heading(now: Dictionary) -> String:
	return now["question"] if now["name"] == "ask" else Content.t("menu_" + now["name"])


func _line(row: Dictionary) -> Control:
	var big: bool = row["kind"] == "go" and _open[-1]["name"] in ["title", "pause", "ask"]
	var type := (22 if big else 17) if _small() else (30 if big else 21)
	if row["kind"] == "head":
		type = 14 if _small() else 16
	var line: Control = Card.new(row, 15 if _small() else 18) if row["kind"] == "card" else Row.new(row, type)
	line.pressed.connect(func() -> void:
		Audio.play_ui("sounds/menu_pick.wav", -8.0)
		(row["do"] as Callable).call())
	line.focus_entered.connect(func() -> void:
		if not _settling and _by != "finger":
			Audio.play_ui("sounds/menu_move.wav", -10.0))
	if row.has("set"):
		line.changed.connect(row["set"])
	return line


func _small() -> bool:
	return minf(_page.size.x, _page.size.y) < 560.0


## The heading at the top, the lines under it; on the title the lines at the foot, where a
## thumb is and the sky is not.
func _lay_out() -> void:
	if _open.is_empty() or not _page.visible:
		return
	var name: String = _open[-1]["name"]
	var kind: Dictionary = PAGES[name]
	var small := _small()
	var upright := _page.size.x < _page.size.y
	var edge := 22.0 if small else 56.0
	var area := Rect2(Vector2(edge, edge if not small or upright else 14.0), Vector2.ZERO)
	area.end = _page.size - Vector2(edge, edge * (0.6 if small else 1.0))
	area.size.x = minf(area.size.x, kind["wide"])
	var y := area.position.y
	var from := area.position.x - Row.INSET  # (the letters of a line start INSET into it)
	if _heads.has("mark"):
		var across := minf(_page.size.x - edge * 2.0, 620.0 if not small else (380.0 if not upright else 420.0))
		_heads["mark"].position = Vector2(area.position.x, y + (_page.size.y * 0.09 if upright else 0.0))
		_heads["mark"].size = Vector2(across, Wordmark.height_at(across))
		y = _heads["mark"].position.y + _heads["mark"].size.y + 14.0
	var head_type := 27 if small else 44
	var head_x := area.position.x
	if _heads.has("back"):
		_heads["back"].position = Vector2(area.position.x - 12.0, y)
		_heads["back"].size = Vector2(48.0, 48.0)
		head_x += 46.0
	if _heads.has("head"):
		_heads["head"].add_theme_font_size_override("font_size", head_type)
		_heads["head"].position = Vector2(head_x, y + 24.0 - head_type * 0.7)
		var across := minf(_page.size.x - edge - head_x, 720.0)
		var high := Style.font(true).get_multiline_string_size(_heads["head"].text, HORIZONTAL_ALIGNMENT_LEFT, across, head_type).y + head_type * 0.5  # (its lines stand apart)
		_heads["head"].size = Vector2(across, high)
		y = maxf(y + 48.0, _heads["head"].position.y + high)
	if _heads.has("under"):
		_heads["under"].add_theme_font_size_override("font_size", 14 if small else 18)
		_heads["under"].position = Vector2(area.position.x, y - (6.0 if small else 0.0))
		_heads["under"].size = Vector2(_page.size.x - edge * 2.0, 26.0)
		y += 20.0 if small else 32.0
	if _heads.has("tabs"):
		_heads["tabs"].position = Vector2(from, y)
		_heads["tabs"].size = Vector2(area.size.x + Row.INSET * 2.0, 48.0)
		y += 52.0
	y += 4.0 if small else 14.0
	var wide := area.size.x + Row.INSET * 2.0
	if _list is GridContainer:
		wide = area.size.x + 14.0
		from = area.position.x - 7.0
		_list.columns = clampi(int(wide / (CARD_WIDTH * (0.8 if small else 1.0))), 2, 5)
		for card in _list.get_children():
			card.fit((wide + 10.0) / _list.columns - 10.0)
		_list.add_theme_constant_override("h_separation", 10)
		_list.add_theme_constant_override("v_separation", 14)
	else:
		_list.add_theme_constant_override("separation", 0 if small else 4)
	var room := area.end.y - y
	_scroll.size = Vector2(wide, room)
	_scroll.position = Vector2(from, y)
	if name == "title":
		var need := minf(_list.get_combined_minimum_size().y, room)
		_scroll.size.y = need
		_scroll.position.y = area.end.y - need
	_shade.queue_redraw()


func _draw_shade() -> void:
	if _open.is_empty():
		return
	var all := _shade.size
	var shade: float = PAGES[_open[-1]["name"]]["shade"]
	var from := Color(Style.DUSK, minf(shade + 0.5, 0.86))
	var to := Color(Style.DUSK, shade)
	var turn := all.x * (1.0 if all.x < all.y else 0.62)
	_wash(Rect2(0.0, 0.0, turn, all.y), from if all.x > all.y else Color(Style.DUSK, minf(shade * 1.5 + 0.1, 0.86)), to, false)
	_shade.draw_rect(Rect2(turn, 0.0, all.x - turn, all.y), to)
	if shade < 0.5:
		_wash(Rect2(0.0, all.y * 0.45, all.x, all.y * 0.55), Color(Style.DUSK, 0.0), Color(Style.DUSK, 0.6), true)


func _wash(box: Rect2, one: Color, other: Color, down: bool) -> void:
	var points := PackedVector2Array([box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)])
	_shade.draw_polygon(points, PackedColorArray([one, one if down else other, other, other if down else one]))


func _lines() -> Array:
	return _list.get_children().filter(func(line: Control) -> bool: return line.focus_mode == Control.FOCUS_ALL)


func _line_you_are_on() -> int:
	return maxi(0, _lines().find(get_viewport().gui_get_focus_owner()))


func _put_you_on(at: int) -> void:
	var lines := _lines()
	if not lines.is_empty():
		_settling = true
		lines[clampi(at, 0, lines.size() - 1)].grab_focus()
		_settling = false


## For the page the game is in (web/shell.html): what is open, and where its first line is,
## in the page's own pixels.
func _tell_the_page() -> void:
	if not OS.has_feature("web"):
		return
	var at := Vector2.ZERO
	if not _open.is_empty() and not _lines().is_empty():
		at = _lines()[0].get_global_rect().get_center() * get_tree().root.get_final_transform().get_scale() / Screen.pixels_per_dp()
	JavaScriptBridge.eval("window.openville && (openville.menu = {page: '%s', x: %d, y: %d})" % [page(), at.x, at.y], true)


# --- What is on them ----------------------------------------------------------------------

func _go(text: String, action: Callable, more := {}) -> Dictionary:
	return {"kind": "go", "text": Content.t(text), "do": action}.merged(more)


func _title_lines() -> Array:
	var out := []
	var last := Saving.latest()
	if last >= 0:
		var card := Saving.card(last)
		out.append(_go("menu_continue", func() -> void: _play(_saving().load_from.bind(last)), {"first": true, "under": "%s · %s" % [card["place"], card["when"]] if card["when"] != "" else card["place"]}))
	out.append(_go("menu_new_game", _new_game, {"first": last < 0}))
	if range(SaveFile.SLOTS + 1).any(func(of: int) -> bool: return SaveFile.exists(SaveFile.path(of))):
		out.append(_go("menu_load_game", _go_to.bind("load")))
	out.append(_go("menu_settings", _go_to.bind("settings")))
	if not (OS.has_feature("web") or OS.has_feature("mobile")):
		out.append(_go("menu_leave", get_tree().quit))
	return out


func _new_game() -> void:
	var free := Saving.free_slot()
	if free > 0:
		_play(_saving().start_new.bind(free))
	else:
		_go_to("new")


func _pause_lines() -> Array:
	var trouble: String = _saving().trouble()
	var may_save := trouble != "air" and trouble != "busy"
	return [
		_go("menu_resume", resume, {"first": true}),
		_go("menu_save_game", _go_to.bind("save"), {} if may_save else {"off": true, "under": Content.t("save_not_" + trouble)}),
		_go("menu_load_game", _go_to.bind("load")),
		_go("menu_progress", _go_to.bind("progress")),
		_go("menu_settings", _go_to.bind("settings")),
		_go("menu_to_title", _leave_the_game),
	]


## How far you have come (core/completion.gd), line by line: only to be read.
func _progress_lines() -> Array:
	var sum: Node = _world.systems["completion"]
	var nothing := func() -> void: pass  # (one is only gone to, for the list to scroll)
	var out := [{"kind": "tally", "do": nothing, "text": Content.t("completion_whole"), "said": "%d%%" % sum.percent(), "share": sum.share()}]
	for line: Dictionary in sum.lines():
		out.append({"kind": "tally", "do": nothing, "text": sum.title(line), "said": sum.amount(line), "share": clampf(float(line["done"]) / float(line["of"]), 0.0, 1.0)})
	return out


## Back to the title. The game keeps itself first; where it cannot, you are asked.
func _leave_the_game() -> void:
	var leave := _through_the_dark.bind(open_title)
	if _saving().trouble() == "" and _saving().keep():
		leave.call()
	else:
		_ask("ask_title", "menu_to_title", leave)


func _where_you_are() -> String:
	return "%s · %s %s · %s" % [_saving().place(), _world.day_night.date_text(), _world.day_night.clock_text(), GameState.format_money(GameState.money)]


func _ask(question: String, yes: String, action: Callable) -> void:
	_go_to("ask", {"question": Content.t(question), "yes": yes, "do": action})


func _ask_lines() -> Array:
	return [_go(_open[-1]["yes"], _open[-1]["do"]), _go("menu_not_now", back, {"first": true})]


## The cards of the slots. The one the game keeps by itself comes first where there is
## something to carry on from, and cannot be written over.
func _card_lines() -> Array:
	var name := page()
	var out := []
	for of in range(0 if name == "load" else 1, SaveFile.SLOTS + 1):
		var card := Saving.card(of)
		if name == "load" and card["state"] == "empty":
			continue
		var fine: bool = card["state"] == "fine"
		var row := {"kind": "card", "card": card, "off": name == "load" and not fine, "do": _pick.bind(name, of, card["state"]),
				"text": card["place"] if fine or card["state"] == "elsewhere" else Content.t("slot_" + card["state"]),
				"lines": ([card["when"], _hours(card["played"])] if card["when"] != "" else []) + ["%s%s" % [Content.t("slot_auto") if of == 0 else Content.t("slot", [of]), _day(card["saved_at"])]]}
		out.append(row)
	return out


func _pick(on: String, slot: int, state: String) -> void:
	match on:
		"load":
			if _open[0]["name"] == "title":
				_play(_saving().load_from.bind(slot))
			else:
				_ask("ask_load", "menu_load_game", func() -> void: _play(_saving().load_from.bind(slot)))
		"new":
			_ask("ask_over", "menu_new_game", func() -> void: _play(_saving().start_new.bind(slot)))
		"save":
			if state == "empty" or slot == _saving().slot:
				_save_in(slot)
			else:
				_ask("ask_over", "menu_save_game", _save_in.bind(slot))


func _save_in(slot: int) -> void:
	if _saving().save_in(slot, _picture):
		_go_to("pause")
		_heads["under"].text = Content.t("saved")
	else:
		_ask("save_failed", "menu_save_game", _save_in.bind(slot))


## "1 h 20 min"
static func _hours(seconds: float) -> String:
	var minutes := int(seconds / 60.0)
	return Content.t("hours", [minutes / 60, minutes % 60]) if minutes >= 60 else Content.t("minutes", [minutes])


## " · 24 Dec 14:05", by the player's own clock.
static func _day(saved_at: String) -> String:
	if saved_at == "":
		return ""
	var there := Time.get_unix_time_from_datetime_string(saved_at) + int(Time.get_time_zone_from_system()["bias"]) * 60
	var day := Time.get_datetime_dict_from_unix_time(there)
	return " · %d %s %02d:%02d" % [day["day"], Content.t("month_%d" % day["month"]), day["hour"], day["minute"]]


# --- Settings -----------------------------------------------------------------------------

func _turn_to(tab: String) -> void:
	_tab = tab
	_open[-1]["at"] = 0
	_show()


func _settings_lines() -> Array:
	var out := []
	var finger: bool = _world.touch.visible
	for one: Dictionary in Settings.ROWS:
		if one["page"] != _tab or (one.get("touch", false) and not finger):
			continue
		var row := one.duplicate()
		row["text"] = Content.t("set_" + one["key"])
		row["value"] = Settings.value(one["key"])
		row["set"] = _choose.bind(one["key"])
		row["do"] = func() -> void: pass
		if one["kind"] == "choice":
			row["of"] = Settings.options(one)
			row["names"] = row["of"].map(func(name: String) -> String: return Content.t("%s_%s" % [one["key"], name]))
		elif one["kind"] == "level":
			row["said"] = func(value: float) -> String: return "%d%%" % roundi(value * 100.0)
		out.append(row)
	# (Someone with nothing but a finger has no keys to move.)
	if _tab == "controls" and (not finger or _by != "finger" or not Input.get_connected_joypads().is_empty()):
		out.append({"kind": "head", "text": Content.t("keys_head")})
		for action: String in InputSetup.WHEN:
			out.append(_key_line(action))
		out.append(_go("keys_reset", func() -> void:
			InputSetup.reset()
			_again()))
	return out


func _key_line(action: String) -> Dictionary:
	var row := {"kind": "key", "text": Content.t("control_" + action), "action": action, "do": _wait_for_key.bind(action)}
	for side: String in ["desk", "pad"]:
		row[side] = " / ".join(InputSetup.codes(action, side).map(InputSetup.label_of).reduce(func(seen: Array, name: String) -> Array: return seen if seen.has(name) else seen + [name], []))
	var others := InputSetup.in_the_way(action)
	if not others.is_empty():
		row["warn"] = true
		row["under"] = Content.t("keys_also", [", ".join(others.map(func(other: String) -> String: return Content.t("control_" + other)))])
	return row


func _choose(value: Variant, key: String) -> void:
	Settings.choose(key, value)
	if key == "quality":
		_world.quality.choose(value)
	elif key == "language":
		_again()


## The same page, with what has changed on it.
func _again() -> void:
	var scrolled := _scroll.scroll_vertical
	_open[-1]["at"] = _line_you_are_on()
	_show()
	_scroll.set_deferred(&"scroll_vertical", scrolled)


func _wait_for_key(action: String) -> void:
	_taking = {"action": action, "left": WAITS}
	for line: Control in _lines():
		line.row["waits"] = line.row.get("action", "") == action
		line.queue_redraw()


## The next key or button is what the action goes on, on that side: the keyboard's and the
## mouse's, or the pad's. Esc, Start, a finger or a while of nothing leave it where it was.
func _take(event: InputEvent) -> void:
	if event.is_action_pressed("menu") or event is InputEventScreenTouch:
		_again()
		return
	var code := InputSetup.code_of(event)
	if code != "" and InputSetup.can_bind(_taking["action"], InputSetup.side_of(code)):
		InputSetup.bind(_taking["action"], code)
		_again()


# --- Keys, pad, finger --------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	_notice_what_is_used(event)
	if not is_open():
		return
	if _busy or (not _taking.is_empty() and not event is InputEventMouseMotion):
		if not _busy:
			_take(event)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel"):
		back()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("menu"):
		resume()
		get_viewport().set_input_as_handled()
	elif page() == "settings" and event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		_turn_to(Settings.PAGES[posmod(Settings.PAGES.find(_tab) + (1 if event.button_index == JOY_BUTTON_RIGHT_SHOULDER else -1), Settings.PAGES.size())])
		get_viewport().set_input_as_handled()


func _notice_what_is_used(event: InputEvent) -> void:
	var by := _by
	if event is InputEventScreenTouch or event is InputEventScreenDrag or event.device == InputEvent.DEVICE_ID_EMULATION:
		by = "finger"
	elif event is InputEventMouse:
		by = "mouse"
	elif event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5):
		by = "pad"
	elif event is InputEventKey:
		by = "keys"
	if by != _by:
		_by = by
		Row.by_finger = by == "finger"
		if not _open.is_empty():
			for line in _page.find_children("*", "Control", true, false):
				line.queue_redraw()


## What no menu took is for the game, unless one is open. (In the title the game runs on.)
func _unhandled_input(event: InputEvent) -> void:
	if is_open():
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("menu"):
		pause()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("controls"):
		_tab = "controls"
		pause()
		_go_to("settings")
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _world.city and "unhurried" in _world.city:
		_world.city.unhurried = not is_played()  # (time to build what comes next)
	if page() == "title" or (not _open.is_empty() and _open[0]["name"] == "title"):
		_drift += delta
		_look_at_the_city()
	if not _taking.is_empty():
		_taking["left"] -= delta
		if _taking["left"] <= 0.0:
			_again()
	# In a browser Esc gives the mouse back without telling the game that it was pressed.
	if OS.has_feature("web"):
		var ours := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		if _mouse_was_ours and not ours and not is_open() and not _world.phone.visible and not get_tree().paused:  # (a card that asks has the mouse)
			pause()
			_mouse_was_ours = true
		elif not is_open():
			_mouse_was_ours = ours


## The game put away on a phone: it waits, paused.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED and _world and not is_open():
		pause()
