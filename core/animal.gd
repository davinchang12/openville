extends Node3D
## One animal: what it does, whom it minds and how it gets about. What kind it is, is data
## (content/**/animals): this knows no animal by name.
##
##   about    its own affairs: feeding, standing, lying down, a few steps, a swim, a turn
##            in the air, in the company of its herd
##   alert    something is there: head up, looking at it
##   flee     away from it over open ground, and the whole herd with it
##   fly      in the air, to where it wants to be
##   stalk    low and slow after someone
##   warn     this far and no further: it stands and says so
##   attack   it goes for them
##   thrown   off its feet
##   down     it does not get up (`asleep`: it will, elsewhere)
##
## It sees what is in front of it better than what is not, hears steps (core/stealth.gd) and
## smells whoever the wind comes from. Like people it is no body in the physics: it walks on
## the ground as it is drawn and looks a few times a second whether a wall is in its way.
## core/wildlife.gd puts it there, tells it when to move, and answers what the land is like.

const Body := preload("res://core/animal_body.gd")
const Injury := preload("res://core/injury.gd")
const HitVolumes := preload("res://core/hit_volumes.gd")
const VehicleStrike := preload("res://core/vehicle_strike.gd")
const Trunks := preload("res://core/trunks.gd")

## Seconds between two thoughts, and what it does without thinking: how fast it turns
## (radians a second: walking, running, flying).
const THINKS := 0.25
const TURNS := [2.6, 4.5, 1.9]
const GRAVITY := 16.0
## How far on something is looked for that is in the way (m).
const FEELS := 2.6
## The ground is looked up this far on, or as far as it gets in so many seconds, and again
## when it is there or has turned by so much (m, s, radians). In between it goes straight.
const GROUND_ON := 0.5
const GROUND_FOR := 0.12
const GROUND_TURNED := 0.4
## Further from you than this it minds only you, and noise (m).
const MINDS_ALL := 90.0
## Alarmed, how much further off than its usual distance it gets before it is calm, and how
## long it looks at something that comes no nearer (s).
const FAR_ENOUGH := 2.6
const STARES := 6.0
## Someone who faces a hunter, stands their ground or backs off is not worth it, after so long (s).
const LOSES_HEART := 5.0
## How long it goes for someone at most (s), and how far from where it began (m).
const CHASES := 14.0
const CHASE_FAR := 60.0
## Seconds something killed lies there with nobody to see it.
const LIES := 90.0
## A dart lasts so long (s).
const SLEEPS := 40.0
## People look round for a dog that barks this far off (m).
const BARK_HEARD := 24.0
## Shot higher over the ground than this and too far off for its body to fall: then it drops as it is (m).
const DROPS_FROM := 0.5
## Knocked over and alive, it is on its way up again so long after it came down (s), and needs so long
## to have its legs under it.
const STAYS_DOWN := 0.9
const GETS_UP := 0.55
## Dead, it is known to be after so long on the ground (s).
const GIVEN_UP := 0.3
## This heavy (half as wide as it is, m) and up, a car feels it.
const HEAVY := 0.08

## The country they live in (core/wildlife.gd).
static var land: Node

var def: Dictionary
var kind := ""
var world: Node
var wildlife: Node
## {"kind", "life", "home", "members", "moves_in"}: who it is with, and where they are.
var herd: Dictionary = {}
var body: Body
var size := 1.0
var male := true
var young := false
var health := 10.0
var state := &"about"
var velocity := Vector3.ZERO
## The harm it was last done, and by whom: core/hunting.gd judges by it.
var shots := 0
var last_part := &""
## It attacked you, and you had not touched it.
var went_for_you := false
## What it is worth to you, once it is down (core/hunting.gd).
var prize: RefCounted
var on_ground := true
## Down, but only asleep: animal control has a dart for it.
var asleep := false
## Somebody needs it here: it is not taken in (a picture, a test).
var kept := false
var speed := 0.0
## Seconds since it was last moved: far off, not every frame.
var waited := 0.0

var _dice := RandomNumberGenerator.new()
var _think := 0.0
var _busy := 0.0  # seconds more of what it is at
var _doing := &"stand"
var _goal := Vector3.INF
var _pace := 0.0
var _heading := 0.0
var _threat: Node3D
var _from := Vector3.INF
var _in_state := 0.0
var _calm := 0.0
var _call_in := 6.0
var _barks_in := 0.0
var _on_road := false
var _bite_in := 0.0
var _bites := 0
var _nerve := 0.0
var _began := Vector3.ZERO
var _y := 0.0
var _slope := 0.0
## The ground under it, how it rises from there, which way and how far that holds; and
## nothing of it moves until it wants something.
var _under := 0.0
var _rise := 0.0
var _rises_to := 0.0
var _holds := 0.0
var _rests := false
var _steps := 0
## How near what it minds is, for it (below 1: too near).
var _near := INF
var _judged := Vector3.INF
var _air := Vector3.ZERO
var _circle := 0.0
var _lands := false
var _spin := 0.0
var _down_for := 0.0
var _rising := 0.0


## One of a kind, not yet anywhere.
func be(p_def: Dictionary, coat: int, p_male: bool, p_young := false) -> void:
	def = p_def
	kind = def["id"]
	wildlife = land
	world = land.world
	male = p_male
	young = p_young
	_dice.seed = hash(kind) + coat * 7919 + get_instance_id()
	var grown: Array = def["size"]
	size = lerpf(grown[0], grown[1], _dice.randf()) * (float(def.get("young", 1.0)) if young else 1.0)
	health = float(def["health"]) * size
	body = Body.new()
	body.setup(def, male, coat, float(def["seen"]))
	body.scale = Vector3.ONE * size
	add_child(body)
	add_to_group(&"animal")
	add_to_group(&"fair_game")
	set_meta(&"stands_on", Rect2(0.0, 0.0, body.shape.girth * size, body.shape.length * size * 0.36))
	_think = _dice.randf() * THINKS
	_call_in = _dice.randf_range(3.0, 20.0)
	_heading = _dice.randf() * TAU
	rotation.y = _heading


