extends Node
## Over, up and down things: a low wall or a car's bonnet is vaulted, a ledge as high as a
## hand can reach is climbed, one met in the air is hung from, and a ladder is a ladder.
##
## Nothing in the city is marked as climbable. Jumping at something asks the shapes that are
## there: is there a face ahead, does it end in a top within reach, is the air over it free,
## and is there room for a body where this would put it. Only then does the move begin, and
## it goes from where the body is to where there is room for it, so it never ends in a wall.
## A move takes over the speed the body had and hands one on, so a run goes on through it.

## What is climbed: the world and vehicles. (Not props: they fall over.)
const SOLID := 1 | 4
const LOWEST := 0.45
const VAULTED := 1.25
const HIGHEST := 2.45
## How far under an edge the feet of someone hanging from it are.
const HANG := 2.06
## In the air, an edge this far over the feet is within the hands' reach, and from this near
## the body goes on up without hanging first.
const GRABBED := Vector2(0.4, 2.15)
const PULLED_UP := 1.75
## Between two tries at a ledge that has just been let go (s).
const AGAIN_AFTER := 0.45
## Up on a ledge from hanging: how far along (Motion.STAGES "mantle"), how high the feet are
## seen from the edge, and how far out from it.
const UP := [[0.0, -HANG, 0.34], [0.35, -1.45, 0.33], [0.6, -0.95, 0.31], [0.8, -0.28, 0.06], [1.0, 0.0, -0.42]]
const UP_SECONDS := 1.0
## Over a thing too thin to stand on, the last of it is the other side.
const ACROSS := [[0.8, -0.24, 0.02], [1.0, -0.5, -0.62]]
const VAULT_SPEED := Vector2(4.6, 7.6)
## Nothing wider than this is vaulted: a car is 1.8 m across.
const VAULT_ACROSS := 2.4
const SHIMMY := 0.8
const LADDER_SPEED := 1.8
const LADDER_FAST := 2.9
const LADDER_SLIDE := 6.5
## How far off a ladder a climber's feet are, and between two of its rungs.
const LADDER_OFF := 0.36
const RUNG := 0.3
## A moving car is not climbed.
const PARKED := 1.0

var player: CharacterBody3D
## What is going on: {} or {"kind": "path" / "hang" / "ladder", ...}.
var doing := {}
var _left := Vector3.INF  # where the last step left the body
var _wait := 0.0


func setup(world: Node) -> void:
	player = world.player
	player.movers.append(self)


## Nobody is put back into the middle of a climb.
func may_save() -> bool:
	return doing.is_empty()


func let_go() -> void:
	if not doing.is_empty():
		_wait = AGAIN_AFTER
	doing = {}


func move_player(who: CharacterBody3D, delta: float) -> bool:
	_wait = maxf(0.0, _wait - delta)
	if not doing.is_empty() and who.global_position.distance_to(_left) > 0.3:
		let_go()  # (put somewhere else in the meantime)
	if doing.is_empty() and not _begin(who):
		return false
	match doing["kind"]:
		"path":
			_along(who, delta)
		"hang":
			_hang(who, delta)
		"ladder":
			_on_ladder(who, delta)
	_left = who.global_position
	return true


# --- Finding ------------------------------------------------------------------------------

func _begin(who: CharacterBody3D) -> bool:
	if _wait > 0.0 or GameState.carrying != "" or who.rolling > 0.0 or who.aiming:
		return false
	var way: Vector3 = who.wish()
	var moving := way.length() > 0.1
	if moving and _step_on_ladder(who, way.normalized()):
		return true
	if who.is_on_floor() or who.swimming:
		if not who.wants_to_jump():
			return false
		var speed := Vector2(who.velocity.x, who.velocity.z).length()
		var ledge := find(who, way.normalized() if moving else _ahead(who), LOWEST if not who.swimming else 0.9, HIGHEST, (1.0 if moving else 0.62) + speed * 0.08)
		if ledge.is_empty():
			return false
		if ledge.has("landing"):
			_vault(who, ledge, speed)
		elif ledge["room"] or ledge["thin"]:
			_climb_up(who, ledge)
		else:
			_start_hanging(who, ledge)
		who.jumped()
		return true
	if moving and who.velocity.y < 1.5:
		var ledge := find(who, way.normalized(), GRABBED.x, GRABBED.y, 0.75)
		if ledge.is_empty():
			return false
		if ledge.has("landing"):
			_vault(who, ledge, Vector2(who.velocity.x, who.velocity.z).length())
			return true
		if ledge["high"] < PULLED_UP and (ledge["room"] or ledge["thin"]):
			_climb_up(who, ledge)
			return true
		if ledge["high"] > HANG - 0.65:
			_start_hanging(who, ledge)
			return true
	return false


