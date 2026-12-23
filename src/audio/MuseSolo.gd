class_name MuseSolo
extends Node

## A Muse's solo, played live in the song's own key and on its beat (struktured 2026-12-23: "the muse ABSOLUTELY must correlate with the song").
## Scores: data/muse_phrases.json. The song: MusicRhythm.beats_now() for the beat, the rhythm table's `key` for the key.

const DATA_PATH := "res://data/muse_phrases.json"
## Silence at the head of every note file (tools/gen_muse_notes.py). A note is started early and skips what it does not need of it.
const LEAD_S := 0.12
## A note this late is dropped: heard off the beat it would be worse than missing.
const TOO_LATE_S := 0.05
const MAJOR := [0, 2, 4, 7, 9]
const MINOR := [0, 3, 5, 7, 10]
## Root and fifth sit inside a major and a minor song alike, for a key we are not sure of.
const UNSURE := [0, 7, 7, 12, 12]
const SURE := 0.6
const VOICES := 6
const RING_OUT_S := 0.3

static var _solos: Dictionary = {}

var _players: Array[AudioStreamPlayer] = []
var _streams: Dictionary = {}
## Whose notes are in _streams, and who is playing.
var _ready_for: String = ""
var _muse: String = ""
var _fade: Tween = null
var _queue: Array = []
var _start_beat: float = 0.0
var _beats: int = 0
var _playing: bool = false
var _row: Dictionary = {}
var _next_voice: int = 0
var _last: AudioStreamPlayer = null
## [player, beat]: on a one-voice instrument a note ends when the next one SOUNDS, not when it is started, up to LEAD_S earlier.
var _endings: Array = []
## Each note as {beat, key, pitch, volume_db, skip_s, wait_s}; tests read this.
var played: Array = []


static func solo_for(muse_id: String) -> Dictionary:
	if _solos.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		_solos = parsed["solos"] if parsed is Dictionary and parsed.get("solos") is Dictionary else {}
	return _solos.get(muse_id, {})


## The key of the song on: {root 0-11, mode, confidence, tuning_cents}, or {} when nobody measured it.
static func key_now() -> Dictionary:
	var row: Variant = MusicRhythm.tracks().get(str(MusicRhythm.clock().get("stem", "")), {})
	var key: Variant = (row as Dictionary).get("key", {}) if row is Dictionary else {}
	return key if key is Dictionary else {}


## True when she can play along: a score, a beat, and a key if her instrument has notes.
static func can_play(muse_id: String) -> bool:
	var solo := solo_for(muse_id)
	return not solo.is_empty() and MusicRhythm.beats_now().y > 0.0 and (not solo.has("home") or key_now().has("root"))


## The semitones from the solo's `home` note for one step of the scale, in this key.
static func semitones(step: int, home: int, key: Dictionary) -> int:
	var scale: Array = UNSURE if float(key.get("confidence", 0.0)) < SURE else (MINOR if str(key.get("mode", "major")) == "minor" else MAJOR)
	return root_near(home, key) + int(scale[posmod(step, 5)]) + 12 * floori(step / 5.0)


## The root's distance from `home`, within half an octave either way.
static func root_near(home: int, key: Dictionary) -> int:
	return wrapi(int(key.get("root", 0)) - home, -6, 6)


## Load her notes when she is staged, so the landing frame does not wait on storage.
func prepare(muse_id: String) -> void:
	if _ready_for == muse_id or _playing:
		return
	_ready_for = muse_id
	for i in range(_players.size(), VOICES):
		var p := AudioStreamPlayer.new()
		p.bus = SoundManager.SFX_BUS
		add_child(p)
		_players.append(p)
	_streams = {}
	var family := "muse_%s" % str(solo_for(muse_id).get("notes", "?"))
	for key in SoundManager._sfx_manifest:
		if str(key) == family or str(key).begins_with(family + "_"):
			_streams[str(key)] = load("res://" + str(SoundManager._sfx_manifest[key]["file"]))


## Plays `beats` beats of her solo, counted from the beat the song is on now. False when there is no song to follow.
func play(muse_id: String, beats: int) -> bool:
	_silence()
	if beats <= 0 or not can_play(muse_id):
		return false
	prepare(muse_id)
	var solo := solo_for(muse_id)
	var key := key_now()
	for note in solo["score"]:
		if float(note[0]) < beats:
			_queue.append(_voice_for(solo, note, key))
	_muse = muse_id
	_row = solo
	_beats = beats
	_start_beat = roundf(MusicRhythm.beats_now().x)
	_playing = true
	SoundManager.duck_music_for_dialogue(true, self)
	_process(0.0)
	return true


