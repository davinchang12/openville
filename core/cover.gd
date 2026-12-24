extends Node
## Taking cover: your back against a wall, or down behind a car, a planter, a counter,
## whatever is there. The cover key puts you against what is in front of you and takes you
## away from it again; so does walking away from it. Along it you walk with your back to
## it, as far as it goes. Aiming, you stand up over it, or at the end of a wall step out
## past it; let go and you are behind it again. Firing without aiming, only the weapon
## comes up over it: nobody can hit you, and you hit little. The key with the way to
## somewhere else held runs you to the next thing that way which hides you from where you
## look.
##
## Whether you are hidden is no rule of its own: what is between you and a shot stops it
## (core/hit_volumes.gd), and down here something is.

const HitVolumes := preload("res://core/hit_volumes.gd")

## How near a thing has to be to be got behind, and how far from it you stand (m).
const REACH := 1.5
const GAP := 0.42
## Something lower than this does not hide anyone; something as high as this you stand
## behind and look round.
const LOWEST := 0.7
const TALL := 1.45
const SPEED := 1.8
const SPEED_TALL := 2.6
## Out past the end of a wall to aim (m), and how fast (m/s).
const STEP_OUT := 0.75
const STEP_SPEED := 3.6
## Walking away from it this long (s) is leaving it.
const LEAVES_AFTER := 0.15
## The next one is looked for this far off (m), a bit to either side too (radians), and run
## to this fast (m/s).
const NEXT := 11.0
const NEXT_ASIDE: Array[float] = [0.0, 0.3, -0.3]
const RUN := 6.4
const INSIDE := 0.7
const SOLID := HitVolumes.SOLID | 4

var world: Node3D
var player: Node3D
var gunplay: Node
## The way out from what you are behind, along the ground; ZERO: you are not in cover.
var out := Vector3.ZERO
## How high it is (m over your feet).
var top := 0.0

var _leaving := 0.0
var _there := false  # up against it, not still on the way
## How far you have stepped out past the end, and to which side (m along `_along()`).
var _stepped := 0.0
## On the run to the next: where that is (INF: not), and how long it has to get there (s).
var _next := Vector3.INF
var _next_in := 0.0


func setup(p_world: Node) -> void:
	world = p_world
	player = world.player
	gunplay = world.get_node("Gunplay")
	gunplay.cover = self
	player.movers.append(self)
	world.touch.buttons.append({"action": "cover", "icon": "cover", "at": Vector2(-206, -164), "size": 48.0, "rank": 5,
		"when": func() -> bool: return covered() or (player.vehicle == null and gunplay.can_aim() and not _found().is_empty())})


func covered() -> bool:
	return out != Vector3.ZERO


func tall() -> bool:
	return top >= TALL


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("cover") and not (player.phone and player.phone.visible):
		if _next != Vector3.INF:
			_next = Vector3.INF
		elif (covered() or not take()) and not run_on():
			leave()


func _able() -> bool:
	return not (player.vehicle or player.swimming or player.thrown or player.busy or player.sliding > 0.0 or player.rolling > 0.0 or not player.getting_in.is_empty() or not player.is_on_floor())


## Against whatever is in reach. False: nothing is that would do.
func take() -> bool:
	if not _able():
		return false
	var found := _found()
	if found.is_empty():
		return false
	out = found["out"]
	top = found["top"]
	_leaving = 0.0
	_stepped = 0.0
	_there = false
	return true


func leave() -> void:
	_next = Vector3.INF
	if not covered():
		return
	out = Vector3.ZERO
	player.stand_up()
	player._model.heading = 0.0


## The body is busy with something else.
func let_go() -> void:
	leave()


## What is asked of a mover that is only a way of walking (see Player.busy).
func leaves_hands_free() -> bool:
	return true


