extends RigidBody3D
## A bumper or a door that has come off a vehicle: it tumbles, lies on the road, and is
## gone once nobody is looking. Nothing drives into it (debris, as a knocked-over bin is).

const Trunks := preload("res://core/trunks.gd")
const Plates := preload("res://core/plates.gd")

const LIES_FOR := 25.0     # s, at least
const GONE_AFTER := 90.0   # s, whoever is looking
const UNSEEN := 40.0       # m from the camera

var _age := 0.0


static func drop(from: Node3D, mesh: ArrayMesh, at: Transform3D, velocity: Vector3) -> void:
	var world := from.get_tree().get_first_node_in_group("world_root")
	if world == null:
		return
	var panel: RigidBody3D = load("res://core/loose_panel.gd").new()
	var box := mesh.get_aabb()
	var middle := box.get_center()
	panel.mass = 8.0
	panel.collision_layer = 16
	panel.collision_mask = 1 | Trunks.LAYER
	panel.add_to_group("loose_panel")
	var plate: Variant = from.get("plate")
	var drawn := Plates.instance(mesh, plate if plate is String else "")
	drawn.material_override = Content.material("white", "carpaint")
	drawn.position = -middle
	drawn.visibility_range_end = 70.0
	panel.add_child(drawn)
	var shape := BoxShape3D.new()
	shape.size = box.size.max(Vector3(0.08, 0.08, 0.08))
	var collider := CollisionShape3D.new()
	collider.shape = shape
	panel.add_child(collider)
	world.add_child(panel)
	var out := (at.basis * Vector3(middle.x, 0.0, middle.z)).normalized()
	panel.global_transform = Transform3D(at.basis, at * middle + Vector3.UP * 0.05)
	panel.linear_velocity = velocity * 0.7 + out * 1.5 + Vector3.UP * 2.0
	panel.angular_velocity = Vector3(2.0, 1.0, -1.5)


func _process(delta: float) -> void:
	_age += delta
	if _age < LIES_FOR:
		return
	var camera := get_viewport().get_camera_3d()
	if _age > GONE_AFTER or camera == null or camera.global_position.distance_to(global_position) > UNSEEN:
		queue_free()
