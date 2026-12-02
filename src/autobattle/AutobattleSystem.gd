extends Node

## AutobattleSystem - Manages autobattle scripts and execution
## Allows players to script combat behavior with conditionals
##
## New 2D Grid Format:
## - Rules are evaluated top-to-bottom (first match wins)
## - Each rule has AND-chained conditions and up to 5 actions (the fifth fires only at a full bank, +4 AP)
## - Multiple actions = Advance mode (costs AP per action)

signal script_executed(combatant: Combatant, rule: Dictionary, actions: Array)
signal script_saved(script_name: String)
signal script_loaded(script_name: String)
signal character_script_changed(character_id: String)

## Loaded preset scripts (saved setups)
var saved_scripts: Dictionary = {}  # {script_name: Script}

## Per-character profile data
## Format: {character_id: {profiles: [{name, script}...], active: int}}
var character_profiles: Dictionary = {}

## Legacy: Per-character scripts (for migration)
var character_scripts: Dictionary = {}  # {character_id: Script}

## Autobattle enabled state per character
var autobattle_enabled: Dictionary = {}  # {character_id: bool}

## Flag to cancel all autobattle at start of next selection phase (persists across scene changes)
var cancel_all_next_turn: bool = false

## Max profiles per character (GBA-like limit)
const MAX_PROFILES_PER_CHARACTER: int = 8
const PROFILE_NAME_MAX := 16  # the rename keyboard's cap; every profile-name writer applies it via cap_profile_name

## character_id → job_id for the named starter party. Item 13: used to seed
## real Defensive/Aggressive preset profiles from AutobattleRuleTemplates
## (pre-fix the named profiles existed but held empty attack-only scripts —
## "Defensive" contained nothing defensive, user playtest complaint).
const CHARACTER_JOB_IDS: Dictionary = {
	"hero": "fighter",
	"mira": "cleric",
	"zack": "rogue",
	"vex": "mage",
	"bard": "bard",
}

## Condition types
enum ConditionType {
	HP_PERCENT,        # self_hp < 50
	MP_PERCENT,        # self_mp < 25
	AP_VALUE,          # self_ap >= 2
	HAS_STATUS,        # has_status(poison)
	TARGET_HP_PERCENT, # target_hp < 30
	TURN_COUNT,        # turn >= 5
	ENEMY_COUNT,       # enemies <= 2
	ALLY_COUNT,        # allies_alive >= 3
	ITEM_COUNT,        # has_item(potion) >= 3
	ALWAYS,            # always true
	CUSTOM             # custom expression
}

## Comparison operators
enum CompareOp {
	LESS_THAN,
	LESS_EQUAL,
	EQUAL,
	GREATER_EQUAL,
	GREATER_THAN,
	NOT_EQUAL
}

## Action types
enum ActionType {
	ATTACK,
	ABILITY,
	ITEM,
	DEFAULT,
	BRAVE,
	SKIP
}

## String-based condition types for the new 2D grid format
const CONDITION_TYPES = {
	"hp_percent": "Self HP %",
	"mp_percent": "Self MP %",
	"ap": "Current AP",
	"has_status": "Has Status",
	"not_has_status": "No Status",
	"enemy_hp_percent": "Enemy HP %",
	"ally_hp_percent": "Ally HP %",
	"turn": "Turn Number",
	"enemy_count": "Enemy Count",
	"ally_count": "Ally Count",
	"item_count": "Has Item",
	"setup_complete": "Setup Complete",
	"ally_has_status": "Ally Has Status",
	"enemy_has_status": "Enemy Has Status",
	"not_enemy_has_status": "No Enemy Has Status",
	"enemy_weak_to": "Enemy Weak To",
	"enemy_resists": "Enemy Resists",
	"enemy_charging": "Enemy Charging",
	"enemy_signature_in": "Enemy Signature In",
	"ally_mp_percent": "Ally MP %",
	"ally_dead": "Ally Is Down",
	"ally_fallen": "Allies Fallen",
	"is_night": "Is Night",
	"weather": "Weather Is",
	"has_buff": "Has Buff",
	"not_has_buff": "No Buff",
	"volatility_band": "Volatility Band",
	"always": "Always"
}

## Conditions whose evaluator reads neither op nor value. Nothing named the set until now,
## so the Rule Composer had no list to repair an empty payload against, while the autogrind
## side has carried NULLARY_CONDITIONS all along.
## ⚠️ setup_complete is nullary BY BEHAVIOUR (:392 reads active_buffs and current_ap, never
## op or value) but the prompt grammar lists only the other three. Derived from the arms,
## not from the grammar, because the arms are what decides at runtime.
const NULLARY_CONDITIONS: Array[String] = ["ally_dead", "is_night", "always", "setup_complete", "enemy_charging"]

## String-based operators
const OPERATORS = {
	"<": "Less Than",
	"<=": "Less or Equal",
	"==": "Equal",
	">=": "Greater or Equal",
	">": "Greater Than",
	"!=": "Not Equal"
}

## String-based action types
const ACTION_TYPES = {
	"attack": "Attack",
	"ability": "Ability",
	"item": "Item",
	"defer": "Defer"
}

## Target types
const TARGET_TYPES = {
	"lowest_hp_enemy": "Lowest HP Enemy",
	"highest_hp_enemy": "Highest HP Enemy",
	"random_enemy": "Random Enemy",
	"highest_speed_enemy": "Highest Speed Enemy",
	"highest_atk_enemy": "Highest ATK Enemy",
	"lowest_magic_defense_enemy": "Lowest M.DEF Enemy",
	"weakest_to_ability": "Exploit Weakness",
	"lowest_hp_ally": "Lowest HP Ally",
	"all_allies": "All Allies",
	"single_ally": "One Ally",
	"dead_ally": "Fallen Ally",
	"self": "Self"
}


func _ready() -> void:
	_load_saved_scripts()
	_load_character_scripts()


## Session-scoped observed rule usage, character_id -> {rule_index: times fired} and
## character_id -> turns the script was consulted. Never persisted: the question is "did this
## rule fire in the fights I just ran", which a saved total cannot answer.
var _rule_fire_counts: Dictionary = {}
var _rule_eval_counts: Dictionary = {}


func get_rule_fire_counts(character_id: String) -> Dictionary:
	return (_rule_fire_counts.get(character_id, {}) as Dictionary).duplicate()


## Turns this character's script was consulted — the denominator for a zero.
func get_rule_eval_count(character_id: String) -> int:
	return int(_rule_eval_counts.get(character_id, 0))


func reset_rule_fire_counts(character_id: String = "") -> void:
	if character_id == "":
		_rule_fire_counts.clear()
		_rule_eval_counts.clear()
		return
	_rule_fire_counts.erase(character_id)
	_rule_eval_counts.erase(character_id)


func execute_grid_autobattle(combatant: Combatant) -> Array[Dictionary]:
	"""Execute autobattle for a combatant using their character script.
	Returns array of actions (1-4) for Advance mode."""
	var character_id = _get_character_id(combatant)

	# Use get_character_script() to properly retrieve from profiles
	var script = get_character_script(character_id)
	if script.is_empty() or not script.has("rules"):
		return [_get_default_action(combatant)]

	## Observed counters. Simulate predicts; nothing told the player what actually happened, which
	## is why a rule that never fires is invisible. The turn count is the denominator: 0 fires
	## across 0 turns means "not measured yet", not "dead".
	_rule_eval_counts[character_id] = int(_rule_eval_counts.get(character_id, 0)) + 1

	# Evaluate rules in order (first match wins)
	var rule_idx = 0
	for rule in script["rules"]:
		if _evaluate_grid_rule(combatant, rule):
			var actions = _rule_to_actions(combatant, rule)
			var fired: Dictionary = _rule_fire_counts.get(character_id, {})
			fired[rule_idx] = int(fired.get(rule_idx, 0)) + 1
			_rule_fire_counts[character_id] = fired
			script_executed.emit(combatant, rule, actions)
			return actions
		rule_idx += 1

	# No rule matched, use default
	return [_get_default_action(combatant)]


## First match wins, so a rule the character CANNOT perform does not merely waste its own turn — it
## blocks every rule beneath it, forever. Guardian Default pinned on an `iron_guard` rule (a
## brass_golem ability no player job has) guarded by `not_has_buff defense`: the buff could never
## land, so the condition stayed true and taunt/protect/attack were unreachable for the whole fight.
## Same pin for a revive: Raise and Phoenix Down call Combatant.revive, which refuses a permakilled
## ally, and that corpse stays down for the campaign so ally_dead never goes false. The attack
## under the rule never ran. Transient blocks (MP, silence, an empty bag) still match, so the
## player's authored priority is honoured and the battle log still names the reason.
func _rule_is_performable(combatant: Combatant, rule: Dictionary) -> bool:
	## UNDECIDABLE IS NOT EMPTY. The grid editor's Simulate probe is a scratch Combatant, and with
	## no character open it carries no job at all — knows_ability would then answer "no" to every
	## ability in the game and the panel would report "no rule matches" for a perfectly good grid.
	## A character with no kit and nothing learned tells us nothing about what it can cast, so the
	## rule stands. Only a combatant we can actually interrogate gets a rule taken away.
	if combatant == null:
		return true
	var has_kit: bool = combatant.job is Dictionary and not (combatant.job as Dictionary).is_empty()
	if not has_kit and combatant.learned_abilities.is_empty() and combatant.purchased_abilities.is_empty():
		return true
	var acts: Array = rule.get("actions", []) as Array
	if acts.is_empty():
		return true
	for action_def in acts:
		if _action_can_be_attempted(combatant, action_def):
			return true
	return false


## One action the character can land. An ability they have never learned cannot. A revival with
## nobody left that revive() will accept cannot either — and that is structural, not a dry MP bar.
## An empty bag stays a match: the log's "has no Phoenix Down left" is the reason the player needs.
func _action_can_be_attempted(combatant: Combatant, ad: Dictionary) -> bool:
	var kind: String = str(ad.get("type", ""))
	if kind == "ability":
		var ability_id: String = _resolve_ability_upgrade(combatant, ad)
		if not _combatant_has_learned(combatant, ability_id):
			return false
		if _revival_target_is_decidable(combatant) and _ability_is_revival(ability_id):
			return not _get_revivable_allies(combatant).is_empty()
		return true
	if kind == "item" and _revival_target_is_decidable(combatant) and _item_revives(str(ad.get("id", ""))):
		return not _get_revivable_allies(combatant).is_empty()
	return true


## Simulate's probe is not in either party, and outside a fight there is no roster to read.
## "Nobody to revive" is only a fact when this combatant is actually in the battle.
func _revival_target_is_decidable(combatant: Combatant) -> bool:
	if combatant == null:
		return false
	var bm = get_node_or_null("/root/BattleManager")
	if bm == null:
		return false
	return combatant in bm.player_party or combatant in bm.enemy_party


func _ability_is_revival(ability_id: String) -> bool:
	var js = get_node_or_null("/root/JobSystem")
	if js == null or not js.has_method("get_ability"):
		return false
	var ability = js.get_ability(ability_id)
	if not (ability is Dictionary) or (ability as Dictionary).is_empty():
		return false
	return str((ability as Dictionary).get("type", "")) == "revival"


func _item_revives(item_id: String) -> bool:
	if item_id == "":
		return false
	var its = get_node_or_null("/root/ItemSystem")
	if its == null or not its.has_method("get_item"):
		return false
	var item = its.get_item(item_id)
	if not (item is Dictionary) or (item as Dictionary).is_empty():
		return false
	var effects = (item as Dictionary).get("effects", {})
	return effects is Dictionary and bool((effects as Dictionary).get("revive", false))


## Corpses revive() will accept. Permakilled allies stay in the party and stay dead; they are
## not a Raise or Phoenix Down target. Undo Death does not use this list — it is not type revival.
func _get_revivable_allies(combatant: Combatant) -> Array[Combatant]:
	var out: Array[Combatant] = []
	for ally in _get_dead_allies_for(combatant):
		if ally != null and is_instance_valid(ally) and not ally.has_status("permakilled"):
			out.append(ally)
	return out


func _evaluate_grid_rule(combatant: Combatant, rule: Dictionary) -> bool:
	"""Evaluate a grid-format rule (AND-chain of conditions)"""
	# Skip disabled rules
	if not rule.get("enabled", true):
		return false

	if not _rule_is_performable(combatant, rule):
		return false

	if not rule.has("conditions") or rule["conditions"].size() == 0:
		return true  # No conditions = always match

	# All conditions must be true (AND logic)
	for condition in rule["conditions"]:
		if not _evaluate_grid_condition(combatant, condition):
			return false

	return true