func _ahead(who: Node3D) -> Vector3:
	return Vector3(0, 0, -1).rotated(Vector3.UP, who.facing())


## What there is to get over or up on that way: {"edge" (on the brink), "normal" (out of the
## face, flat), "high", "room" (to be there, on top), "thin" (nothing to stand on, but the
## other side is free), and "landing" when it can be vaulted}. {} when there is nothing.
func find(who: CharacterBody3D, way: Vector3, lowest: float, highest: float, reach: float) -> Dictionary:
	var feet := who.global_position
	var over := highest + 0.2
	var roof := _ray(feet + Vector3.UP * 0.6, feet + Vector3.UP * (over + 0.1))
	if not roof.is_empty():
		over = roof["position"].y - feet.y - 0.1
	var face := {}
	var h := 0.35
	while h < minf(over, highest):
		var from := feet + Vector3.UP * h
		var hit := _ray(from, from + way * (reach + 0.3))
		h += 0.3
		if hit.is_empty() or absf(hit["normal"].y) > 0.35:
			continue
		if face.is_empty() or _flat(hit["position"] - feet).length() < _flat(face["position"] - feet).length() - 0.1:
			face = hit
	if face.is_empty():
		return {}
	var normal := _flat(face["normal"]).normalized()
	if normal.dot(way) > -0.6 or _flat(face["position"] - feet).length() > reach + 0.1:
		return {}
	var at := Vector3(face["position"].x, feet.y, face["position"].z)
	# The air over the top: not in reach if the face goes on up past it.
	if not _ray(feet + Vector3.UP * over, at - normal * 0.2 + Vector3.UP * over).is_empty():
		return {}
	var top := {}
	for depth: float in [0.04, 0.18]:
		var above := at - normal * depth + Vector3.UP * over
		var hit := _ray(above, above + Vector3.DOWN * (over - lowest * 0.8))
		if not hit.is_empty() and (top.is_empty() or hit["position"].y > top["position"].y):
			top = hit
	if top.is_empty() or top["normal"].y < 0.75:
		return {}
	var car: Object = top["collider"] if (top["collider"] as CollisionObject3D).collision_layer & 4 else null
	var y: float = top["position"].y
	if car:
		if absf(car.speed) > PARKED:
			return {}
		# (What stops a body is a box round the whole car. What it goes over is the car.)
		y = _car_top(car, at - normal * 0.3)
	if y - feet.y < lowest or y - feet.y > highest:
		return {}
	var edge := Vector3(at.x, y, at.z)
	var out := {"edge": edge, "normal": normal, "high": y - feet.y, "room": false, "thin": false}
	if y - feet.y <= VAULTED:
		var landing := _other_side(who, edge, normal, car)
		if landing != Vector3.INF:
			out["landing"] = landing
			return out
	if car and y < top["position"].y - 0.2:
		return {}  # (its bonnet from the front: the box is no place to stand)
	var on_top := edge - normal * 0.42
	var ground := _ray(on_top + Vector3.UP * 0.4, on_top + Vector3.DOWN * 0.3)
	if ground.is_empty():
		out["thin"] = who.fits(edge - normal * 0.62 + Vector3.DOWN * 0.5, who.LOW_HEIGHT)
	else:
		out["room"] = who.fits(Vector3(on_top.x, ground["position"].y, on_top.z), who.LOW_HEIGHT)
	return out


## Where the feet come down beyond something low, or INF if it is too wide or there is no
## room there. (Something deep behind it is fine: that is a fall.)
func _other_side(who: CharacterBody3D, edge: Vector3, normal: Vector3, car: Object) -> Vector3:
	var over := edge + Vector3.UP * 0.5
	var across := 0.5
	while across <= VAULT_ACROSS:
		var there := edge - normal * across
		if not _ray(over + normal * 0.3, over - normal * (across + 0.35), car).is_empty():
			return Vector3.INF
		var ground := _ray(there + Vector3.UP * 0.35, there + Vector3.DOWN * 8.0, car)
		var landing := Vector3(there.x, maxf(edge.y - 1.35, ground["position"].y if not ground.is_empty() else -INF), there.z)
		if (ground.is_empty() or ground["position"].y < edge.y - 0.4) and who.fits(landing, who.LOW_HEIGHT):
			return landing
		across += 0.2
	return Vector3.INF


