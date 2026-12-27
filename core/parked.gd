extends Node3D
## The cars people have parked along the streets, in the bays core/street_mesh.gd paints: near
## you they are vehicles like any other, to get into, to break into, to run into. Further off,
## where a vehicle is drawn by its stand-in anyway, only that is there, all of a kind in one
## draw. A few vehicles do for all of it: one you have left behind is put where the next is
## wanted.
##
## How many of the bays are taken is the district's business and the hour's (region
## "city.districts.<id>.parked", or else "city.streets.parked": twelve numbers, one for each two
## hours from midnight, so many bays of a hundred): a street of houses is full by night, one of
## offices by day. Which of them, and by what, goes by the bay and not by the dice, so whoever
## leaves in the morning is back in the evening. Whoever comes or goes while you can see it drives
## there (core/trips.gd): a car of the traffic that stands in a bay is one of these from then on, and
## one of these that somebody gets into is one of the traffic's.
##
## Nobody parks before a drive, a garage, a hydrant or a bus stop, and none of the bays is near
## a corner or a crossing. Who else wants to stand at the kerb there (somebody of a mission's)
## finds it free.

const StreetMesh := preload("res://core/street_mesh.gd")
const Screen := preload("res://core/screen.gd")
const CarShade := preload("res://core/car_shade.gd")
const CityLots := preload("res://core/city_lots.gd")
const Plates := preload("res://core/plates.gd")
const Population := preload("res://core/population.gd")
const VehicleScript := preload("res://core/vehicle.gd")

const LOOKS_EVERY := 0.2
## Drawn as far off as this (m), and looked up again after so many of your way.
const SEEN := 150.0
const SEEN_SMALL := 95.0  # (on a small device)
const MOVED := 6.0
const CELL := 48.0
## A vehicle this much before its own model would be seen (m), and at most so many of them.
const SOONER := 4.0
const MOST := 14
## Only this near has one of them all there is to it (m). A street has more of them than anything
## else on wheels, and nobody looks at the far ones. (On a phone core/up_close.gd sees to that.)
const CLOSE := 9.0
## How many bays of a hundred are taken, where a region does not say.
const TAKEN := [58]
const KINDS: Array[String] = ["base.hatchback", "base.sedan", "base.hatchback", "base.suv", "base.sedan", "base.pickup", "base.coupe"]
## Of each kind a few paints, for each is a draw: such that one car in four is white, silver or grey.
const PAINTS := {
	"base.hatchback": ["red", "silver", "awning_blue"], "base.sedan": ["navy", "wall_grey", "brick"], "base.suv": ["teal_dark", "white"],
	"base.pickup": ["brick", "dark"], "base.coupe": ["yellow", "dark"],
}
## Kept clear: around where buses stop, doors that cars come out of, and what a region puts
## somewhere (m).
const OFF_STOPS := 20.0
const OFF_DOORS := 10.0
const OFF_OFFICES := 24.0
## One that was run into stays until you are this far off (m).
const FORGOTTEN := 90.0

var world: Node
## Every bay somebody may leave a car in: {at: Transform3D, id, paint, key, luck: it is taken
## where so many of a hundred are}.
var _bays: Array[Dictionary] = []
var _cells := {}  # Vector2i of CELL metres -> the numbers of the bays in it
## The number of a bay that is in sight -> is there a car in it; and those whose car is gone.
var _in_sight := {}
var _gone := {}
## Bays somebody has left or come to in sight -> is there a car in it now; what stood in it before,
## to be back once you are gone; and bays kept for somebody on their way.
var _told := {}
var _was := {}
var _kept := {}
var _kinds := {}  # [id, paint] of all the bays
var _drawn := {}  # [id, paint] -> MultiMesh
var _shades := {}  # id -> what throws the shadows of those, where there are any
var _real := {}  # the number of a bay -> the vehicle that stands in it
var _near := PackedInt32Array()
var _at := Vector3.INF
var _look_in := 0.0
var _laid := false
var _plain := RenderingServer.get_current_rendering_method() == "gl_compatibility"


func setup(p_world: Node) -> void:
	world = p_world


