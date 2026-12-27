extends Node3D
## A person: everyone on foot who is not you. What someone is just now is their role (a
## pedestrian, an officer, a clerk), and a role is data (ROLES): how such a person starts out and
## what they may do after what. What they are doing is their state. So "what is this
## person doing, and what may they do next?" is `state` and `may(next)`, for anyone,
## and nothing a person does depends on which script they are: there is this one.
##
## On foot nobody has a physics body: they move along waypoints, so dozens cost almost
## nothing. A pedestrian walks laps around a block's sidewalk and now and then crosses
## the street to a neighbouring block at a zebra crossing, waiting until the cars on that
## road have a red light. An officer walks a beat the same way; while the player is
## wanted, chases: straight at them across open ground, or along the streets when a
## building is in the way; while no officer sees them, round where they were last seen,
## spot by spot. Close enough for long enough, they make the arrest; from
## three stars they get rough first. Backup officers (spawned out of sight) go home
## once the chase is over; so does the driver of a car the player takes, once nobody
## can see them (`backup`: not from here). A clerk has a place of their own (`post`), behind a shop's
## counter: they stand there, run out at the door from trouble in the shop, and when
## it is over walk back round their own block and in again.
##
## Someone who is "busy" has left their round for something to do (`do`): what it is comes
## from whoever gave it to them (core/scenarios.gd, core/reactions.gd, core/random_events.gd,
## core/emergency.gd, core/gangs.gd), and all of it is walking somewhere or after someone,
## and then being there in a pose for a while.

const Humanoid := preload("res://core/humanoid.gd")
const CityPlan := preload("res://core/city_plan.gd")
const Trunks := preload("res://core/trunks.gd")
const Fallen := preload("res://core/fallen.gd")
const Injury := preload("res://core/injury.gd")
const Crimes := preload("res://core/crimes.gd")
const PierBuilder := preload("res://core/pier_builder.gd")
const HandProps := preload("res://core/hand_props.gd")
const Armour := preload("res://core/armour.gd")
const Gunman := preload("res://core/gunman.gd")
const Screen := preload("res://core/screen.gd")

## What each role is. "may": for each thing someone of that role can be doing, what
## they may go on to from it (see `go`). Whatever asks for something else is refused:
## an officer asked to run from trouble walks on, for "flee" follows nothing an officer
## does. "look": what they wear and how they walk unless `setup` is told otherwise.
## "groups": the groups they are in besides "npc", which is everyone. "notices": how
## near trouble has to be for them to notice it (m), where that is not WITNESS_RANGE.
const ROLES := {
	&"pedestrian": {
		"health": 100.0,
		"may": {
			"walk": ["busy", "flee", "fight", "call", "down", "thrown"],
			"busy": ["walk", "busy", "flee", "fight", "call", "down", "thrown"],
			"flee": ["walk", "busy", "flee", "fight", "call", "down", "thrown"],
			"fight": ["walk", "busy", "flee", "fight", "down", "thrown"],
			"call": ["walk", "flee", "fight", "down", "thrown"],
			"down": ["walk"],
			"thrown": ["walk", "down"],
		},
	},
	&"officer": {
		"health": 150.0,
		"groups": ["police"],
		"weapon": "base.pistol",
		"skill": 0.3,
		"look": {"lane": 1.8, "speed": 1.3, "shirt": "navy", "pants": "dark", "cap": "navy"},
		"may": {
			"walk": ["chase", "down", "thrown"],
			"chase": ["walk", "down", "thrown"],
			"down": ["walk"],
			"thrown": ["walk", "down"],
		},
	},
	# The tactical team, out of a van at four stars: officers who take more to put down.
	&"tactical": {
		"health": 240.0,
		"groups": ["police"],
		"armoured": true,
		"weapon": "base.smg",
		"skill": 0.6,
		"grenades": 1,
		"look": {"lane": 1.8, "speed": 1.3, "shirt": "dark", "pants": "dark", "cap": "dark"},
		"may": {
			"walk": ["chase", "down", "thrown"],
			"chase": ["walk", "down", "thrown"],
			"down": ["walk"],
			"thrown": ["walk", "down"],
		},
	},
	# Who watches a gate (core/zones.gd): they stand there, and tell you to turn back.
	&"guard": {
		"health": 150.0,
		"look": {"shirt": "olive", "pants": "dark", "cap": "olive"},
		"may": {
			"walk": ["stand", "fight", "down", "thrown"],
			"stand": ["walk", "fight", "down", "thrown"],
			"fight": ["walk", "fight", "down", "thrown"],
			"down": ["walk"],
			"thrown": ["walk", "down"],
		},
	},
	# Standing at their place is where a clerk's walking ends, and they do not hit
	# back. They notice what is within 7 m: their shop and its doorstep (and, through
	# the wall, the shop next door), not the street beyond their window.
	&"clerk": {
		"health": 100.0,
		"notices": 7.0,
		"look": {"shirt": "teal_dark", "pants": "dark"},
		"may": {
			"walk": ["stand", "flee", "call", "down", "thrown"],
			"stand": ["flee", "down", "thrown"],
			"flee": ["walk", "flee", "call", "down", "thrown"],
			"call": ["walk", "flee", "down", "thrown"],
			"down": ["walk"],
			"thrown": ["walk", "down"],
		},
	},
	# Whoever sits, eats or dances in a room you can walk into (core/room.gd): a place of their
	# own as a clerk has, and they run from trouble and phone as anyone does.
	&"guest": {
		"health": 100.0,
		"notices": 7.0,
		"may": {
			"walk": ["stand", "flee", "call", "down", "thrown"],
			"stand": ["flee", "down", "thrown"],
			"flee": ["walk", "flee", "call", "down", "thrown"],
			"call": ["walk", "flee", "down", "thrown"],
			"down": ["walk"],
			"thrown": ["walk", "down"],
		},
	},
	# The crew of an ambulance or a fire truck (core/emergency.gd): they are at work or on
	# their way back to it, and they tell nobody: they have a radio, and other things to do.
	&"crew": {
		"health": 100.0,
		"look": {"speed": 1.7, "pants": "navy"},
		"may": {
			"walk": ["busy", "flee", "down", "thrown"],
			"busy": ["walk", "busy", "flee", "down", "thrown"],
			"flee": ["walk", "busy", "flee", "down", "thrown"],
			"down": ["walk"],
			"thrown": ["walk", "down"],
		},
	},
	# One of a gang (core/gangs.gd): stands about on a corner, stands up for the others,
	# and never runs from trouble or phones the police.
	&"gang": {
		"health": 120.0,
		"blow": 7.0,
		"notices": 0.0,
		"may": {
			"walk": ["busy", "flee", "fight", "down", "thrown"],
			"busy": ["walk", "busy", "flee", "fight", "down", "thrown"],
			"flee": ["walk", "busy", "flee", "fight", "down", "thrown"],
			"fight": ["walk", "busy", "flee", "fight", "down", "thrown"],
			"down": ["walk"],
			"thrown": ["walk", "down"],
		},
	},
}

## What is in their face while they are at it (core/humanoid.gd, MOODS).
const FEELS := {"flee": "afraid", "call": "afraid", "fight": "angry", "chase": "angry"}

const SLEEP_DISTANCE := 90.0  # Beyond this, people pause and hide (a cheap level of detail).
const CROSS_CHANCE := 0.45

var role: StringName = &"pedestrian"
var speed := 1.4
var direction := 1
var block := Vector2i.ZERO
var crossings := 0
var cross_chance := CROSS_CHANCE

var _cfg: Dictionary = {}
var _lane := 1.5
var _ring: Array[Vector3] = []
var _index := 0
var _path: Array[Vector3] = []  # a way off the round: a crossing in progress [curb, other side], or in or out at their door
var _wait_axis := ""            # waiting at the curb for this traffic axis to be red
var _crossing_to := Vector2i.ZERO
var _check_timer := 0.0
## Further from the camera than this (m) a step or two at once looks like one: there they
## only move in every other picture, where the device has little to spare.
const AFAR := 45.0
var _afar := false
var _afar_in := 0.0
var _sat_out := 0.0  # s
## How fast they are going just now (m/s), and the picture they last went on in (see `_eased`).
var _going := 0.0
var _went_in := -1
## Which way they went last, facing it (ZERO: they may look another way).
var _headed := Vector3.ZERO
## Two thirds of a second to any pace; back to a slower one, and to a stop (m/s²).
const PULLS := 1.6
const BOLTS := 10.0  # (whoever is frightened)
const SLOWS := 8.0
const BRAKES := 2.2
const UNSEEN := 0.12  # s, out of the picture
var _body: Node3D
## The role's "may", and whether a chase is among what it allows: asked every frame.
var _may: Dictionary = {}
var _chases := false
## How near trouble has to be for them to notice it (m): they run from it, and they
## can tell of it (see core/wanted.gd).
var notices := WITNESS_RANGE
## A place of their own, for whoever has one (see `post`): the way from it to the
## pavement of their block, which way they face there, which block that is, and where
## on its round the way comes out (the side, and how far along it).
var _way: Array[Vector3] = []
var _post_yaw := 0.0
## How they are there, and what is in their hand.
var _post_pose := "stand"
var _post_prop := ""
var _home := Vector2i.ZERO
var _door_side := 0
var _door_along := 0.0

