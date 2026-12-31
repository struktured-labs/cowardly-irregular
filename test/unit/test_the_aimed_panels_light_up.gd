extends GutTest

## struktured 2026-12-25: "when u select a monster as a target ... it should highlight the monster stat panel", or the hero's.
## And Left/Right flips a one-or-all spell between one target and everyone.

const CommandMenu := preload("res://src/battle/BattleCommandMenu.gd")
const UIManager := preload("res://src/battle/BattleUIManager.gd")


class FakeScene extends Node2D:
	var party_members: Array = []
	var test_enemies: Array = []
	var party_sprite_nodes: Array = []
	var enemy_sprite_nodes: Array = []
	var _ui_manager = null


var _was_tv: bool
var _was_lr: bool
var _scene: FakeScene
var _commands
var _seen: Array


func before_each() -> void:
	_was_tv = KeyLabel.tv_remote
	_was_lr = bool(GameState.left_right_confirm)
	KeyLabel.tv_remote = false
	GameState.left_right_confirm = false
	RealPads.fake_devices = {0: {"name": "Xbox Wireless Controller", "known": true}}
	MenuNav._h_axis_held = false
	_seen = []
	_scene = FakeScene.new()
	add_child_autofree(_scene)
	for i in 3:
		_scene.test_enemies.append(_body("Slime %d" % i))
		_scene.enemy_sprite_nodes.append(_spot(Vector2(200, 150 + i * 120)))
	for i in 2:
		_scene.party_members.append(_body("Hero %d" % i))
		_scene.party_sprite_nodes.append(_spot(Vector2(900, 150 + i * 120)))
	_commands = CommandMenu.new(_scene)


func after_each() -> void:
	RealPads.fake_devices = null
	KeyLabel.tv_remote = _was_tv
	GameState.left_right_confirm = _was_lr
	MenuNav._h_axis_held = false


func _body(who: String) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": who, "max_hp": 50, "max_mp": 10, "attack": 5, "defense": 5, "magic": 5, "speed": 5})
	add_child_autofree(c)
	return c


func _spot(at: Vector2) -> Node2D:
	var n := Node2D.new()
	n.position = at
	_scene.add_child(n)
	return n


func _targets(side: String = "enemy") -> Array:
	var rows: Array = [{"id": "ability_fire_all", "label": "All", "data": {"ability_id": "fire", "target_all": true, "target_type": side}}]
	for i in (_scene.test_enemies if side == "enemy" else _scene.party_members).size():
		rows.append({"id": "ability_fire_%d" % i, "label": "T%d" % i, "data": {"ability_id": "fire", "target_idx": i, "target_type": side, "target_pos": Vector2(200, 150 + i * 120)}})
	return rows


func _open(rows: Array) -> Win98Menu:
	var root := Win98Menu.new()
	root.is_root_menu = true
	root.battle_mode = true
	root.expand_left = true
	add_child_autofree(root)
	root.aim_of_row = _commands.aims_of
	root.targets_hovered.connect(func(aims): _seen.append(aims.map(func(a): return a["who"])))
	root.setup("Mage", [{"id": "spell", "label": "Fire", "submenu": rows}, {"id": "defer", "label": "Defer", "data": null}], Vector2(500, 300), "mage")
	root.set_max_queue_size(4)
	## The root's own build ends a frame later by closing any list, so the list opens after it.
	await wait_process_frames(3)
	if is_instance_valid(root._submenu_timer):
		root._submenu_timer.stop()
	root._open_submenu(0, root.menu_items[0])
	root.submenu.battle_mode = true
	root.submenu._can_accept_input = true
	await wait_process_frames(3)
	return root


func _press(m: Win98Menu, button: JoyButton) -> void:
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	ev.pressed = true
	m._input(ev)


func test_the_cursor_says_who_it_is_on_and_when_it_has_left() -> void:
	var root: Win98Menu = await _open(_targets())
	assert_eq(_seen.back(), [_scene.test_enemies[0]], "it opens on one target, not on everyone")
	_press(root.submenu, JOY_BUTTON_DPAD_DOWN)
	assert_eq(_seen.back(), [_scene.test_enemies[1]])
	_press(root.submenu, JOY_BUTTON_A)
	await wait_process_frames(3)
	assert_eq(_seen.back(), [], "Back lets go")


