extends GutTest

## A taunt is stored as taunted_<taunter>, so no rule could test for it: the status dial never offered it, and an exact-name match could never be true of it. "Taunted" is now one dialable status that matches any taunter, in autobattle and grind rules alike.

const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")

var _guard = null
var _saved_persist := false


func before_each() -> void:
	_guard = BattleStateGuard.new()
	_guard.snapshot()
	_saved_persist = AutobattleSystem._test_disable_persistence
	AutobattleSystem._test_disable_persistence = true


func after_each() -> void:
	AutobattleSystem._test_disable_persistence = _saved_persist
	if _guard != null:
		_guard.restore()


func _body(who: String) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": who, "max_hp": 500, "max_mp": 50, "attack": 20, "defense": 20, "magic": 20, "speed": 20})
	add_child_autofree(c)
	return c


## [hero, crow], staged as a live battle.
func _stage() -> Array:
	var hero := _body("Hero")
	var crow := _body("Crow")
	BattleManager.player_party.clear()
	BattleManager.enemy_party.clear()
	BattleManager.player_party.append(hero)
	BattleManager.enemy_party.append(crow)
	return [hero, crow]


func test_the_subject_exposes_what_these_arms_drive() -> void:
	assert_true(Combatant.new().has_method("has_status_named"), "the rule-side status test")
	assert_true(AutobattleSystem.has_method("_evaluate_grid_condition"), "autobattle's rule evaluator")
	assert_true(AutogrindSystem.has_method("_evaluate_party_condition"), "the grind's rule evaluator")


func test_the_status_dial_offers_taunted() -> void:
	var vocab: Array = AutobattleGridEditor.payload_vocabulary("status")
	assert_gt(vocab.size(), 5, "CONTROL: the derived status list is real (%s)" % [vocab])
	assert_true(vocab.has("taunted"), "a status Provoke, Taunt and Lure all apply must be dialable: %s" % [vocab])


func test_a_taunted_hero_satisfies_has_status_taunted() -> void:
	var f := _stage()
	f[0].add_status("taunted_Crow", 1)
	assert_true(AutobattleSystem._evaluate_grid_condition(f[0], {"type": "has_status", "status": "taunted"}), "has_status taunted is true of a hero the Crow taunted")
	assert_false(AutobattleSystem._evaluate_grid_condition(f[0], {"type": "not_has_status", "status": "taunted"}), "and not_has_status taunted is false")


func test_control_an_untaunted_hero_does_not() -> void:
	var f := _stage()
	f[0].add_status("stun", 1)
	assert_false(AutobattleSystem._evaluate_grid_condition(f[0], {"type": "has_status", "status": "taunted"}), "CONTROL: a stunned hero is not taunted")
	assert_true(AutobattleSystem._evaluate_grid_condition(f[0], {"type": "has_status", "status": "stun"}), "CONTROL: an exact status still matches exactly")


func test_a_provoked_foe_satisfies_enemy_has_status_taunted() -> void:
	var f := _stage()
	assert_false(AutobattleSystem._evaluate_grid_condition(f[0], {"type": "enemy_has_status", "status": "taunted"}), "CONTROL: false before the Provoke")
	f[1].add_status("taunted_Hero", 2)
	assert_true(AutobattleSystem._evaluate_grid_condition(f[0], {"type": "enemy_has_status", "status": "taunted"}), "true once a foe is provoked")


func test_a_grind_rule_sees_a_taunted_member() -> void:
	var hero := _body("Hero")
	hero.job = JobSystem.get_job("fighter")
	var cond := {"type": "member_status", "member": "fighter", "value": "taunted"}
	assert_false(AutogrindSystem._evaluate_party_condition([hero], cond), "CONTROL: false before the taunt")
	hero.add_status("taunted_Crow", 1)
	assert_true(AutogrindSystem._evaluate_party_condition([hero], cond), "a grind rule naming taunted fires for a taunted member")
