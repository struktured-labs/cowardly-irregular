extends GutTest
## 2026-12-29 (cowir-story, issue #1256 from the .941 playtest): the Quest Log listed every World 1 goal and all six world names from the first minute.

var _worlds: int
var _flags: Dictionary
var _constants: Dictionary


func before_each() -> void:
	_worlds = GameState.worlds_unlocked
	GameState.worlds_unlocked = 1
	_flags = GameState.story_flags
	_constants = GameState.game_constants
	GameState.story_flags = {}
	GameState.game_constants = GameState.DEFAULT_GAME_CONSTANTS.duplicate(true)


func after_each() -> void:
	GameState.worlds_unlocked = _worlds
	GameState.story_flags = _flags
	GameState.game_constants = _constants


func _said() -> String:
	var ql: QuestLog = autofree(QuestLog.new())
	var out := ""
	for line in ql._build_quest_lines():
		out += str(line["text"]) + "\n"
	return out


func test_a_new_game_sees_its_goal_and_no_further() -> void:
	var said := _said()
	assert_string_contains(said, "►  Speak with Elder Theron in Harmonia", "CONTROL: the first goal is named")
	assert_false(said.contains("Stand with the Cleric at the village well"), "the goal after it is not")
	assert_false(said.contains("Slay Pyrroth"), "nor a dragon an hour away")
	assert_eq(said.count(QuestLog.LATER_GOALS_TEXT), 1, "one line says there is more, once")


func test_a_locked_chapter_hides_its_world_name() -> void:
	var said := _said()
	assert_string_contains(said, "? Chapter 2 — ???", "the chapter is there, unnamed")
	for world in ["The Mundane Sprawl", "The Clockwork Dominion", "The Assembly Line", "The Source Layer", "The Remainder"]:
		assert_false(said.contains(world), "'%s' is named before it is reached" % world)


func test_a_reached_goal_appears() -> void:
	GameState.story_flags["talked_to_theron"] = true
	var said := _said()
	assert_string_contains(said, "✓  Speak with Elder Theron in Harmonia")
	assert_string_contains(said, "►  Stand with the Cleric at the village well", "the next goal shows once it is the active one")


func test_entering_a_world_reveals_its_title_and_leaves_the_next_locked() -> void:
	GameState.game_constants["cutscene_flag_world2_prologue_complete"] = true
	var said := _said()
	assert_string_contains(said, "Chapter 2 — The Mundane Sprawl")
	assert_string_contains(said, "? Chapter 3 — ???")
	assert_eq(said.count(QuestLog.LATER_GOALS_TEXT), 1)
