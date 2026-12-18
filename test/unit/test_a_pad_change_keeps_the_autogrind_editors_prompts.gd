extends GutTest

const AutogrindState := preload("res://test/unit/helpers/autogrind_state.gd")

## The autogrind editor rebuilds on a pad change, and _build_ui frees EVERY child. It deferred for the
## composer only, but the rename keyboard and the restore-defaults prompt are children too: plugging in
## a pad mid-rename freed the keyboard and the half-typed name, and freed the prompt under the player.
## The autobattle twin already deferred for every modal (_modal_open). Headless has no pads, so the
## arms EMIT the signals.

var _ag_state: Dictionary
var _editor


func before_each() -> void:
	_ag_state = AutogrindState.snapshot()
	AutogrindSystem._test_disable_persistence = true
	_editor = preload("res://src/ui/autogrind/AutogrindGridEditor.gd").new()
	add_child_autofree(_editor)
	await get_tree().process_frame
	await get_tree().process_frame


func after_each() -> void:
	AutogrindSystem._test_disable_persistence = false
	AutogrindState.restore(_ag_state)


func _ids_except(skip) -> Array:
	var skip_id: int = skip.get_instance_id() if is_instance_valid(skip) else 0
	var out: Array = []
	for c in _editor.get_children():
		if c.get_instance_id() != skip_id and not c.is_queued_for_deletion():
			out.append(c.get_instance_id())
	return out


func _alive(n) -> bool:
	return n != null and is_instance_valid(n) and not n.is_queued_for_deletion() and n.is_inside_tree()


func test_a_pad_change_keeps_the_rename_keyboard() -> void:
	_editor._open_rename_profile()
	var kb = _editor._keyboard
	assert_true(_alive(kb), "CONTROL: the rename keyboard must be open before the pad changes")
	var grid_before := _ids_except(kb)
	assert_gt(grid_before.size(), 0, "CONTROL: the editor must have built something to rebuild")

	Input.joy_connection_changed.emit(0, true)
	await get_tree().process_frame
	await get_tree().process_frame

	assert_true(_alive(kb) and _editor._keyboard == kb,
		"a pad connected mid-rename and the rebuild freed the keyboard, and the name being typed")
	assert_eq(_ids_except(kb), grid_before, "the editor rebuilt under the open keyboard")

	_editor._on_rename_cancelled()
	await get_tree().process_frame
	assert_ne(_ids_except(null), grid_before,
		"the keyboard closed and the deferred pad change never applied: the captions stay stale")


func test_a_rebind_keeps_the_restore_prompt() -> void:
	_editor._show_reset_confirmation()
	var prompt = _editor._reset_confirm
	assert_true(_alive(prompt), "CONTROL: the restore prompt must be open before the rebind")
	var grid_before := _ids_except(prompt)

	InputProfileManager.bindings_changed.emit()
	await get_tree().process_frame
	await get_tree().process_frame

	assert_true(_alive(prompt) and _editor._reset_confirm == prompt,
		"a rebind freed the restore-defaults prompt under the player")
	assert_eq(_ids_except(prompt), grid_before, "the editor rebuilt under the open prompt")

	_editor._dismiss_reset_confirm()
	await get_tree().process_frame
	assert_ne(_ids_except(null), grid_before,
		"the prompt closed and the deferred rebind never applied: the captions stay stale")
