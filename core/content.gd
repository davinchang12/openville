extends Node
## Autoload "Content": loads every piece of data-driven content from res://content.
##
## Nothing here knows about specific items. Items, vehicles, regions, colors and UI text
## are all plain JSON files, so contributors can extend the world without touching code.

const CONTENT_ROOT := "res://content"
## The group (and the note on each of them) of what is written in the player's language.
const SIGNS := &"written_words"

var palette: Dictionary = {}    # color name -> Color
var items: Dictionary = {}      # item id -> definition
var vehicles: Dictionary = {}   # vehicle id -> definition
var workshop: Dictionary = {}   # what a workshop fits: slot -> its steps (core/vehicle_fittings.gd)
var weapons: Dictionary = {}    # weapon id -> definition
var regions: Dictionary = {}    # region id -> definition
var people: Dictionary = {}     # person id -> someone with a name (the missions' cast)
var missions: Dictionary = {}   # mission id -> definition (docs/missions.md)
var businesses: Dictionary = {} # business id -> definition
var companies: Dictionary = {}  # company id -> definition (what the market trades in)
var interiors: Dictionary = {}  # interior id -> what stands in a hall
var strings: Dictionary = {}    # language -> { key -> text }
var language := "en"
var errors: PackedStringArray = []
var _kinds: Dictionary = {}     # [folder, region] -> what `kinds` found there


func _ready() -> void:
	load_all()
	speak("auto")


func load_all() -> void:
	palette.clear()
	items.clear()
	vehicles.clear()
	for kept: Dictionary in [weapons, regions, people, missions, businesses, companies, interiors]:
		kept.clear()
	strings.clear()
	_kinds.clear()
	errors.clear()

	var raw_palette = _read_json(CONTENT_ROOT + "/palette.json")
	if raw_palette is Dictionary:
		for key in raw_palette:
			if not String(key).begins_with("_"):
				palette[key] = Color.html(String(raw_palette[key]))

	# (A file for each part of the game that has much to say: together they are one table.)
	for file_name in DirAccess.get_files_at(CONTENT_ROOT + "/ui"):
		var table = _read_json(CONTENT_ROOT + "/ui/" + file_name) if file_name.ends_with(".json") else null
		if table is Dictionary:
			for tongue: String in table:
				if table[tongue] is Dictionary:
					strings[tongue] = (strings.get(tongue, {}) as Dictionary).merged(table[tongue])

	var raw_workshop = _read_json(CONTENT_ROOT + "/base/workshop.json")
	workshop = raw_workshop if raw_workshop is Dictionary else {}
	workshop.erase("_about")

	_load_definitions(CONTENT_ROOT + "/base/items", "base", items)
	_load_definitions(CONTENT_ROOT + "/base/vehicles", "base", vehicles)
	_load_definitions(CONTENT_ROOT + "/base/weapons", "base", weapons)

	var regions_dir := DirAccess.open(CONTENT_ROOT + "/regions")
	if regions_dir:
		for region_id in regions_dir.get_directories():
			var region_path := CONTENT_ROOT + "/regions/" + region_id
			var region = _read_json(region_path + "/region.json")
			if region is Dictionary:
				regions[region_id] = region
			else:
				errors.append("Region '%s' has no valid region.json" % region_id)
			_load_definitions(region_path + "/items", region_id, items)
			_load_definitions(region_path + "/vehicles", region_id, vehicles)
			_load_definitions(region_path + "/weapons", region_id, weapons)
			_load_definitions(region_path + "/people", region_id, people)
			_load_definitions(region_path + "/missions", region_id, missions)
			_load_definitions(region_path + "/businesses", region_id, businesses)
			_load_definitions(region_path + "/companies", region_id, companies)
			_load_definitions(region_path + "/interiors", region_id, interiors)

	for message in errors:
		push_warning("[content] " + message)
	print("[content] %d items, %d vehicles, %d regions, %d colors" % [items.size(), vehicles.size(), regions.size(), palette.size()])


## Every definition of one more kind of thing, by id: what content/base/<folder> has and
## what the region being played adds in a folder of the same name. Read the first time
## somebody asks.
func kinds(folder: String) -> Dictionary:
	var key := [folder, GameState.region_id]
	if not _kinds.has(key):
		var found := {}
		_load_definitions(CONTENT_ROOT + "/base/" + folder, "base", found)
		_load_definitions(CONTENT_ROOT + "/regions/%s/%s" % [GameState.region_id, folder], GameState.region_id, found)
		_kinds[key] = found
	return _kinds[key]


