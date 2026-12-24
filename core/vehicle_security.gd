extends Node3D
## What it takes to get into a vehicle nobody is in. A car parked in the street may be
## locked, and a locked one may have an alarm: which ones is the vehicle's data
## (`security` in its definition: the share of them locked, the share of those with an
## alarm, and how long breaking in takes), and each car's lot is chosen by where it is
## parked (its key), not by the dice. Locked, the way in is through the driver's window:
## you break it, and the alarm, if it has one, goes off. A broken window stays broken
## (and the car unlocked) until the car is new again.

const Model := preload("res://core/model.gd")
const ALARM_SECONDS := 20.0
const SHARDS_SECONDS := 120.0  # the glass on the road, before it is swept away
const ALARM_SOUND := "sounds/car_alarm.wav"
const GLASS_SOUND := "sounds/glass_break.wav"

var locked := false
var has_alarm := false
var window_broken := false
## Seconds the alarm still sounds (0: quiet).
var alarm_left := 0.0
var _locks := false  # locked, while its window is whole
var _rules: Dictionary = {}
var _vehicle: Node3D
var _window: MeshInstance3D
var _alarm: AudioStreamPlayer3D


func setup(vehicle: Node3D, def: Dictionary, key: String) -> void:
	_vehicle = vehicle
	_rules = def.get("security", {})
	# (Taken from traffic, a car is the one you were in: not locked. Nor is anything
	# with no key: it was not parked anywhere. Nor one somebody left there for
	# you, nor a friend's: core/leads.gd.)
	if key != "" and not key.begins_with("taken:") and not key.begins_with("mission:") and not key.begins_with("own:"):
		# (Each drawn from a generator seeded by the key, and the alarm by the key and
		# "/alarm": keys alike, as "vehicle:1" and "vehicle:2" are, still draw unalike,
		# the two draws do not lean on each other, and the game's dice are not touched.
		# One seed after another from `rand_from_seed` would: it hands the seed back.)
		_locks = rand_from_seed(hash(key))[0] % 100 < roundi(float(_rules.get("locked", 0.0)) * 100.0)
		has_alarm = _locks and rand_from_seed(hash(key + "/alarm"))[0] % 100 < roundi(float(_rules.get("alarm", 0.0)) * 100.0)
	locked = _locks
	set_process(false)


## Seconds at the door to break the window and reach in for the lock.
func break_in_seconds() -> float:
	return float(_rules.get("break_in_seconds", 1.5))


## The driver's window broken, now: glass on the road, and the alarm if it has one.
func smash() -> void:
	set_window(true)
	Audio.play_at(GLASS_SOUND, _vehicle.global_position + Vector3.UP)
	scatter_glass()
	if has_alarm:
		sound_alarm()


## Broken or whole (whole: new again, or as saved). A car that locks is locked while
## its window is whole.
func set_window(broken: bool) -> void:
	window_broken = broken
	locked = _locks and not broken
	if broken and _window == null:
		_window = _hole()
	if _window:
		_window.visible = broken
	if not broken:
		quiet()


func sound_alarm() -> void:
	alarm_left = ALARM_SECONDS
	if _alarm == null:
		_alarm = Audio.loop_player(ALARM_SOUND, 2.0, 70.0)
		add_child(_alarm)
	_alarm.play()
	if _vehicle.lights:
		_vehicle.lights.hazards = true
	set_process(true)


func quiet() -> void:
	alarm_left = 0.0
	if _alarm:
		_alarm.stop()
	if _vehicle.lights:
		_vehicle.lights.hazards = false
	set_process(false)


func _process(delta: float) -> void:
	alarm_left -= delta
	if alarm_left <= 0.0:
		quiet()


## The driver's window gone: the dark of the inside where the glass was.
func _hole() -> MeshInstance3D:
	var side: float = get_tree().get_first_node_in_group("world_root")._driving_side()
	var hole := MeshInstance3D.new()
	# (On the driver's side: away from the kerb they drive by.)
	for child in _vehicle.get_children():
		if child is Model:
			hole.mesh = child.cover("driver_window", -int(side))
	hole.material_override = Content.material("dark")
	add_child(hole)
	return hole


## Glass on the road below the door, for a while.
func scatter_glass() -> void:
	var world := get_tree().get_first_node_in_group("world_root")
	if world == null:
		return
	var side: float = world._driving_side()
	var shards := Node3D.new()
	world.add_child(shards)  # (not among the things that are saved, under `dynamic_root`)
	var at: Transform3D = _vehicle.global_transform
	shards.global_position = at.origin - at.basis.x * side * 1.15 + Vector3.UP * 0.02
	var glass := StandardMaterial3D.new()  # (pale and shiny: glass catching the light)
	glass.albedo_color = Color(0.78, 0.88, 0.92)
	glass.metallic_specular = 1.0
	glass.roughness = 0.1
	for i in 14:
		var shard := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.07 + 0.04 * (i % 3), 0.012, 0.06 + 0.03 * (i % 4))
		shard.mesh = mesh
		shard.material_override = glass
		# (A spray along the door and out from it: the same each time, no dice.)
		var along := (float(i) / 13.0 - 0.5) * 1.2
		var out := 0.1 + 0.45 * fposmod(float(i) * 0.618, 1.0)
		shard.position = at.basis.z * along - at.basis.x * side * out
		shard.rotation.y = float(i) * 1.3
		shards.add_child(shard)
	get_tree().create_timer(SHARDS_SECONDS).timeout.connect(shards.queue_free)
