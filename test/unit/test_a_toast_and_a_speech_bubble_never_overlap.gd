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


func test_a_toast_gives_way_to_a_bubble_that_arrives_over_it() -> void:
	for line in LINES:
		Toast.show(_host, line, Toast.SUCCESS_COLOR)
	var before := _toast_rects()
	assert_eq(before.size(), LINES.size(), "every toast is up")
	## A party speaker, left-preferring like the real battle's: the bubble seats where it always did.
	var b := BattleSpeechBubble.spawn(_host, Vector2(720, 230), "Fighter", "They moved. Now I move.", Color.ORANGE, 30.0, "", false)
	assert_not_null(b, "the bubble spawns at engine 0.25")
	if b == null:
		return
	await _settle()
	var said: Rect2 = b.drawn_rect()
	assert_true(said.has_area(), "the bubble is drawn, not held back by the toasts")
	var col := float((load("res://src/battle/BattleUIManager.gd") as GDScript).get_script_constant_map().get("LEFT_COLUMN_RIGHT", -1.0))
	assert_gt(col, 0.0, "FLOOR: BattleUIManager.LEFT_COLUMN_RIGHT")
	assert_true(said.position.x >= col, "the bubble stays off the ENEMIES column (x %.0f < %.0f)" % [said.position.x, col])
	assert_true(before.any(func(r): return (r as Rect2).intersects(said)), "CONTROL: the bubble seated over a toast's row, so that toast had to give way")
	for r in _toast_rects():
		assert_false((r as Rect2).intersects(said), "a toast at %s keeps off the bubble at %s" % [r, said])
	var shown := _toast_rects().size()
	assert_eq(shown + Toast.waiting_count(get_viewport()), LINES.size(), "every toast is shown or waiting, none dropped")
	b.free()
	await _settle()
	assert_eq(Toast.waiting_count(get_viewport()), 0, "once the bubble goes, no toast is still waiting")
	assert_eq(_toast_rects().size(), LINES.size(), "and every toast is drawn again")


func test_a_toast_that_waited_for_a_bubble_returns_when_it_leaves() -> void:
	for line in LINES:
		Toast.show(_host, line, Toast.SUCCESS_COLOR)
	var b := _bubble()
	assert_not_null(b, "the bubble spawns at engine 0.25")
	if b == null:
		return
	await _settle()
	## A bubble as tall as the screen leaves no clear row: every toast must wait for it.
	Toast.make_room(Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size), get_viewport())
	assert_eq(Toast.waiting_count(get_viewport()), LINES.size(), "CONTROL: with no clear row every toast waits")
	assert_eq(_toast_rects().size(), 0, "and none is drawn under the bubble")
	b.free()
	await _settle()
	assert_eq(Toast.waiting_count(get_viewport()), 0, "the bubble's exit brings every waiting toast back")
	assert_eq(_toast_rects().size(), LINES.size(), "each one drawn again, none lost")


func test_a_toast_left_with_no_bubble_and_no_row_is_dropped_not_kept() -> void:
	for line in LINES:
		Toast.show(_host, line, Toast.SUCCESS_COLOR)
	var b := _bubble()
	assert_not_null(b, "the bubble spawns at engine 0.25")
	if b == null:
		return
	await _settle()
	Toast.make_room(Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size), get_viewport())
	assert_eq(Toast.waiting_count(get_viewport()), LINES.size(), "CONTROL: every toast waits for the bubble")
	## A hint panel over the whole screen: when the bubble goes, no toast can find a row.
	var hint := Control.new()
	var s := GDScript.new()
	s.source_code = "extends Control\nfunc panel_rect() -> Rect2:\n\treturn Rect2(0, 0, 1280, 720)\n"
	s.reload()
	hint.set_script(s)
	hint.add_to_group(Toast.HINT_GROUP)
	_host.add_child(hint)
	b.free()
	await _settle()
	assert_eq(Toast.waiting_count(get_viewport()), 0, "no toast is left waiting for a bubble that is gone")
	assert_eq(Toast._active_layers.filter(func(l): return is_instance_valid(l)).size(), 0,
		"they are dropped, so a later battle's bubble cannot bring them back out of context")


func test_one_members_learns_share_one_toast() -> void:
	var gl_script: GDScript = load("res://src/GameLoop.gd")
	assert_eq(gl_script.learned_toast_text("Mage", ["Ignis Maximus"]), "Mage learned Ignis Maximus!")
	assert_eq(gl_script.learned_toast_text("Mage", ["Ignis Maximus", "Glacies Maxima", "Fulmen Maximum"]),
		"Mage learned Ignis Maximus, Glacies Maxima and Fulmen Maximum!")
	## A 1-to-16 level burst taught 8 at once and the list ran across both side panels: past three, the rest are counted.
	var eight := ["Telum Umbrae", "Catena Fulminis", "Ignis Maior", "Glacies Maior", "Fulmen Maius", "Ignis Maximus", "Glacies Maxima", "Fulmen Maximum"]
	var said: String = gl_script.learned_toast_text("Mage", eight)
	assert_eq(said, "Mage learned Telum Umbrae, Catena Fulminis and 6 more!")
	var font: Font = ThemeDB.fallback_font
	var col := float((load("res://src/battle/BattleUIManager.gd") as GDScript).get_script_constant_map().get("LEFT_COLUMN_RIGHT", -1.0))
	assert_lt(font.get_string_size(said, HORIZONTAL_ALIGNMENT_CENTER, -1, Toast.FONT_SIZE).x, 1280.0 - 2.0 * col,
		"the burst's toast fits between the side panels on one line")
	var gl: Node = gl_script.new()
	var mage := Combatant.new()
	var bard := Combatant.new()
	for n in ["Ignis Maximus", "Glacies Maxima", "Fulmen Maximum"]:
		gl._queue_learned_toast(mage, n)
	gl._queue_learned_toast(bard, "Discord")
	assert_eq(gl._learned_burst.size(), 2, "one toast per member, not one per ability")
	assert_eq((gl._learned_burst[mage] as Array).size(), 3, "the Mage's three learns ride one toast")
	gl._learned_burst = {}
	await get_tree().process_frame  # the deferred flush finds nothing and shows nothing
	gl.free()
	mage.free()
	bard.free()
