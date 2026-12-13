extends GutTest

## The console's RECENT SESSIONS rows began "#N", where N was the row's slot in AutogrindSystem.session_history, which is
## capped at MAX_SESSION_HISTORY (10). Once the history was full, the newest session always read "#10" and the five rows
## read #6..#10 forever, so it looked like a session count that never moved (his own history is at the cap). Each row now
## begins with when its session ran, "MM-DD HH:MM", read off the timestamp every recorded session carries.
## The rows are Labels in a panel that does not clip, and the date makes them longer, so they now wrap at the panel's width
## and push the next row down (cowir-adhoc 33077): text grows or wraps, it never runs out of its panel.

const AutogrindState := preload("res://test/unit/helpers/autogrind_state.gd")
const UI := "res://src/ui/autogrind/AutogrindUI.gd"

var _ag: Dictionary
var _history_was: Array = []
var _scale_was: float = 1.0


func before_each() -> void:
	_ag = AutogrindState.snapshot()
	AutogrindSystem._test_disable_persistence = true
	AutobattleSystem._test_disable_persistence = true
	_history_was = AutogrindSystem.session_history.duplicate(true)
	_scale_was = float(GameState.text_size_scale)


func after_each() -> void:
	GameState.text_size_scale = _scale_was
	AutogrindSystem.session_history = _history_was
	AutogrindState.restore(_ag)


func _entry(day: int, hour: int, battles: int) -> Dictionary:
	return {"timestamp": "2026-11-%02dT%02d:15:00" % [day, hour], "battles": battles, "total_exp": battles * 40,
		"duration_sec": 65.0, "reason": "Your rule #1 stopped the grind"}


func _console() -> Control:
	var party: Array[Combatant] = []
	var c := Combatant.new()
	autofree(c)
	c.initialize({"name": "Fighter", "max_hp": 100, "max_mp": 50})
	party.append(c)
	var ui: Control = load(UI).new()
	ui.size = Vector2(1280, 720)
	add_child_autofree(ui)
	ui.setup(party)
	await wait_frames(3)
	return ui


## The session row Labels under the status panel, top to bottom.
func _session_labels(ui: Control) -> Array:
	var re := RegEx.create_from_string("  \\d+b  \\d+xp  ")
	var rows: Array = []
	var panel: Node = ui.get("_status_panel")
	var stack: Array = [panel] if panel != null else []
	while not stack.is_empty():
		var node: Node = stack.pop_front()
		if node is Label and re.search((node as Label).text) != null:
			rows.append(node)
		stack.append_array(node.get_children())
	rows.sort_custom(func(a, b): return (a as Label).position.y < (b as Label).position.y)
	return rows


func _session_rows(ui: Control) -> Array:
	return _session_labels(ui).map(func(l): return (l as Label).text)


func test_a_timestamp_reads_as_month_day_and_time() -> void:
	var ui: Control = load(UI).new()
	autofree(ui)
	assert_eq(ui._session_when({"timestamp": "2026-11-01T21:19:15"}), "11-01 21:19")
	assert_eq(ui._session_when({"timestamp": "2026-11-01 21:19:15"}), "11-01 21:19", "a space-separated stamp reads the same")
	assert_eq(ui._session_when({}), "—", "a session with no timestamp says so rather than inventing one")
	assert_eq(ui._session_when({"timestamp": "yesterday"}), "—", "and so does one that is not a timestamp")


func test_a_full_history_names_each_new_session_not_slot_ten() -> void:
	var cap: int = int(AutogrindSystem.MAX_SESSION_HISTORY)
	var history: Array = []
	for i in range(cap):
		history.append(_entry(1 + i, 10, 2 + i))
	AutogrindSystem.session_history = history
	var before: Array = _session_rows(await _console())
	assert_eq(before.size(), 5, "CONTROL: a full history shows its five newest sessions")
	## One more session, trimmed the way _record_session trims it.
	history = history.duplicate(true)
	history.append(_entry(20, 18, 30))
	history.remove_at(0)
	AutogrindSystem.session_history = history
	var after: Array = _session_rows(await _console())
	assert_eq(after.size(), 5, "CONTROL: still five rows after one more session")
	if before.is_empty() or after.is_empty():
		return
	assert_true(str(after[-1]).begins_with("11-20 18:15  30b"), "the newest row says when it ran: %s" % after[-1])
	assert_true(str(before[-1]).begins_with("11-10 10:15  11b"), "and so did the newest row before it: %s" % before[-1])
	assert_ne(str(after[-1]).split("  ")[0], str(before[-1]).split("  ")[0],
		"a new session's row is labelled differently from the last one's; \"#10\" both times was the defect")
	for row in before + after:
		assert_false(str(row).begins_with("#"), "no row is labelled by its slot in the capped history: %s" % row)


func test_a_long_row_wraps_inside_the_panel_at_the_largest_text_size() -> void:
	var presets: Array = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(presets.size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS must resolve")
	if presets.is_empty():
		return
	GameState.text_size_scale = float(presets.max())
	var long := _entry(30, 23, 99)
	long["total_exp"] = 9999
	long["reason"] = "HP threshold reached (30%) — Scriptweaver at 12%"
	var short_a := _entry(1, 9, 2)
	short_a["reason"] = "Stop"
	var short_b := _entry(2, 9, 3)
	short_b["reason"] = "Stop"
	AutogrindSystem.session_history = [long, short_a, short_b]
	var ui: Control = await _console()
	var labels: Array = _session_labels(ui)
	assert_eq(labels.size(), 3, "CONTROL: all three sessions are drawn")
	if labels.size() < 3:
		return
	var panel: Control = ui.get("_status_panel")
	var row: Label = labels[0]
	var px: int = TextScale.scaled(14)
	var one_line_w: float = UiFont.display().get_string_size(row.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	assert_gt(one_line_w, panel.size.x - row.position.x, "CONTROL: unwrapped, this row is wider than the panel at %sx" % GameState.text_size_scale)
	assert_gt(row.get_line_count(), 1, "so it wraps onto more lines")
	assert_lte(row.position.x + row.size.x, panel.size.x, "and its box stays inside the panel: %s + %s > %s" % [row.position.x, row.size.x, panel.size.x])
	var short: Label = labels[1]
	assert_gt(row.get_line_count(), short.get_line_count(), "CONTROL: the long row wraps to more lines than a short one")
	var per_line: float = float(row.get_line_height() + row.get_theme_constant("line_spacing"))
	var wrapped_step: float = short.position.y - row.position.y
	var plain_step: float = (labels[2] as Label).position.y - short.position.y
	assert_almost_eq(wrapped_step - plain_step, float(row.get_line_count() - short.get_line_count()) * per_line, 0.5,
		"each extra line a row wraps to pushes the next row down by one drawn line (%d vs %d lines)" % [row.get_line_count(), short.get_line_count()])
