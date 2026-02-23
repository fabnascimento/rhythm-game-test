class_name NoteSpawner
extends Node3D

## Places NoteObject instances along the road at positions derived from note timestamps.
## Manages timing-based hit detection and auto-miss logic each frame.

const NOTE_SCENE_PATH := "res://scenes/notes/note_object.tscn"

# Typed inner class replaces Array[Dictionary] — avoids all Variant inference warnings.
class ActiveNote:
	var time: float
	var node: Node3D
	func _init(t: float, n: Node3D) -> void:
		time = t
		node = n

var _note_scene: PackedScene
var _active_notes: Array[ActiveNote] = []


func _ready() -> void:
	_note_scene = load(NOTE_SCENE_PATH)
	if not _note_scene:
		push_error("NoteSpawner: Cannot load NoteObject scene at: " + NOTE_SCENE_PATH)


func populate_notes(song_data: SongData, curve: Curve3D) -> void:
	for child in get_children():
		child.queue_free()
	_active_notes.clear()

	if not _note_scene:
		return

	var curve_length := curve.get_baked_length()

	for event in song_data.note_events:
		var dist: float = float(event["time"]) * Constants.ROAD_SPEED
		if dist > curve_length:
			continue

		var xform    := curve.sample_baked_with_rotation(dist, true)
		var lane_off: float = (float(int(event["lane"])) - 1.0) * 2.0

		var note := _note_scene.instantiate() as Node3D
		add_child(note)

		note.global_transform = xform
		note.global_position += xform.basis.x * lane_off
		note.global_position += xform.basis.y * 1.2

		_active_notes.append(ActiveNote.new(float(event["time"]), note))


func _process(_delta: float) -> void:
	if not GameManager.song_is_playing:
		return

	var song_time   := GameManager.current_song_time
	var hit_pressed := Input.is_action_just_pressed("hit_note")
	var to_remove: Array[ActiveNote] = []

	for note_data in _active_notes:
		var delta: float = song_time - note_data.time

		if delta > GameManager.WINDOW_GOOD:
			# Auto-miss: note window expired
			GameManager.register_hit(GameManager.WINDOW_GOOD + 0.01)
			note_data.node.queue_free()
			to_remove.append(note_data)

		elif hit_pressed and absf(delta) <= GameManager.WINDOW_GOOD:
			var accuracy    := GameManager.register_hit(delta)
			var hit_pos     := note_data.node.global_position
			note_data.node.queue_free()
			to_remove.append(note_data)
			hit_pressed = false
			_spawn_hit_effect(hit_pos, accuracy)

	for note_data in to_remove:
		_active_notes.erase(note_data)


func _spawn_hit_effect(pos: Vector3, accuracy: String) -> void:
	var effect := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.35
	sphere.height = 0.7
	effect.mesh = sphere

	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	match accuracy:
		"PERFECT":
			mat.albedo_color = Color(1.0, 0.95, 0.1, 1.0)
			mat.emission = Color(1.0, 0.9, 0.0)
		"GOOD":
			mat.albedo_color = Color(0.3, 1.0, 0.3, 1.0)
			mat.emission = Color(0.2, 0.8, 0.2)
		_:
			mat.albedo_color = Color(1.0, 0.2, 0.2, 1.0)
			mat.emission = Color(0.8, 0.1, 0.1)

	effect.set_surface_override_material(0, mat)
	effect.global_position = pos
	get_tree().root.add_child(effect)

	var tween := effect.create_tween()
	tween.set_parallel(true)
	tween.tween_property(effect, "scale", Vector3(4.0, 4.0, 4.0), 0.35)
	tween.tween_method(func(a: float) -> void: mat.albedo_color.a = a, 1.0, 0.0, 0.35)
	tween.chain().tween_callback(effect.queue_free)
