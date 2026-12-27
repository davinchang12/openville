extends Node
## What is said of a script with something wrong in it, however it is come by. -- --bad=<file>


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--bad="):
			var script := load("res://tests/bad/%s.gd" % arg.trim_prefix("--bad=")) as GDScript
			var works: bool = script != null and script.can_instantiate()
			print("BAD %s works: %s" % [arg, works])
			if works and script.new().has_method("ask"):
				print("BAD %s says %s" % [arg, await script.new().ask()])
	get_tree().quit()
