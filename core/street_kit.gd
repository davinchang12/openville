extends RefCounted
## Procedural street furniture and buildings: shophouses (ruko), power lines, trees,
## parked scooters. Everything is emitted as shapes into a MeshBatcher, plus collision
## boxes. What a shophouse and a tower look like is in core/shophouse.gd and core/tower.gd;
## here is what they are: how big, what the city's dice say of them, what is solid.
##
## Coordinates use a transform stack (push/pop), so a building can be authored in its own
## local space: facade on the z = 0 plane facing -Z, width along X, depth along +Z.

const MeshBatcher := preload("res://core/mesh_batcher.gd")
const CityShapes := preload("res://core/city_shapes.gd")
const Facade := preload("res://core/facade.gd")
const Shophouse := preload("res://core/shophouse.gd")
const Tower := preload("res://core/tower.gd")
const SideWall := preload("res://core/side_wall.gd")
const MAIN := MeshBatcher.MAIN
const FINE := MeshBatcher.FINE
const FAR := MeshBatcher.FAR
const SHADE := MeshBatcher.SHADE

var batcher: MeshBatcher
var collision: StaticBody3D
var labels: Node3D
var rng: RandomNumberGenerator
var style: Dictionary = {}   # region "city.buildings" settings
## While true nothing is built (no meshes, collision, occluders or labels) but the rng is
## drawn from exactly as it would be: so something can be left out, or built another way,
## without moving anything built after it (see home()).
var dry := false
## A block of a streamed city is made in two goes: what is solid at once, for all of it, and
## what it looks like bit by bit (core/city_block.gd). Each leaves the other out.
var with_solids := true
var with_looks := true
## How high the land is outside the city: func(x, z) -> float (what stands on a beach asks).
var ground_at := Callable()
## Its street lamps are on the map of what they light already (core/city_stream.gd).
var lamps_known := false

## Not null: whoever builds does it bit by bit, and what is one bit goes in here, as
## [where, the bit, whose it is], instead of being done at once (core/city_block.gd).
var turns: Variant = null

var _stack: Array[Transform3D] = [Transform3D.IDENTITY]
## Solid building masses as occluder triangles, so whatever they hide isn't drawn.
var _occ_vertices := PackedVector3Array()
var _occ_indices := PackedInt32Array()
## The shophouses built so far, for dress_sides(): {at, width, height, corner, wall, accent}.
var _built: Array[Dictionary] = []


func _init(p_batcher: MeshBatcher, p_collision: StaticBody3D, p_labels: Node3D, p_rng: RandomNumberGenerator, p_style: Dictionary) -> void:
	batcher = p_batcher
	collision = p_collision
	labels = p_labels
	rng = p_rng
	style = p_style


func push(t: Transform3D) -> void:
	_stack.append(_stack[-1] * t)


func pop() -> void:
	_stack.pop_back()


static func at(pos: Vector3, yaw_deg := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)), pos)


## Color: a palette name, a "#hex" string or a Color.
func color_of(value: Variant) -> Color:
	if value is Color:
		return value
	var text := String(value)
	if text.begins_with("#"):
		return Color(text)
	return Content.color(text)


## A bit of the building being made, now or when its turn comes.
func in_turn(bit: Callable) -> void:
	if turns == null:
		bit.call()
	else:
		turns.append([_stack[-1], bit, bit.get_object()])  # (the last to keep it: a Callable does not)


## Is anything drawn made in this layer now?
func takes(layer: int) -> bool:
	return with_looks and not dry and batcher.takes(layer)


## Where the building being made stands.
func here() -> Transform3D:
	return _stack[-1]


## Dice of a thing's own, from where it stands: what they decide is the same in every game
## and leaves the city's shared dice alone.
func own_dice(what: String) -> RandomNumberGenerator:
	var own := RandomNumberGenerator.new()
	own.seed = hash([what, Vector3i((here().origin * 10.0).round())])
	return own


## One of the region's options for `key`, by a thing's own dice.
func pick_own(own: RandomNumberGenerator, key: String, fallback: Array) -> Variant:
	var options: Array = style.get(key, fallback)
	return options[own.randi() % options.size()]


## Half the outline of what somebody without a head wears in a shop window, from the foot up.
const OUTFIT := {
	"shirt": [Vector2(0.38, -0.5), Vector2(0.35, -0.2), Vector2(0.50, 0.26), Vector2(0.42, 0.39), Vector2(0.17, 0.5)],
	"skirt": [Vector2(0.50, -0.5), Vector2(0.46, 0.0), Vector2(0.34, 0.5)],
}

static var _units := {}


## The shapes things are put together from, 1 m each way (a "pane" and a "disc" face -Z).
static func unit(what: String) -> Array:
	var known: Variant = _units.get(what)  # (every part of every house asks)
	if known == null:
		known = _unit(what)
		_units[what] = known
	return known


static func _unit(what: String) -> Array:
	match what:
		"box", "prism":
			return MeshBatcher.unit_arrays(what)
		"pane":
			return CityShapes.keep(["pane"], func() -> Array: return CityShapes.wall(-0.5, 0.5, -0.5, 0.5, [], 0.0)[0])
		"slab":  # a flat piece of ground, seen from above
			return CityShapes.keep(["slab"], func() -> Array:
				var flat: Array = CityShapes.wall(-0.5, 0.5, -0.5, 0.5, [], 0.0)[0]
				var laid := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
				return [laid * (flat[0] as PackedVector3Array), laid * (flat[1] as PackedVector3Array)])
		"disc":
			return CityShapes.keep(["disc"], func() -> Array:
				var sheet := CityShapes.Sheet.new()
				for k in 10:
					var a := Vector2.from_angle(TAU * k / 10.0) * 0.5
					var b := Vector2.from_angle(TAU * (k + 1) / 10.0) * 0.5
					sheet.triangle(Vector3.ZERO, Vector3(a.x, a.y, 0), Vector3(b.x, b.y, 0), Vector3.FORWARD)
				return sheet.shape())
		"drum", "cylinder":
			return CityShapes.keep(["drum"], func() -> Array: return MeshBatcher.one_wide(CityShapes.extrude(CityShapes.circle(1.0, 10), -0.5, 0.5, true, true)))
		"pot":  # wider at the top
			return CityShapes.keep(["pot"], func() -> Array: return _cone(0.36, 0.5))
		"cone":
			return CityShapes.keep(["cone"], func() -> Array: return _cone(0.5, 0.0))
		"shirt", "skirt":  # on somebody's shape in a shop window
			return CityShapes.keep([what], func() -> Array:
				var line: Array = OUTFIT[what]
				var up := PackedVector3Array(line.map(func(p: Vector2) -> Vector3: return Vector3(0, p.y, 0)))
				return CityShapes.tube(up, PackedFloat32Array(line.map(func(p: Vector2) -> float: return p.x)), 6))
		"rod":
			return CityShapes.keep(["rod"], func() -> Array: return MeshBatcher.one_wide(CityShapes.tube(PackedVector3Array([Vector3(0, -0.5, 0), Vector3(0, 0.5, 0)]), PackedFloat32Array([0.5]), 4)))
		"bush":
			return CityShapes.keep(["bush"], func() -> Array: return CityShapes.ball(8, 5))
		"bead":  # a ball no bigger than a fist or a head
			return CityShapes.keep(["bead"], func() -> Array: return MeshBatcher.one_wide(CityShapes.ball(6, 4)))
		"bloom":
			return CityShapes.keep(["bloom"], func() -> Array: return MeshBatcher.one_wide(CityShapes.ball(6, 3)))
		"jar":
			return CityShapes.keep(["jar"], func() -> Array: return MeshBatcher.one_wide(CityShapes.extrude(CityShapes.circle(1.0, 6), -0.5, 0.5)))
		"stud", "rail":  # a box against a wall, without the back and the two ends nobody sees
			return CityShapes.keep([what], func() -> Array: return MeshBatcher.one_wide(_seen([Vector3.LEFT, Vector3.RIGHT] if what == "stud" else [Vector3.UP, Vector3.DOWN])))
		"flush":  # a box against a wall
			return CityShapes.keep(["flush"], func() -> Array: return MeshBatcher.one_wide(_seen([Vector3.LEFT, Vector3.RIGHT, Vector3.UP, Vector3.DOWN])))
		"packet":  # a box on a shelf against a wall
			return CityShapes.keep(["packet"], func() -> Array: return MeshBatcher.one_wide(_seen([Vector3.LEFT, Vector3.RIGHT, Vector3.UP])))
		_:
			return CityShapes.keep(["ball"], func() -> Array: return CityShapes.ball())


