extends Node
## Art style showcase: the same detailed Jakarta street rendered in six styles, so the
## community can compare directions before committing to one.
##
## Usage (needs a real renderer, not --headless):
##   godot --path . res://prototypes/style_showcase/showcase.tscn -- --style=cel --out=/tmp/cel.png
## Styles: realistic, cel, ps1, painterly, topdown, voxel

const DIR := "res://prototypes/style_showcase/"
const STYLES := ["realistic", "cel", "ps1", "painterly", "topdown", "voxel"]

var style := "realistic"
var out_path := ""

## Every primitive is recorded first ({type, xform, color, kind}) and turned into meshes
## afterwards, so each style can choose its own materials (or voxelize everything).
var parts: Array[Dictionary] = []
var signs: Array[Dictionary] = []
var _stack: Array[Transform3D] = [Transform3D.IDENTITY]
var _meshes: Dictionary = {}
var _materials: Dictionary = {}
var _textures: Dictionary = {}
var rng := RandomNumberGenerator.new()
var world: Node3D
var camera: Camera3D

const WALLS := ["#e8d9b5", "#a8d5ba", "#eed67a", "#e89f84", "#9cc3d5", "#eeede6", "#b8b5ae", "#c97b5a", "#e3a5b0", "#9daa6e"]
const AWNINGS := ["#2f6db5", "#2e8b57", "#c8382f", "#e67e22", "#e8b923", "stripe"]
const SIGN_COLORS := [["#c8382f", "#ffffff"], ["#f1c40f", "#b02a20"], ["#1f5fa8", "#ffffff"], ["#1e7d4a", "#ffffff"], ["#ffffff", "#c8382f"], ["#222222", "#f1c40f"]]
const SHOP_NAMES := ["TOKO MAJU JAYA", "WARUNG BU SRI", "BENGKEL MOTOR", "APOTEK SEHAT", "LAUNDRY KILAT", "FOTOKOPI 24 JAM", "TOKO EMAS MULIA", "RUMAH MAKAN PADANG", "KONTER PULSA", "MARTABAK BANGKA", "TOKO BANGUNAN", "SALON CANTIK", "PERCETAKAN", "BAKMI AYAM", "SEMBAKO MURAH", "SERVIS HP"]


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--style="):
			style = arg.trim_prefix("--style=")
		elif arg.begins_with("--out="):
			out_path = arg.trim_prefix("--out=")
	rng.seed = 2026
	_setup_viewport()
	build_street()
	print("[showcase] style=%s parts=%d" % [style, parts.size()])
	if style == "voxel":
		_spawn_voxels(0.25)
	else:
		_spawn_meshes()
	_setup_lighting()
	_setup_camera()
	_capture.call_deferred()


func _capture() -> void:
	for i in 24:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	if out_path != "":
		get_viewport().get_texture().get_image().save_png(out_path)
		print("[showcase] saved ", out_path)
	get_tree().quit()


func _setup_viewport() -> void:
	if style == "ps1":
		# Render at a quarter resolution (320x180) and scale up with nearest filtering.
		var sub := SubViewport.new()
		sub.size = Vector2i(320, 180)
		sub.own_world_3d = true
		sub.msaa_3d = Viewport.MSAA_DISABLED
		sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(sub)
		world = Node3D.new()
		sub.add_child(world)
		var screen := TextureRect.new()
		screen.set_anchors_preset(Control.PRESET_FULL_RECT)
		screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		screen.stretch_mode = TextureRect.STRETCH_SCALE
		screen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		screen.texture = sub.get_texture()
		var post := ShaderMaterial.new()
		post.shader = load(DIR + "ps1_post.gdshader")
		screen.material = post
		add_child(screen)
	else:
		get_viewport().msaa_3d = Viewport.MSAA_4X
		world = Node3D.new()
		add_child(world)


# ======================================================================================
# Geometry recording
# ======================================================================================

func push(t: Transform3D) -> void:
	_stack.append(_stack[-1] * t)


func pop() -> void:
	_stack.pop_back()


func at(pos: Vector3, yaw_deg := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)), pos)


## Adds a primitive. size is the full size in meters; rot is in degrees.
func add(type: String, size: Vector3, pos: Vector3, color: Variant, kind := "paint", rot := Vector3.ZERO) -> void:
	var c: Color = Color(color) if color is String else color
	var scale := Vector3(size.x, size.y * 0.5, size.z) if type == "capsule" else size
	var xf := _stack[-1] * Transform3D(Basis.from_euler(rot * PI / 180.0), pos) * Transform3D(Basis.from_scale(scale), Vector3.ZERO)
	parts.append({"type": type, "xform": xf, "color": c, "kind": kind})


## A thin cylinder from a to b (in the current local space).
func segment(a: Vector3, b: Vector3, diameter: float, color: Variant, kind := "rubber") -> void:
	var dir := b - a
	var length := dir.length()
	if length < 0.001:
		return
	var basis := Basis(Quaternion(Vector3.UP, dir / length))
	var xf := _stack[-1] * Transform3D(basis, (a + b) * 0.5) * Transform3D(Basis.from_scale(Vector3(diameter, length, diameter)), Vector3.ZERO)
	parts.append({"type": "cylinder", "xform": xf, "color": Color(color) if color is String else color, "kind": kind})


## A sagging cable between two points.
func cable(a: Vector3, b: Vector3, sag: float, diameter := 0.025, color := "#151515") -> void:
	var steps := 10
	var prev := a
	for i in range(1, steps + 1):
		var t := float(i) / steps
		var p := a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
		segment(prev, p, diameter, color)
		prev = p


