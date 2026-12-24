extends Node3D
## One station of the railway (core/rail_line.gd says where): a platform either side of the
## track with ramps at its ends and steps in its back, a roof over the middle of each,
## benches, lamps, name boards, a board that says what comes next, a little ticket house and
## a path to the town. The one in the city has a hall arched over both tracks instead of the
## roofs.
##
## Everything lies along the line itself, which may bend here. Built when you come near, a
## little at a time (step() until it says it is done): all at once is a stumble.

const RailLine := preload("res://core/rail_line.gd")
const RailShapes := preload("res://core/rail_shapes.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")
const CityShapes := preload("res://core/city_shapes.gd")
const StreetKit := preload("res://core/street_kit.gd")
const Shapes := preload("res://core/shapes.gd")
const Yard := preload("res://core/yard.gd")

const SEEN := 420.0
const EDGE := RailLine.TRACK + RailLine.EDGE
const BACK := EDGE + RailLine.PLATFORM_WIDE
const HIGH := RailLine.PLATFORM_HIGH
const PAVING := Color("cfc8b8")
const EDGING := Color("f3efe4")
const WARNING := Color("e8b340")
const SIDES := Color("a59f92")
const ROOF := Color("2f8f8b")
const POSTS := Color("f0ece0")
const WOOD := Color("b07a4b")
const LAMP := Color("fff0cf")
## The board turns to the next train every so many seconds.
const TURNS_EVERY := 1.0
## Points of the way to the town that are found in one step.
const POINTS := 4

var number := 0
var line: RefCounted
## Which side of the line the town is on: the ticket house and the path are there.
var town_side := 1.0
## The path from the steps to the town, in the world.
var path: Array[Vector3] = []
## Where you stand to buy a ticket.
var window := Transform3D()

var _steps: Array[Callable] = []
var _gen: RefCounted
var _at := 0.0
var _batch := MeshBatcher.new()
var _body := StaticBody3D.new()
var _lamps: Array[Array] = []
var _lit: ShaderMaterial
var _boards := {}  # side -> Label3D


func setup(p_line: RefCounted, p_number: int, gen: RefCounted) -> void:
	line = p_line
	number = p_number
	_gen = gen
	var station: Dictionary = line.stations[number]
	name = "Station_%s" % String(station["name"]).to_pascal_case()
	_at = station["s"]
	var grand: bool = station["town"] == ""
	var floors := RailShapes.Band.new(RailShapes.Stuff.BUILT)
	_steps.append(_find_the_town.bind(station))
	_steps.append(add_child.bind(_body))
	for side: float in [-1.0, 1.0]:
		_steps.append(_platform.bind(floors, side))
		_steps.append(_stairs.bind(side))
		for half: float in [-1.0, 1.0]:
			_steps.append(_railing.bind(side, half))
			_steps.append(_benches.bind(side, half))
			_steps.append(_name_board.bind(side, half, station["name"]))
		_steps.append(_next_train_board.bind(side, grand))
		if not grand:
			_steps.append(_roof.bind(floors, side))
			_steps.append(_roof_posts.bind(side))
	if grand:
		_steps.append(_hall.bind(floors))
		_steps.append(_ribs)
	_steps.append(_house)
	for end: float in [-1.0, 1.0]:
		_steps.append(_boarded_crossing.bind(end))
	_steps.append(_light.bind(station["at"].y))
	_steps.append(_draw_floors.bind(floors))
	_steps.append(_draw_things)
	_steps.append(_draw_path)


## The next bit of it. True once there is no more.
func step() -> bool:
	(_steps.pop_front() as Callable).call()
	return _steps.is_empty()


## Where the town is from here, or the city, and the way there from the steps.
func _find_the_town(station: Dictionary) -> void:
	var here: Transform3D = line.frame(_at)
	var middle := Vector2.ZERO
	var reach := 0.0
	for town: Dictionary in _gen.roads.settlements:
		if town["name"] == station["town"]:
			middle = town["center"]
			reach = town["radius"] * 0.75
	town_side = 1.0 if (Vector3(middle.x, here.origin.y, middle.y) - here.origin).dot(here.basis.x) > 0.0 else -1.0
	var from: Vector3 = here * Vector3(town_side * (BACK + 2.6), 0, 0)
	var way := Vector3(middle.x - from.x, 0, middle.y - from.z)
	var far := way.length() - reach
	if reach == 0.0:  # (to the edge of the city, straight out from the steps)
		way = here.basis.x * town_side
		far = maxf(_gen.city_gap(from.x, from.z) + 2.0, 6.0)
	_steps.push_front(_find_the_way.bind(from, way.normalized(), far, 0))


