extends Node3D

@onready var music:        AudioStreamPlayer = $Music
@onready var road_gen:     RoadGenerator     = $RoadGenerator
@onready var note_spawner: NoteSpawner       = $NoteSpawner
@onready var song_loader:  SongLoader        = $SongLoader

var _output_latency: float = 0.0
var _paused: bool = false
var _pause_menu: PauseMenu = null


func _ready() -> void:
	_output_latency = AudioServer.get_output_latency()
	GameManager.reset_for_song()

	# Instantiate pause menu at runtime so game.tscn stays simple
	_pause_menu = preload("res://scenes/pause_menu/pause_menu.tscn").instantiate()
	add_child(_pause_menu)
	_pause_menu.visible = false
	_pause_menu.resume_requested.connect(func(): _set_paused(false))
	_pause_menu.quit_requested.connect(_quit_to_menu)

	song_loader.loaded.connect(_on_song_loaded)
	song_loader.load_failed.connect(_on_load_failed)
	music.finished.connect(_on_music_finished)

	# Use song selected in main menu, or fall back to test data
	var folder := GameManager.song_folder_path
	if not folder.is_empty() and DirAccess.open(folder) != null:
		song_loader.load_song(folder)
	else:
		push_warning("Game: No song selected — using generated test data.")
		_start_with_test_data()


# -----------------------------------------------------------------------
# Song loading callbacks
# -----------------------------------------------------------------------

func _on_song_loaded(song_data: SongData) -> void:
	GameManager.total_notes = song_data.note_events.size()
	road_gen.build_road(song_data)
	var curve: Curve3D = road_gen.get_road_curve()
	note_spawner.populate_notes(song_data, curve)

	var audio_stream := load(song_data.audio_path) as AudioStream
	if audio_stream:
		music.stream = audio_stream
		music.play()
		GameManager.song_is_playing = true
	else:
		push_error("Game: Failed to load audio: " + song_data.audio_path)
		GameManager.song_is_playing = true  # Run in test mode anyway


func _on_load_failed(reason: String) -> void:
	push_warning("Game: Load failed (%s) — using test data." % reason)
	_start_with_test_data()


func _on_music_finished() -> void:
	# Give note_spawner time to process the last window, then go to results
	await get_tree().create_timer(1.5).timeout
	_go_to_results()


func _start_with_test_data() -> void:
	var test_data := SongData.new()
	test_data.bpm = 120.0
	test_data.duration = 60.0

	var t := 0.5
	var lane := 0
	while t < 60.0:
		test_data.drum_hits.append(t)
		test_data.note_events.append({"time": t + 0.25, "lane": lane})
		lane = (lane + 1) % 3
		t += 0.5

	GameManager.total_notes = test_data.note_events.size()
	road_gen.build_road(test_data)
	var curve: Curve3D = road_gen.get_road_curve()
	note_spawner.populate_notes(test_data, curve)
	GameManager.song_is_playing = true
	GameManager.current_song_time = 0.0


# -----------------------------------------------------------------------
# Pause
# -----------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_set_paused(not _paused)


func _set_paused(paused: bool) -> void:
	_paused = paused
	GameManager.song_is_playing = not paused
	music.stream_paused = paused
	_pause_menu.visible = paused


func _quit_to_menu() -> void:
	GameManager.song_is_playing = false
	get_tree().change_scene_to_file("res://scenes/main_menu/main_menu.tscn")


func _go_to_results() -> void:
	GameManager.song_is_playing = false
	GameManager.save_high_score()
	get_tree().change_scene_to_file("res://scenes/results/results.tscn")


# -----------------------------------------------------------------------
# Main loop — audio sync
# -----------------------------------------------------------------------

func _process(delta: float) -> void:
	if not GameManager.song_is_playing:
		return

	if music.stream != null and music.playing:
		var t := music.get_playback_position()
		t += AudioServer.get_time_since_last_mix()
		t -= _output_latency
		t -= GameManager.audio_offset_ms / 1000.0
		if t > GameManager.current_song_time:
			GameManager.current_song_time = t
	else:
		# No audio (test mode) — advance by real delta
		GameManager.current_song_time += delta
