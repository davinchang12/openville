extends Node3D
## The police in a helicopter: whoever flies it (`hands`, through the same three controls
## the player has: core/helicopter.gd) and whoever looks out of it. This node hangs under
## the helicopter and faces where they look, so for everyone else it is an officer like any
## other: in the group "police", with a cone (Wanted.SIGHT "air") that walls, bridges and
## roofs stop, and tree crowns too (`Wanted.sees`).
##
## It circles whoever it has in sight, over the roofs. Nobody in sight, it circles where
## you were last seen and its searchlight goes round the search area. It flies in from out
## of view, stays while its fuel lasts (ON_STATION) or the chase does, and flies off again.

## How high over what is under it (m), how far out it circles, and how far ahead of itself
## on that circle it aims (rad).
const HEIGHT := 46.0
const CIRCLE := 42.0
## And over the roof of a tower it comes near (m; how near is near).
const OVER_ROOFS := 16.0
const ROOFS_WITHIN := 26.0
## It looks this far ahead for them (m, every STEP), and climbs this fast (m/s): one it
## could not be over in time it comes to as slowly as that takes.
const LOOKS_AHEAD := 130.0
const STEP := 13.0
const CLIMBS := 6.5
const LEADS := 0.75
const CRUISE := 38.0
const CIRCLING := 13.0
const ON_STATION := 80.0
## The searchlight goes over the ground at most this fast (m/s) while it looks for you,
## and after you once it has you.
const SWEEPS := 17.0
const FOLLOWS := 34.0
const BEAM := deg_to_rad(8.0)
const LIGHT := 150.0
const GONE := 380.0

## Down, it sees nothing (see Wanted._can_tell); "chase" while it is after you, "walk" on
## the way home.
var state := "chase"
var air := true
var helicopter: Node3D
var wanted: Node
var on_station := ON_STATION
## Where on the ground they look.
var looking := Vector3.ZERO
var leaving := false
var _way_off := Vector3.ZERO
var _sweep := 0.0
var _climb_over := 0.0
var _roof := 0.0
## As fast as it may go towards a tower it is not over yet (m/s).
var _held_back := INF
## The places it still has to look at ([where, metres on]), and what it found so far.
const PLACES := 3
var _places: Array[Array] = []
var _places_from := Vector3.ZERO
var _roof_found := 0.0
var _held_found := INF
var _feel := 0.0
var _light: SpotLight3D
var _beam: MeshInstance3D
static var _beam_mesh: ArrayMesh
static var _beam_material: StandardMaterial3D


## In flight at `from`, on its way to where you were last seen.
func setup(p_helicopter: Node3D, p_wanted: Node) -> void:
	name = "Spotter"
	helicopter = p_helicopter
	wanted = p_wanted
	helicopter.pilot = self
	helicopter.spin = 1.0
	# (Not a vehicle anyone may take, nor one that is saved: a police unit.)
	helicopter.remove_from_group("vehicle")
	helicopter.remove_from_group("interactable")
	helicopter.add_child(self)
	position = Vector3(0, 0.2, -1.3)
	add_to_group("police")
	looking = wanted.last_seen
	_light = SpotLight3D.new()
	_light.spot_range = LIGHT
	_light.spot_angle = rad_to_deg(BEAM)
	_light.spot_angle_attenuation = 0.35
	_light.spot_attenuation = 0.3
	_light.light_energy = 22.0
	_light.light_color = Color(0.93, 0.96, 1.0)
	_light.shadow_enabled = Materials.high_quality
	_light.visible = false
	add_child(_light)
	_beam = MeshInstance3D.new()
	_beam.mesh = _cone_of_light()
	_beam.material_override = _beam_material
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam.visible = false
	add_child(_beam)


func _process(delta: float) -> void:
	if helicopter.wrecked or helicopter.sunk:
		state = "down"
		_light.visible = false
		_beam.visible = false
		return
	on_station -= delta
	leaving = leaving or on_station <= 0.0 or wanted.stars < 3
	state = "walk" if leaving else "chase"
	_look(delta)


## Turns their eyes, and the light, to where they want to look.
func _look(delta: float) -> void:
	var at: Vector3 = wanted.player_position() if wanted.seen else wanted.last_seen
	if not wanted.seen:
		# Round and round the search area, in and out.
		_sweep += delta
		var out: float = wanted.search_radius() * (0.55 + 0.45 * sin(_sweep * 0.37))
		at += Vector3(cos(_sweep * 0.55), 0.0, sin(_sweep * 0.55)) * out
	looking = looking.move_toward(at, (FOLLOWS if wanted.seen else SWEEPS) * delta)
	var to := looking - global_position
	if Vector2(to.x, to.z).length() > 0.5:
		global_basis = Basis.looking_at(Vector3(to.x, 0.0, to.z), Vector3.UP)
	var lit: bool = not leaving and Materials.night > 0.35 and to.length() < LIGHT - 10.0 + kept_up()
	_light.visible = lit
	_beam.visible = lit
	if lit:
		_light.spot_range = LIGHT + kept_up()
		var down := atan2(-to.y, Vector2(to.x, to.z).length())
		_light.rotation.x = -down
		_beam.rotation.x = -down
		var long := to.length()
		var wide := long * tan(BEAM)
		_beam.scale = Vector3(wide, wide, long)