## Fights: walk -> flee (runs along its own sidewalk), fight (only "fighter"s hit back),
## down (knocked out for a while, then gets up), thrown (run into: in the air, then lying
## where they land, then up and away, or down), call (on the phone to the police).
var health := 100.0
var state := "walk":
	set(value):
		if (value == "down" or value == "thrown") != (state == "down" or state == "thrown"):
			Fallen.lies(self, value == "down" or value == "thrown")
		state = value
var fighter := false
var _state_time := 0.0
var _foe: Node3D
var _punch_cool := 0.0
const FLEE_SECONDS := 12.0
## Nobody but the player goes into the water: up to the knees, no further.
const WADE_DEPTH := 0.4
var _world_node: Node
const DOWN_SECONDS := 25.0
const FIGHT_SECONDS := 12.0
const WITNESS_RANGE := 20.0
const GRAVITY := 20.0
## Lying where they landed before getting up: long enough to see what you did.
const LIE_SECONDS := 3.0
## So much of the end of lying there goes into getting up.
const RISES := 1.1
## A blow from this much harm on has them take a step or two with it: so fast at first (m/s; for a
## light one, for a hard one), for so long (s), and not again before that is over for so long: nobody
## is kept from hitting back by it.
const REELS_FROM := 8.0
const REELS := Vector2(1.6, 3.0)
const REELS_FOR := 0.42
const REELS_AGAIN := 1.0
## Knocked down where they stand, they go this fast with it (m/s), and more for a hard blow.
const DROPS := Vector2(1.0, 2.4)
var _fly := Vector3.ZERO
var _by_shot := false  # (what they are being hit by is a bullet)
## Staggering: how fast (m/s) and how long yet (s; below 0: how long since). On which side they were
## last hit.
var _reel := Vector3.ZERO
var _reeling := -INF
var _hit_side := 1.0
var _airborne := false
var _tipped := 0.0
var _face_down := false
var _hit_from := Vector3.ZERO
## What a blow of theirs does to you; to anyone else, BLOW_BETWEEN. It lands this long
## after the arm goes out: time enough to see it coming.
var _blow := 10.0
const BLOW_BETWEEN := 18.0
const BLOW_LANDS := 0.3
const BLOW_REACH := 1.7
var _swing := 0.0
## Down for more than a while: shot, or run into at speed. They lie there until an
## ambulance has seen to them, or until nobody has been looking for LEFT_LYING seconds.
var hurt_badly := false
## The last blow was yours (by hand, a weapon, or at the wheel).
var hurt_by_you := false
const LEFT_LYING := 20.0
var _unwatched := 0.0

## Their weapon, for whoever carries one (core/gunman.gd): out in a fight, and left lying
## where they fall.
var gun: Gunman

## What they are busy with (see `do`):
##   "way"      Array of points to walk to first, one after another
##   "loop"     walk that way over and over until the time is up (a jogger)
##   "after"    someone to go after instead (a Node3D), and "near", how close they come (m)
##   "pace"     how fast, m/s (their own walking speed)
##   "pose"     how they are once there; of several, the first their body knows
##   "prop"     what they have in their hand there, "carry" on the way too (core/hand_props.gd)
##   "face"     which way they look there: a Node3D, a point, or an angle
##   "seconds"  for how long (from getting there; with "after" or "loop", from the start)
##   "out"      points to walk to after it, before their round (up from a bench, round its end)
##   "company"  who they are doing it with, themselves among them
##   "then"     called with them once it has run its course. Broken off, it is not.
var job := {}
var _arrived := false
## What they look at may move, or be gone (see "face").
var _watches := false
## Whoever they are here with: they stand up for each other (core/reactions.gd).
var company: Array = []
var _trail: Array[Vector3] = []
## Taking part in something that is going on (an event, a rescue): awake however far off
## the camera is, and not to be taken off the street by whoever keeps the numbers.
var needed := false
## Asked for the first time something happens in front of them (null: nobody reacts).
var _reactions: Node
var _reactions_known := false

## What they saw you do and have yet to tell the police: the incidents of core/wanted.gd.
## They get clear of it first (`flee`), then stand and phone, which takes a while. With you
## too near they run on and phone from further off; knocked down, they tell nobody.
var reports: Array[Dictionary] = []
const CLEAR_SECONDS := 4.0
const CALL_SECONDS := 6.0
const CALL_ROOM := 8.0
## You hear what they shout into the phone from this near (m): further than they get.
const CALL_HEARD := 45.0

## A chase on foot.
const CHASE_SPEED := 6.0  # slower than a running player, faster than a walking one
const GRAB_RANGE := 1.4
const GRAB_SECONDS := 1.2
## Up to two stars they want you to stop, and hold a pistol on you while they take you in;
## from three they fire, unless you give up (Wanted.gives_up). One who has lost it uses their fists.
const FIRES_FROM_STARS := 3
## How far an officer can tell that the way straight ahead is ground all the way (m),
## which is also the furthest point of a way they will say they can walk straight to;
## and how often along a line they look.
const SIGHT := 60.0
const WALK_CHECK := 5.0
## How long a plan is kept (s): straight at them, and one that asked the ways. The second
## is given up sooner when they have moved this far from where it was heading (m).
const STRAIGHT_FOR := 0.5
const WAY_FOR := 2.0
const GOAL_MOVED := 6.0
## Officers who may make a plan in the same frame. The rest ask again in the next, and
## get their turn because a plan, once made, is kept for at least STRAIGHT_FOR.
const PLANS_A_FRAME := 1

static var _plans_frame := -1
static var _plans := 0

## Not one of the people who live here (sent for a chase; put out of a car): gone
## once they are walking and nobody can see them.
var backup := false
## One of those who are out because you are (core/population.gd): gone for good when they are
## carried off, and another comes out in their place.
var passing := false
var _grab := 0.0
var _route: Array[Vector3] = []
var _route_timer := 0.0
var _route_age := 0.0
var _route_goal := Vector3.ZERO
var _asked_the_ways := false
## The frame of their last step of a chase.
var _chased_frame := -1
var _wanted: Node
## What an officer gets out for a chase ("": it is lost, or they have none).
var _weapon := ""
## The search, while nobody sees the player: the last-seen point it is round (INF: none
## yet), the spot this officer is heading for, how long they still give it, and how many
## spots they have picked round this point.
var _search_at := Vector3.INF
var _search_spot := Vector3.ZERO
var _search_left := 0.0
var _search_picks := 0
## Seconds an officer gives the last-seen point itself, and each spot after it, before
## trying another (water or a wall may keep them from it).
const SEARCH_FIRST := 30.0
const SEARCH_EACH := 8.0
## Near enough to a spot (m) to have looked there; and how many spots are tried for one
## that can be walked to.
const SEARCH_LOOKED := 1.5
const SEARCH_TRIES := 4
## Seconds spent looking round a spot once there, turning this fast (rad/s).
const SEARCH_PAUSE := 1.5
const LOOK_ROUND := 2.0
## Back on their feet outside the city, until they have walked back into it. (Asked
## when they start walking, not every frame: nobody walks out of town.)
var _abroad := false
## Their own round (see `walks`).
var _own_round: Array[Vector3] = []
## The city's edge, asked for once (and whether there is country beyond it at all).
var _town_known := false
var _has_country := false
var _country: RefCounted


## Someone of a role, on the sidewalk of a block. `look` says what is theirs alone and
## overrides the role's: "lane" (m in from the curb), "speed", "shirt", "pants", "skin",
## "hijab", "cap", "beach".
func setup(p_role: StringName, cfg: Dictionary, p_block: Vector2i, start_index: int, p_direction: int, look := {}) -> void:
	role = p_role
	var kind: Dictionary = ROLES[role]
	_may = kind["may"]
	_chases = _may.has("chase")
	notices = kind.get("notices", WITNESS_RANGE)
	var theirs: Dictionary = kind.get("look", {}).merged(look, true)
	add_to_group("npc")
	for group: String in kind.get("groups", []):
		add_to_group(group)
	_cfg = cfg
	block = p_block
	_lane = theirs.get("lane", 1.5)
	speed = theirs.get("speed", 1.4)
	direction = p_direction
	_ring = _ring_points(block)
	_index = start_index
	position = _ring[start_index]
	_index = wrapi(_index + direction, 0, 4)
	fighter = hash(str(position) + String(theirs.get("shirt", "blue"))) % 4 == 0
	health = kind["health"]
	_blow = kind.get("blow", 10.0)
	_weapon = kind.get("weapon", "")
	GameState.crime.connect(_on_crime)
	_body = _body_of(kind, theirs)
	_body.comes_round = true
	add_child(_body)
	if _body.helmet:
		_body.ready.connect(Armour.wear.bind(_body), CONNECT_ONE_SHOT)


