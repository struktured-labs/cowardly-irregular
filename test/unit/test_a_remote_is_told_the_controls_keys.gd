extends GutTest

## With only a TV remote the Controls screen's footer named a gamepad's A/B, the keyboard's X/Z and a mouse: none of them in the player's hand.

var _was: bool
var _remote_was_in_hand: bool
var _proven: Dictionary


func before_each() -> void:
	_proven = RealPads._proven.duplicate()
	_remote_was_in_hand = RealPads.remote_in_hand
	RealPads.remote_in_hand = false
	_was = KeyLabel.tv_remote
	RealPads.fake_devices = {}


func after_each() -> void:
	RealPads._proven = _proven
	RealPads.remote_in_hand = _remote_was_in_hand
	KeyLabel.tv_remote = _was
	RealPads.fake_devices = null


func _footer(tv: bool) -> String:
	KeyLabel.tv_remote = tv
	var m: ControlsMenu = autofree(ControlsMenu.new())
	return m._footer_text()


func test_a_keyboard_keeps_every_clause() -> void:
	var f := _footer(false)
	for kept in ["Gamepad:", "Keyboard:", "Mouse: LMB Click"]:
		assert_string_contains(f, kept, "CONTROL: off a TV the footer is unchanged")


func test_a_remote_is_told_only_its_buttons() -> void:
	var f := _footer(true)
	assert_eq(f, ControlsMenu.REMOTE_FOOTER)
	for gone in ["Gamepad", "Keyboard", "Mouse", "LMB", "Remap"]:
		assert_false(f.contains(gone), "a remote is told '%s': %s" % [gone, f])


func test_a_pad_on_a_tv_keeps_its_keys_but_no_mouse() -> void:
	RealPads.fake_devices = {0: {"name": "Xbox Wireless Controller", "known": true}}
	var f := _footer(true)
	assert_string_contains(f, "Gamepad:", "a TV with a pad still names the pad")
	assert_false(f.contains("Mouse"), "a TV has no mouse: %s" % f)


func test_tv_binding_columns_follow_the_device_in_hand() -> void:
	KeyLabel.tv_remote = true
	RealPads.fake_devices = {0: {"name": "Xbox Wireless Controller", "known": true}}
	RealPads.remote_in_hand = true
	var m := ControlsMenu.new()
	m.size = Vector2(1280, 720)
	add_child_autofree(m)
	var header: Label = m._rows_content.get_node("ColHeaderKeyboard")
	assert_eq(header.text, "Remote")
	assert_false(m._rows_content.get_node("ColHeaderMouse").visible)
	var names := {"ui_accept": "OK", "ui_cancel": "Back", "ui_field_menu": "Back"}
	for action in InputProfileManager.REMAPPABLE_ACTIONS:
		var row: Node = m._action_labels[action].get_parent()
		assert_eq(row.get_node("KeyBinding").text, names.get(action, "—"), action)
		assert_false(row.get_node("MouseBinding").visible, action)
	var defer: Label = m._action_labels["battle_defer"].get_parent().get_node("KeyBinding")
	RealPads.remote_in_hand = false
	m.refresh_footer()
	assert_eq(header.text, "Keyboard")
	assert_eq(defer.text, InputProfileManager.get_action_key_label("battle_defer"))
	RealPads.remote_in_hand = true
	m.refresh_footer()
	assert_eq(defer.text, "—")
	assert_eq(header.text, "Remote")
