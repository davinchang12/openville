extends RefCounted
## Procedural street furniture and buildings: shophouses (ruko), power lines, trees,
## parked scooters. Everything is emitted as primitives into a MeshBatcher, plus
## collision boxes and shop-sign labels.
##
## Coordinates use a transform stack (push/pop), so a building can be authored in its own
## local space: facade on the z = 0 plane facing -Z, width along X, depth along +Z.

const MeshBatcher := preload("res://core/mesh_batcher.gd")

var batcher: MeshBatcher
var collision: StaticBody3D
var labels: Node3D
var rng: RandomNumberGenerator
var style: Dictionary = {}   # region "city.buildings" settings
## While true nothing is built (no meshes, collision, occluders or labels) but the rng is
## drawn from exactly as it would be: so something can be left out, or built another way,
## without moving anything built after it (see home()).
var dry := false

var _stack: Array[Transform3D] = [Transform3D.IDENTITY]
## Solid building masses as occluder triangles, so whatever they hide isn't drawn.
var _occ_vertices := PackedVector3Array()
var _occ_indices := PackedInt32Array()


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
func _color(value: Variant) -> Color:
	if value is Color:
		return value
	var text := String(value)
	if text.begins_with("#"):
		return Color(text)
	return Content.color(text)


func add(type: String, size: Vector3, pos: Vector3, color: Variant, kind := "paint", rot := Vector3.ZERO) -> void:
	if dry:
		return
	var scale := Vector3(size.x, size.y * 0.5, size.z) if type == "capsule" else size
	var xf := _stack[-1] * Transform3D(Basis.from_euler(rot * PI / 180.0), pos) * Transform3D(Basis.from_scale(scale), Vector3.ZERO)
	batcher.add(type, xf, Materials.get_material(_color(color), kind))


func solid(size: Vector3, pos: Vector3) -> void:
	if dry:
		return
	var shape := BoxShape3D.new()
	shape.size = size
	var node := CollisionShape3D.new()
	node.shape = shape
	node.transform = _stack[-1] * Transform3D(Basis(), pos)
	collision.add_child(node)


## A box that hides what's behind it (see build_occluder()). Inset a little so the
## facade details on its faces are never hidden by it.
func occluder(size: Vector3, pos: Vector3, inset := 0.3) -> void:
	var half := size * 0.5 - Vector3.ONE * inset
	if dry or half.x <= 0.0 or half.y <= 0.0 or half.z <= 0.0:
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


func segment(a: Vector3, b: Vector3, diameter: float, color: Variant, kind := "rubber") -> void:
	var dir := b - a
	var length := dir.length()
	if dry or length < 0.001:
		return
	var basis := Basis(Quaternion(Vector3.UP, dir / length))
	var xf := _stack[-1] * Transform3D(basis, (a + b) * 0.5) * Transform3D(Basis.from_scale(Vector3(diameter, length, diameter)), Vector3.ZERO)
	batcher.add("cylinder", xf, Materials.get_material(_color(color), kind))


func cable(a: Vector3, b: Vector3, sag: float, diameter := 0.025) -> void:
	var steps := 8
	var prev := a
	for i in range(1, steps + 1):
		var t := float(i) / steps
		var p := a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
		segment(prev, p, diameter, "#151515")
		prev = p


func sign_text(text: String, pos: Vector3, color: Color, font_size: int, yaw := 180.0) -> void:
	if dry:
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
## "door" (someone else's: a front door and a room, see other_home()).
const SHOP_ROOM_DEPTH := 6.0
const SHOP_ROOM_HEIGHT := 3.0
const SHOP_COUNTER_Z := 4.3
const SHOP_DOOR_WIDTH := 1.6


