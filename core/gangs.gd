extends Node3D
## The gangs of the region (content/**/gangs/*.json): their colours, whose streets are whose,
## and what each of them thinks of you.
##
##   "shirts", "pants"     what they are known by
##   "districts", "blocks" their turf: districts by name, or blocks of a city without them
##   "rivals"              whose trouble is their joy
##   "armed"               how many of them carry a gun (0 to 1)
##
## On their own streets a few of them stand on a corner. Come close and they tell you to
## move on; stay, and they tell you once more; stay, and they come at you together. Leave
## when you are told and that is the end of it. What you do to one, the rest hear of:
## `standing` goes from -100 to 100. Far down, they do not bother with the warning. Far up,
## they greet you, and whoever goes for you near them has them to deal with too.

const Strangers := preload("res://core/strangers.gd")
const Screen := preload("res://core/screen.gd")

const EVERY := 0.25
const FRIENDS_FROM := 40.0
const ENEMIES_FROM := -40.0
## What it does to it: a blow, one of them brought down, a rival hit, a rival brought down,
## someone helped out on their streets, a weapon held on one of them.
const ACTS := {"aimed": -6.0, "blow": -8.0, "down": -18.0, "rival_blow": 3.0, "rival_down": 8.0, "helped": 5.0}
## How near you are to them (m) when they mind, and when it is forgotten.
const TOO_NEAR := 5.0
const FAR_ENOUGH := 9.0
const ON_SIGHT := 13.0
## Seconds you have from the first warning to the second, and from that to the blows.
const PATIENCE := 6.0
const LAST_PATIENCE := 4.5
const AGAIN_AFTER := 40.0
const AT_ONCE := 3
## Put on their corner this far from you (m), out of sight.
const SET_UP := Vector2(40.0, 100.0)
const MOST_CORNERS := 2
const TRY_EVERY := 4.0

## You hurt one of theirs, and they are your enemies.
signal wronged(gang: String)

class Post:
	var gang := ""
	var members: Array[Node3D] = []
	var places: Array[Vector3] = []
	var to_come: Array[Vector3] = []  # where those stand who are not there yet
	var middle := Vector3.ZERO
	## "idle", "warned", "warned_twice", "fight".
	var mood := "idle"
	var time := 0.0
	var quiet_until := 0.0

var world: Node
var rng := RandomNumberGenerator.new()
var standing: Dictionary = {}  # gang id -> -100 to 100
var corners: Array[Post] = []
var _tick := 0.0
var _now := 0.0
var _try_in := 1.0


func setup(p_world: Node) -> void:
	world = p_world
	rng.seed = hash("gangs")


func save() -> Dictionary:
	return {"standing": standing.duplicate()} if standing.values().any(func(v: float) -> bool: return v != 0.0) else {}


func restore(data: Dictionary) -> void:
	standing.clear()
	for id: String in data.get("standing", {}):
		standing[id] = clampf(float(data["standing"][id]), -100.0, 100.0)


func of_you(gang: String) -> float:
	return standing.get(gang, 0.0)


## What they think of you moves; past a line that matters, you hear of it.
func moved(gang: String, by: float) -> void:
	var was := of_you(gang)
	var now := clampf(was + by, -100.0, 100.0)
	standing[gang] = now
	var called := Content.display_name(Content.kinds("gangs").get(gang, {"id": gang}))
	if was > ENEMIES_FROM and now <= ENEMIES_FROM:
		GameState.notify(Content.t("gang_enemies", [called]))
	elif was < FRIENDS_FROM and now >= FRIENDS_FROM:
		GameState.notify(Content.t("gang_friends", [called]))


## You did something to one of theirs: they mind, and their rivals do not.
func hurt_one(person: Node3D) -> void:
	var gang: String = person.get_meta(&"gang", "")
	if gang == "":
		return
	var down: bool = person.health <= 0.0
	moved(gang, ACTS["down"] if down else ACTS["blow"])
	if of_you(gang) <= ENEMIES_FROM:
		wronged.emit(gang)
	for rival: String in Content.kinds("gangs")[gang].get("rivals", []):
		moved(rival, ACTS["rival_down"] if down else ACTS["rival_blow"])
	for corner in corners:
		if person in corner.members:
			corner.mood = "fight"
			corner.time = 0.0


