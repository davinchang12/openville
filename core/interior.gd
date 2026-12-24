extends Node3D
## A room of the city furnished from a file (content/regions/<region>/interiors/): the city
## gives the walls (a landmark with "interior", CityBuilder's "halls"), and this everything
## between them: partitions, furniture, doors, lamps, whoever serves there, and the places
## missions know by name ("spots", core/places.gd).
##
## Everything is measured in the building's own space: [x, y, depth], x to the right as you
## stand with your back to it, depth from the street inwards ("back": true: from the back wall
## towards the street). "side": "left" or "right" puts it "offset" metres from that wall
## whatever its x. So the same file fits a narrow bank and a wide one.

const Person := preload("res://core/person.gd")
const WALL := 0.2
## What is in the room is drawn from this near (m): from further off the walls are all there
## is to see of it.
const SEEN_WITHIN := 45.0

## What it is to the city: the landmark's role.
var role := ""
var def: Dictionary = {}
var width := 0.0
var depth := 0.0

var _world: Node
var _body: StaticBody3D
var _doors := {}  # name -> {"node", "shape", "swing", "seconds", "open" (0..1), "held"}
var _clerk: Node3D
var _way: Array[Vector3] = []


## hall: one of the city's "halls": {role, facade: Transform3D, width, depth, interior}.
func setup(p_world: Node, hall: Dictionary) -> void:
	_world = p_world
	role = hall["role"]
	def = Content.interiors.get(hall["interior"], {})
	name = "Interior_" + role
	transform = hall["facade"]
	width = hall["width"]
	depth = hall["depth"]
	add_to_group("interior")
	_body = StaticBody3D.new()
	add_child(_body)
	for wall: Dictionary in def.get("walls", []):
		_partition(wall)
	for floor_: Dictionary in def.get("floors", []):
		_carpet(floor_)
	for piece: Dictionary in def.get("pieces", []):
		_put(piece)
	for lamp: Dictionary in def.get("lamps", []):
		_lamp(_at(lamp["at"], lamp))
	for door: String in def.get("doors", {}):
		_hang(door, def["doors"][door])
	for point: Array in def.get("clerk", {}).get("way", []):
		_way.append(transform * _at([point[0], 0.0, point[1]]))
	set_process(false)
	_world.day_night.hour_changed.connect(func(_h: int) -> void: keep_hours())
	keep_hours()


func _at(point: Array, of := {}) -> Vector3:
	var x := float(point[0])
	var z := float(point[2])
	var wall := width * 0.5 - WALL
	match of.get("side", ""):
		"left": x = -wall + float(of.get("offset", 0.0))
		"right": x = wall - float(of.get("offset", 0.0))
	return Vector3(x, float(point[1]), depth - z if of.get("back", false) else z)


func _block(size: Vector3, at: Vector3, turn := 0.0) -> CollisionShape3D:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = at
	shape.rotation.y = turn
	_body.add_child(shape)
	return shape


func _slab(size: Vector3, at: Vector3, color: String, kind := "") -> void:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = Content.material(color, kind)
	node.position = at
	node.visibility_range_end = SEEN_WITHIN
	add_child(node)


## A wall from side to side with a way through it.
func _partition(wall: Dictionary) -> void:
	var z := _at([0, 0, wall["depth"]], wall).z
	var tall: float = wall["tall"]
	var inner := width * 0.5 - WALL
	var gap: Array = wall.get("gap", [inner, inner])
	var pieces := [[-inner, float(gap[0]), 0.0, tall], [float(gap[1]), inner, 0.0, tall], [float(gap[0]), float(gap[1]), float(wall.get("gap_tall", tall)), tall]]
	for one: Array in pieces:
		var size := Vector3(one[1] - one[0], one[3] - one[2], WALL)
		if size.x < 0.02 or size.y < 0.02:
			continue
		var at := Vector3((one[0] + one[1]) * 0.5, (one[2] + one[3]) * 0.5, z)
		_slab(size, at, wall["color"], wall.get("material", "paint"))
		_block(size, at)


func _carpet(cloth: Dictionary) -> void:
	var from := _at([0, 0, cloth["from"]], cloth).z
	var to := _at([0, 0, cloth["to"]], cloth).z
	_slab(Vector3(minf(float(cloth["width"]), width - 0.5), 0.012, absf(to - from)), Vector3(0, 0.046, (from + to) * 0.5), cloth["color"], cloth.get("material", "cloth"))


