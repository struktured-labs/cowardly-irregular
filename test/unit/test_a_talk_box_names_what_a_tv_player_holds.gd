extends GutTest

## The talk box's advance hint read "X / Click ▶" on a TV, naming a key and a mouse a remote player does not hold (cowir-main 40444, 2026-12-29).

var _was_tv: bool
var _was_fake
var _was_hand: bool


func before_each() -> void:
	_was_tv = KeyLabel.tv_remote
	_was_fake = RealPads.fake_devices
	_was_hand = RealPads.remote_in_hand
	RealPads.remote_in_hand = false


func after_each() -> void:
	KeyLabel.tv_remote = _was_tv
	RealPads.fake_devices = _was_fake
	RealPads.remote_in_hand = _was_hand


func _both() -> Array:
	return [CutsceneDialogue.advance_hint_text(), BattleDialogue.advance_hint_text()]


func test_a_desktop_keyboard_keeps_its_hint() -> void:
	KeyLabel.tv_remote = false
	RealPads.fake_devices = {}
	assert_eq(_both(), ["%s / Click ▶" % CutsceneDialogue.confirm_key(), "%s / Click to continue..." % CutsceneDialogue.confirm_key()])


func test_a_remote_is_told_to_press_ok() -> void:
	KeyLabel.tv_remote = true
	RealPads.fake_devices = {}
	assert_true(KeyLabel.remote_only(), "control: no pad, so a remote is all there is")
	assert_eq(_both(), ["OK ▶", "OK to continue..."])


func test_a_pad_on_a_tv_names_its_button_and_no_mouse() -> void:
	KeyLabel.tv_remote = true
	RealPads.fake_devices = {0: {"name": "Xbox Wireless Controller", "known": true}}
	assert_false(KeyLabel.remote_only(), "control: a real pad is in hand")
	var glyph := CutsceneDialogue.confirm_glyph()
	for hint in _both():
		assert_false(hint.contains("Click"), "no mouse on a TV: %s" % hint)
		assert_true(hint.begins_with(glyph + " "), "the pad's own button: %s" % hint)
		assert_false(hint.contains(CutsceneDialogue.confirm_key() + " /"), "no keyboard key beside it: %s" % hint)
