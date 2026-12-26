extends RefCounted
## What of the plants in the country is in the way: trunks, boulders and fallen trees stop you, a
## bush and a sapling give way. The ground says where they grow (core/terrain_tile.gd); here
## is asked about them, by whoever moves.
##
## There are thousands about you, and only those near someone who can run into them have a shape
## the physics engine knows (`stand_about`), on a layer of their own: you see between trunks,
## and a camera or a wheel is not held up by one as by a wall. People, animals and the police on
## wheels have no bodies: they ask for a step round them (`past`).

const Screen := preload("res://core/screen.gd")

const LAYER := 32
const TILE := 256.0
## Where they stand is kept by cells of this size, and each is in every cell it comes this near to
## (m): whoever asks about a place looks into one.
const CELL := 8.0
const NEAR := 2.5
## Of each trunk in a cell: from (x, z) and to (x, z) (the same, but for one that lies), how
## thick, its foot and its top.
const FLOATS := 7
## Of each plant in the cell it stands in: x, z, its foot, how big, how tall for that, which way
## it is turned, its kind (Plants.Grower.nth), and which one it is of those that are drawn: the
## square of the tile and the number there.
const PLANT := 9
## The shapes are put up square by square: all that is this near now or in a moment (s), and
## further out one square a picture. (A shot or a look that goes further asks here.)
const SQUARE := 32.0
const AT_ONCE := 26.0
const LEAD := 0.75
const REACH := 74.0
const REACH_SPARING := 50.0
const GOES := 20.0  # so much further off they are taken down again (m)
const SUNK := 0.5
## A foot's or a wheel's height is no obstacle, and nobody is taller than this (m).
const STEPPED_OVER := 0.2
const TALL := 1.7
## Whoever goes round one looks so far ahead (m), and may brush the bark by this much.
const LOOKS := 1.8
const LOOKS_ALONG := 7.0  # past the end of one that lies
## What takes so much of a car's speed takes so many times that of a walker's pace.
const SLOWS := 3.0
const KEEPS_TO := 90  # steps of the physics engine
const BRUSH := 0.02
## Who walks straight at a trunk goes on along it with this share of their pace at least.
const SLIDES := 0.45

static var _tiles: Dictionary = {}  # Vector2i -> core/terrain_tile.gd
static var _stood: Dictionary = {}  # Vector2i (in squares) -> StaticBody3D, or null where there are none
static var _missing: Array[Vector2i] = []
static var _asked := Vector4i.MAX
static var _sides: Dictionary = {}  # who -> which side they went round last, and when
static var _shapes: Dictionary = {}
static var _waited := 0


## The plants of a tile are there, or they are gone.
static func lay(tile: RefCounted) -> void:
	_tiles[tile.key] = tile
	_asked = Vector4i.MAX


static func take_up(key: Vector2i) -> void:
	_tiles.erase(key)
	_asked = Vector4i.MAX
	for square: Vector2i in _stood.keys():
		if _tile_of(square) == key:
			_take_down(square)


static func clear() -> void:
	for square: Vector2i in _stood.keys():
		_take_down(square)
	_tiles.clear()
	_missing.clear()
	_asked = Vector4i.MAX


# --- Asked by whoever moves -----------------------------------------------------------------