func _evaluate_grid_condition(combatant: Combatant, condition: Dictionary) -> bool:
	"""Evaluate a single grid-format condition (string-based types)"""
	var cond_type = condition.get("type", "always")
	var op = condition.get("op", "==")
	var value = condition.get("value", 0)

	match cond_type:
		"hp_percent":
			return _compare_str(combatant.get_hp_percentage(), op, value)

		"mp_percent":
			return _compare_str(combatant.get_mp_percentage(), op, value)

		"ap":
			return _compare_str(combatant.current_ap, op, value)

		## The Speculator's whole kit moves this number and then spends it — press_the_edge scales
		## 1.5x/2.5x/4.0x/6.0x with the band and consumes a level of it — and until now no condition
		## could see it, so the job's central decision was unauthorable: a script could only press at
		## whatever band happened to be up. 0..3 (Stable/Shifting/Unstable/Fractured).
		## VolatilitySystem is owned by BattleManager, not an autoload; outside a fight there is no
		## band to read and the rule must not fire on a stale one.
		"volatility_band":
			var bm_node = get_node_or_null("/root/BattleManager")
			if bm_node == null or bm_node.volatility == null:
				return false
			return _compare_str(float(bm_node.volatility.global_band), op, value)

		"has_status":
			var status = Combatant.resolve_status_alias(str(condition.get("status", "")))
			return status in combatant.status_effects

		## The counterpart of not_has_buff, for effects that land as a STATUS rather than a stat
		## buff — shadow_step, vanish, invisible, every debuff. Without it "set up, then fight" is
		## unwriteable: the setup rule matches again the turn after it fires, so the character
		## re-casts forever and the rules beneath it never run, which is the same pin that made a
		## Guardian stand still all fight. not_has_buff cannot cover these — it keys on a STAT.
		"not_has_status":
			var absent_status = Combatant.resolve_status_alias(str(condition.get("status", "")))
			return not (absent_status in combatant.status_effects)

		"ally_has_status":
			# True if any living ally (including self) has the given status
			var status = Combatant.resolve_status_alias(str(condition.get("status", "")))
			var allies = _get_allies_for(combatant)
			allies.append(combatant)
			for ally in allies:
				if status in ally.status_effects:
					return true
			return false

		"enemy_has_status":
			# True if any living enemy has the given status — lets rules react to
			# enemy state (all-out attack a stunned foe, dispel an enemy's regen,
			# hold fire while a debuff is still ticking).
			var enemy_status = Combatant.resolve_status_alias(str(condition.get("status", "")))
			for enemy in _get_enemies_for(combatant):
				if enemy_status in enemy.status_effects:
					return true
			return false

		## ⚠️ READ THE ASYMMETRY BEFORE AUTHORING AGAINST THIS. enemy_has_status is ANY, so its
		## strict negation is NONE — true only while NOT ONE living enemy carries the status, not
		## "some enemy is missing it". For an all-enemy debuff that is exactly right: blind the room
		## once, and the rule stops until the blind lapses. For a single-target debuff on a crowd it
		## means "nobody is poisoned yet", which fires once and then waits.
		## Without it a debuff rule re-applies every turn, burning the MP and the turn, and buries
		## every rule below it — the same pin not_has_status closed for SELF buffs in .307.
		"not_enemy_has_status":
			## No living enemies: vacuously true. The battle is ending either way, and answering
			## FALSE here would be a claim that somebody out there has the status.
			var absent_enemy_status = Combatant.resolve_status_alias(str(condition.get("status", "")))
			for enemy in _get_enemies_for(combatant):
				if absent_enemy_status in enemy.status_effects:
					return false
			return true

		## "Hit the weakness" is the oldest decision in the genre and no rule could express it.
		## Every one of the 106 monsters carries a `weaknesses` array and the runtime already reads
		## it (_get_weakness_target, Combatant.elemental_weaknesses), but a SCRIPT could only pick a
		## spell by cost. ANY living enemy is weak to it — same shape as enemy_has_status, so the
		## two read alike. An element nothing is weak to simply never fires, like an unknown status.
		"enemy_weak_to":
			var want_element: String = str(condition.get("element", ""))
			if want_element == "":
				return false
			for enemy in _get_enemies_for(combatant):
				if want_element in enemy.elemental_weaknesses:
					return true
			return false

		## The other half of the weakness read: don't open with fire when anything on the field shrugs it off.
		"enemy_resists":
			var resisted: String = str(condition.get("element", ""))
			if resisted == "":
				return false
			for enemy in _get_enemies_for(combatant):
				if resisted in enemy.elemental_resistances:
					return true
			return false

		## A boss on a cadence clock is gathering its signature right now (BossCadence; the charge turn telegraphs it).
		"enemy_charging":
			for enemy in _get_enemies_for(combatant):
				if BossCadence.is_charging(enemy.get_meta("_cadence", {})):
					return true
			return false

		## Boss turns until the soonest signature release among living enemies; false when no enemy keeps a clock.
		"enemy_signature_in":
			var bm = get_node_or_null("/root/BattleManager")
			var soonest := -1
			for enemy in _get_enemies_for(combatant):
				var cfg: Dictionary = bm._cadence_config(enemy) if bm != null and bm.has_method("_cadence_config") else {}
				var t: int = BossCadence.turns_to_release(enemy.get_meta("_cadence", {}), cfg)
				if t >= 0 and (soonest < 0 or t < soonest):
					soonest = t
			return soonest >= 0 and _compare_str(soonest, op, value)

		"enemy_hp_percent":
			var target = _get_lowest_hp_enemy(combatant)
			if target:
				return _compare_str(target.get_hp_percentage(), op, value)
			return false

		"ally_hp_percent":
			var ally = _get_lowest_hp_ally(combatant)
			if ally:
				return _compare_str(ally.get_hp_percentage(), op, value)
			return false

		"ally_mp_percent":
			# True if the lowest-MP ally (including self) satisfies the comparison
			var lowest_mp_pct: float = 100.0
			var allies = _get_allies_for(combatant)
			allies.append(combatant)
			for ally in allies:
				var pct = ally.get_mp_percentage() if ally.has_method("get_mp_percentage") else 100.0
				if pct < lowest_mp_pct:
					lowest_mp_pct = pct
			return _compare_str(lowest_mp_pct, op, value)

		"turn":
			var battle_mgr = get_node_or_null("/root/BattleManager")
			if battle_mgr:
				return _compare_str(battle_mgr.current_round, op, value)
			return false

		"enemy_count":
			var enemies = _get_enemies_for(combatant)
			return _compare_str(enemies.size(), op, value)

		"ally_count":
			# Party members only: a guest beside them must not change what "ally count" has always meant (0..5).
			var allies = _get_allies_for(combatant).filter(func(a): return not a.is_guest)
			return _compare_str(allies.size(), op, value)

		"item_count":
			var item_id = condition.get("item_id", "")
			var count = _get_item_count(combatant, item_id)
			return _compare_str(count, op, value)

		"setup_complete":
			# True when combatant has buffs and max AP (ready for one-shot)
			var has_buffs = combatant.active_buffs.size() > 0 if "active_buffs" in combatant else false
			var max_ap = combatant.current_ap >= 4
			return has_buffs and max_ap

		"has_buff":
			# True when combatant has at least one active buff on the given stat.
			# Use {type: "has_buff", stat: "defense"} to check for a defense buff.
			var stat = condition.get("stat", "")
			if not ("active_buffs" in combatant):
				return false
			for buff in combatant.active_buffs:
				if buff.get("stat", "") == stat:
					return true
			return false

		"not_has_buff":
			# True when combatant does NOT have any active buff on the given stat.
			# Use {type: "not_has_buff", stat: "defense"} to gate "apply Iron Guard when unbuffed".
			var stat = condition.get("stat", "")
			if not ("active_buffs" in combatant):
				return true
			for buff in combatant.active_buffs:
				if buff.get("stat", "") == stat:
					return false
			return true

		"ally_dead":
			# NULLARY, same grammar discipline as is_night below: no operator, no value, nothing the
			# Rule Composer can malform. Before this the only way to notice a death was ally_count,
			# which needs the player to know their own party size — "someone fell" is what a revival
			# rule actually means, and it is party-size independent.
			return _get_dead_allies_for(combatant).size() > 0

		"ally_fallen":
			# Count of downed allies, so "if two are down, revive" is expressible without knowing
			# the party size and inverting ally_count.
			return _compare_str(_get_dead_allies_for(combatant).size(), op, value)

		"is_night":
			# msg 2916/2959 (cowir-ai grammar ruling): NULLARY and night-band ONLY — no operator, no value, no dusk. Truth condition is exactly GameState.is_night(), because shipping a rule vocabulary term whose meaning diverges from the identically-named engine method is a lying name: the player reads `is_night`, reasons from observed game behaviour, and gets a rule that fires on a band they didn't expect. If "at dusk" is ever wanted it's a SECOND nullary sibling (is_dusk), never a band parameter — a parameterized band can be malformed by the Rule Composer LLM ("midnight"), a nullary cannot.
			var gs: Node = get_node_or_null("/root/GameState")
			if gs == null or not gs.has_method("is_night"):
				return false
			return bool(gs.is_night())

		"weather":
			# Weather v2 (2026-09-04): parameterized like has_status — {type:"weather",
			# weather:"storm"}. Truth is exactly GameState.get_weather() == value, same
			# lying-name discipline as is_night: the term means what the engine method means.
			var gs_w: Node = get_node_or_null("/root/GameState")
			if gs_w == null or not gs_w.has_method("get_weather"):
				return false
			return str(gs_w.get_weather()) == str(condition.get("weather", ""))

		"always":
			return true

	# Unknown condition type - log warning for debugging
	push_warning("AutobattleSystem: Unknown condition type '%s'" % cond_type)
	return false


## Conditions whose payload field carries the SUBJECT of the test. Absence never fails loudly: the
## evaluator's "" default makes has_status/item_count/has_buff permanently FALSE, and not_has_buff
## permanently TRUE — and an always-true condition shadows every rule below it under
## first-match-wins, so a missing `stat` silently disables the rest of the script.
const CONDITION_REQUIRED_FIELD := {
	"has_status": "status",
	"not_has_status": "status",
	"ally_has_status": "status",
	"enemy_has_status": "status",
	"not_enemy_has_status": "status",
	"enemy_weak_to": "element",
	"enemy_resists": "element",
	"item_count": "item_id",
	"has_buff": "stat",
	"not_has_buff": "stat",
	"weather": "weather",
}

## Conditions carrying no payload beyond op/value. With the map above this must cover
## CONDITION_TYPES exactly — a type in neither is one validate_rule waves through unexamined.
const CONDITION_NO_PAYLOAD := [
	"hp_percent", "mp_percent", "ap", "enemy_hp_percent", "ally_hp_percent", "ally_mp_percent",
	"turn", "enemy_count", "ally_count", "setup_complete", "is_night", "ally_dead", "ally_fallen", "always",
	"volatility_band", "enemy_charging", "enemy_signature_in",
]


func validate_rule(rule: Dictionary, deep_check_character_id: String = "") -> Array[String]:
	var errors: Array[String] = []
	if not rule.has("conditions"):
		errors.append("missing 'conditions' array")
	elif typeof(rule["conditions"]) != TYPE_ARRAY:
		errors.append("'conditions' must be an array")
	if not rule.has("actions"):
		errors.append("missing 'actions' array")
	elif typeof(rule["actions"]) != TYPE_ARRAY:
		errors.append("'actions' must be an array")
	if errors.size() > 0:
		return errors
	## ⛔ A RULE-LEVEL `logic` OTHER THAN "AND" IS REFUSED, BECAUSE THE LIVE EVALUATOR
	## IGNORES THE KEY. `_evaluate_grid_rule` hard-ANDs its conditions and never reads
	## `logic`; the only function that honours it, `_evaluate_rule`, is dead (its own
	## comment says so, and it has no caller in src/). `create_rule` writes
	## `"logic": "AND"`, so the key IS part of the shared format — which is why a
	## hand-edited or imported script could carry "OR", validate clean, and then fire
	## only when EVERY condition held. Silently inverted, not rejected.
	## The validator is the right layer: ScriptShareManager runs every imported rule
	## through here, so the player hears about it at import instead of wondering why a
	## rule never triggers.
	if rule.has("logic") and str(rule["logic"]).strip_edges().to_upper() != "AND":
		errors.append("rule 'logic' is '%s', but only 'AND' is evaluated — every condition must hold. For OR, split the rule into one rule per branch: rules are tried top-to-bottom and the first match wins, so separate rules ARE the or." % [rule["logic"]])
	for c in rule["conditions"]:
		if typeof(c) != TYPE_DICTIONARY:
			errors.append("condition must be a dictionary: %s" % [c])
			continue
		var ctype: String = str(c.get("type", ""))
		if not CONDITION_TYPES.has(ctype):
			errors.append("unknown condition type: '%s'" % ctype)
			continue
		if c.has("op") and not OPERATORS.has(str(c["op"])):
			errors.append("unknown operator: '%s'" % c["op"])
		## The field must be PRESENT, before weather's stronger vocabulary check below. Six of the
		## seven were unchecked: a status rule with no `status`, an item rule with no `item_id`.
		if CONDITION_REQUIRED_FIELD.has(ctype):
			var need: String = str(CONDITION_REQUIRED_FIELD[ctype])
			if str(c.get(need, "")).strip_edges() == "":
				errors.append("condition '%s' requires '%s' — without it the evaluator compares against \"\" and the rule can never match (not_has_buff instead matches ALWAYS, hiding every rule below it)" % [ctype, need])
		# Weather values validate against the flat vocabulary so an LLM-composed or
		# hand-typed bad value fails at decode, not silently-never-fires in battle.
		if ctype == "weather" and not GameState.all_weather_conditions().has(str(c.get("weather", ""))):
			errors.append("unknown weather condition: '%s'" % c.get("weather", ""))
	for a in rule["actions"]:
		if typeof(a) != TYPE_DICTIONARY:
			errors.append("action must be a dictionary: %s" % [a])
			continue
		var atype: String = str(a.get("type", ""))
		if not ACTION_TYPES.has(atype):
			errors.append("unknown action type: '%s'" % atype)
			continue
		if atype == "ability" and not a.has("id"):
			errors.append("action type 'ability' requires 'id'")
		if atype == "item" and not a.has("id"):
			errors.append("action type 'item' requires 'id'")
		if a.has("target") and not TARGET_TYPES.has(str(a["target"])):
			errors.append("unknown target type: '%s'" % a["target"])
	if errors.is_empty() and deep_check_character_id != "":
		errors.append_array(_deep_check_rule(rule, deep_check_character_id))
	return errors


## The kit the fizzle deep-check validates against, exposed so the LLM prompt can
## be built from the SAME source it will be judged by.
##
## RuleComposer knows the character; build_rule_composition never received it, so
## the prompt said "must belong to THIS character's level-1 kit" without naming
## the character or listing the kit, and could not state MP costs or the pool at
## all. Measured against 20 real llama3 replies: 0 of 10 compositions survived the
## deep check for cleric, fighter OR mage — every one lost to a guessed ability id
## or an mp_percent guard the model had no numbers to compute.
##
## Returning it from here rather than re-deriving it in the prompt builder is the
## point: a second copy of this derivation would drift from the validator, and the
## failure mode of that drift is a prompt that confidently teaches rules the
## validator then rejects.
func get_deep_check_kit(character_id: String) -> Dictionary:
	# He has no job: his kit is the fixed four, all free.
	if character_id == CompanionData.ID:
		var guest_costs: Dictionary = {}
		for aid in CompanionData.KIT:
			guest_costs[aid] = int(JobSystem.get_ability(aid).get("mp_cost", 0))
		return {"resolved": true, "job_id": "", "kit": Array(CompanionData.KIT), "full_kit": Array(CompanionData.KIT), "max_mp": CompanionData.MAX_MP, "costs": guest_costs}
	var job_id: String = _resolve_job_for_character(character_id)
	var job: Dictionary = JobSystem.get_job(job_id)
	if job.is_empty():
		return {"resolved": false, "job_id": job_id, "kit": [], "full_kit": [], "max_mp": 0, "costs": {}}
	var kit: Array = (job.get("abilities", []) as Array).duplicate()
	var free_move: Dictionary = job.get("free_move", {})
	if free_move.has("ability_id"):
		kit.append(free_move["ability_id"])
	var full_kit: Array = kit.duplicate()
	for lvl_key in (job.get("abilities_at_level", {}) as Dictionary).keys():
		for aid in (job["abilities_at_level"][lvl_key] as Array):
			full_kit.append(aid)
	var costs: Dictionary = {}
	for aid in kit:
		costs[str(aid)] = int(JobSystem.get_ability(str(aid)).get("mp_cost", 0))
	return {
		"resolved": true,
		"job_id": job_id,
		"kit": kit,
		"full_kit": full_kit,
		"max_mp": int(job.get("stat_modifiers", {}).get("max_mp", 1)),
		"costs": costs,
	}


