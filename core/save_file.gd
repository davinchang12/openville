extends RefCounted
## One saved game as a file: written so that a crash halfway leaves the last good one, read
## so that whatever is in it can do the game no harm.
##
## A save is a Dictionary (what is in it: build_save_data() in core/main.gd). Reading one
## brings it up to date first, a version at a time (`upgraded`), and then keeps only what
## has the shape it should (SHAPE). What cannot be a save at all is "broken", and what a
## newer game wrote is "newer": both stay where they are, and are not played.

const VERSION := 2

## The file and the picture beside it, by its number; 0 is the one the game keeps by itself.
const SLOTS := 8
const AUTO := 0
static var folder := "user://saves"


static func path(slot: int) -> String:
	return "%s/%s.json" % [folder, "auto" if slot == AUTO else "slot%d" % slot]


## What each part of a save has to be like. A value stands for its kind (0.0 any number,
## Vector3.ZERO three of them); [x] is a list of such, {"*": x} one for each name, {} any
## Dictionary, and "!" lists what it is worth nothing without. What is not named here is let
## through: a part of the game added since.
const VEHICLE := {"!": ["pos"], "pos": Vector3.ZERO, "rot": 0.0, "fuel": 0.0, "health": 0.0, "vehicle": "", "paint": "", "sunk": true, "window_broken": true}
const SHAPE := {
	"!": ["region", "player"],
	"region": "", "saved_at": "", "time_of_day": 0.0, "day": 0.0, "waypoint": [0.0],
	"player": {"!": ["pos"], "pos": Vector3.ZERO, "rot": 0.0, "in": ""},
	"stats": {"money": 0.0, "energy": 0.0, "health": 0.0, "carrying": "", "outfit": "", "wardrobe": [""]},
	"world": {"removed": [""], "added": [{"!": ["item", "pos"], "item": "", "pos": Vector3.ZERO, "rot": 0.0}], "vehicles": {"*": VEHICLE}},
	"job": {"!": ["from", "to", "reward", "pickup", "dropoff"], "from": "", "to": "", "reward": 0.0, "distance": 0.0,
		"pickup": Vector3.ZERO, "dropoff": Vector3.ZERO, "carried": true, "parcel": [0.0]},
	"wanted": {"stars": 0.0, "heat": 0.0, "seen_at": Vector3.ZERO, "looks": {"shirt": "", "ride": "", "paint": "", "going": ""}},
	"systems": {"*": {}},
}


## {"state": "empty", "fine", "broken" or "newer", "data": the save, if it is fine}
static func read(from: String) -> Dictionary:
	var state := "empty"
	for file: String in [from, from + ".old"]:  # (the one before: the last write was cut short)
		if not FileAccess.file_exists(file):
			continue
		var json := JSON.new()
		if json.parse(FileAccess.get_file_as_string(file)) != OK or not json.data is Dictionary:
			state = "broken"
			continue
		var data: Dictionary = json.data
		if not is_number(data.get("version")):
			state = "broken"
			continue
		if int(data["version"]) > VERSION:
			return {"state": "newer", "data": {}}
		var kept: Variant = fitting(upgraded(data), SHAPE)
		if kept != null:
			return {"state": "fine", "data": kept}
		state = "broken"
	return {"state": state, "data": {}}


## Written beside it first, and put in its place whole. The one before stays as ".old".
static func write(to: String, data: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(to.get_base_dir())
	var file := FileAccess.open(to + ".new", FileAccess.WRITE)
	if file == null:
		push_error("Could not write save: %s" % error_string(FileAccess.get_open_error()))
		return false
	var written := file.store_string(JSON.stringify(data, "\t"))
	file.close()
	if not written:
		return false  # (no room left)
	if FileAccess.file_exists(to):
		DirAccess.rename_absolute(to, to + ".old")
	return DirAccess.rename_absolute(to + ".new", to) == OK


static func exists(at: String) -> bool:
	return FileAccess.file_exists(at) or FileAccess.file_exists(at + ".old")


static func remove(at: String) -> void:
	for file: String in [at, at + ".old", picture(at)]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)


static func picture(of: String) -> String:
	return of.get_basename() + ".jpg"


# --- An older save ------------------------------------------------------------------------

## One line for each version there has been: what the next one does differently.
static func upgraded(data: Dictionary) -> Dictionary:
	var out := data.duplicate(true)
	if int(out["version"]) < 2:
		_from_1(out)
	out["version"] = VERSION
	return out


## Version 1 knew what lay about in a region by its place in the region's list, "spawn:6".
## These are those lists as they were.
const LISTED_IN_1 := {
	"bayport": ["bayport.hotdog_cart@7.6,16.0", "bayport.coffee_kiosk@44.3,30.0", "base.bench@7.4,30.0", "base.parcel_box@7.5,36.0", "base.parcel_box@8.2,37.0",
		"base.parcel_box@7.5,38.0", "base.water_bottle@7.2,30.2", "base.delivery_point@59.5,80.0", "base.delivery_point@111.5,30.0", "base.bench@59.4,70.0"],
	"jakarta": ["jakarta.gerobak_bakso@7.6,16.0", "jakarta.warung_kopi@44.3,30.0", "base.bench@7.4,30.0", "base.parcel_box@7.5,36.0", "base.parcel_box@8.2,37.0",
		"base.parcel_box@7.5,38.0", "base.water_bottle@7.2,30.2", "base.delivery_point@59.5,80.0", "base.delivery_point@111.5,30.0", "base.bench@59.4,70.0"],
}


static func _from_1(data: Dictionary) -> void:
	var world: Variant = data.get("world")
	if not world is Dictionary or not world.get("removed") is Array:
		return
	var listed: Array = LISTED_IN_1.get(str(data.get("region")), [])
	world["removed"] = world["removed"].map(func(key: Variant) -> Variant:
		var at := str(key).trim_prefix("spawn:")
		return "spawn:" + listed[at.to_int()] if str(key).begins_with("spawn:") and at.is_valid_int() and at.to_int() >= 0 and at.to_int() < listed.size() else key)


# --- What may come in ---------------------------------------------------------------------

## `value` with everything in it that has not the shape it should left out; null if it is
## itself not what it should be.
static func fitting(value: Variant, shape: Variant) -> Variant:
	if shape is Dictionary:
		return _fitting_names(value, shape) if value is Dictionary else null
	if shape is Array:
		if not value is Array:
			return null
		return value.map(func(one: Variant) -> Variant: return fitting(one, shape[0])).filter(func(one: Variant) -> bool: return one != null)
	if shape is Vector3:
		return value if value is Array and value.size() == 3 and value.all(is_number) else null
	if shape is float:
		return value if is_number(value) else null
	return value if typeof(value) == typeof(shape) else null


static func _fitting_names(value: Dictionary, shape: Dictionary) -> Variant:
	var out := {}
	for name: Variant in value:
		var wanted: Variant = shape.get(name, shape.get("*"))
		var kept: Variant = value[name] if wanted == null else fitting(value[name], wanted)
		if kept != null:
			out[name] = kept
	for must: String in shape.get("!", []):
		if not out.has(must):
			return null
	return out


static func is_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))
