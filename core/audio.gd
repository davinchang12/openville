extends Node
## Autoload "Audio": loads sounds from content/sounds (plain WAV files, like all content)
## and plays them. Positional sounds fade with distance; looping sounds are for engines
## and city ambience. Each kind of sound goes to a bus of its own, which is what the player
## makes louder or softer (core/settings.gd): "Effects" here, "Music" and "Voices".

const SOUND_ROOT := "res://content/"

var _streams: Dictionary = {}


## Loads a sound once ("sounds/horn_car.wav"). Loops are set to repeat seamlessly.
func stream(path: String, loop := false) -> AudioStreamWAV:
	var key := path + ("#loop" if loop else "")
	if _streams.has(key):
		return _streams[key]
	# Exported games (the web build included) keep the imported copy of each WAV, not the
	# file itself, so load that when it exists and read the raw file otherwise.
	var full := SOUND_ROOT + path
	var s: AudioStreamWAV = null
	if ResourceLoader.exists(full):
		s = load(full) as AudioStreamWAV
		if s and loop:
			s = s.duplicate()
	if s == null and FileAccess.file_exists(full):  # (no such sound: nothing plays, quietly)
		s = AudioStreamWAV.load_from_file(full)
	if s and loop:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(s.get_length() * s.mix_rate)
	_streams[key] = s
	return s


## A looping positional player, e.g. an engine. The caller adds it as a child.
func loop_player(path: String, volume_db := 0.0, max_distance := 45.0) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.bus = &"Effects"
	player.stream = stream(path, true)
	player.volume_db = volume_db
	player.max_distance = max_distance
	player.unit_size = 6.0
	player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	return player


## How high and how loud a sound is that goes on. (A browser is told of every change, and it
## takes a hundredth to hear one.)
func tune(player: AudioStreamPlayer3D, pitch: float, volume_db: float) -> void:
	if absf(player.pitch_scale - pitch) > 0.005:
		player.pitch_scale = pitch
	if absf(player.volume_db - volume_db) > 0.05:
		player.volume_db = volume_db


## Fire-and-forget positional sound.
func play_at(path: String, pos: Vector3, volume_db := 0.0, pitch := 1.0) -> void:
	var s := stream(path)
	var scene := get_tree().current_scene if get_tree().current_scene else get_tree().root
	if s == null or scene == null:
		return
	var player := AudioStreamPlayer3D.new()
	player.bus = &"Effects"
	player.stream = s
	player.volume_db = volume_db
	player.pitch_scale = pitch
	player.unit_size = 6.0
	player.max_distance = 60.0
	scene.add_child(player)
	player.global_position = pos
	player.finished.connect(player.queue_free)
	player.play()


## Fire-and-forget sound that isn't in the world (money, menus).
func play_ui(path: String, volume_db := 0.0) -> void:
	var s := stream(path)
	if s == null:
		return
	var player := AudioStreamPlayer.new()
	player.process_mode = Node.PROCESS_MODE_ALWAYS  # (heard while the game is paused, too)
	player.bus = &"Effects"
	player.stream = s
	player.volume_db = volume_db
	add_child(player)
	player.finished.connect(player.queue_free)
	player.play()
