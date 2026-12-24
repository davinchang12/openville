extends "res://core/phone_app.gd"
## Work, on the phone: what you are in the middle of, who has something for you and where
## they wait, deliveries, and what is done, with its medal and the way to do it again.

const MEDALS := {"gold": Color("ffcf4d"), "silver": Color("d6dde2"), "bronze": Color("d9925a"), "": Color("5a656d")}
const Places := preload("res://core/places.gd")

## The one done before whose page is open under its line.
var _picked := ""


func listen() -> void:
	phone.jobs.changed.connect(refresh)
	if system("missions"):
		system("missions").changed.connect(refresh)


func fill() -> void:
	var missions := system("missions")
	if missions and missions.run:
		_under_way(missions)
		return
	if not phone.jobs.active.is_empty():
		_delivery()
		return
	if missions:
		_offered(missions)
	note(Content.t("job_offers"))
	for i in phone.jobs.offers.size():
		var offer := _job_card(phone.jobs.offers[i], Style.CARD)
		offer.pressed.connect(phone.jobs.accept.bind(i))
		_list.add_child(offer)
	if missions:
		_done(missions)


func _under_way(missions: Node) -> void:
	var run: Node = missions.run
	note(Content.t("work_now"))
	words(Content.words(run.def["title"]), Style.TEXT, 20)
	if run.task != "":
		words(run.task)
	for extra: Dictionary in run.def.get("extras", []):
		words("·  " + missions.extra_words(extra), Style.MUTED, 13)
	pills([[Content.t("job_show"), show_way.bind(Vector3.INF), true], [Content.t("mission_leave"), missions.leave]])


func _offered(missions: Node) -> void:
	var offered: Array = missions.offered()
	if offered.is_empty():
		return
	note(Content.t("work_people"))
	for def: Dictionary in offered:
		var giver: Dictionary = Content.people.get(def["giver"], {})
		var name_ := Content.display_name(giver)
		match String(def.get("starts", "giver")):
			"phone":
				row(&"giver_BOARD", name_, Content.t("work_take"), GameState.format_money(int(def.get("pay", 0))), Style.MONEY, missions.start.bind(def["id"]))
			"board":
				row(&"giver_BOARD", Content.words(def["title"]), Content.t("work_board"), "", Style.MONEY, func() -> void: show_way(Places.find(world, {"home": "front"}).origin))
			_:
				var hours: Array = missions.hours_of(def)
				var place := phone.name_of(Places.find(world, def.get("at", giver["at"])).origin) as String
				var about := place if missions.in_hours(hours) else Content.t("work_from", [place, "%d:00" % int(hours[0])])
				row(StringName("giver_" + String(giver.get("letter", ""))), name_, about, "", Style.MONEY, func() -> void: show_way(Places.find(world, def.get("at", giver["at"])).origin))


func _done(missions: Node) -> void:
	var done: Array = missions.all().filter(func(def: Dictionary) -> bool: return missions.done.has(def["id"]))
	if done.is_empty():
		return
	note(Content.t("work_done"))
	done.reverse()
	for def: Dictionary in done:
		var medal: String = missions.done[def["id"]]
		var line := row(&"", Content.words(def["title"]), Content.t("medal_" + medal) if medal != "" else Content.t("work_let_go"), "", Style.MONEY, func() -> void:
			_picked = "" if _picked == def["id"] else def["id"]
			refresh())
		line.draw.connect(func() -> void:
			var at := Vector2(line.size.x - 28, 32)
			line.draw_circle(at, 11.0, MEDALS[medal].darkened(0.25), true, -1.0, true)
			line.draw_circle(at, 8.5, MEDALS[medal], true, -1.0, true))
		if _picked == def["id"]:
			for extra: Dictionary in def.get("extras", []):
				words("·  " + missions.extra_words(extra), Style.MUTED, 13)
			pills([[Content.t("work_again"), missions.start.bind(def["id"], true), true]])


# --- Deliveries -------------------------------------------------------------------------

func _delivery() -> void:
	var job: Dictionary = phone.jobs.active
	note(Content.t("job_active"))
	var card := _job_card(job, Style.CARD_LIT)
	card.pressed.connect(show_way.bind(Vector3.INF))
	_list.add_child(card)
	words(Content.t("job_go_drop") if GameState.carrying_job else Content.t("job_go_pickup", [job["from"]]))
	pills([[Content.t("job_show"), show_way.bind(Vector3.INF), true], [Content.t("job_cancel"), phone.jobs.cancel]])


## A job: from where to where, down a dotted line, and what it pays. All of it is a button.
func _job_card(job: Dictionary, color: Color) -> Button:
	var card := Button.new()
	card.custom_minimum_size.y = 92
	card.focus_mode = Control.FOCUS_NONE
	Style.faces(card, color, 20)
	card.draw.connect(func() -> void:
		Icons.draw(card, &"parcel", Vector2(26, 27), 0.95)
		for k in 3:
			card.draw_circle(Vector2(26, 41.0 + k * 5.5), 1.5, Color(Style.MUTED, 0.7), true, -1.0, true)
		Icons.draw(card, &"goal_far", Vector2(26, 65), 1.05))
	var pay := Style.label(GameState.format_money(int(job["reward"])), 20, Style.MONEY, true)
	var far := Style.label(Style.distance(float(job.get("distance", 0.0))), 13, Style.MUTED)
	for side: Array in [[pay, 13.0], [far, 55.0]]:
		var label: Label = side[0]
		label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		label.offset_right = -16
		label.offset_top = side[1]
		card.add_child(label)
	for line: Array in [[job["from"], 16.0, Color(Style.TEXT, 0.8), false], [job["to"], 54.0, Style.TEXT, true]]:
		var label := Style.label(String(line[0]), 15, line[2], line[3])
		label.set_anchors_preset(Control.PRESET_TOP_WIDE)
		label.offset_left = 48
		label.offset_right = -80
		label.offset_top = line[1]
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		card.add_child(label)
	return card
