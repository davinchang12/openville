extends Node3D
## What a shot does, whoever fires it: `fire` sends it on its way, finds what it touches
## (core/hit_volumes.gd), hurts it, and shows and sounds what happened. A blast is here too
## (`blast`), and what a crime all of it is when you did it.
##
## Whoever is hit is told by `struck_by_shot(part, damage, from, point)` where they have it,
## and otherwise by what they have for any other harm.
##
## Flashes, tracers and puffs are a few nodes used over and over: nothing is made or freed
## by a shot, however fast they come.

const HitVolumes := preload("res://core/hit_volumes.gd")
const Trunks := preload("res://core/trunks.gd")
const Weapon := preload("res://core/weapon.gd")
const Injury := preload("res://core/injury.gd")
const VehicleDamage := preload("res://core/vehicle_damage.gd")
const CarWindow := preload("res://core/car_window.gd")
const GunMarks := preload("res://core/gun_marks.gd")

## What flies off each surface: [colour, how many, how big (m), how fast (m/s), how it falls
## (m/s²), seconds].
const PUFFS := {
	&"stone": [Color(0.72, 0.69, 0.64, 0.75), 9, 0.16, 1.6, -1.5, 0.6],
	&"earth": [Color(0.42, 0.33, 0.22, 0.85), 10, 0.15, 2.2, -6.0, 0.55],
	&"wood": [Color(0.56, 0.42, 0.27, 0.9), 9, 0.07, 2.4, -7.0, 0.5],
	&"metal": [Color(1.0, 0.8, 0.42, 1.0), 9, 0.035, 4.5, -9.0, 0.28],
	&"glass": [Color(0.82, 0.92, 0.96, 0.9), 14, 0.045, 2.6, -9.0, 0.5],
	&"rubber": [Color(0.16, 0.16, 0.17, 0.7), 7, 0.12, 1.4, 0.5, 0.6],
	&"cloth": [Color(0.86, 0.83, 0.78, 0.6), 6, 0.10, 1.1, -1.0, 0.4],
	&"water": [Color(0.86, 0.94, 0.98, 0.85), 12, 0.10, 3.2, -9.0, 0.5],
}
const FLASHES := 6
const TRACERS := 14
const PUFFERS := 12
const SOUNDS := 10
const FLASH_SECONDS := 0.05
const TRACER_SECONDS := 0.07
## Shots go on being heard this far off (m).
const HEARD := 200.0
## The share of a shot's damage a car's bodywork, its glass, a tyre or its tank takes, for a
## vehicle that has nothing to say about where it was hit.
const ON_A_VEHICLE := {&"body": 0.25, &"glass": 0.08, &"tyre": 0.1, &"tank": 1.0}
## Behind a window you are out of sight, not out of reach: the share that comes through.
const THROUGH_GLASS := 0.6
## Of you, at the wheel with nowhere to duck, a smaller one.
const AT_YOU := 0.4
## One gun is one noise to the street for this long (s): a burst is not ten crimes.
const SAME_NOISE := 3.0
## A shot that carries less far than this (the weapon's "loudness", m) is no noise to the
## street, only to who stands near.
const QUIET := 30.0
## A shot this near a spill of petrol lights it (m).
const LIGHTS := 0.9
## Behind something solid a blast has this share of its harm left.
const SHELTERED := 0.12

var world: Node3D
## Every shot fired, for whoever wants to know: by, from, where to.
signal fired(by: Node3D, muzzle: Vector3, hits: Array[Dictionary])
## Where a shot is nobody's business (a shooting range): each is asked `(at) -> bool`.
var free_ground: Array[Callable] = []

var _flashes: Array[MeshInstance3D] = []
var _flash_left := PackedFloat32Array()
## The holes and the shells they leave.
var marks: GunMarks
## At a muzzle, and of a blast.
var _star: Mesh
var _ball: QuadMesh
var _light: OmniLight3D
var _tracers: Array[MeshInstance3D] = []
var _tracer_left := PackedFloat32Array()
var _puffs: Array[CPUParticles3D] = []
var _voices: Array[AudioStreamPlayer3D] = []
var _next := {"flash": 0, "tracer": 0, "puff": 0, "voice": 0}
## When each shooter was last heard (s of play), by instance id.
var _noise := {}
var _now := 0.0


