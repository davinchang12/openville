extends Node3D
## Stunt jumps (content/regions/<region>/jumps/): a ramp somewhere, and so many metres to
## fly from the end of it. Go off one fast enough and a camera beside it films you; far
## enough, and down on your wheels, and it is done. What it brings is the ramp's own; all of
## them together bring more.

const Places := preload("res://core/places.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")
const Shapes := preload("res://core/shapes.gd")
const Reward := preload("res://core/reward.gd")
const Style := preload("res://core/ui_style.gd")
const Board := preload("res://core/score_board.gd")

signal changed
## One was flown: how far, and whether it counts.
signal flown(id: String, metres: float, good: bool)

const SEEN := 260.0
const NEAR := 60.0
const LOOK_EVERY := 0.5
## Slower than this off the end (m/s) it is no jump.
const FROM_SPEED := 11.0
## Down, you have to stay up this long (s).
const STANDS := 0.9
const LONGEST := 9.0
const RUN_UP := 45.0
## To either side of the line over a ramp, where nobody stops to talk (m).
const FREE := 4.0
const DEEP := 1.6  # m of the ramp under the ground, where that falls away

var world: Node
## jump id -> the furthest that counted (m)
var done := {}
var all_paid := false

var _ramps := {}  # id -> Node3D, its foot on 0, up to -Z
var _near := ""
var _look := 0.0
var _up: Dictionary = {}  # the jump that is on: {"id", "car", "from", "time", "landed", "metres"}
var _camera: Camera3D


func setup(p_world: Node) -> void:
	world = p_world
	_camera = Camera3D.new()
	_camera.fov = 48.0
	add_child(_camera)
	var bare: Array[Dictionary] = []
	for one: Dictionary in all():
		var at := Places.find(world, one["at"])
		if Places.known(at):
			var ramp := _ramp(one)
			add_child(ramp)
			ramp.global_transform = at
			_ramps[one["id"]] = ramp
			bare.append({"at": Vector2(at.origin.x, at.origin.z), "ahead": Vector2(-at.basis.z.x, -at.basis.z.z), "from": -RUN_UP, "to": RUN_UP + float(one["needs"]), "wide": 17.0, "long": float(one["size"][1])})
	if world.world_gen:
		world.world_gen.bare = bare  # (no trees in the way, nor before the camera)


func save() -> Dictionary:
	return {"done": done.duplicate(), "paid": all_paid} if not done.is_empty() else {}


func restore(data: Dictionary) -> void:
	_end_film()
	done = (data.get("done", {}) as Dictionary).duplicate()
	all_paid = bool(data.get("paid", false))
	changed.emit()


func may_save() -> bool:
	return _up.is_empty()


func all() -> Array:
	var out := Content.kinds("jumps").values()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["order"]) < int(b["order"]))
	return out


## A ramp by its id (null: not in this world).
func ramp(id: String) -> Node3D:
	return _ramps.get(id)


## On the run-up of a ramp, or where a car comes down behind it?
func on_the_way(at: Vector3) -> bool:
	for one: Node3D in _ramps.values():
		var there: Vector3 = one.global_transform.affine_inverse() * at
		if absf(there.x) < FREE and absf(there.z) < RUN_UP and absf(there.y) < 6.0:
			return true
	return false


## Known on the map once it is done, or while you are not far from it.
func signs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in _ramps:
		if done.has(id) or Places.flat(_ramps[id].global_position, world.player.global_position) < SEEN:
			out.append({"sign": &"jump", "at": _ramps[id].global_position, "pin": &""})
	return out


func tally() -> Array[Dictionary]:
	return [{"name": "tally_jumps", "sign": &"jump", "done": done.size(), "of": all().size(), "weight": 5.0}]


