extends "res://core/helicopter.gd"
## A rival's helicopter (core/races.gd): any there is, under its own rotor, and somebody at the
## stick who knows the course (core/race_pilot.gd).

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


func _flood() -> void:
	pass  # (nobody goes down in a race)


func can_interact(_player: Node) -> bool:
	return false
