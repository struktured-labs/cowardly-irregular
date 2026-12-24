extends GutTest

## 2026-12-24: a public demo still offered "Debug: Unlock All Party", the Dev rows and Debug Log, and Debug Log opens Fight Boss
## and Debug Teleport, which reaches World 6. A normal build keeps them all: struktured tests with them.

const DEBUG_IDS := ["debug_log", "debug_all_pcs_unlocked", "dev_full_kits", "dev_voice_every_line", "jukebox", "fight_boss", "debug_teleport"]

var _saved_log: bool


func before_each() -> void:
	_saved_log = GameState.debug_log_enabled
	GameState.debug_log_enabled = true  # saved ON by the full game, which shares settings.json: the worst case


func after_each() -> void:
	GameState.debug_log_enabled = _saved_log


func _menu(debug_rows: bool) -> SettingsMenu:
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	add_child_autofree(vp)
	var m := SettingsMenu.new()
	m.show_debug_rows = debug_rows
	m.size = Vector2(1280, 720)
	vp.add_child(m)
	await get_tree().process_frame
	return m


func _ids(m: SettingsMenu) -> Array:
	return m._settings_items.map(func(i): return str(i.get("id", "")))


func test_a_demo_has_none_of_them() -> void:
	var full := _ids(await _menu(true))
	for id in DEBUG_IDS:
		assert_true(id in full, "CONTROL: a normal build has %s" % id)
	var demo_menu := await _menu(false)
	var demo := _ids(demo_menu)
	assert_eq(demo, full.filter(func(id): return not id in DEBUG_IDS), "a demo loses exactly those rows, in the same order")
	for label in demo_menu.find_children("*", "Label", true, false):
		var text: String = (label as Label).text
		assert_false(text.begins_with("Debug") or text.begins_with("Dev:") or text.begins_with("[DEBUG]"), "a debug row is left: %s" % text)


## Rows below Debug Log were numbered by hand, so without it the mouse on Music Volume would have picked SFX Volume.
func test_every_row_still_answers_for_itself() -> void:
	for debug_rows in [true, false]:
		var m := await _menu(debug_rows)
		var judged := 0
		for i in m._settings_items.size():
			for child in (m._settings_items[i]["control"] as Control).get_children():
				if child is Button and (child as Button).flat:
					m.selected_index = -1
					(child as Button).mouse_entered.emit()
					assert_eq(m.selected_index, i, "the mouse on %s selects it (debug rows %s)" % [m._settings_items[i].get("id", "?"), debug_rows])
					judged += 1
		assert_gt(judged, 15, "CONTROL: the rows have mouse targets (%d)" % judged)


func test_a_normal_build_shows_them() -> void:
	var m := SettingsMenu.new()
	assert_true(m.show_debug_rows, "the suite is a normal build, so its Settings show them")
	m.free()
	var src: String = FileAccess.get_file_as_string("res://src/ui/SettingsMenu.gd")
	assert_true(src.contains("var show_debug_rows: bool = not Version.is_demo()"), "and the rows follow that one answer")
