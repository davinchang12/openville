extends Node
## The moment you go down, or are taken: shot, run over or drowned your body falls as anybody's does
## (core/limp.gd) and lies as it came to lie; arrested you put your hands up, are cuffed and led off.
## Time goes slower, the camera draws back and up, the colour goes out of things, the sound is dull,
## one line is said, and then it is dark. What it costs, and where you are after it, is none of its
## business: that is asked of whoever called (`then`), core/main.gd, once it is dark.
##
## Any key, button, click or finger is enough to have it over with. Nothing is kept of it: while it
## lasts nothing can be saved, and a load in the middle of it puts back what it took (`restore`).

const Style := preload("res://core/ui_style.gd")
const ScenePlayer := preload("res://core/scene_player.gd")
const Trunks := preload("res://core/trunks.gd")

## How long it lasts (s of a clock, whatever becomes of time): down, taken on land, and where nobody
## can lead you anywhere (in the water, in a boat). The last DARK of it is the dark coming.
const DOWN := 4.6
const TAKEN := 6.2
const TAKEN_AFLOAT := 3.4
const DARK := 0.6
## Nobody means to be done with it in its first moment: the key was for something else.
const SKIP_AFTER := 1.0
## How it is by the time it is all there, down and taken, and how soon that is (s): how fast time
## goes, how much colour is left (1.12 is the day's own), and what of the sound comes through (Hz).
const LOOKS := {
	&"down": {"time": 0.55, "colour": 0.16, "sound": 480.0, "in": 1.3},
	&"taken": {"time": 1.0, "colour": 0.5, "sound": 1500.0, "in": 2.4},
}
const COLOUR := 1.12
const SOUND := 9000.0
## Where the camera ends up: so far off (m; further from a vehicle), so high (radians), so far round,
## and how wide it sees. No nearer than NEAREST to begin with, however it was.
const OFF := 6.2
const HIGH := 0.86
const ROUND := 0.4
const FOV := 46.0
## Of somebody at the wheel nothing is to be seen from over the roof: from the side, and low.
const ROUND_A_CAR := 2.0
const HIGH_BY_A_CAR := 0.3
const NEAREST := 1.5
## So much room is as good as any (m); and where there is less, it looks for it at these other places.
const ROOM := 4.5
const TRIES_ROUND: Array[float] = [0.0, 0.7, -0.7, 1.5, -1.5, 2.5, -2.5, PI]
const TRIES_HIGH: Array[float] = [1.0, 0.65, 0.4]
## What is solid keeps this far from it (m), and it goes no faster than that back out again (m/s).
const MARGIN := 0.3
const COMES_BACK := 3.0
## Less than this (m), as with a car that has just stopped behind you: it goes up and looks over it,
## by these (radians), as high as this at the most, so fast up and so fast down again (radians/s).
const SEES := 3.2
const OVER_IT: Array[float] = [0.3, 0.6, 0.9]
const HIGHEST := 1.32
const UP_AND_DOWN := Vector2(2.6, 0.5)
const VEHICLES := 4  # (their collision layer: one that comes to a stop there is in the way too)
## The body in the air, along the ground and in the water.
const GRAVITY := 20.0
const DRAG := 11.0
const FLOATS_FROM := 0.9
## A shot gives you a push (m/s), away from where it came from, if it was just now (s).
const PUSHED := 1.3
const JUST_NOW := 0.25
## Taken: hands up so long, or until somebody is there, and cuffed so long (s); led off at this pace
## (m/s), by somebody so far behind and beside you; and to a patrol car that is no further than this.
const HANDS_UP := Vector2(1.1, 2.6)
const CUFFS := 1.1
const LED := 1.35
const BEHIND := Vector2(0.22, 0.58)
const HURRIES := 3.4
const CAR_WITHIN := 18.0
const FINDS := 9.0

## Left out: it is over as soon as it begins. (Checks of what it costs have no time for it.)
static var at_once := false

## It is on, and how: one of LOOKS (&"": it is not).
var on := false
var how := &""
## How far it is (s of a clock).
var time := 0.0

