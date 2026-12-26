extends Node3D
## Boats that go about by themselves off the coast, by the hour: trawlers out before it is
## light and home by evening, sails and fast boats when the sun is up, somebody fishing from
## a dinghy, hardly anyone at night. Only ever a few, and only round you while you can see
## them: they come up where the water is out of sight or far off, and are gone behind you. In
## the streets and out in the country there are none, and nothing is asked for.
##
## A boat taken from its skipper is yours to keep like any other (main.gd `adopt_vehicle`).

const Boat := preload("res://core/boat.gd")
const Skipper := preload("res://core/skipper.gd")
const Population := preload("res://core/population.gd")

## How many there are at each two hours from midnight, and of which how much of the day's
## (id: twelve shares), how hard they drive, whether they stop to fish.
const COUNT := [1, 1, 2, 3, 3, 4, 4, 4, 4, 3, 2, 1]
const WHO := {
	"base.trawler": {"hours": [2, 3, 5, 4, 2, 1, 1, 1, 2, 2, 1, 2], "pace": 0.75, "fishes": true},
	"base.skiff": {"hours": [0, 0, 1, 3, 3, 2, 1, 1, 2, 2, 1, 0], "pace": 0.45, "fishes": true},
	"base.yacht": {"hours": [0, 0, 0, 1, 2, 3, 4, 4, 3, 2, 1, 0], "pace": 0.9, "fishes": false},
	"base.speedboat": {"hours": [0, 0, 0, 0, 1, 2, 3, 3, 3, 2, 1, 0], "pace": 0.62, "fishes": false},
	"base.jet_ski": {"hours": [0, 0, 0, 0, 1, 3, 4, 4, 3, 1, 0, 0], "pace": 0.7, "fishes": false},
}
## On a phone this much of them.
const SMALL_DEVICE := 0.6
const LOOK := 0.7
const NEAR := 95.0
const FAR := 230.0
const GONE := 290.0
const TRIES := 5
const DEEP := 3.0
## By the sea is where there is water that deep this near (m), looked for each time you have
## come this much further.
const BY_THE_SEA := 110.0
const MOVED := 12.0

var boats: Array[Node3D] = []
var _world: Node
var _dice := RandomNumberGenerator.new()
var _look_in := 1.0
var _asked_at := Vector3.INF
var _by_the_sea := false


func setup(world: Node) -> void:
	_world = world
	_dice.seed = randi()
	set_process(world.water != null)


## How many there should be about at this hour.
func wanted() -> int:
	return roundi(Population.at_hour(COUNT, _world.day_night.time_of_day) * (1.0 if Materials.high_quality else SMALL_DEVICE))


func _process(delta: float) -> void:
	_look_in -= delta
	if _look_in > 0.0:
		return
	_look_in = LOOK
	var eye: Vector3 = _world.player.global_position
	if not by_the_sea(eye):
		if not boats.is_empty():
			_let_go(eye, true)
		return
	_let_go(eye)
	if boats.size() < wanted():
		_send_one(eye)


func by_the_sea(eye: Vector3) -> bool:
	if _asked_at.distance_squared_to(eye) > MOVED * MOVED:
		_asked_at = eye
		_by_the_sea = false
		for i in 9:
			var out := Vector2.from_angle(TAU * i / 8.0) * (BY_THE_SEA if i > 0 else 0.0)
			if _world.water.over_ground(eye.x + out.x, eye.z + out.y) > DEEP:
				_by_the_sea = true
				break
	return _by_the_sea


## Those far behind; `all`: every one nobody sees go.
func _let_go(eye: Vector3, all := false) -> void:
	var camera := get_viewport().get_camera_3d()
	for i in range(boats.size() - 1, -1, -1):
		var boat := boats[i]
		if not is_instance_valid(boat):
			boats.remove_at(i)
			continue
		if boat.driver != null:  # (yours now)
			boats.remove_at(i)
			_world.adopt_vehicle(boat)
			continue
		if boat.global_position.distance_to(eye) > GONE or (all and not (camera and camera.is_position_in_frustum(boat.global_position + Vector3.UP))):
			boat.queue_free()
			boats.remove_at(i)


## One more on the water, where it is not seen to appear.
func _send_one(eye: Vector3) -> void:
	var camera := get_viewport().get_camera_3d()
	for k in TRIES:
		var way := _dice.randf() * TAU
		var far := _dice.randf_range(NEAR, FAR)
		var at := Vector3(eye.x + cos(way) * far, _world.world_gen.sea_level, eye.z + sin(way) * far)
		if _world.world_gen.height(at.x, at.z) > at.y - DEEP:
			continue
		if camera and far < 200.0 and camera.is_position_in_frustum(at + Vector3.UP):
			continue
		if Nearby.around(&"boat", at, 20.0).any(func(other: Node3D) -> bool: return other.global_position.distance_to(at) < 20.0):
			continue
		send(_who(), at, _dice.randf() * TAU)
		return


func _who() -> String:
	var hour: float = _world.day_night.time_of_day
	var sum := 0.0
	for id: String in WHO:
		sum += Population.at_hour(WHO[id]["hours"], hour)
	var left := _dice.randf() * sum
	for id: String in WHO:
		left -= Population.at_hour(WHO[id]["hours"], hour)
		if left <= 0.0:
			return id
	return "base.trawler"


## Puts one there with somebody at the helm.
func send(id: String, at: Vector3, yaw: float) -> Node3D:
	var def: Dictionary = Content.vehicles[id]
	var boat: Node3D = Boat.new()
	boat.paint = Content.paint_for(def, "%s %d" % [id, _dice.randi()])
	boat.setup(id, def, "sea")
	boat.position = Vector3(at.x, _world.world_gen.sea_level, at.z)
	boat.rotation.y = yaw
	add_child(boat)
	var skipper := Skipper.new(_world, boat, _dice.randi())
	skipper.pace = WHO[id]["pace"]
	skipper.fishes = WHO[id]["fishes"]
	boat.pilot = skipper
	boat.speed = 3.0
	boats.append(boat)
	return boat
