extends GutTest

## #1255: the Cleric's duel opened on "Hold out 5/7", left over from the last fight's round, then dropped to 0/7 once start_battle reset the round.

var _terms: Dictionary
var _round: int


func before_each() -> void:
	_terms = BattleManager._win_condition
	_round = BattleManager.current_round


func after_each() -> void:
	BattleManager._win_condition = _terms
	BattleManager.current_round = _round


func _foe() -> Combatant:
	var e := Combatant.new()
	e.initialize({"name": "Wound", "max_hp": 100, "max_mp": 0, "attack": 1, "defense": 1, "magic": 1, "speed": 1})
	add_child_autofree(e)
	return e


func test_new_terms_start_the_count_at_zero() -> void:
	var foe := _foe()
	var wc: Dictionary = (EncounterSystem.monster_database["cleric_survive_target"]["win_condition"] as Dictionary).duplicate()
	var need := int(wc["value"]) - 1
	BattleManager.current_round = 6
	BattleManager._win_condition = wc.duplicate()
	assert_eq(BattleManager.duel_goal(foe), "Hold out 5/%d" % need, "CONTROL: set by hand, a stale round shows a count nobody has lasted")
	BattleManager.set_duel_terms(wc.duplicate())
	assert_eq(BattleManager.duel_goal(foe), "Hold out 0/%d" % need, "a duel's terms start from nothing lasted")


func test_every_terms_writer_in_game_loop_uses_it() -> void:
	var src := FileAccess.get_file_as_string("res://src/GameLoop.gd")
	assert_gt(src.count("BattleManager.set_duel_terms("), 2, "the step's terms, the monster's terms, and terms adopted at battle start")
	var bare := RegEx.create_from_string("BattleManager\\._win_condition = \\((wc|monster_wc)")
	assert_null(bare.search(src), "no writer sets terms without starting the count")