## How high a car is there, by the shapes it is drawn with.
static func _car_top(car: Node3D, at: Vector3) -> float:
	var z := (car.global_transform.affine_inverse() * at).z
	var high := 0.0
	for part: Dictionary in car.def.get("model", {}).get("parts", []):
		if part.get("type", "") != "loft" or part.has("offset"):
			continue
		var sections: Array = part["sections"]
		for i in sections.size() - 1:
			if z >= sections[i][0] and z <= sections[i + 1][0]:
				high = maxf(high, remap(z, sections[i][0], sections[i + 1][0], sections[i][4], sections[i + 1][4]))
	return car.global_position.y + (high if high > 0.0 else 1.0)


func _ray(from: Vector3, to: Vector3, but_for: Object = null) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, SOLID)
	query.exclude = [player.get_rid()] if but_for == null else [player.get_rid(), (but_for as CollisionObject3D).get_rid()]
	return player.get_world_3d().direct_space_state.intersect_ray(query)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


# --- Moving along ---------------------------------------------------------------------------

## A move that is known from its first step to its last: "marks" of [when, where, how far the
## pose is on].
func _start_along(who: CharacterBody3D, pose: String, marks: Array, normal: Vector3, leaving: Vector3) -> void:
	who.take_over(pose)
	who.set_facing(atan2(normal.x, normal.z))
	doing = {"kind": "path", "marks": marks, "time": 0.0, "leaving": leaving}


func _along(who: CharacterBody3D, delta: float) -> void:
	var marks: Array = doing["marks"]
	doing["time"] += delta
	var time: float = doing["time"]
	var last := marks.size() - 1
	if time >= marks[last][0]:
		who.global_position = marks[last][1]
		who.hand_back(doing["leaving"])
		# (What is left of this step belongs to the way on, or a run would falter here.)
		who.move_and_collide(_flat(doing["leaving"]) * (time - marks[last][0]))
		who.did.emit(&"strength", 0.7)
		who.done_well.emit(0.015)
		doing = {}
		return
	var i := 0
	while time > marks[i + 1][0]:
		i += 1
	var a: Array = marks[i]
	var b: Array = marks[i + 1]
	var before: Array = marks[maxi(i - 1, 0)]
	var after: Array = marks[mini(i + 2, last)]
	var share: float = (time - a[0]) / (b[0] - a[0])
	# (Round the corners of the way, not through them.)
	var smooth: Vector3 = a[1].cubic_interpolate(b[1], before[1], after[1], share)
	who.global_position = a[1].lerp(b[1], share).lerp(smooth, 0.6)
	who.body().stage(lerpf(a[2], b[2], share))


func _vault(who: CharacterBody3D, ledge: Dictionary, speed: float) -> void:
	var pace := clampf(speed, VAULT_SPEED.x, VAULT_SPEED.y)
	var edge: Vector3 = ledge["edge"]
	var normal: Vector3 = ledge["normal"]
	var landing: Vector3 = ledge["landing"]
	# Straight over it, from where they stand beside it.
	var feet := who.global_position
	var side := normal.cross(Vector3.UP)
	var beside := side * side.dot(feet - edge)
	var over := edge.y - 0.1
	var places: Array = [
		[feet, 0.0],
		[_at(edge + beside + normal * 0.28, minf(over, maxf(feet.y, edge.y - 0.45))), 0.3],
		[_at(edge + beside - normal * 0.12, over), 0.45],
		[_at(landing + beside + normal * 0.45, over), 0.72],
		[landing + beside, 1.0]]
	if not who.fits(landing + beside, who.LOW_HEIGHT):
		return _climb_up(who, ledge)
	var marks: Array = []
	var time := 0.0
	var before := feet
	for place: Array in places:
		var way: Vector3 = place[0] - before
		if marks.is_empty() or way.length() > 0.02:
			time += maxf(_flat(way).length() / pace, absf(way.y) / 6.0) if not marks.is_empty() else 0.0
			marks.append([time, place[0], place[1]])
			before = place[0]
	_start_along(who, "vault", marks, normal, -normal * pace * (0.9 if who.wish().length() > 0.1 else 0.3) + Vector3.DOWN)
	Audio.play_at("sounds/footstep_2.wav", edge, -8.0, 0.8)


static func _at(p: Vector3, y: float) -> Vector3:
	return Vector3(p.x, y, p.z)


