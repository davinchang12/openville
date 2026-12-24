extends Node3D
## A city too big to stand there all at once. What it is (every address, every lamp) is known
## from the start (core/city_lots.gd); what you see of it comes and goes around you, a few
## milliseconds of work a frame:
## - the ground and the streets, all of them, always: next to nothing to draw or to stand on;
## - each block in full up to `built_to` metres off (core/city_block.gd), nearest first, freed
##   behind you, and what can be bumped into on it within SOLID metres;
## - every block beyond as a silhouette with lit windows (core/city_far.gd), made once, and
##   where the device asks for it those that the houses before them hide (core/city_sight.gd).
##
## Where you are looking from is the camera; where you are is the player. Whoever puts either
## somewhere else at once can ask for it to be ready there: settle().

const CityPlan := preload("res://core/city_plan.gd")
const CityLots := preload("res://core/city_lots.gd")
const CityBlock := preload("res://core/city_block.gd")
const CityFar := preload("res://core/city_far.gd")
const CitySight := preload("res://core/city_sight.gd")
const Buildings := preload("res://core/city_buildings.gd")
const PropScript := preload("res://core/prop.gd")

## By night a shop's windows light the pavement before them: most warm, a few in a color.
const SHOPLIGHT: Array[Color] = [Color(1.0, 0.76, 0.48, 0.85), Color(1.0, 0.7, 0.4, 0.8), Color(1.0, 0.84, 0.62, 0.8), Color(1.0, 0.4, 0.62, 0.75), Color(0.35, 0.85, 0.85, 0.7)]

signal block_built(block: Vector2i)
signal block_freed(block: Vector2i)
## What can be bumped into on a block is there (solids_of): before the block is to be seen.
signal block_solid(block: Vector2i)

## To the near side of a block (m).
const SOLID := 130.0
## Solid at once, however long it takes: you may be standing on it next frame.
const AT_ONCE := 45.0
## So much further before it goes again.
const LINGER := 25.0
## Microseconds of a frame for building, and while what is right in front of you is missing.
const BUDGET := 2600
const HURRY := 9000
const FRONT := 60.0
## For the first picture.
const FIRST_BUDGET := 260000
const FIRST_RADIUS := 80.0
## And when you are put down this far from where you were (m).
const ELSEWHERE := 90.0
const ELSEWHERE_BUDGET := 120000
## Seconds between two looks at what is near, and metres.
const LOOK := 0.25
const MOVED := 6.0

var lots: CityLots
var plan: CityPlan
## How high the land outside the city is: func(x, z) -> float.
var ground_at := Callable()
## Up to here a block is built (m, to its near side): what this device has room for
## (core/quality.gd sets it).
var built_to := 185.0:
	set(value):
		built_to = value
		_look_in = 0.0
## Whether what the houses round you hide is left out (core/quality.gd sets it). It takes the
## shadows of those blocks along.
var only_seen := false:
	set(value):
		if value == only_seen:
			return
		only_seen = value
		_sight.forget()
		_show_seen()
## The longest any one step of the work has taken (µs), for the tests.
var longest_step := 0

var _middles := PackedVector2Array()  # by block number
var _reach := PackedFloat32Array()
var _solid := {}  # number -> Node3D with its body and its props
var _built := {}  # number -> Node3D
var _making: CityBlock
var _solid_wanted: Array[int] = []
var _wanted: Array[int] = []
var _going: Array[int] = []
var _nearest_missing := INF
var _far_left: Array[Array] = []
var _far_making: CityFar
var _look_in := 0.0
var _looked_from := Vector3.INF
var _eye := Vector3.INF
var _feet := Vector3.INF
var _sight: CitySight
var _flags: Image
var _near: ImageTexture


func setup(p_lots: CityLots) -> void:
	name = "City"
	lots = p_lots
	plan = lots.plan
	for b in lots.by_number:
		var middle := plan.middle(b["at"])
		var reach := 0.0
		for corner: Vector2 in b["quad"]:
			reach = maxf(reach, middle.distance_to(corner))
		_middles.append(middle)
		_reach.append(reach)
		for lamp: Array in b["lamps"]:
			Materials.add_lamp(lamp[0] + lamp[1] * 1.6)
		for lot: Dictionary in b["lots"]:
			_light_the_street(lot)
	_sight = CitySight.new(lots)
	_flags = Image.create(32, (lots.by_number.size() + 31) / 32, false, Image.FORMAT_R8)
	_near = ImageTexture.create_from_image(_flags)
	Materials.far_material().set_shader_parameter("near_blocks", _near)
	_far_left = CityFar.squares(lots)
	add_child(_streets())
	add_child(_ground())