static func _body_of(kind: Dictionary, theirs: Dictionary) -> Humanoid:
	var shirt: String = theirs.get("shirt", "blue")
	var skin: String = theirs.get("skin", "skin")
	var out := Humanoid.new()
	out.configure(shirt, theirs.get("pants", "denim" if hash(shirt + skin) % 2 == 0 else "dark"), skin, theirs.get("hijab", false))
	out.take_look(theirs)
	out.cap = theirs.get("cap", "")
	out.beach = theirs.get("beach", false)
	out.helmet = kind.get("armoured", false)
	return out


## What someone who is `setup` with that role and look will be drawn with (core/bodies_ready.gd).
static func to_come(p_role: StringName, look: Dictionary) -> Humanoid.Body.Coming:
	var kind: Dictionary = ROLES[p_role]
	var body := _body_of(kind, kind.get("look", {}).merged(look, true))
	var out := body.to_come()
	body.free()
	return out


func _ready() -> void:
	_wanted = get_tree().get_first_node_in_group("wanted")


## A place of their own on their block: they stand at the first point of `way` facing
## `yaw`, and `way` leads from there out at the door. Whatever takes them from it,
## walking brings them back: for someone with a place, to walk is to walk there.
func post(way: Array, yaw: float, pose := "stand", prop := "") -> void:
	_way.assign(way)
	_post_yaw = yaw
	_post_pose = pose_of(pose)
	_post_prop = prop
	_home = block
	# The way ends on the round of their block, straight out from the door.
	var door: Vector3 = _way[-1]
	var out := door
	for side in 4:
		var near := _on_line(door, _ring[side], _ring[wrapi(side + 1, 0, 4)])
		if side == 0 or _flat(near, door) < _flat(out, door):
			out = near
			_door_side = side
	_door_along = _flat(out, _ring[_door_side]) / _flat(_ring[wrapi(_door_side + 1, 0, 4)], _ring[_door_side])
	_way.append(out)
	_take_post()


## Does this person have a place of their own (and so somewhere to be)?
func posted() -> bool:
	return not _way.is_empty()


func _take_post() -> void:
	if not go("stand"):
		return
	position = _way[0]
	rotation.y = _post_yaw
	_body.set_pose(_post_pose)  # (feet together: nothing moves them again while they stand)
	if _post_prop != "":
		HandProps.give(_body, _post_prop)
	set_process(false)  # (standing there costs nothing; whatever happens to them switches it on)


## Which stretch of their way someone is on, or nearest to (0: from their place to
## its next point), while their way is nearer to them than the round of their block
## is: indoors, or between the door and the pavement. Or -1: out on the street.
## (Just inside the window, more than a step and a half to one side of the door, the
## pavement is the nearer: someone thrown into that corner is "out on the street".)
func _stretch() -> int:
	var on := -1
	var gap := INF
	for i in _way.size() - 1:
		var off := _flat(position, _on_line(position, _way[i], _way[i + 1]))
		if off < gap:
			gap = off
			on = i
	for i in 4:
		if _flat(position, _on_line(position, _ring[i], _ring[wrapi(i + 1, 0, 4)])) <= gap:
			return -1
	return on


## In at the door and to their place, from point `from` of their way.
func _way_in(from: int) -> void:
	_path.clear()
	for i in range(from, -1, -1):
		_path.append(_way[i])


## Out at the door, for someone who runs while they are indoors, and then along the
## pavement to whichever end of that side is further from the danger.
func _run_out(danger: Vector3) -> void:
	set_process(true)
	_path.clear()  # (on the way in, perhaps: not now)
	var on := _stretch()
	if on < 0:
		return  # (out on the street already: they run as anyone does)
	for i in range(on + 1, _way.size()):
		_path.append(_way[i])
	var far := wrapi(_door_side + 1, 0, 4)
	direction = 1 if _flat(_ring[far], danger) >= _flat(_ring[_door_side], danger) else -1
	_index = far if direction == 1 else _door_side


## Walking, someone with a place of their own is walking back to it: in at the door
## when they are on the way already, otherwise round their own block, whichever way
## round is shorter, to the side the door is on.
func _turn_home() -> void:
	if block != _home:
		block = _home
		_ring = _ring_points(block)
	var on := _stretch()
	if on >= 0:
		_way_in(on)
		return
	_path.clear()
	var side := 0
	var near := _on_line(position, _ring[0], _ring[1])
	for i in range(1, 4):
		var there := _on_line(position, _ring[i], _ring[wrapi(i + 1, 0, 4)])
		if _flat(there, position) < _flat(near, position):
			near = there
			side = i
	var along := _flat(near, _ring[side]) / _flat(_ring[wrapi(side + 1, 0, 4)], _ring[side])
	direction = 1 if fposmod(_door_side + _door_along - side - along, 4.0) <= 2.0 else -1
	_index = wrapi(side + 1, 0, 4) if direction == 1 else side
	# (Which way round and to which corner also on the door's own side, where the way
	# in is the way: it is what they go by if something sets them running again.)
	if side == _door_side:
		_way_in(_way.size() - 1)


## May they go on from what they are doing to `next`?
func may(next: String) -> bool:
	return _may[state].has(next)


## On to `next`, if their role lets that follow what they are doing. False: refused,
## and they carry on as they were.
func go(next: String) -> bool:
	if not _may[state].has(next):
		return false
	_headed = Vector3.ZERO
	if next in ["call", "stand", "down", "thrown"]:
		_going = 0.0
	elif state == "walk":
		_went_in = Engine.get_process_frames()
	if state == "call" or next == "call":
		_body.phoning = next == "call"
	if next == "down" or next == "thrown":
		reports.clear()
	if state == "busy" and not job.is_empty() or state == "stand" and (_post_prop != "" or _post_pose != "stand"):
		_put_away(next)
	if _weapon != "":
		_handle_weapon(next)
	elif gun:
		_mind_the_gun(next)
	state = next
	_body.feeling = FEELS.get(next, "")
	return true


## With a weapon of content/base/weapons, put away for now. (Someone in the scene.)
func arm(id: String, skill := 0.3) -> void:
	gun = Gunman.new(self, id, skill)
	gun.put_away()


func _mind_the_gun(next: String) -> void:
	if next == "fight":
		gun.take_out()
	elif next == "down" or next == "thrown":
		gun.take_out()
		gun.drop()
		gun = null
	elif next != "busy":
		gun.put_away()


# --- Something to do ---------------------------------------------------------------------

## Something else than their round: see `job`. False: not from what they are doing now.
func do(p_job: Dictionary) -> bool:
	if not go("busy"):
		return false
	job = p_job
	_watches = job.get("face") is Object
	company = job.get("company", [])
	_path.clear()
	_wait_axis = ""
	_trail.clear()
	_arrived = false
	_state_time = float(job.get("seconds", 10.0))
	set_process(true)
	if job.has("carry"):
		HandProps.give(_body, job["carry"])
	return true


## Whatever they had out is put away, and they are on their feet.
func _put_away(next: String) -> void:
	job = {}
	_trail.clear()
	HandProps.give(_body, "")
	if _body.pose != "stand" and next != "down" and next != "thrown":
		_body.set_pose("stand")


## Taking part in something, or too hurt to be taken off the street.
func wanted_here() -> bool:
	return needed or state == "down" or state == "thrown"


func _work(delta: float) -> void:
	if job.has("after"):
		_state_time -= delta
		if not is_instance_valid(job["after"]) or _state_time <= 0.0:
			_done()
			return
		_go_after(job["after"], delta)
		return
	var way: Array = job.get("way", [])
	if not way.is_empty():
		if job.has("loop"):
			_state_time -= delta
			if _state_time <= 0.0:
				_done()
				return
		if _step_to(way[0], float(job.get("pace", speed)), delta, way.size() == 1 and not job.has("loop")):
			var reached: Vector3 = way.pop_front()
			if job.has("loop"):
				way.append(reached)
		return
	if not _arrived:
		_arrived = true
		_look_there()
		_body.set_pose(pose_of(job.get("pose", "stand")))
		HandProps.give(_body, job.get("prop", job.get("carry", "")))
	elif _watches:
		_look_there()
	_going = 0.0
	_body.animate(0.0, delta)
	_state_time -= delta
	if _state_time <= 0.0:
		_done()


## It has run its course: on with their round, or whatever they were to do next.
func _done() -> void:
	var then: Callable = job.get("then", Callable())
	var out: Array = job.get("out", [])
	_back_to_walking()
	if not out.is_empty():
		var points: Array[Vector3] = []
		points.assign(out)
		round_first(points)
	if then.is_valid():
		then.call(self)


