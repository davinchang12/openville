extends Node3D
## What a moving boat does to the water: a wake that lies where it went and fades, spray off
## the bow once it is going, and a burst of it where it comes down on a wave. The nearest few
## boats have one, from a small store: nothing is made or thrown away as they come and go, and
## with no boat moving in sight this looks round four times a second and does nothing else.

const VehicleDamage := preload("res://core/vehicle_damage.gd")

const WAKES := 6
const SPRAYS := 3
const POINTS := 24
const EVERY := 1.3   # m between two points of a wake
const LASTS := 9.0   # s
const SEEN := 170.0  # m
const LOOKS := 0.25
## Slower than this a boat leaves nothing (m/s).
const FROM := 1.2

class Wake:
	var boat: Node3D
	var strip: MeshInstance3D
	var look: ShaderMaterial
	## Each point: x, z, when it was laid (s), how much water was thrown.
	var trail := PackedVector4Array()

var _world: Node
var _wakes: Array[Wake] = []
var _sprays: Array[CPUParticles3D] = []
var _burst: CPUParticles3D
var _heard: Node3D
var _look_in := 0.0
var _time := 0.0
var _sent := PackedVector4Array()


func setup(world: Node) -> void:
	_world = world
	set_process(world.water != null)


func _process(delta: float) -> void:
	_time += delta
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = LOOKS
		_look_round()
	for wake in _wakes:
		if wake.strip.visible:
			_draw(wake)
	_throw_spray()


## Gives each boat under way near the camera a wake, the nearest first.
func _look_round() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye := camera.global_position
	for boat: Node3D in Nearby.around(&"boat", eye, SEEN):
		if absf(boat.speed) < FROM or boat.sunk or _under(boat) or _wakes.any(func(one: Wake) -> bool: return one.boat == boat):
			continue
		var free := _spare(eye, boat)
		if free:
			free.boat = boat
			free.trail.clear()
			free.strip.visible = true
			free.look.set_shader_parameter(&"beam", boat._half.y)
	var yours: Node3D = _world.player.vehicle
	if yours != _heard:
		if is_instance_valid(_heard) and _heard.has_signal("slapped"):
			_heard.slapped.disconnect(_splash)
		_heard = yours
		if yours and yours.has_signal("slapped"):
			yours.slapped.connect(_splash)


static func _under(boat: Node3D) -> bool:
	return boat.has_method("submerged") and boat.submerged()


## One nobody uses, or one more, or that of a boat further off than this one.
func _spare(eye: Vector3, boat: Node3D) -> Wake:
	for wake in _wakes:
		if wake.trail.is_empty() or not is_instance_valid(wake.boat):
			return wake
	if _wakes.size() < WAKES:
		return _make()
	var furthest: Wake = null
	var far := boat.global_position.distance_to(eye) + 10.0
	for wake in _wakes:
		var its := wake.boat.global_position.distance_to(eye)
		if its > far:
			far = its
			furthest = wake
	return furthest


## What there will be to draw, and whether many at once (core/shader_warmth.gd).
func looks() -> Dictionary:
	var foam := ShaderMaterial.new()
	foam.shader = preload("res://core/wake.gdshader")
	return {foam: false, _drops_look(): true}


func _make() -> Wake:
	var wake := Wake.new()
	wake.look = ShaderMaterial.new()
	wake.look.shader = preload("res://core/wake.gdshader")
	wake.look.set_shader_parameter(&"waves", Materials.waves())
	_world.water.ride(wake.look)
	wake.strip = MeshInstance3D.new()
	wake.strip.mesh = _strip()
	wake.strip.material_override = wake.look
	wake.strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wake.strip.custom_aabb = AABB(Vector3(-60, -3, -60), Vector3(120, 6, 120))
	add_child(wake.strip)
	_wakes.append(wake)
	return wake