## You hold a weapon on one of them: that is all the warning there is.
func aimed_at(person: Node3D) -> void:
	for corner in corners:
		if person in corner.members and corner.mood != "fight":
			moved(corner.gang, ACTS["aimed"])
			_say(corner, "gang_attack")
			_go_for(corner, world.player)


## Whose streets are these ("": nobody's)?
func turf_at(at: Vector3, block := Vector2i(-1, -1)) -> String:
	var kinds := Content.kinds("gangs")
	var district: String = world.district_at(at) if world.has_method("district_at") else ""
	for id: String in kinds:
		var gang: Dictionary = kinds[id]
		if district != "" and district in gang.get("districts", []):
			return id
		if district == "" and gang.get("blocks", []).any(func(b: Array) -> bool: return Vector2i(int(b[0]), int(b[1])) == block):
			return id
	return ""


func helped_out(at: Vector3) -> void:
	var gang := turf_at(at)
	if gang != "":
		moved(gang, ACTS["helped"])


func _process(delta: float) -> void:
	for corner in corners:
		if not corner.to_come.is_empty():
			if Screen.my_turn():
				_one_more(corner)
			return  # (they are a gang once all of them are there)
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = EVERY
	_now += EVERY
	_try_in -= EVERY
	if _try_in <= 0.0:
		if Screen.my_turn():  # (else at the next tick)
			_try_in = TRY_EVERY
			_stand_somewhere()
	for corner: Post in corners.duplicate():
		_keep(corner)


# --- Their corners -------------------------------------------------------------------------

func _stand_somewhere() -> void:
	var scenarios: Node = world.systems.get("scenarios")
	if corners.size() >= MOST_CORNERS or scenarios == null:
		return
	var here: Vector3 = world.wanted.player_position()
	var camera := get_viewport().get_camera_3d()
	var beside := Nearby.around(&"npc", here, SET_UP.y + 20.0)
	for attempt in (0 if beside.is_empty() else 6):
		var person: Node3D = beside[rng.randi() % beside.size()]
		if person.role != &"pedestrian" or person._abroad:
			continue
		var gang := turf_at(person.global_position, person.block)
		if gang == "" or corners.any(func(c: Post) -> bool: return c.gang == gang):
			continue
		for spot: Dictionary in scenarios.spots(person):
			var gap := _flat(spot["at"], here)
			if spot["place"] != "corner" or gap < SET_UP.x or gap > SET_UP.y or turf_at(spot["at"], person.block) != gang:
				continue
			if camera and camera.is_position_in_frustum(spot["at"]) and gap < 75.0 and world.wanted._clear_line(here, spot["at"], false):
				continue
			stand_at(gang, spot["at"], scenarios._inward(person._ring_points(person.block), spot["side"]), false)
			return


## A few of a gang on a corner: one with his back to the houses, the others before him. All
## of them at once, or one in a picture (`_one_more`).
func stand_at(gang: String, at: Vector3, to_the_houses: Vector3, at_once := true) -> Post:
	var corner := Post.new()
	corner.gang = gang
	corner.middle = at
	var along := Vector3(-to_the_houses.z, 0.0, to_the_houses.x)
	corner.to_come.assign([to_the_houses * 0.75, along * 0.95 - to_the_houses * 0.15, -along * 0.9 - to_the_houses * 0.25, along * 2.1 + to_the_houses * 0.6])
	corner.to_come.resize(rng.randi_range(3, 4))
	corners.append(corner)
	while at_once and not corner.to_come.is_empty():
		_one_more(corner)
	return corner


func _one_more(corner: Post) -> void:
	var what: Dictionary = Content.kinds("gangs")[corner.gang]
	var shirts: Array = what["shirts"]
	var place: Vector3 = corner.middle + corner.to_come.pop_front()
	var one := Strangers.make(world, self, rng, place, &"gang", {"shirt": String(shirts[corner.members.size() % shirts.size()]), "pants": what.get("pants", "dark"), "hijab": false})
	one.set_meta(&"gang", corner.gang)
	if rng.randf() < float(what.get("armed", 0.0)):
		one.arm("base.pistol")
	one.fighter = true
	corner.members.append(one)
	corner.places.append(place)
	if corner.to_come.is_empty():
		for i in corner.members.size():
			if is_instance_valid(corner.members[i]):
				_settle(corner, i)


