"""Scout only: Pace can also carry on with a saved game (window.saved)."""
import sys
where = sys.argv[1]
p = where + "/tests/pace.gd"; s = open(p).read()
a = "\tmenu.open_title()\n"
assert s.count(a) == 1
s = s.replace(a, '''\tvar into: Callable = _main.day_night.set_time.bind(hour)
	var spot := Vector3.INF
	if OS.has_feature("web") and int(JavaScriptBridge.eval("window.saved || 0", true)) > 0:
		_main._place_player_at("hospital")
		spot = _player.global_position
		_main.systems["saving"].save_in(1)
		_main._place_player_at_start()
		into = _main.systems["saving"].load_from.bind(1)
		_main.set("untouched", _main.dynamic_root.get_child_count())  # (as the game itself has it at its first title)
''' + a)
b = "await menu._play(_main.day_night.set_time.bind(hour))\n"
assert s.count(b) == 1
s = s.replace(b, '''_watch_dark()
	await menu._play(into)
	_dark_over = true
	print("LEFT " + " ".join(_dark_said))
	var ready: Node = _main.systems["made_ready"]
	print("LEFT looks %d, models %d, sounds %d, plants %d, names %d, paces %d, skins %s, buttons %s" % [ready._warmth._todo.size() if ready._warmth else 0, ready._models.size(), ready._sounds.size(), ready._plants.size(), ready._names.size(), ready._paces.size(), not ready.get("_skins"), not _main.touch.all_made()])
	if spot != Vector3.INF:
		var off := spot.distance_to(_player.global_position)
		print("LOADED %.1f m from where it was saved, by slot %d" % [off, _main.systems["saving"].slot] if off < 5.0 else "PAGE ERROR: loaded %.1f m from where it was saved" % off)
''')
e = '\tprint("PACE_DONE")\n'
assert s.count(e) == 2
s = s.replace(e, '''	if spot != Vector3.INF:  # (what loading spends on putting all vehicles and things there a second time)
		var again := Time.get_ticks_usec()
		_main.spawn_region_state()
		print("LOADED puts all there again in %.0f ms" % ((Time.get_ticks_usec() - again) / 1000.0))
''' + e, 1)
open(p, "w").write(s)
s = open(p).read() + '''

var _dark_over := false
var _dark_said: Array[String] = []


## (Scout: in every picture of the dark, what is still missing.)
func _watch_dark() -> void:
	var from := Time.get_ticks_msec()
	while not _dark_over:
		await get_tree().process_frame
		var ready: Node = _main.systems["made_ready"]
		_dark_said.append("%d:%s%s,p%d,c%d,s%d,l%d,b%d" % [Time.get_ticks_msec() - from, "W" if _main.city.wanting() else "-", "F" if _main.systems["population"].filling else "-", get_tree().get_node_count_in_group(&"npc"), get_tree().get_node_count_in_group(&"traffic"), ready._sounds.size(), ready._warmth._todo.size() if ready._warmth else 0, _main.city.built_count()])
'''
open(p, "w").write(s)
p = where + "/tests/web_pace.py"; s = open(p).read()
c = "window.share = {part:g};"
assert s.count(c) == 1
s = s.replace(c, "window.saved = {int('--saved' in sys.argv)}; " + c)
d = 'line for line in got["said"] if line.startswith("EACH ")'
assert s.count(d) == 1
s = s.replace(d, 'line for line in got["said"] if line.startswith(("EACH ", "LOADED ", "LEFT "))')
open(p, "w").write(s)
