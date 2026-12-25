extends RefCounted
## Whoever flies a mission's plane home once you have left it by the door: straight on, level,
## climbing a little (core/plane.gd asks for `hands` each step).

const CLIMBS := 2.5


func hands(plane: Node3D) -> Vector3:
	return Vector3(0.0, clampf((CLIMBS - plane.velocity.y) * 0.05, -0.2, 0.2), 1.0 if plane.lever < 0.75 else 0.0)


func abandon() -> void:
	pass
