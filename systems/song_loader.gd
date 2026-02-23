class_name SongLoader
extends Node

## Orchestrates loading a song folder: finds MIDI + audio files,
## parses the MIDI on a background thread, then emits signals
## for game.gd to proceed once complete.

signal loaded(song_data: SongData)
signal load_failed(reason: String)

var _thread: Thread = null


func load_song(folder_path: String) -> void:
	var midi_path  := ""
	var audio_path := ""

	var dir := DirAccess.open(folder_path)
	if not dir:
		load_failed.emit("Cannot open folder: " + folder_path)
		return

	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if not dir.current_is_dir():
			var lower     := file_name.to_lower()
			var full_path := folder_path.path_join(file_name)
			if lower.ends_with(".mid") or lower.ends_with(".midi"):
				midi_path = full_path
			elif lower.ends_with(".ogg") or lower.ends_with(".wav") or lower.ends_with(".mp3"):
				audio_path = full_path
		file_name = dir.get_next()
	dir.list_dir_end()

	if midi_path.is_empty():
		load_failed.emit("No MIDI file found in: " + folder_path)
		return
	if audio_path.is_empty():
		load_failed.emit("No audio file found in: " + folder_path)
		return

	# Parse MIDI on a background thread to avoid frame stutter
	_thread = Thread.new()
	_thread.start(_thread_parse.bind(midi_path, audio_path))


func _thread_parse(midi_path: String, audio_path: String) -> void:
	var parser := MidiParser.new()
	var song_data := parser.parse(midi_path)
	# Must deliver results to the main thread via call_deferred
	call_deferred("_finish_load", song_data, audio_path)


func _finish_load(song_data: SongData, audio_path: String) -> void:
	_thread.wait_to_finish()
	_thread = null

	if not song_data:
		load_failed.emit("MIDI parsing returned no data.")
		return

	song_data.audio_path = audio_path
	loaded.emit(song_data)


func _exit_tree() -> void:
	# Ensure thread is joined before the node is freed
	if _thread != null and _thread.is_started():
		_thread.wait_to_finish()
