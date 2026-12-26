extends MeshInstance3D
## What of the weather is in the air round you: rain and where it strikes the ground, leaves
## and paper that go with the wind, steam off a wet street in the sun. All of it is one mesh and
## one draw, and only in_the_air.gdshader moves it: each drop has its place in a box that goes
## with the camera, and whichever leaves it on one side comes in on the other. On a still, dry
## day it is not drawn at all.
##
## It is also what is heard of it: rain, less under a roof, wind, and thunder (`thunder`).

const Wind := preload("res://core/wind.gd")

enum { DROP, SPLASH, LEAF, STEAM, BRANCH }
## So many of each there are, on the phone's renderer and on the other.
const MANY := {DROP: [1500, 3000], SPLASH: [240, 420], LEAF: [34, 60], STEAM: [12, 20], BRANCH: [14, 24]}
## The box (m). (Along the ground a part of Wind.ROUND: the leaves go as far as the air does.)
const BOX := Vector3(24.0, 16.0, 24.0)
## How fast a drop falls, and how fast a storm carries it along (m/s).
const FALLS := 10.0
const CARRIED := 9.0
## Leaves fly from this wind on.
const LEAVES_FROM := 0.5
const LOOK_UP := 0.3
const ROOF := 14.0
## Under a roof no drop falls nearer than this (m).
const DRY := 4.0
const DRY_IN_A_ROOM := 9.0
## A camera that went faster than this has been put somewhere else (m/s).
const JUMP := 90.0

## How much of what a great storm breaks off the palms lies about, 0 to 1.
var branches := 0.0
## Whose lamps light the drops (core/night_lights.gd).
var night_lights: Node3D
var _look := ShaderMaterial.new()
var _fallen := Vector3.ZERO
var _was_at := Vector3.ZERO
var _moves := Vector3.ZERO
var _look_up := 0.0
var _dry := 0.0
var _loud := {}  # a player -> how loud it is by now (0 to 1)
var _hears_rain: AudioStreamPlayer
var _hears_wind: AudioStreamPlayer


func _init() -> void:
	name = "InTheAir"
	top_level = true
	visible = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ignore_occlusion_culling = true
	custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)  # (it is round the camera)
	mesh = _made(1 if Materials.high_quality else 0)
	_look.shader = load("res://core/in_the_air.gdshader")
	_look.render_priority = 1  # (before glass and smoke, whichever is nearer)
	_look.set_shader_parameter("box", BOX)
	material_override = _look


func _ready() -> void:
	_hears_rain = _heard("sounds/rain.wav")
	_hears_wind = _heard("sounds/wind.wav")


func _heard(path: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = &"Effects"
	player.stream = Audio.stream(path, true)
	player.volume_db = -80.0
	add_child(player)
	return player


## Four corners each. VERTEX: its place in the box; UV: which corner; UV2: how much of it there
## has to be before this one is there (0 to 1), and which of them it is.
static func _made(tier: int) -> ArrayMesh:
	var places := PackedVector3Array()
	var corners := PackedVector2Array()
	var which := PackedVector2Array()
	var indices := PackedInt32Array()
	var dice := RandomNumberGenerator.new()
	dice.seed = 35
	for kind: int in MANY:
		var many: int = MANY[kind][tier]
		for k in many:
			var place := Vector3(dice.randf(), dice.randf(), dice.randf()) * BOX
			var first := places.size()
			for corner in [Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 1)]:
				places.append(place)
				corners.append(corner)
				which.append(Vector2((k + 0.5) / many, kind))
			indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = places
	arrays[Mesh.ARRAY_TEX_UV] = corners
	arrays[Mesh.ARRAY_TEX_UV2] = which
	arrays[Mesh.ARRAY_INDEX] = indices
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


