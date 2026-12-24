extends RefCounted
## What can be fitted to a weapon (content/base/attachments): a sight, a longer magazine, a
## suppressor, a light, a grip. A weapon says where each kind of thing goes on it ("mounts"),
## an attachment which kind it is ("slot") and what it makes of the weapon's numbers:
## "times" multiplies them, "sets" gives them. Out of the two comes a definition like any
## other weapon's (`on`), so nothing that fires, holds or draws a weapon knows of them.

static var _made := {}


static func all() -> Dictionary:
	return Content.kinds("attachments")


## Is there a place on that weapon for this?
static func fits(attachment: String, weapon: String) -> bool:
	var what: Dictionary = all().get(attachment, {})
	var def: Dictionary = Content.weapons.get(weapon, {})
	return not what.is_empty() and what["classes"].has(def.get("class", "")) and def.get("mounts", {}).has(what["slot"])


## Those of `ids` that weapon can have, no two in one place: the later one stays.
static func fitting(ids: Array, weapon: String) -> Array[String]:
	var by_slot := {}
	for id: Variant in ids:
		if id is String and fits(id, weapon):
			by_slot[all()[id]["slot"]] = id
	var out: Array[String] = []
	out.assign(by_slot.values())
	out.sort()
	return out


## A weapon's definition with these on it. The same one each time it is asked for.
static func on(weapon: String, fitted: Array[String]) -> Dictionary:
	var def: Dictionary = Content.weapons.get(weapon, {})
	if fitted.is_empty() or def.is_empty():
		return def
	var key := weapon + " " + " ".join(fitted)
	if not _made.has(key):
		_made[key] = _put_together(def, fitted)
	return _made[key]


static func _put_together(plain: Dictionary, fitted: Array[String]) -> Dictionary:
	var def := plain.duplicate(true)
	var parts: Array = def["model"]["parts"]
	for id in fitted:
		var what: Dictionary = all()[id]
		var slot: String = what["slot"]
		var mount := Content.vec3(plain["mounts"][slot])
		var times: Dictionary = what.get("times", {})
		for number: String in times:
			if def.has(number):
				def[number] = _times(def[number], times[number])
		def.merge(what.get("sets", {}), true)
		if def.has("length") and slot == "muzzle":
			def["muzzle"][2] = float(def["muzzle"][2]) - float(def["length"])
		# (What the weapon has there by itself makes room.)
		parts = parts.filter(func(part: Dictionary) -> bool: return part.get("mount", "") != slot)
		for part: Dictionary in what["model"]["parts"]:
			var moved := part.duplicate(true)
			var at := mount + Content.vec3(part.get("offset", [0, 0, 0]))
			moved["offset"] = [at.x, at.y, at.z]
			parts.append(moved)
	def["magazine"] = roundi(float(def.get("magazine", 0)))
	def["model"] = {"parts": parts}
	return def


static func _times(value: Variant, by: Variant) -> Variant:
	if value is Array:
		var out := []
		for i in value.size():
			out.append(float(value[i]) * float(by[i] if by is Array else by))
		return out
	return float(value) * float(by)
