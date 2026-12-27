extends RefCounted
## How like people they are (tests/look.gd): heads from four sides, the two leads first, rows from
## head to foot in both of their bodies, the same few from 2 to 30 m away, a pavement by day and
## by night, and two who speak. (Drawn on an older core/ too, to lay the two side by side.)

const Humanoid := preload("res://core/humanoid.gd")

const WIDE := Vector2i(1600, 560)
## [shirt, pants, skin, in a headscarf, how a file would have them].
const PEOPLE := [
	["blue", "denim", "skin_tan", false, {"woman": false, "weight": -0.2, "broad": 0.3, "age": 0.3, "head": "short", "top": "shirt", "legs": "trousers", "beard": 0.25, "hat": "", "glasses": "", "face": 1, "hair_color": "#241a14"}],
	["wall_mint", "wall_sand", "skin_light", false, {"woman": true, "weight": -0.4, "broad": -0.2, "age": 0.25, "head": "long", "top": "fitted", "legs": "slim", "hat": "", "glasses": "", "face": 1, "hair_color": "#5a3a22"}],
	["yellow", "dark", "skin_dark", false, {"woman": false, "weight": 0.5, "broad": 0.8, "age": 0.45, "head": "crop", "top": "polo", "legs": "trousers", "beard": 0.6, "hat": "", "glasses": "", "face": 2, "hair_color": "#15110f"}],
	["wall_pink", "white", "skin_medium", false, {"woman": true, "weight": 0.6, "broad": 0.2, "age": 0.6, "head": "bun", "top": "blouse", "legs": "wide", "hat": "", "glasses": "square", "face": 4, "hair_color": "#241a14"}],
	["wall_grey", "navy", "skin_light", false, {"woman": false, "weight": 0.7, "broad": 0.0, "age": 0.95, "head": "slick", "top": "sweater", "legs": "trousers", "beard": 0.0, "hat": "", "glasses": "", "face": 3, "hair_color": "#a9a49c"}],
	["mustard", "denim", "skin_medium", true, {"woman": true, "weight": 0.0, "broad": 0.0, "age": 0.35, "top": "tunic", "legs": "long_skirt", "glasses": "", "face": 0}],
	["green", "denim", "skin", false, {"woman": false, "weight": -0.7, "broad": -0.5, "age": 0.1, "head": "curls", "top": "boxy", "legs": "shorts", "beard": 0.0, "hat": "", "glasses": "round", "face": 5, "hair_color": "#6b3a1f"}],
	["brick", "dark", "skin_dark", false, {"woman": true, "weight": 0.1, "broad": 0.1, "age": 0.4, "head": "tail", "top": "denim_jacket", "legs": "slim", "hat": "", "glasses": "", "face": 2, "hair_color": "#15110f"}],
]
## Those of the second row: what is worn on the head, more hair, more clothes.
const MORE := [
	["red", "denim", "skin_light", false, {"woman": false, "weight": 0.9, "broad": 0.5, "age": 0.5, "head": "short", "top": "tee", "legs": "cargo", "beard": 0.95, "hat": "beanie", "glasses": "", "face": 4, "hair_color": "#8a6238", "cloth": "mustard"}],
	["wall_sky", "navy", "skin_tan", false, {"woman": true, "weight": 0.2, "broad": 0.0, "age": 0.3, "head": "bob", "top": "dress", "legs": "skirt", "hat": "", "glasses": "", "face": 3, "hair_color": "#1a1410"}],
	["dark", "dark", "skin_medium", false, {"woman": false, "weight": 0.1, "broad": 0.6, "age": 0.4, "head": "swept", "top": "blazer", "under": "white", "legs": "trousers", "beard": 0.12, "hat": "", "glasses": "", "face": 0, "hair_color": "#241a14"}],
	["orange", "olive", "skin_dark", false, {"woman": false, "weight": -0.3, "broad": 0.4, "age": 0.3, "head": "dreads", "top": "work_vest", "legs": "cargo", "beard": 0.6, "hat": "", "glasses": "", "face": 4, "hair_color": "#15110f"}],
	["white", "denim", "skin", false, {"woman": true, "weight": -0.2, "broad": 0.0, "age": 0.95, "head": "pixie", "top": "sweater", "legs": "trousers", "hat": "", "glasses": "round", "face": 1, "hair_color": "#b9b5ae"}],
	["wall_sand", "dark", "skin_tan", false, {"woman": false, "weight": 0.3, "broad": 0.0, "age": 0.8, "head": "thin", "top": "plaid", "legs": "wide", "beard": 0.25, "hat": "", "glasses": "", "face": 1, "hair_color": "#77736e"}],
	["teal_dark", "denim", "skin_medium", false, {"woman": true, "weight": 0.3, "broad": 0.2, "age": 0.2, "head": "waves", "top": "hoodie", "legs": "leggings", "hat": "", "glasses": "", "face": 0, "hair_color": "#3a2619"}],
	["navy", "dark", "skin_tan", false, {"woman": false, "weight": 0.2, "broad": 0.6, "age": 0.4, "head": "crop", "top": "jacket", "under": "white", "legs": "slim", "beard": 0.25, "hat": "ball_cap", "cloth": "red", "glasses": "", "face": 2, "hair_color": "#1a1410"}],
]
## Those of the third: what people wear in Jakarta, in an office and at work, and what is on their backs.
const WEAR := [
	["blue", "dark", "skin_tan", false, {"woman": false, "weight": 0.3, "broad": 0.2, "age": 0.5, "head": "short", "top": "batik", "legs": "trousers", "beard": 0.0, "hat": "", "glasses": "square", "face": 0, "hair_color": "#1a1410"}],
	["wall_pink", "dark", "skin_medium", true, {"woman": true, "weight": 0.2, "broad": 0.0, "age": 0.4, "top": "batik_long", "legs": "wide", "glasses": "", "face": 2, "bag": "sling"}],
	["white", "dark", "skin_tan", false, {"woman": false, "weight": 0.0, "broad": 0.0, "age": 0.6, "head": "crop", "top": "koko", "legs": "trousers", "beard": 0.25, "hat": "peci", "glasses": "", "face": 5, "hair_color": "#1a1410"}],
	["green", "denim", "skin_medium", false, {"woman": false, "weight": -0.2, "broad": 0.4, "age": 0.3, "head": "textured", "top": "ride_jacket", "legs": "slim", "beard": 0.12, "hat": "", "glasses": "", "face": 1, "hair_color": "#15110f", "bag": "pack"}],
	["white", "dark", "skin_dark", false, {"woman": false, "weight": 0.1, "broad": 0.6, "age": 0.4, "head": "crop", "top": "suit", "legs": "trousers", "beard": 0.6, "hat": "", "glasses": "", "face": 4, "hair_color": "#15110f"}],
	["wall_sky", "denim", "skin_light", false, {"woman": false, "weight": 0.6, "broad": 0.5, "age": 0.5, "head": "short", "top": "dungarees", "legs": "trousers", "beard": 0.95, "hat": "hard_hat", "glasses": "", "face": 3, "hair_color": "#6b3a1f"}],
	["wall_salmon", "denim", "skin_tan", false, {"woman": true, "weight": -0.3, "broad": 0.0, "age": 0.2, "head": "tail", "top": "tee", "legs": "slim", "hat": "", "glasses": "round", "face": 1, "hair_color": "#241a14", "bag": "pack"}],
	["orange", "navy", "skin_medium", false, {"woman": true, "weight": 0.3, "broad": 0.1, "age": 0.5, "head": "bun", "top": "batik_blouse", "legs": "long_skirt", "hat": "", "glasses": "", "face": 3, "hair_color": "#1a1410"}],
]

