extends GutTest
## The battle log's tips were remembered only while the game ran, so every launch began with "You have 1 AP!" again (cowir-main 38914, 2026-12-24).

const BattleScene := preload("res://src/battle/BattleScene.gd")

var _was: Dictionary
var _won: int


class Heard extends "res://src/battle/BattleScene.gd":
	var tips: Array = []
	func log_message(message: String) -> void:
		tips.append(message)


func before_each() -> void:
	_was = GameState.game_constants.duplicate()
	_won = GameState.battles_won
	for k in _was:
		if str(k).begins_with(BattleScene.LOG_TIP_KEY):
			GameState.game_constants.erase(k)
	GameState.battles_won = 0


func after_each() -> void:
	GameState.battles_won = _won
	for k in GameState.game_constants.keys():
		if str(k).begins_with(BattleScene.LOG_TIP_KEY) and not _was.has(k):
			GameState.game_constants.erase(k)
	for k in _was:
		GameState.game_constants[k] = _was[k]


## A new scene stands for a new launch: nothing but the save carries over.
func _tips_in_a_fresh_battle(ids: Array) -> int:
	var scene := Heard.new()
	autofree(scene)
	for id in ids:
		scene._show_hint(id, "words")
	return scene.tips.size()


func test_a_tip_is_read_once_and_a_new_game_teaches_again() -> void:
	assert_eq(_tips_in_a_fresh_battle(["advance", "advance"]), 1, "once in a battle")
	assert_eq(_tips_in_a_fresh_battle(["advance", "speed_toggle"]), 1, "the next battle has only what is new")
	assert_true(bool(JSON.parse_string(JSON.stringify(GameState.game_constants)).get(BattleScene.LOG_TIP_KEY + "advance", false)), "and it is in what a save writes")
	GameState.game_constants.erase(BattleScene.LOG_TIP_KEY + "advance")
	assert_eq(_tips_in_a_fresh_battle(["advance"]), 1, "a save that has not read it is taught")


func test_an_old_save_is_not_taught_its_own_game() -> void:
	GameState.battles_won = BattleScene.LOG_TIPS_KNOWN_AFTER_WINS
	assert_eq(_tips_in_a_fresh_battle(["advance", "first_crit"]), 0, "twenty wins and no tip remembered: a save from before this")
	GameState.game_constants[BattleScene.LOG_TIP_KEY + "advance"] = true
	assert_eq(_tips_in_a_fresh_battle(["advance", "elemental_immune"]), 1, "a newer save still meets a tip it has not read")