func setup(p_world: Node3D) -> void:
	world = p_world
	_star = _spikes()
	_ball = QuadMesh.new()
	_ball.size = Vector2(0.34, 0.34)
	_ball.material = _glowing(Color(1.0, 0.78, 0.38), true)
	for i in FLASHES:
		_flashes.append(_shown(_star))
		_flash_left.append(0.0)
	var streak := BoxMesh.new()
	streak.size = Vector3(0.018, 0.018, 1.0)
	streak.material = _glowing(Color(1.0, 0.86, 0.55, 0.55), false)
	for i in TRACERS:
		_tracers.append(_shown(streak))
		_tracer_left.append(0.0)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.74, 0.4)
	_light.omni_range = 7.0
	_light.visible = false
	add_child(_light)
	for i in PUFFERS:
		_puffs.append(_puffer())
	for i in SOUNDS:
		var voice := AudioStreamPlayer3D.new()
		voice.unit_size = 14.0
		voice.max_distance = HEARD
		add_child(voice)
		_voices.append(voice)
	marks = GunMarks.new()
	add_child(marks)
	set_process(false)


func _shown(mesh: Mesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	add_child(node)
	return node


static func _glowing(color: Color, facing: bool) -> StandardMaterial3D:
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow.albedo_color = color
	if facing:
		glow.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		glow.billboard_keep_scale = true
		glow.albedo_texture = VehicleDamage._puff_texture()
	return glow


## The flash at a muzzle: long and short tongues, white hot in the middle and gone at the tips.
static func _spikes() -> Mesh:
	var kit := SurfaceTool.new()
	kit.begin(Mesh.PRIMITIVE_TRIANGLES)
	const TONGUES := [0.27, 0.15, 0.22, 0.13, 0.25, 0.17, 0.2]
	var count := TONGUES.size() * 2
	var rim: Array[Vector3] = []
	for k in count:
		var turn := TAU * k / count + 0.3
		rim.append(Vector3(cos(turn), sin(turn), 0.0) * (float(TONGUES[k / 2]) if k % 2 == 0 else 0.055))
	for k in count:
		for corner: Array in [[Vector3.ZERO, Color(1.0, 0.95, 0.75, 1.0)], [rim[(k + 1) % count], Color(1.0, 0.55, 0.15, 0.6 if k % 2 == 0 else 0.0)], [rim[k], Color(1.0, 0.55, 0.15, 0.0 if k % 2 == 0 else 0.6)]]:
			kit.set_color(corner[1])
			kit.add_vertex(corner[0])
	var look := _glowing(Color.WHITE, true)
	look.albedo_texture = null
	look.vertex_color_use_as_albedo = true
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	kit.set_material(look)
	return kit.commit()


func _puffer() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.95
	p.spread = 38.0
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.5
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	look.billboard_keep_scale = true
	look.vertex_color_use_as_albedo = true
	look.albedo_texture = VehicleDamage._puff_texture()
	mesh.material = look
	p.mesh = mesh
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = fade
	# (One at rest would still be drawn, with nothing in it.)
	p.visible = false
	p.finished.connect(p.hide)
	add_child(p)
	return p


# --- A shot ------------------------------------------------------------------------------

## One pull of the trigger: every bullet or pellet of it from `muzzle` along `aim`, each
## anywhere within `spread` (radians) of it. `dice` are the shooter's own. What each hit.
## `with`: who sits in the same car, and the car: out of the line, since they fire out of it.
func fire(by: Node3D, def: Dictionary, muzzle: Vector3, aim: Vector3, spread: float, dice: RandomNumberGenerator, with: Array = []) -> Array[Dictionary]:
	var reach := float(def.get("reach", 100.0))
	var except: Array = [by] + with
	if by.get("vehicle"):
		except.append(by.get("vehicle"))
	var hits: Array[Dictionary] = []
	for i in int(def.get("pellets", 1)):
		var way := Weapon.within_cone(aim, spread, dice)
		var hit := HitVolumes.ray(world, muzzle, muzzle + way * reach, except)
		var far: float = hit["far"] if not hit.is_empty() else reach
		if i < 5:
			_trace(muzzle, way, far)
		if hit.is_empty():
			continue
		if i < 5:
			puff(hit["surface"], hit["at"], hit["normal"])
			if hit["who"] == null:
				marks.hole(hit["surface"], hit["at"], hit["normal"])
		hits.append(hit)
	left(by, def, muzzle)
	marks.shell(by, def, muzzle, aim)
	for hit in hits:
		if is_instance_valid(hit["who"]):
			_lands(hit, def, by)
		elif by == world.player and hit["who"] == null and hit["surface"] != &"water":
			# (Yours only: a shot of theirs beside your holed tank would be the end of you.)
			var spilt := get_tree().get_first_node_in_group("fuel_trail")
			if spilt:
				spilt.light(hit["at"], LIGHTS)
	fired.emit(by, muzzle, hits)
	return hits


## What anyone sees and hears of a shot leaving a weapon.
func left(by: Node3D, def: Dictionary, muzzle: Vector3) -> void:
	if def.get("flash", true):
		_flash(muzzle)
	sound(String(def.get("sound", "")), muzzle, float(def.get("volume", 0.0)), float(def.get("pitch", 1.0)) * randf_range(0.96, 1.04))
	_noise_of(by, muzzle, float(def.get("loudness", HEARD)) < QUIET)


## A shot has reached someone or something. Through a car's window it goes on to whoever sits
## behind it; a rider has nothing before them.
func _lands(hit: Dictionary, def: Dictionary, by: Node3D) -> void:
	var who: Node3D = hit["who"]
	if hit.get("rider", false):
		hit["found"] = true
		hit["fell"] = _hurt_occupant(who, 0, hit["part"], Weapon.damage(def, hit["far"], hit["part"]), by)
		return
	if hit["part"] == &"glass" and who.has_method("seats_taken"):
		var yours: bool = world.player.vehicle == who and by != world.player
		var behind := CarWindow.behind_glass(who, who.seats_taken() + ([0] if yours else []), hit["at"], -hit["normal"], world._driving_side())
		if not behind.is_empty():
			hit["found"] = true
			hit["behind"] = behind["part"]
			who.break_glass()
			if yours and behind["seat"] == 0:
				world.player.struck_by_shot(behind["part"], Weapon.damage(def, hit["far"], behind["part"]) * AT_YOU, by, hit["at"])
				return
			if not who.get("became"):  # (its driver may have run for it from the noise of the glass)
				hit["fell"] = _hurt_occupant(who, behind["seat"], behind["part"], Weapon.damage(def, hit["far"], behind["part"]) * THROUGH_GLASS, by)
			return
	hurt(who, hit["part"], Weapon.damage(def, hit["far"], hit["part"]), by, hit["at"])


## Whoever sits in a car has been hit in it. Yours is a crime as it is on the pavement.
## True: they went down for it.
func _hurt_occupant(car: Node3D, seat: int, part: StringName, harm: float, by: Node3D) -> bool:
	var fair: bool = car.get("hunt") != null
	var cop := "_cop" if car.is_in_group("police") else ""
	var where := car.global_position
	var known: bool = car.has_meta("shot_by_you")
	car.set_meta("shot_by_you", true)
	var fell: bool = car.occupant_hit(seat, part, harm, by)
	if fair or not is_instance_valid(by) or not by.is_in_group("player") or (known and not fell):
		return fell
	GameState.report_crime(("killing" if fell else "shooting") + cop, where, by)
	return fell


## Harm from a weapon to whoever or whatever `who` is. Yours is a crime: the first time
## you hurt someone, and again when they go down for it.
func hurt(who: Node3D, part: StringName, damage: float, by: Node3D, point: Vector3) -> void:
	if who.get("became"):
		who = who.became  # (out of the traffic since: its driver ran from the noise, or the pellet before)
	if who.is_in_group("vehicle") or who.is_in_group("on_wheels"):
		_hurt_vehicle(who, part, damage, by, point)
		return
	var up: bool = who.is_in_group("player") or not _is_down(who)
	if who.has_method("struck_by_shot"):
		who.struck_by_shot(part, damage, by, point)
	elif who.has_method("take_hit"):
		who.take_hit(damage, by)
	if not up or not is_instance_valid(by) or not by.is_in_group("player") or who.is_in_group("fair_game"):
		return
	var kind := "killing" if _is_down(who) else "shooting"
	if kind == "shooting" and who.has_meta("shot_by_you"):
		return
	who.set_meta("shot_by_you", true)
	GameState.report_crime(kind + ("_cop" if who.is_in_group("police") else ""), who.global_position, by)


func _hurt_vehicle(car: Node3D, part: StringName, damage: float, by: Node3D, point: Vector3) -> void:
	# (Last: a car out of the traffic may be another node after it.)
	if car.has_method("struck_by_shot"):
		car.struck_by_shot(part, damage, by, point)
	elif car.has_method("take_damage"):
		car.take_damage(damage * float(ON_A_VEHICLE.get(part, 0.25)), by)


static func _is_down(who: Node3D) -> bool:
	return who.get("state") == "down"


## Anyone near runs from the noise (Person._on_crime), and when it is yours an officer who
## hears it comes to look.
func _noise_of(by: Node3D, where: Vector3, muffled := false) -> void:
	if may_shoot(where):
		return
	var id := by.get_instance_id()
	if _now - float(_noise.get(id, -SAME_NOISE)) < SAME_NOISE:
		return
	if _noise.size() > 64:
		_noise.clear()  # (long forgotten, most of them)
	_noise[id] = _now
	GameState.report_crime("muffled" if muffled else "gunfire", where, by)


func may_shoot(where: Vector3) -> bool:
	return free_ground.any(func(there: Callable) -> bool: return there.call(where))


# --- A blast -----------------------------------------------------------------------------

## Something goes off at `where`: `harm` at its middle, nothing at `radius`, little behind
## anything solid. It takes people off their feet and dents cars, or worse. `loud`: a bang,
## not a bottle breaking.
func blast(where: Vector3, radius: float, harm: float, by: Node3D, loud := true) -> void:
	sound("sounds/explosion.wav" if loud else "sounds/glass_break.wav", where, 6.0 if loud else 0.0)
	_flash(where, 14.0 if loud else 6.0)
	for k in 3:
		puff(&"stone" if k else &"metal", where + Vector3.UP * (0.3 + 0.4 * k), Vector3.UP, 6.0)
	var spilt := get_tree().get_first_node_in_group("fuel_trail")
	if spilt:
		spilt.light(where, radius * 0.6)
	var people: Array = Nearby.around(&"npc", where, radius) + Nearby.around(&"animal", where, radius)
	if world.player.vehicle == null:
		people.append(world.player)
	var killed := false
	for who: Node3D in people:
		var share := _blast_share(where, who.global_position + Vector3.UP * 0.9, radius)
		if share <= 0.0 or not who.visible or not who.has_method("struck") or _is_down(who):
			continue
		var away := (who.global_position - where) * Vector3(1, 0, 1)
		away = away.normalized() if away.length() > 0.05 else Vector3.FORWARD
		who.struck(away * (Injury.HIT_FREE + harm * share / Injury.HIT_HARM), by)
		killed = killed or (who != world.player and float(who.get("health")) <= 0.0 and not who.is_in_group("fair_game"))
	for group: StringName in [&"vehicle", &"on_wheels"]:
		for car: Node3D in Nearby.around(group, where, radius + 2.0):
			var share := _blast_share(where, car.global_position + Vector3.UP * 0.7, radius + 1.5)
			if share > 0.0 and car.has_method("take_damage"):
				car.take_damage(harm * share, by)
	GameState.report_crime("explosion", where, by)
	if killed:
		GameState.report_crime("killing", where, by)


func _blast_share(where: Vector3, at: Vector3, radius: float) -> float:
	var share := 1.0 - where.distance_to(at) / radius
	if share <= 0.0:
		return 0.0
	var wall := world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(where + Vector3.UP * 0.4, at, 1 | Trunks.LAYER))
	return share if wall.is_empty() else share * SHELTERED


