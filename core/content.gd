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
const ModelFaces := preload("res://core/model_faces.gd")
const CarPaint := preload("res://core/car_paint.gd")
## The marks that are panels: they can come off (core/vehicle_body.gd). A bumper is one,
## a door is one on each side.
const PANELS := {"front_bumper": false, "rear_bumper": false, "hood": false, "door": true}
## The dark lining of a cabin, seen through its windows, lies this far in (m).
const LINING := 0.035
## How far the wheels stand out of the body in the stand-in for afar (m).
const WHEELS_OUT := 0.01
## How far a cover (a lit signal, a broken window) stands off the faces it covers (m).
const COVER_OFF := 0.012

var _recipes: Dictionary = {}  # [model, paint] -> what Model.setup() takes


func vehicle_detail() -> float:
	return 45.0 if Materials.high_quality else 24.0


## Builds a model from its parts (see core/model.gd). Its "aabb" meta value is its box,
## which callers use to create a collision shape. paint: the palette color the bodywork
## has instead of its own.
func build_model(model: Dictionary, paint := "") -> Node3D:
	var key := [model, paint]
	if not _recipes.has(key):
		_recipes[key] = _recipe(model) if paint == "" else _painted(model, paint)
	var root := Model.new()
	root.setup(_recipes[key])
	return root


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
	var plain := [model, ""]
	if not _recipes.has(plain):
		_recipes[plain] = _recipe(model)
	var out: Dictionary = _recipes[plain].duplicate()
	var was := color(bodywork(model))
	var finish := CarPaint.uv("carpaint", "")
	out["drawn"] = out["drawn"].map(func(drawn: Dictionary) -> Dictionary:
		var arrays: Array = drawn["mesh"].surface_get_arrays(0)
		if arrays[Mesh.ARRAY_COLOR] == null:
			return drawn
		var tints: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var finishes: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		for i in tints.size():
			if finishes[i].is_equal_approx(finish) and absf(tints[i].r - was.r) + absf(tints[i].g - was.g) + absf(tints[i].b - was.b) < 0.02:
				tints[i] = color(paint)
		arrays[Mesh.ARRAY_COLOR] = tints
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var other := drawn.duplicate()
		other["mesh"] = mesh
		return other)
	return out


