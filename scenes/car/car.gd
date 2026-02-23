extends Node3D

## Car controller — forward movement is driven by audio sync via PathFollow3D.
## The player steers left/right within the lane width.
## This node must be a child of PathFollow3D.

const STEER_SPEED: float    = 6.0   # How fast the car moves laterally (units/sec)
const VISUAL_TILT_MAX: float = 8.0  # Max Z-rotation degrees when steering hard

var _lateral_offset: float = 0.0

@onready var car_visual: Node3D  = $CarVisual
@onready var camera: Camera3D    = $Camera3D


func _ready() -> void:
	# Position camera behind and above the car
	camera.position = Vector3(0.0, 4.0, 8.0)
	camera.look_at(Vector3(0.0, 0.0, -5.0), Vector3.UP)


func _process(delta: float) -> void:
	if not GameManager.song_is_playing:
		return

	var path_follow := get_parent() as PathFollow3D
	if not path_follow or not path_follow.get_parent():
		return

	# --- Forward progress: locked to audio time ---
	var path_dist := GameManager.current_song_time * Constants.ROAD_SPEED
	var curve: Curve3D = (path_follow.get_parent() as Path3D).curve
	if curve:
		path_follow.progress = clampf(path_dist, 0.0, curve.get_baked_length())

	# --- Lateral steering ---
	var steer_axis := Input.get_axis("steer_left", "steer_right")
	_lateral_offset = move_toward(
		_lateral_offset,
		steer_axis * Constants.LANE_HALF_WIDTH,
		delta * STEER_SPEED
	)
	car_visual.position.x = _lateral_offset

	# --- Visual tilt (bank on turns) ---
	var tilt_target := -(_lateral_offset / Constants.LANE_HALF_WIDTH) * VISUAL_TILT_MAX
	car_visual.rotation_degrees.z = lerp(
		car_visual.rotation_degrees.z,
		tilt_target,
		delta * 5.0
	)