## A few points of the way there, 4 m apart, as far as water or a road.
func _find_the_way(from: Vector3, way: Vector3, far: float, first: int) -> void:
	var last := ceili(far / 4.0)
	for k in range(first, mini(first + POINTS, last + 1)):
		var p := from + way * minf(k * 4.0, far)
		p.y = Yard._as_drawn(_gen, p)
		if _gen.height(p.x, p.z) < _gen.sea_level + 0.4 or path.size() > 2 and _gen.roads.distance(p.x, p.z) < 5.0:
			return
		path.append(p)
	if first + POINTS <= last:
		_steps.push_front(_find_the_way.bind(from, way, far, first + POINTS))


# --- Platforms ----------------------------------------------------------------------------

## The outline of a side's platform, seen along growing s.
static func _seen_from_the_end(side: float, points: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Array in points:
		out.append(Vector2(p[0] * side, p[1]))
	if side < 0.0:
		out.reverse()
	return out


func _along(from: float, to: float, every := 4.0) -> Array[Transform3D]:
	return RailShapes.frames(line, _at + from, _at + to, every)


func _platform(floors: RailShapes.Band, side: float) -> void:
	var long := RailLine.PLATFORM_HALF
	var lane := _along(-long, long)
	var foot: Transform3D = line.frame(_at - long - RailLine.RAMP)
	lane.push_front(foot.translated(Vector3(0, -HIGH, 0)))
	foot = line.frame(_at + long + RailLine.RAMP)
	lane.append(foot.translated(Vector3(0, -HIGH, 0)))
	var outline := _seen_from_the_end(side, [[EDGE + 0.08, -0.4], [EDGE + 0.08, HIGH - 0.2], [EDGE, HIGH - 0.14], [EDGE, HIGH - 0.03], [EDGE + 0.04, HIGH],
		[EDGE + 0.36, HIGH], [EDGE + 0.62, HIGH], [EDGE + 0.96, HIGH], [BACK - 0.05, HIGH], [BACK, HIGH - 0.05], [BACK, -0.4]])
	var colors: Array = [SIDES, SIDES, EDGING, EDGING, EDGING, PAVING, WARNING, PAVING, SIDES, SIDES]
	if side < 0.0:
		colors.reverse()
	floors.along(outline, colors, lane)
	for k in lane.size() - 1:
		var a := lane[k].origin
		var b := lane[k + 1].origin
		var on := Transform3D(Basis.looking_at((b - a).normalized(), Vector3.UP), (a + b) * 0.5)
		_solid(Vector3(RailLine.PLATFORM_WIDE, 1.2, a.distance_to(b) + 0.15), on * Transform3D(Basis(), Vector3(side * (EDGE + BACK) * 0.5, HIGH - 0.6, 0)))


## Steps down behind it.
func _stairs(side: float) -> void:
	var here: Transform3D = line.frame(_at)
	for step in 3:
		var size := Vector3(0.36, HIGH * (3 - step) / 4.0, 3.2)
		_put(_rounded(size, 0.04), here * Transform3D(Basis(), Vector3(side * (BACK + 0.18 + step * 0.36), size.y * 0.5, 0)), EDGING)
	var slope := atan2(HIGH, 1.35)
	_solid(Vector3(HIGH / sin(slope), 0.2, 3.2), here * Transform3D(Basis(Vector3.BACK, -side * slope), Vector3(side * (BACK + 0.62), HIGH * 0.5 - 0.1, 0)))


## And a rail along the rest of its back.
func _railing(side: float, half: float) -> void:
	var rail := PackedVector3Array()
	var z := 1.9
	while z <= RailLine.PLATFORM_HALF:
		var post: Transform3D = line.frame(_at + half * z)
		var top := post * Vector3(side * (BACK - 0.14), HIGH + 1.0, 0)
		_put(_tube([Vector3(0, -1.02, 0), Vector3.ZERO], [0.03], 4), Transform3D(Basis(), top), POSTS)
		rail.append(top)
		z += 3.76
	_put(CityShapes.tube(rail, PackedFloat32Array([0.045]), 5), Transform3D(), ROOF)
	for k in rail.size() - 1:
		_solid(Vector3(0.1, 1.0, rail[k].distance_to(rail[k + 1])), Transform3D(Basis.looking_at(rail[k + 1] - rail[k], Vector3.UP), (rail[k] + rail[k + 1]) * 0.5 - Vector3(0, 0.5, 0)))


## A roof like a gull's wings on posts down the middle of the platform.
func _roof(floors: RailShapes.Band, side: float) -> void:
	var middle := EDGE + 2.5
	var top: Array = []
	var under: Array = []
	for k in 9:
		var u := k / 8.0 * 2.0 - 1.0
		var x := middle + u * (2.15 if u < 0.0 else 1.75)
		var y := HIGH + 2.75 + pow(absf(u), 1.6) * 0.5
		top.append([x, y + 0.13 - absf(u) * 0.05])
		under.push_front([x, y])
	var outline := _seen_from_the_end(side, top + under + [top[0]])
	var colors: Array = []
	for k in outline.size() - 1:
		colors.append(ROOF if k < 8 else POSTS)
	if side < 0.0:
		colors.reverse()
	floors.along(outline, colors, _along(-14.0, 14.0), true)
	for z: float in [-11.2, -5.6, 0.0, 5.6, 11.2]:
		_lamp_strip(side, z, EDGE + 1.3, HIGH + 2.86)


func _roof_posts(side: float) -> void:
	var middle := EDGE + 2.5
	for z: float in [-12.0, -4.0, 4.0, 12.0]:
		var post: Transform3D = line.frame(_at + z)
		var foot := post * Vector3(side * middle, HIGH, 0)
		_put(_tube([Vector3.ZERO, Vector3(0, 0.3, 0), Vector3(0, 2.8, 0)], [0.13, 0.085, 0.085], 8), Transform3D(Basis(), foot), POSTS)
		for arm: float in [-1.0, 1.0]:
			_put(_tube([Vector3(0, 2.0, 0), Vector3(arm * 0.35, 2.62, 0), Vector3(arm * 1.15, 2.95, 0)], [0.05], 5), Transform3D(post.basis, foot), POSTS)
		_solid(Vector3(0.22, 2.8, 0.22), post * Transform3D(Basis(), Vector3(side * middle, HIGH + 1.4, 0)))


func _lamp_strip(side: float, z: float, x: float, y: float) -> void:
	var at: Transform3D = line.frame(_at + z)
	_batch.put(_rounded(Vector3(0.16, 0.07, 4.6), 0.03), at * Transform3D(Basis(), Vector3(side * x, y, 0)), LAMP, "light", MeshBatcher.MAIN, LAMP * 1.3)
	var on := at * Vector3(side * x, 0, 0)
	_lamps.append([Vector2(on.x, on.z), Color(1.0, 0.86, 0.62), 11.0])


## What faces -Z faces the track, there.
static func _to_the_track(side: float) -> Basis:
	return Basis(Vector3.UP, PI * 0.5 * side)


## Two benches in either half, and a lamp on a post past them.
func _benches(side: float, half: float) -> void:
	for z: float in [6.8, 10.0]:
		var at: Transform3D = line.frame(_at + half * z) * Transform3D(_to_the_track(side), Vector3(side * (BACK - 0.75), HIGH, 0))
		_put(CityShapes.keep(["platform_bench"], func() -> Array:
			var curve := PackedVector2Array([Vector2(-0.26, 0.36), Vector2(-0.24, 0.43), Vector2(0.1, 0.41), Vector2(0.17, 0.46), Vector2(0.27, 0.82), Vector2(0.3, 0.81), Vector2(0.21, 0.42), Vector2(0.12, 0.37), Vector2(-0.22, 0.39)])
			return CityShapes.sweep(curve, PackedFloat32Array([-0.95, 0.95]))), at, WOOD)
		for x: float in [-0.65, 0.65]:
			_put(_tube([Vector3(0, 0, -0.2), Vector3(0, 0.37, -0.1), Vector3(0, 0.37, 0.12), Vector3(0, 0, 0.24)], [0.03], 4), at * Transform3D(Basis(), Vector3(x, 0, 0)), Color("3a3d42"))
	_post_lamp(line.frame(_at + half * 28.0) * Transform3D(_to_the_track(side), Vector3(side * (BACK - 0.3), HIGH, 0)))


## A board with the name at either end.
func _name_board(side: float, half: float, called: String) -> void:
	var at: Transform3D = line.frame(_at + half * 20.0) * Transform3D(_to_the_track(side), Vector3(side * (BACK - 0.5), HIGH, 0))
	_put(_rounded(Vector3(3.3, 0.72, 0.1), 0.05), at * Transform3D(Basis(), Vector3(0, 2.15, 0)), ROOF)
	for x: float in [-1.35, 1.35]:
		_put(_tube([Vector3.ZERO, Vector3(0, 2.4, 0)], [0.05], 6), at * Transform3D(Basis(), Vector3(x, 0, 0.06)), POSTS)
	_words(called, at * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 2.15, -0.07)), 0.42, Color.WHITE)


