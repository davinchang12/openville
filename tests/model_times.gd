extends SceneTree
## What building each kind of vehicle takes, the first time and in its first other color.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var content: Node = root.get_node("Content")
	var ids: Array = content.vehicles.keys()
	for id: String in ids:
		var def: Dictionary = content.vehicles[id]
		var from := Time.get_ticks_usec()
		content.build_model(def.get("model", {})).free()
		var plain := Time.get_ticks_usec()
		content.build_model(def.get("model", {}), "teal_dark").free()
		var painted := Time.get_ticks_usec()
		content.build_model(def.get("model", {}), "teal_dark").free()
		print("MODEL %-24s first %6.1f ms, first in a color %5.1f ms, another %5.2f ms" % [id, (plain - from) / 1000.0, (painted - plain) / 1000.0, (Time.get_ticks_usec() - painted) / 1000.0])
	content._recipes.clear()
	print("PACE_BEGIN models")
	EngineDebugger.profiler_enable("scripts", true)
	for id: String in ids:
		content.build_model(content.vehicles[id].get("model", {})).free()
	EngineDebugger.profiler_enable("scripts", false)
	print("PACE " + JSON.stringify({"frames": range(ids.size()), "people": 0, "cars": ids.size(), "metres": 0, "rescues": 0}))
	quit()