var _world: Node
var _player: CharacterBody3D
var _then: Callable
var _whole := 0.0
var _camera: Camera3D
var _yaw := Vector2.ZERO  # from, to
var _high := Vector2.ZERO
var _off := Vector2.ZERO
var _fov := 70.0
var _focus := Vector3.ZERO
var _far := 0.0
var _lift := 0.0
var _lowest := -INF
var _muffle: AudioEffectLowPassFilter
var _hidden: Array[Control] = []
var _touch_was := false
var _layer: CanvasLayer
var _edge: TextureRect
var _dark: ColorRect
var _line: ColorRect
var _said: Label
var _hit_from := Vector3.INF
var _hit_at := -INF
var _wet := false
## Taken: by whom, in what stage of it and since when, leaning on what, and the way they lead you.
var _officer: Node3D
var _stage := &""
var _since := 0.0
var _against := false
var _goes := Vector3.ZERO
var _to_car := Vector3.INF


func setup(world: Node) -> void:
	_world = world
	_player = world.player
	_player.hurt_by.connect(func(from: Vector3) -> void:
		_hit_from = from
		_hit_at = Time.get_ticks_msec() / 1000.0)
	set_process(false)
	set_physics_process(false)
	set_process_input(false)


func may_save() -> bool:
	return not on


## (On every load, also one in the middle of it.)
func restore(_data: Dictionary) -> void:
	if on:
		_put_back()


func _exit_tree() -> void:
	if on:
		Engine.time_scale = 1.0
		AudioServer.playback_speed_scale = 1.0
		_unmuffle()


# --- Begun ---------------------------------------------------------------------------------------

func _may() -> bool:
	return not at_once and not on and not _player.away and is_inside_tree() and not get_tree().paused


## Your health is gone. False: not now, whoever asks does `then` themselves.
func go_down(then: Callable) -> bool:
	if not _may():
		return false
	_then = then
	_begin(&"down", DOWN)
	var seat: Node3D = _player.vehicle
	if seat and seat.sitting() == "ride":
		_player.throw(seat.moving() * 0.8 + Vector3.UP * 1.5)
	if _player.vehicle:
		_player.body().set_pose("slumped" if _player.vehicle.sitting() == "drive" else "slumped_up")
	else:
		_fall()
	_look_for_room()
	return true


func _fall() -> void:
	_player._let_go()
	_player.getting_in = {}
	var going := _player.velocity
	_wet = _player.water_depth() >= FLOATS_FROM
	if Time.get_ticks_msec() / 1000.0 - _hit_at < JUST_NOW and not _wet:
		var away := (_player.global_position - _hit_from) * Vector3(1, 0, 1)
		going += away.normalized() * PUSHED
	var flat := Vector3(going.x, 0.0, going.z)
	var body: Node3D = _player.body()
	body.fall(going, &"struck" if flat.length() > 4.0 else &"shot", 0.0, true)
	_player.velocity = going
	_player.thrown = true  # (`Player.get_up` has you up again)
	if flat.length() > 0.1 and not body.pose in ["thrown", "down", "prone"]:
		_player._face_down = Vector3.FORWARD.rotated(Vector3.UP, _player.facing()).dot(flat) > 0.0
	body.set_pose("thrown")


## `by` has you (null: nobody in particular), out of `car` if you were in one. False: not now.
func be_taken(by: Node3D, car: Node3D, then: Callable) -> bool:
	if not _may():
		return false
	_then = then
	var afloat: bool = _player.swimming or (car != null and car.get("water"))
	_begin(&"taken", TAKEN_AFLOAT if afloat else TAKEN)
	_against = false
	if car and not afloat:
		_out_beside(car, by)
	if _player.vehicle == null:
		_player.get_up()
		_player.velocity = Vector3.ZERO
	_stage = &"afloat" if afloat else &"hands"
	_since = 0.0
	if not afloat:
		_officer = by if by and by.has_method("_footing") else _nearest_officer()
		if _officer:
			_officer.needed = true
			_world.wanted.held_by = _officer
			if _officer.gun:
				_officer.gun.put_away()
		_player.busy = true
		_player.body().set_pose("against" if _against else "hands_up")
	elif not _player.swimming:
		_player.body().set_pose("hands_up_sitting")
	_look_for_room()
	return true