## The trunks that come within NEAR of a place, FLOATS of each.
static func about(x: float, z: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if _tiles.is_empty():
		return out
	var cell := Vector2i(floori(x / CELL), floori(z / CELL))
	var key := Vector2i(floori(x / TILE), floori(z / TILE))
	var tile: RefCounted = _tiles.get(key)
	if tile and tile.trunks.has(cell):
		out = tile.trunks[cell]
	# (At a tile's edge those of the next one reach over.)
	var side := int(TILE / CELL) - 1
	var i := posmod(cell.x, side + 1)
	var j := posmod(cell.y, side + 1)
	if i == 0 or j == 0 or i == side or j == side:
		var by := Vector2i(-1 if i == 0 else 1 if i == side else 0, -1 if j == 0 else 1 if j == side else 0)
		var others: Array[Vector2i] = [by]
		if by.x != 0 and by.y != 0:
			others = [Vector2i(by.x, 0), Vector2i(0, by.y), by]
		for next in others:
			var other: RefCounted = _tiles.get(key + next)
			if other and other.trunks.has(cell):
				out = out + other.trunks[cell]  # (never into the tile's own)
	return out


## A step along the ground, turned so that it leads round whatever trunk is in its way: along the
## edge of it, on whichever side is less of a detour. `wide`: half of whoever goes there;
## `far`: how far they are going, where that is less than they look ahead. `who` (their instance's
## id): who has begun to go far round to one side keeps to it, or between two fallen trees that
## meet they would go to and fro for good.
static func past(from: Vector3, step: Vector3, wide := 0.3, far := LOOKS_ALONG, who := 0) -> Vector3:
	if _tiles.is_empty():
		return step
	var near := about(from.x, from.z)
	if near.is_empty():
		return step
	var way := Vector2(step.x, step.z)
	var long := way.length()
	if long < 0.00001:
		return step
	way /= long
	var at := Vector2(from.x, from.z)
	var look := clampf(far, long, LOOKS)
	var blocks := PackedInt32Array()
	for i in range(0, near.size(), FLOATS):
		if from.y > near[i + 6] - STEPPED_OVER or from.y + TALL < near[i + 5]:
			continue
		var room := near[i + 4] + wide
		var off := at - Geometry2D.get_closest_point_to_segment(at, Vector2(near[i], near[i + 1]), Vector2(near[i + 2], near[i + 3]))
		var gap := off.length()
		if gap < room - BRUSH:
			# In it already: out, and on along it.
			var out := off / gap if gap > 0.001 else way.orthogonal()
			var on := (way - out * minf(way.dot(out), 0.0)) * long * 0.5 + out * minf(room - gap, maxf(long, 0.02))
			return Vector3(on.x, step.y, on.y)
		if gap < room + look:
			blocks.append(i)
	if blocks.is_empty() or _open(near, blocks, at, way, look, wide, far):
		return step
	var turns: Array[float] = []
	for i in blocks:
		for k: int in ([0] if near[i] == near[i + 2] and near[i + 1] == near[i + 3] else [0, 2]):
			var to := Vector2(near[i + k], near[i + k + 1]) - at
			var half := asin(clampf((near[i + 4] + wide) / maxf(to.length(), 0.001), 0.0, 1.0))
			var straight := way.angle_to(to)
			turns.append(wrapf(straight - half, -PI, PI))
			turns.append(wrapf(straight + half, -PI, PI))
	var now := Engine.get_physics_frames()
	var side: float = _sides[who].x if _sides.has(who) and now - int(_sides[who].y) < KEEPS_TO else 0.0
	if side == 0.0:
		turns.sort_custom(func(a: float, b: float) -> bool: return absf(a) < absf(b))
	else:
		turns.sort_custom(func(a: float, b: float) -> bool: return fposmod(a * side, TAU) < fposmod(b * side, TAU))
	for tries: float in [look, minf(look, 0.5)]:
		for turn in turns:
			var other := way.rotated(turn)
			if _open(near, blocks, at, other, tries, wide, far):
				if who != 0 and side == 0.0 and absf(turn) > 1.3:
					if _sides.size() > 60:
						_sides.clear()
					_sides[who] = Vector2(signf(turn), now)
				elif side != 0.0 and fposmod(turn * side, TAU) > 1.0:
					_sides[who] = Vector2(side, now)
				return Vector3(other.x * long, step.y, other.y * long)
	return Vector3(0.0, step.y, 0.0)


static func _open(near: PackedFloat32Array, blocks: PackedInt32Array, at: Vector2, way: Vector2, look: float, wide: float, far: float) -> bool:
	var end := at + way * look
	var beyond := at + way * maxf(look, minf(far, LOOKS_ALONG))
	for i in blocks:
		var a := Vector2(near[i], near[i + 1])
		var b := Vector2(near[i + 2], near[i + 3])
		var room := near[i + 4] + wide - BRUSH
		if a == b:
			if a.distance_squared_to(Geometry2D.get_closest_point_to_segment(a, at, end)) < room * room:
				return false
		else:
			var points := Geometry2D.get_closest_points_between_segments(at, beyond, a, b)
			if points[0].distance_squared_to(points[1]) < room * room:
				return false
	return true


## Which way you go who walk against a trunk, `way` being where you want to: along its bark, and
## the more slowly the squarer you met it.
static func along(at: Vector3, way: Vector3, wide: float) -> Vector3:
	var near := about(at.x, at.z)
	for i in range(0, near.size(), FLOATS):
		if near[i] != near[i + 2] or near[i + 1] != near[i + 3] or at.y > near[i + 6] - STEPPED_OVER or at.y + TALL < near[i + 5]:
			continue
		var out := Vector2(at.x - near[i], at.z - near[i + 1])
		var into := -out.normalized().dot(Vector2(way.x, way.z).normalized())
		if out.length() > near[i + 4] + wide or into < 0.2:
			continue
		var side := out.orthogonal().normalized()
		if side.dot(Vector2(way.x, way.z)) < 0.0:
			side = -side
		return Vector3(side.x, 0.0, side.y) * way.length() * maxf(sqrt(1.0 - into * into), SLIDES)
	return way


## Is there a trunk where someone so wide would stand?
static func taken(at: Vector3, wide := 0.35) -> bool:
	var near := about(at.x, at.z)
	var spot := Vector2(at.x, at.z)
	for i in range(0, near.size(), FLOATS):
		var room := near[i + 4] + wide
		if at.y < near[i + 6] - STEPPED_OVER and at.y + TALL > near[i + 5] and spot.distance_squared_to(Geometry2D.get_closest_point_to_segment(spot, Vector2(near[i], near[i + 1]), Vector2(near[i + 2], near[i + 3]))) < room * room:
			return true
	return false


## The place itself, or the nearest one beside the trunk that is there.
static func beside(at: Vector3, wide := 0.35) -> Vector3:
	if not taken(at, wide):
		return at
	for ring in range(1, 9):
		for k in 12:
			var out := at + Vector3(cos(k * TAU / 12.0), 0.0, sin(k * TAU / 12.0)) * ring * 0.4
			if not taken(out, wide):
				return out
	return at


## The first trunk on a straight line: how far along it is (m; INF: there is none).
static func first(from: Vector3, to: Vector3, wide := 0.0) -> float:
	if _tiles.is_empty():
		return INF
	var flat := Vector2(to.x - from.x, to.z - from.z)
	var long := flat.length()
	if long < 0.01:
		return INF
	var way := flat / long
	var start := Vector2(from.x, from.z)
	var climb := (to.y - from.y) / long
	var best := INF
	var last := Vector2i.MAX
	var steps := ceili(long / (2.0 * (NEAR - wide)))
	for k in steps + 1:
		var on := long * k / steps
		if on - 2.0 * NEAR > best:
			break
		var at := start + way * on
		var cell := Vector2i(floori(at.x / CELL), floori(at.y / CELL))
		if cell == last:
			continue
		last = cell
		var near := about(at.x, at.y)
		for i in range(0, near.size(), FLOATS):
			var met := _met(start, way, long, Vector2(near[i], near[i + 1]), Vector2(near[i + 2], near[i + 3]), near[i + 4] + wide)
			var high := from.y + climb * met
			if met < best and high < near[i + 6] and high > near[i + 5] - SUNK:
				best = met
	return best * sqrt(1.0 + climb * climb)


## How far along a line from `start` it comes within `room` of a stretch (INF: never).
static func _met(start: Vector2, way: Vector2, long: float, a: Vector2, b: Vector2, room: float) -> float:
	var points := Geometry2D.get_closest_points_between_segments(start, start + way * long, a, b)
	var gap := points[0].distance_to(points[1])
	if gap >= room:
		return INF
	var on := (points[0] - start).dot(way)
	if a == b:
		return maxf(on - sqrt(room * room - gap * gap), 0.0)
	# (One that lies: back from where it is nearest, a little at a time.)
	while on > 0.0:
		var at := start + way * on
		if at.distance_to(Geometry2D.get_closest_point_to_segment(at, a, b)) >= room:
			break
		on -= 0.05
	return maxf(on, 0.0)


## For a line the engine found nothing on: does it meet a trunk where none has its shape up?
static func hide(from: Vector3, to: Vector3) -> bool:
	return not (_tiles.is_empty() or (_is_up(from) and _is_up(to))) and first(from, to) < INF


static func _is_up(at: Vector3) -> bool:
	return _stood.has(Vector2i(floori(at.x / SQUARE), floori(at.z / SQUARE)))


## The cells within `reach` of a place in which anything stands: [tile, cell] each, for
## `tile.standing[cell]`, PLANT of each plant.
static func cells(at: Vector3, reach: float) -> Array[Array]:
	var out: Array[Array] = []
	if _tiles.is_empty():
		return out
	for i in range(floori((at.x - reach) / CELL), floori((at.x + reach) / CELL) + 1):
		for j in range(floori((at.z - reach) / CELL), floori((at.z + reach) / CELL) + 1):
			var cell := Vector2i(i, j)
			var tile: RefCounted = _tiles.get(Vector2i(floori(i * CELL / TILE), floori(j * CELL / TILE)))
			if tile and tile.standing.has(cell):
				out.append([tile, cell])
	return out


## What share of their pace is left to someone on foot there: less in a bush or a sapling.
static func through(at: Vector3) -> float:
	for one: Array in cells(at, 1.2):
		var all: PackedFloat32Array = one[0].standing[one[1]]
		for i in range(0, all.size(), PLANT):
			var gives: Vector2 = one[0].kind_of(int(all[i + 6])).gives
			var reach := gives.x * all[i + 3] * 0.8
			if reach > 0.0 and Vector2(all[i] - at.x, all[i + 1] - at.z).length_squared() < reach * reach and at.y < all[i + 2] + 1.5:
				return 1.0 - gives.y * SLOWS
	return 1.0


# --- Shapes ---------------------------------------------------------------------------------

## Those near whoever the terrain follows, and where they will be, have theirs up.
static func stand_about(parent: Node3D, here: Vector3, going: Vector3) -> void:
	if _tiles.is_empty():
		return
	var ahead := here + going * LEAD
	var asks := Vector4i(floori(here.x / CELL), floori(here.z / CELL), floori(ahead.x / CELL), floori(ahead.z / CELL))
	if asks != _asked:
		_asked = asks
		_look_round(Vector2(here.x, here.z), Vector2(ahead.x, ahead.z))
	while not _missing.is_empty():
		var square := _missing[0]
		if _off(square, Vector2(here.x, here.z), Vector2(ahead.x, ahead.z)) > AT_ONCE:
			if not Screen.has_room(_waited):
				_waited += 1
				return
			_waited = 0
			_missing.pop_front()
			var began := Time.get_ticks_usec()
			_stand(parent, square)
			Screen.spend(Time.get_ticks_usec() - began)
			return
		_missing.pop_front()
		_stand(parent, square)


static func _look_round(here: Vector2, ahead: Vector2) -> void:
	var reach := REACH_SPARING if Screen.sparing else REACH
	for square: Vector2i in _stood.keys():
		if _off(square, here, ahead) > reach + GOES:
			_take_down(square)
	_missing.clear()
	var low := (here.min(ahead) - Vector2.ONE * reach) / SQUARE
	var high := (here.max(ahead) + Vector2.ONE * reach) / SQUARE
	for i in range(floori(low.x), floori(high.x) + 1):
		for j in range(floori(low.y), floori(high.y) + 1):
			var square := Vector2i(i, j)
			if not _stood.has(square) and _tiles.has(_tile_of(square)) and _off(square, here, ahead) < reach:
				_missing.append(square)
	_missing.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _off(a, here, ahead) < _off(b, here, ahead))


