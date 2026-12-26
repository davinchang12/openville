extends RefCounted
## What the screen in the player's hands is like: how big a finger is on it, and how much
## of its edge is taken by a notch or round corners. In the browser the page knows
## (web/shell.html), elsewhere the system does.


## A turn of the screen this much too early (s) will do.
const EARLY := 0.004

## How far apart the pictures come for now (s).
static var between := 1.0 / 60.0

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
# a whole thing asks for the turn, and who builds bit by bit says how long that took and looks
# what is left (they go by their process_priority: the city, rooms, shade on the ground).

## What building may take of a picture before the next one waits for another; what a whole thing
## counts for; and how many pictures anyone waits at most.
const FULL := 0.15
const TURN := 0.2
const WAITS := 3

static var _made_in := -1
static var _spent := 0.0
static var _spent_in := -1


## Whoever makes something that takes long (a person, a car, a room, a piece of a station) asks
## first: there is one such thing in a picture, whoever's it is. Asked again in the same
## picture it says no: ask again in the next one, not in your next look round (another who
## looks as often as you would be there first each time).
static func my_turn() -> bool:
	var now := Engine.get_process_frames()
	if now == _made_in:
		return false
	_made_in = now
	spend(between * 1e6 * TURN)
	return true


## So long (µs) went into building in this picture.
static func spend(time: float) -> void:
	_spent = spent() + time
	_spent_in = Engine.get_process_frames()


static func spent() -> float:
	return _spent if _spent_in == Engine.get_process_frames() else 0.0


## Is there room for more building in this picture? `waited`: how many went by without.
static func has_room(waited: int) -> bool:
	return waited >= WAITS or spent() < between * 1e6 * FULL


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
		return between
	Engine.max_fps = most
	var screen := DisplayServer.screen_get_refresh_rate()
	between = maxf(1.0 / most, 1.0 / (screen if screen > 0.0 else 60.0))
	return between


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
