extends Node3D
## What people stop for: a bench, a queue at a stall, two or three to talk to, a wall to
## lean on, a bus to wait for. Each is a line of data (content/**/scenarios/*.json): where it
## can be done, when, by how many, how it looks and for how long. People on their round
## (core/person.gd) leave it for one, and go back to it afterwards.
##
## Someone nobody can see is simply there, doing it, when somebody comes to look; someone
## you can see walks over. So about SHARE of the people of a street are busy with something
## before you have done anything, and nobody is ever seen to appear at it.
##
## The beach and the pier have no rounds: who is there comes when you come near, and goes.
##
##   "place"     bench, shelter (its seat), stop (beside it), stall, wall, corner (a clear bit of pavement), front (before
##               one of "shops"), round (their own way round the block), sand, shore, pier
##   "hours"     [from, to], past midnight too
##   "weight"    how often, against the others that would do
##   "people"    [least, most] who do it together
##   "pose"      a pose, or several: the first their body knows
##   "acts"      what they do now and then meanwhile (Motion.CLIPS): one of them every 8 to 20 s
##   "prop"      what they have in their hands (core/hand_props.gd), or several: one of them
##   "seconds"   [least, most]
##   "pace"      how fast (m/s), for "round" and "shore", and to get there
##   "into"      looking in at the shop, not out at the street
##   "dry"       not in the rain
##   "wet"       only in the rain
##   "sport"     only in clothes to run in
##   "districts" only there

const PersonScript := preload("res://core/person.gd")
const PierBuilder := preload("res://core/pier_builder.gd")
const Strangers := preload("res://core/strangers.gd")
const Dog := preload("res://core/dog.gd")
const HandProps := preload("res://core/hand_props.gd")

const EVERY := 0.25
## Everyone is asked once in this long (s).
const ROUND_IN := 2.0
## How many of the people of the street are busy with something, at most.
const SHARE := 0.55
## And in the rain, when whoever is out has an umbrella up or stands under something.
const SHARE_IN_RAIN := 0.9
## When it begins to rain, or stops, everyone has seen it after so many seconds.
const SEEN_IT := 5.0
## Seconds before someone who has done something does another thing.
const NOT_AGAIN := 25.0
## How far someone walks along their pavement for it (m).
const REACH := 22.0
const FILED := 32.0
## What was looked over or asked is forgotten when there is more of it than this: people and
## streets come and go.
const KEPT := 300
const SPOTS_FOR := 30.0
const PLACES := ["bench", "shelter", "stop", "stall", "wall", "corner", "front", "round", "sand", "shore", "pier"]
const OUT_OF_TOWN := ["sand", "shore", "pier"]
## One in this many has a dog, and never more than so many dogs.
const DOG_FOR := 9
const MOST_DOGS := 4
const VISITORS := 9
const VISITORS_LOW := 7
## The beach is looked over in stretches: so many columns of so many metres each.
const COLUMNS := 14
const COLUMN := 9.0
## Nobody is about on the beach while you are further from it than this (m).
const BEACH_FROM := Vector2(260.0, 130.0)  # (from the pier; from a shore that is all beach)

var world: Node
var rng := RandomNumberGenerator.new()
var _tick := 0.0
var _asked := 0
var _now := 0.0
## What can be done at this hour, in this weather, and when that was looked up.
var _on: Array[Dictionary] = []
var _on_at := -INF
var _was_raining := false
## Block -> {"at": when it was looked over, "spots": [{key, place, at, yaw, side, way, out, name}]}.
var _blocks: Dictionary = {}
var _taken: Dictionary = {}  # a spot's key -> who has it
var _again: Dictionary = {}  # a person's id -> when they may be asked again
var _busy := 0
var _busy_counting := 0
var _people := 0
var _shops: Array = []
## Vector2i place of FILED metres -> which of them are there.
var _shops_at: Dictionary = {}
var _shore: Array[Dictionary] = []  # {"dry", "wet", "column"}: a place on the sand, and the water's edge there
var _columns := 0
## Which stretch of the coast that is: how many columns along it its middle is from the pier.
var _coast_at := 0
var _visitors: Array[Node3D] = []
var _was_at := Vector3.INF
var _dogs: Array[Node3D] = []
## The first look at the street, before anyone has seen it: everyone is asked, and is there.
var _starting := true


