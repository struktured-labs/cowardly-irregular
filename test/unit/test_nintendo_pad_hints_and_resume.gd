extends GutTest


func test_nintendo_names_without_vendor_ids() -> void:
	for pad in ["Joy-Con (L)", "Joy-Con (R)", "Joy-Con L+R", "JoyCon Pair", "Pro Controller"]:
		assert_eq(InputProfileManager.face_family_for_device(pad), "nintendo", pad)
		assert_eq(InputProfileManager.button_name_for_index(JOY_BUTTON_A, pad), "Ⓑ", pad)
		assert_eq(InputProfileManager.button_name_for_index(JOY_BUTTON_B, pad), "Ⓐ", pad)
		assert_eq(InputProfileManager.button_name_for_index(JOY_BUTTON_START, pad), "Plus", pad)
		assert_eq(InputProfileManager.trigger_pair_hint(pad), "ZL/ZR", pad)
	assert_eq(InputProfileManager.trigger_pair_hint("Xbox Wireless Controller"), "LT/RT")


func _press(button: JoyButton) -> InputEventJoypadButton:
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	ev.pressed = true
	return ev


func test_a_shoulder_held_before_suspend_cannot_trigger_auto_heal_after_resume() -> void:
	var game: Node = autofree(load("res://src/GameLoop.gd").new())
	var shoulders: FieldShoulders = game._field_shoulders
	var left := _press(JOY_BUTTON_LEFT_SHOULDER)
	var right := _press(JOY_BUTTON_RIGHT_SHOULDER)
	shoulders.read(left, true)
	assert_eq(shoulders.read(right, true), FieldShoulders.BOTH, "CONTROL: L+R normally heals")
	for what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		shoulders.forget()
		shoulders.read(left, true)
		game._notification(what)
		assert_eq(shoulders.read(right, true), "", "R alone after %s must not heal" % what)
		assert_eq(shoulders.read(left, true), FieldShoulders.BOTH, "a fresh chord must still work")
