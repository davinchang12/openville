extends RefCounted
## What of the world comes out the same each time the game starts, from what its region says and
## nothing else: where the roads go, how high the land is, the picture of it on the map. All of it
## was half of the wait for the title. So it is worked out once, when the game is exported
## (tools/make_shapes.gd has one start while `made` is being filled), and read from the file the shapes
## of the models are in (core/kept_shapes.gd). A game run from its source, or in a region the file
## says nothing of, works it out as it starts.
##
## It cannot be an old one: every export makes the file anew, and what is in it is found by a number
## for all it depends on (`about`). Where that is not the same, it is worked out, and says so.
##
## Whoever has such a thing asks for it here, says how it is made, and puts its name in ALL: an export
## in which one of those was not asked for fails.

const KeptShapes := preload("res://core/kept_shapes.gd")

const ALL: Array[StringName] = [&"roads", &"rails", &"far land", &"map"]

## number_of() -> what it is packed as, while the game is being exported.
static var made := {}
static var is_exported := false
## What was asked for and was not in the file: in an exported game, in its own region, nothing.
static var missed: Array[StringName] = []


## What `make` comes to, of plain values only: it is packed away as they are. `about`: a number for
## all it depends on that another region may say otherwise.
static func of(name: StringName, about: int, make: Callable) -> Variant:
	var number := hash([name, about])
	var kept := KeptShapes.bytes_of(number)
	if not kept.is_empty():
		return bytes_to_var(kept)
	missed.append(name)
	if KeptShapes.is_there():
		# (Made with another land than this one: tests/web_pace.py and tests/web_look.py fail by it.)
		print("WORKED OUT ANEW, though it should have come with the game: ", name)
	var out: Variant = make.call()
	if is_exported:
		made[number] = var_to_bytes(out)
	return out


## The same for an object that `make` works out by itself: all its variables but the objects in them.
static func fill(one: Object, name: StringName, about: int, make: Callable) -> void:
	var has_been := [false]
	var kept: Dictionary = of(name, about, func() -> Dictionary:
		make.call()
		has_been[0] = true
		return variables_of(one))
	if not has_been[0]:
		for what: String in kept:
			one.set(what, kept[what])


static func variables_of(one: Object) -> Dictionary:
	var out := {}
	for variable: Dictionary in (one.get_script() as Script).get_script_property_list():
		if variable["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and not one.get(variable["name"]) is Object:
			out[variable["name"]] = one.get(variable["name"])
	return out
