extends GutTest
## The Cleric's duel is won by lasting eight rounds and the Bard's by three songs that land, and for the whole fight the enemy panel said only "Healthy":
## a new player's attacks seemed to fail and nothing said how long was left (2026-12-24).

const Fixture := preload("res://test/unit/helpers/battle_scene_fixture.gd")
const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")


class Quiet extends "res://src/battle/BattleScene.gd":
	func _start_test_battle() -> void:
		pass


var _guard = null
var _terms: Dictionary
var _round: int


func before_each() -> void:
	_guard = BattleStateGuard.new()
	_guard.snapshot()
	_terms = BattleManager._win_condition
	_round = BattleManager.current_round


func after_each() -> void:
	BattleManager._win_condition = _terms
	BattleManager.current_round = _round
	_guard.restore()


func _person(who: String) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": who, "max_hp": 500, "max_mp": 10, "attack": 10, "defense": 10, "magic": 10, "magic_defense": 10, "speed": 10})
	c.job = {"id": "cleric", "name": who}
	add_child_autofree(c)
	return c


func _words(node: Node) -> String:
	var out := ""
	if (node is RichTextLabel or node is Label) and node.visible:
		out += node.text + "\n"
	for child in node.get_children():
		out += _words(child)
	return out


func _authored(id: String) -> Dictionary:
	return (EncounterSystem.monster_database[id]["win_condition"] as Dictionary).duplicate()


func test_the_panel_counts_what_wins_the_duel() -> void:
	var hero := _person("Cleric")
	var foe := _person("Wound")
	foe.set_meta("monster_type", "cleric_survive_target")
	var scene = Fixture.build(Quiet)
	scene.party_members.assign([hero])
	scene.test_enemies.assign([foe])
	add_child_autofree(scene)
	BattleManager.player_party.assign([hero])
	BattleManager.enemy_party.assign([foe])
	BattleManager._win_condition = {}
	scene._create_battle_sprites()
	var shown := func() -> String:
		scene._update_ui()
		return _words(scene._ui_manager._enemy_status_boxes[0])
	assert_string_contains(shown.call(), "Healthy", "CONTROL: an ordinary fight says how the enemy is")

	BattleManager._win_condition = _authored("cleric_survive_target")
	var need := int(BattleManager._win_condition["value"])
	BattleManager.current_round = 1
	assert_string_contains(shown.call(), "Hold out 0/%d" % (need - 1), "nothing lasted yet")
	assert_false(shown.call().contains("Healthy"), "a wound that cannot be hurt is not called healthy")
	var panel: RichTextLabel = scene._ui_manager._enemy_status_boxes[0].get_node("AP")
	BattleManager.current_round = 3
	shown.call()
	assert_has(Array(panel.get_parsed_text().split("\n")), "Hold out 2/%d" % (need - 1), "the goal has a line to itself, and it moves with the rounds")
	BattleManager.current_round = 1
	_the_full_count_is_the_win(foe)
	BattleManager._win_condition = {"type": "survive_turns", "value": 3, "_since_round": 5}  # a boss who changes the terms in round five
	BattleManager.current_round = 5
	assert_eq(BattleManager.duel_goal(foe), "Hold out 0/3")
	_the_full_count_is_the_win(foe)

	BattleManager._win_condition = _authored("bard_hostile_courtier")
	need = int(BattleManager._win_condition["value"])
	assert_string_contains(shown.call(), "Swayed 0/%d" % need)
	foe.set_meta("_swayed_stacks", 2)
	assert_string_contains(shown.call(), "Swayed 2/%d" % need)


## The number shown and the number that ends the duel are one: in every round, full exactly when the battle would be won.
func _the_full_count_is_the_win(foe: Combatant) -> void:
	var wins := 0
	for ahead in 10:
		var parts := BattleManager.duel_goal(foe).trim_prefix("Hold out ").split("/")
		var won: bool = BattleManager._evaluate_custom_win_condition()
		assert_eq(parts[0] == parts[1], won, "round %d shows %s/%s" % [BattleManager.current_round, parts[0], parts[1]])
		wins += int(won)
		BattleManager.current_round += 1
	assert_between(wins, 1, 9, "CONTROL: rounds before and after the win were both read")