# --- What is seen and heard of it ----------------------------------------------------------

func _turn(of: String, count: int) -> int:
	var i: int = _next[of]
	_next[of] = (i + 1) % count
	return i


func sound(path: String, where: Vector3, volume_db := 0.0, pitch := 1.0) -> void:
	var stream := Audio.stream(path) if path != "" else null
	if stream == null:
		return
	var voice := _voices[_turn("voice", SOUNDS)]
	voice.stream = stream
	voice.volume_db = volume_db
	voice.pitch_scale = pitch
	voice.global_position = where
	voice.play()


func _flash(where: Vector3, size := 1.0) -> void:
	var i := _turn("flash", FLASHES)
	_flashes[i].global_position = where
	_flashes[i].mesh = _star if size <= 1.0 else _ball
	_flashes[i].scale = Vector3.ONE * size
	_flashes[i].visible = true
	_flash_left[i] = FLASH_SECONDS * (1.0 if size <= 1.0 else 4.0)
	_light.global_position = where + Vector3.UP * 0.15
	_light.light_energy = 1.6 if size <= 1.0 else 8.0
	_light.omni_range = 7.0 if size <= 1.0 else 18.0
	_light.visible = Materials.high_quality or size > 1.0
	set_process(true)


func _trace(from: Vector3, way: Vector3, far: float) -> void:
	if far < 3.0:
		return
	var i := _turn("tracer", TRACERS)
	var near := minf(1.2, far * 0.3)
	var node := _tracers[i]
	node.global_transform = Transform3D(Basis.looking_at(way, Vector3.UP if absf(way.y) < 0.98 else Vector3.RIGHT), from + way * (near + far) * 0.5)
	node.scale = Vector3(1, 1, minf(far, 90.0) - near)
	if far > 90.0:
		node.global_position = from + way * (near + 90.0) * 0.5
	node.visible = true
	_tracer_left[i] = TRACER_SECONDS
	set_process(true)


