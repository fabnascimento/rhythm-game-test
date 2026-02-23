class_name AudioSync
extends RefCounted

## Returns the precise current playback position of an AudioStreamPlayer,
## compensating for audio buffer and output latency.
##
## IMPORTANT: Cache output_latency once in _ready() — do not call
## AudioServer.get_output_latency() inside _process().
##
## Usage:
##   var _latency := AudioServer.get_output_latency()  # in _ready()
##   var t := AudioSync.get_synced_time($Music, _latency)  # in _process()
static func get_synced_time(player: AudioStreamPlayer, output_latency: float) -> float:
	var t := player.get_playback_position()
	t += AudioServer.get_time_since_last_mix()
	t -= output_latency
	return t
