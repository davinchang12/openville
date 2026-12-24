extends Node
## The rooms of the city that a file furnishes (core/interior.gd): one for each of its halls.

const Interior := preload("res://core/interior.gd")


func setup(world: Node) -> void:
	for hall: Dictionary in world.get_node("City").get_meta("halls", []):
		var room: Node3D = Interior.new()
		world.add_child(room)
		room.setup(world, hall)
