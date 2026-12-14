extends GutTest

## Adapt (adaptive_slime, the_operator) gives live a flat DEF buff; the grind had no arm, so it stored an unread "adapt_resistance" status and the boss never hardened.

const ResolverScript = preload("res://src/autogrind/HeadlessBattleResolver.gd")
const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")

var _res
var _guard = null
var _saved_corruption: Array = []


func before_each() -> void:
	_guard = BattleStateGuard.new()
	_guard.snapshot()
	_saved_corruption = GameState.corruption_effects.duplicate()
	GameState.corruption_effects.clear()
	_res = ResolverScript.new()


func after_each() -> void:
	GameState.corruption_effects.clear()
	for e in _saved_corruption:
		GameState.corruption_effects.append(str(e))
	if _res is Node and is_instance_valid(_res):
		_res.free()
	if _guard != null:
		_guard.restore()


func _slime() -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": "Slime", "max_hp": 900, "max_mp": 50, "attack": 20, "defense": 20, "magic": 20, "magic_defense": 20, "speed": 10})
	add_child_autofree(c)
	c.learned_abilities.append("adapt")
	var hero := Combatant.new()
	hero.initialize({"name": "Fighter", "max_hp": 900, "max_mp": 50, "attack": 20, "defense": 20, "magic": 20, "speed": 10})
	add_child_autofree(hero)
	_res._player_party = [hero]
	_res._enemy_party = [c]
	return c


func test_the_subject_exposes_what_these_arms_drive() -> void:
	assert_eq(str(JobSystem.get_ability("adapt").get("effect", "")), "adapt_resistance", "CONTROL: Adapt still routes to adapt_resistance")
	assert_true(_res.has_method("_resolve_ability"), "the grind's ability resolver")


func test_a_grind_adapt_raises_defense_like_live() -> void:
	var c := _slime()
	var def0 = c.get_buffed_stat("defense", c.defense)
	var mdef0 = c.get_buffed_stat("magic_defense", c.magic_defense)
	_res._resolve_ability(c, "adapt", [c])
	assert_gt(c.get_buffed_stat("defense", c.defense), def0, "the grind's Adapt raises DEF as live's does")
	assert_eq(c.get_buffed_stat("magic_defense", c.magic_defense), mdef0, "and leaves magic defense alone, as live's does")
	assert_false(c.has_status("adapt_resistance"), "and stores no status nothing reads")


func test_the_grind_buff_matches_live() -> void:
	var live := _slime()
	BattleManager.player_party.clear()
	BattleManager.enemy_party.clear()
	BattleManager.enemy_party.append(live)
	BattleManager._execute_ability(live, "adapt", [live])
	var grind := _slime()
	_res._resolve_ability(grind, "adapt", [grind])
	assert_gt(live.get_buffed_stat("defense", live.defense), live.defense, "CONTROL: live's Adapt hardened")
	assert_eq(grind.get_buffed_stat("defense", grind.defense), live.get_buffed_stat("defense", live.defense), "one cast gives the same DEF on both engines")