## From the fairest to the darkest skin.
const TONES := [Color("efcdb2"), Color("e0b48f"), Color("c99a76"), Color("a87452"), Color("8d5a3b"), Color("5e3b28")]

var _look: Node
var _main: Node
var _middle: Vector3


func run(look: Node) -> void:
	_look = look
	_main = look._main
	if look._only != "" and not look._only.begins_with("like"):
		return
	_middle = look.STUDIO + Vector3(-60, 60, -330)
	var floor_mesh := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(90, 0.2, 90)
	floor_mesh.mesh = slab
	floor_mesh.material_override = Content.material("sidewalk", "concrete")
	_main.add_child(floor_mesh)
	floor_mesh.global_position = _middle - Vector3(0, 0.1, 0)
	_main.day_night.set_time(10.0)
	var up_close: Node = _main.systems["up_close"]
	up_close.set_process(false)  # (who has the fine body is said here)
	var size: Vector2i = look.get_tree().root.size
	look.get_tree().root.size = WIDE
	await _leads()
	await _tones()
	await _heads("like_faces", PEOPLE)
	await _heads("like_more", MORE)
	await _rows("like_rows", PEOPLE)
	await _rows("like_dress", MORE)
	if "batik" in Humanoid.Body.TOPS:
		await _rows("like_wear", WEAR)
	await _away()
	look.get_tree().root.size = size
	await _talk()
	floor_mesh.queue_free()
	await _pavement()
	up_close.set_process(true)
	_main.day_night.set_time(16.0)


