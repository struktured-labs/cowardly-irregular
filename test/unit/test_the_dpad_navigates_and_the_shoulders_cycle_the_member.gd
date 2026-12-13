extends GutTest

## struktured 2026-11-29, playing: "in the menu on the overworld- I think left/right on dpad need to go
## back to just left right on menus instead of cycling the characters instead just let L/R cycle
## characters in every screen (or L2+ R2). I know L and R cycle who is visible in overworld buts a waste"
##
## Before: OverworldMenu's d-pad ←→ cycled the selected party card and L/R cycled the overworld LEADER;
## Status/Jobs/Abilities had no member cycle at all (Abilities spent L/R on paging).
## After: d-pad ←→ moves between the menu's row columns; L/R step the member on the overworld menu,
## Party, Equipment (already did), Jobs (slot screen), Status and Abilities (triggers; its buttons page, 2026-11-30).
## The leader is set by Confirm on the Party screen.

const OverworldScript = preload("res://src/ui/OverworldMenu.gd")
const PartyScript = preload("res://src/ui/PartyStatusScreen.gd")
const StatusScript = preload("res://src/ui/StatusMenu.gd")
const JobScript = preload("res://src/ui/JobMenu.gd")
const AbilitiesScript = preload("res://src/ui/AbilitiesMenu.gd")

var _saved_leader: int = 0


func before_each() -> void:
	_saved_leader = int(GameState.party_leader_index)
	GameState.party_leader_index = 0


func after_each() -> void:
	GameState.party_leader_index = _saved_leader
	for a in ["battle_defer", "battle_advance", "ui_left", "ui_right"]:
		Input.action_release(a)


func _bound_button(action: String) -> int:
	for e in InputMap.action_get_events(action):
		if e is InputEventJoypadButton:
			return (e as InputEventJoypadButton).button_index
	return -1


func _button(action: String) -> InputEventJoypadButton:
	var ev := InputEventJoypadButton.new()
	ev.button_index = _bound_button(action)
	ev.pressed = true
	return ev


func _release(action: String) -> InputEventJoypadButton:
	var ev := _button(action)
	ev.pressed = false
	return ev


func _party(n: int) -> Array:
	var out: Array = []
	for i in n:
		var c := Combatant.new()
		c.combatant_name = "Member%d" % i
		add_child_autofree(c)
		out.append(c)
	return out


func _overworld(cols: int, per_col: int) -> Node:
	var m = OverworldScript.new()
	add_child_autofree(m)
	m.visible = true
	m.modulate.a = 1.0
	m._submenu_open = false
	m.party = _party(4)
	m._menu_options = []
	for id in ["items", "equipment", "jobs", "status", "save"]:
		m._menu_options.append({"id": id, "label": id, "enabled": true})
	m._menu_cols = cols
	m._menu_per_col = per_col
	m.selected_index = 0
	m.selected_character = 0
	return m


func test_preconditions_the_pad_binds_what_the_arms_press() -> void:
	for a in ["ui_left", "ui_right", "battle_defer", "battle_advance"]:
		assert_gt(_bound_button(a), -1, "PRECONDITION: %s must bind a joypad button" % a)


# ------------------------------------------------------------------ overworld menu

func test_dpad_right_no_longer_cycles_the_character() -> void:
	var m := _overworld(1, 5)
	m._input(_button("ui_right"))
	m._input(_button("ui_left"))
	assert_eq(m.selected_character, 0, "d-pad ←→ must not cycle the party card any more")
	assert_eq(m.selected_index, 0, "one column: there is nowhere left/right to go")


func test_dpad_left_right_walk_the_row_columns() -> void:
	var m := _overworld(2, 3)  # rows 0,1,2 | 3,4
	m._input(_button("ui_right"))
	assert_eq(m.selected_index, 3, "right moves to the same row of the next column")
	m._input(_button("ui_left"))
	assert_eq(m.selected_index, 0, "left moves back")
	m.selected_index = 2
	m._input(_button("ui_right"))
	assert_eq(m.selected_index, 4, "right from a row the short last column lacks lands on its bottom row")
	m._input(_button("ui_right"))
	assert_eq(m.selected_index, 4, "right off the last column holds still")
	assert_eq(m.selected_character, 0, "and none of it touched the character")


func test_column_step_is_column_major() -> void:
	assert_eq(OverworldScript.column_step(1, 1, 7, 3, 3), 4, "middle column, same row")
	assert_eq(OverworldScript.column_step(5, 1, 7, 3, 3), 6, "last column is short: bottom row")
	assert_eq(OverworldScript.column_step(6, -1, 7, 3, 3), 3, "left from the last column")
	assert_eq(OverworldScript.column_step(0, -1, 7, 3, 3), 0, "left off the first column holds")
	assert_eq(OverworldScript.column_step(2, 1, 5, 1, 5), 2, "one column: no move")


