extends Node
## What somebody is drawn with, put together before they come: a body, its hair and all they wear
## is one mesh (core/body_mesh.gd), and to join that is most of what it takes to put a person into
## the world. Whoever brings people in asks for it a little ahead (`ask`), and brings them once it
## is there. It is made in what is left of each picture (core/screen.gd), a piece at a time.

const Body := preload("res://core/body_mesh.gd")
const Screen := preload("res://core/screen.gd")

## Of the time between two pictures, at most and at least (core/screen.gd: share).
const MOST := 0.12
const LEAST := 0.05

## What is asked for, the first first. Weak: who does not wait any more has let go of it.
static var _asked: Array[WeakRef] = []

var _waited := 0


func setup(_world: Node) -> void:
	process_priority = 2  # (after the city: core/screen.gd)


## `what` is made as soon as there is time: keep it until its `mesh` is there.
static func ask(what: Body.Coming) -> Body.Coming:
	if what.mesh == null:
		_asked.append(weakref(what))
	return what


func _process(_delta: float) -> void:
	if _asked.is_empty():
		return
	var may := Screen.share(MOST, LEAST, _waited)
	_waited = 0 if may > 0.0 else _waited + 1
	var began := Time.get_ticks_usec()
	while not _asked.is_empty() and Time.get_ticks_usec() - began < may:
		var next: Body.Coming = _asked[0].get_ref()
		if next == null or Body.go_on(next):
			_asked.pop_front()
	Screen.spend(Time.get_ticks_usec() - began)
