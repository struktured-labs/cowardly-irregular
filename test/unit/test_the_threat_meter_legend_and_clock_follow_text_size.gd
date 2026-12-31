extends GutTest

## controller's census (22685) + main 22687/22711: the threat "!", the minimap legend and the day clock ignored Text Size or missed a live change.
## Each now scales and follows a live change, and its LAYOUT scales with it: the "!" grows upward off the bar, legend rows widen their pitch, the dial grows left (main 22711).
## Held, not covered: the minimap's map labels (main 22711, world-space text for struktured).

const ThreatScript := preload("res://src/exploration/ThreatMeter.gd")
const MinimapScript := preload("res://src/exploration/OverworldMinimap.gd")
const SCREEN := Rect2(0, 0, 1280, 720)
const BANDS := ["dawn", "day", "dusk", "night"]

var _saved: float = 1.0


func before_each() -> void:
	_saved = float(GameState.text_size_scale)


func after_each() -> void:
	GameState.text_size_scale = _saved


func _presets() -> Array:
	return SettingsMenu.TEXT_SIZE_PRESETS


func _host() -> Node2D:
	var h := Node2D.new()
	add_child_autofree(h)
	return h


func _threat() -> Node:
	var h := _host()
	var player := Node2D.new()
	h.add_child(player)
	var spawner := Node.new()
	h.add_child(spawner)
	var t: Node = ThreatScript.new()
	h.add_child(t)
	t.setup(h, player, spawner)
	return t


func _minimap() -> Node:
	var h := _host()
	var player := Node2D.new()
	h.add_child(player)
	var m: Node = MinimapScript.new()
	h.add_child(m)
	m.setup(h, player, 100, 70, 32, {"village_entrance": Vector2(600, 1800), "cave_entrance": Vector2(1600, 1200), "fire_dragon_cave": Vector2(400, 400), "steampunk_portal": Vector2(1800, 300)})  # the legend names only drawn markers
	return m


func _clock() -> Control:
	var w := DayClockWidget.new()
	add_child_autofree(w)
	return w.get_node("DayClockDial")


func _px(l: Label) -> int:
	return l.get_theme_font_size("font_size")


func _h(l: Label) -> float:
	return l.get_theme_font("font").get_height(_px(l))


func test_every_surface_grows_at_every_preset() -> void:
	assert_gt(_presets().size(), 2, "FLOOR: the Text Size presets must be read")
	var last := {"icon": 0.0, "legend": 0.0, "dial": 0.0}
	for p in _presets():
		GameState.text_size_scale = float(p)
		var now := {"icon": float(_px(_threat()._icon_label)), "legend": float(_px(_minimap()._legend_rows[0][1])), "dial": _clock().size.x}
		for k in now:
			assert_gt(now[k], last[k], "%s must grow at Text Size %s (%.1f after %.1f)" % [k, str(p), now[k], last[k]])
			last[k] = now[k]


## Where the "!" glyph's baseline sits: its label's top plus the font's ascent at the live size.
func _baseline(t: Node) -> float:
	var icon: Label = t._icon_label
	return icon.position.y + icon.get_theme_font("font").get_ascent(_px(icon))


func test_the_text_fits_its_built_layout_at_every_preset() -> void:
	for p in _presets():
		GameState.text_size_scale = float(p)
		var t := _threat()
		assert_almost_eq(_baseline(t), t.authored_baseline(), 0.5, "the '!' baseline moved off its authored line at %s, so it grows down onto the bar" % str(p))
		assert_lte(t._icon_label.get_theme_font("font").get_string_size("!", HORIZONTAL_ALIGNMENT_LEFT, -1, _px(t._icon_label)).x, t._icon_label.size.x, "the '!' box is narrower than its glyph at %s" % str(p))
		var m := _minimap()
		var rows: Array = m._legend_rows
		assert_gt(rows.size(), 1, "FLOOR: the legend must have rows")
		for i in range(rows.size() - 1):
			var a: Label = rows[i][1]
			var b: Label = rows[i + 1][1]
			assert_gte(b.position.y - a.position.y, _h(a) - 2.0, "legend rows %d/%d overlap at %s" % [i, i + 1, str(p)])
		var last: Label = rows[rows.size() - 1][1]
		assert_gte(m._legend_rect.end.y, last.position.y + _h(last) - 2.0, "the reserved legend rect must cover its last row at %s" % str(p))
		var dial := _clock()
		var r := Rect2(DayClockWidget.dial_position(), DayClockWidget.dial_size())
		assert_true(SCREEN.encloses(r), "the dial %s leaves the screen at %s" % [str(r), str(p)])
		assert_false(r.intersects(OverworldMinimap.panel_rect()), "the dial covers the minimap at %s" % str(p))
		var font := ThemeDB.fallback_font
		for band in BANDS:
			var w: float = font.get_string_size(str(band).capitalize(), HORIZONTAL_ALIGNMENT_LEFT, -1, TextScale.scaled(DayClockWidget.BAND_FONT_SIZE)).x
			assert_lte(w, dial.size.x, "band '%s' is wider than the dial at %s" % [band, str(p)])


