extends GutTest

## Every menu row takes the mouse through an invisible flat Button (MenuMouseHelper.make_clickable, and Win98Menu's own
## copy). Buttons default to FOCUS_ALL, so a click left that row holding GUI focus: Win98Menu lost the focus it grabs for
## itself, and Godot 4.4 draws a Button's "focus" box on any focus, mouse included. Menus read input in _input, so a
## click target never needs focus; it now refuses it, as BattleScene's and BattleUIManager's buttons already do.


func _vp() -> SubViewport:
	var vp := SubViewport.new()
	vp.size = Vector2i(640, 360)
	vp.gui_disable_input = false
	add_child_autofree(vp)
	return vp


func _click(vp: SubViewport, p: Vector2) -> void:
	var mv := InputEventMouseMotion.new()
	mv.position = p
	mv.global_position = p
	vp.push_input(mv)
	await get_tree().process_frame
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = p
		ev.global_position = p
		vp.push_input(ev)
		await get_tree().process_frame


func test_the_floor_names_what_this_file_drives() -> void:
	assert_true((load("res://src/ui/MenuMouseHelper.gd") as GDScript).get_script_method_list().any(func(m): return m["name"] == "make_clickable"), "MenuMouseHelper.make_clickable must exist")
	var m := Win98Menu.new()
	assert_true(m.has_method("setup") and m.has_method("_get_items_container"), "Win98Menu.setup / _get_items_container must exist")
	m.free()


## The real input path: a click on a make_clickable row fires it, and leaves the GUI focus where it was.
func test_a_click_on_a_row_fires_it_and_takes_no_focus() -> void:
	var vp := _vp()
	var sentinel := Control.new()
	sentinel.focus_mode = Control.FOCUS_ALL
	sentinel.position = Vector2(400, 300)
	sentinel.size = Vector2(10, 10)
	vp.add_child(sentinel)
	var row := Control.new()
	row.position = Vector2(20, 20)
	row.size = Vector2(300, 30)
	vp.add_child(row)
	var fired := [0]
	var hit := MenuMouseHelper.make_clickable(row, 0, 300, 30, func() -> void: fired[0] += 1, func() -> void: pass)
	await get_tree().process_frame
	sentinel.grab_focus()
	assert_eq(vp.gui_get_focus_owner(), sentinel, "CONTROL: the sentinel holds focus before the click")
	await _click(vp, Vector2(150, 35))
	assert_eq(fired[0], 1, "CONTROL: the click reached the row's target and fired it once")
	assert_false(hit.has_focus(), "a click on a row must not give its click target the GUI focus")
	assert_eq(vp.gui_get_focus_owner(), sentinel, "the click left the focus where it was")


## Win98Menu grabs focus for itself; clicking one of its rows must not take it away.
func test_a_click_on_a_win98_row_leaves_the_menu_its_focus() -> void:
	var vp := _vp()
	var m := Win98Menu.new()
	vp.add_child(m)
	var rows: Array = []
	for i in 4:
		rows.append({"label": "Row %d" % i, "id": "r%d" % i})
	m.setup("Hero", rows, Vector2(40, 40), "fighter")
	await get_tree().process_frame
	await get_tree().process_frame
	var targets: Array = []
	var container: Node = m._get_items_container()
	assert_not_null(container, "PRECONDITION: the menu built its rows")
	if container == null:
		return
	for r in container.get_children():
		for c in r.get_children():
			if c is Button:
				targets.append(c)
	assert_gt(targets.size(), 1, "CONTROL: the rows carry click targets (%d)" % targets.size())
	if targets.size() < 2:
		return
	var b := targets[1] as Button
	var focus_before: Control = vp.gui_get_focus_owner()
	assert_eq(focus_before, m, "CONTROL: the menu holds focus before the click")
	await _click(vp, b.get_global_rect().get_center())
	assert_false(b.has_focus(), "a click on a Win98Menu row must not give that row the GUI focus")
	assert_eq(vp.gui_get_focus_owner(), focus_before, "the menu keeps its focus through a click on its row")