func sign_text(text: String, pos: Vector3, yaw_deg: float, color: String, size := 64) -> void:
	signs.append({"text": text, "xform": _stack[-1] * at(pos, yaw_deg), "color": Color(color), "size": size})


# ======================================================================================
# The street
# ======================================================================================

func build_street() -> void:
	# Road (x -4..4), curbs, sidewalks (to +-6.5), running along -Z.
	add("box", Vector3(8, 0.1, 130), Vector3(0, -0.05, -45), "#3d3f44", "asphalt")
	for side in [-1, 1]:
		add("box", Vector3(2.5, 0.15, 130), Vector3(side * 5.25, 0.075, -45), "#a7a29a", "concrete")
		add("box", Vector3(0.25, 0.02, 130), Vector3(side * 3.85, 0.005, -45), "#2a2a2c", "asphalt")  # gutter
		# Painted curb: black and white stripes.
		for i in 65:
			var z := 18.0 - i * 2.0
			add("box", Vector3(0.18, 0.2, 1.0), Vector3(side * 4.09, 0.1, z), "#eeeeea", "concrete")
			add("box", Vector3(0.18, 0.2, 1.0), Vector3(side * 4.09, 0.1, z - 1.0), "#1c1c1e", "concrete")
	# Lane markings and a zebra crossing.
	for i in 24:
		add("box", Vector3(0.14, 0.012, 2.4), Vector3(0, 0.006, 16.0 - i * 5.0), "#e9e5d6", "paint")
	for i in 8:
		add("box", Vector3(0.6, 0.012, 3.0), Vector3(-3.5 + i * 1.0, 0.006, -9.0), "#ecebe4", "paint")
	add("cylinder", Vector3(0.7, 0.02, 0.7), Vector3(-1.6, 0.01, -3.0), "#4a4a4a", "metal")
	add("cylinder", Vector3(0.7, 0.02, 0.7), Vector3(1.8, 0.01, -27.0), "#4a4a4a", "metal")

	# Shophouse rows (ruko).
	var names := SHOP_NAMES.duplicate()
	for i in 14:
		var zc := 4.0 - i * 5.0 - 2.5
		push(at(Vector3(6.5, 0.15, zc), 90))
		build_ruko(rng.randi_range(2, 3), String(names[i % names.size()]))
		pop()
	for i in 14:
		var zc := 4.0 - i * 5.0 - 2.5
		push(at(Vector3(-6.5, 0.15, zc), -90))
		build_ruko(rng.randi_range(1, 3), String(names[(i + 7) % names.size()]))
		pop()

	build_power_lines()
	build_trees()
	build_far_end()

	# Life on the street.
	for z in [-6.0, -7.0, -8.0, -9.1, -29.0, -30.0, -46.0]:
		build_scooter(Vector3(4.75, 0.15, z), 65.0, rng.randi_range(0, 5))
	build_scooter(Vector3(-5.0, 0.15, -16.0), -115.0, 2)
	build_scooter(Vector3(-5.0, 0.15, -17.0), -115.0, 4)
	build_gerobak(Vector3(5.4, 0.15, -18.5), 90.0)
	build_stool(Vector3(4.6, 0.15, -17.0), "#d23a2f")
	build_stool(Vector3(4.6, 0.15, -20.0), "#2f6db5")
	build_person(Vector3(4.6, 0.15, -17.0), -90.0, "#3a7bd5", "#2b2b33", "sit")
	build_person(Vector3(4.6, 0.15, -20.0), -90.0, "#e1b12c", "#4a4f5c", "sit", true)
	build_person(Vector3(4.6, 0.15, -18.6), 90.0, "#f5f5f0", "#1f3b5c", "stand")
	build_person(Vector3(5.6, 0.15, -4.0), 180.0, "#c0392b", "#2d3436", "walk")
	build_person(Vector3(-5.2, 0.15, -10.5), 0.0, "#16a085", "#3b3b3b", "walk", true)
	build_person(Vector3(-5.6, 0.15, -24.0), 180.0, "#8e44ad", "#2c3e50", "walk")
	build_person(Vector3(5.2, 0.15, -36.0), 10.0, "#f39c12", "#34495e", "walk")
	build_person(Vector3(-4.8, 0.15, -2.0), 160.0, "#ecf0f1", "#2c3e50", "stand")
	build_angkot(Vector3(2.3, 0, -14.0), 180.0)
	build_car(Vector3(-2.0, 0, -33.0), 0.0, "#c9ccd1")
	build_car(Vector3(2.2, 0, -52.0), 180.0, "#b83227")
	build_scooter(Vector3(-1.3, 0, -9.5), 0.0, 1, true)
	build_person(Vector3(-1.3, 0.0, -9.6), 0.0, "#2d3436", "#2b2b33", "ride")

	# Red-and-white bunting across the street (August decorations).
	push(Transform3D.IDENTITY)
	var a := Vector3(-6.4, 5.2, -12.0)
	var b := Vector3(6.4, 5.4, -12.0)
	cable(a, b, 0.6, 0.012, "#222222")
	for i in 22:
		var t := (i + 0.5) / 22.0
		var p := a.lerp(b, t) - Vector3(0, 0.6 * 4.0 * t * (1.0 - t), 0)
		add("box", Vector3(0.42, 0.42, 0.02), p - Vector3(0, 0.22, 0), "#d0312d" if i % 2 == 0 else "#f4f4f2", "cloth", Vector3(0, 0, 45))
	pop()