func test_choosing_lets_go_too() -> void:
	var root: Win98Menu = await _open(_targets())
	_press(root.submenu, JOY_BUTTON_B)
	await wait_process_frames(3)
	assert_eq(_seen.back(), [])


func test_left_or_right_flips_to_everyone_and_back_to_the_same_one() -> void:
	var root: Win98Menu = await _open(_targets())
	var list: Win98Menu = root.submenu
	_press(list, JOY_BUTTON_DPAD_DOWN)
	for button in [JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_LEFT]:
		_press(list, button)
		assert_eq(_seen.back(), _scene.test_enemies, "everyone")
		_press(list, button)
		assert_eq(_seen.back(), [_scene.test_enemies[1]], "the one it was on")


## "Everyone at once: 60% strength" stood half over "Fire magic damage to one enemy" (first picture, 2026-12-26).
func test_one_description_at_a_time() -> void:
	var rows := _targets()
	rows[0]["tooltip"] = "Everyone at once"
	var root: Win98Menu = await _open(rows)
	root.menu_items[0]["tooltip"] = "Fire magic"
	root._update_tooltip()
	var list: Win98Menu = root.submenu
	assert_true(root._tooltip_label.visible, "PRECONDITION: on one target the spell's own line shows")
	_press(list, JOY_BUTTON_DPAD_RIGHT)
	assert_true(list._tooltip_label.visible)
	assert_false(root._tooltip_label.visible, "only the one for everyone")
	_press(list, JOY_BUTTON_DPAD_RIGHT)
	assert_true(root._tooltip_label.visible, "and the spell's comes back")


func test_everyone_is_the_living() -> void:
	_scene.test_enemies[1].is_alive = false
	var root: Win98Menu = await _open(_targets())
	_press(root.submenu, JOY_BUTTON_DPAD_RIGHT)
	assert_eq(_seen.back(), [_scene.test_enemies[0], _scene.test_enemies[2]])


func test_every_target_gets_its_own_frame_on_the_field() -> void:
	var root: Win98Menu = await _open(_targets())
	var list: Win98Menu = root.submenu
	_press(list, JOY_BUTTON_DPAD_RIGHT)
	await wait_process_frames(2)
	var frames: Array = [list._target_highlight.position]
	for c in list._target_highlight.get_children():
		if c.get_child_count() > 0:
			frames.append(list._target_highlight.position + c.position)
			assert_true(c.visible)
	assert_true(list._target_highlight.visible)
	assert_eq(frames.size(), 3)
	for i in range(1, frames.size()):
		assert_eq(frames[i] - frames[0], Vector2(0, i * 120), "it stands as far from the first as its target does")


func test_flipping_leaves_other_uses_of_left_and_right_alone() -> void:
	GameState.left_right_confirm = true
	var root: Win98Menu = await _open(_targets())
	assert_false(root.submenu._can_flip(), "Left/Right Confirm owns them")
	GameState.left_right_confirm = false
	assert_true(root.submenu._can_flip(), "CONTROL")
	RealPads.fake_devices = {}
	KeyLabel.tv_remote = true
	assert_false(root.submenu._can_flip(), "a remote's Right is Advance; it has the row")
	KeyLabel.tv_remote = false
	root.submenu.menu_items.remove_at(0)
	assert_false(root.submenu._can_flip(), "no row for everyone, nothing to flip")


func test_the_rows_that_pick_nobody_or_need_no_list() -> void:
	assert_eq(_commands.aims_of({"id": "defer", "data": null}), [])
	assert_eq(_commands.aims_of({"id": "attack_1", "data": {"action": "attack", "target_idx": 1}}).map(func(a): return a["who"]), [_scene.test_enemies[1]])
	assert_eq(_commands.aims_of({"id": "raise", "data": {"ability_id": "raise", "target_idx": 1, "target_type": "dead_ally"}}).map(func(a): return a["who"]), [_scene.party_members[1]])
	assert_eq(_commands.aims_of({"id": "ability_firaga", "data": {"ability_id": "firaga"}}).size(), 3, "a spell that always hits everyone lights everyone")


