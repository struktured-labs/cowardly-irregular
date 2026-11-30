extends GutTest

## struktured's log, 2026-11-29 22:29: on the Rogue's turn he opened the autobattle rule editor (Start), which hides
## the command menu on purpose. 2.5s later "[MENU-WATCHDOG] Rogue PLAYER_SELECTING sat 2513ms without menu" and an
## orange "⚠ Menu recovery" line in the battle log while he was editing rules. At 3 retries x 2.5s the terminal
## fallback autobattles the turn away. An open rule editor is not a wedge.

const BattleStateHelper := preload("res://test/unit/helpers/battle_state.gd")
const EditorScript := preload("res://src/ui/autobattle/AutobattleGridEditor.gd")

var _bm: RefCounted = null
var _scene = null
var _pc: Combatant = null


func before_each() -> void:
	_bm = BattleStateHelper.new()
	_bm.snapshot()
	_scene = preload("res://test/unit/helpers/battle_scene_fixture.gd").build()
	add_child_autofree(_scene)
	_pc = Combatant.new()
	_pc.initialize({"name": "Rogue", "max_hp": 100, "max_mp": 10, "attack": 10, "defense": 10, "magic": 10, "speed": 10})
	add_child_autofree(_pc)
	var bm = BattleManager
	bm.player_party.assign([_pc] as Array[Combatant])
	bm.current_combatant = _pc
	bm.current_state = bm.BattleState.PLAYER_SELECTING
	_scene.active_win98_menu = null


func after_each() -> void:
	if _bm != null:
		_bm.restore()


## The real editor, added the way GameLoop adds it: under its own CanvasLayer, outside the battle scene.
func _open_editor() -> Control:
	var layer := CanvasLayer.new()
	add_child_autofree(layer)
	var ed: Control = EditorScript.new()
	layer.add_child(ed)
	return ed


func _overdue(retries: int) -> void:
	_scene._menu_wd_started_ms = Time.get_ticks_msec() - _scene.MENU_WATCHDOG_MS * 4
	_scene._menu_wd_retries = retries


func test_floor_the_symbols_this_file_reaches() -> void:
	for m in ["_tick_menu_watchdog", "_a_rule_editor_owns_the_screen"]:
		assert_true(_scene.has_method(m), "FLOOR: BattleScene.%s must exist" % m)
	for p in ["_menu_wd_started_ms", "_menu_wd_retries", "active_win98_menu"]:
		assert_true(p in _scene, "FLOOR: BattleScene.%s must exist" % p)


func test_control_with_no_editor_the_watchdog_still_fires() -> void:
	_overdue(0)
	_scene._tick_menu_watchdog()
	assert_eq(_scene._menu_wd_retries, 1, "CONTROL: overdue with no menu and nothing on screen is a real wedge")


func test_control_the_real_editor_joins_the_group_the_watchdog_reads() -> void:
	var ed := _open_editor()
	assert_true(ed.is_in_group("autobattle_grid_editor"), "CONTROL: the editor must join the group the watchdog asks")


func test_an_open_rule_editor_is_not_counted_as_a_wedge() -> void:
	_open_editor()
	_overdue(0)
	_scene._tick_menu_watchdog()
	assert_eq(_scene._menu_wd_retries, 0, "a menu hidden under the rule editor is hidden on purpose; counting it logs '⚠ Menu recovery' mid-edit")
	assert_eq(_scene._menu_wd_started_ms, 0, "the clock restarts, so the 2.5s grace begins when the editor closes")


func test_a_long_edit_does_not_lose_the_turn() -> void:
	_open_editor()
	_overdue(_scene.MENU_WATCHDOG_MAX_RETRIES)
	_scene._tick_menu_watchdog()
	assert_eq(BattleManager.current_state, BattleManager.BattleState.PLAYER_SELECTING,
		"at the retry cap with the editor still open, the terminal fallback must NOT autobattle the turn away")
	assert_eq(BattleManager.current_combatant, _pc, "and the turn stays the Rogue's")


func test_a_hidden_editor_does_not_hold_the_watchdog() -> void:
	var ed := _open_editor()
	ed.visible = false
	_overdue(0)
	_scene._tick_menu_watchdog()
	assert_eq(_scene._menu_wd_retries, 1, "an editor that is not on screen must not disarm the net that keeps a battle un-wedgeable")


## The bound the boss-line exemption keeps: a menu hidden on purpose with NO editor up (a boss line, an editor that closed without re-showing it) must still be recovered.
func test_a_menu_hidden_with_no_editor_up_still_recovers() -> void:
	_scene.set_command_menu_visible(false)
	_overdue(0)
	_scene._tick_menu_watchdog()
	assert_eq(_scene._menu_wd_retries, 1, "a deliberate hide with nothing on screen must not disarm the watchdog, or a stuck turn never recovers")
