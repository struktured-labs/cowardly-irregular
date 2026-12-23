extends GutTest

## struktured, 2026-12-23: "the muse ABSOLUTELY must correlate with the song". They landed anywhere in the beat, and the picture, the notes and the bobbing each kept their own time.

const ROW := {"frame_width": 128, "frame_height": 128, "fps": 6, "animations": {"idle": {"start": 0, "end": 1}, "play": {"start": 2, "end": 5}}}

var _pos: float = 0.0
var _speed: float


func before_each() -> void:
	_speed = Engine.time_scale
	var img := Image.create(128 * 6, 128, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	MuseCameo._frames = {}
	for id in MuseSystem.roster():
		MuseCameo._frames[id] = MuseCameo.cut(ImageTexture.create_from_image(img), ROW)
	MusicRhythm.reset_for_tests()


func after_each() -> void:
	Engine.time_scale = _speed
	MuseCameo._frames = {}
	MusicRhythm.reset_for_tests()


## A bed at `bpm` whose first beat is 0.2 s in, now at `at` seconds.
func _bed(bpm: float, at: float) -> void:
	_pos = at
	MusicRhythm._tracks = {"probe": {"bpm": bpm, "offset_ms": 200.0}}
	MusicRhythm.set_clock_for_tests(func() -> Dictionary: return {"stem": "probe", "position_s": _pos, "pitch_scale": 1.0, "length_s": 0.0})


func _muse(id: String, quick: bool = false) -> MuseCameo:
	var m := MuseCameo.new()
	add_child_autofree(m)
	m.set_process(false)
	m.setup(id, MuseCameo._frames[id], str(MuseSystem.muse(id).get("target", "party")) != "enemies", quick, 213.0, 1072.0, 628.0, [])
	return m


## Beats of the bed at `sec` after she was called.
func _beats(bpm: float, began: float, sec: float) -> float:
	return (began + sec - 0.2) * bpm / 60.0


func _off_beat(b: float) -> float:
	return absf(b - roundf(b))


func test_arrival_and_leaving_land_on_the_beat() -> void:
	for bpm in [78.0, 87.0, 100.0, 183.0]:
		for began in [0.0, 1.03, 7.77, 31.4]:
			for quick in [false, true]:
				_bed(bpm, began)
				var m := _muse("dolce", quick)
				var beat: float = 60.0 / bpm
				var lands: float = m._wait + m._arrive
				assert_lt(m._wait, beat, "%s bpm: she waits less than one beat" % bpm)
				assert_almost_eq(_off_beat(_beats(bpm, began, lands)), 0.0, 0.01, "%s bpm from %s s: her arrival ends on a beat" % [bpm, began])
				assert_almost_eq(_off_beat(_beats(bpm, began, lands + m._play)), 0.0, 0.01, "and she starts to leave on one")
				var want := 2 if quick else (8 if beat * 8.0 <= 4.001 else 4)
				assert_eq(roundi(m._play / beat), want, "%s bpm: two bars, one when two pass 4 s, two beats at 4x" % bpm)
				m.free()


## A track that drifts: every landing and leaving is checked against the shipped table's own map, not a steady tempo.
func test_a_track_that_drifts_is_followed() -> void:
	MusicRhythm.reset_for_tests()
	var stem := ""
	for k in MusicRhythm.tracks():
		if not (MusicRhythm.tracks()[k].get("tempo_map", null) as Variant) in [null, []]:
			stem = k
			break
	assert_ne(stem, "", "CONTROL: the table has a drifting track")
	var row: Dictionary = MusicRhythm.tracks()[stem]
	for began in [3.0, 20.0, 41.7]:
		_pos = began
		MusicRhythm.set_clock_for_tests(func() -> Dictionary: return {"stem": stem, "position_s": _pos})
		var m := _muse("basso")
		assert_gt(m._beat_sec, 0.0, "CONTROL: %s at %s s has a beat to follow" % [stem, began])
		while m.beat(m.t)[0] in ["wait", "arrive"]:
			_pos += 0.005
			m.advance(0.005)
		assert_lt(_off_beat(MusicRhythm._beats_at(row, _pos * 1000.0).x), 0.05, "%s: she lands on its beat" % stem)
		while m.beat(m.t)[0] == "play":
			_pos += 0.005
			m.advance(0.005)
		assert_lt(_off_beat(MusicRhythm._beats_at(row, _pos * 1000.0).x), 0.05, "%s: and leaves on one" % stem)
		m.free()


func test_the_sound_is_handed_the_same_length() -> void:
	_bed(100.0, 3.0)
	var m := _muse("basso")
	var told: Array = []
	m.landed.connect(func(beats, beat_sec): told.append([beats, beat_sec]))
	while m.beat(m.t)[0] != "leave" and m.t < 20.0:
		_pos += 0.01
		m.advance(0.01)
	assert_eq(told.size(), 1, "she lands once")
	assert_eq(told[0][0], 4, "one bar at 100 bpm, since two would take 4.8 s")
	assert_almost_eq(told[0][1], 0.6, 0.001, "of 0.6 s beats")


func test_called_off_she_ends_on_a_beat() -> void:
	_bed(120.0, 3.0)
	var m := _muse("basso")
	m.advance(m._wait + m._arrive + 0.7)
	m.bow_out()
	assert_almost_eq(m._play, 1.0, 0.001, "0.7 s in at 120 bpm, so she finishes the second beat")


func test_called_off_on_her_way_in_she_plays_one_beat() -> void:
	_bed(120.0, 3.0)
	var m := _muse("basso")
	m.advance(m._wait + m._arrive * 0.5)
	assert_eq(m.beat(m.t)[0], "arrive", "CONTROL: seen, not landed")
	var told: Array = []
	m.landed.connect(func(beats, _sec): told.append(beats))
	m.bow_out()
	while m.beat(m.t)[0] != "gone" and m.t < 9.0:
		_pos += 0.02
		m.advance(0.02)
	assert_eq(told, [1], "a tune of 0 beats would sound the no-song chime as she turns to go")


func test_two_of_them_joke_in_whole_beats() -> void:
	_bed(120.0, 3.0)
	var straight: float = _muse("basso")._play
	assert_almost_eq(straight - _muse("stacc")._play, 0.5, 0.001, "Stacc is off one beat early")
	assert_almost_eq(_muse("rubato")._play - straight, 0.5, 0.001, "Rubato stays one more")


func test_the_picture_strikes_on_the_beat() -> void:
	_bed(120.0, 3.0)
	var m := _muse("basso")
	var strikes: Array = []
	var last := -1
	while m.beat(m.t)[0] != "gone" and strikes.size() < 40 and m.t < 20.0:
		_pos += 0.01
		m.advance(0.01)
		if m.figure.animation == &"play" and m.beat(m.t)[0] == "play":
			if m.figure.frame == 0 and last != 0:
				strikes.append(_off_beat(_beats(120.0, 3.0, m.t)))
			last = m.figure.frame
	assert_eq(strikes.size(), 8, "two bars at 120 bpm are eight beats, one time through the picture on each")
	for s in strikes:
		assert_lt(s, 0.05, "and each starts on the beat")


func test_caesura_strikes_once() -> void:
	_bed(120.0, 3.0)
	var m := _muse("caesura")
	var firsts := 0
	var last := -1
	while m.beat(m.t)[0] in ["wait", "arrive", "play"]:
		_pos += 0.01
		m.advance(0.01)
		if m.beat(m.t)[0] == "play":
			firsts += 1 if m.figure.frame == 0 and last != 0 else 0
			last = m.figure.frame
	assert_eq(firsts, 1, "one strike on the beat, then nothing until it has rung out")
	assert_eq(last, 3, "holding her last frame")


func test_nothing_to_hear_keeps_her_own_time() -> void:
	MusicRhythm._tracks = {"probe": {"bpm": 120.0, "offset_ms": 0.0}}
	MusicRhythm.set_clock_for_tests(func() -> Dictionary: return {})
	assert_eq([_muse("dolce")._wait, _muse("dolce").total()], [0.0, MuseCameo.ARRIVE + MuseCameo.PLAY + MuseCameo.LEAVE], "no bed")
	MusicRhythm.set_clock_for_tests(func() -> Dictionary: return {"stem": "unmeasured", "position_s": 4.0})
	assert_eq(_muse("dolce")._beat_sec, 0.0, "a bed with no row")
	_bed(400.0, 1.0)
	assert_eq(_muse("dolce")._beat_sec, 0.0, "a tempo nobody could follow")


func test_a_slow_frame_does_not_lose_the_beat() -> void:
	_bed(120.0, 3.0)
	var m := _muse("basso")
	for i in 20:
		_pos += 0.05
		m.advance(0.05 if i % 5 else 0.0)
	assert_almost_eq(m.t, 1.0, 0.03, "0.2 s of frames went missing and she is back on the song")


## How far from a beat each new strike fell, while the song moves `song` and her clock `mine` a frame.
func _strikes(m: MuseCameo, bpm: float, song: float, mine: float, frames: int) -> Array:
	var out: Array = []
	for i in frames:
		var was := floorf(m._pulse())
		_pos += song
		m.advance(mine)
		if m.beat(m.t)[0] == "play" and floorf(m._pulse()) > was:
			out.append(fposmod((_pos - 0.2) * bpm / 60.0, 1.0) * 60.0 / bpm)
	return out


## cowir-battle: one ~220 ms frame at 183 bpm left her between beats until she went.
func test_a_long_frame_or_a_loop_leaves_her_on_a_beat() -> void:
	for jump in [0.3, 0.22, -17.13]:
		_bed(183.0, 30.0)
		var m := _muse("basso")
		_strikes(m, 183.0, 0.016, 0.016, int((m._wait + m._arrive) / 0.016) + 4)
		_pos += jump
		m.advance(0.05)
		var after := _strikes(m, 183.0, 0.016, 0.016, 60)
		assert_gt(after.size(), 0, "CONTROL: she struck again after a %s s jump" % jump)
		for s in after:
			assert_lt(s, 0.02, "a %s s jump: every later strike is within a frame of the beat (%.3f s)" % [jump, s])
		m.free()


## The TV: 90 ms of song a frame, of which her clock is given 50.
func test_a_slow_tv_does_not_settle_late() -> void:
	_bed(87.0, 30.0)
	var m := _muse("basso")
	var hits := _strikes(m, 87.0, 0.09, 0.05, 40)
	assert_gt(hits.size(), 1, "CONTROL: she struck")
	for s in hits:
		assert_lt(s, 0.091, "each strike shows on the first frame after its beat (%.3f s)" % s)


func test_a_song_that_speeds_up_takes_her_along() -> void:
	_bed(120.0, 30.0)
	var pitch := [1.0]
	MusicRhythm.set_clock_for_tests(func() -> Dictionary: return {"stem": "probe", "position_s": _pos, "pitch_scale": pitch[0], "length_s": 0.0})
	var m := _muse("basso")
	_strikes(m, 120.0, 0.016, 0.016, int((m._wait + m._arrive) / 0.016) + 4)
	pitch[0] = 1.15
	var hits := _strikes(m, 120.0, 0.016 * 1.15, 0.016, 60)
	assert_gt(hits.size(), 0, "CONTROL: she struck after the change")
	for s in hits:
		assert_lt(s, 0.03, "danger speeds the bed up mid-tune and she stays on it (%.3f s)" % s)


func test_a_muted_bed_is_not_heard() -> void:
	var sm := get_node("/root/SoundManager")
	assert_false(sm.music_can_be_heard(), "CONTROL: nothing is playing under test")
	MusicRhythm.reset_for_tests()
	assert_eq(MusicRhythm.beats_now(), Vector2.ZERO, "so there is no beat to follow")
