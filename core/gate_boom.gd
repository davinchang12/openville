extends StaticBody3D
## The barrier across a gate: an arm that lies across the way in. You walk round its end;
## a car that means it goes through, and leaves it bent aside until nobody is about.

const Shapes := preload("res://core/shapes.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")
const HEIGHT := 1.0
const MENDS_FROM := 130.0

var broken := false
var _arm: Node3D
var _shape: CollisionShape3D
var _turn := 0.0


## The arm runs from here so far along +X.
func setup(long: float) -> void:
	name = "Boom"
	collision_layer = 8
	collision_mask = 0
	var post := MeshBatcher.new()
	post.put(Shapes.rounded_box(Vector3(0.42, 1.2, 0.42), 0.07), Transform3D(Basis.IDENTITY, Vector3(-0.05, 0.6, 0)), Color("d9a520"), "paint")
	add_child(post.build("Post"))
	_arm = Node3D.new()
	_arm.position.y = HEIGHT
	add_child(_arm)
	var arm := MeshBatcher.new()
	var pieces := ceili(long / 0.8)
	for k in pieces:
		arm.put(Shapes.rounded_box(Vector3(long / pieces, 0.11, 0.07), 0.02), Transform3D(Basis.IDENTITY, Vector3((k + 0.5) * long / pieces, 0, 0)), Color("c8382f") if k % 2 == 0 else Color("f4f4f0"), "paint")
	var drawn := arm.build("Arm")
	drawn.visibility_range_end = 200.0
	_arm.add_child(drawn)
	_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(long, 0.3, 0.2)
	_shape.shape = box
	_shape.position = Vector3(long * 0.5, HEIGHT, 0)
	add_child(_shape)
	set_process(false)


## Driven into (see Vehicle._crashes).
func knock(velocity: Vector3, _at: Vector3) -> void:
	if broken:
		return
	broken = true
	_shape.set_deferred("disabled", true)
	_turn = signf(global_basis.z.dot(velocity)) if absf(global_basis.z.dot(velocity)) > 0.1 else 1.0
	Audio.play_at("sounds/thud.wav", global_position + Vector3.UP, 4.0, 1.3)
	set_process(true)


func _process(delta: float) -> void:
	_arm.rotation.y = lerp_angle(_arm.rotation.y, -_turn * 1.35, minf(1.0, 9.0 * delta))
	_arm.rotation.z = lerp_angle(_arm.rotation.z, -0.13, minf(1.0, 6.0 * delta))
	var camera := get_viewport().get_camera_3d()
	if camera and camera.global_position.distance_to(global_position) > MENDS_FROM:
		broken = false
		_shape.disabled = false
		_arm.rotation = Vector3.ZERO
		set_process(false)
