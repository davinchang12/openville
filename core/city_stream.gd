extends Node3D
## A city too big to stand there all at once. What it is (every address, every lamp) is known
## from the start (core/city_lots.gd); what you see of it comes and goes around you, a share
## of each frame's time and less when frames come late (_allowance):
## - the ground and the streets, all of them, always: next to nothing to draw or to stand on;
## - each block in full within `reach` metres (core/city_block.gd), nearest first, freed
##   behind you: its small things only once they can be seen, its shadows only where there
##   are any; and what can be bumped into on it (core/city_solids.gd) within `solid` metres;
## - every block beyond as a silhouette with lit windows (core/city_far.gd), made once. A
##   block that is not ready yet is still that: late, it is plain, never missing.
##
## Where you are looking from is the camera; where you are is the player. Whoever puts either
## somewhere else at once can ask for it to be ready there: settle().

const CityPlan := preload("res://core/city_plan.gd")
const CityLots := preload("res://core/city_lots.gd")
const CityBlock := preload("res://core/city_block.gd")
const CityFar := preload("res://core/city_far.gd")
const Buildings := preload("res://core/city_buildings.gd")
const CitySolids := preload("res://core/city_solids.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")
const Screen := preload("res://core/screen.gd")
const PropScript := preload("res://core/prop.gd")
const ChangeOver := preload("res://core/change_over.gd")

## By night a shop's windows light the pavement before them: most warm, a few in a color.
const SHOPLIGHT: Array[Color] = [Color(1.0, 0.76, 0.48, 0.85), Color(1.0, 0.7, 0.4, 0.8), Color(1.0, 0.84, 0.62, 0.8), Color(1.0, 0.4, 0.62, 0.75), Color(0.35, 0.85, 0.85, 0.7)]

const CROSSING_LIGHT := Color(1.0, 0.74, 0.46, 0.5)

signal block_built(block: Vector2i)
signal block_freed(block: Vector2i)
## What can be bumped into on a block is there (solids_of): before the block is to be seen.
signal block_solid(block: Vector2i)

## Solid at once, however long it takes: you may be standing on it next frame. (While nobody
## plays only what is under your feet, and while you are held where you are not even that: the
## rest is there before you are let go.)
const AT_ONCE := 14.0
const UNDERFOOT := 2.0
## And this near it is seen to whatever else there is to do and however late pictures come.
const SOON := 45.0
## So much further before it goes again.
const LINGER := 25.0
## The small things of a block are made this much before they are to be seen (m, to its
## middle), and wait for the walls of the blocks this much further off.
const FINE_AHEAD := 20.0
const FINE_LATER := 45.0
## What is behind you counts as this much further off than it is, and does not hurry anyone.
const BEHIND := 40.0
## Of the time between two pictures, what goes to building: in play, while what is right in
## front of you (FRONT, m) is missing, and under a menu, when there is nothing to disturb.
## And put down somewhere in the dark: no picture is seen until it stands there.
const SHARE := 0.16
const HURRY := 0.3
const IN_MENU := 0.5
const IN_THE_DARK := 1.0
const FRONT := 45.0
## Where pictures come late it is less, down to this much of it; but what is missing right in
## front of you is seen for as long as it is, so that is never put off as far.
const LEAST := 0.12
const LEAST_IN_FRONT := 0.25
## A piece of work is paid back in the pictures after it, but never more than this (µs): no
## piece takes so long. What does is the device standing still for a moment, and that second
## is not the city's: it would stay unbuilt for hundreds of pictures.
const MOST_OWED := 120000
## Late: this many times as long since the last one as there should be; or this many times
## as long on average over the last ten or so.
const LATE := 1.25
const LATE_ON_AVERAGE := 1.05
## A surface of a block's mesh has about this many vertices at most on a phone, and where
## there are no shadows: to hand a big one over takes too long there.
const PHONE := 85.0  # (a reach of less is one's)
const PHONE_PIECE := 9000
const PIECE := 40000
## For the first picture.
const FIRST_BUDGET := 260000
const FIRST_RADIUS := 80.0
## And when you are put down this far from where you were (m).
const ELSEWHERE := 90.0
const ELSEWHERE_BUDGET := 120000
## Seconds between two looks at what is near, and metres. (None while all that is wanted is
## there and you have not gone STOOD metres since: it would find the same.)
const LOOK := 0.25
const MOVED := 6.0
const STOOD := 2.0
## Which blocks can matter at all is asked anew after so many metres, and only those are looked
## at in between: there are many hundred.
const ROUND := 30.0

