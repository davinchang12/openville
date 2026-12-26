extends Node
## The wanted level. Crimes the police hear about add heat; heat sets the stars (0-5).
## While wanted, every officer chases: towards the player when any of them can see the
## player and knows them (they share it by radio). Out of every officer's sight the police
## know only what the player looked like (`description`, core/description.gd) and where they
## were last seen (`last_seen`): they search round it, in a circle that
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
##
## What the police know of you is what was seen. Out of sight, an officer who sees you
## again knows you only if you fit it, and not at once (DOUBT). Change your shirt or your
## vehicle with no officer looking and you no longer fit: a star goes.

signal stars_changed(stars: int)
## Once a second while they are after you: what else is sent is up to core/response.gd.
signal backup_called

const Crimes := preload("res://core/crimes.gd")
const Description := preload("res://core/description.gd")
const Trunks := preload("res://core/trunks.gd")
const Around := preload("res://core/around.gd")
const Screen := preload("res://core/screen.gd")
const Plates := preload("res://core/plates.gd")

## Heat needed for each star.
const STAR_HEAT := [1.0, 3.0, 6.0, 10.0, 15.0]
## Seconds out of sight before the police give up, per star.
const LOSE_SECONDS := [0.0, 12.0, 16.0, 20.0, 25.0, 30.0]
## How the police see: for each kind of watcher, half the angle of their view cone
## (degrees either side of straight ahead) and how far it reaches (m) by day in clear
## weather. A patrol car's crew looks out of the windscreen and both side windows: a car
## that pulls up beside you sees you, one that has gone past does not. From a helicopter
## the reach is along the ground, whatever its height; what hides you there is a roof, a
## bridge or a wood (core/spotter.gd).
const SIGHT := {
	"on_foot": {"half_angle": 60.0, "range": 35.0},
	"car": {"half_angle": 100.0, "range": 40.0},
	"air": {"half_angle": 55.0, "range": 105.0},
}
## With five stars the whole city is looking: officers see this much further, and this
## often (s) someone in the street who sees you tells the police where. (It moves the
## search. It does not start it over: you can still be lost.)
const ALL_LOOK := 1.25
const TIP_EVERY := 7.0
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
## How long an officer looks at someone who fits before they are sure (s): right beside
## them, and at the end of their sight. Half as good a fit takes twice as long. Out of
## sight, it takes FORGETS seconds to be back where they started.
const DOUBT := Vector2(0.5, 2.0)
const FORGETS := 3.0
## Seconds they look for you before they see that nobody fits.
const SHAKEN_AFTER := 5.0
## Seconds from taking someone's car to its owner reporting it stolen.
const MISSED_AFTER := 60.0
## Officers chasing at each star (the foot patrol plus backup).
const RESPONDERS := [0, 2, 4, 6, 8, 10]

var world: Node
var heat := 0.0
var stars := 0
var last_seen := Vector3.ZERO
## True while at least one officer can see the player and knows it is them.
var seen := false
var description := Description.new()
var unseen_time := 0.0
## How long you have stood still on foot with nothing raised (s): for GIVES_UP_AFTER, and
## they take it that you have had enough, hold their fire and come to arrest you.
var still := 0.0
const GIVES_UP_AFTER := 2.0
## It is over with: you lie there, or one of them has you (core/going_down.gd). Nobody fires, looks for
## you or loses you until it is done; and which officer it is that has you.
var over := false
var held_by: Node3D
var _check := 0.0
var _backup_check := 0.0
## Seconds of play since the start: what a report is dated by.
var _now := 0.0
## Whoever you ran over last, until it is clear whether you left them: {"who", "where", "when"}.
var _ran_over := {}
var _speeding_cool := 0.0
var _tip_in := 0.0
## How sure the officer who has you in view is that it is you (1: sure); whether any had
## at the last look, and what you looked like then.
var _sure := 0.0
var _in_view := false
var _look := Description.new()
## Out of sight you stopped fitting, and a star went for it: once, until they know better.
var _shaken := false
## The car you were in at the last look, and those you took from someone: by instance id,
## {"left" (s until its owner reports it), "words"}. Reported, an officer who sees you in
## it knows it.
var _car := 0
var _missed := {}
var _radio := ""
var _radio_in := 0.0


func gives_up() -> bool:
	return over or still > GIVES_UP_AFTER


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
				_ran_over = {"who": npc, "where": where, "when": _now, "saw": Description.of(world.player)}
	_notice(kind, where)