func setup(p_world: Node) -> void:
	world = p_world
	rng.seed = hash("scenarios")
	for child in world.get_children():
		if child.has_meta("shops"):
			_shops = child.get_meta("shops")
	for i in _shops.size():
		_shops_at.get_or_add(_filed(_shops[i]["pos"]), []).append(i)


static func _filed(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / FILED), floori(at.z / FILED))


## The numbers of the shops that may be within so many metres of a place, in order.
func _shops_near(at: Vector3, metres: float) -> Array[int]:
	var out: Array[int] = []
	var from := _filed(at - Vector3(metres, 0.0, metres))
	var to := _filed(at + Vector3(metres, 0.0, metres))
	for x in range(from.x, to.x + 1):
		for z in range(from.y, to.y + 1):
			out.append_array(_shops_at.get(Vector2i(x, z), []))
	out.sort()
	return out


func _process(delta: float) -> void:
	_now += delta
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = EVERY
	_look_at_the_clock()
	var people: Array[Node] = world.npc_root.get_children()
	if people.is_empty():
		return
	var some := ceili(people.size() * EVERY / ROUND_IN)
	for k in (people.size() if _starting else some):
		if _asked >= people.size():
			_asked = 0
			_busy = _busy_counting
			_busy_counting = 0
			_people = people.size()
		_ask(people[_asked])
		_asked += 1
	_starting = false
	_look_after_visitors()


## What can be done now. (Looked up now and then: an hour is a minute long.)
func _look_at_the_clock() -> void:
	if _raining() != _was_raining:
		_was_raining = not _was_raining
		_on_at = -INF
		for id: int in _again:
			_again[id] = minf(_again[id], _now + rng.randf_range(0.0, SEEN_IT))
	if _now - _on_at < 5.0:
		return
	_on_at = _now
	_forget()
	_on.clear()
	var kinds := Content.kinds("scenarios")
	for id: String in kinds:
		if fits_now(kinds[id]):
			_on.append(kinds[id])


func _forget() -> void:
	if _again.size() > KEPT:
		for id: int in _again.keys():
			if not is_instance_id_valid(id):
				_again.erase(id)
	if _blocks.size() > KEPT / 4:
		for block: Vector2i in _blocks.keys():
			if _now - _blocks[block]["at"] > SPOTS_FOR:
				_blocks.erase(block)
	if _taken.size() > KEPT:
		for key: String in _taken.keys():
			_whose(key)


func fits_now(what: Dictionary) -> bool:
	if what.get("wet" if not _raining() else "dry", false):
		return false
	return world.shop_open(what.get("hours", [0, 24]), world.day_night.time_of_day)


func _raining() -> bool:
	return world.weather != null and world.weather.raining()


## How many of the people of the street are busy with something now.
func share() -> float:
	return SHARE_IN_RAIN if _was_raining else SHARE


func _district(at: Vector3) -> String:
	return world.district_at(at) if world.has_method("district_at") else ""


## One of the people of the street: still at something, or due for something?
func _ask(person: Node3D) -> void:
	if person.role != &"pedestrian":
		return
	var what: Dictionary = person.job.get("scenario", {})
	if not what.is_empty():
		_busy_counting += 1
		if not fits_now(what):
			if person.visible:
				person._state_time = minf(person._state_time, rng.randf_range(1.0, 6.0))
			else:
				person._back_to_walking()
		return
	_maybe_a_dog(person)
	if not idle(person):
		return
	var id := person.get_instance_id()
	if not _again.has(id):
		_again[id] = _now if _starting and rng.randf() < share() else _now + rng.randf_range(5.0, 40.0)
	if _again[id] > _now or (_busy >= int(_people * share()) and not _starting):
		return
	if not settle(person):
		_again[id] = _now + 6.0


