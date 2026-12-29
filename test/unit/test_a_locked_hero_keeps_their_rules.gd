extends GutTest

## #1251: the Cleric, Mage, Rogue and Bard take auto turns until their duels unlock them, and the tips say they follow their own autobattle rules. With autobattle off they fell through to the monster AI: a Cleric at 1 HP cast Praesidium again, a Mage staffed a fire-weak wolf.

var _battle = null
var _saved_debug_unlock: bool = false
var _saved_persist: bool = false
var _saved_enabled: Dictionary = {}
var _saved_profiles: Dictionary = {}


func before_each() -> void:
	_battle = load("res://test/unit/helpers/battle_state.gd").new()
	_battle.snapshot()
	_saved_debug_unlock = GameState.debug_all_pcs_unlocked
	_saved_persist = AutobattleSystem._test_disable_persistence
	_saved_enabled = AutobattleSystem.autobattle_enabled.duplicate()
	_saved_profiles = AutobattleSystem.character_profiles.duplicate(true)
	AutobattleSystem._test_disable_persistence = true
	GameState.debug_all_pcs_unlocked = false


func after_each() -> void:
	AutobattleSystem.autobattle_enabled = _saved_enabled
	AutobattleSystem.character_profiles = _saved_profiles
	AutobattleSystem._test_disable_persistence = _saved_persist
	GameState.debug_all_pcs_unlocked = _saved_debug_unlock
	_battle.restore()


func _hero(who: String, job: String, locked: bool) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": who, "max_hp": 200, "max_mp": 40, "attack": 40, "defense": 20, "magic": 30, "speed": 10})
	c.job = {"id": job, "abilities": []}
	c.autobattle_locked = locked
	add_child_autofree(c)
	return c


func _foe() -> Combatant:
	var e := Combatant.new()
	e.initialize({"name": "Wolf", "max_hp": 500, "max_mp": 0, "attack": 1, "defense": 0, "magic": 1, "speed": 1})
	add_child_autofree(e)
	return e


## Did this hero's selection run their rule grid?
func _ran_rules(hero: Combatant, lead: Combatant) -> bool:
	BattleManager.player_party.assign([lead, hero])
	BattleManager.enemy_party.assign([_foe()])
	BattleManager.pending_actions.clear()
	var id: String = BattleManager._get_character_id(hero)
	AutobattleSystem.autobattle_enabled[id] = false
	## One rule that always matches, so "ran" cannot hang on what a default grid happens to want this turn.
	AutobattleSystem.set_character_script(id, {"character_id": id, "name": "Probe", "rules": [
		{"conditions": [{"type": "always"}], "actions": [{"type": "defer"}], "enabled": true}]})
	watch_signals(AutobattleSystem)
	BattleManager._process_ai_selection(hero)
	return get_signal_emit_count(AutobattleSystem, "script_executed") > 0


func test_a_locked_hero_with_autobattle_off_runs_their_rules() -> void:
	assert_true(_ran_rules(_hero("Cleric", "cleric", true), _hero("Fighter", "fighter", false)), "the tip's promise: their own rules")


func test_an_unlocked_hero_is_not_routed_here() -> void:
	assert_false(BattleManager.waits_for_spotlight(_hero("Cleric", "cleric", false)), "CONTROL: an unlocked hero chooses for themself")
	assert_false(_ran_rules(_hero("Cleric", "cleric", false), _hero("Fighter", "fighter", false)), "CONTROL: and this path does not run rules for them")


func test_the_debug_unlock_still_hands_them_over() -> void:
	GameState.debug_all_pcs_unlocked = true
	assert_false(BattleManager.waits_for_spotlight(_hero("Cleric", "cleric", true)), "Dev: unlock all PCs, as the turn gate reads it")


func test_trust_uses_the_unlocked_heros_own_rules_with_auto_off() -> void:
	var cleric := _hero("Cleric", "cleric", false)
	cleric.player_trust = true
	assert_true(_ran_rules(cleric, _hero("Fighter", "fighter", false)), "Trust delegates to the hero's rules")


func test_debug_unlock_suspends_trust_too() -> void:
	GameState.debug_all_pcs_unlocked = true
	var cleric := _hero("Cleric", "cleric", false)
	cleric.player_trust = true
	assert_false(_ran_rules(cleric, _hero("Fighter", "fighter", false)), "debug override keeps the turn manual")
