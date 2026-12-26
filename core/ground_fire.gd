extends Node3D
## Burning ground: a pool of fire for some seconds. Whoever stands in it is hurt twice a
## second, you too, and so is a car over it. Never more than MOST at once: the oldest
## goes out for a new one.

const VehicleDamage := preload("res://core/vehicle_damage.gd")
const HitVolumes := preload("res://core/hit_volumes.gd")

const RADIUS := 2.4
const EVERY := 0.5
const HARM := 9.0
const MOST := 6
## On grass it goes on to the ground beside it after so long (s), so many times over, and
## burns there for this share of the time.
const SPREADS_AFTER := 3.0
const SPREADS := 2
const SPREADS_FOR := 0.6

static var _burning: Array[Node3D] = []

var world: Node3D
var by: Node3D
var left := 0.0
## How many times it may still go on to the ground beside it.
var spreads := 0
var _spreads_in := SPREADS_AFTER
var _next := 0.0
var _flames: CPUParticles3D
var _smoke: CPUParticles3D
var _light: OmniLight3D
var _glow: MeshInstance3D


## Lights the ground under `where`. Null on the water: that puts it out.
static func light(p_world: Node3D, where: Vector3, seconds: float, p_by: Node3D) -> Node3D:
	var sea: Node3D = p_world.get("water")
	if sea and where.y < sea.level + 0.3 and sea.over_ground(where.x, where.z) > 0.05:
		return null
	_burning = _burning.filter(func(one: Variant) -> bool: return is_instance_valid(one) and not one.is_queued_for_deletion())
	if _burning.size() >= MOST:
		_burning.pop_front().queue_free()
	var under := p_world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(where + Vector3.UP * 0.2, where + Vector3.DOWN * 6.0, 1))
	var fire: Node3D = new()
	fire.world = p_world
	fire.by = p_by
	fire.left = seconds
	p_world.add_child(fire)
	fire.global_position = under["position"] if not under.is_empty() else where
	fire.spreads = SPREADS if not under.is_empty() and HitVolumes.surface_of(p_world, under) == &"earth" else 0
	_burning.append(fire)
	return fire


func _ready() -> void:
	_flames = _cloud(60 if Materials.high_quality else 38, 0.8, Vector2(1.0, 1.9), 1.5, true)
	var glow := Gradient.new()
	glow.set_color(0, Color(1.0, 0.86, 0.42, 0.0))
	glow.set_color(1, Color(0.75, 0.13, 0.03, 0.0))
	glow.add_point(0.15, Color(1.0, 0.72, 0.28, 0.85))
	glow.add_point(0.6, Color(0.98, 0.36, 0.08, 0.6))
	_flames.color_ramp = glow
	_smoke = _cloud(12, 2.4, Vector2(0.9, 2.1), 1.5, false)
	var grey := Gradient.new()
	grey.set_color(0, Color(0.12, 0.11, 0.11, 0.0))
	grey.set_color(1, Color(0.2, 0.2, 0.2, 0.0))
	grey.add_point(0.3, Color(0.13, 0.12, 0.12, 0.4))
	_smoke.color_ramp = grey
	_smoke.position.y = 0.8
	_glow = MeshInstance3D.new()
	var pool := PlaneMesh.new()
	pool.size = Vector2.ONE * RADIUS * 3.0
	var shine: StandardMaterial3D = (_flames.mesh as QuadMesh).material.duplicate()
	shine.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	shine.vertex_color_use_as_albedo = false
	shine.albedo_color = Color(1.0, 0.42, 0.1, 0.5)
	pool.material = shine
	_glow.mesh = pool
	_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glow.visibility_range_end = 120.0
	_glow.position.y = 0.05
	add_child(_glow)
	var roar := AudioStreamPlayer3D.new()
	roar.stream = Audio.stream("sounds/fire.wav")
	roar.max_distance = 45.0
	add_child(roar)
	roar.finished.connect(func() -> void:
		if left > 0.0:
			roar.play())
	roar.play()
	if Materials.high_quality:
		_light = OmniLight3D.new()
		_light.light_color = Color(1.0, 0.55, 0.2)
		_light.omni_range = 9.0
		_light.position.y = 1.0
		add_child(_light)


