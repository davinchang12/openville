extends Node
## Under water. A swimmer goes down with the key that crouches, swims where the camera looks,
## and has as long as a breath lasts, or an air tank (core/salvage.gd); out of it they drown as
## anyone does who is out of strength up there. Left alone they come up again by themselves.
## Whoever goes down in a submarine (core/submarine.gd) breathes its air.
##
## What it looks like down there is mostly haze: blue-green, near, and darker the deeper. That
## costs nothing. Where there is power to spare, light comes down from above in shafts.

const SeaBed := preload("res://core/sea_bed.gd")
const Submarine := preload("res://core/submarine.gd")

const SHAFTS := 9
const SPECKS := 70

const SPEED := 2.1
const FAST := 3.4
const PUSH := 7.0
const FAST_ENERGY := 3.0
## Doing nothing they rise this fast (m/s).
const RISES := 0.45
## A breath (s) before any practice, and how many times as fast it comes back.
const BREATH := 15.0
const BREATHES := 4.0
## A full air tank (s), and how often whoever breathes from one breathes out.
const TANK := 240.0
const BREATH_EVERY := 3.4
## There has to be this much water to dive in (m).
const DEEP_ENOUGH := 2.2
## The middle of a swimmer's body is this far over where their feet are said to be.
const MIDDLE := 0.95

const NEAR_THE_TOP := Color(0.13, 0.55, 0.6)
const DEEP_DOWN := Color(0.03, 0.25, 0.38)
const THE_ABYSS := Color(0.008, 0.06, 0.12)
const HAZE := 0.06
## Nothing further than this comes through the haze (m).
const SIGHT := 110.0

var breath := BREATH
## Air in the tank on your back (s): core/salvage.gd fills it. It goes before your breath does.
var tank := 0.0
var under := false  # the camera
var _world: Node
var _player: CharacterBody3D
var _look: Node3D
var _shafts: MeshInstance3D
var _specks: MultiMeshInstance3D
var _haze: MeshInstance3D
var _muffle: AudioEffectLowPassFilter
var _left := Vector3.INF
var _dry_height := 0.0
var _bed: Node3D
var _sky_share := 0.0
var _seer: Camera3D
var _seer_far := 0.0
var _out: CPUParticles3D
var _out_in := 1.0


func setup(world: Node) -> void:
	_world = world
	_player = world.player
	_player.movers.append(self)
	_dry_height = world.camera_rig.min_height
	world.touch.buttons.append({"action": "crouch", "icon": "dive", "at": Vector2(-214, -44), "size": 54.0, "hold": true, "when": func() -> bool: return _player.swimming})


func full_breath() -> float:
	var skills: Node = _world.systems.get("skills")
	return BREATH + (skills.share(&"breath") * skills.BREATH_MOST if skills else 0.0)


## 0 to 1.
func breath_left() -> float:
	var sub := aboard()
	if sub:
		return sub.air
	return tank / TANK if tank > 0.0 and _player.diving else breath / full_breath()


## The submarine you are in, once it is under, or null.
func aboard() -> Submarine:
	var sub := _player.vehicle as Submarine
	return sub if sub and sub.submerged() else null


## Down there already: out of a submarine's hatch.
func start(who: CharacterBody3D) -> void:
	who.swimming = true
	who.diving = true
	who.velocity = Vector3.ZERO
	who.body().set_pose("swim")
	_left = who.global_position


func let_go() -> void:
	if not _player.diving:
		return
	_player.diving = false


func move_player(who: CharacterBody3D, delta: float) -> bool:
	var deep: float = who.water_depth()
	if who.diving and who.global_position.distance_to(_left) > 1.0:
		let_go()  # (put somewhere else)
	if not who.diving:
		breath = minf(full_breath(), breath + delta * BREATHES)
		if not who.swimming or not Input.is_action_just_pressed("crouch") or GameState.carrying != "" or not _world.water \
				or _world.water.over_ground(who.global_position.x, who.global_position.z) < DEEP_ENOUGH:
			return false
		who.diving = true
		who.body().position.y = 0.0
		who.velocity.y = -2.2
		Audio.play_at("sounds/splash.wav", who.global_position + Vector3.UP, -12.0, 1.2)
	_swim(who, deep, delta)
	_left = who.global_position
	return true