## Out of it, on the side they come from where there is room, the hands on its roof.
func _out_beside(car: Node3D, by: Node3D) -> void:
	_player.exit_vehicle()
	_goes = car.global_basis.z.slide(Vector3.UP).normalized()  # (to the back of it)
	if car.sitting() == "ride" or not car.get("hull") is AABB or car.def.get("air", false):
		return
	var box: AABB = car.hull
	var side := 1.0
	if by:
		side = signf(car.to_local(by.global_position).x + 0.001)
	for way: float in [side, -side]:
		var seat_z: float = car._model.seats[0][2] if not car._model.seats.is_empty() else box.get_center().z
		var at := car.global_transform * Vector3(box.get_center().x + way * (box.size.x * 0.5 + 0.36), 0.0, seat_z)
		at.y = car.global_position.y + 0.1
		if _player.fits(at):
			_player.global_position = at
			_player.set_facing(atan2(car.global_basis.x.x * way, car.global_basis.x.z * way))
			_against = true
			return


func _nearest_officer() -> Node3D:
	var best: Node3D = null
	var least := FINDS
	for one: Node3D in get_tree().get_nodes_in_group(&"police"):
		var far := one.global_position.distance_to(_player.global_position)
		if far < least and one.has_method("_footing") and one.get("state") == "chase":
			least = far
			best = one
	return best


func _begin(p_how: StringName, whole: float) -> void:
	on = true
	how = p_how
	time = 0.0
	_whole = whole
	_officer = null
	_stage = &""
	_goes = Vector3.ZERO
	_to_car = Vector3.INF
	_player.away = true
	_player.aiming = false
	_world.wanted.over = true
	_world.systems["skills"].take_up(_world.systems["skills"].ability)
	var gunplay: Node = _player.gunplay
	if gunplay:
		gunplay.pull(false)
		gunplay.hold_aim(false)
	if _world.phone.visible:
		_world.phone.toggle()
	_touch_was = _world.touch.visible
	_world.touch.let_go()
	_world.touch.visible = false
	_hidden = ScenePlayer.clear_screen(_world.hud, [])
	_show_words()
	_muffle = AudioEffectLowPassFilter.new()
	_muffle.cutoff_hz = SOUND
	AudioServer.add_bus_effect(0, _muffle)
	_take_the_camera()
	set_process(true)
	set_physics_process(true)
	set_process_input(true)


# --- The camera ----------------------------------------------------------------------------------

func _take_the_camera() -> void:
	var rig: Node3D = _world.camera_rig
	var was: Camera3D = rig._camera
	rig.set_process(false)
	rig._look_out_of(null)
	_camera = Camera3D.new()
	_camera.far = was.far
	_camera.near = 0.05
	_camera.cull_mask = was.cull_mask
	_camera.attributes = was.attributes
	_camera.environment = was.environment
	add_child(_camera)
	_focus = _middle()
	var off := was.global_position - _focus
	if off.length() < 0.3:
		off = was.global_basis.z
	_yaw.x = atan2(off.x, off.z)
	_high.x = asin(clampf(off.normalized().y, -0.9, 0.95))
	_off.x = maxf(off.length(), NEAREST)
	_fov = was.fov
	_far = _off.x
	_lift = 0.0
	# (Whoever looked at the water from over it does not go under it for this.)
	_lowest = rig.min_height if was.global_position.y >= rig.min_height else -INF
	_camera.make_current()
	_aim(0.0, 0.0)


## Where you are now: the body where it lies, not where you stood.
func _middle() -> Vector3:
	if _player.vehicle:
		return _player.vehicle.global_position + Vector3.UP
	var hips: Vector3 = _player.body()._pelvis.global_position
	return hips + Vector3.UP * (0.35 if how == &"down" else 0.25)


