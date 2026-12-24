extends "res://core/boat.gd"
## A small submarine: a boat (core/boat.gd) that may go under ("submarine" in its definition).
##
##   ballast   water let into its tanks makes it heavier than the sea, air blown in lighter.
##             Whoever has it holds "sink" or "rise"; let go, the tanks trim themselves and it
##             hangs where it is.
##   depth     its hull is good for so many metres ("depth"). Further down it creaks, then it
##             leaks, and past "crush" it gives way.
##   air       lasts "air" seconds with the hatch shut, and is fresh again at the surface.
##   the hatch opens under water too: out you swim, on one breath, and back in.
##   lights    two lamps ahead, on whenever it is under.
##
## Under water the swell is left behind, and the sea bed is there to be bumped into.

const Spotter := preload("res://core/spotter.gd")

const CLIMBS := 2.4      # m/s with its tanks all the way one way or the other
const FILLS := 0.45      # of its tanks a second
const HEAVES_TO := 1.1   # m/s²: how soon it comes to that
const CLEAR := 1.0       # m between its middle and the bed
const STEPS_OVER := 1.4  # m of rise in the bed ahead it slides up over; more stops it
const SHUT := 0.6        # m under: the hatch is under water
const SEEPS := 0.002     # of what it holds a second, for each m too deep
const CREAKS := Vector2(5.5, 0.9)  # s between two of them: just past its depth, near the end
const BUBBLES := 26

## How full the tanks are: 0 floats, 0.5 hangs, 1 sinks.
var ballast := 0.0
## The air inside, 1 fresh to 0 used up.
var air := 1.0
## m of water over its deck line.
var under := 0.0

var _sub: Dictionary = {}
var _rising := 0.0
var _creak := 2.0
var _lamps: Array[Node3D] = []
var _bubbles: CPUParticles3D
var _tanks: AudioStreamPlayer3D


func setup(p_vehicle_id: String, p_def: Dictionary, p_key: String) -> void:
	super(p_vehicle_id, p_def, p_key)
	_sub = def["submarine"]
	_hang_lamps()
	_bubbles = _bubble_up()
	_tanks = Audio.loop_player("sounds/ballast.wav", -6.0)
	add_child(_tanks)


## Shut in under water (its air is what you breathe).
func submerged() -> bool:
	return under > SHUT and not sunk


## How deep it may go (m).
func good_for() -> float:
	return float(_sub["depth"])


func state_to_dict() -> Dictionary:
	var out := super()
	if ballast > 0.0:
		out["tanks"] = snappedf(ballast, 0.01)
		out["air"] = snappedf(air, 0.01)
	return out


func state_from_dict(data: Dictionary) -> void:
	super(data)
	ballast = clampf(float(data.get("tanks", 0.0)), 0.0, 1.0)
	air = clampf(float(data.get("air", 1.0)), 0.0, 1.0)


func _dry() -> void:
	super()
	ballast = 0.0
	air = 1.0
	_rising = 0.0


## Out through the hatch, down there: that is a dive, and you have the breath you took.
func let_out(player: Node3D) -> void:
	if under > SHUT + 0.4:
		player.global_position = to_global(Content.vec3(_sub["hatch"]))
		get_tree().get_first_node_in_group("world_root").systems["diving"].start(player)


func can_interact(player: Node) -> bool:
	return super(player) and (under < SHUT or player.global_position.distance_to(global_position) < 4.5)


func _hands() -> Vector3:
	var hands := super()
	if driver and not wrecked and not sunk:
		hands.z = Input.get_axis("rise", "sink")
	return hands


func _step(delta: float) -> void:
	under = maxf(0.0, _sea.level - global_position.y) if _water() else 0.0
	super(delta)
	if sunk:
		_show_lamps(false)
		return
	if _awake:
		_trim(_hands().z if manned() else 0.0, delta)
		_press(delta)
		_show_lamps(submerged() and manned())
	air = move_toward(air, 0.0 if submerged() and driver else 1.0, delta / float(_sub["air"]) if submerged() else delta * 0.25)
	if air <= 0.0 and driver:
		GameState.hurt(driver.DROWN_PER_SECOND * delta)


## Water into the tanks, or air. Asked for nothing, they settle to where it neither rises nor
## sinks; at the surface they stay blown.
func _trim(asked: float, delta: float) -> void:
	var was := ballast
	if absf(asked) > 0.05:
		ballast = clampf(ballast + asked * FILLS * delta, 0.0, 1.0)
	elif under > SHUT:
		ballast = move_toward(ballast, 0.5, FILLS * 1.5 * delta)
	elif ballast < 0.5:
		ballast = move_toward(ballast, 0.0, FILLS * delta)
	var works := absf(ballast - was) > 0.0001 and driver != null
	if works != _tanks.playing:
		_tanks.playing = works
	_bubbles.emitting = works and under > 0.2


func _climb() -> float:
	var delta := get_physics_process_delta_time()
	if under <= 0.05 and ballast <= 0.5:
		_rising = 0.0
		return super()
	var want := (0.5 - ballast) * 2.0 * CLIMBS - filled * 1.6
	# (As it nears the top it slows, and does not leap out.)
	if want > 0.0:
		want = minf(want, maxf(0.35, under * 1.5))
	_rising = move_toward(_rising, want, HEAVES_TO * delta)
	var lowest: float = _sea.level - _over + CLEAR
	if global_position.y + _rising * delta < lowest:
		_rising = maxf(_rising, minf((lowest - global_position.y) * 2.0, 2.0))
	return _rising


