extends Node3D
## What there is to go down for. A buoy off the end of the pier marks the spot where a small
## fishing boat went down; coral has grown on and around it, fish go round it, and crates lie
## about that were never fetched. Swim up to one and what is in it is yours, once.

## The spot: the first beyond the pier this far out and with this much water over it (m).
const FROM_PIER := 28.0
const AT_MOST := 420.0
const DEPTH := 8.0
const DRAWN := 85.0  # m: what is under water is lost in it long before that
const CRATE_REACH := 1.7

const CORALS := 84
const REEF := 24.0
const CORAL_COLORS := [Color("e2725b"), Color("e8a13a"), Color("c94f7c"), Color("8d6bb8"), Color("d8c36a"), Color("5fae8e")]
const FISH := 30
## From the wreck (m, east and south of it), and what is in it.
const CRATES := [
	[Vector2(3.5, -0.4), 900], [Vector2(-3.4, 3.0), 260], [Vector2(9.0, -7.0), 180], [Vector2(-12.0, -5.0), 220],
	[Vector2(17.0, 11.0), 340], [Vector2(-9.0, 18.0), 300]]

const WRECK := {"parts": [
	{"type": "loft", "color": "wood", "material": "wood", "corner": 0.34, "points": 14, "sections": [
		[-5.6, 0.04, 0.10, 1.3, 2.3], [-4.8, 0.14, 0.75, 0.75, 1.95], [-3.2, 0.4, 1.35, 0.3, 1.65], [-1.0, 0.7, 1.6, 0.1, 1.45], [1.6, 0.8, 1.6, 0.08, 1.4], [3.6, 0.72, 1.45, 0.2, 1.45], [4.6, 0.6, 1.3, 0.4, 1.5]],
		"marks": [{"from": "side", "shape": [[-5.6, 0.85], [4.7, 0.62], [4.7, 0.8], [-5.6, 1.05]], "color": "teal_dark", "material": "wood"},
			{"from": "side", "shape": [[-2.4, 0.5], [-1.2, 0.42], [-0.7, 0.8], [-1.0, 1.15], [-1.9, 1.2], [-2.5, 0.9]], "color": "dark", "material": "dark"}]},
	{"type": "loft", "color": "wood", "material": "wood", "corner": 0.6, "points": 8, "offset": [1.42, 0, 0], "mirror": true, "sections": [
		[-3.4, 0.05, 0.05, 1.5, 2.0], [-1.0, 0.06, 0.06, 1.35, 1.82], [1.0, 0.06, 0.06, 1.3, 1.78]]},
	{"type": "rounded", "size": [2.0, 0.1, 2.2], "radius": 0.04, "offset": [0.12, 3.18, 2.3], "rot": [0, 0, 7], "color": "teal_dark", "material": "wood"},
	{"type": "rounded", "size": [1.7, 0.85, 0.08], "radius": 0.03, "offset": [0, 1.8, 1.4], "color": "wall_sand", "material": "wood"},
	{"type": "rounded", "size": [1.7, 0.85, 0.08], "radius": 0.03, "offset": [0, 1.8, 3.3], "color": "wall_sand", "material": "wood"},
	{"type": "rounded", "size": [0.08, 0.85, 1.9], "radius": 0.03, "offset": [0.85, 1.8, 2.35], "mirror": true, "color": "wall_sand", "material": "wood"},
	{"type": "cylinder", "size": [0.1, 1.0, 0.1], "offset": [0.82, 2.68, 1.42], "mirror": true, "color": "wood", "material": "wood"},
	{"type": "cylinder", "size": [0.1, 1.0, 0.1], "offset": [0.82, 2.68, 3.28], "mirror": true, "color": "wood", "material": "wood"},
	{"type": "cylinder", "size": [0.16, 5.2, 0.16], "offset": [1.0, 2.7, -1.6], "rot": [38, 0, -46], "color": "trunk", "material": "wood"},
	{"type": "cylinder", "size": [0.5, 0.35, 0.5], "offset": [0.0, 1.75, -2.4], "rot": [0, 0, 90], "color": "rubber", "material": "metal"},
	{"type": "rounded", "size": [0.12, 0.9, 0.14], "radius": 0.03, "offset": [2.9, 0.35, -3.2], "rot": [20, 30, 62], "color": "wood", "material": "wood"},
	{"type": "rounded", "size": [0.14, 0.06, 1.9], "radius": 0.02, "offset": [-3.0, 0.2, 0.4], "rot": [4, 34, 0], "color": "wood", "material": "wood"},
]}
const CRATE := {"parts": [
	{"type": "rounded", "size": [0.72, 0.52, 0.52], "radius": 0.02, "offset": [0, 0.26, 0], "color": "wood", "material": "wood"},
	{"type": "rounded", "size": [0.76, 0.07, 0.56], "radius": 0.02, "offset": [0, 0.08, 0], "color": "trunk", "material": "wood"},
	{"type": "rounded", "size": [0.76, 0.07, 0.56], "radius": 0.02, "offset": [0, 0.45, 0], "color": "trunk", "material": "wood"},
	{"type": "box", "size": [0.16, 0.1, 0.01], "offset": [0, 0.26, -0.265], "color": "headlight", "material": "light"},
]}
const BUOY := {"parts": [
	{"type": "loft", "color": "orange", "material": "plastic", "corner": 1.0, "points": 14, "rot": [90, 0, 0], "sections": [
		[-0.32, 0.4, 0.4, -0.4, 0.4], [-0.1, 0.5, 0.5, -0.5, 0.5], [0.16, 0.48, 0.48, -0.48, 0.48], [0.34, 0.2, 0.2, -0.2, 0.2]]},
	{"type": "cylinder", "size": [0.07, 1.3, 0.07], "offset": [0, 0.9, 0], "color": "silver", "material": "metal"},
	{"type": "sphere", "size": [0.2, 0.2, 0.2], "offset": [0, 1.6, 0], "color": "headlight", "material": "light"},
]}

