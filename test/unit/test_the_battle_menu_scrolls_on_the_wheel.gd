extends GutTest

## The battle menus (command menu, Ability list, target lists) take clicks on their rows, but the mouse wheel did nothing,
## so a mouse player could not reach an ability below the window. A notch is now an Up/Down step behind the same gates a
## d-pad press passes, so the claim pinned here is PARITY: a notch moves exactly what a d-pad press moves, open submenu or not.

const WIN98 := "res://src/ui/Win98Menu.gd"
var _saved_scale = null


func before_each() -> void:
	_saved_scale = GameState.text_size_scale


func after_each() -> void:
	GameState.text_size_scale = _saved_scale


func _rows(n: int) -> Array:
	var out: Array = []
	for i in n:
		out.append({"id": "probe_%d" % i, "label": "Probe %d" % i})
	return out


func _menu(n: int):
	var m = load(WIN98).new()
	m.is_root_menu = true
	m.battle_mode = true
	m.expand_left = true
	add_child_autofree(m)
	m.setup("Ability", _rows(n), Vector2(400, 80), "fighter")
	await get_tree().process_frame
	m._can_accept_input = true
	return m


func _wheel(m, up: bool, pressed: bool = true) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
	ev.pressed = pressed
	m._input(ev)


func _dpad(m, up: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = "ui_up" if up else "ui_down"
	ev.pressed = true
	m._input(ev)


func test_the_floor_names_what_this_file_drives() -> void:
	var g := load(WIN98) as GDScript
	var props: Array = g.get_script_property_list().map(func(p): return str(p["name"]))
	for n in ["selected_index", "_can_accept_input", "_scroll_offset", "_max_visible_rows", "submenu"]:
		assert_has(props, n, "Win98Menu.%s must exist" % n)
	for f in ["_input", "_open_submenu", "force_close"]:
		assert_true(g.get_script_method_list().any(func(x): return x["name"] == f), "Win98Menu.%s must exist" % f)


func test_a_notch_steps_one_row_each_way_like_the_dpad() -> void:
	var m = await _menu(12)
	m.selected_index = 2
	_dpad(m, false)
	assert_eq(m.selected_index, 3, "LIVENESS: a d-pad press steps one row, so a still cursor below means the wheel")
	m.selected_index = 2
	_wheel(m, false)
	assert_eq(m.selected_index, 3, "a notch down is one row down")
	_wheel(m, true)
	assert_eq(m.selected_index, 2, "a notch up is one row up")
	_wheel(m, false, false)
	assert_eq(m.selected_index, 2, "the wheel's release is not a second step")


func test_the_window_follows_a_notch_on_a_long_list() -> void:
	GameState.text_size_scale = 1.0
	var m = await _menu(60)
	assert_gt(int(m._max_visible_rows), 0, "CONTROL: sixty rows outgrow the window, so it scrolls")
	m.selected_index = 0
	for i in int(m._max_visible_rows) + 2:
		_wheel(m, false)
	assert_eq(m.selected_index, int(m._max_visible_rows) + 2, "every notch stepped one row")
	assert_gt(int(m._scroll_offset), 0, "and the window scrolled to keep the cursor in it")
	assert_lte(int(m._scroll_offset), m.selected_index, "with the cursor not above the window")


func test_with_the_ability_list_open_a_notch_moves_what_the_dpad_moves() -> void:
	var results: Dictionary = {}
	for how in ["dpad", "wheel"]:
		var root = await _menu(3)
		var item := {"label": "Ability", "id": "ability_menu", "submenu": _rows(8)}
		root.menu_items[1] = item
		root._open_submenu(1, item)
		for i in 3:
			await get_tree().process_frame
		var sub = root.submenu
		assert_not_null(sub, "CONTROL: the Ability list opened (%s)" % how)
		if sub == null:
			return
		sub._can_accept_input = true
		var before := [root.selected_index, sub.selected_index]
		for target in [sub, root]:
			if how == "dpad":
				_dpad(target, false)
			else:
				_wheel(target, false)
		results[how] = [root.selected_index - before[0], sub.selected_index - before[1]]
		root.force_close()
	assert_eq(results["wheel"], results["dpad"], "a notch moved the menus %s, a d-pad press %s" % [results["wheel"], results["dpad"]])
	assert_eq(int(results["dpad"][1]), 1, "CONTROL: the d-pad moved the open list one row")
