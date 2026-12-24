extends Node3D
## A room you walk into straight from the street, made from a file (content/base/rooms):
##
##   "hours"    [from, to] it is open (its glass door is shut and nobody is there outside them)
##   "deep"     how far in its back wall is (m), if not all the way
##   "walls"    {color, look, dado (the color of the lower part), dado_look}
##   "floor"    {color, look}, "ceiling" and "ambient": colors
##   "pieces"   what is in it: {"put": one of core/furniture.gd, "at": [x, z], "turn": degrees}, or
##              against a wall {"by": "left", "right", "back" or "front", "at": how far along it,
##              "out": how far from it}. "times" and "step" ([x, z]) repeat a piece.
##   "aisle"    where the way through the room is (x), for whoever has to get out
##   "staff"    who works there: {"at": [x, z], "turn", "pose", "prop", "look", "way"}; the first
##              serves you and holds the till. "way": the points from there to the aisle.
##   "guests"   {"spot": kind of place (Furniture's), "count", "pose", "prop"}
##   "sells"    what one can order or buy (core/indoors.gd), "clothes" the clothes to try on
##              (core/dressing.gd), "prices" how dear it is beside others
##   "rents"    it is a flat: yours for as long as you have paid
##   "music"    a song of content/radio, "loud" (dB)
##
## x runs to the right with your back to the room, z from the street inwards, as in the
## building's own space (its facade on z = 0).
##
## The city gives the walls and what is solid about them (StreetKit's hall); this is what is
## inside, drawn in a few meshes of one material with the room's own light in it
## (core/room.gdshader). It is built in small steps (`step`), and drawn only while someone
## stands where they could see in: from the street with everything in it made of few pieces
## (RoomMesh.plain), and as it is once you are close (`be_close`).

const Person := preload("res://core/person.gd")
const Furniture := preload("res://core/furniture.gd")
const RoomMesh := preload("res://core/room_mesh.gd")
const Workers := preload("res://core/workers.gd")
const StreetKit := preload("res://core/street_kit.gd")
const Crimes := preload("res://core/crimes.gd")
const Motion := preload("res://core/body_motion.gd")

## From the building's side to where the room begins, and how high it is.
const WALL := 0.215
const HEIGHT := 2.93
## The floor is laid this much over the pavement, so that the two do not fight.
const FLOOR := 0.016
## A mesh has about this many triangles before the next is begun: none takes long to hand over.
const CHUNK := 9000
## Lamps core/room.gdshader has room for.
const LAMPS := 8
## Its floor, walls and ceiling; what stands in it as seen from the street; and as it is.
enum { SHELL, AFAR, NEAR }
const SHIRTS := ["blue", "sign_red", "mustard", "teal_dark", "olive", "wall_white", "navy", "wall_pink", "green"]
const SKINS := ["skin", "skin_tan", "skin_dark", "skin_light"]
## How fast the belt of a treadmill goes (m/s).
const RUNS := 2.8
## Hands up before they run (s).
const FROZEN := 2.6

## Which of the city's rooms it is (its name and address), what is on its sign, and its file.
var id := ""
var title := ""
var def: Dictionary = {}
var width := 0.0
var depth := 0.0
var block := Vector2i.ZERO
## Everyone who works there, whoever serves first, and everyone who came in: those who are
## there, for they are only while somebody can make them out (`looked_into`).
var staff: Array[Node3D] = []
var guests: Array[Node3D] = []
var looked_into := false
## What there is to use: see RoomMesh.spots. "taken": by a guest.
var spots: Array[Dictionary] = []
var material: ShaderMaterial
## Built, down to its door.
var ready_now := false
## And so is what one sees when close.
var finished := false
## Somebody comes near enough for that to be built, and is near enough to see it.
var expects_you := false
var close := false

