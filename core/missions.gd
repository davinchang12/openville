extends Node
## People with work for you, and the work: which missions (content/regions/<region>/missions/,
## docs/missions.md) are there to be done now, who stands where with one at which hours, who
## calls or writes when something is up, the one that is under way (core/mission_run.gd),
## and which are done and how well.
##
## A mission that fails can be tried again from its last checkpoint; after three times it
## can be let go, and the story goes on as if it had been done, without its money or its
## medal. One that is done can be played again from the phone.
##
## Most begin with whoever gives them, face to face. Some ("starts") begin at the board on
## the garage wall at home, where the big job is planned, and some with a call: those are
## taken on the phone.

const Run := preload("res://core/mission_run.gd")
const Card := preload("res://core/mission_card.gd")
const CastMember := preload("res://core/cast_member.gd")
const Places := preload("res://core/places.gd")
const MissionThing := preload("res://core/mission_thing.gd")

## Something about what there is to do has changed.
signal changed
## Somebody wrote or rang.
signal message(from: String, text: String)
## Something in the story came true (businesses, the market and the contacts listen).
signal fact_changed(name: String)

const SKIP_AFTER := 3
const MEDALS := ["bronze", "silver", "gold"]
## Someone waits where they said while you are this near (m), and is not there otherwise.
const SEEN_FROM := 130.0
const LOOK_EVERY := 0.5
## The arcs that are the story; the rest is on the side.
const STORY := ["main", "tide"]
## From something having come up to the call about it (s).
const CALLS_AFTER := 14.0
const MESSAGES_KEPT := 40
## Played again, a mission pays this share of what it did.
const AGAIN := 0.1
## The board: what it looks like, and where it hangs in the garage (on the wall between you
## and the neighbours, at the height of your eyes).
const BOARD := "bayport.plan_board"
const BOARD_AT := {"home": "garage", "offset": [-2.55, 0.0, -0.6], "turn": -90}
## What someone good at something makes of the time it takes: skill 1 to 5.
const SKILL := [1.4, 1.4, 1.15, 0.95, 0.75, 0.6]

var world: Node
var card: Control
## The mission under way, or null.
var run: Node
## Somebody else with something to do on the card and the map (core/flight_school.gd): the
## same `task`, `time_left`, `share()` and `goal()` as a run has.
var guest: Node
## Whether it is one already done, played again.
var again := false
## mission id -> "" (let go), "bronze", "silver", "gold"
var done := {}
## mission id -> the day it was last done, for those that come round again.
var last_done := {}
var facts := {}
## Lines are not waited for, and scenes are over at once (for the checks in tests/parts/).
var quick := false
## How often the one under way has failed.
var failures := 0
## [{from (a person's id), to (who you were), text ({en, id}), day, hour, read, mission}], the
## newest last.
var messages: Array[Dictionary] = []

var _all: Array = []  # those of the region `_all_in`, in their order
var _all_in := ""
var _offered: Array = []  # those open to you, as things were at `_offered_as`
var _offered_as := 0
var _told := {}  # mission id -> true: they have rung about it
var _tell_in := {}
var _givers := {}  # person id -> CastMember
var _board: Node3D
var _look := 0.0
var _picture := {}  # the last picture taken: {from: Transform3D, fov, aspect}


func setup(p_world: Node) -> void:
	world = p_world
	card = Card.new()
	card.setup(self)
	world.hud._root.add_child(card)


# --- What is there to be done -----------------------------------------------------------

## (Asked several times a second, for the maps and for who stands where. What there is changes
## with the region alone.)
func all() -> Array:
	if _all_in != GameState.region_id or _all.size() == 0:
		_all_in = GameState.region_id
		_all = Content.missions.values().filter(func(def: Dictionary) -> bool: return String(def["id"]).begins_with(_all_in + "."))
		_all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("order", 99)) < int(b.get("order", 99)))
		_all.make_read_only()
	return _all


## How it stands with them (core/completion.gd): the story, everybody else's, and the medals.
func tally() -> Array[Dictionary]:
	var count := {"story": [0, 0], "side": [0, 0]}
	var golds := 0
	var with_medals := 0
	for def: Dictionary in all():
		if not done.has(def["id"]) and _never(def):
			continue  # (the other way was taken)
		var which: Array = count["story" if def["arc"] in STORY else "side"]
		which[0] += int(done.has(def["id"]))
		which[1] += 1
		with_medals += int(def.has("extras"))
		golds += int(def.has("extras") and done.get(def["id"], "") == MEDALS[-1])
	return [
		{"name": "tally_story", "sign": &"goal", "done": count["story"][0], "of": count["story"][1], "weight": 28.0},
		{"name": "tally_side", "sign": &"person", "done": count["side"][0], "of": count["side"][1], "weight": 12.0},
		{"name": "tally_medals", "sign": &"medal", "done": golds, "of": with_medals, "weight": 6.0},
	]


