extends GutTest

## 200% battle picture (2027-01-01): the Fighter's "Front of the line. Where I belong." lay over the ENEMIES panel.
## With the command menu open and the banner too low to rise above it, the bubble now re-wraps into the gap first.

const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
const LINE := "Front of the line. Where I belong."
const TOO_LONG := "Allocating this turn to thinking. Then heat. Then a little more heat, for the record, and then some more heat after that, because the record is long."

var _guard
var _orig_scale := 1.0
var _orig_time := 1.0


func before_each() -> void:
	AutobattleSystem._test_disable_persistence = true
	_guard = BattleStateGuard.new()
	_guard.snapshot()
	_orig_scale = float(GameState.text_size_scale)
	_orig_time = Engine.time_scale
	Engine.time_scale = 0.25
	BattleSpeechBubble._live.clear()


func after_each() -> void:
	Engine.time_scale = _orig_time
	GameState.text_size_scale = _orig_scale
	BattleSpeechBubble._live.clear()
	_guard.restore()


func _column_right() -> float:
	return float((load("res://src/battle/BattleUIManager.gd") as GDScript).get_script_constant_map().get("LEFT_COLUMN_RIGHT", -1.0))


func _max_rows() -> int:
	return int((load("res://src/battle/BattleSpeechBubble.gd") as GDScript).get_script_constant_map().get("NARROW_MAX_ROWS", 0))


func _drawn(b: BattleSpeechBubble) -> Rect2:
	if not is_instance_valid(b) or b._panel == null or not is_instance_valid(b._panel) or not b._panel.visible:
		return Rect2()
	return Rect2(b._panel.global_position, b._panel.size)


func test_the_floor_names_what_this_file_drives() -> void:
	assert_gt(_column_right(), 0.0, "FLOOR: BattleUIManager.LEFT_COLUMN_RIGHT")
	var probe := BattleSpeechBubble.new()
	for m in ["_narrow_into_the_gap", "_seat_after_narrowing", "_onto_the_column_last", "_covering_rect"]:
		assert_true(probe.has_method(m), "FLOOR: BattleSpeechBubble.%s" % m)
	assert_true("_text_label" in probe, "FLOOR: BattleSpeechBubble._text_label")
	probe.free()


## The 200% frame's shape: a party speaker right of the menu, the banner's bottom just above the menu top, a short gap to the column.
func _speak(line: String) -> Dictionary:
	GameState.text_size_scale = 2.0
	var host := Control.new()
	add_child_autofree(host)
	var vp: Vector2 = get_viewport().get_visible_rect().size
	host.size = vp
	var col := _column_right()
	var band := Rect2(col + 265.0, 250.0, 515.0, 230.0)
	var anchor := Vector2(band.end.x - 120.0, 280.0)
	var b := BattleSpeechBubble.spawn(host, anchor, "Fighter", line, Color.ORANGE, 30.0, "", false, 0.0,
		band.position.y - 110.0, func() -> Array: return [band])
	return {"b": b, "band": band, "col": col}


func test_a_bubble_with_no_room_beside_the_menu_rewraps_into_the_gap() -> void:
	var s := _speak(LINE)
	var b: BattleSpeechBubble = s["b"]
	assert_not_null(b, "CONTROL: the bubble spawned")
	if b == null:
		return
	await wait_frames(6)
	var r := _drawn(b)
	assert_true(r.has_area(), "the bubble is drawn")
	assert_gte(r.position.x, float(s["col"]) - 0.5, "the bubble %s keeps off the ENEMIES column (edge %d)" % [str(r), int(s["col"])])
	assert_false(r.intersects(s["band"]), "and off the open command menu %s" % str(s["band"]))
	var lbl = b.get("_text_label")
	assert_not_null(lbl, "the bubble kept its quote label")
	if lbl == null:
		return
	var rows := BattleSpeechBubble._rows_at(lbl.text, lbl.size.x, lbl.get_theme_font("font"), lbl.get_theme_font_size("font_size"))
	var need: float = float(rows) * lbl.get_theme_font("font").get_height(lbl.get_theme_font_size("font_size"))
	assert_gte(lbl.size.y + 0.5, need, "every re-wrapped row shows (%d rows need %.0f px, label is %.0f)" % [rows, need, lbl.size.y])
	assert_true(rows <= _max_rows(), "it re-wrapped within %d rows (%d)" % [_max_rows(), rows])


## A quote too long to fit the gap in NARROW_MAX_ROWS is not re-wrapped: it keeps today's path (the column, or waiting), never the menu.
func test_a_quote_too_long_for_the_gap_is_not_rewrapped() -> void:
	var s := _speak(TOO_LONG)
	var b: BattleSpeechBubble = s["b"]
	assert_not_null(b, "CONTROL: the bubble spawned")
	if b == null:
		return
	await wait_frames(6)
	assert_false(b.get("_narrowed") == true, "a quote that needs more than %d rows in the gap is left as it was" % _max_rows())
	var r := _drawn(b)
	assert_false(r.has_area() and r.intersects(s["band"]), "and it is never drawn over the open command menu %s (drawn %s)" % [str(s["band"]), str(r)])