## The first of these poses their body knows ("stand": the one everybody does).
func pose_of(poses: Variant) -> String:
	for pose: String in (poses if poses is Array else [poses]):
		if _body.has_method("has_pose") and _body.has_pose(pose):
			return pose
	return "stand"


func _look_there() -> void:
	var face: Variant = job.get("face")
	if _watches:
		if is_instance_valid(face):
			_face(Vector3(1, 0, 1) * (face.global_position - global_position))
	elif face is Vector3:
		_face(Vector3(1, 0, 1) * (face - global_position))
	elif face != null:
		rotation.y = float(face)


## From the middle of someone to their shoulder, as a trunk has it (m).
const WIDE := 0.3


## A step towards a point, round the trunks on the way. True: there. Where there is nothing to
## stand on ahead (deep water) this is as far as they get. `stops`: they stay there.
func _step_to(point: Vector3, pace: float, delta: float, stops := false) -> bool:
	var to := Vector3(point.x - get_position().x, 0.0, point.z - get_position().z)
	var gap := to.length()
	var now := Engine.get_process_frames()
	if _going == pace and now - _went_in <= 10 and not (stops and gap < 2.0):
		_went_in = now
	else:
		pace = _eased(pace, gap if stops else INF, delta)
	var step := pace * delta
	_body.animate(pace, delta)
	if gap <= maxf(step, 0.03) or (gap < Trunks.LOOKS and Trunks.taken(point, WIDE)):
		return true  # (or as near as a trunk that stands there lets them)
	to = Trunks.past(get_position(), to / gap * step, WIDE, gap, get_instance_id())
	if Fallen.someone:
		to = Fallen.past(self, get_position(), to, gap)
	var next := get_position() + to
	var ground := _footing(next)
	if is_nan(ground):
		return true
	position = Vector3(next.x, ground, next.z)
	if to != Vector3.ZERO:
		rotation.y = atan2(-to.x, -to.z)
	return false


## After someone, where they went: a crumb is dropped at every metre of their way, so the
## one behind goes round the corners the one ahead went round, and not through the houses.
func _go_after(who: Node3D, delta: float) -> void:
	var at := who.global_position
	if _trail.is_empty() or _flat(_trail[-1], at) > 1.0:
		_trail.append(at)
	if _flat(get_position(), at) <= float(job.get("near", 1.5)):
		_trail.clear()
		if not _arrived:
			_arrived = true
			_body.set_pose(pose_of(job.get("pose", "stand")))
		_face(Vector3(1, 0, 1) * (at - get_global_position()))
		_body.animate(0.0, delta)
		return
	if _arrived:
		_arrived = false
		_body.set_pose("stand")
	if _step_to(_trail[0], float(job.get("pace", speed)), delta):
		_trail.pop_front()


## Someone's nature decides what they do about what they see (content/base/reactions).
func temper() -> StringName:
	if fighter:
		return &"bold"
	return [&"timid", &"nosy", &"kind", &"timid"][hash([_body.shirt, _body.skin, _body.pants, snappedf(speed, 0.01)]) % 4]


## You, somewhere they cannot see you: steps, a splash, or a whistle (`called`; core/stealth.gd).
## An officer looking for you looks there next. Anyone else minds only a whistle: a few steps
## that way, a look, and on with their round. Not with a reason to keep away from you.
func hear(where: Vector3, called := false) -> void:
	if _chases:
		if state == "chase" and not _wanted.seen:
			_search_at = _wanted.last_seen
			_search_spot = where
			_search_left = SEARCH_EACH
		return
	if not called or state != "walk" or not may("call") or needed or posted() or is_crossing() or not visible or not reports.is_empty():
		return
	var minds := _reacting()
	if minds and minds.holds_against_you(self) > 0:
		return
	var to := Vector3(where.x - position.x, 0.0, where.z - position.z)
	var nearer := position + to.normalized() * clampf(to.length() - 2.0, 0.0, 3.0)
	do({"way": [nearer] if _wanted._clear_line(global_position, nearer, false) else [], "face": where, "seconds": 2.5})


## Whoever answers for what people do about what they see, or null.
func _reacting() -> Node:
	if not _reactions_known:
		_reactions_known = true
		if _world_node == null:
			_world_node = get_tree().get_first_node_in_group("world_root")
		if _world_node and _world_node.get("systems") != null:
			_reactions = _world_node.systems.get("reactions")
	return _reactions if _reactions and _reactions.can_process() else null


## Seen to by an ambulance's crew: well enough to get up.
func treated() -> void:
	hurt_badly = false
	_state_time = RISES


## Off to hospital, or picked up while nobody looked. Someone who lives here is back on
## their feet, in the block furthest from anyone who might see it.
func taken_away() -> void:
	needed = false
	if backup or passing:
		queue_free()
		return
	hurt_badly = false
	health = ROLES[role]["health"]
	_body.set_pose("stand")
	go("walk")
	var camera := get_viewport().get_camera_3d()
	var from := camera.global_position if camera else global_position
	var most := -1.0
	# (Whoever has a place to be, in a city it takes an hour to cross, is back beside it.)
	var plan: CityPlan = CityPlan.of(_cfg)
	var somewhere := plan.blocks
	if posted() and plan.streamed:
		somewhere = [_home]
	for one: Vector2i in somewhere:
		var ring := _ring_points(one)
		var gap := _flat(from, (ring[0] + ring[2]) * 0.5)
		if gap > most:
			most = gap
			block = one
	_ring = _ring_points(block)
	for k in 4 if somewhere.size() == 1 else 0:
		if _flat(from, _ring[k]) > _flat(from, _ring[_index]):
			_index = k
	position = _ring[_index]
	_index = wrapi(_index + direction, 0, 4)
	_abroad = false
	visible = false
	if posted():
		_turn_home()


## What an officer carries is in their hand for as long as a chase lasts.
func _handle_weapon(next: String) -> void:
	if next == "down" or next == "thrown":
		if gun:
			gun.drop()
		gun = null
		_weapon = ""
	elif next == "chase" and gun == null:
		gun = Gunman.new(self, _weapon, ROLES[role]["skill"])
		gun.runs = false
		gun.grenades = int(ROLES[role].get("grenades", 0))
	elif next == "chase":
		gun.take_out()
	elif state == "chase":
		gun.put_away()


## Somewhere of their own to walk, for someone who lives out of town: up and down between
## four points. (Their own height: a town's pavement is a hand above its ground.)
func walks(points: Array[Vector3]) -> void:
	_own_round = points
	_ring = points
	position = points[0]
	_index = 1
	direction = 1
	_abroad = true


## Corners of the walking loop: 0 = (min x, min z), 1 = (max x, min z), 2 = max, 3 = (min x, max z).
func _ring_points(b: Vector2i) -> Array[Vector3]:
	return CityPlan.of(_cfg).ring(b, _lane) if _own_round.is_empty() else _own_round


## Crossings reachable from a corner: [neighbour block, curb point, far point, traffic axis].
func _crossings_at(corner: int) -> Array:
	return CityPlan.of(_cfg).crossings_at(block, corner) if _own_round.is_empty() else []


## Start crossing toward a neighbouring block (direction: -1/+1 on x or z). Returns false if
## there is no crossing that way from the current corner.
func plan_crossing(option: Array) -> void:
	_crossing_to = option[0]
	_path = [option[1], option[2]]
	_wait_axis = option[3]


## Round something in their way before anything else (their own car, out at its door):
## `points`, and then on round the block they are beside, as they were going.
func round_first(points: Array[Vector3]) -> void:
	_path = points.duplicate()  # (theirs to use up, not the caller's)
	_crossing_to = block  # (no other block at the end of this way)


func is_crossing() -> bool:
	return not _path.is_empty()


func _arrive_on_new_block() -> void:
	block = _crossing_to
	crossings += 1
	_ring = _ring_points(block)
	# Continue from the nearest corner of the new block.
	var best := 0
	for i in 4:
		if _ring[i].distance_to(position) < _ring[best].distance_to(position):
			best = i
	_index = best


## Hit by someone: hurts, and then whatever their role lets follow: down when that was
## too much; otherwise hitting back (a fighter, hit by you), running, or after you.
func take_hit(damage: float, from: Node3D) -> void:
	if state == "down" or state == "thrown":
		return  # (nothing more lands on someone in the air or on the ground)
	health -= damage
	hurt_by_you = from != null and from.is_in_group("player")
	if gun:
		gun.felt(damage)
	set_process(true)  # (hailing a taxi they stand still, with this switched off)
	Audio.play_at("sounds/punch.wav", global_position + Vector3.UP)
	_path.clear()
	_wait_axis = ""
	var by_you := from != null and from.is_in_group("player")
	if health <= 0.0:
		_drop(damage, from)
		go("down")
		_state_time = DOWN_SECONDS
		_body.set_pose("down")
	elif fighter and from != null and (by_you or from.is_in_group("npc")) and go("fight"):
		_foe = from
		_state_time = FIGHT_SECONDS
	elif may("flee"):
		flee(from.global_position)
	elif by_you:
		go("chase")
	if health > 0.0:
		_flinch(damage, from)
	if by_you and _reacting():
		_reactions.wronged(self, from)


