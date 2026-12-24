extends Node3D
## A dog: at someone's heel on a leash, sitting down when they stop, or off by itself (an
## escaped one, core/random_events.gd). Five draws, near you only, and no body: like people
## it goes where it is told to.

const MeshBatcher := preload("res://core/mesh_batcher.gd")
const CityShapes := preload("res://core/city_shapes.gd")
const StreetKit := preload("res://core/street_kit.gd")
const Motion := preload("res://core/body_motion.gd")

const COATS := [["b07a45", "e8d3b0"], ["2b2623", "8a5a3c"], ["d9c8a6", "f4efe2"], ["6b4a33", "3a2a1f"]]
const VISIBLE_UP_TO := 55.0
const HIPS := 0.33  # how high the legs are hung (m)
const LEGS := [Vector3(-0.08, HIPS, -0.20), Vector3(0.08, HIPS, -0.20), Vector3(-0.08, HIPS, 0.20), Vector3(0.08, HIPS, 0.20)]
const FASTEST := 6.5
const SITS_AFTER := 1.5
const LEASH := 2.2

static var _meshes: Dictionary = {}

## Whose it is, or null.
var owner_of: Node3D
## Where it is going when it is nobody's just now (INF: it stays), and how fast (m/s).
var goal := Vector3.INF
var pace := 4.5
var speed := 0.0
var _body: MeshInstance3D
var _legs: Array[MeshInstance3D] = []
var _leash: MeshInstance3D
var _step := 0.0
var _still := 0.0
var _sat := 0.0


func setup(coat: int, whose: Node3D = null) -> void:
	owner_of = whose
	add_to_group("dog")
	_body = _part(["body", coat % COATS.size()])
	for at: Vector3 in LEGS:
		var leg := _part(["leg", coat % COATS.size()])
		leg.position = at
		_legs.append(leg)
	_leash = MeshInstance3D.new()
	_leash.mesh = _mesh(["leash", 0])
	_leash.top_level = true
	_leash.visible = false
	_leash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_leash.visibility_range_end = 25.0
	add_child(_leash)


func _part(what: Array) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = _mesh(what)
	part.visibility_range_end = VISIBLE_UP_TO
	add_child(part)
	return part


func _process(delta: float) -> void:
	if owner_of != null and not is_instance_valid(owner_of):
		queue_free()
		return
	if owner_of:
		visible = owner_of.visible
		if not visible:
			return
		var heel: Vector3 = owner_of.global_position + owner_of.global_transform.basis * Vector3(-0.62, 0.0, -0.15)
		var gap := _flat(global_position, heel)
		if gap > 12.0:
			global_position = heel  # (its owner was put somewhere else)
		_go(heel, clampf(gap * 3.0, 0.0, FASTEST) if gap > 0.12 else 0.0, delta)
		_hold_leash()
	else:
		_go(goal, pace if goal != Vector3.INF else 0.0, delta)
	_move_legs(delta)


func _go(to: Vector3, how_fast: float, delta: float) -> void:
	speed = move_toward(speed, how_fast, 14.0 * delta)
	if speed < 0.05 or to == Vector3.INF:
		return
	var way := Vector3(to.x - global_position.x, 0.0, to.z - global_position.z)
	var gap := way.length()
	if gap < 0.02:
		return
	global_position += way / gap * minf(speed * delta, gap)
	global_position.y = move_toward(global_position.y, to.y, 1.5 * delta)
	rotation.y = lerp_angle(rotation.y, atan2(-way.x, -way.z), minf(1.0, 9.0 * delta))


## Trotting: the legs go in pairs crosswise. Stopped for a while: it sits.
func _move_legs(delta: float) -> void:
	_still = 0.0 if speed > 0.1 else _still + delta
	_sat = move_toward(_sat, 1.0 if _still > SITS_AFTER else 0.0, 4.0 * delta)
	_step = fmod(_step + (1.2 + speed * 1.1) * delta, 1.0) if speed > 0.1 else 0.0
	var reach := minf(0.75, 0.25 + speed * 0.12) if speed > 0.1 else 0.0
	_body.rotation.x = 0.62 * _sat
	_body.position = Vector3(0.0, 0.012 * sin(_step * TAU * 2.0) - 0.05 * _sat, 0.06 * _sat)
	for i in 4:
		var swing := sin(_step * TAU + (0.0 if i == 0 or i == 3 else PI)) * reach
		_legs[i].rotation.x = swing + (-1.25 * _sat if i > 1 else 0.0)
		_legs[i].position = LEGS[i] + (Vector3(0.0, -0.22, 0.02) * _sat if i > 1 else Vector3(0.0, 0.0, 0.0))