func _next_train_board(side: float, grand: bool) -> void:
	var board: Transform3D = line.frame(_at + 2.4) * Transform3D(Basis(), Vector3(side * (EDGE + 1.75), HIGH + (2.5 if not grand else 2.9), 0))
	_put(_rounded(Vector3(2.5, 0.56, 0.16), 0.06), board, Color("22292e"))
	for x: float in [-0.9, 0.9]:
		_put(_tube([Vector3.ZERO, Vector3(0, 0.3 if not grand else 4.25, 0)], [0.025], 4), board * Transform3D(Basis(), Vector3(x, 0.25, 0)), POSTS)
	_boards[side] = [_words("", board * Transform3D(Basis(), Vector3(0, 0, 0.09)), 0.2, WARNING), _words("", board * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, -0.09)), 0.2, WARNING)]


func _post_lamp(at: Transform3D) -> void:
	_put(CityShapes.keep(["platform_lamp"], func() -> Array:
		var arm := PackedVector3Array([Vector3.ZERO])
		for k in 6:
			var t := k / 5.0
			arm.append(Vector3(0, 3.6 + 0.5 * sin(t * PI * 0.5), -1.2 * t))
		return CityShapes.tube(arm, PackedFloat32Array([0.075, 0.055, 0.05, 0.045, 0.04]), 6)), at, POSTS)
	_batch.put(StreetKit.unit("bush"), at * StreetKit.sized(Vector3(0.44, 0.22, 0.44), Vector3(0, 4.05, -1.25)), LAMP, "light", MeshBatcher.MAIN, LAMP * 1.4)
	var on := at * Vector3(0, 0, -1.2)
	_lamps.append([Vector2(on.x, on.z), Color(1.0, 0.86, 0.62), 12.0])


