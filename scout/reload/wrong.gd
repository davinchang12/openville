extends "res://base.gd"

func says() -> String:
	return "wrong %d" % only_in_one()