## What a building throws on the pavement at night: its shop windows warm, its neon in color.
func _light_the_street(lot: Dictionary) -> void:
	var at: Transform3D = lot["at"]
	var wide: float = lot["w"]
	match String(lot["kind"]):
		"shop", "hall":
			if lot.get("lived_in", "") == "":
				var one: Color = SHOPLIGHT[int(lot["own"]) % SHOPLIGHT.size()]
				Materials.add_glow(at * Vector3(0, 0, -1.6), one, 4.0 + wide * 0.45)
		"hotel", "club":
			var neon: Color = Buildings.NEON[int(lot["own"]) % Buildings.NEON.size()]
			for k: float in [-0.3, 0.3]:
				Materials.add_glow(at * Vector3(wide * k, 0, -2.6), neon, 9.0)
		"office", "skyscraper", "showroom":
			Materials.add_glow(at * Vector3(0, 0, -2.0), Color(0.62, 0.72, 0.85, 0.7), minf(5.0 + wide * 0.3, 11.0))


## The first picture: what is right in front of whoever starts at a place, in so many
## microseconds, and the rest over the next seconds.
func begin(at: Vector3) -> void:
	_far_left.sort_custom(func(a: Array, b: Array) -> bool: return _off(a[0]["number"], at) > _off(b[0]["number"], at))
	_look(at, at)
	_hurry(FIRST_BUDGET)


func _hurry(microseconds: int) -> void:
	var until := Time.get_ticks_usec() + microseconds
	while Time.get_ticks_usec() < until and (not _solid_wanted.is_empty() or _nearest_missing < FIRST_RADIUS):
		if not _work():
			break


## Everything there is to see and to bump into around a place, now, however long it takes.
func settle(at: Vector3) -> void:
	_look(at, at)
	while _work():
		pass


## Is a block standing there in full?
func is_built(block: Vector2i) -> bool:
	return lots.blocks.has(block) and _built.has(lots.blocks[block]["number"])


func built_count() -> int:
	return _built.size()


## The node a built block's things may be hung on: they go when it goes.
func root_of(block: Vector2i) -> Node3D:
	return _built.get(lots.blocks[block]["number"]) if lots.blocks.has(block) else null


## What is solid on a block now, or null.
func solids_of(block: Vector2i) -> StaticBody3D:
	var held: Node3D = _solid.get(lots.blocks[block]["number"]) if lots.blocks.has(block) else null
	return held.get_child(0) if held else null


## How high the highest roof within so many metres of a place is (m), solid now or not.
func roof_near(at: Vector3, metres: float) -> float:
	var high := 0.0
	for block in plan.blocks_near(Vector2(at.x, at.z), metres):
		for lot: Dictionary in lots.blocks[block]["lots"]:
			if float(lot["tall"]) <= high:
				continue
			var half := Vector2(float(lot["w"]), float(lot["d"])) * 0.5
			var middle: Vector3 = lot["at"] * Vector3(0, 0, 0.0 if lot["kind"] in ["spire", "wheel"] else half.y)
			if Vector2(middle.x - at.x, middle.z - at.z).length() < metres + half.length():
				high = float(lot["tall"])
	return high


## A place in the middle of a street, moved along it to where none of the palms down the
## middle of a wide one stand.
func between_palms(at: Vector3) -> Vector3:
	for block in plan.blocks_near(Vector2(at.x, at.z), 20.0):
		for strip: Array in CityBlock.medians(plan, block):
			if Geometry3D.get_closest_point_to_segment(at, strip[0], strip[1]).distance_to(at) > 1.0:
				continue
			var apart: float = strip[0].distance_to(strip[1]) / CityBlock.palms(strip)
			var along: float = strip[0].distance_to(at) / apart
			return strip[0].move_toward(strip[1], roundf(along) * apart)
	return at


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var feet: Vector3 = player.global_position if player else (camera.global_position if camera else Vector3.ZERO)
	var eye := camera.global_position if camera else feet
	# (Put down somewhere else: what is in front of you there before the next picture.)
	if feet.distance_to(_feet) > ELSEWHERE and _feet != Vector3.INF:
		_look(eye, feet)
		_hurry(ELSEWHERE_BUDGET)
	_look_in -= delta
	if _look_in <= 0.0 or eye.distance_to(_looked_from) > MOVED or feet.distance_to(_feet) > MOVED:
		_look(eye, feet)
	if only_seen and _sight.look(eye, _off):
		_show_seen()
	var until := Time.get_ticks_usec() + (HURRY if _nearest_missing < FRONT else BUDGET)
	while _work() and Time.get_ticks_usec() < until:
		pass


