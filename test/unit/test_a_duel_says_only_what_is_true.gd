extends GutTest

## cowir-story 39803 and 39856: recorded duel taunts were drawn by chance, so "The flank is open" and "Wrong element" stated things that had not happened, and "Nearly swayed" hung on the Courtier's HP. Each is now spoken by the thing it states.

const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
var _guard
var _hero: Combatant
var _foe: Combatant
var _said: Array = []


func before_each() -> void:
	_guard = BattleStateGuard.new()
	_guard.snapshot()
	_hero = _c("Hero")
	_said = []
	BattleManager.boss_taunt.connect(_hear)


func after_each() -> void:
	BattleManager.boss_taunt.disconnect(_hear)
	_guard.restore()


func _hear(_b, line: String) -> void:
	_said.append(line)


## The last line heard, or "": reading an empty list would stop the test without failing it.
func _last() -> String:
	return "" if _said.is_empty() else str(_said[-1])


func _c(n: String) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": n, "max_hp": 1000, "max_mp": 90, "attack": 20, "defense": 10, "magic": 20, "speed": 10})
	add_child_autofree(c)
	return c


func _duel(id: String, goal: Dictionary = {}) -> void:
	_foe = _c(str(EncounterSystem.monster_database[id]["name"]))
	_foe.set_meta("monster_type", id)
	BattleManager.player_party.assign([_hero])
	BattleManager.enemy_party.assign([_foe])
	BattleManager._win_condition = goal


func _pool(id: String, cue: String) -> Array:
	var p: Array = BossDialogue.get_cue_lines(id, cue)
	assert_gt(p.size(), 0, "CONTROL: %s keeps lines for %s" % [id, cue])
	return p


func test_no_cued_line_is_ever_drawn_by_chance() -> void:
	for id in ["rogue_lockward", "mage_prismatic_construct", "fighter_skeleton_knight"]:
		var kept: Array = []
		for it in BossDialogue._data[id]["scripted_intents"]:
			if it.has("cue"):
				kept.append_array(it["taunt_lines"])
		assert_gt(kept.size(), 1, "CONTROL: %s has cued lines" % id)
		for phase in [1, 2, 3]:
			for i in 60:
				assert_false(BossDialogue.pick_intent(id, phase)["taunt_line"] in kept, "%s phase %d" % [id, phase])


func test_the_construct_answers_the_cast_that_hit_it() -> void:
	_duel("mage_prismatic_construct")
	_foe.elemental_weaknesses.assign(["ice"])
	BattleManager._speak_to_the_hit(_foe, 30, false, "fire", 1.0)
	assert_true(_last() in _pool("mage_prismatic_construct", "cast_mismatched"), "fire at an ice face: %s" % _last())
	BattleManager._speak_to_the_hit(_foe, 30, false, "ice", 1.5)
	assert_true(_last() in _pool("mage_prismatic_construct", "cast_matched"), "ice at an ice face: %s" % _last())
	var n: int = _said.size()
	BattleManager._speak_to_the_hit(_foe, 30, false, "ice", 1.5)
	BattleManager._speak_to_the_hit(_foe, 30, false, "", 1.0)
	assert_eq(_said.size(), n, "the same answer is not repeated, and a plain swing is no answer")


func test_the_core_says_it_changed_when_it_changed() -> void:
	_duel("mage_prismatic_construct")
	for round_n in range(1, 8):
		BattleManager.current_round = round_n
		_said = []
		BattleManager._apply_weakness_cycles()
		assert_eq(_said.size(), 1 if round_n in [2, 5] else 0, "round %d" % round_n)


func test_the_lockwards_guard_lines_follow_his_stance() -> void:
	_duel("rogue_lockward")
	BattleManager._poll_guard_cues()
	assert_eq(_said, [], "no stance yet, nothing about a flank")
	_foe.add_buff("Counter Stance", "attack", 1.4, 2)
	BattleManager._poll_guard_cues()
	BattleManager._poll_guard_cues()
	assert_eq(_said.size(), 1, "one line as it goes up")
	assert_true(_said[0] in _pool("rogue_lockward", "guard_up"))
	BattleManager._speak_to_the_hit(_foe, 30, false, "", 1.0)
	assert_eq(_said.size(), 1, "a hit into the stance is no opening")
	_foe.end_turn()
	_foe.end_turn()
	BattleManager._poll_guard_cues()
	assert_eq(_said.size(), 2, "one line as it runs out")
	if _said.size() < 2:
		return
	assert_true(_said[1] in _pool("rogue_lockward", "guard_down"), "the flank is open when it has run out")
	BattleManager._speak_to_the_hit(_foe, 30, false, "", 1.0)
	BattleManager._speak_to_the_hit(_foe, 30, false, "", 1.0)
	assert_eq(_said.size(), 3, "the first hit through the opening is granted, once")
	assert_true(_said[2] in _pool("rogue_lockward", "flank_struck"))