## How far a square is from the nearer of two places.
static func _off(square: Vector2i, here: Vector2, ahead: Vector2) -> float:
	var low := Vector2(square) * SQUARE
	var high := low + Vector2.ONE * SQUARE
	return minf(here.distance_to(here.clamp(low, high)), ahead.distance_to(ahead.clamp(low, high)))


static func _tile_of(square: Vector2i) -> Vector2i:
	return Vector2i(floori(square.x * SQUARE / TILE), floori(square.y * SQUARE / TILE))


static func _take_down(square: Vector2i) -> void:
	var body: Variant = _stood[square]
	_stood.erase(square)
	if is_instance_valid(body):
		body.queue_free()


## One body with the trunks of a square. (Each a capsule, sunk in the ground: a car's box and a
## person's meet a round thing, and slide off it.)
static func _stand(parent: Node3D, square: Vector2i) -> void:
	_stood[square] = null
	var tile: RefCounted = _tiles.get(_tile_of(square))
	if tile == null:
		_stood.erase(square)
		return
	var body: StaticBody3D = null
	var of_stone := PackedInt32Array()
	var across := int(SQUARE / CELL)
	for k in across * across:
		var cell := square * across + Vector2i(k % across, k / across)
		if not tile.standing.has(cell):
			continue
		var all: PackedFloat32Array = tile.standing[cell]
		for i in range(0, all.size(), PLANT):
			var kind: RefCounted = tile.kind_of(int(all[i + 6]))
			if kind.solid.x <= 0.0:
				continue
			if body == null:
				body = StaticBody3D.new()
				body.collision_layer = LAYER
				body.collision_mask = 0
			if kind.stone:
				of_stone.append(body.get_shape_owners().size())
			_put_up(body, all, i, kind)
	if body:
		body.set_meta(&"trunks", of_stone)  # (which of its shapes are no trunks but boulders)
		parent.add_child(body)
		_stood[square] = body


