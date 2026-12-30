extends GutTest
## 2026-12-28 (cowir-story): Trude handed over her husband's pick with "So swing it", but it is a key item nobody can equip.


func _table(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func test_the_pick_cannot_be_swung_and_nobody_says_it_can() -> void:
	var pick: Dictionary = _table("res://data/items.json")["grimhollow_pick"]
	assert_eq((pick["effects"] as Dictionary).size(), 0, "CONTROL: the pick does nothing in a fight")
	assert_false(FileAccess.get_file_as_string("res://data/equipment.json").contains("grimhollow_pick"), "CONTROL: and it is not gear")
	var said: String = FileAccess.get_file_as_string("res://data/quests/w1_grimhollow_foremans_ledger.json") + str(pick["description"]) + str(pick["flavor"])
	for promise in ["swing it", "swung"]:
		assert_false(promise in said, "nothing tells the player to %s" % promise)
	assert_string_contains(said, "Carry it until you find out where they sent him.")
