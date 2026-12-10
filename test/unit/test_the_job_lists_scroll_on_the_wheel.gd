extends GutTest

## The Jobs menu's slot rows and job rows each take a click, but the mouse wheel did nothing. A notch now steps one row
## through the list's own step owner, as Up/Down do (wrapping). Each step rebuilds the rows, and a fresh row under a STILL
## pointer fires mouse_entered (measured on Abilities: that hover snapped the selection straight back), so the menu holds
## hover until the pointer really moves. Driven through a real SubViewport with the pointer resting on a row.

const JOBS := "res://src/ui/JobMenu.gd"


func _mode(name: String) -> int:
	return int((load(JOBS) as GDScript).get_script_constant_map()["Mode"][name])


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
	var m: Control = load(JOBS).new()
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
	var g := load(JOBS) as GDScript
	var props: Array = g.get_script_property_list().map(func(p): return str(p["name"]))
	for n in ["mode", "selected_slot", "selected_job_index", "_slot_labels", "_job_labels"]:
		assert_has(props, n, "JobMenu.%s must exist" % n)
	for f in ["_nav_step_slot", "_nav_step_job", "_get_available_jobs"]:
		assert_true(g.get_script_method_list().any(func(m): return m["name"] == f), "JobMenu.%s must exist" % f)
	assert_true(g.get_script_constant_map().has("Mode"), "JobMenu.Mode must exist")


## Slot list, pointer parked on the first slot: one notch moves to the second and STAYS (two slots, so a snap-back and a
## second notch's wrap would both read 0: the one-notch read is the one that tells them apart).
func test_a_notch_steps_the_slots_under_a_still_pointer() -> void:
	var r: Array = await _menu()
	var vp: SubViewport = r[0]
	var m: Control = r[1]
	var slots: Array = _live(m._slot_labels)
	assert_eq(slots.size(), 2, "CONTROL: two slot rows are drawn")
	var at: Vector2 = await _rest_on(vp, slots[0])
	assert_eq(int(m.selected_slot), 0, "CONTROL: the pointer rests on the first slot")
	await _wheel(vp, at, false)
	assert_eq(int(m.selected_slot), 1, "the wheel down moves to the second slot, and the rebuilt row under the pointer does not snap it back")
	await _wheel(vp, at, true)
	assert_eq(int(m.selected_slot), 0, "the wheel up moves it back")


## Job list: the wheel steps the open slot's jobs, and keeps stepping under the parked pointer.
func test_a_notch_steps_the_job_list() -> void:
	var r: Array = await _menu()
	var vp: SubViewport = r[0]
	var m: Control = r[1]
	assert_gt((m._get_available_jobs() as Array).size(), 2, "CONTROL: the fighter may pick from more than two jobs")
	m.mode = _mode("JOB_SELECT")
	m.selected_slot = 0
	m.selected_job_index = 0
	m._build_ui()
	await get_tree().process_frame
	await get_tree().process_frame
	var jobs: Array = _live(m._job_labels)
	assert_gt(jobs.size(), 2, "CONTROL: more than two job rows are drawn")
	var at: Vector2 = await _rest_on(vp, jobs[0])
	assert_eq(int(m.selected_job_index), 0, "CONTROL: the pointer rests on the first job")
	await _wheel(vp, at, false)
	assert_eq(int(m.selected_job_index), 1, "the wheel down moves to the second job")
	await _wheel(vp, at, false)
	assert_eq(int(m.selected_job_index), 2, "a second notch moves again: the rebuilt row under the pointer did not snap it back")


## CONTROL for the hold: a pointer that really moves onto the other slot still selects it.
func test_a_moving_pointer_still_hovers_a_slot() -> void:
	var r: Array = await _menu()
	var vp: SubViewport = r[0]
	var m: Control = r[1]
	var at: Vector2 = await _rest_on(vp, _live(m._slot_labels)[1])
	assert_eq(int(m.selected_slot), 1, "CONTROL: resting on the second slot selects it")
	await _wheel(vp, at, true)
	assert_eq(int(m.selected_slot), 0, "CONTROL: a notch moved off it")
	await _rest_on(vp, _live(m._slot_labels)[0])
	await _rest_on(vp, _live(m._slot_labels)[1])
	assert_eq(int(m.selected_slot), 1, "moving the pointer away and back onto the second slot selects it again")
