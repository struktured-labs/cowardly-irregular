extends GutTest

## AbilitiesMenu's ability and passive rows span the list panel (minus 8), but each took the mouse through a Button sized
## _s(220): a click on an ability's MP cost at the right edge, or on the right of any passive, did nothing. Same defect as
## Settings, Items, Equipment and Jobs. The tabs are sized to their target already.

const ABIL := "res://src/ui/AbilitiesMenu.gd"

var _saved = null


func before_each() -> void:
	_saved = GameState.text_size_scale


func after_each() -> void:
	GameState.text_size_scale = _saved


func _presets() -> Array:
	var p: Array = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS must resolve, or every preset loop passes empty: " + str(p))
	return p


func _tab(name: String) -> int:
	return int((load(ABIL) as GDScript).get_script_constant_map()["Tab"][name])


func _menu_at(scale: float) -> Control:
	GameState.text_size_scale = scale
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	add_child_autofree(vp)
	var pc := Combatant.new()
	pc.combatant_name = "Bram"
	pc.job = JobSystem.get_job("fighter")
	vp.add_child(pc)
	var m: Control = load(ABIL).new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	vp.add_child(m)
	m.setup(pc)
	await get_tree().process_frame
	await get_tree().process_frame
	return m


func _show(m: Control, tab: String) -> void:
	m.current_tab = _tab(tab)
	m.selected_index = 0
	m._build_ui()
	await get_tree().process_frame
	await get_tree().process_frame


func _judge(rows: Array, tag: String, bad: Array) -> int:
	var judged := 0
	for r in rows:
		if not is_instance_valid(r) or (r as Node).is_queued_for_deletion():
			continue
		var row := r as Control
		var hits: Array = row.get_children().filter(func(c): return c is Button)
		if hits.size() != 1:
			bad.append("%s: %d click targets on one row" % [tag, hits.size()])
			continue
		judged += 1
		var b := hits[0] as Button
		if not Rect2(b.position, b.size).is_equal_approx(Rect2(Vector2.ZERO, row.size)):
			bad.append("%s: click target %s, row %s" % [tag, Rect2(b.position, b.size), row.size])
	return judged


func test_the_floor_names_what_this_file_drives() -> void:
	var g := load(ABIL) as GDScript
	var props: Array = g.get_script_property_list().map(func(p): return str(p["name"]))
	for n in ["_ability_labels", "_passive_labels", "current_tab", "selected_index", "_ability_scroll", "_k"]:
		assert_has(props, n, "AbilitiesMenu.%s must exist" % n)
	assert_true(g.get_script_constant_map().has("Tab"), "AbilitiesMenu.Tab must exist")


## Every ability row's and every passive row's click target is its whole row, at every Text Size.
func test_every_abilities_menu_click_target_is_its_whole_row_at_every_size() -> void:
	var bad: Array = []
	var abil := 0
	var pas := 0
	var wider := 0
	for s in _presets():
		var m := await _menu_at(float(s))
		var tag := "%d%%" % int(roundf(float(s) * 100.0))
		await _show(m, "ABILITIES")
		for r in m._ability_labels:
			if is_instance_valid(r) and (r as Control).size.x > 220.0 * m._k + 0.5:
				wider += 1
		abil += _judge(m._ability_labels, tag + " ability", bad)
		await _show(m, "PASSIVES")
		pas += _judge(m._passive_labels, tag + " passive", bad)
		m.get_parent().queue_free()
		await get_tree().process_frame
	assert_gt(abil, 4, "CONTROL: ability rows were judged (%d)" % abil)
	assert_gt(pas, 4, "CONTROL: passive rows were judged (%d)" % pas)
	assert_gt(wider, 0, "CONTROL: an ability row is wider than the scaled 220 px target, so the two can be told apart")
	assert_eq(bad, [], "every Abilities menu row answers a click anywhere on it:\n%s" % "\n".join(PackedStringArray(bad.slice(0, 12))))


func _hover(vp: SubViewport, p: Vector2) -> void:
	for q in [p + Vector2(-6, -2), p]:
		var ev := InputEventMouseMotion.new()
		ev.position = q
		ev.global_position = q
		vp.push_input(ev)
		await get_tree().process_frame


## Behaviour through the real input path: the mouse on an ability row's right end, past the old target, selects it.
func test_the_mouse_on_an_abilitys_right_end_selects_it() -> void:
	var m := await _menu_at(1.0)
	await _show(m, "ABILITIES")
	var vp: SubViewport = m.get_parent()
	var rows: Array = m._ability_labels.filter(func(r): return is_instance_valid(r))
	assert_gt(rows.size(), 1, "PRECONDITION: the fighter lists at least two abilities")
	if rows.size() < 2:
		return
	var r: Rect2 = (rows[1] as Control).get_global_rect()
	var p := Vector2(r.end.x - 12.0, r.get_center().y)
	assert_gt(p.x - r.position.x, 220.0 * m._k, "CONTROL: the point sits past the old target")
	assert_ne(m.selected_index, m._ability_scroll + 1, "CONTROL: the row is not already selected")
	await _hover(vp, p)
	assert_eq(m.selected_index, m._ability_scroll + 1, "the mouse at %s on the second ability's right end selects it" % p)