## Her time is up, or she is called off: what still rings fades out. Another Muse's solo is left alone when `muse_id` is not the one playing.
func stop(muse_id: String = "") -> void:
	if muse_id != "" and muse_id != _muse:
		return
	_end()
	if _players.is_empty() or not is_inside_tree():
		_silence()
		return
	_fade = create_tween().set_parallel(true)
	for p in _players:
		_fade.tween_property(p, "volume_db", -60.0, RING_OUT_S)
	_fade.chain().tween_callback(_silence)


func _silence() -> void:
	_end()
	if _fade != null and _fade.is_valid():
		_fade.kill()
	for p in _players:
		p.stop()


func _end() -> void:
	if _playing:
		_playing = false
		SoundManager.duck_music_for_dialogue(false, self)
	_queue.clear()
	_endings.clear()
	_last = null


func is_playing() -> bool:
	return _playing


## The recorded note nearest the one wanted, and how far to bend it.
func _voice_for(solo: Dictionary, note: Array, key: Dictionary) -> Dictionary:
	var family := "muse_%s" % solo["notes"]
	var out := {"beat": float(note[0]), "key": family, "bend": 0.0, "gain": linear_to_db(float(note[2]))}
	if not solo.has("home"):
		return out
	var home := int(solo["home"])
	var cents := float(key.get("tuning_cents", 0.0)) / 100.0
	if note[1] is String:
		out["key"] = "%s_%s" % [family, note[1]]
		out["bend"] = root_near(69, key) + cents
		return out
	var want := home + semitones(int(note[1]), home, key)
	var best := -1
	for k in _streams:
		var tail: String = str(k).trim_prefix(family + "_")
		if tail.is_valid_int() and (best < 0 or absi(int(tail) - want) < absi(best - want)):
			best = int(tail)
	out["key"] = "%s_%d" % [family, best]
	out["bend"] = want - best + cents
	return out


func _process(_delta: float) -> void:
	if not _playing:
		return
	var now := MusicRhythm.beats_now()
	if now.y <= 0.0 or now.x < _start_beat - 2.0 or now.x > _start_beat + _beats + 1.0:
		stop()  # the song stopped, looped or changed under her
		return
	# Danger speeds the song up, which raises its key by the same amount.
	var song_pitch := maxf(float(MusicRhythm.clock().get("pitch_scale", 1.0)), 0.01)
	var ahead := AudioServer.get_time_to_next_mix() + AudioServer.get_output_latency()
	while not _endings.is_empty() and (_start_beat + float(_endings[0][1]) - now.x) * now.y <= ahead:
		(_endings.pop_front()[0] as AudioStreamPlayer).stop()
	while not _queue.is_empty():
		var n: Dictionary = _queue[0]
		var pitch := pow(2.0, float(n["bend"]) / 12.0) * song_pitch
		var wait_s := (_start_beat + float(n["beat"]) - now.x) * now.y - ahead
		if wait_s * pitch > LEAD_S:
			break
		_queue.pop_front()
		if wait_s >= -TOO_LATE_S:
			_sound(n, pitch, LEAD_S - wait_s * pitch, wait_s)
	if _queue.is_empty() and now.x >= _start_beat + _beats:
		_playing = false
		SoundManager.duck_music_for_dialogue(false, self)


func _sound(n: Dictionary, pitch: float, skip_s: float, wait_s: float) -> void:
	var stream: AudioStream = _streams.get(n["key"], null)
	if stream == null or _players.is_empty():
		return
	if bool(_row.get("one_voice", false)) and _last != null:
		_endings.append([_last, n["beat"]])
	var p := _players[_next_voice]
	_endings = _endings.filter(func(e): return e[0] != p)
	_next_voice = (_next_voice + 1) % _players.size()
	p.stream = stream
	p.pitch_scale = pitch
	p.volume_db = float(_row.get("level", -12.0)) + float(n["gain"])
	p.play(skip_s)
	_last = p
	played.append({"beat": n["beat"], "key": n["key"], "pitch": pitch, "volume_db": p.volume_db, "skip_s": skip_s, "wait_s": wait_s})


func _exit_tree() -> void:
	_silence()
