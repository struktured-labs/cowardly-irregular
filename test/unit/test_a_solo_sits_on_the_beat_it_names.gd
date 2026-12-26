extends GutTest

## A Muse lands on a solo's start, so a start off the beat grid, or left behind by a re-cut file, puts her in the wrong place.

const FAMILIES: Array[String] = ["flute", "reed", "drums", "piano", "choir", "brass", "bass", "bells", "synth", "guitar", "strings", "organ"]
const OFF_BEAT_MS := 25.0


func _faults(row: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var last_end := 0.0
	for s in row.get("solos", []):
		var at: float = float(s["start"])
		var enters: float = float(s.get("pickup", at))
		## The game's own beats, tempo_map and all: the ones she lands on.
		var here: Vector2 = MusicRhythm._beats_at(row, at * 1000.0)
		if absf(here.x - roundf(here.x)) * 60000.0 / here.y > OFF_BEAT_MS:
			out.append("%.3f is off the beat" % at)
		if enters > at or enters < last_end:
			out.append("%.3f enters before the last solo has ended, or after its own start" % at)
		if float(s["end"]) <= at or float(s["end"]) > float(row["length_s"]):
			out.append("%.3f ends at %.3f, outside the file or before it starts" % [at, float(s["end"])])
		## The lift lets go RING_S after the last note. Past the loop it never would, and next round the solo rises with nobody on.
		elif float(s["end"]) + SoloLift.RING_S + 0.1 > float(row["length_s"]):
			out.append("%.3f ends at %.3f, too close to the loop to ring out" % [at, float(s["end"])])
		if absf(MusicRhythm._beats_at(row, float(s["end"]) * 1000.0).x - here.x - float(s["beats"])) > 0.6:
			out.append("%.3f does not last the %s beats it says" % [at, s["beats"]])
		if not FAMILIES.has(str(s["instrument"])):
			out.append("%.3f has no known instrument: %s" % [at, s["instrument"]])
		last_end = float(s["end"])
	return out


func test_every_solo_is_on_the_grid_and_inside_its_file() -> void:
	var with_solos := 0
	var wrong: Array[String] = []
	var rows: Dictionary = MusicRhythm.tracks()
	for stem in rows:
		var row: Dictionary = rows[stem]
		if not row.has("solos"):
			continue
		with_solos += 1
		for f in _faults(row):
			wrong.append("%s: %s" % [stem, f])
	assert_gt(with_solos, 0, "CONTROL: at least battle_slime has solos")
	assert_eq(wrong, [] as Array[String])


func test_control_a_moved_solo_is_caught() -> void:
	var row: Dictionary = (MusicRhythm.tracks()["battle_slime"] as Dictionary).duplicate(true)
	assert_eq(_faults(row), [] as Array[String], "CONTROL: the shipped row is clean")
	row["solos"][0]["start"] += 0.12
	assert_ne(_faults(row), [] as Array[String], "a solo 120 ms late went unnoticed")


func test_control_a_solo_against_the_loop_is_caught() -> void:
	var row: Dictionary = (MusicRhythm.tracks()["battle_slime"] as Dictionary).duplicate(true)
	row["length_s"] = float(row["solos"][-1]["end"]) + 0.2
	assert_eq(_faults(row).size(), 1, "a solo ending 0.2 s before the loop went unnoticed: %s" % str(_faults(row)))


## Half of World 1's best solos are in songs that drift: 120 beats a minute for 20 s, then 100. 26.6 s is a beat of that song and not of a steady 120.
func test_a_drifting_song_is_judged_on_its_own_beats() -> void:
	var row := {"bpm": 120.0, "offset_ms": 0.0, "length_s": 60.0, "steady": false, "tempo_map": [[0.0, 120.0], [20.0, 100.0]],
		"solos": [{"start": 26.6, "end": 31.4, "beats": 8, "instrument": "flute"}]}
	assert_eq(_faults(row), [] as Array[String], "26.6 s is its 51st beat, and eight more end at 31.4")
	row["solos"][0]["start"] = 27.0
	assert_ne(_faults(row), [] as Array[String], "27 s is only a beat of the steady tempo it does not keep")