## On their round, and with nothing else on their mind?
static func idle(person: Node3D) -> bool:
	return person.state == "walk" and person.role == &"pedestrian" and not person.is_crossing() and not person.posted() \
			and not person.needed and not person.backup and not person._abroad and person.reports.is_empty() \
			and person.is_processing() and not person.is_in_group("objective")


## Something for this person to do near where they are, if there is anything. Where nobody
## can see them (or they are only now put there: `at_once`) they are at it already, on any
## side of their block (or only on the one they are on: `here`).
func settle(person: Node3D, at_once := false, here := false) -> bool:
	_look_at_the_clock()
	at_once = at_once or _starting or not person.visible
	var side: int = wrapi(person._index - 1, 0, 4) if person.direction == 1 else person._index
	var by_place := {}
	for spot: Dictionary in spots(person):
		if spot["side"] != side and (here or not at_once):
			continue
		if _whose(spot["key"]) != null or (not at_once and _flat(spot["at"], person.position) > REACH):
			continue
		if not by_place.has(spot["place"]):
			by_place[spot["place"]] = []
		by_place[spot["place"]].append(spot)
	by_place["round"] = [{}]
	var district := _district(person.position)
	var could: Array[Dictionary] = []
	var weights := PackedFloat32Array()
	for what in _on:
		var where: Array = by_place.get(what["place"], [])
		if what["place"] == "front":
			where = where.filter(func(spot: Dictionary) -> bool: return not what.has("shops") or what["shops"].any(func(shop: String) -> bool: return String(spot["name"]).contains(shop)))
		if where.is_empty() or (what.has("districts") and not district in what["districts"]) or (what.get("sport", false) and not person._body.can_run_in_that()):
			continue
		could.append({"what": what, "where": where})
		weights.append(float(what.get("weight", 1.0)))
	while not could.is_empty():
		var pick := rng.rand_weighted(weights)
		var what: Dictionary = could[pick]["what"]
		var where: Array = could[pick]["where"]
		if begin(what, where[rng.randi() % where.size()], person, at_once):
			return true
		could.remove_at(pick)
		weights.remove_at(pick)
	return false


## Has them do `what` at `spot`, with whoever else it takes. False: not enough people.
func begin(what: Dictionary, spot: Dictionary, person: Node3D, at_once: bool) -> bool:
	var least := int(what.get("people", [1, 1])[0])
	var most := int(what.get("people", [1, 1])[1])
	var who: Array = [person]
	if most > 1:
		who.append_array(_others(person, rng.randi_range(least, most) - 1, at_once))
		if who.size() < least:
			return false
	var seconds := rng.randf_range(float(what["seconds"][0]), float(what["seconds"][1]))
	for i in who.size():
		_put(who[i], what, spot, i, who, seconds + rng.randf_range(0.0, 4.0), at_once)
	return true


## Who else could join: near them, or, unseen, from anywhere nobody is looking.
func _others(person: Node3D, count: int, unseen: bool) -> Array:
	var found := []
	for other: Node3D in world.npc_root.get_children():
		if found.size() >= count:
			break
		if other == person or not idle(other):
			continue
		if (unseen and (_starting or not other.visible)) or (not unseen and other.visible and other.block == person.block and _flat(other.position, person.position) < REACH):
			found.append(other)
	return found


