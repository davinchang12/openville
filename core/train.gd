extends Node3D
## A train as you see it: two cars with a cab, back to back, and one between them. Where it
## is and how fast it goes is the timetable's business (core/railway.gd); this puts the cars
## on the rails there, opens the doors on the platform's side, seats people behind the
## windows, and is what happens to whoever is on the track all the same.
##
## Its cars always lie the same way along the line: at the end of it a train does not turn,
## it leaves with its other cab in front.

const RailLine := preload("res://core/rail_line.gd")
const RailTrack := preload("res://core/rail_track.gd")
const VehicleContact := preload("res://core/vehicle_contact.gd")
const VehicleStrike := preload("res://core/vehicle_strike.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")
const Shapes := preload("res://core/shapes.gd")
const Doorway := preload("res://core/doorway.gd")
const Passengers := preload("res://core/passengers.gd")

const KINDS: Array[String] = ["base.train_cab", "base.train_car", "base.train_cab"]
## From the middle of one car to the middle of the next, and of a car to its bogies (m).
const SPACING := 15.9
const BOGIES := 5.2
const HALF := SPACING * 1.5
const RAIL_TOP := 0.15
## A door leaf, how far it slides (m), and how long it takes (s).
const LEAF := Vector3(0.74, 2.1, 0.05)
const SLIDES := 0.7
const DOORS_IN := 1.0
const DOORS_SEEN := 110.0
const INSIDE_SEEN := 75.0
const INSIDE_LIT := 45.0
## Under this it is as good as standing, and solid to whoever walks into it (m/s).
const STILL := 1.2
## Heard: the motors, the wheels.
const HUM := -14.0

var cars: Array[Car] = []
var doorways: Array[Node3D] = []
var speed := 0.0
## 1 towards growing s, -1 back.
var way := 1.0
var s := 0.0
var _side := 1.0
var _open := 0.0
var _opens_on := 0.0  # the side that is open, in the line's space: -1, 1 (0: neither)
var _motor: AudioStreamPlayer3D
var _wheels: AudioStreamPlayer3D


## One car, as core/vehicle_contact.gd wants whatever touches a vehicle to be.
class Car extends AnimatableBody3D:
	var hull := AABB(Vector3(-1.32, 0.05, -7.86), Vector3(2.64, 3.5, 15.7))
	var mass := 60000.0
	var going := Vector3.ZERO
	var model: Node3D
	var leaves: MultiMesh
	var lamps := {}  # role -> [MeshInstance3D]
	var light: OmniLight3D
	## -1 where the car lies the other way round.
	var turned := 1.0

	func moving() -> Vector3:
		return going

	func spinning() -> float:
		return 0.0

	func shove(_change: Vector3, _turn: float, _by: Node3D = null) -> void:
		pass

	func nudge(_offset: Vector3) -> void:
		pass


## side: +1 where they keep to the right. kinds: Content.kinds("trains").
func setup(kinds: Dictionary, side: float) -> void:
	_side = side
	name = "Train"
	for k in KINDS.size():
		var car := Car.new()
		car.sync_to_physics = false
		car.top_level = true  # (each is put where it goes itself)
		car.collision_layer = 0
		car.collision_mask = 0
		car.turned = -1.0 if k == KINDS.size() - 1 else 1.0
		var def: Dictionary = kinds[KINDS[k]]
		car.model = Content.build_model(def["model"])
		car.add_child(car.model)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(2.6, 3.3, 15.6)
		shape.shape = box
		shape.position.y = 1.9
		car.add_child(shape)
		_hang_doors(car, def["doors"])
		_fit_lamps(car)
		_fit_out(car, k != 1)
		add_child(car)
		cars.append(car)
		for z: float in def["doors"]:
			var door := Doorway.new()
			door.set_meta(&"car", k)
			door.set_meta(&"z", z)
			add_child(door)
			doorways.append(door)
	_motor = Audio.loop_player("sounds/engine_electric.wav", -80.0, 90.0)
	_wheels = Audio.loop_player("sounds/rush.wav", -80.0, 140.0)
	for player: AudioStreamPlayer3D in [_motor, _wheels]:
		add_child(player)


# --- Its parts ----------------------------------------------------------------------------

static var _leaf: Mesh

