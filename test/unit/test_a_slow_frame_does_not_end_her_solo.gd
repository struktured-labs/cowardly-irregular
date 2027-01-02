extends GutTest

## A frame that stalls 2 s mid-solo moved the song 2 s and MuseCue read it as a seek: the solo went back to the bed early (music sweep 2027-01-01: Warden 118.79 of 120.61, snake 17.19 of 18.47).

const SOLOS := [{"start": 20.0, "end": 26.0, "beats": 12, "instrument": "flute"}]

var _pos: float = 0.0
var _ms: int = 100000
var _dropped: int = 0


func before_each() -> void:
	MusicRhythm.reset_for_tests()
	MusicRhythm._tracks = {"probe": {"bpm": 120.0, "offset_ms": 0.0, "solos": SOLOS}}
	MusicRhythm.set_clock_for_tests(func() -> Dictionary: return {"stem": "probe", "position_s": _pos, "pitch_scale": 1.0, "length_s": 60.0})
	_pos = 0.0
	_ms = 100000
	_dropped = 0


func after_each() -> void:
	MusicRhythm.reset_for_tests()


func _cue() -> MuseCue:
	var c := MuseCue.new()
	add_child_autofree(c)
	c.set_process(false)
	c.ticks_ms = func() -> int: return _ms
	c.solo_dropped.connect(func(): _dropped += 1)
	return c


## The song and the real clock move together from `from` to `to`, a look every 20 ms.
func _play(c: MuseCue, from: float, to: float) -> void:
	_pos = from
	while _pos < to:
		c.look(MusicRhythm.heard_now())
		_pos += 0.02
		_ms += 20


func _into_the_solo() -> MuseCue:
	var c := _cue()
	c.book()
	_play(c, 18.0, 22.0)
	assert_true(c.on_a_solo(), "PRECONDITION: the flute solo was chosen and is under way")
	return c


func test_a_two_second_stall_keeps_the_solo() -> void:
	var c := _into_the_solo()
	_ms += 2000  # the frame took 2 s, and the song moved 2 s with it
	_play(c, _pos + 2.0, 24.5)
	assert_eq(_dropped, 0, "a slow frame is not a seek: her solo must play to its end")
	assert_true(c.on_a_solo(), "still on the solo at 24.5 s, before its 26 s end")


func test_a_seek_of_the_same_size_still_ends_it() -> void:
	var c := _into_the_solo()
	_play(c, _pos + 2.0, 24.5)  # no real time passed: the song itself jumped
	assert_eq(_dropped, 1, "CONTROL: a 2 s leap with no time behind it is a seek, and the solo goes back to the bed")


func test_a_stall_shorter_than_the_leap_still_ends_it() -> void:
	var c := _into_the_solo()
	_ms += 200  # 0.2 s passed but the song moved 2.5 s: more than the stall explains
	_play(c, _pos + 2.5, 25.5)
	assert_eq(_dropped, 1, "a leap past the real time that passed is still a seek")
