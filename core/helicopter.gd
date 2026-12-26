extends "res://core/vehicle.gd"
## A helicopter: a vehicle ("air": true) that one rotor holds up. All it can do is push
## along its own mast, harder or softer, and everything it does in the air follows:
##
##   lift      the push against gravity. Whoever flies asks for a climb or a descent, and
##             the push is what gets it there and holds it level when they ask for nothing.
##   tilt      leaned over, part of the push goes sideways: that is how it moves, and with
##             no lift to spare how it sinks. It takes a moment to lean (TILT_RATE).
##   drag      what the air takes, a little at walking pace and a lot flat out: its top
##             speed is where that is all the lean gives.
##   inertia   nothing stops at once: let go, it leans back against the way it is going.
##   the ground  under the last few metres the air has nowhere to go and it settles softly.
##   the rotor   takes a few seconds to wind up, and a wreck's is winding down.
##
## Whoever has the controls is `driver` (the player) or `pilot` (anything with
## `hands(helicopter) -> Vector3`: core/spotter.gd). Both have the same three: turn (+ to
## the left), ahead, and up, each -1 to 1.
##
## The body stays upright for the engine's sake, as a car's does: the model leans.

const Shapes := preload("res://core/shapes.gd")

const SPIN_UP := 2.6    # s from standing to flying
const SPIN_DOWN := 6.0
const SPIN_LOST := 1.2  # s, once it is a wreck
## Slower than this share of its speed the rotor carries nothing.
const FLIES_FROM := 0.85
const MOST_AHEAD := deg_to_rad(25.0)
const MOST_ASIDE := deg_to_rad(35.0)
const TILT_RATE := 2.6  # 1/s: how soon it leans as far as it was asked to
const TURN_RATE := 3.0
const TURN := 1.5       # rad/s on the spot
const CLIMB := 9.0      # m/s, asked for all of it
const SINK := 7.0
## How it works towards the climb it was asked for (1/s), and the least and the most the
## rotor pushes, as shares of its weight.
const GOVERNS := 2.2
const PUSH := Vector2(0.45, 1.6)
## Hands off, it leans this much (rad) against each m/s it still goes.
const STEADIES := 0.055
const DRAG := 0.08      # 1/s; the rest of it grows with the speed (see setup)
const DRAG_UP := 0.15
## The last metres: this near the ground the air under it lets it down no faster than this.
const CUSHION := 7.0
const TOUCH_DOWN := 1.6
## Coming down this fast (m/s) is a landing; anything more is a crash, as is touching a
## wall at all.
const LANDING := 3.6
const CEILING := 260.0  # m over the sea: the air gets thin over the last 40
const RUBS := 9.0       # m/s² the ground takes off its skids

var pilot: Object
## How fast the rotor turns (0 standing, 1 flying).
var spin := 0.0
## How far it leans (rad): x ahead (nose down), y to its right.
var lean := Vector2.ZERO
var turning := 0.0
## Metres of air under the skids, as far as it feels them (INF: more than CUSHION).
var over := INF
var landed := false
## Someone leans out of one of its doors with a weapon: which (-1 left, 1 right, 0 nobody),
## the way they look, and whether the pad's two triggers are the weapon's meanwhile.
var door_side := 0
var door_way := Vector3.FORWARD
var triggers_taken := false
var _drag_more := 0.0
var _rotor: Node3D
var _tail: Node3D
var _disc: MeshInstance3D
var _blades: MeshInstance3D


func setup(p_vehicle_id: String, p_def: Dictionary, p_key: String) -> void:
	super(p_vehicle_id, p_def, p_key)
	floor_snap_length = 0.1
	var fastest := float(def["max_speed"])
	_drag_more = maxf(0.0, (GRAVITY * tan(MOST_AHEAD) / fastest - DRAG) / fastest)
	var main_rotor: Dictionary = def["rotor"]
	_rotor = _add_rotor(main_rotor, 4, 0.2)
	_blades = _rotor.get_child(0)
	_disc = _rotor.get_child(1)
	_tail = _add_rotor(def["tail_rotor"], 2, 0.12)
	_tail.rotation.z = -PI * 0.5
	# What the blades would hit, they hit: a disc over the cabin, just short of their tips.
	var sweep := CollisionShape3D.new()
	var round := CylinderShape3D.new()
	round.radius = float(main_rotor["radius"]) * 0.9
	round.height = 0.3
	sweep.shape = round
	sweep.position = Content.vec3(main_rotor["at"])
	add_child(sweep)
	if _engine:
		_engine.max_distance = 420.0
		_engine.unit_size = 14.0