## Over the bed it slides up what is not steep, and stops at what is.
func _keep_off_the_ground(delta: float) -> void:
	if under < SHUT:
		super(delta)
		return
	var here := global_transform.basis
	var way := -here.z * speed + here.x * slip
	aground = false
	if way.length() < 0.05:
		return
	var bow := global_position + way.normalized() * _half.x + way * delta
	var ahead: float = _sea.over_ground(bow.x, bow.z)
	_over = minf(_over, ahead)
	if _sea.level - ahead + CLEAR > global_position.y + STEPS_OVER:
		if way.length() > 1.0:
			Audio.play_at("sounds/hull_scrape.wav", bow, -8.0, 0.7)
			take_damage(way.length())
		speed = 0.0
		slip = 0.0


func _fastest(throttle: float) -> float:
	return super(throttle) * (0.75 if under > SHUT else 1.0)


## Too deep: first it complains, then it lets water in, and in the end it gives way.
func _press(delta: float) -> void:
	var too := under - good_for()
	filled = minf(1.0, filled + maxf(0.0, too) * SEEPS * delta)
	if too <= -4.0:
		return
	var near := clampf(too / maxf(float(_sub["crush"]) - good_for(), 1.0), 0.0, 1.0)
	_creak -= delta
	if _creak <= 0.0:
		_creak = lerpf(CREAKS.x, CREAKS.y, near) * randf_range(0.7, 1.3)
		Audio.play_at("sounds/hull_creak_%d.wav" % randi_range(1, 3), global_position, lerpf(-10.0, 2.0, near), randf_range(0.8, 1.1))
		var rig := get_tree().get_first_node_in_group("camera_rig")
		if rig and driver and near > 0.0:
			rig.shake(0.1 + 0.25 * near)
	if near >= 1.0:
		take_damage(9.0 * delta)
		if wrecked:
			_founder()


func _founder() -> void:
	super()
	_bubbles.emitting = false
	_tanks.stop()


func _swell_under() -> Vector3:
	var out := super() * exp(-under * 0.5)
	out.y += clampf(_rising / maxf(absf(speed) + 2.5, 0.1), -0.45, 0.45) * signf(speed + 0.01)
	return out


# --- Lamps and bubbles ----------------------------------------------------------------------

func _hang_lamps() -> void:
	for at: Array in _sub["lamps"]:
		var lamp := Node3D.new()
		lamp.position = Content.vec3(at)
		lamp.rotation = Vector3(-0.16, -signf(lamp.position.x) * 0.06, 0.0)
		var light := SpotLight3D.new()
		light.spot_range = 30.0
		light.spot_angle = 27.0
		light.spot_attenuation = 0.7
		light.light_energy = 9.0
		light.light_color = Color(1.0, 0.95, 0.82)
		light.shadow_enabled = false
		# (One light does for both where every light costs a pass.)
		if Materials.high_quality or _lamps.is_empty():
			lamp.add_child(light)
		var beam := MeshInstance3D.new()
		beam.mesh = Spotter._cone_of_light()
		beam.material_override = _beam_look()
		beam.scale = Vector3(3.2, 3.2, 10.0)
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lamp.add_child(beam)
		lamp.visible = false
		_model.add_child(lamp)
		_lamps.append(lamp)


static var _beam: StandardMaterial3D

## The spotter's beam, seen through the haze down there and not lost in it.
static func _beam_look() -> StandardMaterial3D:
	if _beam == null:
		_beam = Spotter._beam_material.duplicate()
		_beam.disable_fog = true
	return _beam


func _show_lamps(on: bool) -> void:
	for lamp in _lamps:
		lamp.visible = on


func _bubble_up() -> CPUParticles3D:
	var out := CPUParticles3D.new()
	out.amount = BUBBLES
	out.lifetime = 2.2
	out.emitting = false
	out.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	out.emission_box_extents = Vector3(_half.y, 0.1, _half.x * 0.5)
	out.gravity = Vector3(0, 1.6, 0)
	out.initial_velocity_min = 0.2
	out.initial_velocity_max = 0.7
	out.spread = 40.0
	out.direction = Vector3.UP
	out.scale_amount_min = 0.4
	out.scale_amount_max = 1.4
	out.mesh = bubble()
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(out)
	return out


static var _bubble: SphereMesh

## A bubble of air, for whoever lets one go.
static func bubble() -> SphereMesh:
	if _bubble == null:
		_bubble = SphereMesh.new()
		_bubble.radius = 0.05
		_bubble.height = 0.1
		_bubble.radial_segments = 8
		_bubble.rings = 4
		var skin := StandardMaterial3D.new()
		skin.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		skin.albedo_color = Color(0.8, 0.95, 1.0, 0.45)
		skin.roughness = 0.1
		skin.emission_enabled = true
		skin.emission = Color(0.25, 0.4, 0.42)
		_bubble.material = skin
	return _bubble
