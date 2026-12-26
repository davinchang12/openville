extends "res://core/animal.gd"
## A dog that belongs to someone: at their heel on a lead, sitting down when they stop, or
## off by itself (an escaped one, core/random_events.gd). The same animal as the ones that
## live on the street (core/animal.gd), but it goes where it is told to, and by itself: it is
## not one of those core/wildlife.gd brings and takes in. It barks at whoever it does not
## trust, and never runs from them.

const CityShapes := preload("res://core/city_shapes.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")
const Motion := preload("res://core/body_motion.gd")

const VISIBLE_UP_TO := 55.0
const HEEL := Vector3(-0.62, 0.0, -0.15)
const FASTEST := 6.5
const SITS_AFTER := 1.5
## How long the lead is, and how far off it is still worth drawing (m).
const LEAD := 2.2
const LEAD_SEEN := 25.0

static var _lead_mesh: Mesh

## Whose it is, or null.
var owner_of: Node3D:
	set(whose):
		owner_of = whose
		_owned = whose != null
## (An owner who is gone is equal to null, and so to never having had one.)
var _owned := false
## Where it is going when it is nobody's just now (INF: it stays), and how fast (m/s).
var goal := Vector3.INF
var pace := 4.5
var _lead: MeshInstance3D
var _still := 0.0


func setup(coat: int, whose: Node3D = null) -> void:
	be(Content.kinds("animals")["base.dog"], coat, coat % 3 != 0)
	owner_of = whose
	add_to_group("dog")
	_lead = MeshInstance3D.new()
	_lead.mesh = _a_lead()
	_lead.top_level = true
	_lead.visible = false
	_lead.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lead.visibility_range_end = LEAD_SEEN
	add_child(_lead)


func _process(delta: float) -> void:
	if _owned and not is_instance_valid(owner_of):
		queue_free()
		return
	_lead.visible = false
	if owner_of:
		visible = owner_of.visible
		if not visible:
			return
	if state == &"down" or state == &"thrown":
		step(delta, true)
		return
	if owner_of:
		var heel: Vector3 = owner_of.global_position + owner_of.global_transform.basis * HEEL
		var gap := _flat(global_position, heel)
		if gap > 12.0:
			global_position = heel  # (its owner was put somewhere else)
		_walk(heel, clampf(gap * 3.0, 0.0, FASTEST) if gap > 0.12 else 0.0, delta)
	else:
		_walk(goal, pace if goal != Vector3.INF else 0.0, delta)
	_think -= delta
	if _think <= 0.0:
		_think = THINKS
		_on_road = wildlife.on_road(global_position)
		if not _watches() and state != &"about":
			_settle_down()
	_still = 0.0 if speed > 0.1 else _still + delta
	_in_state += delta
	_doing = &"sit" if _still > SITS_AFTER else &"stand"
	var off := _flat(global_position, world.player.global_position)
	# (Pleased with whoever comes by, but for those it does not trust.)
	body.wags = 0.0 if state == &"alert" else 0.8 if off < 5.0 else 0.25
	if off < VISIBLE_UP_TO * 1.5:
		_show(delta, off < 20.0)
	if owner_of and off < LEAD_SEEN * 1.5:
		_hold_lead()


func _walk(to: Vector3, how_fast: float, delta: float) -> void:
	speed = move_toward(speed, how_fast, 14.0 * delta)
	velocity = Vector3.ZERO
	if speed < 0.05 or to == Vector3.INF:
		return
	var way := (to - global_position) * Vector3(1, 0, 1)
	var gap := way.length()
	if gap < 0.02:
		return
	velocity = way / gap * speed
	way = Trunks.past(global_position, way / gap * minf(speed * delta, gap), 0.2, gap, get_instance_id())
	global_position += way
	global_position.y = move_toward(global_position.y, to.y, 1.5 * delta)
	_heading = lerp_angle(_heading, atan2(-way.x, -way.z), minf(1.0, 9.0 * delta))
	rotation = Vector3(0.0, _heading, 0.0)


## (It has someone to stand by.)
func startle(_where: Vector3, _tell := true) -> void:
	pass


## From the hand to the collar.
func _hold_lead() -> void:
	var pelvis: Skeleton3D = owner_of._body._pelvis
	if pelvis == null or global_position.distance_to(owner_of.global_position) > LEAD:
		return
	_lead.visible = true
	var hand: Vector3 = pelvis.global_transform * (pelvis.get_bone_global_pose(pelvis.find_bone("forearm_l")) * Vector3(0, -Motion.PALM, 0))
	var from := collar()
	var along := hand - from
	_lead.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, along.normalized())) * Basis.from_scale(Vector3(1.0, along.length(), 1.0)), from)


static func _a_lead() -> Mesh:
	if _lead_mesh == null:
		var batch := MeshBatcher.new()
		batch.put(CityShapes.tube(PackedVector3Array([Vector3.ZERO, Vector3.UP]), PackedFloat32Array([0.007]), 4), Transform3D.IDENTITY, Color("a8323e"), "cloth")
		_lead_mesh = batch.build().mesh
	return _lead_mesh
