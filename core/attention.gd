extends RefCounted
## What those who stand or walk about near you notice, and what they do meanwhile (core/up_close.gd asks
## it five times a second): they start at a shot, look after a fine car, back at whoever stares at them
## and at whoever comes close, and step aside for each other; and now and then somebody who waits does
## what there is a reason for.
## Seldom: a street where everybody is at something is as false as one where nobody is.

const Crimes := preload("res://core/crimes.gd")

## So many at the most look at something at once (you among what there is to see).
const LOOK := 5
## How long between one glance and the next of all of them (s, from and to), and how near somebody has to
## be to be glanced at (m).
const GLANCES := Vector2(0.5, 1.3)
const GLANCE := 6.0
## How long until somebody who waits does another thing (s, from and to).
const ACTS := Vector2(8.0, 20.0)
## A noise makes them start as far as this share of how far it is heard, those who do by and by (s).
const STARTS := 0.6
const BY_AND_BY := 0.6
## A car that costs so much is looked after (within so many metres), by the same one again after (s).
const FINE := 16000
const FINE_WITHIN := 15.0
const FINE_AGAIN := 25.0
## You stand and look at somebody (within so many metres and radians of the middle of the picture): after so
## long they look back, after so much longer they ask what you want (s).
const STARED_AT := 4.5
const STARE := 0.09
const NOTICES := 1.0
const ASKS := 4.0
## The sun is in the eyes of whoever faces it so far round (as a cosine), this low (as the height of it).
const BLINDS := 0.45
const LOW_SUN := Vector2(0.12, 0.72)

## Who walks towards somebody goes aside for them from so near on (m), if they would pass within so much of
## each other, by so much, for so long (s).
const MEETS := 2.8
const TOO_CLOSE := 0.62
const ASIDE := 0.30
const MEETING := 1.5

var _world: Node
var _now := 0.0
var _dice := RandomNumberGenerator.new()
var _glance := 0.0
## What was heard just now: {"at", "by", "within", "left" (s)}.
var _noise := {}
var _stared := 0  # (instance id)
var _stared_for := 0.0


func setup(world: Node) -> void:
	_world = world
	_dice.seed = randi()
	GameState.crime.connect(_on_crime)


func _on_crime(kind: String, where: Vector3, by: Node) -> void:
	var heard: float = Crimes.TABLE.get(kind, {}).get("heard", 0.0)
	if heard >= 40.0:
		_noise = {"at": where, "by": by, "within": heard * STARTS, "left": BY_AND_BY}


## `about`: the bodies near the camera and in the picture, you not among them. `delta`: since the last time.
func look_round(about: Array[Node3D], you: Node3D, camera: Camera3D, delta: float) -> void:
	_now += delta
	_stare(about, you, camera, delta)
	if not _noise.is_empty():
		_start(about, delta)
	for one in about:
		if one.goes() and not one.makes_room():
			_let_by(one, about, you)
	_glance -= delta
	if about.is_empty() or _glance > 0.0:
		return
	_glance = _dice.randf_range(GLANCES.x, GLANCES.y)
	var one := about[_dice.randi() % about.size()]
	if not one.idles():
		return
	var looking := 0
	for other in about:
		looking += 1 if other.watches() != null and other.talk == null else 0
	if looking < LOOK:
		if _look_at_a_car(one):
			return
		var near := _nearest(one, about, you)
		if near and _dice.randf() < 0.5:
			one.watch(near, _dice.randf_range(0.8, 2.2))
			return
	_do_something(one)


## Whoever hears it, one after the other.
func _start(about: Array[Node3D], delta: float) -> void:
	var share := delta / maxf(delta, _noise["left"])
	for one in about:
		if one.starts_at == _noise["at"] or _dice.randf() > share or one.global_position.distance_to(_noise["at"]) > _noise["within"]:
			continue
		one.starts_at = _noise["at"]
		one.gesture("startles")
		var by: Variant = _noise["by"]
		if is_instance_valid(by) and by is Node3D:
			one.watch(by, _dice.randf_range(1.5, 3.0))
	_noise["left"] -= delta
	if _noise["left"] <= 0.0:
		_noise = {}


