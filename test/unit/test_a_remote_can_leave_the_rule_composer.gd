extends GutTest

## With the prompt field selected, which is how the composer opens, Back did nothing on a remote or a pad: every key was taken for
## typing. And with only a remote the screen named W and PageUp/PageDown.

var _was: bool
var _panel
var _left: int


func before_each() -> void:
	_was = KeyLabel.tv_remote
	KeyLabel.tv_remote = true
	RealPads.fake_devices = {}
	_left = 0
	_panel = load("res://src/ui/autobattle/RuleComposerOverlay.tscn").instantiate()
	add_child_autofree(_panel)
	_panel.cancelled.connect(func(): _left += 1)
	_panel.open("autobattle", "hero", [])
	await wait_process_frames(2)


func after_each() -> void:
	KeyLabel.tv_remote = _was
	RealPads.fake_devices = null


func _key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = true
	_panel._input(ev)


func test_back_leaves_while_the_field_is_selected() -> void:
	assert_true(_panel._prompt_field.has_focus(), "PRECONDITION: it opens on the field")
	_key(KEY_Z)
	assert_eq(_left, 0, "Z is Back's letter and still types")
	_key(KEY_ESCAPE)
	assert_eq(_left, 1, "a remote's Back, and Escape")


func test_a_pads_back_leaves_too() -> void:
	RealPads.fake_devices = {0: {"name": "Xbox Wireless Controller", "known": true}}
	var ev := InputEventJoypadButton.new()
	ev.pressed = true
	for bound in InputMap.action_get_events("ui_cancel"):
		if bound is InputEventJoypadButton:
			ev.button_index = bound.button_index
	assert_true(ev.is_action_pressed("ui_cancel"), "PRECONDITION: the pad's Back")
	_panel._input(ev)
	assert_eq(_left, 1)


func test_the_captions_name_only_what_a_remote_has() -> void:
	_panel._refresh_captions()
	assert_eq(_panel._regen_button.text, "Regenerate")
	assert_eq(_panel._cancel_button.text, "Cancel (Back)")
	assert_eq(_panel._scroll_hint_text(), "↑/↓")
	KeyLabel.tv_remote = false
	_panel._refresh_captions()
	assert_string_contains(_panel._regen_button.text, "(", "CONTROL: a keyboard is still told its key")


## cowir-ai 40194: "Cancel (Z)" while Z types a z.
func test_a_keyboard_is_told_escape_while_it_types() -> void:
	KeyLabel.tv_remote = false
	_panel._refresh_captions()
	assert_eq(_panel._cancel_button.text, "Cancel (Esc)")
	_panel._cancel_button.grab_focus()
	await wait_process_frames(1)
	assert_eq(_panel._cancel_button.text, "Cancel (%s)" % InputProfileManager.hint_for_action("ui_cancel"), "off the field the letter works again")


func test_up_and_down_only_scroll_what_runs_over() -> void:
	var ev := InputEventKey.new()
	ev.keycode = KEY_DOWN
	ev.pressed = true
	assert_eq(_panel._preview_overflow(), 0.0, "PRECONDITION: nothing composed yet")
	assert_false(_panel._remote_scrolls(ev), "so Down still moves between the buttons")
