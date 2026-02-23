extends Node3D

## Visual note object placed along the road.
## Timing logic is managed by NoteSpawner — this script only handles visuals.

func _process(delta: float) -> void:
	rotation_degrees.y += delta * 90.0  # Spin for visibility
