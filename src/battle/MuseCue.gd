class_name MuseCue
extends Node

## #502: a booked Muse waits for her solo (struktured 2026-12-23: "the muse ABSOLUTELY must correlate with the song").
## BattleManager books; this watches the song itself, never a timer: danger speeds the bed up, and a pause or a loop moves it.

## This solo will be played: tracks[track]["solos"][index] of music_rhythm.json, CHOOSE_SEC before its first note, for the sound to line up.
signal solo_chosen(track: String, index: int)
## The fight ended or the music changed with a chosen solo unfinished: the song goes back to itself.
signal solo_dropped
## Bring this act's Muse on now: her arrival ends where the act begins.
signal due(act: Dictionary)
## The act's first beat: her effect and her caption land here, with or without a figure on stage.
signal lands(act: Dictionary)

const CHOOSE_SEC := 1.0
## A booking later than this before a solo takes the next one.
const TOO_LATE_SEC := 0.6
## A step back or a leap further than this is a seek or a loop, not a slow frame.
const JUMP_SEC := 1.5

var _booked: bool = false
var _choosing: Array = []
var _coming: Array = []
var _landing: Array = []
var _until: float = -1.0
var _stem: String = ""
var _pos: float = 0.0
var _looked_ms: int = -1
## Real milliseconds; a test sets its own to stand for a slow frame.
var ticks_ms: Callable = Time.get_ticks_msec


func book() -> void:
	_booked = true


func cancel() -> void:
	_booked = false
	_drop()


## True while a solo has been picked and its last note has not sounded.
func on_a_solo() -> bool:
	return _until >= 0.0


func _drop() -> void:
	var was := on_a_solo()
	_choosing = []
	_coming = []
	_landing = []
	_until = -1.0
	if was:
		solo_dropped.emit()


func _process(_delta: float) -> void:
	if _booked or on_a_solo():
		look(MusicRhythm.heard_now())


## One look at the song: {stem, position_s, pitch_scale}, or {} when there is nothing to hear.
func look(now: Dictionary) -> void:
	if now.is_empty():
		_drop()
		return
	var stem := str(now["stem"])
	var pos := float(now["position_s"])
	var pitch := float(now["pitch_scale"])
	## A slow frame moves the song by the real time it took; only a leap past that is a seek or a loop.
	var ms: int = ticks_ms.call()
	var waited := 0.0 if _looked_ms < 0 else maxf(float(ms - _looked_ms) / 1000.0, 0.0)
	_looked_ms = ms
	if on_a_solo() and (stem != _stem or pos < _pos - 0.25 or pos > _pos + JUMP_SEC + waited * pitch):
		_drop()
	_stem = stem
	_pos = pos
	if _booked and not on_a_solo():
		_pick(pos, pitch)
	while not _choosing.is_empty() and float(_choosing[0][0]) - pos <= CHOOSE_SEC * pitch:
		solo_chosen.emit(stem, int(_choosing.pop_front()[2]))
	while not _coming.is_empty() and float(_coming[0]["entry"]) - pos <= MuseCameo.ARRIVE * pitch:
		var act: Dictionary = _coming.pop_front()
		_landing.append(act)
		due.emit(act)
	while not _landing.is_empty() and pos >= float(_landing[0]["start"]):
		lands.emit(_landing.pop_front())
	if on_a_solo() and pos >= _until:
		_until = -1.0


func _pick(pos: float, pitch: float) -> void:
	var acts := MusicRhythm.acts_ahead(_stem, pos + TOO_LATE_SEC * pitch)
	if acts.is_empty() or float(acts[0]["entry"]) - pos > CHOOSE_SEC * pitch:
		return
	_booked = false
	_coming = acts
	_until = float(acts[-1]["end"])
	for act in acts:
		_choosing.append_array(act["parts"])