## Put down somewhere, as if it had been there all along.
func put(at: Vector3) -> void:
	position = at
	_y = at.y
	_began = at
	_land()


## The ground is what it is here: from here on it is looked up anew.
func _land() -> void:
	_under = wildlife.stands_at(self, position.x, position.z)
	_holds = 0.0
	_rests = false


func flies() -> bool:
	return not body.shape.wings.is_empty()


func dangerous() -> bool:
	return def.has("attack") and not young


func alive() -> bool:
	return state != &"down"


## Is it out in the open and awake: something for others to mind?
func threatens() -> bool:
	return state == &"warn" or state == &"attack" or state == &"stalk"


func what_it_does() -> StringName:
	return _doing if state == &"about" else state


# --- A step of time --------------------------------------------------------------------------

## `close`: near enough for the small things about it to be seen.
func step(delta: float, close: bool) -> void:
	_in_state += delta
	if _rising > 0.0:
		_rise_on(delta)
		return
	if state == &"down":
		_down_for += delta
		if body.limp:
			_fall_on(delta)
			return
		if asleep and not kept and _down_for > SLEEPS:
			asleep = false  # (left where it lay, it comes round and is off)
			_get_up()
			return
		body.act(&"down", 0.0, delta, false)
		return
	if state == &"thrown":
		_tumble(delta)
		return
	_think -= delta
	if _think <= 0.0 and wildlife.may_think:
		_think += THINKS
		if _think < 0.0:
			_think = THINKS
		_thought()
	_busy -= delta
	_bite_in -= delta
	if state == &"fly":
		_fly(delta)
	else:
		_go(delta)
	_show(delta, close)


func _set_state(what: StringName) -> void:
	if state != what:
		state = what
		_in_state = 0.0


func _show(delta: float, close: bool) -> void:
	var moves: Dictionary = def["moves"]
	var what := _doing
	var rate := speed / size
	if state == &"fly":
		what = &"glide" if _glides() else &"fly"
	elif not body.shape.spine.is_empty():
		what = &"slither" if speed > 0.05 else &"stand"
	elif speed > 0.06:
		if state == &"stalk":
			what = &"stalk"
		elif moves.has("hop") and rate < moves["hop"] * 2.0:
			what = &"hop"
		elif not moves.has("trot") or rate < (moves["walk"] + moves["trot"]) * 0.5:
			what = &"walk" if moves.has("walk") else &"gallop"
		elif rate < (moves["trot"] + moves["gallop"]) * 0.45:
			what = &"trot"
		else:
			what = &"gallop"
	elif state != &"about" or not what in [&"graze", &"lie", &"sit"]:
		what = &"stand"
	if close:
		_look_about()
	body.act(what, rate, delta, close)


## At what it minds; and otherwise about it, now here and now there.
func _look_about() -> void:
	var at: Variant = _threat.global_position + Vector3.UP * 1.4 if is_instance_valid(_threat) and state != &"flee" else null
	if at == null and state == &"alert" and _from != Vector3.INF:
		at = _from
	if at != null:
		var to := to_local(at)
		body.looks = Vector2(clampf(atan2(-to.x, -to.z), -1.3, 1.3), clampf(atan2(to.y - body.shape.at[-1].y, Vector2(to.x, to.z).length()), -0.5, 0.5))
	elif _doing == &"graze" or _doing == &"lie" and _asleep_now():
		body.looks = Vector2.ZERO
	else:
		var t := _in_state * 0.35 + float(get_instance_id() % 97)
		body.looks = Vector2(sin(t) * maxf(0.0, sin(t * 0.37)) * 0.9, 0.0)


# --- What it makes of things -----------------------------------------------------------------

func _thought() -> void:
	_sound()
	if _judged == Vector3.INF or _flat(position, _judged) > 0.8:
		_judged = position
		_on_road = wildlife.on_road(global_position)
	if (state == &"about" or state == &"alert") and _watches():
		return
	match state:
		&"about":
			if _minds():
				return
			if dangerous() and _guards():
				return
			if def.has("hunts") and _hunts():
				return
			if _busy <= 0.0:
				_choose()
		&"alert":
			if _minds():
				return
			_calm += THINKS
			if _calm > 2.5 or _in_state > STARES:
				_settle_down()
		&"flee":
			_keep_going()
		&"fly":
			if _lands or not _threat_near(1.0):
				return
			_take_off(_from)
		&"stalk":
			_stalks()
		&"warn":
			_warns()
		&"attack":
			_attacks()


func _settle_down() -> void:
	_set_state(&"about")
	_threat = null
	_busy = 0.0
	_goal = Vector3.INF
	speed = minf(speed, float(def["moves"].get("walk", 0.5)))


