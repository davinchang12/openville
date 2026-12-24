extends Node3D
## A game played for a stake with someone who is always up for it: what every one of them
## has in common (core/pastimes.gd starts it and pays). One lies in a place of its own, -Z
## to the front, and has its own rules in a script beside this one (core/pastime_darts.gd...).
##
## The hands are the same in all of them: the attack button held and let go, the stick, and
## looking about. Looking does not turn the camera here: how far you would have turned is
## `look`, and moves whatever is aimed. So a mouse, a pad and a thumb all play alike.

const Board := preload("res://core/score_board.gd")
const Style := preload("res://core/ui_style.gd")
const MeshBatcher := preload("res://core/mesh_batcher.gd")
const Shapes := preload("res://core/shapes.gd")

## It is over: 1 you have won, 0 nobody has, -1 you have lost.
signal over(result: int)
## One of these before the other says something about how it went (a bullseye, a fish).
signal told(what: String, amount: float)

const SEEN_WITHIN := 130.0

var world: Node
var def: Dictionary = {}
var rival: Node3D
var board: Control
var camera: Camera3D
var dice := RandomNumberGenerator.new()
## Where you stand while it goes on (in the world).
var stand := Transform3D.IDENTITY
var yours := true

## What your hands do in this step.
var holding := false
var pressed := false
var released := false
var move := Vector2.ZERO
## Radians you have looked to the right and up in this step.
var look := Vector2.ZERO

var _at := Vector2.ZERO  # how the camera's rig is kept turned


## What always stands there, whether anyone plays or not. For the scripts to fill.
func build() -> void:
	pass


## A new game has begun.
func start() -> void:
	pass


## A step of it.
func step(_delta: float) -> void:
	pass


## It is put away: whatever was only there for the game.
func clear() -> void:
	pass


## How good they are, 0 to 1.
func skill() -> float:
	return float(def["rival"]["skill"])


func begin(p_camera: Camera3D) -> void:
	camera = p_camera
	yours = true
	holding = Input.is_action_pressed("attack")  # (whatever answered the card is not a throw)
	_at = Vector2(global_rotation.y, -0.2)
	world.camera_rig.yaw = _at.x
	world.camera_rig.pitch = _at.y
	start()


func read() -> void:
	var down := Input.is_action_pressed("attack")
	pressed = down and not holding
	released = holding and not down
	holding = down
	move = Input.get_vector("move_left", "move_right", "move_back", "move_forward")
	var rig: Node3D = world.camera_rig
	look = Vector2(-wrapf(rig.yaw - _at.x, -PI, PI), rig.pitch - _at.y)
	rig.yaw = _at.x
	rig.pitch = _at.y


## The camera somewhere in the game's own space, looking at somewhere in it.
func film(from: Vector3, to: Vector3, fov := 50.0, soon := 1.0) -> void:
	var there := global_transform * Transform3D(Basis.looking_at(to - from, Vector3.UP), from)
	camera.global_transform = there if soon >= 1.0 else camera.global_transform.interpolate_with(there, soon)
	camera.fov = fov if soon >= 1.0 else lerpf(camera.fov, fov, soon)


func stand_at(at: Vector3, turn := 0.0) -> void:
	stand = global_transform * Transform3D(Basis(Vector3.UP, turn), at)


func place_rival(at: Vector3, turn := 0.0) -> void:
	if rival:
		rival.place(global_transform * Transform3D(Basis(Vector3.UP, turn), at))


func body() -> Node3D:
	return world.player.body() if yours else rival._body if rival else null


## Sound at a place of the game's own.
func sound(path: String, at: Vector3, volume := 0.0, pitch := 1.0) -> void:
	world.get_node("Shots").sound(path, global_transform * at, volume, pitch)


## A throw at the middle of something: how far off it goes, for somebody this steady.
func about(spread: float) -> Vector2:
	return Vector2(dice.randfn(0.0, spread), dice.randfn(0.0, spread))


# --- For what stands there ------------------------------------------------------------------

static func disc(radius: float, thick: float, points := 28) -> Array:
	var rings: Array[PackedVector3Array] = [Shapes.ring(-thick * 0.5, radius, radius, -radius, radius, 1.0, points), Shapes.ring(thick * 0.5, radius, radius, -radius, radius, 1.0, points)]
	return Shapes.loft(rings)


## A pole or a bar from one place to another.
static func bar(batch: MeshBatcher, from: Vector3, to: Vector3, thick: float, color: Color, kind := "metal") -> void:
	var along := to - from
	var aside := along.cross(Vector3.RIGHT if absf(along.normalized().x) < 0.9 else Vector3.UP).normalized()
	batch.put(MeshBatcher.unit_arrays("cylinder"), Transform3D(Basis(aside * thick, along, aside.cross(along).normalized() * thick), (from + to) * 0.5), color, kind)


func show_batch(batch: MeshBatcher, seen := SEEN_WITHIN) -> Node3D:
	var made := batch.build("Drawn")
	made.visibility_range_end = seen
	for more in made.get_children():
		(more as MeshInstance3D).visibility_range_end = seen
	add_child(made)
	return made


func solid(size: Vector3, at: Vector3) -> void:
	var stuff := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	stuff.add_child(shape)
	stuff.position = at
	add_child(stuff)


## Something small that moves in the game (a dart, a ball), made once.
func loose(batch: MeshBatcher) -> Node3D:
	var made := batch.build("Loose")
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	made.visible = false
	add_child(made)
	return made