# --- The hall, the ticket house, the way over ---------------------------------------------

const AROUND := 14

## In the city: a vault of ribs and glass over both platforms, open at its ends.
func _hall(floors: RailShapes.Band) -> void:
	var top: Array[Vector2] = []
	var under: Array[Vector2] = []
	for k in AROUND + 1:
		var a := PI - PI * k / AROUND
		var way := Vector2(cos(a), pow(sin(a), 0.85))
		top.append(Vector2(0, 4.1) + way * Vector2(BACK + 0.35, 5.6))
		under.push_front(Vector2(0, 4.1) + way * Vector2(BACK + 0.17, 5.42))
	var outline := PackedVector2Array(top + under + ([top[0]] as Array[Vector2]))
	var glass := Color("a9cdd2")
	var colors: Array = []
	for k in outline.size() - 1:
		var j := k if k < AROUND else AROUND * 2 - k
		colors.append(glass if j in [3, 4, 5, 8, 9, 10] else POSTS)
	floors.along(outline, colors, _along(-24.0, 24.0), true)


func _ribs() -> void:
	var rib: Array = CityShapes.keep(["station_rib"], func() -> Array:
		var arch := PackedVector3Array([Vector3(-BACK - 0.2, HIGH - 0.6, 0)])
		for k in AROUND + 1:
			var a := PI - PI * k / AROUND
			arch.append(Vector3(cos(a) * (BACK + 0.12), 4.1 + pow(sin(a), 0.85) * 5.36, 0))
		arch.append(Vector3(BACK + 0.2, HIGH - 0.6, 0))
		return CityShapes.tube(arch, PackedFloat32Array([0.15]), 6))
	for z: float in [-24.0, -16.0, -8.0, 0.0, 8.0, 16.0, 24.0]:
		var at: Transform3D = line.frame(_at + z)
		_put(rib, at, ROOF)
		for side: float in [-1.0, 1.0]:
			_solid(Vector3(0.4, 4.0, 0.4), at * Transform3D(Basis(), Vector3(side * (BACK + 0.1), 2.0, 0)))
	for z: float in [-18.0, -9.0, 0.0, 9.0, 18.0]:
		for side: float in [-1.0, 1.0]:
			var at: Transform3D = line.frame(_at + z)
			_put(_tube([Vector3(0, 4.7, 0), Vector3(0, 8.5, 0)], [0.02], 3), at * Transform3D(Basis(), Vector3(side * 4.9, 0, 0)), POSTS)
			_lamp_strip(side, z, 4.9, 4.65)


