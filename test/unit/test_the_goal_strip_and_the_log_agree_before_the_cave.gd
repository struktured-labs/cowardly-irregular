extends GutTest
## 2026-12-29 (cowir-story, issue #1255): after Chapter 1 the goal strip said "Descend deeper into the Whispering Cave" while the Quest Log said "Investigate the Whispering Cave", before the party had been there.


func _strip_goal_after(flags: Array) -> String:
	var said := ""
	for row in QuestTracker.OBJECTIVES:
		if row.has("flag") and (str(row["flag"]) == "" or str(row["flag"]) in flags):
			said = str(row["text"])
	return said


func test_after_chapter_one_the_strip_still_says_investigate() -> void:
	## chapter2_complete is set as chapter 1 ends (GameLoop auto-advances it), so both are true at once.
	var said := _strip_goal_after(["prologue_complete", "chapter1_complete", "chapter2_complete"])
	assert_string_contains(said, "Investigate the Whispering Cave")
	var log_line := ""
	for obj in (QuestLog.CHAPTERS[0] as Dictionary)["objectives"]:
		if str(obj["flag"]) == "chapter3_complete":
			log_line = str(obj["text"])
	assert_eq(log_line, "Investigate the Whispering Cave", "CONTROL: the log's line for the same stretch")
	assert_true(said.begins_with(log_line), "the strip and the log name one goal")


func test_inside_the_cave_the_strip_moves_on() -> void:
	assert_eq(_strip_goal_after(["prologue_complete", "chapter1_complete", "chapter2_complete", "chapter3_complete"]), "Defeat the Cave Rat King")
