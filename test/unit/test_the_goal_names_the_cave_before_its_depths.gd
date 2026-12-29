extends GutTest

## #1255: after chapter 1 the strip said "Descend deeper into the Whispering Cave" to a party that had never seen it,
## while the Quest Log said "Investigate". Chapter 2 is skipped, so its flag lands with chapter 1's.

const TrackerScript := preload("res://src/exploration/QuestTracker.gd")
const QuestLogScript := preload("res://src/ui/QuestLog.gd")

const W1_FLAGS := ["prologue_complete", "chapter1_complete", "chapter2_complete", "chapter3_complete", "rat_king_defeated", "talked_to_theron"]

var _flags: Dictionary
var _constants: Dictionary


func before_each() -> void:
	_flags = GameState.story_flags.duplicate(true)
	_constants = GameState.game_constants.duplicate(true)
	GameState.story_flags.clear()
	for k in GameState.game_constants.keys():
		if str(k).begins_with("cutscene_flag_"):
			GameState.game_constants.erase(k)


func after_each() -> void:
	GameState.story_flags = _flags
	GameState.game_constants = _constants


func _goal_with(flags: Array) -> String:
	for f in flags:
		GameState.game_constants["cutscene_flag_" + f] = true
	var host := Node.new()
	add_child_autofree(host)
	var tracker: Node = TrackerScript.new()
	host.add_child(tracker)
	tracker.setup(host)
	return tracker._current_objective


func test_before_the_cave_the_goal_is_to_go_there() -> void:
	var goal := _goal_with(["prologue_complete", "chapter1_complete", "chapter2_complete"])
	assert_true(goal.begins_with("Investigate the Whispering Cave"), "the party has not been in the cave yet, and the goal says: %s" % goal)


func test_the_quest_log_names_the_same_place() -> void:
	var logged := ""
	for o in QuestLogScript.CHAPTERS[0]["objectives"]:
		if str(o.get("flag", "")) == "chapter3_complete":
			logged = str(o["text"])
	assert_ne(logged, "", "CONTROL: the log has a row that ends when the party enters the cave")
	assert_true(_goal_with(["prologue_complete", "chapter1_complete", "chapter2_complete"]).begins_with(logged), "the strip and the log name different goals")


func test_inside_the_cave_the_goal_moves_on() -> void:
	assert_eq(_goal_with(["prologue_complete", "chapter1_complete", "chapter2_complete", "chapter3_complete"]), "Defeat the Cave Rat King")
