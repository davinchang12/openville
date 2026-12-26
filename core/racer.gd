extends "res://core/vehicle.gd"
## A rival's car, motorbike or bicycle (core/races.gd): any vehicle there is, with its own
## engine, tyres and weight, and somebody at the wheel who knows the line (core/race_hand.gd).

const Hand := preload("res://core/race_hand.gd")

var hand := Hand.new()
## What a race asks of everyone in it (core/races.gd).
var going: bool:
	get: return hand.going
	set(value): hand.going = value
var along: float:
	get: return hand.along
var time: float:
	get: return hand.time
	set(value): hand.time = value


func _controls() -> Vector3:
	return hand.controls()


func _step(delta: float) -> void:
	if hand.glides(delta):
		return
	super(delta)
	hand.moved(delta)


func take_damage(amount: float, _by: Node3D = null) -> void:
	health = hand.dented(health, amount)


func can_interact(_player: Node) -> bool:
	return false