## Points in rows across: x from side to side, z which point of the trail.
static func _strip() -> ArrayMesh:
	const ACROSS := [-1.0, -0.86, -0.6, 0.0, 0.6, 0.86, 1.0]
	var points := PackedVector3Array()
	var indices := PackedInt32Array()
	for i in POINTS:
		for x: float in ACROSS:
			points.append(Vector3(x, 0.0, i))
	var wide := ACROSS.size()
	for i in POINTS - 1:
		for k in wide - 1:
			var a := i * wide + k
			indices.append_array([a, a + 1, a + wide, a + 1, a + wide + 1, a + wide])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _draw(wake: Wake) -> void:
	var trail := wake.trail
	if is_instance_valid(wake.boat) and wake.boat.is_inside_tree():
		var boat := wake.boat
		var stern: Vector3 = boat.global_position + boat.global_basis.z * boat._half.x * 0.7
		var much: float = 0.0 if boat.sunk or _under(boat) else smoothstep(FROM * 0.5, 9.0, absf(boat.speed)) * 0.75 + boat.planing * 0.25
		var moved := INF if trail.size() < 2 else Vector2(trail[1].x - stern.x, trail[1].y - stern.z).length()
		if moved > 40.0 and trail.size() > 1:
			trail.clear()  # (put somewhere else)
		if moved > EVERY:
			trail.insert(0, Vector4(stern.x, stern.z, _time, much))
			if trail.size() > POINTS:
				trail.resize(POINTS)
		trail[0] = Vector4(stern.x, stern.z, _time, much)
	if trail.is_empty():
		wake.strip.visible = false
		return
	var last := trail[mini(1, trail.size() - 1)]
	if _time - last.z > LASTS and (trail[0].w < 0.02 or not is_instance_valid(wake.boat)):
		trail.clear()
		wake.boat = null
		wake.trail = trail
		wake.strip.visible = false
		return
	wake.trail = trail
	_sent.resize(POINTS)
	for i in POINTS:
		var point := trail[mini(i, trail.size() - 1)]
		_sent[i] = Vector4(point.x, point.y, _time - point.z if i < trail.size() else LASTS + 1.0, point.w)
	wake.look.set_shader_parameter(&"trail", _sent)
	wake.strip.position = Vector3(trail[0].x, _world.water.level, trail[0].y)


## Off either bow of the nearest boats that go fast enough.
func _throw_spray() -> void:
	var fast: Array[Node3D] = []
	for wake in _wakes:
		if fast.size() < SPRAYS and is_instance_valid(wake.boat) and wake.boat.speed > 5.0 and not wake.boat.sunk and not _under(wake.boat):
			fast.append(wake.boat)
	while _sprays.size() < fast.size():
		_sprays.append(_drops(48, 0.7, 0.55))
	for i in _sprays.size():
		var spray := _sprays[i]
		spray.emitting = i < fast.size()
		if not spray.emitting:
			continue
		var boat := fast[i]
		# (Up on the plane the water leaves the hull further aft.)
		var from := Vector3(0.0, 0.05, lerpf(-0.55, 0.1, boat.planing) * boat._half.x)
		spray.global_transform = Transform3D(boat.global_basis, boat.deck() * from)
		spray.emission_box_extents = Vector3(boat._half.y * 0.95, 0.05, boat._half.x * 0.35)
		var hard := clampf(boat.speed / 22.0, 0.0, 1.0)
		spray.initial_velocity_min = 1.0 + hard * 1.5
		spray.initial_velocity_max = 1.8 + hard * 3.4
		spray.color.a = 0.25 + 0.45 * hard


func _splash(hard: float) -> void:
	if _heard == null:
		return
	if _burst == null:
		_burst = _drops(40, 0.9, 0.8)
		_burst.one_shot = true
		_burst.explosiveness = 0.9
	_burst.global_transform = Transform3D(_heard.global_basis, _heard.deck() * Vector3(0.0, 0.1, -_heard._half.x * 0.75))
	_burst.emission_box_extents = Vector3(_heard._half.y, 0.1, 0.5)
	_burst.initial_velocity_max = clampf(hard * 0.22, 1.8, 5.0)
	_burst.initial_velocity_min = _burst.initial_velocity_max * 0.4
	_burst.color.a = clampf(hard * 0.05, 0.3, 0.8)
	_burst.restart()


func _drops(amount: int, lifetime: float, size: float) -> CPUParticles3D:
	var out := CPUParticles3D.new()
	out.amount = amount
	out.lifetime = lifetime
	out.local_coords = false
	out.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	out.direction = Vector3(0.0, 1.0, 0.25)
	out.spread = 48.0
	out.gravity = Vector3(0, -9.0, 0)
	out.scale_amount_min = 0.35
	out.scale_amount_max = 1.0
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.9))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	out.color_ramp = fade
	out.color = Color(0.93, 0.97, 1.0, 0.6)
	var puff := QuadMesh.new()
	puff.size = Vector2.ONE * size
	puff.material = _drops_look()
	out.mesh = puff
	out.emitting = false
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(out)
	return out


static func _drops_look() -> StandardMaterial3D:
	var look := StandardMaterial3D.new()
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.vertex_color_use_as_albedo = true
	look.albedo_texture = VehicleDamage._puff_texture()
	look.roughness = 1.0
	look.disable_receive_shadows = true
	return look
