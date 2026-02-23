class_name SongData
extends Resource

@export var song_title: String = ""
@export var artist: String = ""
@export var audio_path: String = ""
@export var bpm: float = 120.0
@export var duration: float = 0.0

## Sorted ascending timestamps (seconds) for drum hits that cause road turns.
## Populated by MidiParser from kick/snare/crash channel-9 events.
@export var drum_hits: Array[float] = []

## Note events for the player to hit.
## Each entry: { "time": float, "lane": int }
## lane: 0 = left, 1 = center, 2 = right
@export var note_events: Array[Dictionary] = []
