extends GutTest

## cowir-adhoc's sweep: at 150% and 200% the command menu's "▶" overlapped the first letters of the row it marks.
## The cursor glyph grows with Text Size; the label sat at a fixed 10 px. The gutter now grows with the glyph.

const Win98MenuScript = preload("res://src/ui/Win98Menu.gd")
const PLAIN := [{"id": "attack", "label": "Attack"}, {"id": "defend", "label": "Defend"}, {"id": "item", "label": "Item"}]
const ICONED := [{"id": "potion", "label": "Potion", "icon_id": "potion"}, {"id": "ether", "label": "Ether", "icon_id": "ether"}]

var _scale_before = null


func before_each() -> void:
	_scale_before = GameState.text_size_scale


func after_each() -> void:
	GameState.text_size_scale = _scale_before


func _presets() -> Array:
	var p: Array = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS resolves")
	return p


func _open(scale: float, items: Array) -> Win98Menu:
	GameState.text_size_scale = scale
	var menu = Win98MenuScript.new()
	add_child_autofree(menu)
	menu.setup("Fighter", items, Vector2(80, 80), "fighter")
	# setup() awaits a frame and two short timers before it goes idle; freeing it sooner orphans it (battle_menu_row_fits).
	await get_tree().create_timer(0.25, true, false, true).timeout
	return menu


func _selected_row(menu: Win98Menu) -> Control:
	return menu.find_child("Item%d" % menu.selected_index, true, false) as Control


## The x where the cursor glyph's ink ends, in global coordinates.
func _cursor_right(row: Control) -> float:
	var cursor := row.get_node_or_null("Cursor") as Label
	if cursor == null:
		return INF
	var px: int = cursor.get_theme_font_size("font_size")
	return cursor.global_position.x + cursor.get_theme_font("font").get_string_size(cursor.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


func _close(menu: Win98Menu) -> void:
	menu.queue_free()
	await get_tree().process_frame


func test_the_floor_names_what_this_file_drives() -> void:
	var consts: Dictionary = (load("res://src/ui/Win98Menu.gd") as GDScript).get_script_constant_map()
	assert_true("LABEL_GUTTER_MIN" in consts, "FLOOR: Win98Menu.LABEL_GUTTER_MIN")
	var menu: Win98Menu = await _open(1.0, PLAIN)
	assert_true(menu.has_method("_label_gutter"), "FLOOR: Win98Menu._label_gutter")
	var row := _selected_row(menu)
	assert_not_null(row, "FLOOR: the menu builds a selected row")
	assert_not_null(row.get_node_or_null("Cursor") if row else null, "FLOOR: the row has a Cursor")
	assert_not_null(row.get_node_or_null("LabelClip") if row else null, "FLOOR: the row has a LabelClip")


func test_the_cursor_ends_before_the_label_at_every_text_size() -> void:
	var bad: Array = []
	var judged := 0
	for s in _presets():
		for items in [PLAIN, ICONED]:
			var menu: Win98Menu = await _open(float(s), items)
			var row := _selected_row(menu)
			var clip := row.get_node_or_null("LabelClip") as Control if row else null
			if clip == null:
				bad.append("@%s: no selected row with a LabelClip" % s)
				await _close(menu)
				continue
			judged += 1
			var right := _cursor_right(row)
			var first := clip.global_position.x
			var icon := _icon_of(row)
			if icon:
				first = minf(first, icon.global_position.x)
			if right > first + 0.5:
				bad.append("@%s %s: the cursor ends at %d, the row's first mark starts at %d" % [s, items[0]["id"], int(right), int(first)])
			await _close(menu)
	assert_gt(judged, 2, "CONTROL: menus were built and judged")
	assert_eq(bad, [], "the cursor never covers the row it marks:\n%s" % "\n".join(PackedStringArray(bad)))


func _icon_of(row: Control) -> Control:
	for c in row.get_children():
		if c is TextureRect:
			return c
	return null


## CONTROL: the wider gutter is paid for in the menu's width, so the label is not ellipsized.
func test_the_label_still_fits_at_every_text_size() -> void:
	for s in _presets():
		var menu: Win98Menu = await _open(float(s), PLAIN)
		for i in PLAIN.size():
			var row := menu.find_child("Item%d" % i, true, false) as Control
			var label := row.find_child("Label", true, false) as Label
			var clip := label.get_parent() as Control
			var px: int = label.get_theme_font_size("font_size")
			var need: float = label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			assert_gte(clip.size.x + 0.5, need, "@%s: '%s' needs %d px and its clip is %d" % [s, label.text, int(need), int(clip.size.x)])
		await _close(menu)


## At 100% the glyph already fits, so nothing moves: the gutter is its old 10 px.
func test_a_100_percent_row_is_laid_out_as_before() -> void:
	var menu: Win98Menu = await _open(1.0, PLAIN)
	assert_eq(menu._label_gutter(), 10, "the 100% gutter is unchanged")
