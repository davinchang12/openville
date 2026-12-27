extends Node
## The rooms you can walk into (core/room.gd): the region's "city.rooms" says which name over
## a door is which kind of room, the city's lots where they are (core/city_lots.gd). A room is
## built a little each frame as you come near and gone again once you have left it behind. It
## is drawn only from where one could see in at the door, and those in it are there only while
## one could tell who they are: from the street a row of them costs nothing.

const Plants := preload("res://core/plants.gd")
const Room := preload("res://core/room.gd")
const Screen := preload("res://core/screen.gd")

## From the camera to a room's door (m): built within the first, gone beyond the second.
const NEAR := 42.0
const FAR := 68.0
## One cannot look in from behind its front, and from before it no further off than 26 m
## (core/room.gd: seen_from). So round the back of one by more than this it is not begun: come
## round to it, you have as far to go as from NEAR.
const BACK := NEAR - 26.0
## Microseconds of a frame for building, and where there is that much left of it with you at the door
## of one that is not there yet.
const BUDGET := 1500
const HURRY := 7000
const AT_THE_DOOR := 11.0
## Nobody sees into one that is further off than this (m): it is built a step at a time, so
## far apart (s). So is any that you are not at the door of, while the street itself is still
## being built: put down somewhere else, there is only so much of a picture for both.
const OUT_OF_SIGHT := 27.0
const STEP_BY_STEP := 0.05
## Microseconds in which such a step may be joined by the next: many are much shorter.
const A_LITTLE := 400
const LOOK := 0.2
## With nothing built or moved since the last look, the next one would find the same: so many of
## those are left out (what goes by the hour is seen to by the one after).
const THE_SAME := 4
## The camera is in none but those it was this near when it was last looked (m, beyond their size).
const IN_A_LOOK := 8.0
## Those in a room come one by one, so long apart (s), and go when you are this much further
## (m) than where they came. Nobody comes for somebody who goes by faster than this (m/s).
const ONE_BY_ONE := 0.06
const LEEWAY := 4.0
const GOING_BY := 9.0
## This near its door a room is as it is, and not as from the street; it is made ready for that
## within the second. Between them it changes only while it is not in the picture.
const CLOSE := 6.0
const COMING := 13.0
const GOING_IN := 2.5

## Every place there is: {id, name, room, facade, width, depth, block}, and "counter" if it is a shop's.
var places: Array = []
## The longest any one step of the work has taken (µs), for the tests.
var longest_step := 0

var _world: Node
var _by_cell := {}  # a square of the city, NEAR wide -> the numbers in `places` of the doors in it
var _rooms := {}  # number in `places` -> Room
var _coming: Array[int] = []  # those to be begun, one a picture, the nearest last
var _people: Node3D
var _look_in := 0.0
var _step_in := 0.0
var _waited := 0  # pictures, for one with time left in it
var _next_one := 0.0
var _all_built := false  # as far as the last look goes
var _eye_was := Vector3.INF
var _view_was := Basis.IDENTITY
var _left_out := 0
var _about := []  # those the camera may be in before the next look
var _filling := []  # those that are looked into
var _you_were := Vector3.ZERO
## The camera that sees no further than the walls round it, and how far it saw before.
var _shut_in: Camera3D
var _saw := 0.0
var _hidden: Array[Node3D] = []


func setup(world: Node) -> void:
	_world = world
	places = world.city.get_meta("rooms", [])
	for n in places.size():
		_by_cell.get_or_add(_cell(places[n]["facade"].origin), []).append(n)
	_people = Node3D.new()
	_people.name = "Indoors"
	world.add_child(_people)
	GameState.crime.connect(_on_crime)
	world.day_night.hour_changed.connect(func(_hour: int) -> void:
		for room: Node3D in _rooms.values():
			room.keep_hours())
	process_priority = 2  # (after the city: core/screen.gd)
	set_process(not places.is_empty())


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var eye := camera.global_position if camera else _world.player.global_position as Vector3
	_look_in -= delta
	if _look_in <= 0.0 or eye.distance_squared_to(_eye_was) > IN_A_LOOK * IN_A_LOOK:
		_look_in = LOOK
		if not _is_as_it_was(eye, camera):
			_look(eye, camera)
	if not _coming.is_empty() and Screen.my_turn():
		_begin(_coming.pop_back())
	_work(eye, delta)
	_people_in(delta)
	_no_further(camera, eye)


func _is_as_it_was(eye: Vector3, camera: Camera3D) -> bool:
	var view := camera.global_basis * camera.fov if camera else Basis.IDENTITY
	if _all_built and _coming.is_empty() and _left_out < THE_SAME and eye.distance_squared_to(_eye_was) < 0.0025 \
			and view.x.distance_squared_to(_view_was.x) + view.z.distance_squared_to(_view_was.z) < 0.25 \
			and _you_were.distance_squared_to(_world.player.global_position) < 0.0025:
		_left_out += 1
		return true
	_eye_was = eye
	_view_was = view
	_left_out = 0
	return false


