extends Node3D
## The player's home (one shophouse of the city, see CityBuilder): the rolling shutter of
## its garage and the lights inside. The walls are the city's; the bed and the wardrobe
## are items (main.gd spawns them). This node stands on the shophouse's facade, in its
## own space: the facade on z = 0 facing -Z, the building running to z = 12.
##
## The shutter rises by itself when the player comes near, on foot or driving (they have
## the remote), and comes down once they are gone, but never on a car or on someone under
## it: whatever stands in its line keeps it up.

const StreetKit := preload("res://core/street_kit.gd")

## Near: in the home, or this far out in front of the shutter: on foot, across the
## sidewalk; at the wheel, from the road, if the car points in or out (one driving by
## along the street does not open it), and further the faster it comes: the shutter
## has to be up past the roof by the time it gets there.
const NEAR_ON_FOOT := 3.0
const NEAR_DRIVING := 8.0
const NEAR_PER_SPEED := 1.2  # m more for each m/s
const RISE_SPEED := 2.0     # m of shutter a second (up and down)
const DECIDE_EVERY := 0.2   # s between looks around (nothing to do in between)
## Someone this close to the shutter's line, either side, is under it.
const UNDER := 1.5
const SLAT_PITCH := 0.18
const METAL := "#9ea3a8"
const METAL_DARK := "#7d8288"

## 0 shut .. 1 all the way up.
var open := 0.0
var width := 0.0
var layout: Dictionary = {}
var _target := 0.0
var _height := StreetKit.HOME_SHUTTER_HEIGHT
var _body: StaticBody3D
var _shape: CollisionShape3D
## The curtain (a plain panel) and its slats: the slats ride with its bottom, and the
## ones that would be above the opening are rolled up (not drawn).
var _curtain: MeshInstance3D
var _slats: MultiMeshInstance3D
var _rail: MeshInstance3D


func setup(facade: Transform3D, p_width: float) -> void:
	name = "Home"
	transform = facade
	width = p_width
	layout = StreetKit.home_layout(width)
	var opening: float = layout["shutter_width"]

	_body = StaticBody3D.new()
	_body.name = "Shutter"
	_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(opening, _height, 0.2)
	_shape.shape = box
	_shape.position = Vector3(0, _height * 0.5, -0.06)
	_body.add_child(_shape)
	add_child(_body)

	var metal := Materials.get_material(Color(METAL), "metal")
	var dark := Materials.get_material(Color(METAL_DARK), "metal")
	_curtain = _box(Vector3(opening, 1.0, 0.05), metal)
	_curtain.position.z = -0.06
	_body.add_child(_curtain)
	var slat := BoxMesh.new()
	slat.size = Vector3(opening, 0.03, 0.08)
	slat.material = dark
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = slat
	multi.instance_count = int(_height / SLAT_PITCH)
	for k in multi.instance_count:
		multi.set_instance_transform(k, Transform3D(Basis(), Vector3(0, SLAT_PITCH * (k + 0.5), 0)))
	_slats = MultiMeshInstance3D.new()
	_slats.multimesh = multi
	_slats.position.z = -0.09
	_body.add_child(_slats)
	_rail = _box(Vector3(opening, 0.07, 0.1), dark)  # (the bottom bar, what it lands on)
	_rail.position.z = -0.08
	_body.add_child(_rail)
	# The box it rolls up into, over the opening.
	var housing := _box(Vector3(opening + 0.2, 0.32, 0.26), metal)
	housing.position = Vector3(0, _height + 0.16, -0.13)
	add_child(housing)

	# The garage's and the room's ceiling lights: always on (warm, like the shops').
	for at: Vector3 in layout["lamps"]:
		var lamp := OmniLight3D.new()
		lamp.omni_range = 6.0
		lamp.light_energy = 1.4
		lamp.light_color = Color("fff1d6")
		lamp.position = at
		add_child(lamp)

	# The looking around is a timer's (nothing runs every frame unless the shutter moves),
	# and it and the shutter go by the physics' clock, as the cars coming at it do: by the
	# frame's, a slow frame let a car cover more ground than the shutter rose.
	var timer := Timer.new()
	timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
	timer.wait_time = DECIDE_EVERY
	timer.autostart = true
	timer.timeout.connect(_decide)
	add_child(timer)
	_show()
	set_physics_process(false)