func build_ruko(floors: int, shop_name: String) -> void:
	var floor_h := 3.5
	var h := floors * floor_h + 0.5
	var wall := String(WALLS[rng.randi() % WALLS.size()])
	var trim := Color(wall).darkened(0.18)
	add("box", Vector3(5.0, h, 12.0), Vector3(0, h * 0.5, 6.0), wall)
	for x in [-2.38, 2.38]:
		add("box", Vector3(0.24, h, 0.2), Vector3(x, h * 0.5, -0.08), trim)

	# Ground floor shop: dark interior, half-open rolling shutter, goods.
	add("box", Vector3(4.3, 2.9, 0.06), Vector3(0, 1.45, -0.03), "#24211f", "dark")
	add("box", Vector3(4.3, 0.75, 0.1), Vector3(0, 2.55, -0.08), "#9ea3a8", "metal")
	for k in 4:
		add("box", Vector3(4.3, 0.03, 0.12), Vector3(0, 2.25 + k * 0.18, -0.09), "#7d8288", "metal")
	for k in rng.randi_range(2, 5):
		var gx := rng.randf_range(-1.8, 1.8)
		add("box", Vector3(0.5, rng.randf_range(0.4, 1.3), 0.4), Vector3(gx, 0.5, -0.3), Color.from_hsv(rng.randf(), 0.55, 0.85), "plastic")

	# Awning (kanopi) on two thin posts.
	var awning := String(AWNINGS[rng.randi() % AWNINGS.size()])
	if awning == "stripe":
		for k in 8:
			add("box", Vector3(0.625, 0.05, 1.7), Vector3(-2.19 + k * 0.625, 3.2, -0.82), "#c8382f" if k % 2 == 0 else "#f2f2ee", "cloth", Vector3(-14, 0, 0))
	else:
		add("box", Vector3(5.0, 0.05, 1.7), Vector3(0, 3.2, -0.82), awning, "cloth", Vector3(-14, 0, 0))
	for x in [-2.3, 2.3]:
		segment(Vector3(x, 3.05, -1.55), Vector3(x, 3.6, 0.0), 0.04, "#5c6066", "metal")

	# Shop sign.
	var colors: Array = SIGN_COLORS[rng.randi() % SIGN_COLORS.size()]
	add("box", Vector3(4.4, 0.75, 0.12), Vector3(0, 3.95, -0.14), String(colors[0]), "sign")
	sign_text(shop_name, Vector3(0, 3.95, -0.21), 180.0, String(colors[1]), 72 if shop_name.length() < 14 else 58)

	# Upper floors: windows with grilles, balconies with laundry, AC units.
	for f in range(1, floors):
		var y0 := f * floor_h
		add("box", Vector3(5.1, 0.18, 0.35), Vector3(0, y0, -0.12), trim)
		var balcony := rng.randf() < 0.45
		for x in [-1.15, 1.15]:
			add("box", Vector3(1.55, 1.7, 0.05), Vector3(x, y0 + 1.75, -0.02), "#f0efe9")
			add("box", Vector3(1.35, 1.5, 0.05), Vector3(x, y0 + 1.75, -0.045), "#4f6f86", "glass")
			for g in 4:
				add("box", Vector3(0.025, 1.5, 0.025), Vector3(x - 0.5 + g * 0.33, y0 + 1.75, -0.09), "#2b2b2b", "metal")
		if balcony:
			add("box", Vector3(5.0, 0.12, 0.95), Vector3(0, y0 + 0.06, -0.48), trim)
			add("box", Vector3(5.0, 0.05, 0.05), Vector3(0, y0 + 1.05, -0.93), "#2b2b2b", "metal")
			for k in 13:
				add("box", Vector3(0.03, 0.95, 0.03), Vector3(-2.4 + k * 0.4, y0 + 0.57, -0.93), "#2b2b2b", "metal")
			for k in rng.randi_range(2, 5):
				add("box", Vector3(rng.randf_range(0.3, 0.55), rng.randf_range(0.45, 0.8), 0.02), Vector3(-2.0 + k * 0.85, y0 + 0.7, -0.96), Color.from_hsv(rng.randf(), 0.6, 0.9), "cloth")
		if rng.randf() < 0.6:
			var ax := 2.0 if rng.randf() < 0.5 else -2.0
			add("box", Vector3(0.75, 0.55, 0.32), Vector3(ax * 0.9, y0 + 0.75, -0.2), "#e4e4e0", "metal")
			add("cylinder", Vector3(0.4, 0.04, 0.4), Vector3(ax * 0.9, y0 + 0.75, -0.37), "#3a3a3a", "metal", Vector3(90, 0, 0))

	# Roof: parapet, water tank (toren) and a TV antenna.
	add("box", Vector3(5.2, 0.3, 0.3), Vector3(0, h, -0.1), trim)
	if rng.randf() < 0.75:
		var tank := "#e67e22" if rng.randf() < 0.5 else "#2f7fc1"
		add("box", Vector3(1.1, 0.5, 1.1), Vector3(1.2, h + 0.25, 4.0), "#6b6f75", "metal")
		add("cylinder", Vector3(1.05, 1.3, 1.05), Vector3(1.2, h + 1.15, 4.0), tank, "plastic")
	if rng.randf() < 0.5:
		segment(Vector3(-1.5, h, 3.0), Vector3(-1.5, h + 3.0, 3.0), 0.04, "#8a8f96", "metal")
		for k in 3:
			segment(Vector3(-2.1, h + 2.2 + k * 0.3, 3.0), Vector3(-0.9, h + 2.2 + k * 0.3, 3.0), 0.025, "#8a8f96", "metal")


