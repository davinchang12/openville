extends RefCounted
## The signs on the maps and the phone, drawn from shapes in code: each a small mesh with
## soft edges, made the first time it is asked for, so a sign on the screen is one draw.
## A sign is about 20 px across and stands on its middle; a pin stands on its point.

const Style := preload("res://core/ui_style.gd")
const Weather := preload("res://core/weather.gd")
## Someone with work for you: the letters of their names, as strokes in a box from -1 to 1.
const LETTERS := {
	"A": [[[-0.8, 1], [0, -1], [0.8, 1]], [[-0.48, 0.3], [0.48, 0.3]]],
	"B": [[[-0.65, -1], [-0.65, 1], [0.2, 1], [0.65, 0.55], [0.2, 0], [-0.65, 0]], [[-0.65, -1], [0.15, -1], [0.55, -0.55], [0.2, 0]]],
	"C": [[[0.7, -0.6], [0.2, -1], [-0.4, -0.85], [-0.75, 0], [-0.4, 0.85], [0.2, 1], [0.7, 0.6]]],
	"D": [[[-0.65, -1], [-0.65, 1], [0.1, 1], [0.7, 0.45], [0.7, -0.45], [0.1, -1], [-0.65, -1]]],
	"G": [[[0.7, -0.6], [0.2, -1], [-0.4, -0.85], [-0.75, 0], [-0.4, 0.85], [0.2, 1], [0.7, 0.6], [0.7, 0.1], [0.15, 0.1]]],
	"I": [[[0, -1], [0, 1]]],
	"J": [[[0.5, -1], [0.5, 0.5], [0.15, 0.95], [-0.35, 0.9], [-0.6, 0.4]]],
	"K": [[[-0.6, -1], [-0.6, 1]], [[0.65, -1], [-0.55, 0.15]], [[-0.2, -0.15], [0.7, 1]]],
	"M": [[[-0.8, 1], [-0.8, -1], [0, 0.3], [0.8, -1], [0.8, 1]]],
	"P": [[[-0.55, 1], [-0.55, -1], [0.2, -1], [0.65, -0.5], [0.2, 0.1], [-0.55, 0.1]]],
	"R": [[[-0.6, 1], [-0.6, -1], [0.2, -1], [0.6, -0.5], [0.2, 0.05], [-0.6, 0.05]], [[0.05, 0.05], [0.7, 1]]],
	"S": [[[0.62, -0.65], [0.1, -1], [-0.55, -0.7], [-0.4, -0.15], [0.4, 0.15], [0.6, 0.65], [0, 1], [-0.65, 0.65]]],
	"T": [[[-0.75, -1], [0.75, -1]], [[0, -1], [0, 1]]],
	"V": [[[-0.75, -1], [0, 1], [0.75, -1]]],
	"BOARD": [[[-0.8, -0.8], [0.8, -0.8], [0.8, 0.8], [-0.8, 0.8], [-0.8, -0.8]], [[-0.35, -0.3], [0.35, -0.3]], [[-0.35, 0.25], [0.1, 0.25]]],
}
## How far a shape's edge fades out (px at size 1).
const SOFT := 0.8

static var _made: Dictionary = {}


static func draw(canvas: CanvasItem, sign_name: StringName, at: Vector2, size := 1.0, turn := 0.0) -> void:
	canvas.draw_mesh(mesh(sign_name), null, Transform2D(turn, Vector2.ONE * size, 0.0, at))


static func mesh(sign_name: StringName) -> ArrayMesh:
	if not _made.has(sign_name):
		var pen := Pen.new()
		_draw(pen, sign_name)
		_made[sign_name] = pen.mesh()
	return _made[sign_name]


