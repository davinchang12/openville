extends SubViewport
## What a cinema shows: three short films of the game's own, drawn with a few shapes as they
## go. One is on for as long as somebody watches (core/indoors.gd), then the next; with nobody
## there nothing is drawn. The words on the screen are Content's "film_<name>_<n>", the first
## its title.

const SIZE := Vector2i(384, 192)
## Each: its name, and how long each of its scenes is (s): the title first.
const FILMS := [["cat", [4.0, 8.0, 8.0, 9.0, 8.0]], ["tram", [4.0, 9.0, 8.0, 9.0, 7.0]], ["moons", [4.0, 8.0, 9.0, 8.0, 8.0]]]
const NIGHT := Color("0d1424")
const PAPER := Color("efe3c8")
const INK := Color("171a22")

var _page: Control
var _which := 0
var _time := 0.0


func _init() -> void:
	size = SIZE
	disable_3d = true
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	_page = Control.new()
	_page.size = SIZE
	_page.draw.connect(_draw_page)
	add_child(_page)


## Somebody watches, or nobody does.
func roll(on: bool) -> void:
	render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	set_process(on)


func _process(delta: float) -> void:
	_time += delta
	if _time > _length():
		_time = 0.0
		_which = (_which + 1) % FILMS.size()
	_page.queue_redraw()


## A film and a moment of it, for a picture or a check.
func show_at(which: int, seconds: float) -> void:
	_which = which
	_time = seconds
	_page.queue_redraw()


func title() -> String:
	return Content.t("film_%s_0" % FILMS[_which][0])


func _length() -> float:
	var sum := 0.0
	for seconds: float in FILMS[_which][1]:
		sum += seconds
	return sum


func _draw_page() -> void:
	var scenes: Array = FILMS[_which][1]
	var at := _time
	var scene := 0
	while scene < scenes.size() - 1 and at >= scenes[scene]:
		at -= scenes[scene]
		scene += 1
	var share := clampf(at / scenes[scene], 0.0, 1.0)
	var called: String = FILMS[_which][0]
	if scene == 0:
		_title(called, share)
	else:
		match called:
			"cat":
				_cat(scene, share)
			"tram":
				_tram(scene, share)
			"moons":
				_moons(scene, share)
		_words(Content.t("film_%s_%d" % [called, scene]))
	# (In and out of each scene through the dark; a scratch or two, as on any old print.)
	var dark := 1.0 - minf(1.0, minf(share, 1.0 - share) * float(scenes[scene]) * 1.6)
	_page.draw_rect(Rect2(Vector2.ZERO, SIZE), Color(0, 0, 0, dark))
	var frame := int(_time * 12.0)
	if frame % 5 == 0:
		var x := float(hash(frame) % SIZE.x)
		_page.draw_line(Vector2(x, 0), Vector2(x + 2, SIZE.y), Color(1, 1, 1, 0.10), 1.0)


func _title(called: String, share: float) -> void:
	_page.draw_rect(Rect2(Vector2.ZERO, SIZE), INK)
	_page.draw_rect(Rect2(14, 14, SIZE.x - 28, SIZE.y - 28), PAPER, false, 1.5)
	_page.draw_rect(Rect2(19, 19, SIZE.x - 38, SIZE.y - 38), Color(PAPER, 0.4), false, 1.0)
	var font := ThemeDB.fallback_font
	_page.draw_string(font, Vector2(24, 92), Content.t("film_%s_0" % called), HORIZONTAL_ALIGNMENT_CENTER, SIZE.x - 48, 24, PAPER)
	_page.draw_string(font, Vector2(24, 122), Content.t("film_by"), HORIZONTAL_ALIGNMENT_CENTER, SIZE.x - 48, 11, Color(PAPER, 0.75))
	_page.draw_circle(Vector2(SIZE.x * 0.5, 50), 5.0 + 1.5 * sin(share * 18.0), Color("d8a24a"))


func _words(said: String) -> void:
	var font := ThemeDB.fallback_font
	_page.draw_string_outline(font, Vector2(16, SIZE.y - 12), said, HORIZONTAL_ALIGNMENT_CENTER, SIZE.x - 32, 13, 4, Color(0, 0, 0, 0.8))
	_page.draw_string(font, Vector2(16, SIZE.y - 12), said, HORIZONTAL_ALIGNMENT_CENTER, SIZE.x - 32, 13, PAPER)


func _sky(top: Color, bottom: Color, stars := 0) -> void:
	_page.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(SIZE.x, 0), Vector2(SIZE), Vector2(0, SIZE.y)]), PackedColorArray([top, top, bottom, bottom]))
	for n in stars:
		var at := Vector2(hash(n * 7) % SIZE.x, hash(n * 13) % 110)
		_page.draw_circle(at, 0.7 + (n % 3) * 0.35, Color(1, 1, 1, 0.45 + 0.4 * sin(_time * 2.0 + n)))


