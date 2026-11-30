extends GutTest

## The companion as a battle guest: built from the save, on the player side without being a party
## member. Nothing here depends on CompanionData.ENABLE_BATTLE_GUEST: the guest is handed to the
## engine directly, so the rules hold the day the flag is turned on.

var _battle = null
var _state = null
var _saved_debug_unlock: bool = false
var _saved_persist: bool = false
var _saved_enabled: Dictionary = {}


func before_each() -> void:
	_battle = load("res://test/unit/helpers/battle_state.gd").new()
	_battle.snapshot()
	_state = load("res://test/unit/helpers/companion_state.gd").new()
	_state.snapshot()
	_saved_debug_unlock = GameState.debug_all_pcs_unlocked
	_saved_persist = AutobattleSystem._test_disable_persistence
	_saved_enabled = AutobattleSystem.autobattle_enabled.duplicate()
	AutobattleSystem._test_disable_persistence = true
	GameState.story_flags = {}
	GameState.companion = CompanionData.default_state()
	GameState.join_companion()


func after_each() -> void:
	AutobattleSystem.autobattle_enabled = _saved_enabled
	AutobattleSystem._test_disable_persistence = _saved_persist
	AutobattleSystem.reset_rule_fire_counts(CompanionData.ID)
	GameState.debug_all_pcs_unlocked = _saved_debug_unlock
	_state.restore()
	_battle.restore()


func _pc(who: String) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": who, "max_hp": 200, "max_mp": 40, "attack": 40, "defense": 20, "magic": 10, "speed": 10})
	add_child_autofree(c)
	return c


func _foe(hp: int = 500) -> Combatant:
	var e := Combatant.new()
	e.initialize({"name": "Rat", "max_hp": hp, "max_mp": 0, "attack": 1, "defense": 0, "magic": 1, "speed": 1})
	add_child_autofree(e)
	return e


func _guest() -> Combatant:
	var g: Combatant = CompanionBattle.build_guest(GameState.companion)
	assert_not_null(g, "a joined companion builds a guest")
	if g != null:
		add_child_autofree(g)
	return g


func _party(n: int) -> Array[Combatant]:
	var out: Array[Combatant] = []
	for i in n:
		out.append(_pc("Pc%d" % i))
	return out


# ── the build ─────────────────────────────────────────────────────────────

func test_the_guest_is_built_from_the_companion_data() -> void:
	var g := _guest()
	assert_eq(g.combatant_name, CompanionData.DISPLAY_NAME, "his name comes from CompanionData")
	assert_eq(g.max_hp, CompanionData.MAX_HP)
	assert_eq(g.max_hp, 9, "nine hit points, by canon")
	assert_eq(g.current_hp, 9)
	assert_true(g.is_guest)
	assert_true(g.autobattle_locked, "he is always autobattled")
	assert_eq(g.character_id_override, CompanionData.ID)
	for ability_id in ["ember_cough", "cower", "slash", "steal"]:
		assert_true(g.knows_ability(ability_id), "his kit has %s" % ability_id)
		assert_false(JobSystem.get_ability(ability_id).is_empty(), "%s resolves in abilities.json" % ability_id)
	g.recalculate_stats()
	assert_eq(g.max_hp, 9, "a stat recompute does not grow him")


func test_no_guest_unless_he_is_on_the_partys_side() -> void:
	assert_null(CompanionBattle.build_guest(CompanionData.default_state()), "absent: no guest")
	var reverted: Dictionary = GameState.companion.duplicate(true)
	reverted["faction_override"] = ""
	assert_null(CompanionBattle.build_guest(reverted), "enemy faction with the override gone: he is not on this side")
	var rejoined: Dictionary = reverted.duplicate(true)
	rejoined["state"] = "rejoined"
	rejoined["faction"] = "unspecified"
	var g: Combatant = CompanionBattle.build_guest(rejoined)
	assert_not_null(g, "faction unspecified fights beside the party")
	if g != null:
		g.free()


func test_his_rules_id_survives_a_rename() -> void:
	var g := _guest()
	g.combatant_name = CompanionData.REAL_NAME
	assert_eq(AutobattleSystem._get_character_id(g), CompanionData.ID, "the rules key is the stable id, not the display name")
	assert_eq(BattleManager._get_character_id(g), CompanionData.ID)
	var pc := _pc("Old Bram")
	assert_eq(AutobattleSystem._get_character_id(pc), "old_bram", "control: a party member's id still derives from the name")


# ── the roster stays five ─────────────────────────────────────────────────

