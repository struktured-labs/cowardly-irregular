extends GutTest

## The left stick click opened the full battle log and then nothing scrolled it but a mouse, while the command menu behind it
## still took the d-pad and Confirm. A TV remote could not open it at all.

const SCENE := preload("res://src/battle/BattleScene.tscn")
const FullLogView := preload("res://src/battle/FullLogView.gd")
const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
const SoundState := preload("res://test/unit/helpers/sound_state.gd")

var _guard
var _was_remote: bool
var _tips: int
var _scene: Node = null


func before_each() -> void:
	AutobattleSystem._test_disable_persistence = true
	_guard = BattleStateGuard.new()
	_guard.snapshot()
	_was_remote = KeyLabel.tv_remote
	_tips = TutorialHint._active_count
	assert_true(RealPads.none(), "PRECONDITION: no pad attached")
	_scene = SCENE.instantiate()
	_scene.encounter_enemies = ["goblin"]
	add_child_autofree(_scene)
	for i in 3:
		await get_tree().process_frame
	TutorialHint._active_count = 0  # a tip on screen rightly owns every press


func after_each() -> void:
	Input.action_release("ui_up")
	KeyLabel.tv_remote = _was_remote
	RealPads.fake_devices = {}
	TutorialHint._active_count = _tips
	_guard.restore()


func after_all() -> void:
	SoundState.restore()


func _button(index: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = index
	e.pressed = true
	return e


## Opens the log over 80 lines and returns it, scrolled to its end, or null.
func _open() -> Control:
	for i in 80:
		_scene._on_battle_log_message("Fighter attacks Goblin for %d damage." % (i + 7))
	_scene._toggle_log_overlay()
	for i in 3:
		await get_tree().process_frame
	assert_not_null(_scene._log_overlay, "CONTROL: the log opened")
	return _scene._log_overlay


func _command_menu() -> Win98Menu:
	var menu := Win98Menu.new()
	menu.is_root_menu = true
	menu.battle_mode = true
	add_child_autofree(menu)
	menu.setup("Command", [{"id": "a", "label": "Attack", "data": null}, {"id": "b", "label": "Defer", "data": null}], Vector2(10, 10), "fighter")
	menu._can_accept_input = true
	menu.selected_index = 0
	return menu


func test_the_dpad_scrolls_it() -> void:
	var log_view := await _open()
	if log_view == null:
		return
	var end: int = log_view.scroller.scroll_vertical
	assert_gt(end, 200, "CONTROL: it opens at the newest line of a long log")
	log_view._input(_button(JOY_BUTTON_DPAD_UP))
	var up: int = log_view.scroller.scroll_vertical
	assert_lt(up, end, "Up goes back to older lines")
	log_view._input(_button(JOY_BUTTON_DPAD_DOWN))
	assert_gt(log_view.scroller.scroll_vertical, up, "Down comes forward again")


## A press is stepped by _input and also polled for hold-to-repeat, so one tap must not count twice.
func test_a_tap_is_one_step() -> void:
	var log_view := await _open()
	if log_view == null:
		return
	log_view.set_process(false)  # the frames are driven by hand below
	var one_step: int = int(roundf(TextScale.scaled(16) * FullLogView.LINES_PER_STEP))
	var start: int = log_view.scroller.scroll_vertical
	log_view._repeat.focused_check = func(): return true
	Input.action_press("ui_up")
	log_view._input(_button(JOY_BUTTON_DPAD_UP))
	for i in 5:
		log_view._process(0.016 * Engine.time_scale)
	var tapped: int = start - log_view.scroller.scroll_vertical
	for i in 60:
		log_view._process(0.016 * Engine.time_scale)
	var held: int = start - log_view.scroller.scroll_vertical
	Input.action_release("ui_up")
	assert_eq(tapped, one_step, "a tap held for five frames moves one step")
	assert_gt(held, one_step, "CONTROL: a real hold keeps going")


## A stick sends a burst of events as it travels; one push is one step, as in every menu.
func test_one_stick_push_is_one_step() -> void:
	var log_view := await _open()
	if log_view == null:
		return
	log_view.set_process(false)
	var start: int = log_view.scroller.scroll_vertical
	Input.action_press("ui_up")  # what the engine holds while the stick is over
	for y in [-0.6, -0.75, -0.9, -1.0]:
		var e := InputEventJoypadMotion.new()
		e.axis = JOY_AXIS_LEFT_Y
		e.axis_value = y
		log_view._input(e)
	var moved: int = start - log_view.scroller.scroll_vertical
	Input.action_release("ui_up")
	MenuNav.step(InputEventJoypadMotion.new())  # the latch clears on the next event, as it does in play
	assert_eq(moved, int(roundf(TextScale.scaled(16) * FullLogView.LINES_PER_STEP)), "one push, one step")


func test_the_menu_behind_it_does_nothing() -> void:
	var menu := _command_menu()
	menu._input(_button(JOY_BUTTON_DPAD_DOWN))
	assert_eq(menu.selected_index, 1, "CONTROL: with no log up the d-pad moves the menu")
	menu.selected_index = 0
	if await _open() == null:
		return
	menu._input(_button(JOY_BUTTON_DPAD_DOWN))
	assert_eq(menu.selected_index, 0, "the cursor stays put behind the log")
	watch_signals(menu)
	menu._input(_button(JOY_BUTTON_B))
	assert_signal_not_emitted(menu, "item_selected", "Confirm does not act behind the log")
	_scene._toggle_log_overlay()
	menu._input(_button(JOY_BUTTON_DPAD_DOWN))
	assert_eq(menu.selected_index, 1, "and the menu answers again the moment it closes")
	menu._input(_button(JOY_BUTTON_B))
	assert_signal_emitted(menu, "item_selected", "CONTROL: that same Confirm acts once the log is gone")


func test_back_and_the_stick_click_close_it() -> void:
	for index in [JOY_BUTTON_A, JOY_BUTTON_LEFT_STICK]:
		var log_view := await _open()
		if log_view == null:
			return
		log_view._input(_button(index))
		assert_null(_scene._log_overlay, "button %d closes the log" % index)
		await get_tree().process_frame


func test_the_close_button_names_the_device_in_hand() -> void:
	var log_view := await _open()
	if log_view == null:
		return
	assert_eq(log_view.close_btn.text, "✕ Close (%s)" % InputProfileManager.hint_for_action("battle_open_log"))
	var keyboard: String = log_view.close_btn.text
	RealPads.fake_devices = {0: {"name": "Xbox Series Controller", "known": true}}
	log_view.refresh_caption()
	assert_ne(log_view.close_btn.text, keyboard, "a pad reads its own button, not the L key")
	RealPads.fake_devices = {}
	KeyLabel.tv_remote = true
	log_view.refresh_caption()
	assert_eq(log_view.close_btn.text, "✕ Close (Back)")


func test_a_remote_opens_it_from_the_command_menu() -> void:
	var cmd := BattleCommandMenu.new(_scene)
	var ids := func() -> Array:
		return cmd.build_command_menu_items_with_targets(_scene.party_members[0]).map(func(i): return i.get("id", ""))
	KeyLabel.tv_remote = false
	assert_false("battle_log" in ids.call(), "a keyboard and a pad have a button, so their menu is unchanged")
	KeyLabel.tv_remote = true
	assert_true("battle_log" in ids.call(), "a remote gets the row")
	cmd._on_win98_turnless_row("battle_log", null)
	await get_tree().process_frame
	assert_true(FullLogView.is_open(get_tree()), "and it opens the log")
