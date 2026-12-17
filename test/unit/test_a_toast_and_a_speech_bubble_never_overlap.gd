extends GutTest
## cowir-main 35861: on round 1 the "X learned Y!" toasts drew straight through the party's speech bubbles.
## Both directions: a toast seats clear of a bubble on screen, and a bubble seated later steps clear of a toast.

const ANCHOR := Vector2(640, 230)  # a speaker's head in the toast rows' band
const LINES := ["Mage learned Ignis Maximus!", "Mage learned Glacies Maxima!", "Bard learned Inspiring Melody!"]

var _host: Control = null
var _orig_time := 1.0


func before_each() -> void:
	_orig_time = Engine.time_scale
	Engine.time_scale = 0.25  # bubbles are suppressed at engine 1.0 and up
	BattleSpeechBubble._live.clear()
	_clear_toasts()
	_host = Control.new()
	_host.size = Vector2(1280, 720)
	add_child(_host)


func after_each() -> void:
	_clear_toasts()
	BattleSpeechBubble._live.clear()
	if is_instance_valid(_host):
		_host.free()
	Engine.time_scale = _orig_time


func _clear_toasts() -> void:
	for l in Toast._active_layers:
		if is_instance_valid(l):
			l.free()
	Toast._active_layers.clear()


func _bubble() -> BattleSpeechBubble:
	return BattleSpeechBubble.spawn(_host, ANCHOR, "Fighter", "Front of the line. Where I belong.", Color.ORANGE, 30.0)


func _settle() -> void:
	for i in 4:
		await get_tree().process_frame


func _toast_rects() -> Array:
	return Toast.live_rects(get_viewport())


func test_the_floor_names_what_this_file_drives() -> void:
	## Toast's members are class_name reaches, so a missing one stops this file from parsing at all (EC 3): no floor needed.
	var probe := BattleSpeechBubble.new()
	assert_true(probe.has_method("drawn_rect") and probe.has_method("_keep_out_now"), "FLOOR: BattleSpeechBubble.drawn_rect / _keep_out_now")
	probe.free()


func test_a_toast_seats_clear_of_a_bubble_already_up() -> void:
	var b := _bubble()
	assert_not_null(b, "the bubble spawns at engine 0.25")
	if b == null:
		return
	await _settle()
	var said: Rect2 = b.drawn_rect()
	assert_true(said.has_area(), "the bubble is drawn")
	var rows_hit := 0
	for i in 4:
		if said.intersects(Rect2(0, Toast.BASE_Y + i * Toast.STACK_ROW_HEIGHT, 1280, Toast.LINE_BAND)):
			rows_hit += 1
	assert_gt(rows_hit, 0, "CONTROL: the bubble sits in the toast rows, so a toast that ignored it would land on it")
	for line in LINES:
		Toast.show(_host, line, Toast.SUCCESS_COLOR)
	var rects := _toast_rects()
	assert_eq(rects.size(), LINES.size(), "every toast is up")
	var floated := said.grow_individual(0.0, Toast.SPEECH_FLOAT_PX, 0.0, 0.0)
	for r in rects:
		assert_false((r as Rect2).intersects(floated), "a toast at %s keeps off the bubble at %s" % [r, said])


func test_a_bubble_steps_clear_of_toasts_already_up() -> void:
	for line in LINES:
		Toast.show(_host, line, Toast.SUCCESS_COLOR)
	var rects := _toast_rects()
	assert_eq(rects.size(), LINES.size(), "every toast is up")
	var b := _bubble()
	assert_not_null(b, "the bubble spawns at engine 0.25")
	if b == null:
		return
	await _settle()
	var said: Rect2 = b.drawn_rect()
	for r in rects:
		assert_false(said.intersects(r), "the bubble at %s keeps off the toast at %s" % [said, r])
	var col := float((load("res://src/battle/BattleUIManager.gd") as GDScript).get_script_constant_map().get("LEFT_COLUMN_RIGHT", -1.0))
	assert_gt(col, 0.0, "FLOOR: BattleUIManager.LEFT_COLUMN_RIGHT")
	assert_true(not said.has_area() or said.position.x >= col, "a toast never pushes the bubble onto the ENEMIES column (x %.0f < %.0f)" % [said.position.x, col])
	_clear_toasts()
	await _settle()
	assert_true(b.drawn_rect().has_area(), "and once the toasts are gone the line is drawn, not lost")
