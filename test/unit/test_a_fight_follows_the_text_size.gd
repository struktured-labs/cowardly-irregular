extends GutTest

## A phone turned, or a pad plugged in, in the middle of a fight changed the text's size, and the party, the enemies, the turn
## order and the open menu kept the old one until the next fight (read 2026-12-24).

const BattleState := preload("res://test/unit/helpers/battle_state.gd")
const SoundState := preload("res://test/unit/helpers/sound_state.gd")
const Fixture := preload("res://test/unit/helpers/battle_scene_fixture.gd")

var _scene: Node
var _size: float
var _guard: RefCounted


func before_all() -> void:
	_guard = BattleState.new()
	_guard.snapshot()


func after_all() -> void:
	_guard.restore()
	SoundState.restore()


func _fighter(cname: String, job: String) -> Combatant:
	var c := Combatant.new()
	add_child_autofree(c)
	c.combatant_name = cname
	c.max_hp = 50
	c.current_hp = 50
	c.job = JobSystem.get_job(job) if job != "" else {}
	return c


func before_each() -> void:
	_size = GameState.text_size_scale
	GameState.set_text_size_scale(1.0)
	_scene = Fixture.build()
	add_child_autofree(_scene)
	await get_tree().process_frame
	_scene.party_members.assign([_fighter("Ari", "fighter"), _fighter("Bo", "cleric")])
	_scene.test_enemies.assign([_fighter("Slime", "")])
	var party: Array[Combatant] = []
	party.assign(_scene.party_members)
	BattleManager.player_party = party
	for i in party.size():
		var sprite := AnimatedSprite2D.new()
		sprite.position = Vector2(900, 200 + 120 * i)
		_scene.add_child(sprite)
		_scene.party_sprite_nodes.append(sprite)
	_scene._ui_manager.update_ui()
	_scene._ui_manager.update_turn_info()


func after_each() -> void:
	GameState.set_text_size_scale(_size)


func _px(boxes: Array, label: String, key: StringName) -> int:
	return (boxes[0].find_child(label, true, false) as Control).get_theme_font_size(key)


func test_the_panels_are_built_again_at_the_new_size() -> void:
	var ui = _scene._ui_manager
	assert_eq(ui._party_status_boxes.size(), 2, "PRECONDITION: the party is on the panel")
	assert_eq(ui._enemy_status_boxes.size(), 1, "PRECONDITION: and the enemy")
	var enemy_before := _px(ui._enemy_status_boxes, "Name", &"normal_font_size")
	var old_box = ui._party_status_boxes[0]
	GameState.set_text_size_scale(2.0)
	assert_eq(ui._party_status_boxes.size(), 2)
	assert_eq(ui._enemy_status_boxes.size(), 1)
	assert_ne(ui._party_status_boxes[0], old_box, "the party's boxes are new ones")
	assert_eq(_px(ui._enemy_status_boxes, "Name", &"normal_font_size"), enemy_before * 2)
	GameState.set_text_size_scale(1.0)
	assert_eq(_px(ui._enemy_status_boxes, "Name", &"normal_font_size"), enemy_before, "and back")


func _menu() -> Node:
	return _scene.active_win98_menu if is_instance_valid(_scene.active_win98_menu) else null


func test_an_open_menu_follows_but_a_held_queue_is_kept() -> void:
	BattleManager.current_combatant = _scene.party_members[0]
	_scene._show_win98_command_menu(_scene.party_members[0])
	var first := _menu()
	assert_not_null(first, "PRECONDITION: the command menu is open")
	if first == null:
		return
	GameState.set_text_size_scale(1.5)
	var second := _menu()
	assert_not_null(second)
	assert_ne(second, first, "nothing queued: the menu is built again")
	second._queued_actions.append({"id": "attack_0", "data": {"action": "attack", "target_idx": 0}, "label": "Attack"})
	GameState.set_text_size_scale(2.0)
	assert_eq(_menu(), second, "a queue held: the player's work stays")
	assert_eq(second.get_queue_count(), 1)


func test_a_finished_fight_is_left_alone() -> void:
	var ui = _scene._ui_manager
	var box = ui._party_status_boxes[0]
	_scene._battle_ended = true
	GameState.set_text_size_scale(2.0)
	assert_eq(ui._party_status_boxes[0], box)


## cowir-battle: the phone may turn while the list of targets is open, with its box on a fighter and the chain dimmed.
func test_an_open_target_list_leaves_nothing_behind() -> void:
	BattleManager.current_combatant = _scene.party_members[0]
	_scene._show_win98_command_menu(_scene.party_members[0])
	var first := _menu()
	assert_not_null(first, "PRECONDITION: the command menu is open")
	if first == null:
		return
	var row := -1
	for i in first.menu_items.size():
		if str(first.menu_items[i].get("id", "")) == "attack_menu":
			row = i
	assert_gt(row, -1, "PRECONDITION: Attack is on it")
	if row == -1:
		return
	for i in 6:
		await get_tree().process_frame  # the menu settles, as it has by the time a player presses
	first.selected_index = row
	first._do_open_submenu(row, first.menu_items[row])
	await get_tree().process_frame
	assert_true(is_instance_valid(first.submenu), "PRECONDITION: the target list is open")
	GameState.set_text_size_scale(1.5)
	for i in 3:
		await get_tree().process_frame
	var left: Array = get_tree().get_nodes_in_group("win98_menus").filter(func(m): return _scene.is_ancestor_of(m) and not m.is_queued_for_deletion())
	assert_eq(left, [_menu()], "only the new command menu is on the screen")
	assert_false(_menu().has_meta("pre_dim_alpha"), "and it is not dimmed")
	assert_false(_menu()._target_highlight != null and is_instance_valid(_menu()._target_highlight) and _menu()._target_highlight.visible, "no box on a fighter")
