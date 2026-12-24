extends Node
## Where the weapons are that you have no room for on you: a locker in the room behind your
## garage, and the trunk of whatever car you stand behind. Both work the same way: with a
## weapon in your hand, E puts it in; with empty hands, E takes out the one that lies on
## top, and Q brings up the next. What is in a trunk goes where the car goes.
##
## A trunk is only there while you stand at the back of an unlocked car, and only with
## something to put in or take out.

const HitVolumes := preload("res://core/hit_volumes.gd")
const Weapon := preload("res://core/weapon.gd")
const WeaponInHand := preload("res://core/weapon_in_hand.gd")

const LOOK_EVERY := 0.25
const BEHIND := 3.4
const LOCKER := {"parts": [
	{"type": "rounded", "size": [0.44, 1.75, 0.62], "radius": 0.03, "offset": [0, 0.9, 0], "color": "gunmetal", "material": "metal"},
	{"type": "rounded", "size": [0.02, 1.6, 0.27], "radius": 0.008, "offset": [-0.222, 0.9, -0.145], "color": "asphalt", "material": "metal"},
	{"type": "rounded", "size": [0.02, 1.6, 0.27], "radius": 0.008, "offset": [-0.222, 0.9, 0.145], "color": "asphalt", "material": "metal"},
	{"type": "rounded", "size": [0.03, 0.12, 0.02], "radius": 0.008, "offset": [-0.236, 0.95, -0.03], "color": "chrome", "material": "metal"},
	{"type": "rounded", "size": [0.03, 0.12, 0.02], "radius": 0.008, "offset": [-0.236, 0.95, 0.03], "color": "chrome", "material": "metal"}]}
const CASE := {"parts": [
	{"type": "rounded", "size": [0.95, 0.07, 0.34], "radius": 0.025, "offset": [0, 0.035, 0], "color": "dark", "material": "plastic"},
	{"type": "rounded", "size": [0.89, 0.02, 0.28], "radius": 0.008, "offset": [0, 0.07, 0], "color": "gunmetal", "material": "cloth"}]}


## One of the two: a thing in reach with weapons in it.
class Rack extends Node3D:
	var gunplay: Node
	## [[weapon id, rounds in it, what is fitted to it, if anything], ...], of whatever is
	## thrown how many.
	var contents: Array = []
	var top := 0
	## Where the one on top is shown, and turned how.
	var shown_at := Transform3D()
	## In a car: gone when the car is.
	var car: Node3D
	var _shown: Node3D
	var _shown_id := ""

	func _ready() -> void:
		add_to_group("interactable")

	func can_interact(_player: Node) -> bool:
		return visible and is_inside_tree() and gunplay.usable() and (gunplay.held >= 0 or not contents.is_empty())

	func has_tag(tag: String) -> bool:
		return tag == "vendor" and contents.size() > 1  # (what the touch screen asks before it offers "next")

	func interact(_player: Node) -> void:
		if gunplay.held >= 0:
			var left: RefCounted = gunplay.part_with(gunplay.held)
			put(left.id, left.loaded, left.fitted)
			GameState.notify(Content.t("locker_in", [Content.display_name(left.def)]))
		else:
			var one: Array = contents[top]
			if gunplay.take(one[0], int(one[1]), one[2] if one.size() > 2 else []):
				contents.remove_at(top)
				GameState.notify(Content.t("locker_out", [Content.display_name(Content.weapons[one[0]])]))
			else:
				GameState.notify(Content.t("gun_full"))
		show_top()
		Audio.play_at("sounds/gun_reload.wav", global_position, -12.0, 0.9)

	func cycle() -> void:
		top += 1
		show_top()

	func put(id: String, loaded: int, fitted: Array = []) -> void:
		for one: Array in contents:
			if one[0] == id and Content.weapons[id]["carry"] == "thrown":
				one[1] += loaded
				return
		contents.append(gunplay.kept_as(id, loaded, fitted))
		top = contents.size() - 1

	func show_top() -> void:
		top = 0 if contents.is_empty() else top % contents.size()
		var id: String = "" if contents.is_empty() else contents[top][0]
		var fitted: Array[String] = []
		if id != "" and contents[top].size() > 2:
			fitted.assign(contents[top][2])
		if id + "+".join(fitted) == _shown_id:
			return
		_shown_id = id + "+".join(fitted)
		if _shown:
			_shown.free()
			_shown = null
		if id != "":
			_shown = WeaponInHand.model_of(id, fitted)
			_shown.transform = shown_at
			add_child(_shown)


