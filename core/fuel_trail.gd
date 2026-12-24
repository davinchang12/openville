extends Node3D
## Fuel on the road: what runs out of a tank with a hole in it, and the fire that runs
## along it. One node for the whole world, two draws: the spots are flat discs in a
## MultiMesh and the flames upright ones in another, there only while something burns.
##
## A spot is where a vehicle's fuel landed. Lit (by a burning car, a blast, a shot), it
## burns for a while and lights every spot near it a moment later, so the fire walks up
## the trail to whatever is still leaking. Once it has burnt, it is gone.

const SPOTS := 160
const LIFT := 0.025
const SPOT_SIZE := 0.95
const BURNS_FOR := 9.0        # s
const SPREADS_AFTER := 0.16   # s from one spot to the next
const SPREADS_TO := 1.7       # m
const HURTS_WITHIN := 1.1     # m
const HURTS := 14.0           # health a second, taken every HURT_EVERY
const HURT_EVERY := 0.5
const REACHES_CAR := 2.4      # m from the middle of a leaking car's tank

## Where each spot is, and how long it has burnt (-1: it does not).
var spots := PackedVector3Array()
var burning := PackedFloat32Array()
var _next := 0
var _fire: MultiMeshInstance3D
var _puddles: MultiMeshInstance3D
var _at_fire: Marker3D
var _hurt_in := 0.0
var _sound: AudioStreamPlayer3D


## The world's fuel, made the first time any is spilt.
static func of(tree: SceneTree) -> Node3D:
	var found := tree.get_first_node_in_group("fuel_trail") as Node3D
	if found:
		return found
	var trail: Node3D = load("res://core/fuel_trail.gd").new()
	var root := tree.get_first_node_in_group("world_root")
	(root if root else tree.current_scene).add_child(trail)
	return trail


func _init() -> void:
	add_to_group("fuel_trail")
	top_level = true
	var disc := QuadMesh.new()
	disc.orientation = PlaneMesh.FACE_Y
	_puddles = _drawn(disc, preload("res://core/puddle.gdshader"))
	var flame := QuadMesh.new()
	flame.size = Vector2(1.1, 1.5)
	flame.center_offset = Vector3(0, 0.7, 0)
	_fire = _drawn(flame, preload("res://core/flame.gdshader"))
	_at_fire = Marker3D.new()
	add_child(_at_fire)
	set_process(false)


func _drawn(mesh: QuadMesh, shader: Shader) -> MultiMeshInstance3D:
	var paint := ShaderMaterial.new()
	paint.shader = shader
	mesh.material = paint
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = SPOTS
	many.visible_instance_count = 0
	var out := MultiMeshInstance3D.new()
	out.multimesh = many
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.custom_aabb = AABB(Vector3(-4000, -200, -4000), Vector3(8000, 800, 8000))  # (its spots are anywhere)
	add_child(out)
	return out


## Fuel lands here (a point on the road).
func spill(at: Vector3) -> void:
	if spots.size() < SPOTS:
		spots.append(at)
		burning.append(-1.0)
	else:
		spots[_next] = at
		burning[_next] = -1.0
	_next = (_next + 1) % SPOTS
	_draw()


## A flame at `at`: whatever fuel is within `reach` metres of it catches.
func light(at: Vector3, reach := SPREADS_TO) -> bool:
	var caught := false
	for i in spots.size():
		if burning[i] < 0.0 and spots[i].distance_to(at) < reach:
			burning[i] = 0.0
			caught = true
	if caught:
		set_process(true)
	return caught


func on_fire() -> int:
	var count := 0
	for seconds in burning:
		count += 1 if seconds >= 0.0 else 0
	return count


func _process(delta: float) -> void:
	_hurt_in -= delta
	var hurts := _hurt_in <= 0.0
	if hurts:
		_hurt_in = HURT_EVERY
	var alight := PackedInt32Array()
	for i in spots.size():
		if burning[i] < 0.0:
			continue
		var before := burning[i]
		burning[i] += delta
		if before < SPREADS_AFTER and burning[i] >= SPREADS_AFTER:
			light(spots[i])
			_reach_cars(spots[i])
		alight.append(i)
	var middle := Vector3.INF if alight.is_empty() else spots[alight[alight.size() / 2]]
	if hurts:
		_burn_people(alight)
	for k in range(spots.size() - 1, -1, -1):
		if burning[k] > BURNS_FOR:
			spots.remove_at(k)
			burning.remove_at(k)
			_next = spots.size() % SPOTS
	_draw()
	if alight.is_empty():
		set_process(false)
	_crackle(middle)


## The fire has come up a trail to a car that leaks: the car catches.
func _reach_cars(at: Vector3) -> void:
	for car in Nearby.around(&"vehicle", at, REACHES_CAR + 3.0):
		if car.wear != null and car.wear.leaking and car.tank_spot().distance_to(at) < REACHES_CAR:
			car.catch_fire()


func _burn_people(alight: PackedInt32Array) -> void:
	if alight.is_empty():
		return
	var middle := spots[alight[0]]
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var burnt := false
	for person: Node3D in Nearby.around(&"npc", middle, 40.0) + ([player] if player and player.vehicle == null else []):
		for i in alight:
			if person.visible and person.global_position.distance_to(spots[i]) < HURTS_WITHIN:
				_at_fire.global_position = spots[i]
				if person == player:
					burnt = true
				else:
					person.take_hit(HURTS * HURT_EVERY, _at_fire)
				break
	if burnt:
		GameState.hurt(HURTS * HURT_EVERY)


func _crackle(middle: Vector3) -> void:
	if middle == Vector3.INF:
		if _sound:
			_sound.stop()
		return
	if _sound == null:
		_sound = Audio.loop_player("sounds/fire.wav", 0.0, 45.0)
		add_child(_sound)
	_sound.global_position = middle
	if not _sound.playing:
		_sound.play()


func _draw() -> void:
	var wet := 0
	var lit := 0
	for i in spots.size():
		var size := SPOT_SIZE * (0.8 + 0.4 * fposmod(i * 0.618, 1.0))
		_puddles.multimesh.set_instance_transform(wet, Transform3D(Basis(Vector3.UP, i * 1.7).scaled(Vector3(size, 1.0, size * 1.2)), spots[i] + Vector3.UP * LIFT))
		wet += 1
		if burning[i] >= 0.0:
			var tall := smoothstep(0.0, 0.5, burning[i]) * smoothstep(BURNS_FOR, BURNS_FOR - 2.5, burning[i])
			_fire.multimesh.set_instance_transform(lit, Transform3D(Basis.from_scale(Vector3(size, maxf(tall, 0.05) * (0.8 + 0.5 * fposmod(i * 0.37, 1.0)), size)), spots[i]))
			lit += 1
	_puddles.multimesh.visible_instance_count = wet
	_fire.multimesh.visible_instance_count = lit
