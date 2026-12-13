extends GutTest

## cowir-adhoc's sweep at 200%: the centred hint bar grew to 1221 px and ran under the TURN ORDER card's last row.
## The left column (enemy list, log, turn order) ends at BattleUIManager.LEFT_COLUMN_RIGHT; the bar now stays right of it.


func _presets() -> Array:
	var p: Array = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS resolves")
	return p


func _left_column_right() -> float:
	return float((load("res://src/battle/BattleUIManager.gd") as GDScript).get_script_constant_map().get("LEFT_COLUMN_RIGHT", -1.0))


func after_each() -> void:
	if GameState:
		GameState.text_size_scale = 1.0


## [bar rect, parent width, label] for the real bar built at this scale.
func _build(scale: float) -> Array:
	GameState.text_size_scale = scale
	var scene: Node = load("res://src/battle/BattleScene.tscn").instantiate()
	add_child_autofree(scene)
	await get_tree().process_frame
	await get_tree().process_frame
	var bar := scene.get_node_or_null("UI/InputHintBar") as Control
	var label := bar.get_node_or_null("HintLabel") as Label if bar else null
	if label == null:
		return []
	return [Rect2(bar.position, bar.size), bar.get_parent_area_size().x, label]


func test_the_floor_names_what_this_file_drives() -> void:
	assert_gt(_left_column_right(), 0.0, "FLOOR: BattleUIManager.LEFT_COLUMN_RIGHT")
	var b: Array = await _build(1.0)
	assert_eq(b.size(), 3, "FLOOR: BattleScene builds UI/InputHintBar/HintLabel")


func test_the_bar_stays_right_of_the_left_column_at_every_text_size() -> void:
	var col := _left_column_right()
	var bad: Array = []
	var judged := 0
	for s in _presets():
		var b: Array = await _build(float(s))
		if b.is_empty():
			bad.append("@%s: no hint bar" % s)
			continue
		judged += 1
		var r: Rect2 = b[0]
		if r.position.x < col - 0.5 or r.end.x > float(b[1]) + 0.5:
			bad.append("@%s: the bar spans %d..%d, the left column ends at %d and the screen at %d" % [s, int(r.position.x), int(r.end.x), int(col), int(b[1])])
	assert_gt(judged, 1, "CONTROL: bars were built and judged")
	assert_eq(bad, [], "the hint bar never runs under the left column:\n%s" % "\n".join(PackedStringArray(bad)))


func test_every_hint_is_shown_whole_at_every_text_size() -> void:
	for s in _presets():
		var b: Array = await _build(float(s))
		if b.is_empty():
			continue
		var label: Label = b[2]
		var px: int = label.get_theme_font_size("font_size")
		var font: Font = label.get_theme_font("font")
		if label.autowrap_mode == TextServer.AUTOWRAP_OFF:
			var need: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			assert_gte(label.size.x + 0.5, need, "@%s: one line needs %d px and the label is %d" % [s, int(need), int(label.size.x)])
		else:
			var tall: float = font.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, label.size.x, px).y
			assert_gte(label.size.y + 0.5, tall, "@%s: the wrapped hint needs %d px and the label is %d" % [s, int(tall), int(label.size.y)])
		var r: Rect2 = b[0]
		assert_true(r.encloses(Rect2(label.position + r.position, label.size)), "@%s: the label sits inside its bar" % s)


## CONTROL: at 100% the bar fits beside the column, so it stays centred on the screen as before.
func test_at_100_percent_the_bar_is_centred() -> void:
	var b: Array = await _build(1.0)
	var r: Rect2 = b[0]
	assert_almost_eq(r.get_center().x, float(b[1]) * 0.5, 1.0, "the 100% bar is centred")
	assert_eq((b[2] as Label).autowrap_mode, TextServer.AUTOWRAP_OFF, "the 100% bar is one line")