func _hang_doors(car: Car, at: Array) -> void:
	if _leaf == null:
		var batch := MeshBatcher.new()
		batch.put(Shapes.rounded_box(Vector3(LEAF.z, LEAF.y, LEAF.x), 0.02), Transform3D(), Content.color("mustard"), "plastic")
		batch.put(Shapes.rounded_box(Vector3(LEAF.z + 0.012, 0.95, 0.42), 0.02), Transform3D(Basis(), Vector3(0, 0.38, 0)), Color("2c3a42"), "plastic")
		_leaf = batch.build("Leaf").mesh
	car.leaves = MultiMesh.new()
	car.leaves.transform_format = MultiMesh.TRANSFORM_3D
	car.leaves.mesh = _leaf
	car.leaves.instance_count = at.size() * 4
	car.set_meta(&"doors", at)
	var drawn := MultiMeshInstance3D.new()
	drawn.multimesh = car.leaves
	drawn.visibility_range_end = DOORS_SEEN
	drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drawn.custom_aabb = AABB(Vector3(-1.6, 0, -8), Vector3(3.2, 4, 16))
	car.add_child(drawn)
	_slide_doors(car)


func _slide_doors(car: Car) -> void:
	var n := 0
	for z: float in car.get_meta(&"doors"):
		for side: float in [-1.0, 1.0]:
			# (The walls lean in a little towards the roof, and the doors with them.)
			var open := smoothstep(0.0, 1.0, _open) if side == _opens_on * car.turned else 0.0
			for half: float in [-1.0, 1.0]:
				var at := Vector3(side * 1.285, 1.86, z + half * (LEAF.x * 0.5 + open * SLIDES))
				at.x += side * minf(open * 6.0, 1.0) * 0.045
				car.leaves.set_instance_transform(n, Transform3D(Basis(Vector3.BACK, side * 0.043), at))
				n += 1


func _fit_lamps(car: Car) -> void:
	for role: String in ["head_lamp", "tail_lamp"]:
		car.lamps[role] = []
		for side: int in [-1, 1]:
			var mesh: Mesh = car.model.cover(role, side)
			if mesh == null:
				continue
			var lamp := MeshInstance3D.new()
			lamp.mesh = mesh
			lamp.material_override = _glow(Color("fff6d8") if role == "head_lamp" else Color("ff2b1f"))
			lamp.visibility_range_end = 700.0
			lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			lamp.visible = false
			car.model.add_child(lamp)
			car.lamps[role].append(lamp)


static var _linings: Dictionary = {}

## What it is like inside: walls between the windows, a ceiling with a strip of light, poles
## by the doors. Seen from near by, and lit in the dark while someone can see it.
func _fit_out(car: Car, cab: bool) -> void:
	if not _linings.has(cab):
		var batch := MeshBatcher.new()
		var put := func(size: Vector3, at: Vector3, color: String, lean := 0.0, kind := "paint") -> void:
			batch.put(Shapes.rounded_box(size, minf(0.02, size[size.min_axis_index()] * 0.4)), Transform3D(Basis(Vector3.BACK, lean), at), Color(color), kind)
		var front := -4.95 if cab else -7.42
		var long := 7.42 - front
		var middle := (7.42 + front) * 0.5
		put.call(Vector3(2.16, 0.04, long), Vector3(0, 3.24, middle), "f1ece0")
		put.call(Vector3(0.3, 0.05, long - 1.0), Vector3(0, 3.2, middle), "fff6dc", 0.0, "light")
		var walls: Array[Vector2] = [Vector2(-3.36, 3.36), Vector2(5.04, 7.42)]
		if not cab:
			walls.append(Vector2(-7.42, -5.04))
		for side: float in [-1.0, 1.0]:
			for wall in walls:
				var at := (wall.x + wall.y) * 0.5
				put.call(Vector3(0.03, 0.74, wall.y - wall.x), Vector3(side * 1.225, 1.2, at), "e4ddcd", side * 0.043)
				put.call(Vector3(0.03, 0.5, wall.y - wall.x), Vector3(side * 1.135, 2.96, at), "f1ece0", side * 0.043)
			for z: float in [-3.3, 3.3, -5.08, 5.08]:
				if z > front:
					put.call(Vector3(0.045, 2.36, 0.045), Vector3(side * 0.62, 2.0, z), "f2b632")
		for end: float in ([7.42] if cab else [7.42, -7.42]):
			put.call(Vector3(2.3, 2.42, 0.04), Vector3(0, 2.02, end), "e4ddcd")
			put.call(Vector3(0.8, 2.0, 0.05), Vector3(0, 1.84, end - signf(end) * 0.01), "50606a")
		_linings[cab] = batch.build("Lining").mesh
	var lining := MeshInstance3D.new()
	lining.mesh = _linings[cab]
	lining.visibility_range_end = INSIDE_SEEN
	lining.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	car.add_child(lining)
	car.light = OmniLight3D.new()
	car.light.light_color = Color("fff1d6")
	car.light.light_energy = 1.1
	car.light.omni_range = 8.0
	car.light.omni_attenuation = 0.6
	car.light.position = Vector3(0, 2.9, 1.2 if cab else 0.0)
	car.light.visible = false
	car.add_child(car.light)