## Up on an edge: into the pose at the height the feet are at already, and on from there.
func _climb_up(who: CharacterBody3D, ledge: Dictionary) -> void:
	var normal: Vector3 = ledge["normal"]
	var feet := who.global_position
	var side := normal.cross(Vector3.UP)
	var edge: Vector3 = ledge["edge"] + side * side.dot(feet - ledge["edge"])
	var steps: Array = UP if ledge["room"] or not ledge["thin"] else UP.slice(0, 3) + ACROSS
	var low := feet.y - edge.y
	var from := 0
	while from < 2 and steps[from + 1][1] < low:
		from += 1
	var first := clampf(inverse_lerp(steps[from][1], steps[from + 1][1], low), 0.0, 1.0)
	var share: float = lerpf(steps[from][0], steps[from + 1][0], first)
	var start := edge + normal * lerpf(steps[from][2], steps[from + 1][2], first) + Vector3.UP * lerpf(steps[from][1], steps[from + 1][1], first)
	var reached := 0.08 + feet.distance_to(start) / 5.0
	var marks: Array = [[0.0, feet, share], [reached, start, share]]
	for step: Array in steps:
		if step[0] > share + 0.02:
			marks.append([reached + (step[0] - share) * UP_SECONDS, edge + normal * step[2] + Vector3.UP * step[1], step[0]])
	_start_along(who, "mantle", marks, normal, -normal * (3.4 if who.wish().dot(normal) < -0.1 else 0.0) + (Vector3.ZERO if ledge["room"] else Vector3.DOWN))
	Audio.play_at("sounds/footstep_3.wav", edge, -10.0, 0.7)


# --- Hanging --------------------------------------------------------------------------------

func _start_hanging(who: CharacterBody3D, ledge: Dictionary) -> void:
	var normal: Vector3 = ledge["normal"]
	who.take_over("mantle")
	who.set_facing(atan2(normal.x, normal.z))
	doing = {"kind": "hang", "edge": ledge["edge"], "normal": normal, "for": 0.0, "pushed": who.wish().length() > 0.1, "sway": 0.0}
	Audio.play_at("sounds/footstep_3.wav", ledge["edge"], -8.0, 0.6)


func _hang(who: CharacterBody3D, delta: float) -> void:
	var normal: Vector3 = doing["normal"]
	var edge: Vector3 = doing["edge"]
	doing["for"] += delta
	var way: Vector3 = who.wish()
	var toward := -way.dot(normal)
	var pushes := toward > 0.5
	if not pushes:
		doing["pushed"] = false  # (what brought them here is not yet asking for more)
	if who.wants_to_jump() or (pushes and not doing["pushed"]) or (pushes and doing["for"] > 0.5):
		who.jumped()
		var ledge := _ledge_at(who, edge, normal)
		if not ledge.is_empty() and (ledge["room"] or ledge["thin"]):
			_climb_up(who, ledge)
			return
	if Input.is_action_just_pressed("crouch") or (toward < -0.5 and doing["for"] > 0.25):
		who.hand_back(normal * 0.6)
		let_go()
		return
	# Hand over hand along it, as far as there is an edge.
	var side := Vector3.UP.cross(normal)
	var along := way.dot(side)
	if absf(along) > 0.5:
		var there := edge + side * signf(along) * (SHIMMY * delta)
		var next := _ledge_at(who, there + side * signf(along) * 0.3, normal)
		if not next.is_empty() and absf(next["edge"].y - edge.y) < 0.15:
			doing["edge"] = Vector3(there.x, next["edge"].y, there.z)
			doing["sway"] += delta * 1.6
	var feet: Vector3 = doing["edge"] + normal * UP[0][2] + Vector3.DOWN * HANG
	who.global_position = who.global_position.move_toward(feet, 6.0 * delta)
	who.velocity = Vector3.ZERO
	# (Going along it the body pulls itself up a little at every reach.)
	who.body().stage(0.09 * (1.0 - cos(doing["sway"] * TAU)) * 0.5)


## The same edge a little further on: as `find` has it.
func _ledge_at(who: CharacterBody3D, edge: Vector3, normal: Vector3) -> Dictionary:
	var over := edge + Vector3.UP * 0.35
	if not _ray(over + normal * 0.4, over - normal * 0.2).is_empty():
		return {}
	var hit := {}
	for depth: float in [0.04, 0.18]:
		if hit.is_empty():
			hit = _ray(over - normal * depth, over - normal * depth + Vector3.DOWN * 0.7)
	var body := edge + normal * (UP[0][2] + 0.02) + Vector3.DOWN * HANG
	if hit.is_empty() or not _ray(body + Vector3.UP, body + Vector3.UP + normal.cross(Vector3.UP) * 0.3).is_empty():
		return {}
	var at := Vector3(edge.x, hit["position"].y, edge.z)
	var on_top := at - normal * 0.42
	var ground := _ray(on_top + Vector3.UP * 0.4, on_top + Vector3.DOWN * 0.3)
	return {"edge": at, "normal": normal, "high": HANG,
		"room": not ground.is_empty() and who.fits(Vector3(on_top.x, ground["position"].y, on_top.z), who.LOW_HEIGHT),
		"thin": ground.is_empty() and who.fits(at - normal * 0.62 + Vector3.DOWN * 0.5, who.LOW_HEIGHT)}


