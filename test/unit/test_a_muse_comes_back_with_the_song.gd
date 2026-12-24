extends GutTest

## battle_slime is 51 s and its last solo ends at 39, so a long fight hears it more than once. A Muse called after the last solo
## waits for the song to come round, and the song's own solo steps forward for her again (asked by cowir-adhoc, 38823).

const SONG := "battle_slime"

var _pos: float = 0.0
var _length: float = 0.0
var _lift: SoloLift
var _pair: AudioStreamSynchronized
var _landed: Array = []
var _dropped: int = 0


func before_each() -> void:
	MusicRhythm.reset_for_tests()
	_length = float(MusicRhythm.tracks()[SONG]["length_s"])
	MusicRhythm.set_clock_for_tests(func() -> Dictionary: return {"stem": SONG, "position_s": fmod(_pos, _length), "pitch_scale": 1.0, "length_s": _length})
	_landed = []
	_dropped = 0
	_lift = SoloLift.new()
	add_child_autofree(_lift)
	var bed: AudioStreamOggVorbis = load("res://assets/audio/music/%s.ogg" % SONG)
	_pair = SoloLift.pair(bed, bed.duplicate()) as AudioStreamSynchronized


func after_each() -> void:
	MusicRhythm.reset_for_tests()


func _cue() -> MuseCue:
	var c := MuseCue.new()
	add_child_autofree(c)
	c.set_process(false)
	c.solo_chosen.connect(func(track, i): _lift.choose(track, i, _pair))
	c.solo_dropped.connect(func():
		_dropped += 1
		_lift.drop())
	c.lands.connect(func(act): _landed.append([_pos, act["instrument"]]))
	return c


## Runs cue and lift over song time that keeps counting past the loop; returns when the lifted copy was up, as [from, to] pairs.
func _play(c: MuseCue, from: float, to: float) -> Array:
	var up: Array = []
	_pos = from
	while _pos < to:
		c.look(MusicRhythm.heard_now())
		_lift.follow({"stem": SONG, "position_s": fmod(_pos, _length), "pitch_scale": 1.0}, 0.02)
		if db_to_linear(_pair.get_sync_stream_volume(SoloLift.LIFTED)) > 0.5:
			if up.is_empty() or _pos - float(up[-1][1]) > 0.1:
				up.append([_pos, _pos])
			up[-1][1] = _pos
		_pos += 0.02
	return up


func test_called_after_the_last_solo_she_comes_when_the_song_comes_round() -> void:
	var solos: Array = MusicRhythm.tracks()[SONG]["solos"]
	var c := _cue()
	c.book()
	var up := _play(c, float(solos[-1]["end"]) + 1.0, _length * 2.0)
	assert_eq(_landed.map(func(l): return l[1]), ["flute", "guitar"], "both of the slime song's Muses, in its second round")
	if _landed.size() == 2:
		assert_almost_eq(float(_landed[0][0]), _length + float(solos[0]["start"]), 0.05, "on the first solo's first beat")
	assert_eq(up.size(), 2, "the flute, then flute into guitar as one: %s" % str(up))
	assert_eq(_dropped, 0)


func test_a_round_nobody_was_called_for_plays_as_the_song_is() -> void:
	var c := _cue()
	c.book()
	assert_eq(_play(c, 5.0, _length).size(), 2, "CONTROL: her own round has its solos forward")
	_landed = []
	assert_eq(_play(c, _length, _length * 2.0), [], "the next one, with nobody on, is the plain song")
	assert_eq(_landed, [])