var world: Node3D
var gunplay: Node
var locker: Rack
var trunk: Rack
var _wait := 0.0


func setup(p_world: Node) -> void:
	world = p_world
	gunplay = world.get_node("Gunplay")
	if world.home:
		locker = _rack(LOCKER, Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.BACK, PI * 0.5), Vector3(-0.3, 1.25, 0.0)))
		world.home.add_child(locker)
		locker.position = Vector3(float(world.home.width) * 0.5 - 0.44, 0.0, 9.2)
	trunk = _rack(CASE, Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.BACK, PI * 0.5), Vector3(0.0, 0.1, 0.0)))
	trunk.visible = false
	world.add_child(trunk)


func _rack(model: Dictionary, shown_at: Transform3D) -> Rack:
	var rack := Rack.new()
	rack.gunplay = gunplay
	rack.shown_at = shown_at
	rack.add_child(Content.build_model(model))
	return rack


## To the locker, from wherever you are (what you bought and have no room for).
func send(id: String, loaded: int) -> bool:
	if locker == null:
		return false
	locker.put(id, loaded)
	locker.show_top()
	return true


func _physics_process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = LOOK_EVERY
	var car := _car_before()
	if car != trunk.car:
		_open(car)
	if trunk.visible != (trunk.car != null and (gunplay.held >= 0 or not trunk.contents.is_empty())):
		trunk.visible = not trunk.visible


## The car whose trunk is in reach: unlocked, whole, on four wheels, nobody in it.
func _car_before() -> Node3D:
	var player: Node3D = world.player
	if player.vehicle or not gunplay.usable():
		return null
	for car: Node3D in Nearby.around(&"vehicle", player.global_position, 6.0):
		if car.driver or car.wrecked or car.sunk or car.security.locked or car.def.get("model", {}).is_empty() or car._model.wheels.size() < 4:
			continue
		var behind := car.global_transform.affine_inverse() * player.global_position
		var box: AABB = HitVolumes.shape_of(car.def)["box"]
		if behind.z > box.end.z - 0.6 and behind.z < box.end.z + BEHIND - 1.6 and absf(behind.x) < box.size.x * 0.5 + 0.4:
			return car
	return null


func _open(car: Node3D) -> void:
	trunk.car = car
	trunk.contents = [] if car == null else car.get_meta("trunk", [])
	if car == null:
		return
	car.set_meta("trunk", trunk.contents)
	var box: AABB = HitVolumes.shape_of(car.def)["box"]
	var over: Vector3 = car.global_transform * Vector3(0.0, box.end.y + 0.5, box.end.z - 0.32)
	var lid := HitVolumes.vehicle(car, over, -car.global_basis.y.normalized(), 3.0)
	trunk.global_transform = Transform3D(car.global_basis.orthonormalized(), lid["at"] if not lid.is_empty() else over)
	trunk.show_top()


# --- Save --------------------------------------------------------------------------------

## A car is known again by where it stands: cars you took get new keys on a load.
func save() -> Dictionary:
	var trunks := []
	for car: Node3D in get_tree().get_nodes_in_group("vehicle"):
		if not car.get_meta("trunk", []).is_empty():
			var at := car.global_position
			trunks.append([snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01), car.get_meta("trunk")])
	var out := {}
	if locker and not locker.contents.is_empty():
		out["locker"] = locker.contents.duplicate(true)
	if not trunks.is_empty():
		out["trunks"] = trunks.duplicate(true)
	return out


func restore(data: Dictionary) -> void:
	_open(null)
	trunk.visible = false
	if locker:
		locker.contents = _known(data.get("locker", []))
		locker.show_top()
	for car: Node3D in get_tree().get_nodes_in_group("vehicle"):
		car.remove_meta("trunk")
		for one: Array in data.get("trunks", []):
			if not car.is_queued_for_deletion() and Vector3(one[0], one[1], one[2]).distance_to(car.global_position) < 1.0:
				car.set_meta("trunk", _known(one[3]))


static func _known(kept: Array) -> Array:
	return kept.filter(func(one: Array) -> bool: return Content.weapons.has(one[0])).map(func(one: Array) -> Array: return [one[0], int(one[1])] + ([one[2]] if one.size() > 2 else []))
