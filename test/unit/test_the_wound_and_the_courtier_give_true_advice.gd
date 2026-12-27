extends GutTest
## 2026-12-27 (cowir-story): the Cleric's tips named "Cure" and "Protect", which no menu shows, and nothing told the Bard that Battle Hymn sways nobody.


func _table(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func _tip(job: String, tier: int) -> String:
	return str((TutorialHints.HINTS["spotlight_hint_%s_%d" % [job, tier]] as Dictionary)["body"])


func _hint(foe: String) -> String:
	return str((_table("res://data/monsters.json")[foe]["one_shot"] as Dictionary)["setup_hint"])


func test_the_clerics_tip_names_what_the_menu_shows() -> void:
	var abilities := _table("res://data/abilities.json")
	var cleric: Dictionary = _table("res://data/jobs.json")["cleric"]
	for id in ["cure", "protect"]:
		assert_has(cleric["abilities"], id, "CONTROL: every Cleric has %s" % id)
		assert_string_contains(_tip("cleric", 3), str(abilities[id]["name"]))
	assert_eq(int(abilities["protect"]["duration"]), 3, "tip III says it holds three turns")
	assert_eq(str(abilities["pray"]["type"]), "mp_restore", "and that Pray gives MP")
	assert_eq(str((cleric["free_move"] as Dictionary)["ability_id"]), "pray")
	assert_string_contains(_hint("cleric_survive_target"), str(abilities["cure"]["name"]))


func test_the_wound_is_outlasted_until_round_eight() -> void:
	var win: Dictionary = _table("res://data/monsters.json")["cleric_survive_target"]["win_condition"]
	assert_eq(str(win["type"]), "survive_turns")
	assert_eq(int(win["value"]), 8, "won as round eight begins")
	assert_string_contains(_tip("cleric", 2), "round eight begins")
	assert_string_contains(_hint("cleric_survive_target"), "eighth round begins")
	assert_false("doesn't take damage" in _tip("cleric", 1), "it does take damage, only never enough")


func test_only_a_song_aimed_at_him_sways_the_courtier() -> void:
	var abilities := _table("res://data/abilities.json")
	var hymn: Dictionary = abilities["battle_hymn"]
	assert_eq(str(hymn["type"]), "song", "CONTROL: the Hymn is a song, so a Bard may well try it")
	assert_eq(str(hymn["target_type"]), "all_allies", "but it is sung to the party")
	assert_string_contains(_tip("bard", 2), str(hymn["name"]))
	for id in ["lullaby", "discord"]:
		assert_eq(str(abilities[id]["type"]), "song")
		assert_true(str(abilities[id]["target_type"]).ends_with("enemy") or str(abilities[id]["target_type"]) == "all_enemies", "%s is sung at him" % id)
		assert_string_contains(_hint("bard_hostile_courtier"), str(abilities[id]["name"]))
	assert_eq(int(_table("res://data/monsters.json")["bard_hostile_courtier"]["win_condition"]["value"]), 3, "three sways")


func test_nothing_tells_the_mage_to_cast_the_opposite() -> void:
	assert_false("opposing" in str(_table("res://data/monsters.json")["mage_prismatic_construct"]["description"]))
