extends GutTest

## On a phone (struktured 2026-12-24: "The cell phone interface is still terrible") the button marked X dashed and the one
## marked Y opened the menu; L, R and SEL did nothing in the field; prompts said "[Q] Defer [W] Advance"; and pressing a
## button also clicked whatever lay under it. The on-screen pad now presses real pad buttons, by position, and says so.

const VG := preload("res://src/ui/VirtualGamepad.gd")
const SIZE := Vector2i(1280, 720)

var _pad
var _sent: Array = []


class Ear extends Node:
	var heard: Array
	func _input(event: InputEvent) -> void:
		heard.append(event)


func before_each() -> void:
	assert_true(RealPads.none(), "PRECONDITION: no pad attached")
	var sv := SubViewport.new()
	sv.size = SIZE
	add_child_autofree(sv)
	_pad = VG.new()
	sv.add_child(_pad)
	await get_tree().process_frame
	_pad._build()
	await get_tree().process_frame
	_sent = []
	get_tree().root.window_input.connect(_hear)


func after_each() -> void:
	get_tree().root.window_input.disconnect(_hear)
	if is_instance_valid(_pad):
		_pad._hide_pad()
	RealPads.fake_devices = null
	RealPads.touch_pad = false
	Input.emulate_mouse_from_touch = true
	for a in InputMap.get_actions():
		Input.action_release(a)
	Input.flush_buffered_events()


func _hear(event: InputEvent) -> void:
	_sent.append(event)


func _finger(at: Vector2, down: bool, index: int = 0) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = at
	e.pressed = down
	_pad._input(e)
	Input.flush_buffered_events()


func _at(name: String) -> Vector2:
	return _pad._buttons[name]["pos"]


func test_every_letter_sits_where_it_is_printed() -> void:
	var centre: Vector2 = (_at("ui_accept") + _at("joy_%d" % JOY_BUTTON_X)) / 2.0
	var printed := {"A": ["ui_accept", JOY_BUTTON_B, Vector2.RIGHT], "B": ["ui_cancel", JOY_BUTTON_A, Vector2.DOWN],
		"X": ["joy_%d" % JOY_BUTTON_Y, JOY_BUTTON_Y, Vector2.UP], "Y": ["joy_%d" % JOY_BUTTON_X, JOY_BUTTON_X, Vector2.LEFT]}
	for letter in printed:
		var key: String = printed[letter][0]
		var label: Label = _pad._buttons[key]["visual"].get_child(0)
		assert_eq(label.text, letter)
		assert_gt((_at(key) - centre).normalized().dot(printed[letter][2]), 0.9, "%s is on its own side of the diamond" % letter)
		_sent = []
		_finger(_at(key), true)
		_finger(_at(key), false)
		var presses: Array = _sent.filter(func(e): return e is InputEventJoypadButton and e.pressed)
		assert_eq(presses.size(), 1, "%s sends one press" % letter)
		if presses.size() == 1:
			assert_eq(presses[0].button_index, printed[letter][1], "%s presses the face it is printed on" % letter)
			assert_eq(presses[0].device, RealPads.TOUCH_ID)


func test_x_opens_the_menu_and_l_r_select_reach_the_field() -> void:
	for pair in [["joy_%d" % JOY_BUTTON_Y, "ui_field_menu"], ["battle_defer", "party_chat"], ["battle_advance", "companion_ask"],
			["battle_toggle_auto", "battle_toggle_auto"], ["ui_menu", "ui_menu"], ["ui_left", "ui_left"], ["ui_accept", "ui_accept"]]:
		_finger(_at(pair[0]), true)
		assert_true(Input.is_action_pressed(pair[1]), "%s presses %s" % pair)
		_finger(_at(pair[0]), false)
		assert_false(Input.is_action_pressed(pair[1]), "and lets go of it")


func test_prompts_name_the_buttons_on_the_screen() -> void:
	assert_eq(RealPads.ids(), [RealPads.TOUCH_ID], "the shown pad is the pad in hand")
	assert_eq(InputProfileManager.hint_for_action("ui_accept"), InputProfileManager.hint_for_action("ui_accept", RealPads.TOUCH_NAME))
	assert_false(Win98Menu.hint_text().contains("[Tab]"), "no keyboard key: %s" % Win98Menu.hint_text())
	RealPads.fake_devices = {0: {"name": "Xbox Series Controller", "known": true}}
	assert_eq(RealPads.ids(), [0], "a real pad outranks it")
	RealPads.fake_devices = null
	_pad._hide_pad()
	assert_true(RealPads.none(), "CONTROL: hidden, the keyboard's prompts are back")
	assert_true(Win98Menu.hint_text().contains("[Tab]"))


func test_a_button_does_not_click_what_lies_under_it() -> void:
	assert_false(Input.emulate_mouse_from_touch, "the engine no longer turns every finger into a mouse")
	_finger(_at("ui_accept"), true)
	_finger(_at("ui_accept"), false)
	assert_eq(_sent.filter(func(e): return e is InputEventMouse).size(), 0, "a finger on a button is no click")
	_sent = []
	_finger(Vector2(640, 300), true)
	_finger(Vector2(640, 300), false)
	var clicks: Array = _sent.filter(func(e): return e is InputEventMouseButton)
	assert_eq(clicks.map(func(e): return e.pressed), [true, false], "a finger on the picture still clicks, down and up")


func test_a_real_key_or_pad_puts_it_away_and_a_finger_brings_it_back() -> void:
	var own := InputEventJoypadButton.new()
	own.device = RealPads.TOUCH_ID
	own.pressed = true
	assert_false(VG._is_other_hardware(own), "its own presses do not")
	var back := InputEventKey.new()
	back.keycode = KEY_ESCAPE
	back.pressed = true
	back.set_meta("android_back", true)
	assert_false(VG._is_other_hardware(back), "nor Android's Back gesture")
	back.remove_meta("android_back")
	assert_true(VG._is_other_hardware(back), "a real key does")
	own.device = 0
	assert_true(VG._is_other_hardware(own), "and a real pad's button")
	_pad._on_window_input(own)
	assert_false(_pad._visible)
	assert_true(Input.emulate_mouse_from_touch, "and the engine's finger-to-mouse is back")
	_finger(Vector2(640, 300), true)
	assert_true(_pad._visible, "a touch brings it back")
	_sent = []
	_finger(Vector2(640, 300), false)
	assert_eq(_sent.filter(func(e): return e is InputEventMouseButton and not e.pressed).size(), 1, "and that finger's lift is not lost")