## What there is to get behind: ahead of you first, then where the camera looks, then to
## either side. {"out", "top"}, or nothing.
func _found() -> Dictionary:
	var ahead := Vector3.FORWARD.rotated(Vector3.UP, player.facing())
	var looked := Vector3.FORWARD.rotated(Vector3.UP, world.camera_rig.yaw)
	for way: Vector3 in [ahead, looked, ahead.rotated(Vector3.UP, 0.7), ahead.rotated(Vector3.UP, -0.7)]:
		var hit := _ray(player.global_position + Vector3.UP * 0.5, way * REACH)
		if hit.is_empty() or absf(hit["normal"].y) > 0.5:
			continue
		var normal := ((hit["normal"] as Vector3) * Vector3(1, 0, 1)).normalized()
		var high := _height(hit["position"] - normal * 0.08, player.global_position)
		if high >= LOWEST:
			return {"out": normal, "top": high}
	return {}


func _ray(from: Vector3, way: Vector3) -> Dictionary:
	return player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way, SOLID))


## Off to the next one, the way that is held. False: none is held, or nothing is there.
func run_on() -> bool:
	var way := _held_way()
	if way == Vector3.ZERO or not _able():
		return false
	for aside in NEXT_ASIDE:
		var spot := _next_along(way.rotated(Vector3.UP, aside))
		if spot != Vector3.INF:
			leave()
			_next = spot
			_next_in = player.global_position.distance_to(spot) / RUN + 0.6
			return true
	return false


func _held_way() -> Vector3:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	return Vector3(input.x, 0, input.y).rotated(Vector3.UP, world.camera_rig.yaw).normalized() if input.length() > 0.3 else Vector3.ZERO


## A place that way with something high enough between it and where you look, that you can run
## straight to. What you are behind now is another one only once it has come to an end.
func _next_along(way: Vector3) -> Vector3:
	var looked := Vector3.FORWARD.rotated(Vector3.UP, world.camera_rig.yaw)
	var here := player.global_position
	var ended := not covered()
	for metres in range(1, int(NEXT) + 1):
		var at := here + way * metres
		if not _ray(here + Vector3.UP * 0.5, at - here).is_empty():
			return Vector3.INF
		var hit := _ray(at + Vector3.UP * 0.5, looked * REACH)
		if hit.is_empty() or absf(hit["normal"].y) > 0.5 or hit["collider"].is_in_group("on_wheels"):
			ended = true
			continue
		var normal := ((hit["normal"] as Vector3) * Vector3(1, 0, 1)).normalized()
		if ended and metres > 1 and _height(hit["position"] - normal * 0.08, at) >= LOWEST:
			# (A step further in, if it goes on there: not at its very corner.)
			var further := _ray(at + way * INSIDE + Vector3.UP * 0.5, looked * REACH)
			var spot: Vector3 = hit["position"] if further.is_empty() else further["position"]
			return spot - Vector3.UP * 0.5 + normal * GAP
	return Vector3.INF


func _run(delta: float) -> bool:
	var to := (_next - player.global_position) * Vector3(1, 0, 1)
	_next_in -= delta
	if to.length() < 0.2 or _next_in <= 0.0 or _held_way() == Vector3.ZERO or not _able() or Input.is_action_just_pressed("jump"):
		_next = Vector3.INF
		take()
		return false
	var way := to.normalized()
	player.velocity = Vector3(way.x * RUN, -2.0, way.z * RUN)
	player._move(delta)
	var model: Node3D = player._model
	model.rotation.y = lerp_angle(model.rotation.y, atan2(-way.x, -way.z), minf(1.0, 14.0 * delta))
	model.heading = 0.0
	model.animate(RUN, delta)
	return true


## How high the thing at `at` is over the feet of whoever stands at `from`: up to where
## nothing is in the way any more.
func _height(at: Vector3, from: Vector3) -> float:
	var feet := from.y
	var towards := ((from - at) * Vector3(1, 0, 1)).normalized()
	if not _ray(Vector3(at.x, feet + TALL, at.z) + towards * 0.6, -towards * 0.7).is_empty():
		return TALL
	var down := _ray(Vector3(at.x, feet + TALL, at.z), Vector3.DOWN * TALL)
	return down["position"].y - feet if not down.is_empty() else 0.0


