extends RefCounted
## What has to happen next, and what ends it: a list of steps, one after another. A
## delivery (core/jobs.gd), a taxi fare (core/taxi_fares.gd) and a mission
## (core/mission_run.gd) are each one of these, so "where am I to go, is it done, is it
## off?" is asked and answered the same way of all three.

## On to another step.
signal moved
## Over: "" when the last step was done, otherwise why it is off.
signal ended(why: String)


## One step. What may end it badly is asked before whether it is done.
class Step extends RefCounted:
	## Its turn has come.
	func begin() -> void:
		pass

	## Nothing to do here after all (it is passed over, and never begun).
	func idle() -> bool:
		return false

	## A moment of it. True: done.
	func tick(_delta: float) -> bool:
		return false

	## Why it can no longer be done. "": it still can.
	func failed(_delta: float) -> String:
		return ""

	## Where it takes you (Vector3.INF: nowhere in particular). The way on the map
	## follows it (core/route.gd).
	func goal() -> Vector3:
		return Vector3.INF

	## Its turn is over, however it went.
	func end() -> void:
		pass


var steps: Array = []
## Which step it is on (-1: none, nothing is under way).
var at := -1


func current() -> Step:
	return steps[at] if at >= 0 and at < steps.size() else null


func running() -> bool:
	return current() != null


func goal() -> Vector3:
	var step := current()
	return step.goal() if step else Vector3.INF


## Begins a list of steps, or goes back into it at step `from`.
func start(p_steps: Array, from := 0) -> void:
	stop()
	steps = p_steps
	_on_to(from)


## A moment of whatever step it is on.
func tick(delta: float) -> void:
	var step := current()
	if step == null:
		return
	var why := step.failed(delta)
	if why != "":
		stop()
		ended.emit(why)
	elif step.tick(delta) and step == current():  # (doing it may itself have ended all of it)
		step.end()
		_on_to(at + 1)


func _on_to(index: int) -> void:
	at = index
	while current() and current().idle():
		at += 1
	if current():
		current().begin()
		moved.emit()
	else:
		at = -1
		ended.emit("")


## Off, without a word to anyone.
func stop() -> void:
	var step := current()
	at = -1
	if step:
		step.end()