func build_power_lines() -> void:
	var poles: Array[Vector3] = []
	for i in 6:
		poles.append(Vector3(4.4, 0.15, 6.0 - i * 17.0))
	for p in poles:
		add("cylinder", Vector3(0.26, 9.0, 0.26), p + Vector3(0, 4.5, 0), "#9b9890", "concrete")
		add("box", Vector3(1.8, 0.12, 0.12), p + Vector3(0, 8.3, 0), "#6b6f75", "metal")
		add("box", Vector3(1.2, 0.1, 0.1), p + Vector3(0, 7.1, 0), "#6b6f75", "metal")
	add("cylinder", Vector3(0.55, 0.9, 0.55), poles[2] + Vector3(-0.35, 6.3, 0), "#7f858c", "metal")
	for i in poles.size() - 1:
		var a := poles[i]
		var b := poles[i + 1]
		for dx in [-0.8, 0.0, 0.8]:
			cable(a + Vector3(dx, 8.35, 0), b + Vector3(dx, 8.35, 0), 0.55)
		for dx in [-0.5, 0.5]:
			cable(a + Vector3(dx, 7.15, 0), b + Vector3(dx, 7.15, 0), 0.75, 0.035)
		# A tangle of service drops to the shops on both sides.
		for k in 3:
			var target := Vector3(6.5, 4.6 + k * 0.4, a.z - 3.0 - k * 4.5)
			cable(a + Vector3(0.4, 7.0, 0), target, 0.4, 0.02)
		cable(a + Vector3(-0.6, 7.0, 0), Vector3(-6.5, 5.5, a.z - 6.0), 1.0, 0.025)
		cable(a + Vector3(-0.6, 7.1, 0), Vector3(-6.5, 6.0, a.z - 9.0), 1.1, 0.02)


func build_trees() -> void:
	for z in [-3.0, -21.0, -39.0, -57.0]:
		var base := Vector3(-5.3, 0.15, z)
		add("box", Vector3(1.2, 0.3, 1.2), base + Vector3(0, 0.15, 0), "#8d8a83", "concrete")
		add("cylinder", Vector3(0.32, 3.6, 0.32), base + Vector3(0, 1.8, 0), "#5e4632", "wood")
		segment(base + Vector3(0, 2.8, 0), base + Vector3(0.9, 3.9, 0.3), 0.16, "#5e4632", "wood")
		segment(base + Vector3(0, 2.6, 0), base + Vector3(-0.8, 3.6, -0.5), 0.14, "#5e4632", "wood")
		var greens := ["#3f7a35", "#4a8a3c", "#356b2e", "#5a9a45"]
		for k in 6:
			var offset := Vector3(rng.randf_range(-1.3, 1.3), rng.randf_range(3.6, 5.2), rng.randf_range(-1.3, 1.3))
			var s := rng.randf_range(1.8, 2.8)
			add("sphere", Vector3(s, s * 0.85, s), base + offset, String(greens[k % greens.size()]), "foliage")


func build_far_end() -> void:
	# Cross street and a row of taller buildings closing the view.
	add("box", Vector3(160, 0.1, 14), Vector3(0, -0.05, -79), "#3d3f44", "asphalt")
	for i in 7:
		var x := -36.0 + i * 12.0
		var h := rng.randf_range(10, 24)
		var wall := String(WALLS[rng.randi() % WALLS.size()])
		add("box", Vector3(11.5, h, 14), Vector3(x, h * 0.5, -94), wall)
		for f in int(h / 3.2) - 1:
			add("box", Vector3(10.0, 1.2, 0.05), Vector3(x, 2.4 + f * 3.2, -86.97), "#4f6f86", "glass")
	# Distant skyline: office towers, apartment blocks, a mosque dome and minaret.
	for i in 16:
		var x := rng.randf_range(-130, 130)
		var z := rng.randf_range(-170, -260)
		var h := rng.randf_range(35, 95)
		var w := rng.randf_range(14, 26)
		add("box", Vector3(w, h, w), Vector3(x, h * 0.5, z), Color.from_hsv(0.58, rng.randf_range(0.08, 0.2), rng.randf_range(0.55, 0.75)), "glass")
	add("box", Vector3(18, 10, 18), Vector3(-52, 5, -140), "#e8e2d4")
	add("sphere", Vector3(13, 13, 13), Vector3(-52, 10, -140), "#3b8f6a", "metal")
	add("cylinder", Vector3(2.2, 30, 2.2), Vector3(-40, 15, -136), "#e8e2d4")
	add("cone", Vector3(2.6, 4, 2.6), Vector3(-40, 32, -136), "#3b8f6a", "metal")
	add("box", Vector3(600, 0.1, 600), Vector3(0, -0.12, -150), "#6f7a62", "concrete")


func build_scooter(pos: Vector3, yaw: float, color_index: int, riding := false) -> void:
	var colors := ["#c0392b", "#ecf0f1", "#2c3e50", "#2980b9", "#7f8c8d", "#f39c12"]
	var body := String(colors[color_index % colors.size()])
	push(Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)) * Basis(Vector3.FORWARD, deg_to_rad(0.0 if riding else 7.0)), pos))
	for z in [-0.62, 0.62]:
		add("cylinder", Vector3(0.46, 0.11, 0.46), Vector3(0, 0.23, z), "#1a1a1c", "rubber", Vector3(0, 0, 90))
		add("cylinder", Vector3(0.26, 0.12, 0.26), Vector3(0, 0.23, z), "#9aa0a6", "metal", Vector3(0, 0, 90))
	add("box", Vector3(0.3, 0.06, 0.45), Vector3(0, 0.34, -0.12), "#2a2a2c", "plastic")
	add("box", Vector3(0.36, 0.62, 0.14), Vector3(0, 0.62, -0.42), body, "plastic", Vector3(-14, 0, 0))
	add("sphere", Vector3(0.38, 0.42, 0.9), Vector3(0, 0.62, 0.35), body, "plastic")
	add("sphere", Vector3(0.32, 0.14, 0.62), Vector3(0, 0.84, 0.22), "#1e1e20", "plastic")
	add("box", Vector3(0.28, 0.24, 0.2), Vector3(0, 1.02, -0.52), body, "plastic")
	add("box", Vector3(0.64, 0.05, 0.05), Vector3(0, 1.12, -0.48), "#1e1e20", "metal")
	add("sphere", Vector3(0.12, 0.1, 0.06), Vector3(0, 1.0, -0.63), "#fff3c4", "glass")
	add("box", Vector3(0.12, 0.06, 0.04), Vector3(0, 0.7, 0.8), "#c0392b", "glass")
	for x in [-0.25, 0.25]:
		segment(Vector3(x, 1.12, -0.48), Vector3(x * 1.2, 1.32, -0.45), 0.015, "#1e1e20", "metal")
		add("box", Vector3(0.1, 0.06, 0.02), Vector3(x * 1.2, 1.35, -0.45), "#1e1e20", "glass")
	pop()


