extends Control
## The phone held up to take a picture: the whole screen is what its lens sees, with a
## button to press, how close it is, the way out, and the pictures taken so far. What was
## in the frame goes to the missions, which may have asked for it; the picture itself, a
## small one, is kept on this device.
##
## Look about as always. The attack key or button (or interact) takes it, the wheel or the
## cycle key brings it closer, the phone key or back puts it away.

const Icons := preload("res://core/map_icons.gd")
const Style := preload("res://core/ui_style.gd")
const ScenePlayer := preload("res://core/scene_player.gd")

## A picture was taken from there, this wide (degrees) and of this shape.
signal taken(from: Transform3D, fov: float, aspect: float)

const FOLDER := "user://photos"
const KEPT := 12
const SIZE := Vector2i(384, 216)
## How wide it sees at each step of the zoom (degrees), and what that is called.
const ZOOM := [62.0, 34.0, 18.0, 10.0]
const NAMES := ["1x", "2x", "4x", "8x"]
const TOUCH_LOOK := 0.006

var world: Node

var _zoom := 0
var _lens: Camera3D
var _hidden: Array[Control] = []
var _was_style := &"follow"
var _flash := 0.0
var _looking := -1
## The round buttons: name -> its middle and its radius, set as it is drawn.
var _spots := {}
var _taking := false


func setup(p_world: Node) -> void:
	world = p_world
	name = "PhoneCamera"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func open() -> void:
	if visible or world.player.thrown or world.player.swimming:
		return
	_zoom = 0
	visible = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hidden = ScenePlayer.clear_screen(world.hud, [self, world.hud._subtitle, world.systems["missions"].card])
	_was_style = world.camera_rig.style
	world.camera_rig.style = &"first"
	world.camera_rig.pitch = 0.0
	world.camera_rig.yaw = world.player.vehicle.global_rotation.y if world.player.vehicle else world.player.facing()
	world.player._model.visible = false
	_lens = Camera3D.new()
	_lens.far = world.camera_rig.far_distance
	_lens.fov = ZOOM[0]
	add_child(_lens)
	_lens.make_current()
	if not world.touch.visible:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_follow()
	queue_redraw()


func close() -> void:
	if not visible:
		return
	visible = false
	ScenePlayer.bring_back(_hidden)
	world.camera_rig.style = _was_style
	world.player._model.visible = true
	world.camera_rig._camera.make_current()
	_lens.queue_free()
	_lens = null


func _follow() -> void:
	_lens.global_transform = world.camera_rig._camera.global_transform


func _process(delta: float) -> void:
	if not visible or _taking:
		return
	if world.player.thrown or GameState.health <= 0.0:
		close()
		return
	_follow()
	_lens.fov = lerpf(_lens.fov, ZOOM[_zoom], minf(1.0, 12.0 * delta))
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 4.0)
		queue_redraw()


func closer(by: int) -> void:
	_zoom = clampi(_zoom + by, 0, ZOOM.size() - 1)
	Audio.play_ui("sounds/tap.wav", -16.0)
	queue_redraw()


func take() -> void:
	if _taking:
		return
	_taking = true
	Audio.play_ui("sounds/camera_click.wav", -6.0)
	var screen := get_viewport_rect().size
	taken.emit(_lens.global_transform, _lens.fov, screen.x / maxf(screen.y, 1.0))
	for name_: String in ["missions", "hunting"]:  # (who has asked for one, and the journal of animals)
		world.systems[name_].picture_taken(_lens.global_transform, _lens.fov, screen.x / maxf(screen.y, 1.0))
	if DisplayServer.get_name() != "headless":
		_hide_words(true)
		await RenderingServer.frame_post_draw
		_keep(get_viewport().get_texture().get_image())
		_hide_words(false)
	_flash = 0.9
	_taking = false
	queue_redraw()


## (Nothing written on the screen is in the picture.)
func _hide_words(hidden: bool) -> void:
	modulate.a = 0.0 if hidden else 1.0
	world.hud._subtitle.modulate.a = modulate.a
	world.systems["missions"].card.modulate.a = modulate.a


## Kept small, cut to the shape of a picture, and only the last few.
func _keep(image: Image) -> void:
	if image == null or image.is_empty():
		return
	var wide := mini(image.get_width(), image.get_height() * SIZE.x / SIZE.y)
	var high := wide * SIZE.y / SIZE.x
	image = image.get_region(Rect2i((image.get_width() - wide) / 2, (image.get_height() - high) / 2, wide, high))
	image.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_BILINEAR)
	DirAccess.make_dir_recursive_absolute(FOLDER)
	image.save_jpg("%s/%d.jpg" % [FOLDER, int(Time.get_unix_time_from_system() * 10.0)], 0.85)
	var files := pictures()
	for old in files.slice(KEPT):
		DirAccess.remove_absolute(old)