## Reachability-only slice, for UNTRUSTED imports. The MP-guard arm below is an authoring-STYLE
## rule — deliberately strict for LLM output — and it fires on ordinary hand-written rules like
## "hp < 50 -> cure". Surfacing it on every shared code would train players to ignore advisories,
## so an import asks only "can this rule fire for this character AT ALL".
func deep_check_reachability(rule: Dictionary, character_id: String) -> Array[String]:
	return _deep_check_rule(rule, character_id, true)


## Item 13 fast-follow (cowir-ai convergence, msg 2038): fizzle-correctness
## deep-check for one rule against one character. Catches what grammar can't:
## hallucinated ability/item ids, abilities outside the character's level-1
## kit, and MP-starved rules — all three fizzle-consume a turn at runtime via
## BM's can_use_ability path. RuleComposer's second-pass lint opts in with
## validate_rule(rule, character_id). Per-rule scope is deliberately STRICTER
## than the whole-script view (no earlier-refill-rule credit): stricter =
## safer for LLM-composed output. ⚠️ So do NOT run this over the shipped
## preset catalog and read the output as defects — four correct presets fail
## it, because their catch-all is protected by a 0-MP rule ABOVE it that this
## scope cannot see. That whole-script lint used to be named here and exist
## nowhere; it is now test_a_preset_can_always_afford_its_last_rule.
func _deep_check_rule(rule: Dictionary, character_id: String, reachability_only: bool = false) -> Array[String]:
	var errors: Array[String] = []
	var ctx: Dictionary = get_deep_check_kit(character_id)
	if not bool(ctx.get("resolved", false)):
		errors.append("cannot resolve job for character '%s' — deep check unavailable" % character_id)
		return errors
	var job_id: String = str(ctx["job_id"])
	var kit: Array = ctx["kit"]
	var full_kit: Array = ctx["full_kit"]
	var max_mp: int = int(ctx["max_mp"])
	var mp_cost_sum: int = 0
	for a in rule.get("actions", []):
		var atype: String = str(a.get("type", ""))
		if atype == "ability":
			var aid: String = str(a.get("id", ""))
			var ability: Dictionary = JobSystem.get_ability(aid)
			if ability.is_empty():
				errors.append("unknown ability '%s'" % aid)
				continue
			if not (aid in kit):
				## ⛔ THE SUFFIX IS THE WHOLE POINT: THIS IS NOT A FIZZLE AND THIS LINT USED TO IMPLY IT
				## WAS. `_action_can_be_attempted` refuses an ability the character has not learned, so
				## the rule is SKIPPED and the next one runs -- no turn is consumed. The Cleric's three
				## `esuna` rules sit above its antidote/echo_herbs rows precisely so a level-1 Cleric
				## degrades to items, which it does. Read as a fizzle, this message sent me to redesign
				## three rules whose runtime behaviour was already correct (cowir-main, 2026-10-27).
				## The leading clause is unchanged because test_rule_composer_fizzle_deep_check asserts
				## the substring; only the consequence is added.
				errors.append("ability '%s' not in %s's level-1 kit — the rule is SKIPPED until learned, so a level-1 character never reaches it (a dead rule, NOT a fizzle)" % [aid, job_id])
			var action_cost: int = int(ability.get("mp_cost", 0))
			# Upgrades: baseline must be level-1-safe (above), each upgrade must be
			# learnable somewhere in the job's roster, cost check uses worst case.
			for up in (a.get("upgrades", []) as Array):
				var up_id: String = str(up)
				var up_ability: Dictionary = JobSystem.get_ability(up_id)
				if up_ability.is_empty():
					errors.append("unknown upgrade ability '%s'" % up_id)
					continue
				if not (up_id in full_kit):
					errors.append("upgrade ability '%s' not learnable by %s at any level" % [up_id, job_id])
					continue
				action_cost = maxi(action_cost, int(up_ability.get("mp_cost", 0)))
			mp_cost_sum += action_cost
		elif atype == "item":
			var iid: String = str(a.get("id", ""))
			if ItemSystem.get_item(iid).is_empty():
				errors.append("unknown item '%s'" % iid)
	if not reachability_only and mp_cost_sum > 0 and max_mp > 0:
		var need_pct: int = ceili(float(mp_cost_sum) / float(max_mp) * 100.0)
		var guarded: bool = false
		for c in rule.get("conditions", []):
			if str(c.get("type", "")) == "mp_percent" and str(c.get("op", "")) == ">=" \
					and int(c.get("value", 0)) >= need_pct:
				guarded = true
		if not guarded:
			errors.append("rule costs %d MP (%d%% of %s's base pool) with no mp_percent >= %d guard — would fizzle-consume the turn" % [mp_cost_sum, need_pct, job_id, need_pct])
	return errors


func _compare_str(a: float, op: String, b: float) -> bool:
	"""Compare two values with a string operator"""
	match op:
		"<":
			return a < b
		"<=":
			return a <= b
		"==":
			return a == b
		">=":
			return a >= b
		">":
			return a > b
		"!=":
			return a != b
	# Tick 216: unknown comparison operator — symmetry with the existing _evaluate_grid_condition unknown-type warning at line ~295. Pre-fix a corrupt op like "=" or ">>" silently returned false; rules never matched and players had no way to diagnose.
	push_warning("[AutobattleSystem] _compare_str: unknown op='%s' (expected <, <=, ==, >=, >, !=) — comparison treated as false" % op)
	return false


func _rule_to_actions(combatant: Combatant, rule: Dictionary) -> Array[Dictionary]:
	"""Convert a grid-format rule to an array of battle actions"""
	var actions: Array[Dictionary] = []

	if not rule.has("actions") or rule["actions"].size() == 0:
		actions.append(_get_default_action(combatant))
		return actions

	for action_def in rule["actions"]:
		var action = _action_def_to_action(combatant, action_def)
		if action.size() > 0:
			actions.append(action)

	if actions.size() == 0:
		actions.append(_get_default_action(combatant))

	return actions


func _action_def_to_action(combatant: Combatant, action_def: Dictionary) -> Dictionary:
	"""Convert a grid-format action definition to a battle action"""
	var action_type = action_def.get("type", "attack")
	## ⛔ A rule that names NO target used to default to lowest_hp_enemy for EVERYTHING. Measured on the
	## live evaluator: an untargeted `cure`, `protect`, `esuna` or the Mage's self-only `channel` all
	## resolved to the Goblin — the heal then fizzled (nobody healed, no MP spent, turn wasted), and an
	## untargeted `potion` was WORSE: ItemSystem healed the goblin 60 -> 300 and consumed the item.
	## The grid editor always writes a target, so the reachable paths are shared COWIR1: codes, hand-edited
	## JSON and older saved scripts (cowir-ai 11481, who fixed the composer's half). An EXPLICIT target is
	## still obeyed exactly as written — this only supplies the default the action's own data implies.
	var target_type = action_def.get("target", _implied_target(action_def))

	match action_type:
		"attack":
			return {
				"type": "attack",
				"target": _get_target_by_type(combatant, target_type)
			}

		"ability":
			var ability_id: String = _resolve_ability_upgrade(combatant, action_def)
			return {
				"type": "ability",
				"ability_id": ability_id,
				"targets": _resolve_ability_targets(combatant, ability_id, target_type)
			}

		"item":
			var item_id = action_def.get("id", "")
			## The grid editor stores every item as target "self" (potions, antidotes). Phoenix Down
			## is a revive: self is the living caster, battle drops that target, and the turn fizzles
			## while the KO'd ally stays down. Aim at an ally revive() will accept instead.
			if _item_revives(str(item_id)):
				var fallen: Array[Combatant] = _get_revivable_allies(combatant)
				var picked: Array = []
				if fallen.size() > 0:
					picked.append(fallen[0])
				return {
					"type": "item",
					"item_id": item_id,
					"targets": picked
				}
			return {
				"type": "item",
				"item_id": item_id,
				"targets": [_get_target_by_type(combatant, target_type)]
			}

		"defer":
			return {
				"type": "defer"
			}

		_:
			push_warning("AutobattleSystem: Unknown action type '%s', defaulting to attack" % action_type)
			return {
				"type": "attack",
				"target": _get_target_by_type(combatant, "lowest_hp_enemy")
			}


## Preset level-evolution: walk optional upgrades weakest→strongest, pick the
## last one this combatant has learned; fall back to the baseline id when none
## qualify. Same target_type required per upgrade (author responsibility).
func _resolve_ability_upgrade(combatant: Combatant, action_def: Dictionary) -> String:
	var baseline: String = str(action_def.get("id", ""))
	var upgrades: Array = action_def.get("upgrades", []) as Array
	if upgrades.is_empty():
		return baseline
	var chosen: String = baseline
	for candidate in upgrades:
		var cand_id: String = str(candidate)
		if cand_id == "":
			continue
		if _upgrade_is_usable(combatant, cand_id):
			chosen = cand_id
	return chosen


## AN UNAFFORDABLE UPGRADE BURNS THE TURN, so affordability belongs to RESOLUTION and not to a
## guard. `JobSystem.can_use_ability` refuses on `current_mp < cost` and `_execute_ability` simply
## returns -- no re-selection, no step down to the baseline, turn consumed.
##
## The `mp_percent` guard cannot carry this: `_deep_check_rule` sizes it with `ceili` against the
## job's BASE pool, which is the MINIMUM SUFFICIENT percent and therefore has zero margin by
## construction (firaga 32 of the Mage's 80 -> exactly 40), while `get_mp_percentage` divides by the
## LIVE pool. Permanent `max_mp` injuries shrink the live pool and STACK unbounded -- Mana drain
## wound 5 and Spirit fracture 7, scaled 1 + job_level * 0.05 -- so enough of them put the guard's
## firing threshold below the spell's cost (cowir-music, 2026-10-27).
##
## Asking the SAME function execution asks is the point: it also honours `silence` and the passive
## `mp_cost_multiplier` through `get_ability_mp_cost`, which a local `current_mp >= mp_cost` would
## have gotten wrong. Resolution and execution now agree by construction rather than by matching
## arithmetic in two places.
func _upgrade_is_usable(combatant: Combatant, ability_id: String) -> bool:
	if combatant == null or ability_id == "":
		return false
	## No JobSystem means no cost data, and an unknown cost is not evidence of unaffordability --
	## refusing here would silently disable every upgrade, which is the defect this file just fixed.
	if JobSystem == null:
		return _combatant_has_learned(combatant, ability_id)
	return JobSystem.can_use_ability(combatant, ability_id)


func _combatant_has_learned(combatant: Combatant, ability_id: String) -> bool:
	## Delegates to Combatant.knows_ability — struktured 2026-09-06: "just have a general guard on
	## if u have the ability or not at all, provenance irrelevant." This was a SECOND derivation
	## covering only kit + free_move + level, so autobattle upgrade resolution denied anything you
	## LEARNED, PURCHASED, or got from a SECONDARY JOB — the last being the exact gap he reported as
	## "2ndary job does nothing apparently", fixed in knows_ability and not in this copy.
	if combatant == null or ability_id == "":
		return false
	return combatant.knows_ability(ability_id)

func _get_target_by_type(combatant: Combatant, target_type: String) -> Combatant:
	"""Get target based on target type string. For multi-target types like all_allies,
	returns the first member of the group; callers needing the full array should call
	_get_targets_by_type or rely on _resolve_ability_targets for ability execution."""
	match target_type:
		"lowest_hp_enemy":
			return _get_lowest_hp_enemy(combatant)
		"highest_hp_enemy":
			return _get_highest_hp_enemy(combatant)
		"random_enemy":
			var enemies = _get_enemies_for(combatant)
			return enemies[randi() % enemies.size()] if enemies.size() > 0 else null
		"lowest_hp_ally":
			return _get_lowest_hp_ally(combatant)
		"lowest_magic_defense_enemy":
			return _get_lowest_magic_defense_enemy(combatant)
		"highest_atk_enemy":
			return _get_highest_atk_enemy(combatant)
		"highest_speed_enemy":
			return _get_highest_speed_enemy(combatant)
		"weakest_to_ability":
			# Attack/item path has no ability element — collapse to lowest-HP of
			# non-immune. Ability actions route through _resolve_ability_targets,
			# which supplies the real element.
			return _get_weakness_target(combatant, "")
		"all_allies":
			# Single-target fallback: first living ally (used when caller can't expand)
			var allies = _get_all_alive_allies(combatant)
			return allies[0] if allies.size() > 0 else combatant
		"single_ally":
			# Same subject as a heal without a more specific pick: the most hurt living ally.
			return _get_lowest_hp_ally(combatant)
		"dead_ally":
			var fallen: Array[Combatant] = _get_dead_allies_for(combatant)
			if fallen.is_empty():
				fallen = _get_revivable_allies(combatant)
			return fallen[0] if fallen.size() > 0 else null
		"self":
			return combatant
		_:
			push_warning("AutobattleSystem: Unknown target type '%s', defaulting to lowest_hp_enemy" % target_type)
			return _get_lowest_hp_enemy(combatant)


func _get_targets_by_type(combatant: Combatant, target_type: String) -> Array[Combatant]:
	"""Multi-target resolver. Returns the full party for 'all_allies' / 'all_enemies',
	otherwise wraps the single _get_target_by_type result in a one-element array."""
	match target_type:
		"all_allies":
			return _get_all_alive_allies(combatant)
		"all_enemies":
			return _get_enemies_for(combatant)
		_:
			var t = _get_target_by_type(combatant, target_type)
			var arr: Array[Combatant] = []
			if t != null:
				arr.append(t)
			return arr