func ruko(width: float, floors: int, shop_name: String, left_exposed := false, right_exposed := false, interior := false, home_plate := "", front := "shutter") -> void:
	var floor_h := 3.5
	var depth := 12.0
	var h := floors * floor_h + 0.5
	var half := width * 0.5
	var wall := _color(_pick("wall_colors", ["wall_cream"]))
	var trim := wall.darkened(0.18)
	var is_home := not home_plate.is_empty()
	if is_home and front == "door":
		_house_rooms(width, depth, h, wall)
	elif is_home:
		_home_rooms(width, depth, h, wall)
	elif interior:
		_shop_room(width, depth, h, wall)
	else:
		add("box", Vector3(width, h, depth), Vector3(0, h * 0.5, depth * 0.5), wall)
		solid(Vector3(width, h, depth), Vector3(0, h * 0.5, depth * 0.5))
		occluder(Vector3(width, h, depth), Vector3(0, h * 0.5, depth * 0.5))
	for x in [-half + 0.12, half - 0.12]:
		add("box", Vector3(0.24, h, 0.2), Vector3(x, h * 0.5, -0.08), trim)

	# Ground floor shop. Regions choose the shopfront: an open front with a half-raised
	# rolling shutter (common in Asian cities) or a glass storefront with a door.
	var open_w := width - 0.7
	# A home has no shop front: it is drawn but not built, so everything above it comes out
	# as it would on the shop this would have been (see home()).
	var was_dry := dry
	dry = dry or is_home
	if not interior:
		add("box", Vector3(open_w, 2.9, 0.06), Vector3(0, 1.45, -0.03), "#24211f", "dark")
	if interior:
		_shop_front(width, wall)
	elif String(style.get("shopfront", "shutter")) == "glass":
		var door_x := (half - 1.1) * (1.0 if rng.randf() < 0.5 else -1.0)
		add("box", Vector3(open_w, 0.25, 0.12), Vector3(0, 2.78, -0.08), "#2b2b2b", "metal")
		add("box", Vector3(open_w, 0.4, 0.14), Vector3(0, 0.2, -0.09), wall.darkened(0.3))
		add("box", Vector3(open_w - 0.1, 2.25, 0.05), Vector3(0, 1.53, -0.06), "glass", "window" if rng.randf() < 0.8 else "glass")
		add("box", Vector3(1.0, 2.3, 0.08), Vector3(door_x, 1.15, -0.1), "#3b3b3b", "metal")
		add("box", Vector3(0.8, 1.9, 0.04), Vector3(door_x, 1.2, -0.14), "glass", "glass")
		for x in [-open_w * 0.25, open_w * 0.25]:
			add("box", Vector3(0.06, 2.25, 0.1), Vector3(x, 1.53, -0.09), "#2b2b2b", "metal")
	else:
		add("box", Vector3(open_w, 0.75, 0.1), Vector3(0, 2.55, -0.08), "#9ea3a8", "metal")
		for k in 4:
			add("box", Vector3(open_w, 0.03, 0.12), Vector3(0, 2.25 + k * 0.18, -0.09), "#7d8288", "metal")
	add("box", Vector3(open_w * 0.8, 0.08, 0.9), Vector3(0, 2.15 if not interior else 2.9, 0.6), "#fff3c4", "light")  # ceiling lamp strip
	for k in (0 if interior else rng.randi_range(2, 4)):
		var gx := rng.randf_range(-half + 0.8, half - 0.8)
		var gh := rng.randf_range(0.5, 1.6)
		add("box", Vector3(0.9, gh, 0.45), Vector3(gx, gh * 0.5, 0.4), "#6b5a48", "wood")
		for j in 3:
			add("box", Vector3(0.22, 0.22, 0.2), Vector3(gx - 0.28 + j * 0.28, gh + 0.11, 0.35), _goods_color(), "plastic")
	dry = was_dry

	# Awning on two thin posts.
	var awning: String = _pick("awning_colors", ["awning_blue"])
	if awning == "stripe":
		var stripes := int(width / 0.6)
		var sw := width / stripes
		for k in stripes:
			add("box", Vector3(sw, 0.05, 1.7), Vector3(-half + sw * (k + 0.5), 3.2, -0.82), "red" if k % 2 == 0 else "white", "cloth", Vector3(-14, 0, 0))
	else:
		add("box", Vector3(width, 0.05, 1.7), Vector3(0, 3.2, -0.82), awning, "cloth", Vector3(-14, 0, 0))
	for x in [-half + 0.2, half - 0.2]:
		segment(Vector3(x, 3.05, -1.55), Vector3(x, 3.6, 0.0), 0.04, "#5c6066", "metal")

	# Shop sign.
	var sign_pair: Array = _pick("sign_colors", [["sign_red", "white"]])
	if is_home:
		# No shop, so no sign: a house number on a small plate beside the shutter instead.
		var plate_x := width * 0.5 - 0.2
		add("box", Vector3(0.34, 0.24, 0.03), Vector3(plate_x, 1.9, -0.195), "#1f3a5f", "sign")
		sign_text(home_plate, Vector3(plate_x, 1.9, -0.215), Color.WHITE, 36)
	else:
		add("box", Vector3(width - 0.6, 0.75, 0.12), Vector3(0, 3.95, -0.14), sign_pair[0], "sign")
		sign_text(shop_name, Vector3(0, 3.95, -0.21), _color(sign_pair[1]), 72 if shop_name.length() < 14 else 58)

	# Upper floors: windows with grilles, balconies with laundry, AC units.
	for f in range(1, floors):
		var y0 := f * floor_h
		add("box", Vector3(width + 0.1, 0.18, 0.35), Vector3(0, y0, -0.12), trim)
		var lit := rng.randf() < 0.6
		var count := 2 if width < 6.5 else 3
		for wi in count:
			var x := -half + width * (wi + 0.5) / count
			add("box", Vector3(1.55, 1.7, 0.05), Vector3(x, y0 + 1.75, -0.02), "#f0efe9")
			add("box", Vector3(1.35, 1.5, 0.05), Vector3(x, y0 + 1.75, -0.045), "glass", "window" if lit else "glass")
			for g in 4:
				add("box", Vector3(0.025, 1.5, 0.025), Vector3(x - 0.5 + g * 0.33, y0 + 1.75, -0.09), "#2b2b2b", "metal")
		if rng.randf() < 0.45:
			add("box", Vector3(width, 0.12, 0.95), Vector3(0, y0 + 0.06, -0.48), trim)
			add("box", Vector3(width, 0.05, 0.05), Vector3(0, y0 + 1.05, -0.93), "#2b2b2b", "metal")
			var bars := int(width / 0.4)
			for k in bars + 1:
				add("box", Vector3(0.03, 0.95, 0.03), Vector3(-half + 0.1 + k * (width - 0.2) / bars, y0 + 0.57, -0.93), "#2b2b2b", "metal")
			if style.get("balcony_laundry", true):
				for k in rng.randi_range(2, 5):
					add("box", Vector3(rng.randf_range(0.3, 0.55), rng.randf_range(0.45, 0.8), 0.02), Vector3(-half + 0.6 + k * 0.85, y0 + 0.7, -0.96), _goods_color(), "cloth")
			else:
				for k in 2:
					add("box", Vector3(0.45, 0.35, 0.4), Vector3(-half + 0.8 + k * (width - 1.6), y0 + 0.3, -0.7), "#7a5a3a", "plastic")
					add("sphere", Vector3(0.55, 0.45, 0.55), Vector3(-half + 0.8 + k * (width - 1.6), y0 + 0.65, -0.7), "leaf", "foliage")
		if rng.randf() < 0.6:
			var ax := (half - 0.6) * (1.0 if rng.randf() < 0.5 else -1.0)
			add("box", Vector3(0.75, 0.55, 0.32), Vector3(ax, y0 + 0.75, -0.2), "#e4e4e0", "metal")
			add("cylinder", Vector3(0.4, 0.04, 0.4), Vector3(ax, y0 + 0.75, -0.37), "#3a3a3a", "metal", Vector3(90, 0, 0))

	# Corner units: dress the street-facing side wall.
	for side in [-1, 1]:
		if (side == -1 and not left_exposed) or (side == 1 and not right_exposed):
			continue
		var sx: float = side * half
		var span := depth * 0.55
		var zc := depth * 0.42
		add("box", Vector3(0.06, 2.9, span), Vector3(sx + side * 0.03, 1.45, zc), "#24211f", "dark")
		if String(style.get("shopfront", "shutter")) == "glass":
			add("box", Vector3(0.05, 2.25, span - 0.1), Vector3(sx + side * 0.06, 1.53, zc), "glass", "window" if rng.randf() < 0.8 else "glass")
			add("box", Vector3(0.12, 0.25, span), Vector3(sx + side * 0.08, 2.78, zc), "#2b2b2b", "metal")
			add("box", Vector3(0.14, 0.4, span), Vector3(sx + side * 0.09, 0.2, zc), wall.darkened(0.3))
		else:
			add("box", Vector3(0.1, 0.75, span), Vector3(sx + side * 0.08, 2.55, zc), "#9ea3a8", "metal")
		add("box", Vector3(1.6, 0.05, span + 0.4), Vector3(sx + side * 0.8, 3.2, zc), awning if awning != "stripe" else "red", "cloth", Vector3(0, 0, -14 * side))
		add("box", Vector3(0.12, 0.75, span), Vector3(sx + side * 0.14, 3.95, zc), sign_pair[0], "sign")
		sign_text(shop_name, Vector3(sx + side * 0.21, 3.95, zc), _color(sign_pair[1]), 72 if shop_name.length() < 14 else 58, 90.0 * side)
		for f in range(1, floors):
			for zw in [2.5, 6.0, 9.5]:
				add("box", Vector3(0.05, 1.7, 1.55), Vector3(sx + side * 0.02, f * floor_h + 1.75, zw), "#f0efe9")
				add("box", Vector3(0.05, 1.5, 1.35), Vector3(sx + side * 0.045, f * floor_h + 1.75, zw), "glass", "window" if rng.randf() < 0.5 else "glass")

	# Roof: parapet, water tank, sometimes a TV antenna.
	add("box", Vector3(width + 0.2, 0.3, 0.3), Vector3(0, h, -0.1), trim)
	if rng.randf() < float(style.get("water_tank_chance", 0.75)):
		add("box", Vector3(1.1, 0.5, 1.1), Vector3(half * 0.4, h + 0.25, 4.0), "#6b6f75", "metal")
		add("cylinder", Vector3(1.05, 1.3, 1.05), Vector3(half * 0.4, h + 1.15, 4.0), "tank_orange" if rng.randf() < 0.5 else "tank_blue", "plastic")
	if rng.randf() < 0.5:
		segment(Vector3(-half * 0.5, h, 3.0), Vector3(-half * 0.5, h + 3.0, 3.0), 0.04, "#8a8f96", "metal")
		for k in 3:
			segment(Vector3(-half * 0.5 - 0.6, h + 2.2 + k * 0.3, 3.0), Vector3(-half * 0.5 + 0.6, h + 2.2 + k * 0.3, 3.0), 0.025, "#8a8f96", "metal")


