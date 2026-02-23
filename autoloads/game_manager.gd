extends Node

const _HIGH_SCORE_FILE := "user://highscores.cfg"

# --- Navigation ---
var song_folder_path: String = ""

# --- Song state ---
var current_song_time: float = 0.0
var song_is_playing: bool = false

# --- Scoring ---
var score: int = 0
var combo: int = 0
var max_combo: int = 0
var total_notes: int = 0
var hit_notes: int = 0
var is_new_record: bool = false

# --- User calibration offset (milliseconds) ---
var audio_offset_ms: float = 0.0

# --- Timing windows (seconds) ---
const WINDOW_PERFECT: float = 0.045  # ±45 ms
const WINDOW_GOOD: float    = 0.090  # ±90 ms

# --- Signals ---
signal note_hit(accuracy: String)
signal score_changed(new_score: int)
signal combo_changed(new_combo: int)
signal song_started
signal song_ended


func reset_for_song() -> void:
	score = 0
	combo = 0
	max_combo = 0
	hit_notes = 0
	total_notes = 0
	current_song_time = 0.0
	song_is_playing = false
	is_new_record = false


func save_high_score() -> void:
	var config := ConfigFile.new()
	config.load(_HIGH_SCORE_FILE)  # OK if file doesn't exist yet

	var key := song_folder_path.get_file() if not song_folder_path.is_empty() else "test"
	var existing: int = config.get_value("scores", key, 0)

	is_new_record = score > existing
	if is_new_record:
		config.set_value("scores", key, score)
		config.save(_HIGH_SCORE_FILE)


func load_high_score(for_folder: String) -> int:
	var config := ConfigFile.new()
	if config.load(_HIGH_SCORE_FILE) != OK:
		return 0
	var key := for_folder.get_file() if not for_folder.is_empty() else "test"
	return int(config.get_value("scores", key, 0))


## Call this when the player attempts to hit a note.
## delta_seconds = current_song_time - note.target_time
## Returns "PERFECT", "GOOD", or "MISS".
func register_hit(delta_seconds: float) -> String:
	var abs_d := absf(delta_seconds)
	var result: String

	if abs_d <= WINDOW_PERFECT:
		result = "PERFECT"
		score += 300 * (1 + combo / 10)
		combo += 1
		hit_notes += 1
	elif abs_d <= WINDOW_GOOD:
		result = "GOOD"
		score += 100
		combo += 1
		hit_notes += 1
	else:
		result = "MISS"
		combo = 0

	max_combo = maxi(max_combo, combo)
	note_hit.emit(result)
	score_changed.emit(score)
	combo_changed.emit(combo)
	return result


func get_accuracy_percent() -> float:
	if total_notes == 0:
		return 100.0
	return float(hit_notes) / float(total_notes) * 100.0
