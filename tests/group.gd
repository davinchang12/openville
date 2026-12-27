extends Node
## How long the scripts take to be read one after the other, and together. -- --how=<...>

const PHONE := "res://core/phone.gd"


func _ready() -> void:
	var how := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--how="):
			how = arg.trim_prefix("--how=")
	var paths: Array = Array(FileAccess.get_file_as_string("res://group_paths.txt").split("\n", false))
	var kept := []
	var clock := Time.get_ticks_usec()
	if how == "all":
		kept.append(_together(["res://core/main.gd"] + paths))
	else:
		kept.append(load("res://core/main.gd"))
	var after_main := (Time.get_ticks_usec() - clock) / 1000.0
	clock = Time.get_ticks_usec()
	if how == "together":
		kept.append(_together(paths))
	for path: String in paths:
		kept.append(load(path))
	print("GROUP %s: main %.0f ms, the systems and the phone's %.0f ms, at most %.0f MB" % [how, after_main, (Time.get_ticks_usec() - clock) / 1000.0, OS.get_static_memory_peak_usage() / 1048576.0])
	get_tree().quit()


func _together(paths: Array) -> GDScript:
	var script := GDScript.new()
	script.source_code = "extends RefCounted\nconst ALL := [\n" + "".join(paths.map(func(path: String) -> String: return "\tpreload(\"%s\"),\n" % path)) + "]\n"
	var error := script.reload()
	if error != OK:
		print("GROUP FAILED ", error)
	return script
