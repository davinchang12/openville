extends Skeleton3D
## An animal as it is seen: the skin of its kind (core/animal_mesh.gd) in one of its coats,
## bent as core/animal_motion.gd says. It is told what it does and how fast (`act`), and
## does the small things itself when someone is near enough to see them: the head follows
## what it looks at, the tail swings, an ear turns.

const Shape := preload("res://core/animal_mesh.gd")
const Motion := preload("res://core/animal_motion.gd")
const Limp := preload("res://core/limp_animal.gd")

## Seconds from one thing it does to the next.
const CHANGE := 0.28
## And for a long body without legs to go slack; and to have its legs under it again.
const SLACKENS := 0.9
const RISES := 0.5
const SHUT := Vector3.ONE * 0.001

static var _coats: Dictionary = {}
## No waiting for a skin to have its turn (tests, pictures).
static var at_once := false

var shape: Shape
var motion: Motion
var skin_node: MeshInstance3D
var doing := &"stand"
## Where it looks, from straight ahead (radians: left, up), and how hard the tail goes.
var looks := Vector2.ZERO
var wags := 0.0
## It falls (core/limp_animal.gd), or lies on something that may drive off.
var limp: Limp

var _share := 0.0
var _changing := 0.0
var _now: Array[Quaternion] = []
var _at := Vector3.ZERO
## The moment of a gait the bones are in (empty: between two).
var _shown: Array = []
var _open := true
var _look := Vector2.ZERO
var _time := 0.0
var _def: Dictionary
var _male := true
## The bones are as it came to lie.
var _slack := false
var _neck := -1
var _head := -1


func setup(def: Dictionary, male: bool, coat: int, seen_to: float) -> void:
	var body: Dictionary = def["body"]
	_def = def
	_male = male
	shape = Shape.of(def["id"], body, male)
	motion = Motion.of(def["id"], body, shape)
	modifier_callback_mode_process = MODIFIER_CALLBACK_MODE_PROCESS_MANUAL  # (as core/humanoid.gd's)
	for b in shape.names.size():
		add_bone(shape.names[b])
		var parent := shape.parents[b]
		if parent >= 0:
			set_bone_parent(b, parent)
		var from := shape.at[b] - (shape.at[parent] if parent >= 0 else Vector3.ZERO)
		set_bone_rest(b, Transform3D(Basis.IDENTITY, from))
		set_bone_pose_position(b, from)
		_now.append(Quaternion.IDENTITY)
	_at = shape.at[0]
	_neck = shape.bone(&"neck")
	_head = shape.bone(&"head")
	skin_node = MeshInstance3D.new()
	skin_node.material_override = material(def, coat)
	skin_node.visibility_range_end = seen_to
	var room := maxf(shape.length, shape.height) * (1.6 if shape.wings.is_empty() else 2.6)
	skin_node.custom_aabb = AABB(Vector3.ONE * -room, Vector3.ONE * room * 2.0)
	add_child(skin_node)
	skin_node.skeleton = NodePath("..")
	_spread_wings(false)
	if at_once:
		shape.finish()
	else:
		shape.hurry()
	_wear()


## Every kind's skin, to be made in this order (core/made_ready.gd).
static func order(kinds: Array) -> void:
	for def: Dictionary in kinds:
		for male: bool in [true, false]:
			Shape.of(def["id"], def["body"], male)


## Is there a skin for both sexes of it?
static func made(def: Dictionary) -> bool:
	return at_once or Shape.of(def["id"], def["body"], true).mesh != null and Shape.of(def["id"], def["body"], false).mesh != null


## True once there is something to see.
func _wear() -> bool:
	if skin_node.mesh:
		return true
	if shape.mesh == null:
		return false
	skin_node.skin = shape.skin
	skin_node.mesh = shape.mesh
	return true


