extends GutTest

## The Controls screen scrolls its rows (`_scroll_to_selection`) but only the arrows moved the cursor; the mouse wheel did
## nothing. A notch is now an Up/Down step, placed AFTER the capture, mapping and test modes have had the event, so a
## notch while binding a button is still that mode's to judge and never walks the cursor off the row being bound.

const CM := "res://src/ui/ControlsMenu.gd"

var _saved = null


func before_each() -> void:
	_saved = GameState.text_size_scale


func after_each() -> void:
	GameState.text_size_scale = _saved
	Input.action_release("ui_down")


func _menu() -> Control:
	GameState.text_size_scale = 1.0
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	add_child_autofree(vp)
	var layer := CanvasLayer.new()
	vp.add_child(layer)
	var m: Control = load(CM).new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(m)
	await get_tree().process_frame
	await get_tree().process_frame
	return m


func _wheel(m: Control, up: bool, pressed: bool = true) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
	ev.pressed = pressed
	m._input(ev)


func test_the_floor_names_what_this_file_drives() -> void:
	var g := load(CM) as GDScript
	var props: Array = g.get_script_property_list().map(func(p): return str(p["name"]))
	for n in ["selected_index", "_item_count", "_capturing"]:
		assert_has(props, n, "ControlsMenu.%s must exist" % n)
	assert_true(g.get_script_method_list().any(func(f): return f["name"] == "_input"), "ControlsMenu._input must exist")


func test_a_notch_steps_one_row_each_way() -> void:
	var m: Control = await _menu()
	assert_gt(int(m._item_count), 3, "CONTROL: the screen has rows to step through")
	m.selected_index = 1
	var act := InputEventAction.new()
	act.action = "ui_down"
	act.pressed = true
	m._input(act)
	assert_eq(m.selected_index, 2, "LIVENESS: a d-pad press steps one row, so a still cursor below means the wheel")
	m.selected_index = 1
	_wheel(m, false)
	assert_eq(m.selected_index, 2, "a notch down is one row down")
	_wheel(m, true)
	assert_eq(m.selected_index, 1, "a notch up is one row up")
	_wheel(m, false, false)
	assert_eq(m.selected_index, 1, "the wheel's release is not a second step")
	m.selected_index = 0
	_wheel(m, true)
	assert_eq(m.selected_index, 0, "a notch up on the first row stays there")
	m.selected_index = int(m._item_count) - 1
	_wheel(m, false)
	assert_eq(m.selected_index, int(m._item_count) - 1, "a notch down on the last row stays there")


func test_a_notch_while_capturing_a_binding_does_not_move_the_cursor() -> void:
	var m: Control = await _menu()
	m.selected_index = 2
	m._capturing = true
	_wheel(m, false)
	assert_eq(m.selected_index, 2, "capture mode has the event first; the cursor stays on the row being bound")
	m._capturing = false
