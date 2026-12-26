extends Node3D
## What stands beside the roads out of town: a rail where they bend sharply or the land falls
## away, posts with reflectors, a power line down one side, fences along the fields with their
## gates, boards that say where the road goes, signs before sharp bends, and what people have
## put there (core/roadside_things.gd): how often each comes is the region's "world.roadsides",
## one table for near the towns and one for further out. Where each stands goes by the road and
## the land there and nothing else, so it is always the same.
##
## Every road is cut into pieces. One is surveyed and put up as you come near it, a little in
## each picture that has room (core/screen.gd), and gone again well behind you. The rail and
## the poles are solid; a post or a length of fence gives way to a car (core/prop.gd).

const MeshBatcher := preload("res://core/mesh_batcher.gd")
const CityShapes := preload("res://core/city_shapes.gd")
const RoadNetwork := preload("res://core/road_network.gd")
const Prop := preload("res://core/prop.gd")
const Fence := preload("res://core/fence.gd")
const Screen := preload("res://core/screen.gd")
const Things := preload("res://core/roadside_things.gd")

## Points of the road (8 m apart) to a piece.
const POINTS := 16
## How near the middle of a piece is when it is put up and when it is taken down (m).
const UP_FROM := 330.0
const DOWN_FROM := 400.0
const SEEN := 320.0
const WIRES_SEEN := 170.0
const LOOK := 0.3
## Off the road's edge (m): the rail, the posts, the poles, the fences, the boards.
const RAIL_OFF := 1.3
const POST_OFF := 1.0
const POLE_OFF := 3.4
const FENCE_OFF := 6.0
const BOARD_OFF := 2.4
const BOARD_WITHIN := 25  # points further out, if there is no room sooner
## A rail stands outside a bend that turns so much in 32 m, and gets arrows where it turns more;
## and where the land is so far down (m) this far from the road's edge.
const BEND := 0.42
const SHARP := 0.62
const DROP := 3.2
const DROP_AT := 13.0
const LEAST_RAIL := 3  # points in a row
## A field for a fence is at least so many points long, and its far side so far off the road (m).
const LEAST_FIELD := 5
const FIELD_OFF := 12.0
## Races that go round a village over its fields cross the roads into it: those are kept free so
## far to either side of the way from place to place (m; they go round what is in it).
const RACE_ROOM := 40.0
## And about a bus stop, with its sign and its shelter.
const STOP_ROOM := 12.0
const POST_EVERY := 3
const POLE_EVERY := 5
const POLE_HIGH := 8.2
const SAG := 0.7
const SECTION := 4.0  # of a fence (m)
const IN_THE_GROUND := 0.1  # so much of a post
const FOLD := 0.3  # where the land dips or rises more under a length of fence there is none
## A knocked post or fence lies there so long (s).
const LIES := 25.0

## As near to the edge of a town as this (m) what stands there is what people of a town put up.
const BY_TOWN := 420.0
## What stands on it is on land that rises or falls no more than this from the road (m).
const LEVEL := 0.75
## And no more wooded than this, if it is deeper than that: a tree may stand two metres off a road.
const WOODED := 0.05
const IN_A_WOOD := 2.1
## Water goes under a road where the land so far off its edge is so much lower, and no more, and
## falls so much within a step or two: its bank. One piece of road in so many has a culvert at the
## foot of that, if there is a place after so many looks (m).
const DITCH := Vector2(0.8, 4.0)
const DITCH_AT := 6.0
const BANK := 0.5
const DITCH_EVERY := 2
const LOOKS := 3
const GATE := 4.0  # half the gap it stands in
## A sign says so before a bend that turns this much in 16 m (rad; 0.16 is a curve of 100 m),
## so many points before it.
const WINDS := 0.16
const WARNS := 9
const STONE_EVERY := 125  # points: a kilometre

const STEEL := Color("a9b0b4")
const POLE_WOOD := Color("6f5a45")
const BOARD := Color("1f6b3a")

var _gen: RefCounted
var _city := ""
var _pieces: Array[Dictionary] = []  # {edge, from, middle}
var _raced: Array[PackedVector2Array] = []  # the places of each such race, and back to the first
var _boards: Array[Vector2i] = []  # of each road: the points where they stand
var _stops: Array[Vector2] = []
var _rules := {}  # the region's "world.roadsides"
var _up: Dictionary = {}  # number of a piece -> Node3D
var _making: Making
var _look := 0.0
var _waited := 0


## What gives way when a vehicle hits it (core/vehicle.gd asks for `knock`).
class Loose extends StaticBody3D:
	var kind := ""
	var drawn: MultiMesh
	var nth := 0

	func knock(velocity: Vector3, at: Vector3) -> void:
		if Vector2(velocity.x, velocity.z).length() < 1.5 or collision_layer == 0:
			return
		collision_layer = 0
		drawn.set_instance_transform(nth, Transform3D(Basis.from_scale(Vector3.ZERO), position))
		var fallen := Prop.new()
		fallen.setup(kind, position, rotation.y)
		get_parent().add_child(fallen)
		fallen.knock(velocity, at)
		get_tree().create_timer(LIES).timeout.connect(fallen.queue_free)
		queue_free()


