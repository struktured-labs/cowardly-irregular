extends GutTest

var original_menu: Array

func before_each() -> void:
	original_menu = InputMap.action_get_events("ui_menu")
	InputProfileManager._configure_remote()


func after_each() -> void:
	InputMap.action_erase_events("ui_menu")
	for event in original_menu:
		InputMap.action_add_event("ui_menu", event)


func test_remote_keys_do_not_also_press_start() -> void:
	assert_false(ProjectSettings.get_setting("application/config/quit_on_go_back.android"))
	var actions := {KEY_ENTER: "ui_accept", KEY_ESCAPE: "ui_cancel", KEY_UP: "ui_up",
		KEY_DOWN: "ui_down", KEY_LEFT: "ui_left", KEY_RIGHT: "ui_right"}
	for key in actions:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = true
		assert_true(event.is_action_pressed(actions[key]))
		assert_false(event.is_action_pressed("ui_menu"))
	var start := InputEventJoypadButton.new()
	start.button_index = JOY_BUTTON_START
	start.pressed = true
	assert_true(start.is_action_pressed("ui_menu"))


func test_back_cancels_once_without_deleting_text_or_sticking() -> void:
	var keyboard := VirtualKeyboard.new()
	add_child_autofree(keyboard)
	keyboard.show()
	keyboard.input_text = "Hero"
	watch_signals(keyboard)
	InputProfileManager._send_back()
	Input.flush_buffered_events()
	assert_signal_emit_count(keyboard, "cancelled", 1)
	assert_eq(keyboard.input_text, "Hero")
	assert_false(Input.is_action_pressed("ui_cancel"))


func test_remote_back_discards_an_unconfirmed_name() -> void:
	var creation := CharacterCreationScreen.new()
	add_child_autofree(creation)
	creation._input_blocked = false
	var original: String = creation.party_customizations[0].name
	creation._start_name_editing()
	creation.party_customizations[0].name = "Draft"
	InputProfileManager._send_back()
	Input.flush_buffered_events()
	assert_false(creation._name_editing)
	assert_eq(creation.party_customizations[0].name, original)
