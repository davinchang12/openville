extends Node
## The gun store: a walk-in shop like the others (the one whose line in the city's "shops"
## has the role "gun_store"), with what it sells on the wall behind the clerk. At the
## counter one thing after another is laid out: every weapon there is, rounds for it once
## you have one, and body armour in five weights. The clerk says what it costs; Q for the
## next, E buys. What you have no room for goes to your locker at home.

const Weapon := preload("res://core/weapon.gd")
const WeaponInHand := preload("res://core/weapon_in_hand.gd")
const StreetKit := preload("res://core/street_kit.gd")
const GunBench := preload("res://core/gun_bench.gd")

const ROLE := "gun_store"
const ORDER := ["pistol", "smg", "shotgun", "rifle", "sniper", "launcher", "thrown", "melee"]
## Credits a round.
const ROUND := {"light": 1, "heavy": 3, "shell": 3, "rifle": 2, "canister": 45}
## Two magazines at a time.
const PACK := 2
const TIERS := 5
const TIER_PRICE := 120
## Where the middle of what is for sale and of the bench are along the counter, from its spot
## in the shop's line (m). Beside the till there is room for the longest weapon and, next to
## it, for the longest with a suppressor on.
const GOODS := -0.25
const BENCH := 1.09
const LOOK_EVERY := 0.25
const VEST := {"parts": [
	{"type": "rounded", "size": [0.40, 0.46, 0.12], "radius": 0.05, "offset": [0, 0.25, 0], "color": "navy", "material": "cloth"},
	{"type": "rounded", "size": [0.29, 0.27, 0.05], "radius": 0.02, "offset": [0, 0.24, -0.065], "color": "gunmetal", "material": "cloth"},
	{"type": "rounded", "size": [0.08, 0.16, 0.11], "radius": 0.03, "offset": [-0.13, 0.49, 0], "color": "navy", "material": "cloth"},
	{"type": "rounded", "size": [0.08, 0.16, 0.11], "radius": 0.03, "offset": [0.13, 0.49, 0], "color": "navy", "material": "cloth"},
	{"type": "rounded", "size": [0.09, 0.09, 0.04], "radius": 0.015, "offset": [-0.09, 0.13, -0.10], "color": "dark", "material": "cloth"},
	{"type": "rounded", "size": [0.09, 0.09, 0.04], "radius": 0.015, "offset": [0.03, 0.13, -0.10], "color": "dark", "material": "cloth"}]}


const Parachute := preload("res://core/parachute.gd")
## The last of the goods: a pack for your back (core/parachute.gd).
const PARACHUTE := "parachute"


## The counter, with one of the goods on it.
class Counter extends Node3D:
	var store: Node

	func _ready() -> void:
		add_to_group("interactable")

	func can_interact(player: Node) -> bool:
		return store.open() and player.gunplay != null and player.gunplay.usable()

	func has_tag(tag: String) -> bool:
		return tag == "vendor"

	func interact(_player: Node) -> void:
		store.buy()

	func cycle() -> void:
		store.next()


var world: Node3D
var gunplay: Node
var counter: Counter
var bench: GunBench
## Its line in the world's `shop_counters`. Empty: this region has none.
var shop: Dictionary = {}
var goods: Array[String] = []
var at := 0
var _laid_out: Node3D
var _laid := ""
var _greeted := false
var _wait := 0.0


func setup(p_world: Node) -> void:
	world = p_world
	gunplay = world.get_node("Gunplay")
	shop = _shop()
	if shop.is_empty():
		return
	for id: String in Content.weapons:
		goods.append(id)
	goods.sort_custom(func(a: String, b: String) -> bool: return _place(a) < _place(b))
	for tier in TIERS:
		goods.append("armour:%d" % (tier + 1))
	goods.append(PARACHUTE)
	counter = Counter.new()
	counter.store = self
	world.add_child(counter)
	counter.global_position = shop["counter"]
	counter.rotation.y = shop["yaw"]
	bench = GunBench.new()
	bench.store = self
	bench.gunplay = gunplay
	counter.add_sibling(bench)
	bench.global_transform = counter.global_transform.translated_local(Vector3(BENCH, 0.0, 0.0))
	_fill_the_wall()


