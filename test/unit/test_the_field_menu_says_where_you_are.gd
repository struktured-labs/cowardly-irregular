extends GutTest

## #1255: the field menu said "Location: Overworld" in every village, cave and room. It now names the place the way the save slot does.

const OverworldMenuScript = preload("res://src/ui/OverworldMenu.gd")
const CombatantScript = preload("res://src/battle/Combatant.gd")

var _saved_map: String = ""
var _saved_scale: float


func before_each() -> void:
	_saved_map = str(MapSystem.current_map_id)
	_saved_scale = GameState.text_size_scale


func after_each() -> void:
	MapSystem.current_map_id = _saved_map
	GameState.text_size_scale = _saved_scale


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
	assert_not_null(town)
	if town == null:
		return
	assert_eq(town.text, "Location: Harmonia Village", "CONTROL: a different place reads differently, so the line is not a constant")


## Text Size: the line grows with the setting, a real name shows in full, and a name too long for the panel ends at its edge.
func test_a_long_name_stays_inside_the_panel_at_every_text_size() -> void:
	var presets: Array = load("res://src/ui/SettingsMenu.gd").get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(presets.size(), 2, "FLOOR: the Text Size presets were found")
	var last_px := 0
	for s in presets:
		var real := await _location_label("rivet_row_tunnels", float(s))
		assert_not_null(real)
		if real == null:
			continue
		var font: Font = real.get_theme_font("font")
		var px: int = real.get_theme_font_size("font_size")
		assert_gt(px, last_px, "@%s the line's font grew with Text Size" % s)
		last_px = px
		var panel: Control = real.get_parent()
		assert_true(real.get_global_rect().end.x <= panel.get_global_rect().end.x + 1.0, "@%s the line ends inside its panel" % s)
		if float(s) <= 1.0:
			assert_true(font.get_string_size(real.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= real.size.x, "@%s a real place name shows in full" % s)
		# Make overflow certain even at 80% on a wide viewport.
		var word_width := font.get_string_size("West", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var repeats := ceili(panel.size.x / maxf(1.0, word_width)) + 1
		var long := await _location_label("west_".repeat(repeats) + "end", float(s))
		assert_not_null(long)
		if long == null:
			continue
		assert_true(long.clip_text)
		assert_eq(long.text_overrun_behavior, TextServer.OVERRUN_TRIM_ELLIPSIS)
		assert_true(long.get_global_rect().end.x <= long.get_parent().get_global_rect().end.x + 1.0, "@%s an over-long name is cut at the panel's edge" % s)
		assert_true(font.get_string_size(long.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > long.size.x, "CONTROL @%s: the long name really is wider than its line" % s)
