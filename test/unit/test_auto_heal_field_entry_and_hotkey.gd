extends GutTest

## #525 Auto-Heal, the two ways a player reaches it: the field menu's "Auto-Heal" row and the overworld
## H hotkey (GameLoop._input). The planner's arithmetic lives in test_auto_heal_plans_the_cheapest_top_off;
## this file drives the real entry points with a real party and checks what the player sees change.

var _gl


func after_each() -> void:
	_gl = null


func _pc(cname: String, job: String, hp: int, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": job}
	add_child_autofree(c)
	c.current_hp = hp
	c.current_mp = mp
	return c


## A cleric who knows Cure and a fighter missing exactly one Cure's worth (read from the live formula,
## so no balance number is pinned here). Returns [cleric, fighter, one_cure_hp, cure_cost].
func _party() -> Array:
	var cleric := _pc("Cleric", "cleric", 1000, 60)
	cleric.learned_abilities.append("cure")
	var fighter := _pc("Fighter", "fighter", 1000, 0)
	var one := int(fighter.heal_preview(BattleManager.heal_cast_amount(cleric, JobSystem.get_ability("cure"))))
	assert_gt(one, 0, "PRECONDITION: Cure heals something")
	fighter.current_hp = fighter.max_hp - one
	var cost := int(JobSystem.get_ability_mp_cost(cleric, "cure"))
	assert_gt(cost, 0, "PRECONDITION: Cure costs MP, or the MP arm proves nothing")
	return [cleric, fighter, one, cost]


func _card_value(menu, idx: int, bar: String) -> Label:
	var card = menu._party_panels[idx]
	var b = card.get_node_or_null(bar)
	return b.get_node_or_null("Value") if b != null else null


# ------------------------------------------------------------ the field menu row

func test_the_menu_row_heals_spends_the_real_cost_and_refreshes_the_cards() -> void:
	var p := _party()
	var cleric: Combatant = p[0]
	var fighter: Combatant = p[1]
	var cost: int = p[3]
	var menu = load("res://src/ui/OverworldMenu.gd").new()
	add_child_autofree(menu)
	menu.setup([cleric, fighter])
	for i in 3:
		await get_tree().process_frame
	assert_eq(menu._party_panels.size(), 2, "PRECONDITION: one card per member")
	var hp_lbl: Label = _card_value(menu, 1, "HPBar")
	var mp_lbl: Label = _card_value(menu, 0, "MPBar")
	assert_not_null(hp_lbl, "PRECONDITION: the fighter's card has an HP readout")
	assert_not_null(mp_lbl, "PRECONDITION: the cleric's card has an MP readout")
	assert_eq(hp_lbl.text, "%d/%d" % [fighter.current_hp, fighter.max_hp], "CONTROL: the card shows the hurt HP first")
	assert_ne(fighter.current_hp, fighter.max_hp, "CONTROL: the fighter starts hurt")

	menu._handle_menu_action("auto_heal")

	assert_eq(fighter.current_hp, fighter.max_hp, "the row topped the fighter off")
	assert_eq(cleric.current_mp, 60 - cost, "MP dropped by exactly Cure's real cost")
	assert_eq(hp_lbl.text, "%d/%d" % [fighter.max_hp, fighter.max_hp], "the fighter's card refreshed in place")
	assert_eq(mp_lbl.text, "%d/%d" % [60 - cost, cleric.max_mp], "the cleric's card shows the MP spent")


func test_the_menu_row_writes_its_result_into_the_info_block_not_a_toast() -> void:
	var p := _party()
	var menu = load("res://src/ui/OverworldMenu.gd").new()
	add_child_autofree(menu)
	menu.setup([p[0], p[1]])
	for i in 3:
		await get_tree().process_frame
	var box: Control = menu._readout_box
	assert_not_null(box, "PRECONDITION: the menu built a readout box")
	assert_false(box.visible, "CONTROL: hidden before the row fires")
	var kids_before: int = menu.get_child_count()
	menu._handle_menu_action("auto_heal")
	assert_true(box.visible, "the readout shows after the row fires")
	var lbl := box.get_node("Lines") as Label
	assert_string_contains(lbl.text, "MP spent")
	assert_string_contains(lbl.text, "Fighter")
	assert_eq(menu.get_child_count(), kids_before, "and no toast node was added over the menu rows")
	var panel_rect := Rect2(Vector2.ZERO, box.get_parent().size)
	assert_true(panel_rect.encloses(Rect2(box.position, box.size)), "the readout stays inside the menu panel")
	menu.selected_index = 0
	menu._update_selection()
	assert_false(box.visible, "moving the cursor off the Auto-Heal row clears it")


func test_a_refusal_also_reads_in_the_info_block() -> void:
	var cleric := _pc("Cleric", "cleric", 1000, 60)
	var menu = load("res://src/ui/OverworldMenu.gd").new()
	add_child_autofree(menu)
	menu.setup([cleric])
	for i in 3:
		await get_tree().process_frame
	menu._handle_menu_action("auto_heal")
	assert_true(menu._readout_box.visible)
	assert_string_contains((menu._readout_box.get_node("Lines") as Label).text, "full HP")


# ------------------------------------------------------------ the overworld hotkey

func _make_gl(members: Array) -> void:
	_gl = load("res://src/GameLoop.gd").new()
	add_child_autofree(_gl)
	var explore := Node.new()
	add_child_autofree(explore)
	_gl._exploration_scene = explore
	_gl._current_map_id = "overworld"
	_gl.current_state = _gl.LoopState.EXPLORATION
	for i in 3:
		await get_tree().process_frame
	_gl.party.clear()
	for m in members:
		_gl.party.append(m)
	assert_false(InputLockManager.is_locked(), "PRECONDITION: no input lock leaked in")
	assert_false(_gl._transition_in_progress, "PRECONDITION: no transition in flight")


func _press_h() -> void:
	var e := InputEventKey.new()
	e.keycode = KEY_H
	e.pressed = true
	assert_true(e.is_action_pressed("field_auto_heal"), "PRECONDITION: H is the field_auto_heal action")
	_gl._input(e)


## CONTROL: in the field with nothing up, H heals — so the refusals below are the gate, not a dead handler.
func test_control_h_in_the_field_heals_the_party() -> void:
	var p := _party()
	await _make_gl([p[0], p[1]])
	_press_h()
	assert_eq((p[1] as Combatant).current_hp, (p[1] as Combatant).max_hp, "CONTROL: H in the field heals")
	assert_eq((p[0] as Combatant).current_mp, 60 - int(p[3]), "CONTROL: and spends the real cost")


func test_h_in_battle_does_nothing() -> void:
	var p := _party()
	await _make_gl([p[0], p[1]])
	_gl.current_state = _gl.LoopState.BATTLE
	var hp_before := (p[1] as Combatant).current_hp
	_press_h()
	assert_eq((p[1] as Combatant).current_hp, hp_before, "H in battle must not heal")
	assert_eq((p[0] as Combatant).current_mp, 60, "H in battle must not spend MP")


func test_h_with_the_overworld_menu_open_does_nothing() -> void:
	var p := _party()
	await _make_gl([p[0], p[1]])
	_gl._open_overworld_menu()
	for i in 3:
		await get_tree().process_frame
	assert_true(_gl._overworld_menu != null and is_instance_valid(_gl._overworld_menu), "PRECONDITION: the field menu is open")
	var hp_before := (p[1] as Combatant).current_hp
	_press_h()
	assert_eq((p[1] as Combatant).current_hp, hp_before, "H over the open field menu must not heal")
	assert_eq((p[0] as Combatant).current_mp, 60, "H over the open field menu must not spend MP")


## The other gates on H: an input lock (dialogue, cutscene), a map transition, the party-chat menu. Each would
## otherwise heal and spend MP behind whatever holds the screen.
func _assert_h_refused(why: String, p: Array) -> void:
	var hp_before := (p[1] as Combatant).current_hp
	_press_h()
	assert_eq((p[1] as Combatant).current_hp, hp_before, "H %s must not heal" % why)
	assert_eq((p[0] as Combatant).current_mp, 60, "H %s must not spend MP" % why)


func test_h_during_an_input_lock_does_nothing() -> void:
	var p := _party()
	await _make_gl([p[0], p[1]])
	InputLockManager.push_lock("test_auto_heal_dialogue")
	assert_true(InputLockManager.is_locked(), "PRECONDITION: the lock took")
	_assert_h_refused("under a dialogue lock", p)
	InputLockManager.pop_lock("test_auto_heal_dialogue")
	assert_false(InputLockManager.is_locked(), "the lock is released for later tests")


func test_h_mid_transition_does_nothing() -> void:
	var p := _party()
	await _make_gl([p[0], p[1]])
	_gl._transition_in_progress = true
	_assert_h_refused("mid-transition", p)
	_gl._transition_in_progress = false


func test_h_with_party_chat_open_does_nothing() -> void:
	var p := _party()
	await _make_gl([p[0], p[1]])
	var chat := Control.new()
	add_child_autofree(chat)
	_gl._party_chat_menu = chat
	_assert_h_refused("over the party-chat menu", p)
	_gl._party_chat_menu = null


func _auto_row(menu) -> Dictionary:
	for o in menu._menu_options:
		if str(o.get("id", "")) == "auto_heal":
			return o
	return {}


func _auto_label(menu) -> Label:
	for i in menu._menu_options.size():
		if str(menu._menu_options[i].get("id", "")) == "auto_heal":
			return menu._menu_labels[i].get_node("Label") as Label
	return null


func test_the_row_is_greyed_when_everyone_is_fine() -> void:
	var cleric := _pc("Cleric", "cleric", 1000, 60)
	cleric.learned_abilities.append("cure")
	var menu = load("res://src/ui/OverworldMenu.gd").new()
	add_child_autofree(menu)
	menu.setup([cleric, _pc("Fighter", "fighter", 1000, 0)])
	for i in 3:
		await get_tree().process_frame
	var row := _auto_row(menu)
	assert_false(bool(row.get("enabled", true)), "full party greys the Auto-Heal row")
	var label := _auto_label(menu)
	assert_not_null(label, "PRECONDITION: the row has a label")
	assert_eq(label.get_theme_color("font_color"), menu.DISABLED_COLOR, "the label uses the same disabled grey as other rows")


func test_the_row_is_greyed_when_hurt_but_only_elixirs_remain() -> void:
	var cleric := _pc("Cleric", "cleric", 1000, 0)
	cleric.learned_abilities.append("cure")
	var fighter := _pc("Fighter", "fighter", 500, 0)
	cleric.inventory["elixir"] = 2
	var menu = load("res://src/ui/OverworldMenu.gd").new()
	add_child_autofree(menu)
	menu.setup([cleric, fighter])
	for i in 3:
		await get_tree().process_frame
	assert_false(bool(_auto_row(menu).get("enabled", true)), "elixirs must not light the row")
	assert_eq(_auto_label(menu).get_theme_color("font_color"), menu.DISABLED_COLOR)


func test_the_row_is_live_when_a_healer_can_help_and_greys_after_the_top_off() -> void:
	var p := _party()
	var menu = load("res://src/ui/OverworldMenu.gd").new()
	add_child_autofree(menu)
	menu.setup([p[0], p[1]])
	for i in 3:
		await get_tree().process_frame
	assert_true(bool(_auto_row(menu).get("enabled", false)), "a hurt party with MP lights the row")
	assert_eq(_auto_label(menu).get_theme_color("font_color"), menu.TEXT_COLOR)
	menu._handle_menu_action("auto_heal")
	assert_false(bool(_auto_row(menu).get("enabled", true)), "after a full top-off the row greys in place")
	assert_eq(_auto_label(menu).get_theme_color("font_color"), menu.DISABLED_COLOR)


func test_pressing_the_greyed_row_plays_the_soft_idle_sound() -> void:
	SoundManager._sfx_cooldowns.clear()
	var cleric := _pc("Cleric", "cleric", 1000, 60)
	cleric.learned_abilities.append("cure")
	var menu = load("res://src/ui/OverworldMenu.gd").new()
	add_child_autofree(menu)
	menu.setup([cleric, _pc("Fighter", "fighter", 1000, 0)])
	for i in 3:
		await get_tree().process_frame
	assert_false(bool(_auto_row(menu).get("enabled", true)), "PRECONDITION: the row is greyed")
	menu._handle_menu_action("auto_heal")
	assert_true(SoundManager._sfx_cooldowns.has("menu_cancel"), "greyed press plays the soft nothing-to-do cue")
	assert_false(SoundManager._sfx_cooldowns.has("ability_heal"))
	assert_false(SoundManager._sfx_cooldowns.has("menu_error"))


func test_h_when_nothing_can_be_done_plays_the_soft_idle_sound() -> void:
	SoundManager._sfx_cooldowns.clear()
	var cleric := _pc("Cleric", "cleric", 1000, 60)
	cleric.learned_abilities.append("cure")
	await _make_gl([cleric, _pc("Fighter", "fighter", 1000, 0)])
	_press_h()
	assert_true(SoundManager._sfx_cooldowns.has("menu_cancel"), "H on a full party plays the soft nothing-to-do cue")
	assert_false(SoundManager._sfx_cooldowns.has("ability_heal"))
	assert_false(SoundManager._sfx_cooldowns.has("menu_error"))