## Tickets: a small house with round corners, a wide window and a clock, on the town's side.
func _house() -> void:
	var side := town_side
	var at: Transform3D = line.frame(_at + 13.0) * Transform3D(Basis(Vector3.UP, -PI * 0.5 * side), Vector3(side * (BACK + 2.0), 0, 0))  # (its front, -Z, looks to the town)
	var walls: Array = CityShapes.keep(["ticket_house"], func() -> Array: return CityShapes.extrude(CityShapes.plan(6.4, 3.0, [0.7, 0.7, 0.7, 0.7], 4), 0.0, 3.0, false))
	_put(walls, at * Transform3D(Basis(), Vector3(0, -0.1, 0)), Color("efe4cd"))
	var foot: Array = CityShapes.keep(["ticket_foot"], func() -> Array: return CityShapes.extrude(CityShapes.plan(6.5, 3.1, [0.75, 0.75, 0.75, 0.75], 4), 0.0, 0.5))
	_put(foot, at * Transform3D(Basis(), Vector3(0, -0.1, 0)), Color("c96f4a"))
	var brim: Array = CityShapes.keep(["ticket_roof"], func() -> Array:
		return CityShapes.extrude(CityShapes.plan(7.4, 4.1, [1.1, 1.1, 1.1, 1.1], 5), 0.0, 0.18, true, true))
	_put(brim, at * Transform3D(Basis(), Vector3(0, 2.9, 0)), ROOF)
	_put(brim, at * Transform3D(Basis.from_scale(Vector3(0.62, 1.6, 0.6)), Vector3(0, 3.08, 0)), ROOF.lightened(0.12))
	for face: float in [-1.0, 1.0]:
		_batch.put(_rounded(Vector3(2.4, 1.15, 0.08), 0.04), at * Transform3D(Basis(), Vector3(-1.2, 1.65, face * 1.5)), Color("4f6f86"), "window", MeshBatcher.MAIN, Color(1.0, 0.8, 0.5))
	_put(_rounded(Vector3(1.05, 2.1, 0.1), 0.05), at * Transform3D(Basis(), Vector3(1.6, 1.05, -1.48)), Color("8a4b32"))
	_put(StreetKit.unit("drum"), at * StreetKit.sized(Vector3(0.7, 0.08, 0.7), Vector3(0.55, 2.2, -1.52), Vector3(90, 0, 0)), Color("f7f4ea"))
	for hand: Array in [[0.3, 0.05, 40.0], [0.2, 0.06, -75.0]]:
		_put(StreetKit.unit("box"), at * Transform3D(Basis(Vector3.FORWARD, deg_to_rad(hand[2])), Vector3(0.55, 2.2, -1.57)) * StreetKit.sized(Vector3(hand[1], hand[0], 0.015), Vector3(0, hand[0] * 0.4, 0)), Color("22292e"))
	_solid(Vector3(6.2, 3.0, 2.9), at * Transform3D(Basis(), Vector3(0, 1.5, 0)))
	window = at * Transform3D(Basis(), Vector3(-1.2, 0.3, -1.9))
	var front := at * Vector3(0, 0, -2.6)
	_lamps.append([Vector2(front.x, front.z), Color(1.0, 0.84, 0.6), 9.0])


## Planks level with the rails, past the end of the platforms, to walk over on.
func _boarded_crossing(end: float) -> void:
	var at: Transform3D = line.frame(_at + end * (RailLine.PLATFORM_HALF + RailLine.RAMP - 1.2))
	for x: float in [-3.3, -2.0, -0.35, 0.35, 2.0, 3.3]:
		var wide := 1.3 if absf(x) == 2.0 else 0.62 if absf(x) < 1.0 else 0.55
		_put(_rounded(Vector3(wide, 0.1, 2.3), 0.02), at * Transform3D(Basis(), Vector3(x, 0.09, 0)), Color("8a6a4c"))


# --- Putting it up ------------------------------------------------------------------------

