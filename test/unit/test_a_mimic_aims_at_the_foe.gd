extends GutTest

## Mimic replayed the copied cast with its own self targets and through the knows-it gate, so it was a 10-MP no-op (and, ungated, a self-hit); the grind had no arm (cowir-main 34052/34059, 3 of 4).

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


func _body(who: String, learns: Array, hp: int = 9000) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": who, "max_hp": hp, "max_mp": 200, "attack": 40, "defense": 40, "magic": 40, "magic_defense": 40, "speed": 40})
	add_child_autofree(c)
	c.current_mp = 200
	for a in learns:
		c.learned_abilities.append(a)
	return c


func _live(party: Array, foes: Array) -> void:
	BattleManager.player_party.clear()
	BattleManager.enemy_party.clear()
	for p in party:
		BattleManager.player_party.append(p)
	for f in foes:
		BattleManager.enemy_party.append(f)
	BattleManager._last_ability_cast_id = ""
	BattleManager._last_party_cast_id = ""


func test_the_subject_exposes_what_these_arms_drive() -> void:
	var mimic: Dictionary = JobSystem.get_ability("mimic_ability")
	assert_eq(str(mimic.get("effect", "")), "copy_last_ability", "CONTROL: Mimic still routes to copy_last_ability")
	assert_eq(str(mimic.get("target_type", "")), "self", "CONTROL: Mimic is self-targeted, which is why it cannot reuse its own targets")
	assert_true(BattleManager.has_method("replay_targets"), "the shared replay aim")
	assert_true("_last_party_cast_id" in BattleManager, "live's party-only slot")


func test_live_mimic_turns_a_heros_fire_on_the_hero() -> void:
	var hero := _body("Hero", ["fire"])
	var slime := _body("Slime", ["mimic_ability"])
	_live([hero], [slime])
	BattleManager._execute_ability(hero, "fire", [slime])
	var slime_hp := slime.current_hp
	assert_lt(slime_hp, slime.max_hp, "CONTROL: the Hero's Fire landed on the Slime")
	assert_eq(hero.current_hp, hero.max_hp, "CONTROL: the Hero is unhurt before the Mimic")
	BattleManager._execute_ability(slime, "mimic_ability", [slime])
	assert_lt(hero.current_hp, hero.max_hp, "live's Mimic copies the Fire onto the party")
	assert_eq(slime.current_hp, slime_hp, "and not onto itself")
	assert_eq(slime.current_mp, 190, "and pays only Mimic's 10, the copy is free")


func test_live_mimic_copies_only_a_party_cast() -> void:
	var hero := _body("Hero", [])
	var slime := _body("Slime", ["mimic_ability", "fire"])
	_live([hero], [slime])
	BattleManager._execute_ability(slime, "fire", [hero])
	var hero_hp := hero.current_hp
	assert_lt(hero_hp, hero.max_hp, "CONTROL: the Slime's own Fire landed")
	BattleManager._execute_ability(slime, "mimic_ability", [slime])
	assert_eq(hero.current_hp, hero_hp, "Mimic does not copy its own side's cast")


func test_live_silence_still_stops_the_replay() -> void:
	var hero := _body("Hero", ["fire"])
	var slime := _body("Slime", ["mimic_ability"])
	_live([hero], [slime])
	BattleManager._execute_ability(hero, "fire", [slime])
	slime.add_status("silence", 3)
	BattleManager._replay_last_ability(slime, [slime])
	assert_eq(hero.current_hp, hero.max_hp, "a silenced caster's replay does not come out")


func test_a_grind_mimic_turns_a_heros_fire_on_the_hero() -> void:
	var hero := _body("Hero", ["fire"])
	var slime := _body("Slime", ["mimic_ability"])
	_res._player_party = [hero]
	_res._enemy_party = [slime]
	_res._resolve_ability(hero, "fire", [slime])
	var slime_hp := slime.current_hp
	assert_lt(slime_hp, slime.max_hp, "CONTROL: the Hero's Fire landed on the Slime")
	_res._resolve_ability(slime, "mimic_ability", [slime])
	assert_lt(hero.current_hp, hero.max_hp, "the grind's Mimic copies the Fire onto the party, as live's does")
	assert_eq(slime.current_hp, slime_hp, "and not onto itself")
	assert_eq(slime.current_mp, 190, "and pays only Mimic's 10")
	assert_false(slime.has_status("copy_last_ability"), "and stores no status nothing reads")