var lots: CityLots
var plan: CityPlan
## How high the land outside the city is: func(x, z) -> float.
var ground_at := Callable()
## What this device has room for (fit()): how far off (m) the near side of a block may be to
## stand there in full, and to be solid; how far its small things are drawn (m); and shadows.
var reach := 185.0
var solid := 130.0
var fine := MeshBatcher.FINE_RANGE
var shadows := true
## A menu is open, or the screen is dark: core/menu.gd says so.
var unhurried := false
## The camera is on its way over the city to where you will be (core/lead_flight.gd): nothing
## is made at once, for every picture of it is seen, and what is wanted there comes first.
var gently := false
## The longest any one step of the work has taken (µs), for the tests.
var longest_step := 0

var _middles := PackedVector2Array()  # by block number
var _halves := PackedFloat32Array()  # how far its corners are from there
var _round := PackedInt32Array()  # the blocks round you (ROUND)
var _round_from := [Vector2.INF, Vector2.INF, 0.0]  # the eye and the feet it was asked for, and how far off
var _solid := {}  # number -> Node3D with its body and its props
var _built := {}  # number -> Node3D
var _layers := {}  # number -> which of MeshBatcher's layers of it are there (a bit for each)
var _making: CityBlock
var _making_layers := 0
var _making_solid: CitySolids
var _held := false  # you stay where you were put, whatever is there (core/player.gd `away`)
var _ease := 1.0  # of the time there is for it, how much it takes: less when pictures come late
var _behind := 1.0  # how many times as long pictures take as they should, on average
var _credit := 0.0  # µs of work it may do; less than nothing after a long piece
var _solid_wanted: Array[int] = []
var _wanted: Array[Vector2i] = []  # (number, which layers of it)
var _bare := {}  # number -> true: its walls came first, and its small things are due as well
var _props: Array[Array] = []  # [the Node3D of a block's solids, what is still to be put there]
var _going: Array[int] = []
var _let_go_in := -1  # the picture the last one went in
var _nearest_missing := INF
var _far_left: Array[Array] = []
var _far_making: CityFar
var _look_in := 0.0
var _all_there := false
var _looked_from := Vector3.INF
var _eye := Vector3.INF
var _feet := Vector3.INF
var _flags: Image
var _near: ImageTexture
var _shown := {}  # number -> true: it is there in full, not what stands in for it
var _parting := {}  # number -> true: to be freed as soon as it is out of sight
var _sudden := false  # whoever asks is not looking yet: blocks come and go at once


func setup(p_lots: CityLots) -> void:
	name = "City"
	process_priority = 1  # (after whoever makes a whole thing: core/screen.gd)
	lots = p_lots
	plan = lots.plan
	for b in lots.by_number:
		var middle := plan.middle(b["at"])
		var half := 0.0
		for corner: Vector2 in b["quad"]:
			half = maxf(half, middle.distance_to(corner))
		_middles.append(middle)
		_halves.append(half)
		for lamp: Array in b["lamps"]:
			Materials.add_lamp(lamp[0] + lamp[1] * 1.6)
		for lot: Dictionary in b["lots"]:
			_light_the_street(lot)
	for x in range(plan.first.x, plan.first.x + plan.across + 1):
		for z in range(plan.first.y, plan.first.y + plan.down + 1):
			if plan.next_to(Vector2i(x, z)).size() > 2:  # (the lamps round a crossing light all of it)
				var middle := plan.node(Vector2i(x, z))
				Materials.add_glow(Vector3(middle.x, 0, middle.y), CROSSING_LIGHT, 16.0)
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