## The side of a box that faces the street (-Z), and those that face any of these ways.
static func _seen(also: Array) -> Array:
	var box := MeshBatcher.unit_arrays("box")
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	for i in box[1].size():
		if box[1][i].z < -0.5 or also.any(func(way: Vector3) -> bool: return way.dot(box[1][i]) > 0.5):
			v.append(box[0][i])
			n.append(box[1][i])
	return [v, n]


static func _cone(low: float, high: float) -> Array:
	return CityShapes.tube(PackedVector3Array([Vector3(0, -0.5, 0), Vector3(0, 0.5, 0)]), PackedFloat32Array([low, high]), 10, high > 0.0)


## A shape (see CityShapes) in the space of the building being made. (What is slight goes to
## another layer than the one it is put in: the batcher knows whether it takes it.)
func put(shape: Array, xform: Transform3D, color: Color, kind := "paint", layer := MAIN, glow := Color.BLACK) -> void:
	if with_looks and not dry:
		batcher.put(shape, _stack[-1] * xform, color, kind, layer, glow)


## A wall with its windows drawn on it (see CityShapes.walls and core/facade.gdshaderinc).
func put_face(shape: Array, xform: Transform3D, color: Color, look: int, own: int, layer := MAIN) -> void:
	if takes(layer):
		batcher.put_face(shape, _stack[-1] * xform, color, look, own, layer)


## Paint on the ground: x by z, its middle at pos.
func flat(size: Vector2, pos: Vector3, color: Variant, layer := MAIN) -> void:
	put(unit("slab"), sized(Vector3(size.x, 1.0, size.y), pos), color_of(color), "paint", layer)


## Anything this big and up is seen from afar, and casts a shadow if it stands up.
const BIG := 2.0

## A simple part by its size and middle. Big ones stand in for themselves far away and
## throw the shadow; for `layer` FINE, neither.
func add(type: String, size: Vector3, pos: Vector3, color: Variant, kind := "paint", rot := Vector3.ZERO, layer := MAIN) -> void:
	if dry or not with_looks:
		return
	var xf := Transform3D(Basis.from_euler(rot * PI / 180.0), pos) * Transform3D(Basis.from_scale(size), Vector3.ZERO)
	var glow := Color.BLACK
	if kind == "window":
		glow = Shophouse.LIT[0]
	elif kind == "light":
		glow = color_of(color)
	put(unit(type), xf, color_of(color), kind, layer, glow)
	if layer == MAIN and size.length() >= BIG:
		put(unit(type), xf, color_of(color), kind, FAR, glow)
		if minf(size.x, size.z) >= 0.15 and size.y >= 0.3:
			put(unit(type), xf, color_of(color), "paint", SHADE)


func solid(size: Vector3, pos: Vector3, turn := Basis()) -> void:
	if dry or not with_solids:
		return
	var shape := BoxShape3D.new()
	shape.size = size
	var node := CollisionShape3D.new()
	node.shape = shape
	node.transform = _stack[-1] * Transform3D(turn, pos)
	collision.add_child(node)


## There is a floor to walk on in here, `width` by `depth` from the facade: what stands
## round it throws no shade of the street's over it (core/ground_shade.gd).
func _indoors(width: float, depth: float) -> void:
	if dry or not with_solids:
		return
	var rooms: Array = collision.get_meta(&"rooms", [])
	rooms.append([here() * Transform3D(Basis(), Vector3(0, 0, depth * 0.5)), Vector2(width * 0.5, depth * 0.5)])
	collision.set_meta(&"rooms", rooms)


## A box that hides what's behind it (see build_occluder()). Inset a little so the
## facade details on its faces are never hidden by it.
func occluder(size: Vector3, pos: Vector3, inset := 0.3) -> void:
	var half := size * 0.5 - Vector3.ONE * inset
	if not takes(MAIN) or half.x <= 0.0 or half.y <= 0.0 or half.z <= 0.0:
		return
	var base := _occ_vertices.size()
	var xf := _stack[-1] * Transform3D(Basis(), pos)
	for i in 8:
		_occ_vertices.append(xf * Vector3(half.x * (1 if i & 1 else -1), half.y * (1 if i & 2 else -1), half.z * (1 if i & 4 else -1)))
	for f in [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]:
		_occ_indices.append_array([base + f[0], base + f[1], base + f[2], base + f[0], base + f[2], base + f[3]])


## One occluder node for every occluder() box added so far, or null if there are none.
func build_occluder(node_name := "Occluder") -> OccluderInstance3D:
	if _occ_indices.is_empty():
		return null
	var shape := ArrayOccluder3D.new()
	shape.set_arrays(_occ_vertices, _occ_indices)
	var node := OccluderInstance3D.new()
	node.name = node_name
	node.occluder = shape
	return node


func segment(a: Vector3, b: Vector3, diameter: float, color: Variant, kind := "rubber", layer := MAIN) -> void:
	var dir := b - a
	var length := dir.length()
	if length < 0.001 or not takes(layer) and not takes(FINE):
		return
	put(unit("rod"), Transform3D(Basis(Quaternion(Vector3.UP, dir / length)) * Basis.from_scale(Vector3(diameter, length, diameter)), (a + b) * 0.5), color_of(color), kind, layer)


## Three-sided, and only drawn close by: a wire is thinner than a pixel from across a block.
func cable(a: Vector3, b: Vector3, sag: float, diameter := 0.025) -> void:
	if not takes(FINE):
		return
	const STEPS := 7
	var points := PackedVector3Array()
	for i in STEPS + 1:
		var t := float(i) / STEPS
		points.append(a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0))
	put(CityShapes.tube(points, PackedFloat32Array([diameter * 0.6])), Transform3D.IDENTITY, Color("1c1c1e"), "paint", FINE)


func sign_text(text: String, pos: Vector3, color: Color, font_size: int, yaw := 180.0) -> void:
	if not takes(MAIN):
		return
	var label := Label3D.new()
	label.text = text
	label.font_size = font_size
	label.pixel_size = 0.0055
	label.modulate = color
	label.outline_size = 0
	label.double_sided = false
	label.visibility_range_end = 150.0  # unreadable further away
	# Labels face +Z by default; signs face the street (-Z in building space).
	label.transform = _stack[-1] * at(pos, yaw)
	labels.add_child(label)


func _pick(key: String, fallback: Array) -> Variant:
	var options: Array = style.get(key, fallback)
	return options[rng.randi() % options.size()]


# --- Shophouse ---------------------------------------------------------------------------

## A shophouse with its facade on z = 0 (facing -Z), centered on x = 0, standing on y = 0.
## left/right_exposed: the side wall faces a street (corner unit) and gets a side shop,
## awning, sign and windows.
## interior: the ground floor is a shop you can walk into (door gap in the glass front,
## shelves, a counter at the back). The counter's front is at z = SHOP_COUNTER_Z.
## home_plate: not empty for a home (see home() and other_home()): the ground floor is lived
## in, and this goes on a small house-number plate instead of the shop sign.
## front: a home's ground floor: "shutter" (yours: a garage and a room, see home()) or
## "door" (someone else's: a front door and a room, see other_home()); or a landmark's or
## a shop's: "hall" and "room" (empty, to be furnished: core/interior.gd, core/room.gd).
## shown: what is in the windows of one you can walk into (Shophouse.SHOWN).
const SHOP_ROOM_DEPTH := 6.0
const SHOP_ROOM_HEIGHT := 3.0
const SHOP_COUNTER_Z := 4.3
const SHOP_DOOR_WIDTH := 1.6
const TILL := Vector3(0.3, 0.25, 0.4)


