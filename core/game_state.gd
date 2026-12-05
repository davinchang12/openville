extends Node
## Autoload "GameState": the player's own progress (money, energy, inventory) and the save file.
##
## Money is stored in neutral "credits" (1 credit ≈ 1 US cent). Each region converts
## credits to its own currency for display, so base items can be priced once for the world.

signal changed
signal toast(text: String)

const SAVE_DIR := "user://saves"
const SAVE_PATH := "user://saves/slot1.json"
const SAVE_VERSION := 1
const INVENTORY_SIZE := 6
const MAX_ENERGY := 100.0

var region_id := ""
var money := 0
var energy := MAX_ENERGY
var inventory: Array[String] = []
var selected_slot := 0


func region() -> Dictionary:
	return Content.regions.get(region_id, {})


func reset_for_region() -> void:
	money = int(region().get("start_money", 300))
	energy = MAX_ENERGY
	inventory.clear()
	selected_slot = 0
	changed.emit()


func notify(text: String) -> void:
	toast.emit(text)


# --- Money ------------------------------------------------------------------------------

func format_money(credits: int) -> String:
	var currency: Dictionary = region().get("currency", {})
	var value := float(credits) * float(currency.get("credit_value", 1.0))
	var round_to := float(currency.get("round_to", 1.0))
	if round_to > 0.0:
		value = roundf(value / round_to) * round_to
	var digits := str(int(absf(value)))
	var separator := String(currency.get("thousands_sep", ","))
	var grouped := ""
	for i in digits.length():
		if i > 0 and (digits.length() - i) % 3 == 0:
			grouped += separator
		grouped += digits[i]
	var sign_text := "-" if value < 0.0 else ""
	return "%s%s %s" % [sign_text, String(currency.get("symbol", "¤")), grouped]


func try_spend(credits: int) -> bool:
	if money < credits:
		return false
	money -= credits
	changed.emit()
	return true


func earn(credits: int) -> void:
	money += credits
	changed.emit()


# --- Energy -----------------------------------------------------------------------------

func drain_energy(amount: float) -> void:
	energy = maxf(0.0, energy - amount)
	changed.emit()


func restore_energy(amount: float) -> void:
	energy = minf(MAX_ENERGY, energy + amount)
	changed.emit()


# --- Inventory --------------------------------------------------------------------------

func add_item(item_id: String) -> bool:
	if inventory.size() >= INVENTORY_SIZE:
		notify(Content.t("inventory_full"))
		return false
	inventory.append(item_id)
	changed.emit()
	return true


func remove_slot(index: int) -> String:
	if index < 0 or index >= inventory.size():
		return ""
	var item_id := inventory[index]
	inventory.remove_at(index)
	selected_slot = clampi(selected_slot, 0, maxi(0, inventory.size() - 1))
	changed.emit()
	return item_id


## Index of the first inventory item carrying a tag, or -1.
func find_slot_with_tag(tag: String) -> int:
	for i in inventory.size():
		var def: Dictionary = Content.items.get(inventory[i], {})
		if tag in def.get("tags", []):
			return i
	return -1


func select_slot(index: int) -> void:
	selected_slot = clampi(index, 0, INVENTORY_SIZE - 1)
	changed.emit()


# --- Save file --------------------------------------------------------------------------

func stats_to_dict() -> Dictionary:
	return {"money": money, "energy": energy, "inventory": inventory.duplicate(), "selected_slot": selected_slot}


func stats_from_dict(data: Dictionary) -> void:
	money = int(data.get("money", money))
	energy = float(data.get("energy", MAX_ENERGY))
	inventory.clear()
	for item_id in data.get("inventory", []):
		if Content.items.has(String(item_id)):
			inventory.append(String(item_id))
	selected_slot = clampi(int(data.get("selected_slot", 0)), 0, INVENTORY_SIZE - 1)
	changed.emit()


func write_save(data: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_error("Could not write save: %s" % error_string(FileAccess.get_open_error()))
		return false
	file.store_string(JSON.stringify(data, "\t"))
	return true


func read_save() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if data is Dictionary:
		return data
	return {}


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)
