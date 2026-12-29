extends GutTest

## The autogrind console's options (safety stops, permadeath, presets, saved grinds, files) open on a pad's shoulders or O,
## so a TV remote had none of them; and a ring of more than ten turns its pages on the shoulders, so a remote saw page one
## of any. Left from the first column opens them there, and each page ends in a More slot.
## Every arm drives the real console with what a remote sends: arrows, Enter (OK) and Escape (Back).

const AutogrindState := preload("res://test/unit/helpers/autogrind_state.gd")
const UI := "res://src/ui/autogrind/AutogrindUI.gd"

var _ag: Dictionary
var _was: bool
var _ui: Node


func before_each() -> void:
	assert_true(RealPads.none(), "PRECONDITION: no pad attached")
	_ag = AutogrindState.snapshot()
	_was = KeyLabel.tv_remote
	AutogrindSystem._test_disable_persistence = true
	AutobattleSystem._test_disable_persistence = true


func after_each() -> void:
	KeyLabel.tv_remote = _was
	AutogrindState.restore(_ag)


func _console(remote: bool) -> void:
	KeyLabel.tv_remote = remote
	_ui = load(UI).new()
	add_child_autofree(_ui)
	_ui.visible = true
	await wait_frames(2)
	_ui.rules = [
		{"conditions": [{"type": "member_hp", "op": "<", "value": 30}],
			"actions": [{"type": "heal_party"}, {"type": "stop_grinding"}], "enabled": true},
	]
	_ui._refresh_grid()
	_ui.cursor_row = 0
	_ui.cursor_col = 0
	_ui._update_cursor()


