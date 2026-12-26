extends RefCounted
## What has happened to the asphalt of a street, seen from above: WIDE by LONG metres of it that
## repeat without a seam, drawn once at the start. Patches where it was dug up, the long cut of
## a pipe, cracks sealed with tar, cracks nobody sealed, oil, gum and the lids of manholes. The
## shader of the roads (core/road.gdshader) reads all of that in one go, where working it out
## for each pixel took longer the more there was of it.
##
## A road in the country has a sheet of its own, laid along it with its middle on the road's:
## nothing runs under it, so there are no lids and no trenches, and few have ever mended it.
##
## Red is how pale the asphalt is there (a half: as it always is), green how far paint on it is
## worn off, blue how high it lies (water stands where that is low).

const WIDE := 12.0
const LONG := 24.0
const Leaves := preload("res://core/leaves.gd")
const SIZE := Vector2i(512, 1024)
const PER_METRE := 512.0 / 12.0
## Where the lids lie (m): in the middle of a lane, one on either side.
const LIDS: Array[Vector2] = [Vector2(3.1, 6.2), Vector2(9.0, 18.6)]
const LID := 0.38

const TAR := Color(0.07, 0.95, 0.44)
const CRACK := Color(0.16, 0.8, 0.42)

var _sheet: Image
var _pen: Image
var _dice := RandomNumberGenerator.new()


## `marks`: wide soft marks that repeat, of any size, one channel.
func draw(marks: Image, country := false) -> Image:
	_dice.seed = 2203 if country else 1187
	# (How high it lies is wide and soft, and only water shows it. How pale it is runs along the street,
	# as wheels and rain do, and no more than one sees of that.)
	var pale: Image = marks.duplicate()
	pale.resize(marks.get_width(), marks.get_height() / 10, Image.INTERPOLATE_BILINEAR)
	pale.resize(marks.get_width(), marks.get_height(), Image.INTERPOLATE_BILINEAR)
	pale.adjust_bcs(1.0, 0.2, 1.0)
	_sheet = Leaves.three(pale, marks, marks)
	_sheet.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_BILINEAR)
	_sheet.convert(Image.FORMAT_RGBA8)
	_pen = Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	_stains()
	if country:
		_resurfaced()
		_cracks()
	else:
		_mended()
		_seams()
		_cracks()
		_lids()
	_sheet.convert(Image.FORMAT_RGB8)
	return _sheet


## A piece of it another color, by the alpha of that.
func _lay(at: Vector2, size: Vector2, color: Color) -> void:
	var whole := Vector2i((size * PER_METRE).round()).clamp(Vector2i.ONE, SIZE)
	_pen.fill_rect(Rect2i(Vector2i.ZERO, whole), color)
	_stamp(_pen, whole, at)


## What runs out over one edge comes in at the other.
func _stamp(what: Image, whole: Vector2i, at: Vector2) -> void:
	var from := Vector2i(at.posmodv(Vector2(WIDE, LONG)) * PER_METRE)
	for x: int in [0, SIZE.x]:
		for y: int in [0, SIZE.y]:
			var to := from - Vector2i(x, y)
			if to.x + whole.x > 0 and to.y + whole.y > 0:
				_sheet.blend_rect(what, Rect2i(Vector2i.ZERO, whole), to)


## Oil where engines stood, and dust.
func _stains() -> void:
	for k in 7:
		var pale := k % 3 == 2
		# (Drawn small and drawn out: nobody can tell.)
		var spot := Image.create(12, 12, false, Image.FORMAT_RGBA8)
		for y in 12:
			for x in 12:
				var off := Vector2(x - 5.5, y - 5.5).length() / 5.5
				spot.set_pixel(x, y, Color(0.86 if pale else 0.08, 0.6, 0.5, (0.35 if pale else 0.55) * pow(maxf(0.0, 1.0 - off * off), 2.0)))
		var wide := ceili(_dice.randf_range(0.5, 1.9) * PER_METRE)
		spot.resize(wide, wide, Image.INTERPOLATE_CUBIC)
		for again in 4:
			_stamp(spot, spot.get_size(), _anywhere())


func _anywhere() -> Vector2:
	return Vector2(_dice.randf() * WIDE, _dice.randf() * LONG)


## Dug up and mended: squares and long strips, most of them newer and darker, some older and
## bleached, with the tar round them that sealed them; and the cut of a pipe all along.
func _mended() -> void:
	_lay(Vector2(6.9, 0), Vector2(0.62, LONG), Color(0.27, 0.72, 0.47, 0.7))
	for x: float in [6.88, 7.5]:
		_lay(Vector2(x, 0), Vector2(0.04, LONG), Color(TAR, 0.75))
	_lay(Vector2(0, 14.6), Vector2(WIDE, 0.55), Color(0.72, 0.8, 0.5, 0.65))
	for y: float in [14.58, 15.14]:
		_lay(Vector2(0, y), Vector2(WIDE, 0.045), Color(TAR, 0.7))
	for k in 11:
		var size := Vector2(_dice.randf_range(0.8, 2.7), _dice.randf_range(1.4, 5.5))
		if k % 4 == 3:
			size = Vector2(_dice.randf_range(2.4, 4.0), _dice.randf_range(0.8, 1.4))
		var tone := _dice.randf_range(0.7, 0.8) if k % 3 == 0 else _dice.randf_range(0.14, 0.32)
		_framed(_anywhere(), size, Color(tone, 0.78, _dice.randf_range(0.4, 0.6), _dice.randf_range(0.7, 0.92)), _dice.randf_range(0.45, 0.95))