## Of a few places behind and over you the first that has room enough, or the one that has most.
func _look_for_room() -> void:
	var wants := OFF
	if _player.vehicle:
		wants = maxf(OFF, float(_player.vehicle.def.get("camera", OFF)) * 1.2)
	var most := -1.0
	var lift := HIGH if how == &"down" else HIGH * 0.42
	var turn := ROUND
	if _player.vehicle and _player.vehicle.sitting() == "drive":
		lift = HIGH_BY_A_CAR
		turn = ROUND_A_CAR
	for round_by in TRIES_ROUND:
		for high in TRIES_HIGH:
			var yaw := _yaw.x + turn + round_by
			var room := _room(_focus, _way(yaw, lift * high), wants)
			if room > most + 0.4:
				most = room
				_yaw.y = yaw
				_high.y = lift * high
			if most >= minf(wants, ROOM):
				_off.y = wants
				return
	_off.y = maxf(most, 1.0)


static func _way(yaw: float, high: float) -> Vector3:
	return Vector3(sin(yaw) * cos(high), sin(high), cos(yaw) * cos(high))


## How far that way nothing is in between, as wide as a camera is.
func _room(from: Vector3, way: Vector3, far: float) -> float:
	var space := _player.get_world_3d().direct_space_state
	var side := way.cross(Vector3.UP).normalized() * MARGIN * 0.7
	var least := far
	var yours: Array[RID] = [_player.get_rid()]
	if _player.vehicle:
		yours.append(_player.vehicle.get_rid())
	for off: Vector3 in [Vector3.ZERO, side, -side]:
		var ray := PhysicsRayQueryParameters3D.create(from, from + off + way * (far + MARGIN), 1 | VEHICLES | Trunks.LAYER, yours)
		var hit := space.intersect_ray(ray)
		if not hit.is_empty():
			least = minf(least, from.distance_to(hit["position"]) - MARGIN)
	return maxf(least, 0.4)


func _aim(share: float, real: float) -> void:
	_focus = _focus.lerp(_middle(), 1.0 - exp(-12.0 * real))
	if _lowest > -INF:
		_focus.y = maxf(_focus.y, _lowest - 0.25)
	var yaw := lerp_angle(_yaw.x, _yaw.y, share)
	var high := lerpf(_high.x, _high.y, share)
	var wants := lerpf(_off.x, _off.y, share)
	var lifts := _lift_over(yaw, high, wants)
	_lift = move_toward(_lift, lifts, (UP_AND_DOWN.x if lifts > _lift else UP_AND_DOWN.y) * real)
	var way := _way(yaw, _raised(high, _lift))
	var room := _room(_focus, way, wants)
	_far = minf(room, _far + COMES_BACK * real)
	var from := _focus + way * _far
	from.y = maxf(from.y, _lowest)
	_camera.look_at_from_position(from, _focus)
	_camera.fov = lerpf(_fov, FOV, share)


static func _raised(high: float, by: float) -> float:
	return maxf(high, minf(high + by, HIGHEST))


## How much higher it has to go to see enough of you: nothing, if there is room as it is.
func _lift_over(yaw: float, high: float, wants: float) -> float:
	var enough := minf(SEES, wants)
	var most := _room(_focus, _way(yaw, high), wants)
	var best := 0.0
	for by in OVER_IT:
		if most >= enough:
			break
		var room := _room(_focus, _way(yaw, _raised(high, by)), wants)
		if room > most + 0.4:
			most = room
			best = by
	return best


# --- On the screen -------------------------------------------------------------------------------

