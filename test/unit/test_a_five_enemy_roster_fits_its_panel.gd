extends GutTest

## .859 gate red (live since .845): bestiary intel rides the AP line, so a monster you have beaten wraps to two lines and
## five of them ran the ENEMIES panel into the TURN ORDER card. The list now scrolls above the card and the log keeps a line.
## The roster here is the WORST real one, picked through the panel's own intel producer, not a random pull.

const BattleStateHelper := preload("res://test/unit/helpers/battle_state.gd")
const SoundState := preload("res://test/unit/helpers/sound_state.gd")
const SettingsMenuScript := preload("res://src/ui/SettingsMenu.gd")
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


func _open() -> void:
	_scene = load("res://src/battle/BattleScene.tscn").instantiate()
	add_child(_scene)
	for i in 6:
		await get_tree().process_frame


## The worst ids, ranked ONCE: each call used to parse monsters.json and keep a Combatant per monster (~300 per Text Size).
var _worst_ids: Array[String] = []


## The five monsters whose revealed intel is longest, as the panel itself writes it.
func _worst_roster() -> Array[Combatant]:
	if _worst_ids.is_empty():
		var ui = _scene._ui_manager
		var raw = JSON.parse_string(FileAccess.get_file_as_string("res://data/monsters.json"))
		var table: Dictionary = raw.get("monsters", raw) if raw is Dictionary else {}
		var scored: Array = []
		for id in table:
			if table[id] is Dictionary:
				var c := _enemy(str(id))
				scored.append([ui._enemy_intel_hint(c).length() + c.combatant_name.length(), str(id)])
		scored.sort_custom(func(a, b): return a[0] > b[0])
		for i in mini(FIELD_CEILING, scored.size()):
			_worst_ids.append(scored[i][1])
	var out: Array[Combatant] = []
	for id in _worst_ids:
		out.append(_enemy(id))
	return out


func _show(roster: Array[Combatant]) -> void:
	_scene.test_enemies = roster
	_scene._ui_manager.update_enemy_status()
	for i in 4:
		await get_tree().process_frame
	_scene._reposition_battle_log_panel_now()
	for i in 2:
		await get_tree().process_frame


func test_control_the_worst_roster_really_wraps() -> void:
	await _open()
	var roster := _worst_roster()
	assert_eq(roster.size(), FIELD_CEILING, "CONTROL: monsters.json yields a full field")
	await _show(roster)
	var ui = _scene._ui_manager
	var wrapped := 0
	for b in ui._enemy_status_boxes:
		if (b.get_node("AP") as RichTextLabel).get_line_count() > 1:
			wrapped += 1
	assert_gt(wrapped, 0, "CONTROL: the worst roster's intel must wrap, or this file tests an easy case")
	var panel: Control = _scene.get_node("UI/EnemyStatusPanel")
	var scroll: ScrollContainer = _scene.get_node("UI/EnemyStatusPanel/VBoxContainer/EnemyScroll")
	var natural: float = (scroll.get_node("EnemyList") as Control).get_combined_minimum_size().y
	var uncapped_bottom: float = panel.offset_top + panel.get_combined_minimum_size().y - scroll.custom_minimum_size.y + natural
	var card_top: float = _scene.get_viewport_rect().size.y - BattleUIManager.CTB_REST_TOP
	assert_gt(uncapped_bottom, card_top, "CONTROL: left to stand whole, the worst roster would end at %.0f, past the card at %.0f" % [uncapped_bottom, card_top])


func test_five_of_the_worst_end_above_the_turn_order_card_at_every_text_size() -> void:
	var report: Array = []
	for s in SettingsMenuScript.TEXT_SIZE_PRESETS:
		GameState.text_size_scale = float(s)
		await _open()
		await _show(_worst_roster())
		var enemy: Control = _scene.get_node("UI/EnemyStatusPanel")
		var log_panel: Control = _scene.get_node("UI/BattleLogStrip")
		var card_top: float = _scene.get_viewport_rect().size.y - BattleUIManager.CTB_REST_TOP
		var bottom: float = enemy.get_global_rect().end.y
		report.append("%sx bottom %.0f card %.0f log %s" % [str(s), bottom, card_top, str(log_panel.visible)])
		assert_lt(bottom, card_top, "at %sx five enemies end at %.0f, into the turn-order card at %.0f" % [str(s), bottom, card_top])
		assert_true(log_panel.visible, "at %sx the battle log lost its last line to the enemy list" % str(s))
		_scene.queue_free()
		_scene = null
		await get_tree().process_frame
	gut.p("five worst enemies: %s" % str(report))


func test_every_enemy_scrolls_into_view() -> void:
	await _open()
	await _show(_worst_roster())
	var ui = _scene._ui_manager
	var scroll: ScrollContainer = _scene.get_node("UI/EnemyStatusPanel/VBoxContainer/EnemyScroll")
	for i in ui._enemy_status_boxes.size():
		var box: Control = ui._enemy_status_boxes[i]
		scroll.ensure_control_visible(box)
		await get_tree().process_frame
		var view := scroll.get_global_rect()
		var r := box.get_global_rect()
		assert_true(r.position.y >= view.position.y - 0.5 and r.end.y <= view.end.y + 0.5,
			"enemy %d (%s) cannot be brought into the list's view: box %s, view %s" % [i, _scene.test_enemies[i].combatant_name, str(r), str(view)])


func test_health_still_shares_the_ap_line() -> void:
	await _open()
	await _show(_worst_roster())
	for b in _scene._ui_manager._enemy_status_boxes:
		assert_false((b.get_node("HP") as Control).visible, "the separate HP line stays folded away")
		assert_true((b.get_node("AP") as RichTextLabel).get_parsed_text().contains("·"), "health shares the AP line")


func test_a_short_pull_stands_at_its_natural_height() -> void:
	GameState.text_size_scale = 1.0
	await _open()
	var roster: Array[Combatant] = [_enemy("goblin"), _enemy("goblin")]
	await _show(roster)
	var scroll: ScrollContainer = _scene.get_node("UI/EnemyStatusPanel/VBoxContainer/EnemyScroll")
	var natural: float = (scroll.get_node("EnemyList") as Control).get_combined_minimum_size().y
	assert_gt(natural, 0.0, "CONTROL: the short pull built its boxes")
	assert_almost_eq(scroll.custom_minimum_size.y, natural, 0.5, "below the cap the list keeps its natural height; the cap bit early")
	assert_almost_eq(scroll.size.y, natural, 0.5, "and the list really is laid out at that height")
	assert_false(scroll.get_v_scroll_bar().visible, "a short pull shows no scrollbar")


func test_the_card_sits_where_the_cap_assumes() -> void:
	await _open()
	await _show(_worst_roster())
	var card: Control = _scene._ui_manager._ctb_panel
	assert_not_null(card, "CONTROL: the turn-order card was built")
	var vp_h: float = _scene.get_viewport_rect().size.y
	var enemies := (_scene.get_node("UI/EnemyStatusPanel") as Control).get_global_rect()
	assert_almost_eq(card.get_global_rect().position.y, enemies.end.y + _scene.LOG_PANEL_GAP, 1.0, "the turn-order card sits right under the enemy list")
	assert_lte(card.get_global_rect().end.y, vp_h + 0.5, "and the cap leaves it room on the screen")
