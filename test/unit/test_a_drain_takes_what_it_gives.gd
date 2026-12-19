extends GutTest

## An MP drain moves MP: the target loses what the caster gains, never more than it holds, in the live battle and the grind alike.

const ResolverScript := preload("res://src/autogrind/HeadlessBattleResolver.gd")

var _saved_party: Array
var _saved_enemies: Array


func before_each() -> void:
	_saved_party = BattleManager.player_party.duplicate()
	_saved_enemies = BattleManager.enemy_party.duplicate()


func after_each() -> void:
	BattleManager.player_party.assign(_saved_party.filter(func(c): return is_instance_valid(c)))
	BattleManager.enemy_party.assign(_saved_enemies.filter(func(c): return is_instance_valid(c)))


func _combatant(name_str: String, mp: int) -> Combatant:
	var c := Combatant.new()
	autofree(c)
	c.combatant_name = name_str
	c.max_hp = 999999
	c.current_hp = 999999
	c.max_mp = 200
	c.current_mp = mp
	c.attack = 10
	c.magic = 10
	c.defense = 0
	c.is_alive = true
	return c


## [caster MP gained, target MP lost] for one live cast of `id` at a target holding `target_mp`.
func _live(id: String, target_mp: int) -> Array:
	var caster := _combatant("Caster", 50)
	var target := _combatant("Target", target_mp)
	BattleManager.enemy_party.assign([caster] as Array[Combatant])
	BattleManager.player_party.assign([target] as Array[Combatant])
	BattleManager._execute_magic_ability(caster, JobSystem.get_ability(id), [target])
	assert_lt(target.current_hp, target.max_hp, "CONTROL: %s landed damage, so the drain was reached" % id)
	return [caster.current_mp - 50, target_mp - target.current_mp]


## The same for the grind; the grind also pays the cast's cost, which is added back so the two compare.
func _grind(id: String, target_mp: int) -> Array:
	var res = ResolverScript.new()
	var caster := _combatant("Caster", 50)
	var target := _combatant("Target", target_mp)
	res._player_party = [target]
	res._enemy_party = [caster]
	res._resolve_ability(caster, id, [target])
	return [caster.current_mp - 50 + int(JobSystem.get_ability(id).get("mp_cost", 0)), target_mp - target.current_mp]


func test_the_target_loses_what_the_caster_gains() -> void:
	for id in ["masterite_mana_drain", "data_drain"]:
		var drain: int = int(JobSystem.get_ability(id).get("drain_mp", 0))
		assert_gt(drain, 0, "CONTROL: %s authors a drain" % id)
		var got: Array = _live(id, 100)
		assert_eq(got[1], drain, "%s takes its %d MP from the target" % [id, drain])
		assert_eq(got[0], got[1], "%s gives the caster exactly what the target lost" % id)


func test_a_drain_takes_no_more_than_the_target_holds() -> void:
	var drain: int = int(JobSystem.get_ability("data_drain").get("drain_mp", 0))
	var got: Array = _live("data_drain", 3)
	assert_lt(3, drain, "CONTROL: the target holds less than the drain")
	assert_eq(got, [3, 3], "a target with 3 MP loses 3 and the caster gains 3")
	assert_eq(_live("data_drain", 0), [0, 0], "a target with no MP gives nothing")


func test_the_grind_moves_the_same_mp() -> void:
	for mp in [100, 3, 0]:
		assert_eq(_grind("data_drain", mp), _live("data_drain", mp), "the grind and the game drain alike at %d target MP" % mp)
