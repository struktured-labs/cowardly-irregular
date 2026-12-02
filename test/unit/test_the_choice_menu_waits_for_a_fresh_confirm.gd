extends GutTest

## Confirm on an NPC choice used to pick option 1 immediately: the player thought they were
## closing the NPC's last words, but those words had already closed and the menu was up, so
## the same press — or a held / buffered one — selected the highlighted row.
##
## The menu now ignores confirm and click for CONFIRM_LOCKOUT_SEC after it appears, and until
## the player has released accept or the mouse button and pressed again. The last line can also
## stay on screen under the menu so there is nothing to "close."

const MenuScript = preload("res://src/llm/DialogueChoiceMenu.gd")
const DialogueScript = preload("res://src/cutscene/CutsceneDialogue.gd")

var _menu: Node


func before_each() -> void:
	Input.action_release("ui_accept")
	Input.action_release("ui_cancel")
	_menu = MenuScript.new()
	add_child_autofree(_menu)


func after_each() -> void:
	Input.action_release("ui_accept")
	Input.action_release("ui_cancel")


func _press(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	_menu._input(ev)


func _present(options: Array = ["Ask about the cave.", "Say goodbye."]) -> Array:
	var result := [null]
	var runner := func() -> void:
		result[0] = await _menu.present(options)
	runner.call()
	return result


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _wait_past_lockout() -> void:
	Input.action_release("ui_accept")
	var until: int = Time.get_ticks_msec() + int(round((MenuScript.CONFIRM_LOCKOUT_SEC + 0.05) * 1000.0))
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame


func test_a_confirm_on_the_frame_the_choices_appear_does_not_select() -> void:
	var result := _present()
	assert_true(_menu._active, "control: the menu is up as soon as present() builds")
	_press("ui_accept")
	await _frames(2)
	assert_true(_menu._active, "a confirm on the appearance frame must not pick option 1")
	assert_eq(result[0], null, "present() must still be waiting")
	_menu.dismiss()
	await _frames(2)


func test_a_confirm_during_the_lockout_does_not_select() -> void:
	var result := _present()
	await _frames(1)
	# Mid-window: later than the first frame, still inside 0.35s.
	var mid: int = Time.get_ticks_msec() + int(round(MenuScript.CONFIRM_LOCKOUT_SEC * 0.5 * 1000.0))
	while Time.get_ticks_msec() < mid:
		await get_tree().process_frame
	assert_true(_menu._active, "control: still inside the lockout")
	_press("ui_accept")
	await _frames(2)
	assert_true(_menu._active, "a confirm during the lockout must not pick")
	assert_eq(result[0], null)
	_menu.dismiss()
	await _frames(2)


func test_a_held_confirm_through_the_lockout_does_not_select() -> void:
	# The press that closed the last line is still down when the menu appears.
	Input.action_press("ui_accept")
	var result := _present()
	await _frames(1)
	_press("ui_accept")
	var until: int = Time.get_ticks_msec() + int(round((MenuScript.CONFIRM_LOCKOUT_SEC + 0.05) * 1000.0))
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame
	_press("ui_accept")
	await _frames(2)
	assert_true(_menu._active, "a held confirm must not select even after the lockout elapses")
	assert_eq(result[0], null)
	Input.action_release("ui_accept")
	_menu.dismiss()
	await _frames(2)


func test_a_fresh_confirm_after_the_lockout_selects_the_highlighted_option() -> void:
	var result := _present(["Ask about the cave.", "Say goodbye."])
	await _frames(1)
	await _wait_past_lockout()
	_press("ui_down")
	_press("ui_accept")
	await _frames(3)
	assert_eq(result[0], "Say goodbye.", "a fresh confirm after the lockout picks the highlighted row")
	assert_false(_menu._active)


func test_a_click_during_the_lockout_does_not_select() -> void:
	var result := _present()
	await _frames(1)
	_menu._on_row_click(0)
	await _frames(2)
	assert_true(_menu._active, "a click on the first row during the lockout must not pick")
	assert_eq(result[0], null)
	await _wait_past_lockout()
	_menu._on_row_click(1)
	await _frames(3)
	assert_eq(result[0], "Say goodbye.", "a click after the lockout and a mouse-up picks the row")


func test_the_last_line_stays_visible_when_kept_for_a_choice() -> void:
	var box: Node = add_child_autofree(DialogueScript.new())
	box.show_dialogue([
		{"speaker": "Elder Theron", "text": "Will you help us?", "theme": "elder", "portrait": "elder"},
	], true)
	box._finish_typing()
	assert_true(box.visible, "control: the box is up")
	box._advance_dialogue()
	assert_true(box.visible, "the last line must stay on screen for the choice menu")
	assert_true(box._holding_last_line, "the box is holding the line, not closing")
	assert_string_contains(str(box._text_label.text), "Will you help us?",
		"the NPC's last words are still readable")
	if box._advance_hint:
		assert_false(box._advance_hint.visible, "the advance hint is gone — confirm no longer closes the line")
	box.dismiss_held_line()
	assert_false(box.visible, "dismiss_held_line hides the box once the choice is done")