## What there is room for, by core/quality.gd.
func fit(p_reach: float, p_solid: float, detail: float, p_shadows: bool) -> void:
	reach = p_reach
	solid = p_solid
	fine = MeshBatcher.FINE_RANGE * detail
	shadows = p_shadows
	_looked_from = Vector3.INF


## Is there still something missing right in front of you, or to bump into close by?
func wanting() -> bool:
	return _nearest_missing < FRONT or _making_solid != null or _solid_is_due()


## Is there something to bump into still missing close by?
func _solid_is_due() -> bool:
	if _making_solid:
		return _off(_making_solid.block["number"], _feet) < SOON
	return not _props.is_empty() or (not _solid_wanted.is_empty() and _off(_solid_wanted[-1], _feet) < SOON)


func _hurry(microseconds: int) -> void:
	var until := Time.get_ticks_usec() + microseconds
	_sudden = true
	while Time.get_ticks_usec() < until and (not _solid_wanted.is_empty() or _nearest_missing < FIRST_RADIUS):
		if not _work():
			break
	_sudden = false


## Everything there is to see and to bump into around a place, now, however long it takes.
func settle(at: Vector3) -> void:
	_sudden = true
	for again in 2:  # (what was being made may be wanted with more to it than it was begun with)
		_look(at, at)
		while _work():
			pass
	_sudden = false


## How far a block is from a place (m).
func metres_to(block: Vector2i, at: Vector3) -> float:
	return _off(lots.blocks[block]["number"], at)


## Is a block standing there in full?
func is_built(block: Vector2i) -> bool:
	return lots.blocks.has(block) and _built.has(lots.blocks[block]["number"])


func built_count() -> int:
	return _built.size()


## The node a built block's things may be hung on: they go when it goes.
func root_of(block: Vector2i) -> Node3D:
	return _built.get(lots.blocks[block]["number"]) if lots.blocks.has(block) else null


## The blocks that are built with something of theirs that near to a place.
func built_near(at: Vector3, metres: float) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for number: int in _built:
		if _off(number, at) < metres:
			out.append(_built[number])
	return out


## What is solid on a block now, or null.
func solids_of(block: Vector2i) -> StaticBody3D:
	var held: Node3D = _solid.get(lots.blocks[block]["number"]) if lots.blocks.has(block) else null
	return held.get_child(0) if held else null


## How high the highest roof within so many metres of a place is (m), solid now or not.
func roof_near(at: Vector3, metres: float) -> float:
	var high := 0.0
	for block in plan.blocks_near(Vector2(at.x, at.z), metres):
		if _highest(block) <= high:
			continue
		for lot: Dictionary in lots.blocks[block]["lots"]:
			if float(lot["tall"]) <= high:
				continue
			var half := Vector2(float(lot["w"]), float(lot["d"])) * 0.5
			var middle: Vector3 = lot["at"] * Vector3(0, 0, 0.0 if lot["kind"] in ["spire", "wheel"] else half.y)
			if Vector2(middle.x - at.x, middle.z - at.z).length() < metres + half.length():
				high = float(lot["tall"])
	return high


var _tallest := {}  # block -> how high its highest building is


func _highest(block: Vector2i) -> float:
	if not _tallest.has(block):
		_tallest[block] = lots.blocks[block]["lots"].reduce(func(most: float, lot: Dictionary) -> float: return maxf(most, float(lot["tall"])), 0.0)
	return _tallest[block]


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
	# (Put down somewhere else: what is in front of you there before the next picture, unless
	# the screen is dark until it is there.)
	if feet.distance_to(_feet) > ELSEWHERE and _feet != Vector3.INF:
		_look(eye, feet)
		if not unhurried and not gently:
			_hurry(ELSEWHERE_BUDGET)
	_held = player != null and player.get("away") == true
	_look_in -= delta
	var moved := maxf(eye.distance_to(_looked_from), feet.distance_to(_feet))
	if moved > MOVED or (_look_in <= 0.0 and (moved > STOOD or not _all_there)):
		_look(eye, feet, -camera.global_basis.z if camera else Vector3.ZERO)
	if not unhurried and not gently:
		var until := Time.get_ticks_usec() + int(Screen.between * 1e6 * SHARE)
		while _solid_is_due() and Time.get_ticks_usec() < until:
			_work()
	var allowed := _allowance(delta)
	_credit = minf(_credit + allowed, allowed)
	if not unhurried:
		_credit -= Screen.spent()  # (somebody or something else was made in this picture)
	_all_there = false
	var began := Time.get_ticks_usec()
	while _credit > 0.0:
		var from := Time.get_ticks_usec()
		if not _work():
			_all_there = true
			break
		_credit -= mini(Time.get_ticks_usec() - from, MOST_OWED)
	Screen.spend(Time.get_ticks_usec() - began)


