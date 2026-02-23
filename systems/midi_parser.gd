class_name MidiParser
extends RefCounted

## Binary MIDI (SMF) parser in pure GDScript.
## Extracts drum channel (ch 9) events and tempo changes.
## Returns a populated SongData resource.

# GM drum notes that trigger road turns (strong beats)
const ROAD_TURN_NOTES: Array[int] = [35, 36, 38, 40, 49, 57]
# GM drum notes that become player note events (subdivisions)
const NOTE_EVENT_NOTES: Array[int] = [42, 44, 46, 51, 59]


func parse(file_path: String) -> SongData:
	var file := FileAccess.open(file_path, FileAccess.READ)
	if not file:
		push_error("MidiParser: Cannot open file: " + file_path)
		return null

	var bytes: PackedByteArray = file.get_buffer(file.get_length())
	file.close()

	if bytes.size() < 14:
		push_error("MidiParser: File too small to be a valid MIDI")
		return null

	var pos := 0

	# ----------------------------------------------------------------
	# Parse MThd header (always 14 bytes)
	# ----------------------------------------------------------------
	var header_tag := bytes.slice(0, 4).get_string_from_ascii()
	if header_tag != "MThd":
		push_error("MidiParser: Not a valid MIDI file (bad MThd tag)")
		return null
	pos = 4

	@warning_ignore("unused_variable")
	var _header_len := _read_uint32(bytes, pos); pos += 4  # Always 6
	var format      := _read_uint16(bytes, pos); pos += 2
	var num_tracks  := _read_uint16(bytes, pos); pos += 2
	var ppq         := _read_uint16(bytes, pos); pos += 2

	# Bit 15 set means SMPTE timecode — not supported
	if ppq & 0x8000:
		push_error("MidiParser: SMPTE timecode format not supported")
		return null

	print("MidiParser: format=%d, tracks=%d, PPQ=%d" % [format, num_tracks, ppq])

	# ----------------------------------------------------------------
	# Collect raw events from all tracks
	# ----------------------------------------------------------------
	var all_tempo_events: Array[Dictionary] = []  # {tick, usec_per_beat}
	var all_drum_hits: Array[Dictionary] = []     # {tick, note}

	for _track_idx in range(num_tracks):
		if pos + 8 > bytes.size():
			break

		var track_tag := bytes.slice(pos, pos + 4).get_string_from_ascii()
		if track_tag != "MTrk":
			push_error("MidiParser: Expected MTrk at pos %d, got '%s'" % [pos, track_tag])
			return null
		pos += 4

		var track_len := _read_uint32(bytes, pos); pos += 4
		var track_end := pos + track_len

		_parse_track(bytes, pos, track_end, ppq,
				all_tempo_events, all_drum_hits)

		pos = track_end  # Always jump to next track start

	# ----------------------------------------------------------------
	# Build tempo map (sorted by tick)
	# ----------------------------------------------------------------
	all_tempo_events.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["tick"]) < int(b["tick"])
	)

	if all_tempo_events.is_empty():
		all_tempo_events.append({"tick": 0, "usec_per_beat": 500000})
	elif int(all_tempo_events[0]["tick"]) > 0:
		all_tempo_events.insert(0, {"tick": 0, "usec_per_beat": 500000})

	# ----------------------------------------------------------------
	# Convert tick timestamps to seconds and classify
	# ----------------------------------------------------------------
	all_drum_hits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["tick"]) < int(b["tick"])
	)

	var song_data := SongData.new()
	song_data.bpm = 60_000_000.0 / float(int(all_tempo_events[0]["usec_per_beat"]))

	for hit in all_drum_hits:
		var hit_tick: int = int(hit["tick"])
		var hit_note: int = int(hit["note"])
		var time_sec: float = _ticks_to_seconds(hit_tick, all_tempo_events, ppq)
		if hit_note in ROAD_TURN_NOTES:
			song_data.drum_hits.append(time_sec)
		elif hit_note in NOTE_EVENT_NOTES:
			song_data.note_events.append({"time": time_sec, "lane": hit_note % 3})

	song_data.drum_hits.sort()

	if song_data.drum_hits.size() > 0:
		song_data.duration = song_data.drum_hits[-1] + 4.0

	print("MidiParser: Found %d road turns, %d note events, BPM=%.1f" % [
		song_data.drum_hits.size(),
		song_data.note_events.size(),
		song_data.bpm
	])

	return song_data