func flying() -> bool:
	return spin >= FLIES_FROM and not wrecked and not sunk


## Up in the air, with room for whoever leaves it to fall.
func high_up() -> bool:
	return not landed and over == INF


func handbraking() -> bool:
	return false


func can_interact(player: Node) -> bool:
	return pilot == null and super(player)


## What whoever flies asks for: turn, ahead, up.
func _asked() -> Vector3:
	if wrecked or sunk:
		return Vector3.ZERO
	if pilot:
		return pilot.hands(self)
	if driver and not driver.get("away"):
		if door_side != 0:
			return _held_for_the_door()
		return Vector3(Input.get_axis("move_right", "move_left"), Input.get_axis("move_back", "move_forward"), Input.get_axis("sink", "rise"))
	return Vector3(0, 0, -1)  # (nobody: down it goes)


## With you in the door it keeps its height and flies on where the stick says. Whoever came
## along has the controls then, and turns that door to what you look at.
func _held_for_the_door() -> Vector3:
	var turn := Input.get_axis("move_right", "move_left")
	if not _riding().is_empty():
		var out := global_basis.x * door_side
		turn = clampf(turn + clampf(out.signed_angle_to(Vector3(door_way.x, 0.0, door_way.z), Vector3.UP) * 1.2, -0.6, 0.6), -1.0, 1.0)
	return Vector3(turn, Input.get_axis("move_back", "move_forward"), 0.0 if triggers_taken else Input.get_axis("sink", "rise"))


## Where whoever sits in the door (`own`: -1 the left one, 1 the right one) has their hips'
## place on the sill, facing out, in the model's space.
func at_the_door(own: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, -own * PI * 0.5), Vector3(own * 0.86, 0.2, 0.15))


func saddle() -> Transform3D:
	return _model.global_transform * at_the_door(door_side) if door_side != 0 else super()


## (Standing where it came to rest.)
func _left_alone() -> bool:
	return driver == null and pilot == null and landed and not (wrecked or sunk) and spin == 0.0 and velocity == Vector3.ZERO \
			and global_transform == _resting_at


func _step(delta: float) -> void:
	if _rescue_if_fallen():
		return
	_crash_cool -= delta
	last_impact = 0.0
	if wrecked or sunk:
		_tow_wreck(delta)
	var manned := driver != null or pilot != null
	var turns := manned and not wrecked and not sunk
	spin = move_toward(spin, 1.0 if turns else 0.0, delta / (SPIN_UP if turns else SPIN_LOST if wrecked or sunk else SPIN_DOWN))
	_show_rotors(delta)
	_update_engine_sound(float(def["max_speed"]))
	if not manned and spin == 0.0 and landed and velocity == Vector3.ZERO and global_transform == _resting_at:
		return  # (standing where it came to rest)
	var asked := _asked()
	over = _air_under()
	_fly(asked, delta)
	if global_position.y < _sea_level() + 0.4 and _depth() > 0.5 and not sunk:
		_flood()
	if sunk:
		_go_under()
	var was_at := global_transform
	var before := velocity
	move_and_slide()
	landed = is_on_floor()
	if not manned:
		_not_through_the_ground()
	_touches(before)
	speed = -global_transform.basis.z.dot(velocity)
	if landed and asked.z <= 0.0:
		var slide := Vector2(velocity.x, velocity.z).move_toward(Vector2.ZERO, RUBS * delta)
		velocity = Vector3(slide.x, 0.0, slide.y)
		speed = -global_transform.basis.z.dot(velocity)
	if over < 1.0 and absf(speed) > 0.5:
		_run_into(was_at, delta)
	_lean_model()
	on_ground = landed
	_resting_at = global_transform


