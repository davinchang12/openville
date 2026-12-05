extends Node3D
## An item placed in the world. Its behaviour comes entirely from its JSON tags:
##   pickable    -> can be put in the inventory
##   edible      -> restores energy when used ("effects": {"energy": N})
##   vendor      -> sells the items listed in "vendor": {"sells": [...]}
##   deliverable -> can be handed in at a dropoff for "deliverable": {"reward": N}
##   dropoff     -> accepts deliverables
## New behaviours are added by teaching this script (or a new system) a new tag.

var item_id := ""
var def: Dictionary = {}
## Stable identity used by save files: "spawn:N" for region spawns, "dyn:N" for items the
## player dropped.
var key := ""
var respawn := false
var spawn_data: Dictionary = {}

var _product_index := 0
var _time := 0.0
var _model: Node3D


func setup(p_item_id: String, p_def: Dictionary, p_key: String) -> void:
	item_id = p_item_id
	def = p_def
	key = p_key
	add_to_group("world_item")
	if has_tag("pickable") or has_tag("vendor") or has_tag("dropoff"):
		add_to_group("interactable")
	_model = Content.build_model(def.get("model", {}))
	add_child(_model)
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
	set_process(def.get("animate", "") == "bob")


func _process(delta: float) -> void:
	_time += delta
	_model.position.y = sin(_time * 2.0) * 0.12
	_model.rotation.y += delta


func has_tag(tag: String) -> bool:
	return tag in def.get("tags", [])


func display_name() -> String:
	return Content.display_name(def)


# --- Interaction (called by the player) -------------------------------------------------

func get_prompt(_player: Node) -> String:
	if has_tag("vendor"):
		var product: Dictionary = Content.items.get(_current_product(), {})
		if product.is_empty():
			return ""
		var price := int(product.get("economy", {}).get("price", 0))
		var text := "[E] " + Content.t("buy", [Content.display_name(product), GameState.format_money(price)])
		if _products().size() > 1:
			text += "    [Q] " + Content.t("next_product")
		return text
	if has_tag("dropoff"):
		if GameState.find_slot_with_tag("deliverable") >= 0:
			return "[E] " + Content.t("deliver")
		return Content.t("dropoff_hint", [display_name()])
	if has_tag("pickable"):
		return "[E] " + Content.t("pick_up", [display_name()])
	return ""


func interact(_player: Node) -> void:
	if has_tag("vendor"):
		_buy()
	elif has_tag("dropoff"):
		_accept_delivery()
	elif has_tag("pickable"):
		if GameState.add_item(item_id):
			get_tree().get_first_node_in_group("world_root").remove_item(self)


func cycle() -> void:
	if has_tag("vendor") and _products().size() > 0:
		_product_index = (_product_index + 1) % _products().size()


func _products() -> Array:
	return def.get("vendor", {}).get("sells", [])


func _current_product() -> String:
	var products := _products()
	if products.is_empty():
		return ""
	return String(products[_product_index % products.size()])


func _buy() -> void:
	var product_id := _current_product()
	var product: Dictionary = Content.items.get(product_id, {})
	if product.is_empty():
		return
	var price := int(product.get("economy", {}).get("price", 0))
	if GameState.inventory.size() >= GameState.INVENTORY_SIZE:
		GameState.notify(Content.t("inventory_full"))
	elif not GameState.try_spend(price):
		GameState.notify(Content.t("not_enough_money"))
	else:
		GameState.add_item(product_id)
		GameState.notify(Content.t("bought", [Content.display_name(product)]))


func _accept_delivery() -> void:
	var slot := GameState.find_slot_with_tag("deliverable")
	if slot < 0:
		return
	var delivered: Dictionary = Content.items.get(GameState.remove_slot(slot), {})
	var reward := int(delivered.get("deliverable", {}).get("reward", 0))
	GameState.earn(reward)
	GameState.notify(Content.t("delivered", [GameState.format_money(reward)]))
