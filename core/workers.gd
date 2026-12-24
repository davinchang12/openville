extends RefCounted
## Whether there are other threads to build on (a browser has them only in the threaded build,
## and only where the page is isolated).

static var there := _look()


static func _look() -> bool:
	if not OS.has_feature("threads"):
		return false
	return not OS.has_feature("web") or bool(JavaScriptBridge.eval("window.workers !== 0", true))


## Waits for a task from the main thread. What that asks of the renderer is answered meanwhile:
## or both would wait for one another.
static func wait_for(task: int) -> void:
	while not WorkerThreadPool.is_task_completed(task):
		RenderingServer.force_sync()
	WorkerThreadPool.wait_for_task_completion(task)
