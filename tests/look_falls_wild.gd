extends "res://tests/look_falls.gd"
## How an animal falls, as strips (as tests/look_falls.gd has them of people): shot where it stands,
## run into, shot out of the air, on a slope, over a kerb. (Drawn on an older core/ too.)

const Animal := preload("res://core/animal.gd")
const AnimalBody := preload("res://core/animal_body.gd")

const WHEN := {
	"shot": [0, 5, 10, 15, 21, 28, 36, 46, 58, 74, 100, 150],
	"air": [0, 6, 14, 24, 34, 44, 54, 64, 72, 84, 110, 160],
	"up": [0, 8, 16, 26, 40, 60, 80, 96, 104, 112, 122, 134],
}


## The country as far as it is asked after: what is built here.
class Land extends Node:
	var world: Node = null
	var may_think := false
	var noises: Array = []
	var hunters: Array = []
	var height: Callable

	func ground(x: float, z: float) -> float:
		return height.call(x, z)

	func stands_at(_one: Node3D, x: float, z: float) -> float:
		return height.call(x, z)

	func died(_one: Node3D, _by: Node3D) -> void:
		pass

	func may_call(_path: String, _at: Vector3) -> bool:
		return false

	func on_road(_at: Vector3) -> bool:
		return false

	func openness(_at: Vector3, _from: float, _swims: bool) -> float:
		return 0.0

	func clear(_from: Vector3, _way: Vector3, _far: float) -> bool:
		return true

	func landing_for(_one: Node3D, to: Vector3) -> Vector3:
		return to


var _land: Land


func run(look: Node) -> void:
	_look = look
	_at = look.STUDIO + Vector3(-160, 60, -200)
	look._main.day_night.set_time(10.0)
	var size: Vector2i = look.get_tree().root.size
	look.get_tree().root.size = SIZE
	AnimalBody.at_once = true
	var was: Node = Animal.land
	_land = Land.new()
	_land.height = func(x: float, z: float) -> float: return _ground(Vector3(x, _at.y + 1.0, z))
	_land.world = look._main  # (the dogs of the town ask it too)
	look._main.add_child(_land)
	Animal.land = _land
	_floor([[-12.0, 24.0, 0.0]])
	await _look._wait(4)  # (before that there is no floor for a ray to find)
	for one: Array in [["base.deer", 0.35, 1], ["base.cow", -2.6, 2], ["base.dog", 0.6, 3], ["base.horse", 2.4, 4], ["bayport.alligator", 0.9, 5], ["base.boar", -0.6, 6], ["bayport.cougar", 2.0, 7], ["base.rabbit", 0.5, 8], ["bayport.heron", 0.6, 9], ["base.snake", 1.2, 10]]:
		await _down("shot_" + String(one[0]).get_slice(".", 1), one[0], one[1], one[2], "shot", func(who: Animal) -> void: who.struck_by_shot(&"torso", 9999.0, null, who.global_position))
	for one: Array in [["base.deer", 0.0, 11], ["base.dog", 1.4, 12], ["base.fox", -0.4, 13]]:
		await _down("car_" + String(one[0]).get_slice(".", 1), one[0], one[1], one[2], "shot", func(who: Animal) -> void:
			who.health = 0.1
			who.struck(Vector3(9.0, 0, 0), null))
	await _down("up_dog", "base.dog", 0.5, 14, "up", func(who: Animal) -> void:
		who.health = 500.0
		who.struck(Vector3(7.0, 0, 0), null))
	await _down("asleep_cougar", "bayport.cougar", 0.9, 15, "shot", func(who: Animal) -> void: who.put_to_sleep())
	for one: Array in [["bayport.gull", -1.2, 16], ["bayport.pelican", -1.9, 17], ["base.duck", -1.3, 18]]:
		await _down("air_" + String(one[0]).get_slice(".", 1), one[0], one[1], one[2], "air", func(who: Animal) -> void:
			who.struck_by_shot(&"torso", 9999.0, null, who.global_position), 5.0)
	_clear()
	_floor([[-12.0, 0.1, EDGE], [0.1, 12.0, 0.0]])
	await _look._wait(4)
	await _down("kerb_deer", "base.deer", 0.9, 19, "shot", func(who: Animal) -> void: who.struck_by_shot(&"torso", 9999.0, null, who.global_position))
	await _down("kerb_dog", "base.dog", 0.4, 20, "shot", func(who: Animal) -> void: who.struck_by_shot(&"torso", 9999.0, null, who.global_position))
	_clear()
	_slope(18.0)
	await _look._wait(4)
	await _down("slope_deer", "base.deer", 0.2, 21, "shot", func(who: Animal) -> void: who.struck_by_shot(&"torso", 9999.0, null, who.global_position))
	await _down("slope_cow", "base.cow", 1.7, 22, "shot", func(who: Animal) -> void: who.struck_by_shot(&"torso", 9999.0, null, who.global_position))
	_clear()
	Animal.land = was
	_land.queue_free()
	AnimalBody.at_once = false
	look.get_tree().root.size = size
	look._main.day_night.set_time(16.0)