## Who noticed? An officer who saw it: the police know, and that is that. Heard: they
## know, and whoever saw it phones as well. Otherwise it waits on the phone. `victim`:
## whoever knows of it wherever they are by now. `saw`: how you looked, if not as you do.
func _notice(kind: String, where: Vector3, victim: Node3D = null, saw: RefCounted = null) -> void:
	var incident := {"kind": kind, "where": where, "when": _now, "known": false, "saw": saw if saw else Description.of(world.player), "who": GameState.who}
	var callers := bystanders(where, Crimes.TABLE[kind]["reported"])
	if victim and _can_tell(victim) and not callers.has(victim):
		callers.push_front(victim)
	if officer_sees(where) or (victim and victim.is_in_group("police") and _can_tell(victim)):
		learn(incident)
		if kind != "hit_and_run" and heat > 0.0:  # (else they let it go)
			spotted()
		return
	if heard(where, Crimes.TABLE[kind]["heard"]):
		learn(incident, false)
	var told := 0
	for who: Node3D in callers:
		if told < CALLERS and who.phones():
			who.witness(incident)
			told += 1


## The police know of this now, and from someone who `saw` it what you looked like. (Two
## may phone in the same thing: it counts once.) The search moves to where it happened,
## unless they have seen you themselves since.
func learn(incident: Dictionary, saw := true) -> void:
	if incident.get("who", GameState.who) != GameState.who:
		world.systems["leads"].told_of(incident, saw)  # (somebody else's doing: core/leads.gd)
		return
	var news: bool = stars == 0 or _now - incident["when"] <= unseen_time + CHECK_EVERY
	if stars == 0:
		description = Description.new()
	var told_more: bool = saw and (description.update(incident["saw"]) if news else description.fill_in(incident["saw"]))
	if incident["known"]:
		if told_more:
			_say_on_radio(_suspect())
		return
	incident["known"] = true
	var crime: Dictionary = Crimes.TABLE[incident["kind"]]
	if stars == 0 and world.systems["aftermath"].looks_away(crime["heat"]):
		_say_on_radio(Content.t("radio_let_go"))
		return
	heat += crime["heat"]
	if news:
		last_seen = incident["where"]
		unseen_time = 0.0
		_shaken = false
	_say_on_radio(Content.t("radio_" + crime["words"]) + " " + _suspect())
	_set_stars(_stars_for(heat))


## An alarm that rings at the station: they know at once, and it was you they saw on the
## camera over the door.
func alarmed(kind: String, where: Vector3) -> void:
	learn({"kind": kind, "where": where, "when": _now, "known": false, "saw": Description.of(world.player), "who": GameState.who})


func _say_on_radio(line: String) -> void:
	_radio = line
	_radio_in = RADIO_AFTER


## What the police know of you, as the radio puts it.
func _suspect() -> String:
	return Content.t("radio_suspect", [description.words()]) if description.known() else Content.t("radio_nobody")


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
	var level := absf(to.y) < 2.0 * NEAR
	to.y = 0.0
	var gap := to.length()
	# (Someone creeping about is harder to notice: core/stealth.gd.)
	var quiet: Node = world.systems.get("stealth") if world else null
	var noticed: Vector2 = quiet.noticed(where, NEAR) if quiet else Vector2(NEAR, 1.0)
	if gap < noticed.x and level:
		return true
	var view := cone(cop)
	if gap > view.y * noticed.y:
		return false
	var forward := -cop.global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.0001 or forward.normalized().dot(to / gap) < cos(view.x):
		return false
	if _from_the_air(cop) and under_leaves(where):
		return false
	return _clear_line(cop.global_position, where)


static func _from_the_air(cop: Node) -> bool:
	return cop.get("air") == true


## In a wood, on the ground: the crowns close over it. (They are not solid: a ray would
## go through them.)
func under_leaves(at: Vector3) -> bool:
	var gen: RefCounted = world.get("world_gen")
	if gen == null:
		return false
	var ground: float = gen.height(at.x, at.z)
	var grows: String = gen.vegetation(at.x, at.z, ground, 0.0)
	return at.y - ground < 3.0 and (grows == "mangrove" or (grows == "tree" and gen.is_forest(at.x, at.z)))


## An officer's view cone now: (half its angle in radians, how far it reaches in m).
## Night and the weather shorten the reach.
func cone(cop: Node) -> Vector2:
	var kind: Dictionary = SIGHT["air" if _from_the_air(cop) else "car" if cop.get("police") == true else "on_foot"]
	return Vector2(deg_to_rad(kind["half_angle"]), kind["range"] * sight_share() * (ALL_LOOK if stars >= 5 else 1.0))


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
	_missed = {}
	_sure = 0.0
	_in_view = false
	for npc in get_tree().get_nodes_in_group("npc"):
		npc.hang_up()
	# (Nobody is looking for you now: the next chase starts from what is seen then, not
	# from what was seen in this one before a frame has gone by to forget it.)
	seen = false
	if stars != 0:
		stars = 0
		stars_changed.emit(0)


