extends Node
## A system for tests/parts/systems.gd to try core/systems.gd with.

var world: Node
var count := 0
var lift := false
var offers := false


func setup(p_world: Node) -> void:
	world = p_world


func save() -> Dictionary:
	return {"count": count} if count > 0 else {}


func restore(data: Dictionary) -> void:
	count = int(data.get("count", 0))


func move_player(player: CharacterBody3D, delta: float) -> bool:
	if lift:
		player.velocity = Vector3.ZERO
		player.global_position.y += 6.0 * delta
	return lift
