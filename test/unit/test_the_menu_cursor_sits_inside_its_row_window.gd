extends GutTest

## cowir-adhoc's sweep: the command menu's "▶" cursor was cut on its left by the row window at every Text Size.
## The cursor and the selection highlight reach ROW_OVERHANG past the row on each side; the window clipped at the row's edge.

const Win98MenuScript = preload("res://src/ui/Win98Menu.gd")
const ITEMS := [{"id": "attack", "label": "Attack"}, {"id": "defend", "label": "Defend"}, {"id": "item", "label": "Item"}]

var _scale_before = null


func before_each() -> void:
	_scale_before = GameState.text_size_scale


func after_each() -> void:
	GameState.text_size_scale = _scale_before


func _presets() -> Array:
	var p: Array = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS resolves")
	return p


func _open(scale: float) -> Win98Menu:
	GameState.text_size_scale = scale
	var menu = Win98MenuScript.new()
	add_child_autofree(menu)
	menu.setup("Fighter", ITEMS, Vector2(80, 80), "fighter")
	# setup() awaits a frame and two short timers before it goes idle; freeing it sooner orphans it (battle_menu_row_fits).
	await get_tree().create_timer(0.25, true, false, true).timeout
	return menu


## [the row window, the selected row's cursor glyph, its highlight] in global coordinates.
func _parts(menu: Win98Menu) -> Array:
	var clip := menu.find_child("ItemClip", true, false) as Control
	var row := menu.find_child("Item%d" % menu.selected_index, true, false) as Control
	var cursor := row.get_node_or_null("Cursor") as Label if row else null
	var hi := row.get_node_or_null("Highlight") as Control if row else null
	if clip == null or cursor == null or hi == null:
		return []
	var px: int = cursor.get_theme_font_size("font_size")
	var glyph: Vector2 = cursor.get_theme_font("font").get_string_size(cursor.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px)
	return [clip.get_global_rect(), Rect2(cursor.global_position, Vector2(glyph.x, cursor.size.y)), hi.get_global_rect()]


func test_the_floor_names_what_this_file_drives() -> void:
	assert_true("ROW_OVERHANG" in (load("res://src/ui/Win98Menu.gd") as GDScript).get_script_constant_map(), "FLOOR: Win98Menu.ROW_OVERHANG")
	var menu: Win98Menu = await _open(1.0)
	assert_true(menu.has_method("_get_items_container"), "FLOOR: Win98Menu._get_items_container")
	assert_eq(_parts(menu).size(), 3, "FLOOR: the menu builds an ItemClip and a selected row with Cursor and Highlight")


func test_the_cursor_and_highlight_are_whole_at_every_text_size() -> void:
	var bad: Array = []
	var judged := 0
	for s in _presets():
		var menu: Win98Menu = await _open(float(s))
		var p := _parts(menu)
		if p.is_empty():
			bad.append("@%s: no row window or selected row" % s)
			continue
		judged += 1
		var clip: Rect2 = p[0]
		for pair in [["cursor", p[1]], ["highlight", p[2]]]:
			var r: Rect2 = pair[1]
			if r.position.x < clip.position.x - 0.5 or r.end.x > clip.end.x + 0.5:
				bad.append("@%s: the %s spans %d..%d but the row window shows %d..%d" % [s, pair[0], int(r.position.x), int(r.end.x), int(clip.position.x), int(clip.end.x)])
		menu.queue_free()
		await get_tree().process_frame
	assert_gt(judged, 1, "CONTROL: menus were built and judged")
	assert_eq(bad, [], "a selected row's cursor and highlight are not cut by the row window:\n%s" % "\n".join(PackedStringArray(bad)))


## CONTROL: the cursor still reaches past the row, so the window has something to keep.
func test_the_cursor_still_reaches_past_its_row() -> void:
	var menu: Win98Menu = await _open(1.0)
	var row := menu.find_child("Item%d" % menu.selected_index, true, false) as Control
	var cursor := row.get_node("Cursor") as Control
	assert_lt(cursor.global_position.x, row.global_position.x, "the cursor sits left of the row it marks")


## Each row's bottom edge, measured from the first row's top (a wrapped row is taller than one line).
func _row_bottoms(menu: Win98Menu) -> Array:
	var out: Array = []
	var c := menu._get_items_container()
	if c == null or c.get_child_count() == 0:
		return out
	var top: float = (c.get_child(0) as Control).global_position.y
	for row in c.get_children():
		if row is Control:
			out.append(int(round((row as Control).get_global_rect().end.y - top)))
	return out


## The window still clips to whole rows, and stays inside the menu's frame.
func test_the_row_window_keeps_whole_rows_inside_the_frame() -> void:
	for s in _presets():
		var menu: Win98Menu = await _open(float(s))
		var clip := menu.find_child("ItemClip", true, false) as Control
		assert_true(clip.clip_contents, "@%s: the row window clips" % s)
		assert_true(_row_bottoms(menu).has(int(round(clip.size.y))), "@%s: the window %d px ends on a row's bottom edge %s" % [s, int(clip.size.y), _row_bottoms(menu)])
		var frame: Rect2 = menu.get_global_rect().grow(-float(Win98MenuScript.TILE_SIZE))
		assert_true(frame.encloses(clip.get_global_rect()), "@%s: the row window %s stays inside the frame %s" % [s, clip.get_global_rect(), frame])
		menu.queue_free()
		await get_tree().process_frame