func _sea(level: float, color: Color) -> void:
	for row in 4:
		var points := PackedVector2Array()
		for k in 25:
			points.append(Vector2(k * 16.0, level + row * 14.0 + 3.0 * sin(k * 0.9 + _time * (1.4 - row * 0.2) + row)))
		points.append(Vector2(SIZE.x, SIZE.y))
		points.append(Vector2(0, SIZE.y))
		_page.draw_colored_polygon(points, color.darkened(row * 0.14))


## A cat of a few strokes, walking when `steps` moves, looking the way `way` says.
func _a_cat(at: Vector2, size: float, way: float, steps: float) -> void:
	var body := PackedVector2Array()
	for k in 18:
		var turn := TAU * k / 18.0
		body.append(at + Vector2(cos(turn) * 13.0, sin(turn) * 6.5 - 10.0) * size)
	_page.draw_colored_polygon(body, INK)
	for leg in 4:
		var x := (-9.0 + leg * 6.0) * size
		_page.draw_line(at + Vector2(x, -7.0 * size), at + Vector2(x + sin(steps + leg * PI * 0.75) * 3.0 * size, 0), INK, 2.6 * size)
	var head := at + Vector2(way * 14.0, -17.0) * size
	_page.draw_circle(head, 5.6 * size, INK)
	for ear: float in [-1.0, 1.0]:
		_page.draw_colored_polygon(PackedVector2Array([head + Vector2(ear * 5.0, -2.0) * size, head + Vector2(ear * 4.4, -9.5) * size, head + Vector2(ear * 0.8, -5.0) * size]), INK)
	for eye: float in [-1.0, 1.0]:
		_page.draw_circle(head + Vector2(way * 1.5 + eye * 2.1, -0.6) * size, 0.95 * size, Color("ffd76a"))
	var tail := PackedVector2Array()
	for k in 9:
		tail.append(at + Vector2(-way * (12.0 + k * 1.6), -12.0 - k * 2.4 + 2.2 * sin(k * 0.8 + _time * 3.0)) * size)
	_page.draw_polyline(tail, INK, 2.4 * size, true)


func _lighthouse(at: Vector2, size: float, lit: bool) -> void:
	if lit:
		var turn := _time * 1.1
		for side: float in [0.0, PI]:
			var way := Vector2(cos(turn + side), 0.16 * sin(turn + side))
			var lamp := at + Vector2(0, -92) * size
			_page.draw_colored_polygon(PackedVector2Array([lamp, lamp + way * 420.0 + Vector2(0, -34), lamp + way * 420.0 + Vector2(0, 34)]), Color(1.0, 0.92, 0.62, 0.10 + 0.22 * absf(way.x)))
	_page.draw_colored_polygon(PackedVector2Array([at + Vector2(-14, 0) * size, at + Vector2(14, 0) * size, at + Vector2(8, -82) * size, at + Vector2(-8, -82) * size]), Color("d9d2c4"))
	for band in 2:
		var y := -18.0 - band * 34.0
		_page.draw_colored_polygon(PackedVector2Array([at + Vector2(-13.0 - y * -0.07, y) * size, at + Vector2(13.0 + y * 0.07, y) * size, at + Vector2(12.0 + y * 0.07, y - 15.0) * size, at + Vector2(-12.0 - y * 0.07, y - 15.0) * size]), Color("a83a32"))
	_page.draw_rect(Rect2(at + Vector2(-6, -98) * size, Vector2(12, 15) * size), Color("ffe08a") if lit else Color("3a3f4a"))
	_page.draw_colored_polygon(PackedVector2Array([at + Vector2(-9, -98) * size, at + Vector2(9, -98) * size, at + Vector2(0, -108) * size]), Color("2a2f3a"))


func _boat(at: Vector2, size: float) -> void:
	_page.draw_colored_polygon(PackedVector2Array([at + Vector2(-22, -8) * size, at + Vector2(24, -8) * size, at + Vector2(15, 4) * size, at + Vector2(-16, 4) * size]), Color("6b3a2a"))
	_page.draw_line(at + Vector2(0, -8) * size, at + Vector2(0, -44) * size, Color("2a1d16"), 2.0 * size)
	_page.draw_colored_polygon(PackedVector2Array([at + Vector2(2, -42) * size, at + Vector2(20, -13) * size, at + Vector2(2, -13) * size]), PAPER)