func _make_words() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 5  # (over what is on the screen, under the menu and its dark)
	add_child(_layer)
	var fade := Gradient.new()
	fade.set_color(0, Color(Style.DUSK, 0.0))
	fade.set_color(1, Color(Style.DUSK, 0.92))
	fade.set_offset(0, 0.42)
	var round_it := GradientTexture2D.new()
	round_it.width = 64
	round_it.height = 64
	round_it.fill = GradientTexture2D.FILL_RADIAL
	round_it.fill_from = Vector2(0.5, 0.5)
	round_it.fill_to = Vector2(1.02, 1.02)
	round_it.gradient = fade
	_edge = TextureRect.new()
	_edge.texture = round_it
	_edge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_edge.stretch_mode = TextureRect.STRETCH_SCALE
	_line = ColorRect.new()
	_said = Style.label("", 30, Style.CREAM)
	Style.over_game(_said)
	_dark = ColorRect.new()
	_dark.color = Color(Style.DUSK, 0.0)
	for one: Control in [_edge, _line, _said, _dark]:
		one.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_layer.add_child(one)
	for one: Control in [_edge, _dark]:
		one.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _show_words() -> void:
	if _layer == null:
		_make_words()
	var key := "going_taken"
	if how == &"down":
		key = "going_under" if _player.swimming or _player.water_depth() >= FLOATS_FROM else "going_down"
	var small: bool = _world.hud.is_small()
	_said.add_theme_font_size_override("font_size", 21 if small else 30)
	_said.text = Content.t(key)
	_said.reset_size()
	_said.modulate.a = 0.0
	_line.color = Style.EMBER if how == &"down" else Style.ARMOUR
	_line.modulate.a = 0.0
	_edge.modulate.a = 0.0
	_dark.color.a = 0.0
	_layer.visible = true
	_place_words(0.0)


## Low on the left, and over it a line that runs out as the moment does.
func _place_words(share: float) -> void:
	var size := _layer.get_viewport().get_visible_rect().size
	var at := Vector2(size.x * 0.08, size.y * 0.76)
	_said.position = at
	_line.position = at - Vector2(0.0, 12.0)
	_line.size = Vector2(maxf(_said.size.x, 60.0) * (1.0 - share), 2.0)


# --- As it goes ----------------------------------------------------------------------------------

## (`delta` is the game's, and that is what is slowed.)
func _process(delta: float) -> void:
	var real := minf(delta / maxf(Engine.time_scale, 0.05), 0.1)
	time += real
	var looks: Dictionary = LOOKS[how]
	var share := smoothstep(0.0, 1.0, clampf(time / float(looks["in"]), 0.0, 1.0))
	Engine.time_scale = lerpf(1.0, looks["time"], smoothstep(0.0, 0.35, time))
	AudioServer.playback_speed_scale = lerpf(1.0, 0.8, share) if float(looks["time"]) < 1.0 else 1.0
	_world.day_night.environment.adjustment_saturation = lerpf(COLOUR, looks["colour"], share)
	_muffle.cutoff_hz = lerpf(SOUND, looks["sound"], sqrt(share))
	_aim(smoothstep(0.0, 1.0, clampf(time / (_whole - DARK), 0.0, 1.0)), real)
	var words := smoothstep(0.7, 1.3, time)
	_edge.modulate.a = share
	_said.modulate.a = words
	_line.modulate.a = words * 0.8
	_dark.color.a = clampf((time - _whole + DARK) / (DARK * 0.85), 0.0, 1.0)
	_place_words(clampf(time / _whole, 0.0, 1.0))
	if time >= _whole:
		_over()


## The menu is still to be had. All else is for this.
func _input(event: InputEvent) -> void:
	if event.is_action("menu"):
		return
	var press: bool = event.is_pressed() and not event.is_echo() and (event is InputEventKey or event is InputEventJoypadButton or event is InputEventScreenTouch or event is InputEventMouseButton)
	if press:
		skip()
	if not event is InputEventMouseMotion:
		get_viewport().set_input_as_handled()


## Over with it: into the dark from here.
func skip() -> void:
	if on and time > SKIP_AFTER:
		time = maxf(time, _whole - DARK * 0.6)


func _over() -> void:
	var then := _then
	_put_back()
	if then.is_valid():
		then.call()


