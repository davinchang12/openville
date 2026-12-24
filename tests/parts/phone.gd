extends RefCounted
## What the phone does: every app opens and shows what there is, a message gets a number on
## its sign until it is read, people can be rung up, work is taken and shares are bought
## with a tap, and its camera sees what is in front of it.

var _t: Node
var _main: Node
var _phone: Control


func run(t: Node) -> void:
	_t = t
	_main = await t.world()
	_phone = _main.phone
	_main.hud._root.size = Vector2(1280, 720)
	_phone.toggle()
	await _moment()
	await _apps()
	await _messages()
	await _shares()
	_phone.toggle()
	await _camera()

## A moment for whatever goes by the frame and whatever goes by the step. (On a slow machine
## there are several steps in a frame.)
func _moment() -> void:
	for k in 2:
		await _t.get_tree().process_frame
		await _t.frames(1)


## The words on the screen that is open.
func _on_screen() -> String:
	var said := PackedStringArray()
	for label: Label in _phone._screens[_phone._open].find_children("*", "Label", true, false):
		said.append(label.text)
	return "\n".join(said)


func _tap(words: String) -> bool:
	for button: Button in _phone._screens[_phone._open].find_children("*", "Button", true, false):
		var labels := button.find_children("*", "Label", true, false)
		if button.text == words or labels.any(func(one: Label) -> bool: return one.text == words):
			button.pressed.emit()
			return true
	return false


func _apps() -> void:
	var empty := []
	for app: String in _phone.APPS:
		_phone._open_app(app)
		await _moment()
		var list: Control = _phone._screens[app]._list
		var room: Rect2 = _phone._glass.get_global_rect()
		if list.get_child_count() == 0 or not list.is_visible_in_tree() or list.size.x < room.size.x * 0.8 or not room.intersects(list.get_child(0).get_global_rect()):
			empty.append(app)
	_t.check(empty.is_empty(), "every app opens and shows something, as wide as the glass %s" % [empty])
	_phone._open_app("bank")
	await _moment()
	_t.check(GameState.format_money(GameState.money) in _on_screen(), "the bank says what you have")
	GameState.earn(35)
	await _moment()
	_t.check("+" + GameState.format_money(35) in _on_screen(), "and what came in, as it comes")
	_phone._open_app("jobs")
	await _moment()
	var giver := Content.display_name(Content.people["bayport.mara"])
	_t.check(giver in _on_screen(), "work says who has some")
	_tap(giver)
	await _moment()
	_t.check(_phone._open == "map" and _main.route.waypoint != Vector3.INF, "a tap marks the way to them")
	_main.route.mark(Vector3.INF)
	for lying: Vector2 in [_phone.STANDING, _phone.LYING]:
		_phone.size = lying
		_phone._show("home")
		await _moment()
		var out := []
		for box: Control in _phone._dock.get_children():
			if not _phone._glass.get_global_rect().grow(1.0).encloses(box.get_global_rect()):
				out.append(box.get_child(1).text)
		_t.check(out.is_empty() and _phone._dock.get_child_count() == _phone.HOME.size(), "all the signs are on the glass of a phone of %s %s" % [lying, out])
	_phone.size = _phone.STANDING