## The controls, for this step: turn, ahead, up.
func hands(_helicopter: Node3D) -> Vector3:
	var here := helicopter.global_position
	var middle: Vector3 = wanted.player_position() if wanted.seen else wanted.last_seen
	var to := here - middle
	to.y = 0.0
	var pace := CIRCLING
	var goal := middle
	if leaving:
		if _way_off == Vector3.ZERO:
			_way_off = to.normalized() if to.length() > 1.0 else Vector3.RIGHT
		goal = here + _way_off * 100.0
		pace = CRUISE
	else:
		var round := atan2(to.z, to.x) + LEADS
		goal = middle + Vector3(cos(round), 0.0, sin(round)) * CIRCLE
		pace = clampf(CIRCLING + maxf(0.0, to.length() - CIRCLE * 1.4) * 0.3 + _their_pace(), 0.0, CRUISE)
	var way := goal - here
	var wrong := wrapf(atan2(-way.x, -way.z) - helicopter.global_rotation.y, -PI, PI)
	# (Pointing the wrong way it turns first: slowly on, so that it turns tightly.)
	pace = minf(pace * clampf(1.25 - absf(wrong) / PI * 1.4, 0.15, 1.0), _held_back)
	return Vector3(clampf(wrong * 1.6, -1.0, 1.0), clampf((pace - helicopter.speed) * 0.16, -1.0, 1.0), clampf((_height_here(way) - here.y) * 0.2, -1.0, 1.0))


## Someone in a car has to be flown after, not only round.
func _their_pace() -> float:
	var car: Node3D = wanted.world.player.vehicle
	return absf(car.speed) if car and wanted.seen else 0.0


## How much higher than usual the towers keep it (m): its light has to
## reach that much further.
func kept_up() -> float:
	return maxf(0.0, _roof - looking.y - HEIGHT)


## How high to be just here: over the ground, and over whatever stands on its `way`.
func _height_here(way: Vector3) -> float:
	_feel -= get_physics_process_delta_time()
	if _feel <= 0.0:
		_feel = 0.4
		var from := helicopter.global_position
		var ahead := Vector3(helicopter.velocity.x, 0.0, helicopter.velocity.z) * 3.0 + Vector3.DOWN * 8.0
		var ray := PhysicsRayQueryParameters3D.create(from, from + ahead, 1)
		_climb_over = 30.0 if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty() else move_toward(_climb_over, 0.0, 2.0)
		_look_for_towers(from, way)
	_mind_the_towers()
	var ground: float = wanted.world.surface_at(helicopter.global_position.x, helicopter.global_position.z).y
	return maxf(maxf(ground, wanted.last_seen.y) + HEIGHT + _climb_over, _roof)


## The highest tower it comes near on its `way`, and how slowly to come to it. It may be
## pointing elsewhere still, and goes that way first: that counts as well. (Those of a big
## city are solid only near you: a ray does not find them all.)
func _look_for_towers(from: Vector3, way: Vector3) -> void:
	_places.clear()
	_places_from = from
	_roof_found = 0.0
	_held_found = INF
	var goes := Vector3(helicopter.velocity.x, 0.0, helicopter.velocity.z)
	for along: Vector3 in [Vector3(way.x, 0.0, way.z), goes * 4.0]:
		var far := minf(along.length(), LOOKS_AHEAD)
		var metres := 0.0
		while metres <= far:
			_places.append([from + along.normalized() * metres, metres])
			metres += STEP


## A few of those places in each step, and once it has them all it goes by them.
func _mind_the_towers() -> void:
	if _places.is_empty():
		return
	for k in mini(PLACES, _places.size()):
		var place: Array = _places.pop_back()
		var over := roof_over(wanted.world, place[0])
		_roof_found = maxf(_roof_found, over)
		if over > _places_from.y + 3.0:
			_held_found = minf(_held_found, maxf(0.0, float(place[1]) - STEP) * CLIMBS / (over - _places_from.y))
	if _places.is_empty():
		_roof = _roof_found
		_held_back = _held_found


## How high to be so as to clear the towers near a place.
static func roof_over(world: Node, at: Vector3) -> float:
	if world.city == null or not world.city.has_method("roof_near"):
		return 0.0
	return world.city.roof_near(at, ROOFS_WITHIN) + OVER_ROOFS


## Off the scene and out of sight: it can go.
func gone() -> bool:
	var camera := get_viewport().get_camera_3d()
	if helicopter.wrecked or helicopter.sunk:
		return camera == null or camera.global_position.distance_to(helicopter.global_position) > 90.0
	return leaving and (camera == null or camera.global_position.distance_to(helicopter.global_position) > GONE)


## The light in the air between the lamp and the ground: a cone 1 m wide and 1 m long
## along -Z, bright at the lamp.
static func _cone_of_light() -> ArrayMesh:
	if _beam_mesh:
		return _beam_mesh
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	const AROUND := 24
	for i in AROUND:
		var a := TAU * i / AROUND
		var b := TAU * (i + 1) / AROUND
		var near_a := Vector3(cos(a) * 0.01, sin(a) * 0.01, 0.0)
		var near_b := Vector3(cos(b) * 0.01, sin(b) * 0.01, 0.0)
		var far_a := Vector3(cos(a), sin(a), -1.0)
		var far_b := Vector3(cos(b), sin(b), -1.0)
		points.append_array([near_a, far_a, far_b, near_a, far_b, near_b])
		var bright := Color(0.85, 0.92, 1.0, 0.16)
		var faint := Color(0.85, 0.92, 1.0, 0.015)
		colors.append_array([bright, faint, faint, bright, faint, bright])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colors
	_beam_mesh = ArrayMesh.new()
	_beam_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_beam_material = StandardMaterial3D.new()
	_beam_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beam_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beam_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_beam_material.vertex_color_use_as_albedo = true
	_beam_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_beam_material.disable_receive_shadows = true
	return _beam_mesh
