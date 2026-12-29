extends GutTest
## 2026-12-27 (cowir-story): the Bestiary, the fight and his recorded voice say he; Ironhaven's watchman said she, "a queen before".


func test_the_watchman_and_the_bestiary_mean_the_same_dragon() -> void:
	var she := RegEx.create_from_string("(?i)\\b(she|her|hers|queen)\\b")
	var lore: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string("res://data/bestiary.json")) as Dictionary)["lightning_dragon"]
	assert_string_contains(str(lore["epithet"]), "Voltharion", "CONTROL: this is his entry")
	assert_string_contains(str(lore["flavor"]), "His voice arrives before he does")
	assert_null(she.search(str(lore["flavor"])))
	var spoken := 0
	for line in FileAccess.get_file_as_string("res://src/maps/interiors/IronhavenWatchtowerInterior.gd").split("\n"):
		if line.strip_edges().begins_with("\""):
			spoken += 1
			assert_null(she.search(line), line.strip_edges())
	assert_gt(spoken, 8, "CONTROL: Drogal's lines were read")
	assert_string_contains(FileAccess.get_file_as_string("res://src/maps/interiors/IronhavenWatchtowerInterior.gd"), "he was a king before")