## Out of town: a lane laid anew for a few metres, an edge that had broken away, and the joint
## down the middle. (Clear of both ends: there the shader turns the sheet round.)
func _resurfaced() -> void:
	_framed(Vector2(6.1, 3.4), Vector2(4.2, 8.6), Color(0.33, 0.7, 0.52, 0.6), 0.5)
	_framed(Vector2(1.7, 15.2), Vector2(1.5, 6.1), Color(0.68, 0.78, 0.48, 0.5), 0.45)
	_lay(Vector2(5.98, 0), Vector2(0.04, LONG), Color(CRACK, 0.7))


## A square of it with a line of tar round it.
func _framed(at: Vector2, size: Vector2, color: Color, line: float) -> void:
	_lay(at, size, color)
	for far: float in [0.0, 1.0]:
		_lay(at + Vector2(size.x * far, 0), Vector2(0.05, size.y), Color(TAR, line))
		_lay(at + Vector2(0, size.y * far), Vector2(size.x, 0.05), Color(TAR, line))


## Where one strip of asphalt was laid against the next, and where a day's work ended.
func _seams() -> void:
	for x: float in [3.95, 8.05]:
		_lay(Vector2(x, 0), Vector2(0.03, LONG), Color(CRACK, 0.75))
	_lay(Vector2(0, 21.7), Vector2(WIDE, 0.035), Color(CRACK, 0.8))


## Long ones that wander, sealed with a band of tar that has worn thin in places, and nets of fine
## ones where nobody came: each begins and ends in nothing.
func _cracks() -> void:
	for k in 14:
		var heading := (0.0 if k % 3 == 0 else PI * 0.5) + _dice.randf_range(-0.5, 0.5)
		_wander(_anywhere(), heading, _dice.randf_range(1.8, 6.5), 3, TAR, 0.16, 0.8)
	for k in 6:
		var middle := _anywhere()
		for n in 16:
			_wander(middle + Vector2(_dice.randfn(0.0, 0.55), _dice.randfn(0.0, 0.9)), _dice.randf() * TAU, _dice.randf_range(0.3, 1.1), 1, CRACK, 0.4, 0.7)
	# Gum, grit and drops.
	for k in 260:
		_dot(_anywhere(), 1 + int(k % 7 == 0), Color(0.2 if k % 3 else 0.8, 0.6, 0.5, 0.7))


## bends: how far it turns at each step (rad, about); strong: how much of it there is at its middle.
func _wander(at: Vector2, heading: float, long: float, wide: int, color: Color, bends: float, strong: float) -> void:
	const STEP := 0.035
	var steps := int(long / STEP)
	var first := heading
	var thin := 1.0
	for k in steps:
		heading += _dice.randfn(0.0, bends) - (heading - first) * 0.05  # (it wanders, and does not curl up)
		at += Vector2.from_angle(heading) * STEP
		thin = clampf(thin + _dice.randfn(0.0, 0.16), 0.25, 1.0)
		_dot(at, maxi(roundi(wide * thin), 1), Color(color, strong * thin * sqrt(sin(PI * (k + 0.5) / steps))))


func _dot(at: Vector2, wide: int, color: Color) -> void:
	_pen.fill_rect(Rect2i(0, 0, wide, wide), color)
	_sheet.blend_rect(_pen, Rect2i(0, 0, wide, wide), Vector2i(at.posmodv(Vector2(WIDE, LONG)) * PER_METRE))


## Iron with studs on it, in a collar of concrete.
func _lids() -> void:
	var wide := ceili(LID * PER_METRE)
	var lid := Image.create(wide * 2, wide * 2, false, Image.FORMAT_RGBA8)
	for y in wide * 2:
		for x in wide * 2:
			var out := Vector2(x + 0.5 - wide, y + 0.5 - wide).length() / wide
			var tone := 0.04 if out > 0.9 or absf(out - 0.74) < 0.05 else (0.34 if (x / 3 + y / 3) % 2 == 0 else 0.13)
			lid.set_pixel(x, y, Color(tone, 1.0, 0.5, 1.0 if out <= 1.0 else 0.0))
	for at in LIDS:
		_framed(at - Vector2.ONE * 0.62, Vector2.ONE * 1.24, Color(0.72, 0.9, 0.5, 0.85), 0.8)
		_stamp(lid, lid.get_size(), at - Vector2.ONE * LID)