func _person(how: Array, at: Vector3, turned: float, close: bool) -> Node3D:
	var body := Humanoid.new()
	body.configure(how[0], how[1], how[2], how[3])
	body.build = how[4]
	_main.add_child(body)
	body.global_position = at
	body.rotation.y = turned
	for step in 40:
		body.animate(0.0, 1.0 / 60.0)
	body.be_close(close)
	return body


func _clear(made: Array[Node3D]) -> void:
	for body in made:
		body.free()
	made.clear()


## From in front, aslant, from the side and from behind.
func _leads() -> void:
	var leads: Node = _main.systems["leads"]
	var was: String = GameState.who
	for id: String in ["bayport.jun", "bayport.dita"]:
		leads.be("bayport.dita" if id == "bayport.jun" else "bayport.jun")
		var made: Array[Node3D] = []
		for i in 4:
			var lead: Node3D = leads.body_for(id)
			lead.process_mode = Node.PROCESS_MODE_DISABLED
			_main.add_child(lead)
			lead.global_position = _middle + Vector3((i - 1.5) * 0.56, 0, 0)
			lead.rotation.y = PI + [0.0, 0.75, PI * 0.5, PI - 0.4][i]
			lead._body.settle()
			lead._body.be_close(true)
			made.append(lead)
		var name_ := id.get_slice(".", 1)
		var up := 1.60 if name_ == "jun" else 1.56
		await _look._shot("like_%s" % name_, _middle + Vector3(0, up, 2.6), _middle + Vector3(0, up - 0.02, 0), 16.5)
		await _look._shot("like_%s_whole" % name_, _middle + Vector3(0, 1.3, 5.6), _middle + Vector3(0, 0.90, 0), 20)
		_clear(made)
	leads.be(was)


