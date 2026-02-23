# Rhythm Racing Game — Godot 4.x Implementation Plan

## Context

A rhythm racing game where the player drives a car along a road that is **procedurally generated from the drum track of a MIDI song**. Each drum hit causes a turn/bend in the road, creating a musically driven zigzag course. The player must steer the car through curves (beat-driven) while also hitting timed notes. Input: PC keyboard + gamepad. Chart source: MIDI (primary), with optional osu!/SM support later.

---

## Folder Structure

```
res://
├── autoloads/
│   └── game_manager.gd          # Global singleton (state, scoring, signals)
├── constants.gd                 # Autoload: ROAD_SPEED and shared constants
├── scenes/
│   ├── game/
│   │   ├── game.tscn / game.gd  # Root game scene, startup coordinator
│   │   └── hud/
│   │       ├── hud.tscn / hud.gd
│   ├── road/
│   │   ├── road_generator.tscn / road_generator.gd
│   ├── car/
│   │   ├── car.tscn / car.gd
│   └── notes/
│       ├── note_spawner.tscn / note_spawner.gd
│       ├── note_object.tscn / note_object.gd
├── resources/
│   ├── song_data.gd             # Custom Resource: drum_hits[], note_events[]
├── systems/
│   ├── midi_parser.gd           # RefCounted: binary MIDI parsing
│   ├── audio_sync.gd            # RefCounted: synced time formula
│   └── song_loader.gd           # Node: orchestrates load → generate → play
├── materials/
│   └── road_material.tres
└── songs/
    └── example_song/
        ├── audio.ogg
        └── chart.mid
```

---

## Scene Hierarchy (game.tscn)

```
Game (Node3D)  [game.gd]
├── WorldEnvironment
├── DirectionalLight3D
├── AudioStreamPlayer           # $Music
├── RoadGenerator (Node3D)      [road_generator.gd]
│   ├── Path3D ($RoadPath)
│   │   └── PathFollow3D ($CarFollower)
│   └── MeshInstance3D ($RoadMesh)
├── Car (Node3D)                [car.gd]
│   ├── CarVisual (Node3D)      # offset for steering
│   │   └── MeshInstance3D
│   └── Camera3D
├── NoteSpawner (Node3D)        [note_spawner.gd]
├── HUD (CanvasLayer)           [hud.gd]
└── SongLoader (Node)           [song_loader.gd]
```

---

## Script Responsibilities

### `autoloads/game_manager.gd`
- Holds `current_song_time`, `score`, `combo`, `max_combo`, `audio_offset_ms`
- Exposes `register_hit(delta_sec) -> String` → returns "PERFECT" / "GOOD" / "MISS"
- Emits signals: `note_hit(accuracy)`, `score_changed(score)`, `combo_changed(combo)`
- Timing windows: PERFECT ±45 ms, GOOD ±90 ms

### `constants.gd` (autoload)
```gdscript
const ROAD_SPEED: float = 30.0   # world units per second — shared by road gen and car
```

### `resources/song_data.gd`
```gdscript
class_name SongData extends Resource
@export var drum_hits: Array[float] = []       # seconds, sorted ascending
@export var note_events: Array[Dictionary] = [] # {time: float, lane: int}
@export var bpm: float = 120.0
@export var duration: float = 0.0
@export var audio_path: String = ""
```

### `systems/midi_parser.gd`
- `class_name MidiParser extends RefCounted`
- `parse(file_path, drum_note_filter) -> SongData`
- Reads MIDI binary via `FileAccess` into `PackedByteArray`
- Parses MThd (format, num_tracks, PPQ) then each MTrk
- Decodes VLQ delta times, handles running status
- Builds tempo map from `FF 51 03` meta events
- Extracts channel-9 Note On events (velocity > 0)
- Classifies: kicks 35/36, snares 38/40, crashes 49/57 → `drum_hits`; hi-hats 42/44/46/51 → `note_events`
- Converts ticks → seconds using tempo map + PPQ

### `systems/audio_sync.gd`
```gdscript
class_name AudioSync extends RefCounted
static func get_synced_time(player: AudioStreamPlayer, output_latency: float) -> float:
    var t := player.get_playback_position()
    t += AudioServer.get_time_since_last_mix()
    t -= output_latency
    return t
```
Caller caches `AudioServer.get_output_latency()` once in `_ready()`.

