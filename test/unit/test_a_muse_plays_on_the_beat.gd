extends GutTest

## struktured asked to hear the Muses with the music, "so I can see if it lines up right". They landed anywhere in the beat, and the picture, the notes and the bobbing each kept their own time.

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
	for bpm in [78.0, 120.0, 147.3, 190.0]:
		for began in [0.0, 1.03, 7.77, 31.4]:
			for quick in [false, true]:
				_bed(bpm, began)
				var m := _muse("dolce", quick)
				var beat: float = 60.0 / bpm
				var lands: float = m._wait + m._arrive
				assert_lt(m._wait, beat, "%s bpm: she waits less than one beat" % bpm)
				assert_almost_eq(_off_beat(_beats(bpm, began, lands)), 0.0, 0.01, "%s bpm from %s s: her arrival ends on a beat" % [bpm, began])
				assert_almost_eq(_off_beat(_beats(bpm, began, lands + m._play)), 0.0, 0.01, "and she starts to leave on one")
				assert_gte(roundi(m._play / beat), 1 if quick else 2, "she plays at least %d" % (1 if quick else 2))
				assert_lt(absf(m._play - (MuseCameo.SHORT_PLAY if quick else MuseCameo.PLAY)), beat * 1.01, "for about as long as she always did")
				m.free()


func test_the_picture_strikes_on_the_beat() -> void:
	_bed(120.0, 3.0)
	var m := _muse("basso")
	var strikes: Array = []
	var last := -1
	while m.beat(m.t)[0] != "gone" and strikes.size() < 40:
		_pos += 0.01
		m.advance(0.01)
		if m.figure.animation == &"play" and m.beat(m.t)[0] == "play":
			if m.figure.frame == 0 and last != 0:
				strikes.append(_off_beat(_beats(120.0, 3.0, m.t)))
			last = m.figure.frame
	assert_eq(strikes.size(), 3, "1.5 s at 120 bpm is three beats, one time through the picture on each")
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
	var before := m.t
	_pos = 0.1
	m.advance(0.02)
	assert_almost_eq(m.t, before + 0.02, 0.001, "a bed that loops or changes does not drag her with it")


func test_a_muted_bed_is_not_heard() -> void:
	var sm := get_node("/root/SoundManager")
	assert_false(sm.music_can_be_heard(), "CONTROL: nothing is playing under test")
	MusicRhythm.reset_for_tests()
	assert_eq(MusicRhythm.beats_now(), Vector2.ZERO, "so there is no beat to follow")
