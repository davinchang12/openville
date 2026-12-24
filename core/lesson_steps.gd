extends RefCounted
## What there is to do in a lesson of the flying school (core/flight_school.gd), as steps of
## an objective (core/objective.gd). Places are on the airfield's yard (m): along the runway,
## over the field, away from the road. In a lesson's data, "steps": [{"do": ...}]
##   climb       {"to"}: this high over the field
##   rings       {"rings": [[x, y, z], ...]}: through them, one after another
##   touch_down  {"mark"}: down on the runway, as near to there along it as you can, and stop
##   bridge      under the bridge in the bay
##   set_down    {"mark", "within"}: a helicopter on its pad
##   target      a parachute to the rings in the grass

const Objective := preload("res://core/objective.gd")
const Airfield := preload("res://core/airfield.gd")


## `school` has the airfield, the craft and the score.
class Lesson extends Objective.Step:
	var school: Node
	var cfg: Dictionary

	func _init(p_school: Node, p_cfg: Dictionary) -> void:
		school = p_school
		cfg = p_cfg

	func craft() -> Node3D:
		return school.craft

	## Where someone is on the yard.
	func here(who: Node3D) -> Vector3:
		return school.airfield.yard.to_local(who.global_position)

	func there(at: Vector3) -> Vector3:
		return school.airfield.yard.to_global(at)


class Climb extends Lesson:
	func tick(_delta: float) -> bool:
		return here(craft()).y > float(cfg["to"])


class Rings extends Lesson:
	var at := 0
	var _was := Vector3.INF

	func begin() -> void:
		at = 0
		_was = here(craft())
		_hang_them()

	func _ring(k: int) -> Vector3:
		return Content.vec3(cfg["rings"][k]) if k < cfg["rings"].size() else Vector3.INF

	## Each looks at the one before it and the one after.
	func _facing(k: int) -> Vector3:
		var from := _ring(k - 1) if k > 0 else _was
		var to := _ring(k + 1)
		return ((to if to != Vector3.INF else _ring(k)) - from).normalized()

	func _hang_them() -> void:
		for n in 2:
			var k := at + n
			if k < cfg["rings"].size():
				school.hang_ring(n, there(_ring(k)), school.airfield.yard.global_basis * _facing(k))
			else:
				school.hang_ring(n, Vector3.INF, Vector3.ZERO)

	func tick(_delta: float) -> bool:
		var now := here(craft())
		var middle := _ring(at)
		var way := _facing(at)
		var before := (_was - middle).dot(way)
		var after := (now - middle).dot(way)
		if before < 0.0 and after >= 0.0:
			var through := _was.lerp(now, before / (before - after))
			if through.distance_to(middle) < school.RING:
				at += 1
				Audio.play_ui("sounds/menu_pick.wav", -8.0)
				if at >= cfg["rings"].size():
					return true
				_hang_them()
		_was = now
		return false

	func goal() -> Vector3:
		return there(_ring(at))

	func end() -> void:
		for n in 2:
			school.hang_ring(n, Vector3.INF, Vector3.ZERO)


class TouchDown extends Lesson:
	var down := false

	func begin() -> void:
		down = false
		school.mark(goal(), 6.0)

	func failed(_delta: float) -> String:
		if not craft().landed:
			return ""
		var at := here(craft())
		var on_it: bool = absf(at.x) < Airfield.RUNWAY.x * 0.5 and absf(at.z - Airfield.RUNWAY_Z) < Airfield.RUNWAY.y * 0.5 + 1.0
		return "" if on_it else "off_runway"

	func tick(_delta: float) -> bool:
		if craft().landed and not down:
			down = true
			school.off = absf(here(craft()).x - float(cfg["mark"][0]))
		return down and craft().speed < 12.0

	func goal() -> Vector3:
		return there(Vector3(cfg["mark"][0], 0.0, cfg["mark"][1]))

	func end() -> void:
		school.mark(Vector3.INF, 1.0)


class Bridge extends Lesson:
	var _was := 0.0

	func begin() -> void:
		_was = here(craft()).x

	func tick(_delta: float) -> bool:
		var at := here(craft())
		var bridge := Airfield.BRIDGE
		var crossed := (_was - bridge.x) * (at.x - bridge.x) <= 0.0 and _was != at.x
		_was = at.x
		return crossed and at.y < bridge.y and absf(at.z - bridge.z) < Airfield.BRIDGE_OPEN * 0.5

	func goal() -> Vector3:
		return there(Airfield.BRIDGE - Vector3(0, 12, 0))


class SetDown extends Lesson:
	var _still := 0.0

	func begin() -> void:
		_still = 0.0
		school.mark(goal(), float(cfg["within"]))

	func _away() -> float:
		var at := here(craft())
		return Vector2(at.x - cfg["mark"][0], at.z - cfg["mark"][1]).length()

	func failed(_delta: float) -> String:
		return "off_pad" if craft().landed and _away() > float(cfg["within"]) else ""

	func tick(delta: float) -> bool:
		_still = _still + delta if craft().landed else 0.0
		school.off = _away()
		return _still > 0.8

	func goal() -> Vector3:
		return there(Vector3(cfg["mark"][0], 0.0, cfg["mark"][1]))

	func end() -> void:
		school.mark(Vector3.INF, 1.0)


class Target extends Lesson:
	const TOO_LOW := 40.0
	var _opened := false

	func begin() -> void:
		_opened = false
		school.mark(goal(), 5.0)

	func failed(_delta: float) -> String:
		var chute: Node = school.parachute
		_opened = _opened or chute.state == &"canopy"
		var player: Node3D = school.world.player
		if not _opened and here(player).y < TOO_LOW:
			return "not_opened"
		return "fell" if _opened and (player.thrown or chute.state == &"fall") else ""

	func tick(_delta: float) -> bool:
		var player: Node3D = school.world.player
		var at := here(player)
		school.off = Vector2(at.x - Airfield.TARGET.x, at.z - Airfield.TARGET.z).length()
		return _opened and school.parachute.state == &"" and (player.is_on_floor() or player.swimming)

	func goal() -> Vector3:
		return there(Airfield.TARGET)

	func end() -> void:
		school.mark(Vector3.INF, 1.0)


static func make(school: Node, cfg: Dictionary) -> Objective.Step:
	match cfg["do"]:
		"climb": return Climb.new(school, cfg)
		"rings": return Rings.new(school, cfg)
		"touch_down": return TouchDown.new(school, cfg)
		"bridge": return Bridge.new(school, cfg)
		"set_down": return SetDown.new(school, cfg)
	return Target.new(school, cfg)