func build_person(pos: Vector3, yaw: float, shirt: String, pants: String, pose: String, hijab := false) -> void:
	var skins := ["#c99a76", "#a87452", "#e0b48f", "#8d5a3b"]
	var skin := String(skins[rng.randi() % skins.size()])
	var hair := "#1a1410"
	push(at(pos, yaw))
	var seat := 0.0
	match pose:
		"sit":
			seat = 0.45
			for x in [-0.1, 0.1]:
				add("capsule", Vector3(0.17, 0.48, 0.17), Vector3(x, seat + 0.05, -0.2), pants, "cloth", Vector3(90, 0, 0))
				add("capsule", Vector3(0.15, 0.48, 0.15), Vector3(x, 0.24, -0.43), pants, "cloth")
				add("box", Vector3(0.12, 0.08, 0.24), Vector3(x, 0.04, -0.48), "#222222", "rubber")
		"ride":
			seat = 0.86
			for x in [-0.18, 0.18]:
				add("capsule", Vector3(0.17, 0.46, 0.17), Vector3(x, seat, -0.18), pants, "cloth", Vector3(80, 0, 0))
				add("capsule", Vector3(0.15, 0.46, 0.15), Vector3(x, 0.55, -0.38), pants, "cloth", Vector3(-10, 0, 0))
		_:
			seat = 0.9
			var swing := 18.0 if pose == "walk" else 0.0
			for k in 2:
				var x := -0.1 if k == 0 else 0.1
				var r := swing if k == 0 else -swing
				add("capsule", Vector3(0.17, 0.9, 0.17), Vector3(x, 0.47, sin(deg_to_rad(r)) * -0.22), pants, "cloth", Vector3(r, 0, 0))
				add("box", Vector3(0.12, 0.08, 0.25), Vector3(x, 0.04, sin(deg_to_rad(r)) * -0.45 - 0.04), "#222222", "rubber")
	var lean := Vector3(-12, 0, 0) if pose == "ride" else Vector3.ZERO
	add("capsule", Vector3(0.4, 0.66, 0.26), Vector3(0, seat + 0.32, 0), shirt, "cloth", lean)
	for k in 2:
		var x := -0.26 if k == 0 else 0.26
		var arm := Vector3(-15 if k == 0 else 15, 0, 0) if pose == "walk" else Vector3(0, 0, 8 if k == 0 else -8)
		if pose == "ride":
			arm = Vector3(-60, 0, 0)
		add("capsule", Vector3(0.11, 0.62, 0.11), Vector3(x, seat + 0.3, -0.12 if pose == "ride" else 0.0), shirt if pose != "walk" else skin, "skin", arm)
	add("cylinder", Vector3(0.1, 0.12, 0.1), Vector3(0, seat + 0.68, 0), skin, "skin")
	add("sphere", Vector3(0.23, 0.27, 0.24), Vector3(0, seat + 0.86, -0.02 if pose == "ride" else 0.0), skin, "skin")
	if hijab:
		add("sphere", Vector3(0.28, 0.33, 0.29), Vector3(0, seat + 0.88, 0.02), "#5b3a6e", "cloth")
		add("capsule", Vector3(0.36, 0.3, 0.28), Vector3(0, seat + 0.66, 0.0), "#5b3a6e", "cloth")
	else:
		add("sphere", Vector3(0.25, 0.15, 0.26), Vector3(0, seat + 0.95, 0.02), hair, "cloth")
	if pose == "ride":
		add("sphere", Vector3(0.3, 0.24, 0.32), Vector3(0, seat + 0.95, 0.0), "#f1c40f", "plastic")
	pop()


func build_gerobak(pos: Vector3, yaw: float) -> void:
	push(at(pos, yaw))
	add("box", Vector3(1.5, 0.7, 0.6), Vector3(0, 0.75, 0), "#f4f4ef", "paint")
	add("box", Vector3(1.0, 0.45, 0.5), Vector3(0.2, 1.33, 0), "#9fc4d8", "glass")
	add("cylinder", Vector3(0.38, 0.38, 0.38), Vector3(-0.45, 1.29, 0), "#b8bcc2", "metal")
	add("cylinder", Vector3(0.4, 0.04, 0.4), Vector3(-0.45, 1.49, 0), "#9aa0a6", "metal")
	for z in [-0.34, 0.34]:
		add("cylinder", Vector3(0.5, 0.08, 0.5), Vector3(0.2, 0.25, z), "#1a1a1c", "rubber", Vector3(90, 0, 0))
	add("box", Vector3(0.06, 0.4, 0.06), Vector3(-0.65, 0.2, 0), "#2b2b2b", "metal")
	for z in [-0.25, 0.25]:
		add("box", Vector3(0.55, 0.04, 0.04), Vector3(1.0, 0.95, z), "#9b6b43", "wood")
	for x in [-0.7, 0.7]:
		for z in [-0.35, 0.35]:
			add("box", Vector3(0.04, 0.42, 0.04), Vector3(x, 1.76, z), "#8a8f96", "metal")
	add("box", Vector3(1.65, 0.05, 0.85), Vector3(0, 1.98, 0), "#e8b923", "cloth")
	add("box", Vector3(1.0, 0.25, 0.02), Vector3(0.2, 0.85, -0.31), "#c8382f", "sign")
	sign_text("BAKSO", Vector3(0.2, 0.85, -0.33), 180.0, "#ffffff", 48)
	pop()