func test_a_grind_mimic_copies_only_a_party_cast_and_silence_stops_it() -> void:
	var hero := _body("Hero", ["fire"])
	var slime := _body("Slime", ["mimic_ability", "fire"])
	_res._player_party = [hero]
	_res._enemy_party = [slime]
	_res._resolve_ability(slime, "fire", [hero])
	assert_eq(_res._last_party_cast_id, "", "a foe's cast is not the party's last cast")
	_res._resolve_ability(hero, "fire", [slime])
	var hero_hp := hero.current_hp
	slime.add_status("silence", 3)
	slime.current_mp = 200
	_res._resolve_ability(slime, "mimic_ability", [slime], true)
	assert_eq(hero.current_hp, hero_hp, "a silenced caster's replay does not come out in the grind either")


func test_the_party_cast_does_not_carry_into_the_next_battle() -> void:
	var hero := _body("Hero", ["fire"])
	var slime := _body("Slime", [])
	_res._player_party = [hero]
	_res._enemy_party = [slime]
	_res._resolve_ability(hero, "fire", [slime])
	assert_eq(_res._last_party_cast_id, "fire", "CONTROL: the grind recorded the Hero's Fire")
	_res.resolve_battle([], [])
	assert_eq(_res._last_party_cast_id, "", "a new grind battle forgets it")
	_live([hero], [slime])
	BattleManager._execute_ability(hero, "fire", [slime])
	assert_eq(BattleManager._last_party_cast_id, "fire", "CONTROL: live recorded the Hero's Fire")
	var p: Array[Combatant] = [_body("P", [])]
	var e: Array[Combatant] = [_body("E", [])]
	BattleManager.start_battle(p, e)
	assert_eq(BattleManager._last_party_cast_id, "", "a new live battle forgets it")


func test_replay_targets_match_lives_retarget_picks() -> void:
	var mimic := _body("Mimic", [])
	var low := _body("Low", [], 9000)
	var high := _body("High", [], 9000)
	low.current_hp = 100
	var dead := _body("Dead", [], 9000)
	dead.take_damage(99999)
	var ally := _body("Ally", [], 9000)
	ally.current_hp = 50
	_live([low, high, dead], [mimic, ally])
	var foes: Array = BattleManager.player_party
	var allies: Array = BattleManager.enemy_party
	for tt in ["single_enemy", "last_attacker"]:
		assert_eq(BattleManager.replay_targets(mimic, {"target_type": tt}, allies, foes), [BattleManager._retarget_enemy(mimic, null)], "%s: live's foe retarget pick" % tt)
	assert_eq(BattleManager.replay_targets(mimic, {"target_type": "all_enemies"}, allies, foes), [low, high], "all_enemies: every living foe")
	assert_eq(BattleManager.replay_targets(mimic, {"target_type": "single_ally"}, allies, foes), [BattleManager._retarget_ally(mimic, null)], "single_ally: live's ally retarget pick")
	assert_eq(BattleManager.replay_targets(mimic, {"target_type": "all_allies"}, allies, foes), [mimic, ally], "all_allies: the living allies")
	assert_eq(BattleManager.replay_targets(mimic, {"target_type": "self"}, allies, foes), [mimic], "self: the mimic")
	assert_eq(BattleManager.replay_targets(low, {"target_type": "dead_ally"}, foes, allies), [dead], "dead_ally: a fallen ally")
	assert_eq(BattleManager._retarget_enemy(mimic, null), low, "CONTROL: live's pick is the lowest-HP foe")


func test_a_mimic_costs_the_ap_of_one_slot() -> void:
	var hero := _body("Hero", ["fire"])
	var slime := _body("Slime", ["mimic_ability", "protect"])
	var plain := _body("Plain", ["mimic_ability", "protect"])
	_live([hero], [slime, plain])
	BattleManager._execute_ability(hero, "fire", [slime])
	slime.current_ap = 2
	plain.current_ap = 2
	BattleManager._execute_ability(plain, "protect", [plain])
	BattleManager._execute_ability(slime, "mimic_ability", [slime])
	assert_lt(hero.current_hp, hero.max_hp, "CONTROL: the Mimic's copy came out")
	assert_eq(slime.current_ap, plain.current_ap, "a Mimic and its copy cost the AP of any one-slot action")
