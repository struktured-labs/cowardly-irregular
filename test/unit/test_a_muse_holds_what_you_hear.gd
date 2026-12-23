extends GutTest

## struktured, 2026-12-23: "if its a guitar solo muse then a guitar should be riffing hard in the song". The lead comes from cowir-music's measurement of the track;
## battle_moods' label was right on 13 of 100. No measured lead, an unsure one, or one no Muse holds brings nobody.

const HELD := {"bells": "dolce", "drums": "stacc", "brass": "brava", "bass": "basso", "piano": "rubato", "choir": "tutti", "winds": "glissy"}
const STEM := "battle_slime"
const NEXT := "boss_rat_king"


func before_each() -> void:
	MusicMechanics.reset_for_tests()
	MusicRhythm.reset_for_tests()
	MusicMechanics.enabled_override = 1
	MusicMechanics.force_cameo_override = 1
	MusicMechanics.forced_stem = STEM
	MusicMechanics.latch_round()


func after_each() -> void:
	MusicMechanics.reset_for_tests()
	MusicRhythm.reset_for_tests()


func _measured(stem: String, lead: Variant) -> void:
	var row: Dictionary = (MusicRhythm.tracks().get(stem, {}) as Dictionary).duplicate()
	row.erase("lead")
	if lead != null:
		row["lead"] = lead
	MusicRhythm._tracks[stem] = row


func _who() -> String:
	return str(MusicMechanics.roll_cameo(5, false, 0.0).get("id", ""))


func test_the_map_is_the_seven_who_hold_something() -> void:
	assert_eq(MusicMechanics.table()["instrument_muse"], HELD, "a new family needs a Muse who really holds it")


func test_the_measured_lead_brings_its_player() -> void:
	for family in HELD:
		_measured(STEM, {"instrument": family, "confidence": 0.9})
		assert_eq(_who(), HELD[family], "%s brings its player, whatever battle_moods calls the track" % family)


func test_nobody_comes_unless_the_lead_is_sure_and_held() -> void:
	for lead in [null, {}, {"instrument": "winds", "confidence": 0.59}, {"instrument": "winds"}, {"instrument": "synth", "confidence": 1.0}, {"instrument": "", "confidence": 1.0}]:
		_measured(STEM, lead)
		assert_eq(_who(), "", "nobody for %s" % str(lead))


func test_a_new_bed_counts_at_once_and_a_stinger_does_not() -> void:
	_measured(STEM, {"instrument": "winds", "confidence": 0.9})
	_measured(NEXT, {"instrument": "drums", "confidence": 0.9})
	MusicMechanics.forced_stem = NEXT
	assert_eq(_who(), "stacc", "the song you hear now, not the one the round began on")
	MusicMechanics.forced_stem = "victory_medieval_stinger_or_silence"
	assert_eq(_who(), "glissy", "a stinger leaves the round's song standing")