## The files, the newest first.
func pictures() -> Array[String]:
	var out: Array[String] = []
	if DirAccess.dir_exists_absolute(FOLDER):
		for file in DirAccess.get_files_at(FOLDER):
			if file.ends_with(".jpg"):
				out.append(FOLDER + "/" + file)
	out.sort()
	out.reverse()
	return out


# --- Its buttons ------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenDrag:
		if event.index == _looking:
			world.camera_rig.look(event.relative * TOUCH_LOOK * ZOOM[_zoom] / ZOOM[0])
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch:
		if not event.pressed:
			_looking = -1 if event.index == _looking else _looking
		elif not _press_at(event.position):
			_looking = event.index
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			closer(1)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			closer(-1)
		elif event.pressed and event.button_index == MOUSE_BUTTON_LEFT and event.device != InputEvent.DEVICE_ID_EMULATION:
			take()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("phone") or event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("attack") or event.is_action_pressed("interact"):
		take()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("cycle"):
		_zoom = (_zoom + 1) % ZOOM.size()
		queue_redraw()
		get_viewport().set_input_as_handled()


func _press_at(at: Vector2) -> bool:
	for spot: String in _spots:
		var where: Vector2 = _spots[spot][0]
		if at.distance_to(where) > float(_spots[spot][1]) * 1.25:
			continue
		match spot:
			"take": take()
			"zoom":
				_zoom = (_zoom + 1) % ZOOM.size()
				queue_redraw()
			"close": close()
			"photos":
				close()
				world.phone.toggle()
				world.phone._show("photos")
		return true
	return false


## The frame of what will be in the picture, and the buttons down its right side.
func _draw() -> void:
	var high := size.y
	var wide := minf(size.x, high * SIZE.x / SIZE.y)
	var frame := Rect2((size.x - wide) * 0.5, 0, wide, high).grow(-high * 0.05)
	var arm := high * 0.06
	for corner: Array in [[frame.position, 1, 1], [Vector2(frame.end.x, frame.position.y), -1, 1], [frame.end, -1, -1], [Vector2(frame.position.x, frame.end.y), 1, -1]]:
		var at: Vector2 = corner[0]
		draw_polyline(PackedVector2Array([at + Vector2(arm * corner[1], 0), at, at + Vector2(0, arm * corner[2])]), Color(1, 1, 1, 0.75), 2.5, true)
	var x := size.x - maxf(56.0, high * 0.1)
	var big := maxf(34.0, high * 0.055)
	var small := big * 0.66
	var last := minf(big * 4.1, high * 0.5 - small - 8.0)  # (on a low screen the last one is closer)
	_spots = {"take": [Vector2(x, high * 0.5), big], "zoom": [Vector2(x, high * 0.5 - big * 2.3), small], "photos": [Vector2(x, high * 0.5 + big * 2.3), small], "close": [Vector2(x, high * 0.5 + last), small]}
	for spot: String in _spots:
		var at: Vector2 = _spots[spot][0]
		var round_: float = _spots[spot][1]
		draw_circle(at, round_, Color(0.04, 0.06, 0.1, 0.45), true, -1.0, true)
		draw_arc(at, round_, 0, TAU, 48, Color(1, 1, 1, 0.8), 2.0, true)
		match spot:
			"take": draw_circle(at, round_ * 0.78, Color(1, 1, 1, 0.92), true, -1.0, true)
			"zoom": draw_string(Style.font(true), at + Vector2(-round_, round_ * 0.24), NAMES[_zoom], HORIZONTAL_ALIGNMENT_CENTER, round_ * 2.0, int(round_ * 0.72), Color.WHITE)
			"close": Icons.draw(self, &"close", at, round_ / 11.0)
			"photos":
				draw_style_box(Style.panel(Color(1, 1, 1, 0.9), round_ * 0.14), Rect2(at - Vector2(0.52, 0.42) * round_, Vector2(1.04, 0.84) * round_))
				draw_colored_polygon(PackedVector2Array([at + Vector2(-0.42, 0.32) * round_, at + Vector2(-0.12, -0.12) * round_, at + Vector2(0.12, 0.14) * round_, at + Vector2(0.24, 0.02) * round_, at + Vector2(0.42, 0.32) * round_]), Color("3c6a80"))
	if _flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, _flash))
