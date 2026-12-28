extends GutTest

## Right before the Mage's duel he told the player "the answer is the other one"; the Construct is beaten by casting the color it shows (2026-12-27).


func _advice() -> String:
	for step in JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/world1_spotlight_mage_ch3.json"))["steps"]:
		if step["type"] == "battle":
			break
		for line in step.get("lines", []):
			if line is Dictionary and str(line["text"]).contains("Watch the color"):
				return str(line["text"])
	return ""


func test_the_color_it_shows_is_the_one_that_hurts_it() -> void:
	var construct: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/monsters.json"))["mage_prismatic_construct"]
	var shown: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/boss_dialogue.json"))["mage_prismatic_construct"]["aspect_labels"]
	var spells := {"fire": "flame", "ice": "ice", "lightning": "lightning"}
	for element in construct["weakness_cycle"]:
		assert_true(str(shown[element]["announce_lines"][0]).to_lower().contains(spells[element]), "while it is weak to %s it says to cast %s" % [element, element])
	assert_eq(construct["weakness_cycle"].size(), 3, "CONTROL: three faces")


func test_the_mage_says_so_before_the_duel() -> void:
	var said := _advice()
	assert_ne(said, "", "CONTROL: he gives his reading before the fight")
	assert_false(said.contains("other one"), "not the opposite of what wins")
	assert_true(said.contains("the same"), "match what it shows")
