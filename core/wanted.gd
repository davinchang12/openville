extends Node
## The wanted level. Crimes the police hear about add heat; heat sets the stars (0-5).
## While wanted, every officer chases: towards the player when any of them can see the
## player (they share it by radio). Out of every officer's sight the police know only
## where the player was last seen (`last_seen`): they search round it, in a circle that
## grows the longer nobody sees the player (`search_radius`), and once the player has been
## out of every officer's sight for long enough they give up and the stars clear.
##
## Officers see by a cone (SIGHT): in front of them, as far as the light and the weather
## let them (`cone`), with nothing solid in between; and anyone right beside them (NEAR),
## whichever way they face.
##
## A crime (core/crimes.gd) counts once the police know of it: at once when an officer
## sees or hears it, and otherwise when a bystander who saw it has got clear and phoned it
## in (Person.witness), which you can stop. Nobody saw it: it never happened.

signal stars_changed(stars: int)

const Crimes := preload("res://core/crimes.gd")

## Heat needed for each star.
const STAR_HEAT := [1.0, 3.0, 6.0, 10.0, 15.0]
## Seconds out of sight before the police give up, per star.
const LOSE_SECONDS := [0.0, 12.0, 16.0, 20.0, 25.0, 30.0]
## How the police see: for each kind of watcher, half the angle of their view cone
## (degrees either side of straight ahead) and how far it reaches (m) by day in clear
## weather. A patrol car's crew looks out of the windscreen and both side windows: a car
## that pulls up beside you sees you, one that has gone past does not.
const SIGHT := {
	"on_foot": {"half_angle": 60.0, "range": 35.0},
	"car": {"half_angle": 100.0, "range": 40.0},
}
## Anyone this near (m) is noticed whichever way the officer faces: heard, or bumped into.
const NEAR := 3.0
## At full night every range is this share of the day's (Weather.sight() takes its own
## share for rain and fog on top).
const NIGHT_SIGHT := 0.7
## The search, out of every officer's sight: a circle round where the player was last
## seen, this wide (m) at first, growing this much a second, up to this.
const SEARCH_FROM := 10.0
const SEARCH_GROWS := 2.0
const SEARCH_MOST := 60.0
const WITNESS_RANGE := 20.0
## How many of those who saw a crime phone it in: the nearest few. (Everyone else leaves
## it to them, and to stop the call you need not stop the whole street.)
const CALLERS := 2
## Heat short of a star is forgotten, this much a second: two of the lesser crimes (0.6)
## within 50 s are a star.
const COOLS := 0.004
## You ran someone over: this far away (m) within this long (s), you left them there. (Not
## before they could be up again to say so.)
const LEFT_BEHIND := 40.0
const LEFT_AFTER := 6.0
const STAYED := 30.0
## Speeding is going this many times as fast as the fastest traffic there does, in front of
## an officer; and how long (s) before they would hold it against you again.
const OVER_TRAFFIC := 1.5
const SPEEDING_AGAIN := 20.0
## Seconds from the police knowing something to the radio saying it.
const RADIO_AFTER := 1.0
const CHECK_EVERY := 0.25
## Officers chasing at each star (the foot patrol plus backup).
const RESPONDERS := [0, 2, 4, 6, 8, 10]

var world: Node
var heat := 0.0
var stars := 0
var last_seen := Vector3.ZERO
## True while at least one officer can see the player.
var seen := false
var unseen_time := 0.0
var _check := 0.0
var _backup_check := 0.0
## Seconds of play since the start: what a report is dated by.
var _now := 0.0
## Whoever you ran over last, until it is clear whether you left them: {"who", "where", "when"}.
var _ran_over := {}
var _speeding_cool := 0.0
var _radio := ""
var _radio_in := 0.0


func setup(p_world: Node) -> void:
	world = p_world
	add_to_group("wanted")
	GameState.crime.connect(_on_crime)


func _on_crime(kind: String, where: Vector3, by: Node) -> void:
	if by == null or not by.is_in_group("player") or not Crimes.TABLE.has(kind):
		return
	if kind == "run_over" or kind == "run_over_cop":
		for npc in Nearby.around(&"npc", where, 1.0):
			if npc.global_position.distance_to(where) < 1.0 and not _can_tell(npc):
				_ran_over = {"who": npc, "where": where, "when": _now}
	_notice(kind, where)


