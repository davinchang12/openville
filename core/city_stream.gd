extends Node3D
## A city too big to stand there all at once. What it is (every address, every lamp) is known
## from the start (core/city_lots.gd); what you see of it comes and goes around you, a share
## of each picture's time where there is that much left of it (_allowance):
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
const Shophouse := preload("res://core/shophouse.gd")
const CitySolids := preload("res://core/city_solids.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")
const Screen := preload("res://core/screen.gd")
const PropScript := preload("res://core/prop.gd")
const ChangeOver := preload("res://core/change_over.gd")
const StreetMesh := preload("res://core/street_mesh.gd")

## By night a shop's windows light the pavement before them: most warm, a few in a color.
const SHOPLIGHT: Array[Color] = [Color(1.0, 0.76, 0.48, 0.85), Color(1.0, 0.7, 0.4, 0.8), Color(1.0, 0.84, 0.62, 0.8), Color(1.0, 0.4, 0.62, 0.75), Color(0.35, 0.85, 0.85, 0.7)]

## Where streets meet there is a little light of all the lamps round it.
const CROSSING_LIGHT := Color(1.0, 0.74, 0.46, 0.14)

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
## A block takes about so long to build on a phone (s). So what you will have gone by before that is
## behind you already, and what you will be near by then is near.
const TAKES := 1.0
## Of the time between two pictures, what goes to building: in play, while what is right in
## front of you (FRONT, m) is missing, and under a menu, when there is nothing to disturb.
## And put down somewhere in the dark: no picture is seen until it stands there.
const SHARE := 0.16
const HURRY := 0.3
const IN_MENU := 0.5
const IN_THE_DARK := 1.0
## And so long in each picture (µs) while the screen is dark and stays so until the street is there:
## nobody sees that they are long ones, and all else there is in a picture is only in their way. (For
## what the dark waits for. The blocks farther off can come when it is light.)
const UNSEEN := 250000.0
const FRONT := 45.0
## Where there is less than that left of a picture it is less, but never less than this much on
## average; and what is missing right in front of you is seen for as long as it is.
const LEAST := 0.02
const LEAST_IN_FRONT := 0.04
## A step that goes on for longer is paid back in the pictures after it, but never more than this
## (µs): what does is the device standing still for a moment.
const MOST_OWED := 10000.0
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
## The screen is dark, and the game waits for what is near you: likewise.
var unseen := false
## The camera is on its way over the city to where you will be (core/lead_flight.gd): nothing
## is made at once, for every picture of it is seen, and what is wanted there comes first.
var gently := false
## The longest any one step of the work has taken (µs), for the tests.
var longest_step := 0

var _middles := PackedVector2Array()  # by block number
var _halves := PackedFloat32Array()  # how far its corners are from there
var _solid := {}  # number -> Node3D with its body and its props
var _built := {}  # number -> Node3D
var _layers := {}  # number -> which of MeshBatcher's layers of it are there (a bit for each)
var _making: CityBlock
var _making_layers := 0
var _making_solid: CitySolids
var _held := false  # you stay where you were put, whatever is there (core/player.gd `away`)
var _went := Vector3.ZERO  # how you go along the ground, about (m/s)
var _last_at := Vector3.INF
var _owed := 0.0  # µs: the last step went on so much longer than there was time for
var _waited := 0  # so many pictures there was no time left for it
var _solid_wanted: Array[int] = []
var _wanted: Array[Vector2i] = []  # (number, which layers of it)
var _small := {}  # number -> the CityBlock its walls were made with, which knows its small things
var _bare := {}  # number -> true: its walls came first, and its small things are due as well
var _props: Array[Array] = []  # [the Node3D of a block's solids, what is still to be put there]
var _going: Array[int] = []
var _apart: Array[Node3D] = []  # what was solid, being taken apart
var _let_go_in := -1  # the picture the last one went in
var _nearest_missing := INF
var _in_front := {}  # number -> how far off, of those that are missing and not behind you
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
			Materials.add_lamp(lamp[0] + lamp[1] * 1.6 + Vector3(0, 6.5, 0), lamp[0].y + 6.5)
		for lot: Dictionary in b["lots"]:
			light_the_street(lot, lots.style_of(b["district"]), plan.walk)
		var signals := CityBlock.signals(plan, b["at"])
		for k: int in signals:
			var head: Transform3D = signals[k]
			Materials.add_shine(head * CityBlock.SIGNAL_AT, Color(1, 1, 1, 0.9), Vector2(0.12, 0.12), -head.basis.z, head.origin.y + CityBlock.SIGNAL_AT.y, 0.6, Materials.ALONG_X if k % 2 == 1 else Materials.ALONG_Z)
	for x in range(plan.first.x, plan.first.x + plan.across + 1):
		for z in range(plan.first.y, plan.first.y + plan.down + 1):
			if plan.next_to(Vector2i(x, z)).size() > 2:  # (the lamps round a crossing light all of it)
				var middle := plan.node(Vector2i(x, z))
				Materials.add_glow(Vector3(middle.x, 0, middle.y), CROSSING_LIGHT, 13.0)
	_flags = Image.create(32, (lots.by_number.size() + 31) / 32, false, Image.FORMAT_R8)
	_near = ImageTexture.create_from_image(_flags)
	Materials.far_material().set_shader_parameter("near_blocks", _near)
	_far_left = CityFar.squares(lots)
	add_child(StreetMesh.of(plan, lots.cfg))
	add_child(_ground())