## For the save: how badly they want you, where they saw you last and what they know.
func save() -> Dictionary:
	if stars == 0:
		return {}
	return {"stars": stars, "heat": snappedf(heat, 0.01), "seen_at": [snappedf(last_seen.x, 0.1), snappedf(last_seen.y, 0.1), snappedf(last_seen.z, 0.1)], "looks": looks_of(description)}


## What is known of how somebody looks, as a save has it, and back.
static func looks_of(what: Description) -> Dictionary:
	return {"shirt": what.shirt, "hat": what.hat, "ride": what.ride, "paint": what.paint, "going": what.going}


static func read_looks(looks: Dictionary) -> Description:
	var out := Description.new()
	if Content.vehicles.has(looks.get("ride", "")) or looks.get("ride", "") == Description.FOOT:
		out.ride = looks["ride"]
		out.paint = looks.get("paint", "")
	out.shirt = looks.get("shirt", "")
	out.hat = String(looks.get("hat", ""))
	out.going = looks.get("going", "")
	return out


## As it was: they start looking from where they saw you last, afresh.
func restore(data: Dictionary) -> void:
	clear()
	_know(data)


## Somebody else is you from now on (core/leads.gd), and this is what the police know of
## them. Whoever is about to phone goes on phoning, about the one they saw; a car reported
## stolen stays reported, whoever is in it. Whoever ran someone over and is gone has left them
## there.
func hand_over(data: Dictionary) -> void:
	heat = 0.0
	unseen_time = 0.0
	still = 0.0
	seen = false
	_sure = 0.0
	_in_view = false
	_shaken = false
	_speeding_cool = 0.0
	var was := stars
	stars = 0
	_know(data)
	if stars == 0 and was != 0:
		stars_changed.emit(0)


## Before they are gone: what they did is still theirs.
func before_hand_over() -> void:
	if not _ran_over.is_empty():
		var left := _ran_over
		_ran_over = {}
		if is_instance_valid(left["who"]):
			_notice("hit_and_run", left["where"], left["who"], left["saw"])


func _know(data: Dictionary) -> void:
	description = read_looks(data.get("looks", {}))
	if data.is_empty():
		return
	last_seen = Content.vec3(data.get("seen_at"))
	heat = float(data.get("heat", 0.0))
	stars = clampi(int(data.get("stars", 0)), 0, 5)
	stars_changed.emit(stars)


func player_position() -> Vector3:
	var player: Node3D = world.player
	return player.vehicle.global_position if player.vehicle else player.global_position


## Where officers head: the player while seen, otherwise the last place they were seen
## (from there an officer on foot searches round it: see Person._search_spot_now).
func target() -> Vector3:
	return player_position() if seen else last_seen


func _process(delta: float) -> void:
	if over:
		return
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
		_watch_the_car()
		if stars == 0:
			_watch_speed()
			_watch_for_stolen()
	if stars == 0:
		seen = false
		still = 0.0
		heat = move_toward(heat, 0.0, COOLS * delta)
		return
	var player: Node3D = world.player
	var stands: bool = player.vehicle == null and player.velocity.length() < 0.5 and not (player.gunplay and player.gunplay.raised)
	still = still + delta if stands else 0.0
	if checking:
		_look_out()
	if seen:
		unseen_time = 0.0
	else:
		unseen_time += delta
		if stars >= 5:
			_take_tips(delta)
		if unseen_time > LOSE_SECONDS[stars]:
			_set_stars(0)
			return
	_backup_check -= delta
	if _backup_check <= 0.0 and Screen.my_turn():
		_backup_check = 1.0
		_call_backup()


## Does an officer see you, and know you? Once they do, they do for as long as you are in
## sight, whatever you put on or get into. Out of sight and not fitting, a star goes.
func _look_out() -> void:
	var look: RefCounted = Description.of(world.player)
	var gap := player_position().distance_to(last_seen)
	var fit := 1.0 if in_reported_car() else description.fits(look, gap)
	if _in_view and not look.same(_look) and description.fits(_look, gap) > 0.0:
		_sure = 1.0  # (changed before their eyes)
	_in_view = _grow_sure(fit)
	_look = look
	seen = _in_view and _sure >= 1.0
	if seen:
		spotted()
	elif not _in_view and fit <= 0.0 and description.known() and not _shaken and unseen_time > SHAKEN_AFTER:
		_shaken = true
		heat = STAR_HEAT[stars - 2] if stars > 1 else 0.0
		_say_on_radio(Content.t("radio_no_match"))
		_set_stars(stars - 1)


