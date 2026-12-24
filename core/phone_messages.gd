extends "res://core/phone_app.gd"
## What people have written and said, the newest first. Opening it, you have read them.

const SHOWN := 14
const Places := preload("res://core/places.gd")


func listen() -> void:
	system("missions").changed.connect(refresh)


func fill() -> void:
	var missions := system("missions")
	if missions.messages.is_empty():
		words(Content.t("messages_none"), Style.MUTED)
		return
	for k in mini(SHOWN, missions.messages.size()):
		_message(missions, missions.messages[-1 - k])


func _message(missions: Node, one: Dictionary) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", Style.panel(Style.CARD if one["read"] else Style.CARD_LIT, 18, 13))
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list.add_child(card)
	var box: VBoxContainer = phone._column(card, 4)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(head)
	var who := Style.label(Content.display_name(Content.people.get(one["from"], {})), 15, Style.TEXT, true)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.clip_text = true
	who.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(who)
	var days: int = world.day_night.day - int(one["day"])
	var hour := float(one["hour"])
	var when := "%02d:%02d" % [int(hour), int(fmod(hour, 1.0) * 60.0)] if days <= 0 else Content.t("days_ago_one" if days == 1 else "days_ago", [days])
	head.add_child(Style.label(when, 12, Style.MUTED))
	var said := Style.label(Content.words(one["text"]), 14, Color(Style.TEXT, 0.9))
	said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(said)
	one["read"] = true
	var def: Dictionary = Content.missions.get(one["mission"], {})
	if def.is_empty() or missions.run or not missions.open(def):
		return
	match String(def.get("starts", "giver")):
		"phone":
			pills([[Content.t("work_take"), missions.start.bind(def["id"]), true]])
		"board":
			pills([[Content.t("job_show"), func() -> void: show_way(Places.find(world, {"home": "front"}).origin), true]])
		_:
			var at: Dictionary = def.get("at", Content.people[def["giver"]]["at"])
			pills([[Content.t("job_show"), func() -> void: show_way(Places.find(world, at).origin), true]])