## You keep looking at one of them, and stand.
func _stare(about: Array[Node3D], you: Node3D, camera: Camera3D, delta: float) -> void:
	var at: Node3D = null
	var least := STARE
	if you.is_visible_in_tree() and _world.player.velocity.length_squared() < 0.04:
		var eye := camera.global_position
		var ahead := -camera.global_basis.z
		for one in about:
			if one.global_position.distance_squared_to(you.global_position) < STARED_AT * STARED_AT:
				var off := ahead.angle_to(one.global_position + Vector3.UP * 1.45 - eye)
				if off < least:
					least = off
					at = one
	if at == null or at.get_instance_id() != _stared:
		_stared = at.get_instance_id() if at else 0
		_stared_for = 0.0
		return
	var was := _stared_for
	_stared_for += delta
	if not at.idles():
		return
	if was < NOTICES and _stared_for >= NOTICES:
		at.watch(you, 2.4)
	elif was < NOTICES + ASKS and _stared_for >= NOTICES + ASKS:
		at.watch(you, 2.0)
		at.gesture("asks")


## (Each goes to their own left, unless the other is there already: so two who meet go two ways.)
func _let_by(one: Node3D, about: Array[Node3D], you: Node3D) -> void:
	var here := one.global_position
	var ahead := -one.global_basis.z
	var right := one.global_basis.x
	for k in about.size() + 1:
		var other := about[k] if k < about.size() else you
		var to := other.global_position - here
		if other == one or to.length_squared() > MEETS * MEETS or to.dot(ahead) < 0.4 or ahead.dot(-other.global_basis.z) > 0.3:
			continue
		var off := to.dot(right)
		if absf(off) < TOO_CLOSE and absf(to.y) < 1.0:
			one.make_room(ASIDE if off < -0.08 else -ASIDE, MEETING)
			return


func _nearest(one: Node3D, about: Array[Node3D], you: Node3D) -> Node3D:
	var out: Node3D = null
	var least := GLANCE * GLANCE
	for other: Node3D in about + ([you] as Array[Node3D]):
		var far := other.global_position.distance_squared_to(one.global_position)
		# (Whoever goes by rather than whoever stands there anyway.)
		if other != one and far * (1.0 if other.goes() else 3.0) < least:
			least = far * (1.0 if other.goes() else 3.0)
			out = other
	return out


func _look_at_a_car(one: Node3D) -> bool:
	if _now < one.next_car:
		return false
	for car: Node3D in Nearby.around(&"on_wheels", one.global_position, FINE_WITHIN):
		if int(car.def.get("price", 0)) >= FINE and car.is_visible_in_tree() and one.global_position.distance_to(car.global_position) < FINE_WITHIN:
			one.next_car = _now + FINE_AGAIN
			one.watch(car, _dice.randf_range(1.6, 3.2))
			return true
	return false


## What somebody who waits does: what the place has them do (core/scenarios.gd, "acts"), or the weather.
func _do_something(one: Node3D) -> void:
	if _now < one.next_act or one.goes() or one.pose != "stand":
		return
	one.next_act = _now + _dice.randf_range(ACTS.x, ACTS.y)
	var acts: Array = one.waits.duplicate()
	var hour: float = _world.day_night.time_of_day
	var sun: Vector3 = _world.day_night.sun.global_basis.z
	if (hour > 21.5 or hour < 5.5 or not _world.weather.fair()) and _open(one, Vector3.UP):
		acts.append("rubs")
	elif hour > 6.5 and hour < 18.0 and sun.y > LOW_SUN.x and sun.y < LOW_SUN.y and (-one.global_basis.z).dot(Vector3(sun.x, 0.0, sun.z).normalized()) > BLINDS and _open(one, sun):
		acts.append("shades")
	if not acts.is_empty():
		one.gesture(acts[_dice.randi() % acts.size()])


## Nothing over them that way.
func _open(one: Node3D, way: Vector3) -> bool:
	var from := one.global_position + Vector3.UP * 1.9
	return one.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way * 25.0)).is_empty()