## The target an action with no `target` key should get, read from the thing it actually does.
## Offensive stays lowest_hp_enemy, which is what every rule without a target used to get.
func _implied_target(action_def: Dictionary) -> String:
	var kind: String = str(action_def.get("type", "attack"))
	if kind == "ability":
		var js = get_node_or_null("/root/JobSystem")
		if js and js.has_method("get_ability"):
			var ability = js.get_ability(str(action_def.get("id", "")))
			if ability is Dictionary and not ability.is_empty():
				match str(ability.get("target_type", "")):
					"single_ally", "all_allies", "dead_ally":
						return "lowest_hp_ally"
					"self":
						return "self"
	elif kind == "item":
		var its = get_node_or_null("/root/ItemSystem")
		if its and its.has_method("get_item"):
			var item = its.get_item(str(action_def.get("id", "")))
			if item is Dictionary and not item.is_empty():
				var t: int = int(item.get("target_type", its.TargetType.SINGLE_ALLY))
				if t == its.TargetType.SINGLE_ALLY or t == its.TargetType.ALL_ALLIES:
					return "lowest_hp_ally"
				if t == its.TargetType.SELF:
					return "self"
	return "lowest_hp_enemy"


func _resolve_ability_targets(combatant: Combatant, ability_id: String, target_type: String) -> Array[Combatant]:
	"""Resolve the targets array for an ability action.
	If the ability's own target_type is 'all_allies' / 'all_enemies', expand to the
	full group regardless of the script target string — fixes Bard Battle Hymn /
	Inspiring Melody silently hitting one enemy."""
	var js = get_node_or_null("/root/JobSystem")
	if js and js.has_method("get_ability"):
		var ability = js.get_ability(ability_id)
		if ability is Dictionary and not ability.is_empty():
			var ab_target = ability.get("target_type", "")
			if ab_target == "all_allies":
				return _get_all_alive_allies(combatant)
			if ab_target == "all_enemies":
				return _get_enemies_for(combatant)
			## `dead_ally` is the ONLY target_type whose subject is excluded by the normal ally
			## helpers — _get_allies_for filters is_alive, so lowest_hp_ally can never return a
			## corpse and every revival rule aimed itself at a living member. Live skips living
			## targets (BattleManager:5473), so raise was inert in BOTH engines.
			## Revival additionally skips permakilled: revive() refuses them, and the first corpse
			## in party order was often that one, so the ordinary KO behind them stayed down.
			## Undo Death is type meta and still receives the permakilled ally.
			if ab_target == "dead_ally":
				var fallen: Array[Combatant] = _get_dead_allies_for(combatant)
				if str(ability.get("type", "")) == "revival":
					fallen = _get_revivable_allies(combatant)
				var one: Array[Combatant] = []
				if fallen.size() > 0:
					one.append(fallen[0])
				return one
	# "Exploit Weakness": aim this ability at the enemy weak to its own element.
	if target_type == "weakest_to_ability":
		var element: String = ""
		if js and js.has_method("get_ability"):
			var ab2 = js.get_ability(ability_id)
			if ab2 is Dictionary and ab2.get("element") != null:
				element = str(ab2.get("element"))
		var wt: Combatant = _get_weakness_target(combatant, element)
		var out: Array[Combatant] = []
		if wt != null:
			out.append(wt)
		return out
	return _get_targets_by_type(combatant, target_type)


func _get_all_alive_allies(combatant: Combatant) -> Array[Combatant]:
	"""Living allies for a combatant, including the combatant itself when alive."""
	var allies := _get_allies_for(combatant)
	if combatant.is_alive and not (combatant in allies):
		allies.append(combatant)
	return allies


func _get_character_id(combatant: Combatant) -> String:
	"""Get unique character ID for a combatant"""
	return combatant.rules_id()


func _get_item_count(combatant: Combatant, item_id: String) -> int:
	"""Get count of an item in inventory"""
	## A PC counts the party's one bag, the benched roster during a spotlight; headless mirrors its party into player_party.
	var bm = get_node_or_null("/root/BattleManager")
	if bm != null and combatant in bm.player_party:
		var bag: Array = bm.consumable_bag(combatant) if bm.has_method("consumable_bag") else bm.player_party
		return ItemSystem.party_item_count(bag, item_id)
	# Check if combatant has get_item_count method
	if combatant.has_method("get_item_count"):
		return combatant.get_item_count(item_id)
	# Fallback: check GameState inventory
	var game_state = get_node_or_null("/root/GameState")
	if game_state and game_state.has_method("get_item_count"):
		return game_state.get_item_count(item_id)
	return 0


## Character script management
func is_autobattle_enabled(character_id: String) -> bool:
	"""Check if autobattle is enabled for a character"""
	return autobattle_enabled.get(character_id, false)


func set_autobattle_enabled(character_id: String, enabled: bool) -> void:
	"""Enable or disable autobattle for a character"""
	autobattle_enabled[character_id] = enabled
	character_script_changed.emit(character_id)
	# Tick 247 / 254: centralized event-flag ratchet so a toast fires
	# the first time the player enables autobattle for any character.
	if enabled and PartyChatSystem:
		PartyChatSystem.fire_event_flag("event_flag_first_autobattle_enabled")


func toggle_autobattle(character_id: String) -> bool:
	"""Toggle autobattle for a character, returns new state"""
	var new_state = not is_autobattle_enabled(character_id)
	set_autobattle_enabled(character_id, new_state)
	return new_state


func get_character_script(character_id: String) -> Dictionary:
	"""Get active autobattle script for a character"""
	if character_id == CompanionData.ID:
		return _companion_script()
	_ensure_character_profiles(character_id)
	var data = character_profiles[character_id]
	var active_idx = data.get("active", 0)
	var profiles = data.get("profiles", [])
	if active_idx < profiles.size():
		return profiles[active_idx].get("script", {})
	return create_default_character_script(character_id)


## Render a character's active rules as prose an LLM can reason about.
## Priority order is the strategy — rules are numbered because first match wins.
func describe_script_for_llm(character_id: String, max_rules: int = 6) -> String:
	return describe_rules_for_llm(get_character_script(character_id).get("rules", []) as Array, max_rules)


## Pure half of describe_script_for_llm — takes rules directly so it is testable
## without touching character_profiles or the user:// save path.
func describe_rules_for_llm(rules: Array, max_rules: int = 6) -> String:
	if rules.is_empty():
		return ""
	var lines: PackedStringArray = PackedStringArray()
	var shown: int = mini(max_rules, rules.size())
	for i in range(shown):
		var rule: Variant = rules[i]
		if not (rule is Dictionary):
			continue
		lines.append("%d. %s" % [i + 1, describe_rule_for_llm(rule as Dictionary)])
	# Say what was withheld rather than truncate silently.
	if rules.size() > shown:
		lines.append("   (+%d further rules, lower priority)" % (rules.size() - shown))
	return "\n".join(lines)


## The same reading for a PLAYER: abilities and items by their display names, not their ids.
func describe_rules_for_player(rules: Array) -> String:
	var lines: PackedStringArray = PackedStringArray()
	for i in range(rules.size()):
		if rules[i] is Dictionary:
			lines.append("%d. %s" % [i + 1, describe_rule_for_llm(rules[i] as Dictionary, true)])
	return "\n".join(lines)


## One rule as "IF <conditions> THEN <actions>". Unknown keys degrade to their raw id.
func describe_rule_for_llm(rule: Dictionary, display_names: bool = false) -> String:
	var conds: Array = rule.get("conditions", []) as Array
	var cond_parts: PackedStringArray = PackedStringArray()
	for c in conds:
		if c is Dictionary:
			cond_parts.append(_describe_condition_for_llm(c as Dictionary, display_names))
	var acts: Array = rule.get("actions", []) as Array
	var act_parts: PackedStringArray = PackedStringArray()
	for a in acts:
		if a is Dictionary:
			act_parts.append(_describe_action_for_llm(a as Dictionary, display_names))
	var cond_text: String = " AND ".join(cond_parts) if cond_parts.size() > 0 else "ALWAYS"
	var act_text: String = " + ".join(act_parts) if act_parts.size() > 0 else "(no action)"
	return "IF %s THEN %s" % [cond_text, act_text]


func _describe_condition_for_llm(c: Dictionary, display_names: bool = false) -> String:
	var ctype: String = str(c.get("type", "?"))
	if ctype == "always":
		return "ALWAYS"
	var label: String = str(CONDITION_TYPES.get(ctype, ctype))
	## The subject is the field the validator requires for this type, so the reading cannot drop it.
	var subject: String = ""
	var key: String = str(CONDITION_REQUIRED_FIELD.get(ctype, ""))
	if key != "" and c.has(key):
		var shown: String = str(c[key])
		if display_names and key == "item_id":
			shown = str(ItemSystem.get_item(shown).get("name", shown))
		subject = " " + shown
	var op: String = str(c.get("op", c.get("compare_op", "")))
	if op == "" or not c.has("value"):
		return (label + subject).strip_edges()
	return "%s%s %s %s" % [label, subject, op, str(c.get("value", ""))]


func _describe_action_for_llm(a: Dictionary, display_names: bool = false) -> String:
	var atype: String = str(a.get("type", "?"))
	var name: String = str(ACTION_TYPES.get(atype, atype)).to_lower()
	var id: String = str(a.get("id", ""))
	if display_names and id != "":
		var row: Dictionary = ItemSystem.get_item(id) if atype == "item" else JobSystem.get_ability(id)
		id = str(row.get("name", id))
	var target: String = str(a.get("target", ""))
	var out: String = name if id == "" else "%s %s" % [name, id]
	if target != "":
		out += " -> " + str(TARGET_TYPES.get(target, target))
	return out


## THE CHOKE POINT FOR EVERY SCRIPT WRITE — editor, LLM composer, COWIR1: import, save load,
## autogrind restore. It deliberately does NOT clamp to the grid's MAX_RULES: that 32 is a
## UI-ADD budget, a >32 script renders and runs fine, and both clamp shapes lose player data.
## See the const's own note in AutobattleGridEditor.
func set_character_script(character_id: String, script: Dictionary) -> void:
	"""Set active autobattle script for a character"""
	if character_id == CompanionData.ID:
		_set_companion_script(script)
		return
	_ensure_character_profiles(character_id)
	var data = character_profiles[character_id]
	var active_idx = data.get("active", 0)
	var profiles = data.get("profiles", [])
	if active_idx < profiles.size():
		profiles[active_idx]["script"] = script
	## Observed counts are keyed by rule INDEX, and editing the grid renumbers them — insert a
	## rule at the top and every count silently describes a different rule. Drop them with the
	## edit; a stale count is worse than none, because it reads as evidence.
	reset_rule_fire_counts(character_id)
	_save_character_profiles()
	character_script_changed.emit(character_id)


## The companion's rules live in the SAVE (GameState.companion.script), not in the machine-wide
## profiles.json: they are per playthrough, and later they become a boss.
func _companion_script() -> Dictionary:
	var gs: Node = get_node_or_null("/root/GameState") if is_inside_tree() else null
	if gs == null or not ("companion" in gs):
		return CompanionData.default_script()
	var stored: Variant = gs.companion.get("script")
	if not (stored is Dictionary) or not (stored as Dictionary).has("rules"):
		gs.companion["script"] = CompanionData.default_script()
	return gs.companion["script"]


func _set_companion_script(script: Dictionary) -> void:
	var gs: Node = get_node_or_null("/root/GameState") if is_inside_tree() else null
	if gs != null and "companion" in gs:
		gs.companion["script"] = script
	reset_rule_fire_counts(CompanionData.ID)
	character_script_changed.emit(CompanionData.ID)


## Profile Management Functions

func _ensure_character_profiles(character_id: String) -> void:
	"""Ensure character has profile data initialized"""
	if not character_profiles.has(character_id):
		# Check for legacy migration
		if character_scripts.has(character_id):
			# Migrate legacy script to first profile
			var legacy_script = character_scripts[character_id]
			character_profiles[character_id] = {
				"profiles": [{"name": "Default", "script": legacy_script}],
				"active": 0
			}
		else:
			# Create fresh default profiles
			character_profiles[character_id] = _create_default_profiles(character_id)


func _create_default_profiles(character_id: String) -> Dictionary:
	"""Create default profile set for a character.
	Item 13: profile 0 stays the tuned per-job default script; profiles 1-2
	seed the job's Defensive/Aggressive presets from AutobattleRuleTemplates
	so their names promise what they contain. Jobs without catalog presets
	(advanced/meta) fall back to legacy empty custom slots."""
	var profiles = [
		{"name": "Default", "script": create_default_character_script(character_id)}
	]
	var job_id: String = _resolve_job_for_character(character_id)
	for template in AutobattleRuleTemplates.find_for_job(job_id):
		var stance: String = str(template.get("stance", ""))
		if stance == "balanced":
			continue  # profile 0's tuned default already covers the balanced stance
		profiles.append({
			"name": str(template.get("name", "Preset")),
			"script": AutobattleRuleTemplates.build_script(template, character_id)
		})
	while profiles.size() < 3:
		profiles.append({"name": "Custom %d" % profiles.size(), "script": _create_empty_script(character_id)})
	return {"profiles": profiles, "active": 0}


func _resolve_job_for_character(character_id: String) -> String:
	"""character_id → job_id: the LIVE party first, then the named-starter map, then the id
	itself (covers job-named characters like 'bard')."""
	## The GameState arm was gated on a has_method check for a getter declared NOWHERE in src/,
	## so the guard was permanently false and the branch dead. That left
	## CHARACTER_JOB_IDS, a STATIC map, as the only answer for the five starters — and jobs are
	## changeable (JobSystem.job_changed), so Mira read as a cleric forever after switching.
	## Live job first; the map is now the fallback for characters not currently in the party.
	var live: String = _live_job_id_for(character_id)
	if live != "":
		return live
	if CHARACTER_JOB_IDS.has(character_id):
		return CHARACTER_JOB_IDS[character_id]
	return character_id


## Reads the job the character actually has right now. The save snapshot lags a job
## change until the next menu open, so this prefers the live roster. Matched on the
## same name→id derivation _get_character_id uses.
func _live_job_id_for(character_id: String) -> String:
	var game_state = get_node_or_null("/root/GameState") if is_inside_tree() else null
	if game_state == null or not ("player_party" in game_state):
		return ""
	var rows: Array = game_state.party_for_queries() if game_state.has_method("party_for_queries") else game_state.player_party
	for entry in rows:
		if not (entry is Dictionary):
			continue
		if str(entry.get("name", "")).to_lower().replace(" ", "_") != character_id:
			continue
		return str(entry.get("job_id", ""))
	return ""


