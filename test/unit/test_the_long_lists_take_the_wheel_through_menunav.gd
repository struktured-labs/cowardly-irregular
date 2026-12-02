extends GutTest

## Equipment, Job and Save scrolled on the d-pad and the stick but ignored the mouse wheel. MenuNav.step(event, true)
## now reads a notch as Up/Down, so each list does exactly what its arrows do (wrap or clamp included).
## The flag is opt-in: menus with their own wheel branch below step() would otherwise move twice.

const CombatantScript = preload("res://src/battle/Combatant.gd")
const EquipmentMenuScript = preload("res://src/ui/EquipmentMenu.gd")
const JobMenuScript = preload("res://src/ui/JobMenu.gd")
const SaveScreenScript = preload("res://src/ui/SaveScreen.gd")


func after_each() -> void:
	Input.action_release("ui_down")
	Input.action_release("ui_up")


func _pc() -> Node:
	var pc = CombatantScript.new()
	pc.combatant_name = "Bram"
	pc.job = JobSystem.get_job("fighter")
	add_child_autofree(pc)
	return pc


func _equipment_slots() -> Node:
	var m = EquipmentMenuScript.new()
	add_child_autofree(m)
	m.character = _pc()
	m.mode = EquipmentMenuScript.Mode.SLOT_SELECT
	m.visible = true
	return m


func _equipment_items() -> Node:
	var m = EquipmentMenuScript.new()
	add_child_autofree(m)
	m.character = _pc()
	var weapons: Array = []
	for i in range(6):
		weapons.append("weapon_%d" % i)
	m.available_weapons = weapons
	m.selected_slot = 0
	m.mode = EquipmentMenuScript.Mode.ITEM_SELECT
	m.visible = true
	return m


func _job_slots() -> Node:
	var m = JobMenuScript.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(m)
	m.setup(_pc())
	m.visible = true
	return m


func _job_list() -> Node:
	var m: Node = _job_slots()
	m.mode = JobMenuScript.Mode.JOB_SELECT
	return m


func _save_slots() -> Node:
	var m = SaveScreenScript.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(m)
	m.setup(SaveScreenScript.Mode.SAVE)
	m.visible = true
	return m


## One entry per MenuNav call site this change opts in. `sel` is the cursor that call site moves.
func _specs() -> Array:
	return [
		{"name": "Equipment slots", "make": _equipment_slots, "sel": "selected_slot"},
		{"name": "Equipment items", "make": _equipment_items, "sel": "selected_item_index"},
		{"name": "Job slots", "make": _job_slots, "sel": "selected_slot"},
		{"name": "Job list", "make": _job_list, "sel": "selected_job_index"},
		{"name": "Save slots", "make": _save_slots, "sel": "selected_slot"},
	]


func _wheel(m: Node, up: bool, pressed: bool = true) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
	ev.pressed = pressed
	m._input(ev)


func _dpad(m: Node, up: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = JOY_BUTTON_DPAD_UP if up else JOY_BUTTON_DPAD_DOWN
	e.pressed = true
	var action := "ui_up" if up else "ui_down"
	Input.action_press(action, 1.0)
	m._input(e)
	Input.action_release(action)


func test_the_floor_names_what_this_file_drives() -> void:
	for spec in _specs():
		var m: Node = await _open(spec)
		assert_true(m.has_method("_input"), "%s handles _input" % spec["name"])
		assert_true(spec["sel"] in m, "%s.%s exists" % [spec["name"], spec["sel"]])


func _open(spec: Dictionary) -> Node:
	var m: Node = (spec["make"] as Callable).call()
	await get_tree().process_frame
	return m


func test_a_notch_lands_where_the_arrow_does_each_way() -> void:
	var checked := 0
	for spec in _specs():
		var m: Node = await _open(spec)
		var sel: String = spec["sel"]
		m.set(sel, 0)
		_dpad(m, false)
		var by_arrow := int(m.get(sel))
		## LIVENESS: the arrow moves this cursor, so an unmoved one below is the wheel's fault, not a short list.
		assert_ne(by_arrow, 0, "LIVENESS: %s steps on the d-pad" % spec["name"])
		m.set(sel, 0)
		_wheel(m, false)
		assert_eq(int(m.get(sel)), by_arrow, "%s: a notch down lands where Down does" % spec["name"])
		_dpad(m, true)
		var back_by_arrow := int(m.get(sel))
		m.set(sel, by_arrow)
		_wheel(m, true)
		assert_eq(int(m.get(sel)), back_by_arrow, "%s: a notch up lands where Up does" % spec["name"])
		checked += 1
	assert_eq(checked, _specs().size(), "every listed call site reached the wheel asserts")


func test_the_release_of_a_notch_is_not_a_second_step() -> void:
	for spec in _specs():
		var m: Node = await _open(spec)
		m.set(spec["sel"], 0)
		_wheel(m, false, false)
		assert_eq(int(m.get(spec["sel"])), 0, "%s: the wheel's release moves nothing" % spec["name"])


func test_step_reads_the_wheel_only_when_asked() -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_WHEEL_DOWN
	down.pressed = true
	assert_eq(MenuNav.step(down), "", "without the flag a notch names no direction: menus with their own wheel branch keep one step")
	assert_eq(MenuNav.step(down, true), "ui_down", "with the flag a notch down is Down")
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_WHEEL_UP
	up.pressed = true
	assert_eq(MenuNav.step(up, true), "ui_up", "with the flag a notch up is Up")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	assert_eq(MenuNav.step(click, true), "", "a click is not a direction")
