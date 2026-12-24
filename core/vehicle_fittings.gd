extends RefCounted
## What a workshop has put into a vehicle, and what it drives like for it.
##
## The parts are data (content/base/workshop.json): a list for each slot, every step a
## better one than the last. `fitted` says how far along each list this vehicle is; the
## numbers the driving uses are its definition's times what those parts say.

## Slot -> how many steps of its list are in (1: the first).
var fitted := {}
var top_speed := 15.0
var pull := 6.0
var braking := 12.0
## Damage is divided by this.
var armour := 1.0
## Its tyres run on with no air in them: they do not burst.
var run_flat := false


## Works the numbers out for a vehicle, from its definition and what is fitted.
func fit(vehicle: Node3D) -> void:
	var def: Dictionary = vehicle.def
	top_speed = float(def.get("max_speed", 15.0)) * _times("top_speed")
	pull = float(def.get("acceleration", 6.0)) * _times("pull")
	braking = float(def.get("braking", 12.0)) * _times("braking")
	armour = _times("armour")
	run_flat = false
	for part in _parts():
		run_flat = run_flat or bool(part.get("run_flat", false))
	if vehicle.handling:
		vehicle.handling.setup(def)
		vehicle.handling.grip_front *= _times("grip")
		vehicle.handling.grip_rear *= _times("grip")


## The next part for a slot, {} when it has the best there is (or the slot is not for it).
func next_part(slot: String) -> Dictionary:
	var steps: Array = Content.workshop.get(slot, [])
	var at := int(fitted.get(slot, 0))
	return steps[at] if at < steps.size() else {}


func add(vehicle: Node3D, slot: String) -> void:
	fitted[slot] = int(fitted.get(slot, 0)) + 1
	fit(vehicle)


func restore(vehicle: Node3D, data: Dictionary) -> void:
	fitted.clear()
	for slot: String in data:
		if Content.workshop.has(slot):
			fitted[slot] = clampi(int(data[slot]), 0, Content.workshop[slot].size())
	fit(vehicle)


func _parts() -> Array:
	var out := []
	for slot: String in fitted:
		if int(fitted[slot]) > 0:
			out.append(Content.workshop[slot][int(fitted[slot]) - 1])
	return out


func _times(what: String) -> float:
	var out := 1.0
	for part in _parts():
		out *= float(part.get(what, 1.0))
	return out
