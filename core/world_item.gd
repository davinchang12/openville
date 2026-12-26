extends Node3D
## An item placed in the world. Its behaviour comes entirely from its JSON tags:
##   pickable    -> picked up into the player's hands (one thing at a time)
##   edible      -> eaten or drunk on the spot ("effects": {"energy": N})
##   vendor      -> sells the items in "vendor": {"sells": [...]}; the seller talks to you
##                  ("outdoors": true: not while it pours)
##   deliverable -> pays "deliverable": {"reward": N} when carried to a dropoff
##   dropoff     -> takes deliverables automatically when you walk up to it
##   wearable    -> (sold by a vendor) put on: "effects": {"outfit": {"shirt": colour}}
##   sleep       -> sleep until the hour in "effects": {"sleep_until": H}, which saves (a
##                  bed you use where it stands; a room a vendor sells you)
##   wardrobe    -> put on the next shirt you own (it only glows with more than one)
##   cash        -> money, pocketed on the spot: "cash": {"amount": N} (what is worth
##                  taking in someone else's home)
## There are no on-screen prompts: the nearest usable thing glows softly, and E uses it.
## New behaviours are added by teaching this script (or a new system) a new tag.

var item_id := ""
var def: Dictionary = {}
## Stable identity used by save files: "spawn:..." for region spawns, "dyn:N" for items the
## player dropped.
var key := ""
var respawn := false
var spawn_data: Dictionary = {}

const MissionMarker := preload("res://core/mission_marker.gd")
const DROPOFF_RADIUS := 2.0
## It is marked as a place of a mission is, in the green of the delivery app.
const DROPOFF_TINT := Color("38c172")
const LOOK_EVERY := 0.2

var _product_index := 0
var _time := 0.0
var _model: Node3D
var _greeted := false
## Who serves here, where someone does (a shop's clerk): while they are away from
## their place there is nobody to buy from.
var kept := false
var keeper: Node3D:
	set(who):
		keeper = who
		kept = true
## You are not served here any more (core/robbery.gd).
var barred := false


func setup(p_item_id: String, p_def: Dictionary, p_key: String) -> void:
	item_id = p_item_id
	def = p_def
	key = p_key
	add_to_group("world_item")
	if has_tag("pickable") or has_tag("vendor") or has_tag("sleep") or has_tag("wardrobe") or has_tag("cash"):
		add_to_group("interactable")
	_model = Content.build_model(def.get("model", {}))
	add_child(_model)
	if has_tag("dropoff"):
		var ring := MissionMarker.new()
		ring.name = "Ring"
		ring.tint(DROPOFF_TINT)
		ring.scale = Vector3(1.0, 0.6, 1.0)
		add_child(ring)
	if def.get("solid", false):
		var bounds: AABB = _model.get_meta("aabb")
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = bounds.size
		shape.shape = box
		shape.position = bounds.get_center()
		body.add_child(shape)
		add_child(body)
	if has_tag("dropoff") or has_tag("vendor"):
		var timer := Timer.new()
		timer.wait_time = LOOK_EVERY
		timer.autostart = true
		timer.timeout.connect(_look_who_comes)
		add_child(timer)


func _ready() -> void:
	set_process(def.get("animate", "") == "bob")


func _process(delta: float) -> void:
	_time += delta
	_model.position.y = sin(_time * 2.0) * 0.12
	_model.rotation.y += delta


func _look_who_comes() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null or player.get("vehicle") != null or not is_visible_in_tree():
		return
	var distance := Vector2(player.global_position.x - global_position.x, player.global_position.z - global_position.z).length()
	if has_tag("dropoff") and distance < DROPOFF_RADIUS and GameState.carrying_tag("deliverable"):
		deliver(player)
	if has_tag("vendor"):
		# The seller calls out when you walk up, like a real street vendor.
		if distance < 3.0 and not _greeted and _tended():
			_greeted = true
			_offer()
		elif distance > 6.0:
			_greeted = false


## Is whoever serves here at their place? (Nobody is kept at a street stall or a
## machine: those always serve. But one out in the street packs up while it pours.)
func _tended() -> bool:
	if def.get("vendor", {}).get("outdoors", false):
		var weather := get_tree().get_first_node_in_group("weather")
		if weather and weather.pours():
			return false
	return not barred and (not kept or (is_instance_valid(keeper) and keeper.state == "stand"))


func has_tag(tag: String) -> bool:
	return tag in def.get("tags", [])


func display_name() -> String:
	return Content.display_name(def)


# --- Interaction (called by the player) -------------------------------------------------

## Whether pressing E would do something right now (used to pick what glows).
func can_interact(_player: Node) -> bool:
	if not is_visible_in_tree():
		return false  # e.g. a shop's till outside opening hours
	if has_tag("vendor"):
		return not _products().is_empty() and _tended()
	if has_tag("wardrobe"):
		return GameState.wardrobe.size() > 1 or _more_to_wear()  # (one shirt: nothing to change into)
	if has_tag("cash"):
		return true
	if has_tag("sleep") and not has_tag("pickable"):
		return true  # (a motel room is pickable too: that is a vendor's, bought, not a bed)
	if has_tag("pickable"):
		return has_tag("edible") or GameState.carrying == ""
	return false


