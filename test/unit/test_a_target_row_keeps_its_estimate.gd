extends GutTest

## At 150% every target row read "Goblin A (76 HP) ..." and at 200% "All enemies ~26 each, ~78 to..." (cowir-main's pictures, 2026-12-26):
## the list stayed in the gap beside the command menu. With larger text it may rest over the dimmed menu, never over either panel.

const ROWS := [{"id": "all", "label": "All enemies ~26 each, ~78 total", "data": {"target_all": true}},
	{"id": "t0", "label": "Goblin A (76 HP) ~46 dmg", "data": {"target_idx": 0}},
	{"id": "t1", "label": "Skeleton Soldier (148 HP) ~46 dmg", "data": {"target_idx": 1}}]

var _was


func before_each() -> void:
	_was = GameState.text_size_scale
	RealPads.fake_devices = {}


func after_each() -> void:
	GameState.text_size_scale = _was
	RealPads.fake_devices = null


func _panel(who: String, at: Rect2) -> Control:
	var p := Control.new()
	p.name = who
	p.position = at.position
	p.size = at.size
	add_child_autofree(p)
	return p


## [the list, what is cut in it], settled on its rest position.
func _open(scale: float, id: String = "attack_menu") -> Array:
	GameState.text_size_scale = scale
	var root := Win98Menu.new()
	root.is_root_menu = true
	root.battle_mode = true
	root.expand_left = true
	add_child_autofree(root)
	var item := {"id": id, "label": "Attack", "submenu": ROWS.duplicate(true)}
	root.setup("Fighter", [item, {"id": "defer", "label": "Defer", "data": null}], Vector2(537, 200), "fighter")
	await wait_process_frames(3)
	if is_instance_valid(root._submenu_timer):
		root._submenu_timer.stop()
	root._open_submenu(0, item)
	var list: Win98Menu = root.submenu
	var last := Vector2.INF
	for i in 240:
		await get_tree().process_frame
		if list.position == last and list.modulate.a >= 0.6 and i > 10:
			break
		last = list.position
	var cut: Array = []
	for n in list.find_children("Label", "Label", true, false):
		var l := n as Label
		if l.get_parent() == null or l.get_parent().name != "LabelClip":
			continue
		var need: float = l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
		if l.autowrap_mode == TextServer.AUTOWRAP_OFF and need > l.size.x + 0.5:
			cut.append("%s: %d in %d" % [l.text, need, l.size.x])
		elif l.autowrap_mode != TextServer.AUTOWRAP_OFF and l.get_line_count() > list._row_lines:
			cut.append("%s: %d lines in %d" % [l.text, l.get_line_count(), list._row_lines])
	return [list, cut, root]


func test_every_target_row_reads_whole_at_larger_text_and_keeps_off_the_panels() -> void:
	var foes := _panel("EnemyStatusPanel", Rect2(5, 60, 200, 330))
	var party := _panel("PartyStatusPanel", Rect2(992, 40, 283, 580))
	var judged := 0
	for scale in SettingsMenu.TEXT_SIZE_PRESETS:
		if scale <= 1.0:
			continue
		judged += 1
		var got: Array = await _open(scale)
		var r: Rect2 = got[0].get_global_rect()
		assert_eq(got[1], [], "at %d%%" % roundi(scale * 100))
		assert_false(r.intersects(foes.get_global_rect()), "at %d%% %s keeps off the foes, who light up" % [roundi(scale * 100), r])
		assert_false(r.intersects(party.get_global_rect()), "at %d%% %s keeps off the party" % [roundi(scale * 100), r])
		got[2].force_close()
		await wait_process_frames(2)
	assert_gt(judged, 1, "CONTROL: more than one larger size")


func test_at_100_a_target_list_stays_beside_the_menu() -> void:
	_panel("EnemyStatusPanel", Rect2(5, 60, 200, 330))
	var got: Array = await _open(1.0)
	assert_false(got[0]._names_whole)
	assert_lte(got[0].get_global_rect().end.x, got[2].get_global_rect().position.x, "as shipped")


func test_only_rows_that_name_a_target_count() -> void:
	assert_true(Win98Menu._picks_targets(ROWS))
	assert_false(Win98Menu._picks_targets([{"id": "potion", "data": {"item_id": "potion"}}, {"id": "defer", "data": null}, {"id": "x"}]))
	assert_false(Win98Menu._picks_targets(null))
