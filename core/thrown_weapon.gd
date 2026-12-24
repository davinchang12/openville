extends Node3D
## Something on its way to where it goes off: thrown by hand, or lobbed out of a launcher.
## It flies and bounces by a line a step (core/hit_volumes.gd). What ends it is its data:
## a fuse runs out ("fuse"), it breaks where it lands and the ground burns ("burns":
## core/ground_fire.gd), it goes off against whatever it meets ("contact"), or it sticks
## there ("sticks") until whoever threw it sets it off (`set_off`).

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
## What sticks, and what is about to go off by itself: groups, for whoever has to know.
const STUCK := &"stuck_bombs"
const LIVE := &"live_grenades"
## One after the other, not all in the same step (s).
const ONE_BY_ONE := 0.09
const CANISTER := {"parts": [
	{"type": "cylinder", "size": [0.044, 0.09, 0.044], "offset": [0, 0, 0], "rot": [90, 0, 0], "color": "olive", "material": "metal"},
	{"type": "cylinder", "size": [0.036, 0.03, 0.036], "offset": [0, 0, -0.055], "rot": [90, 0, 0], "color": "mustard", "material": "metal"}]}

var velocity := Vector3.ZERO
var by: Node3D
var def: Dictionary = {}
var world: Node3D
var _time := 0.0
## What it sticks to, and where on that. Null, and `stuck`: to the world.
var stuck := false
var _on: Node3D
var _there := Transform3D()


func throw(p_world: Node3D, id: String, p_by: Node3D, from: Vector3, p_velocity: Vector3) -> void:
	_set_out(p_world, Content.weapons[id], p_by, from, p_velocity)
	add_child(WeaponInHand.model_of(id))
	if def.has("fuse"):
		add_to_group(LIVE)


## Out of a launcher (its "lobs"): it goes off against the first thing it meets.
func lob(p_world: Node3D, p_def: Dictionary, p_by: Node3D, from: Vector3, way: Vector3) -> void:
	_set_out(p_world, p_def.merged({"contact": true, "blast": p_def["lobs"]["blast"]}), p_by, from, way * float(p_def["lobs"]["speed"]))
	add_child(Content.build_model(CANISTER))


func _set_out(p_world: Node3D, p_def: Dictionary, p_by: Node3D, from: Vector3, p_velocity: Vector3) -> void:
	world = p_world
	def = p_def
	by = p_by
	velocity = p_velocity
	global_position = from


## Everything `whose` has stuck somewhere, one after the other. How many.
static func set_off(tree: SceneTree, whose: Node3D) -> int:
	var count := 0
	for one: Node3D in tree.get_nodes_in_group(STUCK):
		if one.by == whose and one._time < LOST:
			one._time = LOST - ONE_BY_ONE * count
			count += 1
	return count


static func out(tree: SceneTree, whose: Node3D) -> int:
	return tree.get_nodes_in_group(STUCK).filter(func(one: Node3D) -> bool: return one.by == whose and one._time < LOST - 1.0).size()


## Its fuse is this much longer (s).
func wait_longer(seconds: float) -> void:
	_time -= seconds


## Seconds until it goes off by itself.
func left() -> float:
	return float(def.get("fuse", LOST)) - _time


func _physics_process(delta: float) -> void:
	if stuck:
		_hold_on(delta)
		return
	_time += delta
	if _time >= float(def.get("fuse", LOST)):
		_goes_off(global_position)
		return
	velocity.y -= GRAVITY * delta
	var step := velocity * delta
	rotate(Vector3.RIGHT, minf(12.0, velocity.length()) * delta)
	if step.length() < 0.0005:
		return
	var hit := HitVolumes.ray(world, global_position, global_position + step + step.normalized() * THICK, _past())
	if hit.is_empty():
		global_position += step
		return
	var normal: Vector3 = hit["normal"]
	global_position = hit["at"] + normal * THICK
	if def.has("burns") or def.has("contact"):
		_goes_off(global_position)
		return
	if hit["surface"] == &"water":
		queue_free()  # (gone under)
		return
	if def.get("sticks", false):
		_stick(hit)
		return
	if velocity.length() > 2.5:
		Audio.play_at("sounds/gun_empty.wav", global_position, -10.0, 0.7)
	var into := normal * velocity.dot(normal)
	velocity = (velocity - into) * SLIDE - into * BOUNCE
	if velocity.length() < 0.6 and normal.y > 0.7:
		velocity = Vector3.ZERO


## Flat against what it met, and with it from then on.
func _stick(hit: Dictionary) -> void:
	stuck = true
	_time = 0.0
	velocity = Vector3.ZERO
	var up: Vector3 = hit["normal"]
	var aside := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	global_transform = Transform3D(Basis(aside, up, aside.cross(up)), hit["at"] + up * THICK * 0.5)
	_on = hit["who"]
	if _on:
		_there = _on.global_transform.affine_inverse() * global_transform
	add_to_group(STUCK)
	Audio.play_at("sounds/gun_empty.wav", global_position, -8.0, 1.3)


## Where what it sticks to goes, it goes; and it waits for the word, however long.
func _hold_on(delta: float) -> void:
	if is_instance_valid(_on) and _on.get("became"):
		_on = _on.became  # (a car out of the traffic is another one, in the same place)
	if is_instance_valid(_on) and _on.is_inside_tree():
		global_transform = _on.global_transform * _there
	if _time > 0.0:
		_time += delta
		if _time >= LOST:
			_goes_off(global_position)


## It does not go off against whoever threw it, or what they threw it out of.
func _past() -> Array:
	if not is_instance_valid(by):
		return []
	return [by, by.get("vehicle")] if by.get("vehicle") else [by]


func _goes_off(where: Vector3) -> void:
	var who: Node3D = by if is_instance_valid(by) else null
	world.get_node("Shots").blast(where, float(def["blast"]), float(def["damage"]), who, not def.has("burns"))
	if def.has("burns"):
		GroundFire.light(world, where, float(def["burns"]), who)
	queue_free()