## The forces on it for one step, from what was asked.
func _fly(asked: Vector3, delta: float) -> void:
	var here := global_transform.basis
	var ahead := -here.z.dot(velocity)
	var aside := here.x.dot(velocity)
	var carries := spin >= FLIES_FROM and not wrecked and not sunk
	var on_the_ground := landed and asked.z <= 0.0
	if not carries or on_the_ground:
		asked.x = 0.0
		asked.y = 0.0
	# Turning at speed it banks, as far as keeps it from sliding outward, and turns no
	# faster than such a bank lets it.
	var pace := maxf(absf(ahead), 0.1)
	var most_turn := minf(TURN, GRAVITY * tan(MOST_ASIDE) / pace)
	turning = lerpf(turning, asked.x * most_turn, minf(1.0, TURN_RATE * delta))
	rotate_y(turning * delta)
	var want := Vector2.ZERO
	if carries and not on_the_ground:
		want.x = asked.y * MOST_AHEAD if absf(asked.y) > 0.05 else clampf(-ahead * STEADIES, -MOST_AHEAD, MOST_AHEAD)
		want.y = clampf(atan(-turning * ahead / GRAVITY) - aside * STEADIES, -MOST_ASIDE, MOST_ASIDE)
	lean = lean.lerp(want, minf(1.0, TILT_RATE * delta))
	# The push along the mast.
	var mast := here * Basis.from_euler(Vector3(-lean.x, 0.0, -lean.y)).y
	var push := 0.0
	if carries:
		var climb := asked.z * (CLIMB if asked.z > 0.0 else SINK)
		if over < CUSHION and climb < 0.0:
			climb = maxf(climb, -lerpf(TOUCH_DOWN, SINK, over / CUSHION))
		push = (GRAVITY + (climb - velocity.y) * GOVERNS) / maxf(mast.y, 0.5)
		push = clampf(push, GRAVITY * PUSH.x, GRAVITY * PUSH.y)
		if health < 30.0:
			push = minf(push, GRAVITY * 1.02)  # (the engine coughs: it barely holds itself up)
		push *= clampf((CEILING - (global_position.y - _sea_level())) / 40.0, 0.0, 1.0)
		if on_the_ground:
			push = 0.0
	else:
		push = GRAVITY * 0.6 * spin * spin  # (winding up or down: it holds up part of itself)
	velocity += (mast * push - Vector3.UP * GRAVITY) * delta
	var flat := Vector2(velocity.x, velocity.z)
	flat *= maxf(0.0, 1.0 - (DRAG + _drag_more * flat.length()) * delta)
	velocity = Vector3(flat.x, velocity.y * maxf(0.0, 1.0 - DRAG_UP * delta), flat.y)


## What it came up against in this step. The ground takes a landing; a wall, or the
## ground at more than one, takes health, and the rotor is not made to touch anything.
func _touches(before: Vector3) -> void:
	var hardest := 0.0
	var hit: Object = null
	for i in get_slide_collision_count():
		var touch := get_slide_collision(i)
		var normal := touch.get_normal()
		var closing := -before.dot(normal)
		if normal.y > 0.7:
			closing -= LANDING - CRASH_FROM
		if closing > hardest:
			hardest = closing
			hit = touch.get_collider()
	if hardest > CRASH_FROM:
		last_impact = hardest
		_crash(hardest, hit, before)


## Metres from the skids to whatever is under them, or INF.
func _air_under() -> float:
	if landed:
		return 0.0
	var from := global_position + Vector3.UP * 0.3
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * (CUSHION + 0.3), 1 | 4, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return INF if hit.is_empty() else from.y - 0.3 - hit["position"].y


## Left alone where the ground is not solid (far from the player), it stands on it all
## the same.
func _not_through_the_ground() -> void:
	var world := get_tree().get_first_node_in_group("world_root")
	if world == null or sunk:
		return
	var ground: float = world.surface_at(global_position.x, global_position.z).y
	if global_position.y < ground:
		global_position.y = ground
		velocity = Vector3.ZERO
		landed = true


func _sea_level() -> float:
	return _sea.level if _water() else -INF


## In the water it goes down, slowly, to the bed, and lies there until it is fetched.
func _go_under() -> void:
	velocity = Vector3(velocity.x * 0.96, maxf(velocity.y, -SINK_SPEED), velocity.z * 0.96)
	var bed: float = _sea.level - _sea.over_ground(global_position.x, global_position.z)
	if global_position.y <= bed:
		global_position.y = bed
		velocity = Vector3.ZERO


## Loaded from a save: in the air it was flying.
func carry_on() -> void:
	if _air_under() > 1.0:
		spin = 1.0


## Back to new, on its skids with its rotor still.
func repair() -> void:
	super()
	spin = 0.0
	lean = Vector2.ZERO
	turning = 0.0
	landed = false


func _update_engine_sound(max_speed: float) -> void:
	if _engine == null:
		return
	if spin > 0.05 and not _engine.playing:
		_engine.play()
	elif spin <= 0.05 and _engine.playing:
		_engine.stop()
	_engine.pitch_scale = 0.45 + 0.55 * spin + 0.08 * absf(speed) / max_speed
	_engine.volume_db = lerpf(-24.0, 4.0, spin)


