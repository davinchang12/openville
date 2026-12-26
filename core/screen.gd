extends RefCounted
## What the screen in the player's hands is like: how big a finger is on it, and how much
## of its edge is taken by a notch or round corners. In the browser the page knows
## (web/shell.html), elsewhere the system does.


## A turn of the screen this much too early (s) will do.
const EARLY := 0.004

## How far apart the pictures come for now (s).
static var between := 1.0 / 60.0

## How many steps the game takes in a second: a picture shows no more than the last of those
## since the one before it, so where there are half as many pictures half as many steps will do.
## (tests/parts/steps.gd: what is driven and who walks and jumps end up where they did.) But a
## picture that comes half a step late shows it, so that is only for a device that cannot keep
## up with sixty: StepJudge.
const STEPS := 60
const STEPS_HALVED := 30
static var steps := STEPS
static var _step_judge := StepJudge.new()
## The engine evens out how many steps come to a picture by how many came to each of the last so many.
## Right after a change that is by the old number, and one picture would show half as much time as it
## should and another twice that: until they are over it does without.
const EVENED_BY := 12
static var _uneven := 0  # pictures until then


## Whether this device takes half as many steps, by nothing but how long pictures took while
## somebody played, so it can be checked without any. Everybody starts with all of them. Soon
## down, seldom back: the second time down is for good, until the game is started again.
class StepJudge:
	## Down when so great a share of the pictures there should be in the last SPELL seconds of play
	## came late (LATE)...
	const TOO_MANY := 0.2
	const SPELL := 10.0
	## ...and back after so long (s) with next to none. (Not by the line it went down at: with half
	## the steps fewer are late because of that.)
	const FEW := 0.01
	const PROVES := 90.0
	## So often down, and it stays there.
	const MOST_FALLS := 2
	## When play begins, or goes on, much is made at once: so long (s) does not count.
	const SETTLE := 5.0
	## Longer than this and it was no picture: the tab was in the background.
	const AWAY := 1.0

	var halved := false
	var _falls := 0
	var _skip := SETTLE
	var _played := 0.0  # s that counted
	var _late: Array[float] = []  # when in those each late one was, of the last SPELL
	var _well_from := 0.0
	var _well_late := 0

	## Something else than play came in between.
	func broken_off() -> void:
		_skip = SETTLE

	## One picture of play that took this long, and how long it should have (s). `quiet`: nothing is
	## going on that a change could spoil. True when `halved` has changed.
	func picture(took: float, should: float, quiet: bool) -> bool:
		if took > AWAY:
			broken_off()
			return false
		if _skip > 0.0:
			_skip -= took
			return false
		_played += took
		if took > should * LATE:
			_late.append(_played)
			_well_late += 1
		while not _late.is_empty() and _late[0] < _played - SPELL:
			_late.pop_front()
		if halved:
			if _well_late > FEW * PROVES / should:
				_well_from = _played
				_well_late = 0
			if _falls >= MOST_FALLS or _played - _well_from < PROVES or not quiet:
				return false
		elif _late.size() <= TOO_MANY * SPELL / should or not quiet:
			return false
		halved = not halved
		_falls += 1 if halved else 0
		_late.clear()
		_well_from = _played
		_well_late = 0
		return true

## Whether whoever is too far off for anyone to tell does less often what they do (cars
## between two pictures, people in every other one): on the steps of core/quality.gd for
## devices that need it.
static var sparing := false


# --- What is in the picture ---------------------------------------------------------------
# (A node's `position` and the like are looked up by name each time they are read, through all
# that the node is; `get_position()` of a typed one is known when the script is read. So in what
# runs for everyone in every picture, here and elsewhere, it is the second.)

## Who is this near the camera (m) counts as seen, and so does all that is less than this far
## (radians) outside the picture: the camera may have turned by the time it is drawn.
const BESIDE := 4.0
const ROUND_IT := 0.35

static var _looked_in := -1
static var _eye := Vector3.ZERO
static var _ahead := Vector3.ZERO
static var _inside := -2.0  # cosine