func _put(person: Node3D, what: Dictionary, spot: Dictionary, place: int, who: Array, seconds: float, at_once: bool) -> void:
	_again[person.get_instance_id()] = _now + seconds + NOT_AGAIN
	var prop: Variant = what.get("prop", "")
	var job := {"scenario": what, "seconds": seconds, "pose": what.get("pose", "stand"), "prop": prop[rng.randi() % prop.size()] if prop is Array else prop}
	if what["place"] == "round":
		var way: Array = []
		for k in 4:
			way.append(person._ring[wrapi(person._index + k * person.direction, 0, 4)])
		job.merge({"way": way, "loop": true, "pace": float(what.get("pace", 3.0)), "carry": job["prop"]})
		if person.do(job) and what.has("pose"):
			person._body.set_pose(person.pose_of(what["pose"]))
		return
	if what.has("pace"):
		job["pace"] = float(what["pace"])
	var at: Vector3 = spot["at"]
	var yaw: float = spot["yaw"]
	var ahead := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var way: Array = spot.get("way", []).duplicate()
	if who.size() > 1:
		# In a ring, all of them looking at the middle of it.
		var turn := TAU * place / who.size() + yaw
		var out := Vector3(sin(turn), 0.0, cos(turn)) * (0.42 + 0.09 * who.size())
		at += out
		yaw = atan2(out.x, out.z)
		job["company"] = who
	elif spot["place"] == "stall" and int(spot["turn"]) > 0:
		ahead = spot["ahead"]
		yaw = atan2(-ahead.x, -ahead.z)
	if what.get("into", false):
		yaw += PI
	if place == 0:
		_taken[spot["key"]] = person
		job["spot"] = spot["key"]
	job["face"] = yaw
	if spot.has("out"):
		job["out"] = spot["out"].duplicate()
	if at_once:
		person.block = spot["block"]
		person.position = at
		person.rotation.y = yaw
	else:
		way.append(at)
		job["way"] = way
	person.do(job)


func _whose(key: String) -> Node3D:
	if not _taken.has(key):
		return null
	var who: Variant = _taken[key]
	if not is_instance_valid(who) or who.job.get("spot") != key:
		_taken.erase(key)
		return null
	return who


# --- Where ---------------------------------------------------------------------------------

## The places on the pavement round this person's block. (Kept a while: a bench a car has
## knocked over is no place to sit.)
func spots(person: Node3D) -> Array:
	var known: Dictionary = _blocks.get(person.block, {})
	if known.is_empty() or _now - known["at"] > SPOTS_FOR:
		known = {"at": _now, "spots": _look_round(person)}
		_blocks[person.block] = known
	return known["spots"]


func _look_round(person: Node3D) -> Array:
	var found: Array[Dictionary] = []
	var ring: Array[Vector3] = person._ring_points(person.block)
	var middle := (ring[0] + ring[2]) * 0.5
	var across := _flat(ring[0], ring[2]) * 0.5 + 4.0
	var solid: Array[Vector3] = []  # (what stands on the pavement: nobody stops to talk in it)
	for prop: Node3D in Nearby.around(&"prop", middle, across):
		var side := _side_of(ring, prop.global_position, 5.0)
		if side < 0 or prop.knocked:
			continue
		solid.append(prop.global_position)
		if prop.kind == "bench" or prop.kind == "shelter":
			_seats(found, prop, person.block, side)
	for item: Node3D in Nearby.around(&"world_item", middle, across):
		if not item.has_tag("vendor"):
			if String(item.item_id).ends_with(".bench"):
				solid.append(item.global_position)
				if _side_of(ring, item.global_position, 5.0) >= 0:
					_seats(found, item, person.block, _side_of(ring, item.global_position, 5.0))
			continue
		var side := _side_of(ring, item.global_position, 4.0)
		if side < 0 or String(item.key).begins_with("shop:"):
			continue
		solid.append(item.global_position)
		var front := -item.global_transform.basis.z
		var along := (ring[wrapi(side + 1, 0, 4)] - ring[side]).normalized()
		for turn in 4:
			var at := item.global_position + front * 1.25 + along * 0.85 * turn
			found.append({"key": "%s/%d" % [item.key, turn], "place": "stall", "at": at, "yaw": atan2(front.x, front.z), "side": side, "block": person.block, "turn": turn, "ahead": -along})
	_by_the_walls(found, person.block, ring, middle, across)
	# A clear bit of pavement, three to a side.
	for side in 4:
		var a := ring[side]
		var b := ring[wrapi(side + 1, 0, 4)]
		var in_from := _inward(ring, side)
		for share: float in [0.22, 0.5, 0.78]:
			var at: Vector3 = a.lerp(b, share) + in_from * (1.65 - person._lane)
			if solid.all(func(thing: Vector3) -> bool: return _flat(thing, at) > 1.9):
				found.append({"key": "corner/%s/%d/%.2f" % [person.block, side, share], "place": "corner", "at": at, "yaw": share * 9.0, "side": side, "block": person.block})
	var jumps: Node = world.systems.get("stunt_jumps")
	return found.filter(func(spot: Dictionary) -> bool: return not jumps.on_the_way(spot["at"])) if jumps else found


