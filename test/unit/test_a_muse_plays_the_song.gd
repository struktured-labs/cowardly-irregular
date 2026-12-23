extends GutTest

## struktured, 2026-12-23: "the muse ABSOLUTELY must correlate with the song". Her solo is in its key and on its beat, at any tempo, on late frames too.

const TRACK := "zz_probe_song"
const F_MAJOR := {"root": 5, "mode": "major", "confidence": 0.9, "tuning_cents": 0.0}

var _solo: MuseSolo = null
var _t: float = 0.0
var _pitch: float = 1.0


func before_each() -> void:
	_t = 0.0
	_pitch = 1.0
	MusicRhythm.set_clock_for_tests(func(): return {"stem": TRACK, "position_s": _t, "pitch_scale": _pitch, "length_s": 600.0})
	_song(120.0, F_MAJOR)
	_solo = MuseSolo.new()
	add_child_autofree(_solo)
	_solo.set_process(false)


func after_each() -> void:
	_solo.stop()
	MusicRhythm.tracks().erase(TRACK)
	MusicRhythm.reset_for_tests()


func _song(bpm: float, key: Dictionary) -> void:
	MusicRhythm.tracks()[TRACK] = {"bpm": bpm, "offset_ms": 0.0, "beats_per_bar": 4, "key": key}


## Plays the whole stay in steps of `frame` seconds, from beat 16. Returns the notes, each with the song beat it SOUNDS on.
func _run(muse: String, bpm: float, frame: float, beats: int = 8) -> Array:
	_t = 16.0 * 60.0 / bpm
	assert_true(_solo.play(muse, beats), "PREMISE: %s has a song to follow" % muse)
	var heard: Array = []
	for i in ceili((beats + 1) * 60.0 / bpm / frame):
		var before := _solo.played.size()
		if i > 0:
			_t += frame * _pitch
			_solo._process(frame)
		for n in _solo.played.slice(before if i > 0 else 0):
			heard.append(n)
	return heard


func test_every_muse_has_a_score_and_every_note_of_it_a_recording() -> void:
	for id in MuseSystem.roster():
		for root in 12:
			_song(120.0, {"root": root, "mode": "minor" if root % 2 else "major", "confidence": 0.9})
			_solo.played.clear()
			var notes := _run(str(id), 120.0, 0.05)
			assert_eq(notes.size(), (MuseSolo.solo_for(str(id))["score"] as Array).size(), "%s in key %d lost notes" % [id, root])
			for n in notes:
				assert_not_null(_solo._streams.get(n["key"]), "%s: no recording %s" % [id, n["key"]])


func test_every_note_sounds_on_its_beat_at_any_tempo_and_on_late_frames() -> void:
	for bpm in [78.0, 87.0, 113.0, 183.0]:
		for frame in [0.016, 0.033, 0.09]:
			for muse in ["glissy", "brava", "dolce"]:
				_song(bpm, F_MAJOR)
				_solo.played.clear()
				for n in _run(muse, bpm, frame):
					if n["beat"] < 0.01:
						continue  # the landing itself: there is no earlier frame to start it from
					# What is left of the file's silence, at the pitch it plays at, must be exactly the time to the beat.
					assert_almost_eq((MuseSolo.LEAD_S - n["skip_s"]) / n["pitch"], n["wait_s"], 0.0005, "%s %s bpm %s s: beat %s" % [muse, bpm, frame, n["beat"]])
					assert_true(n["wait_s"] >= 0.0, "%s at %s bpm, %s s frames: beat %s was started late" % [muse, bpm, frame, n["beat"]])


func test_she_plays_in_the_key_of_the_song() -> void:
	for mode in ["major", "minor"]:
		for root in 12:
			var key := {"root": root, "mode": mode, "confidence": 0.9}
			var allowed: Array = (MuseSolo.MAJOR if mode == "major" else MuseSolo.MINOR).map(func(s): return (s + root) % 12)
			_song(120.0, key)
			for muse in ["dolce", "brava", "basso", "rubato", "tutti", "glissy"]:
				_solo.played.clear()
				for n in _run(muse, 120.0, 0.05):
					var tail: String = str(n["key"]).get_slice("_", 2)
					if not tail.is_valid_int():
						continue
					var sounded := int(tail) + 12.0 * log(n["pitch"]) / log(2.0)
					assert_true(posmod(roundi(sounded), 12) in allowed, "%s played %.2f, outside %s %d" % [muse, sounded, mode, root])
					assert_true(absf(12.0 * log(n["pitch"]) / log(2.0)) <= 6.0, "%s bends a recording too far to sound like her instrument" % muse)


func test_an_unsure_key_keeps_to_the_root_and_fifth() -> void:
	_song(120.0, {"root": 2, "mode": "major", "confidence": 0.2})
	for n in _run("dolce", 120.0, 0.05):
		var pc := posmod(roundi(int(str(n["key"]).get_slice("_", 2)) + 12.0 * log(n["pitch"]) / log(2.0)), 12)
		assert_true(pc in [2, 9], "note %d is neither D nor A" % pc)


func test_danger_lifts_her_with_the_song() -> void:
	var calm := _run("dolce", 120.0, 0.05)
	_solo.played = []
	_pitch = 1.15
	var tense := _run("dolce", 120.0, 0.05)
	assert_almost_eq(float(tense[1]["pitch"]) / float(calm[1]["pitch"]), 1.15, 0.001, "a sped-up song is a higher song; she must rise with it")


func test_a_shorter_stay_plays_fewer_beats_and_stop_ends_it_and_the_dip() -> void:
	var notes := _run("brava", 120.0, 0.05, 2)
	assert_true(notes.size() > 1 and notes.all(func(n): return n["beat"] < 2.0), "two beats of stay, two beats of solo")
	assert_false(_solo.is_playing(), "and it ends by itself")
	_t = 32.0
	_solo.play("brava", 8)
	assert_true(SoundManager.is_music_ducked_for_dialogue(), "the song steps back under her")
	_solo.stop()
	assert_false(SoundManager.is_music_ducked_for_dialogue(), "and returns when she is called off")
	await get_tree().create_timer(MuseSolo.RING_OUT_S + 0.15, true, false, true).timeout
	assert_true(_solo._players.all(func(p): return not p.playing), "no note rings on over the victory music")


func test_one_muse_leaving_does_not_silence_the_next() -> void:
	_t = 8.0
	_solo.play("brava", 8)
	_solo.play("basso", 8)
	_solo.stop("brava")
	assert_true(_solo.is_playing(), "Brava's goodbye must not stop Basso, who landed on the same beat")
	_solo.stop("basso")
	assert_false(_solo.is_playing())


func test_her_notes_are_loaded_before_she_lands() -> void:
	_solo.prepare("brava")
	var loaded: Dictionary = _solo._streams
	assert_gt(loaded.size(), 3, "PREMISE: a family of notes")
	_t = 8.0
	_solo.play("brava", 8)
	assert_true(is_same(loaded, _solo._streams), "the landing frame loaded them again")


func test_no_song_or_no_key_leaves_her_silent() -> void:
	_song(120.0, {})
	assert_false(_solo.play("dolce", 8), "a tune in a guessed key could clash")
	assert_true(_solo.play("stacc", 8), "a drum has no key to get wrong")
	_solo.stop()
	MusicRhythm.tracks().erase(TRACK)
	assert_false(_solo.play("stacc", 8), "no beat to follow")
	_song(120.0, F_MAJOR)
	assert_false(_solo.play("dolce", 0), "she never landed")
