extends Node
## The van that takes the shops' money to the bank. By day it stands outside one shop after
## another, two hours at each and in a new order every day, with a guard at its back doors.
## Those can be forced, which takes a while, is loud, and is the best paid afternoon in
## Bayport. It is open once: the next one comes tomorrow.
##
## It starts its rounds once you have done something for somebody: on your first day in
## town nobody has told you about it.

const Places := preload("res://core/places.gd")
const CastMember := preload("res://core/cast_member.gd")
const MissionThing := preload("res://core/mission_thing.gd")

const VAN := "bayport.cash_van"
const GUARD := "bayport.van_guard"
const HOURS := Vector2(10.0, 18.0)
const HOURS_AT_EACH := 2.0
const SEEN_FROM := 120.0
const LOOK_EVERY := 0.7
const SECONDS := 8.0
const AT_THE_DOORS := 2.2
## Its back doors, as whoever stands behind them sees them.
const DOORS := {"parts": [
	{"type": "rounded", "size": [0.84, 1.16, 0.05], "radius": 0.02, "offset": [0.44, 1.4, 0.54], "color": "silver", "material": "metal", "mirror": true},
	{"type": "rounded", "size": [0.07, 0.3, 0.06], "radius": 0.02, "offset": [0.1, 1.36, 0.5], "color": "dark", "material": "metal", "mirror": true},
]}
const HOLDS := Vector2i(900, 1500)

## Forced open: how much there was in it.
signal opened(amount: int)

var world: Node
## The day it was last opened.
var emptied := -1
var van: Node3D
var guard: Node3D
## Seconds at the doors so far (below 0: nobody is at them).
var at_it := -1.0

var _doors: Node3D
var _look := 0.0
var _spot := ""
## The shops it goes round: in a big city those nearest the bank.
var _round: Array[String] = []
const ROUND := 6


func setup(p_world: Node) -> void:
	world = p_world


## Which shop it is outside now, or "".
func shop_now() -> String:
	var clock: Node = world.day_night
	var hour: float = clock.time_of_day
	if hour < HOURS.x or hour >= HOURS.y or emptied == clock.day or world.systems["missions"].done.is_empty():
		return ""
	if _round.is_empty():
		_lay_the_round()
	if _round.is_empty():
		return ""
	var shops := _round
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(["cash_van", clock.day])
	return shops[(dice.randi() + int((hour - HOURS.x) / HOURS_AT_EACH)) % shops.size()]


func _lay_the_round() -> void:
	var counters: Array = world.shop_counters.duplicate()
	var bank: Dictionary = world.landmark("bank")
	if counters.size() > ROUND and not bank.is_empty():
		counters.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Places.flat(a["counter"], bank["pos"]) < Places.flat(b["counter"], bank["pos"]))
		counters.resize(ROUND)
	for c: Dictionary in counters:
		_round.append(c["shop"])


func _process(delta: float) -> void:
	if at_it >= 0.0:
		_force(delta)
	_look -= delta
	if _look > 0.0:
		return
	_look = LOOK_EVERY
	var shop := shop_now()
	var at := Places.find(world, {"shop": shop, "road": true}) if shop != "" else Places.NOWHERE
	var near: bool = Places.known(at) and Places.flat(at.origin, world.player.global_position) < SEEN_FROM
	if is_instance_valid(van):
		# (It drives on where nobody sees it do so; stolen, it is wherever you took it.)
		var you: Vector3 = world.player.global_position
		if shop != _spot and at_it < 0.0 and world.player.vehicle != van and Places.flat(van.global_position, you) > SEEN_FROM:
			_drive_off()
	elif near:
		_stand_at(shop, at)


func _stand_at(shop: String, at: Transform3D) -> void:
	_drive_off()  # (a wreck leaves its guard behind)
	_spot = shop
	van = world.spawn_vehicle(VAN, at.origin + Vector3.UP * 0.25, at.basis.get_euler().y, "mission:cash_van")
	_doors = MissionThing.new()
	_doors.setup(DOORS, Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0.0, 2.9)))
	_doors.when = func() -> bool: return at_it < 0.0 and emptied != world.day_night.day
	_doors.used.connect(_begin)
	van.add_child(_doors)
	guard = CastMember.new()
	guard.cast_as(GUARD, Content.people[GUARD])
	guard.foe = true
	guard.weapon = "base.pistol"
	guard.health = 130.0
	world.npc_root.add_child(guard)
	guard.place(van.global_transform * Transform3D(Basis(Vector3.UP, PI * 0.8), Vector3(1.7, 0, 3.0)))


func _drive_off() -> void:
	for one: Variant in [van, guard]:
		if is_instance_valid(one):
			one.queue_free()
	van = null
	guard = null
	at_it = -1.0
	_spot = ""


func _begin() -> void:
	at_it = 0.0
	GameState.report_crime("car_alarm", van.global_position, world.player)
	Audio.play_at("sounds/car_alarm.wav", van.global_position + Vector3.UP)
	if is_instance_valid(guard) and not guard.down():
		GameState.say(guard.name_text, Content.t("van_guard"))
		guard.fight(world.player)


## At the doors until they give, or until you step away from them.
func _force(delta: float) -> void:
	var you: Node3D = world.player
	if not is_instance_valid(van) or you.vehicle or you.thrown or Places.flat(_doors.global_position, you.global_position) > AT_THE_DOORS:
		at_it = -1.0
		return
	at_it += delta
	if at_it < SECONDS:
		return
	at_it = -1.0
	emptied = world.day_night.day
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(["cash_van", emptied, "holds"])
	var amount := dice.randi_range(HOLDS.x / 10, HOLDS.y / 10) * 10
	GameState.earn(amount)
	Audio.play_ui("sounds/cash.wav", -4.0)
	world.wanted.alarmed("robbery", you.global_position)
	opened.emit(amount)


func share() -> float:
	return -1.0 if at_it < 0.0 else at_it / SECONDS


func save() -> Dictionary:
	return {} if emptied < 0 else {"emptied": emptied}


func restore(data: Dictionary) -> void:
	_drive_off()
	emptied = int(data.get("emptied", -1))