## One and the same man in six tones of skin, each under a ball that is painted with that and nothing
## else: a face is of the colour it was given, by the measure of the picture. (By night there are the
## lamps and the moon as well, which only people are lit by: that is written down and held to nothing.)
func _tones() -> void:
	var made: Array[Node3D] = []
	var balls: Array[MeshInstance3D] = []
	for i in TONES.size():
		var at := _middle + Vector3((i - 2.5) * 0.46, 0, 0)
		var body := _person(["wall_grey", "denim", "skin_tan", false, {"woman": false, "weight": 0.0, "broad": 0.0, "age": 0.25, "head": "crop", "top": "tee", "legs": "trousers", "beard": 0.0, "hat": "", "glasses": "", "face": 0, "hair_color": "#241a14"}], at, PI, true)
		body._paint.set_shader_parameter(&"skin_color", TONES[i])
		made.append(body)
		var paint := StandardMaterial3D.new()
		paint.albedo_color = TONES[i]
		paint.roughness = 0.62
		paint.metallic_specular = 0.35
		var ball := MeshInstance3D.new()
		ball.mesh = SphereMesh.new()
		(ball.mesh as SphereMesh).radius = 0.085
		(ball.mesh as SphereMesh).height = 0.17
		ball.material_override = paint
		_main.add_child(ball)
		ball.global_position = at + Vector3(0, 2.02, 0)
		balls.append(ball)
	for hour: float in [10.0, 20.5]:
		_main.day_night.set_time(hour)
		var name_ := "like_tones_" + ("day" if hour < 18.0 else "night")
		await _look._shot(name_, _middle + Vector3(0, 1.76, 3.4), _middle + Vector3(0, 1.76, 0), 15)
		var seen: Image = _look.get_viewport().get_texture().get_image()
		for i in TONES.size():
			var pelvis: Skeleton3D = made[i]._pelvis
			var head := pelvis.global_transform * pelvis.get_bone_global_pose(Humanoid.Body.HEAD)
			var parts := {"cheeks": Color.BLACK, "forehead": Color.BLACK}
			for part: String in parts:
				for x: float in [-1.0, 1.0]:
					var p := Vector3(0.043 * x, 1.612, -0.070) if part == "cheeks" else Vector3(0.018 * x, 1.692, -0.088)
					parts[part] += _seen_at(seen, head * (p - Vector3(0, 1.5, 0.012))) * 0.5
			# (Each against the ball where that is as bright: in a picture what is darker is more colourful.)
			var red := 0.0
			var blue := 0.0
			var said := ""
			for part: String in parts:
				var here: Color = parts[part]
				var plain := _as_bright(seen, balls[i].global_position, here.get_luminance())
				red += 0.5 * here.r / here.g * plain.g / plain.r
				blue += 0.5 * here.b / here.g * plain.g / plain.b
				said += " %s %s ball %s" % [part, _said(here), _said(plain)]
			var off := maxf(absf(red - 1.0), absf(blue - 1.0))
			print("TONE %s %s%s off %.3f" % [name_, TONES[i].to_html(false), said, off])
			if hour < 18.0 and off > 0.07:
				_look._not_drawn(name_, "a face in %s is off the colour it was given by %d %%" % [TONES[i].to_html(false), off * 100.0])
	_main.day_night.set_time(10.0)
	for ball in balls:
		ball.free()
	_clear(made)


## The place on a ball that is nearest to being as bright as `light`.
func _as_bright(seen: Image, ball: Vector3, light: float) -> Color:
	var out := Color.BLACK
	for x: float in [-0.3, 0.3]:
		for k in 18:
			var one := _seen_at(seen, ball + Vector3(x, lerpf(-0.85, 0.85, k / 17.0), 0.0) * 0.085)
			if absf(one.get_luminance() - light) < absf(out.get_luminance() - light):
				out = one
	return out


## What the picture shows of a place, over a few points (as light, not as numbers on a screen).
func _seen_at(seen: Image, at: Vector3) -> Color:
	var middle: Vector2 = _look._camera.unproject_position(at)
	var out := Color.BLACK
	for x in range(-3, 4):
		for y in range(-3, 4):
			out += seen.get_pixel(clampi(int(middle.x) + x, 0, seen.get_width() - 1), clampi(int(middle.y) + y, 0, seen.get_height() - 1)).srgb_to_linear() / 49.0
	return out


func _said(color: Color) -> String:
	return "%.4f/%.4f/%.4f" % [color.r, color.g, color.b]


func _heads(name_: String, whose: Array) -> void:
	for half in 2:
		var made: Array[Node3D] = []
		for i in 4:
			made.append(_person(whose[half * 4 + i], _middle + Vector3((i - 1.5) * 0.58, 0, 0), PI + [0.35, -0.35, 0.5, 0.0][i], true))
		await _look._shot("%s_%d" % [name_, half + 1], _middle + Vector3(0, 1.58, 2.7), _middle + Vector3(0, 1.55, 0), 16.5)
		for i in 4:
			made[i].rotation.y = PI * 0.5 if i % 2 == 0 else 0.5
		await _look._shot("%s_%d_side" % [name_, half + 1], _middle + Vector3(0, 1.58, 2.7), _middle + Vector3(0, 1.55, 0), 16.5)
		_clear(made)


