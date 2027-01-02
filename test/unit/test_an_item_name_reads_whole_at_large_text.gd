extends GutTest

## At 200% the battle Item list read "Potion...", "Potio ...", "Ether ...", "Resurg" (cowir-battle's picture, 2027-01-02): Potio Communis and
## Potio Maior could not be told apart. With larger text the list's names widen or wrap like the Ability list's, never cut; at 100% it is as shipped.

const ALLY := [{"id": "a0", "label": "Fighter (90/90)", "data": {"item_id": "potion", "target_idx": 0}}]

var _was


func before_each() -> void:
	_was = GameState.text_size_scale
	RealPads.fake_devices = {}


func after_each() -> void:
	GameState.text_size_scale = _was
	RealPads.fake_devices = null


func _rows() -> Array:
	var out: Array = []
	for n in ["Potion x5", "Potio Communis x3", "Potio Maior x2", "Ether x2", "Resurgo Plume x1"]:
		out.append({"id": "item_menu_" + n.to_snake_case(), "label": n, "submenu": ALLY.duplicate(true)})
	return out


func _panel(who: String, at: Rect2) -> Control:
	var p := Control.new()
	p.name = who
	p.position = at.position
	p.size = at.size
	add_child_autofree(p)
	return p


## [the list, what is cut in it, the root], settled on its rest position.
func _open(scale: float) -> Array:
	GameState.text_size_scale = scale
	var root := Win98Menu.new()
	root.is_root_menu = true
	root.battle_mode = true
	root.expand_left = true
	add_child_autofree(root)
	var item := {"id": "item_menu", "label": "Item", "submenu": _rows()}
	root.setup("Fighter", [{"id": "attack", "label": "Attack", "data": null}, item, {"id": "defer", "label": "Defer", "data": null}], Vector2(537, 250), "fighter")
	await wait_process_frames(3)
	if is_instance_valid(root._submenu_timer):
		root._submenu_timer.stop()
	root._open_submenu(1, item)
	var list: Win98Menu = root.submenu
	var last := Vector2.INF
	for i in 240:
		await get_tree().process_frame
		if list.position == last and list.modulate.a >= 0.6 and i > 10:
			break
		last = list.position
	var cut: Array = []
	var judged := 0
	for n in list.find_children("Label", "Label", true, false):
		var l := n as Label
		if l.get_parent() == null or l.get_parent().name != "LabelClip":
			continue
		judged += 1
		var need: float = l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
		if l.autowrap_mode == TextServer.AUTOWRAP_OFF and need > l.size.x + 0.5:
			cut.append("%s: %d in %d" % [l.text, need, l.size.x])
		elif l.autowrap_mode != TextServer.AUTOWRAP_OFF and l.get_line_count() > list._row_lines:
			cut.append("%s: %d lines in %d" % [l.text, l.get_line_count(), list._row_lines])
	assert_gt(judged, 0, "CONTROL: the list built its name labels")
	return [list, cut, root]


func test_every_item_name_reads_whole_at_larger_text_and_keeps_off_the_panels() -> void:
	var foes := _panel("EnemyStatusPanel", Rect2(5, 60, 200, 330))
	var party := _panel("PartyStatusPanel", Rect2(992, 40, 283, 580))
	var judged := 0
	for scale in SettingsMenu.TEXT_SIZE_PRESETS:
		if scale <= 1.0:
			continue
		judged += 1
		var got: Array = await _open(scale)
		var r: Rect2 = got[0].get_global_rect()
		assert_eq(got[1], [], "at %d%% every item name is whole" % roundi(scale * 100))
		## From 200% an Ability list may cover the enemy panel (ruling 8); the Item list reads like it there.
		if TextScale.scaled(100) < 200:
			assert_false(r.intersects(foes.get_global_rect()), "at %d%% %s keeps off the foes" % [roundi(scale * 100), r])
		assert_false(r.intersects(party.get_global_rect()), "at %d%% %s keeps off the party" % [roundi(scale * 100), r])
		got[2].force_close()
		await wait_process_frames(2)
	assert_gt(judged, 1, "CONTROL: more than one larger size")


func test_at_100_the_item_list_stays_beside_the_menu() -> void:
	_panel("EnemyStatusPanel", Rect2(5, 60, 200, 330))
	var got: Array = await _open(1.0)
	assert_false(got[0]._names_whole, "as shipped")
	assert_lte(got[0].get_global_rect().end.x, got[2].get_global_rect().position.x, "as shipped")
