extends Node3D
## What a shot leaves behind: the hole where it went in and the case that jumped out of the
## weapon. Two draws for all there are, wherever they are: the oldest makes room for the
## newest (core/shots.gd asks for them).

const HOLES := 72
const SHELLS := 24
## Only what someone could see is made: this near the camera (m).
const SEEN := 45.0
const SHELLS_SEEN := 14.0
const SHELL_LIES := 5.0
const GRAVITY := 9.8
const EVERYWHERE := AABB(Vector3(-4000, -200, -4000), Vector3(8000, 800, 8000))
## A case: its colour, and how long and thick it is (m), by the rounds it is of. (Of what has
## a drum, or lobs, none jumps out.)
const CASES := {"light": [Color(0.86, 0.66, 0.28), Vector2(0.021, 0.011)], "rifle": [Color(0.84, 0.62, 0.26), Vector2(0.044, 0.011)], "shell": [Color(0.66, 0.12, 0.09), Vector2(0.062, 0.021)]}

var holes: MultiMesh
var shells: MultiMesh
var made := 0  # holes, ever
var _hole := 0
var _shell := 0
var _at := PackedVector3Array()
var _going := PackedVector3Array()
var _floor := PackedFloat32Array()
var _left := PackedFloat32Array()
var _long := PackedVector2Array()


func _ready() -> void:
	top_level = true
	var dent := QuadMesh.new()
	dent.size = Vector2.ONE
	var look := StandardMaterial3D.new()
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.vertex_color_use_as_albedo = true
	look.roughness = 1.0
	look.albedo_texture = _dent()
	dent.material = look
	holes = _many(dent, HOLES)
	var case := CylinderMesh.new()
	case.top_radius = 0.5
	case.bottom_radius = 0.5
	case.height = 1.0
	case.radial_segments = 6
	case.rings = 1
	var brass := StandardMaterial3D.new()
	brass.vertex_color_use_as_albedo = true
	brass.metallic = 0.6
	brass.roughness = 0.35
	case.material = brass
	shells = _many(case, SHELLS)
	for i in SHELLS:
		_at.append(Vector3.ZERO)
		_going.append(Vector3.ZERO)
		_floor.append(0.0)
		_left.append(0.0)
		_long.append(Vector2.ONE)
	set_process(false)


func _many(mesh: Mesh, count: int) -> MultiMesh:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = mesh
	many.instance_count = count
	many.custom_aabb = EVERYWHERE
	for i in count:
		many.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, -150, 0)))
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	add_child(node)
	return many


## Black in the middle, a pale broken rim round it, nothing beyond.
static func _dent() -> Texture2D:
	var fade := Gradient.new()
	fade.set_color(0, Color(0.03, 0.03, 0.03, 1.0))
	fade.set_color(1, Color(0.8, 0.78, 0.74, 0.0))
	fade.add_point(0.26, Color(0.05, 0.05, 0.05, 0.95))
	fade.add_point(0.36, Color(0.95, 0.93, 0.9, 0.85))
	fade.add_point(0.62, Color(0.86, 0.84, 0.8, 0.4))
	var out := GradientTexture2D.new()
	out.gradient = fade
	out.width = 32
	out.height = 32
	out.fill = GradientTexture2D.FILL_RADIAL
	out.fill_from = Vector2(0.5, 0.5)
	out.fill_to = Vector2(1.0, 0.5)
	return out


func _near(where: Vector3, metres: float) -> bool:
	var camera := get_viewport().get_camera_3d()
	return camera != null and camera.global_position.distance_to(where) < metres


## A hole in what does not move: a wall, the road, the ground.
func hole(surface: StringName, where: Vector3, normal: Vector3) -> void:
	if not surface in [&"stone", &"earth", &"wood"] or not _near(where, SEEN):
		return
	made += 1
	var size := 0.14 if surface == &"earth" else 0.085
	var flat := Basis.looking_at(-normal, Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT)
	flat = flat * Basis(Vector3.BACK, made * 2.4) * Basis.from_scale(Vector3(size, size * (0.8 + 0.4 * fposmod(made * 0.618, 1.0)), 1.0))
	holes.set_instance_transform(_hole, Transform3D(flat, where + normal * 0.012))
	holes.set_instance_color(_hole, Color(0.9, 0.88, 0.84) if surface == &"stone" else Color(0.72, 0.56, 0.36) if surface == &"wood" else Color(0.34, 0.26, 0.17))
	_hole = (_hole + 1) % HOLES
	(get_child(0) as MultiMeshInstance3D).visible = true


## A case out of the weapon's side, down to whatever `by` stands on.
func shell(by: Node3D, def: Dictionary, muzzle: Vector3, way: Vector3) -> void:
	if not CASES.has(def.get("ammo", "")) or not _near(muzzle, SHELLS_SEEN):
		return
	var case: Array = CASES[def["ammo"]]
	var aside := way.cross(Vector3.UP).normalized()
	_at[_shell] = muzzle - way * (absf(float(def["muzzle"][2])) * 0.85) + aside * 0.03
	_going[_shell] = aside * (1.7 + 0.5 * fposmod(_shell * 0.618, 1.0)) + Vector3.UP * 1.9 - way * 0.4
	_floor[_shell] = by.global_position.y + 0.012
	_left[_shell] = SHELL_LIES
	_long[_shell] = case[1]
	shells.set_instance_color(_shell, case[0])
	_shell = (_shell + 1) % SHELLS
	(get_child(1) as MultiMeshInstance3D).visible = true
	set_process(true)


func _process(delta: float) -> void:
	var any := false
	for i in SHELLS:
		if _left[i] <= 0.0:
			continue
		_left[i] -= delta
		any = true
		var size := Vector3(_long[i].y, _long[i].x, _long[i].y)
		if _left[i] <= 0.0:
			size = Vector3.ONE * 0.0001
		var spin := Basis.IDENTITY
		if _at[i].y > _floor[i]:
			var goes := _going[i] + Vector3.DOWN * GRAVITY * delta
			var at := _at[i] + goes * delta
			spin = Basis.from_euler(Vector3(_left[i] * 19.0, i, _left[i] * 13.0))
			if at.y <= _floor[i]:
				# (It hops once, and lies.)
				var hops := goes.y < -1.2
				at.y = _floor[i] + (0.001 if hops else 0.0)
				goes = goes * Vector3(0.5, -0.3, 0.5)
			_going[i] = goes
			_at[i] = at
		else:
			spin = Basis.from_euler(Vector3(PI * 0.5, i * 1.3, 0.0))
		shells.set_instance_transform(i, Transform3D(spin * Basis.from_scale(size), _at[i]))
	if not any:
		(get_child(1) as MultiMeshInstance3D).visible = false
		set_process(false)
