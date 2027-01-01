extends GutTest

## 200% battle picture (2027-01-01, .953 + .954): the Fighter's bubble, clamped at the ENEMIES column, lay over his own head.
## At 200% the party stands further left, so neither side fits whole; the quote now re-wraps to the room beside the head.

const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
const LINE := "Front of the line. Where I belong."
## The Fighter's drawn half-width at the battle's scale, roughly; the head must stay clear by this much.
const HALF_W := 40.0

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


func _drawn(b) -> Rect2:
	if not is_instance_valid(b) or b._panel == null or not is_instance_valid(b._panel) or not b._panel.visible:
		return Rect2()
	return Rect2(b._panel.global_position, b._panel.size)


func test_the_floor_names_what_this_file_drives() -> void:
	assert_gt(_column_right(), 0.0, "FLOOR: BattleUIManager.LEFT_COLUMN_RIGHT")
	var probe := BattleSpeechBubble.new()
	for m in ["_narrow_off_the_speaker", "_narrow_to", "_covers_anchor", "_seat_after_narrowing"]:
		assert_true(probe.has_method(m), "FLOOR: BattleSpeechBubble.%s" % m)
	probe.free()


## A speaker where the bubble fits whole on neither side: the left clamps at the column, the right at the party panel.
func _speak(scale: float, anchor_x: float) -> Dictionary:
	GameState.text_size_scale = scale
	var host := Control.new()
	add_child_autofree(host)
	host.size = get_viewport().get_visible_rect().size
	var anchor := Vector2(anchor_x, 110.0)
	var b = BattleSpeechBubble.spawn(host, anchor, "Fighter", LINE, Color.ORANGE, 30.0, "", false, HALF_W,
		BattleSpeechBubble.TOP_MARGIN, func() -> Array: return [])
	return {"b": b, "anchor": anchor}


func test_a_bubble_with_no_whole_side_rewraps_beside_its_speakers_head() -> void:
	var s := _speak(2.0, 640.0)
	var b = s["b"]
	assert_not_null(b, "CONTROL: the bubble spawned")
	if b == null:
		return
	await wait_frames(6)
	var r := _drawn(b)
	var ax: float = s["anchor"].x
	assert_true(r.has_area(), "the bubble is drawn")
	assert_true(r.end.x <= ax - HALF_W or r.position.x >= ax + HALF_W, "the bubble %s keeps off its speaker's head, x %d +- %d" % [str(r), int(ax), int(HALF_W)])
	assert_gte(r.position.x, _column_right() - 0.5, "and off the ENEMIES column")
	var lbl = b.get("_text_label")
	assert_not_null(lbl, "the bubble kept its quote label")
	if lbl == null:
		return
	var fs: int = lbl.get_theme_font_size("font_size")
	var rows := BattleSpeechBubble._rows_at(lbl.text, lbl.size.x, lbl.get_theme_font("font"), fs)
	assert_gte(lbl.size.y + 0.5, float(rows) * lbl.get_theme_font("font").get_height(fs), "every re-wrapped row shows (%d rows)" % rows)


## CONTROL: at 100% the same speaker already has a whole side, so nothing re-wraps.
func test_a_bubble_that_fits_beside_its_speaker_is_left_alone() -> void:
	var s := _speak(1.0, 760.0)
	var b = s["b"]
	assert_not_null(b, "CONTROL: the bubble spawned")
	if b == null:
		return
	await wait_frames(6)
	assert_false(b.get("_narrowed") == true, "a bubble with a whole side beside its speaker keeps its width")
	var r := _drawn(b)
	var ax: float = s["anchor"].x
	assert_true(r.has_area() and (r.end.x <= ax - HALF_W or r.position.x >= ax + HALF_W), "and it sits beside the speaker (%s)" % str(r))
