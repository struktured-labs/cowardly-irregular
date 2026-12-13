extends GutTest

## The boss selector lists every boss and miniboss in a scrolling window, and each row takes a click, but the mouse wheel
## did nothing. A notch is now an Up/Down step: clamped, the window follows, silent at an end. Driven through a real
## SubViewport with the pointer resting on a row, because the window scrolls rows under a still pointer.

const BS := "res://src/ui/BossSelectorMenu.gd"


func before_each() -> void:
	SoundManager._sfx_cooldowns.clear()


func after_each() -> void:
	SoundManager._sfx_cooldowns.clear()
	SoundManager._sfx_suppressed_by_cooldown = false


func _menu() -> Array:
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	add_child_autofree(vp)
	var layer := CanvasLayer.new()
	vp.add_child(layer)
	var m: Control = load(BS).new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(m)
	await get_tree().process_frame
	await get_tree().process_frame
	return [vp, m]


## The pointer parked on the first row's centre, in viewport coordinates.
func _rest_on_first_row(vp: SubViewport, m: Control) -> Vector2:
	var at: Vector2 = (m._row_highlights[0] as Control).get_global_rect().get_center()
	var mv := InputEventMouseMotion.new()
	mv.position = at
	mv.global_position = at
	vp.push_input(mv)
	await get_tree().process_frame
	await get_tree().process_frame
	return at


func _wheel(vp: SubViewport, at: Vector2, up: bool) -> void:
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
		ev.pressed = pressed
		ev.position = at
		ev.global_position = at
		vp.push_input(ev)
	await get_tree().process_frame


func test_the_floor_names_what_this_file_drives() -> void:
	var g := load(BS) as GDScript
	var props: Array = g.get_script_property_list().map(func(p): return str(p["name"]))
	for n in ["selected_index", "scroll_offset", "_row_highlights", "_selectable_indices"]:
		assert_has(props, n, "BossSelectorMenu.%s must exist" % n)
	assert_true(g.get_script_method_list().any(func(f): return f["name"] == "_visible_rows"), "BossSelectorMenu._visible_rows must exist")
	SoundManager.play_ui("menu_move")
	assert_true(SoundManager._sfx_cooldowns.has("menu_move"), "CONTROL: play_ui leaves a stamp, or the cue asserts measure nothing")


func test_a_notch_steps_one_boss_each_way() -> void:
	var r: Array = await _menu()
	var vp: SubViewport = r[0]
	var m: Control = r[1]
	var at: Vector2 = await _rest_on_first_row(vp, m)
	assert_eq(int(m.selected_index), 0, "CONTROL: the pointer rests on the first boss")
	SoundManager._sfx_cooldowns.clear()
	await _wheel(vp, at, false)
	assert_eq(int(m.selected_index), 1, "the wheel down moves the selection one boss")
	assert_true(SoundManager._sfx_cooldowns.has("menu_move"), "a wheel step clicks like an arrow step")
	await _wheel(vp, at, true)
	assert_eq(int(m.selected_index), 0, "the wheel up moves it back")


## Rolling past the window scrolls it under the still pointer, and the selection stays where the wheel put it.
func test_the_wheel_scrolls_the_window_under_a_still_pointer() -> void:
	var r: Array = await _menu()
	var vp: SubViewport = r[0]
	var m: Control = r[1]
	var shown: int = int(m._visible_rows())
	assert_gt((m._selectable_indices as Array).size(), shown + 2, "CONTROL: the boss list is longer than its window")
	var at: Vector2 = await _rest_on_first_row(vp, m)
	for i in shown + 2:
		await _wheel(vp, at, false)
		assert_eq(int(m.selected_index), i + 1, "notch %d lands on boss %d" % [i + 1, i + 1])
	await get_tree().process_frame
	assert_gt(int(m.scroll_offset), 0, "the window scrolled to follow the wheel")
	assert_eq(int(m.selected_index), shown + 2, "a frame later the still pointer has not pulled the selection back")


func test_the_wheel_up_at_the_top_holds_and_stays_quiet() -> void:
	var r: Array = await _menu()
	var vp: SubViewport = r[0]
	var m: Control = r[1]
	SoundManager._sfx_cooldowns.clear()
	await _wheel(vp, Vector2(4, 4), true)
	assert_eq(int(m.selected_index), 0, "the wheel up at the top stays at the top")
	assert_false(SoundManager._sfx_cooldowns.has("menu_move"), "the wheel up at the top moved nothing and must not click")
