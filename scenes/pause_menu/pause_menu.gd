class_name PauseMenu
extends CanvasLayer

signal resume_requested
signal quit_requested

@onready var audio_label:  Label   = $Panel/VBox/AudioLabel
@onready var audio_slider: HSlider = $Panel/VBox/AudioSlider
@onready var resume_btn:   Button  = $Panel/VBox/ResumeButton
@onready var quit_btn:     Button  = $Panel/VBox/QuitButton


func _ready() -> void:
	audio_slider.value = GameManager.audio_offset_ms
	_update_audio_label(GameManager.audio_offset_ms)

	resume_btn.pressed.connect(func(): resume_requested.emit())
	quit_btn.pressed.connect(func(): quit_requested.emit())
	audio_slider.value_changed.connect(_on_offset_changed)


func _on_offset_changed(value: float) -> void:
	GameManager.audio_offset_ms = value
	_update_audio_label(value)


func _update_audio_label(value: float) -> void:
	audio_label.text = "Audio Offset: %+.0f ms" % value