## The lights inside: on while it is dark, in the cars someone can see into.
func light_up(from: Vector3) -> void:
	for car in cars:
		var on := Materials.night > 0.25 and car.global_position.distance_to(from) < INSIDE_LIT
		if car.light.visible != on:
			car.light.visible = on


static var _glows: Dictionary = {}

static func _glow(color: Color) -> Material:
	if not _glows.has(color):
		var made := StandardMaterial3D.new()
		made.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		made.albedo_color = color
		_glows[color] = made
	return _glows[color]


# --- Where it is --------------------------------------------------------------------------

## Puts it with its middle at `p_s`, going (or about to go) `p_way` at `p_speed`. `drove`:
## it came from where it was a step ago, and did not just turn up here.
func place(line: RefCounted, p_s: float, p_way: float, p_speed: float, drove: bool, delta: float) -> void:
	if drove and p_s == s and p_way == way and p_speed == 0.0 and speed == 0.0:
		_hear(delta, true)
		return
	s = p_s
	if way != p_way or not drove:
		way = p_way
		for k in cars.size():
			for role: String in cars[k].lamps:
				for lamp: Node3D in cars[k].lamps[role]:
					# (The first car's cab looks to growing s, the last one's back.)
					lamp.visible = (cars[k].turned * way > 0.0) == (role == "head_lamp")
	speed = p_speed
	var solid := 8 if speed < STILL else 0
	for k in cars.size():
		var car := cars[k]
		var middle := s + (1 - k) * SPACING
		var front := _on_track(line, middle + BOGIES * car.turned)
		var rear := _on_track(line, middle - BOGIES * car.turned)
		var before := car.global_transform
		car.global_transform = Transform3D(Basis.looking_at((front - rear).normalized(), Vector3.UP), (front + rear) * 0.5)
		car.going = -car.global_basis.z * car.turned * way * speed
		if car.collision_layer != solid:
			car.collision_layer = solid
		if drove and speed > 0.05:
			_run_into(car, before, delta)
	global_position = cars[1].global_position
	_hear(delta, drove)


## Out of the world until it is needed again.
func put_away() -> void:
	doors(0.0, 0.0, true)
	visible = false
	for car in cars:
		car.collision_layer = 0
	for player: AudioStreamPlayer3D in [_motor, _wheels]:
		player.stop()


func bring_out() -> void:
	visible = true
	for player: AudioStreamPlayer3D in [_motor, _wheels]:
		player.play()


func _on_track(line: RefCounted, at: float) -> Vector3:
	return line.frame(at) * Vector3(RailTrack.side_at(line, at, way) * RailLine.TRACK * _side, RAIL_TOP, 0.0)


func _hear(delta: float, drove: bool) -> void:
	var fast := clampf(speed / 24.0, 0.0, 1.0)
	_motor.pitch_scale = 0.4 + fast * 0.9
	_motor.volume_db = lerpf(_motor.volume_db if drove else -40.0, HUM if speed > 0.1 else -30.0, minf(1.0, 4.0 * delta))
	_wheels.pitch_scale = 0.7 + fast * 0.5
	_wheels.volume_db = lerpf(-46.0, -4.0, sqrt(fast))


