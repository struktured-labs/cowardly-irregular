extends GutTest

## On Android TV with no pad, every prompt named a keyboard key ("X", "Z", "S") the remote does not have. OK arrives as
## Enter and Back as Escape (InputProfileManager._send_back), so KeyLabel names those two buttons there.

var _was: bool


func before_each() -> void:
	_was = KeyLabel.tv_remote
	assert_true(Input.get_connected_joypads().is_empty(), "PRECONDITION: no pad, so captions name the remote or the keyboard")


func after_each() -> void:
	KeyLabel.tv_remote = _was


func _press(key: Key) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = key
	ev.pressed = true
	return ev


func test_a_desktop_build_still_names_the_keyboard() -> void:
	assert_false(_was, "a desktop build has no remote")
	assert_eq(KeyLabel.escape_name(), "Esc")
	for action in ["ui_accept", "ui_cancel", "ui_field_menu"]:
		assert_false(KeyLabel.first_key(action, "?") in ["OK", "Back", "?"], "%s names a key on a keyboard" % action)


func test_the_remote_names_are_the_buttons_that_work() -> void:
	KeyLabel.tv_remote = true
	assert_eq(InputProfileManager.hint_for_action("ui_accept"), "OK")
	assert_eq(InputProfileManager.hint_for_action("ui_cancel"), "Back")
	assert_true(_press(KEY_ENTER).is_action_pressed("ui_accept"), "OK, sent as Enter, confirms")
	assert_true(_press(KEY_ESCAPE).is_action_pressed("ui_cancel"), "Back, sent as Escape, cancels")
	assert_ne(KeyLabel.first_key("battle_defer", "?"), "Back", "CONTROL: an action the remote cannot press is not renamed")
	assert_ne(KeyLabel.first_key("battle_defer", "?"), "OK", "CONTROL: an action the remote cannot press is not renamed")


func test_back_opens_the_field_menu_and_the_tip_says_so() -> void:
	assert_true(OverworldMenu.is_toggle_event(_press(KEY_ESCAPE)), "the remote's Back opens the field menu")
	var ids: Array = OverworldMenu.BASE_MENU_OPTIONS.map(func(o): return o["id"])
	assert_has(ids, "settings", "and Settings is a row there, so the remote reaches it without Start")
	assert_false(TutorialHints.resolve_tokens("({field_menu})") == "(Back)", "CONTROL: a keyboard is told its own key")
	KeyLabel.tv_remote = true
	assert_eq(TutorialHints.resolve_tokens("({field_menu})"), "(Back)")
	assert_eq(TutorialHints.resolve_tokens("{confirm}/{cancel}"), "OK/Back")


func test_the_credits_say_back_skips() -> void:
	assert_eq(CreditsSequence.skip_hint_text(), "Esc: Skip", "CONTROL: the keyboard wording")
	KeyLabel.tv_remote = true
	assert_eq(CreditsSequence.skip_hint_text(), "Back: Skip")


func test_character_creation_offers_only_what_the_remote_has() -> void:
	var screen := CharacterCreationScreen.new()
	add_child_autofree(screen)
	var bar := Label.new()
	add_child_autofree(bar)
	screen._apply_instructions(bar)
	assert_string_contains(bar.text, "Skip", "CONTROL: a keyboard is offered Tab to skip")
	KeyLabel.tv_remote = true
	screen._apply_instructions(bar)
	assert_string_contains(bar.text, "[OK] Next Char")
	assert_string_contains(bar.text, "[Back] Back")
	assert_false(bar.text.contains("Skip"), "a remote has no Tab")
	assert_false(bar.text.contains("Enter"), "a remote has no Enter of its own; OK is Next Char")


func test_ok_on_the_last_character_finishes_creation() -> void:
	var screen := CharacterCreationScreen.new()
	add_child_autofree(screen)
	screen._input_blocked = false
	screen.current_character_index = 3
	screen.current_option_index = CharacterCreationScreen.OPTIONS.size() - 1
	assert_ne(CharacterCreationScreen.OPTIONS[screen.current_option_index], "name", "PRECONDITION: OK here is not the name grid")
	watch_signals(screen)
	screen._input(_press(KEY_ENTER))
	assert_signal_emit_count(screen, "creation_complete", 1)