## What a building throws on the street at night, and what a wet one mirrors of it: its shop
## windows warm on the pavement, its neon in color out over the asphalt. style: the "buildings" of
## its district; walk: how wide the pavement is.
static func light_the_street(lot: Dictionary, style: Dictionary, walk := 3.0) -> void:
	var at: Transform3D = lot["at"]
	var wide: float = lot["w"]
	var shines := func(where: Vector3, color: Color, size: Vector2, whose := 0.0) -> void:
		Materials.add_shine(at * where, color, size, -at.basis.z, at.origin.y + where.y, walk, whose)
	match String(lot["kind"]):
		"shop", "hall":
			if lot.get("lived_in", "") != "":
				return
			var one: Color = SHOPLIGHT[int(lot["own"]) % SHOPLIGHT.size()]
			Materials.add_glow(at * Vector3(0, 0, -1.6), one, 4.0 + wide * 0.45)
			# (Only a slab over the front has a line of neon along it, and the letters over that.)
			var canopy: String = Shophouse.look_at_place(style, at.origin)["canopy"]
			shines.call(Vector3(0, 1.45, -0.1), Color(one, 0.4), Vector2(wide * 0.36, 0.95), Materials.SHOP.get(canopy, 1.0))
			var neon := Shophouse.neon_of(style, at.origin)
			if neon.a > 0.0 and canopy == "slab":
				shines.call(Vector3(0, 3.2, -1.3), Color(neon, 1.1), Vector2(wide * 0.38, 0.25))
				if int(lot["own"]) % 5 < 3:
					Materials.add_glow(at * Vector3(0, 0, -6.0), Color(neon, 0.8), 7.5)
		"hotel", "club":
			var neon: Color = Buildings.NEON[int(lot["own"]) % Buildings.NEON.size()]
			for k: float in [-0.3, 0.3]:
				Materials.add_glow(at * Vector3(wide * k, 0, -4.2), neon, 10.0)
			if String(lot["kind"]) == "hotel":
				shines.call(Vector3(0, 4.05, -1.3), Color(neon, 1.2), Vector2(wide * 0.42, 0.5))
			else:
				shines.call(Vector3(0, 5.0, -0.5), Color(neon, 1.2), Vector2(minf(wide - 3.0, 9.0) * 0.5, 1.05))
				shines.call(Vector3(0, 1.5, -0.1), Color(neon, 0.6), Vector2(1.5, 1.3))
		"office", "skyscraper", "showroom":
			Materials.add_glow(at * Vector3(0, 0, -2.0), Color(0.62, 0.72, 0.85, 0.7), minf(5.0 + wide * 0.3, 11.0))
			shines.call(Vector3(0, 1.9, -0.1), Color(0.62, 0.72, 0.85, 0.4), Vector2(wide * 0.4, 1.4))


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
	_went = Vector3.ZERO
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
	var feet: Vector3 = player.get_global_position() if player else (camera.get_global_position() if camera else Vector3.ZERO)
	var eye := camera.get_global_position() if camera else feet
	var went := feet - _last_at
	_went = _went.lerp(went * Vector3(1, 0, 1) / delta, minf(delta * 5.0, 1.0)) if delta > 0.0 and went.length() < FRONT else Vector3.ZERO
	_last_at = feet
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
		_look(eye, feet, -camera.get_global_basis().z if camera else Vector3.ZERO)
	if not unhurried and not gently:
		var until := Time.get_ticks_usec() + int(Screen.between * 1e6 * SHARE)
		while _solid_is_due() and Time.get_ticks_usec() < until:
			_work()
	var allowed := _allowance()
	_waited = 0 if allowed > 0.0 else _waited + 1
	var owed := minf(_owed, allowed)
	_owed -= owed
	allowed -= owed
	var began := Time.get_ticks_usec()
	while Time.get_ticks_usec() - began < allowed:
		_all_there = not _work()
		if _all_there or _let_go_in == Engine.get_process_frames():
			break  # (what is freed is so at the end of the picture, and that takes long as well)
	var took := Time.get_ticks_usec() - began
	_owed += clampf(took - allowed, 0.0, MOST_OWED)
	Screen.spend(took)