func _create_empty_script(character_id: String) -> Dictionary:
	"""Create an empty script template"""
	return {
		"character_id": character_id,
		"name": "Empty",
		"rules": [
			{
				"conditions": [{"type": "always"}],
				"actions": [{"type": "attack", "target": "lowest_hp_enemy"}],
				"enabled": true
			}
		]
	}


func get_character_profiles(character_id: String) -> Array:
	"""Get all profiles for a character"""
	_ensure_character_profiles(character_id)
	return character_profiles[character_id].get("profiles", [])


func get_active_profile_index(character_id: String) -> int:
	"""Get index of active profile"""
	_ensure_character_profiles(character_id)
	return character_profiles[character_id].get("active", 0)


func get_active_profile_name(character_id: String) -> String:
	"""Get name of active profile"""
	_ensure_character_profiles(character_id)
	var data = character_profiles[character_id]
	var active_idx = data.get("active", 0)
	var profiles = data.get("profiles", [])
	if active_idx < profiles.size():
		return profiles[active_idx].get("name", "Default")
	return "Default"


func set_active_profile(character_id: String, index: int) -> void:
	"""Set active profile by index"""
	_ensure_character_profiles(character_id)
	var profiles = character_profiles[character_id].get("profiles", [])
	if index >= 0 and index < profiles.size():
		character_profiles[character_id]["active"] = index
		_save_character_profiles()
		character_script_changed.emit(character_id)


func create_new_profile(character_id: String, name: String = "") -> int:
	"""Create a new profile for character, returns index or -1 if at max"""
	_ensure_character_profiles(character_id)
	var profiles = character_profiles[character_id].get("profiles", [])

	if profiles.size() >= MAX_PROFILES_PER_CHARACTER:
		return -1

	if name.is_empty():
		name = "Custom %d" % (profiles.size() + 1)

	profiles.append({
		"name": cap_profile_name(name),
		"script": _create_empty_script(character_id)
	})

	_save_character_profiles()
	return profiles.size() - 1


func rename_profile(character_id: String, index: int, new_name: String) -> bool:
	"""Rename a profile"""
	_ensure_character_profiles(character_id)
	var profiles = character_profiles[character_id].get("profiles", [])

	if index < 0 or index >= profiles.size() or new_name.is_empty():
		return false

	profiles[index]["name"] = cap_profile_name(new_name)
	_save_character_profiles()
	return true



## Every profile-name writer goes through this (create, rename, an installed composition), so a name can never be
## longer than the rename keyboard allows: an LLM-composed title used to become the profile name uncapped and run off
## the editor's profile pill. Over the cap it is cut with "…" INSIDE the cap. Names already in a save are not touched.
static func cap_profile_name(n: String) -> String:
	if n.length() <= PROFILE_NAME_MAX:
		return n
	return n.substr(0, PROFILE_NAME_MAX - 1).strip_edges() + "…"


func install_composition_as_new_profile(character_id: String, composition: Dictionary) -> int:
	"""Install an LLM-composed script as a brand-new profile; never overwrites, -1 if at max"""
	_ensure_character_profiles(character_id)
	var profiles = character_profiles[character_id].get("profiles", [])

	if profiles.size() >= MAX_PROFILES_PER_CHARACTER:
		return -1

	var comp_name: String = str(composition.get("name", ""))
	if comp_name.is_empty() or comp_name == "<null>":
		comp_name = "Composed %d" % (profiles.size() + 1)
	var raw_rules = composition.get("rules", [])
	var rules: Array = raw_rules if raw_rules is Array else []
	profiles.append({
		"name": cap_profile_name(comp_name),  # the full title stays in script.name, and the editor's install line shows it
		"script": {
			"character_id": character_id,
			"name": comp_name,
			"description": str(composition.get("description", "")),
			"rules": rules.duplicate(true)
		}
	})

	_save_character_profiles()
	character_script_changed.emit(character_id)
	return profiles.size() - 1


func create_default_character_script(character_id: String) -> Dictionary:
	"""Create a default autobattle script for a character based on job class.
	Routing priority:
	  1. Known character names (hero/mira/zack/vex)
	  2. Job name aliases (fighter/cleric/mage/rogue/bard) — for future party members
	     or any character whose combatant_name matches their job
	  3. GameState party lookup — resolve job from saved party data
	  4. Generic attack fallback"""
	match character_id:
		# ── Named party members (primary route) ──────────────────────────────
		"hero":
			return _create_fighter_default_script(character_id)
		"mira":
			return _create_white_mage_default_script(character_id)
		"zack":
			return _create_thief_default_script(character_id)
		"vex":
			return _create_black_mage_default_script(character_id)
		# ── Job-name aliases (renamed jobs + bard, for future characters) ─────
		"fighter":
			return _create_fighter_default_script(character_id)
		"cleric", "white_mage":
			return _create_white_mage_default_script(character_id)
		"rogue", "thief":
			return _create_thief_default_script(character_id)
		"mage", "black_mage":
			return _create_black_mage_default_script(character_id)
		"bard":
			return _create_bard_default_script(character_id)
		"guardian":
			return _create_guardian_default_script(character_id)
		"ninja":
			return _create_ninja_default_script(character_id)
		"summoner":
			return _create_summoner_default_script(character_id)
		"speculator":
			return _create_speculator_default_script(character_id)
		"scriptweaver":
			return _create_scriptweaver_default_script(character_id)
		"time_mage":
			return _create_time_mage_default_script(character_id)
		"necromancer":
			return _create_necromancer_default_script(character_id)
		"bossbinder":
			return _create_bossbinder_default_script(character_id)
		"skiptrotter":
			return _create_skiptrotter_default_script(character_id)
		_:
			## Handles any named character whose primary job is known but whose name doesn't match
			## the cases above. Was gated on a GameState method declared nowhere in src/, so this
			## whole ladder was unreachable — a named character never got a job-appropriate default
			## script. Routes through the shared resolver, which reads the LIVE job.
			var job_id: String = _resolve_job_for_character(character_id)
			if job_id != "":
				match job_id:
					"fighter":
						return _create_fighter_default_script(character_id)
					"cleric", "white_mage":
						return _create_white_mage_default_script(character_id)
					"rogue", "thief":
						return _create_thief_default_script(character_id)
					"mage", "black_mage":
						return _create_black_mage_default_script(character_id)
					"bard":
						return _create_bard_default_script(character_id)
					"guardian":
						return _create_guardian_default_script(character_id)
					"ninja":
						return _create_ninja_default_script(character_id)
					"summoner":
						return _create_summoner_default_script(character_id)
					"scriptweaver":
						return _create_scriptweaver_default_script(character_id)
					"time_mage":
						return _create_time_mage_default_script(character_id)
					"necromancer":
						return _create_necromancer_default_script(character_id)
					"bossbinder":
						return _create_bossbinder_default_script(character_id)
					"skiptrotter":
						return _create_skiptrotter_default_script(character_id)
			# Generic fallback — potion if in danger, then attack lowest HP enemy
			return {
				"character_id": character_id,
				"name": "Default",
				"rules": [
					# Use potion at <40% HP so unknown characters don't silently die in W1
					{
						"conditions": [
							{"type": "hp_percent", "op": "<", "value": 40},
							{"type": "item_count", "item_id": "potion", "op": ">", "value": 0}
						],
						"actions": [{"type": "item", "id": "potion", "target": "self"}]
					},
					{
						"conditions": [{"type": "always"}],
						"actions": [{"type": "attack", "target": "lowest_hp_enemy"}]
					}
				]
			}


func _create_fighter_default_script(character_id: String) -> Dictionary:
	"""Fighter script - aggressive physical damage, proactive potion use, Power Strike finisher.
	Potion threshold raised to 50% so Fighter doesn't get two-shot before healing triggers."""
	return {
		"character_id": character_id,
		"name": "Fighter Default",
		"rules": [
			# Poison: use antidote before HP drain kills — higher priority than potion
			{
				"conditions": [
					{"type": "has_status", "status": "poison"},
					{"type": "item_count", "item_id": "antidote", "op": ">", "value": 0}
				],
				"actions": [{"type": "item", "id": "antidote", "target": "self"}]
			},
			# HP below 50%: use potion proactively — Fighter has the biggest HP pool and can
			# absorb a second hit; waiting until 30% risks dying before the next turn
			{
				"conditions": [
					{"type": "hp_percent", "op": "<", "value": 50},
					{"type": "item_count", "item_id": "potion", "op": ">", "value": 0}
				],
				"actions": [{"type": "item", "id": "potion", "target": "self"}]
			},
			# Power Strike to finish off a wounded enemy
			{
				"conditions": [
					{"type": "enemy_hp_percent", "op": "<", "value": 40},
					# 8 MP of the Fighter's base 30 pool.
					{"type": "mp_percent", "op": ">=", "value": 27}
				],
				"actions": [{"type": "ability", "id": "power_strike", "target": "lowest_hp_enemy"}]
			},
			# Default - attack lowest HP enemy to kill off threats quickly
			{
				"conditions": [{"type": "always"}],
				"actions": [{"type": "attack", "target": "lowest_hp_enemy"}]
			}
		]
	}


func _create_white_mage_default_script(character_id: String) -> Dictionary:
	"""Cleric script - proactive healing first, potion when dry, attack when party is healthy.
	Heal threshold raised to 60% so the Cleric acts before damage compounds into a death spiral."""
	return {
		"character_id": character_id,
		"name": "Healer Default",
		"rules": [
			# Status priority: Esuna cleanse when any ally has a negative status
			# Esuna removes ALL negative statuses from one target — use it on the worst-off ally
			{
				"conditions": [
					{"type": "ally_has_status", "status": "poison"},
					{"type": "mp_percent", "op": ">=", "value": 15}
				],
				"actions": [{"type": "ability", "id": "esuna", "target": "lowest_hp_ally"}]
			},
			{
				"conditions": [
					{"type": "ally_has_status", "status": "blind"},
					{"type": "mp_percent", "op": ">=", "value": 15}
				],
				"actions": [{"type": "ability", "id": "esuna", "target": "lowest_hp_ally"}]
			},
			{
				"conditions": [
					{"type": "ally_has_status", "status": "confuse"},
					{"type": "mp_percent", "op": ">=", "value": 15}
				],
				"actions": [{"type": "ability", "id": "esuna", "target": "lowest_hp_ally"}]
			},
			# Fallback: self poisoned and low MP — use antidote instead
			{
				"conditions": [
					{"type": "has_status", "status": "poison"},
					{"type": "item_count", "item_id": "antidote", "op": ">", "value": 0}
				],
				"actions": [{"type": "item", "id": "antidote", "target": "self"}]
			},
			# Fallback: self blinded and low MP — use echo_herbs
			{
				"conditions": [
					{"type": "has_status", "status": "blind"},
					{"type": "item_count", "item_id": "echo_herbs", "op": ">", "value": 0}
				],
				"actions": [{"type": "item", "id": "echo_herbs", "target": "self"}]
			},
			# Emergency: self at or below 30% HP and has MP — self-heal immediately before
			# worrying about allies; a dead Cleric heals nobody
			{
				"conditions": [
					{"type": "hp_percent", "op": "<=", "value": 30},
					{"type": "mp_percent", "op": ">=", "value": 20}
				],
				# cura is 12 MP of the Cleric's base 70, so the guard must clear 18%.
				"actions": [{"type": "ability", "id": "cure", "target": "self", "upgrades": ["cura"]}]
			},
			# Proactive: any ally (including self) at or below 60% HP — heal before it gets
			# critical. 60% gives a two-turn buffer against average W1 enemy damage.
			{
				"conditions": [
					{"type": "ally_hp_percent", "op": "<=", "value": 60},
					{"type": "mp_percent", "op": ">=", "value": 20}
				],
				# Same ladder as the self-heal row; cure heals 650, cura 1500.
				"actions": [{"type": "ability", "id": "cure", "target": "lowest_hp_ally", "upgrades": ["cura"]}]
			},
			# Self at or below 60% but MP is gone: use a potion — Cleric can't help others
			# if she drops first
			{
				"conditions": [
					{"type": "hp_percent", "op": "<=", "value": 60},
					{"type": "item_count", "item_id": "potion", "op": ">", "value": 0}
				],
				"actions": [{"type": "item", "id": "potion", "target": "self"}]
			},
			# Out of MP but ally critically low (<=40%): use potion on them
			{
				"conditions": [
					{"type": "ally_hp_percent", "op": "<=", "value": 40},
					{"type": "item_count", "item_id": "potion", "op": ">", "value": 0}
				],
				"actions": [{"type": "item", "id": "potion", "target": "lowest_hp_ally"}]
			},
			# Default - attack when party is safe
			{
				"conditions": [{"type": "always"}],
				"actions": [{"type": "attack", "target": "lowest_hp_enemy"}]
			}
		]
	}


func _create_thief_default_script(character_id: String) -> Dictionary:
	"""Rogue script - steal opener, backstab finisher opener, proactive potion, fast cleanup.
	Steal comes before backstab so it fires on a healthy enemy before we damage them.
	Potion threshold raised to 40% — Rogue's thin HP can't afford the 30% danger zone."""
	return {
		"character_id": character_id,
		"name": "Rogue Default",
		"rules": [
			# Poison: antidote before the DoT compounds — Rogue's HP pool is thin
			{
				"conditions": [
					{"type": "has_status", "status": "poison"},
					{"type": "item_count", "item_id": "antidote", "op": ">", "value": 0}
				],
				"actions": [{"type": "item", "id": "antidote", "target": "self"}]
			},
			# HP below 40%: use potion now — Rogue is fragile and one bad hit at 30% is fatal
			{
				"conditions": [
					{"type": "hp_percent", "op": "<", "value": 40},
					{"type": "item_count", "item_id": "potion", "op": ">", "value": 0}
				],
				"actions": [{"type": "item", "id": "potion", "target": "self"}]
			},
			# Steal: grab items from a healthy enemy at fight start.
			# Must come before backstab so steal fires on a fully-HP target (steal
			# is more likely to succeed on undamaged enemies in many JRPG conventions)
			# turn<=1 makes it an OPENER: boss HP keeps enemy_hp_percent>75 all fight, so first-match-wins re-picked steal every round and the Rogue dealt 0 damage to Mordaine. Same gate battle_hymn and forecast carry.
			{
				"conditions": [
					{"type": "turn", "op": "<=", "value": 1},
					{"type": "enemy_hp_percent", "op": ">", "value": 75},
					{"type": "hp_percent", "op": ">", "value": 70},
					# 4 MP of the Rogue's base 40 pool.
					{"type": "mp_percent", "op": ">=", "value": 10}
				],
				"actions": [{"type": "ability", "id": "steal", "target": "highest_hp_enemy"}]
			},
			# Backstab: high-damage hit while the enemy is still mostly healthy
			{
				"conditions": [
					{"type": "enemy_hp_percent", "op": ">", "value": 60},
					# 14 MP of the Rogue's base 40 pool.
					{"type": "mp_percent", "op": ">=", "value": 35}
				],
				"actions": [{"type": "ability", "id": "backstab", "target": "lowest_hp_enemy"}]
			},
			# Default - attack weakest to finish fights fast
			{
				"conditions": [{"type": "always"}],
				"actions": [{"type": "attack", "target": "lowest_hp_enemy"}]
			}
		]
	}


