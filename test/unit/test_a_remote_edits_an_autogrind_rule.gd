extends GutTest

## With only a TV remote, OK on an autogrind condition cycled its type and nothing reached its comparison, number or delete.
## Every arm sends what a remote sends: arrows, Enter (OK) and Escape (Back).

const AG := "res://src/ui/autogrind/AutogrindGridEditor.gd"
const ABProfiles := preload("res://test/unit/helpers/autobattle_profiles.gd")
const AutogrindState := preload("res://test/unit/helpers/autogrind_state.gd")

var _ab_entry: Dictionary = {}
var _ag_state: Dictionary
var _ab_was := false
var _ag_was := false
var _tv_was := false
var _size_was := 1.0
var _vp: SubViewport = null
var _ed: Node = null


func before_each() -> void:
	assert_true(RealPads.none(), "PRECONDITION: no pad attached")
	_ab_entry = ABProfiles.snapshot(AutobattleSystem)
	_ag_state = AutogrindState.snapshot()
	_ab_was = AutobattleSystem._test_disable_persistence
	_ag_was = AutogrindSystem._test_disable_persistence
	_tv_was = KeyLabel.tv_remote
	_size_was = GameState.text_size_scale
	AutobattleSystem._test_disable_persistence = true
	AutogrindSystem._test_disable_persistence = true
	_vp = SubViewport.new()
	_vp.size = Vector2i(1280, 720)
	add_child_autofree(_vp)


func after_each() -> void:
	KeyLabel.tv_remote = _tv_was
	RealPads.fake_devices = null
	GameState.text_size_scale = _size_was
	ABProfiles.restore(AutobattleSystem, _ab_entry)
	AutogrindState.restore(_ag_state)
	AutobattleSystem._test_disable_persistence = _ab_was
	AutogrindSystem._test_disable_persistence = _ag_was


func _open(remote: bool, rules: Array = []) -> void:
	KeyLabel.tv_remote = remote
	_ed = load(AG).new()
	_ed.size = Vector2(1280, 720)
	_vp.add_child(_ed)
	await get_tree().process_frame
	var used: Array = rules if not rules.is_empty() else [_rule("party_hp_avg", 50), _rule("party_hp_avg", 20)]
	(_ed.rules as Array).assign(used.duplicate(true))
	_ed.cursor_row = 0
	_ed.cursor_col = 0
	_ed._refresh_grid()
	await get_tree().process_frame


func _rule(type: String, value: int) -> Dictionary:
	return {"conditions": [{"type": type, "op": "<", "value": value}],
		"actions": [{"type": "switch_profile", "character_id": "hero", "profile_index": 0}], "enabled": true}


func _key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.pressed = down
		_ed._input(e)


func _ids() -> Array:
	return (_ed._cell_menu.rows as Array).map(func(r): return str(r["id"]))


## Down to `id`, counted by presses.
func _go(id: String) -> void:
	assert_has(_ids(), id)
	for _i in _ids().size():
		if _ed._cell_menu.chosen_id() == id:
			return
		_key(KEY_DOWN)


func _cond() -> Dictionary:
	return _ed.rules[0]["conditions"][0]


func test_a_remote_sets_the_number_and_back_saves_it() -> void:
	await _open(true)
	_key(KEY_ENTER)
	assert_true(_ed._cell_menu_up(), "OK opens the list")
	assert_eq(int(_cond()["value"]), 50, "and changes nothing by itself")
	assert_eq(str(_cond()["type"]), "party_hp_avg")
	_go("value")
	for _i in 3:
		_key(KEY_LEFT)
	assert_eq(int(_cond()["value"]), 35, "Left takes five off")
	_key(KEY_RIGHT)
	_key(KEY_LEFT)
	_go("operator")
	_key(KEY_ENTER)
	assert_eq(str(_cond()["op"]), "<=", "OK is one step on")
	_key(KEY_LEFT)
	assert_eq(str(_cond()["op"]), "<", "Left is one step back")
	var gone := [false]
	_ed.closed.connect(func(): gone[0] = true)
	_key(KEY_ESCAPE)
	assert_false(_ed._cell_menu_up(), "Back closes the list")
	assert_false(gone[0], "and only the list")
	_key(KEY_ESCAPE)
	assert_true(gone[0], "Back again leaves the editor")
	var kept: Dictionary = AutogrindSystem.get_autogrind_rules()[0]["conditions"][0]
	assert_eq([str(kept["type"]), str(kept["op"]), int(kept["value"])], ["party_hp_avg", "<", 35], "and the rule is saved")