## A plain taller building with window bands, used for block interiors and skyline variety.
func tower(size: Vector3) -> void:
	var wall := _color(_pick("wall_colors", ["wall_cream"]))
	add("box", size, Vector3(0, size.y * 0.5, 0), wall)
	solid(size, Vector3(0, size.y * 0.5, 0))
	occluder(size, Vector3(0, size.y * 0.5, 0))
	add("box", Vector3(size.x + 0.3, 0.3, size.z + 0.3), Vector3(0, size.y + 0.15, 0), wall.darkened(0.2))
	var floors := int(size.y / 3.2)
	for f in range(1, floors):
		var y := f * 3.2 + 0.4
		var kind := "window" if rng.randf() < 0.55 else "glass"
		add("box", Vector3(size.x * 0.86, 1.2, size.z + 0.06), Vector3(0, y, 0), "glass", kind)
		add("box", Vector3(size.x + 0.06, 1.2, size.z * 0.86), Vector3(0, y, 0), "glass", kind)


## A detached house with a pitched roof, facade on z = 0 facing -Z, centered on x = 0.
## Region style keys: house_wall_colors, roof_colors.
func house(width: float, depth: float, floors: int) -> void:
	var floor_h := 3.0
	var wall_h := floors * floor_h
	var wall := _color(_pick("house_wall_colors", ["wall_white", "wall_cream", "wall_sand"]))
	var roof := _color(_pick("roof_colors", ["#8a3b2e", "#4a4f57", "#6b4a3a"]))
	var trim := wall.darkened(0.25)
	add("box", Vector3(width + 0.3, 0.4, depth + 0.3), Vector3(0, 0.2, depth * 0.5), "concrete", "concrete")
	add("box", Vector3(width, wall_h, depth), Vector3(0, 0.4 + wall_h * 0.5, depth * 0.5), wall)
	occluder(Vector3(width, wall_h, depth), Vector3(0, 0.4 + wall_h * 0.5, depth * 0.5))
	solid(Vector3(width, wall_h + 0.4, depth), Vector3(0, (wall_h + 0.4) * 0.5, depth * 0.5))
	# Pitched roof, gable toward the street, with a little overhang.
	var roof_h := minf(width, depth) * 0.32
	add("prism", Vector3(width + 0.7, roof_h, depth + 0.8), Vector3(0, 0.4 + wall_h + roof_h * 0.5, depth * 0.5), roof, "paint")
	add("box", Vector3(width + 0.1, 0.18, depth + 0.1), Vector3(0, 0.4 + wall_h, depth * 0.5), trim)
	# Front door with a small porch roof, windows on every floor.
	var door_x := width * 0.22 * (1.0 if rng.randf() < 0.5 else -1.0)
	add("box", Vector3(1.0, 2.1, 0.08), Vector3(door_x, 1.45, -0.04), "#5a3b26", "wood")
	add("box", Vector3(1.8, 0.12, 1.2), Vector3(door_x, 2.75, -0.55), trim)
	for f in floors:
		var y := 0.4 + f * floor_h + 1.6
		for x in [-width * 0.28, width * 0.28]:
			if f == 0 and absf(x - door_x) < 1.0:
				continue
			add("box", Vector3(1.2, 1.2, 0.06), Vector3(x, y, -0.03), "glass", "window" if rng.randf() < 0.6 else "glass")
			add("box", Vector3(1.4, 0.1, 0.16), Vector3(x, y - 0.66, -0.06), trim)
		for side in [-1.0, 1.0]:
			add("box", Vector3(0.06, 1.1, 1.1), Vector3(side * (width * 0.5 + 0.03), y, depth * 0.5), "glass", "window" if rng.randf() < 0.4 else "glass")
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