## A piece of road being surveyed, a point at a time, and what that has found so far.
class Making:
	var number := 0
	var at := 0
	var clear := {-1.0: PackedByteArray(), 1.0: PackedByteArray()}  # nothing in the way of what stands there
	var railed := {-1.0: PackedByteArray(), 1.0: PackedByteArray()}
	var bends := PackedFloat32Array()
	var field := PackedByteArray()  # on the side without the power line: open and level
	var root: Node3D
	var left: Array[Callable] = []  # what is still to be put up
	var shares := {}  # what may still come beside it -> how often
	var dice := RandomNumberGenerator.new()
	var thing := {}  # {what, at: which point of it, side}, or nothing


func setup(gen: RefCounted, region: Dictionary) -> void:
	_gen = gen
	_city = region["name"]["en"]
	_rules = region["world"].get("roadsides", {})
	for line: Dictionary in region["world"].get("buses", {}).get("lines", []):
		for stop: Dictionary in line["stops"]:
			_stops.append(Vector2(stop["at"][0], stop["at"][1]))
	var edges: Array = gen.roads.edges
	for edge in edges.size():
		var points: PackedVector3Array = edges[edge]["points"]
		for from in range(0, points.size() - 1, POINTS):
			_pieces.append({"edge": edge, "from": from, "middle": points[mini(from + POINTS / 2, points.size() - 1)]})
	for race: Dictionary in Content.kinds("races").values():
		for leg: Dictionary in race["legs"]:
			if leg["way"] == "country":
				_keep_free_for(leg["through"])
	for edge in edges.size():
		_boards.append(Vector2i(_board_at(edge, 1), _board_at(edge, -1)))


## A race whose places are named by the village they lie round ("round", core/town_places.gd).
func _keep_free_for(through: Array) -> void:
	var way := PackedVector2Array()
	for where: Dictionary in through:
		for town: Dictionary in _gen.roads.settlements:
			if where.get("round", "") == town["name"]:
				way.append((town["center"] as Vector2) + Vector2.RIGHT.rotated(deg_to_rad(float(where.get("angle", 0.0)))) * (float(town["radius"]) + float(where["out"])))
	if way.size() > 1:
		way.append(way[0])
		_raced.append(way)


## The point of a road where the board for whoever leaves the town at its beginning (way 1) or
## its end (-1) stands: a little out of town, where there is room. -1: nowhere.
func _board_at(edge: int, way: int) -> int:
	var road: Dictionary = _gen.roads.edges[edge]
	var points: PackedVector3Array = road["points"]
	var town := _town_at(road["a"] if way > 0 else road["b"])
	var off := int((float(town.get("radius", 55.0)) + 45.0) / RoadNetwork.STEP)
	for on in range(off, mini(off + BOARD_WITHIN, points.size() / 2)):
		var k := on if way > 0 else points.size() - 1 - on
		if not road["deck"][k] and is_free(_beside(points, k, way, BOARD_OFF)):
			return k
	return -1


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	_look -= delta
	if _look <= 0.0:
		_look = LOOK
		_look_round(camera.global_position)
	if _making == null:
		return
	if not Screen.has_room(_waited):
		_waited += 1
		return
	_waited = 0
	if _making.at > 0 and _surveyed() and not Screen.my_turn():
		return
	var began := Time.get_ticks_usec()
	_get_on()
	Screen.spend(Time.get_ticks_usec() - began)


## Takes down what is far behind and begins with the nearest that is missing.
func _look_round(eye: Vector3) -> void:
	for number: int in _up.keys():
		if (_pieces[number]["middle"] as Vector3).distance_to(eye) > DOWN_FROM:
			_up[number].queue_free()
			_up.erase(number)
	if _making and _making.root == null and (_pieces[_making.number]["middle"] as Vector3).distance_to(eye) > DOWN_FROM:
		_making = null
	if _making:
		return
	var nearest := UP_FROM
	for number in _pieces.size():
		var off: float = (_pieces[number]["middle"] as Vector3).distance_to(eye)
		if off < nearest and not _up.has(number):
			nearest = off
			_making = _making if _making else Making.new()
			_making.number = number


## All there is round a place, at once (where a picture is taken: tests/look.gd).
func settle(at: Vector3) -> void:
	while _making:
		_get_on()
	_look_round(at)
	while _making:
		while _making:
			_get_on()
		_look_round(at)


func _last() -> int:
	var piece := _pieces[_making.number]
	return mini(POINTS, _gen.roads.edges[piece["edge"]]["points"].size() - 1 - int(piece["from"]))


