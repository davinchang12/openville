extends RefCounted
## Gears: which one the engine is in, how fast it turns, and so what it sounds like.
##
## The data is `tops`, a definition's "gears": the share of the top speed each gear runs
## out at, the last one 1. In a gear the engine turns from idle to flat out as the car goes
## from standing to that share, so the note climbs, drops at the change and climbs again.
## It changes up when the gear runs out (sooner when hardly pushed) and down once the gear
## below would do, a little later than it changed up, so it never hunts between two.
##
## What a gear gives is `pull`: all of the engine up to half the top speed, then less and
## less, as the air takes more and the gear is longer. While a slow box changes (a bus's, a
## truck's: "shift_seconds") there is nothing at all.

const TOPS := [0.2, 0.37, 0.57, 0.79, 1.0]
## The engine's note, as a share of its sound's own pitch: ticking over, and flat out.
const NOTE_IDLE := 0.7
const NOTE_MOST := 1.75
const IDLE := 0.12
## Up to this share of the top speed the engine has all of its pull; at the top this much.
const FULL_TO := 0.5
const PULL_AT_TOP := 0.4
## The note drops at a change for at least this long (s).
const CLUTCH := 0.12

var tops: Array = TOPS
var shift_seconds := 0.0
var gear := 0
## How fast the engine turns: 0 off, IDLE ticking over, 1 flat out.
var revs := IDLE
var _changing := 0.0
## Changes made since it was built (for tests).
var changes := 0


func setup(def: Dictionary) -> void:
	tops = def.get("gears", TOPS)
	shift_seconds = float(def.get("shift_seconds", 0.0))


## `share` of the top speed it is going at, with the throttle `pressed` (0 to 1).
func step(share: float, pressed: float, delta: float) -> void:
	share = clampf(absf(share), 0.0, 1.0)
	_changing = maxf(0.0, _changing - delta)
	if _changing <= 0.0:
		var up_at := float(tops[gear]) * (0.97 if pressed > 0.7 else 0.72)
		if gear < tops.size() - 1 and share > up_at:
			_change(1)
		elif gear > 0 and share < float(tops[gear - 1]) * (0.8 if pressed > 0.7 else 0.55):
			_change(-1)
	var turns := maxf(IDLE, share / float(tops[gear]))
	if gear == 0 and pressed > 0.0:
		turns = maxf(turns, 0.3)  # (the clutch slipping as it pulls away)
	if _changing > 0.0:
		turns *= 0.75
	revs = move_toward(revs, minf(turns, 1.05), 5.0 * delta)


func _change(by: int) -> void:
	gear += by
	changes += 1
	_changing = maxf(CLUTCH, shift_seconds)


## The share of the engine's pull that reaches the wheels at `share` of the top speed.
func pull(share: float) -> float:
	if _changing > 0.0 and shift_seconds > 0.0:
		return 0.0
	return lerpf(1.0, PULL_AT_TOP, clampf((absf(share) - FULL_TO) / (1.0 - FULL_TO), 0.0, 1.0))


func note() -> float:
	return lerpf(NOTE_IDLE, NOTE_MOST, clampf(revs, 0.0, 1.0))