## Colours for goods on shelves and in windows. A handful of hues, not random ones: every
## distinct colour is its own material, and so its own draw call.
func _goods_color() -> Color:
	return Color.from_hsv(float(rng.randi_range(0, 7)) / 8.0, 0.62, 0.88)


## The walk-in ground floor: a room SHOP_ROOM_DEPTH deep with the building's upper floors
## and back half solid around it.
func _shop_room(width: float, depth: float, h: float, wall: Color) -> void:
	var half := width * 0.5
	var room_h := SHOP_ROOM_HEIGHT
	var room_d := SHOP_ROOM_DEPTH
	# Upper floors over the whole footprint, and the back half of the ground floor.
	add("box", Vector3(width, h - room_h, depth), Vector3(0, room_h + (h - room_h) * 0.5, depth * 0.5), wall)
	solid(Vector3(width, h - room_h, depth), Vector3(0, room_h + (h - room_h) * 0.5, depth * 0.5))
	occluder(Vector3(width, h - room_h, depth), Vector3(0, room_h + (h - room_h) * 0.5, depth * 0.5), 0.05)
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
		add("box", Vector3(0.08, 1.9, 3.0), Vector3(sx + side * 0.31, 0.95, 2.2), "#8a6f52", "wood")
		solid(Vector3(0.7, 1.9, 3.0), Vector3(sx, 0.95, 2.2))
		for level in 4:
			var board_y := 0.15 + level * 0.5
			add("box", Vector3(0.62, 0.04, 3.0), Vector3(sx, board_y, 2.2), "#9c8064", "wood")
			if level == 3:
				continue
			for k in 7:
				var gh := rng.randf_range(0.18, 0.32)
				add("box", Vector3(0.22, gh, 0.3), Vector3(sx - side * 0.05, board_y + 0.02 + gh * 0.5, 0.9 + k * 0.43), _goods_color(), "plastic")
	# Counter across the back with a till.
	add("box", Vector3(_counter_width(width), 1.0, 0.7), Vector3(0, 0.5, SHOP_COUNTER_Z + 0.35), "#5a4634", "wood")
	solid(Vector3(_counter_width(width), 1.0, 0.7), Vector3(0, 0.5, SHOP_COUNTER_Z + 0.35))
	add("box", Vector3(0.4, 0.25, 0.3), Vector3(0.6, 1.12, SHOP_COUNTER_Z + 0.35), "#2b2b2b", "metal")