## Two to a bench, and by a bus shelter two on its seat and two standing. They come and go
## round the ends of it, not through its back.
func _seats(found: Array[Dictionary], thing: Node3D, block: Vector2i, side: int) -> void:
	var here := thing.global_transform
	var shelter: bool = thing.get("kind") == "shelter"
	var yaw := thing.global_rotation.y
	for i in 2:
		var end := -1.0 if i == 0 else 1.0
		var seat := here * (Vector3(-0.2 + 0.5 * end, 0.0, -0.12) if shelter else Vector3(0.42 * end, 0.0, 0.0))
		var round_it := here * Vector3((1.95 if shelter else 1.2) * end, 0.0, 0.7)
		var before := here * Vector3((1.95 if shelter else 1.2) * end, 0.0, -0.35)
		var spot := {"key": "%s/%d" % [thing.get_instance_id(), i], "place": "shelter" if shelter else "bench", "at": seat, "yaw": yaw,
				"side": side, "block": block, "way": [round_it, before], "out": [before, round_it]}
		if shelter:
			# (Beside it, on the feet: under the end of the roof, looking up the road.)
			found.append({"key": "%s/wait%d" % [thing.get_instance_id(), i], "place": "stop", "at": here * Vector3(1.85 * end, 0.0, 0.05 - 0.2 * i), "yaw": yaw + 0.5 * end, "side": side, "block": block})
		found.append(spot)


## Between two shops, back to the wall; and before the shops themselves.
func _by_the_walls(found: Array[Dictionary], block: Vector2i, ring: Array[Vector3], middle: Vector3, across: float) -> void:
	for i in _shops_near(middle, across):
		var shop: Dictionary = _shops[i]
		var pos: Vector3 = shop["pos"]
		var was: Dictionary = _shops[i - 1] if i > 0 else {}
		if _flat(pos, middle) > across:
			continue
		var side := _side_of(ring, pos, 3.5)
		if side < 0:
			continue
		var facing := -_inward(ring, side)
		var yaw := atan2(-facing.x, -facing.z)
		found.append({"key": "front/%s" % pos, "place": "front", "name": shop["name"], "at": pos + facing * 0.1, "yaw": yaw, "side": side, "block": block})
		if not was.is_empty() and _flat(was["pos"], pos) < 7.5 and _side_of(ring, was["pos"], 3.5) == side:
			var at: Vector3 = (pos + (was["pos"] as Vector3)) * 0.5 - facing * (1.6 - 0.34)
			at.y = ring[side].y
			found.append({"key": "wall/%s" % pos, "place": "wall", "at": at, "yaw": yaw, "side": side, "block": block})


## Which side of a block something on its pavement is on, or -1.
static func _side_of(ring: Array[Vector3], at: Vector3, within: float) -> int:
	var side := -1
	for i in 4:
		var a := Vector2(ring[i].x, ring[i].z)
		var b := Vector2(ring[(i + 1) % 4].x, ring[(i + 1) % 4].z)
		var p := Vector2(at.x, at.z)
		var gap := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
		if gap < within:
			within = gap
			side = i
	return side


## From the kerb to the houses, on one side of a block.
static func _inward(ring: Array[Vector3], side: int) -> Vector3:
	var along := (ring[(side + 1) % 4] - ring[side]).normalized()
	var over := Vector3(-along.z, 0.0, along.x)
	return over if over.dot((ring[0] + ring[2]) * 0.5 - ring[side]) > 0.0 else -over


# --- The beach and the pier ------------------------------------------------------------------

func _look_after_visitors() -> void:
	if world.pier == null or world.world_gen == null:
		return
	var camera := get_viewport().get_camera_3d()
	if camera and world.city and world.city.has_method("settle"):
		_follow_the_shore(camera.global_position)
	if _columns < COLUMNS:
		_survey_the_shore()
		return
	if camera == null:
		return
	_visitors = _visitors.filter(func(v: Variant) -> bool: return is_instance_valid(v))
	_off_the_beach(camera)
	var here := camera.global_position
	var arrived := _was_at == Vector3.INF or _was_at.distance_to(here) > 40.0
	_was_at = here
	var most := VISITORS if Materials.high_quality else VISITORS_LOW
	if _off_the_shore(here) > (BEACH_FROM.x if _coast_at == 0 else BEACH_FROM.y):
		return
	for k in (most if arrived else 1):
		if _visitors.size() < most:
			_a_visitor(camera, arrived)


