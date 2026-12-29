extends GutTest
## 2026-12-29 (cowir-story, issue #1255 from the .941 playtest): the Cleric's scene is an old woman at the well; the duel inside it spoke of a man whose breath was failing.


func _table(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func test_the_duel_speaks_of_the_scenes_old_woman() -> void:
	var scene := FileAccess.get_file_as_string("res://data/cutscenes/world1_spotlight_cleric_ch1.json")
	assert_string_contains(scene, "cleric_survive_target", "CONTROL: this scene holds the duel")
	assert_string_contains(scene, "old woman", "CONTROL: and its patient is the old woman")
	var wound: Dictionary = _table("res://data/monsters.json")["cleric_survive_target"]
	var told: String = JSON.stringify(wound["dialogue"]) + str(wound["description"]) + str((_table("res://data/bestiary.json")["cleric_survive_target"] as Dictionary)["flavor"])
	assert_string_contains(told, "old woman")
	for other in ["Villager:", "the villager", "his chest", "His breath"]:
		assert_false(other in told, "the duel names a different patient: '%s'" % other)
