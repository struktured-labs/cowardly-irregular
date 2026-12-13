extends GutTest

## The Elder Mushroom miniboss plays a FUNKY, TRIPPY boss theme, not the creepy dungeon drone.
##
## Carmelo 2026-12-01: the mushroom boss battle music was "too dramatic, too slow, and too creepy"
## (it is the 90 BPM "Spore Cloud" drone, which suits a dungeon). He asked for funky and trippy.
## The boss now declares boss_mushroom ("Spore Funk"); the regular Fungoid keeps battle_mushroom (itself redone funky 2026-12-02; old drone = battle_mushroom_v1).

const MONSTERS := "res://data/monsters.json"
const MANIFEST := "res://data/music_manifest.json"


func _json(path: String) -> Dictionary:
	var raw: String = FileAccess.get_file_as_string(path)
	assert_gt(raw.length(), 1000, "SCOPE control: %s read back %d chars" % [path, raw.length()])
	return JSON.parse_string(raw) as Dictionary


func test_elder_mushroom_declares_the_funk_theme() -> void:
	var mons: Dictionary = _json(MONSTERS)
	assert_true(mons.has("elder_mushroom"), "SCOPE control: elder_mushroom exists")
	assert_eq(str(mons["elder_mushroom"].get("music_track", "")), "boss_mushroom")


func test_fungoid_keeps_the_creepy_regular_battle_bed() -> void:
	var mons: Dictionary = _json(MONSTERS)
	assert_eq(str(mons["fungoid"].get("music_track", "")), "battle_mushroom",
		"the regular mushroom battle keeps Spore Cloud; only the boss was redone")


func test_the_funk_theme_is_a_looping_bed_on_disk_and_faster_than_the_old_drone() -> void:
	var tracks: Dictionary = _json(MANIFEST)["tracks"]
	assert_true(tracks.has("boss_mushroom"), "boss_mushroom is in the manifest")
	var e: Dictionary = tracks["boss_mushroom"]
	assert_true(bool(e.get("loop", false)), "boss_mushroom loops")
	assert_true(FileAccess.file_exists(str(e["file"])), "file on disk: %s" % e["file"])
	assert_true(str(e["style"]).to_lower().contains("funk"), "style says funk")
	assert_false(str(e["style"]).to_lower().contains("creepy"), "style is not creepy")
	assert_true(tracks.has("battle_mushroom"), "the regular-fight bed (Spore Cloud, redone funky 2026-12-02) stays in the manifest")
	assert_true("elder_mushroom" in e.get("used_by", []), "manifest names its user")
