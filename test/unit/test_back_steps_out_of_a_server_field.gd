extends GutTest

## In a text field of "Your AI Server" Back did nothing, so a pad or a remote was stuck there. It now steps out to
## Cancel and keeps what was typed; the letter key on Back still types.


func _event(key: Key) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = key
	ev.physical_keycode = key
	ev.pressed = true
	return ev


func _in_a_field() -> BYOKConfigPanel:
	var p := BYOKConfigPanel.new()
	add_child_autofree(p)
	await get_tree().process_frame
	await get_tree().process_frame
	p._base_url_field.text = "http://localhost:1234"
	p._base_url_field.grab_focus()
	assert_true(p._base_url_field.has_focus(), "CONTROL: a field has the focus")
	return p


func test_escape_steps_out_and_keeps_the_text() -> void:
	var p: BYOKConfigPanel = await _in_a_field()
	watch_signals(p)
	p._input(_event(KEY_ESCAPE))
	assert_true(p._cancel_btn.has_focus())
	assert_eq(p._base_url_field.text, "http://localhost:1234")
	assert_signal_not_emitted(p, "closed", "one Back only steps out")


func test_a_pads_back_steps_out_too() -> void:
	var p: BYOKConfigPanel = await _in_a_field()
	var pad: InputEvent = null
	for ev in InputMap.action_get_events("ui_cancel"):
		if ev is InputEventJoypadButton:
			pad = ev.duplicate()
	assert_not_null(pad, "CONTROL: Back has a pad button")
	pad.pressed = true
	p._input(pad)
	assert_true(p._cancel_btn.has_focus())


func test_the_letter_on_back_still_types() -> void:
	var p: BYOKConfigPanel = await _in_a_field()
	p._input(_event(KEY_Z))
	assert_true(p._base_url_field.has_focus())