func interact(player: Node) -> void:
	if has_tag("vendor"):
		if _tended():
			_buy(player)
	elif has_tag("wardrobe"):
		if GameState.wardrobe.size() > 1:
			GameState.wear(next_shirt())
	elif has_tag("cash"):
		GameState.earn(int(def.get("cash", {}).get("amount", 0)))
		get_tree().get_first_node_in_group("world_root").remove_item(self)
	elif has_tag("sleep") and not has_tag("pickable"):
		get_tree().get_first_node_in_group("world_root").sleep_until(float(def["effects"]["sleep_until"]))
	elif has_tag("pickable"):
		if has_tag("edible"):
			_consume(def)
			get_tree().get_first_node_in_group("world_root").remove_item(self)
		elif GameState.carry(item_id):
			GameState.carrying_job = key == "job:parcel" or bool(get_meta("job_parcel", false))
			get_tree().get_first_node_in_group("world_root").remove_item(self)


func _more_to_wear() -> bool:
	var world := get_tree().get_first_node_in_group("world_root")
	return world != null and world.systems.has("clothes") and world.systems["clothes"].has_choice()


## The shirt after the one you have on, of the ones you own (none bought yet: the blue).
static func next_shirt() -> String:
	var worn := GameState.outfit if GameState.outfit != "" else "blue"
	return GameState.wardrobe[(GameState.wardrobe.find(worn) + 1) % GameState.wardrobe.size()]


## Ask the seller about the next thing they sell. At your wardrobe: all that is yours, on you.
func cycle() -> void:
	if has_tag("wardrobe") and _more_to_wear():
		get_tree().get_first_node_in_group("world_root").systems["indoors"].dress_at(self)
	if has_tag("vendor") and _products().size() > 0 and _tended():
		_product_index = (_product_index + 1) % _products().size()
		_offer()


func _speaker() -> String:
	var names = def.get("vendor", {}).get("speaker", {})
	if names is Dictionary and not names.is_empty():
		return String(names.get(Content.language, names.get("en", "")))
	return display_name()


## Whoever serves here, where that is somebody who can be seen.
func _server() -> Node3D:
	return keeper if is_instance_valid(keeper) else null


func _offer() -> void:
	var product: Dictionary = Content.items.get(_current_product(), {})
	if product.is_empty():
		return
	var price := _price_of(product)
	GameState.say(_speaker(), Content.t("vendor_offer", [Content.display_name(product), GameState.format_money(price)]), _server())


## What it costs you here: less where they are grateful to you (core/aftermath.gd).
func _price_of(product: Dictionary) -> int:
	var world := get_tree().get_first_node_in_group("world_root")
	var share: float = world.systems["aftermath"].share_of_price(key) if world and world.systems.has("aftermath") else 1.0
	return ceili(int(product.get("economy", {}).get("price", 0)) * share)


func _products() -> Array:
	return def.get("vendor", {}).get("sells", [])


func _current_product() -> String:
	var products := _products()
	if products.is_empty():
		return ""
	return String(products[_product_index % products.size()])


func _buy(_player: Node) -> void:
	var product_id := _current_product()
	var product: Dictionary = Content.items.get(product_id, {})
	if product.is_empty():
		return
	var price := _price_of(product)
	var edible: bool = "edible" in product.get("tags", [])
	var wearable: bool = "wearable" in product.get("tags", [])
	var sleep: bool = "sleep" in product.get("tags", [])
	if not edible and not wearable and not sleep and GameState.carrying != "":
		return  # Hands are full.
	if not GameState.try_spend(price):
		GameState.say(_speaker(), Content.t("vendor_short"), _server())
		return
	GameState.say(_speaker(), Content.t("vendor_thanks"), _server())
	if edible:
		_consume(product)
	elif wearable:
		GameState.wear(String(product["effects"]["outfit"]["shirt"]))
	elif sleep:
		get_tree().get_first_node_in_group("world_root").sleep_until(float(product["effects"]["sleep_until"]))
	else:
		GameState.carry(product_id)


## Eaten or drunk: energy, and health with it (half as much, unless it says otherwise),
## which past the half does not come back by itself (core/player.gd).
func _consume(food: Dictionary) -> void:
	var effects: Dictionary = food.get("effects", {})
	GameState.restore_energy(float(effects.get("energy", 0)))
	GameState.heal(float(effects.get("health", float(effects.get("energy", 0)) * 0.5)))


func deliver(_player: Node) -> void:
	if not GameState.carrying_tag("deliverable"):
		return
	var is_job_dropoff := bool(get_meta("job", false))
	# A job parcel only goes to its job's drop-off, and job drop-offs only take that parcel.
	if is_job_dropoff != GameState.carrying_job:
		return
	var delivered: Dictionary = Content.items.get(GameState.put_down(), {})
	if is_job_dropoff:
		var jobs: Node = get_tree().get_first_node_in_group("world_root").jobs
		GameState.earn(jobs.complete())
	else:
		GameState.earn(int(delivered.get("deliverable", {}).get("reward", 0)))
