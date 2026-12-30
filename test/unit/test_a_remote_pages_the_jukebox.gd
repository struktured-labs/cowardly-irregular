extends GutTest

## With only a TV remote the jukebox said "PgUp/PgDn: Page" over 200 tracks: keys it lacks, so it stepped one row at a time.

const JUKEBOX := "res://src/ui/JukeboxMenu.gd"

const RemoteInputState := preload("res://test/unit/helpers/remote_input_state.gd")
var _input_state: RemoteInputState
var _jb_last: int


func before_each() -> void:
	_input_state = RemoteInputState.new()
	_jb_last = (load(JUKEBOX) as GDScript).get("_last_selected")


func after_each() -> void:
	_input_state.restore()
	(load(JUKEBOX) as GDScript).set("_last_selected", _jb_last)


func _jukebox() -> Node:
	(load(JUKEBOX) as GDScript).set("_last_selected", 0)
	var m: Node = load(JUKEBOX).new()
	add_child_autofree(m)
	await get_tree().process_frame
	return m


func _press(m: Node, key: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = key
	ev.pressed = true
	m._input(ev)


func test_a_remote_is_told_only_its_buttons() -> void:
	KeyLabel.tv_remote = false
	assert_string_contains(JukeboxMenu.build_footer_text(), "PgUp/PgDn", "CONTROL: a keyboard is still told PgUp/PgDn")
	KeyLabel.tv_remote = true
	var footer := JukeboxMenu.build_footer_text()
	for gone in ["PgUp", "PgDn", "Click", "Esc"]:
		assert_false(footer.contains(gone), "a remote is told '%s': %s" % [gone, footer])
	for kept in ["←→: Page", "OK: Play", "Back:"]:
		assert_string_contains(footer, kept)


func test_a_pad_on_a_tv_keeps_its_shoulders() -> void:
	KeyLabel.tv_remote = true
	RealPads.fake_devices = {0: {"name": "Xbox Wireless Controller", "known": true}}
	assert_false(JukeboxMenu.build_footer_text().contains("←→"), "a TV with a pad pages with its shoulders, as before")


func test_right_turns_a_page_on_a_remote() -> void:
	KeyLabel.tv_remote = true
	var m: Node = await _jukebox()
	assert_eq(m.selected_index, 0, "CONTROL: it opens at the top")
	_press(m, KEY_RIGHT)
	assert_eq(m.selected_index, MenuPaging.PAGE_ROWS, "Right on a remote must turn one page")
	_press(m, KEY_LEFT)
	assert_eq(m.selected_index, 0, "and Left turns it back")


func test_right_does_nothing_on_a_keyboard() -> void:
	KeyLabel.tv_remote = false
	var m: Node = await _jukebox()
	_press(m, KEY_RIGHT)
	assert_eq(m.selected_index, 0, "off a TV Right is not a page key, as before")