var _world: Node
var _inwards := Transform3D()  # from the world to the room, which stays where it is
var _mesh := RoomMesh.new()
var _near_mesh := RoomMesh.new()
var _layers: Array[Node3D] = []
var _triangles := [0, 0, 0]  # in each of them
var _steps: Array[Callable] = []
var _here := {}  # the numbers of those that only the main thread may do
var _task := -1  # the steps up to the next of those are being done on another thread
var _on_worker := false
var _owed: Array[Array] = []  # [layer, its mesh, what is solid] that those made, for the world
var _next := 0
var _ready_after := 0  # so many steps
var _body: StaticBody3D
var _door: Node3D
var _door_shape: CollisionShape3D
var _open := false
## Who belongs there in these hours, each a call that puts them there, and how many of them
## have come.
var _due: Array[Callable] = []
var _came := 0
var _dice := RandomNumberGenerator.new()
var _moving: Array[Node3D] = []  # those of them who do not just sit there
var _frozen := {}  # guest -> seconds they still stand there with their hands up
var _music: AudioStreamPlayer3D
var _song := ""
var _people: Node3D
var _time := 0.0
var _half := 0.0


## place: one of the city's "rooms" (core/city_lots.gd): {id, name, room, facade, width, depth, block}.
func setup(world: Node, place: Dictionary, people: Node3D) -> void:
	_world = world
	_people = people
	id = place["id"]
	title = place["name"]
	def = Content.kinds("rooms").get(place["room"], {})
	name = "Room_" + String(place["room"]).get_slice(".", 1)
	transform = place["facade"]
	_inwards = transform.affine_inverse()
	width = place["width"]
	block = place["block"]
	depth = minf(float(def.get("deep", 99.0)), float(place["depth"]) - 0.215)
	_half = width * 0.5 - WALL
	_dice.seed = hash(id)
	add_to_group("room")
	visible = false
	set_process(false)
	_body = StaticBody3D.new()
	add_child(_body)
	for layer in 3:
		var holder := Node3D.new()
		add_child(holder)
		_layers.append(holder)
	_layers[NEAR].visible = false
	_mesh.plain = true
	_furnish(_mesh, AFAR)
	var strips := ceili(depth * _half * 2.0 / STRIP)
	for strip in strips:
		_steps.append(_floor.bind(strip, strips))
	for part in 2:
		_steps.append(_walls.bind(part))
	_steps.append(_skirting)
	_steps.append(_ceiling)
	_steps.append(_hand_over.bind(_mesh, SHELL))
	for step: Callable in [_light, _doorway, _open_up]:
		_here[_steps.size()] = true
		_steps.append(step)
	_ready_after = _steps.size()
	_furnish(_near_mesh, NEAR)


func _furnish(mesh: RoomMesh, layer: int) -> void:
	for piece: Dictionary in def.get("pieces", []):
		for n in int(piece.get("times", 1)):
			_steps.append(_put.bind(piece, n, mesh, layer))
	_steps.append(_hand_over.bind(mesh, layer))


## The next bit of it: first the room as it is from the street, with all there is to use and
## to bump into (`ready_now`), then what one sees when close (`finished`).
func step(at_once := true) -> void:
	if _task != -1:
		if at_once:
			Workers.wait_for(_task)
		elif WorkerThreadPool.is_task_completed(_task):
			WorkerThreadPool.wait_for_task_completion(_task)
		else:
			return
		_task = -1
		_on_worker = false
	elif not _owed.is_empty():
		_hang.callv(_owed.pop_front())
	elif not at_once and Workers.there and _next < _steps.size() and not _here.has(_next):
		_on_worker = true
		_task = WorkerThreadPool.add_task(_steps_away, false, "room")
		return
	elif _next < _steps.size():
		_steps[_next].call()
		_next += 1
	ready_now = _next >= _ready_after and _owed.is_empty()
	finished = _next >= _steps.size() and _owed.is_empty()


func busy() -> bool:
	return _task != -1 and not WorkerThreadPool.is_task_completed(_task)


func _steps_away() -> void:
	var until := _next
	while until < _steps.size() and not _here.has(until) and not (_next < _ready_after and until >= _ready_after):
		_steps[until].call()
		until += 1
	_next = until


## Everything in it as it is, or as one makes it out from the street.
func be_close(on: bool) -> void:
	close = on and finished
	_layers[NEAR].visible = close
	_layers[AFAR].visible = not close


## What it takes to draw, close to it or from the street.
func triangles(near := true) -> int:
	return _triangles[SHELL] + _triangles[NEAR if near else AFAR]


