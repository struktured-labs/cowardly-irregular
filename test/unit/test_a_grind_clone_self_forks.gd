extends GutTest

## Clone Self (rogue_process, in the futuristic pool) forks a copy in live; the grind had no arm and stored an unread status. Now both build the clone through BattleEnemySpawner.build_summon, under the same field cap (cowir-main 34052, 4 of 4).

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
	if _guard != null:
		_guard.restore()


func _process() -> Combatant:
	var c: Combatant = BattleEnemySpawner.build_summon("rogue_process", [])
	add_child_autofree(c)
	c.remove_meta("summoned")
	c.max_mp = 200
	c.current_mp = 200
	return c


func _hero() -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": "Hero", "max_hp": 9000, "max_mp": 50, "attack": 40, "defense": 40, "magic": 40, "speed": 40})
	add_child_autofree(c)
	return c


func _free_clones() -> void:
	for e in _res._enemy_party:
		if is_instance_valid(e) and not e.is_inside_tree():
			e.free()


func test_the_subject_exposes_what_these_arms_drive() -> void:
	assert_eq(str(JobSystem.get_ability("clone_self").get("effect", "")), "summon_clone", "CONTROL: Clone Self still routes to summon_clone")
	assert_true(BattleEnemySpawner.build_summon("rogue_process", []) is Combatant, "the shared build makes a rogue_process")
	assert_eq(BattleManager.MAX_FIELD_ENEMIES, 5, "CONTROL: the field cap the arms fill")


func test_a_grind_clone_self_forks_a_copy_like_live() -> void:
	var parent := _process()
	_res._player_party = [_hero()]
	_res._enemy_party = [parent]
	_res._resolve_ability(parent, "clone_self", [parent])
	assert_eq(_res._enemy_party.size(), 2, "the grind's Clone Self adds one body to the enemy side, as live's does")
	var clone = _res._enemy_party[1]
	assert_eq(str(clone.get_meta("monster_type", "")), "rogue_process", "the clone is the same species")
	assert_true(bool(clone.get_meta("summoned", false)), "and is marked summoned, as BattleScene marks it")
	assert_eq(clone.combatant_name, "Rogue Process A", "named the way live names a summon beside its parent")
	assert_true(clone.knows_ability("clone_self"), "and carries its species' kit")
	assert_false(parent.has_status("summon_clone"), "and the caster stores no status nothing reads")
	_free_clones()


func test_a_full_field_takes_no_clone() -> void:
	var parent := _process()
	var field: Array = [parent]
	for i in 4:
		field.append(_process())
	_res._player_party = [_hero()]
	_res._enemy_party = field
	_res._resolve_ability(parent, "clone_self", [parent])
	assert_eq(_res._enemy_party.size(), 5, "five living enemies: no room, as live's cap refuses")
	field[4].take_damage(999999)
	assert_false(field[4].is_alive, "CONTROL: one of the five is down")
	parent.current_mp = 200
	_res._resolve_ability(parent, "clone_self", [parent])
	assert_eq(_res._enemy_party.size(), 6, "a fallen enemy frees its place, as live counts only the living")
	_free_clones()


func test_a_clone_pays_like_its_parent() -> void:
	var parent := _process()
	_res._player_party = [_hero()]
	_res._enemy_party = [parent]
	var alone: int = int(_res._build_results(true).get("exp_gained", 0))
	assert_gt(alone, 0, "CONTROL: a rogue_process pays EXP")
	_res._resolve_ability(parent, "clone_self", [parent])
	var with_clone: int = int(_res._build_results(true).get("exp_gained", 0))
	assert_eq(with_clone, alone * 2, "a clone pays its species' reward, as live pays every body in enemy_party")
	_free_clones()


func test_a_body_with_no_species_does_not_fork() -> void:
	var body := _hero()
	body.current_mp = 50
	_res._player_party = []
	_res._enemy_party = [body]
	_res._resolve_ability(body, "clone_self", [body])
	assert_eq(_res._enemy_party.size(), 1, "live forks only a caster with a monster_type, and so does the grind")
