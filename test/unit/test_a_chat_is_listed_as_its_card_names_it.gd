extends GutTest
## Party Chat listed "Into the Forest" and the save slot said so, but its card read "Chapter 5 — The Forest That Remembered"; "Tempo's Chase" opened on "The Enchanted Forest".

## Party chat id -> the ChapterTitles flag its finish sets, where the save slot names that chapter.
const SAVE_FLAG := {"world1_chapter5": "cutscene_flag_chapter5_complete", "world1_chapter5_forest": "cutscene_flag_chapter5_forest_entered"}


func _cards(id: String) -> Array:
	var d = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/%s.json" % id))
	var out: Array = []
	if d is Dictionary:
		for s in d.get("steps", []):
			if s is Dictionary and str(s.get("type", "")) == "chapter_title":
				out.append(str(s.get("subtitle", "")))
	return out


func test_a_chat_with_a_chapter_card_is_listed_by_that_cards_title() -> void:
	var judged := 0
	for id in PartyChatSystem.REGISTRY:
		var cards := _cards(str(id))
		if cards.is_empty():
			continue
		var listed := str(PartyChatSystem.REGISTRY[id]["title"]).trim_prefix("The ")
		for c in cards:
			assert_true(str(c).contains(listed), "Party Chat lists %s as '%s' and its card reads '%s'" % [id, PartyChatSystem.REGISTRY[id]["title"], c])
		judged += 1
	assert_gte(judged, 5, "CONTROL: the chats that open on a chapter card were found")


func test_the_save_slot_names_those_chapters_as_the_list_does() -> void:
	for id in SAVE_FLAG:
		var found := false
		for e in ChapterTitles.CHAPTERS:
			if str(e["flag"]) == SAVE_FLAG[id]:
				found = true
				assert_eq(str(e["title"]), str(PartyChatSystem.REGISTRY[id]["title"]), "the save slot after %s" % id)
		assert_true(found, "CONTROL: ChapterTitles has %s" % SAVE_FLAG[id])