func _surveyed() -> bool:
	return _making.at > _last()


## A point surveyed, or one more kind of thing put up.
func _get_on() -> void:
	var piece := _pieces[_making.number]
	var points: PackedVector3Array = _gen.roads.edges[piece["edge"]]["points"]
	if not _surveyed():
		_survey(points, piece["from"] + _making.at, piece["edge"])
		_making.at += 1
		return
	if _making.root == null:
		_making.root = Node3D.new()
		add_child(_making.root)
		_making.shares = _shares(points[piece["from"]])
		_making.dice.seed = hash([piece["edge"], piece["from"], "beside the road"])
		_making.left = [_firm.bind(_making.root, points, piece["edge"], piece["from"], _last()), _posts.bind(_making.root, points, piece["from"], _last())]
		if _is_fenced(piece["edge"], piece["from"]):
			_making.left.append(_fence.bind(_making.root, points, piece["from"], -_line_side(piece["edge"])))
		return
	if not _making.shares.is_empty():
		_choose(points, piece["edge"], piece["from"])
		return
	(_making.left.pop_front() as Callable).call()
	if _making.left.is_empty():
		_up[_making.number] = _making.root
		_making = null


# --- What the land is like there ----------------------------------------------------------

static func _way(points: PackedVector3Array, k: int) -> Vector3:
	return ((points[mini(k + 1, points.size() - 1)] - points[maxi(k - 1, 0)]) * Vector3(1, 0, 1)).normalized()


## To the right of whoever drives from the road's beginning to its end.
static func _right(points: PackedVector3Array, k: int) -> Vector3:
	var way := _way(points, k)
	return Vector3(-way.z, 0, way.x)


func _survey(points: PackedVector3Array, k: int, edge: int) -> void:
	var here := points[k]
	var right := _right(points, k)
	var bend := _bend(points, k)
	_making.bends.append(bend)
	var deck: PackedByteArray = _gen.roads.edges[edge]["deck"]
	for side: float in [-1.0, 1.0]:
		var foot := here + right * side * (RoadNetwork.HALF_WIDTH + RAIL_OFF)
		var free: bool = not deck[k] and is_free(foot)
		_making.clear[side].append(int(free))
		var far := here + right * side * (RoadNetwork.HALF_WIDTH + DROP_AT)
		_making.railed[side].append(int(free and (bend * side < -BEND or _gen.height(far.x, far.z) < here.y - DROP)))
		if side != _line_side(edge):
			var field := here + right * side * (RoadNetwork.HALF_WIDTH + FIELD_OFF)
			var high: float = _gen.height(field.x, field.z)
			var made_of: Color = _gen.makeup(field.x, field.z, high - _gen.sea_level, _gen.gap_was, _gen.land_was, _gen.marsh_was)
			_making.field.append(int(free and absf(high - here.y) < 2.2 and high > _gen.sea_level + 1.6 and made_of.r < 0.1 and made_of.g < 0.5 and made_of.b < 0.2))


## Is there nothing by this place, a little off a road's edge, that it would be in the way of?
func is_free(at: Vector3) -> bool:
	var spot := Vector2(at.x, at.z)
	var roads: RefCounted = _gen.roads
	if roads.distance(at.x, at.z) < RoadNetwork.HALF_WIDTH + POST_OFF * 0.8:
		return false  # (another road joins there)
	if _gen.city_gap(at.x, at.z) < 30.0 or roads.on_yard(at.x, at.z, 10.0) or _gen._is_bare(at.x, at.z):
		return false
	for town: Dictionary in roads.settlements:
		if spot.distance_to(town["center"]) < float(town["radius"]) + 18.0:
			return false
	for pad: Dictionary in roads.pads:
		if spot.distance_to(Vector2(pad["center"].x, pad["center"].z)) < 22.0:
			return false
	if _stops.any(func(stop: Vector2) -> bool: return stop.distance_to(spot) < STOP_ROOM):
		return false
	for way in _raced:
		if spot.distance_squared_to(way[0]) < 1.0e6:
			for k in way.size() - 1:
				if Geometry2D.get_closest_point_to_segment(spot, way[k], way[k + 1]).distance_squared_to(spot) < RACE_ROOM * RACE_ROOM:
					return false
	if _gen.rails and _gen.rails.squares.has(Vector2i(floori(at.x / 64.0), floori(at.z / 64.0))) and _gen.rails.distance(at.x, at.z) < 11.0:
		return false
	return not _gen.keeps.any(func(keep: RefCounted) -> bool: return spot.distance_squared_to(keep.at) < 900.0 and keep.off(spot) < 1.5)


static func _is_fenced(edge: int, from: int) -> bool:
	return hash(Vector2i(edge, from)) % 3 != 0


