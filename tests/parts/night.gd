extends RefCounted
## The city after dark and in the wet, as far as it can be told without a picture: what a wet street
## shows of the lamps, signs and traffic lights about, and of nobody's behind a house; whose lamps light
## the road; when people go to bed; and that a city's light is over it and not everywhere.

const DayNight := preload("res://core/day_night.gd")
const CityBlock := preload("res://core/city_block.gd")
const ONE := 16  # numbers to a light, as core/night_lights.gd lays them

var _t: Node
var _main: Node
var _lights: Node3D
var _eye: Camera3D


func run(t: Node) -> void:
	_t = t
	_main = await t.world()
	_main.day_night.paused = true
	_lights = _main.weather.get_node("NightLights")
	_eye = Camera3D.new()
	t.add_child(_eye)
	await _by_day()
	await _what_stands()
	await _the_signals()
	await _behind_a_house()
	await _whose_lamps()
	_to_bed()
	await _over_the_city()
	_eye.free()


## Camera at a place, looking along the ground, and all of it laid for there.
func _look(from: Vector3, at: Vector3) -> void:
	_eye.global_position = from
	_eye.look_at(at)
	_eye.make_current()
	if _main.city.has_method("settle"):
		_main.city.settle(from)
	await _t.get_tree().physics_frame
	await _t.get_tree().physics_frame
	_lights.settle()


func _by_day() -> void:
	_main.day_night.set_time(13.0)
	_main.weather.at_once("clear", 0.0)
	await _t.frames(3)
	_t.check(not _lights._standing.visible and not _lights._moving.visible, "by day in the dry no lamp has a haze or an image, and nothing of it is drawn")


## The lamp nearest a place, as Materials has it.
func _nearest(to: Vector3, lamps: bool) -> Array:
	var out := []
	var least := INF
	for one: Array in Materials.shines:
		if ((one[3] as Vector3) == Vector3.ZERO) == lamps and float(one[6]) < 2.0:
			var far := (one[0] as Vector3).distance_to(to)
			if far < least:
				least = far
				out = one
	return out


## Where a light is in what is laid now, or -1.
func _index_of(at: Vector3) -> int:
	var laid: PackedFloat32Array = _lights._buffer
	for k in laid.size() / ONE:
		if Vector3(laid[k * ONE + 3], laid[k * ONE + 7], laid[k * ONE + 11]).distance_to(at) < 0.02:
			return k
	return -1


func _what_stands() -> void:
	_main.day_night.set_time(22.0)
	_main.weather.at_once("clear", 1.0)
	await _t.frames(3)
	var sign_: Array = _nearest(Vector3(60, 3, 50), false)
	var at: Vector3 = sign_[0]
	var faces: Vector3 = sign_[3]
	await _look(Vector3(at.x, 1.7, at.z) + faces * 7.0, at)
	var laid: int = _lights._buffer.size() / ONE
	_t.check(_lights._standing.visible and laid > 20 and laid < 700, "at night the lamps, signs and shop windows round you are there in one draw (%d)" % laid)
	var k := _index_of(at)
	_t.check(k >= 0 and _lights._buffer[k * ONE + 15] == 1.0, "a wet street shows the shop window you stand before")
	var far := 0
	for i in laid:
		var off := Vector2(_lights._buffer[i * ONE + 3], _lights._buffer[i * ONE + 11]).distance_to(Vector2(_eye.global_position.x, _eye.global_position.z))
		far += 1 if off > 200.0 else 0
	_t.check(far == 0, "and none of those streets away is asked for (%d)" % far)
	# (You go on, and what you come to is there.)
	var was: PackedFloat32Array = _lights._buffer
	await _look(_eye.global_position + Vector3(90, 0, 0), at)
	_t.check(_lights._buffer != was, "as you go what is round you is laid anew")


func _the_signals() -> void:
	var traffic: Node = _main.traffic
	if not traffic.plan.streamed:
		return
	var ours := Materials.shines.filter(func(one: Array) -> bool: return float(one[6]) > 9.0)
	var wrong := 0
	var seen := {}
	for k in 26:
		traffic.signal_time = float(k)
		traffic._update_lamps()
		var shown: PackedVector3Array = Materials.night_lights_material(false).get_shader_parameter("signals")
		for axis in 2:
			var state: String = traffic.signal_for(["z", "x"][axis])
			seen[state] = true
			var lamp: Color = CityBlock.LAMPS[["red", "yellow", "green"].find(state)].srgb_to_linear()
			wrong += 0 if shown[axis].distance_to(Vector3(lamp.r, lamp.g, lamp.b)) < 0.01 else 1
	_t.check(ours.size() > 50 and wrong == 0 and seen.size() == 3, "each traffic light is mirrored in the color it shows, red, yellow and green (%d of them, %d times wrong)" % [ours.size(), wrong])


