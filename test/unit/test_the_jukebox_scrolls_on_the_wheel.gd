extends GutTest

## The Jukebox lists ~161 tracks and every row takes a click, but the mouse wheel did nothing: a mouse player could pick a
## row they could see and had no way to reach the rest without the keyboard. The wheel now steps the selection one row,
## exactly as Up/Down do (clamped, scrolling the window, silent at an end). Read through SoundManager's cooldown stamps.

const JUKEBOX := "res://src/ui/JukeboxMenu.gd"
const SfxState := preload("res://test/unit/helpers/sfx_state.gd")

var _jb_last: int = 0


func before_each() -> void:
	_jb_last = (load(JUKEBOX) as GDScript).get("_last_selected")
	SoundManager._sfx_cooldowns.clear()


func after_each() -> void:
	(load(JUKEBOX) as GDScript).set("_last_selected", _jb_last)
	SoundManager._sfx_cooldowns.clear()
	SoundManager._sfx_suppressed_by_cooldown = false
	SfxState.release_streams()


func _jukebox(start: int) -> Node:
	(load(JUKEBOX) as GDScript).set("_last_selected", start)
	var m: Node = load(JUKEBOX).new()
	add_child_autofree(m)
	await get_tree().process_frame
	SoundManager._sfx_cooldowns.clear()
	return m


func _wheel(m: Node, up: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
	ev.pressed = true
	m._input(ev)


func test_the_floor_names_what_this_file_drives() -> void:
	var g := load(JUKEBOX) as GDScript
	var props: Array = g.get_script_property_list().map(func(p): return str(p["name"]))
	for n in ["selected_index", "scroll_offset", "_generating"]:
		assert_has(props, n, "JukeboxMenu.%s must exist" % n)
	## _last_selected is a static var: the property list omits it, so it is read through the script.
	assert_true(g.get("_last_selected") is int, "JukeboxMenu._last_selected (static) must exist")
	assert_true(g.get_script_method_list().any(func(f): return f["name"] == "_rows_shown"), "JukeboxMenu._rows_shown must exist")
	SoundManager.play_ui("menu_move")
	assert_true(SoundManager._sfx_cooldowns.has("menu_move"), "CONTROL: play_ui leaves a stamp, or the cue asserts measure nothing")


func test_the_wheel_steps_one_row_each_way() -> void:
	var m: Node = await _jukebox(0)
	assert_eq(int(m.selected_index), 0, "CONTROL: the list opens on the first track")
	_wheel(m, false)
	assert_eq(int(m.selected_index), 1, "the wheel down moves the selection one row")
	assert_true(SoundManager._sfx_cooldowns.has("menu_move"), "a wheel step clicks like an arrow step")
	_wheel(m, true)
	assert_eq(int(m.selected_index), 0, "the wheel up moves it back")


## Rolling past the bottom of the window scrolls it, so the selection stays on a drawn row.
func test_the_wheel_scrolls_the_window_past_its_last_row() -> void:
	var m: Node = await _jukebox(0)
	var shown: int = int(m._rows_shown())
	var n: int = (m.get("TRACKS") as Array).size()
	assert_gt(n, shown, "CONTROL: the list is longer than its window")
	for i in shown:
		_wheel(m, false)
	assert_eq(int(m.selected_index), shown, "CONTROL: %d steps down reached row %d" % [shown, shown])
	assert_gt(int(m.scroll_offset), 0, "the window scrolled to follow the wheel")
	assert_between(int(m.selected_index), int(m.scroll_offset), int(m.scroll_offset) + shown - 1, "the selection is on a drawn row")


## At the ends the wheel behaves as the arrows do; while a track is generating it does nothing.
func test_the_wheel_holds_at_an_end_and_while_generating() -> void:
	var m: Node = await _jukebox(0)
	_wheel(m, true)
	assert_eq(int(m.selected_index), 0, "the wheel up at the top stays at the top")
	assert_false(SoundManager._sfx_cooldowns.has("menu_move"), "the wheel up at the top moved nothing and must not click")
	m._generating = true
	_wheel(m, false)
	assert_eq(int(m.selected_index), 0, "the wheel is ignored while a track is generating, like the arrows")
	m._generating = false
