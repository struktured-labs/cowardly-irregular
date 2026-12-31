extends GutTest

## BattlePreloader reads a fight's song while its transition plays. A boss fight named the commonest monster's bed (the Rat King and
## Mordaine read World 1's battle song), and a song with a Muse plays beside its lifted copy, which nothing read ahead.

const Preloader := preload("res://src/battle/BattlePreloader.gd")


func after_each() -> void:
	EncounterSystem.monster_database.erase("__probe_masterite")
	EncounterSystem.monster_database.erase("__probe_boss")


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


## BattleScene asks for "boss" or a Masterite key with no bed; play_music answers both with the world's boss bed.
func test_a_boss_without_a_song_reads_the_worlds_boss_bed() -> void:
	var db: Dictionary = EncounterSystem.monster_database
	db["__probe_masterite"] = {"boss": true, "masterite": true, "masterite_type": "unthemed"}
	db["__probe_boss"] = {"boss": true}
	assert_eq(Preloader.bed_file(["__probe_masterite"], "steampunk").get_file(), "boss_steampunk.ogg")
	assert_eq(Preloader.bed_file(["__probe_boss"], "steampunk").get_file(), "boss_steampunk.ogg")
	db.erase("__probe_masterite")
	db.erase("__probe_boss")
	assert_eq(Preloader.bed_file(["masterite_warden_medieval"], "steampunk").get_file(), "boss_warden_steampunk.ogg",
		"CONTROL: a Masterite with its own song in that world reads it")


func test_a_boss_outnumbered_by_its_guards_still_brings_its_song() -> void:
	## Castle Harmonia floor 3 draws 1-3 from shadow knights (miniboss) and the Meta Knight (boss); the boss leads (BattleEnemySpawner.lead_boss_index).
	assert_eq(_bed(["meta_knight", "shadow_knight", "shadow_knight"]), "boss_meta_knight.ogg")
	assert_eq(_bed(["shadow_knight", "shadow_knight", "meta_knight"]), "boss_meta_knight.ogg", "a shadow knight drawn first took his song")
	assert_eq(_bed(["shadow_knight", "shadow_knight"]), "battle_dark_knight.ogg", "CONTROL: without the boss, the first miniboss")


func test_a_muse_song_reads_its_lifted_copy_too() -> void:
	var files := _files(["chancellor_mordaine"])
	assert_has(files, "boss_mordaine.ogg")
	assert_eq(files.count("boss_mordaine.ogg"), 2, "the bed and its lifted copy share a file name, in two folders")
	assert_true(Preloader.fight_files(["chancellor_mordaine"], "plains", "", "medieval").has(SoloLift.DIR + "boss_mordaine.ogg"))
	assert_false(Preloader.fight_files(["wolf"], "plains", "", "medieval").has(SoloLift.DIR + "battle_wolf.ogg"),
		"CONTROL: a song without solos has no copy to read")


## Every lifted copy a World 1 song plays is one the loader names, through the same helper SoloLift.wrap uses.
func test_every_lifted_copy_on_disk_is_named_by_its_song() -> void:
	var named := 0
	for stem: String in MusicRhythm.tracks():
		var path := SoloLift.lifted_file(stem)
		if path == "":
			continue
		named += 1
		assert_true(ResourceLoader.exists(path), path)
	assert_gt(named, 9, "CONTROL: the songs with Muses have copies")
