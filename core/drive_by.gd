extends RefCounted
## You in a seat with a weapon: at the wheel of a car, on two wheels, in a boat, in the door
## of a helicopter. One hand steers and the other holds the weapon, so it has to be one that
## a hand can hold ("one_handed"). Where it can point is the vehicle's affair
## (core/car_window.gd); aiming, firing and what is in your pockets stay core/gunplay.gd's.

const CarWindow := preload("res://core/car_window.gd")
const CarGunner := preload("res://core/car_gunner.gd")
const Weapon := preload("res://core/weapon.gd")

## Nearer than this (m) the barrel is not turned to what you look at, only the way you look.
const NEAR := 1.5
## Steady to this much standing still, and to this much at FAST (m/s).
const STEADY := Vector2(0.85, 0.25)
const FAST := 30.0

var gunplay: Node
var player: Node3D
## Where the weapon is now, as core/car_window.gd says it. Empty: it is not up.
var window := {}
## The way it points, one long.
var way := Vector3.FORWARD
var _door: Node3D  # the helicopter you lean out of


func _init(p_gunplay: Node) -> void:
	gunplay = p_gunplay
	player = gunplay.player


## Is there something on you to fire from where you sit, and nothing else in that hand?
func able() -> bool:
	var car: Node3D = player.vehicle
	return car != null and not car.wrecked and not car.sunk and not car.fallen \
		and not (player.phone and player.phone.visible) and best() >= 0


func serves(one: Weapon) -> bool:
	return bool(one.def.get("one_handed", false)) and (one.kind() == "thrown" or one.loaded > 0 or int(gunplay.rounds.get(one.ammo(), 0)) > 0)


## Which of what you carry it would be: the one in your hand if it will do, a gun before
## something to throw. -1: none.
func best() -> int:
	if gunplay.held >= 0 and serves(gunplay.weapon()):
		return gunplay.held
	var found := -1
	for i: int in gunplay.carried.size():
		if serves(gunplay.carried[i]) and (found < 0 or (gunplay.carried[found].kind() == "thrown" and gunplay.carried[i].kind() != "thrown")):
			found = i
	return found


## The next that will do, after the one in your hand.
func after(index: int) -> int:
	var count: int = gunplay.carried.size()
	for step in range(1, count + 1):
		var i := (index + step) % count
		if serves(gunplay.carried[i]):
			return i
	return -1


## A step of it held on `there`, as far as the window lets it.
func hold(there: Vector3) -> void:
	var car: Node3D = player.vehicle
	var side: float = gunplay.world._driving_side()
	if car.def.get("air", false):
		_to_the_door(car, there)
	var eyes: Vector3 = player.global_position + Vector3.UP * 1.0 if _door else car._model.global_transform * CarWindow.head_at(car, 0, side)
	way = (there - eyes).normalized()
	window = CarWindow.out(car, 0, way, side, int(window.get("arm", -1)))
	var from_hand: Vector3 = there - window["from"]
	if from_hand.length() > NEAR:
		way = from_hand.normalized()
	if open():
		gunplay.hands.reach_out(way, window["arm"], window["palm"])
	elif gunplay.hands.raised:
		gunplay.hands.lower()


## Down again, and back in the seat.
func rest() -> void:
	window = {}
	if is_instance_valid(_door):
		_door.door_side = 0
		if player.vehicle == _door:
			player.visible = false
			player._model.set_pose(_door.sitting())
	_door = null


## Can it fire the way it points now? Nothing is thrown through a pane.
func open() -> bool:
	return bool(window.get("open", false)) and (window["glass"] == &"" or gunplay.weapon().kind() != "thrown")


func muzzle() -> Vector3:
	return window["from"] if not window.is_empty() else player.global_position + Vector3.UP * 0.9


## What a line of yours goes past: you, what you sit in and whoever sits in it with you.
func aboard() -> Array:
	return [player, player.vehicle] + CarGunner.riders_of(player.vehicle)


## Through a window that is still whole: not whole any more.
func break_through() -> void:
	if window.get("glass", &"") != &"":
		player.vehicle.break_glass()


func steadiness() -> float:
	return lerpf(STEADY.x, STEADY.y, clampf(absf(player.vehicle.speed) / FAST, 0.0, 1.0))


## To the door on the side you look, and there you stay until the weapon is down.
func _to_the_door(car: Node3D, there: Vector3) -> void:
	if car != _door:
		_door = car
		car.door_side = 1 if (there - car.global_position).dot(car.global_basis.x) > 0.0 else -1
		player.visible = true
		player._model.set_pose("sit")
	car.triggers_taken = gunplay.device == &"pad"
	car.door_way = there - car.global_position
	var seat: Transform3D = car.saddle()
	player.global_position = seat.origin
	player._model.global_basis = seat.basis