## From behind a house its shop window is not in the street before you.
func _behind_a_house() -> void:
	var sign_: Array = _nearest(Vector3(60, 3, 50), false)
	var at: Vector3 = sign_[0]
	var faces: Vector3 = sign_[3]
	var lamp: Array = []
	# A street lamp before that house, looked at from behind the house: through it.
	var back := at - faces * 26.0
	var least := INF
	for one: Array in Materials.shines:
		if (one[3] as Vector3) == Vector3.ZERO and (one[0] as Vector3).distance_to(at) < 30.0 and ((one[0] as Vector3) - at).dot(faces) > 1.0:
			var aside := absf(((one[0] as Vector3) - at).cross(faces).y)
			if aside < least:
				least = aside
				lamp = one
	if lamp.is_empty():
		_t.check(false, "there is a lamp before the house")
		return
	await _look(Vector3(back.x, 1.7, back.z), lamp[0])
	var wall: Dictionary = _main.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(_eye.global_position, lamp[0], 1))
	var k := _index_of(lamp[0])
	_t.check(k >= 0 and not wall.is_empty() and _lights._buffer[k * ONE + 15] == 0.0, "a lamp behind a house has no image in the street on this side of it")


func _whose_lamps() -> void:
	_main.day_night.set_time(22.0)
	var at: Vector3 = _main.player.global_position
	_eye.global_position = at + Vector3(0, 2, 8)
	_eye.look_at(at)
	var car: Node3D = _main.spawn_vehicle("base.sedan", at + Vector3(0, 0.2, -6), 0.0, "taken:night", "silver")
	await _t.frames(4)
	_lights.settle()
	_t.check(not car.lights.is_lit() and not _lights._cars.has(car), "a car nobody sits in does not light the road")
	_t.check(car._model.dark, "and its lamps are off")
	_main.player.enter_vehicle(car)
	await _t.frames(6)
	_lights.settle()
	_t.check(car.lights.is_lit() and _lights._cars.has(car), "with you at its wheel it does")
	_t.check(not car._model.dark, "and they are on")
	var ahead: Color = car.lights.ahead()
	var behind: Color = car.lights.behind()
	_t.check(ahead.b < -1.0 and behind.b > 1.0 and ahead.r > 0.3 and ahead.g > 0.3 and ahead.g < 1.2, "its light comes from its own lamps, ahead and behind (%s, %s)" % [ahead, behind])
	car.lights.braking = true
	var brakes: Color = car.lights.behind()
	car.lights.braking = false
	_t.check(brakes.a > behind.a * 2.0, "and more of it from behind when it brakes (%.1f times)" % (brakes.a / behind.a))
	# A hill before it: what your lamps lay on the road goes up with that.
	var flat: float = _lights._rise_before(car.lights.global_transform, car)
	var hill := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(6, 1, 6)
	hill.add_child(shape)
	_main.add_child(hill)
	hill.global_position = car.global_position - car.global_basis.z * 20.0 + Vector3.UP * (flat + 1.5)
	await _t.get_tree().physics_frame
	await _t.get_tree().physics_frame
	var risen: float = _lights._rise_before(car.lights.global_transform, car)
	_t.check(ahead.a < 0.0 and risen > flat + 1.2, "what your own headlamps lay on the road goes up a hill with it (%.1f m, not %.1f)" % [risen, flat])
	hill.free()
	car.lights.out = [["head_lamp", -1]]
	_t.check(absf(car.lights.ahead().a) < absf(ahead.a) * 0.6, "with one headlamp broken it throws half")
	car.lights.out = []
	_main.player.exit_vehicle()
	await _t.get_tree().physics_frame
	await _t.frames(4)
	_t.check(car._model.dark and not car.lights.is_lit(), "you get out, and they go off")
	car.free()


func _to_bed() -> void:
	var was := 0.0
	var falls := 0
	for k in 40:
		var now: float = DayNight.lateness(fposmod(18.0 + k * 0.25, 24.0))
		falls += 1 if now < was - 0.0001 else 0
		was = now
	_t.check(DayNight.lateness(20.0) == 0.0 and falls == 0 and DayNight.lateness(3.0) > 0.95 and DayNight.lateness(6.5) < 0.4,
			"windows are lit all evening, go out one after the other until the small hours, and some are lit again before the day")


func _over_the_city() -> void:
	var sky: Node = _main.day_night.sky
	_main.weather.at_once("clear", 0.0)
	_main.day_night.set_time(22.0)
	_eye.make_current()
	await _t.frames(3)
	var within: Vector3 = sky.town_light
	_t.check(within.x > within.z and within.x > 0.01, "at night the sky over the city has its light, and it is warm (%s)" % within)
	_main.weather.at_once("overcast", 0.0)
	await _t.frames(3)
	_t.check(sky.town_light.x > within.x * 1.5, "and cloud over it more (%.3f, not %.3f)" % [sky.town_light.x, within.x])
	_main.weather.at_once("clear", 0.0)
	if _main.world_gen:
		_eye.global_position = Vector3(-4000, 60, 0)
		_main.weather.settle()
		await _t.frames(3)
		_t.check(sky.town_light.x < within.x * 0.6 and sky.town_round < 0.05, "far out of town it is only a glow on the side where the city lies (%.3f)" % sky.town_light.x)
	_main.day_night.set_time(13.0)
	await _t.frames(3)
	_t.check(sky.town_light == Vector3.ZERO, "by day there is none")