static func material(def: Dictionary, coat: int) -> ShaderMaterial:
	var coats: Array = def["coats"]
	var key := "%s %d" % [def["id"], coat % coats.size()]
	if _coats.has(key):
		return _coats[key]
	var look: Dictionary = coats[coat % coats.size()]
	var body: Dictionary = def["body"]
	var made := ShaderMaterial.new()
	made.shader = preload("res://core/animal.gdshader")
	var palette := PackedVector3Array()
	for name_of: String in Shape.COLORS:
		palette.append(_light(look.get(name_of, look["coat"])))
	made.set_shader_parameter(&"palette", palette)
	if look.has("hood"):
		var h: Array = body["hood"]
		made.set_shader_parameter(&"hood_color", _light(look["hood"]))
		made.set_shader_parameter(&"hood", Vector4(h[0], h[1], h[2], h[3]))
	if look.has("pattern"):
		made.set_shader_parameter(&"pattern", 1 + ["patches", "stripes", "bands", "rings", "saddles"].find(look["pattern"]))
		made.set_shader_parameter(&"mark_color", _light(look["mark"]))
		made.set_shader_parameter(&"marks", float(body["marks"]))
		made.set_shader_parameter(&"marks_from", float(body.get("marks_from", 0.0)))
		made.set_shader_parameter(&"tail_from", float(body.get("tail_from", 0.0)))
	var e: Array = body["eye"]
	made.set_shader_parameter(&"eye", Vector4(e[0], e[1], e[2], e[3]))
	made.set_shader_parameter(&"fur", float(def.get("fur", 0.0)))
	_coats[key] = made
	return made


static func _light(hex: String) -> Vector3:
	var c := Color(hex).srgb_to_linear()
	return Vector3(c.r, c.g, c.b)


# --- Moving ----------------------------------------------------------------------------------

## One step of time of doing `what` at `speed` (m/s, on an animal of size 1). `close`: near
## enough for the small things.
func act(what: StringName, speed: float, delta: float, close := true) -> void:
	if not _wear() or (_slack and what == &"down"):
		return
	if what != doing:
		doing = what
		_changing = RISES if _slack else CHANGE
		if _slackens():
			_share = 0.0
		_slack = false
		_now = _now.duplicate()  # (it was the table's own)
		_spread_wings(what == &"fly" or what == &"glide")
	if _slackens():
		# (Only once it is out of what it did: joints half way there roll each by another turn, and it
		# would leave the ground.)
		if _changing <= 0.0:
			_share = minf(_share + delta / SLACKENS, 0.999)
	elif what == &"fly":
		_share = fposmod(_share + delta * motion.beats, 1.0)
	else:
		_share = fposmod(_share + speed * delta / motion.stride(what), 1.0)
	var moment := motion.moment(what, _share)
	var turns: Array[Quaternion] = moment[1]
	if _changing > 0.0:
		_shown = []
		var part := minf(1.0, delta / _changing)
		_changing -= delta
		_at = _at.lerp(moment[0], part)
		for b in turns.size():
			_now[b] = _now[b].slerp(turns[b], part)
		_pose()
	elif not is_same(moment, _shown):  # (Most stand, graze or lie: there is nothing to do.)
		_shown = moment
		_at = moment[0]
		_now = turns
		_pose()
	if close and what != &"down":
		_small_things(delta)


## Something without legs lets go bit by bit, from the head back, and stays on the ground for it.
func _slackens() -> bool:
	return doing == &"down" and not shape.spine.is_empty()


# --- Falling ---------------------------------------------------------------------------------

## Nothing holds it up from here on: it goes at `going` (m/s) out of the pose it is in. `how`: one of
## Limp.TONE; `own`: which of all animals it is (0 to 1). False: it is too small to see from here, too
## many are falling as it is, or it has nothing that could fall; then the pose has to show it.
func fall(going: Vector3, how: StringName, own: float, land: Node) -> bool:
	if skin_node.mesh == null or not is_inside_tree() or not shape.spine.is_empty():
		return false
	var gap := _seen_at()
	if not Limp.room_for_a_beast(gap):
		return false
	limp = Limp.new()
	limp.begin(self, Limp.plan_of(shape, _def, _male, _open), going, how, own, gap, land)
	doing = &"down"
	_changing = 0.0
	_shown = []
	_slack = true
	return true


