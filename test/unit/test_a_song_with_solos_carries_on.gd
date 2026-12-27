extends GutTest

## Every fight started battle_slime at 3.19 s, its first solo is at 27.35, and struktured's typical fight lasts 19 s.
## So a song with solos carries on from the last fight. (cowir-battle measured 56 of his fights, 2026-12-23.)

const SONG := "battle_slime"
const PLAIN := "battle_bat"
const BEAT := 60.0 / 113.01
const FIRST_SOLO := 27.351
const RUN_END := 39.032
## A Muse is booked as the fight opens; his median round 1 is 15 s, so waiting for round 2 would outlast most fights.
const LEAD_IN := 4.0


func _by_hand() -> void:
	BattleManager.turbo_mode = false
	AutogrindSystem.is_grinding = false


func before_each() -> void:
	_by_hand()
	SoundManager.stop_music()
	SoundManager._solo_song_left_at.clear()


func after_each() -> void:
	_by_hand()
	SoundManager.stop_music()
	SoundManager._solo_song_left_at.clear()


func _row() -> Dictionary:
	return MusicRhythm.tracks()[SONG]


func _next(left_at: float) -> float:
	return MusicRhythm.resume_point(_row(), left_at, float(_row()["length_s"]))


func test_it_carries_on_from_the_beat_it_was_left_on() -> void:
	for left in [5.0, 10.0, 18.3, 23.2, 41.0, 47.7]:
		var at := _next(left)
		assert_between(left - at, 0.0, BEAT + 0.001, "left at %.1f, picked up at %.3f" % [left, at])
		var beats := (at - float(_row()["offset_ms"]) / 1000.0) / BEAT
		assert_almost_eq(beats, roundf(beats), 0.01, "%.3f is not on a beat" % at)


func test_a_solo_that_was_cut_off_is_given_back_whole() -> void:
	for left in [24.5, 25.9, 28.0, 31.0, 33.0, 34.1, 38.9]:
		assert_between(FIRST_SOLO - _next(left), LEAD_IN, LEAD_IN + BEAT,
			"left at %.1f, inside the passage or its lead-in: the first solo is a lead-in away" % left)


func test_no_fight_can_start_inside_a_solo_or_its_lead_in() -> void:
	var t := 0.05
	while t < 51.0:
		var at := _next(t)
		assert_false(at > FIRST_SOLO - LEAD_IN and at < RUN_END - BEAT, "left at %.2f would start at %.2f" % [t, at])
		t += 0.25


func test_near_the_end_or_without_solos_it_starts_from_the_top() -> void:
	assert_eq(_next(50.6), 0.0)
	assert_eq(_next(0.0), 0.0)
	assert_eq(MusicRhythm.resume_point(MusicRhythm.tracks()[PLAIN], 20.0, 90.0), 0.0, "%s has no solos" % PLAIN)


## The ghosts' only solo is their choir, 1:43 into the song.
func test_a_far_solo_is_brought_near() -> void:
	var row: Dictionary = MusicRhythm.tracks()["battle_ghost"]
	var solo: Dictionary = row["solos"][0]
	var beat := 60.0 / float(row["bpm"])
	for left in [3.0, 19.0, 60.0]:
		var at := MusicRhythm.resume_point(row, left, float(row["length_s"]))
		assert_between(float(solo["start"]) - at, LEAD_IN, LEAD_IN + beat, "left at %.0f, the choir is a lead-in away" % left)
		var beats := (at - float(row["offset_ms"]) / 1000.0) / beat
		assert_almost_eq(beats, roundf(beats), 0.01, "%.3f is not on a beat" % at)
	assert_almost_eq(MusicRhythm.resume_point(row, 85.0, float(row["length_s"])), 85.0, beat + 0.001, "near enough already: it just carries on")
	assert_almost_eq(MusicRhythm.resume_point(row, 118.0, float(row["length_s"])), 118.0, beat + 0.001, "the choir is over: the fight after it hears the rest, so she doesn't come every time")


## The snakes' only solo is 14 s in, with 141 s of song after it: carrying on would keep her away for seven fights.
func test_a_long_ending_after_the_last_solo_is_not_played_out() -> void:
	var row: Dictionary = MusicRhythm.tracks()["battle_snake"]
	var length := float(row["length_s"])
	for left in [19.0, 60.0, 125.0]:
		assert_eq(MusicRhythm.resume_point(row, left, length), 0.0, "left at %.0f, more than 30 s from the end: from the top" % left)
	assert_almost_eq(MusicRhythm.resume_point(row, 140.0, length), 140.0, 60.0 / float(row["bpm"]) + 0.001, "CONTROL: a short ending is played out")
	assert_almost_eq(MusicRhythm.resume_point(row, 8.0, length), 8.0, 60.0 / float(row["bpm"]) + 0.001, "CONTROL: before the solo it carries on")


func _leave_at(track: String, seconds: float) -> void:
	SoundManager.play_music(track, false, seconds)
	assert_almost_eq(SoundManager._last_start_position, seconds, 0.01, "CONTROL: %s was seeked" % track)
	SoundManager.play_music("victory")


func test_the_next_fight_picks_the_song_up() -> void:
	SoundManager.play_music(SONG)
	var fresh: float = SoundManager._last_start_position
	assert_lt(fresh, 4.0, "the first fight of a session starts from the top")
	SoundManager.stop_music()
	SoundManager._solo_song_left_at.clear()
	_leave_at(SONG, 15.0)
	SoundManager.play_music(SONG)
	assert_between(SoundManager._last_start_position, 15.0 - BEAT, 15.6, "the second fight started over")


func test_other_songs_and_an_explicit_position_are_left_alone() -> void:
	_leave_at(PLAIN, 15.0)
	SoundManager.play_music(PLAIN)
	assert_lt(SoundManager._last_start_position, 5.0, "a song without solos starts as it always did")
	_leave_at(SONG, 15.0)
	SoundManager.play_music(SONG, true)
	assert_lt(SoundManager._last_start_position, 4.0, "the Jukebox asks for the song itself, from its start")
	SoundManager.stop_music()
	SoundManager.play_music(SONG, false, 25.0)
	assert_almost_eq(SoundManager._last_start_position, 25.0, 0.01, "a pause menu's own position wins")


func test_turbo_and_the_grind_neither_move_the_song_nor_get_it() -> void:
	for how in ["turbo", "grind"]:
		_by_hand()
		SoundManager._solo_song_left_at.clear()
		_leave_at(SONG, 15.0)
		var by_hand: float = SoundManager._solo_song_left_at[SONG]
		BattleManager.turbo_mode = how == "turbo"
		AutogrindSystem.is_grinding = how == "grind"
		SoundManager.play_music(SONG)
		assert_lt(SoundManager._last_start_position, 4.0, "%s was given the song's place" % how)
		SoundManager.stop_music()
		_leave_at(SONG, 44.0)
		assert_eq(SoundManager._solo_song_left_at[SONG], by_hand, "%s moved the song's place" % how)
