extends GutTest

## The Abilities menu's rows each take a click, but the mouse wheel did nothing on either tab, so a mouse player could not
## walk a long ability list without the keyboard. A wheel notch now steps one row through _nav_step, the same owner as
## Up/Down (wrapping, as they do). Driven through a real SubViewport with the pointer resting on a row, because each step
## rebuilds the rows under a still mouse and a fresh row's hover must not snap the selection back.

const ABIL := "res://src/ui/AbilitiesMenu.gd"


func _tab(name: String) -> int:
	return int((load(ABIL) as GDScript).get_script_constant_map()["Tab"][name])


func _menu() -> Array:
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	add_child_autofree(vp)
	var pc := Combatant.new()
	pc.combatant_name = "Bram"
	pc.job = JobSystem.get_job("mage")
	vp.add_child(pc)
	var m: Control = load(ABIL).new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	vp.add_child(m)
	m.setup(pc)
	await get_tree().process_frame
	await get_tree().process_frame
	return [vp, m]


func _wheel(vp: SubViewport, at: Vector2, up: bool) -> void:
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
		ev.pressed = pressed
		ev.position = at
		ev.global_position = at
		vp.push_input(ev)
	await get_tree().process_frame
	await get_tree().process_frame


## The pointer parked on the first ability row's centre (its hover selects row 0), in viewport coordinates.
func _rest_on_first_row(vp: SubViewport, m: Control) -> Vector2:
	var row: Control = m._ability_labels[0]
	var at: Vector2 = row.get_global_rect().get_center()
	var mv := InputEventMouseMotion.new()
	mv.position = at
	mv.global_position = at
	vp.push_input(mv)
	await get_tree().process_frame
	await get_tree().process_frame
	return at


func test_the_floor_names_what_this_file_drives() -> void:
	var g := load(ABIL) as GDScript
	var props: Array = g.get_script_property_list().map(func(p): return str(p["name"]))
	for n in ["selected_index", "current_tab", "_abilities_list", "_passives_list", "_ability_labels"]:
		assert_has(props, n, "AbilitiesMenu.%s must exist" % n)
	assert_true(g.get_script_method_list().any(func(f): return f["name"] == "_nav_step"), "AbilitiesMenu._nav_step must exist")
	assert_true(g.get_script_constant_map().has("Tab"), "AbilitiesMenu.Tab must exist")


func test_a_notch_steps_one_ability_and_holds_under_a_still_pointer() -> void:
	var r: Array = await _menu()
	var vp: SubViewport = r[0]
	var m: Control = r[1]
	assert_gt((m._abilities_list as Array).size(), 2, "CONTROL: the mage opens with more than two abilities")
	var at: Vector2 = await _rest_on_first_row(vp, m)
	assert_eq(int(m.selected_index), 0, "CONTROL: the pointer rests on the first ability")
	await _wheel(vp, at, false)
	assert_eq(int(m.selected_index), 1, "the wheel down moves the selection one ability")
	await _wheel(vp, at, false)
	assert_eq(int(m.selected_index), 2, "a second notch moves it again: the rebuilt row under the pointer did not snap it back")
	await _wheel(vp, at, true)
	assert_eq(int(m.selected_index), 1, "the wheel up moves it back")


## Up/Down wrap on this list, so the wheel does too.
func test_the_wheel_wraps_like_the_arrows() -> void:
	var r: Array = await _menu()
	var vp: SubViewport = r[0]
	var m: Control = r[1]
	var n: int = (m._abilities_list as Array).size()
	var at: Vector2 = await _rest_on_first_row(vp, m)
	await _wheel(vp, at, true)
	assert_eq(int(m.selected_index), n - 1, "the wheel up from the first ability wraps to the last, as Up does")


func test_the_wheel_walks_the_passives_tab() -> void:
	var r: Array = await _menu()
	var vp: SubViewport = r[0]
	var m: Control = r[1]
	m.current_tab = _tab("PASSIVES")
	m.selected_index = 0
	m._build_ui()
	await get_tree().process_frame
	var n: int = (m._passives_list as Array).size()
	assert_gt(n, 1, "CONTROL: the passives tab lists more than one passive")
	await _wheel(vp, Vector2(4, 4), false)
	assert_eq(int(m.selected_index), 1, "the wheel steps the passives list too")


func _key(vp: SubViewport, key: Key) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = key
		ev.physical_keycode = key
		ev.pressed = pressed
		vp.push_input(ev)
	await get_tree().process_frame
	await get_tree().process_frame


## The snap was never the wheel's alone: Down rebuilds the rows through the same _nav_step, so a parked mouse undid every key step.
func test_a_key_step_holds_under_a_parked_pointer() -> void:
	var r: Array = await _menu()
	var vp: SubViewport = r[0]
	var m: Control = r[1]
	await _rest_on_first_row(vp, m)
	await _key(vp, KEY_DOWN)
	assert_eq(int(m.selected_index), 1, "Down with the mouse parked on the first row moves the selection and it stays")
	await _key(vp, KEY_DOWN)
	assert_eq(int(m.selected_index), 2, "a second Down moves it again")


## CONTROL for the hold: a pointer that really moves onto another row still selects it.
func test_a_moving_pointer_still_hovers_a_row() -> void:
	var r: Array = await _menu()
	var vp: SubViewport = r[0]
	var m: Control = r[1]
	var at: Vector2 = await _rest_on_first_row(vp, m)
	await _wheel(vp, at, false)
	var row: Control = m._ability_labels[2]
	var mv := InputEventMouseMotion.new()
	mv.position = row.get_global_rect().get_center()
	mv.global_position = mv.position
	vp.push_input(mv)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(int(m.selected_index), 2, "moving the pointer onto the third ability selects it")