## Is there someone or something it should mind, nearer than `within` as it counts (`_near`)?
func _threat_near(within: float) -> bool:
	var most := within
	var found: Node3D = null
	var at := global_position
	var senses: Dictionary = def["senses"]
	var keeps := float(def["keeps_off"])
	var player: Node3D = world.player
	var you: Vector3 = wildlife.your_place
	var off := _flat(at, you)
	if off < 140.0:
		var reach := keeps
		if player.vehicle:
			reach = keeps * (2.2 if player.vehicle.velocity.length() > 3.0 else 0.8)
		else:
			var going: float = Vector2(player.velocity.x, player.velocity.z).length()
			reach *= 1.5 if going > player.WALK_SPEED + 1.0 else 0.65 if going < 0.4 else 1.0
			if player.crouching:
				reach *= 0.5
			if _ahead(you) < -0.35:
				reach *= 0.7
			reach *= lerpf(1.0, 0.75, Materials.night)
			# Steps it hears, and a smell on the wind, however well someone hides.
			reach = maxf(reach, wildlife.noise * float(senses["hearing"]) * 0.8)
			var nose := float(senses["nose"])
			if nose > keeps and off < nose:
				reach = maxf(reach, wildlife.smell_reaches(you, at, nose))
			if body.doing == &"lie" and _asleep_now():
				reach *= 0.5
		if reach > 0.0 and off < reach * most and absf(you.y - at.y) < maxf(6.0, reach):
			most = off / reach
			found = player
	for one: Dictionary in wildlife.noises:
		var gap: float = _flat(one["at"], at) / (one["far"] * minf(1.0, float(senses["hearing"])))
		if gap < most:
			_near = gap
			_from = one["at"]
			_threat = null
			return true
	# Other people: those that live among them keep out from under their feet.
	if keeps > 0.0 and keeps < 24.0 and most > 0.0 and off < MINDS_ALL:
		for someone: Node3D in Nearby.around(&"npc", at, keeps * 0.6):
			var gap := _flat(someone.global_position, at) / (keeps * 0.6)
			if someone.visible and gap < most and absf(someone.global_position.y - at.y) < 3.0:
				most = gap
				found = someone
	for car: Node3D in Nearby.around(&"on_wheels", at, 11.0) if off < MINDS_ALL else []:
		var going: Vector3 = car.moving() if car.has_method("moving") else Vector3.ZERO
		var to := at - car.global_position
		if going.length() > 2.5 and to.dot(going) > 0.0 and (to - going.normalized() * to.dot(going.normalized())).length() < 3.2 and to.length() / 11.0 < most:
			most = to.length() / 11.0
			found = car
	for hunter: Variant in wildlife.hunters:
		if hunter != self and is_instance_valid(hunter) and hunter.alive() and kind in hunter.def["hunts"]:
			var gap := _flat(hunter.global_position, at) / (26.0 if hunter.state != &"stalk" else 9.0)
			if gap < most:
				most = gap
				found = hunter
	if found == null:
		return false
	_near = most
	_threat = found
	_from = found.global_position
	return true


## True: it has something else on its mind now than its own affairs.
func _minds() -> bool:
	if float(def["keeps_off"]) <= 0.0 and wildlife.noises.is_empty():
		return false
	if not _threat_near(1.75):
		return false
	_calm = 0.0
	var gap := _flat(global_position, _from)
	if _near < 1.0:
		if dangerous() and _guarding():
			return false
		startle(_from)
		return true
	if state != &"alert" and gap > 0.0:
		_set_state(&"alert")
		_goal = Vector3.INF
		_pace = 0.0
	return true


func _guarding() -> bool:
	if not is_instance_valid(_threat) or not (_threat.is_in_group("player") or _threat.is_in_group("npc")):
		return false
	return _flat(_from, global_position) < float(def["attack"]["warns"]) or herd.get("members", []).any(func(one: Variant) -> bool: return is_instance_valid(one) and one.young)


func _ahead(at: Vector3) -> float:
	var to := (at - global_position) * Vector3(1, 0, 1)
	return Vector3.FORWARD.rotated(Vector3.UP, _heading).dot(to.normalized())


func _asleep_now() -> bool:
	return def.has("sleeps") and wildlife.within_hours(def["sleeps"])


## Off, away from `from`, and those with it a moment after.
func startle(from: Vector3, tell := true) -> void:
	if state == &"flee" or state == &"thrown" or state == &"down" or (state == &"fly" and not _lands):
		return
	_from = from
	_call(&"alarm", 1.0)
	if tell:
		for one: Variant in herd.get("members", []):
			if is_instance_valid(one) and one != self and one.state in [&"about", &"alert"] and _flat(one.global_position, global_position) < 40.0:
				wildlife.soon(one, from, _dice.randf_range(0.05, 0.45))
	if flies():
		_take_off(from)
		return
	_set_state(&"flee")
	_calm = 0.0
	_choose_flight()


## Whichever way leads off is best: away, over open and level ground, not into the water (or
## into it, for those that live there) nor against a wall.
func _choose_flight() -> void:
	var away := (global_position - _from) * Vector3(1, 0, 1)
	away = away.normalized() if away.length() > 0.1 else Vector3.FORWARD.rotated(Vector3.UP, _dice.randf() * TAU)
	var best := -INF
	var swims := def.has("floats")
	for turn: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5]:
		var way := away.rotated(Vector3.UP, turn)
		var spot := global_position + way * 16.0
		var good: float = cos(turn) * 1.4 + wildlife.openness(spot, global_position.y, swims) + _dice.randf() * 0.15
		if good > best and (turn == 1.5 or _way_free(way, 5.0)):
			best = good
			_goal = global_position + way * 24.0
	_pace = float(def["moves"].get("gallop", def["moves"].get("hop", def["moves"].get("walk", def["moves"].get("slither", 1.0))))) * size
	_busy = 1.3


func _keep_going() -> void:
	var off := _flat(global_position, _from)
	if is_instance_valid(_threat):
		_from = _threat.global_position
	if off > float(def["keeps_off"]) * FAR_ENOUGH + 6.0 or _in_state > 20.0:
		_calm += THINKS
		_pace = maxf(_pace * 0.8, float(def["moves"].get("trot", def["moves"].get("walk", 0.6))) * size)
		if _calm > 2.0:
			herd["home"] = global_position
			_settle_down()
	elif _busy <= 0.0 or _goal == Vector3.INF:
		_choose_flight()