## Is it open to you: what comes before it done, what it asks for so, and it not done yet
## (or long enough ago, for work that comes round again)?
func open(def: Dictionary) -> bool:
	if lead_of(def) != GameState.who:
		return false
	if done.has(def["id"]) and (not def.has("repeat_days") or world.day_night.day - int(last_done.get(def["id"], 0)) < int(def["repeat_days"])):
		return false
	return _comes_up(def)


func _comes_up(def: Dictionary) -> bool:
	var was_done := func(id: String) -> bool: return done.has(id)
	return def.get("after", []).all(was_done) and (not def.has("after_any") or def["after_any"].any(was_done)) and holds(def.get("if", []))


## Has something been chosen that keeps this one from ever coming up? (What it asks for is
## settled, and settled otherwise.)
func _never(def: Dictionary) -> bool:
	var asks: Variant = def.get("if", [])
	for one: String in asks if asks is Array else [asks]:
		if "=" in one and facts.has(one.trim_prefix("!").get_slice("=", 0)) and not holds(one):
			return true
	return false


## Whose work it is, of those you can be (core/leads.gd): the first one's where it does not say.
func lead_of(def: Dictionary) -> String:
	return def.get("lead", world.systems["leads"].first())


## Those open to you. (Asked as often as `all`, and worked out again only when what `open` goes by is not as it was.)
func offered() -> Array:
	var now := hash([GameState.region_id, GameState.who, world.day_night.day, done, last_done, facts])
	if now != _offered_as:
		_offered_as = now
		_offered = all().filter(open)
		_offered.make_read_only()
	return _offered


## What an "if" says: "name", "!name", "name=value", or all of a list of them.
func holds(what: Variant, fact := Callable()) -> bool:
	if what is Array:
		return what.all(func(one: String) -> bool: return holds(one, fact))
	var name_ := String(what)
	var no := name_.begins_with("!")
	name_ = name_.trim_prefix("!")
	var wanted := name_.get_slice("=", 1) if "=" in name_ else ""
	name_ = name_.get_slice("=", 0)
	var is_now: Variant = fact.call(name_) if fact.is_valid() else facts.get(name_, false)
	if wanted != "":
		return (str(is_now) == wanted) != no
	return (is_now is String and is_now != "" or not is_now is String and bool(is_now)) != no


func come_true(name_: String, value: Variant = true) -> void:
	if facts.get(name_) == value:
		return
	facts[name_] = value
	fact_changed.emit(name_)
	changed.emit()


## How much time something takes someone (a person's id, "" for nobody in particular).
func by_skill(who: String) -> float:
	var skills: Dictionary = Content.people.get(who, {}).get("skills", {})
	return SKILL[clampi(int(skills.values().max() if not skills.is_empty() else 2), 0, 5)]


## What somebody says as things are now: words as they are, or a list of them to say by what is
## so ("if"), the first that fits.
func now_said(what: Variant) -> Dictionary:
	if what is Array:
		for one: Dictionary in what:
			if holds(one.get("if", [])):
				return {"en": one["en"], "id": one.get("id", one["en"])}
		return {"en": ""}
	return what


## Is it one of someone's hours? (No hours: always.)
func in_hours(hours: Array) -> bool:
	return hours.is_empty() or world.shop_open(hours, world.day_night.time_of_day)


func hours_of(def: Dictionary) -> Array:
	return def.get("hours", Content.people.get(def.get("giver", ""), {}).get("hours", []))


# --- Those who give it ------------------------------------------------------------------

## Who stands somewhere with work for you now: [{"who", "at": Transform3D, "def"}].
func waiting() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if run:
		return out
	for def: Dictionary in offered():
		var who: String = def.get("giver", "")
		if def.get("starts", "giver") != "giver" or out.any(func(one: Dictionary) -> bool: return one["who"] == who):
			continue
		if in_hours(hours_of(def)):
			var at := Places.find(world, def.get("at", Content.people[who]["at"]))
			if Places.known(at):
				out.append({"who": who, "at": at, "def": def})
	return out