# --- What it looks like -------------------------------------------------------------------

## The model leans about its middle, not about its skids.
const MIDDLE := Vector3(0, 1.5, 0.2)

func _lean_model() -> void:
	var leaning := Basis.from_euler(Vector3(-lean.x, 0.0, -lean.y))
	_model.transform = Transform3D(leaning, MIDDLE - leaning * MIDDLE)


func _show_rotors(delta: float) -> void:
	if spin <= 0.0 and _blades.visible:
		return
	# (Fast, single blades would flicker from frame to frame: what you see is the disc
	# they sweep, turning slowly.)
	var blurred := spin > 0.55
	_blades.visible = not blurred
	_disc.visible = blurred
	_rotor.rotate_y((5.0 if blurred else 22.0 * spin) * delta)
	(_tail.get_child(0) as Node3D).visible = not blurred
	(_tail.get_child(1) as Node3D).visible = blurred
	_tail.rotate_object_local(Vector3.UP, (9.0 if blurred else 40.0 * spin) * delta)


func _add_rotor(cfg: Dictionary, blades: int, chord: float) -> Node3D:
	var hub := Node3D.new()
	hub.position = Content.vec3(cfg["at"])
	var radius := float(cfg["radius"])
	hub.add_child(_part(_blade_mesh(radius, blades, chord), Content.material("dark", "plastic")))
	hub.add_child(_part(_disc_mesh(radius, blades), _blur()))
	hub.get_child(1).visible = false
	_model.add_child(hub)
	return hub


static func _part(mesh: Mesh, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.visibility_range_end = 300.0
	return part


static var _meshes := {}


## Blades drooping a little under their own weight, thick at the root, round at the tip.
static func _blade_mesh(radius: float, blades: int, chord: float) -> Mesh:
	var key := [radius, blades]
	if not _meshes.has(key):
		var points := PackedVector3Array()
		var normals := PackedVector3Array()
		var rings: Array[PackedVector3Array] = []
		for step: Array in [[0.0, 0.5, 0.05], [0.1, 0.55, 0.05], [0.2, 1.0, 0.03], [0.96, 0.9, 0.016], [1.0, 0.4, 0.01]]:
			var ring := Shapes.ring(step[0] * radius, chord * 0.5 * step[1], chord * 0.5 * step[1], -step[2] * 0.5, step[2] * 0.5, 0.9, 8)
			for i in ring.size():
				ring[i].y -= 0.035 * radius * step[0] * step[0]
			rings.append(ring)
		var one := Shapes.loft(rings)
		for k in blades:
			var turned := Transform3D(Basis(Vector3.UP, TAU * k / blades), Vector3.ZERO)
			points.append_array(turned * (one[0] as PackedVector3Array))
			normals.append_array(turned * (one[1] as PackedVector3Array))
		_meshes[key] = Shapes.mesh([points, normals])
	return _meshes[key]


## The blur of blades going round: a disc nearly clear at the hub, a little darker towards
## the tips and where a blade has just been.
static func _disc_mesh(radius: float, blades: int) -> Mesh:
	var key := [radius, blades, "disc"]
	if not _meshes.has(key):
		var points := PackedVector3Array()
		var colors := PackedColorArray()
		const AROUND := 48
		const OUT := [0.12, 0.55, 0.94, 1.0]
		const SHADE := [0.10, 0.17, 0.26, 0.0]
		for i in AROUND:
			for band in OUT.size() - 1:
				var corners := []
				for c: Array in [[i, band], [i + 1, band], [i + 1, band + 1], [i, band + 1]]:
					var angle: float = TAU * c[0] / AROUND
					var trail := 0.55 + 0.45 * pow(0.5 + 0.5 * cos(angle * blades), 3.0)
					corners.append([Vector3(cos(angle), 0.0, sin(angle)) * radius * OUT[c[1]], Color(0.05, 0.055, 0.06, SHADE[c[1]] * trail)])
				for k in [0, 1, 2, 0, 2, 3]:
					points.append(corners[k][0])
					colors.append(corners[k][1])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_COLOR] = colors
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		_meshes[key] = mesh
	return _meshes[key]


static var _blur_material: StandardMaterial3D

static func _blur() -> StandardMaterial3D:
	if _blur_material == null:
		_blur_material = StandardMaterial3D.new()
		_blur_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_blur_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_blur_material.vertex_color_use_as_albedo = true
		_blur_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _blur_material
