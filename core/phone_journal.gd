extends "res://core/phone_app.gd"
## The journal of animals (core/hunting.gd): every kind there is hereabouts, with a name only
## once you have a picture of it or have brought one down; what may be hunted this month,
## the wind, and how good your best picture is. Behind each, what is known of it.

var _picked := ""


func listen() -> void:
	system("hunting").changed.connect(refresh)


func go_back() -> void:
	if _picked == "":
		super()
	else:
		_picked = ""
		refresh()


func opened() -> void:
	_picked = ""
	super()


func _open_page(id: String) -> void:
	_picked = id
	refresh()


func fill() -> void:
	var hunting: Node = system("hunting")
	var kinds: Dictionary = Content.kinds("animals")
	if _picked != "":
		_page(hunting, kinds[_picked])
		return
	words(hunting.wind_text())
	if hunting.licensed():
		note(Content.t("journal_licence", [hunting.licence - world.day_night.day + 1, hunting.bag.size(), hunting.TAGS]))
	else:
		note(Content.t("journal_no_licence"))
	if not world.landmark("ranger").is_empty():
		pills([[Content.t("journal_way"), func() -> void: show_way(world.landmark("ranger")["pos"])]])
	var known: int = kinds.keys().filter(func(id: String) -> bool: return hunting.book.has(id)).size()
	note(Content.t("journal_known", [known, kinds.size()]))
	for def: Dictionary in kinds.values():
		var page: Dictionary = hunting.book.get(def["id"], {})
		if page.is_empty():
			row(&"", "?", _where(def), "", Style.MUTED)
		else:
			row(&"", Content.display_name(def), _standing(hunting, def), "%d / 5" % hunting.stars(page["photo"]), Style.WORK, _open_page.bind(def["id"]))


## Whether it may be hunted, in a word or two.
func _standing(hunting: Node, def: Dictionary) -> String:
	if def.get("hunt", {}).get("protected", false):
		return Content.t("journal_protected")
	var season: Array = def["hunt"]["season"]
	if int(season[0]) == 1 and int(season[1]) == 12:
		return Content.t("journal_all_year")
	return Content.t("journal_open" if hunting.in_season(def) else "journal_closed", [Content.t("month_%d" % season[0]), Content.t("month_%d" % season[1])])


## Where one is to be looked for: the places it lives, once each.
func _where(def: Dictionary) -> String:
	var places := PackedStringArray()
	for life: Dictionary in def["lives"]:
		var place := Content.t("lives_" + String(life["where"]))
		if not place in places:
			places.append(place)
	return ", ".join(places)


func _page(hunting: Node, def: Dictionary) -> void:
	var page: Dictionary = hunting.book[def["id"]]
	words(Content.display_name(def), Style.TEXT, 22)
	words(Content.words(def["about"]), Style.MUTED, 13)
	row(&"", Content.t("journal_picture"), "%d %%" % page["photo"], "%d / 5" % hunting.stars(page["photo"]), Style.WORK)
	row(&"", Content.t("journal_lives"), _where(def))
	row(&"", Content.t("journal_season"), _standing(hunting, def))
	if int(page["shot"]) > 0:
		row(&"", Content.t("journal_shot"), Content.t("journal_best", [page["best"]]), str(page["shot"]), Style.TEXT)
