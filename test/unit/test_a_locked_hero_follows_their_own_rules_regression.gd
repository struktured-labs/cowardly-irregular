extends GutTest

## #1251: two tips say a hero who is not unlocked yet follows their autobattle rules. They did only while
## autobattle was switched on for them; otherwise the turn fell into the MONSTER AI, and a Cleric at 1 HP recast a
## ward instead of healing. Trust, which promises the same rules every turn, fell the same way.
## Every hero here gets one rule the monster AI can never produce: Defer. So a deferral IS the rule running.

const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
const Profiles := preload("res://test/unit/helpers/autobattle_profiles.gd")

const HERO := "Rulekeeper"
const HERO_ID := "rulekeeper"

var _battle = null
var _profiles: Dictionary = {}
var _saved_enabled: Dictionary = {}
var _saved_persist: bool = false
var _saved_debug_unlock: bool = false
var _hero_actions: Array = []


func before_each() -> void:
	_battle = BattleStateGuard.new()
	_battle.snapshot()
	_profiles = Profiles.snapshot(AutobattleSystem)
	_saved_enabled = AutobattleSystem.autobattle_enabled.duplicate()
	_saved_persist = AutobattleSystem._test_disable_persistence
	_saved_debug_unlock = GameState.debug_all_pcs_unlocked
	AutobattleSystem._test_disable_persistence = true
	GameState.debug_all_pcs_unlocked = false
	_hero_actions = []
	AutobattleSystem.set_character_script(HERO_ID, {"character_id": HERO_ID, "name": "Wait", "rules": [
		{"conditions": [{"type": "always"}], "actions": [{"type": "defer"}], "enabled": true}]})
	AutobattleSystem.set_autobattle_enabled(HERO_ID, false)
	BattleManager.selection_turn_ended.connect(_note_hero_action)


func after_each() -> void:
	if BattleManager.selection_turn_ended.is_connected(_note_hero_action):
		BattleManager.selection_turn_ended.disconnect(_note_hero_action)
	AutobattleSystem.autobattle_enabled = _saved_enabled
	AutobattleSystem.reset_rule_fire_counts(HERO_ID)
	Profiles.restore(AutobattleSystem, _profiles)
	AutobattleSystem._test_disable_persistence = _saved_persist
	GameState.debug_all_pcs_unlocked = _saved_debug_unlock
	_battle.restore()


## Emitted before the queue drains, so the hero's action is still in it.
func _note_hero_action(who: Combatant) -> void:
	if who == null or who.combatant_name != HERO:
		return
	for a in BattleManager.pending_actions:
		if a.get("combatant") == who:
			_hero_actions.append(str(a.get("type", "")))


func _fighter(who: String, speed: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": who, "max_hp": 200, "max_mp": 40, "attack": 10, "defense": 20, "magic": 10, "speed": speed})
	add_child_autofree(c)
	return c


## The hero is fastest, so selection opens on them; the lead waits for input after.
func _open_battle(hero: Combatant, with_lead: bool = true) -> void:
	var side: Array[Combatant] = [hero]
	if with_lead:
		side.append(_fighter("Lead", 5))
	var foes: Array[Combatant] = [_fighter("Rat", 1)]
	BattleManager.start_battle(side, foes)


func test_a_locked_hero_follows_their_rules_with_autobattle_off() -> void:
	var hero := _fighter(HERO, 999)
	hero.autobattle_locked = true
	_open_battle(hero)
	assert_false(AutobattleSystem.is_autobattle_enabled(HERO_ID), "FLOOR: autobattle is off for them")
	assert_eq(_hero_actions, ["defer"], "a locked hero must play the one rule they have")
	assert_eq(int(AutobattleSystem.get_rule_eval_count(HERO_ID)), 1, "their own script was the one read")


func test_a_trusted_hero_follows_their_rules_with_autobattle_off() -> void:
	# Past the take-it-back window, which hands the turn to this same call.
	var hero := _fighter(HERO, 999)
	_open_battle(hero)
	assert_eq(BattleManager.current_combatant, hero, "FLOOR: it is their turn and nothing is queued yet")
	hero.player_trust = true
	BattleManager.execute_autobattle_for_current()
	assert_eq(_hero_actions, ["defer"], "Trust plays the hero's own rules")


func test_control_an_unlocked_hero_still_waits_for_the_player() -> void:
	var hero := _fighter(HERO, 999)
	_open_battle(hero)
	assert_eq(BattleManager.current_combatant, hero, "their turn stays open for the player")
	assert_eq(_hero_actions, [], "and nothing was queued for them")


func test_control_a_locked_hero_plays_their_own_duel_by_hand() -> void:
	var hero := _fighter(HERO, 999)
	hero.autobattle_locked = true
	_open_battle(hero, false)
	assert_eq(BattleManager.current_combatant, hero, "alone against one foe, the duelist chooses")
	assert_eq(_hero_actions, [], "and no rule plays for them")


func test_a_locked_cleric_heals_an_ally_who_is_nearly_down() -> void:
	# The reported case, with the rules the game ships for a Cleric.
	var shipped: Dictionary = AutobattleSystem.create_default_character_script("cleric")
	assert_false((shipped.get("rules", []) as Array).is_empty(), "FLOOR: the Cleric ships with rules")
	shipped["character_id"] = HERO_ID
	AutobattleSystem.set_character_script(HERO_ID, shipped)
	var healed := 0
	const TURNS := 20  # the monster AI healed about 7 times in 10, so 20 in a row is not luck
	for i in TURNS:
		var hero := _fighter(HERO, 999)
		hero.autobattle_locked = true
		JobSystem.assign_job(hero, "cleric")
		hero.current_mp = hero.max_mp
		hero.current_hp = 1
		hero.speed = 999
		var heals := [0]
		var probe := func(who: Combatant) -> void:
			if who == hero:
				for a in BattleManager.pending_actions:
					if a.get("combatant") == hero and str(a.get("ability_id", "")).begins_with("cure"):
						heals[0] += 1
		BattleManager.selection_turn_ended.connect(probe)
		_open_battle(hero)
		BattleManager.selection_turn_ended.disconnect(probe)
		healed += heals[0]
	assert_eq(healed, TURNS, "at 1 HP with full MP, a locked Cleric heals every time")