func test_a_live_change_reaches_every_built_surface() -> void:
	GameState.text_size_scale = 1.0
	var t := _threat()
	var m := _minimap()
	var dial := _clock()
	var icon_before := _px(t._icon_label)
	var pitch_before: float = m._legend_rows[1][1].position.y - m._legend_rows[0][1].position.y
	var dial_before: float = dial.size.x
	GameState.set_text_size_scale(2.0)
	assert_gt(_px(t._icon_label), icon_before, "the '!' follows the live change")
	assert_almost_eq(_baseline(t), t.authored_baseline(), 0.5, "and is re-laid-out on its authored baseline")
	var pitch_after: float = m._legend_rows[1][1].position.y - m._legend_rows[0][1].position.y
	assert_gt(pitch_after, pitch_before, "the legend re-pitches its rows")
	## Against the font measured at the NEW size (controller 22729: a Label's minimum refreshes a frame late).
	assert_gte(pitch_after, _h(m._legend_rows[0][1]) - 2.0, "the new pitch clears a row of text at the NEW size")
	assert_gt(dial.size.x, dial_before, "the dial grows")
	assert_eq(dial.position, DayClockWidget.dial_position(), "and sits where its rule says, at the live size")


func test_the_authored_layout_holds_at_1x() -> void:
	GameState.text_size_scale = 1.0
	var t := _threat()
	var vp: Vector2 = t._vp_size
	assert_eq(t._icon_label.size.x, 16.0, "at 1.0x the '!' keeps its authored 16 px width (a Label clamps its height to the line)")
	assert_eq(t._icon_label.position, Vector2(vp.x / 2.0 - 8.0, vp.y - 36.0), "and its authored position")
	var m := _minimap()
	var row0: Control = m._legend_rows[0][1]
	assert_almost_eq(m._legend_rows[1][1].position.y - row0.position.y, _h(row0), 0.01, "the legend pitch is the row's drawn line")
	# The 3 px offset was authored for a short smooth line; the pixel face
	# seats the first row lower. It still starts under the origin, on the legend.
	var dot_dy: float = m._legend_rows[0][0].position.y - m._legend_origin.y
	assert_gte(dot_dy, 3.0, "and its dot sits at least the authored 3 px under the origin")
	assert_lte(dot_dy, 24.0, "and typography does not drop it a whole line late")
	assert_eq(DayClockWidget.dial_size(), DayClockWidget.DIAL_SIZE, "the dial keeps its authored 72x88")


## .801 field census: at 80% and 150% each legend row's box ran 1 px into the next (pitch 11 vs a 12 px row, 21 vs 22).
func test_legend_row_boxes_never_touch_the_next_row() -> void:
	for p in _presets():
		GameState.text_size_scale = float(p)
		var rows: Array = _minimap()._legend_rows
		assert_gt(rows.size(), 1, "FLOOR: the legend must have rows")
		for i in range(rows.size() - 1):
			var a: Label = rows[i][1]
			var b: Label = rows[i + 1][1]
			var box_h: float = a.get_combined_minimum_size().y
			assert_gte(b.position.y - a.position.y, box_h, "legend row %d's %.0f px box runs into row %d at %s" % [i, box_h, i + 1, str(p)])


## cutscenes' .803 census: at 150% and 200% a toast settled on the threat "!" at the bottom centre; the meter reserved no block.
func test_the_meter_reserves_its_block_even_while_faded() -> void:
	for p in _presets():
		GameState.text_size_scale = float(p)
		var t := _threat()
		assert_true(t.is_in_group(OverworldMinimap.HUD_GROUP), "the meter joins the reserved HUD at %s" % str(p))
		var r: Rect2 = t.reserved_rect()
		assert_true(r.encloses(t._icon_label.get_rect()), "the reserved block %s covers the '!' %s at %s" % [r, t._icon_label.get_rect(), str(p)])
		assert_true(r.encloses(t._bar_bg.get_rect()), "and the bar %s at %s" % [t._bar_bg.get_rect(), str(p)])
		assert_eq(t._bar_bg.color.a, 0.0, "CONTROL: a fresh meter is faded out, and its block is held anyway")


func test_hud_that_reads_the_group_keeps_off_the_meter() -> void:
	GameState.text_size_scale = 2.0
	var t := _threat()
	var meter: Rect2 = t.reserved_rect()
	var reserved: Array = []
	for n in get_tree().get_nodes_in_group(OverworldMinimap.HUD_GROUP):
		if n.has_method("reserved_rect") and n.reserved_rect().has_area():
			reserved.append(n.reserved_rect())
	var arrow := Rect2(meter.get_center() - Vector2(40, 10), Vector2(80, 20))
	assert_true(arrow.intersects(meter), "CONTROL: the arrow starts on the meter")
	var moved := Rect2(ObjectiveArrow.clear_of_hud(arrow, reserved, SCREEN.size), arrow.size)
	assert_false(moved.intersects(meter), "a group reader moved %s clear of the meter %s" % [moved, meter])