var taken := {}  # which of CRATES are empty
var spot := Vector3.INF  # the wreck, on the sea floor
var _player: CharacterBody3D
var _crates: Array[Node3D] = []
var _buoy: Node3D
var _surface := 0.0
var _time := 0.0


func setup(world: Node) -> void:
	_player = world.player
	set_physics_process(false)
	if world.pier == null:
		return
	var end: Vector3 = world.pier.get_meta("end")
	var out: Vector3 = end - world.pier.get_meta("start")
	out.y = 0.0
	out = out.normalized()
	var gen: RefCounted = world.world_gen
	var best := 0.0
	var far := FROM_PIER
	while far < AT_MOST:
		var at := end + out * far
		var depth: float = gen.sea_level - gen.height(at.x, at.z)
		if depth > best:
			best = depth
			spot = Vector3(at.x, gen.sea_level - depth, at.z)
		if depth >= DEPTH:
			break
		far += 4.0
	if best < 4.0:
		spot = Vector3.INF
		return
	_lay_wreck()
	_grow_coral(gen)
	_let_fish_in()
	for i in CRATES.size():
		var off: Vector2 = CRATES[i][0]
		var crate: Node3D = Content.build_model(CRATE)
		crate.position = Vector3(spot.x + off.x, gen.height(spot.x + off.x, spot.z + off.y) - 0.08, spot.z + off.y)
		crate.rotation = Vector3(0.14 * sin(i * 3.0), i * 1.3, 0.16 * cos(i * 2.0))
		add_child(crate)
		_crates.append(crate)
	_surface = gen.sea_level
	_buoy = Content.build_model(BUOY)
	_buoy.position = Vector3(spot.x + 3.0, gen.sea_level, spot.z)
	add_child(_buoy)
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	_time += delta
	_buoy.position.y = _surface + 0.08 * sin(_time * 1.3)
	_buoy.rotation = Vector3(0.12 * sin(_time * 0.9), 0.0, 0.1 * sin(_time * 1.17))
	if not _player.diving:
		return
	var middle := _player.global_position + Vector3.UP * 0.95
	for i in _crates.size():
		if not taken.has(i) and _crates[i].global_position.distance_to(middle) < CRATE_REACH:
			_open(i)


func _open(i: int) -> void:
	taken[i] = true
	_crates[i].visible = false
	GameState.earn(CRATES[i][1])
	Audio.play_ui("sounds/cash.wav", -6.0)
	_player.did.emit(&"breath", 6.0)
	_player.done_well.emit(0.1)


func save() -> Dictionary:
	return {"taken": taken.keys()} if not taken.is_empty() else {}


