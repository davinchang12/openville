extends Node3D
## What went down off this coast: the region's "world.sea_sites", each {"site", "at": [x, z],
## "yaw"}, laid on the sea floor and leaning with it. What a site is (its model, what of it is
## solid, what there is to bring up) is a definition in content/base/sites. Each is built the
## first time you are in the water near it, one at a time and its shapes a little in every
## frame before that; seen from ashore there is nothing.
##
## What lies about to be taken goes into your net (core/salvage.gd) and does not come back.

const NEAR := 130.0
const DRAWN := 80.0  # m: past that it is lost in the haze
const LOOK := 0.5
const WORK := 1500  # us of a frame
## How far a site leans with the ground under it.
const LEANS := 0.85


## Something worth bringing up. It glows like anything you can take, and only a diver can.
class Relic extends Node3D:
	var id := ""
	var key := ""
	var sites: Node3D

	func can_interact(player: Node) -> bool:
		return player.diving and visible and sites.salvage().has_room()

	func interact(_player: Node) -> void:
		sites.take(self)

	func has_tag(_tag: String) -> bool:
		return false


## Which relics are gone, as "site:n".
var taken := {}
var relics: Array[Relic] = []
var _world: Node
var _places: Array = []
var _built := {}  # place number -> Node3D
var _coming := -1  # the one being got ready
var _look_in := 0.0


func setup(world: Node) -> void:
	_world = world
	_places = world.region.get("world", {}).get("sea_sites", []) if world.water else []
	set_process(not _places.is_empty())


func salvage() -> Node:
	return _world.systems["salvage"]


## Where a place is, on the sea floor.
func spot(i: int) -> Vector3:
	var at: Array = _places[i]["at"]
	return Vector3(at[0], _world.world_gen.height(at[0], at[1]), at[1])


func _process(delta: float) -> void:
	if _coming >= 0:
		if _ready_for(_coming):
			build(_coming)
			_coming = -1
		return
	_look_in -= delta
	if _look_in > 0.0 or _built.size() == _places.size():
		return
	_look_in = LOOK
	var player: CharacterBody3D = _world.player
	if not player.swimming and not player.diving and not (player.vehicle and player.vehicle.water):
		return
	for i in _places.size():
		if not _built.has(i) and spot(i).distance_to(player.global_position) < NEAR:
			_coming = i
			return


func _ready_for(i: int) -> bool:
	var until := Time.get_ticks_usec() + WORK
	var def: Dictionary = Content.kinds("sites").get(_places[i]["site"], {})
	var models: Array = [def.get("model", {})] + def.get("relics", []).map(func(relic: Array) -> Dictionary: return Content.items[relic[0]]["model"])
	return models.all(func(model: Dictionary) -> bool: return Content.make_ready(model, until))


## Lays one of them down now.
func build(i: int) -> void:
	var place: Dictionary = _places[i]
	var def: Dictionary = Content.kinds("sites").get(place["site"], {})
	if def.is_empty() or _built.has(i):
		return
	var at := spot(i)
	var gen: RefCounted = _world.world_gen
	const APART := 4.0
	var ground := Vector3(gen.height(at.x - APART, at.z) - gen.height(at.x + APART, at.z), APART * 2.0, gen.height(at.x, at.z - APART) - gen.height(at.x, at.z + APART)).normalized()
	var up := Vector3.UP.lerp(ground, LEANS).normalized()
	var ahead := Basis(Vector3.UP, deg_to_rad(float(place.get("yaw", 0.0)))) * Vector3.BACK
	var right := up.cross(ahead).normalized()
	var root: Node3D = Content.build_model(def["model"])
	root.name = String(def["id"]).get_slice(".", 1).to_pascal_case()
	root.transform = Transform3D(Basis(right, up, right.cross(up)), at - up * float(def.get("sinks", 0.2)))
	for part in root.find_children("*", "GeometryInstance3D", true, false):
		(part as GeometryInstance3D).visibility_range_end = DRAWN
		(part as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var body := StaticBody3D.new()
	for box: Array in def.get("solid", []):
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		(shape.shape as BoxShape3D).size = Content.vec3(box[1])
		shape.position = Content.vec3(box[0])
		shape.rotation.y = deg_to_rad(float(box[2])) if box.size() > 2 else 0.0
		body.add_child(shape)
	root.add_child(body)
	add_child(root)
	_built[i] = root
	var lying: Array = def.get("relics", [])
	for n in lying.size():
		var relic := Relic.new()
		relic.id = String(lying[n][0])
		relic.key = "%d:%d" % [i, n]
		relic.sites = self
		relic.position = Vector3(lying[n][1], lying[n][2], lying[n][3])
		relic.rotation = Vector3(0.2 * sin(n * 3.0), n * 1.9, 0.2 * cos(n * 2.0))
		relic.add_child(Content.build_model(Content.items[relic.id]["model"]))
		relic.add_to_group("interactable")
		root.add_child(relic)
		relics.append(relic)
		_settle(relic)
	_show_what_is_left()


## Whatever lies beside a site and not on it lies on the sand, wherever that is there.
func _settle(relic: Relic) -> void:
	if relic.position.y > 0.6:
		return
	var at := relic.global_position
	relic.global_position.y = _world.world_gen.height(at.x, at.z) - 0.03


func take(relic: Relic) -> void:
	taken[relic.key] = true
	salvage().bring_up(relic.id)
	_show_what_is_left()


func _show_what_is_left() -> void:
	for relic in relics:
		relic.visible = not taken.has(relic.key)


## For the list of all there is to do (core/completion.gd).
func tally() -> Array[Dictionary]:
	var lying := 0
	for place: Dictionary in _places:
		lying += Content.kinds("sites").get(place["site"], {}).get("relics", []).size()
	return [{"name": "tally_relics", "sign": &"sea", "done": taken.size(), "of": lying, "weight": 4.0}]


func save() -> Dictionary:
	return {"taken": taken.keys()} if not taken.is_empty() else {}


func restore(data: Dictionary) -> void:
	taken.clear()
	for key: Variant in data.get("taken", []):
		taken[String(key)] = true
	_show_what_is_left()