func _along() -> Vector3:
	return Vector3.UP.cross(out)


## Is there still something behind your back at `at`, or, on the way to it, ahead?
func _holds(at: Vector3) -> bool:
	return not _behind(at).is_empty()


func _behind(at: Vector3) -> Dictionary:
	return _ray(at + Vector3.UP * 0.5, -out * (GAP + 0.45 if _there else REACH + 0.3))


## Which way it is to an end near enough to step out past, along `_along()`: 1, -1, or 0.
func _end() -> float:
	var here := player.global_position - _along() * _stepped
	var looked := Vector3.FORWARD.rotated(Vector3.UP, world.camera_rig.yaw).dot(_along())
	for side: float in ([1.0, -1.0] if looked >= 0.0 else [-1.0, 1.0]):
		if not _holds(here + _along() * side * STEP_OUT * 0.8) and _ray(here + Vector3.UP * 0.9, _along() * side * (STEP_OUT + 0.4)).is_empty():
			return side
	return 0.0


## Where a weapon held up over it, or round its end, fires from.
func blind() -> Vector3:
	var at := player.global_position
	if not tall():
		return at + Vector3.UP * (top + 0.16) - out * GAP
	return at + Vector3.UP * 1.3 + _along() * _end() * STEP_OUT


## A step of yours in cover (see Player.movers).
func move_player(_player: Node3D, delta: float) -> bool:
	if _next != Vector3.INF:
		return _run(delta)
	if not covered():
		return false
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var way := Vector3(input.x, 0, input.y).rotated(Vector3.UP, world.camera_rig.yaw)
	var aims: bool = gunplay.aiming
	_leaving = _leaving + delta if way.dot(out) > 0.6 and not aims else 0.0
	var at := player.global_position - _along() * _stepped
	if _leaving > LEAVES_AFTER or Input.is_action_just_pressed("jump") or player.swimming or not _holds(at):
		leave()
		return false
	var model: Node3D = player._model
	var before := _stepped
	_stepped = move_toward(_stepped, _end() * STEP_OUT if aims and tall() else 0.0, STEP_SPEED * delta)
	var go := 0.0 if aims else way.dot(_along()) * (SPEED_TALL if tall() else SPEED)
	if absf(go) > 0.1 and not _holds(at + _along() * signf(go) * 0.35):
		go = 0.0  # (its end)
	# Held at arm's length from it, whatever you came at it from.
	var wall := _behind(at)
	var off: float = GAP - at.distance_to((wall["position"] as Vector3) - Vector3.UP * 0.5) if not wall.is_empty() else 0.0
	_there = _there or off > -0.1
	var moves := _along() * (go + (_stepped - before) / delta) + out * clampf(off * 10.0, -3.0, 3.0)
	player.velocity = Vector3(moves.x, -2.0 if player.is_on_floor() else player.velocity.y - player.GRAVITY * delta, moves.z)
	player._move(delta)
	if not tall() and not aims:
		player.crouching = true
	else:
		player.stand_up()
	# Facing what you aim at, or with the back to it; the legs go where you go.
	var faces: float = world.camera_rig.yaw if player.aiming else atan2(-out.x, -out.z)
	model.rotation.y = lerp_angle(model.rotation.y, faces, minf(1.0, (18.0 if player.aiming else 14.0) * delta))
	var goes := Vector2(moves.x, moves.z).length()
	model.heading = angle_difference(model.rotation.y, atan2(-moves.x, -moves.z)) if goes > 0.4 else 0.0
	model.animate(goes if goes > 0.4 else 0.0, delta)
	player.update_focus()
	return true
