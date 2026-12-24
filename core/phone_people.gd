extends "res://core/phone_app.gd"
## The people you know: everyone who has been in touch, or whom you have worked for. Ring
## one up and they say what is on their mind; some come along if you ask (core/company.gd). At
## the top the other one you can be (core/leads.gd): where they are, and what you can do about it.


func listen() -> void:
	system("missions").changed.connect(refresh)
	system("company").changed.connect(refresh)
	system("leads").changed.connect(refresh)


## Whose number you have: their ids.
func known() -> Array:
	var missions := system("missions")
	var out := []
	for one: Dictionary in missions.yours():
		if not out.has(one["from"]):
			out.append(one["from"])
	for id: String in missions.done:
		var done: Dictionary = Content.missions.get(id, {})
		var who: String = done.get("giver", "") if missions.lead_of(done) == GameState.who else ""
		if who != "" and not out.has(who):
			out.append(who)
	return out.filter(func(id: String) -> bool: return Content.people.has(id) and Content.people[id].has("hello") and not system("leads").is_one(id))


func fill() -> void:
	var company := system("company")
	_the_other_one(company)
	var numbers := known()
	if numbers.is_empty() and system("leads").other() == "":
		words(Content.t("people_none"), Style.MUTED)
	for id: String in numbers:
		var def: Dictionary = Content.people[id]
		row(StringName("giver_" + String(def.get("letter", ""))), Content.display_name(def), Content.words(def.get("about", {})), "", Style.MONEY, call_up.bind(id))
		if company.would(id):
			row(&"", Content.t("company_send" if company.who == id else "company_ask", [Content.display_name(def)]), "", "", Style.MONEY, company.ask.bind(id))


func _the_other_one(company: Node) -> void:
	var leads := system("leads")
	var id: String = leads.other()
	if id == "":
		return
	var def: Dictionary = Content.people[id]
	row(StringName("giver_" + String(def["letter"])), Content.display_name(def), leads.words_for(id), "", Style.MONEY, call_up.bind(id), Style.CARD_LIT)
	var with_you: bool = company.who == id
	pills([[Content.t("lead_be", [Content.display_name(def).get_slice(" ", 0)]), func() -> void: leads.switch(id), true], [Content.t("lead_send" if with_you else "lead_ask"), company.ask.bind(id)]])
	if not with_you:
		return
	var ride := system("lead_ride")
	if ride.on():
		pills([[Content.t("lead_take_wheel"), ride.stop.bind(true)], [Content.t("lead_stop"), ride.stop.bind(false)]])
		return
	var which := []
	if company.waiting():
		which.append([Content.t("lead_come"), company.come_along])
	elif ride.last_car():
		which.append([Content.t("lead_wait"), func() -> void: company.wait_by(ride.last_car())])
	if ride.last_car() and ride.can_drive(ride.last_car()):
		which.append([Content.t("lead_drive"), ride.begin])
	if not which.is_empty():
		pills(which)


## It rings, and they answer: with what they have for you, if they have something.
func call_up(id: String) -> void:
	var missions := system("missions")
	var def: Dictionary = Content.people[id]
	var says: Variant = def["hello"]
	for mission: Dictionary in missions.offered():
		if mission["giver"] == id and mission.has("call"):
			says = mission["call"]
			break
	Audio.play_ui("sounds/phone_ring.wav", -10.0)
	GameState.say(Content.display_name(def), Content.words(missions.now_said(says)))