## A wedge of planks on a frame, striped along its edge so that it is seen from afar.
func _ramp(one: Dictionary) -> Node3D:
	var size: Array = one["size"]
	var wide := float(size[0])
	var long := float(size[1])
	var high := float(size[2])
	var made := Node3D.new()
	var steep := atan2(high, long)
	var batch := MeshBatcher.new()
	var planks := int(long / 0.55)
	for k in planks:
		var u := (k + 0.5) / planks
		batch.put(Shapes.rounded_box(Vector3(wide, 0.09, long / planks - 0.03), 0.02), Transform3D(Basis(Vector3.RIGHT, steep), Vector3(0, high * u - 0.045, -long * u)), Color("9c7a52").darkened(0.05 + 0.12 * absf(sin(k * 12.9))), "wood")
	for side: float in [-1.0, 1.0]:
		var x := side * (wide * 0.5 - 0.08)
		for k in 8:
			var u := (k + 0.5) / 8.0
			batch.put(Shapes.rounded_box(Vector3(0.2, 0.1, long / 8.0 - 0.02), 0.02), Transform3D(Basis(Vector3.RIGHT, steep), Vector3(side * wide * 0.5, high * u - 0.02, -long * u)), Color("f3b23b") if k % 2 == 0 else Color("26282b"), "paint")
		for k in 4:
			var u := (k + 1) / 4.0
			_beam(batch, Vector3(x, -DEEP, -long * u + 0.08), Vector3(x, high * u - 0.08, -long * u + 0.08), 0.12)
			if k > 0:
				_beam(batch, Vector3(x, high * (u - 0.25) * 0.2, -long * (u - 0.25)), Vector3(x, high * u - 0.12, -long * u + 0.08), 0.08)
	for k in 3:
		var u := (k + 2) / 4.0
		_beam(batch, Vector3(-wide * 0.5 + 0.08, high * u * 0.5, -long * u + 0.08), Vector3(wide * 0.5 - 0.08, high * u * 0.5, -long * u + 0.08), 0.09)
	var drawn := batch.build("Ramp")
	drawn.visibility_range_end = SEEN
	made.add_child(drawn)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var wedge := ConvexPolygonShape3D.new()
	var half := wide * 0.5
	wedge.points = PackedVector3Array([Vector3(-half, 0, 0), Vector3(half, 0, 0), Vector3(-half, high, -long), Vector3(half, high, -long), Vector3(-half, -DEEP, -long), Vector3(half, -DEEP, -long), Vector3(-half, -DEEP, 0), Vector3(half, -DEEP, 0)])
	shape.shape = wedge
	body.add_child(shape)
	made.add_child(body)
	return made


static func _beam(batch: MeshBatcher, from: Vector3, to: Vector3, thick: float) -> void:
	var along := to - from
	if along.length() < 0.05:
		return
	var aside := along.cross(Vector3.RIGHT if absf(along.normalized().x) < 0.9 else Vector3.UP).normalized()
	batch.put(MeshBatcher.unit_arrays("cylinder"), Transform3D(Basis(aside * thick, along, aside.cross(along).normalized() * thick), (from + to) * 0.5), Color("6d7479"), "metal")


# --- Off the end of it ----------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not _up.is_empty():
		_follow(delta)
		return
	var car: Node3D = world.player.vehicle
	if car == null:
		return
	_look -= delta
	if _look <= 0.0:
		_look = LOOK_EVERY
		_near = ""
		for id: String in _ramps:
			if _ramps[id].global_position.distance_squared_to(car.global_position) < NEAR * NEAR:
				_near = id
		if _near != "" and absf(car.speed) > FROM_SPEED * 0.7:
			_out_of_the_way(_ramps[_near], car)
	if _near == "" or car.on_ground or absf(car.speed) < FROM_SPEED or car.def.get("air", false):
		return
	var one: Dictionary = Content.kinds("jumps")[_near]
	var size: Array = one["size"]
	var here: Vector3 = _ramps[_near].to_local(car.global_position)
	if absf(here.x) < float(size[0]) * 0.5 + 0.6 and here.z < -float(size[1]) + 1.5 and here.z > -float(size[1]) - 4.0 and here.y > float(size[2]) * 0.6:
		_up = {"id": _near, "car": car, "from": _ramps[_near].global_transform * Vector3(0, float(size[2]), -float(size[1])), "time": 0.0, "landed": -1.0, "metres": 0.0}
		_film(one)


