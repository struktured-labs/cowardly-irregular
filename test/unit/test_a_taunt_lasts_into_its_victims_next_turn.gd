extends GutTest
## struktured 2026-12-18: Taunt and Lure "must last beyond one turn, into the taunted hero's next turn at least".
## A duration-1 taunt landed after its victim had acted, and the round tick spent it before the victim's next turn.

const BattleManagerScript = preload("res://src/battle/BattleManager.gd")
const ResolverScript = preload("res://src/autogrind/HeadlessBattleResolver.gd")

var _bm


func before_each() -> void:
	_bm = BattleManagerScript.new()
	add_child_autofree(_bm)


func _unit(cname: String) -> Combatant:
	var c := Combatant.new()
	add_child_autofree(c)
	c.combatant_name = cname
	c.max_hp = 400
	c.current_hp = 400
	c.max_mp = 40
	c.current_mp = 40
	c.is_alive = true
	return c


## A mimic taunts the hero; a slime stands beside it. Returns [hero, mimic, slime].
func _field() -> Array:
	var hero := _unit("Bram")
	var mimic := _unit("Mimic")
	mimic.job = {"id": "monster", "abilities": ["taunt", "lure"]}
	var slime := _unit("Slime")
	_bm.player_party.append(hero)
	_bm.enemy_party.append(mimic)
	_bm.enemy_party.append(slime)
	return [hero, mimic, slime]


## The hero's single-target swing at the slime: the taunter if the taunt still holds, else the slime.
func _swing_lands_on(hero: Combatant, slime: Combatant) -> Combatant:
	return _bm._hero_taunt_lock(hero, slime)


func _taunt_ability(id: String) -> Dictionary:
	var a: Dictionary = JobSystem.get_ability(id)
	assert_eq(str(a.get("effect", "")), "taunt", "CONTROL: %s is a taunt" % id)
	assert_eq(int(a.get("duration", -1)), 1, "CONTROL: %s is authored for one turn" % id)
	return a


func test_a_taunt_landed_after_its_victim_acted_holds_through_its_next_turn() -> void:
	for id in ["taunt", "lure"]:
		_taunt_ability(id)
		var f := _field()
		var hero: Combatant = f[0]
		var mimic: Combatant = f[1]
		var slime: Combatant = f[2]
		hero.spend_restriction_clocks()  # the hero already acted this round
		_bm._execute_ability(mimic, id, [hero])
		assert_true(hero.has_status("taunted_Mimic"), "%s lands" % id)
		hero.end_turn()  # the round tick before the hero's next turn
		assert_eq(_swing_lands_on(hero, slime), mimic, "%s: the hero's NEXT turn still turns on the mimic" % id)
		hero.spend_restriction_clocks()
		hero.end_turn()
		assert_eq(_swing_lands_on(hero, slime), slime, "%s: one turn served, the hero is free again" % id)
		_bm.player_party.clear()
		_bm.enemy_party.clear()


func test_a_taunt_landed_before_its_victim_acted_is_spent_by_that_turn() -> void:
	_taunt_ability("taunt")
	var f := _field()
	var hero: Combatant = f[0]
	var slime: Combatant = f[2]
	_bm._execute_ability(f[1], "taunt", [hero])
	assert_eq(_swing_lands_on(hero, slime), f[1], "the hero's turn this round is the one it holds")
	hero.spend_restriction_clocks()
	hero.end_turn()
	assert_eq(_swing_lands_on(hero, slime), slime, "and it does not also take the turn after")


func test_an_advance_turn_is_held_for_every_swing() -> void:
	var f := _field()
	var hero: Combatant = f[0]
	var slime: Combatant = f[2]
	hero.spend_restriction_clocks()
	_bm._execute_ability(f[1], "taunt", [hero])
	hero.end_turn()
	for i in 3:
		assert_eq(_swing_lands_on(hero, slime), f[1], "Advance swing %d of the taunted turn turns on the mimic" % (i + 1))
		hero.spend_restriction_clocks()


func test_a_turn_the_victim_could_not_take_does_not_spend_it() -> void:
	var f := _field()
	var hero: Combatant = f[0]
	var slime: Combatant = f[2]
	hero.spend_restriction_clocks()
	_bm._execute_ability(f[1], "taunt", [hero])
	for _r in 2:
		hero.end_turn()  # stunned or asleep: rounds pass, the hero never acts
	assert_eq(_swing_lands_on(hero, slime), f[1], "the taunt is still waiting for a turn the hero actually takes")


func test_the_grind_taunt_waits_for_the_same_turn() -> void:
	var res = ResolverScript.new()
	var hero := _unit("Bram")
	var mimic := _unit("Mimic")
	hero.spend_restriction_clocks()
	res._resolve_ability(mimic, "taunt", [hero])
	assert_true(hero.has_status("taunted_Mimic"), "the grind writes the same taunted_<caster> key")
	hero.end_turn()
	assert_true(hero.has_status("taunted_Mimic"), "a grind round that ends before the hero's turn does not spend it either")
	hero.spend_restriction_clocks()
	hero.end_turn()
	assert_false(hero.has_status("taunted_Mimic"), "spent by the hero's turn")
	if res is Node:
		res.free()