func build_stool(pos: Vector3, color: String) -> void:
	push(at(pos))
	add("cylinder", Vector3(0.32, 0.05, 0.32), Vector3(0, 0.42, 0), color, "plastic")
	for x in [-0.11, 0.11]:
		for z in [-0.11, 0.11]:
			add("box", Vector3(0.04, 0.4, 0.04), Vector3(x, 0.2, z), color, "plastic")
	pop()


func build_angkot(pos: Vector3, yaw: float) -> void:
	push(at(pos, yaw))
	var body := "#4fb3d9"
	add("box", Vector3(1.7, 1.45, 3.4), Vector3(0, 1.15, 0.3), body, "plastic")
	add("box", Vector3(1.66, 0.75, 0.9), Vector3(0, 0.8, -1.8), body, "plastic")
	add("box", Vector3(1.56, 0.7, 0.06), Vector3(0, 1.5, -1.42), "#27323a", "glass", Vector3(-28, 0, 0))
	for x in [-0.86, 0.86]:
		add("box", Vector3(0.04, 0.55, 2.7), Vector3(x, 1.5, 0.35), "#27323a", "glass")
		add("box", Vector3(0.03, 0.14, 4.2), Vector3(x, 0.92, -0.1), "#e67e22", "paint")
	add("box", Vector3(0.03, 1.1, 0.85), Vector3(0.87, 1.05, -0.95), "#1b1b1d", "dark")
	add("box", Vector3(1.7, 0.08, 3.3), Vector3(0, 1.9, 0.3), "#3b9ac0", "plastic")
	for x in [-0.8, 0.8]:
		for z in [-1.5, 1.4]:
			add("cylinder", Vector3(0.62, 0.22, 0.62), Vector3(x, 0.31, z), "#1a1a1c", "rubber", Vector3(0, 0, 90))
	for x in [-0.55, 0.55]:
		add("box", Vector3(0.3, 0.14, 0.05), Vector3(x, 0.9, -2.26), "#fff3c4", "glass")
	add("box", Vector3(1.75, 0.18, 0.1), Vector3(0, 0.45, -2.27), "#cfd3d6", "metal")
	add("box", Vector3(0.7, 0.2, 0.03), Vector3(0, 1.82, -1.6), "#ffffff", "sign")
	sign_text("M-08", Vector3(0, 1.82, -1.62), 180.0, "#c8382f", 40)
	pop()


func build_car(pos: Vector3, yaw: float, color: String) -> void:
	push(at(pos, yaw))
	add("box", Vector3(1.75, 0.62, 4.2), Vector3(0, 0.55, 0), color, "metal")
	add("box", Vector3(1.55, 0.55, 2.1), Vector3(0, 1.12, 0.2), "#2a333b", "glass")
	add("box", Vector3(1.58, 0.06, 1.85), Vector3(0, 1.42, 0.25), color, "metal")
	for x in [-0.78, 0.78]:
		for z in [-1.3, 1.3]:
			add("cylinder", Vector3(0.62, 0.22, 0.62), Vector3(x, 0.31, z), "#1a1a1c", "rubber", Vector3(0, 0, 90))
	for x in [-0.6, 0.6]:
		add("box", Vector3(0.35, 0.12, 0.05), Vector3(x, 0.68, -2.1), "#fff3c4", "glass")
		add("box", Vector3(0.35, 0.12, 0.05), Vector3(x, 0.72, 2.1), "#c0392b", "glass")
	pop()


# ======================================================================================
# Turning records into meshes, per style
# ======================================================================================

func _unit_mesh(type: String) -> Mesh:
	if not _meshes.has(type):
		var low := style == "ps1"
		var mesh: PrimitiveMesh
		match type:
			"cylinder", "cone":
				var c := CylinderMesh.new()
				c.top_radius = 0.0 if type == "cone" else 0.5
				c.bottom_radius = 0.5
				c.height = 1.0
				c.radial_segments = 8 if low else 16
				c.rings = 1
				mesh = c
			"sphere":
				var s := SphereMesh.new()
				s.radius = 0.5
				s.height = 1.0
				s.radial_segments = 8 if low else 20
				s.rings = 5 if low else 10
				mesh = s
			"capsule":
				var cap := CapsuleMesh.new()
				cap.radius = 0.5
				cap.height = 2.0
				cap.radial_segments = 8 if low else 16
				cap.rings = 2 if low else 6
				mesh = cap
			_:
				mesh = BoxMesh.new()
		_meshes[type] = mesh
	return _meshes[type]


func _spawn_meshes() -> void:
	for rec in parts:
		var mi := MeshInstance3D.new()
		mi.mesh = _unit_mesh(rec.type)
		mi.transform = rec.xform
		mi.material_override = _material(rec)
		if rec.kind == "foliage" and style == "realistic":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		world.add_child(mi)
	for s in signs:
		var label := Label3D.new()
		label.text = s.text
		label.font_size = s.size
		label.pixel_size = 0.0055
		label.modulate = s.color
		label.outline_size = 0
		label.transform = s.xform
		label.double_sided = false
		if style == "ps1":
			label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		world.add_child(label)