func _load_definitions(path: String, id_prefix: String, target: Dictionary) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for file_name in dir.get_files():
		if not file_name.ends_with(".json"):
			continue
		var def = _read_json(path + "/" + file_name)
		if not def is Dictionary:
			continue
		var id := String(def.get("id", ""))
		if not id.begins_with(id_prefix + "."):
			errors.append("%s/%s: id '%s' must start with '%s.'" % [path, file_name, id, id_prefix])
			continue
		if target.has(id):
			errors.append("Duplicate id '%s' in %s" % [id, path])
			continue
		target[id] = def


func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK:
		errors.append("%s: JSON error on line %d: %s" % [path, parser.get_error_line(), parser.get_error_message()])
		return null
	return parser.data


# --- Text -------------------------------------------------------------------------------

## Returns a definition's name in the player's language, falling back to English.
func display_name(def: Dictionary) -> String:
	var names = def.get("name", {})
	return words(names) if names is Dictionary and names.has("en") else String(def.get("id", "?"))


## What a definition says, {"en": ..., "id": ...}, in the player's language, falling back
## to English.
func words(said: Dictionary) -> String:
	return String(said.get(language, said.get("en", "")))


## The languages there are words in.
func languages() -> Array:
	return strings.keys().filter(func(key: String) -> bool: return not key.begins_with("_"))


## From now on in this language ("auto": the device's). What is already written on the
## screen or on a door is written again (`write`).
func speak(wanted: String) -> void:
	var now := OS.get_locale_language() if wanted == "auto" else wanted
	if now == language:
		return
	language = now
	for written in get_tree().get_nodes_in_group(SIGNS):
		written.text = t(written.get_meta(SIGNS))


## Writes a UI string on something with a `text`, for as long as it stands, in whatever
## language is spoken.
func write(on: Node, key: String) -> void:
	on.set_meta(SIGNS, key)
	on.add_to_group(SIGNS)
	on.set(&"text", t(key))


## Translates a UI string key. "{0}", "{1}" ... are replaced by args.
## A line of the game's own as a definition would say it: in every language it has.
func said(key: String) -> Dictionary:
	var out := {}
	for one: String in languages():
		if strings[one].has(key):
			out[one] = strings[one][key]
	return out


func t(key: String, args: Array = []) -> String:
	var table: Dictionary = strings.get(language, {})
	var text := String(table.get(key, strings.get("en", {}).get(key, key)))
	for i in args.size():
		text = text.replace("{%d}" % i, str(args[i]))
	return text


# --- Visuals ----------------------------------------------------------------------------

func color(color_name: String) -> Color:
	return palette.get(color_name, Color.MAGENTA)


## Shared material for a palette color. kind (paint, glass, metal...) defaults to a guess
## based on the color name; see core/materials.gd.
func material(color_name: String, kind := "") -> Material:
	if kind == "":
		kind = Materials.kind_for_color(color_name)
	return Materials.get_material(color(color_name), kind)


## Nothing is drawn past this distance: a vehicle's stand-in, which takes the place of the
## vehicle itself past `vehicle_detail()`, up to it; an item up to this many times its size.
const MODEL_VISIBLE_UP_TO := 350.0
const ITEM_VISIBLE_SIZES := 160.0
## Further off, a vehicle's stand-in has its tail lamps, but nobody sees it brake.
const BRAKES_SEEN_UP_TO := 150.0
const Model := preload("res://core/model.gd")
const Recipe := preload("res://core/recipe.gd")
const KeptShapes := preload("res://core/kept_shapes.gd")
## The marks that are panels: they can come off (core/vehicle_body.gd). A bumper is one,
## a door is one on each side.
const PANELS := {"front_bumper": false, "rear_bumper": false, "hood": false, "door": true}

var _recipes: Dictionary = {}  # [model, paint, side] -> what Model.setup() takes
var _begun: Dictionary = {}    # [model, side] -> its Recipe, while that is being worked out


func vehicle_detail() -> float:
	return 45.0 if Materials.high_quality else 24.0


## Builds a model from its parts (see core/model.gd). Its "aabb" meta value is its box,
## which callers use to create a collision shape. paint: the palette color the bodywork
## has instead of its own.
func build_model(model: Dictionary, paint := "") -> Node3D:
	var root := Model.new()
	root.setup(recipe(model, paint))
	return root


## What a model comes to (core/recipe.gd), worked out now if nobody has asked for it before.
func recipe(model: Dictionary, paint := "") -> Dictionary:
	var key := [model, paint, _side()]
	if not _recipes.has(key):
		if paint == "":
			make_ready(model)
		else:
			_recipes[key] = _painted(model, paint)
	return _recipes[key]


