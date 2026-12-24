extends Node3D
## Somewhere you go in, or ask for something: the open door of a train or a bus, a ticket
## window. It glows like anything else you can use, and what it does is up to whoever put
## it there.

const INTERACTABLE := &"interactable"

## Called with the player; and whether there is anything to be had here now.
var use: Callable
var may: Callable


func open(p_open: bool) -> void:
	if p_open != is_in_group(INTERACTABLE):
		if p_open:
			add_to_group(INTERACTABLE)
		else:
			remove_from_group(INTERACTABLE)


func can_interact(player: Node3D) -> bool:
	return use.is_valid() and (not may.is_valid() or may.call(player))


func interact(player: Node3D) -> void:
	use.call(player)