## Who noticed? An officer who saw it: the police know, and that is that. Heard: they
## know, and whoever saw it phones as well. Otherwise it waits on the phone. `victim`:
## whoever knows of it wherever they are by now.
func _notice(kind: String, where: Vector3, victim: Node3D = null) -> void:
	var incident := {"kind": kind, "where": where, "when": _now, "known": false}
	var callers := bystanders(where, Crimes.TABLE[kind]["reported"])
	if victim and _can_tell(victim) and not callers.has(victim):
		callers.push_front(victim)
	if officer_sees(where) or (victim and victim.is_in_group("police") and _can_tell(victim)):
		learn(incident)
		return
	if heard(where, Crimes.TABLE[kind]["heard"]):
		learn(incident)
	for who in callers.slice(0, CALLERS):
		who.witness(incident)


## The police know of this now. (Two may phone in the same thing: it counts once.) The
## search moves to where it happened, unless they have seen you themselves since.
func learn(incident: Dictionary) -> void:
	if incident["known"]:
		return
	incident["known"] = true
	var crime: Dictionary = Crimes.TABLE[incident["kind"]]
	heat += crime["heat"]
	if stars == 0 or _now - incident["when"] <= unseen_time:
		last_seen = incident["where"]
		unseen_time = 0.0
	_radio = Content.t("radio_" + crime["words"])
	_radio_in = RADIO_AFTER
	_set_stars(_stars_for(heat))


## Did anyone who can tell see what happened at `where`?
func witnessed(where: Vector3) -> bool:
	return officer_sees(where) or not bystanders(where, WITNESS_RANGE).is_empty()


func officer_sees(where: Vector3) -> bool:
	for cop in get_tree().get_nodes_in_group("police"):
		if cop.global_position.distance_to(where) > 0.5 and sees(cop, where):
			return true
	return false


## Everyone but the police who saw what happened at `where` and can tell, nearest first:
## within `reach` and as far as they notice things, with nothing solid between them and it
## (or you). Not someone lying in the road, which is where whoever was run over is.
## (Someone punched is still on their feet, and tells.)
func bystanders(where: Vector3, reach: float) -> Array:
	var gaps := {}
	for npc in Nearby.around(&"npc", where, reach):
		var gap: float = npc.global_position.distance_to(where)
		if not npc.is_in_group("police") and _can_tell(npc) and gap < minf(reach, npc.notices) \
				and (_clear_line(npc.global_position, where) or _clear_line(npc.global_position, player_position())):
			gaps[npc] = gap
	var saw := gaps.keys()
	saw.sort_custom(func(a: Node, b: Node) -> bool: return gaps[a] < gaps[b])
	return saw


## Does this officer (on foot, or a patrol car's crew) see `where`: someone beside them,
## or in their cone with nothing solid in between. Nobody down or thrown sees anything.
func sees(cop: Node3D, where: Vector3) -> bool:
	if not _can_tell(cop):
		return false
	var to := where - cop.global_position
	to.y = 0.0
	var gap := to.length()
	if gap < NEAR:
		return true
	var view := cone(cop)
	if gap > view.y:
		return false
	var forward := -cop.global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.0001 or forward.normalized().dot(to / gap) < cos(view.x):
		return false
	return _clear_line(cop.global_position, where)


## An officer's view cone now: (half its angle in radians, how far it reaches in m).
## Night and the weather shorten the reach.
func cone(cop: Node) -> Vector2:
	var kind: Dictionary = SIGHT["car" if cop.get("police") == true else "on_foot"]
	return Vector2(deg_to_rad(kind["half_angle"]), kind["range"] * sight_share())


## How much of a day's clear-weather sight there is: darkness, rain and fog take theirs.
func sight_share() -> float:
	var share := lerpf(1.0, NIGHT_SIGHT, Materials.night)
	var weather: Node = world.get("weather") if world else null
	if weather != null and weather.has_method("sight"):
		share *= weather.sight()
	return share


## How far round where the player was last seen the police look: wider the longer nobody
## has seen them.
func search_radius() -> float:
	return minf(SEARCH_FROM + SEARCH_GROWS * unseen_time, SEARCH_MOST)


## Did an officer hear it from where they are (`radius` m: 0, nobody)?
func heard(where: Vector3, radius: float) -> bool:
	for cop in get_tree().get_nodes_in_group("police"):
		if _can_tell(cop) and cop.global_position.distance_to(where) < radius:
			return true
	return false


static func _can_tell(someone: Node) -> bool:
	return someone.state != "down" and someone.state != "thrown"


static func _stars_for(amount: float) -> int:
	var count := 0
	for need in STAR_HEAT:
		if amount >= need:
			count += 1
	return count