## Signs for the maps: where the mission goes next, or a letter where someone waits.
func signs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var to_do := run if run else guest
	if to_do and to_do.goal() != Vector3.INF:
		out.append({"sign": &"goal", "at": to_do.goal(), "pin": &"goal_far"})
	if run == null and is_instance_valid(_board) and on_the_board() != "":
		out.append({"sign": &"giver_BOARD", "at": _board.global_position, "pin": &"giver_BOARD"})
	for one in waiting():
		var letter := StringName("giver_" + String(Content.people[one["who"]].get("letter", "?")))
		out.append({"sign": letter, "at": one["at"].origin, "pin": letter})
	return out


## What the board at home has for you now (a mission's id, or "").
func on_the_board() -> String:
	for def: Dictionary in offered():
		if def.get("starts", "giver") == "board":
			return def["id"]
	return ""


## The board goes up with the first plan there is to make, and stays.
func _hang_board() -> void:
	if is_instance_valid(_board) or world.home == null or not all().any(func(def: Dictionary) -> bool: return def.get("starts", "") == "board" and (done.has(def["id"]) or open(def))):
		return
	_board = MissionThing.new()
	_board.setup(Content.items[BOARD]["model"], Places.find(world, BOARD_AT))
	_board.when = func() -> bool: return run == null and on_the_board() != ""
	_board.used.connect(func() -> void: start(on_the_board()))
	world.add_child(_board)


func _take_board_down() -> void:
	if is_instance_valid(_board):
		_board.queue_free()
	_board = null


func _place_givers() -> void:
	var you: Vector3 = world.player.global_position
	var here := {}
	for one in waiting():
		if Places.flat(one["at"].origin, you) < SEEN_FROM:
			here[one["who"]] = one
	for who: String in _givers.keys():
		var gone: bool = not is_instance_valid(_givers[who]) or _givers[who].down()
		if not here.has(who) or gone:
			# (Knocked down by you, they are not there for a while either: `waiting` still
			# has them, and in a minute they are back on their feet somewhere out of sight.)
			if not gone or not is_instance_valid(_givers[who]) or Places.flat(_givers[who].global_position, you) > 60.0:
				if is_instance_valid(_givers[who]):
					_givers[who].queue_free()
				_givers.erase(who)
	for who: String in here:
		if _givers.has(who) or world.systems["company"].who == who:
			continue  # (there, or out with you)
		var them: Node3D = CastMember.new()
		if world.systems["leads"].is_one(who):
			them.free()
			world.systems["leads"].put_away_body(who)
			them = world.systems["leads"].body_for(who)
		else:
			them.cast_as(who, Content.people[who])
		them.idle_pose = Content.people[who].get("pose", "stand")
		world.npc_root.add_child(them)
		them.place(here[who]["at"])
		them.ready_to_talk = true
		them.spoken_to.connect(func() -> void: _ask_for_it(who))
		_givers[who] = them


func _ask_for_it(who: String) -> void:
	for one in waiting():
		if one["who"] == who:
			start(one["def"]["id"])
			return


func _send_givers_off() -> void:
	for who: String in _givers:
		if is_instance_valid(_givers[who]):
			_givers[who].queue_free()
	_givers.clear()


# --- One at a time ----------------------------------------------------------------------

func start(id: String, replay := false) -> bool:
	if run or not Content.missions.has(id):
		return false
	world.systems["leads"].be(lead_of(Content.missions[id]))  # (played again from the phone, or by a check)
	_send_givers_off()
	again = replay
	failures = 0
	_new_run(Content.missions[id])
	run.begin()
	changed.emit()
	return true


func _new_run(def: Dictionary) -> void:
	run = Run.new()
	run.setup(self, def)
	add_child(run)
	run.ended.connect(_over)


func _over(why: String) -> void:
	# (Not from inside its own step.)
	if why == "":
		_done.call_deferred()
	else:
		_failed.call_deferred(why)


