extends GutTest

const AutogrindState := preload("res://test/unit/helpers/autogrind_state.gd")
const UIScript = preload("res://src/ui/autogrind/AutogrindUI.gd")

## The permadeath confirmation was mouse-only: its YES/NO were click areas and no input arm knew the
## dialog existed, so a pad player who picked Permadeath from the options ring (the pad's only route,
## struktured 2026-09-06) could not answer it, and their presses drove the console behind it. A pad
## change rebuilt the console and freed the prompt as well. Arms drive _input with actions.

var _ag_state: Dictionary
var _ui


func before_each() -> void:
	_ag_state = AutogrindState.snapshot()
	AutogrindSystem._test_disable_persistence = true
	AutogrindSystem.enable_permadeath_staking(false)
	_ui = UIScript.new()
	add_child_autofree(_ui)
	await get_tree().process_frame
	await get_tree().process_frame


func after_each() -> void:
	AutogrindSystem.enable_permadeath_staking(false)
	AutogrindSystem._test_disable_persistence = false
	AutogrindState.restore(_ag_state)


func _press(action: String) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	_ui._input(e)


func _dialog() -> Node:
	for c in _ui.find_children("PermadeathDialog", "", true, false):
		if not c.is_queued_for_deletion() and not c.get_parent().is_queued_for_deletion():
			return c
	return null


func _open() -> void:
	_ui._toggle_permadeath_staking()
	assert_not_null(_dialog(), "CONTROL: picking Permadeath with the stake off must open the prompt")
	assert_false(bool(AutogrindSystem.permadeath_staking_enabled), "CONTROL: the prompt must not arm the stake by opening")


func test_a_pad_can_say_yes() -> void:
	_open()
	_press("ui_left")
	_press("ui_accept")
	assert_true(bool(AutogrindSystem.permadeath_staking_enabled),
		"Left then Confirm on the prompt did not arm the stake: a pad cannot enable permadeath")
	await get_tree().process_frame
	assert_null(_dialog(), "the prompt stayed up after a pad answered YES")


func test_confirm_alone_and_cancel_both_mean_no() -> void:
	_open()
	_press("ui_accept")
	assert_false(bool(AutogrindSystem.permadeath_staking_enabled),
		"one Confirm armed an irreversible stake: the prompt must start on NO")
	await get_tree().process_frame
	assert_null(_dialog(), "Confirm on NO did not close the prompt")

	_open()
	_press("ui_left")
	_press("ui_cancel")
	assert_false(bool(AutogrindSystem.permadeath_staking_enabled), "Cancel armed the stake")
	await get_tree().process_frame
	assert_null(_dialog(), "Cancel did not close the prompt: a pad player is stuck behind it")
	assert_true(is_instance_valid(_ui) and _ui.is_inside_tree(), "Cancel on the prompt closed the whole console")


func test_a_pad_change_keeps_the_prompt() -> void:
	_open()
	var before := _dialog()
	Input.joy_connection_changed.emit(0, true)
	await get_tree().process_frame
	await get_tree().process_frame
	## is_instance_valid, not assert_eq: a freed object compares equal to the null _dialog() returns.
	assert_true(is_instance_valid(before) and _dialog() == before,
		"a pad change rebuilt the console and freed the open permadeath prompt")
	var ids: Array = []
	for c in _ui.get_children():
		ids.append(c.get_instance_id())
	_press("ui_cancel")
	await get_tree().process_frame
	var after: Array = []
	for c in _ui.get_children():
		after.append(c.get_instance_id())
	assert_ne(after, ids, "the prompt closed and the deferred pad change never applied: captions stay stale")