## (The same few posts and boards again and again: each is worked out once.)
static func _rounded(size: Vector3, radius: float) -> Array:
	return CityShapes.keep(["rounded", size, radius], func() -> Array: return Shapes.rounded_box(size, radius))


static func _tube(points: Array[Vector3], radii: Array[float], sides: int) -> Array:
	return CityShapes.keep(["tube", points, radii, sides], func() -> Array: return CityShapes.tube(PackedVector3Array(points), PackedFloat32Array(radii), sides))


func _put(shape: Array, at: Transform3D, color: Color) -> void:
	_batch.put(shape, at, color, "paint")


func _solid(size: Vector3, at: Transform3D) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var whose := _body.create_shape_owner(_body)
	_body.shape_owner_add_shape(whose, shape)
	_body.shape_owner_set_transform(whose, at.orthonormalized())


func _words(text: String, at: Transform3D, high: float, color: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = 72
	label.pixel_size = high / 72.0
	label.modulate = color
	label.outline_size = 0
	label.double_sided = false
	label.transform = at
	label.visibility_range_end = 90.0
	add_child(label)
	return label


func _light(stands: float) -> void:
	_lit = Materials.built_lit_by(_lamps, stands)


func _draw_floors(floors: RailShapes.Band) -> void:
	var ground := ArrayMesh.new()
	floors.onto(ground)
	var drawn := MeshInstance3D.new()
	drawn.name = "Platforms"
	drawn.mesh = ground
	_show(drawn)


func _draw_things() -> void:
	var pieces := _batch.pieces(MeshBatcher.MAIN)
	_batch = null
	var drawn := MeshInstance3D.new()
	drawn.name = "Things"
	drawn.mesh = ArrayMesh.new()
	_show(drawn)
	for piece: Array in pieces:
		if piece[0] == Materials.built_material():
			piece[0] = _lit
		_steps.push_front(MeshBatcher.add_piece.bind(drawn.mesh, piece))


func _show(part: MeshInstance3D) -> void:
	part.visibility_range_end = SEEN
	for k in part.mesh.get_surface_count():
		if part.mesh.surface_get_material(k) == Materials.built_material():
			part.mesh.surface_set_material(k, _lit)
	add_child(part)


## Trodden earth from the steps to the first houses.
func _draw_path() -> void:
	if path.size() < 2:
		return
	var band := RailShapes.Band.new(RailShapes.Stuff.ROAD)
	var frames: Array[Transform3D] = []
	for k in path.size():
		var way := path[mini(k + 1, path.size() - 1)] - path[maxi(k - 1, 0)]
		way.y = 0.0
		frames.append(Transform3D(Basis.looking_at(way.normalized(), Vector3.UP), path[k]))
	band.along(PackedVector2Array([Vector2(-1.3, 0.0), Vector2(-1.0, 0.07), Vector2(1.0, 0.07), Vector2(1.3, 0.0)]), [Color("a08e6c"), Color("b5a483"), Color("a08e6c")], frames)
	var mesh := ArrayMesh.new()
	band.onto(mesh)
	var drawn := MeshInstance3D.new()
	drawn.name = "Path"
	drawn.mesh = mesh
	drawn.visibility_range_end = 240.0
	drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(drawn)


## What the boards over a side say.
func say(side: float, text: String) -> void:
	for board: Label3D in _boards[side]:
		if board.text != text:
			board.text = text


## Where people wait on a side, the first of them nearest the middle: facing the track.
func waiting_spots(side: float) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for k in 12:
		var along := (2.0 + k * 1.7) * (1.0 if k % 2 == 0 else -1.0)
		out.append(line.on_platform(number, side, along, 1.5 + 0.55 * float((k * 7) % 3)))
	return out


## The way off a side's platform and to the town.
func way_out(side: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if side != town_side:
		var end := RailLine.PLATFORM_HALF + RailLine.RAMP - 1.2
		out.append(line.on_platform(number, side, RailLine.PLATFORM_HALF - 1.0, 2.6).origin)
		for x: float in [side * (EDGE + 1.0), -side * (EDGE + 1.0)]:
			out.append(line.frame(_at + end) * Vector3(x, 0.1, 0))
		out.append(line.on_platform(number, -side, RailLine.PLATFORM_HALF - 1.0, 2.6).origin)
	out.append(line.on_platform(number, town_side, 0.0, RailLine.PLATFORM_WIDE - 0.6).origin)
	out.append_array(path)
	return out
