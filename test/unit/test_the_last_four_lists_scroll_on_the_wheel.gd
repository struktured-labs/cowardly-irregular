extends GutTest

## Settings, Fast Travel and Teleport page on L1/R1 like every other long list, but the mouse wheel did nothing in them.
## A notch is now an Up/Down step, so it does what the arrows do there: Settings stops at its ends, the two travel lists
## wrap. Items already took the wheel (MenuMouseHelper.handle_scroll_wheel, wrapping like its arrows) and is judged here
## by the same parity. Fixture shape from test_every_paging_menu_pages_from_the_players_side.

const FILL := 40

const MENUS := [
	{"name": "ItemsMenu", "path": "res://src/ui/ItemsMenu.gd", "sel": "selected_item_index", "fill": {"_item_list": "dict"}},
	{"name": "SettingsMenu", "path": "res://src/ui/SettingsMenu.gd", "sel": "selected_index", "fill": {}},
	{"name": "FastTravelMenu", "path": "res://src/ui/FastTravelMenu.gd", "sel": "_selected", "fill": {"_rows": "dict"}},
	{"name": "TeleportMenu", "path": "res://src/ui/TeleportMenu.gd", "sel": "_selected", "fill": {}},
]


func after_each() -> void:
	Input.action_release("ui_down")
	Input.action_release("ui_up")


func _handler(m: Node) -> String:
	for h in ["_input", "_unhandled_input", "_gui_input"]:
		if m.has_method(h):
			return h
	return ""


func _row(i: int) -> Dictionary:
	return {"id": "probe_%d" % i, "name": "Probe %d" % i, "title": "Probe %d" % i, "level": 1, "epithet": "",
		"quantity": 1, "data": {"name": "Probe %d" % i, "type": "item", "category": 0, "mp_cost": 0}}


func _open(spec: Dictionary) -> Node:
	var m: Node = load(spec["path"]).new()
	add_child_autofree(m)
	await get_tree().process_frame
	for member in spec["fill"]:
		var arr = m.get(member)
		if arr is Array:
			for i in range(FILL):
				arr.append(_row(i))
	return m


func _wheel(m: Node, up: bool, pressed: bool = true) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
	ev.pressed = pressed
	m.call(_handler(m), ev)


## Where one d-pad press from `start` leaves the cursor: the reference a notch is judged against.
func _after_dpad(m: Node, spec: Dictionary, start: int, up: bool) -> int:
	m.set(spec["sel"], start)
	var e := InputEventJoypadButton.new()
	e.button_index = JOY_BUTTON_DPAD_UP if up else JOY_BUTTON_DPAD_DOWN
	e.pressed = true
	var action := "ui_up" if up else "ui_down"
	Input.action_press(action, 1.0)
	m.call(_handler(m), e)
	Input.action_release(action)
	return int(m.get(spec["sel"]))


func test_the_floor_names_what_this_file_drives() -> void:
	for spec in MENUS:
		var m: Node = await _open(spec)
		assert_ne(_handler(m), "", "%s has an input handler this file can call" % spec["name"])
		assert_true(spec["sel"] in m, "%s.%s exists" % [spec["name"], spec["sel"]])
		for member in spec["fill"]:
			assert_true(member in m, "%s.%s exists" % [spec["name"], member])


func test_a_notch_steps_one_row_each_way() -> void:
	var checked := 0
	for spec in MENUS:
		var m: Node = await _open(spec)
		## LIVENESS: a d-pad press steps one row, so a still cursor below means the wheel, not an early return or a short fixture.
		assert_eq(_after_dpad(m, spec, 2, false), 3, "LIVENESS: %s steps one row on the d-pad" % spec["name"])
		m.set(spec["sel"], 2)
		_wheel(m, false)
		assert_eq(int(m.get(spec["sel"])), 3, "%s: a notch down is one row down" % spec["name"])
		_wheel(m, true)
		assert_eq(int(m.get(spec["sel"])), 2, "%s: a notch up is one row up" % spec["name"])
		checked += 1
	assert_eq(checked, MENUS.size(), "every listed menu reached the wheel asserts")


func test_a_release_moves_nothing_and_a_notch_at_the_top_does_what_the_arrow_does() -> void:
	for spec in MENUS:
		var m: Node = await _open(spec)
		m.set(spec["sel"], 2)
		_wheel(m, false, false)
		assert_eq(int(m.get(spec["sel"])), 2, "%s: the wheel's release is not a second step" % spec["name"])
		var by_arrow: int = _after_dpad(m, spec, 0, true)
		m.set(spec["sel"], 0)
		_wheel(m, true)
		assert_eq(int(m.get(spec["sel"])), by_arrow, "%s: a notch up at the top lands where the arrow does (%d vs %d)" % [spec["name"], int(m.get(spec["sel"])), by_arrow])