## The way out to sea at the pier, and along the coast.
func _seaward() -> Array[Vector3]:
	var start: Vector3 = world.pier.get_meta("start")
	var end: Vector3 = world.pier.get_meta("end")
	var out := (Vector3(end.x, 0, end.z) - Vector3(start.x, 0, start.z)).normalized()
	return [out, Vector3(-out.z, 0.0, out.x)]


func _off_the_shore(here: Vector3) -> float:
	if _coast_at == 0 or _shore.is_empty():
		return _flat(here, world.pier.get_meta("start"))
	return _flat(here, _shore[_shore.size() / 2]["dry"])


## A beach that runs the length of the city is looked over where you are.
func _follow_the_shore(here: Vector3) -> void:
	var from: Vector3 = here - world.pier.get_meta("start")
	var column := from.dot(_seaward()[1]) / COLUMN
	if absf(column - _coast_at) > COLUMNS * 0.4 and from.dot(_seaward()[0]) > -BEACH_FROM.y and world.world_gen.city_gap(here.x, here.z) > -BEACH_FROM.y:
		_coast_at = roundi(column)
		_shore.clear()
		_columns = 0


## One stretch of the coast: from above the beach down to the water. (One a tick: each
## asks the land's height some forty times.)
func _survey_the_shore() -> void:
	var start: Vector3 = world.pier.get_meta("start")
	var way := _seaward()
	var out := way[0]
	var along := way[1]
	var column := _coast_at + _columns - COLUMNS / 2 + (0.5 if _columns >= COLUMNS / 2 else -0.5)
	_columns += 1
	var sea: float = world.world_gen.sea_level
	var dry := Vector3.INF
	var foot := Vector3(start.x, 0, start.z) + along * column * COLUMN - out * 24.0
	if _coast_at != 0:
		# (The city's edge bends: from wherever it is here.)
		for k in 3:
			foot -= out * world.world_gen.city_gap(foot.x, foot.z)
	for step in 40:
		var p := foot + out * (step * 1.5)
		p.y = world.world_gen.height(p.x, p.z)
		if p.y > sea + 0.55 and p.y < sea + 1.5:
			dry = p
		elif p.y < sea + 0.2:
			if dry != Vector3.INF:
				_shore.append({"dry": dry, "wet": p, "column": column})
			return


func _a_visitor(camera: Camera3D, arrived: bool) -> void:
	_look_at_the_clock()
	var kinds := _on.filter(func(what: Dictionary) -> bool: return what["place"] in OUT_OF_TOWN)
	if kinds.is_empty():
		return
	var weights := PackedFloat32Array(kinds.map(func(what: Dictionary) -> float: return float(what.get("weight", 1.0))))
	var what: Dictionary = kinds[rng.rand_weighted(weights)]
	var spot := _out_of_town_spot(what["place"])
	if spot.is_empty() or _whose(spot["key"]) != null:
		return
	var gap := camera.global_position.distance_to(spot["at"])
	if gap > PersonScript.SLEEP_DISTANCE - 4.0 or not (arrived or gap > 60.0 or (gap > 15.0 and not camera.is_position_in_frustum(spot["at"]))):
		return
	var pants: Array = ["teal_dark", "mustard", "navy", "red"]
	var person := Strangers.make(world, self, rng, spot["at"], &"pedestrian", {"beach": what["place"] != "pier", "pants": pants[rng.randi() % pants.size()] if what["place"] != "pier" else "denim"})
	_visitors.append(person)
	_out_there(person, what, spot)


