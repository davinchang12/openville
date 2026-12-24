extends MultiMeshInstance3D
## Skid marks: rubber a sliding tyre leaves on the road. One node for the whole world, one
## draw: every mark is a dark strip in a MultiMesh, and when all MARKS are down the oldest
## is laid again somewhere new. A vehicle lays them only while its tyres slide (see
## Vehicle._skid), so driving normally costs nothing.

const MARKS := 512
## A strip sits this far above the road, clear of it but under anything standing on it.
const LIFT := 0.02
## Shorter than this, a strip is not worth laying (the tyre has hardly moved).
const SHORTEST := 0.05

## The next strip to lay (the oldest, once all are down).
var _next := 0
## How many have been laid since the world began (for tests).
var laid := 0


## The world's skid marks, made the first time anyone slides.
static func of(tree: SceneTree) -> Node:
	var found := tree.get_first_node_in_group("skid_marks")
	if found:
		return found
	var marks: MultiMeshInstance3D = load("res://core/skid_marks.gd").new()
	var root := tree.get_first_node_in_group("world_root")
	(root if root else tree.current_scene).add_child(marks)
	return marks


func _init() -> void:
	add_to_group("skid_marks")
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var strip := QuadMesh.new()
	strip.size = Vector2(1, 1)
	strip.orientation = PlaneMesh.FACE_Y
	var rubber := StandardMaterial3D.new()
	rubber.albedo_color = Color(0.02, 0.02, 0.02, 0.75)
	rubber.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rubber.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	strip.material = rubber
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = strip
	multimesh.instance_count = MARKS
	multimesh.visible_instance_count = 0


## A strip of rubber `width` m wide from `from` to `to` (points on the road).
func lay(from: Vector3, to: Vector3, width: float) -> void:
	var along := to - from
	var length := along.length()
	if length < SHORTEST or not along.is_finite():
		return
	var forward := along / length
	var side := Vector3.UP.cross(forward).normalized()
	if side == Vector3.ZERO:
		return  # (straight up or down: nothing to lay on)
	var up := forward.cross(side)
	var strip := Basis(side * width, up, forward * length)
	multimesh.set_instance_transform(_next, Transform3D(strip, (from + to) * 0.5 + Vector3.UP * LIFT))
	_next = (_next + 1) % MARKS
	laid += 1
	multimesh.visible_instance_count = mini(laid, MARKS)