## Is this one, standing there, well out of the picture? Only asked where there is little to
## spare: elsewhere everyone counts as seen (and has a shadow that may reach into it).
static func misses(who: Node3D) -> bool:
	if not sparing or not who.is_inside_tree():
		return false
	var now := Engine.get_process_frames()
	if now != _looked_in:
		_looked_in = now
		_look_through(who.get_viewport().get_camera_3d())
	var to := who.get_global_position() - _eye
	var far := to.length()
	return far > BESIDE and to.dot(_ahead) < far * _inside


static func _look_through(camera: Camera3D) -> void:
	_inside = -2.0
	if camera == null:
		return
	var view := camera.get_global_transform()
	var size := camera.get_viewport().get_visible_rect().size
	var corner := tan(deg_to_rad(camera.fov) * 0.5) * Vector2(size.aspect(), 1.0).length()
	_eye = view.origin
	_ahead = -view.basis.z.normalized()
	_inside = cos(minf(atan(corner) + ROUND_IT, PI))


# --- One picture's time, shared out -------------------------------------------------------
#
# What is made as you go is made by many (the streets, the people on them, rooms, the railway).
# Each of them does little in a picture; all of them in the same one are a stumble. So who makes
# a whole thing asks for the turn, and who builds bit by bit asks for a share of what is left of
# the picture once everything else in it is done (they go by their process_priority: the city, the
# ground and rooms, shade), and says how long it took. So nothing is built where it would make a
# picture late, and more in one that is short or late as it is.

## What building may take of a picture before the next one waits for another; what a whole thing
## counts for; and how many pictures anyone waits at most.
const FULL := 0.15
const TURN := 0.2
const WAITS := 3
## So much of the time between two pictures may be filled: what else comes in it, nobody knows. For
## what is missing right in front of you it is a little more.
const FILLED := 0.8
const FILLED_IN_FRONT := 0.85
## A picture that is late waits for the screen's next one, a sixtieth of a second later: so much of
## that (µs) may be filled as well, for nobody sees it. (Not all: past that it is later still.)
const LATER := 5000.0
## But that is for one that is late by itself. Where they take this many times as long as they should,
## on average over the last ten or so, each makes the next one longer, and has to be got out of.
const LATE_ON_AVERAGE := 1.05
## No more than so much of it counts as drawing: some devices wait for the screen in there.
const DRAWN := 0.2
## A picture that came after this many times as long as it should: the one before it was late, and
## this one has that to make up for already.
const LATE := 1.25

static var _begun := 0  # µs: when this picture was
static var _begun_in := -1
static var _took := 0  # µs: from the one before it to this one
static var _is_late := false
static var _played_in := -1  # the last picture somebody played in
static var _behind := 1.0  # how many times as long pictures take as they should, on average
static var _built := 0  # µs: when the last of those who build was done with this picture, or was told there is nothing left
static var _drawing := 0  # µs: when that began to be drawn
static var _after := 4000.0  # µs: how long all that comes after that takes, mostly the drawing
static var _others := 0.0  # µs: how long a picture takes without what is made in it, on average

static var _made_in := -1
static var _anyway_in := -1  # the picture somebody last built in who had waited for long enough
static var _spent := 0.0
static var _spent_in := -1


## Whether pictures have to be there by the clock. They have not where one that takes a second counts as
## one that took a sixtieth of it (--fixed-fps): those who run the game like that say so.
static var by_the_clock := true


## From here on it is known when each picture is begun, and how long it is drawn.
static func watch(tree: SceneTree) -> void:
	if tree.physics_frame.is_connected(_on_begun):
		return
	tree.physics_frame.connect(_on_begun)
	tree.process_frame.connect(_on_begun)
	RenderingServer.frame_pre_draw.connect(_on_drawing)
	RenderingServer.frame_post_draw.connect(_on_drawn)