# --- What is wanted ----------------------------------------------------------------------------

## How far a place is from the near side of a block, about.
func _off(number: int, at: Vector3) -> float:
	var flat := maxf(0.0, _middles[number].distance_to(Vector2(at.x, at.z)) - _reach[number])
	return Vector2(flat, maxf(0.0, at.y - 20.0)).length()


func _look(eye: Vector3, feet: Vector3) -> void:
	_look_in = LOOK
	_looked_from = eye
	_eye = eye
	_feet = feet
	_solid_wanted.clear()
	_wanted.clear()
	_going.clear()
	_nearest_missing = INF
	var far := built_to
	var offs := {}
	for number in _middles.size():
		var off := _off(number, eye)
		var from_feet := _off(number, feet)
		var solid := minf(off, from_feet)
		offs[number] = off
		if _solid.has(number):
			if solid > SOLID + LINGER and not _built.has(number):
				_going.append(number)
		elif solid < SOLID:
			offs[number] = solid
			_solid_wanted.append(number)
		if _built.has(number):
			if off > far + LINGER:
				_going.append(number)
		elif off < far and (_making == null or _making.block["number"] != number):
			_wanted.append(number)
			_nearest_missing = minf(_nearest_missing, off)
	if _making:
		var off := _off(_making.block["number"], eye)
		if off > far + LINGER:
			_making.root.free()
			_making = null
		else:
			_nearest_missing = minf(_nearest_missing, off)
	# (The nearest last: they are taken from the end.)
	var farther := func(a: int, b: int) -> bool: return offs[a] > offs[b]
	_solid_wanted.sort_custom(farther)
	_wanted.sort_custom(farther)
	while not _solid_wanted.is_empty() and _off(_solid_wanted[-1], feet) < AT_ONCE:
		_make_solid(_solid_wanted.pop_back())


# --- One step of work ----------------------------------------------------------------------------

## The most pressing bit there is. False when there is nothing left to do.
func _work() -> bool:
	var began := Time.get_ticks_usec()
	var worked := true
	if not _solid_wanted.is_empty():
		_make_solid(_solid_wanted.pop_back())
	elif _making or not _wanted.is_empty():
		if _making == null:
			_making = CityBlock.new(lots, lots.by_number[_wanted.pop_back()], ground_at)
		elif _making.step():
			_finish()
	elif not _going.is_empty():
		_let_go(_going.pop_back())
	elif _far_making or not _far_left.is_empty():
		if _far_making == null:
			_far_making = CityFar.new(lots, _far_left.pop_back())
		elif _far_making.step():
			add_child(_far_making.mesh())
			_far_making = null
	else:
		worked = false
	longest_step = maxi(longest_step, Time.get_ticks_usec() - began)
	return worked


func _make_solid(number: int) -> void:
	var b := lots.by_number[number]
	var held := Node3D.new()
	held.add_child(CityBlock.solids(lots, b, ground_at))
	for spot: Dictionary in b["props"]:
		var prop: RigidBody3D = PropScript.new()
		prop.setup(String(spot["kind"]), spot["pos"], deg_to_rad(float(spot["yaw"])))
		held.add_child(prop)
	add_child(held)
	_solid[number] = held
	block_solid.emit(b["at"])


func _finish() -> void:
	var number: int = _making.block["number"]
	add_child(_making.root)
	_built[number] = _making.root
	_making = null
	_nearest_missing = _off(_wanted[-1], _eye) if not _wanted.is_empty() else INF
	_built[number].visible = _is_seen(number)
	_flag(number, _built[number].visible)
	_near.update(_flags)
	block_built.emit(lots.by_number[number]["at"])


func _let_go(number: int) -> void:
	if _built.has(number):
		block_freed.emit(lots.by_number[number]["at"])
		_built[number].queue_free()
		_built.erase(number)
		_flag(number, false)
		_near.update(_flags)
	elif _solid.has(number):
		_solid[number].queue_free()
		_solid.erase(number)


func _is_seen(number: int) -> bool:
	return not only_seen or not _sight.hides(number, _off(number, _eye))


## Each built block in full if it can be seen, or else what stands in for it.
func _show_seen() -> void:
	for number: int in _built:
		var seen := _is_seen(number)
		if _built[number].visible != seen:
			_built[number].visible = seen
			_flag(number, seen)
	_near.update(_flags)