func restore(data: Dictionary) -> void:
	taken.clear()
	for i: Variant in data.get("taken", []):
		taken[int(i)] = true
	for i in _crates.size():
		_crates[i].visible = not taken.has(i)


# --- What lies there --------------------------------------------------------------------------

func _lay_wreck() -> void:
	var wreck: Node3D = Content.build_model(WRECK)
	wreck.position = spot + Vector3.DOWN * 0.45
	wreck.rotation = Vector3(deg_to_rad(5.0), 0.7, deg_to_rad(21.0))
	add_child(wreck)
	var solid := StaticBody3D.new()
	for box: Array in [[Vector3(0, 0.8, -0.4), Vector3(2.9, 1.3, 9.0)], [Vector3(0, 2.3, 2.35), Vector3(1.8, 1.9, 2.0)]]:
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		(shape.shape as BoxShape3D).size = box[1]
		shape.position = box[0]
		solid.add_child(shape)
	wreck.add_child(solid)
	for part in wreck.find_children("*", "GeometryInstance3D", true, false):
		(part as GeometryInstance3D).visibility_range_end = DRAWN


## Three kinds, each one mesh, sown thick round the wreck and thinner further out.
func _grow_coral(gen: RefCounted) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 77
	var kinds: Array[ArrayMesh] = [_branching(), _boulder(), _fan()]
	for kind in kinds.size():
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.use_colors = true
		many.mesh = kinds[kind]
		many.instance_count = CORALS / kinds.size()
		for i in many.instance_count:
			var far := 1.8 + REEF * dice.randf() * dice.randf()
			var angle := dice.randf() * TAU
			var at := Vector3(spot.x + cos(angle) * far, 0.0, spot.z + sin(angle) * far)
			at.y = gen.height(at.x, at.z) - 0.06
			var size := dice.randf_range(0.6, 1.5)
			var turned := Basis(Vector3.UP, dice.randf() * TAU).scaled(Vector3(size, size * dice.randf_range(0.8, 1.2), size))
			many.set_instance_transform(i, Transform3D(turned, at - spot))
			many.set_instance_color(i, (CORAL_COLORS[dice.randi() % CORAL_COLORS.size()] as Color).darkened(dice.randf() * 0.25))
		var paint := StandardMaterial3D.new()
		paint.vertex_color_use_as_albedo = true
		paint.vertex_color_is_srgb = true
		paint.roughness = 0.9
		paint.cull_mode = BaseMaterial3D.CULL_DISABLED if kind == 2 else BaseMaterial3D.CULL_BACK
		var reef := MultiMeshInstance3D.new()
		reef.multimesh = many
		reef.material_override = paint
		reef.position = spot
		reef.visibility_range_end = DRAWN
		reef.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(reef)


## A bush of round-tipped branches, forked twice.
func _branching() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	for i in 5:
		var out := Vector3(cos(TAU * i / 5.0), 1.5, sin(TAU * i / 5.0)).normalized()
		_branch(tool, dice, Vector3.ZERO, out, 0.34, 0.055, 2)
	return tool.commit()


func _branch(tool: SurfaceTool, dice: RandomNumberGenerator, from: Vector3, way: Vector3, length: float, thick: float, forks: int) -> void:
	var to := from + way * length
	_tube(tool, from, to, thick, thick * 0.78)
	if forks == 0:
		_tube(tool, to, to + way * thick * 0.8, thick * 0.78, 0.0)
		return
	for side: float in [-1.0, 1.0]:
		var aside := way.cross(Vector3(dice.randf_range(-1, 1), 0.3, dice.randf_range(-1, 1))).normalized() * side
		_branch(tool, dice, to, (way + aside * 0.62 + Vector3.UP * 0.18).normalized(), length * dice.randf_range(0.6, 0.8), thick * 0.78, forks - 1)


static func _tube(tool: SurfaceTool, from: Vector3, to: Vector3, wide: float, narrow: float) -> void:
	var turned := Basis.looking_at(to - from, Vector3.RIGHT if absf((to - from).normalized().y) > 0.9 else Vector3.UP)
	for i in 5:
		var a := turned * Vector3(cos(TAU * i / 5.0), sin(TAU * i / 5.0), 0.0)
		var b := turned * Vector3(cos(TAU * (i + 1) / 5.0), sin(TAU * (i + 1) / 5.0), 0.0)
		for corner: Array in [[from + a * wide, a], [to + a * narrow, a], [to + b * narrow, b], [from + a * wide, a], [to + b * narrow, b], [from + b * wide, b]]:
			tool.set_normal(corner[1])
			tool.set_color(Color.WHITE)
			tool.add_vertex(corner[0])


