extends GutTest

## A queued Esuna whose ally was cured first spent its MP on "no ailments to cleanse"; it now finds the one still ailing, or holds.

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


func _member(cname: String) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 400, "max_mp": 80, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	add_child_autofree(c)
	c.current_mp = 80
	c.learned_abilities.append("esuna")
	return c


func _parties(heroes: Array) -> void:
	_bm.player_party.clear()
	_bm.enemy_party.clear()
	for h in heroes:
		_bm.player_party.append(h)
	_bm.enemy_party.append(_member("Foe"))


func test_the_subject_exposes_what_these_arms_drive() -> void:
	assert_eq(str(JobSystem.get_ability("esuna").get("effect", "")), "cleanse", "CONTROL: esuna is the cleanse these arms cast")
	assert_eq(str(JobSystem.get_ability("esuna").get("target_type", "")), "single_ally", "CONTROL: and it is one-ally")
	assert_true(BattleManagerScript.ESUNA_AILMENTS.has("poison") and BattleManagerScript.ESUNA_AILMENTS.has("blind"), "CONTROL: poison and blind are ailments it lifts")


func test_an_esuna_at_an_ally_already_cured_lifts_the_one_still_ailing() -> void:
	var caster := _member("Cleric")
	var cured := _member("Cured")
	var poisoned := _member("Poisoned")
	poisoned.add_status("poison", 3)
	_parties([caster, cured, poisoned])
	_bm._execute_ability(caster, "esuna", [cured])
	assert_false(poisoned.has_status("poison"), "the Esuna found the ally still ailing")


func test_an_esuna_with_nobody_ailing_holds_and_spends_no_mp() -> void:
	var caster := _member("Cleric")
	var cured := _member("Cured")
	_parties([caster, cured])
	var mp_before := caster.current_mp
	_bm._execute_ability(caster, "esuna", [cured])
	assert_eq(caster.current_mp, mp_before, "nobody is ailing, so the Esuna holds and spends nothing")


func test_control_an_esuna_at_an_ailing_ally_stays_on_them() -> void:
	var caster := _member("Cleric")
	var aimed := _member("Aimed")
	var other := _member("Other")
	aimed.add_status("blind", 3)
	other.add_status("poison", 3)
	_parties([caster, aimed, other])
	_bm._execute_ability(caster, "esuna", [aimed])
	assert_false(aimed.has_status("blind"), "CONTROL: the premise held, so the aimed ally is cleansed")
	assert_true(other.has_status("poison"), "CONTROL: and nobody else is")
	assert_lt(caster.current_mp, 80, "CONTROL: a real cast pays its MP")


func test_a_doom_count_is_an_ailment_the_redirect_sees() -> void:
	var caster := _member("Cleric")
	var cured := _member("Cured")
	var doomed := _member("Doomed")
	doomed.doom_counter = 3
	_parties([caster, cured, doomed])
	_bm._execute_ability(caster, "esuna", [cured])
	assert_eq(doomed.doom_counter, 0, "the cleanse executor lifts doom, so the redirect must see it too")