static func _draw(pen: Pen, sign_name: StringName) -> void:
	var white := Color("fbfaf5")
	if String(sign_name).begins_with("giver_"):
		_disc(pen, Color("7a5bd0"))
		for stroke: Array in LETTERS.get(String(sign_name).trim_prefix("giver_"), LETTERS["BOARD"]):
			pen.line(stroke.map(func(p: Array) -> Vector2: return Vector2(p[0], p[1]) * 4.0), 1.9, white)
		return
	if String(sign_name).begins_with("sky_"):
		_sky(pen, String(sign_name).trim_prefix("sky_"), 0.62)
		return
	match sign_name:
		&"app_weather":
			_sky(pen, "cloudy", 1.12)
		&"shop":
			_disc(pen, Color("ee8f3c"))
			_bag(pen, white, Color("ee8f3c"))
		&"home":
			_disc(pen, Color("43b368"))
			pen.shape([Vector2(-5.6, 0.2), Vector2(0, -5.2), Vector2(5.6, 0.2), Vector2(4, 0.2), Vector2(4, 4.4), Vector2(1.3, 4.4), Vector2(1.3, 1.2), Vector2(-1.3, 1.2), Vector2(-1.3, 4.4), Vector2(-4, 4.4), Vector2(-4, 0.2)], white)
		&"police":
			_tile(pen, Color("3b6fe0"))
			pen.shape([Vector2(0, -5.6), Vector2(2.4, -4.3), Vector2(4.8, -3.9), Vector2(4.7, 0.4), Vector2(3, 3.7), Vector2(0, 5.8), Vector2(-3, 3.7), Vector2(-4.7, 0.4), Vector2(-4.8, -3.9), Vector2(-2.4, -4.3)], white)
			pen.disc(Vector2(0, -0.2), 2.0, Color("3b6fe0"))
		&"hospital":
			_tile(pen, Color("e2525c"))
			pen.shape([Vector2(-1.7, -5.2), Vector2(1.7, -5.2), Vector2(1.7, -1.7), Vector2(5.2, -1.7), Vector2(5.2, 1.7), Vector2(1.7, 1.7), Vector2(1.7, 5.2), Vector2(-1.7, 5.2), Vector2(-1.7, 1.7), Vector2(-5.2, 1.7), Vector2(-5.2, -1.7), Vector2(-1.7, -1.7)], white)
		&"bank":
			_tile(pen, Color("2f7fb8"))
			pen.shape([Vector2(-5.8, -2), Vector2(0, -5.8), Vector2(5.8, -2)], white)
			for k in 3:
				pen.box(Rect2(-4.4 + k * 3.3, -1.2, 2.0, 4.4), 0.3, white)
			pen.box(Rect2(-5.8, 3.8, 11.6, 1.8), 0.4, white)
		&"fuel":
			_tile(pen, Color("8a63d2"))
			pen.box(Rect2(-4.6, -5, 6.4, 10), 1.2, white)
			pen.box(Rect2(-3.3, -3.7, 3.8, 3.1), 0.5, Color("8a63d2"))
			pen.line([Vector2(1.6, 0.6), Vector2(3.2, 0.9), Vector2(3.3, 3.3), Vector2(4.9, 3.3), Vector2(4.9, -1.8), Vector2(3.4, -3.6)], 1.2, white)
		&"garage":
			# A spanner.
			_tile(pen, Color("5b6b78"))
			pen.line([Vector2(-3.9, 4.1), Vector2(1.6, -1.6)], 2.8, white)
			pen.line([Vector2(2.0, -5.6), Vector2(0.9, -2.6), Vector2(2.6, -0.9), Vector2(5.6, -2.0)], 2.2, white)
		&"dealer":
			_tile(pen, Color("3f8f6b"))
			pen.shape([Vector2(-5.9, 0.2), Vector2(-3.7, -0.7), Vector2(-2.0, -3.8), Vector2(2.3, -3.8), Vector2(4.1, -0.7), Vector2(5.9, 0.2), Vector2(5.9, 2.8), Vector2(-5.9, 2.8)], white)
			for side: float in [-3.1, 3.1]:
				pen.disc(Vector2(side, 2.9), 1.9, Color("3f8f6b"))
				pen.disc(Vector2(side, 2.9), 1.2, white)
		&"paint":
			# A spray can and what comes out of it.
			_tile(pen, Color("2f9c95"))
			pen.box(Rect2(-1.8, -2.2, 5.6, 8.0), 1.2, white)
			pen.box(Rect2(-0.6, -5.0, 3.2, 2.2), 0.6, white)
			for spot: Vector2 in [Vector2(-3.6, -4.2), Vector2(-6.0, -5.8), Vector2(-6.2, -3.0)]:
				pen.disc(spot, 1.1, white)
		&"helipad":
			_tile(pen, Color("4a5a66"))
			pen.line([Vector2(-3.4, -5), Vector2(-3.4, 5)], 2.2, white)
			pen.line([Vector2(3.4, -5), Vector2(3.4, 5)], 2.2, white)
			pen.line([Vector2(-3.4, 0), Vector2(3.4, 0)], 2.2, white)
		&"race":
			# A chequered flag.
			_disc(pen, Color("2b333a"))
			pen.line([Vector2(-4.2, -5.2), Vector2(-4.2, 5.6)], 1.3, white)
			for k in 12:
				pen.box(Rect2(-3.6 + (k % 4) * 2.1, -5.2 + (k / 4) * 2.1, 2.1, 2.1), 0.05, white if (k + k / 4) % 2 == 0 else Color("2b333a"))
		&"find":
			# A thing that glints.
			_disc(pen, Color("c08a2c"))
			pen.shape([Vector2(0, -6.2), Vector2(1.5, -1.5), Vector2(6.2, 0), Vector2(1.5, 1.5), Vector2(0, 6.2), Vector2(-1.5, 1.5), Vector2(-6.2, 0), Vector2(-1.5, -1.5)] as Array[Vector2], white)
		&"skill":
			# A step up, and one more.
			_disc(pen, Color("3a7ca5"))
			for k in 3:
				pen.box(Rect2(-5.2 + k * 3.7, 3.6 - k * 3.2, 2.9, 1.4 + k * 3.2), 0.5, white)
		&"medal":
			_disc(pen, Color("a8465f"))
			pen.disc(Vector2(0, 1.6), 3.9, Color("ffcf4d"))
			pen.line([Vector2(-2.8, -6.2), Vector2(0, -2.2), Vector2(2.8, -6.2)], 1.8, white)
		&"range":
			# A round target.
			_disc(pen, Color("8c4a3a"))
			pen.disc(Vector2.ZERO, 5.4, white)
			pen.disc(Vector2.ZERO, 3.7, Color("8c4a3a"))
			pen.disc(Vector2.ZERO, 1.8, white)
		&"game":
			# A dart on its way.
			_disc(pen, Color("5d4fa8"))
			pen.line([Vector2(-4.6, 4.6), Vector2(3.6, -3.6)], 1.7, white)
			pen.line([Vector2(-5.6, 2.2), Vector2(-2.2, 2.2), Vector2(-2.2, 5.6)], 1.5, white)
			pen.disc(Vector2(4.2, -4.2), 1.3, Style.WORK)
		&"jump":
			# A ramp, and the way off it.
			_disc(pen, Color("2f7d57"))
			pen.shape([Vector2(-6.0, 4.6), Vector2(1.4, 4.6), Vector2(1.4, -0.6)] as Array[Vector2], white)
			pen.line([Vector2(1.6, -3.4), Vector2(5.4, -5.4)], 1.5, Style.WORK)
		&"rival":
			pen.disc(Vector2.ZERO, 5.4, Color("10202b"))
			pen.disc(Vector2.ZERO, 4.0, Color("ff7a4d"))
		&"ranger":
			_tile(pen, Color("6b7a34"))
			_paw(pen, Vector2(0, 0.6), 1.0, white)
		&"airfield":
			_tile(pen, Color("3f6f8f"))
			pen.shape([Vector2(0, -6.4), Vector2(1.0, -5.0), Vector2(1.0, 4.6), Vector2(-1.0, 4.6), Vector2(-1.0, -5.0)] as Array[Vector2], white)
			pen.shape([Vector2(-6.4, 0.9), Vector2(0, -2.6), Vector2(6.4, 0.9), Vector2(6.4, 2.2), Vector2(0, 0.6), Vector2(-6.4, 2.2)] as Array[Vector2], white)
			pen.line([Vector2(-2.6, 5.2), Vector2(2.6, 5.2)], 1.5, white)
		&"sea":
			# An anchor.
			_tile(pen, Color("2f7fb8"))
			pen.line([Vector2(0, -3.4), Vector2(0, 5.0)], 1.9, white)
			pen.line([Vector2(-2.8, -1.4), Vector2(2.8, -1.4)], 1.7, white)
			pen.line([Vector2(-5.2, 1.2), Vector2(-4.0, 3.9), Vector2(0, 5.4), Vector2(4.0, 3.9), Vector2(5.2, 1.2)], 1.9, white)
			pen.disc(Vector2(0, -4.6), 1.9, white)
			pen.disc(Vector2(0, -4.6), 0.8, Color("2f7fb8"))
		&"train":
			_tile(pen, Color("8a3f5c"))
			pen.box(Rect2(-4.4, -5.8, 8.8, 9.2), 2.4, white)
			pen.box(Rect2(-3.1, -4.2, 6.2, 3.4), 0.9, Color("8a3f5c"))
			for side: float in [-2.4, 2.4]:
				pen.disc(Vector2(side, 1.4), 0.9, Color("8a3f5c"))
				pen.line([Vector2(side * 0.9, 3.4), Vector2(side * 1.7, 6.0)], 1.3, white)
		&"bus":
			_disc(pen, Color("1c7f7a"))
			pen.box(Rect2(-4.6, -4.4, 9.2, 7.6), 1.6, white)
			pen.box(Rect2(-3.5, -3.2, 7.0, 2.8), 0.6, Color("1c7f7a"))
			for side: float in [-2.6, 2.6]:
				pen.disc(Vector2(side, 3.7), 1.2, white)
		&"parcel":
			_disc(pen, Color("b98652"))
			_parcel(pen, white, Color("b98652"))
		&"person":
			_disc(pen, Style.WORK)
			pen.disc(Vector2(0, -2.5), 2.3, Color("2b2415"))
			var shoulders: Array[Vector2] = []
			for k in 13:
				shoulders.append(Vector2(0, 5.0) + Vector2(-4.6, 0).rotated(PI * k / 12.0) * Vector2(1, 0.95))
			pen.shape(shoulders, Color("2b2415"))
		&"event_help", &"event_trouble":
			# (A ring round a dot: blue where someone could do with a hand, red where there is trouble.)
			var tint := Color("3fa7e6") if sign_name == &"event_help" else Color("e5484d")
			_disc(pen, tint)
			pen.disc(Vector2.ZERO, 3.4, white)
		&"goal":
			_pin(pen, Style.WORK)
		&"goal_far":
			_dot(pen, Style.WORK)
		&"mark":
			_pin(pen, Style.MARK)
		&"mark_far":
			_dot(pen, Style.MARK)
		&"town":
			pen.disc(Vector2.ZERO, 5.0, Color(0.05, 0.08, 0.1, 0.75))
			pen.disc(Vector2.ZERO, 3.2, white)
		&"officer_blue", &"officer_red":
			pen.disc(Vector2.ZERO, 5.4, Color("0f171c"))
			pen.disc(Vector2.ZERO, 4.0, Color("4a86ff") if sign_name == &"officer_blue" else Color("ff5a4e"))
		&"last_seen":
			pen.shape([Vector2(0, -8), Vector2(8, 0), Vector2(0, 8), Vector2(-8, 0)], Color("0f171c"))
			pen.shape([Vector2(0, -5.5), Vector2(5.5, 0), Vector2(0, 5.5), Vector2(-5.5, 0)], Color(1.0, 0.8, 0.36, 0.9))
		&"me":
			var arrow: Array[Vector2] = [Vector2(0, -10.5), Vector2(7.6, 7.4), Vector2(0, 3.9), Vector2(-7.6, 7.4)]
			pen.outline(arrow, 2.2, Color("10202b"))
			pen.shape(arrow, white)
		&"app_map":
			# A folded sheet with a way across it.
			pen.shape([Vector2(-22, -14), Vector2(-7, -19), Vector2(-7, 14), Vector2(-22, 19)], Color("d9f3e6"))
			pen.shape([Vector2(-7, -19), Vector2(8, -14), Vector2(8, 19), Vector2(-7, 14)], Color("aadfc9"))
			pen.shape([Vector2(8, -14), Vector2(22, -19), Vector2(22, 14), Vector2(8, 19)], Color("d9f3e6"))
			pen.line([Vector2(-16, 9), Vector2(-9, 2), Vector2(0, 4), Vector2(7, -3)], 3.4, Color("1d7f78"))
			pen.disc(Vector2(13, -8), 7.4, Color("f2674f"))
			pen.shape([Vector2(6.6, -4.4), Vector2(19.4, -4.4), Vector2(13, 6.5)], Color("f2674f"))
			pen.disc(Vector2(13, -8.4), 2.8, white)
		&"app_jobs":
			pen.shape([Vector2(-19, -8), Vector2(0, -17), Vector2(19, -8), Vector2(0, 1)], Color("ffe9c4"))
			pen.shape([Vector2(-19, -8), Vector2(0, 1), Vector2(0, 21), Vector2(-19, 11)], Color("f3c98a"))
			pen.shape([Vector2(19, -8), Vector2(19, 11), Vector2(0, 21), Vector2(0, 1)], Color("dba862"))
			pen.shape([Vector2(-11.5, -11.6), Vector2(-7, -13.7), Vector2(12, -4.7), Vector2(12, 3), Vector2(7.6, 5.1), Vector2(7.6, -2.6)], Color("c4574a"))
		&"app_messages":
			pen.box(Rect2(-20, -17, 40, 28), 11.0, white)
			pen.shape([Vector2(-13, 8), Vector2(-1, 10), Vector2(-15, 20)], white)
			for k in 3:
				pen.disc(Vector2(-9.0 + k * 9.0, -3), 2.9, Color("3d9a5a"))
		&"app_people":
			for one: Array in [[Vector2(9, 0), 0.8, Color("c9bdf2")], [Vector2(-5, 1), 1.0, white]]:
				var at: Vector2 = one[0]
				var by: float = one[1]
				pen.disc(at + Vector2(0, -8.5) * by, 7.4 * by, one[2])
				var body: Array[Vector2] = []
				for k in 17:
					body.append(at + (Vector2(0, 17) + Vector2(-14, 0).rotated(PI * k / 16.0) * Vector2(1, 1.05)) * by)
				pen.shape(body, one[2])
		&"app_camera":
			pen.box(Rect2(-8, -17, 16, 10), 3.0, Color("dfe5e8"))
			pen.box(Rect2(-21, -11, 42, 28), 6.0, white)
			pen.disc(Vector2(0, 3), 10.4, Color("2a333a"))
			pen.disc(Vector2(0, 3), 7.0, Color("4c9bd0"))
			pen.disc(Vector2(-2.4, 0.6), 2.1, white)
			pen.disc(Vector2(15, -5.6), 1.9, Color("f2674f"))
		&"app_journal":
			_paw(pen, Vector2(0, 2), 3.1, white)
		&"app_bank":
			pen.shape([Vector2(-20, -7), Vector2(0, -19), Vector2(20, -7)], white)
			for k in 4:
				pen.box(Rect2(-16.0 + k * 9.4, -4, 4.8, 15), 1.0, white)
			pen.box(Rect2(-20, 12.5, 40, 5), 1.4, white)
		&"app_market":
			pen.line([Vector2(-20, 17), Vector2(20, 17)], 1.6, Color(1, 1, 1, 0.35))
			pen.line([Vector2(-19, 9), Vector2(-10, 0), Vector2(-3, 6), Vector2(8, -8), Vector2(18, -15)], 3.6, Style.MONEY)
			pen.shape([Vector2(9.5, -17.5), Vector2(20.5, -17.5), Vector2(20.5, -6.5)], Style.MONEY)
		&"app_progress":
			# A ring, three quarters of it full, round a tick.
			var round_it: Array[Vector2] = []
			var full: Array[Vector2] = []
			for k in 33:
				round_it.append(Vector2(0, -16.5).rotated(TAU * k / 32.0))
				if k <= 24:
					full.append(round_it[k])
			pen.line(round_it, 5.6, Color(1, 1, 1, 0.35))
			pen.line(full, 5.6, white)
			pen.line([Vector2(-6.5, 0.5), Vector2(-1.5, 5.5), Vector2(7.5, -5.5)], 4.0, white)
		&"app_save":
			pen.shape([Vector2(-17, -17), Vector2(11, -17), Vector2(17, -11), Vector2(17, 17), Vector2(-17, 17)], white)
			pen.box(Rect2(-9, -17, 16, 11), 1.0, Color("a8465f"))
			pen.box(Rect2(1.5, -15, 3.6, 7), 0.6, white)
			pen.box(Rect2(-11, 0, 22, 17), 1.5, Color("f0b7c3"))
		&"sale":
			_tile(pen, Color("2e8b57"))
			pen.shape([Vector2(0, -5.6), Vector2(5.2, -5.6), Vector2(5.2, -0.4), Vector2(-0.8, 5.6), Vector2(-6, 0.4)], white)
			pen.disc(Vector2(3, -3.4), 1.1, Color("2e8b57"))
		&"yours":
			_tile(pen, Color("2e8b57"))
			pen.line([Vector2(-4.4, 0.4), Vector2(-1.2, 3.6), Vector2(4.6, -3.4)], 2.0, white)
		&"back":
			pen.line([Vector2(2.6, -6), Vector2(-3.4, 0), Vector2(2.6, 6)], 2.4, white)
		&"plus":
			pen.line([Vector2(-6, 0), Vector2(6, 0)], 2.2, white)
			pen.line([Vector2(0, -6), Vector2(0, 6)], 2.2, white)
		&"minus":
			pen.line([Vector2(-6, 0), Vector2(6, 0)], 2.2, white)
		&"close":
			pen.line([Vector2(-4.5, -4.5), Vector2(4.5, 4.5)], 2.2, white)
			pen.line([Vector2(-4.5, 4.5), Vector2(4.5, -4.5)], 2.2, white)
		&"locate":
			pen.shape([Vector2(6.5, -7), Vector2(1, 7.5), Vector2(-1.2, 1.2), Vector2(-7.5, -1)], white)
		&"cross_hair":
			for k in 4:
				var out := Vector2.RIGHT.rotated(TAU * k / 4.0)
				pen.line([out * 6.0, out * 14.0], 4.4, Color(0.05, 0.08, 0.1, 0.7))
			for k in 4:
				var out := Vector2.RIGHT.rotated(TAU * k / 4.0)
				pen.line([out * 6.0, out * 14.0], 2.0, white)
			pen.disc(Vector2.ZERO, 1.8, Style.MARK)