## Works out what a model takes to be built, for whoever will ask for it: until it is done
## (true) or, given one, until this time (Time.get_ticks_usec()).
func make_ready(model: Dictionary, until := 0) -> bool:
	var side := _side()
	var key := [model, "", side]
	if _recipes.has(key):
		return true
	var its := [model, side]
	if not _begun.has(its):
		_begun[its] = Recipe.new(model, side, KeptShapes.of(model, side))
	if not _begun[its].advance(until):
		return false
	_recipes[key] = _begun[its].out
	_begun.erase(its)
	return true


## Which side of a car its driver sits on in this region: 1 on the left, where they keep to the
## right, else -1.
func _side() -> float:
	return -1.0 if String(regions.get(GameState.region_id, {}).get("driving_side", "right")) == "left" else 1.0


## Which of the colors its definition offers ("paints") a vehicle has: by its key, not by
## the dice. "": the color it is drawn in.
func paint_for(def: Dictionary, key: String) -> String:
	var paints: Array = def.get("paints", [])
	return "" if paints.is_empty() else String(paints[rand_from_seed(hash(key + "/paint"))[0] % paints.size()])


## What one of a kind of vehicle on the streets is (a region's "traffic.variants"): any of
## those listed for the kind the dice chose, by where it sets out from. More kinds on the
## road than the dice know of, so that a new one does not send every car another way.
func variant(region_traffic: Dictionary, vehicle_id: String, pos: Vector3) -> String:
	var kinds: Array = region_traffic.get("variants", {}).get(vehicle_id, [])
	return vehicle_id if kinds.is_empty() else String(kinds[rand_from_seed(hash(str(pos) + "/kind"))[0] % kinds.size()])


## The color a model's bodywork is drawn in ("": it has none).
func bodywork(model: Dictionary) -> String:
	for part in model.get("parts", []):
		if part.get("material", "") == "carpaint":
			return String(part.get("color", "white"))
	return ""


## The same in another color: only the points of the bodywork change.
func _painted(model: Dictionary, paint: String) -> Dictionary:
	make_ready(model)
	var out: Dictionary = _recipes[[model, "", _side()]].duplicate()
	var tint := color(paint)
	out["drawn"] = out["drawn"].map(func(drawn: Dictionary) -> Dictionary:
		if not drawn.has("bodywork"):
			return drawn  # (glass, lamps: no color of its own in it)
		var arrays: Array = Recipe.points_of(drawn["mesh"]).duplicate()
		var was: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var tints := PackedColorArray()
		var parts: PackedInt32Array = drawn["bodywork"]
		var from := 0
		for k in range(0, parts.size(), 2):
			tints.append_array(was.slice(from, parts[k]))
			var bodywork := PackedColorArray()
			bodywork.resize(parts[k + 1] - parts[k])
			bodywork.fill(tint)
			tints.append_array(bodywork)
			from = parts[k + 1]
		tints.append_array(was.slice(from))
		arrays[Mesh.ARRAY_COLOR] = tints
		var other := drawn.duplicate()
		other["mesh"] = Recipe.made_of(arrays, Recipe.further_of(drawn["mesh"]))
		return other)
	return out


var _unit_meshes: Dictionary = {}

## Shared unit-size primitive meshes (1 m box, 1 m diameter cylinder/sphere, capsule 1x2).
func unit_mesh(type: String) -> Mesh:
	if not _unit_meshes.has(type):
		var mesh: PrimitiveMesh
		match type:
			"cylinder", "cone":
				var c := CylinderMesh.new()
				c.top_radius = 0.0 if type == "cone" else 0.5
				c.bottom_radius = 0.5
				c.height = 1.0
				c.radial_segments = 14
				c.rings = 1
				mesh = c
			"sphere":
				var s := SphereMesh.new()
				s.radius = 0.5
				s.height = 1.0
				s.radial_segments = 16
				s.rings = 8
				mesh = s
			"prism":
				var prism := PrismMesh.new()
				prism.size = Vector3.ONE
				mesh = prism
			"capsule":
				var cap := CapsuleMesh.new()
				cap.radius = 0.5
				cap.height = 2.0
				cap.radial_segments = 12
				cap.rings = 4
				mesh = cap
			_:
				mesh = BoxMesh.new()
		_unit_meshes[type] = mesh
	return _unit_meshes[type]


static func vec3(value: Variant) -> Vector3:
	if value is Array and value.size() >= 3:
		return Vector3(float(value[0]), float(value[1]), float(value[2]))
	return Vector3.ZERO
