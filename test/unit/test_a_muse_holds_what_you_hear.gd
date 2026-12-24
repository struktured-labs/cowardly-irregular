extends GutTest

## struktured, 2026-12-23: "the song decides", and "guitar solo in the slime song". Who comes, and when, is a solo in the track playing (music_rhythm.json solos).

const HELD := {"bells": "dolce", "drums": "stacc", "brass": "brava", "bass": "basso", "piano": "rubato", "choir": "tutti", "flute": "glissy", "guitar": "sforza"}
const NOT_HELD := ["synth", "strings", "organ", "reed"]
const STEM := "battle_slime"


func before_each() -> void:
	MusicMechanics.reset_for_tests()
	MusicRhythm.reset_for_tests()
	MusicMechanics.enabled_override = 1
	MusicRhythm.set_clock_for_tests(func(): return {"stem": STEM, "position_s": 3.19, "pitch_scale": 1.0, "length_s": 50.976})


func after_each() -> void:
	MusicMechanics.reset_for_tests()
	MusicRhythm.reset_for_tests()


func _solos(rows: Array) -> void:
	var row: Dictionary = (MusicRhythm.tracks().get(STEM, {}) as Dictionary).duplicate()
	row["solos"] = rows
	MusicRhythm._tracks[STEM] = row


func test_the_map_is_those_who_hold_something() -> void:
	assert_eq(MusicMechanics.table()["instrument_muse"], HELD, "a new family needs a Muse who really holds it")
	assert_eq(MusicMechanics.table()["no_muse_holds"], NOT_HELD, "and these bring nobody until one does")


func test_every_solo_in_the_table_is_decided() -> void:
	var undecided: Dictionary = {}
	for stem in MusicRhythm.tracks():
		for s in MusicRhythm.tracks()[stem].get("solos", []):
			if not s["instrument"] in HELD and not s["instrument"] in NOT_HELD:
				undecided[s["instrument"]] = stem
	assert_eq(undecided, {}, "a new instrument in the table needs a Muse who holds it, or a line in no_muse_holds")


func test_a_song_brings_on_only_who_plays_in_it() -> void:
	for instrument in HELD:
		_solos([{"start": 5.0, "end": 9.0, "beats": 8, "instrument": "synth"}, {"start": 10.0, "end": 14.0, "beats": 8, "instrument": instrument}])
		assert_eq(MusicMechanics.muse_of_the_song().get("id"), HELD[instrument], "a %s solo is hers; the synth before it is nobody's" % instrument)


func test_nobody_comes_without_a_solo_a_muse_holds() -> void:
	MusicMechanics.force_cameo_override = 1
	MusicMechanics.forced_stem = STEM
	MusicMechanics.latch_round()
	_solos([{"start": 10.0, "end": 14.0, "beats": 8, "instrument": "flute"}])
	assert_eq(MusicMechanics.roll_cameo(5, true, 0.0).get("id"), "glissy", "CONTROL: the roll is open")
	for rows in [[], [{"start": 10.0, "end": 14.0, "beats": 8, "instrument": "synth"}]]:
		_solos(rows)
		assert_eq(MusicMechanics.roll_cameo(5, true, 0.0), {}, "nobody for %s" % str(rows))
