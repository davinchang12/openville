extends Node
## Holding up a shop. There is no button for it: throw a punch at a counter with somebody
## behind it, or point a gun at them, and that is a robbery. Their hands go up and the till
## empties, a little at a time, for as long as you stand there. What they do about it is
## in their nature: most give it up, some press the button under the counter, and one or
## two keep something else under there.
##
## Afterwards the till is empty for a couple of days, and whoever served you knows that
## shirt: for a while they will not serve it.

const Places := preload("res://core/places.gd")

## You are at the counter within this many metres of the till, and out of it past the second.
const NEAR := Vector2(2.3, 3.6)
## How squarely you face the till (cosine).
const FACING := 0.35
const SECONDS := 6.0
const SHARES := 12
const HOLDS := Vector2i(60, 180)
## What a till has again after so many days, and how long a shirt is remembered.
const FILLS_AFTER := 2
const REMEMBERS := 3
## A share of them ring the station, and a share of them hit back; the rest give it up.
const RINGS := 0.3
const HITS := 0.2
const BUTTON_AFTER := 2.2
const BAT_AFTER := 1.6
const BAT := 24.0

## A till was emptied: how much there was in it.
signal robbed(shop: String, amount: int)

var world: Node
## The one under way: {"shop", "till", "clerk", "nature", "time", "given", "holds"}, or {}.
var now := {}
## shop -> {"day": when, "shirt": what you wore}
var past := {}
var _shirt := ""


func setup(p_world: Node) -> void:
	world = p_world
	GameState.crime.connect(_on_crime)
	world.day_night.hour_changed.connect(func(_hour: int) -> void: _bar_the_shirt())
	GameState.changed.connect(func() -> void:
		if GameState.outfit != _shirt:
			_bar_the_shirt())


## A gun out, or gone off, in front of a counter is a robbery too.
func _on_crime(kind: String, _where: Vector3, by: Node) -> void:
	if (kind == "brandish" or kind == "gunfire") and by == world.player:
		begin.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("attack") and now.is_empty() and world.player.vehicle == null:
		begin()


## The counter you stand at, facing whoever serves there: one of the world's
## `shop_counters`, or {}.
func counter() -> Dictionary:
	var player: Node3D = world.player
	var ahead := Vector3.FORWARD.rotated(Vector3.UP, player.facing())
	for c: Dictionary in world.shop_counters:
		var to: Vector3 = c["counter"] - player.global_position
		if absf(to.y) > 2.5:
			continue
		to.y = 0.0
		var clerk: Node3D = _clerk_of(c["shop"])
		if to.length() < NEAR.x and ahead.dot(to.normalized()) > FACING and clerk and clerk.state in ["stand", "flee"]:
			return c
	return {}


func _clerk_of(shop: String) -> Node3D:
	var clerk: Variant = world._clerks.get(shop)
	return clerk if is_instance_valid(clerk) else null


## How they take it: the same person the same way, on any one day.
func nature_of(shop: String) -> String:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([shop, world.day_night.day, "nature"])
	var roll := dice.randf()
	return "rings" if roll < RINGS else ("hits" if roll < RINGS + HITS else "gives")


func in_till(shop: String) -> int:
	if past.has(shop) and world.day_night.day - int(past[shop]["day"]) < FILLS_AFTER:
		return 0
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([shop, world.day_night.day, "till"])
	return dice.randi_range(HOLDS.x, HOLDS.y)


