extends "res://core/plane.gd"
## A rival's aeroplane (core/races.gd): any there is, on its own wings, and somebody at the stick
## who knows the course (core/race_pilot.gd).

const Pilot := preload("res://core/race_pilot.gd")

var hand := Pilot.new()
## What a race asks of everyone in it (core/races.gd).
var going: bool:
	get: return hand.going
	set(value): hand.going = value
var along: float:
	get: return hand.along
var time: float:
	get: return hand.time
	set(value): hand.time = value


func _step(delta: float) -> void:
	hand.mind(delta)
	super(delta)
	hand.moved(delta)


func take_damage(amount: float, _by: Node3D = null) -> void:
	health = hand.dented(health, amount)


## (An engine that is hit goes on running, as far as it takes not to fall out of the race.)
func hurt_engine(engine: Dictionary, harm: float) -> void:
	super(engine, minf(harm, maxf(float(engine["health"]) - ENGINE_SMOKES - 1.0, 0.0)))


func _flood() -> void:
	pass  # (nobody goes down in a race)


func can_interact(_player: Node) -> bool:
	return false
