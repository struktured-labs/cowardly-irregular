extends GutTest

## Picking a Text Size on the Settings screen saved it, but the screen kept the size it was opened at until it was
## closed and opened again. struktured: "redraw right away". A step that changes the size now re-lays the screen at
## once, keeping the cursor on the Text Size row and in view; a step refused at an end, or any other row, rebuilds nothing.

const SETTINGS_PATH := "user://settings.json"
const SettingsMenuScript := preload("res://src/ui/SettingsMenu.gd")

var _settings_backup: PackedByteArray = PackedByteArray()
var _had_settings: bool = false
var _saved_scale: float = 1.0
var _orig_rate: float = 1.0


func before_each() -> void:
	_settings_backup = FileAccess.get_file_as_bytes(SETTINGS_PATH)
	_had_settings = not _settings_backup.is_empty()
	_saved_scale = float(GameState.text_size_scale)
	_orig_rate = GameState.encounter_rate_multiplier


func after_each() -> void:
	GameState.set_text_size_scale(_saved_scale)
	GameState.encounter_rate_multiplier = _orig_rate
	if _had_settings:
		if FileAccess.get_file_as_bytes(SETTINGS_PATH) != _settings_backup:
			var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
			if f != null:
				f.store_buffer(_settings_backup)
				f.close()
	elif FileAccess.file_exists(SETTINGS_PATH):
		DirAccess.remove_absolute(SETTINGS_PATH)


func _row_of(menu: Node, id: String) -> int:
	for i in (menu._settings_items as Array).size():
		if str(menu._settings_items[i].get("id", "")) == id:
			return i
	return -1


## The menu opened at `scale` in a game-sized 1280x720 viewport (a bare test parent lays it out 40 px tall), with the
## cursor on the row `id`.
func _menu_on(scale: float, id: String) -> Node:
	GameState.set_text_size_scale(scale)
	var menu: Control = await _in_viewport()
	var row := _row_of(menu, id)
	assert_gte(row, 0, "CONTROL: Settings has a %s row" % id)
	menu.selected_index = maxi(row, 0)
	menu._update_selection()
	return menu


func _title(menu: Node) -> Label:
	for c in menu.find_children("ScreenTitle*", "Label", true, false):
		if not c.is_queued_for_deletion() and not _dying(c):
			return c
	return null


func _dying(n: Node) -> bool:
	var p: Node = n
	while p != null and p != self:
		if p.is_queued_for_deletion():
			return true
		p = p.get_parent()
	return false


func _row_label_px(menu: Node, i: int) -> int:
	var row: Control = menu._settings_items[i]["control"]
	for c in row.get_children():
		if c is Label:
			return (c as Label).get_theme_font_size("font_size")
	return -1


func test_a_new_text_size_redraws_the_screen_at_once() -> void:
	var menu: Node = await _menu_on(1.0, "text_size")
	var title_was: int = _title(menu).get_theme_font_size("font_size")
	var row_was: int = _row_label_px(menu, 0)
	assert_eq(title_was, TextScale.scaled(18), "CONTROL: opened at 100%, the title is the 100% size")
	menu._adjust_setting(1)
	await get_tree().process_frame
	assert_eq(float(GameState.text_size_scale), 1.25, "CONTROL: Right took Text Size to 125%")
	var title: Label = _title(menu)
	assert_not_null(title, "the redrawn screen has a title")
	assert_gt(title.get_theme_font_size("font_size"), title_was, "the title must grow the moment 125% is picked, not on the next open")
	assert_eq(title.get_theme_font_size("font_size"), TextScale.scaled(18), "it is drawn at the new size")
	assert_gt(_row_label_px(menu, 0), row_was, "and so is every row, the first one included")