func _flinch(damage: float, from: Node3D) -> void:
	if damage >= REELS_FROM and is_instance_valid(from) and from.is_inside_tree():
		_take_blow(global_position - from.global_position, clampf(damage / 34.0, 0.45, 1.0), 0.45 if _by_shot else 1.0)


## Hit without falling: the shoulders give, and where it is hard enough and they stand on their own
## feet they stagger the way of the blow, as far as there is room. `far`: how much of that.
func _take_blow(way: Vector3, hard: float, far := 1.0) -> void:
	way = Vector3(way.x, 0.0, way.z).normalized()
	_hit_side = -_hit_side
	_body.jolt(way, hard, _hit_side)
	if far <= 0.0 or _reeling > -REELS_AGAIN or not visible or way == Vector3.ZERO or not _body.on_their_feet():
		return
	_reel = way * lerpf(REELS.x, REELS.y, hard) * far
	var from := global_position + Vector3.UP * 0.5
	var room := _reel.length() * REELS_FOR * 0.5 + 0.35
	if not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way * room, 1 | 4 | 8 | Trunks.LAYER)).is_empty():
		return  # (something is behind them, and that holds them)
	_reeling = REELS_FOR


## A step of that: the feet go the way of it, slower and slower. False: it is over.
func _stagger(delta: float) -> bool:
	var was := _reeling
	_reeling -= delta
	if was <= 0.0:
		return false
	var goes := _reel * (was / REELS_FOR)
	var next := position + goes * delta
	var ground := _footing(next)
	if _reeling <= 0.0 or is_nan(ground) or absf(ground - position.y) > 0.3:
		_reeling = minf(_reeling, 0.0)
		_body.heading = 0.0
		return false
	position = Vector3(next.x, ground, next.z)
	_body.heading = wrapf(atan2(-goes.x, -goes.z) - rotation.y, -PI, PI)
	_body.animate(goes.length(), delta)
	return true


## Off their feet, that is over.
func _no_stagger() -> void:
	if _reeling > 0.0:
		_reeling = 0.0
		_body.heading = 0.0


## Run into by you on foot: they catch themselves with a step.
func jostled(way: Vector3) -> void:
	if state == "walk" or state == "stand" or state == "busy":
		_take_blow(way, 0.35, 0.6)


## Nothing left in their legs: out of whatever they were doing, away from who did it.
func _drop(damage: float, from: Node3D) -> void:
	_no_stagger()
	var way := (global_position - from.global_position) * Vector3(1, 0, 1) if is_instance_valid(from) and from.is_inside_tree() else global_basis.z
	_body.fall(way.normalized() * lerpf(DROPS.x, DROPS.y, clampf(damage / 60.0, 0.0, 1.0)), &"shot" if _by_shot else &"blow")


## Shot. `damage` is what this bullet does to them, wherever it went in. Someone it brings
## down does not get up by themselves.
func struck_by_shot(_part: StringName, damage: float, from: Node3D, _point: Vector3) -> void:
	if state == "down":
		hurt_badly = true  # (knocked out, they would have come round)
	if state == "down" or state == "thrown":
		return
	if health - damage <= 0.0:
		hurt_badly = true
	_by_shot = true
	take_hit(damage, from)
	_by_shot = false


## Someone they have a quarrel with (who went for their car): a fighter comes at them,
## as a fighter hit by them does, without the blow; anyone else runs.
func confront(who: Node3D) -> void:
	if fighter and go("fight"):
		_foe = who
		_state_time = FIGHT_SECONDS
	else:
		flee(who.global_position)


## Run into by something moving at `velocity` relative to them (see core/injury.gd).
## A touch gets them out of the way; a blow that hurts takes them off their feet.
func struck(velocity: Vector3, by: Node) -> void:
	if state == "down" or state == "thrown":
		return  # (nothing more lands on someone in the air or on the ground)
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var blow := Injury.hit(flat.length())
	# Where it came from: a step back along the way it was going.
	_hit_from = global_position - flat.normalized() * 2.0
	if blow <= 0.0:
		_nudged()
		return
	health -= blow
	hurt_by_you = by != null and by.is_in_group("player")
	hurt_badly = hurt_badly or health <= 0.0
	set_process(true)  # (hailing a taxi they stand still, with this switched off)
	Audio.play_at("sounds/thud.wav", global_position + Vector3.UP, clampf(-10.0 + blow / 8.0, -10.0, 4.0), randf_range(0.9, 1.1))
	_path.clear()
	_wait_axis = ""
	go("thrown")
	visible = true  # (asleep beyond the sleep distance or not)
	_fly = _short_of_walls(Injury.toss(velocity))
	_airborne = true
	_tipped = 0.0
	_no_stagger()
	_body.fall(_fly, &"struck", 2.0 * _fly.y / GRAVITY)
	# Thrown the way they face they go down on their face, otherwise on their back,
	# and either way they lie along the way they were thrown. (That is for whoever is too far
	# off to be seen falling: core/humanoid.gd `fall`.)
	var facing := -global_transform.basis.z
	_face_down = facing.dot(flat) > 0.0
	rotation.y = atan2(-flat.x, -flat.z) if _face_down else atan2(flat.x, flat.z)
	_body.set_pose("thrown")


## Off a scooter that stops under them, going at `going`: out of its saddle, as they sat there.
func off_the_saddle(def: Dictionary, seat: Transform3D, going: Vector3) -> void:
	if Injury.hit(Vector3(going.x, 0.0, going.z).length()) > 0.0:
		global_position = seat.origin
		rotation.y = seat.basis.get_euler().y
		_body.ride(def)
		_body.settle()
	struck(going, null)


## Touched by something too slow to hurt: out of its way. (Whoever may not run stays:
## an officer doesn't step aside for a car; nor does someone waving for a taxi, when it is
## what rolls up to them.)
func _nudged() -> void:
	if is_in_group("objective"):
		return
	if state == "walk" or state == "call" or (state == "busy" and not needed):
		flee(_hit_from)


## A throw that would end in a wall ends just short of it: nobody has a body for the
## wall to stop, so one ray along the throw does it (buildings only: not cars or props).
func _short_of_walls(toss: Vector3) -> Vector3:
	var flat := Vector3(toss.x, 0.0, toss.z)
	var reach := flat.length() * 2.0 * toss.y / GRAVITY
	if reach < 0.1 or not is_inside_tree():
		return toss
	var from := global_position + Vector3.UP * 0.9
	var along := flat.normalized()
	var wall := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + along * (reach + 0.5), 1 | Trunks.LAYER))
	if wall.is_empty():
		return toss
	var room := maxf(0.0, from.distance_to(wall["position"]) - 0.5)
	return Vector3(toss.x * room / reach, toss.y, toss.z * room / reach)


## In the air, then on the ground. Returns when they are up again (or down for good).
func _thrown(delta: float) -> void:
	if not _airborne:
		if _state_time <= 0.0:
			_body.set_pose("stand")
			_get_up()
		elif _state_time <= RISES:
			_body.rise(_state_time)
		return
	_fly.y -= GRAVITY * delta
	var next := position + _fly * delta
	var ground := _footing(next)
	if is_nan(ground):
		# Water deeper than the knees ahead: nobody is thrown into it, they come down
		# at its edge.
		_fly.x = 0.0
		_fly.z = 0.0
		next = Vector3(position.x, next.y, position.z)
		ground = _footing(next)
		if is_nan(ground):
			ground = position.y
	_tipped = minf(1.0, _tipped + delta * 4.0)
	_body.tumble(_tipped, _face_down)
	if _fly.y <= 0.0 and next.y <= ground:
		next.y = ground
		_airborne = false
		_body.set_pose("prone" if _face_down else "down")
		if not _body.is_limp():
			Audio.play_at("sounds/thud.wav", global_position, -12.0, randf_range(0.8, 0.95))
		position = next
		if health <= 0.0:
			_back_to_walking()  # (theirs is the block they landed by, once they are up)
			go("down")
			_state_time = DOWN_SECONDS
		else:
			_state_time = LIE_SECONDS
	position = next


## Up again after a throw: back to a sidewalk, and away from where it happened for
## whoever may run. (An officer goes back to the chase or the beat: whichever _process
## finds.)
func _get_up() -> void:
	_back_to_walking()
	flee(_hit_from)


## Runs away along its own sidewalk, in whichever direction leads away from the danger.
func flee(danger: Vector3) -> void:
	if state == "busy" and may("flee"):
		_back_to_walking()  # (from wherever that was: their round is the block they are beside)
	if not go("flee"):
		return
	_state_time = FLEE_SECONDS
	var ahead := _ring[_index]
	var behind := _ring[wrapi(_index - direction, 0, 4)]
	if ahead.distance_to(danger) < behind.distance_to(danger):
		direction = -direction
		_index = wrapi(_index + direction, 0, 4)
	if posted():
		_run_out(danger)