## A kind of weather (core/weather.gd), by what there is of each thing in it.
static func _sky(pen: Pen, kind: String, size: float) -> void:
	var cloud := Weather.what_of(kind, "cloud")
	var rain := Weather.what_of(kind, "rain")
	var white := Color("f4f6f8")
	var by := func(x: float, y: float) -> Vector2: return Vector2(x, y) * size
	if cloud < 0.7:
		var at: Vector2 = by.call(0, 0) if cloud < 0.2 else by.call(-6, -7)
		var sun := Color("ffb52e") if Weather.what_of(kind, "heat") > 0.5 else Color("ffd15c")
		pen.disc(at, 8.4 * size, sun)
		for k in 8:
			var out := Vector2.RIGHT.rotated(TAU * k / 8.0) * size
			pen.line([at + out * 11.6, at + out * (17.0 if sun.g < 0.75 else 15.0)], 2.6 * size, sun)
	if Weather.what_of(kind, "fog") > 0.8:
		for k in 3:
			pen.line([by.call(-15 + k * 3, 3 + k * 6), by.call(13 + k * 2, 3 + k * 6)], 3.2 * size, white.darkened(0.1 * k))
		return
	if cloud >= 0.2:
		var grey := white.darkened(cloud * cloud * 0.42)
		var up := -5.0 if rain > 0.0 else 1.0
		pen.disc(by.call(-8, up + 4), 7.0 * size, grey)
		pen.disc(by.call(1, up - 1), 9.6 * size, grey)
		pen.disc(by.call(10, up + 4), 7.0 * size, grey)
		pen.box(Rect2(by.call(-14, up + 2), by.call(30, 9)), 4.4 * size, grey)
	if rain > 0.0:
		var drops := 2 if rain < 0.5 else 3 if rain < 0.9 else 4
		for k in drops:
			var x := (k - (drops - 1) * 0.5) * 7.0
			pen.line([by.call(x + 1.6, 10), by.call(x - 1.6, 17)], 2.6 * size, Color("7cc4f5"))
	if Weather.what_of(kind, "lightning") > 0.0:
		pen.shape([by.call(3, 2), by.call(-5, 12), by.call(0, 12), by.call(-3, 21), by.call(7, 9), by.call(2, 9)], Color("ffd15c"))
	elif rain == 0.0 and Weather.what_of(kind, "wind") > 0.7:
		for k in 2:
			pen.line([by.call(-14 + k * 6, 15 + k * 5), by.call(12 + k * 3, 15 + k * 5)], 2.6 * size, Color("bfe3f7"))