func _create_black_mage_default_script(character_id: String) -> Dictionary:
	"""Mage script - lead with magic, target low-defense enemies, proactive potion safety net.
	Potion threshold raised to 40% — Mage has the lowest HP in the party and routinely gets
	focused by enemies. 30% was one hit away from death in W1 encounters."""
	return {
		"character_id": character_id,
		"name": "Mage Default",
		"rules": [
			# Poison: antidote immediately — poison ticks are especially punishing on low-HP Mage
			{
				"conditions": [
					{"type": "has_status", "status": "poison"},
					{"type": "item_count", "item_id": "antidote", "op": ">", "value": 0}
				],
				"actions": [{"type": "item", "id": "antidote", "target": "self"}]
			},
			# HP below 40%: use potion now — Mage can't cast if she's dead
			{
				"conditions": [
					{"type": "hp_percent", "op": "<", "value": 40},
					{"type": "item_count", "item_id": "potion", "op": ">", "value": 0}
				],
				"actions": [{"type": "item", "id": "potion", "target": "self"}]
			},
			# Multiple enemies with enough MP: Fire hits all and softens the pack
			{
				"conditions": [
					{"type": "enemy_count", "op": ">=", "value": 2},
					{"type": "mp_percent", "op": ">=", "value": 40}
				],
				# firaga is 32 MP of the Mage's base 80, so the guard must clear 40%.
				"actions": [{"type": "ability", "id": "fire", "target": "lowest_magic_defense_enemy", "upgrades": ["fira", "firaga"]}]
			},
			# Single enemy, good MP: Thunder for solid single-target damage
			{
				"conditions": [
					{"type": "mp_percent", "op": ">=", "value": 40}
				],
				# Ascending order is load-bearing: the resolver keeps the LAST learned candidate.
				"actions": [{"type": "ability", "id": "thunder", "target": "lowest_magic_defense_enemy", "upgrades": ["thundara", "thundaga"]}]
			},
			# MP depleted: basic attack rather than deferring dead weight
			{
				"conditions": [{"type": "always"}],
				"actions": [{"type": "attack", "target": "lowest_hp_enemy"}]
			}
		]
	}


func _create_bard_default_script(character_id: String) -> Dictionary:
	"""Bard script - buff party with Battle Hymn, crowd-control with Lullaby, restore MP,
	heal self with potion when critical, fall back to basic attack"""
	return {
		"character_id": character_id,
		"name": "Bard Default",
		"rules": [
			# Survival first: HP below 40%, use potion — Bard's support is worthless if dead
			{
				"conditions": [
					{"type": "hp_percent", "op": "<", "value": 40},
					{"type": "item_count", "item_id": "potion", "op": ">", "value": 0}
				],
				"actions": [{"type": "item", "id": "potion", "target": "self"}]
			},
			# Battle Hymn: cast on turn 1 (setup phase) to get attack buff on the whole party
			# Re-cast at turn 4+ so the 3-turn buff never fully drops between fights
			{
				"conditions": [
					{"type": "turn", "op": "<=", "value": 1},
					{"type": "mp_percent", "op": ">=", "value": 20}
				],
				"actions": [{"type": "ability", "id": "battle_hymn", "target": "all_allies"}]
			},
			# Lullaby: sleep a crowd when 2+ enemies are alive and we have enough MP
			{
				"conditions": [
					{"type": "enemy_count", "op": ">=", "value": 2},
					{"type": "mp_percent", "op": ">=", "value": 20}
				],
				"actions": [{"type": "ability", "id": "lullaby", "target": "lowest_hp_enemy"}]
			},
			# Inspiring Melody: restore MP when any ally is running low (below 30%) and
			# the Bard can actually pay for it -- 15 MP of its base 65 pool is 24%, not the 20%
			# this rule asked for, so the guard was 4 points short of its own stated intent.
			{
				"conditions": [
					{"type": "ally_mp_percent", "op": "<", "value": 30},
					{"type": "mp_percent", "op": ">=", "value": 24}
				],
				"actions": [{"type": "ability", "id": "inspiring_melody", "target": "all_allies"}]
			},
			# Fallback: basic attack
			{
				"conditions": [{"type": "always"}],
				"actions": [{"type": "attack", "target": "lowest_hp_enemy"}]
			}
		]
	}


func _create_guardian_default_script(character_id: String) -> Dictionary:
	"""Guardian script - tank/protect role. Iron Guard self-buff, Taunt the hardest hitter,
	Protect a wounded ally, potion safety net, basic attack fallback."""
	return {
		"character_id": character_id,
		"name": "Guardian Default",
		"rules": [
			# Survival first: HP below 30%, use potion — Guardian must stay alive to protect the party
			{
				"conditions": [
					{"type": "hp_percent", "op": "<", "value": 30},
					{"type": "item_count", "item_id": "potion", "op": ">", "value": 0}
				],
				"actions": [{"type": "item", "id": "potion", "target": "self"}]
			},
			# Guardian Wall: ward the whole party when anyone is hurt. Replaces the old iron_guard
			# and protect rules, which named a brass_golem ability and a CLERIC one — neither
			# reachable, so this stance's whole defensive half did nothing. 15 MP of a 35 pool.
			{
				"conditions": [
					{"type": "ally_hp_percent", "op": "<", "value": 65},
					{"type": "mp_percent", "op": ">=", "value": 43}
				],
				"actions": [{"type": "ability", "id": "guardian_wall", "target": "all_allies"}]
			},
			# Shield Bash: the in-kit answer to "hit the biggest threat". Replaces taunt, a
			# spiteful_crow ability; there is no taunt in this job, and stunning the hardest
			# hitter is the nearest real thing. Damage plus a rider, so a repeat is never a stall.
			{
				"conditions": [
					{"type": "mp_percent", "op": ">=", "value": 15}
				],
				"actions": [{"type": "ability", "id": "shield_bash", "target": "highest_atk_enemy"}]
			},
			# Default - attack to contribute damage while tanking
			{
				"conditions": [{"type": "always"}],
				"actions": [{"type": "attack", "target": "lowest_hp_enemy"}]
			}
		]
	}


func _create_ninja_default_script(character_id: String) -> Dictionary:
	"""Ninja script - potion when hurt, Quick Strike on a wounded foe, otherwise attack."""
	return {
		"character_id": character_id,
		"name": "Ninja Default",
		"rules": [
			# Survival first: HP below 30%, use potion — Ninja is fragile and can't burst if dead
			{
				"conditions": [
					{"type": "hp_percent", "op": "<", "value": 30},
					{"type": "item_count", "item_id": "potion", "op": ">", "value": 0}
				],
				"actions": [{"type": "item", "id": "potion", "target": "self"}]
			},
			# Quick Strike: fast follow-up on a wounded target to finish them before they act
			{
				"conditions": [
					{"type": "enemy_hp_percent", "op": "<", "value": 40},
					{"type": "mp_percent", "op": ">=", "value": 12}
				],
				"actions": [{"type": "ability", "id": "quick_strike", "target": "lowest_hp_enemy"}]
			},
			# Default - attack lowest HP to kill off threats quickly
			{
				"conditions": [{"type": "always"}],
				"actions": [{"type": "attack", "target": "lowest_hp_enemy"}]
			}
		]
	}


func _create_summoner_default_script(character_id: String) -> Dictionary:
	"""Summoner script - AOE/support role. Summon Ifrit and Shiva against groups,
	Cure wounded allies, potion safety net, basic attack fallback."""
	return {
		"character_id": character_id,
		"name": "Summoner Default",
		"rules": [
			# Survival first: HP below 30%, use potion — can't summon while dead
			{
				"conditions": [
					{"type": "hp_percent", "op": "<", "value": 30},
					{"type": "item_count", "item_id": "potion", "op": ">", "value": 0}
				],
				"actions": [{"type": "item", "id": "potion", "target": "self"}]
			},
			# The eidolons, told apart by the enemy's weakness. These two rules used to carry
			# IDENTICAL conditions, so Shiva was unreachable — first match wins, and the comment
			# said "fires when Ifrit is on cooldown", a concept the grid has never had. They cost
			# and hit the same; the only thing that distinguishes them is element.
			{
				"conditions": [
					{"type": "enemy_weak_to", "element": "fire"},
					{"type": "mp_percent", "op": ">=", "value": 30}
				],
				"actions": [{"type": "ability", "id": "summon_ifrit", "target": "lowest_hp_enemy"}]
			},
			{
				"conditions": [
					{"type": "enemy_weak_to", "element": "ice"},
					{"type": "mp_percent", "op": ">=", "value": 30}
				],
				"actions": [{"type": "ability", "id": "summon_shiva", "target": "lowest_hp_enemy"}]
			},
			{
				"conditions": [
					{"type": "enemy_weak_to", "element": "lightning"},
					{"type": "mp_percent", "op": ">=", "value": 30}
				],
				"actions": [{"type": "ability", "id": "summon_ramuh", "target": "lowest_hp_enemy"}]
			},
			# Nothing on the field is weak to anything: fall back to the pack answer.
			{
				"conditions": [
					{"type": "enemy_count", "op": ">=", "value": 2},
					{"type": "mp_percent", "op": ">=", "value": 30}
				],
				"actions": [{"type": "ability", "id": "summon_ifrit", "target": "lowest_hp_enemy"}]
			},
			# A potion for the wounded ally. Replaces `cure`, a CLERIC ability — the Summoner has
			# no healing in its kit at all, so the original rule could never fire. Kept in its
			# original position rather than promoted above the summons: this is the mismatch fix,
			# not a re-tuning of somebody's stance.
			{
				"conditions": [
					{"type": "ally_hp_percent", "op": "<", "value": 50},
					{"type": "item_count", "item_id": "potion", "op": ">", "value": 0}
				],
				"actions": [{"type": "item", "id": "potion", "target": "lowest_hp_ally"}]
			},
			# Default - basic attack when MP is depleted
			{
				"conditions": [{"type": "always"}],
				"actions": [{"type": "attack", "target": "lowest_hp_enemy"}]
			}
		]
	}


func _create_speculator_default_script(character_id: String) -> Dictionary:
	"""Speculator script - volatility manipulation and risk/reward plays.
	Opens with Forecast for intel, leverages self for burst, hedges allies for safety."""
	return {
		"character_id": character_id,
		"name": "Speculator Default",
		"rules": [
			# Survival: potion when critically low
			{
				"conditions": [
					{"type": "hp_percent", "op": "<=", "value": 30},
					{"type": "item_count", "item_id": "potion", "op": ">", "value": 0}
				],
				"actions": [{"type": "item", "id": "potion", "target": "self"}]
			},
			# Forecast first turn — cheap intel gathering (3 MP)
			{
				"conditions": [
					{"type": "turn", "op": "<=", "value": 1},
					{"type": "mp_percent", "op": ">=", "value": 10}
				],
				"actions": [{"type": "ability", "id": "forecast", "target": "self"}]
			},
			# Press the Edge when band is Shifting+ for burst damage
			{
				"conditions": [
					{"type": "mp_percent", "op": ">=", "value": 20}
				],
				"actions": [{"type": "ability", "id": "press_the_edge", "target": "lowest_hp_enemy"}]
			},
			# Hedge lowest HP ally for protection
			{
				"conditions": [
					{"type": "ally_hp_percent", "op": "<=", "value": 50},
					{"type": "mp_percent", "op": ">=", "value": 15}
				],
				"actions": [{"type": "ability", "id": "hedge_position", "target": "lowest_hp_ally"}]
			},
			# Leverage self for damage boost when HP is healthy
			{
				"conditions": [
					{"type": "hp_percent", "op": ">=", "value": 60},
					{"type": "mp_percent", "op": ">=", "value": 15}
				],
				"actions": [{"type": "ability", "id": "leverage_position", "target": "self"}]
			},
			# Fallback — basic attack
			{
				"conditions": [{"type": "always"}],
				"actions": [{"type": "attack", "target": "lowest_hp_enemy"}]
			}
		]
	}


func _create_scriptweaver_default_script(character_id: String) -> Dictionary:
	"""Scriptweaver script - meta/debug manipulation role. Potion safety net,
	highest-damage ability when MP allows, basic attack fallback.
	Abilities are meta in nature so targeting stays generic."""
	return {
		"character_id": character_id,
		"name": "Scriptweaver Default",
		"rules": [
			# Survival: potion when critically low — Scriptweaver's HP is modest
			{
				"conditions": [
					{"type": "hp_percent", "op": "<", "value": 30},
					{"type": "item_count", "item_id": "potion", "op": ">", "value": 0}
				],
				"actions": [{"type": "item", "id": "potion", "target": "self"}]
			},
			# Use best available ability (analyze_code / modify_constant) when MP allows
			{
				"conditions": [
					{"type": "mp_percent", "op": ">=", "value": 20}
				],
				"actions": [{"type": "ability", "id": "analyze_code", "target": "lowest_hp_enemy"}]
			},
			# Fallback - basic attack when MP is low
			{
				"conditions": [{"type": "always"}],
				"actions": [{"type": "attack", "target": "lowest_hp_enemy"}]
			}
		]
	}