## You come up at it: whoever is on the line, or about to walk over it, is off it, and looks.
func _out_of_the_way(ramp_there: Node3D, car: Node3D) -> void:
	var here: Vector3 = ramp_there.to_local(car.global_position)
	var goes: Vector3 = ramp_there.global_basis.inverse() * car.velocity
	if absf(here.x) > FREE or here.z < 0.0 or here.z > RUN_UP + 10.0 or goes.z > -absf(goes.x) * 3.0:
		return
	for person: Node3D in Nearby.around(&"npc", ramp_there.global_position, RUN_UP + 10.0):
		var there: Vector3 = ramp_there.to_local(person.global_position)
		if absf(there.x) > FREE + 1.5 or absf(there.y) > 6.0 or there.z > here.z or there.z < -RUN_UP or not (person.state == "walk" or person.state == "busy") \
				or person.needed or person.is_in_group("objective") or not person.visible or person.job.has("clears") or not person.may("busy"):
			continue
		there.x = (FREE + 0.8) * (1.0 if there.x >= 0.0 else -1.0)
		person.do({"way": [ramp_there.to_global(there)], "face": car, "seconds": 2.5, "pace": 4.8, "clears": true})


## The camera beside where it goes, on the side that is open.
func _film(one: Dictionary) -> void:
	if world.phone.visible or world.phone.camera.visible:
		return
	var ramp_at: Transform3D = _ramps[_up["id"]].global_transform
	var ahead := -ramp_at.basis.z
	var from: Vector3 = _up["from"]
	var best := Vector3.INF
	for side: float in [1.0, -1.0]:
		var spot: Vector3 = from + ahead * float(one["needs"]) * 0.8 + ramp_at.basis.x * side * 13.0
		spot.y = maxf(Places.ground(world, spot) + 1.3, from.y - 1.2)
		if best == Vector3.INF or world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(spot, from + Vector3.UP, 1)).is_empty():
			best = spot
			if side > 0.0:
				break
	_camera.far = world.camera_rig.far_distance
	_camera.global_position = best
	_camera.look_at(_up["car"].global_position)
	_camera.make_current()


func _end_film() -> void:
	_up = {}
	if _camera.current:
		world.camera_rig._camera.make_current()
		world.camera_rig.snap_to_target()


func _follow(delta: float) -> void:
	if not is_instance_valid(_up["car"]) or not _up["car"].is_inside_tree():
		_end_film()
		return
	var car: Node3D = _up["car"]
	_up["time"] = float(_up["time"]) + delta
	if _camera.current:
		var to: Vector3 = car.global_position + Vector3.UP * 0.6 - _camera.global_position
		if to.length() > 1.0:
			_camera.global_basis = _camera.global_basis.slerp(Basis.looking_at(to, Vector3.UP), minf(1.0, 12.0 * delta)).orthonormalized()
			_camera.fov = clampf(2100.0 / to.length() / 1.6, 26.0, 60.0)
	if float(_up["landed"]) < 0.0:
		if car.on_ground and float(_up["time"]) > 0.12:
			_up["landed"] = 0.0
			_up["metres"] = Places.flat(car.global_position, _up["from"])
	else:
		_up["landed"] = float(_up["landed"]) + delta
	var lost: bool = car.driver == null or car.fallen or car.wrecked or car.sunk
	if lost or float(_up["landed"]) >= STANDS or float(_up["time"]) > LONGEST:
		_judge(not lost and float(_up["landed"]) >= STANDS)


func _judge(upright: bool) -> void:
	var id := String(_up["id"])
	var metres := float(_up["metres"])
	_end_film()
	var one: Dictionary = Content.kinds("jumps")[id]
	var good := upright and metres >= float(one["needs"])
	var board := Board.of(world)
	if good:
		board.say(Content.t("jump_done", ["%.0f" % metres]), Style.WORK)
		if not done.has(id):
			GameState.notify(Content.words(one["name"]) + ":  " + Reward.give(world, one["reward"]))
			world.player.did.emit(&"driving", 4.0)
		world.player.done_well.emit(0.3)
		done[id] = maxf(snappedf(metres, 0.1), float(done.get(id, 0.0)))
		if done.size() == all().size() and not all_paid:
			all_paid = true
			world.systems["missions"].card.done(Content.t("tally_jumps"), Content.t("found_all") + "\n" + Reward.give(world, world.region.get("completion", {}).get("jumps", {})), "gold")
		changed.emit()
	elif upright:
		board.say(Content.t("jump_short", ["%.0f" % metres, "%.0f" % float(one["needs"])]))
	else:
		board.say(Content.t("jump_fell"), Style.LOSS)
	flown.emit(id, metres, good)
