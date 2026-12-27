# the same game with another base, and with scripts that need it
cat > base.gd <<'G'
extends RefCounted

func who() -> String:
	return "base 2, " + new_in_two("yes")

func new_in_two(what: String) -> String:
	return what
G
cat > late.gd <<'G'
extends RefCounted
const Base := preload("res://base.gd")

func says() -> String:
	var one := Base.new()
	return "late " + one.new_in_two("new")
G
cat > child.gd <<'G'
extends "res://base.gd"

func says() -> String:
	return "child 2 of " + who()
G