# --- What is in it --------------------------------------------------------------------------

func _put(piece: Dictionary, n: int, into: RoomMesh, layer: int) -> void:
	into.push(_place(piece, n))
	Furniture.build(into, piece.merged({"own": int(piece.get("own", 0)) + n}, true))
	into.pop()
	if into.triangles() > CHUNK:
		_hand_over(into, layer)


func _place(piece: Dictionary, n := 0) -> Transform3D:
	var every: Array = piece.get("step", [0.0, 1.0])
	var more := Vector2(every[0], every[1]) * n
	var out := float(piece.get("out", 0.0))
	var at := Vector3.ZERO
	var turn := 0.0
	var by := String(piece.get("by", ""))
	if by == "":
		at = Vector3(float(piece["at"][0]) + more.x, 0, float(piece["at"][1]) + more.y)
	else:
		var along := float(piece["at"])
		match by:
			"left":
				at = Vector3(-_half + out, 0, along + more.y)
				turn = -90.0
			"right":
				at = Vector3(_half - out, 0, along + more.y)
				turn = 90.0
			"back":
				at = Vector3(along + more.x, 0, depth - out)
			"front":
				at = Vector3(along + more.x, 0, 0.3 + out)
				turn = 180.0
	return Transform3D(Basis(Vector3.UP, deg_to_rad(turn + float(piece.get("turn", 0.0)))), at + Vector3(0, FLOOR, 0))


## Darker into the corners, and under what stands there.
func _edge(off: float) -> float:
	return lerpf(0.66, 1.0, smoothstep(0.0, 0.7, off))


## So much of the floor in one go (m²). All of it at once was the longest step there is: 4 ms
## on a fast machine, and on a phone a stumble at every shop you came by.
const STRIP := 12.0

func _floor(strip: int, strips: int) -> void:
	var how: Dictionary = def.get("floor", {})
	var shade := func(p: Vector3) -> float:
		return _edge(minf(_half - absf(p.x), depth - p.z)) * _mesh.open_floor(Vector2(p.x, p.z))
	_mesh.sheet(Vector3(-_half, FLOOR, -0.05), Vector3(0, 0, depth + 0.05), Vector3(_half * 2.0, 0, 0), 0.34,
			Furniture._color(how, "color", Color("b08a62")), Furniture._look(how, "look", RoomMesh.PLANKS), shade, strip, strips)


const DADO := 1.05

## `part`: 0 what is below the dado rail, if there is one, 1 what is above.
func _walls(part: int) -> void:
	var how: Dictionary = def.get("walls", {})
	var low := DADO if how.has("dado") else 0.0
	if part == 0 and low == 0.0:
		return
	var paint := Furniture._color(how, "color", Color("e6dccb"))
	var from := 0.0 if part == 0 else low
	var tall := low if part == 0 else HEIGHT - low
	var color := Furniture._color(how, "dado", paint) if part == 0 else paint
	var made_of := Furniture._look(how, "dado_look", RoomMesh.PANELS) if part == 0 else Furniture._look(how, "look", RoomMesh.PLAIN)
	var up := Vector3(0, tall, 0)
	var shade := func(p: Vector3) -> float:
		var off := minf(p.y, HEIGHT - p.y)
		off = minf(off, maxf(depth - p.z, _half - absf(p.x)))
		return _edge(off)
	_mesh.sheet(Vector3(-_half, from, 0.02), up, Vector3(0, 0, depth - 0.02), 0.55, color, made_of, shade)
	_mesh.sheet(Vector3(_half, from, 0.02), Vector3(0, 0, depth - 0.02), up, 0.55, color, made_of, shade)
	_mesh.sheet(Vector3(-_half, from, depth), up, Vector3(_half * 2.0, 0, 0), 0.55, color, made_of, shade)