## How long to build in this frame (µs). A piece of work that takes longer is paid back in
## the next ones. When pictures come late there is less of it at once, and more again only
## slowly: a device that cannot keep up sees plain houses for longer, not a stumble.
func _allowance(delta: float) -> float:
	if unhurried and _held and not gently:
		return Screen.between * 1e6 * IN_THE_DARK
	_behind = lerpf(_behind, minf(delta / Screen.between, 2.0), 0.1)
	if delta > Screen.between * LATE and not unhurried:
		_ease *= 0.7
	elif _behind > LATE_ON_AVERAGE and not unhurried:
		_ease *= 0.95
	else:
		_ease += 0.02
	_ease = clampf(_ease, LEAST_IN_FRONT if _nearest_missing < FRONT else LEAST, 1.0)
	var share := IN_MENU if unhurried else (HURRY if _nearest_missing < FRONT or gently else SHARE)
	return Screen.between * 1e6 * share * _ease


# --- What is wanted ----------------------------------------------------------------------------

## How far a place is from the near side of a block, about.
func _off(number: int, at: Vector3) -> float:
	var flat := maxf(0.0, _middles[number].distance_to(Vector2(at.x, at.z)) - _halves[number])
	return Vector2(flat, maxf(0.0, at.y - 20.0)).length()


func _look(eye: Vector3, feet: Vector3, ahead := Vector3.ZERO) -> void:
	_look_in = LOOK
	_looked_from = eye
	_eye = eye
	_feet = feet
	_solid_wanted.clear()
	_wanted.clear()
	_going.clear()
	_nearest_missing = INF
	# (Looked at from afar, as under the title: what is round you is where you will be next,
	# and the houses in the picture are farther off than those of a street ever matter.)
	var away := eye.distance_to(feet) > ELSEWHERE
	var way := Vector2(ahead.x, ahead.z)
	var eye_flat := Vector2(eye.x, eye.z)
	var feet_flat := Vector2(feet.x, feet.z)
	var most := maxf(reach, solid) + LINGER
	var urgent := {}
	if eye_flat.distance_to(_round_from[0]) > ROUND or feet_flat.distance_to(_round_from[1]) > ROUND or most != _round_from[2]:
		_round_from = [eye_flat, feet_flat, most]
		_round.clear()
		for number in _middles.size():
			if _matters(number, eye_flat, feet_flat, most + ROUND):
				_round.append(number)
	for number in _round:
		if not _matters(number, eye_flat, feet_flat, most):
			continue
		var here := _middles[number]
		var from_eye := _off(number, eye)
		var from_feet := _off(number, feet)
		var near := minf(from_eye, from_feet)
		if _solid.has(number):
			if near > solid + LINGER and not _built.has(number):
				_going.append(number)
		elif near < solid and (_making_solid == null or _making_solid.block["number"] != number):
			urgent[number] = near
			_solid_wanted.append(number)
		var off := near if away else from_eye
		if off > reach + LINGER:
			if _built.has(number):
				_going.append(number)
			continue
		if off > reach:
			continue
		var middle := Vector3(here.x, 0, here.y)
		var missing := _wanted_layers(minf(eye.distance_to(middle), feet.distance_to(middle) if away else INF)) & ~int(_layers.get(number, 0))
		if _making and _making.block["number"] == number:
			missing &= ~_making_layers
		elif missing == 0:
			_bare.erase(number)
		if missing == 0:
			continue
		var behind := way.dot(here - eye_flat) < 0.0 and off > 15.0
		var put_off := BEHIND if behind else 0.0
		# (On a phone the walls by themselves: both in one go is less work, but there you would
		# wait for it.)
		var small := missing if not missing & 1 << MeshBatcher.MAIN else missing & 1 << MeshBatcher.FINE if reach < PHONE else 0
		var walls := missing & ~small
		if walls:
			urgent[Vector2i(number, walls)] = off + put_off
			_wanted.append(Vector2i(number, walls))
		if small:
			# (Where neither was there, all the walls in front of you come first, and then these.)
			urgent[Vector2i(number, small)] = put_off + (FRONT + off * 0.01 if walls or _bare.has(number) else off + FINE_LATER)
			_wanted.append(Vector2i(number, small))
		if (walls or _bare.has(number)) and not behind:
			_nearest_missing = minf(_nearest_missing, off)
	if _making:
		var off := _off(_making.block["number"], eye)
		if away:
			off = minf(off, _off(_making.block["number"], feet))
		if off > reach + LINGER:
			_making.drop()
			_making = null
		elif _making_layers & 1 << MeshBatcher.MAIN or _bare.has(_making.block["number"]):
			_nearest_missing = minf(_nearest_missing, off)
	for number: int in _built:
		_show(number)
	# (The nearest last: they are taken from the end.)
	var farther := func(a: Variant, b: Variant) -> bool: return urgent[a] > urgent[b]
	_solid_wanted.sort_custom(farther)
	_wanted.sort_custom(farther)
	var now := -1.0 if gently or _held else UNDERFOOT if unhurried else AT_ONCE
	if _making_solid and _off(_making_solid.block["number"], feet) < now:
		_make_solid()
	while not _solid_wanted.is_empty() and _off(_solid_wanted[-1], feet) < now:
		_begin_solid(_solid_wanted.pop_back())
		_make_solid()


