extends RefCounted
## Who rides along in a car of the traffic: the officer beside the one who drives, the rest
## of a gang that comes after you. They fire out of its windows (core/car_gunner.gd), are
## hit behind its glass, and get out to fight on their feet once it has stopped for you.
##
## Each is a dictionary, as the driver of a car is (core/traffic_car.gd `driver`): "role",
## "look", "fighter", and with a weapon "gun", "skill" and the "gang" they are of.

const CarGunner := preload("res://core/car_gunner.gd")

var car: Node3D
## Seat (1 the one beside the driver) -> who sits there, and seat -> how they fire.
var people := {}
var gunners := {}


func _init(p_car: Node3D) -> void:
	car = p_car


func seat(at: int, who: Dictionary) -> void:
	people[at] = who
	gunners[at] = CarGunner.new(car, at, car, String(who["gun"]), float(who.get("skill", 0.3)))
	if car._model.seated() > 0:
		car._model.sit(at, who["look"], car.lanes._side)


## Drawn, or not, as the one who drives is.
func show(seen: bool) -> void:
	for at: int in people:
		if seen:
			show_one(at)
		else:
			car._model.sit(at, null, car.lanes._side)


func show_one(at: int) -> void:
	car._model.sit(at, people[at]["look"], car.lanes._side)
	if people[at].get("down", false):
		car._model.slump(at)


## The first seat of those whose rider is not drawn (-1: all are).
func not_shown() -> int:
	for at: int in people:
		if at < car._model.seats.size() and car._model.who_sits(at) == null:
			return at
	return -1


func looks() -> Array:
	return people.values().map(func(who: Dictionary) -> Dictionary: return who["look"])


func step(delta: float, foe: Node3D) -> void:
	for at: int in gunners:
		var gunner: CarGunner = gunners[at]
		if not gunner.down():
			gunner.foe = foe
			gunner.step(delta, car._model.who_sits(at))


func seats() -> Array:
	return people.keys().filter(func(at: int) -> bool: return not people[at].get("down", false))


## Hit where they sit. True: it was the last they could take.
func hit(at: int, harm: float) -> bool:
	if not gunners.has(at) or gunners[at].down():
		return false
	gunners[at].felt(harm)
	if gunners[at].down():
		people[at]["down"] = true
		car._model.slump(at)
		return true
	return false


## Out of it, for whoever takes them over (they stay in their seats of a car that has left
## the traffic at speed, until it stands: `stay`, and whoever is drawn there is still).
func leave(stay := false) -> Dictionary:
	var were := people
	for at: int in gunners:
		gunners[at].rest()
		if not stay:
			car._model.sit(at, null, car.lanes._side)
	people = {}
	gunners = {}
	return were


## `who`, out of seat `at` of a car that stands at `spot`, on their side of it. Armed they
## come at `from`; past fighting they fall out of the door.
static func put_out(world: Node, who: Dictionary, at: int, spot: Transform3D, from: Node3D, rear := 0.0, half_wide := 0.9) -> Node3D:
	var side := spot if at % 2 == 0 else Transform3D(spot.basis.rotated(Vector3.UP, PI), spot.origin)
	if at > 1:
		side.origin += spot.basis.z * 1.1
	var someone: Node3D = world.put_out(who, side, from, rear if at == 0 else 0.0, half_wide)
	if who.get("down", false):
		someone.take_hit(1000.0, null)
	elif who.has("gun") and who["role"] != &"officer":
		someone.set_meta(&"gang", String(who.get("gang", "")))
		someone.arm(String(who["gun"]), float(who.get("skill", 0.3)))
		someone.gun.grenades = int(who.get("grenades", 0))
		someone.add_to_group("fair_game")
		if someone.state == "fight" or someone.go("fight"):
			someone.gun.take_out()
			someone._foe = from
			someone._state_time = someone.FIGHT_SECONDS * 2.0
	return someone
