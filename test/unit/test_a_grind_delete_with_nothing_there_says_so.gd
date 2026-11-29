extends GutTest

## The autogrind editor's Delete on the empty action slot and on the only rule's last condition did nothing and said nothing;
## on the empty AND slot it buzzed with no reason. Each now plays menu_error and says why, with the grid unchanged (the autobattle twin is cowir-sfx 29185).
## Driven through _input (Delete key and the pad's X); cues read through cooldown stamps, whose CONTROL is the first arm.

const AG_EDITOR := "res://src/ui/autogrind/AutogrindGridEditor.gd"
const AutogrindState := preload("res://test/unit/helpers/autogrind_state.gd")
const SfxState := preload("res://test/unit/helpers/sfx_state.gd")

const COND := {"type": "party_hp_avg", "op": "<", "value": 50}
const COND_B := {"type": "party_hp_avg", "op": ">", "value": 10}
const ACT := {"type": "switch_profile", "character_id": "hero", "profile_index": 0}
const NOTHING := "Nothing to delete here."
const ONLY_RULE := "The only rule keeps its last condition. Change it instead."

var _ag: Dictionary


func before_each() -> void:
	_ag = AutogrindState.snapshot()
	AutogrindSystem._test_disable_persistence = true
	SoundManager._sfx_cooldowns.clear()


func after_each() -> void:
	AutogrindState.restore(_ag)
	SoundManager._sfx_cooldowns.clear()
	SoundManager._sfx_suppressed_by_cooldown = false
	SfxState.release_streams()


func _stamped(key: String) -> bool:
	return SoundManager._sfx_cooldowns.has(key)


func _editor(rule_list: Array, row: int, col: int) -> Node:
	var ed: Node = load(AG_EDITOR).new()
	ed.size = Vector2(1280, 720)
	add_child_autofree(ed)
	await get_tree().process_frame
	var rules: Array = ed.get("rules") as Array
	rules.clear()
	for r in rule_list:
		rules.append((r as Dictionary).duplicate(true))
	ed.set("cursor_row", row)
	ed.set("cursor_col", col)
	ed._refresh_grid()
	SoundManager._sfx_cooldowns.clear()
	return ed


func _rule(conds: Array) -> Dictionary:
	return {"conditions": conds, "actions": [ACT.duplicate(true)], "enabled": true}


func _delete_key(ed: Node) -> void:
	var k := InputEventKey.new()
	k.keycode = KEY_DELETE
	k.pressed = true
	ed._input(k)


func _delete_pad(ed: Node) -> void:
	var b := InputEventJoypadButton.new()
	b.button_index = JOY_BUTTON_X
	b.pressed = true
	ed._input(b)


func _shown(ed: Node) -> String:
	var label: Label = ed.get("_status_label")
	return str(label.text) if label != null else ""


func _grid(ed: Node) -> String:
	return JSON.stringify(ed.get("rules"))


func test_the_cue_oracle_can_see_a_cue() -> void:
	assert_false(_stamped("menu_error"), "FLOOR: the stamp table starts clean")
	SoundManager.play_ui("menu_error")
	assert_true(_stamped("menu_error"), "CONTROL: play_ui leaves a stamp, or every arm here measures nothing")


func test_a_real_delete_still_deletes() -> void:
	var ed: Node = await _editor([_rule([COND, COND_B])], 0, 0)
	_delete_key(ed)
	assert_eq((((ed.get("rules") as Array)[0] as Dictionary)["conditions"] as Array).size(), 1, "CONTROL: Delete on one of two conditions removes it")
	assert_true(_stamped("menu_cancel"), "CONTROL: a real delete is heard as menu_cancel")
	assert_false(_stamped("menu_error"), "a real delete must not play the refusal")


func test_the_last_condition_of_one_of_two_rules_still_removes_the_rule() -> void:
	var ed: Node = await _editor([_rule([COND]), _rule([COND_B])], 0, 0)
	_delete_key(ed)
	assert_eq((ed.get("rules") as Array).size(), 1, "CONTROL: with another rule left, the rule goes")
	assert_false(_stamped("menu_error"), "removing a rule must not play the refusal")


func test_the_empty_and_slot_says_nothing_is_there() -> void:
	for press in [Callable(self, "_delete_key"), Callable(self, "_delete_pad")]:
		var ed: Node = await _editor([_rule([COND])], 0, 1)
		assert_eq(int(ed._get_condition_slots_for_row(0)), 2, "CONTROL: col 1 is the drawn empty AND slot")
		var before := _grid(ed)
		press.call(ed)
		assert_eq(_grid(ed), before, "%s: nothing changed" % press.get_method())
		assert_true(_stamped("menu_error"), "%s: the refusal is heard" % press.get_method())
		assert_eq(_shown(ed), NOTHING, "%s: the empty AND slot buzzed with no reason" % press.get_method())
		SoundManager._sfx_cooldowns.clear()


func test_the_empty_action_slot_says_nothing_is_there() -> void:
	## col 0 condition · 1 the AND slot · 2 the action · 3 the empty [+R] slot.
	var ed: Node = await _editor([_rule([COND])], 0, 3)
	assert_eq(3 - int(ed._get_condition_slots_for_row(0)), 1, "CONTROL: col 3 is one past the only action, the [+R] slot")
	assert_lt(3, int(ed._get_max_col_for_row(0)) + 1, "CONTROL: and col 3 is a column the cursor can reach")
	var before := _grid(ed)
	_delete_key(ed)
	assert_eq(_grid(ed), before, "nothing changed")
	assert_true(_stamped("menu_error"), "Delete on the empty action slot did nothing and said nothing")
	assert_eq(_shown(ed), NOTHING, "and it must say why")


func test_the_only_rules_last_condition_says_why_it_stays() -> void:
	var ed: Node = await _editor([_rule([COND])], 0, 0)
	var before := _grid(ed)
	_delete_key(ed)
	assert_eq(_grid(ed), before, "the only rule kept its condition")
	assert_true(_stamped("menu_error"), "Delete on the only rule's last condition did nothing and said nothing")
	assert_eq(_shown(ed), ONLY_RULE, "and it must say what to do instead")
