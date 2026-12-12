extends GutTest

## A grind Esuna at an ally already cured spent MP and AP on nothing; it now follows live's cleanse premise, or holds.

const ResolverScript = preload("res://src/autogrind/HeadlessBattleResolver.gd")

var _res
var _saved_corruption: Array = []


func before_each() -> void:
	_saved_corruption = GameState.corruption_effects.duplicate()
	GameState.corruption_effects.clear()
	_res = ResolverScript.new()
	_res.use_live_enemy_ladder = false


func after_each() -> void:
	GameState.corruption_effects.clear()
	for e in _saved_corruption:
		GameState.corruption_effects.append(str(e))


func _body(who: String) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": who, "max_hp": 400, "max_mp": 80, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	add_child_autofree(c)
	c.current_mp = 80
	c.current_ap = 2
	return c


func _field(heroes: Array) -> void:
	_res._player_party = heroes
	_res._enemy_party = [_body("Foe")]


func _esuna(caster: Combatant, at: Combatant, bill: int = 0) -> void:
	_res._execute_action({"type": "ability", "combatant": caster, "ability_id": "esuna", "targets": [at], "ap_bill": bill})


func test_the_subject_exposes_what_these_arms_drive() -> void:
	assert_true(_res.has_method("_execute_action") and _res.has_method("_retarget_ability_targets"), "the grind's executor and retarget are driven below")
	assert_true(BattleManager.has_method("smart_cleanse_target"), "live's cleanse premise rule, which the grind calls")
	assert_eq(str(JobSystem.get_ability("esuna").get("effect", "")), "cleanse", "CONTROL: esuna is the one-ally cleanse")


func test_a_grind_esuna_at_an_ally_already_cured_lifts_the_one_still_ailing() -> void:
	var caster := _body("Cleric")
	var cured := _body("Cured")
	var poisoned := _body("Poisoned")
	poisoned.add_status("poison", 3)
	_field([caster, cured, poisoned])
	_esuna(caster, cured)
	assert_false(poisoned.has_status("poison"), "the grind's Esuna found the ally still ailing, as live does")


func test_a_grind_esuna_with_nobody_ailing_holds_and_spends_no_mp_or_ap() -> void:
	var caster := _body("Cleric")
	var cured := _body("Cured")
	_field([caster, cured])
	_esuna(caster, cured, 1)
	assert_eq(caster.current_mp, 80, "nobody is ailing, so the Esuna holds and spends no MP")
	assert_eq(caster.current_ap, 2, "and no AP, as live returns before spend_ap")


func test_control_a_grind_esuna_at_an_ailing_ally_stays_and_pays() -> void:
	var caster := _body("Cleric")
	var aimed := _body("Aimed")
	var other := _body("Other")
	aimed.add_status("blind", 3)
	other.add_status("poison", 3)
	_field([caster, aimed, other])
	_esuna(caster, aimed, 1)
	assert_false(aimed.has_status("blind"), "CONTROL: the premise held, so the aimed ally is cleansed")
	assert_true(other.has_status("poison"), "CONTROL: and nobody else is")
	assert_lt(caster.current_mp, 80, "CONTROL: a real cast pays its MP")
	assert_eq(caster.current_ap, 1, "CONTROL: and its AP")
