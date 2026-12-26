extends Node3D
## The cars people have parked in the bays of the wide streets (core/street_mesh.gd paints
## those): near you they are vehicles like any other, to get into, to break into, to run into.
## Further off, where a vehicle is drawn by its stand-in anyway, only that is there, all of a
## kind in one draw. A few vehicles do for all of it: one you have left behind is put where the
## next is wanted.
##
## Which bays are taken, and by what, goes by the bay and not by the dice. Who else wants to
## stand at the kerb there (a bus, somebody of a mission's) finds it free.

const StreetMesh := preload("res://core/street_mesh.gd")
const Screen := preload("res://core/screen.gd")
const Plates := preload("res://core/plates.gd")
const VehicleScript := preload("res://core/vehicle.gd")

const LOOKS_EVERY := 0.2
## Drawn as far off as this (m), and looked up again after so many of your way.
const SEEN := 150.0
const MOVED := 6.0
## A vehicle this much before its own model would be seen (m), and at most so many of them.
const SOONER := 4.0
const MOST := 14
## How many bays of a hundred are taken.
const TAKEN := 58
const KINDS: Array[String] = ["base.hatchback", "base.sedan", "base.hatchback", "base.suv", "base.sedan", "base.pickup", "base.coupe"]
## Of each kind so many paints: more are more draws.
const PAINTS := 2
## Kept clear: around where buses stop, doors that cars come out of, and what a region puts
## somewhere (m).
const OFF_STOPS := 17.0
const OFF_DOORS := 10.0
const OFF_OFFICES := 24.0
## One that was run into stays until you are this far off (m).
const FORGOTTEN := 90.0

var world: Node
## Every bay with a car in it: {at: Transform3D, id, paint, key, gone}.
var _bays: Array[Dictionary] = []
var _drawn := {}  # [id, paint] -> MultiMesh
var _real := {}  # the number of a bay -> the vehicle that stands in it
var _near := PackedInt32Array()
var _at := Vector3.INF
var _look_in := 0.0
var _laid := false


func setup(p_world: Node) -> void:
	world = p_world


## Which bays there are and what stands in them: once all the rest of the world is there.
func _lay() -> void:
	_laid = true
	var keep_off: Array = []  # [where, how far]
	var buses: Node = world.systems.get("buses")
	for line: RefCounted in buses.lines if buses else []:
		for stop: Dictionary in line.stops:
			keep_off.append([(stop["at"] as Transform3D).origin, OFF_STOPS])
	for house: Node3D in world.houses + ([world.home] if world.home else []):
		keep_off.append([house.global_position, OFF_DOORS])
	for one: Dictionary in world.landmarks:
		keep_off.append([one["pos"], OFF_OFFICES])
	for spot: Vector3 in world._spawn_points():
		keep_off.append([spot, OFF_DOORS])
	for bay: Transform3D in StreetMesh.bays(world._plan(), world.city_cfg, world._driving_side()):
		var key := "bay:%d,%d" % [roundi(bay.origin.x), roundi(bay.origin.z)]
		var luck := absi(hash(key))
		if luck % 100 >= TAKEN or keep_off.any(func(one: Array) -> bool: return bay.origin.distance_to(one[0]) < one[1]):
			continue
		var id := KINDS[(luck / 100) % KINDS.size()]
		if not Content.vehicles.has(id):
			continue
		var paints: Array = Content.vehicles[id].get("paints", [])
		var paint := "" if paints.is_empty() else String(paints[(luck / 1000) % mini(PAINTS, paints.size())])
		# (Nobody parks to the centimetre.)
		var sloppy := Transform3D(Basis(Vector3.UP, ((luck / 7) % 100 - 50) * 0.0006), Vector3(((luck / 11) % 100 - 50) * 0.0014, 0.0, ((luck / 13) % 100 - 50) * 0.009))
		_bays.append({"at": bay * sloppy, "id": id, "paint": paint, "key": key, "gone": false})
	set_physics_process(not _bays.is_empty())


func _physics_process(delta: float) -> void:
	_look_in -= delta
	if _look_in > 0.0:
		return
	_look_in = LOOKS_EVERY
	var eye := get_viewport().get_camera_3d()
	if eye:
		_look(eye.global_position, false)


## All there round a place, at once (for a picture).
func settle(at: Vector3) -> void:
	_at = Vector3.INF
	for k in MOST:
		_look(at, true)


func _look(from: Vector3, at_once: bool) -> void:
	if not _laid:
		_lay()
	_given_way()
	if _at.distance_to(from) > MOVED:
		_at = from
		_near.clear()
		for i in _bays.size():
			if (_bays[i]["at"] as Transform3D).origin.distance_to(from) < SEEN:
				_near.append(i)
			elif _bays[i]["gone"] and (_bays[i]["at"] as Transform3D).origin.distance_to(from) > SEEN * 1.6:
				_bays[i]["gone"] = false  # (somebody else has parked there since)
		_draw()
	var wanted := -1
	var least := Content.vehicle_detail() + SOONER
	for i in _near:
		var far := (_bays[i]["at"] as Transform3D).origin.distance_to(from)
		if far < least and not _bays[i]["gone"] and not _real.has(i):
			least = far
			wanted = i
	if wanted >= 0 and (at_once or Screen.my_turn()):
		_stand(wanted, from)