func _shop() -> Dictionary:
	var spot: Dictionary = world.landmark(ROLE)
	for c: Dictionary in world.shop_counters:
		if world.city_cfg.get("shops", {}).get(c["shop"], {}).get("role", "") == ROLE or c["shop"] == spot.get("name", ""):
			return c
	return {}


static func _place(id: String) -> int:
	var def: Dictionary = Content.weapons[id]
	return ORDER.find(def["class"]) * 100000 + int(def["economy"]["price"])


## One of each on a dark board behind the clerk: long guns above, then what is swung, the small things at the bottom.
func _fill_the_wall() -> void:
	var facade := Transform3D(Basis(Vector3.UP, shop["yaw"]), Vector3.ZERO)
	facade.origin = (shop["counter"] as Vector3) - facade.basis * Vector3(-0.3, 1.0, StreetKit.SHOP_COUNTER_Z + 0.25)
	var wall := Node3D.new()
	world.add_child(wall)
	wall.global_transform = facade * Transform3D(Basis(), Vector3(0, 0, StreetKit.SHOP_ROOM_DEPTH))
	wall.add_child(_seen_near(Content.build_model({"parts": [{"type": "rounded", "size": [3.3, 1.5, 0.05], "radius": 0.02, "offset": [0, 2.05, -0.03], "color": "dark", "material": "wood"}]})))
	var hung := {"long": 0, "melee": 0, "small": 0}
	for id in goods:
		if not Content.weapons.has(id):
			continue
		var model := _seen_near(WeaponInHand.model_of(id))
		var side := Basis(Vector3.UP, PI * 0.5)
		var row := String(Content.weapons[id]["carry"])
		if not hung.has(row):
			row = "small"
		var nth: int = hung[row]
		hung[row] = nth + 1
		var place := Vector3(-1.4 + 0.52 * nth, 1.56, -0.1)
		if row != "small":
			place = Vector3(-0.72 if nth % 2 == 0 else 0.92, (2.66 if row == "long" else 1.86) - 0.28 * floorf(nth / 2.0), -0.1)
		model.transform = Transform3D(side, place)
		wall.add_child(model)


static func _seen_near(model: Node3D) -> Node3D:
	for part in model.get_children():
		if part is GeometryInstance3D:
			part.visibility_range_end = 22.0
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return model


## A weapon on its side with its middle at `at`, its muzzle to the right of whoever buys.
static func lay(model: Node3D, at: Vector3) -> void:
	model.transform = Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.BACK, PI * 0.5), at)
	model.position.x += at.x - span(model).get_center().x


## What a model takes up, in the space of what it lies on.
static func span(model: Node3D) -> AABB:
	var out := AABB()
	for part in model.get_children():
		if part is GeometryInstance3D and not part.is_queued_for_deletion():
			var box: AABB = model.transform * (part.transform * part.get_aabb())
			out = out.merge(box) if out.has_surface() else box
	return out


# --- Trade -------------------------------------------------------------------------------

## Is the shop open, with its clerk behind the counter?
func open() -> bool:
	var till: Node3D = world._find_by_key("shop:%s" % shop["shop"])
	return till != null and till.visible and till._tended()


func _physics_process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or shop.is_empty():
		return
	_wait = LOOK_EVERY
	var far: float = world.player.global_position.distance_to(counter.global_position)
	if far < 12.0:
		_lay_out()
	if far < 3.0 and not _greeted and open() and world.player.vehicle == null:
		_greeted = true
		offer()
	elif far > 6.0:
		_greeted = false


func current() -> String:
	return goods[at % goods.size()]


## Which weight of armour one of the goods is (0: it is not armour).
static func tier_of(good: String) -> int:
	return int(good.get_slice(":", 1)) if good.begins_with("armour:") else 0