func _box(size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	return node


## Is this point (a car's place) on the garage floor?
func holds(pos: Vector3) -> bool:
	var p := _local(pos)
	return absf(p.y) < 2.0 and (layout["garage"] as Rect2).has_point(Vector2(p.x, p.z))


func shut() -> bool:
	return open <= 0.0


## Up while the player is near or anything is in the shutter's line; otherwise down.
func _decide() -> void:
	var want := 1.0 if _player_near() or _blocked() else 0.0
	if want == _target:
		return
	if open != want:
		Audio.play_at("sounds/shutter.wav", global_transform * Vector3(0, _height, -0.3), -4.0)
	_target = want
	set_physics_process(open != _target)


func _physics_process(delta: float) -> void:
	open = move_toward(open, _target, RISE_SPEED / _height * delta)
	_show()
	if open == _target:
		set_physics_process(false)


## The curtain's bottom at open * height. What hangs is solid, and only that: a car
## goes under it once it is up past the roof, and it is solid again from the moment it
## starts down (it only comes down with nothing in its line: see _blocked()).
func _show() -> void:
	var bottom := open * _height
	var hanging := _height - bottom
	_curtain.visible = hanging > 0.01
	_curtain.scale.y = maxf(hanging, 0.01)
	_curtain.position.y = bottom + hanging * 0.5
	_slats.position.y = bottom
	_slats.multimesh.visible_instance_count = clampi(int(hanging / SLAT_PITCH), 0, _slats.multimesh.instance_count)
	_rail.position.y = bottom + 0.035
	var box := _shape.shape as BoxShape3D
	box.size.y = maxf(hanging, 0.01)
	_shape.position.y = bottom + box.size.y * 0.5
	_shape.disabled = hanging < 0.05


func _local(pos: Vector3) -> Vector3:
	return global_transform.affine_inverse() * pos


## The player (or what they drive) in the home, or out in front of it.
func _player_near() -> bool:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return false
	var car: Node3D = player.get("vehicle")
	var p := _local((car if car else player).global_position)
	if p.z > 12.0 or absf(p.x) > width * 0.5 + 1.0:
		return false
	if car == null:
		return p.z >= -NEAR_ON_FOOT
	var heading := global_transform.basis.inverse() * car.global_transform.basis.z
	var reach: float = NEAR_DRIVING + absf(float(car.get("speed"))) * NEAR_PER_SPEED
	return p.z >= 0.0 or (p.z >= -reach and absf(heading.z) > 0.5)


## Something in the shutter's line: the player close to it within the opening, or a
## vehicle whose body crosses it (its box's corners on both sides of the facade).
func _blocked() -> bool:
	var reach: float = layout["shutter_width"] * 0.5 + 0.3
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player:
		var p := _local(player.global_position)
		if absf(p.z) < UNDER and absf(p.x) < reach:
			return true
	for car: Node3D in get_tree().get_nodes_in_group("vehicle"):
		if _crosses(car, reach):
			return true
	return false


func _crosses(car: Node3D, reach: float) -> bool:
	var collider: CollisionShape3D = car.get("_collider")
	if collider == null or not (collider.shape is BoxShape3D):
		var p := _local(car.global_position)
		return absf(p.z) < 2.5 and absf(p.x) < reach + 1.0
	var half: Vector3 = (collider.shape as BoxShape3D).size * 0.5
	var to_home := global_transform.affine_inverse() * car.global_transform * collider.transform
	var lo := Vector2(INF, INF)  # (x, z) of the box's footprint in the home's space
	var hi := Vector2(-INF, -INF)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var c := to_home * Vector3(half.x * sx, 0.0, half.z * sz)
			lo = Vector2(minf(lo.x, c.x), minf(lo.y, c.z))
			hi = Vector2(maxf(hi.x, c.x), maxf(hi.y, c.z))
	return lo.y < 0.2 and hi.y > -0.2 and lo.x < reach and hi.x > -reach
