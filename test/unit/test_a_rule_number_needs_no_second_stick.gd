extends GutTest

## A rule's number moved only with -/= or the right stick, so a phone, a TV remote and a SNES-style pad could not set it.
## Autobattle: A on a condition offers "Change the value", every stop the dial has. Autogrind: Select steps it, and wraps.

const AB := "res://src/ui/autobattle/AutobattleGridEditor.gd"
const AG := "res://src/ui/autogrind/AutogrindGridEditor.gd"
const ABProfiles := preload("res://test/unit/helpers/autobattle_profiles.gd")
const AutogrindState := preload("res://test/unit/helpers/autogrind_state.gd")

var _ab_entry: Dictionary = {}
var _ag_state: Dictionary
var _ab_was := false
var _ag_was := false
var _vp: SubViewport = null


func before_each() -> void:
	_ab_entry = ABProfiles.snapshot(AutobattleSystem)
	_ag_state = AutogrindState.snapshot()
	_ab_was = AutobattleSystem._test_disable_persistence
	_ag_was = AutogrindSystem._test_disable_persistence
	AutobattleSystem._test_disable_persistence = true
	AutogrindSystem._test_disable_persistence = true
	_vp = SubViewport.new()
	_vp.size = Vector2i(1280, 720)
	add_child_autofree(_vp)


func after_each() -> void:
	RealPads.fake_devices = null
	ABProfiles.restore(AutobattleSystem, _ab_entry)
	AutogrindState.restore(_ag_state)
	AutobattleSystem._test_disable_persistence = _ab_was
	AutogrindSystem._test_disable_persistence = _ag_was


func _editor(path: String, cond: Dictionary) -> Node:
	var ed: Node = load(path).new()
	_vp.add_child(ed)
	if path == AB:
		ed.setup("hero", "Hero")
	await get_tree().process_frame
	(ed.rules as Array).assign([{"conditions": [cond.duplicate(true)], "actions": [{"type": "attack", "target": "lowest_hp_enemy"} if path == AB else {"type": "heal_party"}], "enabled": true}])
	ed.cursor_row = 0
	ed.cursor_col = 0
	ed._refresh_grid()
	return ed


func _cond(ed: Node) -> Dictionary:
	return ed.rules[0]["conditions"][0]


func _spec(ed: Node) -> Dictionary:
	assert_true(ed._option_picker != null and is_instance_valid(ed._option_picker) and ed._option_picker.has_meta("spec"), "a list must be open")
	return ed._option_picker.get_meta("spec")


func _ids(spec: Dictionary) -> Array:
	return (spec["options"] as Array).map(func(o): return str(o["id"]))


func _select(ed: Node) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = JOY_BUTTON_BACK
	e.pressed = true
	ed._input(e)


func test_the_list_sets_an_exact_number_in_the_autobattle_grid() -> void:
	var ed := await _editor(AB, {"type": "hp_percent", "op": "<", "value": 50})
	ed._open_condition_editor()
	assert_has(_ids(_spec(ed)), ed.VALUE_ROW_ID, "A on a condition offers its value")
	assert_eq(_cond(ed), {"type": "hp_percent", "op": "<", "value": 50}, "opening the picker changes nothing")
	ed._commit_option_choice("condition_type", ed.VALUE_ROW_ID, {})
	var spec := _spec(ed)
	assert_eq((spec["options"] as Array).size(), 21, "0 to 100 in fives")
	assert_eq(int(ed._value_choices[int(spec["selected"])]["value"]), 50, "the list opens on the value it has")
	var values: Array = ed._value_choices.map(func(c): return int(c["value"]))
	var sorted := values.duplicate()
	sorted.sort()
	assert_eq(values, sorted, "lowest first")
	spec["selected"] = values.find(35)
	ed._option_picker.set_meta("spec", spec)
	ed._apply_option_picker_selection()
	assert_eq(int(_cond(ed)["value"]), 35, "the chosen row is the rule's number")
	assert_eq(str(_cond(ed)["op"]), "<", "and nothing else moved")


func test_a_name_can_be_chosen_from_the_list_too() -> void:
	var names: Array = load(AB).payload_vocabulary("element")
	var type := ""
	for t in AutobattleSystem.CONDITION_REQUIRED_FIELD:
		if AutobattleSystem.CONDITION_REQUIRED_FIELD[t] == "element":
			type = str(t)
	assert_ne(type, "", "PRECONDITION: some condition names an element")
	var ed := await _editor(AB, {"type": type, "element": names[0]})
	ed._open_condition_value_list()
	var offered: Array = ed._value_choices.map(func(c): return str(c["element"]))
	offered.sort()
	var want := names.map(func(n): return str(n))
	want.sort()
	assert_eq(offered, want, "each element once")


func test_a_condition_without_a_value_offers_no_value_row() -> void:
	var ed := await _editor(AB, {"type": "always"})
	ed._open_condition_editor()
	assert_does_not_have(_ids(_spec(ed)), ed.VALUE_ROW_ID, "there is nothing to change")


