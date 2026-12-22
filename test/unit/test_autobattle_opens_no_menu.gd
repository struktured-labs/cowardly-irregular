extends GutTest
## His 2026-12-21 log: 722 of 722 autobattle turns built the full command menu and freed it in the same frame.
## Going BACK to an autobattled member announces the same turn and must still open one.

const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")

var _guard = null
var _was_enabled: Dictionary = {}
var _was_persist: bool = false
var _seen: Array = []


class QuietScene extends "res://src/battle/BattleScene.gd":
	var menus_for: Array = []
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _exit_tree() -> void:
		pass
	func log_message(_message: String) -> void:
		pass
	func _update_turn_info() -> void:
		pass
	func _update_ui() -> void:
		pass
	func _step_active_pc(_c: Combatant, _out: bool) -> void:
		pass
	func _show_win98_command_menu(c: Combatant) -> void:
		menus_for.append(c.combatant_name)


func before_each() -> void:
	_guard = BattleStateGuard.new()
	_guard.snapshot()
	_was_persist = AutobattleSystem._test_disable_persistence
	AutobattleSystem._test_disable_persistence = true
	_was_enabled = AutobattleSystem.autobattle_enabled.duplicate()
	_seen.clear()
	BattleManager.is_autobattle_enabled = false
	BattleManager.selection_turn_started.connect(_on_started)


func after_each() -> void:
	if BattleManager.selection_turn_started.is_connected(_on_started):
		BattleManager.selection_turn_started.disconnect(_on_started)
	AutobattleSystem.autobattle_enabled = _was_enabled
	AutobattleSystem._test_disable_persistence = _was_persist
	_guard.restore()


func _on_started(c: Combatant) -> void:
	_seen.append([c.combatant_name, BattleManager.opening_auto_turn])


func _person(who: String) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": who, "max_hp": 100, "max_mp": 10, "attack": 10, "defense": 10, "magic": 10, "speed": 10})
	add_child_autofree(c)
	return c


## An autobattled Fighter, then a Cleric the player drives, against one foe.
func _stage() -> Array:
	var fighter := _person("Fighter")
	var cleric := _person("Cleric")
	var foe := _person("Foe")
	var bm = BattleManager
	bm.player_party.assign([fighter, cleric])
	bm.enemy_party.assign([foe])
	bm.all_combatants.assign([fighter, cleric, foe])
	bm.pending_actions.clear()
	bm.selection_order.assign([fighter, cleric])
	bm.selection_index = 0
	AutobattleSystem.autobattle_enabled[bm._get_character_id(fighter)] = true
	AutobattleSystem.autobattle_enabled[bm._get_character_id(cleric)] = false
	return [fighter, cleric]


func test_only_the_autobattled_turn_is_announced_as_automatic() -> void:
	_stage()
	BattleManager._process_next_selection()
	assert_eq(_seen, [["Fighter", true], ["Cleric", false]], "the Fighter's turn is automatic, the Cleric's waits for the player")
	assert_false(BattleManager.opening_auto_turn, "the flag does not outlive the announcement")


func test_going_back_to_an_autobattled_member_is_not_automatic() -> void:
	_stage()
	BattleManager._process_next_selection()
	_seen.clear()
	BattleManager.go_back_to_previous_player()
	assert_eq(_seen, [["Fighter", false]], "the player asked for the Fighter's turn, so his menu must open")


## Autobattle switched off on the very turn whose menu was skipped: that turn is the player's and must not sit without one.
func _switched_off_mid_announcement(switch_off: Callable) -> void:
	_stage()
	BattleManager.selection_turn_started.connect(func(_c): switch_off.call(), CONNECT_ONE_SHOT)
	BattleManager._process_next_selection()
	assert_eq(_seen, [["Fighter", true], ["Fighter", false]], "the turn is announced again, this time for the player")
	assert_eq(BattleManager.current_combatant.combatant_name, "Fighter", "it is still the Fighter's turn")
	assert_eq(BattleManager.current_state, BattleManager.BattleState.PLAYER_SELECTING, "waiting on the player")
	assert_eq(BattleManager.pending_actions.size(), 0, "and nothing was picked for him")


func test_one_member_switched_off_gets_his_menu() -> void:
	_switched_off_mid_announcement(func(): AutobattleSystem.set_autobattle_enabled("fighter", false))


func test_everyone_switched_off_gets_the_menu_too() -> void:
	BattleManager.is_autobattle_enabled = true
	_switched_off_mid_announcement(func():
		BattleManager.is_autobattle_enabled = false
		for id in AutobattleSystem.autobattle_enabled:
			AutobattleSystem.autobattle_enabled[id] = false)


func test_the_scene_opens_a_menu_only_for_the_player() -> void:
	var party := _stage()
	var scene := QuietScene.new()
	add_child_autofree(scene)
	scene._command_menu = scene.BattleCommandMenuClass.new(scene)
	BattleManager.opening_auto_turn = true
	scene._on_selection_turn_started(party[0])
	assert_eq(scene.menus_for, [], "an automatic turn builds no menu")
	BattleManager.opening_auto_turn = false
	scene._on_selection_turn_started(party[0])
	assert_eq(scene.menus_for, ["Fighter"], "CONTROL: the same member gets one when the turn is the player's")