func test_the_shoulders_cycle_the_character_not_the_leader() -> void:
	var m := _overworld(1, 5)
	m._input(_button("battle_advance"))
	assert_eq(m.selected_character, 1, "R steps to the next member")
	m._input(_button("battle_defer"))
	m._input(_button("battle_defer"))
	assert_eq(m.selected_character, 3, "L steps back and wraps")
	assert_eq(int(GameState.party_leader_index), 0, "the overworld leader is no longer the shoulders' job")


func test_the_footer_names_the_shoulders_for_character_not_leader() -> void:
	var m := _overworld(1, 5)
	var t: String = m._footer_text()
	assert_true(t.contains(": Character"), "footer: '%s'" % t)
	assert_false(t.contains("Leader"), "footer must not advertise L/R as leader: '%s'" % t)
	assert_false(t.contains("←→"), "one column: ←→ does nothing, so it is not named: '%s'" % t)
	m._menu_cols = 2
	assert_true(m._footer_text().contains("↑↓←→: Select"), "two columns: ←→ is named")


func test_the_party_screen_choice_sets_the_leader() -> void:
	var m := _overworld(1, 5)
	watch_signals(m)
	m._set_leader(2)
	assert_eq(int(GameState.party_leader_index), 2, "Party → Confirm is the leader path now")
	assert_signal_emitted_with_parameters(m, "party_leader_changed", [2])


# ------------------------------------------------------------------ party screen

func _party_screen() -> Node:
	var s = PartyScript.new()
	add_child_autofree(s)
	s.setup(_party(3), 0)
	s.focused_index = 0
	return s


func test_party_screen_dpad_still_moves_and_clamps() -> void:
	var s := _party_screen()
	s._input(_button("ui_right"))
	assert_eq(s.focused_index, 1, "the cards sit in a row: d-pad right is real left/right navigation")
	s.focused_index = 0
	s._input(_button("ui_left"))
	assert_eq(s.focused_index, 0, "…and clamps at the row's end")


func test_party_screen_shoulders_wrap_the_member() -> void:
	var s := _party_screen()
	s._input(_button("battle_defer"))
	assert_eq(s.focused_index, 2, "L from the first member wraps to the last")
	s._input(_release("battle_defer"))
	s._input(_button("battle_advance"))
	assert_eq(s.focused_index, 0, "R wraps forward")


func test_party_screen_confirm_chooses_the_leader() -> void:
	var s := _party_screen()
	watch_signals(s)
	s.focused_index = 1
	s._choose_leader()
	assert_signal_emitted_with_parameters(s, "leader_chosen", [1])
	assert_eq(s.leader_index, 1)


# ------------------------------------------------------------------ submenus

func test_status_shoulders_cycle_the_member() -> void:
	var p := _party(3)
	var s = StatusScript.new()
	add_child_autofree(s)
	s.setup(p[0], p)
	s._input(_button("battle_advance"))
	assert_eq(s.character, p[1], "R on Status shows the next member")


func test_jobs_slot_screen_shoulders_cycle_the_member() -> void:
	var p := _party(3)
	var j = JobScript.new()
	add_child_autofree(j)
	j.setup(p[0], p)
	j._input(_button("battle_defer"))
	assert_eq(j.character, p[2], "L on the Jobs slot screen wraps to the previous member")


func test_abilities_triggers_cycle_the_member_and_the_buttons_page() -> void:
	## struktured 2026-11-30 reversed this screen's split: L2/R2 switch the member on every member screen; L1/R1 page a list.
	var p := _party(3)
	var a = AbilitiesScript.new()
	add_child_autofree(a)
	a.setup(p[0], p)
	a._input(_button("battle_advance"))
	assert_eq(a.character, p[0], "the R BUTTON pages Abilities; it does not step the member")
	var pull := InputEventJoypadMotion.new()
	pull.axis = JOY_AXIS_TRIGGER_RIGHT
	pull.axis_value = 1.0
	assert_true(pull.is_action_pressed("battle_advance"), "PRECONDITION: R2 binds battle_advance")
	a._input(pull)
	assert_eq(a.character, p[1], "the R2 TRIGGER steps the member")
	var back := InputEventJoypadMotion.new()
	back.axis = JOY_AXIS_TRIGGER_RIGHT
	back.axis_value = 0.0
	a._input(back)
