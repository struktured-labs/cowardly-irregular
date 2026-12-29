extends GutTest
## 2026-12-28 (cowir-story): Trude handed over her husband's pick with "So swing it", but it is a key item nobody can equip.


func _table(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func test_the_pick_cannot_be_swung_and_nobody_says_it_can() -> void:
	var pick: Dictionary = _table("res://data/items.json")["grimhollow_pick"]
	assert_eq(int(pick["category"]), ItemSystem.ItemCategory.META)
	assert_eq((pick["effects"] as Dictionary).size(), 0, "CONTROL: the pick does nothing in a fight")
	assert_false(FileAccess.get_file_as_string("res://data/equipment.json").contains("grimhollow_pick"), "CONTROL: and it is not gear")
	var quest := _table("res://data/quests/w1_grimhollow_foremans_ledger.json")
	var handoff: Array = quest["dialogue"]["complete"]
	assert_eq(quest["rewards"]["items"][0]["item_id"], pick["id"])
	var words := "Carry it until you find out where they sent him."
	assert_string_contains(handoff.back()["text"], words)
	assert_string_contains(pick["flavor"], words)
	var said := (str(handoff) + str(pick["description"]) + str(pick["flavor"])).to_lower()
	for promise in ["swing it", "swung"]:
		assert_false(promise in said, "nothing tells the player to %s" % promise)