## How large the picture is: the animal lies in it with room round it.
var _wide := 2.0


func _down(shot_name: String, id: String, faces: float, k: int, when: String, blow: Callable, up := 0.0) -> void:
	if _look._only != "" and not ("falls_" + shot_name).begins_with(_look._only):
		return
	var one := Animal.new()
	one.be(Content.kinds("animals")[id], k, true)
	one._dice.seed = k * 977
	_look._main.add_child(one)
	one.put(_at + Vector3(0, _ground(_at + Vector3.UP) - _at.y + up, 0))
	one._heading = faces
	one.rotation.y = faces
	_wide = maxf(one.body.shape.length, one.body.shape.height * 1.15) * one.size * (1.9 if up == 0.0 else 2.6)
	if up > 0.0:
		one.state = &"fly"
		one.velocity = Vector3.FORWARD.rotated(Vector3.UP, faces) * 6.0
		one.rotation.y = faces
	for i in 40:
		one.body.act(&"fly" if up > 0.0 else &"slither" if not one.body.shape.spine.is_empty() else &"stand", 1.0, 1.0 / 60.0, true)
	# (The one before may still count among those that fall.)
	if ResourceLoader.exists("res://core/slack.gd"):
		load("res://core/slack.gd")._all.clear()
	_watch(one)
	await _look._wait(3)
	await _strip(shot_name, one, WHEN[when], blow.bind(one))
	one.free()


func _watch(who: Node3D) -> void:
	if not who is Animal:
		return
	var camera: Camera3D = _look._camera
	var at: Vector3 = who.body.place(0, who.body.shape.at[0])
	at.y = maxf(who.global_position.y, at.y - _wide) + _wide * 0.24
	camera.fov = 29.0
	var off := _wide * 1.75
	camera.global_position = at + Vector3(-0.13, 0.27, 1.0).normalized() * off
	camera.look_at(at)
	camera.make_current()


## Nobody else moves these: they are stepped here, a physics step at a time.
func _strip(shot_name: String, who: Node3D, moments: Array, blow: Callable) -> void:
	var strip := Image.create(SIZE.x * 6, SIZE.y * 2, false, Image.FORMAT_RGB8)
	var gone := 0
	blow.call()
	for k in moments.size():
		while gone < moments[k]:
			who.step(1.0 / 60.0, true)
			gone += 1
		_watch(who)
		await _look._draws(1)
		var picture: Image = _look.get_viewport().get_texture().get_image()
		picture.convert(Image.FORMAT_RGB8)
		strip.blit_rect(picture, Rect2i(Vector2i.ZERO, SIZE), Vector2i(k % 6 * SIZE.x, k / 6 * SIZE.y))
	strip.save_png("%s/falls_%s.png" % [_look._out, shot_name])
	_look._pictures += 1
	print("TOOK falls_%s" % shot_name)
