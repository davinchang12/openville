extends Node
## The workshop and the car dealer: where a car is mended, made faster and harder to stop,
## and where one is bought that nobody will come looking for.
##
## Each has somebody at the kerb in front of its door (the region's landmarks with the role
## "garage" and "dealer"; a region without them has neither), who talks like a street
## vendor: they say what they would do and what it costs, `cycle` asks for the next thing,
## `interact` buys it. The workshop works on the car that stands nearest to it, so drive
## up, get out and talk. What it can fit is data (content/base/workshop.json), and so is
## what a car costs ("price" in its definition; without one it is not for sale).

const CounterScript := preload("res://core/car_counter.gd")
const ROLES := [&"garage", &"dealer"]
## The workshop looks for a car this far from its door (m).
const REACH := 10.0
## A dent and a scratch, for each point of health; a tyre, a door, a pane by the piece.
const PER_POINT := 3
const PER_PIECE := 60
## Where a car that was bought stands: this far out from the door, beside the kerb (m),
## or that and so much further along where there is no room.
const KERB := 3.2
const ALONG := [0.0, 6.5, -6.5, 13.0, -13.0]

var world: Node
var counters: Dictionary = {}  # role -> CarCounter
var sold: Array[String] = []


func setup(p_world: Node) -> void:
	world = p_world
	for id: String in Content.vehicles:
		if Content.vehicles[id].has("price") and id.get_slice(".", 0) in ["base", GameState.region_id]:
			sold.append(id)
	sold.sort_custom(func(a: String, b: String) -> bool: return price_of(a) < price_of(b))
	for role: StringName in ROLES:
		var place: Dictionary = world.landmark(role)
		if not place.is_empty():
			open(role, place["pos"], place["yaw"])


func open(role: StringName, at: Vector3, yaw: float) -> Node3D:
	var counter: Node3D = CounterScript.new()
	counter.setup(self, role)
	add_child(counter)
	counter.global_position = at
	counter.rotation.y = yaw
	counters[role] = counter
	return counter


static func price_of(id: String) -> int:
	return int(Content.vehicles[id]["price"])


## What is on offer at a counter now: {"what", "price", and what it is about}.
func offers(role: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if role == &"dealer":
		for id in sold:
			out.append({"text": Content.t("dealer_offer", [Content.display_name(Content.vehicles[id]), GameState.format_money(price_of(id))]), "price": price_of(id), "car": id})
		return out
	var car := in_front(counters[role].global_position)
	if car == null:
		return out
	var called := Content.display_name(car.def)
	var mending := mend_price(car)
	if mending > 0:
		out.append({"text": Content.t("garage_mend", [called, GameState.format_money(mending)]), "price": mending, "slot": ""})
	for slot: String in Content.workshop:
		var part: Dictionary = car.fittings.next_part(slot)
		if not part.is_empty():
			out.append({"text": Content.t("garage_part", [Content.display_name(part), called, GameState.format_money(int(part["price"]))]), "price": int(part["price"]), "slot": slot})
	return out


## The car the workshop would work on: the nearest one with an engine and nobody in it.
func in_front(at: Vector3) -> Node3D:
	var best: Node3D = null
	var least := REACH
	for car: Node3D in Nearby.around(&"vehicle", at, REACH):
		if car.driver != null or car.water or car.wrecked or car.sunk or car.fuel_capacity <= 0.0:
			continue
		var far := car.global_position.distance_to(at)
		if far < least:
			least = far
			best = car
	return best


static func mend_price(car: Node3D) -> int:
	var pieces: int = car.wear.pieces() + (1 if car.security.window_broken else 0)
	return ceili((100.0 - car.health) * PER_POINT) + pieces * PER_PIECE


## Pays for it and has it. False: not enough money, or no room for it.
func buy(role: StringName, offer: Dictionary) -> bool:
	if role == &"dealer":
		var spot := _free_spot(String(offer["car"]))
		if spot == Transform3D():
			GameState.say(Content.t("dealer"), Content.t("dealer_no_room"))
			return false
		if not _pay(role, int(offer["price"])):
			return false
		var bought: Node3D = world.spawn_taken_vehicle(String(offer["car"]), spot.origin, spot.basis.get_euler().y, Content.paint_for(Content.vehicles[offer["car"]], str(world.day_night.day, GameState.money)))
		bought.yours = true
		GameState.say(Content.t("dealer"), Content.t("dealer_sold"))
		return true
	var car := in_front(counters[role].global_position)
	if car == null or not _pay(role, int(offer["price"])):
		return false
	if offer["slot"] == "":
		car.repair()
		car.security.set_window(false)
	else:
		car.fittings.add(car, offer["slot"])
	Audio.play_at("sounds/shutter.wav", car.global_position, -4.0, 1.5)
	GameState.say(Content.t("garage"), Content.t("garage_done"))
	return true


func _pay(role: StringName, price: int) -> bool:
	if GameState.try_spend(price):
		Audio.play_at("sounds/cash.wav", counters[role].global_position)
		return true
	GameState.say(Content.t(role), Content.t("vendor_short"))
	return false


## Beside the kerb in front of the dealer's, clear of the cars that stand there. An empty
## transform: there is no room.
func _free_spot(id: String) -> Transform3D:
	var counter: Node3D = counters[&"dealer"]
	var model := Content.build_model(Content.vehicles[id]["model"])
	var size: AABB = model.get_meta("aabb")
	model.free()
	var out := -counter.global_basis.z
	var along := out.cross(Vector3.UP).normalized() * float(world._driving_side())
	for step: float in ALONG:
		var at := counter.global_position + out * (KERB + size.size.x * 0.5) + along * step
		var free := true
		for group: StringName in [&"vehicle", &"on_wheels"]:
			for car: Node3D in Nearby.around(group, at, 8.0):
				var off := car.global_position - at
				if absf(off.dot(along)) < (car.hull.size.z + size.size.z) * 0.5 + 0.4 and absf(off.dot(out)) < (car.hull.size.x + size.size.x) * 0.5 + 0.2:
					free = false
		if free:
			return Transform3D(Basis.looking_at(along), world.on_ground(Vector3(at.x, 0.1, at.z)))
	return Transform3D()