func test_with_guest_adds_him_to_the_battle_and_never_to_the_roster() -> void:
	var party := _party(5)
	var roster_before: Array = GameState.player_party.duplicate(true)
	var holder := Node.new()
	add_child_autofree(holder)
	var players: Array[Combatant] = CompanionBattle.with_guest(party, holder, true)
	assert_eq(players.size(), 6, "five party members and one guest go into the battle")
	assert_true(players[5].is_guest)
	assert_eq(party.size(), 5, "the party array handed in is untouched")
	assert_eq(GameState.player_party, roster_before, "GameState.player_party never gains him")
	for entry in GameState.player_party:
		assert_ne(str(entry.get("name", "")), CompanionData.DISPLAY_NAME)
	assert_eq(players[5].get_parent(), holder, "the battle scene owns him, so he is freed with it")

	var again: Array[Combatant] = CompanionBattle.with_guest(party, holder, true)
	assert_eq(again[5], players[5], "a restarted battle reuses the one guest")
	assert_eq(holder.get_child_count(), 1)


func test_with_guest_leaves_these_battles_alone() -> void:
	var holder := Node.new()
	add_child_autofree(holder)
	assert_eq(CompanionBattle.with_guest(_party(5), holder, false).size(), 5, "flag off: no guest")
	assert_eq(CompanionBattle.with_guest(_party(1), holder, true).size(), 1, "a solo duel stays solo")
	GameState.set_story_flag(CompanionData.FLAG_WITH_PARTY, false)
	assert_eq(CompanionBattle.with_guest(_party(5), holder, true).size(), 5, "not with the party: no guest")
	assert_eq(holder.get_child_count(), 0)


func test_the_shipped_flag_decides_the_default() -> void:
	var holder := Node.new()
	add_child_autofree(holder)
	var expected: int = 6 if CompanionData.ENABLE_BATTLE_GUEST else 5
	assert_eq(CompanionBattle.with_guest(_party(5), holder).size(), expected, "BattleScene's call follows ENABLE_BATTLE_GUEST")


# ── the engine treats him as a guest ──────────────────────────────────────

func test_the_core_party_excludes_him() -> void:
	var party := _party(5)
	var g := _guest()
	var players: Array[Combatant] = party.duplicate()
	players.append(g)
	BattleManager.start_battle(players, [_foe()])
	assert_true(g in BattleManager.player_party, "he is on the player side")
	assert_eq(BattleManager.player_party.size(), 6)
	assert_eq(BattleManager.core_party_size(), 5, "the party proper is still five")
	assert_false(g in BattleManager.core_party())


func test_a_wipe_ignores_him() -> void:
	var party := _party(2)
	var g := _guest()
	BattleManager.start_battle([party[0], party[1], g], [_foe()])
	assert_true(BattleManager._party_is_standing(), "control: the party is standing")
	party[0].die()
	assert_true(BattleManager._party_is_standing(), "control: one member left is not a wipe")
	party[1].die()
	watch_signals(BattleManager)
	assert_true(g.is_alive, "precondition: the guest is the only one left alive")
	assert_false(BattleManager._party_is_standing(), "a guest alone does not keep the party standing")
	assert_true(BattleManager._check_victory_conditions(), "the battle ends")
	# end_battle tears down to INACTIVE in the same frame, so read the verdict off the signal.
	assert_signal_emitted_with_parameters(BattleManager, "battle_ended", [false])


func test_his_death_alone_is_not_a_wipe() -> void:
	var party := _party(2)
	var g := _guest()
	BattleManager.start_battle([party[0], party[1], g], [_foe()])
	g.die()
	assert_false(g.is_alive)
	assert_true(BattleManager._party_is_standing(), "the party fights on without him")
	assert_false(BattleManager._check_victory_conditions(), "his KO ends nothing")


func test_he_takes_no_exp_and_has_no_results_row() -> void:
	var party := _party(2)
	var g := _guest()
	var foe := _foe(1)
	BattleManager.start_battle([party[0], party[1], g], [foe])
	foe.die()
	BattleManager.end_battle(true)
	var rows: Array = BattleManager.get_battle_results().get("char_results", [])
	assert_eq(rows.size(), 2, "one results row per party member, none for the guest")
	var paid: int = 0
	for row in rows:
		assert_ne(str(row.get("name", "")), CompanionData.DISPLAY_NAME)
		paid += int(row.get("exp_gained", 0))
	assert_gt(paid, 0, "control: the party was paid, so an empty guest row is not an unpaid battle")
	assert_eq(g.job_exp, 0, "he earns nothing")
	assert_eq(g.job_level, 1)
	assert_eq(g.max_hp, 9)


func test_group_attacks_do_not_pool_him() -> void:
	var party := _party(2)
	var g := _guest()
	BattleManager.start_battle([party[0], party[1], g], [_foe()])
	BattleManager.selection_order = [party[0], g, party[1]]
	BattleManager.selection_index = 0
	BattleManager.current_combatant = party[0]
	var pooled: Array[Combatant] = BattleManager.group_participants()
	assert_true(party[0] in pooled and party[1] in pooled, "control: the party members pool")
	assert_false(g in pooled, "the guest neither pays nor scales a group attack")
	g.current_ap = -4
	party[0].current_ap = 4
	party[1].current_ap = 4
	assert_null(BattleManager.group_ap_shortfall("limit_break"), "his empty AP cannot block the party's limit break")


