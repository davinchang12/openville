extends RigidBody3D
## A street prop a car can knock over: a bin or a sign post. It stands still (frozen) and
## solid like anything else until a vehicle hits it, then tumbles with the hit and settles.
## Walking into it just bumps you; only vehicles knock it loose. Once knocked, it is debris
## (layer 16) that only collides with the ground.

const KINDS := {
	"bin": {"mass": 25.0},
	"sign": {"mass": 15.0},
}

var kind := "bin"
var knocked := false


func setup(p_kind: String, pos: Vector3, yaw: float) -> void:
	kind = p_kind
	name = kind.capitalize()
	add_to_group("prop")
	collision_layer = 8
	collision_mask = 1 | 4 | 8
	mass = float(KINDS.get(kind, {}).get("mass", 20.0))
	freeze = true
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	can_sleep = true
	position = pos
	rotation.y = yaw
	match kind:
		"bin":
			_part("cylinder", Vector3(0.55, 0.9, 0.55), Vector3(0, 0.45, 0), "awning_green", "plastic")
			_part("cylinder", Vector3(0.6, 0.06, 0.6), Vector3(0, 0.93, 0), "dark", "plastic")
			_box_shape(Vector3(0.55, 0.96, 0.55), Vector3(0, 0.48, 0))
		"sign":
			_part("cylinder", Vector3(0.07, 2.4, 0.07), Vector3(0, 1.2, 0), "silver", "metal")
			_part("box", Vector3(0.6, 0.6, 0.04), Vector3(0, 2.15, 0), "sign_blue", "sign")
			_box_shape(Vector3(0.6, 2.45, 0.2), Vector3(0, 1.22, 0))


func _part(type: String, size: Vector3, pos: Vector3, color: String, material_kind: String) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = Content.unit_mesh(type)
	mi.transform = Transform3D(Basis.from_scale(size), pos)
	mi.material_override = Content.material(color, material_kind)
	mi.visibility_range_end = 120.0
	add_child(mi)


func _box_shape(size: Vector3, pos: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = pos
	add_child(collider)


## Hit by a vehicle moving at `velocity`: off it goes, spinning a little.
func knock(velocity: Vector3, at: Vector3) -> void:
	var flat := Vector3(velocity.x, 0, velocity.z)
	if flat.length() < 1.5:
		return
	if not knocked:
		knocked = true
		freeze = false
		# Debris from now on: it tumbles on the ground but nothing drives into it again.
		# (A car resting on a tumbling bin pushed it, and it the car, up into the sky.)
		collision_layer = 16
		collision_mask = 1
		Audio.play_at("sounds/crash.wav", global_position, -14.0, 1.6)
	apply_impulse(flat * mass * 0.5 + Vector3.UP * mass * 2.0, at - global_position + Vector3.UP * 0.6)