## A model with `carpaint` in it is one skin: every finish in it comes from one material
## (core/car_paint.gd), and from afar one simpler mesh stands in for all of it.
func _recipe(model: Dictionary) -> Dictionary:
	var parts: Array = model.get("parts", [])
	var skin := bodywork(model) != ""
	var near := {}   # material -> faces
	var lamps := []  # the faces of the tail lamps
	var glass := []
	var roles := {}  # [role, side] -> faces
	var wheel_kinds := {}
	for part: Dictionary in parts:
		if part.get("type", "box") == "wheel":
			_add_wheels(wheel_kinds, part)
			continue
		for face in ModelFaces.of_part(part):
			var role: String = face[2][2]
			if role != "" and not PANELS.has(role):
				var place := [role, -1 if _middle(face[0]).x < 0.0 else 1]
				if not roles.has(place):
					roles[place] = []
				roles[place].append(face)
			if role == "tail_lamp":
				lamps.append(face)
			elif skin and face[2][1] == "glass":
				glass.append(face)
			else:
				_sort_face(near, face, skin)
	if not glass.is_empty():
		for part: Dictionary in parts:
			if part.get("marks", []).any(func(mark: Dictionary) -> bool: return mark.get("color", "") == "glass"):
				for face in _lining(part):
					_sort_face(near, face, skin)
	var bounds := _bounds(model, parts)
	var detail := vehicle_detail() if skin else clampf(bounds.size.length() * ITEM_VISIBLE_SIZES, 40.0, MODEL_VISIBLE_UP_TO)
	var out := {"drawn": [], "wheels": [], "roles": {}, "bounds": bounds, "panels": {}, "seats": model.get("seats", [])}
	for material_used in near:
		out["drawn"].append(_drawn(_mesh(near[material_used], skin), material_used, 0.0, detail, "skin" if skin else ""))
		if skin:
			out["panels"] = _panels(near[material_used])
	if not glass.is_empty():
		out["drawn"].append(_drawn(_mesh(glass, false), Materials.car_glass(), 0.0, detail, "glass"))
	if not lamps.is_empty():
		var lamp: Array = lamps[0][2]
		out["drawn"].append(_drawn(_mesh(lamps, false), material(lamp[0], lamp[1]), 0.0, BRAKES_SEEN_UP_TO, "brakes"))
	if skin:
		var far := []
		for part: Dictionary in parts:
			if part.get("type", "box") != "wheel":
				far.append_array(ModelFaces.of_part(part, bounds.size.z))
				continue
			for center in _wheel_centers(part):
				# (A body seen from afar has no arches cut in it: the wheels are just outside it.)
				var out_by := maxf(0.0, _half_wide(parts) + WHEELS_OUT - absf(center.x) - float(part["size"][0]) * 0.5) if absf(center.x) > 0.01 else 0.0
				var turn := Transform3D(Basis(Vector3.UP, PI if center.x < 0.0 else 0.0), center + Vector3(signf(center.x) * out_by, 0, 0))
				for face in ModelFaces.wheel(part, absf(center.x) < 0.01, true):
					far.append([turn * (face[0] as PackedVector3Array), Transform3D(turn.basis, Vector3.ZERO) * (face[1] as PackedVector3Array), face[2]])
		out["drawn"].append(_drawn(_mesh(far, true), material("white", "carpaint"), detail, MODEL_VISIBLE_UP_TO))
	for place in roles:
		out["roles"][place] = _mesh(roles[place], false, COVER_OFF)
		if place[0] == "tail_lamp":  # (over a signal lit there too)
			out["roles"][["reverse_lamp", place[1]]] = _mesh(ModelFaces.inner_half(roles[place]), false, COVER_OFF * 1.4)
	for kind in wheel_kinds.values():
		var faces := {}
		for face in ModelFaces.wheel(kind["part"], kind["both"]):
			_sort_face(faces, face, true)
		var radius: float = vec3(kind["part"].get("size")).y * 0.5
		var box := AABB(kind["centers"][0], Vector3.ZERO)
		for center in kind["centers"]:
			box = box.expand(center)
		out["wheels"].append({"mesh": _mesh(faces.values()[0], true), "material": faces.keys()[0], "centers": kind["centers"],
				"radius": radius, "box": box.grow(radius * 1.5), "to": detail})
	return out


func _drawn(mesh: Mesh, material_used: Material, from: float, to: float, what := "") -> Dictionary:
	return {"mesh": mesh, "material": material_used, "from": from, "to": to, "what": what}


## The inside of a part with windows in it, as its simpler stand-in has it: what is not
## window, dark, a little further in and turned to look inward.
func _lining(part: Dictionary) -> Array:
	var out := []
	for face in ModelFaces.of_part(part, 0.01):
		if face[2][1] == "glass" or face[2][1] == "light":
			continue
		var points := PackedVector3Array()
		var normals := PackedVector3Array()
		for i in range(face[0].size() - 1, -1, -1):
			points.append(face[0][i] - face[1][i] * LINING)
			normals.append(-face[1][i])
		out.append([points, normals, ["dark", "cloth", ""]])
	return out


## Which triangles of a mesh made of these faces are which panel: [role, side] -> their
## numbers. (side: 0 for one that goes right across, else -1 left, 1 right.)
func _panels(faces: Array) -> Dictionary:
	var out := {}
	var triangle := 0
	for face in faces:
		var role: String = face[2][2]
		var count: int = face[0].size() - 2
		if PANELS.has(role):
			var panel := [role, 0 if not PANELS[role] else (-1 if _middle(face[0]).x < 0.0 else 1)]
			if not out.has(panel):
				out[panel] = PackedInt32Array()
			for k in count:
				out[panel].append(triangle + k)
		triangle += count
	return out