## Everything as it was taken.
func _put_back() -> void:
	on = false
	how = &""
	set_process(false)
	set_physics_process(false)
	set_process_input(false)
	Engine.time_scale = 1.0
	AudioServer.playback_speed_scale = 1.0
	_world.day_night.environment.adjustment_saturation = COLOUR
	_unmuffle()
	_world.wanted.over = false
	_world.wanted.held_by = null
	if is_instance_valid(_officer):
		_officer.needed = false
		_officer._body.set_pose("stand")
	_officer = null
	_player.busy = false
	_player.away = false
	if _player.vehicle == null and not _player.thrown:
		_player.body().set_pose("stand")
	ScenePlayer.bring_back(_hidden)
	_world.touch.visible = _touch_was
	_layer.visible = false
	var rig: Node3D = _world.camera_rig
	rig.set_process(true)
	rig._camera.make_current()
	rig.snap_to_target()
	_camera.queue_free()
	_camera = null
	_then = Callable()


func _unmuffle() -> void:
	for i in range(AudioServer.get_bus_effect_count(0) - 1, -1, -1):
		if AudioServer.get_bus_effect(0, i) == _muffle:
			AudioServer.remove_bus_effect(0, i)
	_muffle = null


# --- The body ------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if how == &"down":
		if _player.vehicle == null:
			if not _player.thrown:
				_fall()  # (what you sat in has put you out)
			_drop(delta)
	elif _stage == &"afloat":
		if _player.vehicle == null:
			_player.body().swim(0.0, delta, _player.FLOAT_DEPTH)
	else:
		_led(delta)


## On through the air, along the ground to a stop, or afloat.
func _drop(delta: float) -> void:
	var goes := _player.velocity
	var deep: float = _player.water_depth()
	if deep >= FLOATS_FROM:
		if not _wet:
			_wet = true
			Audio.play_at("sounds/splash.wav", _player.global_position + Vector3.UP, clampf(-14.0 - goes.y * 1.5, -14.0, 0.0), 0.9)
		goes *= exp(-3.0 * delta)
		goes.y = lerpf(goes.y, clampf((deep - 1.0) * 1.5, -0.8, 1.0), minf(1.0, 5.0 * delta))
	elif _player.is_on_floor():
		var flat := Vector2(goes.x, goes.z).move_toward(Vector2.ZERO, DRAG * delta)
		goes = Vector3(flat.x, minf(goes.y, 0.0), flat.y)
	else:
		goes.y -= GRAVITY * delta
	_player.velocity = goes
	_player.move_and_slide()
	_player.body().lead(_player.velocity)


func _led(delta: float) -> void:
	_since += delta
	var there: bool = _come_up(delta)
	var body: Node3D = _player.body()
	var pace := 0.0
	match _stage:
		&"hands":
			if not _against and is_instance_valid(_officer):
				# (Round, for them to have your hands behind your back.)
				var away := _player.global_position - _officer.global_position
				_player.set_facing(lerp_angle(_player.facing(), atan2(-away.x, -away.z), minf(1.0, 4.0 * delta)))
			if _since > HANDS_UP.x and (there or _since > HANDS_UP.y):
				_next(&"cuffs")
				body.set_pose("cuffed")
				if is_instance_valid(_officer):
					_officer._body.set_pose("cuffs")
				_click()
		&"cuffs":
			if _since > CUFFS * 0.45 and _since - delta <= CUFFS * 0.45:
				_click()
			if _since > CUFFS:
				_next(&"led")
				_choose_the_way()
				if is_instance_valid(_officer):
					_officer._body.set_pose("holds_arm")
		&"led":
			if _to_car != Vector3.INF:
				var to := (_to_car - _player.global_position) * Vector3(1, 0, 1)
				if to.length() < 0.5:
					_next(&"at_the_car")
				else:
					_goes = to.normalized()
			pace = LED * smoothstep(0.0, 0.5, _since)
			_player.set_facing(lerp_angle(_player.facing(), atan2(-_goes.x, -_goes.z), minf(1.0, 5.0 * delta)))
		&"at_the_car":
			if _since > 0.6:
				time = maxf(time, _whole - DARK)
	var ahead := Vector3.FORWARD.rotated(Vector3.UP, _player.facing()) * pace
	_player.velocity = Vector3(ahead.x, 0.0 if _player.is_on_floor() else _player.velocity.y - GRAVITY * delta, ahead.z)
	_player.move_and_slide()
	body.animate(pace, delta)


