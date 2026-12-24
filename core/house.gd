extends Node3D
## Someone else's home (one shophouse of the city, see CityBuilder and
## StreetKit.house_layout): its front door, which is locked, and the burglar alarm over
## it. The walls and the room are the city's; what is worth taking is an item (main.gd
## spawns it on the sideboard, "<key>:stash").
##
## This node stands where you stand to break the door in, on the sidewalk in front of it,
## in the facade's own space turned to it (+Z into the house). It is got into the way a
## car is (player.gd `get_in`): `door_tried`, then `entry_seconds` at the door, then
## `got_in`. Forcing the door is a crime ("break_in", for whoever sees it), and takes as
## long as the region says; when it gives, it swings in and stays open, and the alarm, if
## the house has one, goes off: heard by officers within earshot ("house_alarm").
## Whether a house has an alarm is chosen by its key, not the dice. The door is mended
## overnight (main.gd `sleep_until`) and is whole again in a loaded game.

const StreetKit := preload("res://core/street_kit.gd")

const ALARM_SECONDS := 30.0
const ALARM_SOUND := "sounds/car_alarm.wav"
const ALARM_PITCH := 1.4      # (the car alarm's sound, higher: a bell more than a horn)
const KICK_SOUND := "sounds/thud.wav"
const KICK_EVERY := 0.6       # s between blows at the door while you force it
const GIVES_SOUND := "sounds/crash.wav"
const SWING := deg_to_rad(-100.0)  # the door open: swung in, about its hinge
const BLINK := 0.25           # s the alarm's lamp is on, then off

var key := ""
var width := 0.0
var layout: Dictionary = {}
var has_alarm := false
## The door forced: open, and so it stays until it is mended.
var forced := false
## Seconds the alarm still sounds (0: quiet).
var alarm_left := 0.0
var _rules: Dictionary = {}
var _hinge: Node3D
var _door_shape: CollisionShape3D
var _lamp: MeshInstance3D
var _alarm: AudioStreamPlayer3D
var _kick := 0.0
var _blink := 0.0


## facade: the shophouse's facade (z = 0, facing -Z); rules: the region's "houses".
func setup(facade: Transform3D, p_width: float, p_key: String, rules: Dictionary) -> void:
	key = p_key
	width = p_width
	_rules = rules
	name = "House_" + key.trim_prefix("house:").replace(",", "_")
	layout = StreetKit.house_layout(width)
	var outside: Vector3 = layout["outside"]
	transform = facade * Transform3D(Basis(), outside)
	add_to_group("house")
	add_to_group("interactable")
	# (A generator seeded by the key, as a parked car's lock: the game's dice are not
	# touched, and the same house has an alarm in every game.)
	has_alarm = rand_from_seed(hash(key + "/alarm"))[0] % 100 < roundi(float(_rules.get("alarm", 0.0)) * 100.0)

	# The door, hinged on its left edge (seen from the street), and solid while shut.
	var door_at: Vector3 = (layout["door"] as Vector3) - outside
	_hinge = Node3D.new()
	_hinge.name = "Door"
	_hinge.position = door_at + Vector3(-StreetKit.HOUSE_DOOR_WIDTH * 0.5, 0, 0)
	add_child(_hinge)
	var body := StaticBody3D.new()
	_door_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(StreetKit.HOUSE_DOOR_WIDTH - 0.04, StreetKit.HOUSE_DOOR_HEIGHT - 0.02, 0.06)
	_door_shape.shape = box
	_door_shape.position = Vector3(StreetKit.HOUSE_DOOR_WIDTH * 0.5, StreetKit.HOUSE_DOOR_HEIGHT * 0.5, 0)
	body.add_child(_door_shape)
	_hinge.add_child(body)
	var panel := _box(box.size, Materials.get_material(Color("#6e3b26"), "wood"))
	panel.position = _door_shape.position
	body.add_child(panel)
	var handle := _box(Vector3(0.05, 0.05, 0.14), Materials.get_material(Color("#c9b27a"), "metal"))
	handle.position = Vector3(StreetKit.HOUSE_DOOR_WIDTH - 0.14, 1.0, 0)
	body.add_child(handle)

	# The alarm's box over the door (a red lamp on it blinks while it sounds), on houses
	# that have one: you can tell from the street.
	if has_alarm:
		var alarm_box := _box(Vector3(0.3, 0.3, 0.1), Materials.get_material(Color("#e8e4da"), "plastic"))
		alarm_box.position = (layout["alarm"] as Vector3) - outside
		add_child(alarm_box)
		_lamp = _box(Vector3(0.12, 0.08, 0.04), Materials.get_material(Color("#ff3b2f"), "light"))
		_lamp.position = alarm_box.position + Vector3(0, -0.06, -0.06)
		_lamp.visible = false
		add_child(_lamp)

	# The room's ceiling light (warm, always on: somebody lives here).
	var light := OmniLight3D.new()
	light.omni_range = 5.0
	light.light_energy = 1.1
	light.light_color = Color("fff1d6")
	light.position = (layout["lamp"] as Vector3) - outside + Vector3(0, -0.2, 0)
	add_child(light)
	set_process(false)


