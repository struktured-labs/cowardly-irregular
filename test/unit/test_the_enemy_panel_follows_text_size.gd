extends GutTest

## The ENEMIES panel's name and AP/HP lines stayed at the default 16 px at every Text Size; they must grow, wrap inside the left column and stay above the turn-order card with the log kept.

const BattleStateHelper := preload("res://test/unit/helpers/battle_state.gd")
const SoundState := preload("res://test/unit/helpers/sound_state.gd")
const FIELD_CEILING := 5

var _bm: RefCounted = null
var _scene: Node = null
var _saved_scale: float = 1.0


func before_each() -> void:
	_bm = BattleStateHelper.new()
	_bm.snapshot()
	_saved_scale = float(GameState.text_size_scale)


func after_each() -> void:
	GameState.text_size_scale = _saved_scale
	if _scene and is_instance_valid(_scene):
		_scene.queue_free()
	_scene = null
	if _bm != null:
		_bm.restore()


func after_all() -> void:
	SoundState.restore()


func _presets() -> Array:
	var p: Array = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS resolves")
	var sorted := p.duplicate()
	sorted.sort()
	return sorted


func _enemy(type: String) -> Combatant:
	var data: Dictionary = BestiarySystem.get_monster_data(type)
	var c := Combatant.new()
	c.initialize({"name": str(data.get("name", type)), "max_hp": 500, "max_mp": 50, "attack": 10, "defense": 10, "magic": 10, "speed": 10})
	c.set_meta("monster_type", type)
	c.set_meta("intel_revealed", true)
	c.elemental_weaknesses.assign(data.get("weaknesses", []))
	c.elemental_resistances.assign(data.get("resistances", []))
	c.status_effects.append("poison")
	add_child_autofree(c)
	return c


## Opens a fresh battle at `scale` and shows the five monsters whose name and revealed intel are longest, as the panel writes them.
func _open_at(scale: float) -> Array:
	GameState.text_size_scale = scale
	if _scene and is_instance_valid(_scene):
		remove_child(_scene)
		_scene.free()
	_scene = load("res://src/battle/BattleScene.tscn").instantiate()
	add_child(_scene)
	for i in 6:
		await get_tree().process_frame
	var ui = _scene._ui_manager
	var raw = JSON.parse_string(FileAccess.get_file_as_string("res://data/monsters.json"))
	var table: Dictionary = raw.get("monsters", raw) if raw is Dictionary else {}
	var scored: Array = []
	for id in table:
		if table[id] is Dictionary:
			var c := _enemy(str(id))
			scored.append([ui._enemy_intel_hint(c).length() + c.combatant_name.length(), c])
	scored.sort_custom(func(a, b): return a[0] > b[0])
	var roster: Array[Combatant] = []
	for i in mini(FIELD_CEILING, scored.size()):
		roster.append(scored[i][1])
	assert_eq(roster.size(), FIELD_CEILING, "FLOOR: monsters.json yields a full field")
	_scene.test_enemies = roster
	ui.update_enemy_status()
	for i in 4:
		await get_tree().process_frame
	_scene._reposition_battle_log_panel_now()
	for i in 2:
		await get_tree().process_frame
	return ui._enemy_status_boxes


func _px(box: Node, part: String) -> int:
	return (box.get_node(part) as RichTextLabel).get_theme_font_size("normal_font_size")


func test_100_percent_is_unchanged() -> void:
	var boxes: Array = await _open_at(1.0)
	assert_gt(boxes.size(), 0, "FLOOR: the panel built its boxes")
	for b in boxes:
		assert_eq([_px(b, "Name"), _px(b, "AP"), _px(b, "HP")], [16, 16, 16], "at 100% an enemy's lines keep the default 16 px")


func test_every_line_grows_across_every_text_size_step() -> void:
	var prev: Array = []
	var prev_scale := 0.0
	for scale in _presets():
		var boxes: Array = await _open_at(scale)
		assert_gt(boxes.size(), 0, "FLOOR: the panel built its boxes at %.2f" % scale)
		if boxes.is_empty():
			return
		var now := [_px(boxes[0], "Name"), _px(boxes[0], "AP"), _px(boxes[0], "HP")]
		if not prev.is_empty():
			for k in range(now.size()):
				assert_gt(now[k], prev[k], "%s must grow from %.2f to %.2f (%d -> %d)" % [["name", "AP", "HP"][k], prev_scale, scale, prev[k], now[k]])
		prev = now
		prev_scale = scale


func test_the_grown_lines_wrap_inside_the_left_column() -> void:
	for scale in _presets():
		var boxes: Array = await _open_at(scale)
		assert_gt(boxes.size(), 0, "FLOOR: the panel built its boxes at %.2f" % scale)
		var panel: Rect2 = (_scene.get_node("UI/EnemyStatusPanel") as Control).get_global_rect()
		assert_lte(panel.end.x, _scene._ui_manager.LEFT_COLUMN_RIGHT + 0.5, "%.2f: the ENEMIES panel keeps the left column's edge (%.1f)" % [scale, panel.end.x])
		for b in boxes:
			for part in ["Name", "AP"]:
				var l: RichTextLabel = b.get_node(part)
				var r: Rect2 = l.get_global_rect()
				assert_true(r.position.x >= panel.position.x - 0.5 and r.end.x <= panel.end.x + 0.5, "%.2f: %s '%s' %s must sit across the panel %s" % [scale, part, l.get_parsed_text().left(20), r, panel])
				assert_lte(float(l.get_content_width()), l.size.x + 0.5, "%.2f: %s '%s' text (%d px) must wrap inside its line (%.0f px)" % [scale, part, l.get_parsed_text().left(20), l.get_content_width(), l.size.x])


func test_the_grown_panel_ends_above_the_turn_order_card_and_keeps_the_log() -> void:
	for scale in _presets():
		var boxes: Array = await _open_at(scale)
		assert_gt(boxes.size(), 0, "FLOOR: the panel built its boxes at %.2f" % scale)
		var bottom: float = (_scene.get_node("UI/EnemyStatusPanel") as Control).get_global_rect().end.y
		var card_top: float = _scene.get_viewport_rect().size.y - _scene._ui_manager.ctb_rest_top()
		assert_lt(bottom, card_top, "%.2f: five of the worst enemies end at %.0f, into the turn-order card at %.0f" % [scale, bottom, card_top])
		assert_true((_scene.get_node("UI/BattleLogStrip") as Control).visible, "%.2f: the battle log lost its last line to the enemy list" % scale)


func test_health_precedes_effects_and_scan_details_at_double_size() -> void:
	var boxes: Array = await _open_at(2.0)
	var ui = _scene._ui_manager
	var foe := _enemy("lightning_dragon")
	foe.status_effects.assign(["blind"])
	foe.status_durations["blind"] = 1
	foe.current_hp = 321
	foe.elemental_weaknesses.assign(["ice"])
	foe.add_debuff("weaken", "attack", 0.7, 2)
	ui._update_enemy_member_status(0, foe)
	var line := boxes[0].get_node("AP") as RichTextLabel
	var text := line.get_parsed_text()
	var last := -1
	for part in ["321/500", "Blind 1", "ATK-30%", "Weak: Ice"]:
		var at := text.find(part)
		assert_gt(at, last, "%s should follow the previous field in %s" % [part, text])
		last = at
	foe.remove_meta("intel_revealed")
	ui._update_enemy_member_status(0, foe)
	assert_false(line.get_parsed_text().contains("321/500"), "the same order still respects fog of war")
	assert_string_contains(line.get_parsed_text(), "Wounded")
