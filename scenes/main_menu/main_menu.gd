extends Control

@onready var song_list:    ItemList = $CenterContainer/VBox/SongList
@onready var play_button:  Button   = $CenterContainer/VBox/PlayButton
@onready var status_label: Label    = $CenterContainer/VBox/StatusLabel

var _song_paths: Array[String] = []


func _ready() -> void:
	play_button.disabled = true
	play_button.pressed.connect(_on_play_pressed)
	song_list.item_selected.connect(_on_item_selected)
	song_list.item_activated.connect(_start_song)  # Double-click / Enter
	_scan_songs()


func _scan_songs() -> void:
	_song_paths.clear()
	song_list.clear()

	var dir := DirAccess.open("res://songs")
	if not dir:
		status_label.text = "No songs/ folder found."
		return

	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if dir.current_is_dir() and not entry.begins_with("."):
			var folder := "res://songs/" + entry
			if _is_valid_song_folder(folder):
				var best := GameManager.load_high_score(folder)
				var display := entry
				if best > 0:
					display += "   [Best: %d]" % best
				song_list.add_item(display)
				_song_paths.append(folder)
		entry = dir.get_next()
	dir.list_dir_end()

	if _song_paths.is_empty():
		status_label.text = "No songs found.\nPlace song folders in res://songs/\n(each folder needs a .mid and .ogg file)"
	else:
		status_label.text = "Select a song and press PLAY"


func _is_valid_song_folder(path: String) -> bool:
	var d := DirAccess.open(path)
	if not d:
		return false
	var has_midi := false
	var has_audio := false
	d.list_dir_begin()
	var f := d.get_next()
	while f != "":
		var lower := f.to_lower()
		if lower.ends_with(".mid") or lower.ends_with(".midi"):
			has_midi = true
		elif lower.ends_with(".ogg") or lower.ends_with(".wav") or lower.ends_with(".mp3"):
			has_audio = true
		f = d.get_next()
	d.list_dir_end()
	return has_midi and has_audio


func _on_item_selected(_index: int) -> void:
	play_button.disabled = false
	status_label.text = "Ready!"


func _on_play_pressed() -> void:
	var selected := song_list.get_selected_items()
	if selected.is_empty():
		return
	_start_song(selected[0])


func _start_song(index: int) -> void:
	GameManager.song_folder_path = _song_paths[index]
	get_tree().change_scene_to_file("res://scenes/game/game.tscn")
