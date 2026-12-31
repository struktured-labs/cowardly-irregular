extends GutTest

## #1253: after a lost spotlight duel the other four heroes are healthy, so the wipe gate let the timed autosave run on the Game Over screen and slot 98 held the dead duelist.

var _saved_party: Array[Dictionary] = []


func before_each() -> void:
	_saved_party = GameState.player_party.duplicate(true)
	var party: Array[Dictionary] = [{"name": "Rogue", "is_alive": false, "current_hp": 0}]
	for who in ["Fighter", "Cleric", "Mage", "Bard"]:
		party.append({"name": who, "is_alive": true, "current_hp": 100})
	GameState.player_party = party


func after_each() -> void:
	GameState.player_party = _saved_party


func _screen() -> GameOverScreen:
	var g := GameOverScreen.new()
	add_child_autofree(g)
	return g


func test_a_lost_duel_party_may_save_with_no_screen_up() -> void:
	assert_false(BattleManager.is_battle_active(), "precondition: no battle holds the gate")
	assert_true(SaveSystem.can_quick_save(), "CONTROL: one hero down is not a wipe, so without the screen a save is allowed")


func test_no_save_while_the_game_over_screen_is_up() -> void:
	_screen()
	assert_false(SaveSystem.can_quick_save(), "the screen is up: Return to last save must find the save from before the duel")
	assert_eq(SaveSystem._save_block_reason(), "Cannot save on the Game Over screen", "the refusal names its reason")
	assert_false(SaveSystem.auto_save(), "the timed autosave is refused too")


func test_saving_comes_back_when_the_screen_goes() -> void:
	var g := _screen()
	remove_child(g)
	assert_true(SaveSystem.can_quick_save(), "a screen that left the tree no longer blocks")
	add_child(g)


func test_the_speedrunner_autosave_also_waits_out_game_over() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/exploration/OverworldPlayer.gd")
	var at: int = src.find("func _on_autosave_timer_timeout")
	var body: String = src.substr(at, src.find("\n\n\n", at) - at)
	assert_gt(at, -1, "the passive's timer handler exists")
	var gate: int = body.find("_game_over_is_showing()")
	assert_gt(gate, -1, "its force_quick_save skips every save gate, so it must ask about Game Over itself")
	assert_lt(gate, body.find("force_quick_save()"), "and before it saves")


# Exercise the real force path without letting a regression touch a save file.
class SaveProbe extends "res://src/save/SaveSystem.gd":
	func _ready() -> void:
		set_process(false)

	func _write_save_file(_slot: int, _data: Dictionary) -> bool:
		return false


func test_even_a_forced_save_stops_before_sync_on_game_over() -> void:
	var probe := SaveProbe.new()
	add_child_autofree(probe)
	watch_signals(probe)
	_screen()
	assert_false(probe.force_quick_save())
	assert_eq(probe.last_save_reason(), "Cannot save on the Game Over screen")
	assert_signal_not_emitted(probe, "pre_save_sync")
	assert_false(probe._meta_save_bypass, "the next attempt has no bypass")


## codex-sq-review 40977: a forced save refused for its SLOT used to keep the bypass, so the next ordinary save skipped every gate.
func test_a_forced_save_refused_for_its_slot_leaves_no_bypass() -> void:
	var probe := SaveProbe.new()
	add_child_autofree(probe)
	assert_false(probe.force_quick_save(-2))
	assert_eq(probe.last_save_reason(), "no save slot was selected", "CONTROL: refused for the slot, not a gate")
	assert_false(probe._meta_save_bypass, "the next ordinary save still meets the battle and interior gates")
