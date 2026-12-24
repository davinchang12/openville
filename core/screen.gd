extends RefCounted
## What the screen in the player's hands is like: how big a finger is on it, and how much
## of its edge is taken by a notch or round corners. In the browser the page knows
## (web/shell.html), elsewhere the system does.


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


## How often the picture is made anew: 60 times a second, half as often on what is held in
## the hand and runs on its battery.
static func pictures_a_second() -> int:
	if OS.has_feature("web"):
		return int(JavaScriptBridge.eval("window.openville ? openville.rate : 60", true))
	return 30 if OS.has_feature("mobile") else 60


## Tells the page that the game can be seen, so that it takes its curtain away.
static func first_picture() -> void:
	if not OS.has_feature("web"):
		return
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	JavaScriptBridge.eval("window.openville && openville.ready()", true)