func _done() -> void:
	if run == null:
		return
	var def: Dictionary = run.def
	var medal := medal_for(def, run.tally)
	var pay := roundi(float(def.get("pay", 0)) * (AGAIN if again else 1.0))
	var cut := 0
	if run.haul > 0:
		cut = split(run)
		pay += roundi((run.haul - cut) * (AGAIN if again else 1.0))
	if not again:
		for name_: String in run.facts:
			come_true(name_, run.facts[name_])
		for name_: String in def.get("sets", {}):
			come_true(name_, def["sets"][name_])
	if not done.has(def["id"]) or MEDALS.find(medal) > MEDALS.find(done[def["id"]]):
		done[def["id"]] = medal
	last_done[def["id"]] = world.day_night.day
	_told.erase(def["id"])
	if pay > 0:
		GameState.earn(pay)
	var line := GameState.format_money(pay) if pay > 0 else ""
	if cut > 0:
		line = Content.t("haul_split", [GameState.format_money(run.haul), GameState.format_money(cut), line])
	for extra: Dictionary in def.get("extras", []):
		line += ("\n" if line != "" else "") + ("+  " if met(extra, run.tally) else "–  ") + extra_words(extra)
	_end_run()
	card.done(Content.words(def["title"]), line, medal)


## What went to the others of what was taken: each of the crew has their cut of all of it.
func split(of: Node) -> int:
	var share := 0.0
	for role: String in of.def.get("crew", []):
		share += float(Content.people.get(String(of.fact(role)), {}).get("cut", 0.0))
	return roundi(of.haul * share)


func _failed(why: String) -> void:
	if run == null:
		return
	failures += 1
	var options := [{"text": _both("mission_retry")}, {"text": _both("mission_leave")}]
	if failures >= SKIP_AFTER and not again:
		options.append({"text": _both("mission_skip"), "detail": _both("mission_skip_more")})
	card.ask(Content.t("fail_" + why, [run.with_whom]), options, func(k: int) -> void:
		([run.go_back, leave, skip][k] as Callable).call())


## A word of the game's own as a definition says one.
func _both(key: String) -> Dictionary:
	return {"en": Content.t(key)}


## Give it up: it is there to be begun again.
func leave() -> void:
	if run == null:
		return
	world.wanted.clear()
	_end_run()


## Let it go: the story goes on as if it had been done.
func skip() -> void:
	if run == null:
		return
	var def: Dictionary = run.def
	done[def["id"]] = done.get(def["id"], "")
	for told: Dictionary in [run.facts, def.get("skipped", {}), def.get("sets", {})]:
		for name_: String in told:
			come_true(name_, told[name_])
	leave()


func _end_run() -> void:
	run.let_the_other_be()
	run.put_away()
	run.queue_free()
	run = null
	world.route.follow(0.0)
	changed.emit()


# --- How well ---------------------------------------------------------------------------

## Was an extra goal met? {"kind": "under", "seconds": N}, "unhurt", "whole_car", "unseen".
static func met(extra: Dictionary, tally: Dictionary) -> bool:
	match String(extra["kind"]):
		"under": return float(tally["seconds"]) <= float(extra["seconds"])
		"unhurt": return float(tally["hurt"]) < 1.0
		"whole_car": return float(tally["bumps"]) < 5.0
		"unseen": return not tally["wanted"]
	return false


func extra_words(extra: Dictionary) -> String:
	var seconds := int(extra.get("seconds", 0))
	return Content.t("extra_" + String(extra["kind"]), ["%d:%02d" % [seconds / 60, seconds % 60]])


static func medal_for(def: Dictionary, tally: Dictionary) -> String:
	var extras: Array = def.get("extras", [])
	var good := extras.filter(func(extra: Dictionary) -> bool: return met(extra, tally)).size()
	if not extras.is_empty() and good == extras.size():
		return "gold"
	return "silver" if good * 2 >= extras.size() and good > 0 else "bronze"


# --- Calls and messages -----------------------------------------------------------------

func tell(from: String, text: Dictionary, about := "") -> void:
	messages.append({"from": from, "to": GameState.who, "text": text, "day": world.day_night.day, "hour": snappedf(world.day_night.time_of_day, 0.01), "read": false, "mission": about})
	if messages.size() > MESSAGES_KEPT:
		messages.pop_front()
	var who := called(from)
	Audio.play_ui("sounds/message.wav", -8.0)
	GameState.notify(Content.t("message_from", [who]))
	message.emit(from, Content.words(text))
	changed.emit()


## Who a message is from: somebody of content/**/people, or anybody else by what they are (the
## key of a line).
static func called(from: String) -> String:
	return Content.display_name(Content.people[from]) if Content.people.has(from) else Content.t(from)


## What was written to whoever you are now.
func yours() -> Array:
	var first: String = world.systems["leads"].first()
	return messages.filter(func(one: Dictionary) -> bool: return one.get("to", first) == GameState.who)


