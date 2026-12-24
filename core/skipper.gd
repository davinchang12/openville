extends RefCounted
## Who has the helm of a boat that goes about by itself (core/sea_traffic.gd). They look at
## the water ahead of them, not at a route: the deepest way that leads about where they want
## to go, round other boats, off the shore. Shot at, or rammed, they open the throttle and
## make for the open sea. Put over the side, or with the boat gone under them, they swim.

const Humanoid := preload("res://core/humanoid.gd")

## The ways looked down, off the way they want (rad), and how far down each (m).
const LOOKS := [0.0, 0.4, -0.4, 0.9, -0.9, 1.6, -1.6, 2.4]
const AHEAD := [16.0, 34.0, 60.0]
const EVERY := 0.4
const FRIGHT := 25.0
const LEG := 170.0  # m to the next place they make for
## Lying still over the fish, and between two such places (s).
const FISHES := Vector2(40.0, 90.0)

var world: Node
var body: Humanoid
## How much of the throttle they like, and whether they stop to fish.
var pace := 0.7
var fishes := false
var goal := Vector3.INF
var scared := 0.0
var _boat: Node3D
var _dice := RandomNumberGenerator.new()
var _look_in := 0.0
var _way := 0.0
var _clear := 1.0
var _still := 0.0
var _health := 100.0


func _init(p_world: Node, boat: Node3D, own: int) -> void:
	world = p_world
	_boat = boat
	_dice.seed = own
	_health = boat.health
	_way = boat.rotation.y
	body = Humanoid.new()
	var shirts := ["white", "wall_sky", "red", "mustard", "navy", "teal_dark"]
	var skins := ["skin_light", "skin_tan", "skin_medium", "skin_dark"]
	body.configure(shirts[_dice.randi() % shirts.size()], ["denim", "wall_sand", "dark"][_dice.randi() % 3], skins[_dice.randi() % skins.size()])
	body.pose = boat.sitting()
	boat.add_child(body)


## What the boat asks for each step: throttle, wheel, nothing more.
func hands(boat: Node3D) -> Vector3:
	var delta: float = boat.get_physics_process_delta_time()
	body.global_transform = boat.saddle()
	if boat.health < _health - 0.5 or boat.last_impact > 4.0:
		scared = FRIGHT
		_still = 0.0
	_health = boat.health
	scared = maxf(0.0, scared - delta)
	if _still > 0.0 and scared == 0.0:
		_still -= delta
		return Vector3.ZERO
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = EVERY
		_look_ahead(boat)
	var wrong := wrapf(_way - boat.rotation.y, -PI, PI)
	var throttle := (1.0 if scared > 0.0 else pace) * clampf(1.15 - absf(wrong) * 0.6, 0.3, 1.0) * _clear
	return Vector3(throttle, clampf(wrong * 1.8, -1.0, 1.0), 0.0)


func _look_ahead(boat: Node3D) -> void:
	var here := boat.global_position
	if goal == Vector3.INF or Vector2(goal.x - here.x, goal.z - here.z).length() < 22.0:
		if goal != Vector3.INF and fishes:
			_still = _dice.randf_range(FISHES.x, FISHES.y)
		goal = _next(here)
	var want := atan2(here.x - goal.x, here.z - goal.z)
	var best := -INF
	var needs: float = boat.draws() + 1.0
	for off: float in LOOKS:
		var way := want + off
		var out := Vector3(-sin(way), 0.0, -cos(way))
		var worth := -absf(off) - 0.35 * absf(wrapf(way - boat.rotation.y, -PI, PI))
		var open := 1.0
		for far: float in AHEAD:
			if _depth(here + out * far) < needs:
				worth -= 90.0 / far
				open = minf(open, far / AHEAD[-1])
		for other: Node3D in Nearby.around(&"boat", here + out * 24.0, 16.0):
			if other != boat and not other.sunk and other.global_position.distance_to(here + out * 24.0) < 16.0:
				worth -= 2.0
				open = minf(open, 0.5)
		if worth > best:
			best = worth
			_way = way
			_clear = clampf(open, 0.35, 1.0)


func _depth(at: Vector3) -> float:
	return world.water.over_ground(at.x, at.z)


## Somewhere further along with water under it; scared, wherever it is deepest.
func _next(here: Vector3) -> Vector3:
	var best := here + Vector3(LEG, 0.0, 0.0)
	var most := -INF
	for k in 10:
		var way := _dice.randf() * TAU
		var spot := here + Vector3(cos(way), 0.0, sin(way)) * LEG * _dice.randf_range(0.6, 1.0)
		var deep := _depth(spot)
		if deep < 3.0:
			continue
		# (Not over and over the same water, and not out of sight of land.)
		var worth := _dice.randf() * 10.0 - maxf(0.0, deep - 30.0) * 0.3 + (deep if scared > 0.0 else 0.0)
		if worth > most:
			most = worth
			best = spot
	return best


## Over the side: thrown out, or the boat has gone down.
func abandon() -> void:
	if not is_instance_valid(_boat) or _boat.pilot != self:
		return
	_boat.pilot = null
	var at: Vector3 = _boat.global_position + _boat.global_basis.x * (_boat._half.y + 1.2)
	var swimmer := Swimmer.new()
	swimmer.world = world
	swimmer.body = body
	body.get_parent().remove_child(body)
	world.add_child(swimmer)
	swimmer.global_position = Vector3(at.x, world.water.level, at.z)
	body.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, -1.35, 0.0))
	swimmer.add_child(body)
	body.set_pose("swim")
	Audio.play_at("sounds/splash.wav", at, -4.0)


## Somebody in the water without their boat: they strike out for where it gets shallow, and
## are gone once nobody is near or they have ground under their feet.
class Swimmer extends Node3D:
	const SPEED := 1.1
	const FORGOTTEN := 130.0
	const STANDS := 1.3
	var world: Node
	var body: Node3D
	var _way := Vector3.ZERO
	var _look_in := 0.0

	func _process(delta: float) -> void:
		_look_in -= delta
		if _look_in <= 0.0:
			_look_in = 2.0
			_look_for_land()
			if global_position.distance_to(world.player.global_position) > FORGOTTEN:
				queue_free()
				return
		global_position += _way * SPEED * delta
		global_position.y = world.water.level + world.water.swell(global_position.x, global_position.z).y
		if _way != Vector3.ZERO:
			rotation.y = lerp_angle(rotation.y, atan2(-_way.x, -_way.z), minf(1.0, 2.0 * delta))
		body.swim(SPEED if _way != Vector3.ZERO else 0.0, delta)

	func _look_for_land() -> void:
		var here: float = world.water.over_ground(global_position.x, global_position.z)
		if here < STANDS:
			_way = Vector3.ZERO  # (they stand there and wring out their shirt)
			return
		var least := INF
		for far: float in [30.0, 90.0, 200.0]:
			for k in 12:
				var out := Vector3(cos(TAU * k / 12.0), 0.0, sin(TAU * k / 12.0))
				var deep: float = world.water.over_ground(global_position.x + out.x * far, global_position.z + out.z * far)
				if deep < least - 0.2:
					least = deep
					_way = out
			if least < STANDS:
				return