## What people may have put beside this piece of road: how often each comes.
func _shares(at: Vector3) -> Dictionary:
	var by_town: bool = _gen.roads.settlements.any(func(town: Dictionary) -> bool:
		return (town["center"] as Vector2).distance_to(Vector2(at.x, at.z)) < float(town["radius"]) + BY_TOWN)
	return _rules.get("by_town" if by_town else "country", {}).duplicate()


## One of those drawn, and which of its points has room for it, on the side without the power
## line. If none has, that is not drawn again.
func _choose(points: PackedVector3Array, edge: int, from: int) -> void:
	var sum := 0.0
	for what: String in _making.shares:
		sum += float(_making.shares[what])
	var pick := _making.dice.randf() * sum
	var drawn := ""
	for what: String in _making.shares:
		drawn = what
		pick -= float(_making.shares[what])
		if pick < 0.0:
			break
	if Things.ROOM.has(drawn):
		_making.thing = _room_for(drawn, points, from, -_line_side(edge))
	if _making.thing.is_empty() and Things.ROOM.has(drawn):
		_making.shares.erase(drawn)
	else:
		_making.shares.clear()


## The point nearest the middle of the piece that has room for it.
func _room_for(what: String, points: PackedVector3Array, from: int, side: float) -> Dictionary:
	var room: Vector2 = Things.ROOM[what]
	var count: int = _making.field.size()
	var reach := ceili(room.x / RoadNetwork.STEP)
	for n in 9:
		var i := count / 2 + (n + 1) / 2 * (1 if n % 2 == 0 else -1)
		if i - reach < 0 or i + reach >= count:
			continue
		if what == "bales" and not (_making.field[i] and _making.field[i - 1] and _making.field[i + 1]):
			continue
		if range(i - reach, i + reach + 1).all(func(k: int) -> bool: return _making.clear[side][k] and not _making.railed[side][k]) \
				and _is_level(points, from + i, side, room, 2.2 if what == "bales" else LEVEL):
			return {"what": what, "at": i, "side": side}
	return {}


func _is_level(points: PackedVector3Array, k: int, side: float, room: Vector2, most: float) -> bool:
	var frame := _frame(points[k], points, k, side)
	for x: float in [-room.x, -room.x * 0.5, 0.0, room.x * 0.5, room.x]:
		for z: float in [RAIL_OFF, room.y]:
			var at := frame * Vector3(x, 0, z)
			var high: float = _gen.height(at.x, at.z)
			if absf(high - frame.origin.y) > most or (room.y > IN_A_WOOD and _gen.wood(at.x, at.z, high - _gen.sea_level) > WOODED) or not is_free(at):
				return false
	return true


## A thing's own space: 0 on the road's edge there, x along the road, +z away from it.
static func _frame(at: Vector3, points: PackedVector3Array, k: int, side: float) -> Transform3D:
	var out := _right(points, k) * side
	return Transform3D(Basis(out.cross(Vector3.DOWN), Vector3.UP, out), at + out * RoadNetwork.HALF_WIDTH)


# --- What is put up -----------------------------------------------------------------------

## The rail, the poles and the boards: one body, and one mesh besides the wires.
func _firm(root: Node3D, points: PackedVector3Array, edge: int, from: int, last: int) -> void:
	var batch := MeshBatcher.new()
	var body := StaticBody3D.new()
	body.collision_layer = Fence.LAYER
	body.collision_mask = 0
	root.add_child(body)
	for side: float in [-1.0, 1.0]:
		_rails(batch, body, points, from, side)
	_poles(batch, body, points, edge, from, last)
	for way: int in [1, -1]:
		var k := _boards[edge].x if way > 0 else _boards[edge].y
		if k >= from and k < from + last:
			_board(root, batch, body, points, k, way, edge)
	_things(root, batch, body, points, edge, from, last)
	if not batch.is_empty():
		_drawn(root, batch, MeshBatcher.MAIN, SEEN)
	if batch.has_layer(MeshBatcher.FINE):
		_drawn(root, batch, MeshBatcher.FINE, WIRES_SEEN)