func test_the_rows_follow_what_the_condition_asks() -> void:
	await _open(true)
	_key(KEY_ENTER)
	assert_eq(_ids(), ["type", "operator", "value", "rule", "delete"])
	var types: Array = AutogrindSystem.party_level_condition_ids()
	var seen: Dictionary = {}
	for _i in types.size():
		_key(KEY_RIGHT)
		var t := str(_cond()["type"])
		seen[t] = true
		assert_eq(_ed._cell_menu.chosen_id(), "type", "%s: the cursor stays on the row being changed" % t)
		assert_eq(_ids().has("value"), not AutogrindSystem.NULLARY_CONDITIONS.has(t), t)
		assert_eq(_ids().has("operator"), not AutogrindSystem.NULLARY_CONDITIONS.has(t) and not AutogrindSystem.NAMED_VALUE_CONDITIONS.has(t), t)
	assert_eq(seen.size(), types.size(), "CONTROL: every type was reached")
	_key(KEY_LEFT)
	_key(KEY_RIGHT)
	assert_eq(str(_cond()["type"]), "party_hp_avg", "all the way round")


func test_a_remote_turns_a_rule_off_and_deletes_it() -> void:
	await _open(true)
	_key(KEY_ENTER)
	_go("rule")
	_key(KEY_ENTER)
	assert_false(bool(_ed.rules[0]["enabled"]))
	assert_string_contains(str(_ed._cell_menu.rows[_ids().find("rule")]["label"]), "OFF")
	_go("delete")
	_key(KEY_ENTER)
	assert_eq((_ed.rules as Array).size(), 1, "its only condition gone, the rule goes")
	assert_eq(int(_cond()["value"]), 20, "and the other one stays")
	assert_false(_ed._cell_menu_up(), "the list went with it")


func test_an_action_has_rows_too() -> void:
	await _open(true)
	_ed.party = []
	_ed.known_characters = ["hero", "mira"]
	_ed.cursor_col = 2
	assert_true(_ed._is_on_action_cell(), "PRECONDITION: the cursor is on the action")
	_key(KEY_ENTER)
	assert_eq(_ids(), ["character", "profile", "kind", "rule", "delete"])
	_key(KEY_RIGHT)
	assert_eq(str(_ed.rules[0]["actions"][0]["character_id"]), "mira")
	_go("kind")
	_key(KEY_ENTER)
	assert_eq(_ed.rules[0]["actions"][0], {"type": "stop_grinding"})
	assert_eq(_ids(), ["kind", "rule", "delete"])
	_key(KEY_ENTER)
	assert_eq(_ed.rules[0]["actions"][0], {"type": "switch_profile", "character_id": "hero", "profile_index": 0}, "and back")


func test_the_grid_stays_put_under_the_list() -> void:
	await _open(true)
	_key(KEY_ENTER)
	_key(KEY_DOWN)
	assert_eq(_ed.cursor_row, 0, "Down moved the list's cursor")
	assert_true(_ed._row_nav_blocked(), "and a held Down cannot move the grid's")
	_key(KEY_ESCAPE)
	_key(KEY_DOWN)
	assert_eq(_ed.cursor_row, 1, "CONTROL: closed, Down is the grid's again")


func test_the_list_is_whole_and_off_its_cell_at_every_text_size() -> void:
	for preset in SettingsMenu.TEXT_SIZE_PRESETS:
		GameState.text_size_scale = float(preset)
		await _open(true)
		_key(KEY_ENTER)
		var menu = _ed._cell_menu
		var box := Rect2(menu.panel.position, menu.panel.size)
		assert_true(Rect2(0, 0, 1280, 720).encloses(box), "%s: %s" % [preset, box])
		assert_false(box.intersects(menu.beside), "%s: the cell being changed stays in sight" % preset)
		for l in menu.panel.find_children("*", "Label", true, false):
			assert_lte(l.position.x + l.get_minimum_size().x, box.size.x, "%s: '%s' is inside" % [preset, l.text])
		_ed.free()


func test_a_keyboard_and_a_pad_keep_the_editor_they_had() -> void:
	await _open(false)
	_key(KEY_ENTER)
	assert_false(_ed._cell_menu_up())
	assert_ne(str(_cond()["type"]), "party_hp_avg", "OK still cycles the type")
	RealPads.fake_devices = {0: {"name": "Xbox Series Controller", "known": true}}
	await _open(true)
	_key(KEY_ENTER)
	assert_false(_ed._cell_menu_up(), "a TV with a pad has the pad's buttons")


func test_the_legend_names_only_the_remotes_buttons() -> void:
	await _open(true)
	var said := ""
	for l in _ed.find_children("*", "Label", true, false):
		if l.get_parent() == _ed:
			said += str(l.text) + " "
	assert_string_contains(said, "OK:Edit")
	for word in ["Del", "Cycle", "RStick", "Click", "Sh+", "Tab", "Esc", "D-pad"]:
		assert_false(said.contains(word), "'%s' in \"%s\"" % [word, said])