## Trouble nearby: away from it. (Officers don't run from trouble; the wanted level
## sends them towards it. And nobody runs from what they would not phone in.)
func _on_crime(kind: String, where: Vector3, by: Node) -> void:
	if Crimes.TABLE[kind]["reported"] <= 0.0 or not is_inside_tree():
		return
	if kind == "brandish" and by != null and by.is_in_group("player") and _reacting() and _reactions.holds_up(self):
		return  # (it is them it is pointed at)
	var near := minf(notices, float(Crimes.TABLE[kind]["heard"])) if kind == "muffled" else notices
	if (state == "walk" or state == "stand" or state == "call" or state == "busy") and by != self and not needed and global_position.distance_to(where) < near:
		# (Whoever is going to phone it in gets clear first, as anyone frightened does.)
		if reports.is_empty() and _reacting() and _reactions.answer(self, kind, where, by):
			return
		flee(where)


## Is it for them to phone the police about what they see? (Not an ambulance's crew, nor a gang.)
func phones() -> bool:
	return _may.has("call")


## They saw it, and the police don't know yet (see core/wanted.gd).
func witness(incident: Dictionary) -> void:
	if phones():
		reports.append(incident)


## Clear of it: on the phone. Not with you at their heels, nor in the middle of a road.
func _phone_it_in() -> void:
	if _threatened():
		flee(_wanted.player_position())
	elif (not is_crossing() or _wait_axis != "") and go("call"):
		_state_time = CALL_SECONDS
		if _flat(_wanted.player_position(), global_position) < CALL_HEARD:
			GameState.say(Content.t("bystander"), Content.t("call_" + Crimes.TABLE[reports[-1]["kind"]]["words"]), self)


func _threatened() -> bool:
	return _flat(_wanted.player_position(), global_position) < CALL_ROOM


## Nothing (more) to tell the police: back to what they were about.
func hang_up() -> void:
	reports.clear()
	if state == "call":
		go("walk")
		if posted():
			_turn_home()


## Fight states. Returns true when the normal walk shouldn't run this frame.
func _brawl(delta: float) -> bool:
	_state_time -= delta
	match state:
		"thrown":
			_thrown(delta)
			return true
		"down":
			if hurt_badly:
				_lie_there(delta)
			elif _state_time <= 0.0:
				_body.set_pose("stand")
				health = 60.0
				go("walk")
				_abroad = _out_of_town()
				if posted():
					_turn_home()
			elif _state_time <= RISES:
				_body.rise(_state_time)
			return true
		"fight":
			if gun:
				# (No clock: it is over when one of them is down, runs or has lost the other.)
				if is_instance_valid(_foe):
					gun.foe = _foe
					if gun.fight(delta):
						return true
				if state == "fight":  # (they may have turned and run)
					_back_to_walking()
				return false
			_punch_cool -= delta
			var gone: bool = not is_instance_valid(_foe) or _foe.get("vehicle") != null or _foe.get("state") == "down" or (_foe.is_in_group("player") and GameState.health <= 0.0)
			if gone or _state_time <= 0.0 or _foe.global_position.distance_to(global_position) > 15.0:
				_back_to_walking()
				return false
			var to_foe := _foe.global_position - global_position
			to_foe.y = 0.0
			look_at(global_position + to_foe.normalized(), Vector3.UP)
			if _swing > 0.0:
				_swing -= delta
				if _swing <= 0.0 and to_foe.length() < BLOW_REACH:
					_land_a_blow()
			if to_foe.length() > 1.1:
				var next := position + Trunks.past(position, to_foe.normalized() * 3.5 * delta, WIDE, to_foe.length(), get_instance_id())
				var y := _footing(next)
				if is_nan(y):
					_body.animate(0.0, delta)  # the water's edge: shout from here
					return true
				position = Vector3(next.x, y, next.z)
				_body.animate(3.5, delta)
			elif _punch_cool <= 0.0:
				_punch_cool = 1.0
				_swing = BLOW_LANDS
				_body.punch()
				if _foe.has_method("blow_coming"):
					_foe.blow_coming(self, BLOW_LANDS)
			return true
		"flee":
			if not reports.is_empty() and _state_time <= FLEE_SECONDS - CLEAR_SECONDS:
				_phone_it_in()
				return state == "call"
			if _state_time <= 0.0:
				go("walk")
				if posted():
					_turn_home()
		"call":
			if _threatened():
				flee(_wanted.player_position())
				return false
			_face(Vector3(1, 0, 1) * (reports[-1]["where"] - global_position))
			_body.animate(0.0, delta)
			if _state_time <= 0.0:
				for incident in reports:
					_wanted.learn(incident)
				hang_up()
			return true
	return false


## On whoever they are fighting. You may have a way to take it (core/player.gd).
func _land_a_blow() -> void:
	Audio.play_at("sounds/punch.wav", global_position + Vector3.UP)
	if not _foe.is_in_group("player"):
		_foe.take_hit(BLOW_BETWEEN, self)
	elif _foe.has_method("take_hit"):
		_foe.take_hit(_blow, self)
	else:
		GameState.hurt(_blow)


## Badly hurt: not getting up. Once nobody has been looking for a while, someone has come
## for them.
func _lie_there(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var gap := camera.global_position.distance_to(global_position) if camera else INF
	var seen := gap < 12.0 or (gap < SLEEP_DISTANCE and camera.is_position_in_frustum(global_position))
	_unwatched = 0.0 if seen or needed else _unwatched + delta
	if _unwatched > LEFT_LYING:
		_unwatched = 0.0
		taken_away()


## Height of the city's walkable surface at a spot: sidewalks are raised, roads are not.
func _ground_y(p: Vector3) -> float:
	return CityPlan.of(_cfg).ground_height(p)


## Where someone on foot can stand at a spot: the height of the ground there (or of a
## road, a bridge or a pier), or NAN where there is only water deeper than the knees.
## In the city this is _ground_y and costs nothing more; outside it, a look for a road
## and one height lookup, and one ray only over water (is there a pier?).
func _footing(p: Vector3) -> float:
	if _world_node == null:
		_world_node = get_tree().get_first_node_in_group("world_root")
	var gen: RefCounted = _world_node.get("world_gen") if _world_node else null
	if gen == null or gen.in_city(p.x, p.z):
		return _ground_y(p)
	# On a road between towns the road is the ground: a bridge's deck, however high
	# over the water it crosses. (Also for someone under the deck, who would be lifted
	# onto it. Nowhere in Bayport can anyone stand under one: no deck has ground or
	# shallows within 9 m of it more than 2.8 m below. A region with a bridge over
	# land has to ask which level someone is on.)
	if gen.rails and gen.rails.squares.has(Vector2i(floori(p.x / gen.rails.BUCKET), floori(p.z / gen.rails.BUCKET))):
		var platform: float = gen.rails.floor_at(p.x, p.z)
		if not is_nan(platform):
			return platform
	if gen.roads:
		var road: float = gen.roads.road_height(p.x, p.z)
		if road != INF:
			return road
	# So are the pier's planks, from where they begin on the beach (the sand under
	# them is dry for the first metres, and nobody walks there through the deck).
	var pier: Node3D = _world_node.get("pier")
	if pier:
		var planks: float = PierBuilder.deck_height(pier, p.x, p.z)
		if planks != INF:
			return planks
	var h: float = gen.height(p.x, p.z)
	var sea: Node3D = _world_node.get("water")
	if sea == null or h >= sea.level - WADE_DEPTH:
		return h
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, sea.level + 4.0, p.z), Vector3(p.x, sea.level, p.z), 1))
	return hit["position"].y if not hit.is_empty() else NAN


## Back to a sidewalk loop: the block they ended up next to, along the side of it they
## are beside, on to the corner at its end the way they were going. (So that turning
## back, to run from something, is back along that side: the corner nearest them could
## be round the block's corner, the way to it through the block.) Walking follows
## everything, in every role: this is how anything else ends.
func _back_to_walking() -> void:
	go("walk")
	_abroad = _out_of_town()
	_path.clear()
	_wait_axis = ""
	block = CityPlan.of(_cfg).nearest_block(Vector2(position.x, position.z))
	_ring = _ring_points(block)
	var side := 0
	var side_gap := INF
	for i in 4:
		var gap := _flat(position, _on_line(position, _ring[i], _ring[(i + 1) % 4]))
		if gap < side_gap:
			side = i
			side_gap = gap
	_index = (side + 1) % 4 if direction == 1 else side
	if posted():
		_turn_home()


## What someone who chases does before anything else, every frame: on the ground or in
## the air, that; while you are wanted, after you. True: that was this frame. False:
## nothing to chase, so the beat (and a backup officer nobody can see has gone home).
func _on_duty(delta: float) -> bool:
	if state == "down" or state == "thrown":
		visible = true
		if _brawl(delta):
			return true
	if _wanted != null and _wanted.stars > 0:
		if state != "chase":
			go("chase")
		visible = true
		_chase(delta)
		return true
	if state == "chase":
		_back_to_walking()
	if backup and not _near_camera(SLEEP_DISTANCE):
		queue_free()
		return true
	return false