## The doors on a side of the line (-1 or 1, seen along growing s), or all shut (0).
func doors(side: float, delta: float, at_once := false) -> void:
	if side != 0.0 and _open == 0.0 and _opens_on != side:
		_opens_on = side
		Audio.play_at("sounds/hiss.wav", cars[1].global_position, -10.0, 1.3)
		for door in doorways:
			var car := cars[door.get_meta(&"car")]
			door.global_transform = car.global_transform * Transform3D(Basis(), Vector3(side * car.turned * 1.45, 0.82, door.get_meta(&"z")))
	var before := _open
	_open = move_toward(_open, 1.0 if side != 0.0 else 0.0, INF if at_once else delta / DOORS_IN)
	if _open == before:
		return
	for car in cars:
		_slide_doors(car)
	for door in doorways:
		door.open(is_open())
	if _open == 0.0:
		_opens_on = 0.0
		Audio.play_at("sounds/thud.wav", cars[1].global_position, -14.0, 1.4)


func is_open() -> bool:
	return _open > 0.8


# --- Who is on the track ------------------------------------------------------------------

func _run_into(car: Car, before: Transform3D, delta: float) -> void:
	var at := car.global_position
	for group: StringName in [&"vehicle", &"on_wheels"]:
		for other: Node3D in Nearby.around(group, at, 16.0):
			if not other.is_inside_tree() or other.get("water"):
				continue
			var hit := VehicleContact.meet(car, other, delta)
			if not hit.is_empty() and float(hit["closing"]) > 0.5 and is_instance_valid(other):
				other.knocked(hit["other"], hit["at"], -(hit["normal"] as Vector3), car)
	var reach := VehicleStrike.reach(car.hull)
	var was := before.affine_inverse()
	var now := car.global_transform.affine_inverse()
	for group: StringName in [&"npc", &"animal"]:
		for one: Node3D in Nearby.around(group, at, 10.0):
			if VehicleStrike.moved_onto(reach, was, now, one.global_position):
				one.struck(car.going, car)
	var you := get_tree().get_first_node_in_group("player") as Node3D
	if you and you.vehicle == null and not you.busy and VehicleStrike.moved_onto(reach, was, now, you.global_position):
		you.struck(car.going, car)


func whistle() -> void:
	var front := cars[0] if way > 0.0 else cars[-1]
	Audio.play_at("sounds/horn_ship.wav", front.global_position, -2.0, 1.9)


# --- Who is aboard ------------------------------------------------------------------------

## Where someone in a seat is, in the world. seat: x the car, y its seat; y -1 is standing
## by a door, -2 by the other.
func seat_at(seat: Vector2i) -> Transform3D:
	var car := cars[seat.x]
	if seat.y < 0:
		var z: float = car.get_meta(&"doors")[-1 - seat.y]
		return car.global_transform * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-0.25, 0.82, z))
	return car.model.global_transform * car.model.seat_at(seat.y, 1.0)


## The free seat nearest to a door, or a place to stand by it.
func seat_by(door: Node3D) -> Vector2i:
	var k: int = door.get_meta(&"car")
	var z: float = door.get_meta(&"z")
	var best := Vector2i(k, -1 - (cars[k].get_meta(&"doors") as Array).find(z))
	var least := INF
	for seat in range(first_seat(k), cars[k].model.seats.size()):
		var off := absf(float(cars[k].model.seats[seat][2]) - z)
		if cars[k].model.who_sits(seat) == null and off < least:
			least = off
			best = Vector2i(k, seat)
	return best


## The first seat of a car that is not the driver's.
func first_seat(k: int) -> int:
	return 1 if KINDS[k] == "base.train_cab" else 0


func door_nearest(at: Vector3) -> Node3D:
	var best := doorways[0]
	for door in doorways:
		if door.global_position.distance_squared_to(at) < best.global_position.distance_squared_to(at):
			best = door
	return best


func fill(count: int, looks: Callable, dice: RandomNumberGenerator, kept := Vector2i(-1, -1)) -> void:
	Passengers.fill(cars.map(func(car: Car) -> Node3D: return car.model), range(cars.size()).map(first_seat), count, looks, dice, kept)


func aboard() -> int:
	var out := 0
	for k in cars.size():
		for seat in range(first_seat(k), cars[k].model.seats.size()):
			out += 1 if cars[k].model.who_sits(seat) else 0
	return out


## Drivers in both cabs would be one too many: only the front one has somebody in it.
func man_the_cab(near: bool) -> void:
	for k: int in [0, 2]:
		var manned: bool = near and (cars[k].turned * way > 0.0)
		if manned != (cars[k].model.who_sits(0) != null):
			cars[k].model.sit(0, {} if manned else null, 1.0)