func _create_time_mage_default_script(character_id: String) -> Dictionary:
	"""Time Mage script - speed/rewind manipulation role. Haste on self for AP economy,
	Slow the fastest enemy to delay their turns, cast attack spell when MP allows,
	potion safety net, basic attack fallback."""
	return {
		"character_id": character_id,
		"name": "Time Mage Default",
		"rules": [
			# Survival: potion when critically low — Time Mage has the lowest HP of meta jobs
			{
				"conditions": [
					{"type": "hp_percent", "op": "<", "value": 30},
					{"type": "item_count", "item_id": "potion", "op": ">", "value": 0}
				],
				"actions": [{"type": "item", "id": "potion", "target": "self"}]
			},
			# Haste self: priority setup move — only cast if no speed buff already active
			{
				"conditions": [
					{"type": "not_has_buff", "stat": "speed"},
					{"type": "mp_percent", "op": ">=", "value": 15}
				],
				"actions": [{"type": "ability", "id": "temporal_shield", "target": "self"}]
			},
			# Slow the fastest enemy to reduce their turn frequency
			{
				"conditions": [
					{"type": "mp_percent", "op": ">=", "value": 20}
				],
				"actions": [{"type": "ability", "id": "rewind", "target": "highest_speed_enemy"}]
			},
			# Attack spell against lowest HP enemy when MP allows
			{
				"conditions": [
					{"type": "mp_percent", "op": ">=", "value": 20}
				],
				"actions": [{"type": "ability", "id": "restore_point", "target": "lowest_hp_enemy"}]
			},
			# Fallback - basic attack when MP is depleted
			{
				"conditions": [{"type": "always"}],
				"actions": [{"type": "attack", "target": "lowest_hp_enemy"}]
			}
		]
	}


func _create_necromancer_default_script(character_id: String) -> Dictionary:
	"""Necromancer script - dark magic/drain role. Drain Life for self-healing through
	damage, dark magic finisher on low-HP enemies, potion last resort, basic attack fallback.
	Necromancer avoids the save-corrupting abilities in automation — those require intent."""
	return {
		"character_id": character_id,
		"name": "Necromancer Default",
		"rules": [
			# Survival: potion when critically low — Necromancer has the thinnest HP pool
			{
				"conditions": [
					{"type": "hp_percent", "op": "<", "value": 30},
					{"type": "item_count", "item_id": "potion", "op": ">", "value": 0}
				],
				"actions": [{"type": "item", "id": "potion", "target": "self"}]
			},
			# Drain Life: self-heal by dealing damage — fires when HP is below 60%
			# so Necromancer sustains without burning potion stocks
			{
				"conditions": [
					{"type": "hp_percent", "op": "<", "value": 60},
					{"type": "mp_percent", "op": ">=", "value": 15}
				],
				"actions": [{"type": "ability", "id": "drain_life", "target": "lowest_hp_enemy"}]
			},
			# Necro Blast: concentrated dark magic on the weakest target to kill it off
			{
				"conditions": [
					{"type": "mp_percent", "op": ">=", "value": 15}
				],
				"actions": [{"type": "ability", "id": "necro_blast", "target": "lowest_hp_enemy"}]
			},
			# Fallback - basic attack when MP is depleted
			{
				"conditions": [{"type": "always"}],
				"actions": [{"type": "attack", "target": "lowest_hp_enemy"}]
			}
		]
	}


func _create_bossbinder_default_script(character_id: String) -> Dictionary:
	"""Bossbinder script - boss control role. Highly situational; keep automation minimal
	to avoid accidental boss-control-victory save corruption. Strongest ability when MP
	allows, target lowest HP enemy, basic attack fallback."""
	return {
		"character_id": character_id,
		"name": "Bossbinder Default",
		"rules": [
			# Survival: potion when critically low
			{
				"conditions": [
					{"type": "hp_percent", "op": "<", "value": 30},
					{"type": "item_count", "item_id": "potion", "op": ">", "value": 0}
				],
				"actions": [{"type": "item", "id": "potion", "target": "self"}]
			},
			# Boss Puppet: use strongest control ability when MP allows
			# NOTE: mind_swap and control_override deliberately excluded from default
			# automation — those abilities carry save-corruption risk if the boss wins
			{
				"conditions": [
					{"type": "mp_percent", "op": ">=", "value": 20}
				],
				"actions": [{"type": "ability", "id": "boss_puppet", "target": "lowest_hp_enemy"}]
			},
			# Fallback - basic attack on lowest HP enemy
			{
				"conditions": [{"type": "always"}],
				"actions": [{"type": "attack", "target": "lowest_hp_enemy"}]
			}
		]
	}


func _create_skiptrotter_default_script(character_id: String) -> Dictionary:
	"""Skiptrotter script - overworld warp utility role. Combat kit is thin by design;
	abilities are mostly overworld. Potion safety net, strongest in-battle ability
	when MP allows, basic attack fallback."""
	return {
		"character_id": character_id,
		"name": "Skiptrotter Default",
		"rules": [
			# Survival: potion when critically low
			{
				"conditions": [
					{"type": "hp_percent", "op": "<", "value": 30},
					{"type": "item_count", "item_id": "potion", "op": ">", "value": 0}
				],
				"actions": [{"type": "item", "id": "potion", "target": "self"}]
			},
			# Sequence Break: best in-combat option — hits hard when MP allows
			{
				"conditions": [
					{"type": "mp_percent", "op": ">=", "value": 15}
				],
				"actions": [{"type": "ability", "id": "sequence_break", "target": "lowest_hp_enemy"}]
			},
			# Fallback - basic attack when MP is low
			{
				"conditions": [{"type": "always"}],
				"actions": [{"type": "attack", "target": "lowest_hp_enemy"}]
			}
		]
	}


func _load_character_scripts() -> void:
	"""Load all character scripts from file (legacy + new profiles)"""
	var save_path = "user://autobattle/characters.json"
	var profiles_path = "user://autobattle/profiles.json"

	# Create directory if it doesn't exist
	var dir = DirAccess.open("user://")
	if dir and not dir.dir_exists("autobattle"):
		dir.make_dir("autobattle")

	# Load new profiles format first
	## Tick 167: surface each failure mode. Pre-fix the primary
	## profiles load had THREE silent fall-throughs (open fail,
	## parse fail, root not Dictionary) — if any failed, the code
	## dropped through to the legacy fallback without surfacing
	## the real cause. Players who'd authored custom autobattle
	## scripts could lose them silently.
	if FileAccess.file_exists(profiles_path):
		var file = FileAccess.open(profiles_path, FileAccess.READ)
		if not file:
			push_warning("[AutobattleSystem] profiles exists at %s but FileAccess.open failed — falling back to legacy format" % profiles_path)
		else:
			var json_string = file.get_as_text()
			file.close()
			var json = JSON.new()
			if json.parse(json_string) != OK:
				push_warning("[AutobattleSystem] profiles.json parse error: %s — falling back to legacy format" % json.get_error_message())
			elif not (json.data is Dictionary):
				push_warning("[AutobattleSystem] profiles.json parsed but root is not a Dictionary — falling back to legacy format")
			else:
				## Tick 367: type-guard the .get() return value before
				## typed-Dict assignment. Pre-fix a profiles.json with
				## profiles=null or enabled=null (hand-edited corruption,
				## migration drift) crashed with the typed-Dictionary
				## assignment error and dropped the player's autobattle
				## scripts onto the legacy fallback unannounced.
				var raw_profiles: Variant = json.data.get("profiles", {})
				var raw_enabled: Variant = json.data.get("enabled", {})
				if raw_profiles is Dictionary:
					character_profiles = raw_profiles
				else:
					push_warning("[AutobattleSystem] profiles.json profiles field malformed (type=%s) — keeping empty dict" % typeof(raw_profiles))
				if raw_enabled is Dictionary:
					autobattle_enabled = raw_enabled
				else:
					push_warning("[AutobattleSystem] profiles.json enabled field malformed (type=%s) — keeping empty dict" % typeof(raw_enabled))
				print("Loaded profiles for %d characters" % character_profiles.size())
				return

	# Fallback: load legacy format for migration
	if not FileAccess.file_exists(save_path):
		return

	var file = FileAccess.open(save_path, FileAccess.READ)
	if file:
		var json_string = file.get_as_text()
		file.close()

		var json = JSON.new()
		if json.parse(json_string) == OK:
			var data = json.data
			if data is Dictionary:
				## Tick 367: same type guard as the profiles path above
				## for the legacy characters.json migration.
				var raw_scripts: Variant = data.get("scripts", {})
				var raw_legacy_enabled: Variant = data.get("enabled", {})
				if raw_scripts is Dictionary:
					character_scripts = raw_scripts
				else:
					push_warning("[AutobattleSystem] legacy characters.json scripts field malformed (type=%s) — keeping empty dict" % typeof(raw_scripts))
				if raw_legacy_enabled is Dictionary:
					autobattle_enabled = raw_legacy_enabled
				else:
					push_warning("[AutobattleSystem] legacy characters.json enabled field malformed (type=%s) — keeping empty dict" % typeof(raw_legacy_enabled))
				# Migrate old format scripts to new format
				_migrate_old_format_scripts()
				print("Loaded %d character autobattle scripts (legacy)" % character_scripts.size())


## Set to true in tests to prevent writes to user://autobattle/*.json and user://autobattle_scripts.json — otherwise test-suite runs overwrite the player's real autobattle scripts with fixture content. Mirrors AutogrindSystem; no-op in production.
var _test_disable_persistence: bool = false


func _save_character_profiles() -> void:
	"""Save all character profiles to file"""
	if _test_disable_persistence: return
	var save_path = "user://autobattle/profiles.json"

	# Create directory if it doesn't exist
	var dir = DirAccess.open("user://")
	if dir and not dir.dir_exists("autobattle"):
		dir.make_dir("autobattle")

	var data = {
		"profiles": character_profiles,
		"enabled": autobattle_enabled
	}

	_write_json_atomic(save_path, data, "_save_character_profiles")

## ⛔ open(…, WRITE) TRUNCATES. This file is the LARGEST player-data file on disk (88 KB measured
## on struktured's live user:// — 25x the next), so serializing after the open put all of it inside
## a window where a process death leaves 0 bytes and no previous copy. Serialize, stage, verify, rename.
func _write_json_atomic(path: String, payload: Variant, what: String) -> bool:
	var json_string: String = JSON.stringify(payload, "\t")
	var staged: String = path + ".new"
	var file := FileAccess.open(staged, FileAccess.WRITE)
	if file == null:
		push_warning("[AutobattleSystem] %s: could not open %s (error %d) — previous file left intact" % [what, staged, FileAccess.get_open_error()])
		return false
	file.store_string(json_string)
	## store_string returns NOTHING, so a short write is invisible; a rename would carry the
	## partial file into place just as happily. Checked BEFORE the rename, never after.
	var werr: int = file.get_error()
	file.close()
	var expected: int = json_string.to_utf8_buffer().size()
	var chk := FileAccess.open(staged, FileAccess.READ)
	var written: int = chk.get_length() if chk != null else -1
	if chk != null:
		chk.close()
	if werr != OK or written != expected:
		DirAccess.remove_absolute(staged)
		push_warning("[AutobattleSystem] %s: short write to %s (%d of %d bytes, error %d) — previous file left intact" % [what, staged, written, expected, werr])
		return false
	if DirAccess.rename_absolute(staged, path) != OK:
		DirAccess.remove_absolute(staged)
		push_warning("[AutobattleSystem] %s: could not rename %s into place — previous file left intact" % [what, staged])
		return false
	return true


func _migrate_old_format_scripts() -> void:
	"""Migrate old numeric format scripts to new string format"""
	var needs_save = false

	for character_id in character_scripts.keys():
		var script = character_scripts[character_id]
		if not script.has("rules"):
			continue

		for rule in script["rules"]:
			# Check if this is old format (has action_type instead of actions array)
			if rule.has("action_type") and not rule.has("actions"):
				# Old format detected - reset to default
				print("Migrating old format script for %s" % character_id)
				character_scripts[character_id] = create_default_character_script(character_id)
				needs_save = true
				break

			# Check conditions for old numeric format
			if rule.has("conditions"):
				for condition in rule["conditions"]:
					var cond_type = condition.get("type")
					# If type is a number (old enum format), reset script
					if cond_type is float or cond_type is int:
						print("Migrating old numeric condition format for %s" % character_id)
						character_scripts[character_id] = create_default_character_script(character_id)
						needs_save = true
						break

	if needs_save:
		_save_character_scripts()


func _save_character_scripts() -> void:
	"""Legacy save - redirects to profile save after migration"""
	if _test_disable_persistence: return
	# First migrate any legacy scripts to profiles
	for character_id in character_scripts.keys():
		if not character_profiles.has(character_id):
			var legacy_script = character_scripts[character_id]
			character_profiles[character_id] = {
				"profiles": [{"name": "Default", "script": legacy_script}],
				"active": 0
			}
	# Save using new profile format
	_save_character_profiles()


func _evaluate_rule(combatant: Combatant, rule: Dictionary) -> bool:
	"""Evaluate if a rule's conditions are met"""
	if not rule.has("conditions"):
		return true  # No conditions = always match

	var conditions = rule["conditions"]
	## ⛔ "OR" IS NOT SUPPORTED AND THIS FUNCTION IS DEAD — `_evaluate_grid_rule` is the live path
	## and hard-ANDs its conditions. This branch below is the ONLY code that honours `logic`,
	## and nothing calls it, which is why a rule carrying logic:"OR" used to validate, share,
	## and then run as AND — silently inverted. `validate_rule` now REFUSES a rule-level
	## `logic` other than "AND", so that no longer reaches a player; do not read this `if`
	## as evidence that OR works. `.455` ships a pass that expands OR into separate rules.
	var logic = rule.get("logic", "AND")

	var results = []
	for condition in conditions:
		results.append(_evaluate_condition(combatant, condition))

	if logic == "AND":
		return not (false in results)
	else:  # OR
		return true in results


