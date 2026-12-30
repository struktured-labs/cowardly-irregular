extends GutTest

## With only a TV remote the Controls screen's footer named a gamepad's A/B, the keyboard's X/Z and a mouse: none of them in the player's hand.

var _was: bool


func before_each() -> void:
	_was = KeyLabel.tv_remote
	RealPads.fake_devices = {}


func after_each() -> void:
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