func ruko(width: float, floors: int, shop_name: String, left_exposed := false, right_exposed := false, interior := false, home_plate := "", front := "shutter", shown := Shophouse.PLANTS) -> void:
	var depth := Shophouse.DEPTH
	var h := floors * Shophouse.FLOOR + 0.5
	if not with_looks and not interior and home_plate.is_empty() and front not in ["hall", "room"]:
		solid(Vector3(width, h, depth), Vector3(0, h * 0.5, depth * 0.5))
		return
	var dice := _shophouse_dice(floors, width, left_exposed, right_exposed, interior)
	if dry:
		return
	var wall: Color = dice["wall"]
	var corner := -1 if left_exposed else (1 if right_exposed else 0)
	var house := Shophouse.new()
	if with_looks:
		house.shown = shown
		house.build(self, width, floors, shop_name, corner, interior or front in ["hall", "room"], home_plate, dice)
	if not home_plate.is_empty() and front == "door":
		_house_rooms(width, depth, h, wall)
	elif not home_plate.is_empty():
		_home_rooms(width, depth, h, wall)
	elif front in ["hall", "room"]:
		_hall_room(width, depth, h, wall, front == "hall")
	elif interior:
		_shop_room(width, depth, h, wall, dice["goods"])
	else:
		solid(Vector3(width, h, depth), Vector3(0, h * 0.5, depth * 0.5))
	if not with_looks:
		return
	# What hides things behind it: the body, but where it is rounded only what is inside.
	var foot := SHOP_ROOM_HEIGHT if interior or front in ["hall", "room"] or not home_plate.is_empty() else 0.0
	var inset := 0.05 if foot > 0.0 else 0.3
	if corner == 0:
		occluder(Vector3(width, h - foot, depth), Vector3(0, (h + foot) * 0.5, depth * 0.5), inset)
	else:
		var r: float = house.upper.radius
		if foot == 0.0:
			foot = Shophouse.FLOOR - inset * 2.0
			occluder(Vector3(width, Shophouse.FLOOR, depth), Vector3(0, Shophouse.FLOOR * 0.5, depth * 0.5), inset)
		occluder(Vector3(width - r, h - foot, depth), Vector3(-corner * r * 0.5, (h + foot) * 0.5, depth * 0.5), inset)
		occluder(Vector3(width, h - foot, depth - r), Vector3(0, (h + foot) * 0.5, (depth + r) * 0.5), inset)
	_built.append({"at": here(), "width": width, "height": h, "corner": corner, "wall": wall, "accent": house.accent})


## Everything the city's dice say of a shophouse, drawn in one place and always in this
## order, whatever is then built with it: a draw more or fewer here and every building
## after it is another one.
func _shophouse_dice(floors: int, width: float, left_exposed: bool, right_exposed: bool, interior: bool) -> Dictionary:
	var out := {"wall": color_of(_pick("wall_colors", ["wall_cream"])), "glass": String(style.get("shopfront", "shutter")) == "glass",
		"goods": [], "crates": [], "storeys": [], "side_lit": [], "door_side": 1.0, "front_lit": true, "tank": "", "antenna": false}
	var half := width * 0.5
	if interior:
		for k in 42:
			out["goods"].append([rng.randf_range(0.18, 0.32), _goods_color()])
	else:
		if out["glass"]:
			out["door_side"] = 1.0 if rng.randf() < 0.5 else -1.0
			out["front_lit"] = rng.randf() < 0.8
		for k in rng.randi_range(2, 4):
			var x := rng.randf_range(-half + 0.8, half - 0.8)
			var tall := rng.randf_range(0.5, 1.6)
			out["crates"].append([x, tall, [_goods_color(), _goods_color(), _goods_color()]])
	out["awning"] = _pick("awning_colors", ["awning_blue"])
	out["sign"] = _pick("sign_colors", [["sign_red", "white"]])
	for f in range(1, floors):
		var storey := {"lit": rng.randf() < 0.6, "balcony": rng.randf() < 0.45, "laundry": [], "ac": 0.0}
		if storey["balcony"] and style.get("balcony_laundry", true):
			for k in rng.randi_range(2, 5):
				var wide := rng.randf_range(0.3, 0.55)
				var tall := rng.randf_range(0.45, 0.8)
				storey["laundry"].append([wide, tall, _goods_color()])
		if rng.randf() < 0.6:
			storey["ac"] = 1.0 if rng.randf() < 0.5 else -1.0
		out["storeys"].append(storey)
	for exposed: bool in [left_exposed, right_exposed]:
		if not exposed:
			continue
		if out["glass"]:
			rng.randf()  # (a side window's light, once)
		for k in (floors - 1) * 3:
			out["side_lit"].append(rng.randf() < 0.5)
	if rng.randf() < float(style.get("water_tank_chance", 0.75)):
		out["tank"] = "tank_orange" if rng.randf() < 0.5 else "tank_blue"
	out["antenna"] = rng.randf() < 0.5
	return out


## The walls that show over a lower neighbour, or where there is none. After the last
## shophouse: only then is it known who stands beside whom.
func dress_sides() -> void:
	var all := _built.duplicate()
	for one in all:
		in_turn(_dress.bind(one, all))
	_built.clear()


func _dress(one: Dictionary, all: Array[Dictionary]) -> void:
	for side: int in [-1, 1]:
		if side == one["corner"]:
			continue
		var half: float = one["width"] * 0.5
		var hidden := 0.0
		for z: float in [1.5, 6.0, 10.5]:
			var spot: Vector3 = one["at"] * Vector3(side * (half + 0.4), 0, z)
			for other in all:
				var local: Vector3 = (other["at"] as Transform3D).affine_inverse() * spot
				if absf(local.x) < other["width"] * 0.5 and local.z > 0.0 and local.z < Shophouse.DEPTH:
					hidden = maxf(hidden, other["height"] + 0.5)
		if one["height"] - hidden < 1.9:
			continue
		push(one["at"])
		var frame := at(Vector3(half, 0, 0), -90.0) if side > 0 else at(Vector3(-half, 0, Shophouse.DEPTH), 90.0)
		SideWall.dress(Facade.new(self, frame, Shophouse.DEPTH), hidden, one["height"], style.get("side_walls", ["windows"]),
			one["wall"], one["accent"], own_dice("side %d" % side))
		pop()


## A taller building, for the middle of a block and the skyline. (The dice say its color
## and which floors are lit; the rest is core/tower.gd's.)
func tower(size: Vector3) -> void:
	var wall := color_of(_pick("wall_colors", ["wall_cream"]))
	var lit := []
	for f in range(1, int(size.y / Tower.FLOOR)):
		lit.append(rng.randf() < 0.55)
	if dry:
		return
	solid(size, Vector3(0, size.y * 0.5, 0))
	if with_looks:
		Tower.new().build(self, size, wall, lit)


