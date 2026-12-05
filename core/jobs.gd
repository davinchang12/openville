extends Node
## Delivery jobs offered on the in-game phone: pick up a parcel in front of one shop and
## bring it to another. Pay grows with distance. Only one job at a time.

signal changed

const PARCEL := "base.parcel_box"
const DROPOFF := "base.delivery_point"

var world: Node
var shops: Array[Dictionary] = []
var offers: Array[Dictionary] = []
var active: Dictionary = {}  # {from, to, pickup, dropoff, reward}
var completed := 0

var _parcel: Node3D
var _dropoff: Node3D
var _check := 0.0
var _rng := RandomNumberGenerator.new()


func setup(p_world: Node, p_shops: Array[Dictionary]) -> void:
	world = p_world
	shops = p_shops
	_rng.randomize()
	refresh_offers()


func refresh_offers() -> void:
	offers.clear()
	if shops.size() < 2:
		return
	var attempts := 0
	while offers.size() < 3 and attempts < 100:
		attempts += 1
		var a: Dictionary = shops[_rng.randi() % shops.size()]
		var b: Dictionary = shops[_rng.randi() % shops.size()]
		var distance := (a["pos"] as Vector3).distance_to(b["pos"])
		if distance < 60.0 or distance > 260.0:
			continue
		offers.append({"from": a["name"], "to": b["name"], "pickup": a["pos"], "dropoff": b["pos"], "distance": distance,
				"reward": 8 + int(round(distance / 12.0))})
	changed.emit()


func accept(index: int) -> void:
	if not active.is_empty() or index < 0 or index >= offers.size():
		return
	active = offers[index]
	_parcel = world.spawn_item(PARCEL, active["pickup"], "job:parcel", _rng.randf() * TAU)
	_dropoff = world.spawn_item(DROPOFF, active["dropoff"], "job:dropoff")
	_dropoff.set_meta("job", true)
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


## The job parcel was put down somewhere else: follow it.
func track_parcel(node: Node3D) -> void:
	_parcel = node


func dropoff_node() -> Node3D:
	return _dropoff if is_instance_valid(_dropoff) else null


func parcel_node() -> Node3D:
	return _parcel if is_instance_valid(_parcel) and _parcel.is_inside_tree() else null


func _process(delta: float) -> void:
	if active.is_empty():
		return
	_check -= delta
	if _check > 0.0:
		return
	_check = 1.0
	# The parcel is gone (e.g. the world was reloaded): the job is off.
	if parcel_node() == null and not GameState.carrying_job:
		cancel()