## What the round signs and the square ones stand on: a white edge and a soft shadow.
static func _disc(pen: Pen, color: Color) -> void:
	pen.disc(Vector2(0, 0.8), 11.0, Color(0.03, 0.05, 0.07, 0.4))
	pen.disc(Vector2.ZERO, 9.8, Color("fbfaf5"))
	pen.disc(Vector2.ZERO, 8.5, color)


static func _tile(pen: Pen, color: Color) -> void:
	pen.box(Rect2(-10.4, -9.6, 20.8, 20.8), 5.0, Color(0.03, 0.05, 0.07, 0.4))
	pen.box(Rect2(-9.3, -9.3, 18.6, 18.6), 4.4, Color("fbfaf5"))
	pen.box(Rect2(-8, -8, 16, 16), 3.3, color)


static func _dot(pen: Pen, color: Color) -> void:
	pen.disc(Vector2.ZERO, 8.2, Color("10202b"))
	pen.disc(Vector2.ZERO, 6.2, color)
	pen.disc(Vector2.ZERO, 2.2, Color("10202b"))


## A pin: a round head that runs down to the point it stands on.
static func _pin(pen: Pen, color: Color) -> void:
	for ring: Array in [[11.2, Color("10202b"), 2.4], [9.0, color, 0.0]]:
		var r: float = ring[0]
		var outline: Array[Vector2] = []
		var head := Vector2(0, -17.0)
		var lean := 0.95
		for k in 25:
			outline.append(head + Vector2(0, r).rotated(lean + (TAU - lean * 2.0) * k / 24.0))
		outline.append(Vector2(0, float(ring[2])))
		pen.shape(outline, ring[1])
	pen.disc(Vector2(0, -17.0), 3.6, Color("10202b"))