## Inside a room, with the street behind you, nothing past its walls is drawn: the city there
## is some hundred draws, and not one of them is seen. (The room has walls of its own: the
## block it is in, all one mesh, goes as well.)
func _no_further(camera: Camera3D, eye: Vector3) -> void:
	var room: Node3D = null
	for one: Variant in _about:
		if camera and is_instance_valid(one) and one.holds(eye):
			room = one
			break
	if room and not room.ready_now:
		room = null
	if room and not room.street_in(camera):
		var enough := Vector2(room.width, room.depth).length() + 2.0
		if _shut_in != camera or not is_equal_approx(camera.far, enough):
			_as_far_as_before()
			_shut_in = camera
			_saw = camera.far
			camera.far = enough
			camera.set_cull_mask_value(Plants.LAYER, false)
		if _world.city.has_method("built_near"):  # (each time: one may only now have been built)
			for block: Node3D in _world.city.built_near(eye, enough + 40.0):  # (how far off a block is, is only about right)
				if block.visible:
					block.visible = false
					_hidden.append(block)
	else:
		_as_far_as_before()


func _as_far_as_before() -> void:
	if is_instance_valid(_shut_in):
		_shut_in.far = _saw
		_shut_in.set_cull_mask_value(Plants.LAYER, true)
	_shut_in = null
	for block: Variant in _hidden:
		if is_instance_valid(block):
			block.visible = true
	_hidden.clear()


func _cell(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / NEAR), floori(at.z / NEAR))


## The numbers of the doors within a distance of a place, NEAR at most.
func _doors_near(at: Vector3, within := NEAR) -> Array[int]:
	var out: Array[int] = []
	var middle := _cell(at)
	for x in range(middle.x - 1, middle.x + 2):
		for y in range(middle.y - 1, middle.y + 2):
			for n: int in _by_cell.get(Vector2i(x, y), []):
				if at.distance_to(places[n]["facade"].origin) < within:
					out.append(n)
	return out


## So far behind a place's front that it need not be there yet.
static func round_the_back(of: Dictionary, at: Vector3) -> bool:
	var front: Transform3D = of["facade"]
	return (at - front.origin).dot(front.basis.z) > maxf(BACK, float(of["depth"]) + 1.0)


func _look(eye: Vector3, camera: Camera3D) -> void:
	var you: Vector3 = _world.player.global_position
	# (From you as from the camera: that may still be on its way to where you were put.)
	_coming.clear()
	for n in _doors_near(eye) + _doors_near(you):
		if not _rooms.has(n) and not _coming.has(n) and not (round_the_back(places[n], eye) and round_the_back(places[n], you)):
			_coming.append(n)
	_coming.sort_custom(func(a: int, b: int) -> bool: return you.distance_squared_to(places[a]["facade"].origin) > you.distance_squared_to(places[b]["facade"].origin))
	for n: int in _rooms.keys():
		var door: Vector3 = places[n]["facade"].origin
		if minf(eye.distance_to(door), you.distance_to(door)) > FAR and not _rooms[n].holds(you):
			_rooms[n].leave()
			_rooms.erase(n)
			break  # (one at a time: to take one apart takes long)
	var in_passing := you.distance_to(_you_were) > GOING_BY * LOOK
	_you_were = you
	_all_built = false
	_about.clear()
	_filling.clear()
	for room: Node3D in _rooms.values():
		if eye.distance_to(room.position) < room.width + room.depth + IN_A_LOOK:
			_about.append(room)
		var on: bool = room.ready_now and room.seen_from(eye)
		var in_view: bool = on and (camera == null or room.holds(eye) or room.street_in(camera))
		room.show_it(on, in_view)
		_near_or_far(room, eye, you, in_view)
		room.hum(on)
		if room.made_out_from(eye) or room.made_out_from(you):
			room.looked_into = room.looked_into or not in_passing
		elif not room.made_out_from(eye, LEEWAY) and not room.made_out_from(you, LEEWAY):
			room.looked_into = false
			room.clear_out()
		if room.looked_into:
			_filling.append(room)


func _near_or_far(room: Node3D, eye: Vector3, you: Vector3, in_view: bool) -> void:
	var off := _off(room, eye)
	room.expects_you = minf(off, _off(room, you)) < COMING
	if off < CLOSE or (off < COMING and not in_view):
		room.be_close(true)
	elif off > COMING:
		room.be_close(false)


## How far a place is from a room's door; nothing if it is inside.
static func _off(room: Node3D, at: Vector3) -> float:
	return 0.0 if room.holds(at) else at.distance_to(room.position)


