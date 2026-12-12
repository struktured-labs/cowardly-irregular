extends GutTest

## A queued Pray at an ally already full of MP restored nothing; it now finds the one lowest on MP, live and grind alike.

const BattleManagerScript = preload("res://src/battle/BattleManager.gd")
const ResolverScript = preload("res://src/autogrind/HeadlessBattleResolver.gd")

var _bm = null
var _res = null
var _saved_corruption: Array = []


func before_each() -> void:
	_saved_corruption = GameState.corruption_effects.duplicate()
	GameState.corruption_effects.clear()
	_bm = BattleManagerScript.new()
	add_child_autofree(_bm)
	_res = ResolverScript.new()
	_res.use_live_enemy_ladder = false


func after_each() -> void:
	GameState.corruption_effects.clear()
	for e in _saved_corruption:
		GameState.corruption_effects.append(str(e))


func _member(cname: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 400, "max_mp": 60, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	add_child_autofree(c)
	c.current_mp = mp
	c.current_ap = 2
	c.learned_abilities.append("pray")
	return c


func _live(heroes: Array, caster: Combatant, at: Combatant) -> void:
	_bm.player_party.clear()
	_bm.enemy_party.clear()
	for h in heroes:
		_bm.player_party.append(h)
	_bm.enemy_party.append(_member("Foe", 0))
	_bm._execute_ability(caster, "pray", [at])


func _grind(heroes: Array, caster: Combatant, at: Combatant) -> void:
	_res._player_party = heroes
	_res._enemy_party = [_member("Foe", 0)]
	_res._execute_action({"type": "ability", "combatant": caster, "ability_id": "pray", "targets": [at], "ap_bill": 0})


func test_the_subject_exposes_what_these_arms_drive() -> void:
	assert_true(_bm.has_method("smart_mp_target"), "live's MP-restore premise rule")
	assert_true(_res.has_method("_execute_action") and _res.has_method("_retarget_ability_targets"), "the grind's executor and retarget")
	assert_eq(str(JobSystem.get_ability("pray").get("type", "")), "mp_restore", "CONTROL: pray is the MP restore these arms cast")
	assert_eq(str(JobSystem.get_ability("pray").get("target_type", "")), "single_ally", "CONTROL: and it is one-ally")


func test_a_live_pray_at_a_full_ally_reaches_the_one_lowest_on_mp() -> void:
	var cleric := _member("Cleric", 60)
	var full := _member("Full", 60)
	var low := _member("Low", 30)
	var dry := _member("Dry", 0)
	_live([cleric, full, low, dry], cleric, full)
	assert_gt(dry.current_mp, 0, "the Pray went to the ally lowest on MP")
	assert_eq(low.current_mp, 30, "and only to them")


func test_a_grind_pray_at_a_full_ally_reaches_the_one_lowest_on_mp() -> void:
	var cleric := _member("Cleric", 60)
	var full := _member("Full", 60)
	var low := _member("Low", 30)
	var dry := _member("Dry", 0)
	_grind([cleric, full, low, dry], cleric, full)
	assert_gt(dry.current_mp, 0, "the grind's Pray went to the ally lowest on MP, as live does")
	assert_eq(low.current_mp, 30, "and only to them")


func test_a_fallen_ally_out_of_mp_is_not_who_a_pray_reaches() -> void:
	var cleric := _member("Cleric", 60)
	var full := _member("Full", 60)
	var fallen := _member("Fallen", 0)
	var low := _member("Low", 30)
	fallen.current_hp = 0
	fallen.is_alive = false
	_live([cleric, full, fallen, low], cleric, full)
	assert_eq(fallen.current_mp, 0, "a fallen ally is not restored")
	assert_gt(low.current_mp, 30, "the living ally short of MP is")


func test_control_a_pray_at_an_ally_short_of_mp_stays_on_them() -> void:
	var cleric := _member("Cleric", 60)
	var aimed := _member("Aimed", 40)
	var dry := _member("Dry", 0)
	_live([cleric, aimed, dry], cleric, aimed)
	assert_gt(aimed.current_mp, 40, "CONTROL: live keeps a Pray on an ally still short of MP")
	assert_eq(dry.current_mp, 0, "CONTROL: even when another is lower")
	var g_aimed := _member("Aimed", 40)
	var g_dry := _member("Dry", 0)
	_grind([cleric, g_aimed, g_dry], cleric, g_aimed)
	assert_gt(g_aimed.current_mp, 40, "CONTROL: so does the grind")
	assert_eq(g_dry.current_mp, 0, "CONTROL: grind, even when another is lower")
