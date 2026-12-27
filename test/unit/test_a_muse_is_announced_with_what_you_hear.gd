extends GutTest

## The caption said Glissy played the slide whistle over a flute solo. struktured, 2026-12-23: "the muse ABSOLUTELY must correlate
## with the song". Every solo on the table must be announced under the name its row carries.

const MECH := preload("res://src/battle/MusicMechanics.gd")
## One singer cannot play a choir, so Tutti's reads "plays the anthem"; every other name is the song's own.
const SAID := {"choir": "anthem"}


func _said(instrument) -> String:
	return SAID.get(str(instrument), str(instrument))


func test_the_caption_names_the_instrument_of_the_solo() -> void:
	var tracks: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/audio/music_rhythm.json")).get("tracks", {})
	assert_gt(tracks.size(), 50, "CONTROL: the song table is read")
	for stem in tracks:
		for solo in tracks[stem].get("solos", []):
			var muse: Dictionary = MECH.muse_for_instrument(str(solo["instrument"]))
			if not muse.is_empty():
				assert_eq(str(muse.get("instrument", "")), _said(solo["instrument"]), "%s: %s is announced with the wrong instrument" % [stem, muse.get("name", "?")])


func test_glissy_answers_a_flute_with_a_flute() -> void:
	var glissy: Dictionary = MECH.muse_for_instrument("flute")
	assert_eq(str(glissy.get("name", "")), "Glissy", "CONTROL: a flute solo brings Glissy")
	assert_eq(str(glissy.get("instrument", "")), "flute")


## Before a song has such a solo: more of World 1's songs get theirs from 2026-12-24, and "Basso plays the tuba" would have come over a bass guitar.
func test_every_instrument_a_muse_holds_is_already_named_right() -> void:
	var held: Dictionary = MECH.table()["instrument_muse"]
	assert_gte(held.size(), 8, "CONTROL: the instruments the Muses hold")
	for instrument in held:
		assert_eq(str(MECH.muse_for_instrument(instrument).get("instrument", "")), _said(instrument), "a %s solo" % instrument)
