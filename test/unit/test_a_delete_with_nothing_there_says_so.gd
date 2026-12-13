extends GutTest

## In the autobattle editor, Delete on the empty action slot and on the only rule's last condition did nothing and said nothing; Delete on the empty AND slot and Ctrl+Z with nothing to undo buzzed with no reason.
## Each now plays menu_error and says why, with the grid unchanged; a real delete still clicks and says Deleted. Read through cooldown stamps, whose CONTROL is the first arm.

const ED := "res://src/ui/autobattle/AutobattleGridEditor.gd"
const ABProfiles := preload("res://test/unit/helpers/autobattle_profiles.gd")
const SfxState := preload("res://test/unit/helpers/sfx_state.gd")

## col 0 = the condition · col 1 = the empty AND slot · col 2 = Attack · col 3 = Potion · col 4 = the empty action slot
const FIXTURE := [
	{"conditions": [{"type": "hp_percent", "op": "<", "value": 50}],
		"actions": [{"type": "attack", "target": "lowest_hp_enemy"}, {"type": "item", "id": "potion", "target": "self"}],
		"enabled": true},
	{"conditions": [{"type": "always"}], "actions": [{"type": "attack", "target": "lowest_hp_enemy"}], "enabled": true},
]
const EMPTY_AND_COL := 1
const ATTACK_COL := 2
const EMPTY_ACTION_COL := 4

var _ed: Node = null
var _saved_persist := false
var _ab_profiles_entry: Dictionary = {}


func before_all() -> void:
	_ab_profiles_entry = ABProfiles.snapshot(get_tree().root.get_node_or_null("AutobattleSystem"))


func after_all() -> void:
	ABProfiles.restore(get_tree().root.get_node_or_null("AutobattleSystem"), _ab_profiles_entry)


func before_each() -> void:
	_saved_persist = AutobattleSystem._test_disable_persistence
	AutobattleSystem._test_disable_persistence = true
	_ed = load(ED).new()
	add_child_autofree(_ed)
	_ed.setup("hero", "Hero")
	await get_tree().process_frame
	(_ed.rules as Array).assign(FIXTURE.duplicate(true))
	_ed._refresh_grid()
	_ed.cursor_row = 0
	SoundManager._sfx_cooldowns.clear()


func after_each() -> void:
	AutobattleSystem._test_disable_persistence = _saved_persist
	SoundManager._sfx_cooldowns.clear()
	SoundManager._sfx_suppressed_by_cooldown = false
	SfxState.release_streams()


func _stamped(key: String) -> bool:
	return SoundManager._sfx_cooldowns.has(key)


func _shown() -> String:
	var label: Label = _ed.get("_flash_label") if _ed.get("_flash_label") != null else _ed.get("_status_label")
	return str(label.text) if label != null else ""


func _key(code: Key, ctrl := false) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.ctrl_pressed = ctrl
	e.pressed = true
	_ed._input(e)


func test_the_cue_oracle_can_see_a_cue() -> void:
	assert_false(_stamped("menu_error"), "FLOOR: the stamp table starts clean")
	SoundManager.play_ui("menu_error")
	assert_true(_stamped("menu_error"), "CONTROL: play_ui leaves a stamp, or every arm here measures nothing")


func test_a_real_delete_still_clicks_and_says_deleted() -> void:
	_ed.cursor_col = ATTACK_COL
	_key(KEY_DELETE)
	assert_eq(((_ed.rules as Array)[0]["actions"] as Array).size(), 1, "CONTROL: Delete on Attack removed it")
	assert_true(_stamped("menu_cancel"), "a real delete must still click")
	assert_false(_stamped("menu_error"), "a real delete must not play the refusal")
	assert_string_contains(_shown(), "Deleted", "a real delete must still say so")


func test_delete_on_the_empty_action_slot_says_why() -> void:
	_ed.cursor_col = EMPTY_ACTION_COL
	assert_eq(EMPTY_ACTION_COL - int(_ed._get_condition_slots_for_row(0)), (_ed._group_actions((_ed.rules as Array)[0]["actions"]) as Array).size(), "CONTROL: col 4 is the slot just past the last action group")
	assert_true(_ed._on_empty_slot(), "CONTROL: the editor reads col 4 as an empty slot")
	var before: Array = (_ed.rules as Array).duplicate(true)
	_key(KEY_DELETE)
	assert_eq(_ed.rules, before, "nothing was deleted")
	assert_true(_stamped("menu_error"), "Delete on the empty action slot did nothing and said nothing")
	assert_string_contains(_shown(), "Nothing to delete", "the refusal must say why")


func test_delete_on_the_empty_and_slot_says_why() -> void:
	var before: Array = (_ed.rules as Array).duplicate(true)
	_ed.cursor_col = EMPTY_AND_COL
	_key(KEY_DELETE)
	assert_eq(_ed.rules, before, "nothing was deleted")
	assert_true(_stamped("menu_error"), "CONTROL: the empty AND slot already buzzed")
	assert_string_contains(_shown(), "Nothing to delete", "the buzz on the empty AND slot gave no reason")


func test_delete_on_the_only_rules_last_condition_says_why() -> void:
	(_ed.rules as Array).assign([FIXTURE[0].duplicate(true)])
	_ed._refresh_grid()
	_ed.cursor_col = 0
	SoundManager._sfx_cooldowns.clear()
	var before: Array = (_ed.rules as Array).duplicate(true)
	_key(KEY_DELETE)
	assert_eq(_ed.rules, before, "the only rule kept its condition")
	assert_true(_stamped("menu_error"), "Delete on the only rule's last condition did nothing and said nothing")
	assert_string_contains(_shown(), "only rule", "the refusal must say why")


func test_ctrl_z_with_nothing_to_undo_says_why() -> void:
	assert_true((_ed._undo_snapshot as Dictionary).is_empty(), "CONTROL: nothing is held to undo")
	var before: Array = (_ed.rules as Array).duplicate(true)
	_key(KEY_Z, true)
	assert_eq(_ed.rules, before, "nothing changed")
	assert_true(_ed.is_inside_tree(), "Ctrl+Z must not close the editor")
	assert_true(_stamped("menu_error"), "CONTROL: Ctrl+Z with nothing to undo already buzzed")
	assert_string_contains(_shown(), "Nothing to undo", "the buzz gave no reason")
