extends RefCounted
## What the player has chosen for themselves: the language, how loud, how fast they look
## about, their own keys. One file, apart from the saves: it belongs to the device, not to a
## game. ROWS is all there is to choose, and the menu's pages are drawn from it
## (core/menu.gd); who uses a choice asks for it when they need it (`value`).

## kind  choice (one of `of`), level (`from` to `to`, in steps of `step`), toggle
## text  what it is called is "set_<key>" in content/ui/strings.json, a choice's own names
##       are "<key>_<name>"
const ROWS: Array[Dictionary] = [
	{"key": "language", "page": "game", "kind": "choice", "default": "auto"},  # (of: every language there is)
	{"key": "quality", "page": "game", "kind": "choice", "default": "auto", "of": ["auto", "least", "phone", "browser", "laptop", "full"]},
	{"key": "touch_size", "page": "game", "kind": "level", "default": 1.0, "from": 0.8, "to": 1.4, "step": 0.1, "touch": true},
	{"key": "master", "page": "sound", "kind": "level", "default": 1.0, "from": 0.0, "to": 1.0, "step": 0.1, "bus": "Master"},
	{"key": "effects", "page": "sound", "kind": "level", "default": 1.0, "from": 0.0, "to": 1.0, "step": 0.1, "bus": "Effects"},
	{"key": "music", "page": "sound", "kind": "level", "default": 1.0, "from": 0.0, "to": 1.0, "step": 0.1, "bus": "Music"},
	{"key": "voices", "page": "sound", "kind": "level", "default": 1.0, "from": 0.0, "to": 1.0, "step": 0.1, "bus": "Voices"},
	{"key": "look_speed", "page": "controls", "kind": "level", "default": 1.0, "from": 0.2, "to": 2.0, "step": 0.1},
	{"key": "look_invert", "page": "controls", "kind": "toggle", "default": false},
]
const PAGES := ["game", "sound", "controls"]

## Where it is kept. (The tests point it at a file of their own.)
static var path := "user://settings.cfg"
static var _file: ConfigFile


## A choice, or its default where none was made (or what is kept makes no sense).
static func value(key: String) -> Variant:
	var row := row_of(key)
	return fitting(row, read("choices", key, row["default"]))


static func row_of(key: String) -> Dictionary:
	for row in ROWS:
		if row["key"] == key:
			return row
	return {}


## What there is to pick from in a "choice".
static func options(row: Dictionary) -> Array:
	return ["auto"] + Content.languages() if row["key"] == "language" else row["of"]


static func fitting(row: Dictionary, wanted: Variant) -> Variant:
	match row["kind"]:
		"choice":
			return wanted if wanted is String and options(row).has(wanted) else row["default"]
		"toggle":
			return wanted if wanted is bool else row["default"]
	return snappedf(clampf(float(wanted), row["from"], row["to"]), row["step"]) if wanted is float or wanted is int else row["default"]


static func choose(key: String, to: Variant) -> void:
	keep("choices", key, fitting(row_of(key), to))
	apply()


## What the engine itself has to be told: how loud each kind of sound is, and the language.
## (How much is drawn is told to core/quality.gd by whoever has a world.)
static func apply() -> void:
	for row in ROWS:
		if row.has("bus"):
			var loud: float = value(row["key"])
			var bus := _bus(row["bus"])
			AudioServer.set_bus_mute(bus, loud <= 0.0)
			# (Squared: halfway along sounds half as loud.)
			AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(loud * loud, 0.0001)))
	Content.speak(value("language"))


## Kinds of sound have a bus each, made here: "Effects", "Music" and "Voices", into Master.
static func _bus(name: String) -> int:
	var at := AudioServer.get_bus_index(name)
	if at < 0:
		at = AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(at, name)
		AudioServer.set_bus_send(at, "Master")
	return at


## Turning the camera by this much, at the speed and the way round the player likes it.
static func look(by: Vector2) -> Vector2:
	var speed: float = value("look_speed")
	return Vector2(by.x, -by.y if value("look_invert") else by.y) * speed


# --- The file -----------------------------------------------------------------------------

static func read(section: String, key: String, otherwise: Variant) -> Variant:
	if _file == null:
		_file = ConfigFile.new()
		_file.load(path)  # (none yet, or not to be read: everything is as it comes)
	return _file.get_value(section, key) if _file.has_section_key(section, key) else otherwise


static func keep(section: String, key: String, to: Variant) -> void:
	read(section, key, null)
	_file.set_value(section, key, to)
	_file.save(path)


## Everything in a section is as it comes again.
static func forget(section: String) -> void:
	read(section, "", null)
	if _file.has_section(section):
		_file.erase_section(section)
		_file.save(path)


## Reads the file anew (it is another one, or gone).
static func again() -> void:
	_file = null