func test_select_steps_the_autogrind_value_and_comes_round() -> void:
	var ed := await _editor(AG, {"type": "party_hp_avg", "op": "<", "value": 90})
	var seen: Array = []
	for _i in 4:
		_select(ed)
		seen.append(int(_cond(ed)["value"]))
	assert_eq(seen, [95, 100, 0, 5], "up in fives, then round to the bottom")
	assert_eq(str(_cond(ed)["op"]), "<", "the comparison stays")


func test_select_reaches_every_autogrind_number_and_redraws() -> void:
	var ed := await _editor(AG, {"type": "reached_level", "op": ">=", "value": 99})
	_select(ed)
	assert_eq(int(_cond(ed)["value"]), 1, "a level comes round to 1, its own lowest")
	await get_tree().process_frame
	var cell: Control = ed._get_cell_at_cursor()
	assert_not_null(cell, "PRECONDITION: the cell is drawn")
	var words := " ".join(cell.find_children("*", "Label", true, false).map(func(l): return l.text))
	assert_true(words.contains("1") and not words.contains("99"), "the grid shows the new number: %s" % words)


func test_select_on_a_condition_with_no_value_changes_nothing() -> void:
	var ed := await _editor(AG, {"type": "always"})
	_select(ed)
	assert_eq(_cond(ed), {"type": "always"}, "nothing to step")


func test_the_autogrind_legend_names_the_button_only_with_a_pad() -> void:
	RealPads.fake_devices = {}
	var ed := await _editor(AG, {"type": "always"})
	assert_eq(ed._value_button_name(), "", "no pad, no button")
	RealPads.fake_devices = {0: {"name": "Xbox 360 Controller", "known": true}}
	assert_eq(ed._value_button_name(), InputProfileManager.hint_for_action("battle_toggle_auto") + " or ", "a pad is told its own button")


## The whole trip on an SN30: d-pad, face buttons, Select and Start through real input routing. No stick, no trigger.
func _press(button: int) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button
		e.pressed = down
		_vp.push_input(e, true)
	await get_tree().process_frame


func _walk_list_to(ed: Node, button: int, wanted: Callable) -> void:
	for _i in 80:
		var spec := _spec(ed)
		if wanted.call(spec["options"][int(spec["selected"])]):
			break
		await _press(button)
	var at := _spec(ed)
	assert_true(wanted.call(at["options"][int(at["selected"])]), "the d-pad reached the row")


func test_an_sn30_writes_hp_under_35_in_the_autobattle_grid() -> void:
	AutobattleSystem.set_character_script("hero", {"character_id": "hero", "name": "t", "rules": [{"conditions": [{"type": "always"}], "actions": [{"type": "attack", "target": "lowest_hp_enemy"}], "enabled": true}]})
	var ed: Node = load(AB).new()
	_vp.add_child(ed)
	ed.setup("hero", "Hero")
	await get_tree().process_frame
	assert_eq(str(_cond(ed).get("type", "")), "always", "PRECONDITION: the editor opened on the saved rule")
	await _press(JOY_BUTTON_B)
	await _walk_list_to(ed, JOY_BUTTON_DPAD_DOWN, func(o): return str(o["id"]) == "hp_percent")
	await _press(JOY_BUTTON_B)
	assert_true(ed._option_picker is RadialPicker, "PRECONDITION: the quick ring follows a new type")
	await _press(JOY_BUTTON_A)
	await _press(JOY_BUTTON_B)
	await _walk_list_to(ed, JOY_BUTTON_DPAD_UP, func(o): return str(o["id"]) == ed.VALUE_ROW_ID)
	await _press(JOY_BUTTON_B)
	await _walk_list_to(ed, JOY_BUTTON_DPAD_UP, func(o): return str(o["label"]).contains("35"))
	await _press(JOY_BUTTON_B)
	await _press(JOY_BUTTON_START)
	var saved: Dictionary = AutobattleSystem.get_character_script("hero")["rules"][0]["conditions"][0]
	assert_eq([str(saved["type"]), str(saved["op"]), int(saved["value"])], ["hp_percent", "<", 35], "HP < 35% is what was saved")


func test_an_sn30_writes_hp_under_35_in_the_autogrind_grid() -> void:
	assert_true(AutogrindSystem.set_autogrind_rules([{"conditions": [{"type": "always"}], "actions": [{"type": "stop_grinding"}], "enabled": true}]), "PRECONDITION: the first rule is valid")
	var ed: Node = load(AG).new()
	_vp.add_child(ed)
	ed.setup([])
	await get_tree().process_frame
	for _i in 40:
		if str(_cond(ed)["type"]) == "party_hp_avg":
			break
		await _press(JOY_BUTTON_B)
	for _i in 40:
		if int(_cond(ed)["value"]) == 35:
			break
		await _press(JOY_BUTTON_BACK)
	await _press(JOY_BUTTON_START)
	var saved: Dictionary = AutogrindSystem.get_autogrind_rules()[0]["conditions"][0]
	assert_eq([str(saved["type"]), str(saved["op"]), int(saved["value"])], ["party_hp_avg", "<", 35], "Party HP < 35% is what was saved")