func _begin(n: int) -> void:
	var room := Room.new()
	_world.add_child(room)
	room.setup(_world, places[n], _people)
	_rooms[n] = room
	_all_built = false


func _work(eye: Vector3, delta: float) -> void:
	_step_in -= delta
	if _all_built:
		return
	var next: Node3D = null
	var nearest := INF
	for room: Node3D in _rooms.values():
		if room.finished or (room.ready_now and not room.expects_you):
			continue
		# (What one sees when close comes after every room there is to be.)
		var off := _off(room, eye) + (FAR if room.ready_now else 0.0)
		if off < nearest:
			nearest = off
			next = room
	if next == null:
		_all_built = true
		return
	if nearest >= AT_THE_DOOR and not Screen.has_room(_waited):
		_waited += 1
		return
	_waited = 0
	var began := Time.get_ticks_usec()
	var spend := BUDGET
	if nearest < (FAR + GOING_IN if next.ready_now else AT_THE_DOOR):
		spend = clampi(int(Screen.left(Screen.FILLED_IN_FRONT)), BUDGET, HURRY)
	elif (nearest > OUT_OF_SIGHT and not next.ready_now) or (_world.city.has_method("wanting") and _world.city.wanting()):
		if _step_in > 0.0:
			return
		_step_in = STEP_BY_STEP
		spend = A_LITTLE
	var until := Time.get_ticks_usec() + spend
	var there: bool = next.ready_now
	while not next.finished and next.ready_now == there and Time.get_ticks_usec() <= until:
		var from := Time.get_ticks_usec()
		next.step()
		longest_step = maxi(longest_step, Time.get_ticks_usec() - from)
	Screen.spend(Time.get_ticks_usec() - began)


## The next one into the nearest of the rooms that are looked into.
func _people_in(delta: float) -> void:
	_next_one -= delta
	if _next_one > 0.0:
		return
	var you: Vector3 = _world.player.global_position
	var nearest: Node3D = null
	for room: Variant in _filling:
		if is_instance_valid(room) and room.looked_into and room.ready_now and room.waits_for_more() \
				and (nearest == null or room.position.distance_squared_to(you) < nearest.position.distance_squared_to(you)):
			nearest = room
	# (With you at the door they come however late a picture is, or they would be seen to.)
	if nearest and (_off(nearest, you) < AT_THE_DOOR or (nearest.next_is_ready() and Screen.my_turn())):
		nearest.let_one_in()
		_next_one = ONE_BY_ONE
	elif nearest == null:
		_next_one = ONE_BY_ONE


## All there round a place, now: for whoever is put down there.
func settle(at: Vector3) -> void:
	for n in _doors_near(at, NEAR * 0.5):
		if not _rooms.has(n):
			_begin(n)
	for room: Node3D in _rooms.values():
		while not room.ready_now or (not room.finished and _off(room, at) < CLOSE):
			room.step()
		room.be_close(_off(room, at) < CLOSE)
		if room.made_out_from(at):
			room.looked_into = true
			while room.let_one_in():
				pass
	_look_in = 0.0


# --- For whoever asks --------------------------------------------------------------------------

## The rooms that stand there now.
func built() -> Array:
	return _rooms.values()


## The room a place is in, or null.
func at(place: Vector3) -> Node3D:
	for room: Node3D in _rooms.values():
		if room.holds(place):
			return room
	return null


## The first of the places with that name or that kind of room, or {}.
func place(called: String) -> Dictionary:
	for one: Dictionary in places:
		if one["name"] == called or one["room"] == called:
			return one
	return {}


## Those with a lift to the roof.
func with_lift() -> Array:
	return places.filter(func(one: Dictionary) -> bool:
		return (Content.kinds("rooms").get(one["room"], {}).get("pieces", []) as Array).any(func(piece: Dictionary) -> bool: return piece.get("roof", false)))


func named(id: String) -> Node3D:
	for room: Node3D in _rooms.values():
		if room.id == id:
			return room
	return null


## The tills of the rooms that are open just now, as core/main.gd has its shops': {shop,
## counter, clerk}. What core/robbery.gd holds up.
func tills() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for room: Node3D in _rooms.values():
		if not room.is_open() or room.staff.is_empty() or not is_instance_valid(room.staff[0]):
			continue
		for spot: Dictionary in room.spots:
			if spot["kind"] == "till" and not spot.has("pockets"):
				out.append({"shop": room.id, "counter": room.transform * (spot["at"] as Transform3D).origin, "server": room.staff[0]})
				break
	return out


## Whoever serves in the room with that name and address, or null.
func server_of(id: String) -> Node3D:
	var room := named(id)
	return room.staff[0] if room and not room.staff.is_empty() and is_instance_valid(room.staff[0]) else null


func _on_crime(kind: String, where: Vector3, by: Node) -> void:
	for room: Node3D in _rooms.values():
		if room.ready_now:
			room.minds(kind, where, by)