func test_an_attacker_who_swayed_nobody_never_hears_nearly_swayed() -> void:
	var goal: Dictionary = (EncounterSystem.monster_database["bard_hostile_courtier"]["win_condition"] as Dictionary).duplicate()
	_duel("bard_hostile_courtier", goal)
	for hp in [1000, 600, 300, 50]:
		_foe.current_hp = hp
		BattleManager._update_boss_dialogue_phase(_foe)
		assert_eq(int(_foe.get_meta("boss_dialogue_phase", 0)), 1, "0 sways is phase 1 at %d HP" % hp)
	assert_false(_said.any(func(l): return "Nearly swayed" in l or "You have my ear" in l), "%s" % [_said])
	_foe.current_hp = 1000
	_foe.set_meta("_swayed_stacks", 1)
	BattleManager._update_boss_dialogue_phase(_foe)
	assert_true(_said.any(func(l): return "You have my ear" in l), "one sway: %s" % [_said])
	_foe.set_meta("_swayed_stacks", 2)
	BattleManager._update_boss_dialogue_phase(_foe)
	assert_true(_said.any(func(l): return "Nearly swayed" in l), "two sways, unhurt: %s" % [_said])


func test_the_wound_counts_the_rounds_the_cleric_lasted() -> void:
	_duel("cleric_survive_target", (EncounterSystem.monster_database["cleric_survive_target"]["win_condition"] as Dictionary).duplicate())
	var phases: Array = []
	for r in range(1, 9):
		BattleManager.current_round = r
		phases.append(BattleManager._duel_phase_by_goal(_foe))
	assert_eq(phases, [1, 1, 1, 1, 2, 2, 3, 3], "halfway after four rounds of eight, the last stretch after six")


func test_a_boss_won_by_damage_still_counts_its_hp() -> void:
	_duel("rogue_lockward")
	assert_eq(BattleManager._duel_phase_by_goal(_foe), 0)
	_foe.current_hp = 300
	BattleManager._update_boss_dialogue_phase(_foe)
	assert_eq(int(_foe.get_meta("boss_dialogue_phase", 0)), 3)


func test_the_courtiers_false_threat_is_not_spoken() -> void:
	for it in BossDialogue._data["bard_hostile_courtier"]["scripted_intents"]:
		assert_false(it["taunt_lines"].any(func(l): return "we begin again" in l), "attacking him resets nothing")


## Played duel (.944 slot): "Your blade glances off my composure" came before any blow, and again right after a Lullaby.
func test_the_courtier_rebuffs_a_blade_only_when_one_lands() -> void:
	var blade: Array = _pool("bard_hostile_courtier", "blade_struck")
	for phase in [1, 2, 3]:
		for i in 60:
			assert_false(BossDialogue.pick_intent("bard_hostile_courtier", phase)["taunt_line"] in blade, "never by chance, phase %d" % phase)
	_duel("bard_hostile_courtier")
	BattleManager.current_round = 1
	BattleManager._speak_to_the_blade(_hero, _foe, 0)
	assert_eq(_said, [], "a blow that did nothing is no blade")
	BattleManager._speak_to_the_blade(_foe, _hero, 30)
	assert_eq(_said, [], "her own blow on the hero is not one")
	BattleManager._speak_to_the_blade(_hero, _foe, 12)
	assert_true(_last() in blade, "a hero's blow lands: %s" % _last())
	BattleManager._speak_to_the_blade(_hero, _foe, 12)
	assert_eq(_said.size(), 1, "once a round")
	BattleManager.current_round = 2
	BattleManager._speak_to_the_blade(_hero, _foe, 12)
	assert_eq(_said.size(), 2, "and again the next round")
	var src: String = FileAccess.get_file_as_string("res://src/battle/BattleManager.gd")
	assert_eq(src.count("_speak_to_the_blade(attacker, actual_target, actual_damage)"), 1, "an Attack that lands asks")
	assert_eq(src.count("_speak_to_the_blade(caster, target, hit_damage)"), 1, "a physical skill that lands asks")


## Played duel (.944 slot): the Wound said "Your health dips" with the Cleric at nearly full health.
func test_the_wound_says_health_dips_only_when_it_does() -> void:
	var dip: Array = _pool("cleric_survive_target", "health_dips")
	for phase in [1, 2, 3]:
		for i in 60:
			assert_false(BossDialogue.pick_intent("cleric_survive_target", phase)["taunt_line"] in dip, "never by chance, phase %d" % phase)
	_duel("cleric_survive_target")
	_hero.current_hp = 900
	BattleManager._speak_to_the_dip(_hero, 100)
	assert_eq(_said, [], "at 90% nothing has dipped")
	_hero.current_hp = 500
	BattleManager._speak_to_the_dip(_hero, 400)
	assert_true(_last() in dip, "under 60%%: %s" % _last())
	_hero.current_hp = 400
	BattleManager._speak_to_the_dip(_hero, 100)
	assert_eq(_said.size(), 1, "once, until healed")
	_hero.current_hp = 700
	BattleManager._rearm_the_dip(_hero, 300)
	BattleManager._speak_to_the_dip(_foe, 100)
	_hero.current_hp = 500
	BattleManager._speak_to_the_dip(_hero, 200)
	assert_eq(_said.size(), 1, "a heal to 70% does not re-arm it")
	_hero.current_hp = 850
	BattleManager._rearm_the_dip(_hero, 350)
	_hero.current_hp = 450
	BattleManager._speak_to_the_dip(_hero, 400)
	assert_eq(_said.size(), 2, "healed past 80%, a new dip is news")
	var src: String = FileAccess.get_file_as_string("res://src/battle/BattleManager.gd")
	assert_true("healing_done.connect(_rearm_the_dip)" in src and "	_speak_to_the_dip(target, amount)" in src, "both hooks are live")
