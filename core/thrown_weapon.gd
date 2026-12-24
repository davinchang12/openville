extends Node3D
## Something thrown, from the hand to where it goes off: it flies and bounces by a line a
## step (core/hit_volumes.gd), and either its fuse runs out ("fuse") or it breaks where it
## lands and the ground burns ("burns": core/ground_fire.gd).

const HitVolumes := preload("res://core/hit_volumes.gd")
const WeaponInHand := preload("res://core/weapon_in_hand.gd")
const GroundFire := preload("res://core/ground_fire.gd")

const GRAVITY := 16.0
## What is left of its speed after a bounce, and along what it bounced off.
const BOUNCE := 0.38
const SLIDE := 0.7
const THICK := 0.05
## Past this it went over the edge of the world (s).
const LOST := 12.0

var velocity := Vector3.ZERO
var by: Node3D
var def: Dictionary = {}
var world: Node3D
var _time := 0.0


func throw(p_world: Node3D, id: String, p_by: Node3D, from: Vector3, p_velocity: Vector3) -> void:
	world = p_world
	def = Content.weapons[id]
	by = p_by
	velocity = p_velocity
	global_position = from
	add_child(WeaponInHand.model_of(id))


func _physics_process(delta: float) -> void:
	_time += delta
	if _time >= float(def.get("fuse", LOST)):
		_goes_off(global_position)
		return
	velocity.y -= GRAVITY * delta
	var step := velocity * delta
	rotate(Vector3.RIGHT, minf(12.0, velocity.length()) * delta)
	if step.length() < 0.0005:
		return
	var hit := HitVolumes.ray(world, global_position, global_position + step + step.normalized() * THICK, [by])
	if hit.is_empty():
		global_position += step
		return
	var normal: Vector3 = hit["normal"]
	global_position = hit["at"] + normal * THICK
	if def.has("burns"):
		_goes_off(global_position)
		return
	if hit["surface"] == &"water":
		queue_free()  # (gone under)
		return
	if velocity.length() > 2.5:
		Audio.play_at("sounds/gun_empty.wav", global_position, -10.0, 0.7)
	var into := normal * velocity.dot(normal)
	velocity = (velocity - into) * SLIDE - into * BOUNCE
	if velocity.length() < 0.6 and normal.y > 0.7:
		velocity = Vector3.ZERO


func _goes_off(where: Vector3) -> void:
	var who: Node3D = by if is_instance_valid(by) else null
	world.get_node("Shots").blast(where, float(def["blast"]), float(def["damage"]), who, def.has("fuse"))
	if def.has("burns"):
		GroundFire.light(world, where, float(def["burns"]), who)
	queue_free()