## Someone it does not trust, for the kinds that watch over their street ("watches", m): with
## a weapon up, on tiptoe, on the run from the police, or running right at it.
func _suspect() -> Node3D:
	var player: Node3D = world.player
	if not def.has("watches") or player.vehicle or _flat(player.global_position, global_position) > float(def["watches"]):
		return null
	var gunplay: Node = world.systems.get("gunplay")
	if player.crouching or world.wanted.stars > 0 or (gunplay and gunplay.raised):
		return player
	var going := _velocity_of(player) * Vector3(1, 0, 1)
	return player if going.length() > player.WALK_SPEED + 1.0 and going.dot(global_position - player.global_position) > 0.0 else null


## True: there is one, and everybody within earshot is told where.
func _watches() -> bool:
	var who := _suspect()
	if who == null:
		return false
	_threat = who
	_from = who.global_position
	_calm = 0.0
	_goal = Vector3.INF
	_pace = 0.0
	_set_state(&"alert")
	_barks_in -= THINKS
	if _barks_in <= 0.0:
		_barks_in = _dice.randf_range(0.6, 2.4)
		_call(&"alarm", 1.4)
		var stealth: Node = world.systems.get("stealth")
		if stealth:
			stealth.tell(_from, BARK_HEARD)
	return true


# --- Its own affairs -------------------------------------------------------------------------

func _choose() -> void:
	_threat = null
	_goal = Vector3.INF
	_pace = 0.0
	var home: Vector3 = herd.get("home", global_position)
	var reach := 5.0 + 1.6 * float(herd.get("members", []).size())
	if _flat(global_position, home) > reach * 1.8:
		_wander(home + _aside(reach * 0.7))
		return
	if _asleep_now():
		_doing = &"lie" if body.motion.leg > 0.0 and def["body"].get("rest", {}).has("lie") else &"stand"
		_busy = _dice.randf_range(12.0, 30.0)
		return
	var does: Dictionary = def["does"]
	var pick := _dice.randf() * _whole(does)
	for what: String in does:
		pick -= float(does[what])
		if pick <= 0.0:
			_begin(StringName(what), home, reach)
			return


static func _whole(does: Dictionary) -> float:
	var sum := 0.0
	for what: String in does:
		sum += float(does[what])
	return sum


func _begin(what: StringName, home: Vector3, reach: float) -> void:
	_doing = what
	_busy = _dice.randf_range(3.5, 9.0) * (3.0 if what == &"lie" or what == &"sit" else 1.0)
	match what:
		&"wander", &"swim":
			_wander(home + _aside(reach))
		&"drink":
			var water: Vector3 = wildlife.water_near(global_position)
			if water != Vector3.INF:
				_wander(water)
				_doing = &"graze"
		&"soar":
			_doing = &"stand"
			if flies():
				var high: Array = def["soars"]
				_circle = _dice.randf_range(high[0], high[1]) * (1.0 if _dice.randf() < 0.5 else -1.0)
				_air = home + Vector3.UP * lerpf(high[1], high[2], _dice.randf())
				_lands = false
				_busy = _dice.randf_range(18.0, 50.0)
				_threat = null
				_set_state(&"fly")
				velocity = Vector3.FORWARD.rotated(Vector3.UP, _heading) * _wing_speed() + Vector3.UP * 2.0
		&"graze":
			# (A step on between two mouthfuls.)
			if _dice.randf() < 0.5 and not def.has("wades"):
				_goal = global_position + Vector3.FORWARD.rotated(Vector3.UP, _heading + _dice.randf_range(-0.7, 0.7)) * _dice.randf_range(0.4, 1.6) * size
				_goal = _goal if wildlife.suits(self, _goal) else Vector3.INF
				_pace = _slow() * 0.7


func _wander(to: Vector3) -> void:
	_doing = &"stand"
	to = wildlife.place_for(self, to)
	if to == Vector3.INF:
		return
	_goal = to
	_pace = _slow()
	_busy = minf(25.0, _flat(to, global_position) / maxf(_pace, 0.1) + 1.0)


func _slow() -> float:
	var moves: Dictionary = def["moves"]
	return float(moves.get("walk", moves.get("hop", moves.get("slither", 0.5)))) * size


func _aside(reach: float) -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, _dice.randf() * TAU) * sqrt(_dice.randf()) * reach


func _sound() -> void:
	_call_in -= THINKS
	if _call_in <= 0.0:
		_call_in = _dice.randf_range(9.0, 34.0)
		if state == &"about" and not _asleep_now():
			_call(&"idle", 0.8)


func _call(what: StringName, loud: float) -> void:
	var path: String = def["calls"].get(what, "")
	if path != "" and wildlife.may_call(path, global_position):
		Audio.play_at(path, global_position + Vector3.UP * 0.3, linear_to_db(loud), _dice.randf_range(0.93, 1.08) / sqrt(size))


# --- Getting about ---------------------------------------------------------------------------

