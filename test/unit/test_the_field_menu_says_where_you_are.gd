extends GutTest

## #1255: the field menu said "Location: Overworld" in every village, cave and room. It now names the place the way the save slot does.

const OverworldMenuScript = preload("res://src/ui/OverworldMenu.gd")
const CombatantScript = preload("res://src/battle/Combatant.gd")
const LONG := "a_place_whose_name_runs_on_far_longer_than_any_panel_was_ever_drawn_to_hold_even_at_the_smallest_text_size_there_is_and_then_keeps_going_for_good_measure_past_every_edge"

var _saved_map: String = ""


func before_each() -> void:
	_saved_map = str(MapSystem.current_map_id)


func after_each() -> void:
	MapSystem.current_map_id = _saved_map
	GameState.text_size_scale = 1.0


func _location_label(map_id: String, scale: float = 1.0) -> Label:
	MapSystem.current_map_id = map_id
	GameState.text_size_scale = scale
	var pc = CombatantScript.new()
	pc.combatant_name = "Bram"
	add_child_autofree(pc)
	var m = OverworldMenuScript.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(m)
	m.setup([pc])
	await get_tree().process_frame
	await get_tree().process_frame
	for l in m.find_children("*", "Label", true, false):
		if str((l as Label).text).begins_with("Location:"):
			return l
	return null


func test_the_line_names_the_place() -> void:
	assert_eq(OverworldMenuScript.location_line("whispering_cave"), "Location: Whispering Cave")
	assert_eq(OverworldMenuScript.location_line("harmonia_village"), "Location: Harmonia Village")
	assert_eq(OverworldMenuScript.location_line("rivet_row_tunnels"), "Location: Rivet Row Maintenance Tunnels", "a name from locations.json wins over the map id")
	assert_eq(OverworldMenuScript.location_line(""), "Location: Unknown")


func test_the_open_menu_says_where_you_are() -> void:
	var cave := await _location_label("whispering_cave")
	assert_not_null(cave, "FLOOR: the menu draws a Location line")
	if cave == null:
		return
	assert_eq(cave.text, "Location: Whispering Cave")
	var town := await _location_label("harmonia_village")
	assert_eq(town.text, "Location: Harmonia Village", "CONTROL: a different place reads differently, so the line is not a constant")


## Text Size: the line grows with the setting, a real name shows in full, and a name too long for the panel ends at its edge.
func test_a_long_name_stays_inside_the_panel_at_every_text_size() -> void:
	var presets: Array = load("res://src/ui/SettingsMenu.gd").get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(presets.size(), 2, "FLOOR: the Text Size presets were found")
	var last_px := 0
	for s in presets:
		var real := await _location_label("rivet_row_tunnels", float(s))
		var font: Font = real.get_theme_font("font")
		var px: int = real.get_theme_font_size("font_size")
		assert_gt(px, last_px, "@%s the line's font grew with Text Size" % s)
		last_px = px
		var panel: Control = real.get_parent()
		assert_true(real.get_global_rect().end.x <= panel.get_global_rect().end.x + 1.0, "@%s the line ends inside its panel" % s)
		if float(s) <= 1.0:
			assert_true(font.get_string_size(real.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= real.size.x, "@%s a real place name shows in full" % s)
		var long := await _location_label(LONG, float(s))
		assert_true(long.get_global_rect().end.x <= long.get_parent().get_global_rect().end.x + 1.0, "@%s an over-long name is cut at the panel's edge" % s)
		assert_true(font.get_string_size(long.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > long.size.x, "CONTROL @%s: the long name really is wider than its line (%.0f vs %.0f)" % [s, font.get_string_size(long.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x, long.size.x])


## The line spans its panel so a long name clips; the companion's tip must still see the corner past a short name as free.
func test_a_short_place_leaves_the_tips_corner_free() -> void:
	var line := await _location_label("whispering_cave", 1.0)
	var menu: Node = line.get_parent()
	while menu != null and not menu.has_method("companion_popup_keep_out"):
		menu = menu.get_parent()
	assert_not_null(menu, "CONTROL: the line sits in the field menu")
	if menu == null:
		return
	var seen := false
	for r in menu.companion_popup_keep_out():
		if (r as Rect2).position.is_equal_approx(line.global_position):
			seen = true
			assert_lt((r as Rect2).size.x, line.size.x * 0.6, "the tip keeps out of the words, not the whole stretched line")
	assert_true(seen, "CONTROL: the Location line is in the tip's keep-out list")
