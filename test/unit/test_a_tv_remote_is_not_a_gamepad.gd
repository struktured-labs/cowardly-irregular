extends GutTest

## With only its remote in hand, struktured's TCL lists three joypads, so v3.33.928's OK/Back prompts, two-Back skip prompt,
## remote Advance and zoom were all off there and Party Chat said LB. Every caption test set tv_remote by hand and assumed
## the pad list is empty; these drive that TV's own list, from its logcat, through RealPads.

const TCL := {
	0: {"name": "BT_RC923A_B2 Consumer Control", "known": false},
	1: {"name": "virtual-remote", "known": false},
	2: {"name": "virtual-search", "known": false},
}
const PAD_ID := 3
const PAD := "Xbox Wireless Controller"
## Raw readers that report hardware rather than ask "is a pad in hand".
const MAY_READ_RAW := ["RealPads.gd", "ControllerMappings.gd", "GamepadFilter.gd", "GamepadDiagnostic.gd"]

var _was: bool
var _was_lr: bool


func before_each() -> void:
	_was = KeyLabel.tv_remote
	_was_lr = bool(GameState.left_right_confirm)
	GameState.left_right_confirm = false
	KeyLabel.tv_remote = true
	RealPads.fake_devices = TCL.duplicate(true)
	RealPads._proven.clear()


func after_each() -> void:
	RealPads.fake_devices = null
	RealPads._proven.clear()
	KeyLabel.tv_remote = _was
	GameState.left_right_confirm = _was_lr


func _button(index: JoyButton, device: int = 0) -> InputEventJoypadButton:
	var ev := InputEventJoypadButton.new()
	ev.button_index = index
	ev.device = device
	ev.pressed = true
	return ev


func _key(code: Key) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	return ev


func _stick(device: int = 0) -> InputEventJoypadMotion:
	var ev := InputEventJoypadMotion.new()
	ev.axis = JOY_AXIS_LEFT_X
	ev.axis_value = 1.0
	ev.device = device
	return ev


func _add_pad(known: bool) -> void:
	RealPads.fake_devices[PAD_ID] = {"name": PAD, "known": known}


func test_the_tcl_remote_alone_is_no_gamepad() -> void:
	assert_eq(RealPads.ids(), [] as Array[int])
	assert_true(KeyLabel.remote_only())
	assert_true(Win98Menu.remote_only())
	assert_eq(InputProfileManager.hint_for_action("ui_accept"), "OK")
	assert_eq(InputProfileManager.hint_for_action("ui_cancel"), "Back")
	assert_eq(CutsceneDirector.skip_prompt_text(), "Back twice to skip")
	assert_eq(AbilityZoom.hint(), "Left")
	assert_string_contains(Win98Menu.hint_text(), "[Right] Advance")


func test_a_mapped_pad_beside_the_remote_wins() -> void:
	_add_pad(true)
	assert_eq(RealPads.ids(), [PAD_ID] as Array[int])
	assert_eq(RealPads.name_of(RealPads.ids()[0]), PAD, "the pad's own name, not the remote listed before it")
	assert_false(KeyLabel.remote_only())
	assert_eq(InputProfileManager.hint_for_action("ui_accept"), InputProfileManager.hint_for_action("ui_accept", PAD))
	assert_ne(InputProfileManager.hint_for_action("ui_accept"), "OK")


func test_an_unmapped_pad_counts_from_its_first_button() -> void:
	_add_pad(false)
	assert_true(KeyLabel.remote_only(), "PRECONDITION: nothing yet tells it from a remote")
	assert_true(RealPads.saw(_button(JOY_BUTTON_X, PAD_ID)), "a face button no remote has proves it")
	assert_false(RealPads.saw(_button(JOY_BUTTON_X, PAD_ID)), "and is news only once")
	assert_eq(RealPads.ids(), [PAD_ID] as Array[int])
	assert_true(RealPads.forget(PAD_ID), "its leaving matters")
	assert_true(RealPads.none(), "and it must prove itself again")


## The TCL remote has an axis of its own, and may send its arrows as d-pad buttons.
func test_the_remote_cannot_prove_itself() -> void:
	for ev in [_stick(), _button(JOY_BUTTON_DPAD_LEFT), _button(JOY_BUTTON_DPAD_RIGHT), _key(KEY_ENTER), _key(KEY_ESCAPE)]:
		assert_false(RealPads.saw(ev), "%s is something a remote sends" % ev)
	assert_true(RealPads.none())
	assert_false(RealPads.forget(0), "and its leaving is no pad change")


func test_a_desktop_counts_every_device_as_before() -> void:
	KeyLabel.tv_remote = false
	assert_eq(RealPads.ids(), [0, 1, 2] as Array[int], "an unmapped pad on a desktop still shows its buttons")
	assert_false(KeyLabel.remote_only())
	RealPads.fake_devices = null
	assert_eq(RealPads.ids(), Input.get_connected_joypads())


func test_right_and_left_work_as_keys_or_dpad_buttons_and_never_as_a_stick() -> void:
	assert_true(AbilityZoom.pressed(_key(KEY_LEFT)))
	assert_true(AbilityZoom.pressed(_button(JOY_BUTTON_DPAD_LEFT)))
	for form in [[_key(KEY_RIGHT), 1], [_button(JOY_BUTTON_DPAD_RIGHT), 1], [_stick(), 0]]:
		Win98Menu._last_advance_ms = -1000000
		MenuNav._h_axis_held = false
		var m := Win98Menu.new()
		m.is_root_menu = true
		m.battle_mode = true
		m.expand_left = true
		add_child_autofree(m)
		m.setup("Command", [{"id": "attack", "label": "Attack"}], Vector2(10, 10), "fighter")
		m._can_accept_input = true
		m.selected_index = 0
		m.set_max_queue_size(4)
		m._input(form[0])
		assert_eq(m.get_queue_count(), form[1], "Advance from %s" % form[0])
	MenuNav._h_axis_held = false


## The chime and the captions' signal: silent for the remote, sounded for a pad.
func test_only_a_real_pad_is_announced() -> void:
	watch_signals(InputProfileManager)
	InputProfileManager._on_joy_connection_changed(0, true)
	InputProfileManager._on_joy_connection_changed(0, false)
	assert_signal_not_emitted(InputProfileManager, "input_device_changed")
	_add_pad(false)
	InputProfileManager._on_window_input(_button(JOY_BUTTON_A, PAD_ID))
	await get_tree().process_frame
	assert_signal_emit_count(InputProfileManager, "input_device_changed", 1)


func _gd_files(dir_path: String) -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(dir_path):
		if f.ends_with(".gd"):
			out.append(dir_path.path_join(f))
	for d in DirAccess.get_directories_at(dir_path):
		out.append_array(_gd_files(dir_path.path_join(d)))
	return out


func test_no_source_asks_input_for_the_pad_list_itself() -> void:
	var files := _gd_files("res://src")
	assert_gt(files.size(), 200, "PRECONDITION: the scan reached src")
	var raw: Array = []
	for path in files:
		if FileAccess.get_file_as_string(path).contains("Input.get_connected_joypads"):
			raw.append(path.get_file())
	raw.sort()
	var allowed: Array = MAY_READ_RAW.duplicate()
	allowed.sort()
	assert_eq(raw, allowed, "ask RealPads.ids() / RealPads.none(): on a TV the raw list holds the remote")