func _go(delta: float) -> void:
	if _rests and _goal == Vector3.INF and state == &"about":
		return
	var want := 0.0
	if _goal != Vector3.INF:
		var to := (_goal - global_position) * Vector3(1, 0, 1)
		var gap := to.length()
		if gap < maxf(0.25, speed * 0.2) or (gap < Trunks.LOOKS + wide() and Trunks.taken(_goal, wide())):
			_goal = Vector3.INF
			if state == &"about":
				_busy = minf(_busy, 0.5)
		else:
			var way := atan2(-to.x, -to.z)
			var off := angle_difference(_heading, way)
			_spin = clampf(off, -1.0, 1.0)
			_heading += clampf(off, -1.0, 1.0) * minf(1.0, TURNS[1 if speed > 2.5 else 0] * delta)
			# (Round first, then off: nothing walks sideways.)
			want = _pace * clampf(1.2 - absf(off) * 0.7, 0.15, 1.0)
			if state == &"about":
				want = minf(want, 0.3 + gap)
	elif (state == &"warn" or state == &"alert") and _from != Vector3.INF:
		var to := _from - global_position
		if state == &"warn" or absf(angle_difference(_heading, atan2(-to.x, -to.z))) > 1.2:
			_heading += clampf(angle_difference(_heading, atan2(-to.x, -to.z)), -1.0, 1.0) * minf(1.0, TURNS[0] * delta)
	var quick := 9.0 if state == &"flee" or state == &"attack" else 3.5
	speed = move_toward(speed, want, quick * delta * maxf(1.0, want * 0.35))
	var ahead := Vector3.FORWARD.rotated(Vector3.UP, _heading)
	velocity = ahead * speed
	if speed > 0.0:
		if _holds <= 0.0 or absf(angle_difference(_heading, _rises_to)) > GROUND_TURNED:
			_holds = maxf(GROUND_ON, speed * GROUND_FOR)
			_rises_to = _heading
			_rise = (wildlife.stands_at(self, position.x + ahead.x * _holds, position.z + ahead.z * _holds) - _under) / _holds
		var step := Trunks.past(position, velocity * delta, wide(), Trunks.LOOKS, get_instance_id())
		if step != velocity * delta and step != Vector3.ZERO:
			_heading = lerp_angle(_heading, atan2(-step.x, -step.z), minf(1.0, TURNS[1] * 2.0 * delta))
		position += step
		var on := minf(speed * delta, _holds)
		_holds -= speed * delta
		_under += _rise * on
		_slope = lerpf(_slope, clampf(atan(_rise), -0.7, 0.7), minf(1.0, 5.0 * delta))
	var climb := _under - _y
	_y = _under if absf(climb) > 1.5 or absf(climb) < 0.002 else lerpf(_y, _under, minf(1.0, (4.0 + speed * 3.0) * delta))
	position.y = _y
	rotation = Vector3(_slope, _heading, 0.0)
	_rests = speed == 0.0 and _y == _under


## Half of how broad it is (m).
func wide() -> float:
	return body.shape.girth * size


func _way_free(way: Vector3, far: float) -> bool:
	return wildlife.clear(global_position + Vector3.UP * maxf(0.25, body.shape.height * size * 0.4), way, far)


## Before it runs its head against something: a bit to the side. Called by whoever moves it,
## a few times a second.
func feel_ahead() -> void:
	if state == &"fly" or speed < 0.3 or _goal == Vector3.INF:
		return
	var way := Vector3.FORWARD.rotated(Vector3.UP, _heading)
	var far := FEELS + speed * 0.35
	if _way_free(way, far):
		return
	for turn: float in [0.7, -0.7, 1.4, -1.4, 2.4]:
		var other := way.rotated(Vector3.UP, turn)
		if _way_free(other, far):
			_goal = global_position + other * (6.0 + speed)
			_busy = maxf(_busy, 1.2)
			return
	_goal = Vector3.INF
	speed = 0.0


# --- In the air ------------------------------------------------------------------------------

func _wing_speed() -> float:
	return float(def["moves"]["fly"])


func _take_off(from: Vector3) -> void:
	var away := (global_position - from) * Vector3(1, 0, 1)
	away = away.normalized() if away.length() > 0.1 else Vector3.FORWARD
	away = away.rotated(Vector3.UP, _dice.randf_range(-0.6, 0.6))
	var home: Vector3 = herd.get("home", global_position)
	var there := home
	if _flat(home, from) < 45.0:
		there = wildlife.landing_for(self, global_position + away * _dice.randf_range(55.0, 80.0))
		herd["home"] = there
	_air = there + _aside(4.0)
	_air.y = wildlife.stands_at(self, _air.x, _air.z)  # (below the slope it would never get there)
	_lands = true
	if state != &"fly":
		_heading = atan2(-away.x, -away.z)
		velocity = away * _wing_speed() * 0.45 + Vector3.UP * 3.2
	_set_state(&"fly")


func _fly(delta: float) -> void:
	on_ground = false
	var top := _wing_speed()
	var aim := _air
	if not _lands:
		if _busy <= 0.0:
			# Down again; for those that live in the air, another round.
			if def["does"].size() == 1:
				_busy = 30.0
				_air = herd["home"] + Vector3.UP * lerpf(def["soars"][1], def["soars"][2], _dice.randf()) + _aside(8.0)
			else:
				_air = wildlife.landing_for(self, herd["home"] + _aside(5.0))
				_lands = true
		var out := global_position - _air
		var turn := atan2(out.x, out.z) + 0.6 * signf(_circle)
		aim = _air + Vector3(sin(turn), 0.0, cos(turn)) * absf(_circle)
	var to := aim - global_position
	var flat := Vector2(to.x, to.z).length()
	if _lands and flat < 1.2 and to.y > -0.6:
		_touch_down()
		return
	var way := atan2(-to.x, -to.z)
	var off := angle_difference(_heading, way)
	var turned := clampf(off * 2.0, -1.0, 1.0) * TURNS[2] * (2.2 if _lands and flat < 14.0 else 1.0) * delta
	_heading += turned
	_spin = lerpf(_spin, turned / maxf(delta, 0.001), minf(1.0, 4.0 * delta))
	var want := top if not _lands else clampf(flat * 0.6, 2.2, top)
	if _lands and absf(off) > 1.0 and flat < 14.0:
		want = 2.0
	speed = move_toward(speed, want, 6.0 * delta)
	var cruise := aim.y + (clampf(flat * 0.28 - 1.0, 0.0, 13.0) if _lands else 0.0)
	_steps += 1
	if flat < 8.0 or _steps % 4 == 0:
		_under = wildlife.stands_at(self, position.x, position.z)
	cruise = maxf(cruise, _under + (1.2 if flat > 8.0 else 0.0))
	var climb := clampf((cruise - position.y) * 1.1, -3.4, 4.2)
	var ahead := Vector3.FORWARD.rotated(Vector3.UP, _heading)
	velocity = Vector3(ahead.x * speed, move_toward(velocity.y, climb, 9.0 * delta), ahead.z * speed)
	position += Trunks.past(position, velocity * delta, wide())
	rotation = Vector3(clampf(atan2(velocity.y, maxf(speed, 1.0)), -0.5, 0.6) * 0.7, _heading, clampf(_spin * 0.45, -0.7, 0.7))
	_y = position.y


