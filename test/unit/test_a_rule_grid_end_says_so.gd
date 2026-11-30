extends GutTest

## In both rule grids, Up on the first rule, Down on the last, Right on the last column (and, in the autogrind grid, Left on the first) moved nothing and still played menu_move.
## Each now plays menu_error through MenuPaging.play_step_cue and leaves the cursor; a real step still clicks. Read through cooldown stamps, whose CONTROL is the first arm.

const AB_EDITOR := "res://src/ui/autobattle/AutobattleGridEditor.gd"
const AG_EDITOR := "res://src/ui/autogrind/AutogrindGridEditor.gd"
const ABProfiles := preload("res://test/unit/helpers/autobattle_profiles.gd")
const AutogrindState := preload("res://test/unit/helpers/autogrind_state.gd")
const SfxState := preload("res://test/unit/helpers/sfx_state.gd")

const AB_RULES := [
	{"conditions": [{"type": "hp_percent", "op": "<", "value": 50}], "actions": [{"type": "attack", "target": "lowest_hp_enemy"}], "enabled": true},
	{"conditions": [{"type": "always"}], "actions": [{"type": "attack", "target": "lowest_hp_enemy"}], "enabled": true},
	{"conditions": [{"type": "always"}], "actions": [{"type": "defer"}], "enabled": true},
]
const AG_ACT := {"type": "switch_profile", "character_id": "hero", "profile_index": 0}
const AG_COND := {"type": "party_hp_avg", "op": "<", "value": 50}

var _ab_profiles_entry: Dictionary = {}
var _ag: Dictionary = {}
var _saved_persist := false


func before_all() -> void:
	_ab_profiles_entry = ABProfiles.snapshot(get_tree().root.get_node_or_null("AutobattleSystem"))


func after_all() -> void:
	ABProfiles.restore(get_tree().root.get_node_or_null("AutobattleSystem"), _ab_profiles_entry)


func before_each() -> void:
	_saved_persist = AutobattleSystem._test_disable_persistence
	AutobattleSystem._test_disable_persistence = true
	_ag = AutogrindState.snapshot()
	AutogrindSystem._test_disable_persistence = true
	SoundManager._sfx_cooldowns.clear()


func after_each() -> void:
	AutobattleSystem._test_disable_persistence = _saved_persist
	AutogrindState.restore(_ag)
	SoundManager._sfx_cooldowns.clear()
	SoundManager._sfx_suppressed_by_cooldown = false
	SfxState.release_streams()


func _stamped(key: String) -> bool:
	return SoundManager._sfx_cooldowns.has(key)


func _press(ed: Node, action: String) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	ed._input(e)


func _ab(row: int, col: int) -> Node:
	var ed: Node = load(AB_EDITOR).new()
	add_child_autofree(ed)
	ed.setup("hero", "Hero")
	await get_tree().process_frame
	(ed.rules as Array).assign(AB_RULES.duplicate(true))
	ed._refresh_grid()
	ed.cursor_row = row
	ed.cursor_col = col
	SoundManager._sfx_cooldowns.clear()
	return ed


func _ag_editor(row: int, col: int) -> Node:
	var ed: Node = load(AG_EDITOR).new()
	ed.size = Vector2(1280, 720)
	add_child_autofree(ed)
	await get_tree().process_frame
	var rules: Array = ed.get("rules") as Array
	rules.clear()
	for i in range(3):
		rules.append({"conditions": [AG_COND.duplicate(true)], "actions": [AG_ACT.duplicate(true)], "enabled": true})
	ed.set("cursor_row", row)
	ed.set("cursor_col", col)
	ed._refresh_grid()
	SoundManager._sfx_cooldowns.clear()
	return ed


## Presses `action` and asserts the cursor stayed and the press was refused, not clicked.
func _assert_refused(ed: Node, action: String, what: String) -> void:
	var at := Vector2i(int(ed.get("cursor_row")), int(ed.get("cursor_col")))
	SoundManager._sfx_cooldowns.clear()
	_press(ed, action)
	assert_eq(Vector2i(int(ed.get("cursor_row")), int(ed.get("cursor_col"))), at, "%s stayed where it was" % what)
	assert_false(_stamped("menu_move"), "%s moved nothing and still played menu_move" % what)
	assert_true(_stamped("menu_error"), "%s moved nothing and said nothing" % what)


func _assert_moved(ed: Node, action: String, what: String) -> void:
	var at := Vector2i(int(ed.get("cursor_row")), int(ed.get("cursor_col")))
	SoundManager._sfx_cooldowns.clear()
	_press(ed, action)
	assert_ne(Vector2i(int(ed.get("cursor_row")), int(ed.get("cursor_col"))), at, "CONTROL: %s moved the cursor" % what)
	assert_true(_stamped("menu_move"), "%s moved and must still play menu_move" % what)
	assert_false(_stamped("menu_error"), "%s moved and must not play the refusal" % what)


func test_the_cue_oracle_can_see_a_cue() -> void:
	assert_false(_stamped("menu_error"), "FLOOR: the stamp table starts clean")
	SoundManager.play_ui("menu_error")
	assert_true(_stamped("menu_error"), "CONTROL: play_ui leaves a stamp, or every arm here measures nothing")


func test_a_step_inside_the_autobattle_grid_still_clicks() -> void:
	var ed: Node = await _ab(1, 0)
	_assert_moved(ed, "ui_down", "autobattle Down from the middle rule")
	_assert_moved(ed, "ui_up", "autobattle Up from the last rule")
	_assert_moved(ed, "ui_right", "autobattle Right from the first column")


func test_an_autobattle_grid_end_is_refused() -> void:
	var ed: Node = await _ab(0, 0)
	_assert_refused(ed, "ui_up", "autobattle Up on the first rule")
	ed.cursor_row = (ed.rules as Array).size() - 1
	_assert_refused(ed, "ui_down", "autobattle Down on the last rule")
	ed.cursor_col = int(ed._get_max_col_for_row(ed.cursor_row))
	assert_gt(int(ed.cursor_col), 0, "CONTROL: the last rule has a column past the first")
	_assert_refused(ed, "ui_right", "autobattle Right on the last column")


func test_a_step_inside_the_autogrind_grid_still_clicks() -> void:
	var ed: Node = await _ag_editor(1, 0)
	_assert_moved(ed, "ui_down", "autogrind Down from the middle rule")
	_assert_moved(ed, "ui_up", "autogrind Up from the last rule")
	_assert_moved(ed, "ui_right", "autogrind Right from the first column")
	_assert_moved(ed, "ui_left", "autogrind Left back to the first column")


func test_an_autogrind_grid_end_is_refused() -> void:
	var ed: Node = await _ag_editor(0, 0)
	_assert_refused(ed, "ui_up", "autogrind Up on the first rule")
	_assert_refused(ed, "ui_left", "autogrind Left on the first column")
	ed.set("cursor_row", (ed.get("rules") as Array).size() - 1)
	_assert_refused(ed, "ui_down", "autogrind Down on the last rule")
	ed.set("cursor_col", int(ed._get_max_col_for_row(int(ed.get("cursor_row")))))
	assert_gt(int(ed.get("cursor_col")), 0, "CONTROL: the last rule has a column past the first")
	_assert_refused(ed, "ui_right", "autogrind Right on the last column")
