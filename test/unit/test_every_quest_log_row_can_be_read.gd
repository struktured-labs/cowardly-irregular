extends GutTest
## 2026-12-30 (cowir-story, controller's .946 remote walk): at 100% the Quest Log's done goals, "More lies ahead." and side-quest rows drew ~7 px, because the pixel face snaps and size 13 lands on 1x.

var _flags: Dictionary
var _constants: Dictionary


func before_each() -> void:
	_flags = GameState.story_flags
	_constants = GameState.game_constants
	GameState.story_flags = {}
	GameState.game_constants = GameState.DEFAULT_GAME_CONSTANTS.duplicate(true)


func after_each() -> void:
	GameState.story_flags = _flags
	GameState.game_constants = _constants


func _drawn_h(size: int) -> float:
	return UiFont.display().get_string_size("Ag", HORIZONTAL_ALIGNMENT_LEFT, -1, size).y


func test_the_face_really_snaps_below_the_read_size() -> void:
	## CONTROL: without the snap a 13 would be a fine size and this guard would mean nothing.
	assert_lt(_drawn_h(QuestLog.READ_SIZE - 1), _drawn_h(QuestLog.READ_SIZE) * 0.75, "13 draws a step smaller than 14")


func test_a_new_games_rows_are_all_read_size() -> void:
	GameState.story_flags["talked_to_theron"] = true
	var ql: QuestLog = autofree(QuestLog.new())
	var read := 0
	for line in ql._build_quest_lines():
		if str(line["text"]).strip_edges() == "":
			continue
		read += 1
		assert_gte(int(line["size"]), QuestLog.READ_SIZE, "'%s' is built at %d" % [str(line["text"]).strip_edges(), int(line["size"])])
	assert_gt(read, 5, "CONTROL: the log has a done goal, the active one, 'More lies ahead.', locked chapters and side quests")


func test_no_row_in_the_source_is_built_under_the_read_size() -> void:
	## The side-quest rows need live quests to appear, so the source is read too: a size literal under 14 is only for a blank spacer.
	var src := FileAccess.get_file_as_string("res://src/ui/QuestLog.gd")
	var re := RegEx.create_from_string('"text":\\s*([^,]+),[^\\n]*"size":\\s*(\\d+)')
	var seen := 0
	for m in re.search_all(src):
		seen += 1
		if int(m.get_string(2)) < QuestLog.READ_SIZE:
			assert_eq(m.get_string(1).strip_edges(), '""', "a readable row is built at %s: %s" % [m.get_string(2), m.get_string(0)])
	assert_gt(seen, 2, "CONTROL: the one-line row literals were found")


func test_the_more_markers_are_read_size_too() -> void:
	var src := FileAccess.get_file_as_string("res://src/ui/QuestLog.gd")
	assert_string_contains(src, "var arrow_px: int = TextScale.scaled(READ_SIZE)", "'▲ More' / '▼ More' drew at 10, the 1x step")