func test_items_without_a_picker_light_the_living_recipients() -> void:
	_scene.test_enemies[1].is_alive = false
	_scene.party_members[0].is_alive = false
	var potion: Array = _commands.aims_of({"data": {"item_id": "mega_potion"}})
	var wind: Array = _commands.aims_of({"data": {"item_id": "arctic_wind"}})
	assert_eq(potion.map(func(a): return a["who"]), [_scene.party_members[1]])
	assert_eq(wind.map(func(a): return a["who"]), [_scene.test_enemies[0], _scene.test_enemies[2]])


func test_channel_lights_only_the_acting_hero() -> void:
	var saved := BattleManager.current_combatant
	BattleManager.current_combatant = _scene.party_members[1]
	var row := {"data": {"ability_id": "channel"}}
	var aims: Array = _commands.aims_of(row)
	BattleManager.current_combatant = _scene.test_enemies[0]
	var missing: Array = _commands.aims_of(row)
	BattleManager.current_combatant = saved
	assert_eq(aims.map(func(a): return a["who"]), [_scene.party_members[1]])
	assert_eq(missing, [])


## At 200% it stood in the top corner, on "AP: +0" (cowir-main's look at the pictures, 2026-12-26).
func test_the_arrowhead_keeps_off_the_first_line() -> void:
	## A foe's panel at 100, 150 and 200%, read off the pictures. The first line's height is its font's.
	for row in [[Vector2(185, 60), 1.0], [Vector2(185, 120), 1.5], [Vector2(185, 150), 2.0]]:
		var box: Vector2 = row[0]
		var h: float = minf(8.0 * row[1], box.y / 3.0)
		for p in UIManager._aim_arrow(box, h):
			assert_between(p.x, box.x - h, box.x, "at the right edge")
			assert_gt(p.y, 18.0 * row[1], "under the first line of a %s panel" % box)
			assert_lt(p.y, box.y, "and inside it")
	for box in [Vector2(185, 100), Vector2(270, 94)]:
		for p in UIManager._aim_arrow(box, 16.0, true):
			assert_lt(p.x, -5.0, "a hero's stands outside the panel, where no bar is drawn over it")
			assert_between(p.y, 0.0, box.y, "beside its own hero")


func test_a_tall_scanned_target_keeps_its_arrow_in_the_enemy_list() -> void:
	var report := Vector2(185, 510)
	var view := 180.0
	assert_gt(report.y * 0.6, view, "control: the usual anchor would be clipped")
	for point in UIManager._aim_arrow(report, 16.0, false, view):
		assert_between(point.y, 36.0, view, "below the name and above turn order")
	assert_eq(UIManager._aim_arrow(report, 16.0, true, view), UIManager._aim_arrow(report, 16.0, true))


## The panel itself, read back from what it drew.
func test_only_the_aimed_panel_is_drawn_on() -> void:
	var ui = UIManager.new(_scene)
	var boxes: Array = []
	for e in _scene.test_enemies:
		var box: Control = VBoxContainer.new()
		box.size = Vector2(200, 60)
		add_child_autofree(box)
		box.draw.connect(func(): boxes.append([e, ui._draw_aim(box, e)]))
		ui._enemy_status_boxes.append(box)
	await wait_process_frames(2)
	boxes.clear()
	ui.mark_targets([_scene.test_enemies[1]])
	await wait_process_frames(2)
	assert_eq(boxes.size(), 3, "each panel is redrawn")
	assert_eq(boxes.filter(func(b): return b[1]).map(func(b): return b[0]), [_scene.test_enemies[1]])
	boxes.clear()
	ui.mark_targets([])
	await wait_process_frames(2)
	assert_eq(boxes.filter(func(b): return b[1]), [], "and let go")


func test_popup_focus_uses_the_living_subset_and_clears_on_invalid_focus() -> void:
	var battle := preload("res://src/battle/BattleScene.gd").new()
	battle._ui_manager = UIManager.new(battle)
	battle.is_selecting_target = true
	var targets: Array[Combatant] = [_scene.test_enemies[1], _scene.test_enemies[2]]
	battle._preview_popup_target(0, targets)
	assert_eq(battle._ui_manager._aimed_at, [targets[0]])
	battle._preview_popup_target(1, targets)
	assert_eq(battle._ui_manager._aimed_at, [targets[1]])
	battle._preview_popup_target(-1, targets)
	assert_eq(battle._ui_manager._aimed_at, [])
	battle.free()
