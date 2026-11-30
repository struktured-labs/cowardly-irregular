extends GutTest

## The autogrind rule grid ignored the mouse wheel, so a long rule list could not be stepped without the keys.
## A wheel notch now steps one row through _nav_step_row, as Up/Down do: clamped, and ignored while a cell is being edited.

const AG_EDITOR := "res://src/ui/autogrind/AutogrindGridEditor.gd"
const AutogrindState := preload("res://test/unit/helpers/autogrind_state.gd")
const SfxState := preload("res://test/unit/helpers/sfx_state.gd")

const COND := {"type": "party_hp_avg", "op": "<", "value": 50}
const ACT := {"type": "switch_profile", "character_id": "hero", "profile_index": 0}

var _ag: Dictionary


func before_each() -> void:
	_ag = AutogrindState.snapshot()
	AutogrindSystem._test_disable_persistence = true
	SoundManager._sfx_cooldowns.clear()


func after_each() -> void:
	AutogrindState.restore(_ag)
	SoundManager._sfx_cooldowns.clear()
	SoundManager._sfx_suppressed_by_cooldown = false
	SfxState.release_streams()


func _editor(n_rules: int, row: int) -> Node:
	var ed: Node = load(AG_EDITOR).new()
	ed.size = Vector2(1280, 720)
	add_child_autofree(ed)
	await get_tree().process_frame
	var rules: Array = ed.get("rules") as Array
	rules.clear()
	for i in n_rules:
		rules.append({"conditions": [COND.duplicate(true)], "actions": [ACT.duplicate(true)], "enabled": true})
	ed.set("cursor_row", row)
	ed.set("cursor_col", 0)
	ed._refresh_grid()
	return ed


func _wheel(ed: Node, button: int, pressed: bool = true) -> void:
	var m := InputEventMouseButton.new()
	m.button_index = button
	m.pressed = pressed
	ed._input(m)


func _row(ed: Node) -> int:
	return int(ed.get("cursor_row"))


func test_the_down_arrow_steps_a_row() -> void:
	var ed: Node = await _editor(3, 0)
	var b := InputEventJoypadButton.new()
	b.button_index = JOY_BUTTON_DPAD_DOWN
	b.pressed = true
	Input.action_press("ui_down", 1.0)
	ed._input(b)
	Input.action_release("ui_down")
	assert_eq(_row(ed), 1, "CONTROL: the fixture is live, the arrow the wheel copies moves the cursor")


func test_a_wheel_notch_steps_one_row_each_way() -> void:
	var ed: Node = await _editor(3, 0)
	_wheel(ed, MOUSE_BUTTON_WHEEL_DOWN)
	assert_eq(_row(ed), 1, "wheel down did nothing on the rule grid")
	_wheel(ed, MOUSE_BUTTON_WHEEL_UP)
	assert_eq(_row(ed), 0, "wheel up did nothing on the rule grid")


func test_the_wheel_clamps_at_both_ends() -> void:
	var ed: Node = await _editor(3, 2)
	_wheel(ed, MOUSE_BUTTON_WHEEL_DOWN)
	assert_eq(_row(ed), 2, "wheel down past the last rule must stay on it, not wrap")
	ed.set("cursor_row", 0)
	_wheel(ed, MOUSE_BUTTON_WHEEL_UP)
	assert_eq(_row(ed), 0, "wheel up past the first rule must stay on it")


func test_a_wheel_release_does_not_step_again() -> void:
	var ed: Node = await _editor(3, 0)
	_wheel(ed, MOUSE_BUTTON_WHEEL_DOWN, true)
	_wheel(ed, MOUSE_BUTTON_WHEEL_DOWN, false)
	assert_eq(_row(ed), 1, "a notch is a press and a release; only the press steps")


func test_the_wheel_is_ignored_while_editing_a_cell() -> void:
	var ed: Node = await _editor(3, 0)
	ed.set("is_editing", true)
	_wheel(ed, MOUSE_BUTTON_WHEEL_DOWN)
	assert_eq(_row(ed), 0, "the wheel must not move the grid under an open cell editor")


func _wheel_vp(vp: SubViewport, at: Vector2) -> void:
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_WHEEL_DOWN
		ev.pressed = pressed
		ev.position = at
		ev.global_position = at
		vp.push_input(ev)
	await get_tree().process_frame
	await get_tree().process_frame


## Hover moves the cursor, and a step past the view scrolls the rows under a still pointer; a fresh cell's hover must not snap it.
func test_a_notch_steps_one_row_under_a_still_pointer_while_the_grid_scrolls() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	add_child_autofree(vp)
	var ed: Control = load(AG_EDITOR).new()
	ed.size = Vector2(1280, 720)
	vp.add_child(ed)
	await get_tree().process_frame
	var rules: Array = ed.get("rules") as Array
	rules.clear()
	for i in 24:
		rules.append({"conditions": [COND.duplicate(true)], "actions": [ACT.duplicate(true)], "enabled": true})
	ed.set("cursor_row", 0)
	ed.set("cursor_col", 0)
	ed._refresh_grid()
	await get_tree().process_frame
	var cell: Control = ed._get_cell_at_cursor()
	assert_not_null(cell, "CONTROL: row 0 has a drawn cell to rest the pointer on")
	if cell == null:
		return
	var at: Vector2 = cell.get_global_rect().get_center()
	ed.set("cursor_row", 2)
	ed._update_cursor()
	var mv := InputEventMouseMotion.new()
	mv.position = at
	mv.global_position = at
	vp.push_input(mv)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(_row(ed), 0, "CONTROL: a pointer that MOVED onto row 0 still hover-selects it, from row 2")
	var offset_before: float = float(ed.get("_scroll_offset"))
	for i in range(1, 20):
		await _wheel_vp(vp, at)
		assert_eq(_row(ed), i, "notch %d must land on row %d, not wherever the scrolled grid put the pointer" % [i, i])
	assert_gt(float(ed.get("_scroll_offset")), offset_before, "CONTROL: 19 notches scrolled the grid, so the still-pointer case was reached")
