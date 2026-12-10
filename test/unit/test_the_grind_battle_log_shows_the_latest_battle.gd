extends GutTest

## The grind Dashboard's BATTLE LOG is a one-row strip (42 px) over a list of the last 10 results.
## Nothing scrolled it, so it sat at the top and showed the OLDEST of the ten, while the compact
## layout's "LAST BATTLE" line showed the newest. It must show the latest result.

var _saved_scale := 1.0


func before_each() -> void:
	_saved_scale = GameState.text_size_scale


func after_each() -> void:
	GameState.text_size_scale = _saved_scale


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _presets() -> Array:
	var p: Array = load("res://src/ui/SettingsMenu.gd").get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 2, "CONTROL: SettingsMenu.TEXT_SIZE_PRESETS has its steps")
	return p


func _dashboard() -> Control:
	var d: Control = load("res://src/ui/autogrind/AutogrindDashboard.gd").new()
	d.size = Vector2(1280, 720)
	add_child_autofree(d)
	await _frames(4)
	return d


func _rows(d: Control) -> Array:
	return d._battle_log_container.get_children().filter(func(c): return not c.is_queued_for_deletion())


## True when the row's whole rect is inside the visible strip.
func _shown(d: Control, row: Control) -> bool:
	var view: Rect2 = d._battle_log_scroll.get_global_rect()
	var r: Rect2 = row.get_global_rect()
	return r.position.y >= view.position.y - 0.5 and r.end.y <= view.end.y + 0.5


func test_the_log_strip_shows_the_newest_of_ten_battles() -> void:
	var lists := 0
	for scale in _presets():
		GameState.text_size_scale = float(scale)
		var d: Control = await _dashboard()
		for i in 10:
			d.add_battle_result(i % 3 != 0, 10 + i, 1000 + i)
			await _frames(2)
		await _frames(3)
		if d.is_compact_bottom():
			assert_string_contains(d._battle_log_line.text, "+1009 EXP", "@%.2f: the compact LAST BATTLE line names the newest" % scale)
		else:
			lists += 1
			var rows: Array = _rows(d)
			assert_eq(rows.size(), 10, "CONTROL @%.2f: the list holds the last ten results" % scale)
			assert_gt(d._battle_log_container.size.y, d._battle_log_scroll.size.y, "CONTROL @%.2f: the strip is too short for all ten, so it must choose" % scale)
			assert_string_contains(rows.back().text, "+1009 EXP", "CONTROL @%.2f: the list's last row is the newest" % scale)
			assert_true(_shown(d, rows.back()), "@%.2f: the strip shows the newest battle, not one from ten fights ago" % scale)
		d.queue_free()
		await _frames(1)
	assert_gt(lists, 0, "CONTROL: at least one Text Size builds the scrolling list, or this arm judged nothing")


func test_one_more_battle_on_a_settled_log_is_shown() -> void:
	GameState.text_size_scale = 1.0
	var d: Control = await _dashboard()
	assert_false(d.is_compact_bottom(), "CONTROL: 100% at 1280x720 builds the scrolling list")
	for i in 10:
		d.add_battle_result(true, 10 + i, 1000 + i)
	await _frames(6)
	d.add_battle_result(false, 99, 4242)
	await _frames(3)
	var rows: Array = _rows(d)
	assert_string_contains(rows.back().text, "+4242 EXP", "CONTROL: the new result is the last row")
	assert_true(_shown(d, rows.back()), "a result added to a settled log is the one on screen")