## Which bays there are and what stands in them: once all the rest of the world is there.
func _lay() -> void:
	_laid = true
	var keep_off := {}  # Vector2i of CELL metres -> [[where, how far]]
	for one: Array in _kept_clear():
		var at := Vector2(one[0].x, one[0].z)
		var from := Vector2i(((at - Vector2.ONE * one[1]) / CELL).floor())
		var to := Vector2i(((at + Vector2.ONE * one[1]) / CELL).floor())
		for x in range(from.x, to.x + 1):
			for z in range(from.y, to.y + 1):
				keep_off.get_or_add(Vector2i(x, z), []).append([at, one[1]])
	for bay: Transform3D in StreetMesh.bays(world._plan(), world.city_cfg, world._driving_side()):
		var at := Vector2(bay.origin.x, bay.origin.z)
		if (keep_off.get(Vector2i((at / CELL).floor()), []) as Array).any(func(one: Array) -> bool: return at.distance_to(one[0]) < one[1]):
			continue
		var key := "bay:%d,%d" % [roundi(bay.origin.x), roundi(bay.origin.z)]
		var luck := int(rand_from_seed(hash(key))[0])  # (a hash alone gives neighbours the same car)
		var id := KINDS[(luck / 100) % KINDS.size()]
		if not Content.vehicles.has(id):
			continue
		var paint := String(PAINTS[id][(luck / 1000) % PAINTS[id].size()])
		# (Nobody parks to the centimetre.)
		var sloppy := Transform3D(Basis(Vector3.UP, ((luck / 7) % 100 - 50) * 0.0006), Vector3(((luck / 11) % 100 - 50) * 0.0014, 0.0, ((luck / 13) % 100 - 50) * 0.009))
		add_bay(bay * sloppy, id, paint, key, luck % 100)
	set_physics_process(not _bays.is_empty())


func add_bay(at: Transform3D, id: String, paint: String, key: String, luck := 0) -> void:
	var cell := _cell(at.origin)
	if not _cells.has(cell):
		_cells[cell] = PackedInt32Array()
	_cells[cell].append(_bays.size())
	_bays.append({"at": at, "id": id, "paint": paint, "key": key, "luck": luck})
	_kinds[[id, paint]] = true


func forget_bays() -> void:
	_bays.clear()
	_cells.clear()
	_kinds.clear()
	_in_sight.clear()
	_gone.clear()
	_near.clear()
	_told.clear()
	_was.clear()
	_kept.clear()


static func _cell(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / CELL), floori(at.z / CELL))


## [where, how far round it no car is left].
func _kept_clear() -> Array:
	var out: Array = []
	var buses: Node = world.systems.get("buses")
	for line: RefCounted in buses.lines if buses else []:
		for stop: Dictionary in line.stops:
			out.append([(stop["at"] as Transform3D).origin, OFF_STOPS])
	for house: Node3D in world.houses + ([world.home] if world.home else []):
		out.append([house.global_position, OFF_DOORS])
	for one: Dictionary in world.landmarks:
		out.append([one["pos"], OFF_OFFICES])
	for spot: Vector3 in world._spawn_points():
		out.append([spot, OFF_DOORS])
	if "lots" in world.city:
		out.append_array(world.city.lots.kept_clear())
	for prop: Dictionary in world.city.get_meta("props", []):
		if CityLots.OFF_THINGS.has(prop["kind"]):
			out.append([prop["pos"], CityLots.OFF_THINGS[prop["kind"]]])
	return out


## Is there a car in it at this hour?
func _is_taken(number: int) -> bool:
	return _bays[number]["luck"] < Population.at_hour(_table((_bays[number]["at"] as Transform3D).origin), world.day_night.time_of_day)


func _table(at: Vector3) -> Array:
	var plan: RefCounted = world._plan()
	var table: Array = world.city_cfg.get("streets", {}).get("parked", TAKEN)
	if world.city_cfg.has("districts"):
		table = world.city_cfg["districts"].get(plan.district(plan.nearest_block(Vector2(at.x, at.z))), {}).get("parked", table)
	return table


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
		_who_is_there(from)
		_draw()
	var wanted := -1
	var least := Content.vehicle_detail() + SOONER
	for i in _near:
		var far := (_bays[i]["at"] as Transform3D).origin.distance_to(from)
		if far < least and not _gone.has(i) and not _real.has(i):
			least = far
			wanted = i
	if wanted >= 0 and (at_once or Screen.my_turn()):
		_stand(wanted, from)
	if not _plain:
		for number: int in _real:
			var car: CharacterBody3D = _real[number]
			car._model.be_close(car.global_position.distance_to(from) < CLOSE)