func test_he_comes_back_at_full_hp_when_the_battle_ends() -> void:
	var party := _party(2)
	var g := _guest()
	var foe := _foe(1)
	BattleManager.start_battle([party[0], party[1], g], [foe])
	g.die()
	assert_false(g.is_alive, "precondition: he was knocked out")
	foe.die()
	BattleManager.end_battle(true)
	assert_true(g.is_alive, "KO is not death for him")
	assert_eq(g.current_hp, g.max_hp, "he is back at full HP")
	assert_false(party[0].current_hp == 0, "control: the party is not touched by the respawn")


func test_nothing_gives_him_a_manual_turn() -> void:
	var party := _party(2)
	var g := _guest()
	g.speed = 999
	watch_signals(AutobattleSystem)
	GameState.debug_all_pcs_unlocked = true
	AutobattleSystem.autobattle_enabled[CompanionData.ID] = false
	BattleManager.start_battle([party[0], party[1], g], [_foe()])
	# He is fastest, so selection opens on him; a manual turn would leave him as current_combatant with nothing queued.
	assert_signal_emitted(AutobattleSystem, "script_executed", "his turn ran his rule grid, with the debug unlock on and autobattle toggled off")
	assert_ne(BattleManager.current_combatant, g, "selection moved past him without waiting for input")
	assert_eq(int(AutobattleSystem.get_rule_eval_count(CompanionData.ID)), 1, "his own script was the one evaluated")


func test_a_two_person_battle_with_him_is_not_a_solo_duel() -> void:
	var lead := _pc("Lead")
	var locked := _pc("Locked")
	locked.autobattle_locked = true
	var g := _guest()
	BattleManager.start_battle([locked, g], [_foe()])
	assert_eq(BattleManager.core_party_size(), 1, "one party member and a guest is still that member's solo fight")
	lead.free()


# ── his rules ─────────────────────────────────────────────────────────────

func test_his_default_rules_validate_against_his_kit() -> void:
	var script: Dictionary = CompanionData.default_script()
	assert_eq(script["rules"].size(), 2)
	for rule in script["rules"]:
		assert_eq(AutobattleSystem.validate_rule(rule, CompanionData.ID), [] as Array[String], "the default rule is well formed and inside his kit")
	var kit: Dictionary = AutobattleSystem.get_deep_check_kit(CompanionData.ID)
	assert_true(bool(kit["resolved"]))
	assert_eq(kit["kit"], ["ember_cough", "cower", "slash", "steal"])


func test_his_script_is_stored_in_the_save_not_the_profiles() -> void:
	var profiles_before: Dictionary = AutobattleSystem.character_profiles.duplicate(true)
	assert_eq(AutobattleSystem.get_character_script(CompanionData.ID), GameState.companion["script"], "reads come from GameState.companion.script")
	var mine: Dictionary = {"character_id": CompanionData.ID, "name": "Mine", "rules": [
		{"conditions": [{"type": "always"}], "actions": [{"type": "ability", "id": "slash", "target": "lowest_hp_enemy"}], "enabled": true}]}
	AutobattleSystem.set_character_script(CompanionData.ID, mine)
	assert_eq(str(GameState.companion["script"]["name"]), "Mine", "writes land in the save block")
	assert_eq(AutobattleSystem.character_profiles, profiles_before, "the machine-wide profiles never hold his rules")
	assert_false(AutobattleSystem.character_profiles.has(CompanionData.ID))


func test_unhurt_he_coughs_and_hurt_he_cowers() -> void:
	var party := _party(2)
	var g := _guest()
	var foe := _foe()
	BattleManager.start_battle([party[0], party[1], g], [foe])
	var fresh: Array[Dictionary] = AutobattleSystem.execute_grid_autobattle(g)
	assert_eq(str(fresh[0].get("ability_id", fresh[0].get("id", ""))), "ember_cough", "at full HP the default is Ember Cough")
	g.current_hp = 4
	var hurt: Array[Dictionary] = AutobattleSystem.execute_grid_autobattle(g)
	assert_eq(str(hurt[0].get("ability_id", hurt[0].get("id", ""))), "cower", "hurt, he cowers")
	g.add_status("invisible", 1)
	var hidden: Array[Dictionary] = AutobattleSystem.execute_grid_autobattle(g)
	assert_eq(str(hidden[0].get("ability_id", hidden[0].get("id", ""))), "ember_cough", "already hidden, he goes back to coughing")


func test_ally_count_still_means_the_party() -> void:
	var party := _party(3)
	var g := _guest()
	BattleManager.start_battle([party[0], party[1], party[2], g], [_foe()])
	assert_true(AutobattleSystem._evaluate_grid_condition(party[0], {"type": "ally_count", "op": "==", "value": 3}), "three party members: ally_count is 3 with a guest beside them")
	assert_false(AutobattleSystem._evaluate_grid_condition(party[0], {"type": "ally_count", "op": "==", "value": 4}))
