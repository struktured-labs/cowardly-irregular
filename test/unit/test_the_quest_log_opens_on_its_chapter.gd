extends GutTest
## 2026-12-31 (cowir-story; ai/music/deploy on my .947 pictures): at 200% the log opened one row down, hiding "Chapter 1 — The Medieval Realm" above the current goal though both fit.

class ProbeLog extends "res://src/ui/QuestLog.gd":
	var body: Array = []
	var active: int = 0

	func _build_quest_lines() -> Array:
		return body

	func _find_active_objective_text() -> String:
		return ""

	func _find_active_line_index(_lines: Array) -> int:
		return active


var _saved: Dictionary = {}


func before_each() -> void:
	_saved = {"scale": GameState.text_size_scale, "flags": GameState.story_flags, "consts": GameState.game_constants, "quests": GameState.quests}
	GameState.story_flags = {}
	GameState.game_constants = GameState.DEFAULT_GAME_CONSTANTS.duplicate(true)
	GameState.quests = {}


func after_each() -> void:
	GameState.text_size_scale = _saved["scale"]
	GameState.story_flags = _saved["flags"]
	GameState.game_constants = _saved["consts"]
	GameState.quests = _saved["quests"]


func _presets() -> Array:
	var p: Array = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS must resolve with >1 step: " + str(p))
	return p


func _rows(ql: Node) -> Array:
	var out: Array = []
	for c in ql.get_children():
		if c is Label and (c as Label).clip_text and not c.is_queued_for_deletion():
			out.append(c)
	out.sort_custom(func(a: Label, b: Label) -> bool: return a.position.y < b.position.y)
	return out


func _texts(ql: Node) -> Array:
	return _rows(ql).map(func(l: Label) -> String: return l.text.strip_edges())


func _row(text: String, chapter := false) -> Dictionary:
	var d := {"text": text, "indent": 24.0 if chapter else 40.0, "size": 15 if chapter else QuestLog.read_size(), "color": Color.WHITE}
	if chapter:
		d["chapter"] = true
	return d


func _probe(scale: float, done: int, after: int) -> ProbeLog:
	GameState.text_size_scale = scale
	var ql := ProbeLog.new()
	ql.body = [_row("Chapter One", true)]
	for i in done:
		ql.body.append(_row("done %d" % i))
	ql.active = ql.body.size()
	ql.body.append(_row("the goal"))
	for i in after:
		ql.body.append(_row("later %d" % i))
	add_child_autofree(ql)
	ql._build_ui()
	return ql


func test_the_real_log_opens_on_chapter_one_with_two_goals_done() -> void:
	## The pictured case: Theron met, a side quest active and one done, so the list is taller than the window at 200%.
	GameState.story_flags["talked_to_theron"] = true
	GameState.quests["world1_one_chicken_problem"] = {"state": "active", "objective_index": 1}
	GameState.quests["world1_word_from_capital"] = {"state": "complete", "objective_index": 0}
	var scrolled_somewhere := false
	for scale in _presets():
		GameState.text_size_scale = float(scale)
		var ql: QuestLog = QuestLog.new()
		add_child_autofree(ql)
		ql._build_ui()
		var t: Array = _texts(ql)
		assert_gt(t.size(), 2, "CONTROL: %.2fx drew rows" % scale)
		assert_true(t.size() > 0 and str(t[0]).begins_with("Chapter 1"), "%.2fx opens on its chapter header, not on %s" % [scale, str(t.slice(0, 2))])
		assert_true(t.any(func(s: String) -> bool: return s.begins_with("►")), "%.2fx still shows the current goal" % scale)
		if ql._total_lines > ql._max_visible_lines:
			scrolled_somewhere = true
	assert_true(scrolled_somewhere, "CONTROL: at some Text Size the list is taller than the window, so the open scroll has a choice to make")


func test_a_goal_that_fits_below_its_header_opens_on_the_header() -> void:
	for scale in _presets():
		var ql := _probe(float(scale), 3, 60)
		var t: Array = _texts(ql)
		assert_eq(str(t[0]), "Chapter One", "%.2fx: header first" % scale)
		assert_true(t.has("the goal"), "%.2fx: the goal is on screen" % scale)


func test_a_goal_too_far_below_its_header_keeps_two_rows_above_it() -> void:
	## When header..goal cannot share the window, the goal stays near the top as before; it is never pushed off.
	for scale in _presets():
		var ql := _probe(float(scale), 80, 60)
		var t: Array = _texts(ql)
		assert_ne(str(t[0]), "Chapter One", "CONTROL %.2fx: 80 done goals cannot share a window with their header" % scale)
		assert_eq(t.find("the goal"), 2, "%.2fx: two rows of context above the goal, as before" % scale)
