extends GutTest

## BattlePreloader reads a fight's song while its transition plays. A boss fight named the commonest monster's bed (the Rat King and
## Mordaine read World 1's battle song), and a song with a Muse plays beside its lifted copy, which nothing read ahead.

const Preloader := preload("res://src/battle/BattlePreloader.gd")


func _bed(ids: Array) -> String:
	return Preloader.bed_file(ids, "medieval").get_file()


func _files(ids: Array) -> Array:
	var out: Array = []
	for path in Preloader.fight_files(ids, "plains", "", "medieval"):
		out.append(path.get_file())
	return out


func test_a_boss_named_by_the_battle_scene_reads_its_own_song() -> void:
	assert_eq(_bed(["cave_rat_king"]), "boss_rat_king.ogg")
	assert_eq(_bed(["chancellor_mordaine"]), "boss_mordaine.ogg")


func test_a_masterite_reads_its_role_in_its_world() -> void:
	assert_eq(_bed(["masterite_warden_medieval"]), "boss_warden_medieval.ogg")
	assert_eq(_bed(["masterite_arbiter_medieval"]), "boss_arbiter_medieval.ogg")


func test_a_boss_outnumbered_by_its_guards_still_brings_its_song() -> void:
	assert_eq(_bed(["slime", "slime", "meta_knight"]), "boss_meta_knight.ogg")
	assert_eq(_bed(["slime", "slime"]), "battle_slime.ogg", "CONTROL: without the boss, the commonest monster")


func test_the_first_boss_or_miniboss_picks_the_song() -> void:
	## Castle Harmonia floor 3: a shadow knight is itself a miniboss. BattleScene._get_boss_type takes the first.
	assert_eq(_bed(["shadow_knight", "shadow_knight", "meta_knight"]), "battle_dark_knight.ogg")
	assert_eq(_bed(["meta_knight", "shadow_knight", "shadow_knight"]), "boss_meta_knight.ogg")


func test_a_muse_song_reads_its_lifted_copy_too() -> void:
	var files := _files(["chancellor_mordaine"])
	assert_has(files, "boss_mordaine.ogg")
	assert_eq(files.count("boss_mordaine.ogg"), 2, "the bed and its lifted copy share a file name, in two folders")
	assert_true(Preloader.fight_files(["chancellor_mordaine"], "plains", "", "medieval").has(SoloLift.DIR + "boss_mordaine.ogg"))
	assert_false(Preloader.fight_files(["wolf"], "plains", "", "medieval").has(SoloLift.DIR + "battle_wolf.ogg"),
		"CONTROL: a song without solos has no copy to read")


## Derive the expected files from the rows so a missing copy cannot silently skip its own check.
func test_every_song_with_solos_names_its_lifted_copy() -> void:
	var named := 0
	var rows := MusicRhythm.tracks()
	for stem: String in rows:
		var row: Dictionary = rows[stem]
		if row.get("solos", []).is_empty():
			continue
		named += 1
		var expected := SoloLift.DIR + str(row.get("solo_file", stem)) + ".ogg"
		assert_eq(SoloLift.lifted_file(stem), expected, stem)
	assert_gt(named, 9, "CONTROL: the songs with Muses have copies")
