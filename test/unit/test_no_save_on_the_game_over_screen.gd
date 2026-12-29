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