func _settle(corner: Post, i: int) -> void:
	var one := corner.members[i]
	var way: Array = [corner.places[i]] if _flat(one.position, corner.places[i]) > 0.2 else []
	one.remove_from_group("fair_game")
	one.do({"way": way, "face": corner.middle, "pose": ["stand", "talk", "talk", "phone"][i], "seconds": 9999.0, "company": corner.members})


func _keep(corner: Post) -> void:
	corner.members = corner.members.filter(func(m: Variant) -> bool: return is_instance_valid(m))
	if corner.members.is_empty():
		corners.erase(corner)
		return
	corner.time += EVERY
	var fighting := 0
	for i in corner.members.size():
		var one := corner.members[i]
		if one.state == "fight":
			fighting += 1
		elif one.state == "walk" and one.visible and i < corner.places.size():
			_settle(corner, i)
	var you: Node3D = world.player
	var near := INF
	for one in corner.members:
		if one.state == "busy":
			near = minf(near, _flat(one.global_position, you.global_position))
	if you.vehicle != null or not corner.members[0].visible:
		near = INF
	_help_a_friend(corner)
	match corner.mood:
		"idle":
			if _now < corner.quiet_until:
				return
			if of_you(corner.gang) <= ENEMIES_FROM and near < ON_SIGHT:
				_say(corner, "gang_enemy")
				_go_for(corner, you)
			elif near < TOO_NEAR:
				if of_you(corner.gang) >= FRIENDS_FROM:
					_say(corner, "gang_hello")
					corner.quiet_until = _now + AGAIN_AFTER * 2.0
				else:
					_warn(corner, "warned", "gang_warn")
		"warned", "warned_twice":
			if near > FAR_ENOUGH:
				corner.mood = "idle"
				corner.quiet_until = _now + 5.0
				_all_settle(corner)
			elif corner.time > (PATIENCE if corner.mood == "warned" else LAST_PATIENCE) and near < TOO_NEAR + 1.5:
				if corner.mood == "warned":
					_warn(corner, "warned_twice", "gang_last_warn")
				else:
					_say(corner, "gang_attack")
					_go_for(corner, you)
		"fight":
			if fighting == 0 and corner.time > 3.0:
				corner.mood = "idle"
				corner.quiet_until = _now + AGAIN_AFTER
				_all_settle(corner)


func _all_settle(corner: Post) -> void:
	for i in corner.members.size():
		if corner.members[i].state == "busy" or corner.members[i].state == "walk":
			_settle(corner, i)


## All of them look at you, and one says it.
func _warn(corner: Post, mood: String, line: String) -> void:
	corner.mood = mood
	corner.time = 0.0
	for i in corner.members.size():
		var one := corner.members[i]
		if one.state == "busy":
			one.do({"face": world.player, "pose": "point" if i == 1 % corner.members.size() else "stand", "seconds": 9999.0, "company": corner.members})
	_say(corner, line)


func _go_for(corner: Post, whom: Node3D) -> void:
	corner.mood = "fight"
	corner.time = 0.0
	var sent := 0
	for one in corner.members:
		if sent < AT_ONCE and (one.state == "busy" or one.state == "walk") and one.go("fight"):
			one._foe = whom
			one._state_time = one.FIGHT_SECONDS * 2.0
			if whom == world.player:
				one.add_to_group("fair_game")  # (they went for you: hitting back is no crime)
			sent += 1


## Friends of yours do not stand by while someone goes for you.
func _help_a_friend(corner: Post) -> void:
	if of_you(corner.gang) < FRIENDS_FROM or corner.mood == "fight":
		return
	for other: Node3D in Nearby.around(&"npc", world.player.global_position, 14.0):
		if other.state == "fight" and other._foe == world.player and not other in corner.members and _flat(other.global_position, corner.middle) < 22.0:
			_say(corner, "gang_with_you")
			_go_for(corner, other)
			return


func _say(corner: Post, line: String) -> void:
	var reactions: Node = world.systems.get("reactions")
	if reactions:
		reactions.say(corner.members[mini(1, corner.members.size() - 1)], line, true)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