## How long to build in this picture (µs). Where a picture is long as it is there is nothing, for
## some time: a device that cannot keep up sees plain houses for longer, not a stumble.
func _allowance() -> float:
	if unseen and wanting():
		return UNSEEN
	if unhurried:
		return Screen.between * 1e6 * (IN_THE_DARK if _held and not gently else IN_MENU)
	if _nearest_missing < FRONT or gently:
		return Screen.share(HURRY, LEAST_IN_FRONT, _waited, Screen.FILLED_IN_FRONT)
	return Screen.share(SHARE, LEAST, _waited)


# --- What is wanted ----------------------------------------------------------------------------

## So many shapes of what goes are taken away in one step, and so many blocks of them may wait for
## what is missing in front of you.
const SHAPES := 30
const FEW := 4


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
	_in_front.clear()
	# (Looked at from afar, as under the title: what is round you is where you will be next,
	# and the houses in the picture are farther off than those of a street ever matter.)
	var away := eye.distance_to(feet) > ELSEWHERE
	var way := Vector2(ahead.x, ahead.z)
	var eye_flat := Vector2(eye.x, eye.z)
	var feet_flat := Vector2(feet.x, feet.z)
	var most := maxf(reach, solid) + LINGER
	var soon := _went * TAKES
	var soon_flat := eye_flat + Vector2(soon.x, soon.z)
	var urgent := {}
	for number in _middles.size():
		var here := _middles[number]
		if minf(here.distance_to(eye_flat), here.distance_to(feet_flat)) - _halves[number] > most and not _solid.has(number) and not _built.has(number):
			continue  # (nearly all of them)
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
		var behind := way.dot(here - soon_flat) < 0.0 and off > 15.0 - soon.length()
		var put_off := BEHIND if behind else 0.0
		var then := off if behind else minf(off, _off(number, eye + soon))
		# (On a phone the walls by themselves: both in one go is less work, but there you would
		# wait for it.)
		var small := missing if not missing & 1 << MeshBatcher.MAIN else missing & 1 << MeshBatcher.FINE if reach < PHONE else 0
		var walls := missing & ~small
		if walls:
			urgent[Vector2i(number, walls)] = then + put_off
			_wanted.append(Vector2i(number, walls))
		if small:
			# (Where neither was there, all the walls in front of you come first, and then these.)
			urgent[Vector2i(number, small)] = put_off + (FRONT + then * 0.01 if walls or _bare.has(number) else then + FINE_LATER)
			_wanted.append(Vector2i(number, small))
		if (walls or _bare.has(number)) and not behind:
			_nearest_missing = minf(_nearest_missing, off)
			_in_front[number] = off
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
	elif not _apart.is_empty() and (_nearest_missing >= FRONT or _apart.size() > FEW):
		_take_apart()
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
		if _making_layers == 1 << MeshBatcher.FINE and _small.has(number):
			_making = _small[number]
			_small.erase(number)
			_making.make_small()
		elif _making_layers != 0:
			_making = CityBlock.new(lots, lots.by_number[number], ground_at, _making_layers, PHONE_PIECE if reach < PHONE else (0 if shadows else PIECE))
	elif not _apart.is_empty():
		_take_apart()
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
	if _making_layers & (1 << MeshBatcher.MAIN | 1 << MeshBatcher.FINE) == 1 << MeshBatcher.MAIN:
		_making.put_away()
		_small[number] = _making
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
			_nearest_missing = minf(_nearest_missing, _in_front.get(left.x, INF))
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
	if _built.has(number):
		if _built[number].visible:
			_parting[number] = true
			return
		_let_go_in = Engine.get_process_frames()
		block_freed.emit(lots.by_number[number]["at"])
		_built[number].queue_free()
		_built.erase(number)
		_layers.erase(number)
		_small.erase(number)
		_bare.erase(number)
	elif _solid.has(number):
		_apart.append(_solid[number])
		_solid.erase(number)


## Some hundred shapes in one body: all of them at once are a stumble.
func _take_apart() -> void:
	var held: Node3D = _apart[-1]
	var body := held.get_child(0)
	for n in mini(SHAPES, body.get_child_count()):
		body.get_child(-1).free()
	if body.get_child_count() == 0:
		_apart.pop_back()
		held.queue_free()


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