func unread() -> int:
	return yours().filter(func(one: Dictionary) -> bool: return not one["read"]).size()


func _ring_round(delta: float) -> void:
	for def: Dictionary in offered():
		var id: String = def["id"]
		if not def.has("call") or _told.has(id):
			continue
		_tell_in[id] = float(_tell_in.get(id, CALLS_AFTER)) - delta
		if _tell_in[id] <= 0.0 and run == null:
			_told[id] = true
			_tell_in.erase(id)
			tell(def["giver"], now_said(def["call"]), id)
			return
	_other_side(delta)


## Something for two has come up with the other one you can be, where you would not hear of it.
func _other_side(delta: float) -> void:
	var other: String = world.systems["leads"].other()
	for def: Dictionary in all():
		if not def.get("both", false) or lead_of(def) != other or done.has(def["id"]):
			continue
		var id := "for two " + String(def["id"])
		if _told.has(id) or not _comes_up(def):
			continue
		_tell_in[id] = float(_tell_in.get(id, CALLS_AFTER)) - delta
		if _tell_in[id] <= 0.0 and run == null:
			_told[id] = true
			_tell_in.erase(id)
			tell(other, Content.said("mission_for_two"), def["id"])
		return


# --- Pictures ---------------------------------------------------------------------------

## The phone's camera has taken one (core/phone_camera.gd).
func picture_taken(from: Transform3D, fov: float, aspect: float) -> void:
	_picture = {"from": from, "fov": fov, "aspect": aspect}


## Is that in the last picture: in the frame, near enough, and nothing in between? A picture
## is looked at once.
func take_picture_of(at: Vector3, near: float) -> bool:
	if _picture.is_empty():
		return false
	var taken := _picture
	_picture = {}
	if in_picture(world, taken, at, near):
		return true
	GameState.notify(Content.t("photo_wrong"))
	return false


static func in_picture(p_world: Node, taken: Dictionary, at: Vector3, near: float) -> bool:
	if at == Vector3.INF:
		return false
	var from: Transform3D = taken["from"]
	var seen := from.affine_inverse() * at
	var up := tan(deg_to_rad(float(taken["fov"]) * 0.5)) * -seen.z
	if seen.z >= -0.3 or -seen.z > near or absf(seen.y) > up * 0.95 or absf(seen.x) > up * float(taken["aspect"]) * 0.95:
		return false
	var ray := PhysicsRayQueryParameters3D.create(from.origin, at, 1)
	var hit: Dictionary = p_world.get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.is_empty() or hit["position"].distance_to(at) < 1.6


# --- Every so often ---------------------------------------------------------------------

func _process(delta: float) -> void:
	if world.systems["menu"].is_open():
		return  # (the title: nobody rings you there)
	_look -= delta
	if _look > 0.0:
		return
	_look = LOOK_EVERY
	_hang_board()
	_place_givers()
	_ring_round(LOOK_EVERY)


# --- Kept -------------------------------------------------------------------------------

func save() -> Dictionary:
	var kept := {}
	if not done.is_empty():
		kept["done"] = done.duplicate()
	if not facts.is_empty():
		kept["facts"] = facts.duplicate()
	if not messages.is_empty():
		kept["messages"] = messages.duplicate(true)
	if not _told.is_empty():
		kept["told"] = _told.keys()
	if not last_done.is_empty():
		kept["last_done"] = last_done.duplicate()
	if run and not again:
		kept["run"] = {"id": run.def["id"], "kept": run.kept, "failures": failures}
	return kept


func restore(data: Dictionary) -> void:
	if card.asking():
		card.put_away(run)
	if run:
		run.put_away()
		run.queue_free()
		run = null
	_send_givers_off()
	_take_board_down()
	again = false
	done = (data.get("done", {}) as Dictionary).duplicate()
	facts = (data.get("facts", {}) as Dictionary).duplicate()
	messages.assign(data.get("messages", []))
	_told.clear()
	for id: String in data.get("told", []):
		_told[id] = true
	last_done = (data.get("last_done", {}) as Dictionary).duplicate()
	_tell_in.clear()
	var was: Dictionary = data.get("run", {})
	failures = int(was.get("failures", 0))
	if not was.is_empty() and Content.missions.has(was["id"]):
		_new_run(Content.missions[was["id"]])
		was["kept"]["as"] = GameState.who  # (whoever the save has you be goes on with it)
		run.go_back(was["kept"])
	for name_: String in facts:
		fact_changed.emit(name_)
	changed.emit()
