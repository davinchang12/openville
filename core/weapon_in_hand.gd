extends RefCounted
## The weapons on someone's body (core/humanoid.gd): the one in their right hand and the ones
## they wear at the belt and across the back, where everyone sees them. Yours and anyone's:
## core/gunplay.gd and core/gunman.gd both hold theirs with this.
##
## Lowered, the barrel hangs along the forearm. Raised (`aim`), the arms do what the
## weapon's "hold" asks for and the barrel points exactly along the aim, however the arms
## and the walk move under it.

const Body := preload("res://core/body_mesh.gd")
const Motion := preload("res://core/body_motion.gd")

## Further off than this nobody can tell a weapon from a hand (m).
const SEEN := 60.0
const PALM := Vector3(0.0, -Motion.PALM, 0.0)
## Along a limb that hangs: the barrel down it, the sights to the front.
const HANGING := Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0))
## Where each way of carrying has room on a body: [bone, where, which way the barrel points,
## which way its right side], the first for the first of them.
const WORN := {
	"sidearm": [[Body.HIPS, Vector3(0.185, 0.03, 0.02), Vector3(0.06, -1, 0), Vector3.RIGHT], [Body.HIPS, Vector3(-0.185, 0.03, 0.02), Vector3(-0.06, -1, 0), Vector3.RIGHT]],
	"long": [[Body.SPINE, Vector3(0.03, 0.2, 0.17), Vector3(-0.53, -0.85, 0), Vector3.BACK], [Body.SPINE, Vector3(-0.03, 0.2, 0.205), Vector3(0.53, -0.85, 0), Vector3.FORWARD]],
	"melee": [[Body.SPINE, Vector3(0.1, 0.38, 0.17), Vector3(-0.25, -0.97, 0), Vector3.BACK]],
	"thrown": [[Body.HIPS, Vector3(0.1, 0.06, 0.15), Vector3.FORWARD, Vector3.RIGHT], [Body.HIPS, Vector3(-0.1, 0.06, 0.15), Vector3.FORWARD, Vector3.RIGHT]],
}
## A shot's kick in the hand: back (m) and up (radians), gone again in KICK_SECONDS.
const KICK := Vector2(0.035, 0.09)
const KICK_SECONDS := 0.12

var body: Node3D
## What is in the hand ("": nothing).
var held := ""
var raised := false

var _bones: Skeleton3D
var _grip: BoneAttachment3D
var _weapon: Node3D
var _way := Vector3.FORWARD
var _kick := 0.0
var _worn: Array[Node3D] = []
var _wears: Array[String] = []


## `p_body` is a Humanoid that is in the scene.
func _init(p_body: Node3D) -> void:
	body = p_body
	_bones = body._pelvis


func hold(id: String) -> void:
	if id == held:
		return
	held = id
	if raised:
		lower()
	if _weapon:
		_weapon.free()
		_weapon = null
	if id == "":
		return
	if _grip == null:
		_grip = _hung_on(Body.FORE_R)
	_weapon = model_of(id)
	_weapon.transform = Transform3D(HANGING, PALM)
	_grip.add_child(_weapon)


## Worn on the body: weapons by id, each where its "carry" has room.
func wear(ids: Array[String]) -> void:
	if ids == _wears:
		return
	_wears = ids.duplicate()
	for one in _worn:
		one.free()
	_worn.clear()
	var taken := {}
	for id in ids:
		var carry := String(Content.weapons[id]["carry"])
		var nth := int(taken.get(carry, 0))
		taken[carry] = nth + 1
		if nth >= WORN[carry].size():
			continue
		var place: Array = WORN[carry][nth]
		var strap := _hung_on(place[0])
		var weapon := model_of(id)
		var back: Vector3 = -(place[2] as Vector3).normalized()
		var right := (place[3] as Vector3).slide(back).normalized()
		weapon.transform = Transform3D(Basis(right, back.cross(right), back), place[1])
		strap.add_child(weapon)
		_worn.append(strap)


func _hung_on(bone: int) -> BoneAttachment3D:
	var strap := BoneAttachment3D.new()
	strap.bone_name = Body.NAMES[bone]
	_bones.add_child(strap)
	return strap


## A weapon's model for close by: no shadow of its own, and gone where nobody can see it.
static func model_of(id: String) -> Node3D:
	var model: Node3D = Content.build_model(Content.weapons[id].get("model", {}))
	for part in model.get_children():
		if part is GeometryInstance3D:
			if part.visibility_range_begin > 0.0:
				part.queue_free()  # (what stands in for a vehicle from afar)
				continue
			part.visibility_range_end = SEEN
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return model


# --- Raised ------------------------------------------------------------------------------

## Raises it along `way` (one long, in the world). Each step while it is up, before the
## body is animated; the body has to face that way already.
func aim(way: Vector3) -> void:
	_way = way
	raised = true
	var pose := "aim_" + String(Content.weapons.get(held, {}).get("hold", "one"))
	body.aim_pitch = asin(clampf(way.y, -1.0, 1.0))
	if body.pose != pose:
		body.set_pose(pose)


func lower() -> void:
	raised = false
	body.heading = 0.0
	if _weapon:
		_weapon.transform = Transform3D(HANGING, PALM)
	if String(body.pose).begins_with("aim_"):
		body.set_pose("stand")


func kick() -> void:
	_kick = 1.0


## After the body has been animated: the barrel along the aim.
func follow(delta: float) -> void:
	if _weapon == null or not raised:
		return
	_kick = maxf(0.0, _kick - delta / KICK_SECONDS)
	var arm := _forearm()
	_weapon.transform = arm.affine_inverse() * Transform3D(_along(), arm * PALM + _along() * Vector3(0, 0, KICK.x * _kick))


func _along() -> Basis:
	if Content.weapons.get(held, {}).get("hold", "") == "throw":
		return HANGING.rotated(Vector3.RIGHT, PI).rotated(Vector3.UP, atan2(-_way.x, -_way.z))  # (its neck up)
	return Basis.looking_at(_way, Vector3.UP if absf(_way.y) < 0.98 else Vector3.BACK) * Basis(Vector3.RIGHT, KICK.y * _kick)


func _forearm() -> Transform3D:
	return _bones.global_transform * _bones.get_bone_global_pose(Body.FORE_R)


## Where the shots leave it.
func muzzle() -> Vector3:
	var out := Content.vec3(Content.weapons.get(held, {}).get("muzzle", [0, 0.05, -0.2]))
	var arm := _forearm()
	return arm * PALM + (_along() * out if raised else arm.basis * HANGING * out)
