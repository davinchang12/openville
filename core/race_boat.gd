extends "res://core/boat.gd"
## A rival's boat (core/races.gd): any boat there is, on its own hull and the same swell as
## yours, and somebody at the helm who knows the line (core/race_hand.gd).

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
	filled = 0.0  # (nobody goes down in a race)
	holes = 0.0
	hand.moved(delta)


func take_damage(amount: float, _by: Node3D = null) -> void:
	health = hand.dented(health, amount)


func can_interact(_player: Node) -> bool:
	return false