func test_the_cursor_stays_on_text_size_and_in_view() -> void:
	var menu: Node = await _menu_on(1.5, "text_size")
	menu._adjust_setting(1)
	await get_tree().process_frame
	await get_tree().process_frame
	var i: int = int(menu.selected_index)
	assert_eq(str(menu._settings_items[i]["id"]), "text_size", "the cursor stays on the Text Size row through the redraw")
	assert_eq(int(menu.text_size_index), SettingsMenuScript.TEXT_SIZE_PRESETS.size() - 1, "CONTROL: Right took it to the top preset")
	var row: Control = menu._settings_items[i]["control"]
	var bg := row.get_node_or_null("OptionsContainer/OptionBG_%d" % int(menu.text_size_index)) as ColorRect
	assert_not_null(bg, "the redrawn row has the chip for the picked size")
	assert_eq(bg.color, SettingsMenuScript.OPTION_SELECTED, "and that chip shows as picked")
	var view: Rect2 = (menu._scroll as Control).get_global_rect()
	var r: Rect2 = row.get_global_rect()
	assert_gt(r.size.y, 0.0, "CONTROL: the row is laid out")
	assert_true(r.position.y >= view.position.y - 0.5 and r.end.y <= view.end.y + 0.5,
		"the Text Size row must stay in view after the redraw: row %s, list %s" % [r, view])


func test_a_refused_step_or_another_row_rebuilds_nothing() -> void:
	var top: int = SettingsMenuScript.TEXT_SIZE_PRESETS.size() - 1
	var menu: Node = await _menu_on(float(SettingsMenuScript.TEXT_SIZE_PRESETS[top]), "text_size")
	var row_before: Control = menu._settings_items[menu.selected_index]["control"]
	menu._adjust_setting(1)
	await get_tree().process_frame
	assert_eq(int(menu.text_size_index), top, "CONTROL: Right at the top preset stayed there")
	assert_true(is_instance_valid(row_before) and not row_before.is_queued_for_deletion(),
		"a step refused at the end changed nothing, so the screen must not be rebuilt")
	var menu2: Node = await _menu_on(1.0, "encounter_rate")
	var row2: Control = menu2._settings_items[menu2.selected_index]["control"]
	menu2._adjust_setting(1)
	await get_tree().process_frame
	assert_true(is_instance_valid(row2) and not row2.is_queued_for_deletion(),
		"another row's step keeps the screen as it is")


## The redraw builds fresh rows under a pointer that has not moved. A fresh row's hover must not take the cursor off
## Text Size (controller found that snap on the Abilities rebuild, 29476). Driven through a real SubViewport.
func test_a_parked_pointer_does_not_take_the_cursor_on_a_redraw() -> void:
	GameState.set_text_size_scale(1.0)
	var menu: Control = await _in_viewport()
	var vp: SubViewport = menu.get_parent()
	var ts := _row_of(menu, "text_size")
	assert_gt(ts, 0, "CONTROL: Settings has a Text Size row with a row above it")
	menu.selected_index = ts
	menu._update_selection()
	await get_tree().process_frame
	await get_tree().process_frame
	var above: Control = menu._settings_items[ts - 1]["control"]
	var at: Vector2 = above.get_global_rect().get_center()
	assert_true((menu._scroll as Control).get_global_rect().has_point(at), "CONTROL: the row above Text Size is in view at %s" % at)
	_move(vp, at)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(int(menu.selected_index), ts - 1, "CONTROL: the pointer's hover selects the row it rests on")
	menu.selected_index = ts
	menu._update_selection()
	await get_tree().process_frame
	menu._adjust_setting(1)
	for i in 3:
		await get_tree().process_frame
	assert_eq(float(GameState.text_size_scale), 1.25, "CONTROL: the step took Text Size to 125%")
	assert_eq(str(menu._settings_items[int(menu.selected_index)]["id"]), "text_size",
		"the redraw under a still pointer must leave the cursor on Text Size, not on the row under the mouse")
	## Off every row first, so arriving on the row is a real entry whether or not the pointer was already over it.
	_move(vp, Vector2(2, 2))
	await get_tree().process_frame
	_move(vp, (menu._settings_items[ts - 1]["control"] as Control).get_global_rect().get_center())
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(int(menu.selected_index), ts - 1, "and once the pointer moves, hover selects again")


func _move(vp: SubViewport, at: Vector2) -> void:
	var mv := InputEventMouseMotion.new()
	mv.position = at
	mv.global_position = at
	vp.push_input(mv)


func _in_viewport() -> Control:
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	add_child_autofree(vp)
	var menu: Control = SettingsMenuScript.new()
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	vp.add_child(menu)
	await get_tree().process_frame
	await get_tree().process_frame
	return menu
