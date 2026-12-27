extends RefCounted


func fine() -> int:
	return 1


func wrong() -> int:
	var number: int = "a word"
	return number