func _glides() -> bool:
	if velocity.y < -0.7:
		return true
	return def.has("soars") and def["does"].size() > 1 and not _lands and velocity.y < 0.6 and fmod(_in_state + get_instance_id() % 7, 7.0) < 4.2


func _touch_down() -> void:
	on_ground = true
	_lands = false
	speed = 0.4
	_set_state(&"alert")
	_calm = 1.0
	_goal = Vector3.INF
	_slope = 0.0
	velocity = Vector3.ZERO
	_land()


# --- The dangerous ones ----------------------------------------------------------------------

## Whoever is nearest of those it could go for, within `reach`: you, or anyone on foot.
func _nearest_person(reach: float) -> Node3D:
	var best: Node3D = null
	var least := reach
	var player: Node3D = world.player
	if player.vehicle == null and not player.busy and GameState.health > 0.0 and _flat(player.global_position, global_position) < least and absf(player.global_position.y - global_position.y) < 2.5:
		least = _flat(player.global_position, global_position)
		best = player
	for someone: Node3D in Nearby.around(&"npc", global_position, reach):
		if someone.visible and _flat(someone.global_position, global_position) < least and not str(someone.get("state")) in ["down", "thrown"]:
			least = _flat(someone.global_position, global_position)
			best = someone
	return best


## Someone has come this near: that is near enough.
func _guards() -> bool:
	var who := _nearest_person(float(def["attack"]["warns"]))
	if who == null:
		return false
	_threat = who
	_from = who.global_position
	_set_state(&"warn")
	_goal = Vector3.INF
	_pace = 0.0
	_nerve = 0.0
	_began = global_position
	_growl()
	return true


func _growl() -> void:
	_call(&"alarm", 1.6)
	_call_in = 2.2
	wildlife.beast_seen(self)


func _warns() -> void:
	if not is_instance_valid(_threat):
		_settle_down()
		return
	_from = _threat.global_position
	var gap := _flat(_from, global_position)
	var rules: Dictionary = def["attack"]
	if _call_in < 0.3:
		_growl()
	if gap > float(rules["warns"]) * 1.2 or _threat.get("vehicle") != null:
		_settle_down()
		return
	var pace := _speed_of(_threat)
	var toward := (global_position - _from).normalized().dot(_velocity_of(_threat))
	if rules.has("stalks"):
		# It came for them. Running is what it waits for; a straight back is what it does not like.
		if pace > 4.5 or gap < float(rules["guards"]):
			_attack()
		elif _faced_by(_threat):
			_nerve += THINKS
			if _nerve > LOSES_HEART:
				startle(_from, false)
		elif _in_state > 3.5:
			_attack()
	elif gap < float(rules["guards"]) and _in_state > 0.9 or toward > 3.0 and gap < float(rules["warns"]) * 0.7 and _in_state > 0.9:
		_attack()


static func _velocity_of(who: Node3D) -> Vector3:
	var going: Variant = who.get("velocity")
	return going if going is Vector3 else Vector3.ZERO


static func _speed_of(who: Node3D) -> float:
	var going := _velocity_of(who)
	return Vector2(going.x, going.z).length()


func _faced_by(who: Node3D) -> bool:
	var facing: float = who.facing() if who.has_method("facing") else who.rotation.y
	return Vector3.FORWARD.rotated(Vector3.UP, facing).dot((global_position - who.global_position).normalized()) > 0.5


func _attack() -> void:
	went_for_you = went_for_you or (shots == 0 and is_instance_valid(_threat) and _threat.is_in_group("player"))
	_set_state(&"attack")
	_bites = 0
	_bite_in = 0.35
	_growl()


func _attacks() -> void:
	var rules: Dictionary = def["attack"]
	if not is_instance_valid(_threat) or _in_state > CHASES or _flat(global_position, _began) > CHASE_FAR or _threat.get("vehicle") != null \
			or str(_threat.get("state")) in ["down", "thrown"] or _bites >= int(rules["bites"]):
		# Enough said: it turns away, and is left alone.
		_threat = null
		_set_state(&"flee")
		_choose_flight()
		return
	_from = _threat.global_position
	_goal = _from
	_pace = float(def["moves"].get("gallop", def["moves"].get("slither", 1.0))) * size
	if def.has("floats"):
		_pace = minf(_pace, 4.6)
	if _threat.has_method("blow_coming") and _bite_in < 0.3:
		_threat.blow_coming(self, maxf(_bite_in, 0.1))
	var reach := float(rules["reach"]) * maxf(size, 0.8)
	if _flat(_from, global_position) < reach and _bite_in <= 0.0 and absf(_from.y - global_position.y) < 2.0:
		_bite(rules)


func _bite(rules: Dictionary) -> void:
	_bites += 1
	_bite_in = float(rules["every"])
	_call(&"alarm", 1.5)
	var harm := float(rules["damage"]) * size
	if _threat.is_in_group("player"):
		_threat.take_hit(harm, self)
	elif harm > 14.0 and _threat.has_method("struck"):
		var way := (_from - global_position).normalized()
		_threat.struck(way * (Injury.HIT_FREE + harm / Injury.HIT_HARM), self)
	elif _threat.has_method("take_hit"):
		_threat.take_hit(harm, self)


