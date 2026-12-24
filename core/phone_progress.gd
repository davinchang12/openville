extends "res://core/phone_app.gd"
## How far you have come (core/completion.gd): the whole of it as a ring, and a line with a
## bar for everything there is to finish.

const Completion := preload("res://core/completion.gd")


func listen() -> void:
	for system_name: String in world.systems:
		if world.systems[system_name].has_method("tally") and world.systems[system_name].has_signal("changed"):
			world.systems[system_name].changed.connect(refresh)


func fill() -> void:
	var sum := system("completion")
	var share: float = sum.share()
	var ring := Control.new()
	ring.custom_minimum_size.y = 132
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.draw.connect(func() -> void:
		var middle := Vector2(ring.size.x * 0.5, 64)
		ring.draw_arc(middle, 50.0, 0.0, TAU, 64, Style.CARD, 11.0, true)
		if share > 0.004:
			ring.draw_arc(middle, 50.0, -PI * 0.5, -PI * 0.5 + TAU * share, 64, Style.WORK, 11.0, true)
		ring.draw_string(Style.font(true), middle + Vector2(-50, 11), "%d%%" % sum.percent(), HORIZONTAL_ALIGNMENT_CENTER, 100, 30, Style.TEXT))
	_list.add_child(ring)
	for line: Dictionary in sum.lines():
		var part := clampf(float(line["done"]) / float(line["of"]), 0.0, 1.0)
		var made := row(line["sign"], Completion.title(line), "", Completion.amount(line), Style.WORK if part >= 1.0 else Style.TEXT)
		made.draw.connect(func() -> void:
			var from := Vector2(52, 42)
			var wide := made.size.x - 66.0 - 58.0
			made.draw_style_box(Style.panel(Color(0, 0, 0, 0.35), 3), Rect2(from, Vector2(wide, 6)))
			if part > 0.0:
				made.draw_style_box(Style.panel(Style.WORK, 3), Rect2(from, Vector2(maxf(6.0, wide * part), 6))))
