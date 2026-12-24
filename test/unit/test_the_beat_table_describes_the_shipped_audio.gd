extends GutTest

## music_rhythm.json is measured from the oggs. .928 trimmed and re-looped 8 of them and left their rows alone, so
## the beat grid described files nobody plays. A row's length is the cheapest thing that moves with any such edit.

const FIX := "re-run tools/measure_battle_rhythm.py"


func test_every_row_is_as_long_as_its_file() -> void:
	var stale: Array[String] = []
	var rows: Dictionary = MusicRhythm.tracks()
	assert_gt(rows.size(), 50, "CONTROL: the rhythm table loaded")
	for stem in rows:
		var stream: AudioStream = load("res://assets/audio/music/%s.ogg" % stem)
		if stream == null:
			stale.append("%s: no file" % stem)
		elif absf(stream.get_length() - float(rows[stem].get("length_s", 0.0))) > 0.1:
			stale.append("%s: row %.2f s, file %.2f s" % [stem, rows[stem].get("length_s", 0.0), stream.get_length()])
	assert_eq(stale, [] as Array[String], FIX)
