extends CanvasLayer

@onready var score_label:    Label = $ScoreLabel
@onready var combo_label:    Label = $ComboLabel
@onready var feedback_label: Label = $FeedbackLabel


func _ready() -> void:
	GameManager.score_changed.connect(_on_score_changed)
	GameManager.combo_changed.connect(_on_combo_changed)
	GameManager.note_hit.connect(_on_note_hit)
	_update_score(0)
	_update_combo(0)
	feedback_label.text = ""


func _on_score_changed(new_score: int) -> void:
	_update_score(new_score)


func _on_combo_changed(new_combo: int) -> void:
	_update_combo(new_combo)


func _on_note_hit(accuracy: String) -> void:
	feedback_label.text = accuracy

	var color := Color.WHITE
	match accuracy:
		"PERFECT": color = Color(1.0, 0.9, 0.1)   # Yellow
		"GOOD":    color = Color(0.3, 1.0, 0.3)   # Green
		"MISS":    color = Color(1.0, 0.3, 0.3)   # Red
	feedback_label.modulate = color

	# Pop animation
	var tween := create_tween()
	tween.tween_property(feedback_label, "scale", Vector2(1.4, 1.4), 0.06)
	tween.tween_property(feedback_label, "scale", Vector2(1.0, 1.0), 0.1)
	tween.tween_interval(0.4)
	tween.tween_property(feedback_label, "modulate:a", 0.0, 0.25)
	tween.tween_callback(func():
		feedback_label.modulate.a = 1.0
		feedback_label.text = ""
	)


func _update_score(score: int) -> void:
	score_label.text = "SCORE\n%d" % score


func _update_combo(combo: int) -> void:
	if combo > 1:
		combo_label.text = "%dx" % combo
	else:
		combo_label.text = ""