## The boards along the foot of the walls, and the rail over the dado.
func _skirting() -> void:
	var how: Dictionary = def.get("walls", {})
	var paint := Furniture._color(how, "color", Color("e6dccb"))
	if how.has("dado"):
		var low := DADO
		for side: float in [-1.0, 1.0]:
			_mesh.hard(Vector3(0.03, 0.05, depth), Vector3(side * (_half - 0.012), low, depth * 0.5), Furniture._color(how, "dado", paint).darkened(0.25), RoomMesh.WOOD)
		_mesh.hard(Vector3(_half * 2.0, 0.05, 0.03), Vector3(0, low, depth - 0.012), Furniture._color(how, "dado", paint).darkened(0.25), RoomMesh.WOOD)
	for side: float in [-1.0, 1.0]:
		_mesh.hard(Vector3(0.03, 0.11, depth), Vector3(side * (_half - 0.014), 0.06, depth * 0.5), Furniture._color(how, "foot", Color("efe8da")))
	_mesh.hard(Vector3(_half * 2.0, 0.11, 0.03), Vector3(0, 0.06, depth - 0.014), Furniture._color(how, "foot", Color("efe8da")))
	if def.has("deep"):
		_mesh.solids.append([Transform3D(Basis(), Vector3(0, 1.5, depth + 0.06)), Vector3(_half * 2.0, 3.0, 0.12)])


func _ceiling() -> void:
	var shade := func(p: Vector3) -> float:
		return _edge(minf(_half - absf(p.x), depth - p.z))
	_mesh.sheet(Vector3(-_half, HEIGHT, 0.0), Vector3(_half * 2.0, 0, 0), Vector3(0, 0, depth), 0.75, Furniture._color(def, "ceiling", Color("efe9dc")), RoomMesh.PLAIN, shade)


## What has been put in so far, into the world. (What is solid is the same in both.)
func _hand_over(from: RoomMesh, layer: int) -> void:
	_triangles[layer] += from.triangles()
	var mesh := from.take()
	var solids: Array = from.solids.duplicate() if from == _mesh else []
	from.solids.clear()
	if _on_worker:
		_owed.append([layer, mesh, solids])
	else:
		_hang(layer, mesh, solids)


func _hang(layer: int, mesh: ArrayMesh, solids: Array) -> void:
	if mesh:
		if material == null:
			material = Materials.room_material()
		var part := MeshInstance3D.new()
		part.mesh = mesh
		part.material_override = material
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_layers[layer].add_child(part)
	for one: Array in solids:
		_solid(one[0], one[1])


func _solid(at: Transform3D, size: Vector3) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.transform = at
	_body.add_child(shape)


# --- Its light ------------------------------------------------------------------------------

## What the lamps are for the shader, and one lamp of the engine's own for whoever is in the
## room: people are not of the room's material.
func _light() -> void:
	spots = _mesh.spots
	if def.has("sells") and not spots.any(func(one: Dictionary) -> bool: return one["kind"] == "till"):
		# (No counter: one deals with whoever stands there. There is no money in their pockets.)
		spots.append({"kind": "till", "at": Transform3D(Basis(), _point(def["staff"][0]["at"]) + Vector3.UP), "pockets": true})
	var where := PackedVector4Array()
	var how := PackedVector4Array()
	var day := Color("dfe9f2").srgb_to_linear() * 1.15
	where.append(Vector4(0, 1.7, 0.35, 5.2))
	how.append(Vector4(day.r, day.g, day.b, 1.0))
	var sum := Color(0, 0, 0)
	var middle := Vector3.ZERO
	var weight := 0.001
	for lamp: Dictionary in _mesh.lamps:
		if where.size() >= LAMPS:
			break
		var color := (lamp["color"] as Color).srgb_to_linear() * float(lamp["bright"])
		var at: Vector3 = lamp["at"]
		where.append(Vector4(at.x, at.y, at.z, lamp["reach"]))
		how.append(Vector4(color.r, color.g, color.b, float(lamp["kind"])))
		sum += color
		middle += at * float(lamp["bright"])
		weight += float(lamp["bright"])
	material.set_shader_parameter("lamps", where.size())
	where.resize(LAMPS)
	how.resize(LAMPS)
	material.set_shader_parameter("lamp_at", where)
	material.set_shader_parameter("lamp_shine", how)
	var ambient := Furniture._color(def, "ambient", Color("8d8375")).srgb_to_linear()
	material.set_shader_parameter("ambient", Vector3(ambient.r, ambient.g, ambient.b))
	var lamp := OmniLight3D.new()
	lamp.light_color = (sum * (1.0 / maxf(0.001, maxf(sum.r, maxf(sum.g, sum.b))))).linear_to_srgb() if weight > 0.01 else Color("fff1d6")
	lamp.light_energy = float(def.get("on_people", 1.1))
	lamp.omni_range = maxf(5.0, depth * 0.8)
	lamp.omni_attenuation = 0.7
	lamp.position = Vector3((middle / weight).x, 2.5, maxf(4.0, (middle / weight).z))
	add_child(lamp)


