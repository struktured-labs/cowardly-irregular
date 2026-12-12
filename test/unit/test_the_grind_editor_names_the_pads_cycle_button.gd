extends GutTest

## The grind rule editor's second legend line read "C:Cycle ... Tab:Toggle" whatever the player held.
## A pad has neither key, yet its top face (JOY_BUTTON_Y) cycles a cell's operator and toggles a row.
## With a pad the line now names that button beside the key ("C/Y:Cycle", "Tab/Y:Toggle"), the way
## line one already writes "Del/X" for delete. The keyboard line is unchanged.

const AutogrindState := preload("res://test/unit/helpers/autogrind_state.gd")
const ED := "res://src/ui/autogrind/AutogrindGridEditor.gd"

const PADS := {
	"nintendo": "Nintendo Switch Pro Controller",
	"xbox": "Xbox Series Controller",
	"playstation": "Sony DualSense Wireless Controller",
}

var _ag_state
var _saved_persist := false
var _ed: Control = null


func before_each() -> void:
	_saved_persist = AutogrindSystem._test_disable_persistence
	AutogrindSystem._test_disable_persistence = true
	_ag_state = AutogrindState.snapshot()


func after_each() -> void:
	if _ed and is_instance_valid(_ed):
		_ed.queue_free()
	_ed = null
	AutogrindState.restore(_ag_state)
	AutogrindSystem._test_disable_persistence = _saved_persist


func _open() -> Control:
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	add_child_autofree(vp)
	_ed = load(ED).new()
	_ed.size = Vector2(1280, 720)
	vp.add_child(_ed)
	await get_tree().process_frame
	return _ed


func _pad_y(ed: Control) -> void:
	var ev := InputEventJoypadButton.new()
	ev.button_index = JOY_BUTTON_Y
	ev.pressed = true
	ed._input(ev)


func test_a_pad_is_told_the_button_that_cycles_and_toggles() -> void:
	var ed: Control = await _open()
	var names := {}
	for family in PADS.keys():
		var pad: String = InputProfileManager.button_name_for_index(JOY_BUTTON_Y, PADS[family])
		assert_ne(pad, "", "precondition: %s names its top face" % family)
		names[pad] = true
		var cycle: String = ed._key_and_pad("C", JOY_BUTTON_Y, PADS[family])
		var toggle: String = ed._key_and_pad("Tab", JOY_BUTTON_Y, PADS[family])
		gut.p("  %-12s %s:Cycle  %s:Toggle" % [family, cycle, toggle])
		assert_eq(cycle, "C/%s" % pad, "%s pad: Cycle names the key and the pad's top face" % family)
		assert_eq(toggle, "Tab/%s" % pad, "%s pad: Toggle names the key and the pad's top face" % family)
	assert_gt(names.size(), 1, "CONTROL: the families do not all print one name, so this reads the device")


func test_the_keyboard_line_is_unchanged() -> void:
	## CONTROL: no pad attached (run_tests.sh hides the host's), so the keyboard legend reads as before.
	var ed: Control = await _open()
	assert_eq(ed._key_and_pad("C", JOY_BUTTON_Y), "C")
	assert_eq(ed._key_and_pad("Tab", JOY_BUTTON_Y), "Tab")
	var found := false
	for ch in ed.get_children():
		if ch is Label and (ch as Label).text.begins_with("C:Cycle"):
			found = true
			assert_true((ch as Label).text.contains("Tab:Toggle"), "the keyboard line still names Tab: %s" % (ch as Label).text)
	assert_true(found, "the keyboard legend still opens with C:Cycle")


func test_the_named_button_really_cycles_and_toggles() -> void:
	## The hint is only true if the button does it: drive JOY_BUTTON_Y through the editor's own _input.
	var ed: Control = await _open()
	ed.rules = [{
		"enabled": true,
		"conditions": [{"type": "party_hp_avg", "op": "<", "value": 50}],
		"actions": [{"type": "stop_grinding"}],
	}]
	ed._refresh_grid()
	ed.cursor_row = 0
	ed.cursor_col = 0
	assert_true(ed._is_on_condition_cell(), "precondition: the cursor is on the condition")
	var op_was: String = str(ed.rules[0]["conditions"][0].get("op", ""))
	_pad_y(ed)
	assert_ne(str(ed.rules[0]["conditions"][0].get("op", "")), op_was, "the pad's top face cycled the operator")
	ed.cursor_col = 99
	assert_false(ed._is_on_condition_cell() or ed._is_on_action_cell(), "precondition: the cursor is off every cell")
	_pad_y(ed)
	assert_false(bool(ed.rules[0].get("enabled", true)), "the pad's top face toggled the row off")


func test_the_legend_asks_the_helper_for_both_tokens() -> void:
	## Headless runs have no pad, so a legend that went back to the literal "C:Cycle" would read the same
	## as the helper's keyboard branch. Read the source: the line builds both tokens through _key_and_pad.
	var src: String = FileAccess.get_file_as_string(ED)
	assert_ne(src, "", "precondition: the editor's source is readable")
	var at: int = src.find("help2.text =")
	assert_gt(at, -1, "precondition: the second legend line is built in this file")
	var line: String = src.substr(at, src.find("\n", at) - at)
	assert_false(line.contains("\"C:Cycle"), "the legend wrote C:Cycle itself, so a pad reads a key it lacks: %s" % line)
	assert_true(line.contains('_key_and_pad("C", JOY_BUTTON_Y)'), "Cycle asks _key_and_pad: %s" % line)
	assert_true(line.contains('_key_and_pad("Tab", JOY_BUTTON_Y)'), "Toggle asks _key_and_pad: %s" % line)
