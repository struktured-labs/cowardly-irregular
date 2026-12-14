extends GutTest

## Rules Lawyer (meta_knight) refunds the last cast's MP to its caster. Live recorded the Lawyer's own cast first, so it cited itself; the grind had no arm or tracker (cowir-main 34052, 2 of 4).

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


func _body(who: String, learns: Array) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": who, "max_hp": 9000, "max_mp": 200, "attack": 40, "defense": 40, "magic": 40, "magic_defense": 40, "speed": 40})
	add_child_autofree(c)
	c.current_mp = 200
	for a in learns:
		c.learned_abilities.append(a)
	return c


func test_the_subject_exposes_what_these_arms_drive() -> void:
	assert_eq(str(JobSystem.get_ability("rules_lawyer").get("effect", "")), "negate_last_ability", "CONTROL: Rules Lawyer still routes to negate_last_ability")
	assert_eq(int(JobSystem.get_ability("fire").get("mp_cost", 0)), 8, "CONTROL: Fire costs the 8 MP the refund arms read")
	assert_true(BattleManager.has_method("records_as_last_cast"), "the shared last-cast predicate")


func test_live_rules_lawyer_refunds_the_cast_before_it_not_itself() -> void:
	var mage := _body("Mage", ["fire"])
	var knight := _body("Knight", ["rules_lawyer"])
	BattleManager.player_party.clear()
	BattleManager.enemy_party.clear()
	BattleManager.player_party.append(mage)
	BattleManager.enemy_party.append(knight)
	BattleManager._execute_ability(mage, "fire", [knight])
	assert_eq(mage.current_mp, 192, "CONTROL: Fire cost the Mage 8")
	BattleManager._execute_ability(knight, "rules_lawyer", [knight])
	assert_eq(mage.current_mp, 200, "live's Rules Lawyer refunds the Mage's Fire")
	assert_eq(knight.current_mp, 185, "and does not refund its own 15")


func test_a_grind_rules_lawyer_refunds_the_cast_before_it() -> void:
	var mage := _body("Mage", ["fire"])
	var knight := _body("Knight", ["rules_lawyer"])
	_res._player_party = [mage]
	_res._enemy_party = [knight]
	_res._resolve_ability(mage, "fire", [knight])
	assert_eq(mage.current_mp, 192, "CONTROL: Fire cost the Mage 8")
	_res._resolve_ability(knight, "rules_lawyer", [knight])
	assert_eq(mage.current_mp, 200, "the grind's Rules Lawyer refunds the Mage's Fire, as live's does")
	assert_eq(knight.current_mp, 185, "and does not refund its own 15")
	assert_false(knight.has_status("negate_last_ability"), "and stores no status nothing reads")


func test_a_counter_is_not_the_last_cast() -> void:
	var mage := _body("Mage", ["fire"])
	_res._player_party = [mage]
	_res._enemy_party = []
	_res._resolve_ability(mage, "fire", [mage], true)
	assert_eq(_res._last_cast_id, "", "a free counter is not recorded, as live's counters bypass the tracker")


func test_the_last_cast_does_not_carry_into_the_next_battle() -> void:
	var mage := _body("Mage", ["fire"])
	var knight := _body("Knight", ["rules_lawyer"])
	_res._player_party = [mage]
	_res._enemy_party = [knight]
	_res._resolve_ability(mage, "fire", [knight])
	assert_eq(_res._last_cast_id, "fire", "CONTROL: the Fire was recorded")
	_res.resolve_battle([], [])
	assert_eq(_res._last_cast_id, "", "a new battle forgets the last fight's cast")
	assert_null(_res._last_cast_caster, "and its caster")