static func _counter_width(width: float) -> float:
	return minf(width - 1.6, 3.0)


## The way through a walk-in shop of this width, in the shophouse's own space: from
## where the clerk stands behind the counter, round the counter's end (midway between
## it and the wall), along its front (between it and where the shelves end) to the
## aisle, and down the aisle to just outside the door.
static func shop_way(width: float) -> Array[Vector3]:
	var behind := SHOP_COUNTER_Z + 1.15
	var front := SHOP_COUNTER_Z - 0.3
	var end := (_counter_width(width) * 0.5 + width * 0.5 - 0.2) * 0.5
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
	var half := width * 0.5
	var room_h := SHOP_ROOM_HEIGHT
	var layout := home_layout(width)
	var inner := half - 0.2
	var garage_d := HOME_GARAGE_DEPTH
	var opening: float = layout["shutter_width"]
	var doorway: Vector3 = layout["doorway"]
	var inside := wall.lightened(0.15)
	# Upper floors over the whole footprint.
	add("box", Vector3(width, h - room_h, depth), Vector3(0, room_h + (h - room_h) * 0.5, depth * 0.5), wall)
	solid(Vector3(width, h - room_h, depth), Vector3(0, room_h + (h - room_h) * 0.5, depth * 0.5))
	occluder(Vector3(width, h - room_h, depth), Vector3(0, room_h + (h - room_h) * 0.5, depth * 0.5), 0.05)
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
	add("box", Vector3(width - 0.4, 0.02, garage_d - 0.1), Vector3(0, 0.01, 0.1 + (garage_d - 0.1) * 0.5), "#8f8d88", "concrete")
	add("box", Vector3(width - 0.4, 0.02, room_d), Vector3(0, 0.01, garage_d + room_d * 0.5), "#a0714a", "wood")
	add("box", Vector3(1.4, 0.012, 1.0), Vector3(0, 0.026, 8.6), "#8c3b3b", "cloth")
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
	add("box", upper, upper_at, wall)
	solid(upper, upper_at)
	occluder(upper, upper_at, 0.05)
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
	add("box", Vector3(width - 0.4, 0.02, room_d - 0.1), Vector3(0, 0.01, 0.1 + (room_d - 0.1) * 0.5), "#9a6a45", "wood")
	add("box", Vector3(width - 0.4, 0.05, room_d - 0.1), Vector3(0, room_h - 0.025, 0.1 + (room_d - 0.1) * 0.5), "#f2efe8")
	var lamp: Vector3 = layout["lamp"]
	add("box", Vector3(0.7, 0.05, 0.25), Vector3(lamp.x, room_h - 0.075, lamp.z), "#fff3c4", "light")
	# A rug, a sofa against the back wall, and a sideboard where the stash stands.
	add("box", Vector3(1.6, 0.012, 1.1), Vector3(-0.3, 0.026, room_d * 0.55), "#2f5d7a", "cloth")
	var sofa_x := -inner + 1.2
	add("box", Vector3(1.9, 0.42, 0.85), Vector3(sofa_x, 0.21, room_d - 0.5), "#6b4a3a", "cloth")
	add("box", Vector3(1.9, 0.5, 0.2), Vector3(sofa_x, 0.67, room_d - 0.18), "#6b4a3a", "cloth")
	solid(Vector3(1.9, 0.92, 0.9), Vector3(sofa_x, 0.46, room_d - 0.45))
	var stash: Vector3 = layout["stash"]
	add("box", Vector3(1.0, 0.78, 0.45), Vector3(stash.x, 0.39, stash.z), "#5a4030", "wood")
	solid(Vector3(1.0, 0.78, 0.45), Vector3(stash.x, 0.39, stash.z))


