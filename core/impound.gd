extends Node
## The car you were in when they arrested you is towed to the kerb by the police station,
## and is yours again for a fee: get in, and it is paid. There is room for two; a third is
## in the place of the one that has waited longest. (Which car it is, is the car's own
## business: this only knows which of the cars that stand there are held.)

const Around := preload("res://core/around.gd")
const ROOM := 2
## How far apart they stand along the kerb, and how far off the station's door (m).
const APART := 6.5
const FROM_DOOR := 6.0
## From the middle of the lane towards the kerb (m).
const TO_KERB := 2.1

var world: Node
var fee := 0


func setup(p_world: Node) -> void:
	world = p_world
	fee = int(world.region.get("police", {}).get("impound_fee", 0))


func held() -> Array:
	return world.dynamic_root.get_children().filter(func(one: Node) -> bool: return one.has_meta(&"impounded") and not one.is_queued_for_deletion())


## See core/systems.gd. (Not a wreck, not a boat or a helicopter, and not one of their own.)
func busted(car: Node3D) -> String:
	if car == null or fee <= 0 or car.handling == null or car.wrecked or car.sunk or car.def.get("police", false) or world.landmark("police_station").is_empty():
		return ""
	var there := held()
	if there.size() >= ROOM:
		there[0].queue_free()
		there.pop_front()
	if car.get_parent() != world.dynamic_root:
		world.adopt_vehicle(car)
	car.global_transform = _place(there)
	car.velocity = Vector3.ZERO
	car.speed = 0.0
	_hold(car, fee)
	return Content.t("impounded", [car.display_name(), GameState.format_money(fee)])


func _hold(car: Node3D, price: int) -> void:
	car.set_meta(&"impounded", price)
	if car.security:
		car.security.set_window(false)


## The free place by the kerb nearest the station's door.
func _place(there: Array) -> Transform3D:
	var door: Vector3 = world.landmark("police_station")["pos"]
	var lanes: RefCounted = world.lanes
	var lane: int = lanes.nearest_lane(door)
	var by_door: float = lanes.along(lane, door)
	for step in 8:
		var along := by_door + FROM_DOOR + step * APART * 0.5
		if along > lanes.lengths[lane] - 5.0:
			along = by_door - FROM_DOOR - (step * APART * 0.5)
		var on: Vector3 = lanes.point_at(lane, along)
		var way: Vector3 = (lanes.point_at(lane, along + 1.0) - lanes.point_at(lane, along - 1.0)).normalized()
		var kerb := Vector3(door.x - on.x, 0, door.z - on.z)
		kerb = (kerb - way * kerb.dot(way)).normalized()
		var at: Vector3 = on + kerb * (TO_KERB + lanes.further_to_kerb(lane))
		if there.all(func(one: Node3D) -> bool: return one.global_position.distance_to(at) > APART * 0.8) \
				and world.get_tree().get_nodes_in_group("vehicle").all(func(one: Node3D) -> bool: return one.global_position.distance_to(at) > 4.6):
			return Transform3D(Basis.looking_at(way, Vector3.UP), at)
	return Transform3D(Basis.IDENTITY, door)


## You go for the door of a car they hold: paid, it is yours. False: it stays shut.
func pay(car: Node3D) -> bool:
	var price := int(car.get_meta(&"impounded"))
	if not GameState.try_spend(price):
		GameState.say(Content.t("impound"), Content.t("impound_short", [GameState.format_money(price)]))
		return false
	car.remove_meta(&"impounded")
	car.set_meta(&"plated", true)  # (yours, on paper)
	car.security.locked = false
	GameState.say(Content.t("impound"), Content.t("impound_paid", [GameState.format_money(price)]))
	return true


func save() -> Dictionary:
	var out := []
	for car: Node3D in held():
		out.append([snappedf(car.global_position.x, 0.1), snappedf(car.global_position.z, 0.1), car.get_meta(&"impounded")])
	return {} if out.is_empty() else {"cars": out}


func restore(data: Dictionary) -> void:
	for entry: Array in data.get("cars", []):
		for car: Node3D in world.get_tree().get_nodes_in_group("vehicle"):
			if Vector2(car.global_position.x - float(entry[0]), car.global_position.z - float(entry[1])).length() < 1.0:
				_hold(car, int(entry[2]))
