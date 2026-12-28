extends GutTest

## With only a TV remote an autogrind showed a drawn gamepad: "Tier (L+R)", "Turbo", "Pause" on buttons its player does not have.

var _was: bool


func before_each() -> void:
	_was = KeyLabel.tv_remote


func after_each() -> void:
	KeyLabel.tv_remote = _was
	RealPads.fake_devices = null


func test_only_a_bare_remote_is_spared_the_picture() -> void:
	KeyLabel.tv_remote = true
	RealPads.fake_devices = {}
	assert_false(ControllerOverlay.draws_a_pad())
	RealPads.fake_devices = {0: {"name": "Xbox Wireless Controller", "known": true}}
	assert_true(ControllerOverlay.draws_a_pad(), "a pad on the TV keeps its picture")
	KeyLabel.tv_remote = false
	RealPads.fake_devices = {}
	assert_true(ControllerOverlay.draws_a_pad(), "a desktop is unchanged")


func test_the_drawing_asks_first() -> void:
	var src := FileAccess.get_file_as_string("res://src/ui/ControllerOverlay.gd")
	assert_string_contains(src, "func _draw() -> void:\n\tif not draws_a_pad():\n\t\treturn")


func test_the_line_that_stays_names_the_remotes_keys() -> void:
	KeyLabel.tv_remote = true
	RealPads.fake_devices = {}
	assert_eq(AutogrindInputHelper.grind_hud_strip(), "Up: Turbo    Right: Dashboard    Back: Exit")