## Wheels alike are drawn together, whatever parts they come from.
func _add_wheels(kinds: Dictionary, part: Dictionary) -> void:
	var centers := _wheel_centers(part)
	var both := absf(centers[0].x) < 0.01
	var kind := [part.get("size"), part.get("spokes"), part.get("color"), part.get("material"), part.get("open", false), both]
	if not kinds.has(kind):
		kinds[kind] = {"part": part, "both": both, "centers": []}
	kinds[kind]["centers"].append_array(centers)


## Half the width of a vehicle's body, its mirrors aside.
func _half_wide(parts: Array) -> float:
	var out := 0.0
	for part: Dictionary in parts:
		if not part.has("offset"):
			for section: Array in part.get("sections", []):
				out = maxf(out, section[1])
	return out


func _wheel_centers(part: Dictionary) -> Array[Vector3]:
	var center := vec3(part.get("offset", [0, 0, 0]))
	if not part.get("mirror", false):
		return [center]
	return [Vector3(-absf(center.x), center.y, center.z), Vector3(absf(center.x), center.y, center.z)]


func _sort_face(by_material: Dictionary, face: Array, skin: bool) -> void:
	var used := material("white", "carpaint") if skin else material(face[2][0], face[2][1])
	if not by_material.has(used):
		by_material[used] = []
	by_material[used].append(face)


func _middle(points: PackedVector3Array) -> Vector3:
	var sum := Vector3.ZERO
	for p in points:
		sum += p
	return sum / points.size()


## One mesh of faces. finished: with each point's color and finish in it (for the skin's
## material). off: moved this far the way it looks, all of it together.
func _mesh(faces: Array, finished: bool, off := 0.0) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var tints := PackedColorArray()
	var finishes := PackedVector2Array()
	var out := Vector3.ZERO
	if off > 0.0:
		for face in faces:
			for normal: Vector3 in face[1]:
				out += normal
		out = out.normalized() * off
	for face in faces:
		var tint := color(face[2][0])
		var finish := CarPaint.uv(face[2][1], face[2][0]) if finished else Vector2.ZERO
		for k in range(1, face[0].size() - 1):
			for i in [0, k, k + 1]:
				points.append(face[0][i] + out)
				normals.append(face[1][i])
				if finished:
					tints.append(tint)
					finishes.append(finish)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	if finished:
		arrays[Mesh.ARRAY_COLOR] = tints
		arrays[Mesh.ARRAY_TEX_UV] = finishes
	var tool := SurfaceTool.new()
	tool.create_from_arrays(arrays)
	tool.index()
	return tool.commit()


## The model's own "box" if it gives one, else the box round its parts.
func _bounds(model: Dictionary, parts: Array) -> AABB:
	if model.has("box"):
		var from := vec3(model["box"][0])
		return AABB(from, vec3(model["box"][1]) - from)
	var out := AABB()
	for i in parts.size():
		var part: Dictionary = parts[i]
		var type := String(part.get("type", "box"))
		var at := ModelFaces.placement(part)
		var box: AABB
		if type in ["loft", "rounded"]:
			var faces := ModelFaces.of_part(part)
			box = AABB(faces[0][0][0], Vector3.ZERO)
			for face in faces:
				for p in face[0]:
					box = box.expand(p)
		else:
			var size := vec3(part.get("size", [1, 1, 1]))
			if type != "wheel":
				at = at * Transform3D(Basis.from_scale(ModelFaces.unit_scale(type, size)), Vector3.ZERO)
			box = at * (AABB(-size * 0.5, size) if type == "wheel" else unit_mesh(type).get_aabb())
			if part.get("mirror", false):
				box = box.merge(AABB(Vector3(-box.end.x, box.position.y, box.position.z), box.size))
		out = box if i == 0 else out.merge(box)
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
