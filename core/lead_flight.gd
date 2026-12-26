extends Node
## The way from one of the people you can be to the other (core/leads.gd): the camera goes up
## from where you were, over the city, and comes down behind whoever you are now. Nothing goes
## dark and nothing waits: the place you are going to is put together under way, a little a
## picture (core/city_stream.gd `gently`), and only if it is not there yet does the camera take
## its time over the roofs.
##
## It has a camera of its own. The game's goes on following you, wherever you are by then, and
## the last part of the way ends where that one is.

## Seconds up, down, and over the city: the least, and one more for so many metres, at most.
const UP := 0.8
const DOWN := 1.05
const OVER := Vector2(0.55, 1.9)
const OVER_PER_METRE := 0.0011
## You are put down there this far into the way up (its share): high enough not to see it.
const AWAY_AT := 0.72
## How high it goes at least and at most (m), and over the roofs on its way.
const HIGH := Vector2(78.0, 230.0)
const OVER_ROOFS := 26.0
## How far down it looks on the way (radians), and how wide.
const LOOKS_DOWN := -1.02
const FOV := 70.0
## How long it takes its time at most (s), and how fast it goes then.
const LONGEST := 4.0
const LINGERS := 0.07
## Where the words on the screen are meanwhile: so far under it (px).
const ASIDE := 100000.0
## From one to the other side by side (s).
const GLANCE := 0.55

var world: Node
var on := false
## What to do up there, one a picture, and when it is over.
var at_the_top: Array[Callable] = []
var landed := Callable()
## How long the last one took, and its longest picture after the first few (s): for the tests.
var took := 0.0
var longest_picture := 0.0

var _camera: Camera3D
var _from := Transform3D()
var _from_fov := FOV
var _heading := Basis()
var _to := Vector3.ZERO
var _height := 0.0
var _over := 0.0
var _time := 0.0
var _rate := 1.0
var _waited := 0.0
var _there := false
var _glancing := false


func setup(p_world: Node) -> void:
	world = p_world
	_camera = Camera3D.new()
	_camera.name = "FlightCamera"
	add_child(_camera)


## (Told any sooner, it would run on all the same: being ready sets it going.)
func _ready() -> void:
	set_process(false)


## Off to `to`. (Set `at_the_top` and `landed` after this.)
func start(to: Vector3) -> void:
	_begin()
	_to = to
	var flat := (to - _from.origin) * Vector3(1, 0, 1)
	_over = clampf(OVER.x + flat.length() * OVER_PER_METRE, OVER.x, OVER.y)
	var forward := flat.normalized() if flat.length() > 30.0 else -_from.basis.z * Vector3(1, 0, 1)
	_heading = Basis(Vector3.UP, atan2(-forward.x, -forward.z)) * Basis(Vector3.RIGHT, LOOKS_DOWN)
	_height = _clear_height(flat)
	_glancing = false
	_there = false
	world.player.away = true
	_show_what_is_said(false)
	if "gently" in world.city:
		world.city.gently = true


## All that is left to do up there, at once.
func do_the_rest() -> void:
	while not at_the_top.is_empty():
		at_the_top.pop_front().call()


## No way at all: the picture slides over from where it is to where the game's camera will be.
func glance() -> void:
	_begin()
	_glancing = true
	_over = 0.0


func _begin() -> void:
	var eye: Camera3D = get_viewport().get_camera_3d()
	_from = eye.global_transform
	_from_fov = eye.fov
	_camera.global_transform = _from
	_camera.fov = eye.fov
	_camera.far = eye.far
	_camera.near = 0.1
	_camera.make_current()
	_time = 0.0
	_rate = 1.0
	_waited = 0.0
	took = 0.0
	longest_picture = 0.0
	at_the_top = []
	landed = Callable()
	on = true
	set_process(true)


## Over the roofs between here and there.
func _clear_height(flat: Vector3) -> float:
	var top := HIGH.x
	if world.city.has_method("roof_near"):
		for k in 9:
			top = maxf(top, world.city.roof_near(_from.origin + flat * (k / 8.0), 45.0) + OVER_ROOFS)
	return minf(maxf(top, maxf(_from.origin.y, _to.y) + 30.0), HIGH.y)


func _process(delta: float) -> void:
	var real := minf(delta / maxf(Engine.time_scale, 0.05), 0.1)
	took += real
	if took > 0.1:
		longest_picture = maxf(longest_picture, delta)
	if _glancing:
		_time += real / GLANCE
		var share := smoothstep(0.0, 1.0, minf(_time, 1.0))
		_look_from(_from.interpolate_with(_eye().global_transform, share), lerpf(_from_fov, _eye().fov, share))
		if _time >= 1.0:
			stop()
		return
	if not _there and _time >= UP * AWAY_AT:
		if _time > UP + _over * 0.5:
			do_the_rest()  # (few pictures a second: no more waiting for them)
		elif not at_the_top.is_empty():
			at_the_top.pop_front().call()
		_there = at_the_top.is_empty()
	# (Not down into a street that is not there yet; but it never stands still.)
	var holds: bool = _time > UP + _over * 0.8 and _time < UP + _over + 0.1 and _waited < LONGEST and _there and not _is_ready()
	if holds:
		_waited += real
	_rate = move_toward(_rate, LINGERS if holds else 1.0, real * 5.0)
	_time += real * _rate
	var whole := UP + _over + DOWN
	var there := _eye().global_transform
	var up := smoothstep(0.0, UP, _time)
	var down := smoothstep(UP + _over, whole, _time)
	var along := smoothstep(UP * 0.45, whole - DOWN * 0.35, _time)
	var ends := there.origin if _there else _to
	var at := _from.origin.lerp(ends, along)
	at.y = lerpf(lerpf(_from.origin.y, _height, up), ends.y, down)
	var turned := _turn(_from.basis, _heading, smoothstep(0.0, UP * 0.95, _time))
	if _there:
		turned = _turn(turned, there.basis, smoothstep(UP + _over * 0.75, whole, _time))
	_look_from(Transform3D(turned, at), lerpf(_from_fov, _eye().fov, along))
	if _time >= whole:
		stop()
		if landed.is_valid():
			landed.call()


## From looking one way to looking the other, with the horizon level all the way.
static func _turn(from: Basis, to: Basis, share: float) -> Basis:
	var a := from.get_euler()
	var b := to.get_euler()
	return Basis.from_euler(Vector3(lerpf(a.x, b.x, share), lerp_angle(a.y, b.y, share), 0.0))


func _look_from(at: Transform3D, fov: float) -> void:
	_camera.global_transform = at
	_camera.fov = fov


func _is_ready() -> bool:
	return not (world.city.has_method("wanting") and (world.city.wanting() or (world.has_node("Population") and world.get_node("Population").filling)))


## The words and signs on the screen, and the bars of core/skills.gd, which are not among them.
## (Out of the picture, not hidden: what is hidden is drawn anew when it shows again, the whole
## map of the city with it, and that is a picture late on a phone.)
func _show_what_is_said(shown: bool) -> void:
	world.hud.offset = Vector2.ZERO if shown else Vector2(0.0, ASIDE)
	world.systems["skills"]._hud.visible = shown


func _eye() -> Camera3D:
	return world.camera_rig._camera


## Over, wherever it is: the game's own camera, and you.
func stop() -> void:
	if not on:
		return
	on = false
	set_process(false)
	_eye().make_current()
	world.camera_rig.snap_to_target()
	if not _glancing:
		world.player.away = false
		world.player.visible = true if world.player.vehicle == null else world.player.visible
		_show_what_is_said(true)
		if "gently" in world.city:
			world.city.gently = false