## Glass front with a door gap in the middle; the door itself is a separate node that
## opens and shuts with the shop's hours (see main.gd).
func _shop_front(width: float, wall: Color) -> void:
	var half := width * 0.5
	var pane := (width - SHOP_DOOR_WIDTH) * 0.5 - 0.2
	for side in [-1.0, 1.0]:
		var cx: float = side * (SHOP_DOOR_WIDTH * 0.5 + pane * 0.5)
		add("box", Vector3(pane, 2.4, 0.06), Vector3(cx, 1.4, -0.03), "glass", "window")
		add("box", Vector3(pane, 0.2, 0.12), Vector3(cx, 0.1, -0.06), wall.darkened(0.3))
		solid(Vector3(pane, 2.8, 0.2), Vector3(cx, 1.4, -0.03))
	add("box", Vector3(width - 0.4, 0.4, 0.14), Vector3(0, 2.8, -0.05), "#2b2b2b", "metal")


# --- Street furniture --------------------------------------------------------------------

func power_pole(pos: Vector3) -> void:
	add("cylinder", Vector3(0.26, 9.0, 0.26), pos + Vector3(0, 4.5, 0), "concrete", "concrete")
	add("box", Vector3(1.8, 0.12, 0.12), pos + Vector3(0, 8.3, 0), "#6b6f75", "metal")
	add("box", Vector3(1.2, 0.1, 0.1), pos + Vector3(0, 7.1, 0), "#6b6f75", "metal")
	solid(Vector3(0.3, 9.0, 0.3), pos + Vector3(0, 4.5, 0))


