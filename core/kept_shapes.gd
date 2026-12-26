extends RefCounted
## What the models of the game come to (core/recipe.gd), worked out when it was exported
## (addons/at_export, tools/make_shapes.gd): a slow phone takes twenty seconds for all of them, a
## quarter of a picture's time in the first minutes, and reads them in a fraction of one. A game run
## from its source has no such file, and what is not in it is worked out as ever.

const FILE := "res://content/shapes.bin"

static var _file: FileAccess
static var _places := {}  # number_of() -> [where in the file, how many bytes]
static var _after := 0  # that list
static var _looked := false


## What a model came to with its driver on this side, for Recipe.new(). Empty: nobody knows.
static func of(model: Dictionary, side: float) -> PackedByteArray:
	if not _looked:
		open(FILE)
	var place: Array = _places.get(number_of(model, side), [])
	if place.is_empty():
		return PackedByteArray()
	_file.seek(_after + place[0])
	return _file.get_buffer(place[1])


static func number_of(model: Dictionary, side: float) -> int:
	return hash([model, side])


static func open(path: String) -> void:
	_looked = true
	_places.clear()
	_file = FileAccess.open(path, FileAccess.READ) if FileAccess.file_exists(path) else null
	if _file:
		_places = _file.get_var()
		_after = _file.get_position()


## shapes: number_of() -> Recipe.to_keep().
static func write(path: String, shapes: Dictionary) -> void:
	var places := {}
	var at := 0
	for number: int in shapes:
		places[number] = [at, shapes[number].size()]
		at += shapes[number].size()
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_var(places)
	for number: int in shapes:
		file.store_buffer(shapes[number])
	file.close()