func _cloud(count: int, seconds: float, sizes: Vector2, up: float, glows: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = count
	p.lifetime = seconds
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = RADIUS * 0.85
	p.emission_ring_inner_radius = 0.0
	p.emission_ring_height = 0.1
	p.direction = Vector3.UP
	p.spread = 12.0
	p.gravity = Vector3(0, 1.2, 0)
	p.initial_velocity_min = up * 0.5
	p.initial_velocity_max = up
	p.scale_amount_min = sizes.x
	p.scale_amount_max = sizes.y
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_range_end = 120.0
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if glows else BaseMaterial3D.BLEND_MODE_MIX
	look.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	look.billboard_keep_scale = true
	look.vertex_color_use_as_albedo = true
	look.albedo_texture = VehicleDamage._puff_texture()
	var mesh := QuadMesh.new()
	if glows:
		# Taller than wide, standing on the ground and not cut in half by it, and thinner as
		# it goes up.
		mesh.size = Vector2(0.75, 1.25)
		mesh.center_offset = Vector3(0, 0.5, 0)
		var thins := Curve.new()
		thins.add_point(Vector2(0, 0.7))
		thins.add_point(Vector2(0.3, 1.0))
		thins.add_point(Vector2(1, 0.25))
		p.scale_amount_curve = thins
	mesh.material = look
	p.mesh = mesh
	add_child(p)
	return p


func _physics_process(delta: float) -> void:
	left -= delta
	if left <= 0.0:
		_flames.emitting = false
		_smoke.emitting = false
		_glow.visible = false
		if _light:
			_light.light_energy = maxf(0.0, _light.light_energy - delta * 3.0)
		if left < -_smoke.lifetime:
			queue_free()
		return
	if _light:
		_light.light_energy = 1.7 + 0.35 * sin(left * 23.0) + 0.25 * sin(left * 37.0)
	_next -= delta
	if _next > 0.0:
		return
	_next = EVERY
	_go_on()
	var shots: Node3D = world.get_node("Shots")
	var who: Node3D = by if is_instance_valid(by) else self
	for one: Node3D in Nearby.around(&"npc", global_position, RADIUS):
		if _in_it(one, 0.0) and one.visible and one.get("state") != "down":
			shots.hurt(one, &"limb", HARM, who, one.global_position)
	if world.player.vehicle == null and _in_it(world.player, 0.0):
		world.player.take_hit(HARM * 0.7, who)
	for group: StringName in [&"vehicle", &"on_wheels"]:
		for car: Node3D in Nearby.around(group, global_position, RADIUS + 1.5):
			if _in_it(car, 1.5) and car.has_method("take_damage"):
				car.take_damage(HARM, by if is_instance_valid(by) else null)


## Petrol near it catches, and grass goes on burning beside it: once each time, outwards.
func _go_on() -> void:
	var spilt := get_tree().get_first_node_in_group("fuel_trail")
	if spilt:
		spilt.light(global_position, RADIUS + 0.4)
	_spreads_in -= EVERY
	if spreads <= 0 or _spreads_in > 0.0 or left < 2.0 or _burning.size() >= MOST:
		return
	var way := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
	var next := light(world, global_position + way * RADIUS * 1.5 + Vector3.UP * 0.6, left * SPREADS_FOR, by if is_instance_valid(by) else null)
	if next:
		next.spreads = mini(next.spreads, spreads - 1)
	spreads = 0


func _in_it(one: Node3D, more: float) -> bool:
	var off := one.global_position - global_position
	return absf(off.y) < 1.5 and Vector2(off.x, off.z).length() < RADIUS + more
