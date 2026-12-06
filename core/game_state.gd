extends Node
## Autoload "GameState": the player's own progress (money, energy, what they carry) and the save file.
##
## Money is stored in credits; every region currently shows them as US dollars (1 credit = $1).
## Regions could convert to another currency through their "currency" settings.

signal changed
## Something someone says, shown as a subtitle (speaker can be empty).
signal subtitle(speaker: String, text: String)
## Money went up or down by this many credits.
signal money_changed(delta: int)
## A small system notice (game saved, ...), shown briefly in a corner.
signal notice(text: String)

const SAVE_DIR := "user://saves"
const SAVE_PATH := "user://saves/slot1.json"
const SAVE_VERSION := 1
const MAX_ENERGY := 100.0

var region_id := ""
var money := 0
var energy := MAX_ENERGY
var carrying := ""
## True when what the player carries is the parcel of their current phone job.
var carrying_job := false
## Shirt colour the player bought (a palette name), "" for the default.
var outfit := ""


func region() -> Dictionary:
	return Content.regions.get(region_id, {})


func reset_for_region() -> void:
	money = int(region().get("start_money", 300))
	energy = MAX_ENERGY
	carrying = ""
	carrying_job = false
	changed.emit()


func say(speaker: String, text: String) -> void:
	subtitle.emit(speaker, text)


func notify(text: String) -> void:
	notice.emit(text)


# --- Money ------------------------------------------------------------------------------

func format_money(credits: int) -> String:
	var currency: Dictionary = region().get("currency", {"symbol": "$", "credit_value": 1, "thousands_sep": ","})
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
	var space := " " if bool(currency.get("space", false)) else ""
	return "%s%s%s%s" % [sign_text, String(currency.get("symbol", "$")), space, grouped]


func try_spend(credits: int) -> bool:
	if money < credits:
		return false
	money -= credits
	changed.emit()
	money_changed.emit(-credits)
	return true


func earn(credits: int) -> void:
	money += credits
	changed.emit()
	money_changed.emit(credits)


# --- Energy -----------------------------------------------------------------------------

func drain_energy(amount: float) -> void:
	energy = maxf(0.0, energy - amount)
	changed.emit()


func restore_energy(amount: float) -> void:
	energy = minf(MAX_ENERGY, energy + amount)
	changed.emit()


# --- Carrying ---------------------------------------------------------------------------
# Like in big open-world games there is no inventory screen: the player carries at most one
# thing in their hands, visible on the character. Food and drinks are consumed on the spot.

func carry(item_id: String) -> bool:
	if carrying != "":
		return false
	carrying = item_id
	changed.emit()
	return true


func put_down() -> String:
	var item_id := carrying
	carrying = ""
	carrying_job = false
	changed.emit()
	return item_id


func carrying_tag(tag: String) -> bool:
	return carrying != "" and tag in Content.items.get(carrying, {}).get("tags", [])


# --- Save file --------------------------------------------------------------------------

func stats_to_dict() -> Dictionary:
	return {"money": money, "energy": energy, "carrying": carrying, "outfit": outfit}


## Put on new clothes.
func wear(shirt_color: String) -> void:
	outfit = shirt_color
	changed.emit()


func stats_from_dict(data: Dictionary) -> void:
	money = int(data.get("money", money))
	energy = float(data.get("energy", MAX_ENERGY))
	var held := String(data.get("carrying", ""))
	carrying = held if Content.items.has(held) else ""
	outfit = String(data.get("outfit", ""))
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