## A detached house with a pitched roof, facade on z = 0 facing -Z, centered on x = 0.
## Region style keys: house_wall_colors, roof_colors.
func house(width: float, depth: float, floors: int) -> void:
	var floor_h := 3.0
	var wall_h := floors * floor_h
	var wall := color_of(_pick("house_wall_colors", ["wall_white", "wall_cream", "wall_sand"]))
	var roof := color_of(_pick("roof_colors", ["#8a3b2e", "#4a4f57", "#6b4a3a"]))
	var trim := wall.darkened(0.25)
	add("box", Vector3(width + 0.3, 0.4, depth + 0.3), Vector3(0, 0.2, depth * 0.5), "concrete", "concrete")
	add("box", Vector3(width, wall_h, depth), Vector3(0, 0.4 + wall_h * 0.5, depth * 0.5), wall)
	occluder(Vector3(width, wall_h, depth), Vector3(0, 0.4 + wall_h * 0.5, depth * 0.5))
	solid(Vector3(width, wall_h + 0.4, depth), Vector3(0, (wall_h + 0.4) * 0.5, depth * 0.5))
	# Pitched roof, gable toward the street, with a little overhang and a board along its edge.
	var roof_h := minf(width, depth) * 0.32
	add("prism", Vector3(width + 0.9, roof_h, depth + 1.0), Vector3(0, 0.4 + wall_h + roof_h * 0.5, depth * 0.5), roof, "paint")
	add("box", Vector3(width + 0.7, 0.16, depth + 0.8), Vector3(0, 0.4 + wall_h, depth * 0.5), Color("f0ece0"))
	add("drum", Vector3(0.7, 0.08, 0.7), Vector3(0, 0.4 + wall_h + roof_h * 0.42, -0.42), trim, "paint", Vector3(90, 0, 0), FINE)
	# Front door under a porch, windows on every floor.
	var door_x := width * 0.22 * (1.0 if rng.randf() < 0.5 else -1.0)
	add("box", Vector3(1.0, 2.1, 0.08), Vector3(door_x, 1.45, -0.04), "#5a3b26", "wood")
	add("box", Vector3(1.24, 2.24, 0.04), Vector3(door_x, 1.5, -0.03), "#f0ece0", "paint", Vector3.ZERO, FINE)
	add("box", Vector3(2.5, 0.14, 1.5), Vector3(door_x, 2.85, -0.75), roof)
	add("box", Vector3(2.3, 0.36, 1.4), Vector3(door_x, 0.18, -0.7), "concrete", "concrete")
	for x: float in [-1.1, 1.1]:
		add("drum", Vector3(0.14, 2.5, 0.14), Vector3(door_x + x, 1.6, -1.35), "#f0ece0")
	for f in floors:
		var y := 0.4 + f * floor_h + 1.6
		for x: float in [-width * 0.28, width * 0.28]:
			if f == 0 and absf(x - door_x) < 1.0:
				continue
			add("box", Vector3(1.4, 1.4, 0.06), Vector3(x, y, -0.03), "#f0ece0")
			add("box", Vector3(1.2, 1.2, 0.06), Vector3(x, y, -0.08), "glass", "window" if rng.randf() < 0.6 else "glass")
			add("box", Vector3(0.05, 1.2, 0.04), Vector3(x, y, -0.12), "#f0ece0", "paint", Vector3.ZERO, FINE)
			add("box", Vector3(1.6, 0.1, 0.22), Vector3(x, y - 0.72, -0.1), trim)
			if f == 0:
				add("bush", Vector3(1.7, 0.9, 0.8), Vector3(x, 0.4, -0.75), "leaf", "foliage")
		for side: float in [-1.0, 1.0]:
			add("box", Vector3(0.06, 1.3, 1.3), Vector3(side * (width * 0.5 + 0.03), y, depth * 0.5), "#f0ece0")
			add("box", Vector3(0.06, 1.1, 1.1), Vector3(side * (width * 0.5 + 0.08), y, depth * 0.5), "glass", "window" if rng.randf() < 0.4 else "glass")
	# A chimney on some roofs.
	if rng.randf() < 0.5:
		add("box", Vector3(0.6, roof_h + 1.0, 0.6), Vector3(width * 0.25, 0.4 + wall_h + roof_h * 0.5 + 0.5, depth * 0.7), "brick")


## A free-standing street lamp: pole plus arm reaching toward the road.
func lamp_post(pos: Vector3, toward: Vector3) -> void:
	add("cylinder", Vector3(0.16, 6.6, 0.16), pos + Vector3(0, 3.3, 0), "#6b6f75", "metal")
	solid(Vector3(0.2, 6.6, 0.2), pos + Vector3(0, 3.3, 0))
	street_lamp(pos, toward)


## A green place-name sign on two posts, facing -Z.
func place_sign(text: String) -> void:
	for x in [-1.3, 1.3]:
		add("cylinder", Vector3(0.1, 2.6, 0.1), Vector3(x, 1.3, 0.05), "#8a8f95", "metal")
	add("box", Vector3(3.2, 1.0, 0.08), Vector3(0, 2.3, 0), "#1f6b3a", "sign")
	add("box", Vector3(3.0, 0.82, 0.02), Vector3(0, 2.3, -0.045), "#2a7d46", "sign")
	solid(Vector3(3.2, 2.8, 0.2), Vector3(0, 1.4, 0))
	sign_text(text, Vector3(0, 2.3, -0.07), Color.WHITE, 64)


## Colours for goods on shelves and in windows: a handful of hues that go together.
func _goods_color() -> Color:
	return Color.from_hsv(float(rng.randi_range(0, 7)) / 8.0, 0.62, 0.88)


## The walk-in ground floor: a room SHOP_ROOM_DEPTH deep with the building's upper floors
## and back half solid around it.
func _shop_room(width: float, depth: float, h: float, wall: Color, goods: Array) -> void:
	_indoors(width, SHOP_ROOM_DEPTH)
	var half := width * 0.5
	var room_h := SHOP_ROOM_HEIGHT
	var room_d := SHOP_ROOM_DEPTH
	# Upper floors over the whole footprint, and the back half of the ground floor.
	solid(Vector3(width, h - room_h, depth), Vector3(0, room_h + (h - room_h) * 0.5, depth * 0.5))
	add("box", Vector3(width, room_h, depth - room_d), Vector3(0, room_h * 0.5, room_d + (depth - room_d) * 0.5), wall)
	solid(Vector3(width, room_h, depth - room_d), Vector3(0, room_h * 0.5, room_d + (depth - room_d) * 0.5))
	occluder(Vector3(width, room_h, depth - room_d), Vector3(0, room_h * 0.5, room_d + (depth - room_d) * 0.5), 0.05)
	# Side walls, floor and ceiling inside.
	for x in [-half + 0.1, half - 0.1]:
		add("box", Vector3(0.2, room_h, room_d), Vector3(x, room_h * 0.5, room_d * 0.5), wall.lightened(0.15))
		solid(Vector3(0.2, room_h, room_d), Vector3(x, room_h * 0.5, room_d * 0.5))
		occluder(Vector3(0.2, room_h, room_d), Vector3(x, room_h * 0.5, room_d * 0.5), 0.05)
	add("box", Vector3(width - 0.4, 0.04, room_d), Vector3(0, 0.02, room_d * 0.5), "#d8d2c4", "concrete")
	add("box", Vector3(width - 0.4, 0.05, room_d), Vector3(0, room_h - 0.03, room_d * 0.5), "#f2efe8")
	# Shelves along both side walls, stocked with colourful goods.
	for side in [-1.0, 1.0]:
		var sx: float = side * (half - 0.55)
		# Open shelving: a back panel against the wall, boards facing the aisle, goods on them.
		add("box", Vector3(0.08, 1.9, 3.0), Vector3(sx + side * 0.31, 0.95, 2.2), "#8a6f52", "wood", Vector3.ZERO, FINE)
		solid(Vector3(0.7, 1.9, 3.0), Vector3(sx, 0.95, 2.2))
		for level in 4:
			var board_y := 0.15 + level * 0.5
			add("box", Vector3(0.62, 0.04, 3.0), Vector3(sx, board_y, 2.2), "#9c8064", "wood", Vector3.ZERO, FINE)
			if level == 3:
				continue
			for k in 7:
				var one: Array = goods[(0 if side < 0.0 else 21) + level * 7 + k]
				var at := Vector3(sx - side * 0.05, board_y + 0.02, 0.9 + k * 0.43)
				# (By turns a big packet, two tins, three thin packets.)
				var several := (k + level) % 3 + 1
				for n in several:
					var tall: float = one[0] * (1.0 - 0.12 * n)
					var size := Vector3(0.22, tall, 0.34 / several - 0.02)
					if several == 2:
						size.x = size.z
					put(unit("jar" if several == 2 else "box"), sized(size, at + Vector3(0, tall * 0.5, (n - (several - 1) * 0.5) * 0.34 / several)), color_of(one[1]), "plastic", FINE)
	# Counter across the back with a till, and a lamp over the aisle.
	add("box", Vector3(counter_width(width), 1.0, 0.7), Vector3(0, 0.5, SHOP_COUNTER_Z + 0.35), "#5a4634", "wood", Vector3.ZERO, FINE)
	solid(Vector3(counter_width(width), 1.0, 0.7), Vector3(0, 0.5, SHOP_COUNTER_Z + 0.35))
	add("box", TILL, till_at(width), "#2b2b2b", "metal", Vector3.ZERO, FINE)
	add("box", Vector3(width * 0.6, 0.08, 0.3), Vector3(0, 2.9, 2.4), "#fff3c4", "light", Vector3.ZERO, FINE)
	# The glass either side of the door is solid too. (The door is main.gd's: it opens and
	# shuts with the shop's hours.)
	var pane := (width - SHOP_DOOR_WIDTH) * 0.5 - 0.2
	for side: float in [-1.0, 1.0]:
		solid(Vector3(pane, 2.8, 0.2), Vector3(side * (SHOP_DOOR_WIDTH * 0.5 + pane * 0.5), 1.4, -0.03))


