extends Node
## What people say to each other about what has happened (content/regions/<region>/talk/): now
## and then somebody you walk past in the street has a word about something you did, or that
## was done to the town because of it. A file has what must be so ("if", as in a mission) and
## its "lines". Each is said once before any is said again, and nothing is while you are at a
## job, at the wheel or wanted.

## Somebody this near (m) and before you, so often looked for (s).
const NEAR := 5.0
const LOOK := 1.5
## Quiet for so long after a line (s).
const HUSH := Vector2(70.0, 150.0)

var world: Node
var _look := LOOK
var _quiet := 30.0
var _heard := {}
var _dice := RandomNumberGenerator.new()


func setup(p_world: Node) -> void:
	_dice.seed = randi()
	world = p_world


func restore(_data: Dictionary) -> void:
	_heard.clear()


func _process(delta: float) -> void:
	_quiet -= delta
	_look -= delta
	if _look > 0.0:
		return
	_look = LOOK
	if _quiet > 0.0 or world.systems["missions"].run or world.player.vehicle or world.player.busy or world.wanted.stars > 0:
		return
	var who := passing()
	if who and tell(who):
		_quiet = _dice.randf_range(HUSH.x, HUSH.y)


## Somebody of the street on their way past you, or null.
func passing() -> Node3D:
	var you: Vector3 = world.player.global_position
	var ahead := Vector3.FORWARD.rotated(Vector3.UP, world.player.facing())
	for one: Node3D in Nearby.around(&"npc", you, NEAR):
		var to := one.global_position - you
		if one.get("role") == &"pedestrian" and one.state == "walk" and one.visible and to.length() < NEAR and ahead.dot(to) > 0.0:
			return one
	return null


## What there is to be said as things are now and has not been said yet: all of it again once
## it all has.
func going_round() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var missions: Node = world.systems["missions"]
	for def: Dictionary in Content.kinds("talk").values():
		if missions.holds(def["if"]):
			out.append_array(def["lines"])
	var fresh := out.filter(func(line: Dictionary) -> bool: return not _heard.has(line["en"]))
	if fresh.is_empty() and not out.is_empty():
		_heard.clear()
		return out
	return fresh


func tell(who: Node3D) -> bool:
	var lines := going_round()
	if lines.is_empty():
		return false
	var line := lines[_dice.randi() % lines.size()]
	_heard[line["en"]] = true
	GameState.say(Content.t("bystander"), Content.words(line), who)
	return true