static func _bag(pen: Pen, color: Color, ground: Color) -> void:
	pen.line([Vector2(-2.1, -1), Vector2(-1.9, -3.4), Vector2(0, -4.8), Vector2(1.9, -3.4), Vector2(2.1, -1)], 1.2, color)
	pen.shape([Vector2(-4, -1.7), Vector2(4, -1.7), Vector2(4.8, 4.6), Vector2(-4.8, 4.6)], color)
	pen.line([Vector2(-1.7, 0.6), Vector2(0, 1.7), Vector2(1.7, 0.6)], 1.0, ground)


static func _parcel(pen: Pen, color: Color, ground: Color) -> void:
	pen.box(Rect2(-4.8, -4.2, 9.6, 8.6), 1.1, color)
	pen.line([Vector2(-4.4, -1.4), Vector2(4.4, -1.4)], 0.9, ground)
	pen.box(Rect2(-1.1, -4.2, 2.2, 5.0), 0.2, ground)


static func _paw(pen: Pen, at: Vector2, size: float, color: Color) -> void:
	pen.disc(at + Vector2(0, 1.7) * size, 2.7 * size, color)
	for side: float in [-1.0, 1.0]:
		pen.disc(at + Vector2(1.6 * side, 2.6) * size, 1.7 * size, color)
		pen.disc(at + Vector2(1.5 * side, -3.3) * size, 1.45 * size, color)
		pen.disc(at + Vector2(4.1 * side, -1.1) * size, 1.35 * size, color)


