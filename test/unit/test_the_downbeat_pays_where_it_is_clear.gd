extends GutTest

## 16 of World 1's fight songs paid no downbeat: their bar leans to another beat for a stretch, so the song as a whole was unsure.
## Where the mix and the separated drums, bass and chords agree for 12 bars or more, the downbeat now pays in that stretch only.

const SONG := "__stretch_120"
const MIN_SECONDS := 12 * 4 * 60.0 / 210.0  # 12 bars of the fastest song we ship


func before_each() -> void:
	MusicMechanics.enabled_override = 1
	MusicRhythm.reset_for_tests()
	## 120 bpm from 0: a beat each 0.5 s, a bar each 2 s. Unsure as a whole; from 10 s the bar starts on beat 2 (the third beat).
	MusicRhythm.tracks()[SONG] = {"bpm": 120.0, "offset_ms": 0, "beats_per_bar": 4, "length_s": 60.0, "downbeat_confidence": 0.3,
		"bar_stretches": [[10.0, 30.0, 2]]}


func after_each() -> void:
	MusicMechanics.enabled_override = -1
	MusicRhythm.reset_for_tests()


func _kind(stem: String, at: float) -> String:
	return str(MusicRhythm.judge(stem, at)["kind"])


func test_inside_a_stretch_its_own_first_beat_pays() -> void:
	assert_eq(_kind(SONG, 11.0), "downbeat", "beat 22, 2 more than a multiple of 4: the stretch's bar line")
	assert_eq(_kind(SONG, 13.0), "downbeat")
	assert_eq(_kind(SONG, 12.0), "beat", "the row's own bar line is only a beat here")
	assert_eq(_kind(SONG, 11.5), "beat")


func test_outside_every_stretch_only_the_beat_pays() -> void:
	assert_eq(_kind(SONG, 4.0), "beat", "the row's bar line, but the song is unsure there")
	assert_eq(_kind(SONG, 5.0), "beat")
	assert_eq(_kind(SONG, 41.0), "beat")


func test_a_sure_song_ignores_stretches() -> void:
	var row: Dictionary = MusicRhythm.tracks()[SONG]
	row["downbeat_confidence"] = 1.0
	assert_eq(_kind(SONG, 12.0), "downbeat", "a sure bar line holds everywhere")
	assert_eq(_kind(SONG, 11.0), "beat")


func test_every_stretch_in_the_table_is_well_formed() -> void:
	var with_stretches := 0
	var wrong: Array[String] = []
	var rows: Dictionary = MusicRhythm.tracks()
	for stem: String in rows:
		var row: Dictionary = rows[stem]
		if not row.has("bar_stretches"):
			continue
		with_stretches += 1
		if float(row.get("downbeat_confidence", 0.0)) >= float(MusicMechanics.balance("rhythm_downbeat_min_confidence", 0.8)):
			wrong.append("%s is sure as a whole; its stretches would never be read" % stem)
		var last_end := 0.0
		for s: Array in row["bar_stretches"]:
			var bpb := int(row.get("beats_per_bar", 4))
			if float(s[0]) < last_end - 0.01 or float(s[1]) <= float(s[0]) or float(s[1]) > float(row["length_s"]) + 0.01:
				wrong.append("%s: %s overlaps the one before or lies outside the file" % [stem, str(s)])
			if int(s[2]) < 0 or int(s[2]) >= bpb or float(s[2]) != float(int(s[2])):
				wrong.append("%s: %s starts its bar on no beat of a %d-beat bar" % [stem, str(s), bpb])
			if float(s[1]) - float(s[0]) < MIN_SECONDS:
				wrong.append("%s: %s is shorter than 12 bars" % [stem, str(s)])
			last_end = float(s[1])
	assert_gt(with_stretches, 10, "CONTROL: the table carries stretches")
	assert_eq(wrong, [] as Array[String])


## The fights a World 1 player meets that now pay a downbeat somewhere: real rows, real times.
func test_world_1_fights_pay_in_their_clear_stretches() -> void:
	MusicRhythm.reset_for_tests()
	for stem in ["boss_mordaine", "boss_medieval", "battle_imp", "battle_rogue_mailbox", "boss_castle_warden"]:
		var row: Dictionary = MusicRhythm.tracks()[stem]
		assert_lt(float(row["downbeat_confidence"]), 0.8, "CONTROL: %s is unsure as a whole" % stem)
		var paid := false
		var t := 0.5
		while t < float(row["length_s"]) - 1.0 and not paid:
			paid = _kind(stem, t) == "downbeat"
			t += 0.01
		assert_true(paid, "%s pays a downbeat in its clear stretch" % stem)
	assert_false(MusicRhythm.tracks()["battle_goblin"].has("bar_stretches"), "the goblins' bar is unclear all the way through")