# --- Its door, and who is in ------------------------------------------------------------------

func _doorway() -> void:
	var size := Vector3(StreetKit.SHOP_DOOR_WIDTH, 2.62, 0.05)
	var pane := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	pane.mesh = mesh
	pane.material_override = Content.material("glass", "glass")
	pane.position = Vector3(0, size.y * 0.5, 0.02)
	add_child(pane)
	_door = pane
	var shape := BoxShape3D.new()
	shape.size = Vector3(size.x, size.y, 0.16)
	_door_shape = CollisionShape3D.new()
	_door_shape.shape = shape
	_door_shape.position = pane.position
	_body.add_child(_door_shape)


func _open_up() -> void:
	_open = false
	keep_hours()


func is_open() -> bool:
	return _open


## Open in its hours, for everyone who belongs there; shut and empty outside them.
func keep_hours() -> void:
	if _door == null:
		return
	var in_hours: bool = _world.shop_open(def.get("hours", [0, 24]), _world.day_night.time_of_day) or not _staffed()
	# (Nobody is shut in: the door stays open for you, whoever has gone home.)
	_let(in_hours or holds(_world.player.global_position))
	if in_hours == _open:
		return
	_open = in_hours
	_send_home()
	if in_hours:
		_ask_in()
		if _staffed():
			var staff_due: Array = def.get("staff", [])
			for n in staff_due.size():
				_due.insert(n, _employed(staff_due[n]))
		if looked_into:
			let_one_in()  # (whoever serves is there when it opens)


## A flat you rent has nobody waiting in it.
func _staffed() -> bool:
	return not (def.get("rents", false) and _world.systems.has("indoors") and _world.systems["indoors"].rents(id))


func _let(through: bool) -> void:
	_door_shape.disabled = through
	_door.visible = not through


func _look_of(who: Dictionary) -> Dictionary:
	var look := {"shirt": SHIRTS[_dice.randi() % SHIRTS.size()], "pants": ["denim", "dark", "navy", "olive"][_dice.randi() % 4], "skin": SKINS[_dice.randi() % SKINS.size()]}
	return look.merged(who.get("look", {}), true)


func _employed(who: Dictionary) -> Callable:
	var at := _point(who["at"])
	var way := [transform * at]
	for point: Array in who.get("way", []):
		way.append(transform * _point(point))
	return _someone.bind(staff, &"clerk", _look_of({"look": {"shirt": "teal_dark", "pants": "dark"}.merged(who.get("look", {}), true)}), way + _way_out(at.z if who.get("way", []).is_empty() else float(who["way"][-1][1])),
			deg_to_rad(float(who.get("turn", 0.0))), String(who.get("pose", "stand")), String(who.get("prop", "")))


## [x, z] of a file, or ["left", 0.5, z]: so far from a wall.
func _point(at: Array) -> Vector3:
	if at[0] is String:
		return Vector3((-_half + float(at[1])) if at[0] == "left" else (_half - float(at[1])), 0, float(at[2]))
	return Vector3(float(at[0]), 0, float(at[1]) if float(at[1]) >= 0.0 else depth + float(at[1]))


func _way_out(z: float) -> Array:
	var aisle := float(def.get("aisle", 0.0))
	var out := [transform * Vector3(aisle, 0, z)]
	if z > 1.6:
		out.append(transform * Vector3(aisle, 0, 1.4))
	out.append(transform * Vector3(0, 0, -0.4))
	return out


func _someone(among: Array[Node3D], role: StringName, look: Dictionary, way: Array, yaw: float, pose: String, prop: String, runs := false) -> void:
	var person := Person.new()
	person.setup(role, _world.city_cfg, block, 0, 1, look)
	_people.add_child(person)
	person.post(way, transform.basis.get_euler().y + yaw, pose, prop)
	person.set_meta(&"room", id)
	person.visible = visible
	if runs:
		person.set_meta(&"runs", true)
	among.append(person)
	if not Motion.HELD.has(person._body.pose):
		_moving.append(person)


