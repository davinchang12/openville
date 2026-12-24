extends RefCounted
## Something done in time: lifting a bar, a step on a dance floor, a game in a cabinet. A beat
## comes round every `period` seconds; `hit` it near enough and it counts.

## How near is near enough, as a share of the time between two beats.
const NEAR := 0.17

var period := 1.0
## From one beat (0) to the next (1).
var phase := 0.5
var hits := 0
var misses := 0
## Hits in a row.
var streak := 0
var _answered := true  # (nobody is late for a beat they have not heard coming)


func _init(seconds: float) -> void:
	period = seconds


## How far off the beat is now (0 to 0.5).
func off() -> float:
	return minf(phase, 1.0 - phase)


## True: a beat has gone by with nobody on it.
func step(delta: float) -> bool:
	var before := phase
	phase = fmod(phase + delta / period, 1.0)
	if before < NEAR and phase >= NEAR:
		var late := not _answered
		_answered = false
		if late:
			_missed()
		return late
	return false


func hit() -> bool:
	if off() < NEAR and not _answered:
		_answered = true
		hits += 1
		streak += 1
		return true
	_missed()
	return false


func _missed() -> void:
	misses += 1
	streak = 0