## Hungry, and something it eats, or someone alone out here after dark, is about.
func _hunts() -> bool:
	if _dice.randf() > 0.12:
		return false
	var far := float(def.get("attack", {}).get("stalks", 0.0))
	if far > 0.0 and Materials.night > 0.25 and wildlife.away_from_town(global_position):
		var player: Node3D = world.player
		if player.vehicle == null and _flat(player.global_position, global_position) < far and Nearby.around(&"npc", player.global_position, 14.0).is_empty():
			_threat = player
	if _threat == null:
		_threat = wildlife.prey_of(self, 60.0)
	if _threat == null:
		return false
	_began = global_position
	_from = _threat.global_position
	_set_state(&"stalk")
	return true


func _stalks() -> void:
	if not is_instance_valid(_threat) or _in_state > 45.0 or _threat.get("vehicle") != null:
		_settle_down()
		return
	_from = _threat.global_position
	var gap := _flat(_from, global_position)
	if _threat.is_in_group(&"animal"):
		_goal = _from
		_pace = _slow() * 1.1 if gap > 14.0 else float(def["moves"]["gallop"]) * size * 0.9
		if gap < 1.3 * size + 0.4:
			# (It eats where nobody looks: what it caught is gone with it.)
			_threat.caught_by(self)
			_settle_down()
		elif gap > 75.0 or not _threat.alive() or _threat.state == &"fly":
			_settle_down()
		return
	_goal = _from
	_pace = _slow() * 1.2
	if gap < float(def["attack"]["warns"]):
		_guards()
	elif gap > 90.0:
		_settle_down()


## Taken by a hunter: gone, if nobody is there to see.
func caught_by(_hunter: Node3D) -> void:
	if wildlife.out_of_sight(global_position, float(def["seen"])):
		wildlife.take_in(self)
	else:
		startle(_hunter.global_position, false)


# --- Being hurt ------------------------------------------------------------------------------

func can_interact(player: Node) -> bool:
	return prize != null and not body.falls() and prize.can_interact(player)


func interact(_player: Node) -> void:
	prize.interact()


## Where a line meets it within `far` metres: as core/hit_volumes.gd `ray` answers, or empty.
func hit(from: Vector3, aim: Vector3, far: float) -> Dictionary:
	var long := body.shape.length * size
	if state == &"thrown" or not visible or is_queued_for_deletion():
		return {}
	var at := global_position + Vector3.UP * body.shape.height * size * 0.5
	var along := clampf((at - from).dot(aim), 0.0, far)
	if (from + aim * along).distance_to(at) > long:
		return {}
	var into := body.global_transform.affine_inverse()
	var start := into * from
	var way := into.basis * aim
	var scaled := way.length()
	way /= scaled
	var shape := body.shape
	var nearest := far
	var part := &""
	var last := shape.at[shape.tail[0]] if not shape.tail.is_empty() else shape.at[0] + Vector3.BACK * shape.girth
	for capsule: Array in [
			[0, last, shape.at[shape.chest] + Vector3.FORWARD * shape.girth * 0.5, shape.girth, &"torso"],
			[shape.bone(&"head"), shape.at[shape.bone(&"head")], shape.mouth, shape.girth * 0.5, &"head"]]:
		var pose := body.get_bone_global_pose(capsule[0])
		var root: Vector3 = shape.at[capsule[0]]
		var t := HitVolumes._capsule(start, way, pose * (capsule[1] - root), pose * (capsule[2] - root), capsule[3]) / scaled
		if t >= 0.0 and t < nearest:
			nearest = t
			part = capsule[4]
	if part == &"":
		return {}
	return {"at": from + aim * nearest, "far": nearest, "normal": -aim, "who": self, "part": part, "surface": &"cloth"}


## Its middle, however it stands or lies: what one aims at.
func middle() -> Vector3:
	return body.place(0, body.shape.at[body.shape.chest].lerp(body.shape.at[0], 0.4))


func struck_by_shot(part: StringName, damage: float, by: Node3D, point: Vector3) -> void:
	if state == &"down":
		return
	shots += 1
	last_part = part
	_harmed(damage, by, point)


func take_hit(damage: float, from: Node3D) -> void:
	last_part = &"torso"
	_harmed(damage, from, from.global_position if from else global_position)


func _harmed(damage: float, by: Node3D, _at: Vector3) -> void:
	if state == &"down":
		return
	health -= damage
	if health <= 0.0:
		_die(by)
		return
	_threat = by
	if by:
		_from = by.global_position
	if dangerous() and by and _flat(by.global_position, global_position) < 25.0 and health > float(def["health"]) * 0.45:
		_began = global_position
		_attack()
	elif state != &"flee":
		if state == &"about" or state == &"alert" or state == &"fly":
			_set_state(&"alert")
			startle(_from)
		else:
			_set_state(&"flee")
			_choose_flight()


## Run into by something moving at `blow` relative to it (core/injury.gd).
func struck(blow: Vector3, by: Node) -> void:
	if state == &"down" or state == &"thrown":
		return
	var harm := Injury.hit(Vector2(blow.x, blow.z).length()) * 2.2
	if harm <= 0.0:
		startle(global_position - blow)
		return
	health -= harm
	last_part = &"car"
	_threat = by as Node3D
	velocity = Injury.toss(blow) * (0.8 if body.shape.girth > HEAVY else 1.0)
	_spin = _dice.randf_range(-5.0, 5.0)
	on_ground = false
	_set_state(&"thrown")
	Audio.play_at("sounds/punch.wav", global_position + Vector3.UP * 0.3, -2.0, 0.8)
	_fall(velocity, &"struck")


## Where cars go, and not above it: a driver brakes for it (core/driver_mind.gd).
func on_road() -> bool:
	return _on_road and state != &"fly"


