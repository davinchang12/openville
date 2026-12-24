extends Node3D
## Spikes across part of a road: a mat of them along X, its middle here. A wheel of the
## player's car that goes over it bursts (Vehicle.burst_tyre). It lies there for every
## wheel that comes, and each wheel only once.

const MeshBatcher := preload("res://core/mesh_batcher.gd")
const DEEP := 0.5  # m along the road

var half := 3.0
var _was := {}  # wheel -> which side of the strip it was on
var _burst := {}
var _car: Node3D


func setup(width: float) -> void:
	name = "SpikeStrip"
	half = width * 0.5
	var batch := MeshBatcher.new()
	var mat := Materials.get_material(Color("22242a"), "plastic")
	var steel := Materials.get_material(Color("9aa0a6"), "metal")
	var yellow := Materials.get_material(Color("e8b923"), "paint")
	batch.add("box", Transform3D(Basis.from_scale(Vector3(width, 0.025, DEEP)), Vector3(0, 0.02, 0)), mat)
	for side in [-1.0, 1.0]:
		batch.add("box", Transform3D(Basis.from_scale(Vector3(0.18, 0.05, DEEP + 0.12)), Vector3(side * half, 0.03, 0)), yellow)
	var k := 0
	var x := -half + 0.16
	while x < half - 0.1:
		batch.add("cone", Transform3D(Basis.from_scale(Vector3(0.035, 0.075, 0.035)), Vector3(x, 0.065, (k % 3 - 1) * 0.15)), steel)
		x += 0.13
		k += 1
	var mesh := batch.build("Spikes")
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.visibility_range_end = 90.0
	add_child(mesh)


func _physics_process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player")
	var car: Node3D = player.vehicle if player else null
	if car != _car:
		_car = car
		_was.clear()
		_burst.clear()
	if car == null or car.get("suspension") == null or car.global_position.distance_squared_to(global_position) > 400.0:
		return
	var to_here := global_transform.affine_inverse() * car.global_transform
	var wheels: Array = car.suspension.wheels
	for i in wheels.size():
		var at: Vector3 = to_here * (wheels[i]["rest"] as Vector3)
		var side := signf(at.z)
		if _was.get(i, side) != side and absf(at.x) < half and absf(at.y) < 1.0 and not _burst.has(i):
			_burst[i] = true
			_run_over(car, i)
		_was[i] = side


func _run_over(car: Node3D, wheel: int) -> void:
	Audio.play_at("sounds/tyre_burst.wav", car.global_position, 2.0, randf_range(0.92, 1.08))
	if car.has_method("burst_tyre"):
		car.burst_tyre(wheel)
	elif car.health > LAME:
		car.take_damage(car.health - LAME)  # (no tyres to burst yet: it limps all the same)


## The health at which a car loses a good part of its speed (Vehicle._step).
const LAME := 29.0