## (By the first of its steps; not every picture has one.)
static func _on_begun() -> void:
	var picture := Engine.get_process_frames()
	if picture == _begun_in:
		return
	var now := Time.get_ticks_usec()
	_took = now - _begun
	_is_late = _took > between * 1e6 * LATE
	_behind = lerpf(_behind, minf(_took / (between * 1e6), 2.0), 0.1)
	_begun = now
	_begun_in = picture
	if _uneven > 0:
		_uneven -= 1
		if _uneven == 0:
			Engine.physics_jitter_fix = ProjectSettings.get_setting("physics/common/physics_jitter_fix")


static func _on_drawing() -> void:
	_drawing = Time.get_ticks_usec()


static func _on_drawn() -> void:
	var done := _drawing + minf(Time.get_ticks_usec() - _drawing, between * 1e6 * DRAWN)
	if _built > _begun:
		_after = lerpf(_after, done - _built, 0.1)
	_others = lerpf(_others, done - _begun - spent(), 0.1)


## So much of this picture (µs) nobody needs, as far as one can tell: until it would be late, or, where
## it is late whatever is done, until it would be later still. Less than nothing: none.
static func left(filled := FILLED) -> float:
	if not by_the_clock:
		return between * 1e6 * filled
	var takes := _after + Time.get_ticks_usec() - _begun
	if takes > between * 1e6 and not _is_late and _behind < LATE_ON_AVERAGE:
		return between * 1e6 + LATER - takes
	return between * 1e6 * filled - takes


## How long whoever builds bit by bit may do so in this picture (µs): what is left of it, but no more
## than `most` of the time between two. Where not even `least` of it is left that is nothing, but after
## WAITS such pictures all they would have had: `waited` is how many went by. (One of them in a
## picture: those who began to wait in the same one would all be done waiting in the same one.)
static func share(most: float, least: float, waited: int, filled := FILLED) -> float:
	_built = Time.get_ticks_usec()
	var free := minf(between * 1e6 * most, left(filled))
	if free >= between * 1e6 * least:
		return free
	return between * 1e6 * least * (mini(waited, WAITS) + 1) if waited >= WAITS and _anyway() else 0.0


static func _anyway() -> bool:
	var now := Engine.get_process_frames()
	if now == _anyway_in or now == _made_in:
		return false
	_anyway_in = now
	return true


## Whoever makes something that takes long (a person, a car, a room, a piece of a station) asks
## first: there is one such thing in a picture, whoever's it is. Asked again in the same
## picture it says no: ask again in the next one, not in your next look round (another who
## looks as often as you would be there first each time). Where pictures are too long for one, or
## this one is late as it is, there is one only after a while without.
static func my_turn() -> bool:
	var now := Engine.get_process_frames()
	if now == _made_in:
		return false
	if by_the_clock and now - _made_in <= WAITS and (_is_late or _others > between * 1e6 * (1.0 - TURN)):
		return false
	_made_in = now
	spend(between * 1e6 * TURN)
	return true


## So long (µs) went into building in this picture.
static func spend(time: float) -> void:
	_spent = spent() + time
	_spent_in = Engine.get_process_frames()
	_built = Time.get_ticks_usec()


static func spent() -> float:
	return _spent if _spent_in == Engine.get_process_frames() else 0.0


## Is there room for more building in this picture? `waited`: how many went by without.
static func has_room(waited: int) -> bool:
	return (spent() < between * 1e6 * FULL and left() > 0.0) or (waited >= WAITS and _anyway())


## Pixels to a dp, the size a finger goes by whatever the screen (160 to an inch).
static func pixels_per_dp() -> float:
	if OS.has_feature("web"):
		return maxf(1.0, DisplayServer.screen_get_scale())
	if OS.has_feature("mobile"):
		return maxf(1.0, DisplayServer.screen_get_dpi() / 160.0)
	return 1.0