static func _put_up(body: StaticBody3D, all: PackedFloat32Array, i: int, kind: RefCounted) -> void:
	var big := all[i + 3]
	var thick: float = kind.solid.x * big
	var at := Transform3D(Basis.IDENTITY, Vector3(all[i], all[i + 2], all[i + 1]))
	var long := 0.0
	if kind.lies != Vector2.ZERO:
		long = (kind.lies.y - kind.lies.x) * big
		at.basis = Basis(Vector3.UP, all[i + 5]) * Basis(Vector3.BACK, PI * 0.5)
		at.origin += Basis(Vector3.UP, all[i + 5]).x * (kind.lies.x + kind.lies.y) * 0.5 * big + Vector3.UP * (kind.solid.y * big * all[i + 4] - thick)
	else:
		var top: float = kind.solid.y * big * all[i + 4]
		long = maxf(top + SUNK + thick, thick * 2.0)
		at.origin.y += top - long * 0.5
	var owner := body.create_shape_owner(body)
	body.shape_owner_add_shape(owner, _capsule(thick, long))
	body.shape_owner_set_transform(owner, at)


## (Shared by all that are as thick and as long, to a few centimetres.)
static func _capsule(thick: float, long: float) -> CapsuleShape3D:
	var key := Vector2i(maxi(roundi(thick / 0.03), 2), roundi(long / 0.2))
	if not _shapes.has(key):
		var made := CapsuleShape3D.new()
		made.radius = key.x * 0.03
		made.height = maxf(key.y * 0.2, made.radius * 2.0)
		_shapes[key] = made
	return _shapes[key]


## How many shapes there are now, for whoever counts the cost.
static func shapes_up() -> int:
	var count := 0
	for body: Variant in _stood.values():
		if is_instance_valid(body):
			count += (body as StaticBody3D).get_shape_owners().size()
	return count