### `systems/song_loader.gd`
- Accepts song folder path
- Runs `MidiParser.parse()` (optionally in a thread)
- Loads audio file as `AudioStream`
- Calls `RoadGenerator.build_road(song_data)`
- Calls `NoteSpawner.populate_notes(song_data)`
- Emits `loaded` signal when ready

### `scenes/road/road_generator.gd`
- `build_road(song_data: SongData)` → builds `Curve3D` from drum hits
- `_generate_road_mesh(curve)` → extrudes mesh via `SurfaceTool`

### `scenes/car/car.gd`
- `_process(delta)`: read `GameManager.current_song_time`, set `PathFollow3D.progress = time * Constants.ROAD_SPEED`
- Mirror car world position/basis from `PathFollow3D`
- Lateral steering: `Input.get_axis("steer_left","steer_right")` → `move_toward` clamped to `±LANE_HALF_WIDTH`
- Apply steering to `CarVisual.position.x`
- Visual bank angle tilt based on lateral offset

### `scenes/notes/note_spawner.gd`
- For each `note_events` entry: instantiate `NoteObject`, place at `curve.sample_baked_with_rotation(event.time * ROAD_SPEED)`
- Apply lane offset (−2, 0, +2 on X axis)

### `scenes/notes/note_object.gd`
- Stores `target_time: float`
- Auto-miss: if `current_song_time > target_time + WINDOW_GOOD` → `register_hit(miss)` + `queue_free()`
- `_on_body_entered`: `GameManager.register_hit(current_song_time - target_time)` + `queue_free()`

### `scenes/game/hud/hud.gd`
- Connects to `GameManager` signals
- Updates score/combo labels; tween-animates hit feedback text

### `scenes/game/game.gd`
- Calls `SongLoader`, waits for `loaded` signal
- Caches `AudioServer.get_output_latency()` once
- Starts `$Music` playback
- Each `_process`: calls `AudioSync.get_synced_time()` → writes to `GameManager.current_song_time`

---

## Road Generation Algorithm

```
For each drum_hit timestamp (sorted):
  1. Compute segment_length = (hit_time - prev_time) * ROAD_SPEED
  2. Advance pos along current_direction by segment_length
  3. Rotate direction ±45° (alternating left/right) to get new_direction
  4. Compute Bezier tangents: tangent_in = direction * length * 0.4
                              tangent_out = new_direction * length * 0.4
  5. Add Curve3D point at pos with those tangents
  6. Swap current_direction = new_direction, flip turn_sign
Add final straight runway after last hit.
```

Key constants: turn angle ~45°, smoothing factor 0.4.

**Deduplication:** Merge hits closer than 100 ms together to avoid degenerate micro-segments.

---

## Road Mesh Extrusion (SurfaceTool)

- Sample `Curve3D.sample_baked(dist)` at uniform intervals (~1.5 world units apart)
- At each sample: get center + right vector (`tangent.cross(Vector3.UP)`)
- Build left/right edge vertices at `±ROAD_WIDTH/2` (default 6 units wide)
- Emit quads (two triangles per step) with UV tiling along length
- Call `st.generate_normals()` then `st.commit()`

---

## Audio Sync Formula

```gdscript
# In game.gd _ready():
var _output_latency := AudioServer.get_output_latency()

# In _process():
var t := $Music.get_playback_position()
t += AudioServer.get_time_since_last_mix()
t -= _output_latency
t -= GameManager.audio_offset_ms / 1000.0
if t >= GameManager.current_song_time:
    GameManager.current_song_time = t
```

Car progress: `PathFollow3D.progress = GameManager.current_song_time * Constants.ROAD_SPEED`

---

## MIDI Parsing — Key Technical Details

**File layout:** MThd (14 bytes fixed) → MTrk chunks (variable)

**VLQ decode:**
```gdscript
while true:
    var b = data[pos + count]
    value = (value << 7) | (b & 0x7F)
    count += 1
    if not (b & 0x80): break
```