func _evaluate_condition(combatant: Combatant, condition: Dictionary) -> bool:
	"""Evaluate a single condition"""
	var type = condition.get("type", ConditionType.ALWAYS)
	var compare_op = condition.get("compare_op", CompareOp.LESS_THAN)
	var value = condition.get("value", 0)

	match type:
		ConditionType.HP_PERCENT:
			var hp_pct = combatant.get_hp_percentage()
			return _compare(hp_pct, compare_op, value)

		ConditionType.MP_PERCENT:
			var mp_pct = combatant.get_mp_percentage()
			return _compare(mp_pct, compare_op, value)

		ConditionType.AP_VALUE:
			return _compare(combatant.current_ap, compare_op, value)

		ConditionType.HAS_STATUS:
			var status_name = Combatant.resolve_status_alias(str(condition.get("status", "")))
			return status_name in combatant.status_effects

		ConditionType.TARGET_HP_PERCENT:
			# Get lowest HP enemy
			var target = _get_lowest_hp_enemy(combatant)
			if target:
				return _compare(target.get_hp_percentage(), compare_op, value)
			return false

		ConditionType.TURN_COUNT:
			var battle_mgr2 = get_node_or_null("/root/BattleManager")
			if battle_mgr2:
				return _compare(battle_mgr2.current_round, compare_op, value)
			return false

		ConditionType.ENEMY_COUNT:
			var enemies = _get_enemies_for(combatant)
			return _compare(enemies.size(), compare_op, value)

		ConditionType.ALLY_COUNT:
			var allies = _get_allies_for(combatant)
			return _compare(allies.size(), compare_op, value)

		ConditionType.ITEM_COUNT:
			var item_id = condition.get("item_id", "")
			var count = _get_item_count(combatant, item_id)
			return _compare(count, compare_op, value)

		ConditionType.ALWAYS:
			return true

		ConditionType.CUSTOM:
			push_warning("AutobattleSystem: CUSTOM conditions not yet implemented")
			return false

	# Tick 216: unknown ConditionType enum value — save drift, deprecated value left in a rule, Scriptweaver custom condition not registered. Pre-fix this returned false silently and the autobattle rule never matched — player thinks their script is broken and can't diagnose.
	push_warning("[AutobattleSystem] _evaluate_condition: unknown ConditionType=%s — rule will NOT match (autobattle may silently misbehave; check rule JSON for stale type values)" % str(type))
	return false


func _compare(a: float, op: CompareOp, b: float) -> bool:
	"""Compare two values with an operator"""
	match op:
		CompareOp.LESS_THAN:
			return a < b
		CompareOp.LESS_EQUAL:
			return a <= b
		CompareOp.EQUAL:
			return a == b
		CompareOp.GREATER_EQUAL:
			return a >= b
		CompareOp.GREATER_THAN:
			return a > b
		CompareOp.NOT_EQUAL:
			return a != b
	# Tick 216: unknown CompareOp — same silent-fail class as above. A condition with a bad op silently never matches.
	push_warning("[AutobattleSystem] _compare: unknown CompareOp=%s — comparison treated as false (check rule JSON for stale op values)" % str(op))
	return false


## RETIRED 2026-09-11: `_rule_to_action` had ZERO production callers and `_get_target_for_rule` had
## three — all of them INSIDE `_rule_to_action`, so it was dead by transitivity while a one-level
## caller scan reported it live. The live path is `_rule_to_actions` (plural, one character apart)
## -> `_action_def_to_action` -> `_get_target_by_type`. A dead twin one character from the live
## name is a trap, and test_autobattle_action_dispatch_warnings had already fallen into it: four of
## its arms pinned these two. Their unknown-type semantics also DISAGREED with the live path —
## these returned an action with no target, the live one defaults to a targeted attack.

func _get_default_action(combatant: Combatant) -> Dictionary:
	"""Get default action when no rules match"""
	var enemies = _get_enemies_for(combatant)
	if enemies.size() > 0:
		return {
			"type": "attack",
			"target": enemies[0]
		}
	# Tick 330: return "defer" instead of "skip". Pre-fix the no-enemies
	# fallback returned {"type": "skip"} — a string BattleManager's
	# action dispatch at line ~1972 has no arm for. The default `_:` arm
	# fired push_warning("Unknown action type 'skip'") and recovered by
	# advancing the chain, but every "all enemies dead before this turn
	# fires" path produced a misleading runtime warning. Defer's semantics
	# ("skip turn, gain AP, defend") match what we actually want here:
	# the combatant has nothing to attack, so step back and bank AP.
	return {
		"type": "defer"
	}


func _action_type_to_string(action_type: ActionType) -> String:
	"""Convert ActionType enum to string"""
	match action_type:
		ActionType.ATTACK:
			return "attack"
		ActionType.ABILITY:
			return "ability"
		ActionType.ITEM:
			return "item"
		ActionType.DEFAULT:
			return "defend"
		ActionType.BRAVE:
			return "brave"
		ActionType.SKIP:
			return "skip"
	# Tick 217: unknown ActionType silently became "attack" — the rule would attack instead of doing whatever the player intended. Warn loudly so a save with a stale enum surfaces.
	push_warning("[AutobattleSystem] _action_type_to_string: unknown ActionType=%s — falling back to 'attack' (rule may behave unexpectedly; check rule JSON for stale action_type values)" % str(action_type))
	return "attack"


## Helper functions
func _get_enemies_for(combatant: Combatant) -> Array[Combatant]:
	"""Get alive enemies for a combatant"""
	var bm = get_node_or_null("/root/BattleManager")
	if not bm:
		return []
	var is_player = combatant in bm.player_party
	var enemy_party = bm.enemy_party if is_player else bm.player_party
	var legal: Array[Combatant] = []
	for t in DamageRules.legal_hostile_targets(enemy_party.filter(func(e): return e.is_alive), enemy_party):
		if t is Combatant:
			legal.append(t)
	return legal


func _get_dead_allies_for(combatant: Combatant) -> Array[Combatant]:
	"""Fallen members of the combatant's own party — the one group the alive-filtered helpers hide."""
	var bm = get_node_or_null("/root/BattleManager")
	if not bm:
		return []
	var is_player = combatant in bm.player_party
	var party = bm.player_party if is_player else bm.enemy_party
	var out: Array[Combatant] = []
	for a in party:
		if a != null and is_instance_valid(a) and not a.is_alive:
			out.append(a)
	return out


func _get_allies_for(combatant: Combatant) -> Array[Combatant]:
	"""Get alive allies for a combatant"""
	var bm = get_node_or_null("/root/BattleManager")
	if not bm:
		return []
	var is_player = combatant in bm.player_party
	var ally_party = bm.player_party if is_player else bm.enemy_party
	return ally_party.filter(func(a): return a.is_alive)


func _get_lowest_hp_enemy(combatant: Combatant) -> Combatant:
	"""Get enemy with lowest HP percentage"""
	var enemies = _get_enemies_for(combatant)
	if enemies.size() == 0:
		return null

	enemies.sort_custom(func(a, b): return a.get_hp_percentage() < b.get_hp_percentage())
	return enemies[0]


func _get_weakness_target(combatant: Combatant, element: String) -> Combatant:
	"""'Exploit Weakness' autobattle targeting. Prefers an enemy weak to `element`
	(lowest HP among them, to secure a kill); failing that, the lowest-HP enemy
	that is NOT immune (never waste the cast on a 0x wall); degenerate all-immune
	falls back to lowest HP. Empty `element` collapses to lowest-HP-of-non-immune."""
	var enemies := _get_enemies_for(combatant)
	if enemies.is_empty():
		return null
	var weak: Array[Combatant] = []
	var non_immune: Array[Combatant] = []
	for e in enemies:
		if element != "" and element in e.elemental_weaknesses:
			weak.append(e)
		if element == "" or not (element in e.elemental_immunities):
			non_immune.append(e)
	var pool: Array[Combatant] = weak
	if pool.is_empty():
		pool = non_immune if not non_immune.is_empty() else enemies
	pool.sort_custom(func(a, b): return a.get_hp_percentage() < b.get_hp_percentage())
	return pool[0]


func _get_highest_hp_enemy(combatant: Combatant) -> Combatant:
	"""Get enemy with highest HP percentage (symmetric with _get_lowest_hp_* — the 'healthy targets first' picker)."""
	var enemies = _get_enemies_for(combatant)
	if enemies.size() == 0:
		return null

	enemies.sort_custom(func(a, b): return a.get_hp_percentage() > b.get_hp_percentage())
	return enemies[0]


func _get_lowest_hp_ally(combatant: Combatant) -> Combatant:
	"""Get ally with lowest HP percentage. Returns null if no alive allies
	(consistent with _get_lowest_hp_enemy at line 1707). Previously returned
	`combatant` itself, which is misleading when the caller is dead — heal
	targeting a dead combatant short-circuits in restore_mp / take_damage
	but the visible "target self" intent was wrong."""
	var allies = _get_allies_for(combatant)
	if allies.size() == 0:
		return null

	allies.sort_custom(func(a, b): return a.get_hp_percentage() < b.get_hp_percentage())
	return allies[0]


func _get_lowest_magic_defense_enemy(combatant: Combatant) -> Combatant:
	"""Get enemy with lowest magic_defense — the best target for a magic ability"""
	var enemies = _get_enemies_for(combatant)
	if enemies.size() == 0:
		return null

	enemies.sort_custom(func(a, b): return a.magic_defense < b.magic_defense)
	return enemies[0]


func _get_highest_atk_enemy(combatant: Combatant) -> Combatant:
	"""Get enemy with the highest live attack — the biggest threat to a tank (base_attack is a placeholder, 10 on every monster)"""
	var enemies = _get_enemies_for(combatant)
	if enemies.size() == 0:
		return null

	enemies.sort_custom(func(a, b): return a.attack > b.attack)
	return enemies[0]


func _get_highest_speed_enemy(combatant: Combatant) -> Combatant:
	"""Get enemy with highest speed — the Time Mage's Slow/Rewind target"""
	var enemies = _get_enemies_for(combatant)
	if enemies.size() == 0:
		return null

	enemies.sort_custom(func(a, b): return a.speed > b.speed)
	return enemies[0]


## Script management
func create_script(script_name: String) -> Dictionary:
	"""Create a new empty autobattle script"""
	return {
		"name": script_name,
		"rules": [],
		"description": "New autobattle script"
	}


func add_rule(script: Dictionary, rule: Dictionary) -> void:
	"""Add a rule to a script"""
	if not script.has("rules"):
		script["rules"] = []
	script["rules"].append(rule)


## ⛔ `create_rule` IS REMOVED, NOT MOVED. It was a pre-grid fossil that emitted a shape
## this file's own `validate_rule` refuses, measured through the real autoload:
##
##     create_rule(...) -> ["description", "conditions", "logic", "action_type"]
##     validate_rule(that) -> ["missing 'actions' array"]
##
## Every rule the engine evaluates today carries an `actions` ARRAY and a string action
## `type`; `create_rule` wrote the old `ActionType` ENUM under `action_type` and no
## `actions` at all, so anything it built was rejected the moment it reached the
## validator — and `validate_imported_script` runs every imported rule through there.
## It had zero callers in src/, test/ and tools/, which is why nobody hit it.
##
## It was also the last writer of the rule-level `logic` key, which `validate_rule` now
## refuses on any value but "AND": a builder stamping a key the validator rejects is a
## contradiction to leave in a public API. The matching reader, `_evaluate_rule`, is the
## other half of the same fossil and is likewise dead: nothing in src/ CALLS it, only its
## own definition declares it. It is left in place HERE only to keep this change to one
## symbol; removing a function and rewriting its last reader are two reviews, not one.
##
## If a rule builder is wanted again, build the GRID shape and assert it against
## `validate_rule` in the same test — see `test_a_builder_emits_what_the_validator_accepts`.
## (This note is about the REMOVED create_rule, not about create_condition below.)


func create_condition(type: ConditionType, compare_op: CompareOp, value: Variant, extra_data: Dictionary = {}) -> Dictionary:
	"""Create a condition"""
	var condition = {
		"type": type,
		"compare_op": compare_op,
		"value": value
	}

	# Merge extra_data
	for key in extra_data:
		condition[key] = extra_data[key]

	return condition


func load_script(script_name: String) -> Dictionary:
	"""Load a script by name"""
	if saved_scripts.has(script_name):
		script_loaded.emit(script_name)
		return saved_scripts[script_name]
	return {}


func _load_saved_scripts() -> void:
	"""Load all saved scripts from file"""
	var save_path = "user://autobattle_scripts.json"

	if not FileAccess.file_exists(save_path):
		_create_default_scripts()
		return

	var file = FileAccess.open(save_path, FileAccess.READ)
	if file:
		var json_string = file.get_as_text()
		file.close()

		var json = JSON.new()
		if json.parse(json_string) == OK:
			saved_scripts = json.data
			print("Loaded %d autobattle scripts" % saved_scripts.size())
		else:
			## Tick 181: surface autobattle script parse failures.
			## Pre-fix print() only — player's custom scripts
			## silently reverted to defaults with zero hint why.
			push_warning("[AutobattleSystem] failed to parse autobattle scripts JSON: %s — falling back to defaults" % json.get_error_message())
			_create_default_scripts()
	else:
		_create_default_scripts()


func _create_default_scripts() -> void:
	"""Create the two named preset scripts the autobattle menu offers.
	##
	## ⛔ BUILT AS LITERALS, NOT THROUGH create_condition/create_rule. Those emit the ENUM shape —
	## {"type": <int>, "compare_op": <int>, "action_type": <int>} — and the live evaluator reads
	## condition.get("type") as a STRING against 24 string ids and condition.get("op"), a different
	## KEY. So every condition in both presets fell through to `push_warning + return false`:
	## pressing Aggressive or Defensive in the menu applied a script that could never fire, and on the
	## next boot _migrate_old_format_scripts detected the numeric types and silently reset the
	## character to their job default, discarding the player's choice.
	##
	## This is the shape data/autobattle_rule_templates.json authors and _create_fighter_default_script
	## and its siblings already emit — string ids, `op`, and an `actions` array."""
	var aggressive := {
		"name": "Aggressive",
		"description": "Always attack, use abilities when MP available",
		"rules": [
			{
				"conditions": [{"type": "mp_percent", "op": ">=", "value": 30}],
				"actions": [{"type": "ability", "id": "power_strike", "target": "lowest_hp_enemy"}]
			},
			{
				"conditions": [{"type": "always"}],
				"actions": [{"type": "attack", "target": "lowest_hp_enemy"}]
			}
		]
	}
	saved_scripts["Aggressive"] = aggressive

	var defensive := {
		"name": "Defensive",
		"description": "Heal when low, defend when healthy",
		"rules": [
			{
				"conditions": [{"type": "hp_percent", "op": "<", "value": 40}],
				"actions": [{"type": "item", "id": "potion", "target": "self"}]
			},
			{
				"conditions": [{"type": "hp_percent", "op": "<", "value": 60}],
				"actions": [{"type": "defer"}]
			},
			{
				"conditions": [{"type": "always"}],
				"actions": [{"type": "attack", "target": "lowest_hp_enemy"}]
			}
		]
	}
	saved_scripts["Defensive"] = defensive

	print("Created %d default autobattle scripts" % saved_scripts.size())