## Whoever has no more to do there, in the rain or late in the day, runs up the beach, and is
## gone as soon as nobody looks.
func _off_the_beach(camera: Camera3D) -> void:
	for person in _visitors:
		var what: Dictionary = person.job.get("scenario", {})
		if what.is_empty() or fits_now(what):
			continue
		if camera.global_position.distance_to(person.global_position) > 60.0 or not camera.is_position_in_frustum(person.global_position + Vector3.UP):
			person.queue_free()
		elif not person.job.has("home"):
			var up: Vector3 = person.global_position - _seaward()[0] * (18.0 if what["place"] != "pier" else 60.0)
			var job := {"scenario": what, "home": true, "seconds": 600.0, "pace": 3.4, "way": [up], "pose": "stand"}
			person._body.set_pose("stand")
			HandProps.give(person._body, "")
			person.do(job)


func _out_there(person: Node3D, what: Dictionary, spot: Dictionary) -> void:
	_taken[spot["key"]] = person
	var job := {"scenario": what, "seconds": rng.randf_range(float(what["seconds"][0]), float(what["seconds"][1])), "pose": what.get("pose", "stand"),
			"prop": what.get("prop", ""), "face": spot["yaw"], "spot": spot["key"]}
	if spot.has("way"):
		job.merge({"way": spot["way"], "loop": true, "pace": float(what.get("pace", 2.8))})
	# (Done with that, they do it again: nobody walks off over the fields.)
	job["then"] = func(who: Node3D) -> void:
		if fits_now(what):
			_out_there(who, what, spot)
	person.do(job)


func _out_of_town_spot(place: String) -> Dictionary:
	if place == "pier":
		var start: Vector3 = world.pier.get_meta("start")
		var end: Vector3 = world.pier.get_meta("end")
		var out := (end - start).normalized()
		var side := -1.0 if rng.randi() % 2 == 0 else 1.0
		var over := Vector3(-out.z, 0.0, out.x) * side
		var plank := rng.randi_range(2, 6)
		var at := start.lerp(end, plank / 7.0) + over * (PierBuilder.WIDTH * 0.5 - 0.3)
		if world.world_gen.height(at.x + over.x * 2.0, at.z + over.z * 2.0) > world.world_gen.sea_level - 0.3:
			return {}  # (the sand is still under it here)
		return {"key": "pier/%d/%d" % [plank, side], "at": at, "yaw": atan2(-over.x, -over.z)}
	if _shore.size() < 2:
		return {}
	var n := rng.randi() % _shore.size()
	var bit: Dictionary = _shore[n]
	if place == "sand":
		var down: Vector3 = bit["wet"] - bit["dry"]
		# (On their back, feet to the sea.)
		return {"key": "sand/%.1f" % bit["column"], "at": bit["dry"], "yaw": atan2(-down.x, -down.z)}
	# Along the water's edge and back, on whichever side of the pier this is.
	var way: Array = []
	for one in _shore:
		if (one["column"] < 0.0) == (bit["column"] < 0.0):
			way.append((one["wet"] as Vector3).lerp(one["dry"], 0.35))
	if way.size() < 2:
		return {}
	for k in range(way.size() - 2, 0, -1):
		way.append(way[k])
	return {"key": "shore/%d/%s" % [_coast_at, bit["column"] < 0.0], "at": way[0], "yaw": 0.0, "way": way}


# --- Dogs ------------------------------------------------------------------------------------

## Some have a dog, always the same ones.
func _maybe_a_dog(person: Node3D) -> void:
	if not person.visible or person.get_index() % DOG_FOR != 4:
		return
	_dogs = _dogs.filter(func(d: Variant) -> bool: return is_instance_valid(d))
	if _dogs.size() >= MOST_DOGS or _dogs.any(func(d: Node3D) -> bool: return d.owner_of == person):
		return
	var camera := get_viewport().get_camera_3d()
	if camera and camera.global_position.distance_to(person.global_position) < Dog.VISIBLE_UP_TO and not _starting:
		return  # (not out of nothing in front of you)
	var dog: Node3D = Dog.new()
	dog.setup(person.get_index(), person)
	add_child(dog)
	dog.global_position = person.global_position + person.global_transform.basis * Vector3(-0.62, 0.0, 0.0)
	_dogs.append(dog)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