## As it is now: how hard it rains, how much the ground steams (each 0 to 1).
func show_now(delta: float, rain: float, steam: float) -> void:
	var hard := Wind.hard()
	var leaves := clampf((hard - LEAVES_FROM) * 2.0, 0.0, 1.0) * (1.0 - rain * 0.6)
	var camera := get_viewport().get_camera_3d()
	var about := camera != null and (rain > 0.0 or steam > 0.0 or leaves > 0.0 or branches > 0.0)
	_sound(rain, hard, delta)
	if visible != about:
		visible = about
	if not about:
		return
	var eye := camera.global_position
	var went := (eye - _was_at) / maxf(delta, 0.001)
	_was_at = eye
	_moves = _moves.lerp(went, minf(1.0, delta * 8.0)) if went.length() < JUMP else Vector3.ZERO
	var falls := Vector3(Wind.now.x * CARRIED, -FALLS, Wind.now.z * CARRIED)
	_fallen = (_fallen + falls * delta).posmodv(BOX)
	_look_up -= delta
	if _look_up <= 0.0:
		_look_up = LOOK_UP
		_dry = _how_dry(eye)
	var ground := _ground(eye) if _dry < DRY_IN_A_ROOM else Vector2.ZERO
	_look.set_shader_parameter("much", Vector4(rain, ground.x, leaves * ground.x, steam * ground.x))
	_look.set_shader_parameter("fallen", _fallen)
	_look.set_shader_parameter("rush", falls - _moves)
	_look.set_shader_parameter("ground", ground.y)
	_look.set_shader_parameter("dry", _dry)
	_look.set_shader_parameter("branches", branches * ground.x)
	if night_lights and rain > 0.0:
		_look.set_shader_parameter("beam_at", night_lights.beam_at)
		_look.set_shader_parameter("beam_to", night_lights.beam_to)


## Is there ground round you that is flat enough to say so (1 or 0), and how high it is (m).
func _ground(eye: Vector3) -> Vector2:
	var world := get_tree().get_first_node_in_group("world_root")
	if world == null or world.get("player") == null:
		return Vector2(0.0, 0.0)
	var gen: RefCounted = world.world_gen
	var on: Node3D = world.player.vehicle if world.player.vehicle else world.player
	var flat: bool = gen == null or gen.in_city(eye.x, eye.z)
	return Vector2(1.0 if flat and absf(eye.y - on.global_position.y) < 9.0 else 0.0, on.global_position.y)


## How far round the camera it is dry (m): under an awning, a bridge or a roof.
func _how_dry(eye: Vector3) -> float:
	var world := get_tree().get_first_node_in_group("world_root")
	var rooms: Node = world.systems.get("rooms") if world else null
	if rooms and rooms.at(eye):
		return DRY_IN_A_ROOM
	var up := PhysicsRayQueryParameters3D.create(eye, eye + Vector3.UP * ROOF)
	return DRY if not get_world_3d().direct_space_state.intersect_ray(up).is_empty() else 0.0


## The camera is in a room.
func in_a_room() -> bool:
	return _dry >= DRY_IN_A_ROOM


func _sound(rain: float, wind: float, delta: float) -> void:
	var under := 0.25 if _dry >= DRY_IN_A_ROOM else 0.6 if _dry > 0.0 else 1.0
	_swell(_hears_rain, pow(clampf(rain, 0.0, 1.0), 0.8) * under, delta)
	_swell(_hears_wind, smoothstep(0.4, 1.3, wind) * under, delta)


## Louder or softer, little by little (0 to 1). What is not to be heard does not play.
func _swell(player: AudioStreamPlayer, to: float, delta: float) -> void:
	if to <= 0.002 and not player.playing:
		return
	var loud := move_toward(_loud.get(player, 0.0), to, delta * 0.8)
	_loud[player] = loud
	# (In a browser every set is a call out of the engine: only when there is a change to hear.)
	var db := linear_to_db(maxf(loud, 0.0001))
	if absf(db - player.volume_db) >= 0.05:
		player.volume_db = db
	if loud <= 0.002 and to <= 0.002:
		player.stop()
	elif not player.playing:
		player.play()


## `far`: 0 near by, 1 a long way off.
func thunder(far: float) -> void:
	Audio.play_ui("sounds/thunder_%d.wav" % (1 if far < 0.5 else 2), lerpf(-3.0, -11.0, far))