func _put(piece: Dictionary) -> void:
	var model := Content.build_model(piece["model"])
	model.seen_within(SEEN_WITHIN)
	model.position = _at(piece["at"], piece)
	model.rotation.y = deg_to_rad(float(piece.get("turn", 0.0)))
	add_child(model)
	if piece.get("solid", false):
		var box: AABB = model.get_meta("aabb")
		_block(box.size, model.transform * box.get_center(), model.rotation.y)


func _lamp(at: Vector3) -> void:
	var lamp := OmniLight3D.new()
	lamp.omni_range = 6.0
	lamp.light_energy = 1.3
	lamp.light_color = Color("fff1d6")
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 30.0
	lamp.distance_fade_length = 10.0
	lamp.position = at
	add_child(lamp)


# --- Its doors --------------------------------------------------------------------------

func _hang(door_name: String, door: Dictionary) -> void:
	var size := Vector3(float(door["size"][0]), float(door["size"][1]), 0.16)
	var at := _at(door["at"], door)
	var hinge := Node3D.new()
	hinge.position = at + Vector3(float(door.get("hinge", 0.0)), 0, 0)
	add_child(hinge)
	if door.get("glass", false):
		var pane := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(size.x, size.y - 0.1, 0.05)
		pane.mesh = mesh
		pane.position.y = size.y * 0.5
		pane.material_override = Content.material("glass", "glass")
		hinge.add_child(pane)
	else:
		var model := Content.build_model(door["model"])
		model.seen_within(SEEN_WITHIN)
		model.position.x = -float(door.get("hinge", 0.0))
		hinge.add_child(model)
	_doors[door_name] = {"node": hinge, "shape": _block(size, at + Vector3(0, size.y * 0.5, 0)), "swing": deg_to_rad(float(door.get("swing", 0.0))),
		"seconds": maxf(float(door.get("seconds", 0.0)), 0.01), "open": 0.0, "held": false}


## Opens a door and keeps it open, whatever the hour, until `shut`.
func open(door_name: String) -> void:
	_doors[door_name]["held"] = true
	_let(door_name, true)


func shut(door_name: String) -> void:
	_doors[door_name]["held"] = false
	_let(door_name, false)
	keep_hours()


func is_open(door_name: String) -> bool:
	return (_doors[door_name]["shape"] as CollisionShape3D).disabled


## A glass door is out of the way at once, a heavy one swings (`_process`).
func _let(door_name: String, through: bool) -> void:
	var door: Dictionary = _doors[door_name]
	door["shape"].disabled = through
	if door["swing"] == 0.0:
		door["node"].visible = not through
	elif is_inside_tree():
		set_process(true)


func _process(delta: float) -> void:
	var moving := false
	for door: Dictionary in _doors.values():
		if door["swing"] == 0.0:
			continue
		var want := 1.0 if door["shape"].disabled else 0.0
		door["open"] = move_toward(door["open"], want, delta / door["seconds"])
		door["node"].rotation.y = door["swing"] * smoothstep(0.0, 1.0, door["open"])
		moving = moving or door["open"] != want
	set_process(moving)


## Open in its hours, with someone at the counter; shut outside them.
func keep_hours() -> void:
	var hours: Array = def.get("hours", [0, 24])
	var in_hours: bool = _world.shop_open(hours, _world.day_night.time_of_day)
	if _doors.has("front") and not _doors["front"]["held"]:
		_let("front", in_hours)
	if in_hours and _clerk == null and not _way.is_empty():
		_clerk = Person.new()
		var look: Dictionary = Content.people.get(def["clerk"].get("who", ""), {}).get("look", {})
		_clerk.setup(&"clerk", GameState.region().get("city", {}), _block_of(_way[-1]), 0, 1, look)
		_world.clerk_root.add_child(_clerk)
		_clerk.post(_way, transform.basis.get_euler().y)
	elif not in_hours and is_instance_valid(_clerk):
		_clerk.queue_free()
		_clerk = null


## The block of the city's grid a place is on, or in front of.
static func _block_of(at: Vector3) -> Vector2i:
	var city: Dictionary = GameState.region().get("city", {})
	var road := float(city.get("road_width", 12.0))
	var cell := float(city.get("block_size", 40.0)) + road
	return Vector2i(floori((at.x - road * 0.5) / cell), floori((at.z - road * 0.5) / cell))


# --- Places in it -----------------------------------------------------------------------

func spot(spot_name: String) -> Transform3D:
	var place: Dictionary = def.get("spots", {}).get(spot_name, {})
	if place.is_empty():
		return Transform3D(Basis.IDENTITY, Vector3.INF)
	return global_transform * Transform3D(Basis(Vector3.UP, deg_to_rad(float(place.get("turn", 0.0)))), _at(place["at"], place))