func _next(stage: StringName) -> void:
	_stage = stage
	_since = 0.0


func _click() -> void:
	Audio.play_at("sounds/camera_click.wav", _player.global_position + Vector3.UP, -4.0, 1.7)


## Whoever has you: up to you, behind you, and then along with you. True: they are there.
func _come_up(delta: float) -> bool:
	if not is_instance_valid(_officer) or _officer.state != "chase":
		return false
	var turned := Basis(Vector3.UP, _player.facing())
	var spot := _player.global_position + turned * Vector3(BEHIND.x, 0.0, BEHIND.y)
	var to := (spot - _officer.global_position) * Vector3(1, 0, 1)
	# (Round you, not through you.)
	var ahead: float = (turned.inverse() * (_officer.global_position - _player.global_position)).z
	if ahead < 0.2 and to.length() > 0.5 and _stage == &"hands":
		var side := signf((turned.inverse() * (_officer.global_position - _player.global_position)).x + 0.01)
		to = (_player.global_position + turned * Vector3(side * 0.95, 0.0, 0.45) - _officer.global_position) * Vector3(1, 0, 1)
	var goes := minf(to.length(), (HURRIES if _stage == &"hands" else LED * 1.6) * delta)
	if to.length() > 0.02:
		var next := _officer.global_position + to.normalized() * goes
		var y: float = _officer._footing(next)
		_officer.global_position = Vector3(next.x, _player.global_position.y if is_nan(y) or absf(y - _player.global_position.y) > 0.6 else y, next.z)
	_officer._face(turned * Vector3.FORWARD if to.length() < 0.6 else to)
	_officer._body.animate(goes / maxf(delta, 0.0001) if goes > 0.002 else 0.0, delta)
	return to.length() < 0.35


## To the back door of a patrol car that stands near by, or on along whatever way is open.
func _choose_the_way() -> void:
	var from := _player.global_position
	var best := CAR_WITHIN
	for one: Node3D in get_tree().get_nodes_in_group(&"police"):
		if not one.get("hull") is AABB or not one.is_in_group(&"on_wheels") or absf(float(one.get("speed"))) > 1.0:
			continue
		var box: AABB = one.hull
		for side: float in [-1.0, 1.0]:
			var door: Vector3 = one.global_transform * Vector3(box.get_center().x + side * (box.size.x * 0.5 + 0.45), 0.0, box.get_center().z + 0.6)
			var far := from.distance_to(door)
			if far < best and _is_open(from, door):
				best = far
				_to_car = door
	if _to_car != Vector3.INF:
		return
	if _goes == Vector3.ZERO:
		_goes = Vector3.FORWARD.rotated(Vector3.UP, _player.facing())
	var most := 0.0
	var way := _goes
	for turn: float in [0.0, 0.6, -0.6, 1.2, -1.2, 2.0, -2.0, PI]:
		var tried := _goes.rotated(Vector3.UP, turn)
		var room := _open_for(from, tried)
		if room > most + 0.5:
			most = room
			way = tried
		if room >= 5.0:
			break
	_goes = way


func _is_open(from: Vector3, to: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(from + Vector3.UP, to + Vector3.UP, 1 | 4 | 8 | Trunks.LAYER)
	ray.exclude = [_player.get_rid()]
	return _player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


## So far that way there is nothing in between, and ground (m, 5 at the most).
func _open_for(from: Vector3, way: Vector3) -> float:
	var space := _player.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(from + Vector3.UP, from + Vector3.UP + way * 5.0, 1 | 4 | 8 | Trunks.LAYER)
	ray.exclude = [_player.get_rid()]
	var hit := space.intersect_ray(ray)
	var far := 5.0 if hit.is_empty() else (from + Vector3.UP).distance_to(hit["position"])
	for step in range(1, int(far) + 1):
		var at := from + way * step
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP, at + Vector3.DOWN * 0.7, 1 | 8)).is_empty():
			return step - 1.0
	return far