## Which places the guests of these hours take, so that some are left for you.
func _ask_in() -> void:
	for spot in spots:
		spot.erase("taken")
	for lot: Dictionary in def.get("guests", []):
		var free: Array[Dictionary] = spots.filter(func(s: Dictionary) -> bool: return s["kind"] == lot["spot"] and not s.has("taken"))
		var count := mini(int(lot.get("count", 1)), free.size() - 1 if lot["spot"] != "look" else free.size())
		for n in count:
			var spot := free[_dice.randi() % free.size()]
			free.erase(spot)
			spot["taken"] = true
			var at: Transform3D = spot["at"]
			var beside: Vector3 = at * (spot["out"] as Vector3) if spot.has("out") else at.origin
			beside.y = 0.0
			var place := at.origin - Vector3(0, FLOOR, 0) if spot["kind"] == "look" else at.origin
			var way := [transform * place, transform * beside] + _way_out(beside.z)
			var poses: Array = lot["pose"] if lot.get("pose") is Array else [lot.get("pose", "stand")]
			var props: Array = lot["prop"] if lot.get("prop") is Array else [lot.get("prop", "")]
			_due.append(_someone.bind(guests, &"guest", _look_of(lot), way, at.basis.get_euler().y, String(poses[n % poses.size()]), String(props[n % props.size()]), spot["kind"] == "run"))


## Is there anyone who belongs there and has not come yet?
func waits_for_more() -> bool:
	return _came < _due.size()


## The next of those who belong there is there. False once everyone is.
func let_one_in() -> bool:
	if _came >= _due.size():
		return false
	_due[_came].call()
	_came += 1
	return true


## Nobody is there while nobody can see them; the same people are when somebody can again.
## (Unless something goes on: a robbery, someone running or hurt.)
func clear_out() -> void:
	if _came == 0 or not _frozen.is_empty() or _robbed():
		return
	for person: Variant in staff + guests:
		if not is_instance_valid(person) or person.state != "stand":
			return
	_all_gone()


func _robbed() -> bool:
	var robbery: Node = _world.systems.get("robbery")
	return robbery != null and (robbery.now.get("shop", "") == id or int(robbery.past.get(id, {}).get("day", -1)) == _world.day_night.day)


func _all_gone() -> void:
	for person: Variant in staff + guests:
		if is_instance_valid(person):
			person.queue_free()
	staff.clear()
	guests.clear()
	_moving.clear()
	_frozen.clear()
	_came = 0


func _send_home() -> void:
	_all_gone()
	_due.clear()


## Whoever serves, if they are at their place.
func server() -> Node3D:
	var one: Node3D = staff[0] if not staff.is_empty() and is_instance_valid(staff[0]) else null
	return one if one and one.state == "stand" else null


## Is a place in the world inside this room?
func holds(at: Vector3) -> bool:
	var local := _inwards * at
	return absf(local.x) < width * 0.5 and local.z > -0.1 and local.z < depth + 0.3 and local.y > -1.0 and local.y < 3.0


# --- While you are about ------------------------------------------------------------------------

## From where someone could see in: inside, or before the door and not too far along the street.
func seen_from(eye: Vector3) -> bool:
	var local := _inwards * eye
	if local.y > 9.0 or local.y < -2.0:
		return false
	return holds(eye) or (local.z < 0.6 and local.z > -26.0 and absf(local.x) < 1.6 - local.z * 1.8)


## From where someone could tell who is in there: inside, at its front or straight over the
## street from it, and `more` metres beyond.
func made_out_from(eye: Vector3, more := 0.0) -> bool:
	var local := _inwards * eye
	if local.y > 9.0 or local.y < -2.0:
		return false
	return holds(eye) or (local.z < 0.6 and local.z > -20.0 - more and absf(local.x) < width * 0.5 + 1.0 + more - local.z * 0.3)


