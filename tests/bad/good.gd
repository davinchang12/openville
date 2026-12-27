extends RefCounted

const Waits := preload("res://tests/bad/waits.gd")


func ask() -> int:
	var one := Waits.new()
	return await one.later() + await one.sooner() + one.none()
