extends GutTest

## A grind Cure or Raise whose premise broke spent MP on nobody; live re-aims it, or holds at no cost (MP or AP).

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


func _body(who: String, hp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": who, "max_hp": 4000, "max_mp": 200, "attack": 10, "defense": 10, "magic": 40, "speed": 10})
	add_child_autofree(c)
	c.current_hp = hp
	c.current_mp = c.max_mp
	c.is_alive = hp > 0
	return c


func _cure(caster: Combatant, at: Combatant) -> void:
	_res._execute_action({"type": "ability", "combatant": caster, "ability_id": "cure", "targets": [at]})


func _field(heroes: Array) -> void:
	_res._player_party = heroes
	_res._enemy_party = [_body("Foe", 4000)]


## Asks live with these parties in place; the typed party arrays are filled in place and always restored.
func _as_live(party: Array, ask: Callable):
	var was_party: Array = BattleManager.player_party.duplicate()
	var was_foes: Array = BattleManager.enemy_party.duplicate()
	BattleManager.player_party.assign(party)
	BattleManager.enemy_party.assign(_res._enemy_party)
	var picked = ask.call()
	BattleManager.player_party.assign(was_party)
	BattleManager.enemy_party.assign(was_foes)
	return picked


func test_the_subject_exposes_what_these_arms_drive() -> void:
	assert_true(_res.has_method("_execute_action") and _res.has_method("_retarget_ability_targets"), "the grind's executor and retarget are driven below")
	assert_true(BattleManager.has_method("smart_heal_target") and BattleManager.has_method("smart_revive_target"), "live's shared premise rules, which the grind calls")
	var cure: Dictionary = JobSystem.get_ability("cure")
	assert_eq([str(cure.get("type", "")), str(cure.get("target_type", ""))], ["healing", "single_ally"], "CONTROL: cure is a one-ally heal")


func test_a_cure_at_a_now_full_ally_goes_to_the_one_who_needs_it() -> void:
	var caster := _body("Cleric", 4000)
	var topped := _body("Topped Off", 4000)
	var hurt := _body("Rogue", 1000)
	_field([caster, topped, hurt])
	_cure(caster, topped)
	assert_gt(hurt.current_hp, 1000, "the Cure redirected to the ally who needs it, as live does")
	assert_lt(caster.current_mp, caster.max_mp, "it was a real cast: the MP was paid")


func test_a_cure_with_nobody_hurt_holds_and_spends_no_mp() -> void:
	var caster := _body("Cleric", 4000)
	var fallen := _body("Fallen", 0)
	var full := _body("Full", 4000)
	_field([caster, fallen, full])
	_cure(caster, fallen)
	assert_eq(caster.current_mp, caster.max_mp, "nobody standing needs it, so the Cure holds and spends nothing")
	assert_false(fallen.is_alive, "and a Cure never raises the fallen")


func test_control_a_cure_at_a_hurt_ally_stays_on_them() -> void:
	var caster := _body("Cleric", 4000)
	var aimed := _body("Aimed", 3000)
	var lower := _body("Lower", 500)
	_field([caster, aimed, lower])
	_cure(caster, aimed)
	assert_gt(aimed.current_hp, 3000, "CONTROL: the premise held, so the aimed ally is healed")
	assert_eq(lower.current_hp, 500, "CONTROL: and a lower ally does not steal it")


func test_the_grind_picks_who_live_picks() -> void:
	var caster := _body("Cleric", 4000)
	var topped := _body("Topped Off", 4000)
	var hurt := _body("Rogue", 1000)
	var worse := _body("Bard", 400)
	_field([caster, topped, hurt, worse])
	var live = _as_live([caster, topped, hurt, worse], func(): return BattleManager._smart_retarget_heal(caster, topped))
	assert_true(live == worse, "CONTROL: live sends it to the lowest-HP% ally")
	var grind: Array = _res._retarget_ability_targets(caster, "cure", [topped])
	assert_true(grind.size() == 1 and grind[0] == live, "both engines send the Cure to the same ally")


func test_a_held_cure_keeps_its_ap_and_a_cast_one_pays_it() -> void:
	var caster := _body("Cleric", 4000)
	var fallen := _body("Fallen", 0)
	var full := _body("Full", 4000)
	_field([caster, fallen, full])
	caster.current_ap = 2
	_res._execute_action({"type": "ability", "combatant": caster, "ability_id": "cure", "targets": [fallen], "ap_bill": 1})
	assert_eq(caster.current_ap, 2, "a held Cure costs no AP, as live returns before spend_ap")
	full.current_hp = 1000
	_res._execute_action({"type": "ability", "combatant": caster, "ability_id": "cure", "targets": [full], "ap_bill": 1})
	assert_eq(caster.current_ap, 1, "CONTROL: a Cure that lands pays its AP bill")
	assert_gt(full.current_hp, 1000, "CONTROL: and it healed")


func test_a_raise_at_an_ally_already_standing_lifts_the_one_still_down() -> void:
	var caster := _body("Cleric", 4000)
	var up_again := _body("Up Again", 3000)
	var down := _body("Down", 0)
	_field([caster, up_again, down])
	_res._execute_action({"type": "ability", "combatant": caster, "ability_id": "raise", "targets": [up_again]})
	assert_true(down.is_alive, "the Raise re-aimed at the ally still down, as live does")


func test_a_raise_with_everyone_standing_holds_and_spends_no_mp_or_ap() -> void:
	var caster := _body("Cleric", 4000)
	var up_again := _body("Up Again", 3000)
	_field([caster, up_again])
	caster.current_ap = 2
	_res._execute_action({"type": "ability", "combatant": caster, "ability_id": "raise", "targets": [up_again], "ap_bill": 1})
	assert_eq(caster.current_mp, caster.max_mp, "everyone is standing, so the Raise holds and spends no MP")
	assert_eq(caster.current_ap, 2, "and no AP, as live returns before spend_ap")


func test_the_grind_raises_who_live_raises() -> void:
	var caster := _body("Cleric", 4000)
	var up_again := _body("Up Again", 3000)
	var first_down := _body("First Down", 0)
	var second_down := _body("Second Down", 0)
	_field([caster, up_again, first_down, second_down])
	var live = _as_live([caster, up_again, first_down, second_down], func(): return BattleManager._smart_retarget_revive(caster, up_again))
	assert_true(live == first_down, "CONTROL: live raises the first ally down in party order")
	var grind: Array = _res._retarget_ability_targets(caster, "raise", [up_again])
	assert_true(grind.size() == 1 and grind[0] == live, "both engines raise the same ally")
