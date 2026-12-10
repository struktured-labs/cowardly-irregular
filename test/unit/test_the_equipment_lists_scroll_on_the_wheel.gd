extends GutTest

## The Equipment menu's slot rows and item rows each take a click, but the mouse wheel did nothing. A notch now steps one
## row through _nav_step, the same owner as Up/Down (wrapping, as they do). Each step rebuilds the rows, and a fresh row
## under a STILL pointer fires mouse_entered: the Abilities menu measured that hover snapping the selection straight back,
## so the menu holds hover until the pointer really moves. Driven through a real SubViewport with the pointer on a row.

const EQUIP := "res://src/ui/EquipmentMenu.gd"


func _mode(name: String) -> int:
	return int((load(EQUIP) as GDScript).get_script_constant_map()["Mode"][name])


func _menu() -> Array:
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	add_child_autofree(vp)
	var pc := Combatant.new()
	pc.combatant_name = "Bram"
	vp.add_child(pc)
	var js = get_tree().root.get_node_or_null("JobSystem")
	if js != null and js.has_method("assign_job"):
		js.call("assign_job", pc, "fighter")
	var m: Control = load(EQUIP).new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	vp.add_child(m)
	m.setup(pc)
	await get_tree().process_frame
	await get_tree().process_frame
	return [vp, m]


func _rest_on(vp: SubViewport, row: Control) -> Vector2:
	var at: Vector2 = row.get_global_rect().get_center()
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
	await get_tree().process_frame


func _live(rows: Array) -> Array:
	return rows.filter(func(r): return is_instance_valid(r) and not (r as Node).is_queued_for_deletion())


func test_the_floor_names_what_this_file_drives() -> void:
	var g := load(EQUIP) as GDScript
	var props: Array = g.get_script_property_list().map(func(p): return str(p["name"]))
	for n in ["mode", "selected_slot", "selected_item_index", "available_weapons", "_slot_labels", "_item_labels"]:
		assert_has(props, n, "EquipmentMenu.%s must exist" % n)
	assert_true(g.get_script_method_list().any(func(f): return f["name"] == "_nav_step"), "EquipmentMenu._nav_step must exist")
	assert_true(g.get_script_constant_map().has("Mode"), "EquipmentMenu.Mode must exist")


## Slot list, pointer parked on the first slot: each notch moves on and stays, and the list wraps as Up/Down do.
func test_a_notch_steps_the_slots_under_a_still_pointer() -> void:
	var r: Array = await _menu()
	var vp: SubViewport = r[0]
	var m: Control = r[1]
	var slots: Array = _live(m._slot_labels)
	assert_eq(slots.size(), 3, "CONTROL: three slot rows are drawn")
	var at: Vector2 = await _rest_on(vp, slots[0])
	assert_eq(int(m.selected_slot), 0, "CONTROL: the pointer rests on the first slot")
	await _wheel(vp, at, false)
	assert_eq(int(m.selected_slot), 1, "the wheel down moves to the second slot")
	await _wheel(vp, at, false)
	assert_eq(int(m.selected_slot), 2, "a second notch moves again: the rebuilt row under the pointer did not snap it back")
	await _wheel(vp, at, false)
	assert_eq(int(m.selected_slot), 0, "the wheel wraps past the last slot, as Down does")


## Item list: the wheel steps the open slot's choices too.
func test_a_notch_steps_the_item_list() -> void:
	var r: Array = await _menu()
	var vp: SubViewport = r[0]
	var m: Control = r[1]
	var ids: Array = (EquipmentSystem.weapons as Dictionary).keys().slice(0, 3)
	assert_eq(ids.size(), 3, "CONTROL: the data holds at least three weapons")
	m.available_weapons = ids
	m.mode = _mode("ITEM_SELECT")
	m.selected_slot = 0
	m.selected_item_index = 0
	m._build_ui()
	await get_tree().process_frame
	await get_tree().process_frame
	var items: Array = _live(m._item_labels)
	assert_gt(items.size(), 1, "CONTROL: more than one item row is drawn")
	var at: Vector2 = await _rest_on(vp, items[0])
	assert_eq(int(m.selected_item_index), 0, "CONTROL: the pointer rests on the first item")
	await _wheel(vp, at, false)
	assert_eq(int(m.selected_item_index), 1, "the wheel down moves to the second item and stays there")


## CONTROL for the hold: a pointer that really moves onto another slot still selects it.
func test_a_moving_pointer_still_hovers_a_slot() -> void:
	var r: Array = await _menu()
	var vp: SubViewport = r[0]
	var m: Control = r[1]
	var at: Vector2 = await _rest_on(vp, _live(m._slot_labels)[0])
	await _wheel(vp, at, false)
	await _rest_on(vp, _live(m._slot_labels)[2])
	assert_eq(int(m.selected_slot), 2, "moving the pointer onto the third slot selects it")
