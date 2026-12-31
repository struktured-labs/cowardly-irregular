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
	RealPads.touch_words = {}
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


func test_every_button_presses_the_face_its_letter_names() -> void:
	assert_eq(VirtualGamepadClass.face_letter(_pad._buttons["joy_3"]["button"]), "X")
	assert_eq(VirtualGamepadClass.face_letter(_pad._buttons["joy_2"]["button"]), "Y")
	assert_eq(VirtualGamepadClass.face_letter(JOY_BUTTON_LEFT_SHOULDER), "L")
	for pair in [["ui_accept", JOY_BUTTON_B, "Ⓐ"], ["ui_cancel", JOY_BUTTON_A, "Ⓑ"], ["joy_3", JOY_BUTTON_Y, "Ⓧ"], ["joy_2", JOY_BUTTON_X, "Ⓨ"]]:
		var key: String = pair[0]
		assert_eq(InputProfileManager.button_name_for_index(_pad._buttons[key]["button"], RealPads.TOUCH_NAME), pair[2], "the prompt glyph for %s" % key)
		_sent = []
		_finger(_at(key), true)
		_finger(_at(key), false)
		var presses: Array = _sent.filter(func(e): return e is InputEventJoypadButton and e.pressed)
		assert_eq(presses.size(), 1, "%s sends one press" % key)
		if presses.size() == 1:
			assert_eq(presses[0].button_index, pair[1], "%s presses the face it names" % key)
			assert_eq(presses[0].device, RealPads.TOUCH_ID)


func test_x_opens_the_menu_and_l_r_select_reach_the_field() -> void:
	for pair in [["joy_3", "ui_field_menu"], ["battle_defer", "party_chat"], ["battle_advance", "companion_ask"],
			["battle_toggle_auto", "battle_toggle_auto"], ["ui_menu", "ui_menu"], ["ui_accept", "ui_accept"]]:
		_finger(_at(pair[0]), true)
		assert_true(Input.is_action_pressed(pair[1]), "%s presses %s" % pair)
		_finger(_at(pair[0]), false)
		assert_false(Input.is_action_pressed(pair[1]), "and lets go of it")


func test_prompts_name_the_buttons_on_the_screen() -> void:
	assert_eq(RealPads.ids(), [RealPads.TOUCH_ID], "the shown pad is the pad in hand")
	assert_eq(InputProfileManager.hint_for_action("ui_accept"), "OK", "by the word on the button")
	assert_eq(InputProfileManager.hint_for_action("battle_defer"), InputProfileManager.hint_for_action("battle_defer", RealPads.TOUCH_NAME),
		"and by its letter where the button shows one, as in a menu")
	assert_eq(Win98Menu.hint_text(), "", "the battle's hint bar has nothing left to say")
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


func test_a_menu_arrow_takes_one_tap_without_a_drag() -> void:
	var home: Vector2 = _pad._stick_home
	var reach: float = TouchLayout.STICK_RADIUS * _pad._scale
	for direction: Vector2 in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]:
		var at := home + direction * reach * 0.66
		_sent.clear()
		_finger(at, true)
		_finger(at, false)
		var events := _sent.filter(func(e): return e is InputEventJoypadButton)
		assert_eq(events.size(), 2, "one press and one release for %s" % direction)
		if events.size() == 2:
			assert_eq(events[0].button_index, VG.DPAD[VG.step_for(direction)])
			assert_true(events[0].pressed)
			assert_eq(events[1].button_index, events[0].button_index)
			assert_false(events[1].pressed)
	_sent.clear()
	_finger(home, true)
	_finger(home, false)
	assert_false(_sent.any(func(e): return e is InputEventJoypadButton), "centre stays neutral")


func test_the_pressed_ring_follows_the_last_finger_on_a_button() -> void:
	var ok := _at("ui_accept")
	_finger(ok, true, 1)
	_finger(ok, true, 2)
	_finger(ok, false, 1)
	assert_true(_pad._buttons.ui_accept.pressed)
	assert_true(Input.is_action_pressed("ui_accept"))
	_finger(ok, false, 2)
	assert_false(_pad._buttons.ui_accept.pressed)
	assert_false(Input.is_action_pressed("ui_accept"))
	var events := _sent.filter(func(e): return e is InputEventJoypadButton)
	assert_eq(events.map(func(e): return e.pressed), [true, false])


func test_an_empty_part_of_the_phone_bars_does_not_click_the_world() -> void:
	var below := Vector2(640, SIZE.y + 100)
	_finger(below, true)
	_finger(below, false)
	assert_false(_sent.any(func(e): return e is InputEventMouse))
	assert_eq(_pad._mouse_finger, -1)
