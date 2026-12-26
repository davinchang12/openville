extends Node
## Delivery jobs offered on the in-game phone: pick up a parcel in front of one shop and
## bring it to another. Pay grows with distance. Only one job at a time. When the world has
## towns and villages, one offer is a run out of the city to a shop or house there.

signal changed

const Objective := preload("res://core/objective.gd")
const PARCEL := "base.parcel_box"
const DROPOFF := "base.delivery_point"
## Who has something to send is a shop within this far of you (m), where there are any.
const AROUND := 320.0

var world: Node
var shops: Array[Dictionary] = []
var _by_name := {}  # name -> [where they are]: a big city has more than a thousand
## Out-of-town destinations: {name, place, pos} (see SettlementBuilder).
var destinations: Array[Dictionary] = []
var offers: Array[Dictionary] = []
var active: Dictionary = {}  # {from, to, pickup, dropoff, reward}
var completed := 0

var _parcel: Node3D
var _dropoff: Node3D
var _check := 0.0
var _offered_at := Vector3.INF
var _rng := RandomNumberGenerator.new()
var _objective := Objective.new()


## The one step of a delivery: the parcel to its drop-off. (Being handed over is what ends
## it well: `complete`.)
class Bring extends Objective.Step:
	var jobs: Node

	func _init(p_jobs: Node) -> void:
		jobs = p_jobs

	## The parcel is gone (it lay in the sea, the world was reloaded): the job is off.
	func failed(_delta: float) -> String:
		return "" if GameState.carrying_job or jobs.parcel_node() else "gone"

	func goal() -> Vector3:
		var next: Node3D = jobs.dropoff_node() if GameState.carrying_job else jobs.parcel_node()
		return next.global_position if next else Vector3.INF


func setup(p_world: Node, p_shops: Array[Dictionary], p_destinations: Array[Dictionary] = []) -> void:
	world = p_world
	shops = p_shops
	_by_name.clear()
	destinations = p_destinations
	_rng.seed = randi()
	_objective.ended.connect(func(_why: String) -> void: cancel())
	refresh_offers()


## Where the shops of that name are, in the order they are in `shops`.
func shops_called(what: String) -> Array[Vector3]:
	if _by_name.is_empty():
		for shop in shops:
			var of_it: Array = _by_name.get_or_add(shop["name"], [])
			of_it.append(shop["pos"])
	var out: Array[Vector3] = []
	out.assign(_by_name.get(what, []))
	return out


## Offers for where you are, if those there are were made a long way from here.
func look_round() -> void:
	if active.is_empty() and world.player.global_position.distance_to(_offered_at) > AROUND * 0.6:
		refresh_offers()


func refresh_offers() -> void:
	offers.clear()
	if shops.size() < 2:
		return
	_offered_at = world.player.global_position
	var close := shops.filter(func(s: Dictionary) -> bool: return s["pos"].distance_to(_offered_at) < AROUND)
	if close.size() < 2:
		close = shops
	var attempts := 0
	while offers.size() < 3 and attempts < 100:
		attempts += 1
		var a: Dictionary = close[_rng.randi() % close.size()]
		var b: Dictionary = close[_rng.randi() % close.size()]
		var distance := (a["pos"] as Vector3).distance_to(b["pos"])
		if distance < 60.0 or distance > 260.0:
			continue
		offers.append({"from": a["name"], "to": b["name"], "pickup": a["pos"], "dropoff": b["pos"], "distance": distance,
				"reward": 8 + int(round(distance / 12.0))})
	# One longer run out of town: quick on the highway, so it pays less per meter.
	attempts = 0
	while not destinations.is_empty() and attempts < 40:
		attempts += 1
		var a: Dictionary = close[_rng.randi() % close.size()]
		var b: Dictionary = destinations[_rng.randi() % destinations.size()]
		var distance := (a["pos"] as Vector3).distance_to(b["pos"])
		if distance < 600.0:
			continue
		var to := String(b["place"]) if String(b["name"]) == "" else "%s, %s" % [b["name"], b["place"]]
		offers.append({"from": a["name"], "to": to, "pickup": a["pos"], "dropoff": b["pos"], "distance": distance,
				"reward": 20 + int(round(distance / 25.0))})
		break
	changed.emit()


func accept(index: int) -> void:
	if not active.is_empty() or index < 0 or index >= offers.size():
		return
	active = offers[index]
	_parcel = world.spawn_item(PARCEL, active["pickup"], "job:parcel", _rng.randf() * TAU)
	_dropoff = world.spawn_item(DROPOFF, active["dropoff"], "job:dropoff")
	_dropoff.set_meta("job", true)
	_objective.start([Bring.new(self)])
	GameState.notify(Content.t("job_started", [active["from"]]))
	changed.emit()


func cancel() -> void:
	_clear()
	GameState.notify(Content.t("job_cancelled"))
	refresh_offers()


## Called by the job's drop-off when the player arrives with a parcel.
func complete() -> int:
	var reward := int(active.get("reward", 0))
	completed += 1
	_clear()
	GameState.notify(Content.t("job_done"))
	refresh_offers()
	return reward


func _clear() -> void:
	_objective.stop()
	if is_instance_valid(_dropoff):
		world.remove_item(_dropoff)
	if is_instance_valid(_parcel) and _parcel.is_inside_tree():
		world.remove_item(_parcel)
	if GameState.carrying_job:
		GameState.put_down()
	_parcel = null
	_dropoff = null
	active = {}
	changed.emit()


## The active job for the save file: {} when there is none.
func to_dict() -> Dictionary:
	if active.is_empty():
		return {}
	var parcel := parcel_node()
	return {
		"from": active["from"], "to": active["to"], "reward": active["reward"], "distance": active.get("distance", 0.0),
		"pickup": _vec(active["pickup"]), "dropoff": _vec(active["dropoff"]),
		"carried": GameState.carrying_job,
		"parcel": _vec(parcel.global_position) if parcel and not GameState.carrying_job else [],
	}


## Brings back a job from a save (or clears the current one when `data` is empty). Call
## after the world and the player's hands are restored.
func restore(data: Dictionary) -> void:
	_objective.stop()
	_parcel = null
	_dropoff = null
	active = {}
	if data.is_empty():
		refresh_offers()
		return
	active = data.duplicate()
	active["pickup"] = Content.vec3(data["pickup"])
	active["dropoff"] = Content.vec3(data["dropoff"])
	active.erase("carried")
	active.erase("parcel")
	_dropoff = world.spawn_item(DROPOFF, active["dropoff"], "job:dropoff")
	_dropoff.set_meta("job", true)
	if bool(data.get("carried", false)):
		GameState.carrying_job = true
	elif not (data.get("parcel", []) as Array).is_empty():
		_parcel = world.spawn_item(PARCEL, Content.vec3(data["parcel"]), "job:parcel")
	_objective.start([Bring.new(self)])
	changed.emit()


static func _vec(v: Vector3) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]


## The job parcel was put down somewhere else: follow it.
func track_parcel(node: Node3D) -> void:
	_parcel = node


func dropoff_node() -> Node3D:
	return _dropoff if is_instance_valid(_dropoff) else null


func parcel_node() -> Node3D:
	return _parcel if is_instance_valid(_parcel) and _parcel.is_inside_tree() else null


## Where the job takes you next: its parcel, and with that in hand the drop-off (INF
## while there is no job). The route on the map follows it (core/route.gd).
func goal() -> Vector3:
	return _objective.goal()


func _process(delta: float) -> void:
	_check -= delta
	if _check > 0.0:
		return
	_check = 1.0
	_objective.tick(1.0)
