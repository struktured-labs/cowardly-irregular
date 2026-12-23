extends GutTest

## In the autobattle editor a TV remote could add an action but never remove one: delete, undo, the operator and the preview
## are single keys or pad faces, and the legend named Del, Q and C. They are rows in the editor's own lists there now.
## Every arm drives the editor with what a remote sends: arrows, Enter (OK) and Escape (Back).

const ED := "res://src/ui/autobattle/AutobattleGridEditor.gd"
const ABProfiles := preload("res://test/unit/helpers/autobattle_profiles.gd")
## col 0 the condition, col 1 the empty AND slot, col 2 Attack, col 3 Potion
const FIXTURE := [
	{"conditions": [{"type": "hp_percent", "op": "<", "value": 50}],
		"actions": [{"type": "attack", "target": "lowest_hp_enemy"}, {"type": "item", "id": "potion", "target": "self"}],
		"enabled": true},
	{"conditions": [{"type": "always"}], "actions": [{"type": "attack", "target": "lowest_hp_enemy"}], "enabled": true},
]
const ATTACK_COL := 2

var _ed: Node = null
var _was: bool
var _saved_persist := false
var _ab_profiles_entry: Dictionary = {}


func before_all() -> void:
	_ab_profiles_entry = ABProfiles.snapshot(get_tree().root.get_node_or_null("AutobattleSystem"))


func after_all() -> void:
	ABProfiles.restore(get_tree().root.get_node_or_null("AutobattleSystem"), _ab_profiles_entry)


func before_each() -> void:
	assert_true(RealPads.none(), "PRECONDITION: no pad attached")
	_was = KeyLabel.tv_remote
	_saved_persist = AutobattleSystem._test_disable_persistence
	AutobattleSystem._test_disable_persistence = true


func after_each() -> void:
	KeyLabel.tv_remote = _was
	AutobattleSystem._test_disable_persistence = _saved_persist


func _open(remote: bool, col: int = 0) -> void:
	KeyLabel.tv_remote = remote
	_ed = load(ED).new()
	add_child_autofree(_ed)
	_ed.setup("hero", "Hero")
	await get_tree().process_frame
	(_ed.rules as Array).assign(FIXTURE.duplicate(true))
	_ed._refresh_grid()
	_ed.cursor_row = 0
	_ed.cursor_col = col


func _key(code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	_ed._input(e)


func _labels() -> Array:
	if _ed._option_picker == null or not is_instance_valid(_ed._option_picker):
		return []
	return (_ed._option_picker.get_meta("spec")["options"] as Array).map(func(o): return str(o["label"]))


## Steps the open list to `label` with Down and presses OK.
func _pick(label: String) -> void:
	assert_has(_labels(), label)
	for i in _labels().size():
		var spec: Dictionary = _ed._option_picker.get_meta("spec")
		if str(spec["options"][spec["selected"]]["label"]) == label:
			break
		_key(KEY_DOWN)
	_key(KEY_ENTER)
	await get_tree().process_frame


func _more_actions() -> void:
	for i in 6:
		if _ed._portrait_focused:
			break
		_key(KEY_LEFT)
	_key(KEY_LEFT)


func test_ok_deletes_an_action_and_more_actions_brings_it_back() -> void:
	await _open(true, ATTACK_COL)
	var before: Array = (_ed.rules as Array).duplicate(true)
	_key(KEY_ENTER)
	await _pick("Delete this action")
	assert_eq((_ed.rules[0]["actions"] as Array).size(), 1, "the Attack is gone")
	assert_eq(str(_ed.rules[0]["actions"][0]["type"]), "item", "and the Potion stays")
	assert_eq(str(_ed._flash_label.text), "Deleted. Undo: More Actions")
	_more_actions()
	await _pick("Undo the last delete")
	assert_eq(_ed.rules, before, "undo puts the grid back exactly")


func test_ok_on_a_condition_changes_its_comparison() -> void:
	await _open(true, 0)
	_key(KEY_ENTER)
	assert_has(_labels(), "Delete condition", "CONTROL: the row that was already there")
	await _pick("Change the comparison")
	assert_eq(str(_ed.rules[0]["conditions"][0]["op"]), "<=")
	assert_eq(str(_ed.rules[0]["conditions"][0]["type"]), "hp_percent", "and the condition is the same one")


func test_more_actions_previews_the_rules_and_back_closes_it() -> void:
	await _open(true, 0)
	_more_actions()
	await _pick("What would these rules do?")
	assert_not_null(_ed._simulate_panel, "the preview is up")
	_key(KEY_ESCAPE)
	assert_null(_ed._simulate_panel, "Back closes it")
	assert_true(_ed.visible and not _ed.is_queued_for_deletion(), "and only it")


func _legend() -> String:
	var out := ""
	for l in _ed.find_children("*", "Label", true, false):
		if str(l.text).contains("Navigate") or str(l.text).contains("CycleOp"):
			out += str(l.text)
	return out


func test_the_legend_names_only_the_remotes_buttons() -> void:
	await _open(true)
	assert_string_contains(_legend(), "OK:Edit")
	for word in ["Del:", "CycleOp", "Tab", "RStick", "Click", "Esc", "D-pad"]:
		assert_false(_legend().contains(word), "'%s' in \"%s\"" % [word, _legend()])


func test_a_keyboard_gets_the_editor_it_had() -> void:
	await _open(false, ATTACK_COL)
	assert_string_contains(_legend(), "CycleOp")
	_key(KEY_ENTER)
	assert_eq(_labels(), ["Attack", "Ability...", "Item...", "Defer"])
	assert_string_contains(_ed._undo_route(), "Ctrl+Z")
