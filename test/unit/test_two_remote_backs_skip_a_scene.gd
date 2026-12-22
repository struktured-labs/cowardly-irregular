extends GutTest

## Hold-to-skip cannot be done from a TV remote: Android sends its Back as a press and release in one go, so the bar never filled and the prompt named an Esc key a remote does not have.
## Two Backs within BACK_AGAIN_SEC now skip; one only arms it. The hold is unchanged on a pad or keyboard.

const XBOX := "Xbox Wireless Controller"

var _d: CutsceneDirector
var _was_tv: bool


func before_each() -> void:
	_was_tv = KeyLabel.tv_remote
	Input.action_release("ui_cancel")
	_d = CutsceneDirector.new()
	add_child_autofree(_d)
	_d.set_process(false)
	_d._active = true
	_d._skip_hint_left = CutsceneDirector.SKIP_HINT_SEC


func after_each() -> void:
	KeyLabel.tv_remote = _was_tv
	Input.flush_buffered_events()
	Input.action_release("ui_cancel")
	if is_instance_valid(_d):
		_d._active = false


func test_one_back_arms_and_shows_the_prompt() -> void:
	InputProfileManager._send_back()
	_d._process(0.1)
	assert_false(_d._skipping, "one Back only ends a line; it must not lose the scene")
	assert_true(_d._skip_indicator.visible, "and it shows how to skip")
	assert_eq(_d._skip_indicator.modulate.a, 1.0, "at full strength, not the faint opening hint")


func test_two_quick_backs_skip() -> void:
	watch_signals(_d)
	InputProfileManager._send_back()
	_d._process(CutsceneDirector.BACK_AGAIN_SEC * 0.5)
	assert_false(_d._skipping, "CONTROL: the first Back did not skip")
	InputProfileManager._send_back()
	assert_true(_d._skipping, "the second Back within the window skips the scene")
	assert_signal_emit_count(_d, "cutscene_skipped", 1)


func test_two_slow_backs_do_not_skip() -> void:
	InputProfileManager._send_back()
	Input.flush_buffered_events()
	_d._process(CutsceneDirector.BACK_AGAIN_SEC + 0.1)
	assert_false(_d._skip_indicator.visible, "the prompt goes away when the window closes")
	InputProfileManager._send_back()
	assert_false(_d._skipping, "a Back after the window is a new first tap")


func test_backs_during_a_duel_never_skip() -> void:
	InputProfileManager._send_back()
	_d._battle_in_flight = true
	_d._process(0.1)
	InputProfileManager._send_back()
	assert_false(_d._skipping, "a duel owns the screen")
	_d._battle_in_flight = false
	InputProfileManager._send_back()
	assert_false(_d._skipping, "and a tap from before the duel does not count after it")


func _box(lines: int) -> CutsceneDialogue:
	var box := CutsceneDialogue.new()
	add_child_autofree(box)
	var queue: Array = []
	for i in lines:
		queue.append({"speaker": "Theron", "text": "Line %d." % i, "theme": "narrator", "portrait": "narrator"})
	box.show_dialogue(queue, true)
	_d._dialogue = box
	return box


func test_a_back_that_closes_the_backlog_does_not_count() -> void:
	var box := _box(3)
	for i in 2:
		box._finish_typing()
		box._advance_dialogue()
	box.open_backlog()
	assert_true(box.is_backlog_open(), "CONTROL: the backlog is up")
	InputProfileManager._send_back()
	assert_eq(_d._back_again_left, 0.0, "closing the backlog must not arm the skip")
	box.close_backlog()
	InputProfileManager._send_back()
	assert_false(_d._skipping, "so the next Back is only the first tap")
	assert_gt(_d._back_again_left, 0.0, "CONTROL: with the backlog shut a Back does arm it")


func test_a_back_that_calls_off_a_thinking_wait_does_not_count() -> void:
	var box := _box(1)
	box.set_thinking(true)
	assert_true(box.is_thinking(), "CONTROL: the box is waiting")
	InputProfileManager._send_back()
	assert_eq(_d._back_again_left, 0.0, "calling off the wait must not arm the skip")
	box.set_thinking(false)


## Intended: the first Back ends this dialogue, and a quick second one skips the scene even if the next box is already up.
func test_the_skip_reaches_across_the_next_dialogue() -> void:
	_box(1)
	InputProfileManager._send_back()
	_box(1)
	_d._process(CutsceneDirector.BACK_AGAIN_SEC * 0.5)
	InputProfileManager._send_back()
	assert_true(_d._skipping, "a scene that chains dialogues must still be skippable")


## Skipping a pop on the signal released the input lock before the Escape was delivered, so one Back also opened the field menu.
func test_a_pop_is_passed_by_the_back_itself_not_before_it() -> void:
	_d._pop = true
	var box := _box(1)
	watch_signals(box)
	InputProfileManager.remote_back.emit()
	InputProfileManager.remote_back.emit()
	assert_false(_d._skipping, "the signal alone must not end a pop, even twice")
	assert_eq(_d._back_again_left, 0.0, "nor arm a skip")
	assert_signal_not_emitted(box, "dialogue_finished", "CONTROL: nothing has reached the box yet")
	InputProfileManager._send_back()
	Input.flush_buffered_events()
	assert_signal_emitted(box, "dialogue_finished", "the Back's own Escape passes the aside")


func test_the_prompt_names_what_the_tv_player_holds() -> void:
	KeyLabel.tv_remote = true
	if Input.get_connected_joypads().is_empty():
		assert_eq(CutsceneDirector.skip_prompt_text(), "Back twice to skip")
	var with_pad: String = CutsceneDirector.skip_prompt_text(XBOX)
	assert_true(with_pad.begins_with("Hold ") and with_pad.contains(InputProfileManager.glyph_for_action("ui_cancel", XBOX)), "a pad on the TV can still hold: %s" % with_pad)
	assert_false(with_pad.contains("Esc"), "a TV has no Esc key: %s" % with_pad)
	KeyLabel.tv_remote = false
	assert_true(CutsceneDirector.skip_prompt_text(XBOX).ends_with("/ Esc to skip..."), "CONTROL: desktop keeps its prompt")
