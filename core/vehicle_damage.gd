extends Node3D
## What damage looks and sounds like on a vehicle, and the explosion at the end.
##   health < 40: smoke from under the hood
##   health < 15: on fire; the fire eats what's left (4 per second)
##   health 0:    explodes (hurts and knocks over anyone close, damages nearby cars) and
##                leaves a burnt-out wreck that can't be driven
## Scratches and soot darken the body as health drops (a dark overlay on the model).

const Injury := preload("res://core/injury.gd")
const SMOKE_BELOW := 40.0
const FIRE_BELOW := 15.0
const BURN_PER_SECOND := 4.0
const BLAST_RADIUS := 7.0

var vehicle: Node3D
var _model: Node3D
var _length := 4.0
var _top := 1.2
var _smoke: CPUParticles3D
var _fire: CPUParticles3D
var _fire_sound: AudioStreamPlayer3D
var _overlay: StandardMaterial3D
var _shown_wear := -1.0
var _flash: OmniLight3D
var _flash_time := 0.0
var _warned := false
## Where the last explosion went off (for tests).
var last_blast := Vector3.INF


func setup(p_vehicle: Node3D, model: Node3D) -> void:
	name = "Damage"
	vehicle = p_vehicle
	_model = model
	var bounds: AABB = model.get_meta("aabb")
	_length = bounds.size.z
	_top = bounds.end.y
	_overlay = StandardMaterial3D.new()
	_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_overlay.albedo_color = Color(0.05, 0.04, 0.03, 0.0)


func burning() -> bool:
	return _fire != null and not vehicle.sunk


func _hood() -> Vector3:
	return Vector3(0, _top * 0.75, -_length * 0.3)


func _process(delta: float) -> void:
	var health: float = vehicle.health
	_update_wear(health)
	if vehicle.sunk:
		return  # under water nothing smokes, burns or blows up
	if health < SMOKE_BELOW and _smoke == null:
		# Dark and thick enough to read against buildings and sky from across the street
		# (pale grey at half opacity was all but invisible); each puff swells as it rises.
		_smoke = _particles(Color(0.2, 0.2, 0.2, 0.85), 40, 3.0, 0.9, 1.8)
		_smoke.scale_amount_curve = _swell()
	if health < FIRE_BELOW and not vehicle.wrecked:
		if _fire == null:
			_fire = _particles(Color(1.0, 0.45, 0.1, 0.9), 30, 0.7, 0.5, 2.5)
			_fire_sound = Audio.loop_player("sounds/fire.wav", 2.0, 40.0)
			add_child(_fire_sound)
			_fire_sound.play()
		if vehicle.driver and not _warned:
			_warned = true
			GameState.notify(Content.t("vehicle_on_fire"))
		vehicle.health = maxf(0.0, health - BURN_PER_SECOND * delta)
		if vehicle.health <= 0.0:
			explode()
	if _flash:
		_flash_time -= delta
		_flash.light_energy = maxf(0.0, _flash_time) * 30.0
		if _flash_time <= 0.0:
			_flash.queue_free()
			_flash = null
	set_process(_flash != null or health < SMOKE_BELOW)


## Darker as it gets beaten up (a soot overlay); charred all over once burnt out.
func _update_wear(health: float) -> void:
	var wear := 1.0 if vehicle.wrecked else (1.0 - health / 100.0) * 0.35
	if absf(wear - _shown_wear) < 0.02:
		return
	_shown_wear = wear
	_overlay.albedo_color.a = minf(wear, 0.35)
	for child in _model.get_children():
		if child is GeometryInstance3D:
			if not child.has_meta("own_material"):
				child.set_meta("own_material", child.material_override)
			child.material_override = _charred() if vehicle.wrecked else child.get_meta("own_material")
			child.material_overlay = _overlay if wear > 0.01 and not vehicle.wrecked else null


static var _charred_material: StandardMaterial3D


static func _charred() -> StandardMaterial3D:
	if _charred_material == null:
		_charred_material = StandardMaterial3D.new()
		_charred_material.albedo_color = Color(0.07, 0.06, 0.055)
		_charred_material.roughness = 1.0
	return _charred_material


static var _swell_curve: Curve


## Smoke puffs grow to about three times their size over their life.
static func _swell() -> Curve:
	if _swell_curve == null:
		_swell_curve = Curve.new()
		_swell_curve.max_value = 3.0
		_swell_curve.add_point(Vector2(0.0, 0.8))
		_swell_curve.add_point(Vector2(1.0, 2.6))
	return _swell_curve


static var _puff: Texture2D


## A soft puff with a ragged edge, for smoke, dust and flames.
static func _puff_texture() -> Texture2D:
	if _puff == null:
		var lumps := FastNoiseLite.new()
		lumps.seed = 4
		lumps.frequency = 0.11
		var image := Image.create(32, 32, false, Image.FORMAT_LA8)
		for y in 32:
			for x in 32:
				var off := Vector2(x - 15.5, y - 15.5).length() / 15.5
				var ragged := lumps.get_noise_2d(x, y)
				image.set_pixel(x, y, Color(0.9 + ragged * 0.2, 0.0, 0.0, smoothstep(1.0, 0.1, off * (1.0 - ragged * 0.35) + maxf(off - 0.8, 0.0))))
		image.generate_mipmaps()
		_puff = ImageTexture.create_from_image(image)
	return _puff