func _flag(number: int, near: bool) -> void:
	_flags.set_pixel(number % 32, number / 32, Color.RED if near else Color.BLACK)


# --- What is always there --------------------------------------------------------------------------

## The asphalt of every street: a strip from corner to corner, and what lies between the
## corners where streets meet. (UV: meters from its middle, and how far that is to its kerb.)
func _streets() -> MeshInstance3D:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var corners := {}  # node -> the points round it
	for one: Array in plan.streets():
		var from: Vector2i = one[0]
		var to := from + (Vector2i(0, 1) if one[1] else Vector2i(1, 0))
		var a := plan.node(from)
		var b := plan.node(to)
		var dir := (b - a).normalized()
		var half: float = plan.width(from, one[1]) * 0.5
		var side := Vector2(-dir.y, dir.x) * half
		a += dir * plan.mouth(from, to)
		b -= dir * plan.mouth(to, from)
		var strip := PackedVector2Array([a - side, b - side, b + side, a + side])
		for k: int in [0, 1, 2, 0, 2, 3]:
			v.append(Vector3(strip[k].x, 0, strip[k].y))
			uv.append(Vector2(-half if k < 2 else half, half))
		for end: Array in [[from, a], [to, b]]:
			if not corners.has(end[0]):
				corners[end[0]] = PackedVector2Array()
			corners[end[0]].append_array([end[1] - side, end[1] + side])
	const AWAY := Vector2(100, 0)  # (from any lane: no tyres have worn it)
	for line: Vector2i in corners:
		var points: PackedVector2Array = corners[line]
		var ways: Array[Vector2i] = plan.next_to(line)
		if ways.size() == 2 and ways[0].x != ways[1].x and ways[0].y != ways[1].y:
			# (The outer corner of a bend.)
			var here := plan.node(line)
			points.append(here - (plan.node(ways[0]) - here).normalized() * plan.mouth(line, ways[1]) - (plan.node(ways[1]) - here).normalized() * plan.mouth(line, ways[0]))
		var hull := Geometry2D.convex_hull(points)
		for k in range(2, hull.size() - 1):
			_triangle(v, uv, [hull[0], hull[k - 1], hull[k]], AWAY)
	# (A pavement's corners are round: asphalt under what is cut off them.)
	const CUT := CityBlock.CURB_RADIUS * 1.4
	for b in lots.by_number:
		var q: PackedVector2Array = b["quad"]
		for k in 4:
			var at := q[k]
			_triangle(v, uv, [at, at + (q[(k + 1) % 4] - at).normalized() * CUT, at + (q[(k + 3) % 4] - at).normalized() * CUT], AWAY)
	var n := PackedVector3Array()
	n.resize(v.size())
	n.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_TEX_UV] = uv
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, Materials.street_material())
	var out := MeshInstance3D.new()
	out.name = "Streets"
	out.mesh = mesh
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out


## Three points on the ground, whichever way round, seen from above.
static func _triangle(v: PackedVector3Array, uv: PackedVector2Array, p: Array, at: Vector2) -> void:
	var order := [0, 1, 2] if (p[1] - p[0] as Vector2).cross(p[2] - p[0]) > 0.0 else [0, 2, 1]
	for k: int in order:
		v.append(Vector3(p[k].x, 0, p[k].y))
		uv.append(at)


## A floor under every cell of the plan, and on it every block's pavement, its edges sloped
## so people and wheels roll up the kerb instead of being stopped by it.
func _ground() -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Ground"
	for x in plan.across:
		for z in plan.down:
			var points := PackedVector3Array()
			for at in plan.cell_ground(plan.first + Vector2i(x, z)):
				points.append(Vector3(at.x, 0, at.y))
				points.append(Vector3(at.x, -1, at.y))
			_convex(body, points)
	const SLOPE := 0.35
	for b in lots.by_number:
		var q: PackedVector2Array = b["quad"]
		var top := CityPlan.inset(q, SLOPE, SLOPE, SLOPE, SLOPE)
		var points := PackedVector3Array()
		for k in 4:
			points.append(Vector3(q[k].x, 0, q[k].y))
			points.append(Vector3(top[k].x, CityPlan.CURB_HEIGHT, top[k].y))
		_convex(body, points)
	return body


static func _convex(body: StaticBody3D, points: PackedVector3Array) -> void:
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	var node := CollisionShape3D.new()
	node.shape = shape
	body.add_child(node)