## Rounds, for a weapon you have; otherwise the thing itself.
func is_rounds(good: String) -> bool:
	return gunplay.has(good) and Content.weapons[good].has("ammo")


func price(good: String) -> int:
	if good == PARACHUTE:
		return Parachute.PRICE
	if tier_of(good) > 0:
		return tier_of(good) * TIER_PRICE
	var def: Dictionary = Content.weapons[good]
	if not is_rounds(good):
		return int(def["economy"]["price"])
	var known: float = world.systems["shooting_range"].rounds_cost(def["class"])
	return ceili(int(def["magazine"]) * PACK * int(ROUND[def["ammo"]]) * known)


func words(good: String) -> String:
	if good == PARACHUTE:
		return Content.t("parachute")
	if tier_of(good) > 0:
		return Content.t("armour_%d" % tier_of(good))
	var title := Content.display_name(Content.weapons[good])
	return Content.t("gun_rounds", [int(Content.weapons[good]["magazine"]) * PACK, title]) if is_rounds(good) else title


## The clerk says it.
func _says(text: String) -> void:
	var till: Node3D = world._find_by_key("shop:%s" % shop["shop"])
	GameState.say(Content.t("store_clerk"), text, till._server() if till else null)


func offer() -> void:
	_lay_out()
	_says(Content.t("vendor_offer", [words(current()), GameState.format_money(price(current()))]))


func next() -> void:
	at = (at + 1) % goods.size()
	offer()


## Is there any use in more of it?
func wanted(good: String) -> bool:
	if good == PARACHUTE:
		return not world.systems["parachute"].packed
	if tier_of(good) > 0:
		return GameState.armour < GameState.MAX_ARMOUR * tier_of(good) / TIERS
	var def: Dictionary = Content.weapons[good]
	if is_rounds(good):
		return int(gunplay.rounds.get(def["ammo"], 0)) < int(gunplay.MOST_ROUNDS[def["ammo"]])
	if def["carry"] == "thrown":
		return int(gunplay.rounds.get(good, 0)) < int(def["most"])
	return not gunplay.has(good)


func buy() -> bool:
	var good := current()
	if not wanted(good):
		_says(Content.t("gun_full"))
		return false
	if not GameState.try_spend(price(good)):
		_says(Content.t("vendor_short"))
		return false
	var line := "vendor_thanks"
	if tier_of(good) > 0:
		GameState.armour = GameState.MAX_ARMOUR * tier_of(good) / TIERS
		GameState.health_changed.emit(0.0)
	elif good == PARACHUTE:
		world.systems["parachute"].packed = true
	elif is_rounds(good):
		gunplay.add_rounds(Content.weapons[good]["ammo"], int(Content.weapons[good]["magazine"]) * PACK)
	elif not gunplay.take(good):
		line = "locker_sent"
		if not world.get_node("WeaponRack").send(good, int(Content.weapons[good].get("magazine", Content.weapons[good].get("comes", 1)))):
			line = "gun_full"
			GameState.earn(price(good))
	Audio.play_at("sounds/gun_reload.wav", counter.global_position, -8.0)
	_says(Content.t(line))
	return true


## The one in question on the counter, a vest standing up, a weapon on its side.
func _lay_out() -> void:
	var good := current()
	var shown := good if open() else ""
	if shown == _laid:
		return
	_laid = shown
	if _laid_out:
		_laid_out.free()
		_laid_out = null
	if shown == "":
		return
	if tier_of(good) > 0:
		_laid_out = _seen_near(Content.build_model(VEST))
		_laid_out.scale = Vector3.ONE * (0.8 + 0.06 * tier_of(good))
	elif good == PARACHUTE:
		_laid_out = _seen_near(Content.build_model(Parachute.PACK))
		_laid_out.position.y = 0.26
	else:
		_laid_out = _seen_near(WeaponInHand.model_of(good))
		lay(_laid_out, Vector3(0.0, 0.05, -0.05))
	_laid_out.position.x += GOODS
	counter.add_child(_laid_out)
