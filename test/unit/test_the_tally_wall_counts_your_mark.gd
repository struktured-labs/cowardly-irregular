extends GutTest

## 2026-12-18 (cowir-story): after the party chalked the 38th mark, the Warden's wall still read "Thirty-seven marks".

const TallyWallScript := preload("res://src/exploration/TallyWall.gd")
const QUEST_ID := "world1_thirty_seven"

var _flags: Dictionary
var _quests: Dictionary


func before_each() -> void:
	_flags = GameState.story_flags.duplicate(true)
	_quests = GameState.quests.duplicate(true)


func after_each() -> void:
	GameState.story_flags = _flags
	GameState.quests = _quests


## Examine the real wall with the encounter done and the quest complete; return the toast it shows.
func _read_wall(marked: bool) -> String:
	GameState.set_story_flag(TallyWallScript.ENCOUNTER_FLAG, true)
	GameState.quests[QUEST_ID] = {"state": "complete", "objective_index": 0}
	if marked:
		GameState.set_story_flag(TallyWallScript.MARK_FLAG, true)
	var wall: Node = TallyWallScript.new()
	add_child_autofree(wall)
	await get_tree().process_frame
	assert_false(QuestSystem.has_giver_business(wall.npc_id), "CONTROL: a finished quest leaves the wall no giver business")
	var before: Dictionary = {}
	for c in wall.get_children():
		before[c.get_instance_id()] = true
	await wall._examine()
	for c in wall.get_children():
		if c is Label and not before.has(c.get_instance_id()):
			return (c as Label).text
	return ""


func test_after_the_thirty_eighth_mark_the_wall_counts_it() -> void:
	var text := await _read_wall(true)
	assert_ne(text, "", "CONTROL: examining the wall showed a toast")
	assert_eq(text, TallyWallScript.MARKED_LINE, "the wall reads the count with the party's mark in it")
	assert_false(text.contains("Thirty-seven"), "and no longer says thirty-seven")


func test_the_two_counts_differ_by_the_mark() -> void:
	assert_true(TallyWallScript.COUNT_LINE.begins_with("Thirty-seven"), "CONTROL: the unmarked count is the Warden's")
	assert_true(TallyWallScript.MARKED_LINE.begins_with("Thirty-eight"), "the marked count is one higher")