## An empty ground floor from the street to the back wall, for a landmark whose room is
## furnished from a file (core/interior.gd): walls, a stone floor and a ceiling, the glass
## either side of the door, and nothing else. (paved: with a floor; core/room.gd lays its own.)
func _hall_room(width: float, depth: float, h: float, wall: Color, paved := true) -> void:
	_indoors(width, depth)
	var half := width * 0.5
	var room_h := SHOP_ROOM_HEIGHT
	var inside := wall.lightened(0.2)
	solid(Vector3(width, h - room_h, depth), Vector3(0, room_h + (h - room_h) * 0.5, depth * 0.5))
	for x in [-half + 0.1, half - 0.1]:
		add("box", Vector3(0.2, room_h, depth), Vector3(x, room_h * 0.5, depth * 0.5), inside)
		solid(Vector3(0.2, room_h, depth), Vector3(x, room_h * 0.5, depth * 0.5))
		occluder(Vector3(0.2, room_h, depth), Vector3(x, room_h * 0.5, depth * 0.5), 0.05)
	add("box", Vector3(width - 0.4, room_h, 0.2), Vector3(0, room_h * 0.5, depth - 0.1), inside)
	solid(Vector3(width - 0.4, room_h, 0.2), Vector3(0, room_h * 0.5, depth - 0.1))
	if paved:
		add("box", Vector3(width - 0.4, 0.04, depth - 0.2), Vector3(0, 0.02, (depth - 0.2) * 0.5), "#cfc8b8", "concrete")
	add("box", Vector3(width - 0.4, 0.05, depth - 0.2), Vector3(0, room_h - 0.03, (depth - 0.2) * 0.5), "#f2efe8")
	var pane := (width - SHOP_DOOR_WIDTH) * 0.5 - 0.2
	for side: float in [-1.0, 1.0]:
		solid(Vector3(pane, 2.8, 0.2), Vector3(side * (SHOP_DOOR_WIDTH * 0.5 + pane * 0.5), 1.4, -0.03))


static func counter_width(width: float) -> float:
	return minf(width - 1.6, 3.0)


## The till of a walk-in shop of this width, in the shophouse's own space: at one end of its
## counter, so that the rest is free for what is sold (core/gun_store.gd needs all of it).
static func till_at(width: float) -> Vector3:
	return Vector3(TILL.x * 0.5 + 0.02 - counter_width(width) * 0.5, 1.0 + TILL.y * 0.5, SHOP_COUNTER_Z + 0.4)


## The way through a walk-in shop of this width, in the shophouse's own space: from
## where the clerk stands behind the counter, round the counter's end (midway between
## it and the wall), along its front (between it and where the shelves end) to the
## aisle, and down the aisle to just outside the door.
static func shop_way(width: float) -> Array[Vector3]:
	var behind := SHOP_COUNTER_Z + 1.15
	var front := SHOP_COUNTER_Z - 0.3
	var end := (counter_width(width) * 0.5 + width * 0.5 - 0.2) * 0.5
	return [Vector3(0, 0, behind), Vector3(end, 0, behind), Vector3(end, 0, front), Vector3(0, 0, front), Vector3(0, 0, -0.4)]


## A home's ground floor (see home()): a garage behind a rolling shutter, and a room
## behind that through a doorway in the wall between them, with a bed and a wardrobe.
const HOME_GARAGE_DEPTH := 6.4
const HOME_SHUTTER_HEIGHT := 2.6


## Where things are in a home of this width, in the shophouse's own space (its facade on
## z = 0, facing -Z; the building runs to z = 12). "garage": the floor a car stands on
## (x and z); "shutter_width": the opening; "doorway": the middle of the gap into the
## room; "bed" and "wardrobe": where they stand (the wardrobe's back to the side wall);
## "lamps": the garage's and the room's ceiling lights.
static func home_layout(width: float) -> Dictionary:
	var inner := width * 0.5 - 0.2  # (inside the side walls)
	return {
		"garage": Rect2(-inner, 0.2, inner * 2.0, HOME_GARAGE_DEPTH - 0.2),
		"shutter_width": width - 0.8,
		"doorway": Vector3(inner - 0.7, 0, HOME_GARAGE_DEPTH + 0.1),
		"bed": Transform3D(Basis(), Vector3(-inner + 0.8, 0, 10.7)),
		"wardrobe": Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(inner - 0.35, 0, 10.4)),
		"lamps": [Vector3(0, 2.75, HOME_GARAGE_DEPTH * 0.5), Vector3(0, 2.75, 9.2)],
	}


## The player's home: the shophouse ruko(width, floors, shop_name) would build, the same
## from the street above the ground floor, but on the ground floor an opening for the
## rolling shutter (the shutter itself is core/home.gd's), the garage behind it and the
## room behind that (see home_layout()). number goes on the house-number plate.
## Leaves the rng where that plain ruko would have, so nothing built after it moves: the
## home is built, then the plain ruko is gone through again from the same rng state
## without building anything (dry), and that is where the rng is left. (The two draw the
## same today; this keeps it so if either changes.)
func home(width: float, floors: int, shop_name: String, number: int) -> void:
	var state := rng.state
	ruko(width, floors, shop_name, false, false, false, str(number))
	rng.state = state
	var was_dry := dry
	dry = true
	ruko(width, floors, shop_name)
	dry = was_dry