## What people have put there, the gates of the fields, culverts and the stones that count the
## kilometres: in the same mesh. A bench and a bin give way, as they do in the city.
func _things(root: Node3D, batch: MeshBatcher, body: StaticBody3D, points: PackedVector3Array, edge: int, from: int, last: int) -> void:
	if _rules.is_empty():
		return
	var made := Things.new(_gen, batch, body)
	var side := -_line_side(edge)
	var there: Array[Dictionary] = []  # (for whoever looks for them)
	root.set_meta("beside", there)
	if not _making.thing.is_empty():
		var k: int = from + _making.thing["at"]
		made.frame = _frame(points[k], points, k, side)
		made.dice.seed = hash([edge, k])
		made.call(_making.thing["what"])
		there.append({"what": _making.thing["what"], "at": made.frame})
		if _making.thing["what"] == "lay_by":
			for one: Array in [["bench", 1.0, 5.2], ["bin", 3.1, 5.0]]:
				var foot := made.frame * Vector3(one[1], 0, one[2])
				foot.y = _gen.height(foot.x, foot.z)
				var prop := Prop.new()
				prop.setup(one[0], foot, made.frame.basis.get_euler().y)
				root.add_child(prop)
	if _is_fenced(edge, from):
		var boxes: Array[Transform3D] = []
		for field in _fields():
			var i := (field.x + field.y + 1) / 2
			var middle := (points[from + i] + points[from + i + 1]) * 0.5
			made.frame = _frame(middle, points, from + i, side)
			made.dice.seed = hash([edge, from + i, "gate"])
			if _is_level(points, from + i, side, Vector2(GATE, FENCE_OFF), 1.5):
				made.gate(GATE, FENCE_OFF)
				there.append({"what": "gate", "at": made.frame})
				# Whoever lives behind it has the post brought as far as the road.
				var foot := made.frame * Vector3(-2.7, 0, POST_OFF + 0.9)
				foot.y = _gen.height(foot.x, foot.z) - IN_THE_GROUND
				boxes.append(Transform3D(made.frame.basis, foot))
		_loose(root, "mailbox", boxes)
	var looks := LOOKS if hash([edge, from, "ditch"]) % DITCH_EVERY == 0 else 0
	for i in last:
		var k := from + i
		if k % STONE_EVERY == 0 and k > 0 and _making.clear[side][i] and not _making.railed[side][i] and not _is_taken(i, side):
			made.frame = _frame(points[k], points, k, side)
			made.stone(k / STONE_EVERY)
			there.append({"what": "stone", "at": made.frame})
		elif i > 1 and looks > 0 and _making.clear[side][i] and _making.clear[-side][i] and not _is_taken(i, side):
			var down := [-1.0, 1.0].filter(_falls_off.bind(points, k))
			looks -= mini(down.size(), 1)
			for bank: float in down:
				if k % POLE_EVERY == 0 or (bank == side and _making.field[i] and _is_fenced(edge, from)):
					continue  # (a pole or a fence stands there)
				made.frame = _frame(points[k], points, k, bank)
				var out := _foot_of_the_bank(made.frame)
				if out > 0.0:
					looks = 0
					made.dice.seed = hash([edge, k, bank])
					made.culvert(out)
					there.append({"what": "culvert", "at": made.frame, "out": out})
	var worn := made.worn_ground()
	if worn:
		worn.visibility_range_end = SEEN
		root.add_child(worn)


func _falls_off(side: float, points: PackedVector3Array, k: int) -> bool:
	var low := _beside(points, k, side, DITCH_AT)
	var down: float = points[k].y - _gen.height(low.x, low.z)
	return down > DITCH.x and down < DITCH.y


## How far off the road's edge its bank is steepest, if it falls enough there and the land goes no
## higher again after it, so that water runs off; 0 if not.
func _foot_of_the_bank(frame: Transform3D) -> float:
	var most := BANK
	var out := 0.0
	var high := PackedFloat32Array()
	for n in 24:  # (every 40 cm from 1.4 m)
		var at := frame * Vector3(0, 0, 1.4 + n * 0.4)
		high.append(_gen.height(at.x, at.z))
	for n in range(2, 14):
		var falls := high[n - 2] - high[n + 2]
		if falls > most and high[n + 9] < high[n + 2] + 0.1 and high[n + 2] > _gen.sea_level + 0.3:
			most = falls
			out = 1.4 + n * 0.4
	return out


## Is that point of the piece where a thing stands?
func _is_taken(i: int, side: float) -> bool:
	if _making.thing.is_empty() or side != _making.thing["side"] or _making.thing["what"] == "bales":  # (those lie in the field)
		return false
	return absi(i - int(_making.thing["at"])) * RoadNetwork.STEP <= (Things.ROOM[_making.thing["what"]] as Vector2).x + 1.0


static func _drawn(root: Node3D, batch: MeshBatcher, layer: int, seen: float) -> void:
	var mesh := batch.build("Drawn", layer)
	mesh.visibility_range_end = seen
	if layer == MeshBatcher.FINE:
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mesh)


static func _solid(body: StaticBody3D, size: Vector3, at: Transform3D) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.transform = at
	body.add_child(shape)


static func _block(batch: MeshBatcher, size: Vector3, at: Transform3D, color: Color, kind := "plastic", layer := MeshBatcher.MAIN) -> void:
	batch.put(MeshBatcher.unit_arrays("box"), at * Transform3D(Basis.from_scale(size), Vector3.ZERO), color, kind, layer)


