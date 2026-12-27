extends Node

const AGAIN := ResourceLoader.CACHE_MODE_IGNORE

func _ready() -> void:
	say("first", "child")
	say("first", "asks")
	say("first", "wrong")
	print("the other pack: ", ProjectSettings.load_resource_pack(OS.get_cmdline_user_args()[0], true))
	say("no reload", "child")
	say("the child only", "child", AGAIN)
	var base: GDScript = load_again("base")
	print("base again: ", base.new().who())
	say("after the base", "child", AGAIN)
	say("after the base", "asks", AGAIN)
	say("never asked before", "late")
	say("no longer fits", "wrong", AGAIN)
	say("and once more", "child", AGAIN)
	get_tree().quit()


func load_again(what: String) -> GDScript:
	return ResourceLoader.load("res://%s.gd" % what, "", AGAIN)


func say(when: String, what: String, mode := ResourceLoader.CACHE_MODE_REUSE) -> void:
	var script: GDScript = ResourceLoader.load("res://%s.gd" % what, "", mode)
	if script == null or not script.can_instantiate():
		print("%s: %s cannot be made" % [when, what])
		return
	print("%s: %s" % [when, script.new().says()])