## A home's ground floor: the facade round the shutter's opening (a jamb either side, a
## lintel over it), a garage with a concrete floor, a wall with a doorway, and a room
## behind with a wooden floor and a rug. The upper floors over it all are solid, as over a
## shop; every wall is solid too, so nothing drives or walks through one.
func _home_rooms(width: float, depth: float, h: float, wall: Color) -> void:
	_indoors(width, depth)
	var half := width * 0.5
	var room_h := SHOP_ROOM_HEIGHT
	var layout := home_layout(width)
	var inner := half - 0.2
	var garage_d := HOME_GARAGE_DEPTH
	var opening: float = layout["shutter_width"]
	var doorway: Vector3 = layout["doorway"]
	var inside := wall.lightened(0.15)
	# Upper floors over the whole footprint.
	solid(Vector3(width, h - room_h, depth), Vector3(0, room_h + (h - room_h) * 0.5, depth * 0.5))
	# Side walls the whole depth (garage and room), and the back wall.
	for x in [-half + 0.1, half - 0.1]:
		add("box", Vector3(0.2, room_h, depth), Vector3(x, room_h * 0.5, depth * 0.5), inside)
		solid(Vector3(0.2, room_h, depth), Vector3(x, room_h * 0.5, depth * 0.5))
		occluder(Vector3(0.2, room_h, depth), Vector3(x, room_h * 0.5, depth * 0.5), 0.05)
	add("box", Vector3(width - 0.4, room_h, 0.2), Vector3(0, room_h * 0.5, depth - 0.1), inside)
	solid(Vector3(width - 0.4, room_h, 0.2), Vector3(0, room_h * 0.5, depth - 0.1))
	occluder(Vector3(width - 0.4, room_h, 0.2), Vector3(0, room_h * 0.5, depth - 0.1), 0.05)
	# The facade round the opening (z -0.1..0.1): a jamb either side, a lintel over it.
	var jamb := half - opening * 0.5
	for side in [-1.0, 1.0]:
		var jx: float = side * (half - jamb * 0.5)
		add("box", Vector3(jamb, HOME_SHUTTER_HEIGHT, 0.2), Vector3(jx, HOME_SHUTTER_HEIGHT * 0.5, 0), wall)
		solid(Vector3(jamb, HOME_SHUTTER_HEIGHT, 0.2), Vector3(jx, HOME_SHUTTER_HEIGHT * 0.5, 0))
	add("box", Vector3(width, room_h - HOME_SHUTTER_HEIGHT, 0.2), Vector3(0, (room_h + HOME_SHUTTER_HEIGHT) * 0.5, 0), wall)
	solid(Vector3(width, room_h - HOME_SHUTTER_HEIGHT, 0.2), Vector3(0, (room_h + HOME_SHUTTER_HEIGHT) * 0.5, 0))
	# Floors (thin, so a car's wheels do not sink into them) and the ceiling.
	var room_d := depth - 0.2 - garage_d
	add("box", Vector3(width - 0.4, 0.035, garage_d - 0.1), Vector3(0, 0.0175, 0.1 + (garage_d - 0.1) * 0.5), "#8f8d88", "concrete")
	add("box", Vector3(width - 0.4, 0.04, room_d), Vector3(0, 0.02, garage_d + room_d * 0.5), "#a0714a", "wood")
	add("box", Vector3(1.4, 0.012, 1.0), Vector3(0, 0.046, 8.6), "#8c3b3b", "cloth")
	add("box", Vector3(width - 0.4, 0.05, depth - 0.3), Vector3(0, room_h - 0.025, 0.1 + (depth - 0.3) * 0.5), "#f2efe8")
	for lamp in layout["lamps"]:
		add("box", Vector3(0.9, 0.05, 0.25), Vector3(lamp.x, room_h - 0.075, lamp.z), "#fff3c4", "light")
	# The wall between the garage and the room, with a doorway 1 m wide.
	var wz := garage_d + 0.1
	for piece in [Vector2(-inner, doorway.x - 0.5), Vector2(doorway.x + 0.5, inner)]:
		var span: float = piece.y - piece.x
		if span < 0.05:
			continue
		var center := Vector3((piece.x + piece.y) * 0.5, room_h * 0.5, wz)
		add("box", Vector3(span, room_h, 0.2), center, inside)
		solid(Vector3(span, room_h, 0.2), center)
		occluder(Vector3(span, room_h, 0.2), center, 0.05)
	add("box", Vector3(1.0, room_h - 2.1, 0.2), Vector3(doorway.x, (room_h + 2.1) * 0.5, wz), inside)
	solid(Vector3(1.0, room_h - 2.1, 0.2), Vector3(doorway.x, (room_h + 2.1) * 0.5, wz))


## Someone else's home (see other_home()): a front door off the sidewalk into a front room;
## the rest of the ground floor behind it, and the floors above, are solid.
const HOUSE_ROOM_DEPTH := 6.0
const HOUSE_DOOR_WIDTH := 1.0
const HOUSE_DOOR_HEIGHT := 2.1


## Where things are in someone else's home of this width, in the shophouse's own space
## (its facade on z = 0, facing -Z). "door": the middle of the doorway, on the facade;
## "outside": where you stand to break the door in, on the sidewalk; "room": its floor
## (x and z); "window": the front window's middle and size (x, y); "stash": where what
## is worth taking stands, on the sideboard; "lamp": the ceiling light; "alarm": the
## alarm's box, over the door.
static func house_layout(width: float) -> Dictionary:
	var half := width * 0.5
	var inner := half - 0.2
	var door_x := -half + 1.0
	var window_from := door_x + HOUSE_DOOR_WIDTH * 0.5 + 0.4
	var window_to := half - 0.45
	return {
		"door": Vector3(door_x, 0, 0),
		"outside": Vector3(door_x, 0, -0.65),
		"room": Rect2(-inner, 0.2, inner * 2.0, HOUSE_ROOM_DEPTH - 0.4),
		"window": [Vector3((window_from + window_to) * 0.5, 1.55, 0), Vector2(window_to - window_from, 1.3)],
		"stash": Vector3(inner - 0.75, 0.8, HOUSE_ROOM_DEPTH - 0.55),
		"lamp": Vector3(0, 2.75, HOUSE_ROOM_DEPTH * 0.5),
		"alarm": Vector3(door_x, 2.55, -0.16),
	}


## Someone else's home: the shophouse ruko(width, floors, shop_name) would build, the same
## from the street above the ground floor, and on the ground floor a front door and a
## window with a room behind (see house_layout()); the door itself is core/house.gd's.
## number goes on the house-number plate. Leaves the rng where that plain ruko would
## have, as home() does.
func other_home(width: float, floors: int, shop_name: String, number: int) -> void:
	var state := rng.state
	ruko(width, floors, shop_name, false, false, false, str(number), "door")
	rng.state = state
	var was_dry := dry
	dry = true
	ruko(width, floors, shop_name)
	dry = was_dry


