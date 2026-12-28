extends GutTest

## The painted map zooms with the shoulders or the wheel. A TV remote has neither, so it could open the map and never look closer.

var _was: bool
var _view: WorldAtlasView


func before_each() -> void:
	_was = KeyLabel.tv_remote
	RealPads.fake_devices = {}


func after_each() -> void:
	KeyLabel.tv_remote = _was
	RealPads.fake_devices = null


func _open(tv: bool) -> void:
	KeyLabel.tv_remote = tv
	_view = WorldAtlasView.new()
	_view.setup(1)
	add_child_autofree(_view)
	await wait_process_frames(2)


func _ok(echo: bool = false) -> void:
	var ev := InputEventKey.new()
	ev.keycode = KEY_ENTER
	ev.physical_keycode = KEY_ENTER
	ev.pressed = true
	ev.echo = echo
	_view._input(ev)


func test_ok_steps_in_and_then_back_out() -> void:
	await _open(true)
	assert_eq(_view._zoom_i, 0, "CONTROL: it opens on the whole map")
	for want in [1, 2, 0]:
		_ok()
		assert_eq(_view._zoom_i, want)
	_ok()
	_ok(true)
	assert_eq(_view._zoom_i, 1, "a held OK is one step")


func test_the_footer_says_so_and_names_nothing_else() -> void:
	await _open(true)
	assert_eq(_view.footer_text(), "↑↓←→ Pan   OK: Zoom   Back: Close")


func test_a_keyboard_and_a_pad_keep_their_own_way() -> void:
	await _open(false)
	_ok()
	assert_eq(_view._zoom_i, 0, "Enter does nothing new on a desktop")
	assert_string_contains(_view.footer_text(), "Wheel: Zoom")
	RealPads.fake_devices = {0: {"name": "Xbox Wireless Controller", "known": true}}
	await _open(true)
	_ok()
	assert_eq(_view._zoom_i, 0, "nor with a pad on the TV")