## The bays in sight that are taken. (Whether one is, is settled when it comes into sight.)
func _who_is_there(from: Vector3) -> void:
	var seen := SEEN if Materials.high_quality else SEEN_SMALL
	var before := _in_sight
	_in_sight = {}
	_near.clear()
	var low := _cell(from - Vector3(seen, 0, seen))
	var high := _cell(from + Vector3(seen, 0, seen))
	for x in range(low.x, high.x + 1):
		for z in range(low.y, high.y + 1):
			for i: int in _cells.get(Vector2i(x, z), PackedInt32Array()):
				if (_bays[i]["at"] as Transform3D).origin.distance_to(from) > seen:
					continue
				var taken: bool = before[i] if before.has(i) else _told[i] if _told.has(i) else _is_taken(i)
				_in_sight[i] = taken
				if taken:
					_near.append(i)
	for i: int in _gone.keys():
		if (_bays[i]["at"] as Transform3D).origin.distance_to(from) > seen * 1.6:
			_gone.erase(i)  # (somebody else has parked there since)
	for i: int in _told.keys():
		if not _kept.has(i) and not _real.has(i) and (_bays[i]["at"] as Transform3D).origin.distance_to(from) > seen * 1.6:
			_told.erase(i)
			if _was.has(i):
				_bays[i] = _was[i]
				_was.erase(i)


# --- Vehicles ---------------------------------------------------------------------------------

func _stand(number: int, from: Vector3) -> void:
	var bay: Dictionary = _bays[number]
	if not _is_free(bay["at"]):
		_gone[number] = true
		_draw()
		return
	var car := _spare(bay, from)
	if car == null:
		if _real.size() >= MOST and not _let_go(from):
			return
		car = VehicleScript.new()
		car.paint = bay["paint"]
		car.plate = bay.get("plate", "")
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
			if bay.has("plate"):
				car.plate = bay["plate"]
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
			car._model.be_close(true)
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
	_gone[number] = true


# --- Those that come and go -------------------------------------------------------------------