## Someone else's ground floor: the facade round a doorway and a window, a front room with
## a wooden floor, a sofa, a sideboard and a rug, and the rest of the ground floor solid
## behind its back wall. Every wall is solid; the window's glass too.
func _house_rooms(width: float, depth: float, h: float, wall: Color) -> void:
	_indoors(width, HOUSE_ROOM_DEPTH)
	var half := width * 0.5
	var room_h := SHOP_ROOM_HEIGHT
	var room_d := HOUSE_ROOM_DEPTH
	var layout := house_layout(width)
	var inner := half - 0.2
	var inside := wall.lightened(0.12)
	var door_x: float = (layout["door"] as Vector3).x
	var door_w := HOUSE_DOOR_WIDTH
	var door_h := HOUSE_DOOR_HEIGHT
	var window: Vector3 = layout["window"][0]
	var window_size: Vector2 = layout["window"][1]
	# Upper floors over the whole footprint, and the ground floor behind the room.
	var upper := Vector3(width, h - room_h, depth)
	var upper_at := Vector3(0, room_h + (h - room_h) * 0.5, depth * 0.5)
	solid(upper, upper_at)
	var back := Vector3(width, room_h, depth - room_d)
	var back_at := Vector3(0, room_h * 0.5, room_d + (depth - room_d) * 0.5)
	add("box", back, back_at, inside)
	solid(back, back_at)
	occluder(back, back_at, 0.05)
	# Side walls along the room.
	for x in [-half + 0.1, half - 0.1]:
		var side := Vector3(0.2, room_h, room_d)
		var side_at := Vector3(x, room_h * 0.5, room_d * 0.5)
		add("box", side, side_at, inside)
		solid(side, side_at)
		occluder(side, side_at, 0.05)
	# The facade (z -0.1..0.1): wall left of the door, over it, between it and the window,
	# under and over the window, and right of it.
	var window_l := window.x - window_size.x * 0.5
	var window_r := window.x + window_size.x * 0.5
	var window_lo := window.y - window_size.y * 0.5
	var window_hi := window.y + window_size.y * 0.5
	var pieces := [
		[Vector2(-half, door_x - door_w * 0.5), Vector2(0, room_h)],
		[Vector2(door_x - door_w * 0.5, door_x + door_w * 0.5), Vector2(door_h, room_h)],
		[Vector2(door_x + door_w * 0.5, window_l), Vector2(0, room_h)],
		[Vector2(window_l, window_r), Vector2(0, window_lo)],
		[Vector2(window_l, window_r), Vector2(window_hi, room_h)],
		[Vector2(window_r, half), Vector2(0, room_h)],
	]
	for piece in pieces:
		var across: Vector2 = piece[0]
		var up: Vector2 = piece[1]
		if across.y - across.x < 0.02 or up.y - up.x < 0.02:
			continue
		var size := Vector3(across.y - across.x, up.y - up.x, 0.2)
		var at := Vector3((across.x + across.y) * 0.5, (up.x + up.y) * 0.5, 0)
		add("box", size, at, wall)
		solid(size, at)
	# The door's frame, the window's glass and its sill.
	add("box", Vector3(door_w + 0.16, 0.08, 0.24), Vector3(door_x, door_h + 0.04, 0), "#3b2f27", "wood")
	for side in [-1.0, 1.0]:
		add("box", Vector3(0.08, door_h, 0.24), Vector3(door_x + side * (door_w * 0.5 + 0.04), door_h * 0.5, 0), "#3b2f27", "wood")
	add("box", Vector3(window_size.x, window_size.y, 0.04), Vector3(window.x, window.y, 0), "glass", "window")
	solid(Vector3(window_size.x, window_size.y, 0.06), Vector3(window.x, window.y, 0))
	add("box", Vector3(window_size.x + 0.1, 0.06, 0.3), Vector3(window.x, window_lo - 0.03, -0.05), wall.darkened(0.2))
	# Floor, ceiling and the ceiling lamp.
	add("box", Vector3(width - 0.4, 0.04, room_d - 0.1), Vector3(0, 0.02, 0.1 + (room_d - 0.1) * 0.5), "#9a6a45", "wood")
	add("box", Vector3(width - 0.4, 0.05, room_d - 0.1), Vector3(0, room_h - 0.025, 0.1 + (room_d - 0.1) * 0.5), "#f2efe8")
	var lamp: Vector3 = layout["lamp"]
	add("box", Vector3(0.7, 0.05, 0.25), Vector3(lamp.x, room_h - 0.075, lamp.z), "#fff3c4", "light")
	# A rug, a sofa against the back wall, and a sideboard where the stash stands.
	add("box", Vector3(1.6, 0.012, 1.1), Vector3(-0.3, 0.046, room_d * 0.55), "#2f5d7a", "cloth")
	var sofa_x := -inner + 1.2
	add("box", Vector3(1.9, 0.42, 0.85), Vector3(sofa_x, 0.21, room_d - 0.5), "#6b4a3a", "cloth")
	add("box", Vector3(1.9, 0.5, 0.2), Vector3(sofa_x, 0.67, room_d - 0.18), "#6b4a3a", "cloth")
	solid(Vector3(1.9, 0.92, 0.9), Vector3(sofa_x, 0.46, room_d - 0.45))
	var stash: Vector3 = layout["stash"]
	add("box", Vector3(1.0, 0.78, 0.45), Vector3(stash.x, 0.39, stash.z), "#5a4030", "wood")
	solid(Vector3(1.0, 0.78, 0.45), Vector3(stash.x, 0.39, stash.z))


# --- Street furniture --------------------------------------------------------------------

const COLUMN := Color("b9c4c2")

## A pole of the power line, or in a region without one ("power_lines": false) a slim lamp
## column in its place.
func power_pole(pos: Vector3) -> void:
	solid(Vector3(0.3, 9.0, 0.3), pos + Vector3(0, 4.5, 0))
	if style.get("power_lines", true):
		add("drum", Vector3(0.26, 9.0, 0.26), pos + Vector3(0, 4.5, 0), "concrete", "concrete")
		add("box", Vector3(1.8, 0.12, 0.12), pos + Vector3(0, 8.3, 0), "#6b6f75", "metal", Vector3.ZERO, FINE)
		add("box", Vector3(1.2, 0.1, 0.1), pos + Vector3(0, 7.1, 0), "#6b6f75", "metal", Vector3.ZERO, FINE)
		return
	put(CityShapes.keep(["column"], func() -> Array:
		return CityShapes.tube(PackedVector3Array([Vector3.ZERO, Vector3(0, 0.5, 0), Vector3(0, 0.7, 0), Vector3(0, 6.25, 0)]), PackedFloat32Array([0.13, 0.115, 0.07, 0.05]), 10)),
		Transform3D(Basis(), pos), COLUMN, "plastic")
	add("box", Vector3(0.25, 6.4, 0.25), pos + Vector3(0, 3.2, 0), "white", "paint", Vector3.ZERO, SHADE)


## A street lamp arm on a pole, curving out over the road (toward = unit direction).
func street_lamp(pos: Vector3, toward: Vector3) -> void:
	if dry or not with_looks:
		return
	var arm_end := pos + toward * 1.6 + Vector3(0, 6.6, 0)
	var arm := PackedVector3Array()
	for k in 5:
		var t := k / 4.0
		arm.append(pos + toward * 1.6 * t + Vector3(0, 6.2 + 0.4 * sin(t * PI * 0.5) + 0.12 * sin(t * PI), 0))
	put(CityShapes.tube(arm, PackedFloat32Array([0.05]), 4), Transform3D.IDENTITY, Color("8d9297") if style.get("power_lines", true) else COLUMN, "plastic")
	add("ball", Vector3(0.62, 0.2, 0.36) if absf(toward.x) > 0.5 else Vector3(0.36, 0.2, 0.62), arm_end + toward * 0.15 - Vector3(0, 0.02, 0), "#4a4e54", "metal", Vector3.ZERO, FINE)
	put(unit("box"), sized(Vector3(0.42, 0.05, 0.22) if absf(toward.x) > 0.5 else Vector3(0.22, 0.05, 0.42), arm_end + toward * 0.15 - Vector3(0, 0.12, 0)), color_of("headlight"), "light", MAIN, color_of("headlight") * 1.25)
	if not lamps_known:
		Materials.add_lamp((_stack[-1] * Transform3D(Basis(), arm_end)).origin)
	if Materials.high_quality and takes(MAIN):
		var light := OmniLight3D.new()
		light.add_to_group("street_light")
		light.light_color = Color("ffc98a")
		light.light_energy = 0.0
		light.omni_range = 18.0
		light.omni_attenuation = 1.2
		light.shadow_enabled = false
		light.distance_fade_enabled = true
		light.distance_fade_begin = 120.0
		light.distance_fade_length = 40.0
		light.position = (_stack[-1] * Transform3D(Basis(), arm_end + toward * 0.15 - Vector3(0, 0.4, 0))).origin
		labels.add_child(light)


## Cables between two poles (pole positions at ground level). along = unit direction.
func pole_cables(a: Vector3, b: Vector3, across: Vector3) -> void:
	if not style.get("power_lines", true):
		return
	for d in [-0.8, 0.0, 0.8]:
		cable(a + across * d + Vector3(0, 8.35, 0), b + across * d + Vector3(0, 8.35, 0), 0.55)
	for d in [-0.5, 0.5]:
		cable(a + across * d + Vector3(0, 7.15, 0), b + across * d + Vector3(0, 7.15, 0), 0.75, 0.035)


const LEAF_DARK := Color("2c5a2a")
const LEAF_LIGHT := Color("6da545")

## A tree in a ring of earth: a palm or a shade tree, by where it stands. lean: along a
## street ("street_trees"), which way a palm bends, toward the light over the road; none in
## a park ("park_trees").
func tree(pos: Vector3, lean := Vector3.ZERO) -> void:
	for k in 24:
		rng.randf_range(0.0, 1.0)  # (what a tree once took of the city's dice: the rest of the city stands on it)
	if dry:
		return
	push(at(pos))
	solid(Vector3(0.4, 3.0, 0.4), Vector3(0, 1.5, 0))
	if with_looks:
		grow(lean)
	pop()


