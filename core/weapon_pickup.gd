extends Node3D
## A weapon lying on the ground, dropped by whoever had it. It glows within reach and E takes
## it: the weapon, or what is in it if you have one like it; with no room for it, you leave
## the one in your hand in its place. Nobody comes back for it: gone after a while, or once
## you are far away.

const WeaponInHand := preload("res://core/weapon_in_hand.gd")

const LIES_FOR := 180.0
const LEFT_BEHIND := 120.0

var id := ""
var loaded := 0
var fitted: Array[String] = []
var _left := LIES_FOR


static func lay(parent: Node, p_id: String, p_loaded: int, where: Vector3, p_fitted: Array[String] = []) -> Node3D:
	var one: Node3D = new()
	one.id = p_id
	one.loaded = p_loaded
	one.fitted = p_fitted.duplicate()
	parent.add_child(one)
	var under := one.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(where + Vector3.UP * 0.8, where + Vector3.DOWN * 3.0, 1))
	one.global_position = (under["position"] if not under.is_empty() else where) + Vector3.UP * 0.03
	return one


func _ready() -> void:
	add_to_group("interactable")
	var model := WeaponInHand.model_of(id, fitted)
	model.rotation = Vector3(0.0, hash(get_instance_id()) % 7, PI * 0.5)  # (on its side)
	add_child(model)
	# (Once a second: it does nothing but wait.)
	var timer := Timer.new()
	timer.autostart = true
	timer.timeout.connect(_tick)
	add_child(timer)


func _tick() -> void:
	_left -= 1.0
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if _left <= 0.0 or player == null or player.global_position.distance_to(global_position) > LEFT_BEHIND:
		queue_free()


func can_interact(player: Node) -> bool:
	return player.gunplay != null and player.gunplay.usable() and not is_queued_for_deletion()


func interact(player: Node) -> void:
	var gunplay: Node = player.gunplay
	if not gunplay.has_room(id):
		var carry := String(Content.weapons[id]["carry"])
		var swap: int = gunplay.held
		if swap < 0 or gunplay.carried[swap].def["carry"] != carry:
			for i in gunplay.carried.size():
				if gunplay.carried[i].def["carry"] == carry:
					swap = i
		var left: RefCounted = gunplay.part_with(swap)
		lay(get_parent(), left.id, left.loaded, global_position, left.fitted)
	gunplay.take(id, loaded, fitted)
	Audio.play_at("sounds/gun_reload.wav", global_position, -10.0, 1.1)
	queue_free()