func _particles(color: Color, amount: int, lifetime: float, spread: float, rise: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # smoke casting shadows looked like a black hole
	p.amount = amount
	p.lifetime = lifetime
	p.position = _hood()
	p.direction = Vector3.UP
	p.spread = 25.0
	p.gravity = Vector3(0, rise, 0)
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 1.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = spread * 0.5
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.9, 0.9)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = color
	mat.albedo_texture = _puff_texture()
	mat.vertex_color_use_as_albedo = true
	mesh.material = mat
	p.mesh = mesh
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = fade
	add_child(p)
	return p


## Boom: the car becomes a wreck; people and cars nearby take the blast. Whoever meant the car
## harm has hurt them, and it is a crime as any other bang is.
func explode() -> void:
	if vehicle.wrecked:
		return
	vehicle.wrecked = true
	vehicle.health = 0.0
	vehicle.speed = 0.0
	var where: Vector3 = vehicle.global_position
	last_blast = where
	for panel: Array in vehicle.wear.panels():
		vehicle.wear.tear_off(panel)
	Audio.play_at("sounds/explosion.wav", where, 6.0)
	_flash = OmniLight3D.new()
	_flash.light_color = Color(1.0, 0.6, 0.25)
	_flash.omni_range = 18.0
	_flash.position = Vector3.UP
	add_child(_flash)
	_flash_time = 0.4
	if vehicle.wear.leaking or vehicle.fuel > 0.0:
		load("res://core/fuel_trail.gd").of(get_tree()).light(where, BLAST_RADIUS * 0.6)
	vehicle.wear.break_glass(true)
	var burst := _particles(Color(1.0, 0.55, 0.15, 1.0), 60, 0.6, 2.5, 4.0)
	burst.one_shot = true
	burst.explosiveness = 1.0
	burst.initial_velocity_min = 4.0
	burst.initial_velocity_max = 9.0
	burst.spread = 180.0
	if _fire:
		_fire.amount = 12
	if _fire_sound:
		_fire_sound.volume_db = -6.0
	if vehicle.siren:
		vehicle.siren.switch(false)
	var lights: Node3D = vehicle.get("lights")
	if lights:
		lights.visible = false
		lights.set_process(false)
	var player: Node3D = get_tree().get_first_node_in_group("player")
	if player:
		if player.vehicle == vehicle:
			player.exit_vehicle()
			player.velocity = vehicle.global_basis.x * 4.0 + Vector3.UP * 3.0
			GameState.hurt(GameState.MAX_HEALTH)
		else:
			var d := player.global_position.distance_to(where)
			if d < BLAST_RADIUS and player.in_a_seat():
				GameState.hurt(80.0 * (1.0 - d / BLAST_RADIUS))  # in another car: shaken, not thrown
			elif d < BLAST_RADIUS:
				_blast(player, 80.0 * (1.0 - d / BLAST_RADIUS), where)
	var whose: Variant = vehicle.hurt_by
	var by: Node3D = whose if is_instance_valid(whose) else null
	var hurt := 0
	var killed := 0
	for npc in Nearby.around(&"npc", where, BLAST_RADIUS):
		var d: float = npc.global_position.distance_to(where)
		if d < BLAST_RADIUS and npc.visible and npc.has_method("struck") and npc.state != "down" and npc.state != "thrown":
			_blast(npc, 220.0 * (1.0 - d / BLAST_RADIUS), where, by)
			if not npc.is_in_group("fair_game"):
				hurt += 1
				killed += 1 if npc.health <= 0.0 else 0
	for other in get_tree().get_nodes_in_group("vehicle"):
		var d: float = other.global_position.distance_to(where)
		if other != vehicle and d < BLAST_RADIUS:
			other.take_damage(70.0 * (1.0 - d / BLAST_RADIUS), by)
	if hurt > 0 and by != null and by.is_in_group("player"):
		GameState.report_crime("killing" if killed > 0 else "explosion", where, by)
	_update_wear(0.0)


## The blast is a blow like any other (see core/injury.gd): it comes at whoever is near
## from where the car stood, at the speed that does this much harm, and throws them
## outward. At the car itself that is 47 m/s for a pedestrian (220 health).
func _blast(person: Node3D, harm: float, where: Vector3, by: Node3D = null) -> void:
	var away := person.global_position - where
	away.y = 0.0
	away = away.normalized() if away.length() > 0.05 else vehicle.global_transform.basis.x
	person.struck(away * (Injury.HIT_FREE + harm / Injury.HIT_HARM), by)


## Water puts it out: no smoke, no fire. The dents stay.
func douse() -> void:
	for node in [_smoke, _fire, _fire_sound]:
		if node:
			node.queue_free()
	_smoke = null
	_fire = null
	_fire_sound = null
	_warned = false


## Back to new (a respawn or a repair).
func reset() -> void:
	douse()
	var lights: Node3D = vehicle.get("lights")
	if lights:
		lights.visible = true
		lights.set_process(true)
	_shown_wear = -1.0
	_update_wear(vehicle.health)
