extends GutTest

## struktured, 2026-12-23: "the muse ABSOLUTELY must correlate with the song". While she plays, the song's own solo is lifted, and nothing else in the song changes.

const SOLOS := [{"start": 4.0, "end": 6.0, "beats": 4, "instrument": "flute"}, {"start": 8.0, "end": 9.0, "beats": 2, "instrument": "flute", "pickup": 7.7}]
const BED := "res://assets/audio/music/battle_slime.ogg"

var _lift: SoloLift
var _pair: AudioStreamSynchronized


func before_each() -> void:
	MusicRhythm.reset_for_tests()
	MusicRhythm._tracks = {"probe": {"bpm": 120.0, "offset_ms": 0.0, "solos": SOLOS}, "plain": {"bpm": 120.0, "offset_ms": 0.0}}
	_lift = SoloLift.new()
	add_child_autofree(_lift)
	var bed: AudioStreamOggVorbis = load(BED)
	_pair = SoloLift.pair(bed, bed.duplicate()) as AudioStreamSynchronized


func after_each() -> void:
	MusicRhythm.reset_for_tests()


func _levels() -> Array:
	return [snappedf(db_to_linear(_pair.get_sync_stream_volume(0)), 0.01), snappedf(db_to_linear(_pair.get_sync_stream_volume(1)), 0.01)]


## Runs the song past the lift in 20 ms looks and returns [bed, lifted] at `to`.
func _run(from: float, to: float, stem: String = "probe") -> Array:
	var at := from
	while at < to:
		_lift.follow({"stem": stem, "position_s": at, "pitch_scale": 1.0}, 0.02)
		at += 0.02
	return _levels()


func test_only_the_chosen_solo_is_lifted() -> void:
	assert_not_null(_pair, "CONTROL: two files of one length make a pair")
	assert_eq(_levels(), [1.0, 0.0], "a fight opens on the bed alone")
	_lift.choose("probe", 1, _pair)
	assert_eq(_run(4.5, 5.0), [1.0, 0.0], "solo 0 was not chosen, so it stays as it is")
	assert_eq(_run(7.0, 7.7), [0.0, 1.0], "forward by the pick-up, not by the landing")
	assert_eq(_run(8.0, 9.4), [0.0, 1.0], "the last note rings")
	assert_eq(_run(9.4, 10.0), [1.0, 0.0], "then the bed has the song back")


func test_the_two_copies_never_sum_to_more_than_the_song() -> void:
	_lift.choose("probe", 0, _pair)
	var worst := 0.0
	var at := 3.5
	while at < 7.5:
		_lift.follow({"stem": "probe", "position_s": at, "pitch_scale": 1.0}, 0.02)
		worst = maxf(worst, absf(db_to_linear(_pair.get_sync_stream_volume(0)) + db_to_linear(_pair.get_sync_stream_volume(1)) - 1.0))
		at += 0.02
	assert_lt(worst, 0.001, "one song's worth of level at every moment of the fades")


func test_a_dropped_solo_gives_the_song_back_softly() -> void:
	_lift.choose("probe", 0, _pair)
	assert_eq(_run(3.8, 5.0), [0.0, 1.0], "CONTROL: it is up")
	_lift.drop()
	var after := _run(5.0, 5.1)
	assert_between(after[1], 0.1, 0.9, "a fade, not a cut")
	assert_eq(_run(5.1, 5.6), [1.0, 0.0], "and all the way back")


func test_another_song_ends_it_without_touching_the_outgoing_one() -> void:
	_lift.choose("probe", 0, _pair)
	_run(3.8, 5.0)
	_run(0.0, 0.1, "plain")
	assert_eq(_levels(), [0.0, 1.0], "the old song fades out as it sounded")
	assert_false(_lift.is_processing(), "and nothing is left running")


func test_songs_without_solos_or_a_copy_play_as_they_always_did() -> void:
	var bed: AudioStream = load(BED)
	assert_eq(SoloLift.wrap(bed, "plain", {}), bed, "no solos")
	assert_eq(SoloLift.wrap(bed, "probe", {}), bed, "solos, but no lifted file")


func test_copies_of_different_length_are_never_paired() -> void:
	var bed: AudioStreamOggVorbis = load(BED)
	var other: AudioStreamOggVorbis = load("res://assets/audio/music/boss_rat_king.ogg")
	assert_eq(SoloLift.pair(bed, other), bed, "they would part at the first loop")


func test_every_song_with_solos_ships_a_lifted_copy_that_matches_it() -> void:
	MusicRhythm.reset_for_tests()
	var checked := 0
	for stem in MusicRhythm.tracks():
		if (MusicRhythm.tracks()[stem] as Dictionary).get("solos", []).is_empty():
			continue
		checked += 1
		assert_true(SoloLift.wrap(load("res://assets/audio/music/%s.ogg" % stem), stem, {}) is AudioStreamSynchronized, "%s has solos but no matching %s%s.ogg" % [stem, SoloLift.DIR, stem])
	assert_gt(checked, 0, "CONTROL: the table has a song with solos")


func test_a_muse_s_solo_reaches_the_song_that_is_playing() -> void:
	MusicRhythm.reset_for_tests()
	SoundManager.play_music("battle_slime")
	SoundManager.lift_solo("battle_slime", 0)
	var lift: Variant = SoundManager.get("_solo_lift")
	assert_true(is_instance_valid(lift) and lift._pair == SoundManager._music_player.stream and lift._parts.size() == 1, "the lift holds the stream that is playing")
	SoundManager.drop_solo()
	SoundManager.stop_music()


func test_a_song_keeps_one_pair_for_the_session() -> void:
	MusicRhythm.reset_for_tests()
	var bed: AudioStream = load(BED)
	var kept := {}
	var first := SoloLift.wrap(bed, "battle_slime", kept)
	assert_true(first is AudioStreamSynchronized, "CONTROL: it is a pair")
	if not (first is AudioStreamSynchronized):
		return
	SoloLift.set_mix(first, 1.0)
	assert_eq(SoloLift.wrap(bed, "battle_slime", kept), first, "never a new one, so none is freed while the mixer still plays it")
	assert_almost_eq(db_to_linear(first.get_sync_stream_volume(1)), 0.0, 0.001, "and it always starts on the bed")
