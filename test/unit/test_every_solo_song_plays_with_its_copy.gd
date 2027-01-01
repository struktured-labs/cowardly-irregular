extends GutTest

## A song with solos whose lifted copy is missing, or a hair longer or shorter, plays without it and says so only in a warning; every row is held here.

const MANIFEST := "res://data/music_manifest.json"


func after_each() -> void:
	MusicRhythm.reset_for_tests()


func _bed(stem: String) -> AudioStreamOggVorbis:
	var rows: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))["tracks"]
	var file: String = str((rows.get(stem, {}) as Dictionary).get("file", ""))
	return load("res://" + file) as AudioStreamOggVorbis if file != "" else null


## What stops `stem`'s solos reaching the player, in words; empty when its song plays wrapped with its copy.
func _faults(stem: String) -> Array[String]:
	var out: Array[String] = []
	var row: Dictionary = MusicRhythm.tracks()[stem]
	var path := SoloLift.DIR + str(row.get("solo_file", stem)) + ".ogg"
	var bed := _bed(stem)
	if bed == null:
		out.append("%s: the manifest names no song file" % stem)
		return out
	if not ResourceLoader.exists(path):
		out.append("%s has solos but no lifted copy at %s" % [stem, path])
		return out
	var lifted := load(path) as AudioStreamOggVorbis
	if lifted == null or absf(lifted.get_length() - bed.get_length()) > 0.0005:
		out.append("%s: the copy is %.4f s and the song %.4f s, so it plays without its solo" % [stem, lifted.get_length() if lifted else -1.0, bed.get_length()])
	if not (SoloLift.wrap(bed, stem, {}) is AudioStreamSynchronized):
		out.append("%s: SoloLift.wrap hands back the bare song" % stem)
	return out


func test_every_song_with_solos_plays_with_its_copy() -> void:
	var with_solos := 0
	for stem: String in MusicRhythm.tracks():
		if (MusicRhythm.tracks()[stem] as Dictionary).get("solos", []).is_empty():
			continue
		with_solos += 1
		for f in _faults(stem):
			fail_test(f)
	assert_gt(with_solos, 9, "CONTROL: the Muse songs carry solos")


func test_a_solo_row_with_no_copy_is_named() -> void:
	MusicRhythm.tracks()["battle_wolf"] = {"bpm": 150.0, "offset_ms": 0.0, "solos": [{"start": 8.0, "end": 12.0, "beats": 10, "instrument": "strings"}]}
	var f := _faults("battle_wolf")
	assert_eq(f.size(), 1, str(f))
	assert_string_contains(f[0] if f.size() > 0 else "", "no lifted copy")


func test_a_copy_of_another_length_is_named() -> void:
	var row: Dictionary = (MusicRhythm.tracks()["battle_slime"] as Dictionary).duplicate(true)
	row["solo_file"] = "boss_rat_king"
	MusicRhythm.tracks()["battle_slime"] = row
	var f := _faults("battle_slime")
	assert_gt(f.size(), 0, "CONTROL: the Rat King's copy is not the slime song's length")
	assert_string_contains(f[0] if f.size() > 0 else "", "plays without its solo")