## Is any officer looking at you? The nearer, and the better you fit (`fit`), the sooner
## they are sure.
func _grow_sure(fit: float) -> bool:
	var at := player_position()
	var quickest := INF
	for cop in get_tree().get_nodes_in_group("police"):
		if sees(cop, at):
			quickest = minf(quickest, lerpf(DOUBT.x, DOUBT.y, clampf(cop.global_position.distance_to(at) / cone(cop).y, 0.0, 1.0)))
	if quickest == INF:
		_sure = move_toward(_sure, 0.0, CHECK_EVERY / FORGETS)
	elif _sure < 1.0:
		_sure = minf(1.0, _sure + fit * CHECK_EVERY / quickest)
	return quickest != INF


## An officer has you before them and knows it is you: this is where you are, and how you look.
func spotted() -> void:
	if description.update(Description.of(world.player)):
		_say_on_radio(_suspect())
	last_seen = player_position()
	unseen_time = 0.0
	_sure = 1.0
	_shaken = false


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
		_notice("hit_and_run", left["where"], left["who"], left["saw"])  # (nothing anyone would run from)


func _watch_speed() -> void:
	_speeding_cool -= CHECK_EVERY
	var car: Node3D = world.player.vehicle
	if car == null or car.water or car.def.get("air", false) or _speeding_cool > 0.0 or absf(car.speed) <= speed_limit(car.global_position):
		return
	if officer_sees(car.global_position):
		_speeding_cool = SPEEDING_AGAIN
		GameState.report_crime("speeding", car.global_position, world.player)


## A car you took from someone (out of traffic, or from where it was parked) is missed.
## Not one from your own garage: that is yours now.
func _watch_the_car() -> void:
	var car: Node3D = world.player.vehicle
	var id: int = car.get_instance_id() if car else 0
	if id != _car:
		_car = id
		if car and world.home and world.home.holds(car.global_position):
			_missed.erase(id)
		elif car and not _missed.has(id) and not car.has_meta(&"plated") and (String(car.key).begins_with("taken:") or car.parked_by_owner()):
			_missed[id] = {"left": MISSED_AFTER, "words": Description.of(world.player).vehicle_words(), "plate": Plates.said(car.plate) if car.handling else ""}
	for taken: Dictionary in _missed.values():
		if taken["left"] > 0.0:
			taken["left"] -= CHECK_EVERY
			if taken["left"] <= 0.0:
				_say_on_radio(Content.t("radio_missed", [taken["words"] if taken["plate"] == "" else Content.t("vehicle_with_plate", [taken["words"], taken["plate"]])]))


func in_reported_car() -> bool:
	var car: Node3D = world.player.vehicle
	return car != null and _missed.has(car.get_instance_id()) and _missed[car.get_instance_id()]["left"] <= 0.0


## Not wanted, but in a car they know is stolen: an officer who has made sure of it.
func _watch_for_stolen() -> void:
	if in_reported_car() and _grow_sure(1.0) and _sure >= 1.0:
		GameState.report_crime("stolen_car", player_position(), world.player)


## How fast you may drive there before an officer minds (m/s): in the streets, or out on
## the roads between towns.
func speed_limit(at: Vector3) -> float:
	var in_town := Around.in_city(world, at)
	var place: Dictionary = world.region if in_town else world.region.get("world", {})
	return float(place.get("traffic", {}).get("speed", [7, 11])[1]) * OVER_TRAFFIC


## Nothing solid (a building, a wall, a trunk) between two points at head height. `trunks`: not so
## for whoever asks whether one could walk there, or whether you would see a thing appear.
func _clear_line(from: Vector3, to: Vector3, trunks := true) -> bool:
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 1.5, to + Vector3.UP * 1.5, (1 | Trunks.LAYER) if trunks else 1)
	var player: CollisionObject3D = world.player
	query.exclude = [player.get_rid()]
	if player.vehicle is CollisionObject3D:
		query.exclude.append(player.vehicle.get_rid())
	return space.intersect_ray(query).is_empty() and not (trunks and Trunks.hide(query.from, query.to))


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
	backup_called.emit()


## Five stars: anyone in the street who sees you while the police do not.
func _take_tips(delta: float) -> void:
	_tip_in -= delta
	if _tip_in > 0.0:
		return
	_tip_in = TIP_EVERY
	var at := player_position()
	var seen_by := bystanders(at, WITNESS_RANGE)
	if not seen_by.is_empty() and description.fits(Description.of(world.player), 0.0) > 0.0:
		last_seen = at
		_say_on_radio(Content.t("radio_tip"))


## Caught where you may not be, or in the act: the police know at once, and see you.
func caught(kind: String, where: Vector3) -> void:
	learn({"kind": kind, "where": where, "when": _now, "known": false, "saw": Description.of(world.player), "who": GameState.who})
	spotted()


## This vehicle is painted and plated anew and nobody saw it done: neither its owner's
## report nor what was seen of it is any use to them now. (The colour says the rest: it
## no longer fits.)
func forget_vehicle(car: Node) -> void:
	_missed.erase(car.get_instance_id())
	car.set_meta(&"plated", true)
	_sure = 0.0
