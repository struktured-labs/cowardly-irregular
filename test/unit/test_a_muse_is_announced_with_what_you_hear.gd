extends GutTest

## The caption said Glissy played the slide whistle over a flute solo. struktured, 2026-12-23: "the muse ABSOLUTELY must correlate
## with the song". Every solo on the table must be announced under the name its row carries.

const MECH := preload("res://src/battle/MusicMechanics.gd")


func test_the_caption_names_the_instrument_of_the_solo() -> void:
	var tracks: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/audio/music_rhythm.json")).get("tracks", {})
	assert_gt(tracks.size(), 50, "CONTROL: the song table is read")
	for stem in tracks:
		for solo in tracks[stem].get("solos", []):
			var muse: Dictionary = MECH.muse_for_instrument(str(solo["instrument"]))
			if not muse.is_empty():
				assert_eq(str(muse.get("instrument", "")), str(solo["instrument"]), "%s: %s is announced with the wrong instrument" % [stem, muse.get("name", "?")])


func test_glissy_answers_a_flute_with_a_flute() -> void:
	var glissy: Dictionary = MECH.muse_for_instrument("flute")
	assert_eq(str(glissy.get("name", "")), "Glissy", "CONTROL: a flute solo brings Glissy")
	assert_eq(str(glissy.get("instrument", "")), "flute")
