extends Node3D
## What a bus in service has that one in the traffic has not (core/buses.gd): doors that
## open, and people on its seats. It hangs on the car that drives it (core/traffic_car.gd)
## and is gone with it.

const Doorway := preload("res://core/doorway.gd")
const Passengers := preload("res://core/passengers.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")
const Shapes := preload("res://core/shapes.gd")

## The middles of its doors along it, on the kerb's side, and where its wall is there (m):
## as content/base/vehicles/bus.json has them.
const DOORS := [-3.78, 0.64]
const WALL := 1.225
const LEAF := Vector3(0.035, 1.96, 0.54)
const OPENS_IN := 0.7
## How far a door is above the road, and the floor inside.
const STEP := 0.4
const FLOOR := 0.97

var car: Node3D
## (As a train has several: core/train.gd.)
var cars: Array[Node3D] = []
var doorways: Array[Node3D] = []
var leg := 0
## The stop it drives to, or stands at; for how long it has stood there; and how long it has
## been held up short of it (s).
var stop := 0
var standing := false
var stood := 0.0
var held := 0.0
var served := false
var _side := 1.0
var _open := 0.0
var _leaves: Array[MeshInstance3D] = []
var _inside: MeshInstance3D

static var _leaf: Mesh
static var _dark: Mesh


func setup(p_car: Node3D, side: float) -> void:
	car = p_car
	cars = [car]
	_side = side
	if _leaf == null:
		_make()
	_inside = MeshInstance3D.new()
	_inside.mesh = _dark
	_inside.position.x = side * WALL
	_inside.visible = false
	add_child(_inside)
	for z: float in DOORS:
		for half: float in [-1.0, 1.0]:
			var leaf := MeshInstance3D.new()
			leaf.mesh = _leaf
			leaf.position = Vector3(side * (WALL + 0.02), 1.5, z + half * LEAF.z)
			leaf.set_meta(&"half", half)
			leaf.visible = false
			leaf.visibility_range_end = 90.0
			add_child(leaf)
			_leaves.append(leaf)
		var door := Doorway.new()
		door.position = Vector3(side * (WALL + 0.25), STEP, z)
		door.set_meta(&"car", 0)
		door.set_meta(&"z", z)
		add_child(door)
		doorways.append(door)


## A leaf hangs from its outer edge; behind them it is dark, with a step and a pole.
static func _make() -> void:
	var batch := MeshBatcher.new()
	batch.put(Shapes.rounded_box(LEAF, 0.012), Transform3D(Basis(), Vector3(0, 0, LEAF.z * 0.5)), Color("1c2226"), "plastic")
	batch.put(Shapes.rounded_box(Vector3(LEAF.x + 0.01, LEAF.y - 0.22, LEAF.z - 0.1), 0.012), Transform3D(Basis(), Vector3(0, 0.02, LEAF.z * 0.5)), Color("54707a"), "plastic")
	_leaf = batch.build("Leaf").mesh
	batch = MeshBatcher.new()
	for z: float in DOORS:
		batch.put(Shapes.rounded_box(Vector3(0.03, 1.98, 1.08), 0.01), Transform3D(Basis(), Vector3(0.0, 1.5, z)), Color("15181a"), "plastic")
		batch.put(Shapes.rounded_box(Vector3(0.05, 0.05, 1.04), 0.015), Transform3D(Basis(), Vector3(0.0, 0.54, z)), Color("e0b23a"), "plastic")
		batch.put(Shapes.rounded_box(Vector3(0.05, 1.7, 0.045), 0.02), Transform3D(Basis(), Vector3(0.0, 1.5, z)), Color("e0b23a"), "plastic")
	_dark = batch.build("Inside").mesh


func doors(open: bool, delta: float, at_once := false) -> void:
	var before := _open
	_open = move_toward(_open, 1.0 if open else 0.0, INF if at_once else delta / OPENS_IN)
	if _open == before:
		return
	if before == 0.0:
		Audio.play_at("sounds/hiss.wav", global_position, -13.0, 1.5)
	_inside.visible = _open > 0.0
	for leaf in _leaves:
		leaf.visible = _open > 0.0
		# (Out and round on its hinge, flat against the side of the bus by the end of it.)
		var half: float = leaf.get_meta(&"half")
		leaf.rotation.y = (0.0 if half < 0.0 else PI) + half * _side * smoothstep(0.0, 1.0, _open) * 1.5
	for door in doorways:
		door.open(is_open())


func doors_move() -> bool:
	return _open > 0.0 and _open < 1.0


func is_open() -> bool:
	return _open > 0.8


# --- Who is aboard ------------------------------------------------------------------------

## As core/train.gd: x the car (there is one), y its seat, or -1 and -2 standing by a door.
func seat_at(seat: Vector2i) -> Transform3D:
	if seat.y < 0:
		return car.global_transform * Transform3D(Basis(Vector3.UP, -PI * 0.5 * _side), Vector3(0.1 * _side, FLOOR, DOORS[-1 - seat.y] + 0.3))
	return car._model.global_transform * car._model.seat_at(seat.y, _side)


func seat_by(door: Node3D) -> Vector2i:
	var z: float = door.get_meta(&"z")
	var best := Vector2i(0, -1 - DOORS.find(z))
	var least := INF
	for seat in range(1, car._model.seats.size()):
		var off := absf(float(car._model.seats[seat][2]) - z)
		if car._model.who_sits(seat) == null and off < least:
			least = off
			best = Vector2i(0, seat)
	return best


func door_nearest(at: Vector3) -> Node3D:
	return doorways[0] if doorways[0].global_position.distance_squared_to(at) < doorways[1].global_position.distance_squared_to(at) else doorways[1]


func fill(count: int, looks: Callable, dice: RandomNumberGenerator, kept := Vector2i(-1, -1)) -> void:
	Passengers.fill([car._model], [1], count, looks, dice, kept)


func aboard() -> int:
	return range(1, car._model.seats.size()).filter(func(seat: int) -> bool: return car._model.who_sits(seat) != null).size()
