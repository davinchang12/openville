@tool
extends EditorPlugin
## Whenever the game is exported, the shapes of its models go into it ready made
## (tools/make_shapes.gd): a game of its own is run for that, since this one is the editor.


class Shapes extends EditorExportPlugin:
	const FILE := "res://content/shapes.bin"  # (core/kept_shapes.gd)

	func _get_name() -> String:
		return "Shapes ready made"

	func _export_begin(_features: PackedStringArray, _is_debug: bool, _path: String, _flags: int) -> void:
		var made := ProjectSettings.globalize_path("res://.godot/shapes.bin")
		DirAccess.remove_absolute(made)  # (of an export that was broken off)
		if FileAccess.file_exists(FILE):
			push_error("%s is made by every export and is not to lie there: it would be an old one" % FILE)
			return
		var said := []
		# (All of it is done in the first picture: with a script that does not even load, it still ends.)
		var went := OS.execute(OS.get_executable_path(), ["--headless", "--quit-after", "10", "--path", ProjectSettings.globalize_path("res://"), "res://tools/make_shapes.tscn", "--", "--out=" + made], said, true)
		if went != 0 or not FileAccess.file_exists(made):
			push_error("The shapes were not made, so the game works them out as it is played:\n" + "\n".join(said))
			return
		print("[shapes]" + "\n".join(said).strip_edges().get_slice("[shapes]", 1))  # (pages.yml looks for it)
		add_file(FILE, FileAccess.get_file_as_bytes(made), false)
		DirAccess.remove_absolute(made)


var _shapes := Shapes.new()


func _enter_tree() -> void:
	add_export_plugin(_shapes)


func _exit_tree() -> void:
	remove_export_plugin(_shapes)
