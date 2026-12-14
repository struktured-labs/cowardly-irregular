extends GutTest

## Five support effects live resolves had no grind branch, so the grind stored the effect NAME as a status nothing reads (cowir-main 33853): deprecate, remove_element, reassign, and Guardian's Brave and Default.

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


func _body(who: String, learns: String) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": who, "max_hp": 900, "max_mp": 200, "attack": 40, "defense": 40, "magic": 40, "magic_defense": 40, "speed": 40})
	add_child_autofree(c)
	c.current_mp = 200
	c.learned_abilities.append(learns)
	return c


func _pair(learns: String) -> Array:
	var foe := _body("Foe", learns)
	var hero := _body("Hero", learns)
	_res._player_party = [hero]
	_res._enemy_party = [foe]
	return [foe, hero]


func _stats(c: Combatant) -> Array:
	return [c.get_buffed_stat("attack", c.attack), c.get_buffed_stat("defense", c.defense), c.get_buffed_stat("magic", c.magic), c.get_buffed_stat("speed", c.speed)]


func test_the_subject_exposes_what_these_arms_drive() -> void:
	var want := {"deprecate": "ability_weaken", "remove_element": "dispel_one", "reassign": "random_stat_change", "brave": "brave_actions", "default": "default_stance"}
	for id in want:
		assert_eq(str(JobSystem.get_ability(id).get("effect", "")), want[id], "CONTROL: %s still routes to %s" % [id, want[id]])
	assert_true(_res.has_method("_resolve_ability"), "the grind's ability resolver")


func test_deprecate_lowers_attack_and_magic() -> void:
	var p := _pair("deprecate")
	var hero: Combatant = p[1]
	var before := _stats(hero)
	_res._resolve_ability(p[0], "deprecate", [hero])
	var after := _stats(hero)
	assert_lt(after[0], before[0], "deprecate lowers ATK in a grind as live does")
	assert_lt(after[2], before[2], "and MAG")
	assert_false(hero.has_status("ability_weaken"), "and stores no status nothing reads")


func test_remove_element_strips_a_buff() -> void:
	var p := _pair("remove_element")
	var hero: Combatant = p[1]
	hero.add_buff("Test Ward", "defense", 1.5, 3)
	var def0 = hero.get_buffed_stat("defense", hero.defense)
	assert_gt(def0, hero.defense, "CONTROL: the buff is up before the cast")
	_res._resolve_ability(p[0], "remove_element", [hero])
	assert_eq(hero.get_buffed_stat("defense", hero.defense), hero.defense, "remove_element strips the only buff in a grind as live does")
	assert_false(hero.has_status("dispel_one"), "and stores no status nothing reads")


func test_reassign_moves_exactly_one_stat() -> void:
	var p := _pair("reassign")
	var foe: Combatant = p[0]
	var before := _stats(foe)
	_res._resolve_ability(foe, "reassign", [foe])
	var after := _stats(foe)
	var moved := 0
	for i in 4:
		if after[i] != before[i]:
			moved += 1
	assert_eq(moved, 1, "reassign moves one of ATK/DEF/MAG/SPD in a grind as live does: %s -> %s" % [before, after])
	assert_false(foe.has_status("random_stat_change"), "and stores no status nothing reads")


func test_brave_grants_ap() -> void:
	var p := _pair("brave")
	var hero: Combatant = p[1]
	hero.current_ap = 0
	_res._resolve_ability(hero, "brave", [hero])
	assert_eq(hero.current_ap, 2, "Brave grants +2 AP in a grind as live does")
	assert_false(hero.has_status("brave_actions"), "and stores no status nothing reads")


func test_default_takes_a_defensive_stance() -> void:
	var p := _pair("default")
	var hero: Combatant = p[1]
	hero.is_defending = false
	_res._resolve_ability(hero, "default", [hero])
	assert_true(hero.is_defending, "Default defends in a grind as live does")
	assert_false(hero.has_status("default_stance"), "and stores no status nothing reads")