## Runs of rail down one side: two ribs and the dark between them on posts, its ends turned down
## into the ground.
func _rails(batch: MeshBatcher, body: StaticBody3D, points: PackedVector3Array, from: int, side: float) -> void:
	var wanted: PackedByteArray = _making.railed[side]
	var free: PackedByteArray = _making.clear[side]
	var k := 0
	while k < wanted.size():
		if not wanted[k]:
			k += 1
			continue
		var first := k
		while k < wanted.size() and wanted[k]:
			k += 1
		# (A point further at both ends, where there is room.)
		if first > 0 and free[first - 1]:
			first -= 1
		var beyond := k
		if beyond < free.size() and free[beyond]:
			beyond += 1
		if beyond - first < LEAST_RAIL:
			continue
		for i in range(first, beyond - 1):
			var a := _beside(points, from + i, side, RAIL_OFF)
			var b := _beside(points, from + i + 1, side, RAIL_OFF)
			var ends_here := i == beyond - 2 and beyond < wanted.size()
			var begins_here := i == first and first > 0
			var foot := a + Vector3.UP * (-0.1 if begins_here else 0.58)
			var tip := b + Vector3.UP * (-0.1 if ends_here else 0.58)
			var along := tip - foot
			var turned := Transform3D(Basis.looking_at(along.normalized(), Vector3.UP), (foot + tip) * 0.5)
			var long := along.length() + 0.06
			for rib: float in [-0.1, 0.1]:
				_block(batch, Vector3(0.07, 0.12, long), turned * Transform3D(Basis.IDENTITY, Vector3(0, rib, 0)), STEEL)
			_block(batch, Vector3(0.03, 0.12, long), turned, STEEL.darkened(0.35))
			_solid(body, Vector3(0.24, 1.0, long), turned * Transform3D(Basis.IDENTITY, Vector3(0, -0.18, 0)))
			for half: float in [0.0, 0.5]:
				var post := foot.lerp(tip, half)
				if not (begins_here and half == 0.0):
					var out := _right(points, from + i) * side * 0.09
					_block(batch, Vector3(0.09, 0.95, 0.13), Transform3D(turned.basis, Vector3(post.x, post.y - 0.36, post.z) + out), STEEL.darkened(0.2))
			if _making.bends[i] * side < -SHARP and is_equal_approx(foot.y - a.y, tip.y - b.y):
				# (By turns for those who come one way and the other.)
				var way := 1.0 if (from + i) % 2 == 0 else -1.0
				var out := _right(points, from + i) * side
				_arrow(batch, (a + b) * 0.5 + out * 0.35, (out + _way(points, from + i) * way * 0.8).normalized(), -side * way)


## A board with an arrow on it for whoever comes at the outside of a bend looking along `ahead`:
## the road goes to their right (1) or their left (-1).
static func _arrow(batch: MeshBatcher, foot: Vector3, ahead: Vector3, goes: float) -> void:
	var seen := Transform3D(Basis.looking_at(ahead, Vector3.UP), foot + Vector3(0, 1.25, 0))
	_block(batch, Vector3(0.06, 1.7, 0.06), seen * Transform3D(Basis.IDENTITY, Vector3(0, -0.45, -0.05)), STEEL.darkened(0.2))
	_block(batch, Vector3(0.62, 0.72, 0.03), seen, Color("e8b820"))
	for half: float in [-1.0, 1.0]:
		_block(batch, Vector3(0.13, 0.4, 0.02), seen * Transform3D(Basis(Vector3.BACK, half * goes * 0.62), Vector3(goes * 0.02, half * 0.15, 0.02)), Color("1d1e20"))


## By the road's edge, on the ground as the road has it.
static func _beside(points: PackedVector3Array, k: int, side: float, off: float) -> Vector3:
	return points[k] + _right(points, k) * side * (RoadNetwork.HALF_WIDTH + off)


func _posts(root: Node3D, points: PackedVector3Array, from: int, last: int) -> void:
	var spots: Array[Transform3D] = []
	for i in range(0, last + 1):
		if (from + i) % POST_EVERY != 0 or i == POINTS:
			continue
		for side: float in [-1.0, 1.0]:
			if _making.clear[side][i] and not _making.railed[side][i] and not (i > 0 and _making.railed[side][i - 1]) and not (i < last and _making.railed[side][i + 1]) and not _is_taken(i, side):
				var foot := _beside(points, from + i, side, POST_OFF)
				foot.y = _gen.height(foot.x, foot.z) - IN_THE_GROUND
				spots.append(Transform3D(Basis.looking_at(_way(points, from + i), Vector3.UP), foot))
	_loose(root, "marker", spots)
	if not _rules.is_empty():
		_warnings(root, points, from, last)


