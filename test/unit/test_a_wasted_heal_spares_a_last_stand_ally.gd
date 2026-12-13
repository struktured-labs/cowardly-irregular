extends GutTest

## #397 Dark Knight case: a redirected Cure skips a Last Stand ally above the danger floor; an aimed Cure still heals them.

const BattleManagerScript = preload("res://src/battle/BattleManager.gd")

var _bm = null
var _saved_corruption: Array = []


func before_each() -> void:
	_saved_corruption = GameState.corruption_effects.duplicate()
	GameState.corruption_effects.clear()
	_bm = BattleManagerScript.new()
	add_child_autofree(_bm)


func after_each() -> void:
	GameState.corruption_effects.clear()
	for e in _saved_corruption:
		GameState.corruption_effects.append(str(e))


func _member(cname: String, hp: int, max_hp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": max_hp, "max_mp": 80, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	add_child_autofree(c)
	c.current_hp = hp
	c.current_mp = 80
	c.is_alive = hp > 0
	c.learned_abilities.append_array(["cure"])
	return c


func _last_stand(c: Combatant) -> Combatant:
	c.equipped_passives.append("last_stand")
	return c


func _parties(heroes: Array) -> void:
	_bm.player_party.clear()
	_bm.enemy_party.clear()
	for h in heroes:
		_bm.player_party.append(h)
	_bm.enemy_party.append(_member("Foe", 999, 999))


func test_the_premise_last_stand_is_the_passive_that_rewards_low_hp() -> void:
	assert_true(PassiveSystem.rewards_low_hp(_last_stand(_member("Knight", 50, 400))),
		"Last Stand pays off under 25% HP, so it must read as rewarding low HP")
	assert_false(PassiveSystem.rewards_low_hp(_member("Plain", 50, 400)),
		"an ally with no passive must not read as rewarding low HP")


func test_a_redirected_cure_skips_the_last_stand_ally_for_the_next_one_hurt() -> void:
	var caster := _member("Cleric", 400, 400)
	var guessed_full := _member("Topped Off", 400, 400)
	var knight := _last_stand(_member("Knight", 60, 400))
	var hurt := _member("Rogue", 200, 400)
	_parties([caster, guessed_full, knight, hurt])
	_bm._execute_ability(caster, "cure", [guessed_full])
	assert_eq(knight.current_hp, 60, "the redirect must not heal away the low HP Last Stand wants")
	assert_gt(hurt.current_hp, 200, "the redirect must land on the next ally who needs it")


func test_control_without_last_stand_the_lowest_ally_is_healed() -> void:
	var caster := _member("Cleric", 400, 400)
	var guessed_full := _member("Topped Off", 400, 400)
	var low := _member("Knight", 40, 400)
	var hurt := _member("Rogue", 200, 400)
	_parties([caster, guessed_full, low, hurt])
	_bm._execute_ability(caster, "cure", [guessed_full])
	assert_gt(low.current_hp, 40, "CONTROL: with no Last Stand, the lowest-HP% ally is the redirect")
	assert_eq(hurt.current_hp, 200, "CONTROL: only one ally is healed")


func test_a_cure_aimed_at_the_last_stand_ally_still_heals_them() -> void:
	var caster := _member("Cleric", 400, 400)
	var knight := _last_stand(_member("Knight", 60, 400))
	_parties([caster, knight])
	_bm._execute_ability(caster, "cure", [knight])
	assert_gt(knight.current_hp, 60, "the player aimed at them on purpose, so the heal lands")


func test_a_redirect_with_only_the_last_stand_ally_hurt_holds_and_spends_no_mp() -> void:
	var caster := _member("Cleric", 400, 400)
	var guessed_full := _member("Topped Off", 400, 400)
	var knight := _last_stand(_member("Knight", 60, 400))
	_parties([caster, guessed_full, knight])
	var mp_before := caster.current_mp
	_bm._execute_ability(caster, "cure", [guessed_full])
	assert_eq(knight.current_hp, 60, "the only hurt ally wants to stay low, so the heal must not land on them")
	assert_eq(caster.current_mp, mp_before, "a held heal spends nothing, as when nobody needs it")


func test_a_last_stand_ally_near_death_is_healed_by_the_redirect() -> void:
	var caster := _member("Cleric", 400, 400)
	var guessed_full := _member("Topped Off", 400, 400)
	var knight := _last_stand(_member("Knight", 1, 400))
	_parties([caster, guessed_full, knight])
	assert_lte(knight.get_hp_percentage(), BattleManagerScript.LOW_HP_KIT_REDIRECT_FLOOR_PCT, "premise: the knight is at or below the danger floor")
	_bm._execute_ability(caster, "cure", [guessed_full])
	assert_gt(knight.current_hp, 1, "a Last Stand ally at 1 HP is about to die, so the redirect must heal them")
