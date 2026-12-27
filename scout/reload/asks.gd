extends RefCounted
const Base := preload("res://base.gd")

func says() -> String:
	var one := Base.new()
	return "asks " + one.who()