## A dp in the units the window's contents are laid out in. (On a laptop or a television
## the hud's own unit is as good as one: it grows with the screen.)
static func dp(window: Window) -> float:
	if not (OS.has_feature("web") or OS.has_feature("mobile")):
		return 1.0
	return pixels_per_dp() / maxf(window.get_final_transform().get_scale().x, 0.01)


## What to stay clear of at each edge (left, top, right, bottom), in the same units.
static func margins(window: Window) -> Vector4:
	var out := Vector4.ZERO
	if OS.has_feature("web"):
		var told := str(JavaScriptBridge.eval("window.openville ? openville.margins() : ''", true)).split_floats(",")
		if told.size() == 4:
			out = Vector4(told[0], told[1], told[2], told[3]) * pixels_per_dp()
	elif OS.has_feature("mobile"):
		var clear := Rect2(DisplayServer.get_display_safe_area())
		var whole := Vector2(window.size)
		out = Vector4(clear.position.x, clear.position.y, whole.x - clear.end.x, whole.y - clear.end.y).max(Vector4.ZERO)
	return out / maxf(window.get_final_transform().get_scale().x, 0.01)


## Pictures a second at most: 60, and half of that on what is held in the hand and runs on
## its battery. (In a browser the page knows which it is.)
static func fastest() -> int:
	if OS.has_feature("web"):
		return int(JavaScriptBridge.eval("window.openville ? openville.fastest : 60", true))
	return 30 if OS.has_feature("mobile") else 60


## About this many pictures a second from here on; returns how far apart they will really
## come (s). In a browser the page sees to it (web/shell.html), never the engine: there it
## waits for the next picture by keeping the page busy until it is due, and sound, touches
## and the browser itself wait with it.
static func pace(most: int) -> float:
	if OS.has_feature("web"):
		Engine.max_fps = 0
		between = apart(most, float(JavaScriptBridge.eval("window.openville ? openville.refresh() : 60", true)))
		JavaScriptBridge.eval("window.openville && (openville.apart = %f)" % (between * 1000.0), true)
		step_by_the_picture()
		return between
	Engine.max_fps = most
	var screen := DisplayServer.screen_get_refresh_rate()
	between = maxf(1.0 / most, 1.0 / (screen if screen > 0.0 else 60.0))
	step_by_the_picture()
	return between


## Somebody plays in this picture (no menu, nothing dark). `quiet`: StepJudge.picture.
static func played(quiet: bool) -> void:
	var picture := Engine.get_process_frames()
	var goes_on := _played_in == picture - 1
	_played_in = picture
	if between * STEPS < 1.5:
		return
	if not goes_on:
		_step_judge.broken_off()
	elif _step_judge.picture(_took / 1e6, between, quiet):
		step_by_the_picture()


## Half as many steps where there are half as many pictures, and even so too many of them late.
static func step_by_the_picture() -> void:
	steps = STEPS_HALVED if between * STEPS >= 1.5 and _step_judge.halved else STEPS
	_step_at(steps)
	if OS.has_feature("web") or OS.has_feature("mobile"):
		# With fewer than 20 pictures a second (15 where 30 are the most) the game goes slower. Were
		# it to catch up, the steps it has to catch up with would themselves cost it more pictures.
		Engine.max_physics_steps_per_frame = 3 if steps == STEPS else 2


static func _step_at(rate: int) -> void:
	if Engine.physics_ticks_per_second != rate:
		Engine.physics_ticks_per_second = rate
		Engine.physics_jitter_fix = 0.0
		_uneven = EVENED_BY + 1


## A page can only make a picture at every turn of the screen, or at every second, third...
## of them: the fewest turns that are not (but for a few ms) more pictures than asked for,
## as seconds. On a screen of 90 a second, 60 comes to 45.
static func apart(most: int, screen: float) -> float:
	var turns := maxi(1, ceili((1.0 / most - EARLY) * screen - 0.01))
	return turns / screen


## Tells the page that the game can be seen, so that it takes its curtain away.
static func first_picture() -> void:
	if not OS.has_feature("web"):
		return
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	JavaScriptBridge.eval("window.openville && openville.ready()", true)