func _hold_leash() -> void:
	var pelvis: Skeleton3D = owner_of._body._pelvis
	if pelvis == null or global_position.distance_to(owner_of.global_position) > LEASH:
		_leash.visible = false
		return
	_leash.visible = true
	var hand: Vector3 = pelvis.global_transform * (pelvis.get_bone_global_pose(pelvis.find_bone("forearm_l")) * Vector3(0, -Motion.PALM, 0))
	var collar := global_transform * Vector3(0.0, 0.47, -0.28)
	var along := hand - collar
	_leash.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, along.normalized())) * Basis.from_scale(Vector3(1.0, along.length(), 1.0)), collar)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func _mesh(what: Array) -> Mesh:
	if _meshes.has(what):
		return _meshes[what]
	var batch := MeshBatcher.new()
	var put := func(shape: Array, at: Transform3D, color: Color) -> void:
		batch.put(shape, at, color, "cloth")
	if what[0] == "leash":
		put.call(CityShapes.tube(PackedVector3Array([Vector3.ZERO, Vector3.UP]), PackedFloat32Array([0.007]), 4), Transform3D.IDENTITY, Color("a8323e"))
	else:
		var coat := Color(String(COATS[what[1]][0]))
		var pale := Color(String(COATS[what[1]][1]))
		if what[0] == "leg":
			put.call(CityShapes.tube(PackedVector3Array([Vector3(0, 0.06, 0), Vector3(0, -0.12, 0.015), Vector3(0, -0.28, 0)]), PackedFloat32Array([0.055, 0.036, 0.026]), 7, true), Transform3D.IDENTITY, coat)
			put.call(StreetKit.unit("bead"), StreetKit.sized(Vector3(0.065, 0.05, 0.095), Vector3(0, -0.302, -0.02)), pale)
		else:
			put.call(CityShapes.tube(PackedVector3Array([Vector3(0, 0.37, 0.31), Vector3(0, 0.385, 0.24), Vector3(0, 0.38, 0.05), Vector3(0, 0.375, -0.14), Vector3(0, 0.40, -0.25)]), PackedFloat32Array([0.05, 0.095, 0.095, 0.115, 0.08]), 10, true), Transform3D.IDENTITY, coat)
			put.call(CityShapes.tube(PackedVector3Array([Vector3(0, 0.40, -0.20), Vector3(0, 0.50, -0.31), Vector3(0, 0.56, -0.36)]), PackedFloat32Array([0.085, 0.06, 0.055]), 8, true), Transform3D.IDENTITY, coat)
			put.call(CityShapes.ball(9, 6), StreetKit.sized(Vector3(0.155, 0.15, 0.17), Vector3(0, 0.585, -0.38)), coat)
			put.call(CityShapes.tube(PackedVector3Array([Vector3(0, 0.57, -0.42), Vector3(0, 0.56, -0.52), Vector3(0, 0.56, -0.545)]), PackedFloat32Array([0.05, 0.036, 0.02]), 8, true), Transform3D.IDENTITY, pale)
			put.call(StreetKit.unit("bead"), StreetKit.sized(Vector3(0.03, 0.024, 0.02), Vector3(0, 0.578, -0.548)), Color("1a1512"))
			for side: float in [-1.0, 1.0]:
				put.call(CityShapes.ball(6, 4), StreetKit.sized(Vector3(0.03, 0.12, 0.075), Vector3(0.078 * side, 0.585, -0.355), Vector3(8, 0, 14 * side)), coat.darkened(0.25))
				put.call(StreetKit.unit("bead"), StreetKit.sized(Vector3(0.018, 0.02, 0.012), Vector3(0.038 * side, 0.612, -0.452)), Color("14100e"))
			put.call(CityShapes.tube(PackedVector3Array([Vector3(0, 0.40, 0.30), Vector3(0, 0.47, 0.40), Vector3(0, 0.58, 0.44)]), PackedFloat32Array([0.026, 0.02, 0.01]), 6, true), Transform3D.IDENTITY, coat)
			put.call(CityShapes.tube(PackedVector3Array([Vector3(0, 0.455, -0.295), Vector3(0, 0.475, -0.315)]), PackedFloat32Array([0.074, 0.072]), 10), Transform3D.IDENTITY, Color("a8323e"))
	_meshes[what] = batch.build().mesh
	return _meshes[what]
