extends Control

@onready var score_label:    Label  = $CenterContainer/VBox/ScoreLabel
@onready var combo_label:    Label  = $CenterContainer/VBox/MaxComboLabel
@onready var accuracy_label: Label  = $CenterContainer/VBox/AccuracyLabel
@onready var record_label:   Label  = $CenterContainer/VBox/RecordLabel
@onready var back_button:    Button = $CenterContainer/VBox/BackButton


func _ready() -> void:
	score_label.text    = "SCORE\n%d" % GameManager.score
	combo_label.text    = "MAX COMBO  %dx" % GameManager.max_combo
	accuracy_label.text = "ACCURACY  %.1f%%" % GameManager.get_accuracy_percent()
	record_label.text   = "★  NEW RECORD  ★" if GameManager.is_new_record else ""

	back_button.pressed.connect(func():
		get_tree().change_scene_to_file("res://scenes/main_menu/main_menu.tscn")
	)
