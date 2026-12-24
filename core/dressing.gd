extends RefCounted
## Before a mirror: clothes on trial in a shop, a barber's chair, a tattooist's drawings, or your
## own wardrobe. One thing after the other is seen on yourself, as goods at a vendor's, and
## its colour (or where on the body it goes) with the way you would step aside. What you do
## not pay for comes off again when you leave. core/indoors.gd has you stand there.
##
## A choice is a Dictionary: "name" (what is said of it), "kinds" (what of it there is), and
## what trying one of them is, by `of`.

const Clothes := preload("res://core/clothes.gd")

const CUT_PRICE := 24
const DYE_PRICE := 30
const BEARD_PRICE := 14
const INK_PRICE := {"left_arm": 80, "right_arm": 80, "back": 240, "neck": 60}
const NO_INK := 40

## "clothes", "hair", "ink" or "yours".
var of := ""
var choices: Array[Dictionary] = []
var which := 0
var kind := 0
## How much dearer it is here than elsewhere.
var dear := 1.0

var _clothes: Node


func _init(clothes: Node, p_of: String, sold: Array, p_dear: float) -> void:
	_clothes = clothes
	of = p_of
	dear = p_dear
	match of:
		"clothes":
			for id: String in sold:
				var def: Dictionary = Content.kinds("clothes").get(id, {})
				if not def.is_empty():
					choices.append({"id": id, "kinds": def["colors"]})
		"hair":
			for cut: String in Clothes.CUTS:
				choices.append({"cut": cut, "kinds": Clothes.HAIR_COLORS.keys()})
			choices.append({"beard": true, "kinds": Clothes.BEARDS.keys()})
			which = Clothes.CUTS.find(clothes.hair["cut"])
			kind = Clothes.HAIR_COLORS.keys().find(clothes.hair["color"])
		"ink":
			for n in clothes.motifs.size():
				choices.append({"motif": n + 1, "kinds": Clothes.PLACES})
			choices.append({"motif": 0, "kinds": Clothes.PLACES})
		"yours":
			# (What is on comes first, so that nothing changes by looking.)
			for part: String in Clothes.PARTS:
				var mine: Array = clothes.owned.filter(func(one: String) -> bool: return Clothes.def_of(one).get("part", "") == part)
				if part not in Clothes.NEEDED and not mine.is_empty():
					mine.append("")
				if mine.size() > 1:
					choices.append({"part": part, "kinds": mine})
			_as_worn()
	_try()


## In your own wardrobe every part begins at what you have on.
func _as_worn() -> void:
	if of == "yours" and not choices.is_empty():
		kind = maxi(0, (choices[which]["kinds"] as Array).find(_clothes.worn.get(choices[which]["part"], "")))


func empty() -> bool:
	return choices.is_empty()


func _now() -> String:
	return String(choices[which]["kinds"][kind])


func next() -> void:
	which = (which + 1) % choices.size()
	if of != "hair" or choices[which].has("beard"):
		kind = 0
	else:
		kind = Clothes.HAIR_COLORS.keys().find(_clothes.trying.get("hair", _clothes.hair).get("color", _clothes.hair["color"]))
	if choices[which].has("beard"):
		kind = Clothes.BEARDS.keys().find(_clothes.hair["beard"])
	_as_worn()
	_try()


## The next colour of it, or the one before.
func aside(way: int) -> void:
	kind = wrapi(kind + way, 0, (choices[which]["kinds"] as Array).size())
	_try()


func _try() -> void:
	if empty():
		return
	var one := choices[which]
	match of:
		"clothes":
			_clothes.trying = {"worn": _with(Clothes.piece(one["id"], _now()))}
		"hair":
			_clothes.trying = {"hair": {"beard": _now()} if one.has("beard") else {"cut": one["cut"], "color": _now()}, "worn": {"hat": ""}}
		"ink":
			_clothes.trying = {"ink": {_now(): one["motif"]}, "bare": _now() == "back", "worn": {"jacket": ""}}
		"yours":
			_clothes.trying = {"worn": {one["part"]: _now()}}
	_clothes.dress()


## A top on trial is seen without the jacket over it.
func _with(piece: String) -> Dictionary:
	var part := String(Clothes.def_of(piece)["part"])
	return {"top": piece, "jacket": ""} if part == "top" else {part: piece}


func price() -> int:
	var cost := 0.0
	var one := choices[which]
	match of:
		"clothes":
			cost = 0.0 if _clothes.owns(Clothes.piece(one["id"], _now())) else float(Clothes.def_of(one["id"])["price"]) * dear
		"hair":
			if one.has("beard"):
				cost = (BEARD_PRICE if _now() != _clothes.hair["beard"] else 0) * dear
			else:
				cost = ((CUT_PRICE if one["cut"] != _clothes.hair["cut"] else 0) + (DYE_PRICE if _now() != _clothes.hair["color"] else 0)) * dear
		"ink":
			if _clothes.ink[_now()] != one["motif"]:
				cost = (NO_INK if one["motif"] == 0 else INK_PRICE[_now()]) * dear
	return maxi(1, roundi(cost)) if cost > 0.0 else 0


## "Striped T-shirt, red? That'll be $16."
func offer() -> String:
	var said := _words()
	if of == "yours":
		return said
	return Content.t("vendor_offer", [said, GameState.format_money(price())]) if price() > 0 else Content.t("yours_already", [said])


func _words() -> String:
	var one := choices[which]
	match of:
		"clothes":
			return Clothes.words(Clothes.piece(one["id"], _now()))
		"hair":
			return Content.t("beard_" + _now()) if one.has("beard") else Content.t("hair_in_color", [Content.t("cut_" + one["cut"]), Content.t("hair_" + _now())])
		"ink":
			var place := Content.t("ink_" + _now())
			return Content.t("ink_off", [place]) if one["motif"] == 0 else Content.t("ink_on", [Content.display_name(_clothes.motifs[one["motif"] - 1]), place])
	return Clothes.words(_now()) if _now() != "" else Content.t("without_" + one["part"])


## Yours, for the price. False: not for the money you have.
func take() -> bool:
	if not GameState.try_spend(price()):
		return false
	var one := choices[which]
	_clothes.trying = {}
	match of:
		"clothes":
			_clothes.wear(Clothes.piece(one["id"], _now()))
		"hair":
			if one.has("beard"):
				_clothes.hair["beard"] = _now()
			else:
				_clothes.hair["cut"] = one["cut"]
				_clothes.hair["color"] = _now()
		"ink":
			_clothes.ink[_now()] = one["motif"]
		"yours":
			if _now() == "":
				_clothes.take_off(one["part"])
			else:
				_clothes.wear(_now())
	_clothes.dress()
	return true


## Back into your own things.
func leave() -> void:
	_clothes.trying = {}
	_clothes.dress()


## Which way round you want to see yourself, from the front (radians), and how close.
func seen_from() -> float:
	if of != "ink" or empty():
		return 0.0
	return {"left_arm": -1.15, "right_arm": 1.15, "back": PI, "neck": 1.25}[_now()]


func close() -> bool:
	return of == "hair" or (of == "ink" and not empty() and _now() == "neck")