# --- Ladders --------------------------------------------------------------------------------

## Walking, falling or swimming into a ladder from the side it is climbed on.
func _step_on_ladder(who: CharacterBody3D, way: Vector3) -> bool:
	for ladder: Node3D in Nearby.around(&"ladder", who.global_position, 1.0):
		var feet := who.global_position
		if way.dot(ladder.out) > -0.6 or feet.y < ladder.bottom.y - 1.0 or feet.y > ladder.top.y - 0.5:
			continue
		var from := _flat(feet - ladder.bottom)
		var side: Vector3 = ladder.out.cross(Vector3.UP)
		if from.dot(ladder.out) > 0.0 and from.dot(ladder.out) < 0.75 and absf(from.dot(side)) < 0.4:
			take(ladder, false)
			return true
	return false


## Onto a ladder: where the body is on it, or (from the top) turned round and over the brink.
func take(ladder: Node3D, from_top: bool) -> void:
	player.take_over("climb")
	player.set_facing(atan2(ladder.out.x, ladder.out.z))
	var length: float = ladder.top.y - ladder.bottom.y
	var up := length - 1.1 if from_top else clampf(player.global_position.y - ladder.bottom.y, 0.0, length - 1.1)
	doing = {"kind": "ladder", "ladder": ladder, "up": maxf(0.0, up), "rung": 0.0, "from": player.global_position, "on": 0.0}
	_left = player.global_position


func _on_ladder(who: CharacterBody3D, delta: float) -> void:
	var ladder: Node3D = doing["ladder"]
	if not is_instance_valid(ladder):
		who.hand_back(Vector3.ZERO)
		return let_go()
	var up: float = doing["up"]
	var foot: Vector3 = ladder.bottom + ladder.out * LADDER_OFF
	doing["on"] = minf(1.0, doing["on"] + delta * 5.0)
	var input := Input.get_axis("move_back", "move_forward")
	var fast := Input.is_action_pressed("run")
	var speed := input * (LADDER_FAST if fast else LADDER_SPEED)
	var slides := (input < -0.1 and fast) or Input.is_action_pressed("crouch")
	if slides:
		speed = -LADDER_SLIDE
	if doing["on"] < 1.0:
		speed = 0.0
	if who.wants_to_jump() and doing["on"] >= 1.0:
		who.jumped()
		who.set_facing(atan2(-ladder.out.x, -ladder.out.z))
		who.hand_back(ladder.out * 3.2 + Vector3.UP * 2.5)
		return let_go()
	var length: float = ladder.top.y - ladder.bottom.y
	up += speed * delta
	if up > length - 1.0 and speed > 0.0:
		var brink := Vector3(ladder.bottom.x, ladder.top.y, ladder.bottom.z)
		var ledge := {"edge": brink, "normal": ladder.out, "high": 1.0, "room": true, "thin": false}
		if who.fits(brink - ladder.out * 0.42 + Vector3.UP * 0.03):
			_climb_up(who, ledge)
			return
	up = clampf(up, 0.0, length - 1.0)
	var feet := foot + Vector3.UP * up
	if speed < 0.0:
		# Down on the ground, or low enough in the water to swim.
		var ground := _ray(feet + Vector3.UP * 0.6, feet + Vector3.DOWN * 0.06)
		if not ground.is_empty() or up <= 0.0 or (who.sea_depth(feet) >= who.FLOAT_DEPTH):
			if not ground.is_empty():
				feet.y = ground["position"].y + 0.01
			who.global_position = feet
			who.hand_back(Vector3.ZERO)
			return let_go()
	if floorf(up / RUNG) != floorf(doing["up"] / RUNG) and not slides:
		Audio.play_at("sounds/footstep_%d.wav" % (1 + int(up / RUNG) % 3), feet, -14.0, 1.5)
	doing["up"] = up
	who.global_position = doing["from"].lerp(feet, smoothstep(0.0, 1.0, doing["on"]))
	who.velocity = Vector3.UP * speed
	who.body().stage(0.25 if slides else fposmod(up / (RUNG * 2.0), 1.0))
