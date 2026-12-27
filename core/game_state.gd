extends Node
## Autoload "GameState": the player's own progress (money, energy, what they carry) and the save file.
##
## Money is stored in credits; every region currently shows them as US dollars (1 credit = $1).
## Regions could convert to another currency through their "currency" settings.

## Something illegal happened: kind ("assault", ...), where, and who did it (a node).
signal crime(kind: String, where: Vector3, by: Node)
## The player was hurt (amount > 0) or healed.
signal health_changed(amount: float)
signal changed
## Something someone says, shown as a subtitle (speaker can be empty).
signal subtitle(speaker: String, text: String)
## Money went up or down by this many credits.
signal money_changed(delta: int)
## You were taken away from whatever you were at: "wasted" or "busted".
signal taken_out(how: String)
## A small system notice (game saved, ...), shown briefly in a corner.
signal notice(text: String)

const SaveFile := preload("res://core/save_file.gd")
const MAX_ENERGY := 100.0
const MAX_HEALTH := 100.0
const MAX_ARMOUR := 100.0

var region_id := ""
## Which of those one can play you are now, by their id (core/leads.gd). "" where a region has
## nobody in particular.
var who := ""
var money := 0
var energy := MAX_ENERGY
var carrying := ""
## True when what the player carries is the parcel of their current phone job.
var carrying_job := false
## Shirt colour the player bought (a palette name), "" for the default.
var outfit := ""
## The colour of a jacket worn over it, "" for none (core/clothes.gd).
var over := ""
## The colour of the hat on your head, "" for none.
var hat := ""
## Every shirt the player owns (palette names): the blue they start in and each one they
## have worn since. The wardrobe at home goes through them.
var wardrobe: Array[String] = ["blue"]
## The player's health; at zero they are "wasted" (see the world's wasted()).
var health := MAX_HEALTH
## What body armour is left of (core/gunplay.gd keeps it in the save): it takes blows and
## shots before you do.
var armour := 0.0
## The file this game is saved to: its slot (core/saving.gd). (The tests point it at one of
## their own: a run never writes over the player's slot, and two runs at once do not read
## each other's.)
var save_path := SaveFile.path(1)


func region() -> Dictionary:
	return Content.regions.get(region_id, {})


func reset_for_region() -> void:
	money = int(region().get("start_money", 300))
	energy = MAX_ENERGY
	health = MAX_HEALTH
	armour = 0.0
	carrying = ""
	carrying_job = false
	outfit = ""
	over = ""
	hat = ""
	wardrobe = ["blue"]
	changed.emit()


## `who`: whoever says it, if they stand there (somebody of the street, core/person.gd, or only
## a body, core/humanoid.gd): they speak to you, and you look at each other.
func say(speaker: String, text: String, who: Node3D = null) -> void:
	subtitle.emit(speaker, text)
	var you: Node3D = get_tree().get_first_node_in_group("player") if who else null
	if you:
		var seconds := 1.0 + text.length() * 0.05
		(who if who.has_method("speak") else who._body).speak(seconds, you, text)
		you.body().watch(who, seconds + 1.0)


func notify(text: String) -> void:
	notice.emit(text)


## What anyone sees you in: the colour of whatever is outermost.
func seen_in() -> String:
	return over if over != "" else (outfit if outfit != "" else "blue")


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


# --- Health and crime -----------------------------------------------------------------

## Damage to the player; reaching zero ends with being wasted.
func hurt(amount: float) -> void:
	var you := get_tree().get_first_node_in_group("player")
	if health <= 0.0 or (you and you.get("away")):
		return
	health = maxf(0.0, health - amount)
	health_changed.emit(-amount)
	if health <= 0.0:
		var world := get_tree().get_first_node_in_group("world_root")
		if world and world.has_method("wasted"):
			world.wasted()


## What of a blow of `amount` the armour lets through, the armour the worse for it.
func wear_down(amount: float) -> float:
	var taken := minf(armour, amount)
	armour -= taken
	if taken > 0.0:
		health_changed.emit(-taken)
	return amount - taken


func heal(amount: float) -> void:
	health = minf(MAX_HEALTH, health + amount)
	health_changed.emit(amount)


func report_crime(kind: String, where: Vector3, by: Node) -> void:
	crime.emit(kind, where, by)



# --- Save file --------------------------------------------------------------------------

func stats_to_dict() -> Dictionary:
	return {"money": money, "energy": energy, "health": health, "carrying": carrying, "outfit": outfit, "wardrobe": wardrobe.duplicate()}


## Put on new clothes (and keep them: a shirt you have worn is in your wardrobe).
func wear(shirt_color: String) -> void:
	outfit = shirt_color
	if shirt_color != "" and not wardrobe.has(shirt_color):
		wardrobe.append(shirt_color)
	changed.emit()


func stats_from_dict(data: Dictionary) -> void:
	money = int(data.get("money", money))
	energy = float(data.get("energy", MAX_ENERGY))
	health = clampf(float(data.get("health", MAX_HEALTH)), 1.0, MAX_HEALTH)
	var held := String(data.get("carrying", ""))
	carrying = held if Content.items.has(held) else ""
	outfit = String(data.get("outfit", ""))
	# (A save from before the wardrobe: the blue, and the shirt it had on.)
	var shirts: Array = data.get("wardrobe", ["blue"] + ([outfit] if outfit not in ["", "blue"] else []))
	wardrobe.clear()
	for shirt in shirts:
		if not wardrobe.has(String(shirt)):
			wardrobe.append(String(shirt))
	if wardrobe.is_empty():
		wardrobe.append("blue")
	changed.emit()


func write_save(data: Dictionary) -> bool:
	return SaveFile.write(save_path, data)


## {} when there is none that can be played.
func read_save() -> Dictionary:
	return SaveFile.read(save_path)["data"]


func has_save() -> bool:
	return SaveFile.exists(save_path)