func _set_stars(value: int) -> void:
	value = clampi(value, 0, 5)
	if value == stars:
		return
	var was := stars
	stars = value
	stars_changed.emit(stars)
	if stars == 0 and was > 0:
		heat = 0.0
		GameState.notify(Content.t("lost_police"))


## Clears the stars without a "lost them" notice (busted, wasted, a fresh game), and
## whatever anyone was about to tell the police.
func clear() -> void:
	heat = 0.0
	unseen_time = 0.0
	_ran_over = {}
	_radio_in = 0.0
	for npc in get_tree().get_nodes_in_group("npc"):
		npc.hang_up()
	# (Nobody is looking for you now: the next chase starts from what is seen then, not
	# from what was seen in this one before a frame has gone by to forget it.)
	seen = false
	if stars != 0:
		stars = 0
		stars_changed.emit(0)


func player_position() -> Vector3:
	var player: Node3D = world.player
	return player.vehicle.global_position if player.vehicle else player.global_position


## Where officers head: the player while seen, otherwise the last place they were seen
## (from there an officer on foot searches round it: see Person._search_spot_now).
func target() -> Vector3:
	return player_position() if seen else last_seen


func _process(delta: float) -> void:
	_now += delta
	if _radio_in > 0.0:
		_radio_in -= delta
		if _radio_in <= 0.0:
			GameState.say(Content.t("radio"), _radio)
	_check -= delta
	var checking := _check <= 0.0
	if checking:
		_check = CHECK_EVERY
		_look_back()
	if stars == 0:
		seen = false
		heat = move_toward(heat, 0.0, COOLS * delta)
		if checking:
			_watch_speed()
		return
	if checking:
		seen = _any_cop_sees(player_position())
		if seen:
			last_seen = player_position()
	if seen:
		unseen_time = 0.0
	else:
		unseen_time += delta
		if unseen_time > LOSE_SECONDS[stars]:
			_set_stars(0)
			return
	_backup_check -= delta
	if _backup_check <= 0.0:
		_backup_check = 1.0
		_call_backup()


## Whoever you ran over: did you leave them there?
func _look_back() -> void:
	if _ran_over.is_empty():
		return
	var ago: float = _now - _ran_over["when"]
	if not is_instance_valid(_ran_over["who"]) or ago > STAYED:
		_ran_over = {}
	elif ago > LEFT_AFTER and player_position().distance_to(_ran_over["where"]) > LEFT_BEHIND:
		var left := _ran_over
		_ran_over = {}
		_notice("hit_and_run", left["where"], left["who"])  # (nothing anyone would run from)


func _watch_speed() -> void:
	_speeding_cool -= CHECK_EVERY
	var car: Node3D = world.player.vehicle
	if car == null or car.water or _speeding_cool > 0.0 or absf(car.speed) <= speed_limit(car.global_position):
		return
	if officer_sees(car.global_position):
		_speeding_cool = SPEEDING_AGAIN
		GameState.report_crime("speeding", car.global_position, world.player)


## How fast you may drive there before an officer minds (m/s): in the streets, or out on
## the roads between towns.
func speed_limit(at: Vector3) -> float:
	var gen: RefCounted = world.get("world_gen")
	var in_town: bool = gen == null or gen.city_rect.has_point(Vector2(at.x, at.z))
	var place: Dictionary = world.region if in_town else world.region.get("world", {})
	return float(place.get("traffic", {}).get("speed", [7, 11])[1]) * OVER_TRAFFIC


func _any_cop_sees(where: Vector3) -> bool:
	for cop in get_tree().get_nodes_in_group("police"):
		if sees(cop, where):
			return true
	return false


## Nothing solid (a building, a wall) between two points at head height.
func _clear_line(from: Vector3, to: Vector3) -> bool:
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 1.5, to + Vector3.UP * 1.5, 1)
	var player: CollisionObject3D = world.player
	query.exclude = [player.get_rid()]
	if player.vehicle is CollisionObject3D:
		query.exclude.append(player.vehicle.get_rid())
	return space.intersect_ray(query).is_empty()


## More officers join the chase as the stars go up, arriving from out of sight.
## How many officers on foot are up and about. Patrol cars are "police" too (they see you
## and give chase), and counting them as responders meant two patrol cars used up the
## backup for two stars: nobody else ever came.
func on_foot() -> int:
	var active := 0
	for cop in get_tree().get_nodes_in_group("police"):
		if cop.get("backup") != null and cop.state != "down":
			active += 1
	return active


func _call_backup() -> void:
	if on_foot() < RESPONDERS[stars]:
		world.spawn_backup_cop(last_seen)
