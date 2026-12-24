extends Node3D
## A siren and the light bar that goes with it, on a vehicle you drive. Who has one on is in
## the group "siren": drivers make room for them (core/driver_mind.gd).

const LightBar := preload("res://core/light_bar.gd")

var on := false
var _sound: AudioStreamPlayer3D
var _bar: Node3D


func setup(def: Dictionary) -> void:
	_sound = Audio.loop_player(String(def["siren_sound"]), -2.0, 90.0)
	add_child(_sound)
	_bar = LightBar.new()
	_bar.setup(def)
	add_child(_bar)


func siren_on() -> bool:
	return on


func switch(value: bool) -> void:
	if value == on:
		return
	on = value
	_bar.on = on
	if on:
		add_to_group("siren")
		_sound.play()
	else:
		remove_from_group("siren")
		_sound.stop()
