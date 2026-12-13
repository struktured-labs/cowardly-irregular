extends GutTest

## The console's RECENT SESSIONS rows began "#N", where N was the row's slot in AutogrindSystem.session_history, which is
## capped at MAX_SESSION_HISTORY (10). Once the history was full, the newest session always read "#10" and the five rows
## read #6..#10 forever, so it looked like a session count that never moved (his own history is at the cap). Each row now
## begins with when its session ran, "MM-DD HH:MM", read off the timestamp every recorded session carries.

const AutogrindState := preload("res://test/unit/helpers/autogrind_state.gd")
const UI := "res://src/ui/autogrind/AutogrindUI.gd"

var _ag: Dictionary
var _history_was: Array = []


func before_each() -> void:
	_ag = AutogrindState.snapshot()
	AutogrindSystem._test_disable_persistence = true
	AutobattleSystem._test_disable_persistence = true
	_history_was = AutogrindSystem.session_history.duplicate(true)


func after_each() -> void:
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


## The session rows under the status panel, top to bottom.
func _session_rows(ui: Control) -> Array:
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
	return rows.map(func(l): return (l as Label).text)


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
