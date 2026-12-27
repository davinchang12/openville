extends RefCounted


func later() -> int:
	var twice := func(x: int) -> int: return x * 2
	await Engine.get_main_loop().process_frame
	return twice.call(2)


func sooner() -> int:
	await Engine.get_main_loop().process_frame
	return 2


func none() -> int:
	var f := func() -> void:
		await Engine.get_main_loop().process_frame
	f.call()
	return 3