func _messages() -> void:
	var missions: Node = _main.systems["missions"]
	var before: int = missions.unread()
	missions.restore({"done": {"bayport.first_of_the_month": "gold"}})
	missions._ring_round(missions.CALLS_AFTER + 1.0)
	_t.check(missions.unread() == 1 and before == 0, "whoever has something for you writes (%d)" % missions.unread())
	missions._ring_round(missions.CALLS_AFTER + 1.0)
	var second: int = missions.unread()
	for k in 6:
		missions._ring_round(missions.CALLS_AFTER + 1.0)
	_t.check(second <= 2 and missions.unread() == missions.messages.size(), "one at a time and each once (%d)" % missions.messages.size())
	var text := Content.words(missions.messages[-1]["text"])
	_phone._open_app("messages")
	await _moment()
	_t.check(text in _on_screen() and missions.unread() == 0, "opened, they are read")
	_phone._open_app("people")
	await _moment()
	var from: String = missions.messages[-1]["from"]
	var said := []
	var hear := func(who: String, words: String) -> void: said.append([who, words])
	GameState.subtitle.connect(hear)
	_t.check(_tap(Content.display_name(Content.people[from])) and said.size() == 1, "whoever wrote can be rung up and answers %s" % [said])
	GameState.subtitle.disconnect(hear)
	missions.restore({"facts": {"own_arcade": true}, "done": {}})
	missions.quick = true
	_phone._open_app("jobs")
	await _moment()
	_t.check(_tap(Content.display_name(Content.people["bayport.vandal"])) and missions.run != null, "work that comes by phone is taken on it")
	await _moment()
	_t.check(Content.words(missions.run.def["title"]) in _on_screen(), "and then it says what you are doing")
	_tap(Content.t("mission_leave"))
	_t.check(missions.run == null, "and lets you leave it")
	missions.quick = false
	missions.restore({})


func _shares() -> void:
	var market: Node = _main.systems["market"]
	GameState.money = 500
	_phone._open_app("market")
	await _moment()
	var def: Dictionary = market.companies()[0]
	_t.check(_tap(Content.display_name(def)), "a company has a page of its own")
	await _moment()
	_t.check(_tap(Content.t("market_buy", [1])) and market.shares(def["id"]) == 1, "with a button to buy a share")
	await _moment()
	_t.check(_tap(Content.t("market_sell_all")) and market.shares(def["id"]) == 0, "and one to sell")
	await _moment()
	_phone._screens["market"].go_back()
	await _moment()
	_t.check(_phone._open == "market" and _tap(Content.display_name(def)), "back is back to all of them")


func _camera() -> void:
	var camera: Control = _phone.camera
	var player: Node3D = _main.player
	camera.open()
	await _moment()
	_t.check(camera.visible and not player._model.visible and _main.get_viewport().get_camera_3d() == camera._lens, "the camera shows what its lens sees")
	var before: float = camera._lens.fov
	camera.closer(2)
	await _t.frames(40)
	_t.check(camera._lens.fov < before * 0.4, "closer is closer (%.0f to %.0f degrees)" % [before, camera._lens.fov])
	var missions: Node = _main.systems["missions"]
	var eye: Transform3D = camera._lens.global_transform
	camera.take()
	await _t.frames(1)
	_t.check(missions._picture.get("from", Transform3D()).origin.distance_to(eye.origin) < 0.2, "a picture is of what it saw")
	var taken := {"from": Transform3D(Basis.IDENTITY, Vector3(0, 400, 0)), "fov": 40.0, "aspect": 1.78}
	_t.check(missions.in_picture(_main, taken, Vector3(0, 400, -20), 30.0), "someone in front of the lens is in it")
	_t.check(not missions.in_picture(_main, taken, Vector3(0, 400, 20), 30.0) and not missions.in_picture(_main, taken, Vector3(20, 400, -20), 30.0) and not missions.in_picture(_main, taken, Vector3(0, 400, -40), 30.0), "behind it, beside it and too far off they are not")
	camera._keep(Image.create(1280, 720, false, Image.FORMAT_RGB8))
	var files: Array[String] = camera.pictures()
	var image := Image.load_from_file(files[0]) if not files.is_empty() else null
	_t.check(image != null and image.get_size() == camera.SIZE and files.size() <= camera.KEPT, "the picture is a small one and kept (%s, %d of them)" % [image.get_size() if image else Vector2i.ZERO, files.size()])
	if not files.is_empty():
		DirAccess.remove_absolute(files[0])
	camera.close()
	await _moment()
	_t.check(not camera.visible and player._model.visible and _main.get_viewport().get_camera_3d() == _main.camera_rig._camera and _main.hud._corner.visibility_layer == 1, "put away, everything is as it was")