func begin() -> bool:
	if not now.is_empty():
		return false
	var c := counter()
	if c.is_empty():
		return false
	var shop: String = c["shop"]
	var clerk := _clerk_of(shop)
	if world.systems.has("businesses") and world.systems["businesses"].owns_shop(shop):
		GameState.say(Content.t("clerk"), Content.t("rob_yours"))
		return false
	var holds := in_till(shop)
	if holds == 0:
		GameState.say(Content.t("clerk"), Content.t("rob_empty"))
		clerk.go("stand")
		clerk.flee(world.player.global_position)
		return false
	# (Hands up they stay where they are, whatever else goes on, until it is over.)
	clerk.state = "stand"
	clerk._path.clear()
	clerk._may = {"stand": ["down", "thrown"], "down": ["walk"], "thrown": ["walk", "down"], "walk": ["stand", "down", "thrown"]}
	clerk._body.set_pose("hands_up")
	clerk.set_process(false)  # (their hands are ours: `_process`)
	now = {"shop": shop, "till": c["counter"], "clerk": clerk, "nature": nature_of(shop), "time": 0.0, "given": 0, "holds": holds, "told": false}
	GameState.say(Content.t("clerk"), Content.t("rob_" + now["nature"]))
	return true


func _process(delta: float) -> void:
	if now.is_empty():
		return
	var clerk: Node3D = now["clerk"] if is_instance_valid(now["clerk"]) else null
	var you: Node3D = world.player
	if clerk == null or clerk.state != "stand" or GameState.health <= 0.0 or you.vehicle or Places.flat(you.global_position, now["till"]) > NEAR.y:
		_over()
		return
	now["time"] += delta
	clerk._body.animate(0.0, delta)
	clerk._face(Vector3(1, 0, 1) * (you.global_position - clerk.global_position))
	if now["nature"] == "rings" and not now["told"] and now["time"] > BUTTON_AFTER:
		now["told"] = true
		world.wanted.alarmed("robbery", you.global_position)
	elif now["nature"] == "hits" and now["time"] > BAT_AFTER:
		clerk._body.punch()
		Audio.play_at("sounds/punch.wav", you.global_position + Vector3.UP)
		GameState.hurt(BAT)
		GameState.say(Content.t("clerk"), Content.t("rob_hit"))
		now["holds"] = now["given"]  # (and the till is shut)
		_over()
		return
	var due := roundi(now["holds"] * minf(1.0, floorf(now["time"] / SECONDS * SHARES) / SHARES))
	if due > now["given"]:
		GameState.earn(due - int(now["given"]))
		now["given"] = due
		Audio.play_ui("sounds/cash.wav", -10.0)
	if now["time"] >= SECONDS:
		_over()


## You have what there was, or you walked out, or somebody put an end to it. Those who saw
## it say so now.
func _over() -> void:
	var was := now
	now = {}
	if is_instance_valid(was["clerk"]):
		var clerk: Node3D = was["clerk"]
		clerk._may = clerk.ROLES[clerk.role]["may"]
		if clerk.state == "stand":
			clerk._body.set_pose("stand")
	past[was["shop"]] = {"day": world.day_night.day, "shirt": GameState.outfit}
	if int(was["given"]) > 0:
		robbed.emit(was["shop"], int(was["given"]))
	if not was["told"]:
		GameState.report_crime("robbery", world.player.global_position, world.player)
	if is_instance_valid(was["clerk"]) and was["clerk"].state == "stand":
		was["clerk"].flee(world.player.global_position)
	_bar_the_shirt()


## Whoever you robbed does not serve that shirt again for a while. (Change it, and you
## are a customer.)
func _bar_the_shirt() -> void:
	_shirt = GameState.outfit
	for shop: String in past:
		var till: Node3D = world._find_by_key("shop:" + shop)
		if till:
			till.barred = past[shop]["shirt"] == GameState.outfit and world.day_night.day - int(past[shop]["day"]) < REMEMBERS


## How far along it is (0 to 1), or -1: for the bar on the screen.
func share() -> float:
	return -1.0 if now.is_empty() else float(now["time"]) / SECONDS


# --- Kept -------------------------------------------------------------------------------

func save() -> Dictionary:
	return {} if past.is_empty() else {"past": past.duplicate(true)}


func restore(data: Dictionary) -> void:
	now = {}
	past = (data.get("past", {}) as Dictionary).duplicate(true)
	_bar_the_shirt()