## On the right of whoever comes up to a bend.
func _warnings(root: Node3D, points: PackedVector3Array, from: int, last: int) -> void:
	var spots: Array[Transform3D] = []
	for i in last:
		for way: int in [1, -1]:
			var side := float(way)
			var bend := from + i + way * WARNS
			if bend < 3 or bend > points.size() - 4 or not _making.clear[side][i] or _making.railed[side][i] or _is_taken(i, side):
				continue
			# (The first point of it, for who comes that way: and none on the way to it.)
			if absf(_bend(points, bend)) > WINDS and range(1, WARNS + 1).all(func(n: int) -> bool: return absf(_bend(points, bend - way * n)) <= WINDS):
				var foot := _beside(points, from + i, side, BOARD_OFF)
				foot.y = _gen.height(foot.x, foot.z) - IN_THE_GROUND
				spots.append(Transform3D(Basis.looking_at(_way(points, from + i) * -side, Vector3.UP), foot))
	_loose(root, "bend_sign", spots)


## How much a road turns in 32 m (rad; to the right more than 0).
static func _bend(points: PackedVector3Array, k: int) -> float:
	if k < 2 or k >= points.size() - 2:
		return 0.0
	return ((points[k] - points[k - 2]) * Vector3(1, 0, 1)).signed_angle_to((points[k + 2] - points[k]) * Vector3(1, 0, 1), Vector3.DOWN)


## Things of one kind that give way: one draw, and a body for each.
static func _loose(root: Node3D, kind: String, spots: Array[Transform3D]) -> void:
	if spots.is_empty():
		return
	var many := MultiMeshInstance3D.new()
	many.multimesh = MultiMesh.new()
	many.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	many.multimesh.mesh = Prop.mesh_of(kind)
	many.multimesh.instance_count = spots.size()
	many.visibility_range_end = SEEN * 0.75
	many.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if kind == "marker" else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(many)
	var shape := BoxShape3D.new()
	shape.size = Prop.KINDS[kind]["box"]
	for i in spots.size():
		many.multimesh.set_instance_transform(i, spots[i])
		var one := Loose.new()
		one.kind = kind
		one.nth = i
		one.drawn = many.multimesh
		one.collision_layer = Fence.LAYER
		one.collision_mask = 0
		one.position = spots[i].origin
		one.rotation.y = spots[i].basis.get_euler().y
		var solid := CollisionShape3D.new()
		solid.shape = shape
		solid.position.y = shape.size.y * 0.5
		one.add_child(solid)
		root.add_child(one)


static func _line_side(edge: int) -> float:
	return 1.0 if edge % 2 == 0 else -1.0


func _pole_at(points: PackedVector3Array, k: int, side: float) -> Vector3:
	var at := _beside(points, k, side, POLE_OFF)
	at.y = _gen.height(at.x, at.z)
	return at


## The power line: poles with a cross arm, and its wires to the next one, which may be the first
## of the next piece.
func _poles(batch: MeshBatcher, body: StaticBody3D, points: PackedVector3Array, edge: int, from: int, last: int) -> void:
	var side := _line_side(edge)
	for i in last:
		if (from + i) % POLE_EVERY != 0 or not _making.clear[side][i]:
			continue
		var k := from + i
		var foot := _pole_at(points, k, side)
		var across := _right(points, k)
		batch.put(CityShapes.keep(["country_pole"], func() -> Array:
			return CityShapes.tube(PackedVector3Array([Vector3(0, -0.5, 0), Vector3(0, POLE_HIGH, 0)]), PackedFloat32Array([0.16, 0.1]), 6, true)), Transform3D(Basis(), foot), POLE_WOOD, "wood")
		var arm := Transform3D(Basis(across, Vector3.UP, across.cross(Vector3.UP)), foot + Vector3(0, POLE_HIGH - 0.55, 0))
		_block(batch, Vector3(2.1, 0.13, 0.11), arm, POLE_WOOD.darkened(0.15), "wood")
		for x: float in [-0.95, 0.0, 0.95]:
			_block(batch, Vector3(0.07, 0.16, 0.07), arm * Transform3D(Basis.IDENTITY, Vector3(x, 0.14 if x != 0.0 else 0.62, 0)), Color("c9d4d2"))
		_solid(body, Vector3(0.3, POLE_HIGH, 0.3), Transform3D(Basis(), foot + Vector3(0, POLE_HIGH * 0.5, 0)))
		var next := k + POLE_EVERY
		if next >= points.size() or _gen.roads.edges[edge]["deck"][next] or not is_free(_beside(points, next, side, RAIL_OFF)):
			continue
		var to := _pole_at(points, next, side)
		var to_across := _right(points, next)
		for x: float in [-0.95, 0.0, 0.95]:
			var up := Vector3(0, POLE_HIGH - 0.33 + (0.48 if x == 0.0 else 0.0), 0)
			var a := foot + across * x + up
			var b := to + to_across * x + up
			var wire := PackedVector3Array()
			for s in 7:
				var t := s / 6.0
				wire.append(a.lerp(b, t) - Vector3(0, SAG * 4.0 * t * (1.0 - t), 0))
			batch.put(CityShapes.tube(wire, PackedFloat32Array([0.022])), Transform3D.IDENTITY, Color("26282a"), "paint", MeshBatcher.FINE)