func _swim(who: CharacterBody3D, deep: float, delta: float) -> void:
	var rig: Node3D = _world.camera_rig
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	# On ahead is where the camera looks, up and down too.
	var way := Basis.from_euler(Vector3(rig.pitch + (0.12 if not rig.in_first() else 0.0), rig.yaw, 0.0)) * Vector3(input.x, 0.0, input.y)
	var lift := Input.get_action_strength("jump") - Input.get_action_strength("crouch")
	way = (way + Vector3.UP * lift).limit_length(1.0)
	var fast := Input.is_action_pressed("run") and GameState.energy > 0.0 and way.length() > 0.1
	if fast:
		GameState.drain_energy(FAST_ENERGY * delta)
	var want := way * (FAST if fast else SPEED)
	if way.length() < 0.1:
		want = Vector3.UP * RISES
	who.velocity = who.velocity.move_toward(want, PUSH * delta)
	who.move_and_slide()
	deep = who.water_depth()
	var flat := Vector2(who.velocity.x, who.velocity.z).length()
	if flat > 0.4:
		who.set_facing(lerp_angle(who.facing(), atan2(-who.velocity.x, -who.velocity.z), minf(1.0, 6.0 * delta)))
	who.body().swim_under(who.velocity.length() if way.length() > 0.1 else 0.0, delta, atan2(who.velocity.y, maxf(flat, 0.3)))

	who.update_focus()
	if who.focus and Input.is_action_just_pressed("interact"):
		who.focus.interact(who)
		return
	_breathe(who, delta)
	if tank > 0.0:
		tank = maxf(0.0, tank - delta * (1.5 if fast else 1.0))
	else:
		breath = maxf(0.0, breath - delta)
		who.did.emit(&"breath", delta * 0.8)
	if breath == 0.0:
		GameState.hurt(who.DROWN_PER_SECOND * delta)
	# Up in the air again, or where one can stand.
	if deep < who.FLOAT_DEPTH + 0.02 and who.velocity.y > -0.1:
		let_go()
		Audio.play_at("sounds/splash.wav", who.global_position + Vector3.UP * MIDDLE, -16.0, 1.5)


## Bubbles from the mouth: a handful with every breath out of a tank, few while you hold it.
func _breathe(who: CharacterBody3D, delta: float) -> void:
	_out_in -= delta
	if _out_in > 0.0:
		return
	_out_in = BREATH_EVERY * (1.0 if tank > 0.0 else 1.6)
	if _out == null:
		_out = CPUParticles3D.new()
		_out.one_shot = true
		_out.explosiveness = 0.55
		_out.lifetime = 2.6
		_out.direction = Vector3.UP
		_out.spread = 25.0
		_out.gravity = Vector3(0.0, 1.5, 0.0)
		_out.initial_velocity_min = 0.3
		_out.initial_velocity_max = 0.8
		_out.scale_amount_min = 0.25
		_out.scale_amount_max = 0.9
		_out.mesh = Submarine.bubble()
		_out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_out)
	_out.amount = 16 if tank > 0.0 else 5
	_out.global_position = who.global_position + Vector3.UP * MIDDLE + who.velocity.limit_length(1.0) * 0.55
	_out.restart()
	if tank > 0.0:
		Audio.play_at("sounds/bubbles.wav", _out.global_position, -14.0, randf_range(0.9, 1.15))


# --- What it looks like ----------------------------------------------------------------------

func _process(_delta: float) -> void:
	if _world.water == null:
		return
	var sub := aboard()
	_world.camera_rig.min_height = -INF if _player.diving or sub else _dry_height + maxf(0.0, _swell_at(_player.global_position))
	if _bed == null and (_player.swimming or sub):
		_bed = SeaBed.new()
		_bed.setup(_world.world_gen)
		_bed.visible = false
		add_child(_bed)
	if _bed and (under or _player.swimming or sub):
		_bed.lay_round(_player.global_position)
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	var deep: float = _world.water.level + _swell_at(camera.global_position) - camera.global_position.y
	var now: bool = deep > 0.0 and _world.water.over_ground(camera.global_position.x, camera.global_position.z) > 0.2
	if now != under:
		under = now
		_world.weather.under_water = now
		_world.day_night.hurries = true  # (it is darkened in place below: set anew each picture)
		_dip()
	if not under:
		return
	var env: Environment = _world.day_night.environment
	var day := 1.0 - Materials.night * 0.85
	var color := NEAR_THE_TOP.lerp(DEEP_DOWN, clampf(deep / 13.0, 0.0, 1.0)).lerp(THE_ABYSS, smoothstep(13.0, 45.0, deep)) * day
	var dark := smoothstep(12.0, 42.0, deep)
	_see_with(camera)
	env.fog_light_color = color
	env.background_color = color
	env.fog_density = HAZE
	env.ambient_light_color = env.ambient_light_color.lerp(Color(0.25, 0.62, 0.7), 0.6)
	env.ambient_light_energy *= lerpf(1.5, 1.1, clampf(deep / 14.0, 0.0, 1.0)) * lerpf(1.0, 0.34, dark)
	_world.day_night.sun.light_energy *= lerpf(0.6, 0.3, clampf(deep / 14.0, 0.0, 1.0)) * (1.0 - dark)
	_look.global_position = Vector3(camera.global_position.x, _world.water.level, camera.global_position.z)
	_specks.global_position = camera.global_position
	_haze.global_position = camera.global_position
	if _shafts:
		(_shafts.material_override as ShaderMaterial).set_shader_parameter(&"strength", 0.32 * day * clampf(1.2 - deep / 14.0, 0.0, 1.0))