## A street lamp arm on a pole, reaching toward the road (toward = unit direction).
func street_lamp(pos: Vector3, toward: Vector3) -> void:
	var arm_end := pos + toward * 1.6 + Vector3(0, 6.6, 0)
	segment(pos + Vector3(0, 6.2, 0), arm_end, 0.07, "#6b6f75", "metal")
	add("box", Vector3(0.5, 0.12, 0.28), arm_end + toward * 0.15 - Vector3(0, 0.05, 0), "#4a4e54", "metal")
	add("box", Vector3(0.42, 0.04, 0.22), arm_end + toward * 0.15 - Vector3(0, 0.12, 0), "headlight", "light")
	if not dry:
		Materials.add_lamp((_stack[-1] * Transform3D(Basis(), arm_end)).origin)
	if Materials.high_quality and not dry:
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
	for d in [-0.8, 0.0, 0.8]:
		cable(a + across * d + Vector3(0, 8.35, 0), b + across * d + Vector3(0, 8.35, 0), 0.55)
	for d in [-0.5, 0.5]:
		cable(a + across * d + Vector3(0, 7.15, 0), b + across * d + Vector3(0, 7.15, 0), 0.75, 0.035)


func tree(pos: Vector3) -> void:
	add("box", Vector3(1.2, 0.3, 1.2), pos + Vector3(0, 0.15, 0), "#8d8a83", "concrete")
	add("cylinder", Vector3(0.32, 3.6, 0.32), pos + Vector3(0, 1.8, 0), "trunk", "wood")
	segment(pos + Vector3(0, 2.8, 0), pos + Vector3(0.9, 3.9, 0.3), 0.16, "trunk", "wood")
	segment(pos + Vector3(0, 2.6, 0), pos + Vector3(-0.8, 3.6, -0.5), 0.14, "trunk", "wood")
	var greens := ["#3f7a35", "#4a8a3c", "#356b2e", "#5a9a45"]
	for k in 6:
		var offset := Vector3(rng.randf_range(-1.3, 1.3), rng.randf_range(3.6, 5.2), rng.randf_range(-1.3, 1.3))
		var s := rng.randf_range(1.8, 2.8)
		add("sphere", Vector3(s, s * 0.85, s), pos + offset, String(greens[k % greens.size()]), "foliage")
	solid(Vector3(0.4, 3.0, 0.4), pos + Vector3(0, 1.5, 0))


func parked_scooter(pos: Vector3, yaw: float) -> void:
	var colors := ["#c0392b", "#ecf0f1", "#2c3e50", "#2980b9", "#7f8c8d", "#f39c12"]
	var body := String(colors[rng.randi() % colors.size()])
	push(Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)) * Basis(Vector3.FORWARD, deg_to_rad(7.0)), pos))
	for z in [-0.62, 0.62]:
		add("cylinder", Vector3(0.46, 0.11, 0.46), Vector3(0, 0.23, z), "rubber", "rubber", Vector3(0, 0, 90))
		add("cylinder", Vector3(0.26, 0.12, 0.26), Vector3(0, 0.23, z), "chrome", "metal", Vector3(0, 0, 90))
	add("box", Vector3(0.3, 0.06, 0.45), Vector3(0, 0.34, -0.12), "#2a2a2c", "plastic")
	add("box", Vector3(0.36, 0.62, 0.14), Vector3(0, 0.62, -0.42), body, "plastic", Vector3(-14, 0, 0))
	add("sphere", Vector3(0.38, 0.42, 0.9), Vector3(0, 0.62, 0.35), body, "plastic")
	add("sphere", Vector3(0.32, 0.14, 0.62), Vector3(0, 0.84, 0.22), "#1e1e20", "plastic")
	add("box", Vector3(0.28, 0.24, 0.2), Vector3(0, 1.02, -0.52), body, "plastic")
	add("box", Vector3(0.64, 0.05, 0.05), Vector3(0, 1.12, -0.48), "#1e1e20", "metal")
	pop()
