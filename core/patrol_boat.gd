extends "res://core/vehicle.gd"
## The police at sea: a boat like any other (core/vehicle.gd), with officers at the wheel
## who come for you while you are wanted and on the water. It lies alongside once it has
## you, and whoever has stopped there is arrested. It keeps to water as deep as any boat
## needs: over a sandbank, up a creek or at the beach, it can only wait.
##
## For everyone else it is an officer like any other: in the group "police", with a patrol
## car's cone.

const Self := "res://core/patrol_boat.gd"
const LightBar := preload("res://core/light_bar.gd")
const Humanoid := preload("res://core/humanoid.gd")

## Where it appears, from you (m), and from where on it is no more use.
const FROM := Vector2(110, 210)
const TOO_FAR := 380.0
const DEEP := 2.0
## It lies alongside at this many metres; within REACH of a boat going no faster than
## SLOW for HOLDS seconds, they have you.
const ALONGSIDE := 5.0
const REACH := 9.0
const SLOW := 2.0
const HOLDS := 2.5

var police := true
var state := "chase"
var wanted: Node
var _bar: Node3D
var _siren: AudioStreamPlayer3D
var _held := 0.0


## One on its way to `near`, from open water out of sight, or null where there is none.
static func launch(parent: Node, world: Node, id: String, near: Vector3) -> Node3D:
	var gen: RefCounted = world.world_gen
	var camera: Camera3D = world.get_viewport().get_camera_3d()
	for k in 24:
		var way := hash([near.snapped(Vector3.ONE * 20.0), k]) % 3600 / 3600.0 * TAU
		var at := near + Vector3(cos(way), 0.0, sin(way)) * lerpf(FROM.x, FROM.y, k / 23.0)
		if gen.height(at.x, at.z) > gen.sea_level - DEEP or not _open_water(gen, at, near):
			continue
		if camera and camera.is_position_in_frustum(Vector3(at.x, gen.sea_level + 1.0, at.z)) and k < 16:
			continue
		var boat: Node3D = load(Self).new()
		boat.setup(id, Content.vehicles[id], "taken:police")
		boat.wanted = world.wanted
		boat.position = Vector3(at.x, gen.sea_level, at.z)
		boat.rotation.y = atan2(at.x - near.x, at.z - near.z)
		parent.add_child(boat)
		return boat
	return null


static func _open_water(gen: RefCounted, from: Vector3, to: Vector3) -> bool:
	for k in range(1, 9):
		var spot := from.lerp(to, k / 10.0)
		if gen.height(spot.x, spot.z) > gen.sea_level - SHALLOW:
			return false
	return true


func setup(p_vehicle_id: String, p_def: Dictionary, p_key: String) -> void:
	super(p_vehicle_id, p_def, p_key)
	remove_from_group("vehicle")
	remove_from_group("interactable")
	add_to_group("police")
	_bar = LightBar.new()
	_bar.setup(def)
	_bar.on = true
	_model.add_child(_bar)
	var seat := Content.vec3(def.get("seat"))
	for spot: Vector3 in [seat, seat + Vector3(0.0, 0.0, 1.3)]:
		var officer := Humanoid.new()
		officer.configure("navy", "dark", "skin_tan")
		officer.cap = "navy"
		officer.pose = "ride" if spot == seat else "stand"
		officer.position = spot if spot == seat else Vector3(spot.x, 0.35, spot.z)
		_model.add_child(officer)
	if def.has("siren_sound"):
		_siren = Audio.loop_player(String(def["siren_sound"]), -4.0, 120.0)
		_siren.autoplay = true
		add_child(_siren)


func _controls() -> Vector3:
	if state == "walk":
		return Vector3(0.6, 0.0, 0.0)
	var to: Vector3 = wanted.target() - global_position
	to.y = 0.0
	var wrong := wrapf(atan2(-to.x, -to.z) - rotation.y, -PI, PI)
	var you: Node3D = wanted.world.player.vehicle
	var pace := absf(you.speed) if you and wanted.seen else 0.0
	var want := clampf(pace + (to.length() - ALONGSIDE) * 0.5, 0.0, float(def["max_speed"]))
	if to.length() < ALONGSIDE:
		want = 0.0
	want *= clampf(1.2 - absf(wrong) / PI, 0.25, 1.0)
	return Vector3(clampf((want - speed) * 0.5, -1.0 if speed > 0.5 else 0.0, 1.0), clampf(wrong * 2.0, -1.0, 1.0), 0.0)


func _step(delta: float) -> void:
	var chasing: bool = wanted.stars > 0
	state = "down" if wrecked else "chase" if chasing else "walk"
	_bar.on = chasing and not wrecked
	if _siren.playing != _bar.on:
		_siren.playing = _bar.on
	driver = null if wrecked else self  # (someone is at the wheel: see Vehicle._step)
	super(delta)
	if chasing:
		_hold(delta)


## You in the water beside it, or in a boat that has stopped: that is an arrest.
func _hold(delta: float) -> void:
	var world: Node = wanted.world
	var you: Node3D = world.player.vehicle
	var near := global_position.distance_to(wanted.player_position()) < REACH
	var caught: bool = near and wanted.seen and ((you and you.water and absf(you.speed) < SLOW) or world.player.swimming)
	_held = _held + delta if caught else 0.0
	if _held >= HOLDS:
		_held = 0.0
		world.busted()


## The chase is over, or it has long lost it: it can go once nobody sees that.
func done() -> bool:
	var far := global_position.distance_to(wanted.player_position())
	var camera := get_viewport().get_camera_3d()
	var watched := camera != null and camera.is_position_in_frustum(global_position) and far < 300.0
	return not watched and far > 60.0 and (wanted.stars == 0 or far > TOO_FAR or wrecked)
