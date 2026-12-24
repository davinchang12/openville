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
const Attachments := preload("res://core/attachments.gd")

## Further off than this nobody can tell a weapon from a hand (m).
const SEEN := 60.0
## How far a hand is closed round one.
const GRIP := 0.9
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
## A light under the barrel shines this far apart to its sides (degrees), and is only lit once
## it is this dark (Materials.night).
const BEAM := 24.0
const DARK := 0.35
## A shot's kick in the hand: back (m) and up (radians), gone again in KICK_SECONDS.
const KICK := Vector2(0.035, 0.09)
const KICK_SECONDS := 0.12
## How a weapon is held while it is loaded: seen from the body.
static var _tipped := Basis.from_euler(Vector3(deg_to_rad(35.0), deg_to_rad(20.0), 0.0))

var body: Node3D
## What is in the hand ("": nothing).
var held := ""
var raised := false
## Which hand it is in: 0 the left one, 1 the right one.
var arm := 1
## Held out of a seat (`reach_out`), not on their feet.
var seated := false

var _bones: Skeleton3D
var _grip: BoneAttachment3D
var _weapon: Node3D
var _way := Vector3.FORWARD
var _kick := 0.0
var _worn: Array[Node3D] = []
var _wears: Array = []
var _def: Dictionary = {}
var _held_key := ""
var _lamp: SpotLight3D
var _reloads := false


## `p_body` is a Humanoid that is in the scene.
func _init(p_body: Node3D) -> void:
	body = p_body
	_bones = body._pelvis


## `fitted`: what is on it (core/attachments.gd).
func hold(id: String, fitted: Array[String] = []) -> void:
	var key := id + " " + " ".join(fitted)
	if key == _held_key:
		return
	reload(false)
	_held_key = key
	held = id
	_def = Attachments.on(id, fitted)
	body.grip(arm, GRIP if id != "" else 0.0)
	if raised:
		lower()
	_lamp = null
	if _weapon:
		_weapon.free()
		_weapon = null
	if id == "":
		return
	if _grip == null:
		_grip = _hung_on(Body.FORE_L + arm)
	_weapon = model_of(id, fitted)
	_weapon.transform = Transform3D(HANGING, Motion.grasp(arm))
	_grip.add_child(_weapon)
	if _def.has("lamp"):
		_lamp = SpotLight3D.new()
		_lamp.spot_range = float(_def["lamp"])
		_lamp.spot_angle = BEAM
		_lamp.light_energy = 3.0
		_lamp.light_color = Color(1.0, 0.96, 0.88)
		_lamp.visible = false
		_lamp.position = Content.vec3(_def["muzzle"])
		_weapon.add_child(_lamp)


## Into the other hand.
func _change_hands(to: int) -> void:
	if to == arm:
		return
	body.grip(arm, 0.0)
	arm = to
	body.grip(arm, GRIP if held != "" else 0.0)
	if _grip:
		_grip.bone_name = Body.NAMES[Body.FORE_L + arm]


## Worn on the body: weapons by id, each where its "carry" has room.
## `fitted`: what is on each of them, in the same order.
func wear(ids: Array[String], fitted: Array = []) -> void:
	if [ids, fitted] == _wears:
		return
	_wears = [ids.duplicate(), fitted.duplicate(true)]
	for one in _worn:
		one.free()
	_worn.clear()
	var taken := {}
	for i in ids.size():
		var id := ids[i]
		var on: Array[String] = []
		on.assign(fitted[i] if i < fitted.size() else [])
		var carry := String(Content.weapons[id]["carry"])
		var nth := int(taken.get(carry, 0))
		taken[carry] = nth + 1
		if nth >= WORN[carry].size():
			continue
		var place: Array = WORN[carry][nth]
		var strap := _hung_on(place[0])
		var weapon := model_of(id, on)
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
static func model_of(id: String, fitted: Array[String] = []) -> Node3D:
	var model: Node3D = Content.build_model(Attachments.on(id, fitted).get("model", {}))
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
	_reloads = false
	seated = false
	_change_hands(1)
	var pose := "aim_" + String(_def.get("hold", "one"))
	body.aim_pitch = asin(clampf(way.y, -1.0, 1.0))
	if body.pose != pose:
		body.set_pose(pose)


## Out of a seat: that hand at `palm` (in the world) with the weapon in it along `way`, the
## body sitting as it sits. Each step while it is up.
func reach_out(way: Vector3, p_arm: int, palm: Vector3) -> void:
	_way = way
	raised = true
	seated = true
	if p_arm != arm and _weapon:
		body.rest_arms()
	_change_hands(p_arm)
	body.stretch(arm, palm, way)


## The magazine out and another in, or one round after the other: for as long as it takes
## (core/weapon.gd counts), the hands do what the weapon asks for. Not out of a seat: there
## it is done in the lap.
func reload(on: bool) -> void:
	if on == _reloads or _weapon == null:
		return
	_reloads = on
	if on:
		if raised:
			lower()
		body.set_pose(_reload_pose())
		_reloads = true
	elif String(body.pose).begins_with("reload_"):
		body.set_pose("stand")
		_weapon.transform = Transform3D(HANGING, Motion.grasp(arm))


func _reload_pose() -> String:
	match String(_def.get("class", "")):
		"pistol":
			return "reload_one"
		"shotgun", "launcher":
			return "reload_rounds"
	return "reload_two"


func lower() -> void:
	raised = false
	if _lamp:
		_lamp.visible = false
	if seated:
		seated = false
		body.rest_arms()
		_change_hands(1)
	body.heading = 0.0
	if _weapon:
		_weapon.transform = Transform3D(HANGING, Motion.grasp(arm))
	if String(body.pose).begins_with("aim_"):
		body.set_pose("stand")


func kick() -> void:
	_kick = 1.0


## After the body has been animated: the barrel along the aim.
func follow(delta: float) -> void:
	if _weapon == null:
		return
	if _reloads and String(body.pose).begins_with("reload_"):
		# (Before the chest, its nose up and to the left, where the other hand can get at it.)
		var hand := _forearm()
		_weapon.transform = hand.affine_inverse() * Transform3D(body.global_basis.orthonormalized() * _tipped, hand * Motion.grasp(arm))
		return
	if not raised:
		return
	if _lamp:
		_lamp.visible = Materials.night > DARK
	_kick = maxf(0.0, _kick - delta / KICK_SECONDS)
	var hand := _forearm()
	_weapon.transform = hand.affine_inverse() * Transform3D(_along(), hand * Motion.grasp(arm) + _along() * Vector3(0, 0, KICK.x * _kick))


func _along() -> Basis:
	if _def.get("hold", "") == "throw":
		return HANGING.rotated(Vector3.RIGHT, PI).rotated(Vector3.UP, atan2(-_way.x, -_way.z))  # (its neck up)
	return Basis.looking_at(_way, Vector3.UP if absf(_way.y) < 0.98 else Vector3.BACK) * Basis(Vector3.RIGHT, KICK.y * _kick)


func _forearm() -> Transform3D:
	return _bones.global_transform * _bones.get_bone_global_pose(Body.FORE_L + arm)


## Where the shots leave it.
func muzzle() -> Vector3:
	var out := Content.vec3(_def.get("muzzle", [0, 0.05, -0.2]))
	var hand := _forearm()
	return hand * Motion.grasp(arm) + (_along() * out if raised else hand.basis * HANGING * out)