func _material(rec: Dictionary) -> Material:
	var key := "%s|%s|%s" % [rec.color.to_html(), rec.kind, rec.type == "box"]
	if _materials.has(key):
		return _materials[key]
	var m: Material
	match style:
		"cel":
			var toon := ShaderMaterial.new()
			toon.shader = load(DIR + "toon.gdshader")
			toon.set_shader_parameter("albedo", rec.color)
			var outline := ShaderMaterial.new()
			outline.shader = load(DIR + "outline.gdshader")
			outline.set_shader_parameter("shape", 0 if rec.type == "box" else 1)
			outline.set_shader_parameter("thickness", 0.012 if rec.kind == "rubber" and rec.type == "cylinder" else 0.045)
			toon.next_pass = outline
			m = toon
		"painterly":
			var paint := ShaderMaterial.new()
			paint.shader = load(DIR + "painterly.gdshader")
			# Push colors toward a warm, slightly desaturated painted palette.
			var c: Color = rec.color
			c = Color.from_hsv(c.h, c.s * 0.85, minf(1.0, c.v * 1.02))
			paint.set_shader_parameter("albedo", c)
			paint.set_shader_parameter("brush_noise", _noise("brush", 256, 0.02, false))
			m = paint
		"ps1":
			var retro := ShaderMaterial.new()
			retro.shader = load(DIR + "ps1.gdshader")
			retro.set_shader_parameter("albedo", rec.color)
			retro.set_shader_parameter("tex", _noise("ps1", 16, 0.25, false))
			m = retro
		_:
			m = _realistic_material(rec)
	_materials[key] = m
	return m


func _realistic_material(rec: Dictionary) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = rec.color
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * 0.4
	m.roughness = 0.85
	match String(rec.kind):
		"paint", "concrete", "sign":
			m.albedo_texture = _noise("grime", 512, 0.012, false)
			m.normal_enabled = true
			m.normal_texture = _noise("plaster_n", 512, 0.05, true)
			m.normal_scale = 0.35
			m.roughness = 0.9
		"asphalt":
			m.albedo_texture = _noise("asphalt", 512, 0.08, false)
			m.normal_enabled = true
			m.normal_texture = _noise("asphalt_n", 512, 0.15, true)
			m.normal_scale = 0.6
			m.roughness = 0.95
		"glass":
			m.metallic = 0.75
			m.roughness = 0.06
		"metal":
			m.metallic = 0.75
			m.roughness = 0.38
		"plastic":
			m.roughness = 0.42
		"foliage":
			m.albedo_texture = _noise("leaves", 256, 0.09, false)
			m.normal_enabled = true
			m.normal_texture = _noise("leaves_n", 256, 0.12, true)
			m.normal_scale = 1.0
			m.roughness = 0.8
		"wood":
			m.albedo_texture = _noise("grime", 512, 0.012, false)
			m.roughness = 0.8
		"skin":
			m.roughness = 0.6
		"cloth":
			m.roughness = 1.0
		"rubber", "dark":
			m.roughness = 0.9
	return m


func _noise(name: String, size: int, frequency: float, normal_map: bool) -> NoiseTexture2D:
	if _textures.has(name):
		return _textures[name]
	var noise := FastNoiseLite.new()
	noise.seed = name.hash()
	noise.frequency = frequency
	noise.fractal_octaves = 5
	var tex := NoiseTexture2D.new()
	tex.width = size
	tex.height = size
	tex.seamless = true
	tex.noise = noise
	if normal_map:
		tex.as_normal_map = true
		tex.bump_strength = 6.0
	else:
		var ramp := Gradient.new()
		ramp.set_color(0, Color(0.72, 0.72, 0.72))
		ramp.set_color(1, Color(1, 1, 1))
		tex.color_ramp = ramp
	_textures[name] = tex
	return tex


## Voxel style: sample every recorded shape into a grid of small cubes, drawn with one
## MultiMesh. Distant skyline pieces stay as plain meshes.
func _spawn_voxels(voxel: float) -> void:
	var cells: Dictionary = {}  # Vector3i -> Color
	var far_parts: Array[Dictionary] = []
	for rec in parts:
		var xf: Transform3D = rec.xform
		var scale: Vector3 = xf.basis.get_scale()
		# Far scenery and thin wires stay as regular meshes (wires would turn into thick beams).
		var is_wire: bool = rec.type == "cylinder" and minf(scale.x, scale.z) < 0.05 and scale.y > 0.3
		if xf.origin.z < -85.0 or is_wire or rec.kind == "asphalt" and scale.x > 100.0:
			far_parts.append(rec)
			continue
		# Flat road paint is a decal: it recolors the ground voxels instead of stacking on top.
		var decal: bool = scale.y < 0.05 and xf.origin.y < 0.05
		if rec.type == "capsule":
			scale.y *= 2.0
		var counts := Vector3i(maxi(1, ceili(scale.x / (voxel * 0.7))), maxi(1, ceili(scale.y / (voxel * 0.7))), maxi(1, ceili(scale.z / (voxel * 0.7))))
		var shell := Vector3(voxel / maxf(scale.x, 0.001), voxel / maxf(scale.y, 0.001), voxel / maxf(scale.z, 0.001))
		var unit_y := 2.0 if rec.type == "capsule" else 1.0
		for ix in counts.x:
			var u := (ix + 0.5) / counts.x - 0.5
			for iy in counts.y:
				var v := (iy + 0.5) / counts.y - 0.5
				for iz in counts.z:
					var w := (iz + 0.5) / counts.z - 0.5
					if not _inside(rec.type, u, v, w):
						continue
					# Keep only the outer shell; interiors are never seen.
					if rec.type == "box" and absf(u) < 0.5 - shell.x and absf(v) < 0.5 - shell.y and absf(w) < 0.5 - shell.z:
						continue
					var p: Vector3 = xf * Vector3(u, v * unit_y, w)
					if decal:
						p.y = -voxel * 0.5
					var key := Vector3i(floori(p.x / voxel), floori(p.y / voxel), floori(p.z / voxel))
					if decal or not cells.has(key):
						cells[key] = rec.color
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE * voxel
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = cube
	mm.instance_count = cells.size()
	var i := 0
	var jitter := RandomNumberGenerator.new()
	jitter.seed = 7
	for key in cells:
		var center := (Vector3(key) + Vector3.ONE * 0.5) * voxel
		mm.set_instance_transform(i, Transform3D(Basis(), center))
		var c: Color = cells[key]
		mm.set_instance_color(i, c * jitter.randf_range(0.9, 1.04))
		i += 1
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.85
	node.material_override = mat
	world.add_child(node)
	print("[showcase] voxels: %d" % cells.size())
	for rec in far_parts:
		var mi := MeshInstance3D.new()
		mi.mesh = _unit_mesh(rec.type)
		mi.transform = rec.xform
		mi.material_override = _realistic_material(rec)
		world.add_child(mi)