# --- Vehicles ---------------------------------------------------------------------------------

func _stand(number: int, from: Vector3) -> void:
	var bay: Dictionary = _bays[number]
	if not _is_free(bay["at"]):
		bay["gone"] = true
		_draw()
		return
	var car := _spare(bay, from)
	if car == null:
		if _real.size() >= MOST and not _let_go(from):
			return
		car = VehicleScript.new()
		car.paint = bay["paint"]
		car.setup(bay["id"], Content.vehicles[bay["id"]], bay["key"])
		car.transform = bay["at"]
		add_child(car)
	car.home = bay["at"]
	_real[number] = car
	_draw()


## One of the same make and color that is left behind, put there.
func _spare(bay: Dictionary, from: Vector3) -> CharacterBody3D:
	for number: int in _real:
		var car: CharacterBody3D = _real[number]
		if _bays[number]["id"] == bay["id"] and _bays[number]["paint"] == bay["paint"] and _is_left(number, from) and _as_new(car):
			_real.erase(number)
			_is_now(car, bay["key"])
			car.global_transform = bay["at"]
			car.reset_physics_interpolation()
			return car
	return null


## Another car than the one it was: its own number, and its own lock.
func _is_now(car: CharacterBody3D, key: String) -> void:
	car.key = key
	car.plate = Plates.of(key)
	car.security.setup(car, car.def, key)


func _let_go(from: Vector3) -> bool:
	var least := 0.0
	var furthest := -1
	for number: int in _real:
		var far: float = _real[number].global_position.distance_to(from)
		if far > least and _is_left(number, from):
			least = far
			furthest = number
	if furthest < 0:
		return false
	_real[furthest].queue_free()
	_real.erase(furthest)
	return true


## So far behind that its stand-in is as good.
func _is_left(number: int, from: Vector3) -> bool:
	var car: Node3D = _real[number]
	return car.global_position.distance_to(from) > (Content.vehicle_detail() + SOONER * 2.0 if _as_new(car) else FORGOTTEN)


func _as_new(car: Node3D) -> bool:
	return car.health >= 100.0 and not car.security.window_broken and car.global_position.distance_to(car.home.origin) < 0.3


func _is_free(at: Transform3D) -> bool:
	for group: StringName in [&"vehicle", &"on_wheels"]:
		for other: Node3D in Nearby.around(group, at.origin, 5.0):
			if other.get_parent() != self and _overlap(at, other):
				return false
	return true


func _overlap(at: Transform3D, other: Node3D) -> bool:
	var off := at.affine_inverse() * other.global_position
	return absf(off.x) < 1.7 and absf(off.z) < 4.6 and absf(off.y) < 2.0


## Yours is kept as any you took is; and where somebody else has come to stand, this one is gone.
func _given_way() -> void:
	for number: int in _real.keys():
		if not is_instance_valid(_real[number]) or _real[number].is_queued_for_deletion():
			_forget(number)
			continue
		var car: CharacterBody3D = _real[number]
		if car == world.player.vehicle or car.driver != null:
			_forget(number)
			world.adopt_vehicle(car)
		elif _as_new(car):
			for other: Node3D in Nearby.around(&"vehicle", car.global_position, 4.0):
				# (Not one that was driven up to it.)
				if other != car and other != world.player.vehicle and other.get_parent() != self and absf(other.speed) < 0.3 \
						and not String(other.key).begins_with("taken:") and _overlap(car.global_transform, other):
					_forget(number)
					car.queue_free()
					break


func _forget(number: int) -> void:
	_real.erase(number)
	_bays[number]["gone"] = true


# --- Stand-ins --------------------------------------------------------------------------------

func _draw() -> void:
	var where := {}
	for i in _near:
		var bay: Dictionary = _bays[i]
		if bay["gone"] or _real.has(i):
			continue
		var kind := [bay["id"], bay["paint"]]
		if not where.has(kind):
			where[kind] = []
		where[kind].append(bay["at"])
	for kind: Array in where:
		if not _drawn.has(kind):
			_drawn[kind] = _stand_in(kind[0], kind[1])
	for kind: Array in _drawn:
		var many: MultiMesh = _drawn[kind].multimesh
		var there: Array = where.get(kind, [])
		_drawn[kind].visible = not there.is_empty()
		if many.instance_count < there.size():
			many.instance_count = there.size() + 8
		many.visible_instance_count = there.size()
		var box := AABB()
		for k in there.size():
			many.set_instance_transform(k, there[k])
			var one := AABB((there[k] as Transform3D).origin, Vector3.ZERO).grow(3.0)
			box = one if k == 0 else box.merge(one)
		_drawn[kind].custom_aabb = box


## (What a vehicle is drawn by from afar: core/recipe.gd.)
func _stand_in(id: String, paint: String) -> MultiMeshInstance3D:
	var recipe := Content.recipe(Content.vehicles[id].get("model", {}), paint)
	var out := MultiMeshInstance3D.new()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	for drawn: Dictionary in recipe["drawn"]:
		if drawn["what"] == "" and drawn["from"] > 0.0:
			many.mesh = drawn["mesh"]
			out.material_override = drawn["material"]
	out.multimesh = many
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if Materials.high_quality else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(out)
	return out
