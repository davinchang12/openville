extends Node
## How much of it all you have done: a line for each kind of thing there is, and one share
## of the whole. Nothing is counted here. Whoever has something to be finished says so
## itself: any system (core/systems.gd) with a `tally() -> Array[Dictionary]` of
##   {"name": a key of the strings (or "words": {en, id}), "sign": for the maps' signs,
##    "done", "of", "weight": what it counts for in the whole}
## so a new race, a new business or a whole new system is in the sum the day it is there.
##
## The phone (core/phone_progress.gd) and the pause menu show it. On the way to all of it
## there are a few steps that are worth something (region "completion": "steps").

const Reward := preload("res://core/reward.gd")

const LOOK_EVERY := 4.0

var world: Node
## The steps you have been paid for (percent).
var paid: Array = []

var _look := LOOK_EVERY


func setup(p_world: Node) -> void:
	world = p_world


func save() -> Dictionary:
	return {"paid": paid.duplicate()} if not paid.is_empty() else {}


func restore(data: Dictionary) -> void:
	paid = (data.get("paid", []) as Array).map(func(at: float) -> int: return int(at))
	_look = LOOK_EVERY


## Every line there is, in the order the systems stand in.
func lines() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for system: Node in world.systems.values():
		if system.has_method("tally"):
			for line: Dictionary in system.tally():
				if float(line["of"]) > 0.0:
					out.append(line)
	return out


## The whole of it, 0 to 1. All of it is 1 only when nothing is left.
func share() -> float:
	var sum := 0.0
	var whole := 0.0
	for line in lines():
		var part := clampf(float(line["done"]) / float(line["of"]), 0.0, 1.0)
		sum += part * float(line["weight"])
		whole += float(line["weight"])
	return sum / whole if whole > 0.0 else 0.0


## As it is said: whole percents, and a hundred only for all of it.
func percent() -> int:
	return floori(share() * 100.0 + 0.0001)


static func title(line: Dictionary) -> String:
	return Content.words(line["words"]) if line.has("words") else Content.t(line["name"])


## Skills are a measure, the rest are numbers of things.
static func amount(line: Dictionary) -> String:
	return "%d%%" % floori(100.0 * float(line["done"]) / float(line["of"])) if line.get("measure", false) else "%d/%d" % [int(line["done"]), int(line["of"])]


func _process(delta: float) -> void:
	_look -= delta
	if _look > 0.0:
		return
	_look = LOOK_EVERY
	var card: Control = world.systems["missions"].card
	if card.asking() or world.systems["missions"].run != null:
		return
	var now := percent()
	for step: Dictionary in world.region.get("completion", {}).get("steps", []):
		var at := int(step["at"])
		if now >= at and not paid.has(at):
			paid.append(at)
			card.done(Content.t("completion_step", [at]), Content.t("completion_all" if at >= 100 else "completion_more") + "\n" + Reward.give(world, step["reward"]), "gold" if at >= 100 else "silver" if at >= 50 else "bronze")
			return
