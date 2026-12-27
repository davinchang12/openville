extends RefCounted
## What the models of the game come to (core/recipe.gd), worked out when it was exported
## (addons/at_export, tools/make_shapes.gd): a slow phone takes twenty seconds for all of them, a
## quarter of a picture's time in the first minutes, and reads them in a fraction of one. A game run
## from its source has no such file, and what is not in it is worked out as ever. What of the world comes
## out the same each time is in it as well (core/worked_out.gd).

const FILE := "res://content/shapes.bin"

static var _file: FileAccess
static var _places := {}  # number_of() -> [where in the file, how many bytes, how many of those they are unpacked]
static var _after := 0  # that list
static var _looked := false


## What a model came to with its driver on this side, for Recipe.new(). Empty: nobody knows.
static func of(model: Dictionary, side: float) -> PackedByteArray:
	return bytes_of(number_of(model, side))


static func bytes_of(number: int) -> PackedByteArray:
	if not _looked:
		open("" if OS.has_feature("editor") else FILE)  # (one that lies about there is of who knows when)
	var place: Array = _places.get(number, [])
	if place.is_empty():
		return PackedByteArray()
	_file.seek(_after + place[0])
	return _file.get_buffer(place[1]).decompress(place[2], FileAccess.COMPRESSION_ZSTD)


static func number_of(model: Dictionary, side: float) -> int:
	return hash([model, side])


## A file of them came with the game.
static func is_there() -> bool:
	return _file != null


static func open(path: String) -> void:
	_looked = true
	_places.clear()
	_file = FileAccess.open(path, FileAccess.READ) if FileAccess.file_exists(path) else null
	if _file:
		_places = _file.get_var()
		_after = _file.get_position()


## shapes: number -> its bytes, which for a model are Recipe.to_keep(). (Packed as tight as goes, by project.godot: that takes long,
## but nobody waits for it, and it is unpacked as fast as ever.)
static func write(path: String, shapes: Dictionary) -> void:
	var places := {}
	var all := PackedByteArray()
	for number: int in shapes:
		var packed: PackedByteArray = shapes[number].compress(FileAccess.COMPRESSION_ZSTD)
		places[number] = [all.size(), packed.size(), shapes[number].size()]
		all.append_array(packed)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_var(places)
	file.store_buffer(all)
	file.close()