## All of them, close by and as they are drawn from afar (seen from as near).
func _rows(name_: String, whose: Array) -> void:
	for close: bool in [true, false]:
		var made: Array[Node3D] = []
		for i in 8:
			made.append(_person(whose[i], _middle + Vector3((i - 3.5) * 0.74, 0, 0), PI + [0.3, -0.2, 0.0, 0.4][i % 4], close))
		var what := name_ + ("" if close else "_far")
		await _look._shot(what, _middle + Vector3(0, 1.25, 6.4), _middle + Vector3(0, 0.90, 0), 18)
		if close:
			for i in 8:
				made[i].rotation.y = PI * 0.5 if i % 2 == 0 else 0.4
			await _look._shot(what + "_behind", _middle + Vector3(0, 1.25, 6.4), _middle + Vector3(0, 0.90, 0), 18)
		else:
			await _look._shot(what + "_heads", _middle + Vector3(-1.1, 1.58, 3.4), _middle + Vector3(-1.1, 1.52, 0), 14)
		_clear(made)


## 2, 4, 8, 15 and 30 m from the camera, each in the body they have from there in play.
func _away() -> void:
	var eye := _middle + Vector3(0, 1.6, 30.0)
	for set_ in 2:
		var made: Array[Node3D] = []
		for i in 5:
			var far: float = [2.0, 4.0, 8.0, 15.0, 30.0][i]
			var aside := deg_to_rad([-30.0, -15.0, 0.0, 8.0, 14.0][i])
			made.append(_person(PEOPLE[[0, 3][set_]], eye + Vector3(sin(aside) * far, -1.6, -cos(aside) * far), PI - aside, false))
		_look._camera.fov = 45
		_look._camera.global_position = eye
		_look._camera.look_at(eye + Vector3(0, -0.12, -1))
		_look._camera.make_current()
		_main.systems["up_close"].settle()
		await _look._shot("like_away_%d" % (set_ + 1), eye, eye + Vector3(0, -0.12, -1), 45)
		_clear(made)


## Two who speak to each other, as a scene has them.
func _talk() -> void:
	for set_ in 2:
		var made: Array[Node3D] = [
			_person(PEOPLE[[0, 2][set_]], _middle + Vector3(-0.55, 0, 0), PI - 1.0, true),
			_person(PEOPLE[[1, 3][set_]], _middle + Vector3(0.55, 0, 0), PI + 1.0, true)]
		made[0].speak(60.0, made[1])
		made[1].watch(made[0], 60.0)
		made[1].show_mood("pleased")
		for body in made:
			for step in 40:
				body._process(1.0 / 60.0)
		await _look._shot("like_talk_%d" % (set_ + 1), _middle + Vector3(0.0, 1.62, 1.9), _middle + Vector3(0, 1.45, 0), 42)
		_clear(made)


func _pavement() -> void:
	_main.day_night.set_time(14.0)
	var at := Vector3(59.65, 0.15, 82.0)
	await _look._go(at + Vector3(12, 0, 10))
	var made: Array[Node3D] = []
	for i in 16:
		var walks := i % 4 != 2
		var body := _person((PEOPLE + MORE)[i], at + Vector3([-0.9, 0.5, 1.3, -0.1][i % 4], 0, i * 1.1 - 8.4), [0.0, PI, PI * 0.5 + i, PI][i % 4], false)
		for step in 50 + i * 13:
			body.animate([1.4, 1.2, 0.0, 1.3][i % 4] if walks else 0.0, 1.0 / 60.0)
		made.append(body)
	await _look._wait(30)
	await _look._draws(14)  # (no time goes by in a shader but in what is drawn, and somebody was blinking)
	var from := at + Vector3(-0.3, 1.70, -9.8)
	for hour: float in [14.0, 20.5]:
		_main.day_night.set_time(hour)
		_look._camera.fov = 50
		_look._camera.global_position = from
		_look._camera.look_at(at + Vector3(0.2, 1.05, 0))
		_look._camera.make_current()
		_main.systems["up_close"].settle()
		await _look._shot("like_crowd_" + ("day" if hour < 18.0 else "night"), from, at + Vector3(0.2, 1.05, 0), 50)
	_clear(made)