## The keeper's cat lights the lamp the night the keeper is ill.
func _cat(scene: int, share: float) -> void:
	match scene:
		1:
			_sky(NIGHT, Color("2c4364"), 40)
			_sea(128, Color("1f3a55"))
			_page.draw_circle(Vector2(300, 150), 60, Color("20242c"))
			_lighthouse(Vector2(300, 118), 1.0, false)
			_boat(Vector2(lerpf(-20, 110, share), 138 + 3.0 * sin(_time * 1.7)), 0.9)
		2:
			_page.draw_rect(Rect2(Vector2.ZERO, SIZE), Color("3a2c26"))
			for k in 9:
				_page.draw_rect(Rect2(20 + k * 42, 160 - k * 16, 46, 60), Color("55423a").darkened(k * 0.03))
			_a_cat(Vector2(lerpf(30, 350, share), 160 - floorf(lerpf(30, 350, share) / 42.0 - 0.4) * 16.0), 1.0, 1.0, _time * 11.0)
			_page.draw_circle(Vector2(332, 26), 16, Color(1.0, 0.95, 0.8, 0.25))
		3:
			_page.draw_rect(Rect2(Vector2.ZERO, SIZE), Color("1b2130"))
			var lit := share > 0.55
			_page.draw_circle(Vector2(190, 84), 58.0 if lit else 30.0, Color(1.0, 0.86, 0.45, 0.28 if lit else 0.0))
			_page.draw_circle(Vector2(190, 84), 26.0, Color("ffe9a6") if lit else Color("566070"))
			_page.draw_rect(Rect2(170, 110, 40, 60), Color("3c465a"))
			_a_cat(Vector2(lerpf(60, 140, minf(1.0, share * 2.2)), 170), 1.7, 1.0, _time * 8.0 if share < 0.45 else 0.0)
		_:
			_sky(Color("f0a86a"), Color("f7dba0"))
			_page.draw_circle(Vector2(90, 122 - share * 30.0), 20, Color("fff0c0"))
			_sea(128, Color("4f7f8c"))
			_page.draw_circle(Vector2(300, 150), 60, Color("3a3a36"))
			_lighthouse(Vector2(300, 118), 1.0, true)
			_boat(Vector2(lerpf(150, 220, share), 140), 0.9)
			_a_cat(Vector2(262, 112), 0.6, -1.0, 0.0)


func _tram_car(at: Vector2, lit: Color) -> void:
	_page.draw_rect(Rect2(at + Vector2(-62, -46), Vector2(124, 40)), Color("2f6f6a"))
	_page.draw_rect(Rect2(at + Vector2(-62, -22), Vector2(124, 4)), PAPER)
	_page.draw_rect(Rect2(at + Vector2(-66, -51), Vector2(132, 6)), Color("214c49"))
	for k in 5:
		_page.draw_rect(Rect2(at + Vector2(-56 + k * 23, -41), Vector2(18, 16)), lit)
	for x: float in [-40.0, -24.0, 24.0, 40.0]:
		_page.draw_circle(at + Vector2(x, -4), 6, INK)
		_page.draw_line(at + Vector2(x, -4), at + Vector2(x, -4) + Vector2(cos(_time * 7.0), sin(_time * 7.0)) * 5.0, Color("7a8088"), 1.5)
	_page.draw_line(at + Vector2(0, -51), at + Vector2(14, -78), INK, 2.0)


func _town(moved: float, color: Color, seed_of: int, windows: float) -> void:
	for k in 14:
		var number := k + int(moved / 38.0)
		var x := k * 38.0 - fmod(moved, 38.0) - 20.0
		var tall := 40.0 + float(hash(number * 31 + seed_of) % 62)
		_page.draw_rect(Rect2(x, 150.0 - tall, 36.0, tall + 10.0), color)
		for n in int(tall / 14.0):
			for m in 2:
				if hash([number, n, m]) % 3 == 0:
					_page.draw_rect(Rect2(x + 7 + m * 14, 154.0 - tall + n * 13, 6, 7), Color(1.0, 0.85, 0.5, windows))


