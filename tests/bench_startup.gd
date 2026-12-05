extends SceneTree
## Measures how long the default region takes to boot (scene ready + first frames).
## Run with: godot --headless --path . -s res://tests/bench_startup.gd

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var start := Time.get_ticks_msec()
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var ready_ms := Time.get_ticks_msec() - start
	for i in 3:
		await process_frame
	print("BENCH startup_ready_ms=%d first_frames_ms=%d" % [ready_ms, Time.get_ticks_msec() - start])
	quit(0)