func _matters(number: int, eye: Vector2, feet: Vector2, within: float) -> bool:
	var here := _middles[number]
	return minf(here.distance_to(eye), here.distance_to(feet)) - _halves[number] <= within or _solid.has(number) or _built.has(number)


## Which layers of a block there is any use for, its middle this far off.
func _wanted_layers(middle_off: float) -> int:
	return 1 << MeshBatcher.MAIN | (1 << MeshBatcher.SHADE if shadows else 0) | (1 << MeshBatcher.FINE if middle_off < fine + FINE_AHEAD else 0)


# --- One step of work ----------------------------------------------------------------------------

## The most pressing bit there is. False when there is nothing left to do.
func _work() -> bool:
	var began := Time.get_ticks_usec()
	var worked := true
	var far_first := _nearest_missing > FIRST_RADIUS  # (a skyline before the small things)
	if _making_solid:
		if _making_solid.step():
			_finish_solid()
	elif not _props.is_empty():
		_put_prop()
	elif not _solid_wanted.is_empty():
		_begin_solid(_solid_wanted.pop_back())
	elif not _going.is_empty() and (_sudden or _let_go_in != Engine.get_process_frames()):
		_let_go(_going.pop_back())
	elif far_first and (_far_making or not _far_left.is_empty()):
		if _far_making == null:
			_far_making = CityFar.new(lots, _far_left.pop_back())
		elif _far_making.step():
			add_child(_far_making.mesh())
			_far_making = null
	elif _making:
		if _making.step():
			_finish()
	elif not _wanted.is_empty():
		var next: Vector2i = _wanted.pop_back()
		var number := next.x
		var middle := Vector3(_middles[number].x, 0, _middles[number].y)
		var layers := _wanted_layers(minf(_eye.distance_to(middle), _feet.distance_to(middle))) & ~int(_layers.get(number, 0))
		_making_layers = layers & next.y
		if _making_layers & 1 << MeshBatcher.MAIN and layers & ~_making_layers & 1 << MeshBatcher.FINE:
			_bare[number] = true
		if _making_layers != 0:
			_making = CityBlock.new(lots, lots.by_number[number], ground_at, _making_layers, PHONE_PIECE if reach < PHONE else (0 if shadows else PIECE))
	else:
		worked = false
	longest_step = maxi(longest_step, Time.get_ticks_usec() - began)
	return worked