## Along each field, its two ends going off into it, a gap wide enough for a car in the middle.
func _fence(root: Node3D, points: PackedVector3Array, from: int, side: float) -> void:
	var spots: Array[Transform3D] = []
	for field in _fields():
		for k in range(field.x, field.y):
			if k != (field.x + field.y + 1) / 2:
				_sections(spots, _beside(points, from + k, side, FENCE_OFF), _beside(points, from + k + 1, side, FENCE_OFF))
		for end: int in [field.x, field.y]:
			var corner := _beside(points, from + end, side, FENCE_OFF)
			_sections(spots, corner, corner + _right(points, from + end) * side * SECTION * 2.0)
	_loose(root, "rail_fence", spots)


## The first and the last point of each field along the piece.
func _fields() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var field: PackedByteArray = _making.field
	var i := 0
	while i < field.size():
		var first := i
		while i < field.size() and field[i]:
			i += 1
		if i - first >= LEAST_FIELD:
			out.append(Vector2i(first, i - 1))
		i += 1
	return out


func _sections(into: Array[Transform3D], from: Vector3, to: Vector3) -> void:
	var count := maxi(roundi(from.distance_to(to) / SECTION), 1)
	for n in count:
		var a := from.lerp(to, float(n) / count)
		var b := from.lerp(to, float(n + 1) / count)
		a.y = _gen.height(a.x, a.z)
		b.y = _gen.height(b.x, b.z)
		var middle := (a + b) * 0.5
		if not is_free(middle) or not is_free(a) or not is_free(b) or absf(_gen.height(middle.x, middle.z) - middle.y) > FOLD:
			continue
		var along := (b - a) / SECTION
		into.append(Transform3D(Basis(along, Vector3.UP, along.cross(Vector3.UP).normalized()), middle + Vector3.DOWN * IN_THE_GROUND))


## Where the road goes, and how far that is: on the right of whoever sets out on it.
func _board(root: Node3D, batch: MeshBatcher, body: StaticBody3D, points: PackedVector3Array, k: int, way: float, edge: int) -> void:
	var foot := _beside(points, k, way, BOARD_OFF)
	var road: Dictionary = _gen.roads.edges[edge]
	if not is_free(foot):
		return
	var goes_to := _name_of(road["b"] if way > 0.0 else road["a"])
	if goes_to == "":
		return
	var metres := 0.0
	var on := k
	while on + int(way) >= 0 and on + int(way) < points.size():
		metres += points[on].distance_to(points[on + int(way)])
		on += int(way)
	foot.y = _gen.height(foot.x, foot.z)
	var seen := Transform3D(Basis.looking_at(_way(points, k) * way, Vector3.UP), foot)
	for x: float in [-1.1, 1.1]:
		_block(batch, Vector3(0.1, 2.7, 0.1), seen * Transform3D(Basis.IDENTITY, Vector3(x, 1.3, -0.06)), STEEL.darkened(0.2))
	_block(batch, Vector3(3.0, 1.0, 0.06), seen * Transform3D(Basis.IDENTITY, Vector3(0, 2.2, 0)), Color("eef1ec"))
	_block(batch, Vector3(2.88, 0.88, 0.02), seen * Transform3D(Basis.IDENTITY, Vector3(0, 2.2, 0.032)), BOARD)
	_solid(body, Vector3(2.4, 2.7, 0.16), seen * Transform3D(Basis.IDENTITY, Vector3(0, 1.35, -0.03)))
	for line: Array in [[goes_to.to_upper(), 2.36, 0.36], ["%.1f km" % (metres / 1000.0), 1.97, 0.28]]:
		var words := Label3D.new()
		words.text = line[0]
		words.font_size = 64
		words.pixel_size = minf(line[2] / 64.0, 2.7 / maxf(String(line[0]).length() * 40.0, 1.0))
		words.outline_size = 0
		words.double_sided = false
		words.visibility_range_end = 140.0
		words.transform = seen * Transform3D(Basis.IDENTITY, Vector3(0, line[1], 0.05))
		root.add_child(words)


## The town at a node of the roads, or {}: the city.
func _town_at(node: int) -> Dictionary:
	var towns: Array = _gen.roads.settlements
	var first: int = _gen.roads.nodes.size() - towns.size()
	return towns[node - first] if node >= first else {}


func _name_of(node: int) -> String:
	return String(_town_at(node).get("name", _city))


## Every solid stretch and every loose thing that stands now (for whoever checks them).
func standing() -> Array[Node]:
	return find_children("*", "StaticBody3D", true, false)
