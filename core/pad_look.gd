extends Node
## Looking about with a pad's right stick. The camera turns the way a finger or the mouse
## turns it (`look` on the camera rig), so whatever it does with that it does with this.

## Radians a second with the stick all the way over. Up and down is slower: there is less
## of it.
const SPEED := Vector2(3.0, 1.9)

var _world: Node


func setup(world: Node) -> void:
	_world = world


func _process(delta: float) -> void:
	if _world.phone.visible or _world.systems["menu"].is_open():
		return  # (there the stick moves the phone's map)
	var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down", 0.15)
	if stick != Vector2.ZERO:
		# (Squared: a small push is for aiming, a whole one for turning round.)
		_world.camera_rig.look(stick * stick.length() * SPEED * delta)