func _inside(type: String, u: float, v: float, w: float) -> bool:
	match type:
		"cylinder":
			return u * u + w * w <= 0.25
		"cone":
			var r := 0.5 * (0.5 - v)
			return u * u + w * w <= r * r
		"sphere":
			return u * u + v * v + w * w <= 0.25
		"capsule":
			var vy := v * 2.0
			var cy := clampf(vy, -0.5, 0.5)
			return u * u + (vy - cy) * (vy - cy) + w * w <= 0.25
	return true


# ======================================================================================
# Lighting and camera per style
# ======================================================================================

func _setup_lighting() -> void:
	var env := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-21, -48, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 140.0
	env.background_mode = Environment.BG_SKY
	match style:
		"cel":
			sky_mat.sky_top_color = Color("4f86c6")
			sky_mat.sky_horizon_color = Color("f6c99a")
			sky_mat.ground_horizon_color = Color("f6c99a")
			env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			env.ambient_light_color = Color("8f8cc6")
			env.ambient_light_energy = 0.75
			env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
			sun.light_color = Color("fff1dc")
			sun.light_energy = 0.85
		"painterly":
			sky_mat.sky_top_color = Color("7aa0d4")
			sky_mat.sky_horizon_color = Color("fbd3ae")
			sky_mat.ground_horizon_color = Color("fbd3ae")
			sky_mat.sky_curve = 0.25
			env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			env.ambient_light_color = Color("7d8fc8")
			env.ambient_light_energy = 0.85
			env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
			sun.light_color = Color("ffc792")
			sun.light_energy = 1.05
			sun.shadow_blur = 2.5
		"ps1":
			sky_mat.sky_top_color = Color("6c7fb0")
			sky_mat.sky_horizon_color = Color("c99a94")
			sky_mat.ground_horizon_color = Color("c99a94")
			env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			env.ambient_light_color = Color("8a8aa0")
			env.ambient_light_energy = 0.8
			env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
			sun.light_color = Color("ffe0c0")
			sun.light_energy = 0.9
			sun.shadow_enabled = false
		_:
			sky_mat.sky_top_color = Color("3e6fae")
			sky_mat.sky_horizon_color = Color("f2b98a")
			sky_mat.ground_horizon_color = Color("e7b48d")
			sky_mat.ground_bottom_color = Color("5b5a55")
			sky_mat.sun_angle_max = 20.0
			sky_mat.energy_multiplier = 1.1
			env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
			env.ambient_light_energy = 0.55
			env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
			env.tonemap_mode = Environment.TONE_MAPPER_AGX
			env.tonemap_exposure = 1.0
			env.ssao_enabled = true
			env.ssao_radius = 1.4
			env.ssao_intensity = 2.2
			env.ssil_enabled = style != "topdown"
			env.glow_enabled = true
			env.glow_intensity = 0.5
			env.glow_bloom = 0.04
			env.fog_enabled = true
			env.fog_light_color = Color("e9c4a6")
			env.fog_density = 0.0035
			env.fog_aerial_perspective = 0.7
			env.fog_sky_affect = 0.15
			env.adjustment_enabled = true
			env.adjustment_saturation = 1.12
			env.adjustment_contrast = 1.06
			sun.light_color = Color("ffcf9e")
			sun.light_energy = 2.4
			sun.shadow_blur = 1.4
			if style == "voxel":
				env.ssao_intensity = 3.0
	if style in ["cel", "painterly"]:
		sun.shadow_bias = 0.15
		sun.shadow_normal_bias = 2.5
	if style == "topdown":
		env.fog_enabled = false
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	world.add_child(sun)


func _setup_camera() -> void:
	camera = Camera3D.new()
	world.add_child(camera)
	if style == "topdown":
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = 34.0
		var target := Vector3(0, 0, -16)
		camera.position = target + Vector3(22, 62, 42)
		camera.look_at(target)
		camera.far = 300.0
	else:
		camera.fov = 62.0
		camera.position = Vector3(-2.2, 1.85, 7.5)
		camera.look_at(Vector3(3.0, 3.1, -28.0))
		camera.far = 600.0
	camera.make_current()