## The last tram goes past its last stop.
func _tram(scene: int, share: float) -> void:
	match scene:
		1:
			_sky(Color("2b2a4a"), Color("c4685a"))
			_town(_time * 12.0, Color("3a3350"), 1, 0.5)
			_town(_time * 34.0, Color("26223a"), 5, 0.8)
			_page.draw_rect(Rect2(0, 154, SIZE.x, 40), Color("1d1a28"))
			_tram_car(Vector2(190 + 4.0 * sin(_time), 160), Color("ffd98a"))
		2:
			_page.draw_rect(Rect2(Vector2.ZERO, SIZE), Color("57463a"))
			for k in 3:
				_page.draw_rect(Rect2(20 + k * 122, 24, 100, 74), Color("2b2a4a"))
				for n in 4:
					_page.draw_circle(Vector2(20 + k * 122 + fposmod(n * 37.0 - _time * 60.0, 100.0), 78 - n * 9), 2.4, Color("ffd98a"))
			_page.draw_rect(Rect2(0, 128, SIZE.x, 64), Color("7a3a34"))
			_page.draw_circle(Vector2(196, 92), 15, Color("c98f68"))
			_page.draw_rect(Rect2(176, 106, 40, 50), Color("35506e"))
			_page.draw_rect(Rect2(176, 74, 40, 9), INK)
			_page.draw_rect(Rect2(182, 62, 28, 14), INK)
			_page.draw_rect(Rect2(224, 128, 26, 20), Color("8c6a3a"))
			for eye: float in [-5.0, 5.0]:
				_page.draw_line(Vector2(196 + eye - 2, 92), Vector2(196 + eye + 2, 92), INK, 1.5 if share < 0.6 else 3.0)
		3:
			_sky(NIGHT, Color("31506c"), 50)
			_sea(134, Color("28506a"))
			_page.draw_circle(Vector2(70, 44), 15, PAPER)
			for k in 12:
				_page.draw_line(Vector2(70 + sin(_time * 2.0 + k) * 9.0 - 8, 134 + k * 5), Vector2(70 + sin(_time * 2.0 + k) * 9.0 + 12, 134 + k * 5), Color(PAPER, 0.35), 1.4)
			_tram_car(Vector2(lerpf(-70, 300, share), 146 + 2.0 * sin(_time * 1.6)), Color("ffe6a8"))
		_:
			_sky(Color("8fc4cf"), Color("f7e3b8"))
			_sea(140, Color("4fa0a4"))
			_page.draw_colored_polygon(PackedVector2Array([Vector2(210, 156), Vector2(400, 128), Vector2(400, 200), Vector2(180, 200)]), Color("e6cf98"))
			_tram_car(Vector2(290, 146), PAPER)
			for k in 3:
				_page.draw_arc(Vector2(60 + k * 34 + share * 40.0, 40 + k * 9), 8, PI * 1.1, PI * 1.9, 8, INK, 1.6)


func _somebody(at: Vector2, size: float) -> void:
	_page.draw_rect(Rect2(at + Vector2(-7, -24) * size, Vector2(14, 18) * size), Color("e8e4da"))
	_page.draw_circle(at + Vector2(0, -31) * size, 9.0 * size, Color("e8e4da"))
	_page.draw_circle(at + Vector2(1.5, -31) * size, 6.2 * size, Color("d08a3c"))
	for x: float in [-4.0, 4.0]:
		_page.draw_line(at + Vector2(x, -7) * size, at + Vector2(x, 0) * size, Color("c9c4b8"), 5.0 * size)


## Somebody fishes off the smaller of two moons.
func _moons(scene: int, share: float) -> void:
	_sky(Color("0b0d1c"), Color("2a1f45"), 60)
	_page.draw_circle(Vector2(320, 44), 26, Color("d9a86a"))
	_page.draw_circle(Vector2(312, 38), 5, Color("b98a52"))
	match scene:
		1:
			_page.draw_circle(Vector2(150, 260), 130, Color("b9b4c6"))
			_page.draw_circle(Vector2(110, 160), 12, Color("a19cb0"))
			_page.draw_circle(Vector2(196, 176), 8, Color("a19cb0"))
			_somebody(Vector2(lerpf(60, 160, share), 132 + absf(sin(share * 14.0)) * -14.0), 0.9)
		2, 3:
			_page.draw_circle(Vector2(80, 270), 140, Color("b9b4c6"))
			_somebody(Vector2(120, 136), 1.1)
			var bite := 6.0 * sin(_time * 9.0) if scene == 3 else 0.0
			var tip := Vector2(196, 84 + bite)
			_page.draw_line(Vector2(126, 116), tip, Color("caa46a"), 2.4)
			var hook := Vector2(210, lerpf(150, 168, share) if scene == 2 else lerpf(168, 92, smoothstep(0.35, 1.0, share)))
			_page.draw_line(tip, hook, Color(1, 1, 1, 0.6), 1.0)
			if scene == 3:
				_star(hook + Vector2(0, 8), 12.0 + 2.0 * sin(_time * 6.0))
		_:
			_page.draw_circle(Vector2(192, 300), 150, Color("b9b4c6"))
			_somebody(Vector2(170, 152), 1.0)
			var up := lerpf(130, 34, smoothstep(0.1, 0.9, share))
			_star(Vector2(214, up), 13.0)
			_page.draw_circle(Vector2(214, up), 34.0, Color(1.0, 0.9, 0.55, 0.12))


func _star(at: Vector2, size: float) -> void:
	var points := PackedVector2Array()
	for k in 10:
		points.append(at + Vector2.UP.rotated(k * PI / 5.0 + 0.2 * sin(_time)) * size * (1.0 if k % 2 == 0 else 0.45))
	_page.draw_colored_polygon(points, Color("ffe07a"))