## A car of the traffic that could not stop any more. (Yours looks for itself who it hits.)
func meet_the_traffic() -> void:
	if not on_road() or state == &"thrown" or state == &"down":
		return
	for car: Node3D in Nearby.around(&"on_wheels", global_position, 3.0):
		if car.speed > 2.0 and VehicleStrike.inside(car._reach, car.to_local(global_position)):
			struck(car.moving(), null)
			if heavy():
				car.speed *= 0.5
			return


## Does a car notice that it hit this?
func heavy() -> bool:
	return body.shape.girth * size > HEAVY


## Off its feet, or out of the air, as its body falls (core/limp_animal.gd): from here on it goes where
## that does. False: nobody sees it that near, and it is one piece.
func _fall(going: Vector3, how: StringName) -> bool:
	if body.lies_loose():
		return true
	if not body.fall(going, how, _dice.randf(), wildlife):
		return false
	_slope = 0.0
	rotation = Vector3(0.0, _heading, 0.0)
	_go_after_the_body()
	return true


func _fall_on(delta: float) -> void:
	var limp := body.limp
	if limp.rests:
		if limp.holds():
			return
		limp.wake()  # (what it lay on has driven off)
	body.fall_on(delta)
	if limp.thud > 1.5 and wide() > 0.03:
		Audio.play_at("sounds/thud.wav", global_position, clampf(-24.0 + limp.thud * 1.4 + wide() * 24.0, -26.0, -7.0), clampf(1.5 - wide() * 2.6, 0.62, 1.4))
	limp.thud = 0.0
	if limp.rests:
		# (Whoever kneels beside it or lifts it goes by how it lies.)
		var along := limp.lies_along()
		if along != Vector3.ZERO:
			_heading = atan2(-along.x, -along.z)
	rotation = Vector3(0.0, _heading, 0.0)
	_go_after_the_body()
	if limp.gives_way or (limp.rests and limp.on_car == null):
		body.let_be()


## Under the middle of its body: on the ground there, and with it through the air.
func _go_after_the_body() -> void:
	var limp := body.limp
	var at := limp.whereabouts()
	at.y = maxf(limp.ground_there(), at.y - body.shape.height * size * 0.5)
	global_position = at
	_y = at.y
	on_ground = limp.down_for >= 0.0
	velocity = limp.speed() if body.falls() else Vector3.ZERO
	body.lie_so()


func _tumble(delta: float) -> void:
	if body.limp:
		_fall_on(delta)
		var down := body.limp.down_for if body.limp else INF
		if health <= 0.0 and down > GIVEN_UP:
			_die(_threat if is_instance_valid(_threat) else null)
		elif health > 0.0 and down > STAYS_DOWN:
			_get_up()
		return
	velocity.y -= GRAVITY * delta
	if Trunks.taken(position + velocity * delta, wide()):
		velocity = Vector3(0.0, velocity.y, 0.0)
	position += velocity * delta
	_heading += _spin * delta
	rotation = Vector3(0.0, _heading, 0.0)
	var under: float = wildlife.stands_at(self, position.x, position.z)
	body.act(&"down", 0.0, delta, false)
	if position.y > under or velocity.y > 0.0:
		return
	position.y = under
	velocity = velocity * Vector3(0.25, 0.0, 0.25)
	_spin *= 0.3
	if velocity.length() > 0.8:
		return
	_y = under
	_land()
	on_ground = true
	if health <= 0.0:
		_die(_threat if is_instance_valid(_threat) else null)
	elif _in_state > 1.6:
		_be_off()


## Its legs under it first, then away. (A bird is up as it is.)
func _get_up() -> void:
	body.limp = null
	_set_state(&"thrown")
	_land()
	if flies():
		_be_off()
	else:
		_rising = GETS_UP


func _rise_on(delta: float) -> void:
	_rising -= delta
	body.act(&"lie" if def["body"].get("rest", {}).has("lie") and _rising > 0.0 else &"stand", 0.0, delta, false)
	if _rising <= 0.0:
		_be_off()


func _be_off() -> void:
	_from = global_position + Vector3.FORWARD.rotated(Vector3.UP, _heading)
	_set_state(&"alert")
	startle(_from)


func _die(by: Node3D) -> void:
	var flew := state == &"fly"
	_rising = 0.0
	speed = 0.0
	_set_state(&"down")
	_down_for = 0.0
	if not _fall(velocity, &"air" if flew else &"shot"):
		if flew and position.y > wildlife.stands_at(self, position.x, position.z) + DROPS_FROM:
			# (It is counted where it comes down: `_tumble`.)
			health = 0.0
			_threat = by
			_spin = _dice.randf_range(-6.0, 6.0)
			on_ground = false
			_set_state(&"thrown")
			return
		velocity = Vector3.ZERO
		_y = wildlife.stands_at(self, position.x, position.z)
		position.y = _y
		on_ground = true
		rotation = Vector3(0.0, _heading, 0.0)
	wildlife.died(self, by)


## A dart: down, and nothing worse.
func put_to_sleep() -> void:
	if state == &"down":
		return
	asleep = true
	speed = 0.0
	_down_for = 0.0
	_rising = 0.0
	_set_state(&"down")
	if not _fall(velocity, &"sleep"):
		velocity = Vector3.ZERO
		lie_down()


## On the ground where it is, if it is down.
func lie_down() -> void:
	if state == &"down" and not body.falls():
		position.y = wildlife.stands_at(self, position.x, position.z)
		_y = position.y
		on_ground = true


func down_for() -> float:
	return _down_for


## Lifted into a truck.
func taken_away() -> void:
	wildlife.take_in(self)


## The mouth that calls, a collar that a lead is tied to.
func collar() -> Vector3:
	var neck := maxi(body.shape.bone(&"neck"), 0)
	return body.place(neck, body.shape.at[neck] + Vector3(0.0, 0.05, -0.02))


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