func _press(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	get_viewport().push_input(ev)
	await wait_frames(1)


func _ring() -> RadialPicker:
	return _ui._options_ring if _ui._options_ring != null and is_instance_valid(_ui._options_ring) else null


func _label(ring: RadialPicker) -> String:
	return str(ring._options[ring._selected]["label"])


## Steps the open ring to `label` as a player would: round the page with the arrows, OK on More for the next one.
func _pick(label: String) -> bool:
	if _ring() == null:
		return false
	for page in _ring()._page_count():
		for arrow in [KEY_RIGHT, KEY_DOWN, KEY_LEFT, KEY_UP]:
			for i in RadialPicker.RING_CAPACITY:
				if _label(_ring()) == label:
					await _press(KEY_ENTER)
					return true
				await _press(arrow)
		for arrow in [KEY_UP, KEY_LEFT, KEY_UP]:
			for i in RadialPicker.RING_CAPACITY:
				if _label(_ring()).begins_with("More"):
					break
				await _press(arrow)
		if not _label(_ring()).begins_with("More"):
			return false
		await _press(KEY_ENTER)
		if _ring() == null:
			return false
	return false


func test_left_from_the_first_column_opens_the_options() -> void:
	await _console(true)
	_ui.cursor_col = 1
	await _press(KEY_LEFT)
	assert_null(_ring(), "CONTROL: Left inside the grid only moves the cursor")
	assert_eq(_ui.cursor_col, 0)
	await _press(KEY_LEFT)
	assert_not_null(_ring(), "Left again opens the options")
	await _press(KEY_ESCAPE)
	assert_null(_ring(), "Back closes them")
	assert_true(_ui.visible, "and leaves the console up")


func test_every_option_is_on_a_page_a_remote_can_turn_to() -> void:
	await _console(true)
	await _press(KEY_LEFT)
	var ring := _ring()
	assert_gt(ring._page_count(), 2, "PRECONDITION: more than one page")
	var seen: Array = []
	for page in ring._page_count():
		var slice := ring._page_slice()
		assert_true(str(slice.back()["id"]) == RadialPicker.NEXT_PAGE_ID, "page %d ends in More" % page)
		for opt in slice:
			seen.append(str(opt["id"]))
		ring._selected = page * RadialPicker.RING_CAPACITY + slice.size() - 1
		await _press(KEY_ENTER)
		assert_not_null(_ring(), "More turns the page, it does not choose")
		if _ring() == null:
			return  # `ring` is freed; the lines below would crash, not fail
	assert_eq(ring._page, 0, "and the last one comes round to the first")
	for opt in _ui._options_ring_spec()["options"]:
		assert_has(seen, str(opt["id"]))


func test_delete_last_action_then_undo() -> void:
	await _console(true)
	var before: Array = _ui.rules.duplicate(true)
	await _press(KEY_LEFT)
	assert_true(await _pick("Delete Last Action"), "the row can be reached with the arrows")
	assert_eq(_ui.rules[0]["actions"], [{"type": "heal_party"}])
	await _press(KEY_LEFT)
	assert_true(await _pick("Undo Last Delete"))
	assert_eq(_ui.rules, before, "undo restores the rule exactly")


func test_a_row_on_the_second_page_works() -> void:
	await _console(true)
	await _press(KEY_LEFT)
	var was := str(_ui._safety_label("items"))
	var label := "Stop when Out of Items: %s" % was
	var first := (_ring()._page_slice() if _ring() else []).map(func(o): return str(o["label"]))
	assert_does_not_have(first, label, "CONTROL: it is not on the first page")
	assert_true(await _pick(label))
	assert_ne(str(_ui._safety_label("items")), was, "the safety stop moved")


func test_the_console_names_no_key_a_remote_lacks() -> void:
	await _console(true)
	var said := "%s %s %s %s" % [_ui._hint_strip_text(), _ui._permadeath_caption(false), _ui._toggle_token(), _ui._options_route("R", "resume")]
	for opt in _ui._options_ring_spec()["options"]:
		said += " " + str(opt["label"])
	assert_false(said.contains("["), "no [key] in: %s" % said)
	assert_null(RegEx.create_from_string("\\((?:[A-Z]|Tab|Shift[^)]*|\\d)\\)").search(said), "no (key) in: %s" % said)
	assert_string_contains(said, "OPTIONS")


func test_a_keyboard_keeps_the_console_it_had() -> void:
	await _console(false)
	await _press(KEY_LEFT)
	assert_null(_ring(), "Left at the edge opens nothing")
	await _press(KEY_O)
	assert_not_null(_ring(), "O does")
	assert_eq(_ring()._options, _ui._options_ring_spec()["options"], "with no More slot")
	assert_string_contains(str(_ui._options_ring_spec()["options"][0]["label"]), "(H)")


## Seen in the first remote run's pictures (2026-12-28): the bar said "[H] LUDICROUS" and the ring "1 / 4 [Q/W]", keys a remote lacks.
func test_the_console_and_its_ring_name_no_key_a_remote_lacks() -> void:
	var lacks := RegEx.create_from_string("\\[[A-Z]\\]|\\[[A-Z]/[A-Z]\\]|\\bL\\+R\\b|\\bLB\\b|\\bRB\\b|\\bTab\\b|\\bF\\d\\b")
	await _console(false)
	var seen: Array = _said(_ui).filter(func(t): return lacks.search(t) != null)
	assert_gt(seen.size(), 0, "CONTROL: on a keyboard the same scan finds such keys")
	await _console(true)
	assert_eq(_said(_ui).filter(func(t): return lacks.search(t) != null), [])
	assert_has(_said(_ui), "OPTIONS / LUDICROUS: OFF", "and it says where the switch is")
	await _press(KEY_LEFT)
	var ring := _ring()
	assert_not_null(ring, "PRECONDITION: the ring is open")
	assert_gt(ring._page_count(), 1, "PRECONDITION: it has pages")
	assert_eq(str(ring._centre_blocks().back()["text"]), "1 / %d" % ring._page_count())
	assert_eq(RadialPicker.hint_line(), "↑↓←→ Aim   OK Confirm   Back: Close")


func _said(root: Node) -> Array:
	return root.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree()).map(func(l): return l.text)