## Whoever chases, that first. Then round the block, across at the zebra crossings;
## or whatever a blow or a fright has them doing instead. (One function, and most
## people are asleep in its first lines: a call more for each of them, every frame,
## is what a tidier split would cost.)
func _process(delta: float) -> void:
	if Screen.sparing and _sits_out(delta):
		return
	delta += _sat_out
	_sat_out = 0.0
	if _reeling > -REELS_AGAIN and _stagger(delta):
		return
	if _chases and _on_duty(delta):
		return
	_check_timer -= delta
	if _check_timer <= 0.0:
		_check_timer = 0.5
		var camera := get_viewport().get_camera_3d()
		visible = camera == null or camera.get_global_position().distance_to(get_global_position()) < SLEEP_DISTANCE or is_crossing() or needed or (state != "walk" and state != "busy")
		if not visible and (backup or _abroad):
			_out_of_sight(camera)
		elif not visible and state == "walk" and get_position().y < 0.1 and _own_round.is_empty():
			_off_the_street()
	if not visible:
		return
	if state == "busy":
		_work(delta)
		return
	if state == "walk" and not reports.is_empty():
		_phone_it_in()
	if state != "walk" and _brawl(delta):
		return

	var target: Vector3
	if is_crossing():
		target = _path[0]
		# At the curb: wait for the cars on this road to get a red light.
		if _wait_axis != "" and get_position().distance_to(target) < 0.15:
			var world := get_tree().get_first_node_in_group("world_root")
			var traffic: Node = world.traffic if world else null
			if traffic and traffic.signal_for(_wait_axis) != "red":
				_going = 0.0
				_body.animate(0.0, delta)
				return
			_wait_axis = ""
			_path.pop_front()
			return
	else:
		target = _ring[_index]

	var was := get_position()
	var here := was
	var to_target := target - was
	to_target.y = 0.0
	var far := to_target.length()
	var pace := speed * (3.2 if state == "flee" else 1.0)
	if _going != pace or _wait_axis != "":
		_went_in = Engine.get_process_frames()
		pace = _eased(pace, far - 0.15 if _wait_axis != "" else INF, delta)
	_body.animate(pace, delta)
	var step := pace * delta
	if far <= step:
		position = Vector3(target.x, was.y, target.z)
		if is_crossing():
			if _wait_axis == "":
				_path.pop_front()
				if _path.is_empty():
					# Over the crossing; or, for someone with a place of their own, at
					# the end of their way: their place, where walking ends. (Running
					# out at the door, the way ends on the pavement, and standing does
					# not follow running: they run on.)
					if not posted():
						if _crossing_to != block:
							_arrive_on_new_block()
					else:
						_take_post()
		else:
			var corner := _index
			_index = wrapi(_index + direction, 0, 4)
			if posted():
				# (They stay on their own block, and turn in on the side their door is on.)
				if state == "walk" and (corner if direction == 1 else wrapi(corner - 1, 0, 4)) == _door_side:
					_way_in(_way.size() - 1)
			else:
				var options := _crossings_at(corner)
				if not options.is_empty() and randf() < cross_chance:
					plan_crossing(options[randi() % options.size()])
		here = get_position()
	else:
		var goes := to_target / far
		to_target = goes * step
		if _abroad or Fallen.someone:
			if _abroad:
				to_target = Trunks.past(was, to_target, WIDE, far, get_instance_id())
			if Fallen.someone:
				to_target = Fallen.past(self, was, to_target, far)
			goes = to_target / step if step > 0.0 else Vector3.ZERO
		here += to_target
		if goes.dot(_headed) < 0.99999 and to_target != Vector3.ZERO:
			rotation.y = atan2(-to_target.x, -to_target.z)
			_headed = goes
	here.y = _ground_y(here)
	position = here
	# (Left out of town, by a chase or a fight or a throw or a car, the way home is over
	# the ground that is there, not at the height of the city's streets; and where it is
	# over water, or off the side of a bridge, it ends at the edge.)
	if _abroad:
		var ground := _footing(get_position()) if state != "walk" or _own_round.is_empty() else _own_round[0].y
		if is_nan(ground):
			position = was
			_path.clear()  # (a way off the round over the water ends at its edge: on from there)
		else:
			position.y = ground
		_abroad = _out_of_town()


## The pace of this step on the way to `pace`: nobody is at theirs at once, and they slow down
## towards a place where they stop, `room` (m) from here.
func _eased(pace: float, room: float, delta: float) -> float:
	var now := Engine.get_process_frames()
	if now - _went_in > 10 and delta < 0.1:
		_going = 0.0  # (they stood)
	_went_in = now
	if delta >= 0.1:
		_going = pace  # (out of the picture, a few steps at a time)
	_going = move_toward(_going, pace, (maxf(pace * PULLS, BOLTS if state == "flee" else 0.0) if _going < pace else SLOWS) * delta)
	if room < 2.0:
		_going = minf(_going, sqrt(2.0 * BRAKES * maxf(room, 0.0)) + 0.25)
	return _going


## Far off, one picture in two goes by without them (never while they fly). Out of the picture
## they go about their round a few times a second.
func _sits_out(delta: float) -> bool:
	_afar_in -= delta
	if _afar_in <= 0.0:
		_afar_in = 0.3
		var camera := get_viewport().get_camera_3d()
		_afar = camera != null and camera.get_global_position().distance_squared_to(get_global_position()) > AFAR * AFAR
	var most := 0.0
	if (state == "walk" or state == "busy") and Screen.misses(self):
		most = UNSEEN
	elif _afar and state != "thrown":
		most = delta
	if _sat_out + delta > most:
		return false
	_sat_out += delta
	return true


## Walking where nobody can see them, someone who is not from here is gone; someone
## from here who was out of town (a fare let out in a village, a fight that went up
## the road) is back in it, at the corner they were walking to (of the block nearest
## where they were: on the town's edge), unless someone can see that corner. (Who lives
## in a town stays there.)
func _out_of_sight(camera: Camera3D) -> void:
	if backup:
		queue_free()
		return
	if not _own_round.is_empty() or camera.global_position.distance_to(_ring[_index]) < SLEEP_DISTANCE:
		return
	position = _ring[_index]
	_abroad = false


## Nobody sleeps in the road, where the way home from a chase or a fright had them when you
## were gone: drivers would wait for somebody nobody can see. They do it on the pavement beside.
func _off_the_street() -> void:
	_back_to_walking()
	position = _on_line(position, _ring[wrapi(_index - direction, 0, 4)], _ring[_index])
	position.y = _ground_y(position)


## Is this person outside the city? (Where its edge is, is asked for once.)
func _out_of_town() -> bool:
	if not _town_known:
		if not is_inside_tree():
			return false
		_town_known = true
		if _world_node == null:
			_world_node = get_tree().get_first_node_in_group("world_root")
		var gen: RefCounted = _world_node.get("world_gen") if _world_node else null
		_has_country = gen != null
		_country = gen
	return _has_country and not _country.in_city(get_position().x, get_position().z)


