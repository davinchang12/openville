extends Node3D
## Something put in the world to be used, once or again and again: a ledger on a table, a
## sign on a door, a board on a wall. It glows when you are near and can use it, as
## anything does (player.gd `update_focus`), and tells whoever put it there.

signal used

## Drawn from this near (m): they are all things of about your size, or smaller.
const SEEN_WITHIN := 70.0

## Whether it can be used now (asked every frame you are near), or none: always.
var when := Callable()
var icon := "use"


## p_model: an item's or a room's model from content (core/model.gd).
func setup(p_model: Dictionary, at: Transform3D) -> void:
	add_to_group("interactable")
	if not p_model.is_empty():
		var model := Content.build_model(p_model)
		model.seen_within(SEEN_WITHIN)
		add_child(model)
	transform = at


func can_interact(player: Node) -> bool:
	return is_visible_in_tree() and player.get("vehicle") == null and (not when.is_valid() or bool(when.call()))


func interact(_player: Node) -> void:
	used.emit()


func touch_icon() -> String:
	return icon
