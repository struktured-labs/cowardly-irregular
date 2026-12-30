class_name SoloLift
extends Node

## #502: while a Muse is on, the song's own solo steps forward. One stream on one clock holds the bed and a copy of the same take with its solos lifted; only one of them is ever at full level.

const DIR := "res://assets/audio/music_solo/"
const BED := 0
const LIFTED := 1
## Up just before the solo's first note, so the note itself is already forward.
const LEAD_S := 0.08
const UP_S := 0.06
## Her last note rings before the bed takes the song back.
const RING_S := 0.5
const DOWN_S := 0.3
const SILENT_DB := -80.0

var _pair: AudioStreamSynchronized = null
var _stem: String = ""
## Chosen solos still to finish, [first note, last note] in stream seconds.
var _parts: Array = []
var _mix: float = 0.0
var _up: bool = false
var _ticks: int = 0


## `bed` with its lifted copy beside it, silent, or `bed` itself when the song has no solos or no copy.
## `kept` holds each song's pair for the session: one freed while its playback still fades out could be freed under the mix thread (.542).
static func wrap(bed: AudioStream, stem: String, kept: Dictionary) -> AudioStream:
	var path := lifted_file(stem)
	if path == "" or not (bed is AudioStreamOggVorbis):
		return bed
	var ready: AudioStreamSynchronized = kept.get(path, null)
	if ready != null and ready.get_sync_stream(BED) == bed:
		(ready.get_sync_stream(LIFTED) as AudioStreamOggVorbis).loop = bed.loop
		set_mix(ready, 0.0)
		return ready
	var lifted := load(path) as AudioStreamOggVorbis
	var out: AudioStream = pair(bed, lifted) if lifted != null else bed
	if out is AudioStreamSynchronized:
		kept[path] = out
	return out


## The lifted copy the song `stem` plays beside, or "" when it has no solos or no copy.
static func lifted_file(stem: String) -> String:
	var row: Variant = MusicRhythm.tracks().get(stem, {})
	if not (row is Dictionary) or (row as Dictionary).get("solos", []).is_empty():
		return ""
	var path := DIR + str((row as Dictionary).get("solo_file", stem)) + ".ogg"
	return path if ResourceLoader.exists(path) else ""


## Unequal lengths would part at the first loop, so they are never paired.
static func pair(bed: AudioStreamOggVorbis, lifted: AudioStreamOggVorbis) -> AudioStream:
	if absf(bed.get_length() - lifted.get_length()) > 0.0005:
		push_warning("[MUSIC] solo copy is %.4f s, its bed %.4f s: the song plays without it" % [lifted.get_length(), bed.get_length()])
		return bed
	lifted.loop = bed.loop
	lifted.loop_offset = bed.loop_offset
	var out := AudioStreamSynchronized.new()
	out.stream_count = 2
	out.set_sync_stream(BED, bed)
	out.set_sync_stream(LIFTED, lifted)
	set_mix(out, 0.0)
	return out


## 0 = the bed, 1 = the lifted copy. The two are the same take, so their gains add up to 1, not their powers.
static func set_mix(on: AudioStreamSynchronized, mix: float) -> void:
	on.set_sync_stream_volume(BED, _db(1.0 - mix))
	on.set_sync_stream_volume(LIFTED, _db(mix))


static func _db(gain: float) -> float:
	return maxf(linear_to_db(gain), SILENT_DB) if gain > 0.0 else SILENT_DB


func _ready() -> void:
	set_process(false)


## tracks[stem]["solos"][index] is about to be played, on `playing`.
func choose(stem: String, index: int, playing: AudioStream) -> void:
	var solos: Array = (MusicRhythm.tracks().get(stem, {}) as Dictionary).get("solos", [])
	if not (playing is AudioStreamSynchronized) or index < 0 or index >= solos.size():
		return
	if playing != _pair:
		_let_go()
		_pair = playing
	_stem = stem
	var start := float(solos[index]["start"])
	_parts.append([minf(start, float(solos[index].get("pickup", start))), float(solos[index]["end"])])
	_ticks = Time.get_ticks_msec()
	set_process(true)


## The Muse isn't coming after all, or the fight is over: back to the bed, softly.
func drop() -> void:
	_parts = []


func _let_go() -> void:
	if _pair != null:
		set_mix(_pair, 0.0)
	_pair = null
	_parts = []
	_mix = 0.0
	_up = false
	set_process(false)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()  # real time: battle speed never touches the song
	var clock: Dictionary = SoundManager.playing_track_clock()
	follow(clock, float(now - _ticks) / 1000.0)
	_ticks = now


## One look at the song, `passed` real seconds after the last.
func follow(clock: Dictionary, passed: float) -> void:
	if _pair == null:
		set_process(false)
		return
	if str(clock.get("stem", "")) != _stem:
		_pair = null  # another song took over; the old one fades out as it sounds
		_let_go()
		return
	var pos := float(clock["position_s"])
	var pitch := float(clock.get("pitch_scale", 1.0))
	while not _parts.is_empty() and pos >= float(_parts[0][1]) + RING_S:
		_parts.pop_front()
	var want := 0.0
	for p in _parts:
		if pos >= float(p[0]) - LEAD_S * pitch and pos < float(p[1]) + RING_S:
			want = 1.0
	if (want > 0.0) != _up:
		_up = want > 0.0
		print("[SOLO] %s %s at %.2f" % ["up" if _up else "back", _stem, pos])
	_mix = move_toward(_mix, want, passed / (UP_S if want > _mix else DOWN_S))
	set_mix(_pair, _mix)
	if _parts.is_empty() and _mix <= 0.0:
		_let_go()
