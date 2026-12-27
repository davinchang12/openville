extends RefCounted

const Base := preload("res://tests/bad/base.gd")


func more() -> int:
	return Base.new().fine()