## The bays with their middle within `wide` of the line between two places.
func bays_by(from: Vector3, to: Vector3, wide: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	var low := _cell(Vector3(minf(a.x, b.x) - wide, 0.0, minf(a.y, b.y) - wide))
	var high := _cell(Vector3(maxf(a.x, b.x) + wide, 0.0, maxf(a.y, b.y) + wide))
	for x in range(low.x, high.x + 1):
		for z in range(low.y, high.y + 1):
			for i: int in _cells.get(Vector2i(x, z), PackedInt32Array()):
				var at: Vector3 = (_bays[i]["at"] as Transform3D).origin
				var here := Vector2(at.x, at.z)
				if Geometry2D.get_closest_point_to_segment(here, a, b).distance_to(here) < wide:
					out.append(i)
	return out


func bay_at(number: int) -> Transform3D:
	return _bays[number]["at"]


## The next bay on (`on` 1, the way a car stands in it) or behind (-1), or -1 where the row ends.
func next_to(number: int, on: float) -> int:
	var at: Transform3D = _bays[number]["at"]
	for other: int in [number - 1, number + 1]:
		if other < 0 or other >= _bays.size():
			continue
		var off: Vector3 = (_bays[other]["at"] as Transform3D).origin - at.origin
		if off.length() < StreetMesh.BAY + 1.0 and off.dot(-at.basis.z) * on > 0.0:
			return other
	return -1


## Does one of those people have parked stand in it, or will in a moment?
func has_car(number: int) -> bool:
	return _kept.has(number) or (_in_sight.get(number, false) and not _gone.has(number))


## Is it in sight, empty and nobody's?
func is_open(number: int) -> bool:
	return _in_sight.has(number) and not has_car(number) and _is_free(_bays[number]["at"])


## So many bays of a hundred are taken there at this hour.
func share_at(at: Vector3) -> float:
	var there := bays_by(at, at, CELL)
	var taken := 0
	for i in there:
		taken += int(has_car(i))
	return 100.0 * taken / maxf(1.0, there.size())


func wanted_at(at: Vector3) -> float:
	return Population.at_hour(_table(at), world.day_night.time_of_day)


## Nobody else is to take it.
func keep(number: int, on: bool) -> void:
	if on:
		_kept[number] = true
	else:
		_kept.erase(number)


## The vehicles that stand within so many metres, as their owners left them: their bays.
func standing(at: Vector3, metres: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	for number: int in _real:
		var car: Variant = _real[number]
		if is_instance_valid(car) and car.is_inside_tree() and car.driver == null and car.global_position.distance_to(at) < metres and _as_new(car) and not _kept.has(number):
			out.append(number)
	return out


func car_in(number: int) -> CharacterBody3D:
	var car: Variant = _real.get(number)
	return car if is_instance_valid(car) and car.is_inside_tree() else null


## A car of the traffic that has come to stand in this bay is one of these now: `body` is what
## there is to see of it (TrafficCar.give_body).
func take_in(number: int, id: String, body: Dictionary, at: Transform3D, key: String) -> CharacterBody3D:
	if _real.size() >= MOST and _at != Vector3.INF:
		_let_go(_at)
	if not _was.has(number):
		_was[number] = _bays[number]
	_bays[number] = {"at": at, "id": id, "paint": body["paint"], "plate": body["plate"], "key": key, "luck": _was[number]["luck"]}
	var car: CharacterBody3D = VehicleScript.new()
	car.given = body
	car.paint = body["paint"]
	car.plate = body["plate"]
	car.setup(id, Content.vehicles[id], key)
	car.transform = at
	add_child(car)
	car.home = at
	_real[number] = car
	_gone.erase(number)
	_kept.erase(number)
	_tell(number, true)
	return car


## Its owner is in it and about to drive off: it is no longer one of these. What there is to see of it.
func let_out(number: int) -> Dictionary:
	var car: CharacterBody3D = _real[number]
	_real.erase(number)
	_tell(number, false)
	var out := {"id": car.vehicle_id, "at": car.global_transform}
	out.merge(car.give_body())
	return out


func _tell(number: int, taken: bool) -> void:
	_told[number] = taken
	_in_sight[number] = taken
	var there := _near.find(number)
	if taken and there < 0:
		_near.append(number)
	elif not taken and there >= 0:
		_near.remove_at(there)


# --- Stand-ins --------------------------------------------------------------------------------

func _draw() -> void:
	var where := {}
	for i in _near:
		var bay: Dictionary = _bays[i]
		if _gone.has(i) or _real.has(i):
			continue
		var kind := [bay["id"], bay["paint"]]
		if not where.has(kind):
			where[kind] = []
		where[kind].append(bay["at"])
	var standing := {}  # id -> where, of whatever color
	for kind: Array in where:
		if not _drawn.has(kind):
			_make(kind)
		if not standing.has(kind[0]):
			standing[kind[0]] = []
		standing[kind[0]].append_array(where[kind])
	for kind: Array in _drawn:
		var many: MultiMesh = _drawn[kind].multimesh
		var there: Array = where.get(kind, [])
		_drawn[kind].visible = not there.is_empty()
		if many.instance_count < there.size():
			many.instance_count = there.size() + 8
			for k in many.instance_count:
				many.set_instance_color(k, Color.WHITE)
				many.set_instance_custom_data(k, Plates.packed("", true))
		_put(_drawn[kind], there)
	for id: String in _shades:
		var there: Array = standing.get(id, [])
		_shades[id].visible = not there.is_empty()
		if _shades[id].multimesh.instance_count < there.size():
			_shades[id].multimesh.instance_count = there.size() + 8
		_put(_shades[id], there)


## All those of a kind, where they are.
func _put(those: MultiMeshInstance3D, there: Array) -> void:
	var many := those.multimesh
	many.visible_instance_count = there.size()
	var box := AABB()
	for k in there.size():
		many.set_instance_transform(k, there[k])
		var one := AABB((there[k] as Transform3D).origin, Vector3.ZERO).grow(3.0)
		box = one if k == 0 else box.merge(one)
	those.custom_aabb = box


## (Drawn as they are, all those of a kind would be drawn whole into each split of the light.)
func _shade(mesh: Mesh) -> MultiMeshInstance3D:
	var out := MultiMeshInstance3D.new()
	out.name = "Shades"
	out.multimesh = MultiMesh.new()
	out.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	out.multimesh.mesh = CarShade.of(mesh)
	out.material_override = Materials.shade_within()
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	add_child(out)
	return out


## One more of the stand-ins there will be, before anybody comes by (core/made_ready.gd). True: all
## are there.
func make_next() -> bool:
	for kind: Array in _kinds:
		if not _drawn.has(kind):
			_make(kind)
			return false
	return true


func _make(kind: Array) -> void:
	_drawn[kind] = _stand_in(kind[0], kind[1])
	if Materials.high_quality and not _shades.has(kind[0]):
		_shades[kind[0]] = _shade(_drawn[kind].multimesh.mesh)


## (What a vehicle is drawn by from afar: core/recipe.gd.)
func _stand_in(id: String, paint: String) -> MultiMeshInstance3D:
	var recipe := Content.recipe(Content.vehicles[id].get("model", {}), paint)
	var out := MultiMeshInstance3D.new()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true  # (white: in a browser one with data and no colour is drawn black)
	many.use_custom_data = true
	many.visible_instance_count = 0
	for drawn: Dictionary in recipe["drawn"]:
		if drawn["what"] == "" and drawn["from"] > 0.0:
			many.mesh = drawn["mesh"]
			out.material_override = drawn["material"]
	out.multimesh = many
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(out)
	return out