func falls() -> bool:
	return limp != null and not limp.rests


## Is it as it fell, whether or not it lies still yet?
func lies_loose() -> bool:
	return _slack


## How far off the camera it is, as large as it is seen through it: a rifle's glass brings it near (m).
func _seen_at() -> float:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return 0.0
	return camera.global_position.distance_to(global_position) * tan(deg_to_rad(camera.fov * 0.5)) / tan(deg_to_rad(35.0))


## On by so much time (s). Whoever has this body goes after it, and then calls `lie_so`.
func fall_on(delta: float) -> void:
	limp.fall_on(delta, _seen_at())


## The bones as it has fallen so far.
func lie_so() -> void:
	var turns: Array[Quaternion] = []
	_at = limp.bend(global_transform, turns)
	_now = turns
	_pose()


## No more of falling: as it lies, or as the pose has it if it does not lie yet.
func let_be() -> void:
	if limp.down_for < 0.3:
		_slack = false
		doing = &"stand"  # (from here to "down" as from any other)
	limp = null


func _pose() -> void:
	set_bone_pose_position(0, _at)
	for b in _now.size():
		set_bone_pose_rotation(b, _now[b])


func _small_things(delta: float) -> void:
	_time += delta
	_look = _look.lerp(looks, minf(1.0, 6.0 * delta))
	if _head > 0 and _look.length_squared() > 0.0004:
		if _neck > 0:
			set_bone_pose_rotation(_neck, Quaternion(Vector3.UP, _look.x * 0.5) * _now[_neck])
			set_bone_pose_rotation(_head, Quaternion(Vector3.UP, _look.x * 0.5) * Quaternion(Vector3.RIGHT, _look.y) * _now[_head])
		else:
			set_bone_pose_rotation(_head, Quaternion(Vector3.UP, _look.x) * _now[_head])
	if wags > 0.0:
		for k in shape.tail.size():
			var b := shape.tail[k]
			set_bone_pose_rotation(b, Quaternion(Vector3.UP, wags * 0.45 * sin(_time * (3.0 + 11.0 * wags) - k * 0.7)) * _now[b])
	# Now one ear, now the other.
	for k in shape.ears.size():
		var turn := maxf(0.0, sin(_time * 1.7 + k * 2.4)) * maxf(0.0, sin(_time * 0.43 + k * 1.3))
		if turn > 0.35:
			set_bone_pose_rotation(shape.ears[k], Quaternion(Vector3.UP, (turn - 0.35) * 1.3 * (1.0 if k else -1.0)) * _now[shape.ears[k]])


## Folded wings are a part of their own: one or the other is pressed to nothing.
func _spread_wings(open: bool) -> void:
	if open == _open:
		return
	_open = open
	for wing in shape.wings:
		set_bone_pose_scale(wing["bones"][0], Vector3.ONE if open else SHUT)
		set_bone_pose_scale(wing["folded"], SHUT if open else Vector3.ONE)


## A place on a bone, in the world.
func place(bone_of: int, at: Vector3) -> Vector3:
	return global_transform * (get_bone_global_pose(bone_of) * (at - shape.at[bone_of]))


func mouth() -> Vector3:
	return place(_head, shape.mouth)


## Only the head and the neck of it, coming out of a wall at this node: a trophy. (The rest
## is drawn together to a point behind it.)
func mount() -> void:
	var from := _neck if _neck > 0 else _head
	set_bone_pose_position(0, Vector3.ZERO)
	set_bone_pose_scale(0, SHUT)
	set_bone_pose_scale(from, Vector3.ONE / SHUT.x)
