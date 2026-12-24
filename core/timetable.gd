extends RefCounted
## When something that runs to a timetable is where: a train there and back, a bus round and
## round. Pure arithmetic on the game's clock, so a train nobody is near is a number.
##
## The way is a loop, measured in metres (a line there and back is one too: out, then the
## same way home). The stops lie on it at `marks`. Every leg is driven the same: pulling
## away with `gain`, on at `speed`, and braking as hard as it pulled away. What is left of
## the round after that is spent standing at the `long` stops, the ends of the line.
##
## `count` of them go round, `every` seconds apart, and are told apart by a number: unit 0
## leaves the first stop at midnight of the first day, unit 1 one `every` earlier, and so on.

var marks := PackedFloat32Array()
var metres := 0.0
var every := 180.0
var count := 1
## Seconds after unit 0 leaves the first stop that it gets to each stop, and leaves it. (The
## first stop is where the round begins and ends: it gets there last.)
var arrives := PackedFloat32Array()
var leaves := PackedFloat32Array()
var round_time := 0.0

var _speed := 20.0
var _gain := 1.0


## stands: seconds at a stop. long: the stops it stands at for as long as is left over.
func _init(p_marks: PackedFloat32Array, p_metres: float, p_speed: float, gain: float, stands: float, p_every: float, long: Array[int] = [0]) -> void:
	marks = p_marks
	metres = p_metres
	every = p_every
	_speed = p_speed
	_gain = gain
	var driving := 0.0
	for k in marks.size():
		driving += _leg_time(_leg(k))
	count = maxi(1, ceili((driving + stands * marks.size()) / every))
	round_time = every * count
	var over := (round_time - driving - stands * marks.size()) / long.size()
	var now := 0.0
	arrives.resize(marks.size())
	leaves.resize(marks.size())
	for k in marks.size():
		if k > 0:
			arrives[k] = now
			now += stands + (over if k in long else 0.0)
		leaves[k] = now
		now += _leg_time(_leg(k))
	arrives[0] = now


## How long the leg after a stop is (m).
func _leg(k: int) -> float:
	return (marks[k + 1] if k + 1 < marks.size() else metres + marks[0]) - marks[k]


func _leg_time(long: float) -> float:
	var top := minf(_speed, sqrt(long * _gain))
	return 2.0 * top / _gain + (long - top * top / _gain) / top


## Where unit `unit` is at `now` (s): {at (m round the loop), speed (m/s), stop (the one it
## stands at, or -1), next (the one it gets to next), left (s until it leaves, or gets there)}.
func where(unit: int, now: float) -> Dictionary:
	var t := _in_round(unit, now)
	for k in marks.size():
		var following := (k + 1) % marks.size()
		if t < leaves[k]:
			return {"at": marks[k], "speed": 0.0, "stop": k, "next": following, "left": leaves[k] - t}
		if t < arrives[following]:
			var leg := _leg(k)
			var takes := _leg_time(leg)
			var gone := t - leaves[k]
			var top := minf(_speed, sqrt(leg * _gain))
			var pull := top / _gain
			var at := 0.0
			var going := top
			if gone < pull:
				going = _gain * gone
				at = going * gone * 0.5
			elif gone > takes - pull:
				going = _gain * maxf(takes - gone, 0.0)
				at = leg - going * going / _gain * 0.5
			else:
				at = top * (gone - pull * 0.5)
			return {"at": fposmod(marks[k] + at, metres), "speed": going, "stop": -1, "next": following, "left": takes - gone}
	return {"at": marks[0], "speed": 0.0, "stop": 0, "next": 1 % marks.size(), "left": round_time - t + leaves[0]}


func _in_round(unit: int, now: float) -> float:
	return fposmod(now + unit * every, round_time)


## The seconds after `now` until unit `unit` stands at a stop: 0 while it does.
func until(unit: int, stop: int, now: float) -> float:
	var t := _in_round(unit, now)
	var from := arrives[stop]
	var to := leaves[stop] + (round_time if stop == 0 else 0.0)
	if t >= from and t < to:
		return 0.0
	return fposmod(from - t, round_time)


## Who gets to a stop first after `now`: {unit, wait (s)}. One about to leave, in less than
## `least` seconds, is not caught any more.
func next_at(stop: int, now: float, least := 4.0) -> Dictionary:
	var best := {"unit": 0, "wait": INF}
	for unit in count:
		var wait := until(unit, stop, now)
		if wait == 0.0 and where(unit, now)["left"] < least:
			wait = until(unit, stop, now + least)
			wait = wait + least if wait > 0.0 else round_time
		if wait < best["wait"]:
			best = {"unit": unit, "wait": wait}
	return best


## The moment of its round something at `at` metres would be at by the timetable (s, from
## when it leaves the first stop): what one that is held up is behind by.
func moment_at(at: float) -> float:
	at = fposmod(at - marks[0], metres) + marks[0]
	for k in range(marks.size() - 1, -1, -1):
		if at < marks[k]:
			continue
		var leg := _leg(k)
		var gone := at - marks[k]
		var top := minf(_speed, sqrt(leg * _gain))
		var pull := top * top / _gain * 0.5
		if gone < pull:
			return leaves[k] + sqrt(2.0 * gone / _gain)
		if gone > leg - pull:
			return leaves[k] + _leg_time(leg) - sqrt(maxf(2.0 * (leg - gone) / _gain, 0.0))
		return leaves[k] + top / _gain + (gone - pull) / top
	return 0.0
