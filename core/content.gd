extends Node
## Autoload "Content": loads every piece of data-driven content from res://content.
##
## Nothing here knows about specific items. Items, vehicles, regions, colors and UI text
## are all plain JSON files, so contributors can extend the world without touching code.

const CONTENT_ROOT := "res://content"

var palette: Dictionary = {}    # color name -> Color
var items: Dictionary = {}      # item id -> definition
var vehicles: Dictionary = {}   # vehicle id -> definition
var regions: Dictionary = {}    # region id -> definition
var strings: Dictionary = {}    # language -> { key -> text }
var language := "en"
var errors: PackedStringArray = []


func _ready() -> void:
	language = OS.get_locale_language()
	load_all()


func load_all() -> void:
	palette.clear()
	items.clear()
	vehicles.clear()
	regions.clear()
	strings.clear()
	errors.clear()

	var raw_palette = _read_json(CONTENT_ROOT + "/palette.json")
	if raw_palette is Dictionary:
		for key in raw_palette:
			if not String(key).begins_with("_"):
				palette[key] = Color.html(String(raw_palette[key]))

	var raw_strings = _read_json(CONTENT_ROOT + "/ui/strings.json")
	if raw_strings is Dictionary:
		strings = raw_strings

	_load_definitions(CONTENT_ROOT + "/base/items", "base", items)
	_load_definitions(CONTENT_ROOT + "/base/vehicles", "base", vehicles)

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

	for message in errors:
		push_warning("[content] " + message)
	print("[content] %d items, %d vehicles, %d regions, %d colors (language: %s)" % [
		items.size(), vehicles.size(), regions.size(), palette.size(), language])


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
	if names is Dictionary:
		return String(names.get(language, names.get("en", def.get("id", "?"))))
	return String(def.get("id", "?"))


## Translates a UI string key. "{0}", "{1}" ... are replaced by args.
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


## Builds a model from a list of primitive parts. The returned node carries an "aabb" meta
## value (its bounding box) that callers use to create a collision shape.
## Items and vehicles are built from many small parts; past this distance they are not drawn.
const MODEL_VISIBLE_UP_TO := 350.0


func build_model(model: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Model"
	var bounds := AABB()
	var first := true
	for raw_part in model.get("parts", []):
		var part: Dictionary = raw_part
		var type := String(part.get("type", "box"))
		var size := vec3(part.get("size", [1, 1, 1]))
		var unit_scale := Vector3(size.x, size.y * 0.5, size.z) if type == "capsule" else size
		var instance := MeshInstance3D.new()
		instance.mesh = unit_mesh(type)
		var color_name := String(part.get("color", "white"))
		instance.material_override = material(color_name, String(part.get("material", Materials.kind_for_color(color_name, "lacquer"))))
		instance.visibility_range_end = MODEL_VISIBLE_UP_TO
		instance.transform = Transform3D(Basis.from_euler(vec3(part.get("rot", [0, 0, 0])) * PI / 180.0), vec3(part.get("offset", [0, 0, 0]))) \
				* Transform3D(Basis.from_scale(unit_scale), Vector3.ZERO)
		root.add_child(instance)
		var part_bounds: AABB = instance.transform * instance.mesh.get_aabb()
		bounds = part_bounds if first else bounds.merge(part_bounds)
		first = false
	root.set_meta("aabb", bounds)
	return root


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