## How far over its level the sea stands there, for whoever is in it or on it (0 ashore: there
## nothing asks).
func _swell_at(at: Vector3) -> float:
	var afloat: bool = _player.swimming or _player.diving or (_player.vehicle != null and _player.vehicle.water)
	return _world.water.swell(at.x, at.z).y if afloat and absf(at.y - _world.water.level) < 3.0 else 0.0


## The camera under water draws no further than it can see there; the one before it gets back
## what it had.
func _see_with(camera: Camera3D) -> void:
	if camera == _seer:
		return
	if is_instance_valid(_seer):
		_seer.far = _seer_far
	_seer = camera
	if camera:
		_seer_far = camera.far
		camera.far = SIGHT


## What there will be to draw down there, and whether many at once (core/shader_warmth.gd).
func looks() -> Dictionary:
	if _look == null:
		_make_look()
		for one: Node3D in [_look, _specks, _haze]:
			one.visible = under
	var out := {_haze.material_override: false, _specks.material_override: true, Submarine.bubble().material: true, Submarine.beam_look(): false}
	if _shafts:
		out[_shafts.material_override] = false
	return out


## In or out of it. What the sky and the weather set every frame (core/weather.gd) comes back
## by itself, the rest is put back.
func _dip() -> void:
	if _look == null:
		_make_look()
	_look.visible = under
	_specks.visible = under
	_haze.visible = under
	var env: Environment = _world.day_night.environment
	if under:
		_sky_share = env.ambient_light_sky_contribution
	env.ambient_light_sky_contribution = 0.0 if under else _sky_share
	_world.day_night.sky.visible = not under
	if _bed:
		_bed.visible = under
	if not under:
		_see_with(null)
	if under and _muffle == null:
		_muffle = AudioEffectLowPassFilter.new()
		_muffle.cutoff_hz = 650.0
		AudioServer.add_bus_effect(0, _muffle)
	elif not under and _muffle:
		for i in range(AudioServer.get_bus_effect_count(0) - 1, -1, -1):
			if AudioServer.get_bus_effect(0, i) == _muffle:
				AudioServer.remove_bus_effect(0, i)
		_muffle = null


func _exit_tree() -> void:
	under = false
	if _muffle:
		_dip()


## Made the first time anyone is under: shafts of light hung from the surface round the
## camera, and specks adrift in the water, which say how fast you go.
func _make_look() -> void:
	_look = Node3D.new()
	add_child(_look)
	# Behind everything, where the sky is in the air: so far off that it is all haze.
	_haze = MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = SIGHT * 0.9
	ball.height = SIGHT * 1.8
	ball.radial_segments = 16
	ball.rings = 8
	_haze.mesh = ball
	var dark := StandardMaterial3D.new()
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.albedo_color = Color.BLACK
	dark.cull_mode = BaseMaterial3D.CULL_FRONT
	_haze.material_override = dark
	_haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_haze)
	if Materials.high_quality:
		_shafts = MeshInstance3D.new()
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in SHAFTS:
			var angle := TAU * i / SHAFTS + 0.4 * sin(i * 5.1)
			var at := Vector3(cos(angle), 0.0, sin(angle)) * (4.0 + 5.0 * fposmod(i * 0.618, 1.0))
			var side := Vector3(-sin(angle), 0.0, cos(angle)) * (0.5 + 0.7 * fposmod(i * 0.37, 1.0))
			var down := Vector3(2.4, -13.0, 1.2)
			for corner: Array in [[-1, 0], [1, 0], [1, 1], [-1, 0], [1, 1], [-1, 1]]:
				tool.set_uv(Vector2(corner[0] * 0.5 + 0.5, corner[1]))
				tool.set_uv2(Vector2(i, 0))
				tool.add_vertex(at + side * float(corner[0]) * (1.0 + corner[1] * 0.8) + down * float(corner[1]))
		_shafts.mesh = tool.commit()
		var light := ShaderMaterial.new()
		light.shader = preload("res://core/light_shaft.gdshader")
		_shafts.material_override = light
		_shafts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_look.add_child(_shafts)
	_specks = MultiMeshInstance3D.new()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.025
	many.mesh = quad
	many.instance_count = SPECKS
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	for i in SPECKS:
		many.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(dice.randf_range(-6, 6), dice.randf_range(-6, 6), dice.randf_range(-6, 6))))
	many.custom_aabb = AABB(Vector3.ONE * -7.0, Vector3.ONE * 14.0)
	_specks.multimesh = many
	var drift := ShaderMaterial.new()
	drift.shader = preload("res://core/speck.gdshader")
	_specks.material_override = drift
	_specks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_specks)
