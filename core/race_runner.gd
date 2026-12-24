extends Node3D
## Someone who races you by their own strength (core/races.gd): on foot, in the water, on a
## bicycle, and in a triathlon one after the other, as the legs of the course say
## (core/race_course.gd). They set out a little too fast, tire, and find something for the
## end of it.

const Humanoid := preload("res://core/humanoid.gd")
const Places := preload("res://core/places.gd")

## How fast (m/s) the slowest and the fastest of them go, by what they do.
const PACE := {"foot": Vector2(4.9, 6.6), "bicycle": Vector2(7.6, 10.3), "swim": Vector2(1.9, 2.7)}
const PULLS := 3.0
## A swimmer's feet hang so far under the surface; up to this deep people wade (m).
const FLOATS := 1.35
const WADES := 1.2
const BICYCLE := "base.bicycle"

var course: RefCounted
var world: Node
var called := ""
var nerve := 0.9
var going := false
var along := 0.0
var aside := 0.0
var time := -1.0
var speed := 0.0

var _body: Node3D
var _bicycle: Node3D
var _by := ""
var _own := 0.0


func enter(p_world: Node, p_course: RefCounted, rival: Dictionary, dice: int, p_along: float, p_aside: float) -> void:
	world = p_world
	course = p_course
	called = String(rival["name"])
	nerve = float(rival.get("nerve", 0.9))
	along = p_along
	aside = p_aside
	_own = posmod(dice, 97) / 97.0
	var look: Dictionary = rival.get("look", {})
	_body = Humanoid.new()
	_body.configure(String(look.get("shirt", "white")), String(look.get("pants", "navy")), String(look.get("skin", "skin_tan")), bool(look.get("hijab", false)))
	_body.pick_up = 60.0
	add_child(_body)
	_stand_there()


func _physics_process(delta: float) -> void:
	var leg: Dictionary = course.leg_at(along)
	var most := 0.0
	if going and time < 0.0:
		var range_: Vector2 = PACE[leg["by"]]
		var share: float = along / course.total()
		# (Quick at first, slowest three quarters of the way, and a last effort.)
		var form := 1.03 - 0.07 * sin(PI * clampf(share * 1.15, 0.0, 1.0)) + 0.02 * sin(share * 23.0 + _own * TAU)
		most = lerpf(range_.x, range_.y, clampf((nerve - 0.7) / 0.3, 0.0, 1.0)) * form
	speed = move_toward(speed, most, PULLS * delta)
	along += speed * delta
	_stand_there()
	if _by == "swim":
		_body.swim(speed, delta, FLOATS)
	elif _by == "foot":
		_body.animate(speed, delta)


func _stand_there() -> void:
	var by: String = course.leg_at(along)["by"]
	var spot: Transform3D = course.place(along, aside)
	var gen: RefCounted = world.world_gen
	if by != "bicycle" and gen:
		var bed: float = gen.height(spot.origin.x, spot.origin.z)
		if gen.sea_level - bed > WADES:
			by = "swim"
			spot.origin.y = gen.sea_level - FLOATS
		else:
			by = "foot"
			spot.origin.y = maxf(bed, Places.ground(world, spot.origin)) if bed > gen.sea_level else bed
	else:
		spot.origin.y = Places.ground(world, spot.origin)
	global_transform = spot
	if by != _by:
		_by = by
		_change()


## Out of the water, onto the saddle, off it again.
func _change() -> void:
	if _bicycle:
		_bicycle.queue_free()
		_bicycle = null
	_body.position = Vector3.ZERO
	if _by == "bicycle":
		var def: Dictionary = Content.vehicles[BICYCLE]
		_bicycle = Content.build_model(def["model"], def["paints"][int(_own * 97.0) % def["paints"].size()])
		add_child(_bicycle)
		_body.position = Content.vec3(def["seat"])
		_body.ride(def)
	else:
		_body.set_pose("swim" if _by == "swim" else "stand")


## How it moves, for whoever asks to get past it.
func moving() -> Vector3:
	return -global_transform.basis.z * speed