## (It is in the world from the first piece on: all of its shapes at once are a stumble.)
func _begin_solid(number: int) -> void:
	_making_solid = CitySolids.new(lots, lots.by_number[number], ground_at)
	var held := Node3D.new()
	held.add_child(_making_solid.body)
	add_child(held)


## All of the one that is begun.
func _make_solid() -> void:
	while not _making_solid.step():
		pass
	_finish_solid()
	while not _props.is_empty():
		_put_prop()


func _finish_solid() -> void:
	var b := _making_solid.block
	var held: Node3D = _making_solid.body.get_parent()
	_making_solid = null
	for spot: Dictionary in b["props"]:
		_props.append([held, spot])
	_solid[b["number"]] = held
	block_solid.emit(b["at"])


func _put_prop() -> void:
	var next: Array = _props.pop_back()
	if not is_instance_valid(next[0]) or next[0].is_queued_for_deletion():
		return
	var spot: Dictionary = next[1]
	var prop: RigidBody3D = PropScript.new()
	prop.setup(String(spot["kind"]), spot["pos"], deg_to_rad(float(spot["yaw"])))
	next[0].add_child(prop)


## A block for the first time, or one more of its layers.
func _finish() -> void:
	var number: int = _making.block["number"]
	var root := _making.root
	_making = null
	_layers[number] = int(_layers.get(number, 0)) | _making_layers
	if _making_layers & 1 << MeshBatcher.FINE:
		_bare.erase(number)
	var before: Node3D = _built.get(number)
	if before == null:
		_built[number] = root
	_nearest_missing = INF
	for left in _wanted:
		if not _built.has(left.x) or _bare.has(left.x):
			_nearest_missing = minf(_nearest_missing, _off(left.x, _eye))
	if before:
		for part in root.get_children():
			root.remove_child(part)
			before.add_child(part)
		root.free()
		return
	add_child(root)
	_show(number)
	block_built.emit(lots.by_number[number]["at"])


## (One in a picture: it is taken apart at the end of it, when nobody counts any more how
## long that takes.)
func _let_go(number: int) -> void:
	_let_go_in = Engine.get_process_frames()
	if _built.has(number):
		if _built[number].visible:
			_parting[number] = true
			return
		block_freed.emit(lots.by_number[number]["at"])
		_built[number].queue_free()
		_built.erase(number)
		_layers.erase(number)
		_bare.erase(number)
	elif _solid.has(number):
		_solid[number].queue_free()
		_solid.erase(number)


## In full, or what stands in for it: built round you under the title, while the picture is
## from high over another part of town, it need not be drawn yet.
func _show(number: int) -> void:
	var near := _off(number, _eye) <= reach + LINGER
	if near != _shown.has(number):
		_flag(number, 0.5)
		if near:
			_shown[number] = true
			_parting.erase(number)
			_built[number].visible = true
			ChangeOver.begin(_built[number], true, _flag.bind(number, 1.0))
		else:
			_shown.erase(number)
			ChangeOver.begin(_built[number], false, _hide.bind(number))
		if _sudden:
			ChangeOver.finish(_built[number])
		return
	if _sudden:
		ChangeOver.finish(_built[number])
	if not near and not ChangeOver.is_on(_built[number]):
		_built[number].visible = false


func _hide(number: int) -> void:
	_built[number].visible = false
	_flag(number, 0.0)
	if _parting.erase(number):
		_going.append(number)


## What stands in for a block: 0 it is there, 1 it is not, 0.5 it waits behind the block.
func _flag(number: int, away: float) -> void:
	_flags.set_pixel(number % 32, number / 32, Color(away, 0, 0))
	_near.update(_flags)


# --- What is always there --------------------------------------------------------------------------

## The asphalt of every street: a strip from corner to corner, and what lies between the
## corners where streets meet. (UV: meters from its middle, and how far that is to its kerb;
## UV2: meters along it, and how long it is, 0 where streets meet.)
func _streets() -> MeshInstance3D:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var along := PackedVector2Array()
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
			along.append(Vector2(a.distance_to(b) if k in [1, 2] else 0.0, a.distance_to(b)))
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
	along.resize(v.size())
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = along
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
