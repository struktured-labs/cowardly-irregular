extends GutTest
## struktured, 2026-12-23: "steal should not require mp for the rogue", "mug should (as it does)". MP was all that stopped a second Steal,
## so the pockets run out instead: one landed steal an enemy a battle, in both engines, and an autobattle rule moves on.

const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
const Resolver := preload("res://src/autogrind/HeadlessBattleResolver.gd")
const SoundState := preload("res://test/unit/helpers/sound_state.gd")

var _guard = null
var _gold: int
var _log: Array = []


func before_each() -> void:
	_guard = BattleStateGuard.new()
	_guard.snapshot()
	_gold = GameState.party_gold
	_log = []
	BattleManager.battle_log_message.connect(_on_log)


func after_each() -> void:
	BattleManager.battle_log_message.disconnect(_on_log)
	GameState.party_gold = _gold
	_guard.restore()


func after_all() -> void:
	SoundState.restore()


func _on_log(line: String) -> void:
	_log.append(line)


func _unit(who: String, job: String = "", hp: int = 500) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": who, "max_hp": hp, "max_mp": 40, "attack": 10, "defense": 10, "magic": 10, "magic_defense": 10, "speed": 10})
	if job != "":
		c.job = {"id": job, "abilities": ["steal", "mug", "backstab"]}
	add_child_autofree(c)
	return c


func _sure() -> Dictionary:
	var a: Dictionary = JobSystem.get_ability("steal").duplicate(true)
	a["success_rate"] = 1.0
	return a


func _field(foes: Array) -> Combatant:
	var rogue := _unit("Rogue", "rogue")
	BattleManager.player_party.assign([rogue])
	BattleManager.enemy_party.assign(foes)
	BattleManager.turbo_mode = true
	return rogue


func test_steal_costs_nothing_and_mug_does() -> void:
	var rogue := _field([])
	assert_eq(JobSystem.get_ability_mp_cost(rogue, "steal"), 0, "Steal is free")
	assert_gt(JobSystem.get_ability_mp_cost(rogue, "mug"), 0, "Mug still costs")
	rogue.current_mp = 0
	assert_true(JobSystem.can_use_ability(rogue, "steal"), "a Rogue with no MP can still steal")
	assert_false(JobSystem.can_use_ability(rogue, "mug"), "but not mug")


func test_an_enemy_is_robbed_once_in_a_live_battle() -> void:
	var slime := _unit("Slime")
	var rogue := _field([slime])
	GameState.party_gold = 1000
	BattleManager._execute_support_ability(rogue, _sure(), [slime])
	var after: int = GameState.party_gold
	assert_gt(after, 1000, "CONTROL: the first steal pays")
	for i in 5:
		BattleManager._execute_support_ability(rogue, _sure(), [slime])
	assert_eq(GameState.party_gold, after, "the pockets are empty")
	assert_true(_log.any(func(l): return l.contains("nothing left to steal")), "and the log says so")


func test_an_enemy_is_robbed_once_in_a_grind() -> void:
	var slime := _unit("Slime")
	var rogue := _unit("Rogue", "rogue")
	var r = Resolver.new()
	r._player_party = [rogue]
	r._enemy_party = [slime]
	r._roll_steal(rogue, _sure(), [slime], 1.0)
	var first: int = r._stolen_gold
	assert_gt(first, 0, "CONTROL: the first steal pays")
	for i in 5:
		r._roll_steal(rogue, _sure(), [slime], 1.0)
	assert_eq(r._stolen_gold, first, "a grind cannot farm one slime")


func test_both_engines_forget_it_at_the_next_battle() -> void:
	assert_has(BattleManager.PER_BATTLE_METAS, "_robbed")
	assert_has(Resolver.PER_BATTLE_METAS, "_robbed")


func test_a_rule_robs_the_next_one_then_moves_on() -> void:
	var slime := _unit("Slime", "", 500)
	var bat := _unit("Bat", "", 300)
	var rogue := _field([slime, bat])
	var rule := {"conditions": [{"type": "always"}], "actions": [{"type": "ability", "id": "steal", "target": "highest_hp_enemy"}], "enabled": true}
	assert_eq(AutobattleSystem._resolve_ability_targets(rogue, "steal", "highest_hp_enemy"), [slime], "CONTROL: the one the rule asks for")
	slime.set_meta("_robbed", true)
	assert_eq(AutobattleSystem._resolve_ability_targets(rogue, "steal", "highest_hp_enemy"), [bat], "robbed already, so the other")
	assert_true(AutobattleSystem._rule_is_performable(rogue, rule), "there is still someone to rob")
	bat.set_meta("_robbed", true)
	assert_false(AutobattleSystem._rule_is_performable(rogue, rule), "all robbed: 'always steal' must not pin the Rogue for the rest of the fight")


func test_no_preset_guards_steal_with_mp() -> void:
	var seen := 0
	for t in JSON.parse_string(FileAccess.get_file_as_string("res://data/autobattle_rule_templates.json"))["templates"]:
		for rule in t.get("rules", []):
			if rule["actions"].any(func(a): return a.get("id", "") == "steal"):
				seen += 1
				assert_false(rule["conditions"].any(func(c): return str(c.get("type", "")).begins_with("mp_")), "%s waits for MP to do a free thing" % t.get("id", "?"))
	assert_gt(seen, 1, "CONTROL: presets that steal")