## Is any of its front, where the street shows, in that camera's picture?
func street_in(camera: Camera3D) -> bool:
	var front := PackedVector3Array()
	# (A little more than there is: the camera may turn before anyone asks again.)
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 4.5), Vector2(-1, 4.5)]:
		front.append(transform * Vector3(corner.x * (width * 0.5 + 0.6), corner.y, 0.05))
	for side: Plane in camera.get_frustum():
		front = Geometry3D.clip_polygon(front, side)
	return not front.is_empty()


## in_view: some of it is in the picture, so that those in it had better move.
func show_it(on: bool, in_view: bool) -> void:
	set_process(in_view or not _frozen.is_empty())
	if on == visible:
		return
	visible = on
	for person: Variant in staff + guests:
		if is_instance_valid(person) and person.state == "stand":
			person.visible = on


func _process(delta: float) -> void:
	_time += delta
	for person: Variant in _moving:
		if is_instance_valid(person) and person.state == "stand":
			_move(person, delta)
	for person: Variant in _frozen.keys():
		if not is_instance_valid(person):
			_frozen.erase(person)
			continue
		_frozen[person] -= delta
		if _frozen[person] <= 0.0:
			_frozen.erase(person)
			person.needed = false
			person.flee(_world.player.global_position)


## Someone at their place, doing what they do there. (Standing, a person costs nothing and
## moves nothing: core/person.gd.)
func _move(person: Node3D, delta: float) -> void:
	var body: Node3D = person._body
	var own := float(person.get_instance_id() % 97) / 97.0
	match body.pose:
		"press":
			body.stage(0.5 + 0.5 * sin(_time * 1.9 + own * TAU))
		"hands_up" when not staff.is_empty() and person == staff[0]:
			pass  # (held up: core/robbery.gd has them)
		_:
			body.animate(RUNS if person.has_meta(&"runs") else 0.0, delta)


## A crime in here, or a gun held up: those in the room mind, whatever they notice of the
## street. Some put their hands up first.
func minds(kind: String, where: Vector3, by: Node) -> void:
	if Crimes.TABLE[kind]["reported"] <= 0.0 or not holds(where):
		return
	var n := 0
	for person: Variant in guests + staff:
		if not is_instance_valid(person) or person.state != "stand" or person == by or _frozen.has(person):
			continue
		n += 1
		if not staff.is_empty() and person == staff[0]:
			continue  # (theirs is a robbery to answer: core/robbery.gd, or they run as clerks do)
		if n % 2 == 1:
			person.needed = true  # (held where they are: they do not run of their own accord)
			person._put_away("stand")
			person._body.set_pose("hands_up")
			_frozen[person] = FROZEN + 0.4 * n
			if not _moving.has(person):
				_moving.append(person)
			set_process(true)
		else:
			person.flee(where)


## Another song than the usual one: put on for you.
func play(song: String) -> void:
	_song = song
	if _music:
		_music.queue_free()
		_music = null
	hum(true)


## Whoever works here goes, or comes back, as it is just now.
func keep_staff() -> void:
	_open = false
	keep_hours()


func hum(on: bool) -> void:
	var song := _song if _song != "" else String(def.get("music", ""))
	if song == "" or (_music == null and not on):
		return
	if _music == null:
		var file := "res://content/radio/%s.mp3" % song
		if not FileAccess.file_exists(file):
			return  # (a browser fetches its songs one by one, for the radio alone)
		var stream := AudioStreamMP3.new()
		stream.data = FileAccess.get_file_as_bytes(file)
		stream.loop = true
		_music = AudioStreamPlayer3D.new()
		_music.stream = stream
		_music.bus = &"Music" if AudioServer.get_bus_index(&"Music") >= 0 else &"Master"
		_music.volume_db = float(def.get("loud", -14.0))
		_music.unit_size = 6.0
		_music.max_distance = 22.0
		_music.position = Vector3(0, 2.4, depth * 0.6)
		add_child(_music)
	if on != _music.playing:
		if on:
			_music.play(fmod(Time.get_ticks_msec() * 0.001, 60.0))
		else:
			_music.stop()


func _exit_tree() -> void:
	if _task != -1:
		Workers.wait_for(_task)
		_task = -1


func leave() -> void:
	_send_home()
	queue_free()