## A puff of whatever `surface` is made of, off it along `normal`.
func puff(surface: StringName, where: Vector3, normal: Vector3, larger := 1.0) -> void:
	var look: Array = PUFFS.get(surface, PUFFS[&"stone"])
	var p := _puffs[_turn("puff", PUFFERS)]
	p.global_position = where + normal * 0.03
	p.color = look[0]
	p.amount = look[1]
	(p.mesh as QuadMesh).size = Vector2.ONE * look[2] * larger
	p.direction = normal
	p.initial_velocity_min = look[3] * 0.4 * sqrt(larger)
	p.initial_velocity_max = look[3] * sqrt(larger)
	p.gravity = Vector3(0, look[4], 0)
	p.lifetime = look[5] * sqrt(larger)
	p.visible = true
	p.restart()
	p.emitting = true


func _physics_process(delta: float) -> void:
	_now += delta


## Only while something still glows.
func _process(delta: float) -> void:
	var going := false
	for i in FLASHES:
		if _flash_left[i] > 0.0:
			_flash_left[i] -= delta
			_flashes[i].visible = _flash_left[i] > 0.0
			going = going or _flashes[i].visible
	for i in TRACERS:
		if _tracer_left[i] > 0.0:
			_tracer_left[i] -= delta
			_tracers[i].visible = _tracer_left[i] > 0.0
			going = going or _tracers[i].visible
	if not going:
		_light.visible = false
		set_process(false)
