extends GutTest

## Adaptive Slime, the autogrind meta-boss, picks Counter on its own turn; the grind runs live's ladder but never recorded who struck it, so it swung at the frailest.

const ResolverScript = preload("res://src/autogrind/HeadlessBattleResolver.gd")

var _res
var _saved_corruption: Array = []


func before_each() -> void:
	_saved_corruption = GameState.corruption_effects.duplicate()
	GameState.corruption_effects.clear()
	_res = ResolverScript.new()


func after_each() -> void:
	GameState.corruption_effects.clear()
	for e in _saved_corruption:
		GameState.corruption_effects.append(str(e))


func _body(who: String, hp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": who, "max_hp": hp, "max_mp": 80, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	add_child_autofree(c)
	c.current_mp = 80
	c.current_ap = 2
	return c


## [fighter, mage, slime]: a sturdy Fighter, a frail Mage, and a slime that can take any hit.
func _field() -> Array:
	var fighter := _body("Fighter", 900)
	var mage := _body("Mage", 100)
	var slime := _body("Slime", 99999)
	_res._player_party = [fighter, mage]
	_res._enemy_party = [slime]
	return [fighter, mage, slime]


## Who live's ladder aims the slime's Counter at, 20 times over; a guess right by luck cannot pass all 20.
func _counter_picks(slime: Combatant, party: Array) -> Array:
	var picks: Array = []
	for i in 20:
		picks.append(BattleManager._choose_target(slime, party, JobSystem.get_ability("counter")))
	return picks


func test_the_subject_exposes_what_these_arms_drive() -> void:
	assert_true(_res.has_method("_resolve_attack") and _res.has_method("_resolve_ability"), "the grind's swing and spell are driven below")
	assert_true(BattleManager.has_method("_choose_target") and "STRUCK_BY_META" in BattleManager, "live's chooser and the key it reads")
	assert_eq(str(JobSystem.get_ability("counter").get("target_type", "")), "last_attacker", "CONTROL: Counter answers its last attacker")


func test_a_grind_counter_answers_the_fighter_who_struck() -> void:
	var f: Array = _field()
	_res._resolve_attack(f[0], f[2])
	var picks := _counter_picks(f[2], [f[0], f[1]])
	assert_eq(picks.count(f[0]), 20, "the slime's Counter answers the Fighter who struck, not the frailer Mage (%d of 20)" % picks.count(f[0]))


func test_a_grind_counter_answers_a_spell_too() -> void:
	var f: Array = _field()
	_res._resolve_ability(f[1], "fire", [f[2]], true)
	var picks := _counter_picks(f[2], [f[0], f[1]])
	assert_eq(picks.count(f[1]), 20, "a grind Fire is an attack on the slime too (%d of 20)" % picks.count(f[1]))


func test_control_an_unstruck_slime_keeps_the_usual_aim() -> void:
	var f: Array = _field()
	var picks := _counter_picks(f[2], [f[0], f[1]])
	assert_gt(picks.count(f[1]), 0, "CONTROL: nobody struck it, so the usual pick still leans on the frail Mage")
