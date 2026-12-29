extends GutTest
## struktured via cowir-main 21627: the dragons are their shipped voices, so Glacius is she. The Bestiary and two lines of the fight said he.


func test_the_bestiary_and_the_fight_call_her_she() -> void:
	var he := RegEx.create_from_string("(?i)\\b(he|him|his)\\b")
	var fight: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string("res://data/boss_dialogue.json")) as Dictionary)["glacius"]
	var texts := {
		"bestiary": str((JSON.parse_string(FileAccess.get_file_as_string("res://data/bestiary.json")) as Dictionary)["ice_dragon"]["flavor"]),
		"charge": str(fight["charge_line"]).get_slice("Glacius: '", 0),
		"broken breath": str((fight["interrupted_line"] as Dictionary)["log"]),
	}
	var she := RegEx.create_from_string("(?i)\\b(she|her)\\b")
	for where in texts:
		assert_null(he.search(texts[where]), "%s: %s" % [where, texts[where]])
		assert_not_null(she.search(texts[where]), "CONTROL: %s speaks of her at all" % where)