func _parse_track(
		bytes: PackedByteArray,
		start_pos: int,
		track_end: int,
		_ppq: int,
		tempo_events: Array[Dictionary],
		drum_hits: Array[Dictionary]
) -> void:
	var pos := start_pos
	var current_tick: int = 0
	var running_status: int = 0

	while pos < track_end:
		if pos >= bytes.size():
			break

		# --- Read delta time VLQ ---
		var vlq := _read_vlq(bytes, pos)
		current_tick += vlq[0]
		pos += vlq[1]

		if pos >= bytes.size():
			break

		var b := int(bytes[pos])

		# --- Determine status byte ---
		var status_byte: int
		if b >= 0x80:
			status_byte = b
			pos += 1
			# Only channel messages update running status
			if b < 0xF0:
				running_status = b
		else:
			# Running status: reuse last, don't advance pos
			if running_status == 0:
				pos += 1  # Invalid state, skip byte
				continue
			status_byte = running_status

		var event_type := status_byte & 0xF0
		var channel    := status_byte & 0x0F

		# ---- Meta event (0xFF) ----
		if status_byte == 0xFF:
			if pos >= bytes.size(): break
			var meta_type := int(bytes[pos]); pos += 1
			var meta_vlq := _read_vlq(bytes, pos)
			var meta_len: int = meta_vlq[0]; pos += meta_vlq[1]

			if meta_type == 0x51 and meta_len == 3 and pos + 2 < bytes.size():
				# Set Tempo: FF 51 03 tt tt tt
				var usec := (int(bytes[pos]) << 16) | (int(bytes[pos + 1]) << 8) | int(bytes[pos + 2])
				tempo_events.append({"tick": current_tick, "usec_per_beat": usec})

			pos = mini(pos + meta_len, track_end)

		# ---- SysEx (0xF0 / 0xF7) ----
		elif status_byte == 0xF0 or status_byte == 0xF7:
			var sx_vlq := _read_vlq(bytes, pos)
			pos += sx_vlq[1] + sx_vlq[0]
			pos = mini(pos, track_end)

		# ---- Note On, drum channel (0x99) ----
		elif event_type == 0x90 and channel == 0x09:
			if pos + 1 >= bytes.size(): break
			var note_num := int(bytes[pos]); pos += 1
			var velocity := int(bytes[pos]); pos += 1
			if velocity > 0:  # velocity=0 is Note Off
				drum_hits.append({"tick": current_tick, "note": note_num})

		# ---- Note Off, drum channel (0x89) ----
		elif event_type == 0x80 and channel == 0x09:
			pos += 2  # Skip note_num + velocity

		# ---- Other Note On/Off (non-drum channels) ----
		elif event_type == 0x90 or event_type == 0x80:
			pos += 2

		# ---- Aftertouch / Control Change / Pitch Bend ----
		elif event_type == 0xA0 or event_type == 0xB0 or event_type == 0xE0:
			pos += 2

		# ---- Program Change / Channel Pressure ----
		elif event_type == 0xC0 or event_type == 0xD0:
			pos += 1

		# Clamp to avoid overrunning this track's data
		pos = mini(pos, track_end)


func _ticks_to_seconds(target_tick: int, tempo_map: Array[Dictionary], ppq: int) -> float:
	var time_sec := 0.0
	var last_tick := 0
	var usec_per_beat := 500000  # Default: 120 BPM

	for entry in tempo_map:
		var entry_tick: int = int(entry["tick"])
		if entry_tick >= target_tick:
			break
		var ticks_elapsed: int = entry_tick - last_tick
		time_sec += float(ticks_elapsed) / float(ppq) * float(usec_per_beat) / 1_000_000.0
		last_tick = entry_tick
		usec_per_beat = int(entry["usec_per_beat"])

	var remaining: int = target_tick - last_tick
	time_sec += float(remaining) / float(ppq) * float(usec_per_beat) / 1_000_000.0
	return time_sec


## Decodes a MIDI Variable-Length Quantity.
## Returns [value, bytes_consumed] as Array[int] so callers stay fully typed.
func _read_vlq(data: PackedByteArray, pos: int) -> Array[int]:
	var value := 0
	var count := 0
	while pos + count < data.size():
		var b := int(data[pos + count])
		value = (value << 7) | (b & 0x7F)
		count += 1
		if not (b & 0x80):
			break
	var result: Array[int] = [value, count]
	return result


static func _read_uint32(data: PackedByteArray, pos: int) -> int:
	return (int(data[pos]) << 24) | (int(data[pos + 1]) << 16) | \
		   (int(data[pos + 2]) << 8) | int(data[pos + 3])


static func _read_uint16(data: PackedByteArray, pos: int) -> int:
	return (int(data[pos]) << 8) | int(data[pos + 1])