## Three lumps grown together.
func _boulder() -> ArrayMesh:
	var tool := SurfaceTool.new()
	for lump: Array in [[Vector3(0, 0.12, 0), Vector3(0.75, 0.55, 0.7)], [Vector3(0.36, 0.05, 0.2), Vector3(0.5, 0.36, 0.5)], [Vector3(-0.22, 0.05, 0.34), Vector3(0.42, 0.3, 0.42)]]:
		var ball := SphereMesh.new()
		ball.radius = 0.5
		ball.height = 1.0
		ball.radial_segments = 14
		ball.rings = 7
		tool.append_from(ball, 0, Transform3D(Basis.from_scale(lump[1]), lump[0]))
	return tool.commit()


## A fan of lace, standing across the current.
func _fan() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim: Array[Vector3] = []
	for i in 15:
		var angle := lerpf(deg_to_rad(18.0), deg_to_rad(162.0), i / 14.0)
		var reach := 0.62 + 0.07 * sin(i * 2.6) + (0.05 if i % 2 == 0 else 0.0)
		rim.append(Vector3(cos(angle) * reach, 0.1 + sin(angle) * reach, 0.07 * sin(angle * 3.0)))
	for i in 14:
		for point: Vector3 in [Vector3(0, 0, 0), rim[i + 1], rim[i]]:
			tool.set_normal(Vector3(0.0, 0.25, 1.0).normalized())
			tool.set_color(Color.WHITE)
			tool.add_vertex(point)
	return tool.commit()


## A school that goes round the wreck, moved by their shader.
func _let_fish_in() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Rings from nose to tail (how far along, half as high, half as thick), then fins as thin
	# as a leaf: the tail's two tips, one on the back and one under the belly.
	var rings := [[-0.17, 0.004, 0.003], [-0.14, 0.024, 0.013], [-0.08, 0.045, 0.021], [-0.01, 0.05, 0.022], [0.06, 0.03, 0.013], [0.11, 0.011, 0.005]]
	for r in rings.size() - 1:
		for k in 8:
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1)]:
				var ring: Array = rings[r + corner.x]
				var angle := (k + corner.y) * TAU / 8.0
				tool.set_normal(Vector3(cos(angle) * 2.0, sin(angle), (0.4 if r > 2 else -0.4)).normalized())
				tool.add_vertex(Vector3(cos(angle) * ring[2], sin(angle) * ring[1], ring[0]))
	for fin: Array in [[Vector3(0, 0, 0.1), Vector3(0, 0.065, 0.19), Vector3(0, 0.006, 0.15)], [Vector3(0, 0, 0.1), Vector3(0, 0.006, 0.15), Vector3(0, -0.06, 0.18)],
			[Vector3(0, 0.04, -0.07), Vector3(0, 0.082, -0.01), Vector3(0, 0.036, 0.03)], [Vector3(0, -0.044, -0.04), Vector3(0, -0.03, 0.03), Vector3(0, -0.07, 0.03)]]:
		for point: Vector3 in fin:
			tool.set_normal(Vector3(1.0, 0.3, 0.0).normalized())
			tool.add_vertex(point)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = tool.commit()
	many.instance_count = FISH
	var dice := RandomNumberGenerator.new()
	dice.seed = 9
	for i in FISH:
		many.set_instance_transform(i, Transform3D.IDENTITY.scaled(Vector3.ONE * dice.randf_range(0.8, 1.7)))
		# Where on the round, how wide a round, how high over the wreck and how fast.
		many.set_instance_custom_data(i, Color(dice.randf(), dice.randf(), dice.randf(), dice.randf()))
	var school := MultiMeshInstance3D.new()
	school.multimesh = many
	var swim := ShaderMaterial.new()
	swim.shader = preload("res://core/fish.gdshader")
	school.material_override = swim
	school.position = spot + Vector3.UP * 1.2
	school.custom_aabb = AABB(Vector3(-12, -1, -12), Vector3(24, 6, 24))
	school.visibility_range_end = DRAWN
	school.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(school)