func _chase(delta: float) -> void:
	var player: Node3D = _wanted.world.player
	if _wanted.over:
		# (You are down, or one of them has you, whom core/going_down.gd leads: the others look on.)
		if _wanted.held_by != self:
			_face((_wanted.player_position() - global_position) * Vector3(1, 0, 1))
			_body.animate(0.0, delta)
		return
	var to_player: Vector3 = _wanted.player_position() - get_global_position()
	var within_reach := absf(to_player.y) < 3.0  # (not from under a helicopter)
	to_player.y = 0.0
	var close: bool = within_reach and to_player.length() < (2.6 if player.vehicle else GRAB_RANGE)
	if gun and not close:
		gun.foe = player if _wanted.stars >= FIRES_FROM_STARS and _wanted.seen and not _wanted.gives_up() else null
		if gun.fight(delta):
			_route.clear()
			return
	var goal: Vector3 = _wanted.target() if _wanted.seen else _search_spot_now(delta)
	# A new plan when there is none, when this one is old, or when they have moved on
	# from where it was heading. A way round takes thought, so it is kept longer than
	# "straight at them", and only so many officers think in one frame.
	# (Back on a chase after anything else, a beat or the ground: the old plan is from
	# another place.)
	if Engine.get_process_frames() > _chased_frame + 2:
		_route.clear()
	_chased_frame = Engine.get_process_frames()
	_route_timer -= delta
	_route_age += delta
	if (_route.is_empty() or _route_timer <= 0.0 or (_route_age > STRAIGHT_FOR and _flat(goal, _route_goal) > GOAL_MOVED)) and _may_plan():
		var began := Time.get_ticks_usec()
		_route = _plan_route(goal)
		Screen.spend(Time.get_ticks_usec() - began)
		_route_goal = goal
		_route_age = 0.0
		_route_timer = WAY_FOR if _asked_the_ways else STRAIGHT_FOR
	# (Nobody is arrested while they swim: an officer can't get a hold from the bank.)
	if close and _wanted.seen and not player.swimming:
		_face(to_player)
		if gun:
			gun.point(delta, _wanted.player_position() + Vector3.UP * 1.2)
		else:
			_body.animate(0.0, delta)
		_arrest(delta, player)
		return
	_grab = maxf(0.0, _grab - delta)
	if _route.is_empty():
		_body.animate(0.0, delta)  # no plan yet: their turn to make one comes
		return
	var to_next := _route[0] - get_global_position()
	to_next.y = 0.0
	if to_next.length() < 0.5:
		if _route.size() > 1:
			_route.pop_front()
		else:
			# At the last place they were seen, or a spot of the search: look around,
			# turning where they stand (what they see is what they face). (The plan is
			# kept, so standing here does not ask for a new one every frame.)
			if not _wanted.seen:
				rotate_y(LOOK_ROUND * delta)
			_body.animate(0.0, delta)
		return
	var step := minf(CHASE_SPEED * delta, to_next.length())
	to_next = Trunks.past(get_position(), to_next.normalized() * step, WIDE, to_next.length(), get_instance_id())
	var next := get_position() + to_next
	var y := _footing(next)
	if to_next != Vector3.ZERO:
		_face(to_next.normalized())
	if is_nan(y):
		_body.animate(0.0, delta)  # the water's edge: as far as an officer goes
		return
	position = Vector3(next.x, y, next.z)
	_body.animate(CHASE_SPEED, delta)


## Where to look while nobody sees the player: first where they were last seen, then one
## spot after another somewhere in the search's circle round it (Wanted.search_radius,
## which grows), each picked when this officer has looked at the last or given up on it.
## A spot is drawn from where the officer stands and how many they have picked, so each
## officer goes their own way and a run is the same every time.
func _search_spot_now(delta: float) -> Vector3:
	var at: Vector3 = _wanted.last_seen
	if at != _search_at:
		_search_at = at
		_search_spot = at
		_search_left = SEARCH_FIRST
		_search_picks = 0
		return at
	_search_left -= delta
	if _flat(global_position, _search_spot) < SEARCH_LOOKED:
		_search_left = minf(_search_left, SEARCH_PAUSE)  # a look round, then on
	if _search_left <= 0.0:
		# (A spot inside a building, or across water, is no place to look: one that can be
		# walked to straight from the last-seen point, or that point again.)
		_search_spot = at
		for attempt in SEARCH_TRIES:
			_search_picks += 1
			var dice := hash([global_position.snapped(Vector3.ONE * 0.5), _search_picks])
			var turn := float(dice % 3600) / 3600.0 * TAU
			var out: float = _wanted.search_radius() * sqrt(float((dice / 3600) % 1000) / 1000.0)
			var spot := at + Vector3(cos(turn), 0.0, sin(turn)) * out
			if _can_go(at, spot):
				_search_spot = Trunks.beside(spot)
				break
		_search_left = SEARCH_EACH
	return _search_spot


## Close to the player: hold on until the arrest; from three stars, one without
## a weapon throws punches too.
func _arrest(delta: float, player: Node3D) -> void:
	if player.vehicle and absf(player.vehicle.speed) > 1.0:
		_grab = 0.0
		return
	_grab += delta
	_punch_cool -= delta
	if gun == null and _wanted.stars >= FIRES_FROM_STARS and _punch_cool <= 0.0 and not player.vehicle:
		_punch_cool = 1.2
		_body.punch()
		Audio.play_at("sounds/punch.wav", global_position + Vector3.UP)
		if player.has_method("take_hit"):
			player.take_hit(8.0, self)
		else:
			GameState.hurt(8.0)
	if _grab >= GRAB_SECONDS:
		_grab = 0.0
		_wanted.world.busted(self)


## Straight at them while nothing is in the way and there is ground ahead; otherwise along
## the ways on foot (core/ways.gd): the streets, the roads between towns, their bridges,
## the pier. So an officer goes round a building, and round water by the bridge.
func _plan_route(goal: Vector3) -> Array[Vector3]:
	_asked_the_ways = false
	var clear: bool = _wanted._clear_line(global_position, goal, false)
	var ahead := _as_far_as(global_position, goal) if clear else global_position
	var ways: RefCounted = _wanted.world.get("ways_on_foot")
	if ways == null or (clear and (ahead == goal or _flat(global_position, ahead) > SIGHT - WALK_CHECK)):
		return [goal]
	_asked_the_ways = true
	# (Someone in the water is in reach of no point: the ways then end at the nearest
	# one, without a look from each of the nearest few.)
	var afloat := is_nan(_footing(goal))
	var reach := func(from: Vector3, to: Vector3) -> bool: return (afloat and to == goal) or _can_go(from, to)
	# Already on a way: the new one goes on from the point they are heading for.
	var on_way := _route.size() > 1
	var route: Array[Vector3] = []
	for point in ways.route(_route[0] if on_way else global_position, goal, reach, on_way):
		route.append(point)
	# Not to the first point and back. On a way already, they are on the link to it:
	# when the new way comes straight back along that link, they turn where they are.
	# Otherwise, when they are past it and the one after can be had as well. And not on
	# to the last point when the goal is short of it and can be had from the one before.
	# (Each "can be had" is a whole line to look along: asked only when the distances
	# say it could matter.)
	if route.size() > 1:
		if on_way:
			if _beside_line(global_position, route[0], route[1]):
				route.pop_front()
		elif _flat(global_position, route[1]) < _flat(route[0], route[1]) and _can_go(global_position, route[1]):
			route.pop_front()
	if route.size() > 1 and _flat(route[-2], goal) < _flat(route[-2], route[-1]) and _can_go(route[-2], goal):
		route.pop_back()
	# For someone in the water the ways may end further from them than the ground
	# straight ahead does: off a beach they are nearer from the beach than from the pier
	# down the coast. Then the bank is where the chase ends.
	if afloat and clear and not route.is_empty() and _flat(ahead, goal) < _flat(route[-1], goal):
		route.clear()
	route.append(goal)
	return route


## Can someone on foot go straight from one place to the other: nothing solid between
## them at head height, and something to stand on at every step. Further than SIGHT the
## answer is no, unlooked: the points of a way are closer together than that.
func _can_go(from: Vector3, to: Vector3) -> bool:
	return _flat(from, to) <= SIGHT and _wanted._clear_line(from, to, false) and _as_far_as(from, to) == to


## How far along the straight line from one place to another there is something to
## stand on (ground, a deck, planks, water to the knees): `to` itself when all the way.
## Nobody can tell further than SIGHT, and the answer stops there.
func _as_far_as(from: Vector3, to: Vector3) -> Vector3:
	var gen: RefCounted = _wanted.world.get("world_gen")
	if gen == null or (gen.in_city(from.x, from.z) and gen.in_city(to.x, to.z)):
		return to
	var flat := Vector3(to.x - from.x, 0.0, to.z - from.z)
	var far := flat.length()
	var steps := ceili(minf(far, SIGHT) / WALK_CHECK)
	var along := flat / maxf(far, 0.001)
	var reached := from
	for k in range(1, steps + 1):
		var spot := from + along * minf(k * WALK_CHECK, far)
		if is_nan(_footing(spot)):
			return reached
		reached = spot
	return to if far <= SIGHT else reached


static func _may_plan() -> bool:
	var frame := Engine.get_process_frames()
	if frame != _plans_frame:
		_plans_frame = frame
		_plans = 0
	_plans += 1
	return _plans <= PLANS_A_FRAME


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## The point of the straight line between two places that is nearest to a third (flat:
## at the height of the first of the two).
static func _on_line(place: Vector3, from: Vector3, to: Vector3) -> Vector3:
	var along := Vector2(to.x - from.x, to.z - from.z)
	var t := clampf(Vector2(place.x - from.x, place.z - from.z).dot(along) / maxf(along.length_squared(), 0.0001), 0.0, 1.0)
	return Vector3(from.x + along.x * t, from.y, from.z + along.y * t)


## Is a place within a couple of steps of the straight line between two others (flat)?
static func _beside_line(place: Vector3, from: Vector3, to: Vector3) -> bool:
	var a := Vector2(from.x, from.z)
	var along := Vector2(to.x, to.z) - a
	var p := Vector2(place.x, place.z)
	var t := clampf((p - a).dot(along) / maxf(along.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + along * t) < 1.5


func _face(dir: Vector3) -> void:
	if dir.length() > 0.01:
		look_at(global_position + dir.normalized(), Vector3.UP)


func _near_camera(distance: float) -> bool:
	var camera := get_viewport().get_camera_3d()
	return camera != null and camera.get_global_position().distance_to(get_global_position()) < distance