## What a tree looks like, where the building being made stands.
func grow(lean := Vector3.ZERO) -> void:
	var own := own_dice("tree")
	put(CityShapes.keep(["tree ring"], func() -> Array: return CityShapes.extrude(CityShapes.circle(1.25, 16), 0.0, 0.14)), Transform3D.IDENTITY, Color("6d5a45"))
	var kinds := "street_trees" if lean != Vector3.ZERO or not style.has("park_trees") else "park_trees"
	if String(pick_own(own, kinds, ["shade"])) == "palm":
		_palm(own, lean)
	else:
		_shade_tree(own)


func _palm(own: RandomNumberGenerator, lean: Vector3) -> void:
	var tall := own.randf_range(6.2, 8.6)
	var way := lean.rotated(Vector3.UP, own.randf_range(-0.7, 0.7)) * own.randf_range(0.7, 1.5)
	var trunk := PackedVector3Array()
	for k in 7:
		var t := k / 6.0
		trunk.append(way * t * t + Vector3(0, tall * t, 0))
	put(CityShapes.tube(trunk, PackedFloat32Array([0.24, 0.17, 0.155, 0.145, 0.135, 0.13, 0.15]), 6), Transform3D.IDENTITY, Color("a08d72"))
	var kind := own.randi() % 3
	var head := CityShapes.keep(["fronds", kind], func() -> Array: return CityShapes.fronds(kind, LEAF_DARK, Color("86b34e")))
	var top := Transform3D(Basis(Vector3.UP, own.randf() * TAU) * Basis.from_scale(Vector3.ONE * own.randf_range(0.85, 1.05)), trunk[-1])
	put(head, top, LEAF_LIGHT, "foliage")
	put(CityShapes.keep(["fronds' shade", kind], func() -> Array: return CityShapes.fronds(kind, LEAF_DARK, LEAF_LIGHT, 13, 6)), top, LEAF_LIGHT, "paint", SHADE)
	put([head[0], head[1]], top, LEAF_DARK.lerp(LEAF_LIGHT, 0.4), "foliage", FAR)
	put(unit("bush"), Transform3D(Basis.from_scale(Vector3(0.5, 0.4, 0.5)), trunk[-1] - Vector3(0, 0.12, 0)), Color("7d5f35"), "paint", FINE)


func _shade_tree(own: RandomNumberGenerator) -> void:
	var tall := own.randf_range(2.7, 3.3)
	put(CityShapes.keep(["trunk"], func() -> Array:
		return CityShapes.tube(PackedVector3Array([Vector3.ZERO, Vector3(0.03, 0.4, 0), Vector3(-0.04, 0.75, 0.03), Vector3(0.02, 1.25, 0)]), PackedFloat32Array([0.24, 0.16, 0.13, 0.09]), 6)),
		Transform3D(Basis.from_scale(Vector3(1, tall, 1)), Vector3.ZERO), Color("7a5c42"))
	for side: float in [-1.0, 1.0]:
		segment(Vector3(0, tall * 0.8, 0), Vector3(side * 1.0, tall + 0.9, side * 0.4), 0.13, "#7a5c42", "wood")
	var kind := own.randi() % 4
	var crown := CityShapes.keep(["crown", kind], func() -> Array: return CityShapes.crown(kind, LEAF_DARK, LEAF_LIGHT))
	var wide := own.randf_range(4.0, 5.0)
	var top := Transform3D(Basis(Vector3.UP, own.randf() * TAU) * Basis.from_scale(Vector3(wide, wide * 1.15, wide)), Vector3(0, tall + wide * 0.4, 0))
	put(crown, top, LEAF_LIGHT, "foliage")
	put(CityShapes.keep(["leaves", kind], func() -> Array: return CityShapes.crown(kind, LEAF_DARK, LEAF_LIGHT, true)), top, LEAF_LIGHT, "foliage", FINE)
	var plain := top * Transform3D(Basis.from_scale(Vector3(0.95, 0.72, 0.95)), Vector3.ZERO)
	put(unit("bush"), plain, LEAF_LIGHT, "paint", SHADE)
	put(unit("bush"), plain, LEAF_DARK.lerp(LEAF_LIGHT, 0.5), "foliage", FAR)


## Shapes put together as one, each with its own color.
static func joined(parts: Array) -> Array:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	for part: Array in parts:
		var xf: Transform3D = part[1]
		var points := xf * (part[0][0] as PackedVector3Array)
		v.append_array(points)
		n.append_array(Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO) * (part[0][1] as PackedVector3Array))
		var colors := PackedColorArray()
		colors.resize(points.size())
		colors.fill(part[2])
		c.append_array(colors)
	return [v, n, c]


static func sized(size: Vector3, pos: Vector3, rot := Vector3.ZERO) -> Transform3D:
	return Transform3D(Basis.from_euler(rot * PI / 180.0), pos) * Transform3D(Basis.from_scale(size), Vector3.ZERO)


func parked_scooter(pos: Vector3, yaw: float) -> void:
	var colors := ["#c0392b", "#ecf0f1", "#2c3e50", "#2980b9", "#7f8c8d", "#f39c12"]
	var body := String(colors[rng.randi() % colors.size()])
	var shape := CityShapes.keep(["scooter", body], func() -> Array: return _scooter(Color(body)))
	put(shape, Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)) * Basis(Vector3.FORWARD, deg_to_rad(7.0)), pos), Color.WHITE, "plastic", FINE)


## A step-through: a curved leg shield, a floor to put your feet on, a round tail under
## the seat, faired wheels, a lamp and mirrors.
static func _scooter(body: Color) -> Array:
	var black := Color("1c1c1f")
	var parts := []
	for z: float in [-0.62, 0.62]:
		parts.append([CityShapes.keep(["tyre"], func() -> Array: return CityShapes.extrude(CityShapes.circle(0.46, 18), -0.055, 0.055, true, true)), sized(Vector3.ONE, Vector3(0, 0.23, z), Vector3(0, 0, 90)), black])
		parts.append([unit("drum"), sized(Vector3(0.22, 0.13, 0.22), Vector3(0, 0.23, z), Vector3(0, 0, 90)), Color("a9adb2")])
	# Fender, down tube and shield in one curve, then the floor.
	var curve := PackedVector2Array([Vector2(-0.16, 0.3), Vector2(-0.38, 0.32), Vector2(-0.5, 0.62), Vector2(-0.52, 0.98), Vector2(-0.44, 1.0), Vector2(-0.42, 0.66), Vector2(-0.32, 0.4), Vector2(-0.16, 0.37)])
	parts.append([CityShapes.sweep(curve, PackedFloat32Array([-0.19, 0.19])), Transform3D.IDENTITY, body])
	parts.append([unit("bush"), sized(Vector3(0.2, 0.26, 0.5), Vector3(0, 0.44, -0.62)), body])
	parts.append([unit("box"), sized(Vector3(0.3, 0.07, 0.42), Vector3(0, 0.335, 0.02)), black])
	parts.append([unit("bush"), sized(Vector3(0.36, 0.44, 0.98), Vector3(0, 0.58, 0.42)), body])
	parts.append([unit("bush"), sized(Vector3(0.3, 0.16, 0.72), Vector3(0, 0.82, 0.32)), black])
	parts.append([unit("bush"), sized(Vector3(0.26, 0.2, 0.24), Vector3(0, 1.05, -0.5)), body])
	parts.append([unit("bush"), sized(Vector3(0.15, 0.13, 0.08), Vector3(0, 1.05, -0.6)), Color("f4eccb")])
	parts.append([unit("rod"), sized(Vector3(0.045, 0.62, 0.045), Vector3(0, 1.1, -0.46), Vector3(0, 0, 90)), black])
	for x: float in [-0.24, 0.24]:
		parts.append([unit("rod"), sized(Vector3(0.02, 0.2, 0.02), Vector3(x, 1.2, -0.46)), black])
		parts.append([unit("disc"), sized(Vector3(0.12, 0.09, 1.0), Vector3(x, 1.3, -0.46), Vector3(0, 180, 0)), Color("9fb2bd")])
	return joined(parts)