**Running status:** cache last status byte; if next byte < 0x80, reuse cached status without advancing position.

**Tempo meta event:** `FF 51 03 tt tt tt` → microseconds/beat. Build a tempo map list `{tick, usec_per_beat}`.

**Tick → seconds:**
```
For each tempo segment: elapsed_sec += (segment_ticks / PPQ) * (usec_per_beat / 1_000_000)
```

**Drum channel detection:** `status & 0xF0 == 0x90` AND `status & 0x0F == 0x09` AND `velocity > 0`

**GM Drum classification:**
- Road turns → kicks (35, 36), snares (38, 40), crashes (49, 57)
- Note events → hi-hats (42, 44, 46), ride (51)

---

## Input Actions (Project Settings)

| Action | Keyboard | Gamepad |
|---|---|---|
| `steer_left` | A / Left Arrow | Left Stick Left |
| `steer_right` | D / Right Arrow | Left Stick Right |
| `hit_note` | Space / Enter | A / Cross |
| `pause` | Escape | Start |

---

## Development Phases

### Phase 1 — Foundation
- Project setup, autoloads, `SongData` resource, `GameManager`
- `MidiParser` unit-tested with a simple MIDI file (print timestamps)
- `RoadGenerator` with hardcoded test timestamps → visible Curve3D + road mesh
- Song plays via `AudioStreamPlayer`

### Phase 2 — Car Sync
- `PathFollow3D` + `Car` scene
- Audio sync formula wired to `GameManager.current_song_time`
- Car progress tied to song time; chase camera added
- Lateral steering with keyboard + gamepad

### Phase 3 — Note System
- `NoteObject` scene (Area3D + mesh)
- `NoteSpawner` places notes at correct path distances
- Hit detection (auto-proximity) + `GameManager.register_hit()`
- HUD: score, combo, hit feedback labels

### Phase 4 — MIDI Integration
- Real MIDI drum files drive road + notes
- Edge cases: no tempo event, multiple tempo changes, no channel-9 data
- Drum classification (kicks = turns, hi-hats = notes)

### Phase 5 — Game Feel
- UV-scrolling road shader
- Car visual tilt / banking on curves
- Note pickup VFX (particles, scale pop)
- Combo multiplier in scoring
- Pause menu with latency calibration slider

### Phase 6 — Menu & Polish
- Main menu + song selection (scan `songs/` directory)
- End-of-song results screen
- High score save/load via `ConfigFile`
- Performance pass: thread MIDI parsing; profile mesh generation

---

## Critical Architecture Notes

- `Constants.ROAD_SPEED` must be identical for road gen and car sync — define once
- Set `Curve3D.bake_interval = 0.5` before any sampling
- `PathFollow3D.loop = false`; clamp `progress` to `[0, curve.get_baked_length()]`
- Never query `AudioServer.get_output_latency()` in `_process()` — cache it once
- For double-kick deduplication: merge hits within 100 ms of each other

---

## Critical Files

| File | Purpose |
|---|---|
| `autoloads/game_manager.gd` | Global state; every system reads `current_song_time` here |
| `constants.gd` | `ROAD_SPEED` shared constant |
| `resources/song_data.gd` | Data contract between all systems |
| `systems/midi_parser.gd` | Most complex; must be correct before anything else works |
| `scenes/road/road_generator.gd` | Core creative logic; drum hits → road shape |
| `scenes/car/car.gd` | Audio sync → `PathFollow3D.progress` → car movement |

---

## Verification

1. **MIDI parsing:** Print extracted timestamps and compare against a DAW showing the same MIDI file.
2. **Road generation:** Visually inspect curve shape in Godot editor (enable debug draw for `Path3D`).
3. **Audio sync:** Add a `Label` showing `GameManager.current_song_time` and compare it to a metronome while the song plays.
4. **Car movement:** At `ROAD_SPEED = 30`, a 60-second song should travel 1800 world units. Verify `PathFollow3D.progress` reaches ~1800 at song end.
5. **Note placement:** Enable debug spheres at note positions; verify they visually align with audible beats.
6. **Scoring:** Hit all notes in a test chart; verify "PERFECT" windows match ±45 ms tolerance.