## Fills shapes with a soft edge into one mesh.
class Pen:
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	func shape(outline_points: Array, color: Color) -> void:
		var line := PackedVector2Array(outline_points)
		var count := line.size()
		var first := points.size()
		var area := 0.0
		for k in count:
			area += line[k].cross(line[(k + 1) % count])
			points.append(Vector3(line[k].x, line[k].y, 0))
			colors.append(color)
		for index in Geometry2D.triangulate_polygon(line):
			indices.append(first + index)
		var clear := Color(color, 0.0)
		for k in count:
			var before := (line[k] - line[(k + count - 1) % count]).normalized().orthogonal()
			var after := (line[(k + 1) % count] - line[k]).normalized().orthogonal()
			var out := before + after
			out = out / maxf(out.length_squared() * 0.5, 0.4) * SOFT * signf(area)
			points.append(Vector3(line[k].x + out.x, line[k].y + out.y, 0))
			colors.append(clear)
			var next := (k + 1) % count
			indices.append_array(PackedInt32Array([first + k, first + next, first + count + next, first + k, first + count + next, first + count + k]))

	func disc(center: Vector2, radius: float, color: Color) -> void:
		var ring: Array[Vector2] = []
		var count := clampi(int(radius * 3.0) + 8, 12, 40)
		for k in count:
			ring.append(center + Vector2(radius, 0).rotated(TAU * k / count))
		shape(ring, color)

	func box(rect: Rect2, corner: float, color: Color) -> void:
		var ring: Array[Vector2] = []
		var inner := rect.grow(-corner)
		var middles := [inner.end, Vector2(inner.position.x, inner.end.y), inner.position, Vector2(inner.end.x, inner.position.y)]
		for side in 4:
			for k in 6:
				ring.append(middles[side] + Vector2(corner, 0).rotated(PI * 0.5 * (side + k / 5.0)))
		shape(ring, color)

	## An open line with round ends.
	func line(along: Array, width: float, color: Color) -> void:
		for ring in Geometry2D.offset_polyline(PackedVector2Array(along), width * 0.5, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND):
			if not Geometry2D.is_polygon_clockwise(ring):
				shape(Array(ring), color)

	## A line laid piece by piece, for one that crosses or touches itself: round at its ends
	## and where it turns.
	func stroke(along: Array[Vector2], width: float, color: Color) -> void:
		for k in along.size() - 1:
			var way := (along[k + 1] - along[k]).normalized() * width * 0.5
			var side := way.orthogonal()
			var ring: Array[Vector2] = []
			for turn in 5:
				ring.append(along[k] + side.rotated(-PI * turn / 4.0))
			for turn in 5:
				ring.append(along[k + 1] - side.rotated(-PI * turn / 4.0))
			shape(ring, color)

	## A circle's line, `width` wide.
	func ring(center: Vector2, radius: float, width: float, color: Color) -> void:
		var count := clampi(int(radius * 1.5) + 12, 20, 64)
		var first := points.size()
		var clear := Color(color, 0.0)
		for k in count:
			var out := Vector2.RIGHT.rotated(TAU * k / count)
			for edge: Array in [[-0.5 * width - SOFT, clear], [-0.5 * width, color], [0.5 * width, color], [0.5 * width + SOFT, clear]]:
				var at := center + out * (radius + float(edge[0]))
				points.append(Vector3(at.x, at.y, 0))
				colors.append(edge[1])
			var here := first + k * 4
			var next := first + (k + 1) % count * 4
			for band in 3:
				indices.append_array(PackedInt32Array([here + band, next + band, next + band + 1, here + band, next + band + 1, here + band + 1]))

	## A round button's face: a little lighter at its top, as if light fell on it.
	func face(center: Vector2, radius: float, top: Color, foot: Color) -> void:
		var from := points.size()
		disc(center, radius, foot)
		for k in range(from, points.size()):
			var up := clampf((center.y - points[k].y) / radius * 0.5 + 0.5, 0.0, 1.0)
			colors[k] = Color(foot.lerp(top, up), foot.lerp(top, up).a if colors[k].a > 0.0 else 0.0)

	## A shape grown by so much on every side, to stand under it.
	func outline(ring: Array, by: float, color: Color) -> void:
		for grown in Geometry2D.offset_polygon(PackedVector2Array(ring), by, Geometry2D.JOIN_ROUND):
			shape(Array(grown), color)

	## The same drawing with every triangle's corners its own: a pen with nothing but such in
	## it can take in more of them whole (add), for there are no indices to count on.
	func loose() -> Pen:
		var out := Pen.new()
		out.points.resize(indices.size())
		out.colors.resize(indices.size())
		for k in indices.size():
			out.points[k] = points[indices[k]]
			out.colors[k] = colors[indices[k]]
		return out

	## What another pen drew, as it is, this far on.
	func add(other: Pen, by: Vector2) -> void:
		var first := points.size()
		points.append_array(Transform3D(Basis(), Vector3(by.x, by.y, 0.0)) * other.points)
		colors.append_array(other.colors)
		for index in other.indices:
			indices.append(first + index)

	func mesh() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_COLOR] = colors
		if not indices.is_empty():
			arrays[Mesh.ARRAY_INDEX] = indices
		var made := ArrayMesh.new()
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return made
