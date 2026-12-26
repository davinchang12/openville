extends Node
## A fight with your hands against more than one. Hold the aim with nothing in your hand to
## fire and you square up to one of them: you face them wherever you step, your blows go to
## them, and to turn to another you look at another. What ends it for someone you are squared
## up to is a move of its own, as the moment offers: a kick that sends them off, a throw past
## you when another is close, a knee when there is a wall at their back.

const Trunks := preload("res://core/trunks.gd")

const REACH := 7.0
## With nobody after you, whom you look at this near (m).
const PICKS := 4.5
## A blow goes this much further to whoever you are squared up to, with a step (m, m/s).
const STEPS_IN := 0.7
const STEP_SPEED := 3.4
## Someone else has to be this much more what you look at before you turn to them.
const HOLDS_ON := 0.35
## How hard each last move sends them (m/s) and how far round from straight away (radians).
const LAST := {"kick": [7.0, 0.0], "throw": [6.2, 2.4], "knee": [4.2, 0.0], "swing": [5.6, 0.9]}
const WALL := 1.8

var world: Node
var player: Node3D
var gunplay: Node
var rival: Node3D
## What the last one was ended with.
var ended_with := ""


func setup(p_world: Node) -> void:
	world = p_world
	player = world.player
	gunplay = world.get_node("Gunplay")
	player.brawl = self
	world.touch.buttons.append({"action": "aim", "icon": "aim", "at": Vector2(-128, -196), "size": 52.0, "rank": 2,
		"when": func() -> bool: return _free() and (rival != null or not _after_you().is_empty())})


## Your hands are what you have, and they are free.
func _free() -> bool:
	return gunplay.usable() and not gunplay.armed() and not player.crouching and player.sliding <= 0.0 and player.rolling <= 0.0


func _physics_process(_delta: float) -> void:
	var was := rival
	rival = _whom() if gunplay._aim_held and _free() else null
	player.rival = rival
	if was != null and rival == null and gunplay.device == &"touch":
		gunplay.hold_aim(false)  # (a tap put it up: it does not wait for the next one)


func _after_you() -> Array:
	return Nearby.around(&"npc", player.global_position, REACH).filter(func(one: Node3D) -> bool:
		return _stands(one) and ((one.get("state") == "fight" and one.get("_foe") == player) or (one.get("order") == "fight" and one.get("_target") == player)))


func _stands(one: Node3D) -> bool:
	return one.visible and not one.get("state") in ["down", "thrown"] and one.has_method("take_hit") \
		and absf(one.global_position.y - player.global_position.y) < 1.2 and one.global_position.distance_to(player.global_position) < REACH


## Of those who are after you, or if nobody is of whoever stands before you, the one you look
## at.
func _whom() -> Node3D:
	var them := _after_you()
	if them.is_empty():
		them = Nearby.around(&"npc", player.global_position, PICKS).filter(func(one: Node3D) -> bool: return _stands(one) and _off(one) < 0.8)
	if is_instance_valid(rival) and _stands(rival) and not them.has(rival):
		them.append(rival)
	var best: Node3D = null
	var least := INF
	for one: Node3D in them:
		var score := _off(one) + one.global_position.distance_to(player.global_position) * 0.12 - (HOLDS_ON if one == rival else 0.0)
		if score < least:
			least = score
			best = one
	return best


## How far from where the camera looks (radians).
func _off(one: Node3D) -> float:
	var to := one.global_position - player.global_position
	return absf(angle_difference(atan2(-to.x, -to.z), world.camera_rig.yaw))


## A blow on its way: whom it is for, with a step towards them. Null: whoever stands there.
func struck_at(reach: float) -> Node3D:
	if rival == null:
		return null
	var to := (rival.global_position - player.global_position) * Vector3(1, 0, 1)
	if to.length() > reach + STEPS_IN:
		return null
	if to.length() > 1.0:
		player.velocity += to.normalized() * STEP_SPEED
	return rival


## Is this the blow that ends it for them? Then this is how.
func ends(target: Node3D, harm: float) -> bool:
	return target == rival and rival != null and target.health > 0.0 and target.health <= harm and target.has_method("struck")


func finish(target: Node3D, armed: bool) -> void:
	var away := ((target.global_position - player.global_position) * Vector3(1, 0, 1)).normalized()
	var chest := target.global_position + Vector3.UP * 1.1
	var wall := not player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(chest, chest + away * WALL, 1 | Trunks.LAYER)).is_empty()
	var others := _after_you().size() > 1
	ended_with = "swing" if armed else "knee" if wall else "throw" if others and ended_with != "throw" else "kick"
	if not armed:
		player.body().punch(ended_with)
	target.take_hit(maxf(0.0, target.health - 1.0), player)
	target.struck(away.rotated(Vector3.UP, LAST[ended_with][1]) * float(LAST[ended_with][0]), player)
	if target.health > 0.0:
		target.take_hit(1000.0, player)  # (not hard enough for one like them: down all the same)
	Audio.play_at("sounds/thud.wav", target.global_position + Vector3.UP, -2.0, 0.85)
	world.camera_rig.shake(0.35)
	rival = null