func _box(size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	return node


## Where the stash stands (on the sideboard), in the world.
func stash_position() -> Vector3:
	return global_transform * ((layout["stash"] as Vector3) - (layout["outside"] as Vector3))


## The middle of the doorway, in the world (where the crime is).
func doorway() -> Vector3:
	return global_transform * ((layout["door"] as Vector3) - (layout["outside"] as Vector3))


# --- Got into as a car is (see player.gd `get_in`) ------------------------------------

## A door that is shut glows for someone on foot.
func can_interact(player: Node) -> bool:
	return not forced and player.get("vehicle") == null


func interact(player: Node) -> void:
	player.get_in(self)


## Where you stand to force it: here, facing the door.
func door() -> Transform3D:
	return Transform3D(global_transform.basis * Basis(Vector3.UP, PI), global_position)


## Forcing the door is a crime, now, for whoever sees it; then the blows go on until it
## gives (see `entry_seconds`).
func door_tried(player: Node) -> bool:
	if forced:
		return false
	GameState.report_crime("break_in", doorway(), player)
	_kick = 0.0
	set_process(true)
	return true


func entry_seconds() -> float:
	return float(_rules.get("break_in_seconds", 3.0))


## The door gives: it swings in, and the alarm goes off if the house has one.
func got_in(player: Node) -> void:
	force_open()
	Audio.play_at(GIVES_SOUND, doorway() + Vector3.UP, -6.0, 1.3)
	if has_alarm:
		sound_alarm()
		GameState.report_crime("house_alarm", doorway(), player)


func force_open() -> void:
	forced = true
	_hinge.rotation.y = SWING
	_door_shape.disabled = true


## The door whole and shut again, the alarm quiet (overnight; a loaded game).
func mend() -> void:
	forced = false
	_hinge.rotation.y = 0.0
	_door_shape.disabled = false
	quiet()


func sound_alarm() -> void:
	alarm_left = ALARM_SECONDS
	if _alarm == null:
		_alarm = Audio.loop_player(ALARM_SOUND, 2.0, 70.0)
		_alarm.pitch_scale = ALARM_PITCH
		_alarm.position = (layout["alarm"] as Vector3) - (layout["outside"] as Vector3)
		add_child(_alarm)
	_alarm.play()
	_blink = 0.0
	set_process(true)


func quiet() -> void:
	alarm_left = 0.0
	if _alarm:
		_alarm.stop()
	if _lamp:
		_lamp.visible = false
	set_process(false)


func _forcing() -> bool:
	var player := get_tree().get_first_node_in_group("player")
	return player != null and (player.get("getting_in") as Dictionary).get("car") == self


## While you force the door: a blow every so often. While the alarm sounds: its lamp
## blinks, and it stops after its time.
func _process(delta: float) -> void:
	var forcing := _forcing()
	if forcing:
		_kick -= delta
		if _kick <= 0.0:
			_kick = KICK_EVERY
			Audio.play_at(KICK_SOUND, doorway() + Vector3.UP, -2.0, randf_range(0.8, 0.95))
	if alarm_left > 0.0:
		alarm_left -= delta
		_blink += delta
		if _lamp:
			_lamp.visible = fmod(_blink, BLINK * 2.0) < BLINK
		if alarm_left <= 0.0:
			quiet()
			return
	elif not forcing:
		set_process(false)
