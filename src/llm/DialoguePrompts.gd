## DialoguePrompts — schema definitions and prompt builders for LLM-driven dialogue.
##
## Centralises every prompt template and JSON schema used by the dialogue pillar
## so that call sites (DialogueChoiceGenerator, etc.) never embed raw strings.
##
## Design principles:
##   - All schemas are Dictionaries of { key → type_spec } exactly as LLMService
##     expects for _guard_json validation (string type names or enum Arrays).
##   - All build_* methods return a fully-formed prompt String ready to pass
##     directly to LLMService.complete_json() or LLMService.choose().
##   - Every schema has a matching FALLBACK_* constant so callers never need to
##     invent fallback values.
##   - No runtime state is stored here; this class is entirely functional/static.
##
## JSON output shapes
## ──────────────────
##   NPC opening statement
##     { "line": String }          — single greeting/opening line for the NPC
##
##   Player choice menu
##     { "choices": Array }        — ordered list of up to MAX_CHOICES strings;
##                                   each entry is a short player dialogue option

class_name DialoguePrompts
extends RefCounted

const PlaceFacts := preload("res://src/llm/PlaceFacts.gd")


# ── Limits ────────────────────────────────────────────────────────────────────

## Maximum number of player-choice options the LLM may return.
const MAX_CHOICES: int = 4

## Hard character cap for a single NPC opening line.
const MAX_LINE_CHARS: int = 200

## Hard character cap for each individual choice string.
const MAX_CHOICE_CHARS: int = 80

## How many recent EventLog entries to include in prompts.
const CONTEXT_EVENTS: int = 5


# ── Schemas (passed to LLMService.complete_json for guard validation) ─────────

## Schema for NPC opening statement responses.
## Expected JSON: { "line": "..." }
const SCHEMA_NPC_OPENING: Dictionary = {
	"line": "String",
}

## Schema for player choice menu responses.
## Expected JSON: { "choices": [...] }
const SCHEMA_PLAYER_CHOICES: Dictionary = {
	"choices": "Array",
}

## Schema for NPC follow-up reply (response to the player's chosen line).
## Expected JSON: { "line": "..." }
const SCHEMA_NPC_REPLY: Dictionary = {
	"line": "String",
}

## Schema for the optional combined NPC-reply + next-choices payload, used
## when both fit comfortably under the prompt budget. Saves one round trip.
const SCHEMA_COMBINED_REPLY: Dictionary = {
	"reply":   "String",
	"choices": "Array",
}

## Schema for the boss strategic-intent picker. The LLM picks ONE of the
## boss's pre-authored scripted_intents (aggress / turtle / etc.) based on
## battle state, plus a short in-character taunt. The validator enforces
## intent_id ∈ available_intents — the LLM cannot invent ability names
## (see BossDialogue's "STAKES GUARDRAIL: never let the LLM name an
## ability" — strategy lives at the intent level only).
const SCHEMA_BOSS_INTENT: Dictionary = {
	"intent_id": "String",
	"reason":    "String",
	"taunt":     "String",
}

## What each strategic intent MEANS, for the boss-intent prompt.
##
## The list rendered as bare identifiers. `aggress` reads as plain English and the
## rest are jargon, so the model picked the word it understood — measured 40 of 44
## samples chose aggress across four scenarios, including a boss at 12% HP with 0
## AP (turtle is the obvious read) and a player visibly repeating one heal
## (exploit_pattern is). Since the deterministic ladder still owns ability choice,
## the intent IS this feature's entire strategic contribution.
##
## ⚠️ DESCRIPTIONS ALONE DID NOT MOVE SELECTION: 30 of 30 still chose aggress with
## these in place. The measured cause is position bias — listing turtle first
## produced 3 of 10 turtle in the turtle-appropriate scenario. These lines ship
## because the prompt was offering jargon with no meaning, not because they fixed
## selection. Rotating the list to exploit that bias was deliberately NOT done: it
## would make posture track the phase counter rather than the board.
##
## WHICH INTENTS ARE DESCRIBED, and why it is an explicit list rather than a rule
## derived from the engine's source:
##
## Every intent in BOSS_INTENT_INERT reaches a bias arm that returns a non-empty
## dictionary, exactly like the working ones — so "does it reach a bias arm" does
## NOT separate them. What separates them is measured downstream behaviour:
## _get_counter_action finds no ability to build for five of the six, so they
## produce nothing (Pyrroth, 400 rolls each: the three resist tags, focus_healer
## and defense_boost all 0.000; rotate_aggro 0.600; the resist tags have since been
## given a ward of their own and are described). That is not derivable by
## reading _bias_by_intent, so the exclusion is authored here WITH its evidence
## rather than inferred from how the match arms happen to be punctuated.
const INTENT_DESCRIPTIONS: Dictionary = {
	"aggress": "press the attack — bigger hits, less guarding. Best when they are hurt or exposed.",
	"turtle": "defend and outlast — guard up, attack less. Best when YOU are hurt, low on MP or out of AP.",
	"exploit_pattern": "counter what they keep repeating. Best when their recent actions look scripted.",
	"rotate_aggro": "switch which of them you are hunting. Best when one of them has settled in.",
	## Umbraxis names the same three postures in its own register, and its names
	## reach the armed arms by delegation (BattleManager._bias_by_intent). Its
	## ladder is the caster one, which is the only ladder reading attack_weight,
	## so these three are described on the same measured standard as the four above.
	"null_strike": "press the attack — bigger hits, less guarding. Best when they are hurt or exposed.",
	"null_field": "defend and outlast — guard up, attack less. Best when YOU are hurt, low on MP or out of AP.",
	"existential_dread": "counter what they keep repeating. Best when their recent actions look scripted.",
	## Real since BattleManager._raise_posture_ward; the two rounds are its POSTURE_WARD_ROUNDS.
	"fire_resist": "ward yourself against fire for two rounds: if you are weak to it that weakness is closed, otherwise it does half. Best when their recent actions keep using fire; wasted if you already resist it.",
	"ice_resist": "ward yourself against ice for two rounds: if you are weak to it that weakness is closed, otherwise it does half. Best when their recent actions keep using ice; wasted if you already resist it.",
	"lightning_resist": "ward yourself against lightning for two rounds: if you are weak to it that weakness is closed, otherwise it does half. Best when their recent actions keep using lightning; wasted if you already resist it.",
}

## Intents that reach a bias arm but produce NO action downstream.
##
## Pinned inverted in BattleManager and awaiting struktured's call on whether to
## wake them. They must never be described as working postures, and the reason is
## measured rather than structural: they share their match arm with rotate_aggro,
## which DOES fire, so nothing about the arm distinguishes them.
const BOSS_INTENT_INERT: Array[String] = [
	"focus_healer", "defense_boost",
]


## Schema for the party-combat-line generator (PC speaks an in-character line at a battle event).
const SCHEMA_PARTY_LINE: Dictionary = {
	"line": "String",
	"mood": "String",
}

## What the JSON guard requires of a party line: the line. validate_party_line already makes a missing mood neutral.
const PARTY_LINE_GUARD: Dictionary = {"line": "String"}


## The server is still asked for SCHEMA_PARTY_LINE in full (mood stays generated, per its pinned gap); only the guard is lighter.
static func party_line_wire_schema() -> Dictionary:
	return _wire_for(SCHEMA_PARTY_LINE)


## What the JSON guard requires of a composition: the rules. validate_rule_composition already reads a missing name or description as empty.
const RULE_COMPOSITION_GUARD: Dictionary = {"rules_json": "Variant"}


## What the JSON guard requires of a combined reply: the reply. validate_combined_reply already supplies default choices when they are missing.
const COMBINED_REPLY_GUARD: Dictionary = {"reply": "String"}


## The server is still asked for both keys; only the guard stops discarding a reply that came without choices.
static func combined_reply_wire_schema() -> Dictionary:
	return _wire_for(SCHEMA_COMBINED_REPLY)


## LLMService's own schema translation, so the wire a light guard sends is exactly what the full guard would have sent.
static func _wire_for(schema: Dictionary) -> Dictionary:
	return load("res://src/llm/LLMService.gd").to_json_schema(schema)

## Schema for the rule-composition assistant (autobattle/autogrind). Flat
## shape only — LLMService's _guard_json only validates top-level primitive
## types, so the nested rule list travels as a JSON string in rules_json
## and is re-parsed by validate_rule_composition.
const SCHEMA_RULE_COMPOSITION: Dictionary = {
	"name":        "String",
	"description": "String",
	# Presence is required; the TYPE deliberately is not. Models emit the rule list
	# as a nested array far more readily than as an encoded string (measured: 20 of
	# 20 local-llama3 replies used an array), and pinning "String" here rejected
	# every one of them before validate_rule_composition could read it.
	"rules_json":  "Variant",
}


# ── Fallback constants ────────────────────────────────────────────────────────

## Fallback NPC opening response used when the LLM fails or returns garbage.
## Returned as a validated Dictionary matching SCHEMA_NPC_OPENING.
const FALLBACK_NPC_OPENING: Dictionary = {
	"line": "...",
}

## Fallback player choices returned on any failure.
## Four generic JRPG conversation openers that are always valid.
const FALLBACK_PLAYER_CHOICES: Dictionary = {
	"choices": [
		"Tell me more.",
		"What's going on around here?",
		"Do you need help?",
		"Farewell.",
	],
}

## Generic conversational continuations used when the NPC-reply LLM call
## fails or returns garbage. Cycled by the caller so successive failures
## don't repeat the same line.
const FALLBACK_NPC_REPLY_LINES: Array = [
	"Hmm... go on.",
	"I see.",
	"That's something to think on.",
	"Is that so?",
	"You don't say.",
	"Interesting...",
	"Perhaps you have a point.",
]

## Fallback boss intent envelope. intent_id is intentionally empty here —
## validate_boss_intent's caller treats empty intent_id as "use the
## deterministic weighted-random picker" so the existing strategy layer
## takes over silently.
const FALLBACK_BOSS_INTENT: Dictionary = {
	"intent_id": "",
	"reason":    "",
	"taunt":     "",
}

## Hard cap on the LLM's freeform reason/taunt strings so a runaway
## generation doesn't blow up the combat log.
const MAX_BOSS_TAUNT_CHARS: int = 140
## The last words: the gloat prompt states it and the producer enforces it, as for the taunt.
const MAX_BOSS_GLOAT_CHARS: int = 140
const MAX_BOSS_REASON_CHARS: int = 240

## Fallback envelope for party-line — empty line signals caller to use scripted pool.
const FALLBACK_PARTY_LINE: Dictionary = {
	"line": "",
	"mood": "neutral",
}

const MAX_PARTY_LINE_CHARS: int = 140
const PARTY_LINE_MOODS: Array[String] = ["anxious", "cocky", "focused", "panicked", "neutral"]

const AUTOBATTLE_GRAMMAR_DESCRIPTION := """Autobattle rules are evaluated top-to-bottom, first match wins.
Each rule shape:
  {conditions: [...], actions: [...], enabled: true}

Conditions (AND-chained). type is one of:
  hp_percent, mp_percent, ap, has_status, not_has_status, enemy_hp_percent, ally_hp_percent,
  turn, enemy_count, ally_count, item_count, setup_complete,
  ally_has_status, enemy_has_status, not_enemy_has_status, enemy_weak_to, enemy_resists,
  ally_mp_percent,
  ally_dead, ally_fallen, is_night, weather,
  always, has_buff, not_has_buff, volatility_band,
  enemy_charging, enemy_signature_in
Each numeric condition takes op ∈ {<, <=, ==, >=, >, !=} and value.
ap is the Advance Point bank and runs -4 to +4: 4 is a full bank, negative is debt.
A value outside that range validates and then never fires.
ally_fallen takes op and value: the count of downed allies, so
{"type":"ally_fallen","op":">=","value":2} is "if two are down".
ally_dead, is_night and always are NULLARY — no op, no value. ally_dead is
true while any member of the caster's own party is down, whatever the party
size; pair it with a revival ability id like 'raise'. is_night is true only
during the night band (not dusk); pair it with other conditions to gate a
rule on time of day.
has_status / not_has_status / ally_has_status / enemy_has_status take a
'status' field (e.g. 'poison'); enemy_has_status is true when ANY living enemy
has that status. not_has_status is the negation on the caster, and it is what
a SETUP rule needs: effects like shadow_step, vanish and invisible land as a
STATUS, not a stat buff, so not_has_buff cannot see them. Without it a setup
rule matches again the turn after it fires and the character re-casts forever,
never reaching the rules below — {\"type\":\"not_has_status\",\"status\":\"shadow_step\"}
is how you say "get into position, then fight".
not_enemy_has_status is the same idea aimed outward, and its asymmetry matters:
enemy_has_status is true if ANY living enemy has the status, so the negation is
NONE — true only while not one enemy carries it. That is exactly right for an
all-enemy debuff ({\"type\":\"not_enemy_has_status\",\"status\":\"blind\"} with an
ability like 'smoke_bomb' blinds the room once and stops until it lapses).
Without it a debuff rule re-applies every turn and buries the rules below it.
weather takes a 'weather' field naming a condition, exactly one of:
clear, rain, storm, drizzle, fog, smog, glitchstorm — no op, no value. It is
true when the world's live weather equals that value (storm boosts lightning
damage, rain dampens fire, fog thickens the miss rate), so
{\"type\":\"weather\",\"weather\":\"storm\"} + an ability id like 'thunder'
casts into the storm. Any other value never fires and fails validation.
has_buff / not_has_buff take a 'stat' field (e.g. 'defense', 'speed') and no
op/value. Use not_has_buff to cast a buff only when it is not already up —
{\"type\":\"not_has_buff\",\"stat\":\"defense\"} — which is how the built-in
presets avoid wasting turns re-applying a buff that is still active.
volatility_band takes op and value like any numeric condition, but its range
is 0-3, NOT a percentage: 0 Stable, 1 Shifting, 2 Unstable, 3 Fractured. It is
the Speculator's resource — leverage_position and overexpose raise it,
press_the_edge scales 1.5x/2.5x/4.0x/6.0x with it and consumes a level, and
circuit_breaker spends a level for AP. So
{\"type\":\"volatility_band\",\"op\":\">=\",\"value\":2} + 'press_the_edge' is
"cash out once the band is worth it". A value above 3 never fires.
enemy_weak_to takes an 'element' field and no op/value. True when ANY living
enemy is weak to that element — the oldest decision in the genre, and until now
unsayable in a rule. Elements that actually appear as a weakness in the
bestiary: fire, holy, lightning and ice (the four most monsters carry), then
physical, dark, water. Pair it with an ability of the SAME element, e.g.
{\"type\":\"enemy_weak_to\",\"element\":\"fire\"} + 'fire'.
An element nothing is weak to simply never fires.
enemy_resists takes the same 'element' field and no op/value. True when ANY
living enemy resists that element — the guard on the other side: put it on a
rule ABOVE your fire rule to switch spells before you waste a turn, e.g.
{\"type\":\"enemy_resists\",\"element\":\"fire\"} + 'blizzard'.
enemy_charging is NULLARY: true while any living enemy is gathering power for
its signature move. A stun, silence or sleep that lands mid-charge breaks it, so
{\"type\":\"enemy_charging\"} + 'shield_bash' (stun) or 'lullaby' (sleep)
is the interrupt; against a lone boss the hit lands on the one charging.
enemy_signature_in takes op and value: the boss turns until the soonest
signature release, 1 meaning its very next turn. It never fires in a fight
with no such boss. {\"type\":\"enemy_signature_in\",\"op\":\"<=\",\"value\":1}
+ a defer braces for the blow, or + 'protect' raises a shield first.
item_count takes an 'item_id' field NAMING the item to count, alongside op and
value — {\"type\":\"item_count\",\"item_id\":\"potion\",\"op\":\">\",\"value\":0}.
Omit item_id and the count is always 0, so the rule never fires.

Actions (executed in order, up to 5 per rule). type is one of:
  attack, ability, item, defer
ability requires id (e.g. 'cure', 'fire').
item requires id (e.g. 'potion').
A FIFTH action only fires at a full bank (AP +4). Below that the rule is cut to
its first 4 actions, not rejected, so put whatever must happen in the first 4.
When the fifth action matters, add the condition
{\"type\":\"ap\",\"op\":\">=\",\"value\":4}.

Targets. Values:
  lowest_hp_enemy, highest_hp_enemy, random_enemy,
  highest_speed_enemy, highest_atk_enemy, lowest_magic_defense_enemy,
  weakest_to_ability, all_enemies, lowest_hp_ally, all_allies, single_ally, dead_ally, self
weakest_to_ability aims an elemental ability at the enemy weak to its element
(and skips immune enemies) — pair it with an elemental ability id like fire.
dead_ally aims a revival at a fallen ally; single_ally picks one living ally.
all_enemies and all_allies spread a one-or-all spell (fire, cure) at less power on each.
⚠️ A target name belongs ONLY in an action's "target" field. It is NEVER a
condition type. To attack the weakest enemy every turn, the condition is
{"type":"always"} and the TARGET is lowest_hp_enemy:
  {"conditions":[{"type":"always"}],
   "actions":[{"type":"attack","target":"lowest_hp_enemy"}],"enabled":true}
Writing {"type":"lowest_hp_ally"} as a condition is rejected and DISCARDS THE
WHOLE RULE SET. To ask about an ally's health use ally_hp_percent.

Canonical example:
  {\"conditions\":[{\"type\":\"ally_has_status\",\"status\":\"poison\"},
                   {\"type\":\"mp_percent\",\"op\":\">=\",\"value\":15}],
   \"actions\":[{\"type\":\"ability\",\"id\":\"esuna\",\"target\":\"lowest_hp_ally\"}],
   \"enabled\":true}

Exploit-weakness example (fire the moment an enemy is stunned, aimed at whichever
foe is weak to fire, with an mp guard for fire's 8 MP on an 80 pool = 10%):
  {\"conditions\":[{\"type\":\"enemy_has_status\",\"status\":\"stun\"},
                   {\"type\":\"mp_percent\",\"op\":\">=\",\"value\":10}],
   \"actions\":[{\"type\":\"ability\",\"id\":\"fire\",\"target\":\"weakest_to_ability\"}],
   \"enabled\":true}

Ability cost / fizzle safety (autobattle only) — a validator rejects rules
that would fizzle at runtime:
- Every rule that uses a costed ability MUST have an mp_percent guard
  covering the SUMMED MP cost of ALL that rule's ability actions
  (e.g. fire ×3 at 8 MP each = 24 MP on 80 MP pool = 30%, so mp_percent >= 30).
- 0-cost abilities (channel, pray, riff, strike) need no guard.
- Ability ids must belong to THIS character's level-1 kit — when unsure,
  prefer 'attack' actions over 'ability' actions (attack never fizzles).

Prefer specific rules over general ones. Put the fallback (a rule with
{type:'always'} condition and an attack action) last."""

const AUTOGRIND_GRAMMAR_DESCRIPTION := """Autogrind rules control the WHOLE PARTY's grind session (not per-character).
Rules are evaluated top-to-bottom, first match wins.

Conditions (AND-chained). type is one of:
  party_hp_min, party_hp_avg, party_mp_avg, alive_count, fallen_count,
  member_dead, member_injured, member_hp, member_mp, member_status,
  corruption, efficiency, battles_done, win_streak,
  time_elapsed, inventory_items, ability_learned, reached_level,
  rare_item_found, always
Numeric conditions take op ∈ {<, <=, ==, >=, >, !=} and value.
member_hp / member_mp / member_status / member_dead accept an OPTIONAL "member" (a job id
such as "cleric", or a character name). With it the condition asks about that character;
without it, about ANY party member. member_hp and member_mp read only LIVING members:
a fallen member is member_dead or fallen_count, never low HP, so put revive_fallen on a member_dead or fallen_count row.
member_status reads only LIVING members too: a fallen member matches no status.
member_status takes the status NAME in "value";
the only ids that exist are listed below.

Actions. type is one of:
  stop_grinding, heal_party, restore_mp, flee_battle, switch_profile, member_ability, revive_fallen
switch_profile requires character_id (ONE member) and profile_index (int).
member_ability takes "member" (job id such as "cleric", or a character name), "ability" (an
ability id that member knows), and an optional "target". A target names ANOTHER MEMBER the same
way "member" does; omit it, or use "lowest_hp_ally", for the ally who most needs it. Autobattle
target words other than lowest_hp_ally (self, all_allies, lowest_hp_enemy) are NOT member keys
and do not belong here.
Use it for "have <member> cast <ability>"; heal_party spends POTIONS, member_ability spends MP.
revive_fallen spends the cheapest revive item the bag holds on each fallen member; heal_party never revives.

Canonical example:
  {\"conditions\":[{\"type\":\"party_hp_min\",\"op\":\"<\",\"value\":30}],
   \"actions\":[{\"type\":\"heal_party\"}],
   \"enabled\":true}

Put the fallback (a rule with {type:'always'} condition) last, if any."""

## Fallback rule-composition envelope — used when the LLM is unavailable,
## disabled, or its response fails validation. rules_json is an empty JSON
## array so callers can parse it exactly like a live response.
const FALLBACK_RULE_COMPOSITION: Dictionary = {
	"name": "Draft — LLM unavailable",
	"description": "Curated fallback; edit or pick a template.",
	"rules_json": "[]",
}


# ── Prompt builders: NPC opening ──────────────────────────────────────────────

## The ONE place the shared context blocks are assembled, in ONE order.
##
## Three features drifted between build_npc_opening and build_combined_reply
## because each builder assembled these by hand from its own parameter list:
## quest_state_lines (2026-09-07), memory and time_of_day (2026-09-10). Every
## repair fixed one block and left the next to be found the same way.
##
## A builder that calls this cannot carry a block the other lacks, so the class
## is closed by construction rather than by a guard noticing after the fact.
## Reply-specific text (its conversation history) is concatenated by the caller
## around this, not passed in — this returns only what BOTH paths must share.
static func _context_blocks(
	recent_events: Array,
	quest_state_lines: Array,
	time_of_day: String,
	party_state: Dictionary,
	memory_lines: Array,
) -> String:
	return (
		_format_time_of_day(time_of_day)
		+ _format_party_state(party_state)
		+ _format_memory(memory_lines)
		+ _format_events(recent_events, CONTEXT_EVENTS)
		+ _format_quest_state_voice(quest_state_lines)
		+ campaign_facts()
		+ place_facts()
	)


## World 1 only: every AI villager lives there, and the other worlds' maps name no places.
static func place_facts() -> String:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var gs: Node = tree.root.get_node_or_null("GameState") if tree != null and tree.root != null else null
	if gs == null or int(gs.get("current_world")) != 1:
		return ""
	return PlaceFacts.text(gs.has_method("is_story_flag_set") and PlaceFacts.castle_is_open(gs),
		gs.has_method("castle_harmonia_revealed") and gs.castle_harmonia_revealed())


## World 1's milestones, each by the flags the game itself writes (is_story_flag_set reads all four namespaces).
const CAMPAIGN_MILESTONES: Array = [
	{"flags": ["cave_rat_king_defeated", "rat_king_defeated"], "done": "The Cave Rat King has been defeated.", "open": "the Cave Rat King"},
	{"flags": ["fire_dragon_defeated"], "done": "Pyrroth, the fire dragon, has been slain.", "open": "Pyrroth"},
	{"flags": ["ice_dragon_defeated"], "done": "Glacius, the ice dragon, has been slain.", "open": "Glacius"},
	{"flags": ["lightning_dragon_defeated"], "done": "Voltharion, the storm dragon, has been slain.", "open": "Voltharion"},
	{"flags": ["shadow_dragon_defeated"], "done": "Umbraxis, the shadow dragon, has been slain.", "open": "Umbraxis"},
	{"flags": ["world1_mordaine_defeated"], "done": "Chancellor Mordaine has fallen; she no longer rules from Castle Harmonia.", "open": "Chancellor Mordaine (she still rules from Castle Harmonia)"},
]


## The campaign so far, which the recent-events window forgets: a boss beaten an hour ago scrolls out of it. "" until a milestone falls.
static func campaign_facts() -> String:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var gs: Node = tree.root.get_node_or_null("GameState") if tree != null and tree.root != null else null
	if gs == null or not gs.has_method("is_story_flag_set"):
		return ""
	var done: PackedStringArray = PackedStringArray()
	var still: PackedStringArray = PackedStringArray()
	for m in CAMPAIGN_MILESTONES:
		var fell: bool = false
		for f in m["flags"]:
			if gs.is_story_flag_set(str(f)):
				fell = true
				break
		if fell:
			done.append("- " + str(m["done"]))
		else:
			still.append(str(m["open"]))
	if done.is_empty():
		return ""
	var out: String = "\nCAMPAIGN SO FAR (true however long ago it happened):\n" + "\n".join(done) + "\n"
	if not still.is_empty():
		out += "Not yet defeated: %s. Do not claim otherwise.\n" % ", ".join(still)
	return out


## Build a prompt asking the LLM to generate a single NPC opening statement.
##
## Parameters:
##   npc_name       — display name of the NPC (e.g. "Elder Theron")
##   npc_persona    — short personality blurb (e.g. "wise elder, formal tone")
##   location       — current map/area name (e.g. "Verdant Vale Village")
##   recent_events  — Array[Dictionary] from EventLog.recent_varied(); may be empty.
##                    NOT recent(): consecutive same-type runs must be collapsed or a
##                    walk to town fills the whole block with Entered X and buries the
##                    boss the player just beat. EventLog.recent_varied carries the case.
##
## Returns a prompt String ready for LLMService.complete_json().
static func build_npc_opening(
	npc_name: String,
	npc_persona: String,
	location: String,
	recent_events: Array,
	quest_state_lines: Array = [],
	time_of_day: String = "",
	party_state: Dictionary = {},
	memory_lines: Array = [],
) -> String:
	var context: String = _context_blocks(
		recent_events, quest_state_lines, time_of_day, party_state, memory_lines)

	return _with_pronoun_note(
		"You are writing dialogue for a meta-aware JRPG called 'Cowardly Irregular'.\n"
		+ "Generate exactly ONE opening line spoken by the NPC when the player approaches.\n"
		+ "\n"
		+ "NPC: %s\n" % npc_name
		+ "Persona: %s\n" % npc_persona
		+ "Location: %s\n" % location
		+ context
		+ "\n"
		+ "Rules:\n"
		+ "- Stay in character; no modern slang unless the setting demands it.\n"
		+ "- Maximum %d characters.\n" % MAX_LINE_CHARS
		+ "- Do NOT include the NPC name or speaker label in the line.\n"
		+ "- Respond with ONLY valid JSON: {\"line\": \"<text>\"}\n"
	)


# ── Prompt builder: NPC sign-off ─────────────────────────────────────────────

## Build a prompt asking the LLM to generate a single CLOSING line — the
## NPC's farewell when the exchange limit hits or the player ends the chat.
##
## Crucially this is NOT another opening: previously the sign-off path
## delegated to build_npc_opening_topical("a polite farewell"), whose prompt
## literally said "Generate exactly ONE opening line spoken by the NPC when
## the player approaches." The LLM had to fight that framing, and the result
## often read like another greeting. This builder frames the line as a
## farewell explicitly, threads the conversation tail so the goodbye actually
## reacts to what was just said, and reuses the SCHEMA_NPC_OPENING shape so
## validate_npc_opening still applies.
## ⛔ DELIBERATELY DOES NOT TAKE THE SHARED CONTEXT BLOCKS, and this is measured
## rather than an oversight — the other three builders drifted into carrying them
## one at a time, so the absence here looks identical to that drift and has twice
## been re-opened as a bug.
##
## A/B against llama3, 8 samples each, identical scenario (party barely standing,
## one member DOWNED, 7 gold, night, prior meeting remembered):
##
##                        control 781B   +context 1447B
##   party wound              0/8            3/8
##   memory / the wyrm        3/8            0/8
##   poverty (7 gold)         0/8            0/8
##   night                    0/8            0/8
##
## Context did not make the farewell MORE specific, it DISPLACED one specificity
## with another — three concrete references either way for 85% more prompt. And
## the thing it displaced was the better beat: the control reaches for the wyrm
## the player actually killed, which it gets from recent_events, which it already
## has. Gold and time of day were never used in a goodbye under either prompt.
##
## A farewell is a closed form; the model reaches for the stock blessing and
## decorates it with ONE detail whatever you hand it. Re-run
## tools/llm_prompt_preview.sh signoff --ask before re-opening this; n=8 is small
## and a different model may not behave the same way.
##
## The pronoun note is withheld here for a SEPARATE measured reason, not this one:
## see test_the_pronoun_note_is_scoped_where_it_was_measured.
static func build_npc_sign_off(
	npc_name: String,
	npc_persona: String,
	location: String,
	recent_events: Array,
	last_npc_line: String,
	player_line: String,
) -> String:
	var ctx_block: String = _format_events(recent_events, CONTEXT_EVENTS)

	var history_block: String = ""
	if last_npc_line.strip_edges() != "":
		history_block += "\nYou previously said:\n  \"%s\"\n" % last_npc_line.strip_edges()
	if player_line.strip_edges() != "":
		history_block += "The player just responded:\n  \"%s\"\n" % player_line.strip_edges()

	return (
		"You are writing dialogue for a meta-aware JRPG called 'Cowardly Irregular'.\n"
		+ "Generate exactly ONE closing line — the NPC's farewell as the conversation ends.\n"
		+ "\n"
		+ "NPC: %s\n" % npc_name
		+ "Persona: %s\n" % npc_persona
		+ "Location: %s\n" % location
		+ history_block
		+ ctx_block
		+ "\n"
		+ "Rules:\n"
		+ "- This is a GOODBYE, not a greeting; do NOT restart the conversation.\n"
		+ "- React briefly to the player's last words if appropriate, then close warmly.\n"
		+ "- Stay in character; no modern slang unless the setting demands it.\n"
		+ "- Maximum %d characters.\n" % MAX_LINE_CHARS
		+ "- Do NOT include the NPC name or speaker label in the line.\n"
		+ "- Respond with ONLY valid JSON: {\"line\": \"<text>\"}\n"
	)


# ── Prompt builders: NPC follow-up reply ─────────────────────────────────────

## Build a prompt asking the LLM to generate a single NPC follow-up line
## that responds to the player's most recent dialogue choice.
##
## Crucially, this prompt threads BOTH the prior NPC line and the player's
## chosen response into the context — without this, the call site silently
## reuses build_npc_opening and the conversation devolves into two
## interleaved monologues (see plan slice item 5).
##
## Parameters:
##   npc_name       — display name of the NPC
##   npc_persona    — short personality blurb
##   location       — current map/area name
##   recent_events  — Array[Dictionary] from EventLog.recent_varied(); may be empty
##   last_npc_line  — the NPC's previous spoken line (may be "")
##   player_line    — the player's chosen response (may be "")
##   quest_state_lines / time_of_day / party_state / memory_lines
##                  — the same context its two siblings carry. They are last and
##                    optional because this builder predates them; DynamicConversation
##                    passes all four. Without them an NPC that remembered the player
##                    in its opening line forgets by its reply.
##
## Returns a prompt String ready for LLMService.complete_json().
static func build_npc_reply(
	npc_name: String,
	npc_persona: String,
	location: String,
	recent_events: Array,
	last_npc_line: String,
	player_line: String,
	quest_state_lines: Array = [],
	time_of_day: String = "",
	party_state: Dictionary = {},
	memory_lines: Array = [],
) -> String:
	var ctx_block: String = _context_blocks(
		recent_events, quest_state_lines, time_of_day, party_state, memory_lines)

	var history_block: String = ""
	if last_npc_line.strip_edges() != "":
		history_block += "\nYou previously said:\n  \"%s\"\n" % last_npc_line.strip_edges()
	if player_line.strip_edges() != "":
		history_block += "The player just responded:\n  \"%s\"\n" % player_line.strip_edges()

	# 9 of 21 replies mentioning Chancellor Mordaine called her "he" with no note.
	return _with_pronoun_note(
		"You are writing dialogue for a meta-aware JRPG called 'Cowardly Irregular'.\n"
		+ "Generate exactly ONE follow-up line spoken by the NPC, responding directly to what the player just said.\n"
		+ "\n"
		+ "NPC: %s\n" % npc_name
		+ "Persona: %s\n" % npc_persona
		+ "Location: %s\n" % location
		+ history_block
		+ ctx_block
		+ "\n"
		+ "Rules:\n"
		+ "- Acknowledge or react to the player's specific words; do NOT restart the conversation.\n"
		+ "- Stay in character; no modern slang unless the setting demands it.\n"
		+ "- Maximum %d characters.\n" % MAX_LINE_CHARS
		+ "- Do NOT include the NPC name or speaker label in the line.\n"
		+ "- Respond with ONLY valid JSON: {\"line\": \"<text>\"}\n"
	)


## Build a single-round-trip prompt that asks the LLM for BOTH the NPC's
## follow-up line AND the next set of player choices in one response.
## Used when the prompt budget allows — halves the latency.
##
## Parameters mirror build_npc_reply plus num_choices.
##
## Returns a prompt String ready for LLMService.complete_json().
static func build_combined_reply(
	npc_name: String,
	npc_persona: String,
	location: String,
	recent_events: Array,
	last_npc_line: String,
	player_line: String,
	num_choices: int,
	quest_state_lines: Array = [],
	party_state: Dictionary = {},
	memory_lines: Array = [],
	time_of_day: String = "",
) -> String:
	# ⚠️ time_of_day is LAST here and 6th in build_npc_opening. Appended rather
	# than aligned because 9 callers pass these positionally; the parity test
	# enforces that both paths EMIT the same blocks, which is the property that
	# actually broke twice — the order never did.
	var count: int = clampi(num_choices, 1, MAX_CHOICES)
	# Milo v2 dropped the voice notes here; memory and time_of_day each arrived
	# with the same defect. All three assembled by hand from this parameter list.
	# _context_blocks is now the single path, so a fourth cannot go missing.
	var context: String = _context_blocks(
		recent_events, quest_state_lines, time_of_day, party_state, memory_lines)

	var history_block: String = ""
	if last_npc_line.strip_edges() != "":
		history_block += "\nYou previously said:\n  \"%s\"\n" % last_npc_line.strip_edges()
	if player_line.strip_edges() != "":
		history_block += "The player just responded:\n  \"%s\"\n" % player_line.strip_edges()

	# 5 of those 9 misgendered replies came from this, the busiest path.
	return _with_pronoun_note(
		"You are writing dialogue for a meta-aware JRPG called 'Cowardly Irregular'.\n"
		+ "Produce BOTH the NPC's follow-up line AND %d short player dialogue choices in one JSON object.\n" % count
		+ "\n"
		+ "NPC: %s\n" % npc_name
		+ "Persona: %s\n" % npc_persona
		+ "Location: %s\n" % location
		+ history_block
		+ context
		+ "\n"
		+ "Rules:\n"
		+ "- The NPC reply must react to the player's specific words; max %d characters.\n" % MAX_LINE_CHARS
		+ "- Each player choice is a first-person statement/question, max %d characters.\n" % MAX_CHOICE_CHARS
		+ "- Choices should cover a range of tones: curious, cautious, friendly, direct.\n"
		+ "- Do NOT number the choices or add bullet points.\n"
		+ "- Respond with ONLY valid JSON: {\"reply\": \"<text>\", \"choices\": [\"...\", \"...\"]}\n"
	)


# ── Prompt builders: player choice menu ──────────────────────────────────────

## Build a prompt asking the LLM to generate N player dialogue choices.
##
## Parameters:
##   npc_name       — who the player is talking to
##   npc_line       — the NPC's current/opening line (sets context for player reply)
##   num_choices    — how many choices to generate (clamped to [1, MAX_CHOICES])
##   recent_events  — Array[Dictionary] from EventLog.recent_varied(); may be empty
##
## Returns a prompt String ready for LLMService.complete_json().
static func build_player_choices(
	npc_name: String,
	npc_line: String,
	num_choices: int,
	recent_events: Array,
) -> String:
	var count: int = clampi(num_choices, 1, MAX_CHOICES)
	var ctx_block: String = _format_events(recent_events, CONTEXT_EVENTS)

	return _with_pronoun_note(
		"You are writing player dialogue options for a meta-aware JRPG called 'Cowardly Irregular'.\n"
		+ "The player just heard the following from %s:\n" % npc_name
		+ "  \"%s\"\n" % npc_line
		+ ctx_block
		+ "\n"
		+ "Generate exactly %d short player dialogue choices the player can respond with.\n" % count
		+ "\n"
		+ "Rules:\n"
		+ "- Each choice is a first-person player statement or question, max %d characters.\n" % MAX_CHOICE_CHARS
		+ "- Choices should cover a range of tones: curious, cautious, friendly, direct.\n"
		+ "- Do NOT number the choices or add bullet points.\n"
		+ "- Respond with ONLY valid JSON: {\"choices\": [\"...\", \"...\"]}\n"
	)


## Build the prompt asked of the LLM at each boss phase transition.
##
## ctx is a BossIntentContext (passed as Dictionary via to_dict()) so this
## function stays decoupled from the class. The LLM picks ONE of
## ctx.available_intents and writes a short in-character taunt for the
## moment the new posture lands.
##
## Parameters:
##   display_name — boss display name (e.g. "Chancellor Mordaine")
##   ctx          — Dictionary from BossIntentContext.to_dict()
##
## Returns a prompt String ready for LLMService.complete_json().
static func build_boss_intent(
	display_name: String,
	ctx: Dictionary,
) -> String:
	## Quoted to the model as its voice, so it must not show the long hyphen runs the cleaner removes.
	var persona: String = unrun_hyphens(str(ctx.get("persona", "")))
	if persona.is_empty():
		persona = "A formidable JRPG boss."
	var phase: int = int(ctx.get("phase", 1))
	var hp_pct: float = float(ctx.get("boss_hp_pct", 100.0))
	var mp_pct: float = float(ctx.get("boss_mp_pct", 100.0))
	var ap: int = int(ctx.get("boss_ap", 0))
	var boss_status: Array = ctx.get("boss_status", []) as Array
	var party: Array = ctx.get("party", []) as Array
	var intents: Array = ctx.get("available_intents", []) as Array
	var recent: Array = ctx.get("recent_actions", []) as Array

	var party_lines: PackedStringArray = PackedStringArray()
	for member in party:
		if not (member is Dictionary):
			continue
		var alive: bool = bool(member.get("is_alive", true))
		var alive_tag: String = "alive" if alive else "DEAD"
		var status_arr: Array = member.get("status", []) as Array
		var status_tag: String = ("/" + ",".join(_strs_packed(status_arr))) if status_arr.size() > 0 else ""
		party_lines.append("  - %s (%s): HP %d%%, AP %d %s%s" % [
			str(member.get("name", "?")),
			_job_named(str(member.get("job_id", "?"))),
			int(member.get("hp_pct", 100)),
			int(member.get("ap", 0)),
			alive_tag,
			status_tag,
		])

	var recent_lines: PackedStringArray = PackedStringArray()
	for entry in recent:
		if not (entry is Dictionary):
			continue
		var kind: String = str(entry.get("kind", ""))
		var actor: String = str(entry.get("actor", "?"))
		var ability: String = str(entry.get("ability_id", "?"))
		var target: String = str(entry.get("target", ""))
		var dmg: int = int(entry.get("damage", 0))
		var dmg_tag: String = (" (%d dmg)" % dmg) if dmg != 0 else ""
		var tgt_tag: String = (" → %s" % target) if target != "" else ""
		recent_lines.append("  - [%s] %s used %s%s%s" % [kind, actor, _ability_named(ability), tgt_tag, dmg_tag])

	var intent_block: String = ""
	var leans_raw: Variant = ctx.get("intent_leans", {})
	var leans: Dictionary = leans_raw if leans_raw is Dictionary else {}
	for id in intents:
		var desc: String = str(INTENT_DESCRIPTIONS.get(str(id), ""))
		## A posture whose authored bias raises abilities says which; derived from the same bias the battle reads.
		var lean: String = _intent_lean_text(leans.get(str(id), []))
		if lean != "":
			desc = ("%s Here: %s" % [desc, lean]) if desc != "" else lean
		intent_block += ("  - %s: %s\n" % [str(id), desc]) if desc != "" else ("  - %s\n" % str(id))
	if intent_block.is_empty():
		intent_block = "  - (no scripted intents available — return empty intent_id)\n"

	var boss_status_tag: String = ", ".join(_strs_packed(boss_status)) if boss_status.size() > 0 else "none"
	var party_block: String = "\n".join(party_lines) if party_lines.size() > 0 else "  (no live party data)"
	var recent_block: String = "\n".join(recent_lines) if recent_lines.size() > 0 else "  (no recent actions)"

	var prompt: String = (
		"You are the strategic mind of %s, a boss in the meta-aware JRPG 'Cowardly Irregular'.\n" % display_name
		+ "Stay rigorously in character. Persona:\n"
		+ "  %s\n" % persona
		+ "\n"
		+ "It is the start of phase %d.\n" % phase
		+ _format_time_of_day(str(ctx.get("time_of_day", "")))
		+ _format_party_automation(str(ctx.get("party_automation", "")))
		+ "Your state: HP %d%%, MP %d%%, AP %d, status: %s.\n" % [int(hp_pct), int(mp_pct), ap, boss_status_tag]
		+ _format_signature(str(ctx.get("signature_id", "")), int(ctx.get("signature_in", -1)), bool(ctx.get("charging", false)))
		# "Party state" alone read as the boss's OWN side. Measured against llama3,
		# 5 samples: 3 reasons had Mordaine protecting and healing the player's
		# characters ("Protect Rilla and buy time for Bram to recover"), and all 5
		# chose turtle against a 22%-HP cleric — the board an aggressive intent
		# exists for. The model was not confused about the rules, it was confused
		# about WHOSE SIDE IT WAS ON, which nothing in the prompt said.
		+ "THE ADVENTURING PARTY BELOW ARE YOUR ENEMIES. You are fighting them; you never\n"
		+ "command, protect or heal THEM. Guarding YOURSELF is always open to you — the\n"
		+ "intent you pick is about your own position, not about deserving to attack.\n"
		+ "Enemy party state:\n%s\n" % party_block
		+ _name_rule(party.map(func(m): return str(m.get("job_id", "")) if m is Dictionary else ""), _recent_ability_ids(recent))
		+ "Recent exchange (oldest → newest):\n%s\n" % recent_block
	)
	# The party's authored automation, as prose. Falls back to the lead-PC JSON.
	var party_scripts: Array = ctx.get("party_scripts", []) as Array
	if party_scripts.size() > 0:
		prompt += (
			"\nTHE PLAYER HAS WRITTEN THE PARTY'S BEHAVIOUR IN ADVANCE. These are their\n"
			+ "actual authored rules, evaluated top-down — the FIRST rule whose conditions\n"
			+ "hold is the one that fires, so ordering is the strategy and anything not\n"
			+ "covered by a rule is a gap they did not plan for:\n"
		)
		for entry in party_scripts:
			if not (entry is Dictionary):
				continue
			prompt += "\n%s (%s):\n%s\n" % [
				str(entry.get("name", "?")),
				_job_named(str(entry.get("job_id", "?"))),
				str(entry.get("rules", "")),
			]
		prompt += (
			"\nReason about that script, not just the board: which intent does it handle\n"
			+ "worst? A taunt that names what they automated lands harder than a generic one.\n"
		)
	else:
		var player_rules: Array = ctx.get("player_lead_pc_rules", []) as Array
		if player_rules.size() > 0:
			prompt += "\nThe player is running an autobattle strategy. Their lead character's top rules (compact JSON):\n"
			prompt += JSON.stringify(player_rules) + "\n"
	# Task 8: surface the region's adaptive-AI counter-strategy read, if any.
	var counter: String = str(ctx.get("learned_patterns_counter", ""))
	if counter != "":
		prompt += "\nRecent battle patterns in this region derive counter_strategy=%s.\n" % counter
	# Task 8: top-3 pattern-frequency samples backing the counter strategy.
	var pattern_sample: Dictionary = ctx.get("learned_patterns_sample", {}) as Dictionary
	if pattern_sample.size() > 0:
		prompt += "Sample signals:\n" + JSON.stringify(pattern_sample) + "\n"
	prompt += (
		"\n"
		+ "Pick exactly ONE intent for this phase from this list (anything else is a parse error):\n"
		+ intent_block
		+ "\n"
		+ "Widened strategic vocabulary (this boss's list above is the authoritative subset):\n"
		+ "  aggress, turtle, exploit_pattern,\n"
		+ "  fire_resist, ice_resist, lightning_resist,\n"
		+ "  focus_healer, defense_boost, rotate_aggro\n"
		+ "\n"
		+ "Rules:\n"
		+ "- intent_id MUST be one of the listed values, verbatim.\n"
		+ "- reason: one short sentence (≤ %d chars) explaining WHY this intent fits the moment. Internal use only.\n" % MAX_BOSS_REASON_CHARS
		+ "- taunt: one in-character line (≤ %d chars) to surface in the combat log. No quote marks.\n" % MAX_BOSS_TAUNT_CHARS
		+ HYPHEN_RUN_RULE % MAX_HYPHEN_RUN_WORDS
		+ "- Respond with ONLY valid JSON: {\"intent_id\": \"...\", \"reason\": \"...\", \"taunt\": \"...\"}\n"
	)
	return prompt


# ── Prompt builder: party combat line ────────────────────────────────────────

## Build the prompt asked of the LLM when a party member speaks a combat line.
static func build_party_line(
	persona: String,
	signature_phrases: Array,
	ctx: Dictionary,
) -> String:
	var event_kind: String = str(ctx.get("event_kind", "turn_start"))
	var speaker_name: String = str(ctx.get("speaker_name", "the character"))
	var speaker_job: String = str(ctx.get("speaker_job_id", "fighter"))
	var hp_pct: float = float(ctx.get("speaker_hp_pct", 100.0))
	var mp_pct: float = float(ctx.get("speaker_mp_pct", 100.0))
	var status: Array = ctx.get("speaker_status", []) as Array
	var personality: String = str(ctx.get("speaker_personality", ""))
	var party: Array = ctx.get("party", []) as Array
	var enemies: Array = ctx.get("enemies", []) as Array
	var recent: Array = ctx.get("recent_actions", []) as Array
	var event_data: Dictionary = ctx.get("event_data", {}) as Dictionary

	var sig_block: String = ""
	for phrase in signature_phrases:
		sig_block += "  - %s\n" % str(phrase)
	if sig_block.is_empty():
		sig_block = "  (none)\n"

	var party_lines: PackedStringArray = PackedStringArray()
	for member in party:
		if not (member is Dictionary):
			continue
		var alive_tag: String = "alive" if bool(member.get("is_alive", true)) else "DEAD"
		party_lines.append("  - %s (%s): HP %d%%, %s" % [
			str(member.get("name", "?")),
			_job_named(str(member.get("job_id", "?"))),
			int(member.get("hp_pct", 100)),
			alive_tag,
		])

	# No pronoun note here: measured, 1 gendered pronoun in 176 party lines.
	var enemy_lines: PackedStringArray = PackedStringArray()
	for foe in enemies:
		if not (foe is Dictionary):
			continue
		enemy_lines.append("  - %s: HP %d%%%s" % [
			str(foe.get("name", "?")),
			int(foe.get("hp_pct", 100)),
			", GATHERING POWER: its signature move is coming" if bool(foe.get("charging", false)) \
				else (", CHARGE BROKEN: the party just knocked its signature move out of it" if bool(foe.get("charge_broken", false)) else ""),
		])

	var recent_lines: PackedStringArray = PackedStringArray()
	for entry in recent:
		if not (entry is Dictionary):
			continue
		recent_lines.append("  - %s used %s%s" % [
			str(entry.get("actor", "?")),
			_ability_named(str(entry.get("ability_id", "?"))),
			(" (%d dmg)" % int(entry.get("damage", 0))) if int(entry.get("damage", 0)) != 0 else "",
		])

	var status_tag: String = ", ".join(_strs_packed(status)) if status.size() > 0 else "none"
	var party_block: String = "\n".join(party_lines) if party_lines.size() > 0 else "  (solo)"
	var enemy_block: String = "\n".join(enemy_lines) if enemy_lines.size() > 0 else "  (no enemies)"
	var recent_block: String = "\n".join(recent_lines) if recent_lines.size() > 0 else "  (no recent actions)"
	var personality_block: String = ("Personality trait: %s.\n" % personality) if not personality.is_empty() else ""

	var event_hint: String = _party_line_event_hint(event_kind, event_data)
	var moods: String = ", ".join(PARTY_LINE_MOODS)

	# Guarded: with no authored phrases the heading used to render over an empty
	# list. Mild noise under the old one-line label, actively confusing under this
	# one — "Do NOT output any of them" with nothing listed.
	var voice_block: String = ""
	if signature_phrases.size() > 0:
		voice_block = (
			"Signature phrases — these are EXAMPLES OF VOICE, not lines to say. Do NOT\n"
			+ "output any of them, or a lightly reworded version. Write a NEW line this\n"
			+ "character would say, in that register, about THIS moment:\n"
			+ sig_block
		)

	return (
		"You voice %s, the party's %s, in the meta-aware JRPG 'Cowardly Irregular'.\n" % [speaker_name, _job_named(speaker_job)]
		+ _name_rule([speaker_job] + party.map(func(m): return str(m.get("job_id", "")) if m is Dictionary else ""), _recent_ability_ids(recent))
		+ "Stay rigorously in character. Persona:\n"
		+ "  %s\n" % persona
		+ personality_block
		+ voice_block
		+ "\n"
		+ "Your state: HP %d%%, MP %d%%, status: %s.\n" % [int(hp_pct), int(mp_pct), status_tag]
		+ "Party state:\n%s\n" % party_block
		+ "Enemies:\n%s\n" % enemy_block
		+ "Recent exchange (oldest → newest):\n%s\n" % recent_block
		+ "\n"
		+ "Trigger: %s. %s\n" % [event_kind, event_hint]
		+ "\n"
		+ "Rules:\n"
		+ "- line: ONE in-character utterance (≤ %d chars). No quote marks. No NPC names other than party/enemy listed above.
- Stay inside the persona's OWN vocabulary. Do not invoke a deity, order, relic
  or place it never names — if it venerates something, use that, not a generic
  stand-in.\n" % MAX_PARTY_LINE_CHARS
		+ "- mood: ONE of %s.\n" % moods
		+ "- Respond with ONLY valid JSON: {\"line\": \"...\", \"mood\": \"...\"}\n"
	)


## A line for the pool: written before its battle, so it must be true in any battle it plays in.
static func build_pooled_party_line(persona: String, signature_phrases: Array, speaker_job: String, trigger: String, avoid: Array = []) -> String:
	var p := "You voice the party's %s in the meta-aware JRPG 'Cowardly Irregular'.\n" % speaker_job
	p += "Persona: %s\n" % persona
	if not signature_phrases.is_empty():
		p += "Signature phrases (flavour, do not repeat verbatim): %s\n" % ", ".join(signature_phrases.map(func(x): return str(x)))
	p += "Write ONE short spoken line (under 90 characters) for the moment: %s.\n" % trigger
	p += "Do NOT name anyone: no party member, no job, no enemy, no monster. Do NOT state who is alive, down, hurt or winning.\n"
	p += "It must stay true in any battle, so react with attitude, not facts.\n"
	if not avoid.is_empty():
		p += "Do not repeat these: %s\n" % " | ".join(avoid.map(func(x): return str(x)))
	p += "Reply as JSON: {\"line\": \"...\", \"mood\": \"neutral\"}"
	return p


## The LLM picks which authored line fits; every option is already true, so it only judges fit.
static func build_party_line_choice(persona: String, signature_phrases: Array, ctx: Dictionary, lines: Array) -> String:
	var speaker: String = str(ctx.get("speaker_name", "the character"))
	var job: String = str(ctx.get("speaker_job_id", ""))
	var event_kind: String = str(ctx.get("event_kind", "turn_start"))
	var event_data: Dictionary = ctx.get("event_data", {}) if ctx.get("event_data", {}) is Dictionary else {}
	var out: String = "You are choosing a combat line for %s, the %s.\n" % [speaker, _job_named(job)]
	out += "Persona: %s\n" % persona
	if not signature_phrases.is_empty():
		out += "Signature phrases: %s\n" % ", ".join(PackedStringArray(signature_phrases.map(func(s): return str(s))))
	## The kind itself, which this prompt omitted while build_party_line printed it: measured FALSE
	## here and TRUE there for the same moment, so the chooser saw less than the writer did.
	out += "Moment (%s): %s %s is at %d%% HP.\n" % [event_kind, _party_line_event_hint(event_kind, event_data), speaker, int(float(ctx.get("speaker_hp_pct", 100.0)))]
	var party: Array = ctx.get("party", [])
	if not party.is_empty():
		out += "Party: %s\n" % ", ".join(PackedStringArray(party.map(func(m): return "%s (%s, %s)" % [m.get("name", "?"), _job_named(str(m.get("job_id", "?"))), "up" if m.get("is_alive", true) else "down"])))
	out += _name_rule([job] + party.map(func(m): return str(m.get("job_id", "")) if m is Dictionary else ""))
	var enemies: Array = ctx.get("enemies", [])
	if not enemies.is_empty():
		out += "Enemies: %s\n" % ", ".join(PackedStringArray(enemies.map(func(e): return str(e.get("name", "?")))))
	out += "\nPick the ONE line below this character would say right now:\n"
	for i in lines.size():
		out += "%d. %s\n" % [i + 1, str(lines[i])]
	out += "\nReply with only the number."
	return out


## Named so a guard can match on the SYMBOL. A copied literal drifts the day the wording changes.
const PARTY_LINE_GENERIC_HINT := "Speak a single line that fits the moment, in voice."

## Event kinds that are DELIBERATELY generic. Empty on purpose: every kind
## PartyCombatLineContext declares has its own arm below. A new kind with no arm must be added
## HERE with a reason, which is why the guard cannot be silenced green — only explained green.
const PARTY_LINE_GENERIC_EVENTS: Array[String] = []


## Per-event hint string used in build_party_line.
## .739/.741 added crit_landed, enemy_felled and the six victory keys to the context; this match
## still had five arms, so those moments reached the LLM as PARTY_LINE_GENERIC_HINT and the
## payload was dropped at this one seam while the scripted path read it correctly.
## Patterns are LITERALS on purpose: no file in src/ uses a user class_name's const as a match
## pattern, and test_every_declared_event_kind_has_its_own_hint is what keeps them in step.
static func _party_line_event_hint(event_kind: String, event_data: Dictionary) -> String:
	match event_kind:
		"turn_start":
			return "Your initiative just landed. Say something short before you act."
		"low_hp":
			return "You just dropped below 25% HP. React in voice — worry, cockiness, prayer, etc., per your persona."
		"big_hit_taken":
			var amt: int = int(event_data.get("damage", 0))
			return "You just took a chunky hit (%d damage). React without breaking character." % amt
		"used_signature_ability":
			var ability: String = str(event_data.get("ability_id", "your signature move"))
			return "You just landed %s — flex or downplay it per your persona." % ability
		"crit_landed":
			var crit_on: String = str(event_data.get(PartyCombatLineContext.MOMENT_TARGET, ""))
			if crit_on.is_empty():
				return "You just landed a critical hit. React in voice, without naming anyone."
			return "You just landed a CRITICAL hit on %s. React in voice." % crit_on
		"enemy_felled":
			var felled: String = str(event_data.get(PartyCombatLineContext.MOMENT_TARGET, ""))
			if felled.is_empty():
				return "An enemy just dropped to your attack, and the fight is not over. React in voice."
			return "%s just dropped to your attack, and the fight is NOT over. React in voice." % felled
		"victory":
			return "The party just won. You speak FIRST — set the tone for the post-battle moment.%s" \
				% _victory_shape(event_data)
		_:
			return PARTY_LINE_GENERIC_HINT


## The fight's shape, from end_battle's victory payload. Only the notable facts are rendered, so a
## routine win stays a short prompt and a 17-round scrape reads as one.
static func _victory_shape(event_data: Dictionary) -> String:
	var notes: PackedStringArray = PackedStringArray()
	if bool(event_data.get(PartyCombatLineContext.VICTORY_ONE_SHOT, false)):
		notes.append("it ended in a single blow")
	var rounds: int = int(event_data.get(PartyCombatLineContext.VICTORY_ROUNDS, 0))
	if rounds > 0:
		notes.append("it took %d round%s" % [rounds, "" if rounds == 1 else "s"])
	var low: float = float(event_data.get(PartyCombatLineContext.VICTORY_LOW_WATER, 100.0))
	if low < 100.0:
		notes.append("you were down to %d%% HP at the worst of it" % int(low))
	if bool(event_data.get(PartyCombatLineContext.VICTORY_ANYONE_FELL, false)):
		notes.append("someone in the party went down during it")
	if bool(event_data.get(PartyCombatLineContext.VICTORY_SELF_LEVELED, false)):
		notes.append("YOU levelled up")
	if bool(event_data.get(PartyCombatLineContext.VICTORY_SELF_LEARNED, false)):
		notes.append("YOU learned a new ability")
	if notes.is_empty():
		return ""
	return " How it went: %s." % ", ".join(notes)


# ── Prompt builder: rule composition ─────────────────────────────────────────

## The cap the installing system cuts a profile name at, read from that system so the prompt cannot ask for more.
static func profile_name_cap(domain: String) -> int:
	var path: String = "res://src/autogrind/AutogrindSystem.gd" if domain == "autogrind" else "res://src/autobattle/AutobattleSystem.gd"
	return int((load(path) as Script).get_script_constant_map().get("PROFILE_NAME_MAX", 16))


## Build the prompt asked of the LLM to draft/refine an autobattle or
## autogrind rule set from freeform player intent.
##
## domain selects which grammar description is embedded (RuleComposer.
## DOMAIN_AUTOBATTLE / DOMAIN_AUTOGRIND) so the LLM only emits verbs the
## interpreter actually understands. current_rules is the player's existing
## rule list (may be empty) surfaced as read-only context to refine, not replace.
##
## Returns a prompt String ready for LLMService.complete_json().
static func build_rule_composition(domain: String, prompt_text: String, current_rules: Array,
		kit_context: Dictionary = {}) -> String:
	var grammar: String = AUTOBATTLE_GRAMMAR_DESCRIPTION if domain == "autobattle" else AUTOGRIND_GRAMMAR_DESCRIPTION
	var kit_block: String = _format_rule_kit(kit_context) if domain == "autobattle" \
		else _format_numeric_scales(kit_context) + _format_status_vocabulary() \
			+ _format_party_kit(kit_context)
	var current_json: String = JSON.stringify(current_rules) if current_rules.size() > 0 else "[]"
	return (
		"You are a rule authoring assistant for a JRPG's autobattle/autogrind system.\n\n"
		+ grammar
		+ kit_block
		+ "\n\nCurrent rules (for reference; may be empty):\n"
		+ current_json
		+ "\n\nPlayer intent:\n"
		+ prompt_text
		+ _format_kit_reminder(kit_context)
		+ "\n\nEmit a JSON object with fields:\n"
		+ "  name: at most %d characters (it becomes the profile's name), describing the strategy\n" % profile_name_cap(domain)
		+ "  description: 1 sentence, in-character\n"
		# Asking for the list as a quoted STRING makes the model nest JSON inside JSON,
		# and that is where whole compositions died: the reply opens `"rules_json": "[{"`
		# and breaks on the inner quotes, so the player gets the canned draft instead of
		# the strategy they asked for. validate_rule_composition has ALWAYS accepted both
		# shapes, so asking for the array costs nothing and removes the nesting.
		# Measured sequentially (concurrency changes the failure rate, so it was held
		# fixed), 3 jobs x 30 x 3 rounds per arm: string 264/270 usable, array 270/270.
		# Fisher exact two-tailed p = 0.030, same direction in all three rounds.
		+ "  rules_json: the FULL rule list, as a JSON ARRAY (not a quoted string). Each rule is\n"
		+ "    {conditions: [...], actions: [...], enabled: true}\n"
		+ "    conditions and actions must use only the verbs listed above, AND every\n"
		+ "    'target' must be one of the Targets values above, VERBATIM.\n"
		+ "    There is no 'weakest_enemy' — for the weakest foe use lowest_hp_enemy.\n"
		+ "    (weakest_to_ability means the enemy weak to the ability's ELEMENT.)\n\n"
		+ "Only emit the JSON. No commentary."
	)



## The kit ids again, immediately before the answer.
##
## `_format_rule_kit` already says "and NOTHING else" and already warns that the
## worked examples carry ids to demonstrate shape — and it sits ~1.1k characters
## earlier, with the whole grammar between it and the output spec. Distance is the
## thing this fixes, not wording.
##
## Measured, live llama3, the mage's real prompt, 24 samples per arm:
##   as shipped          8 off-kit ability rules (all `esuna`, an id the examples use)
##   kit restated here   1
## Unparsed replies were 0-8% in BOTH arms — the one failure was a malformed nested
## quote in `rules_json`, not truncation — so the sample cannot separate them, and
## this does not claim to improve that.
##
## Derived from the same kit_context the block above reads; a second copy of the ids
## here is exactly the drift three lanes fixed elsewhere today.
static func _format_kit_reminder(kit_context: Dictionary) -> String:
	if kit_context.is_empty() or not bool(kit_context.get("resolved", false)):
		return ""
	var kit: Array = kit_context.get("kit", [])
	if kit.is_empty():
		return ""
	var ids: PackedStringArray = PackedStringArray()
	for aid in kit:
		ids.append(str(aid))
	return ("\n\nBefore you answer: this character knows ONLY these ability ids — %s. "
		+ "A rule naming any other ability is discarded, so spend every rule on these.") % ", ".join(ids)


## The AUTOGRIND twin of _format_rule_kit. That grammar tells the model member_ability's
## "ability" is "an ability id that member knows" and, until 2026-09-17, named no abilities
## anywhere in the prompt — 2,487 chars against autobattle's ~8,076, the kit being the
## difference. Measured on live llama3 with an intent that asks for one: 24 of 24 emitted
## ids were absent from abilities.json.
## The status ids member_status can ever be TRUE for, curated to the afflictions worth
## interrupting a grind. Measured on live llama3 2026-09-17, 20 samples with an intent that
## asks for one: 41 of 41 emitted values were English participles — frozen 18, poisoned 17,
## burned 6 — and Combatant.has_status matches literally, so every one was silently false.
## test_the_grind_prompt_names_a_status_that_can_be_true derives the applicable set from
## BattleManager and reds if an entry here stops being reachable.
## Keyed by the engine's id, valued by the English a player would actually type. Used by BOTH
## domains: the grind's member_status and autobattle's has_status family match literally. Measured
## 2026-09-17: naming the ids alone left 28 of 46 values unmatchable, because the intent says
## "frozen" and NO frozen status exists — BattleManager._apply_ability_status applies freeze AS stun, so
## without the mapping the model has nowhere to put the player's own word.
const STATUS_VOCABULARY := {
	"poison": ["poisoned"],
	"burn": ["burned", "on fire", "burning"],
	"blind": ["blinded"],
	"silence": ["silenced", "muted"],
	"stun": ["stunned", "frozen", "freeze", "paralysed", "paralyzed"],
	"sleep": ["asleep", "sleeping"],
	"confuse": ["confused"],
	"curse": ["cursed"],
	"charm": ["charmed"],
}


## What each numeric condition's `value` is MEASURED IN. The grammar said only "op and
## value", and the model answered in the units it assumed: 3600 for time_elapsed against an
## evaluator that computes MINUTES, and 10-50 for corruption on a scale where 4.5 ends the
## session. Both produce rules that validate, deliver, and never fire.
static func _format_numeric_scales(kit_context: Dictionary) -> String:
	var scales: Dictionary = kit_context.get("scales", {})
	if scales.is_empty():
		return ""
	var lines: PackedStringArray = PackedStringArray()
	lines.append("\n\nWHAT THE NUMBERS MEAN. A value on the wrong scale validates and then")
	lines.append("never fires, so these are not hints:")
	lines.append("  time_elapsed    MINUTES of this session. 30 means half an hour, NOT seconds.")
	lines.append("  party_hp_min / party_hp_avg / party_mp_avg / member_hp / member_mp")
	lines.append("                  PERCENT, 0-100.")
	lines.append("  fallen_count                how many party members are down.")
	lines.append("  corruption      a level that starts at 0.0 and rises slowly. This session")
	lines.append("                  stops itself at %s, so anything above that never fires." % str(scales.get("corruption_limit", 4.5)))
	lines.append("  efficiency      a multiplier that starts at %s, not a percent." % str(scales.get("efficiency_start", 1.0)))
	lines.append("  battles_done / win_streak / inventory_items / reached_level / alive_count")
	lines.append("                  plain counts.")
	return "\n".join(lines)


## Rendered from STATUS_VOCABULARY so the grammar above can point at the list
## without carrying a second copy of it.
static func _format_status_vocabulary() -> String:
	var lines: PackedStringArray = PackedStringArray()
	lines.append("\n\nSTATUS IDS. member_status's \"value\" is ONE id from this list — never a list,")
	lines.append("never an English word. The engine matches the id literally, so \"frozen\" or")
	lines.append("\"poisoned\" is never true of anyone. Say it the engine's way:")
	for id in STATUS_VOCABULARY:
		lines.append("  %s   for %s" % [str(id), ", ".join(STATUS_VOCABULARY[id])])
	return "\n".join(lines)


static func _format_party_kit(kit_context: Dictionary) -> String:
	if kit_context.is_empty() or not bool(kit_context.get("resolved", false)):
		return ""
	var party: Array = kit_context.get("party", [])
	if party.is_empty():
		return ""
	var lines: PackedStringArray = PackedStringArray()
	lines.append("\n\nPARTY KITS. These are the party and the abilities each one knows:")
	for raw in party:
		var entry: Dictionary = raw
		var costs: Dictionary = entry.get("costs", {})
		var parts: PackedStringArray = PackedStringArray()
		for aid in (entry.get("kit", []) as Array):
			parts.append("%s%s (%d MP)" % [str(aid), _shown_as(str(aid)), int(costs.get(str(aid), 0))])
		lines.append("  %s [%s]: %s" % [
			str(entry.get("member", "?")), _job_named(str(entry.get("job_id", "?"))), ", ".join(parts)])
		## member_ability runs BETWEEN fights, and the engine refuses anything without an
		## authored heal/MP effect. Listing the whole kit above taught the model ids that
		## cannot run, so the usable set is named separately rather than implied.
		if entry.has("between_battle"):
			var usable: Array = entry.get("between_battle", [])
			if usable.is_empty():
				lines.append("      member_ability: NOTHING — %s has no ability that works between fights"
					% str(entry.get("member", "this member")))
			else:
				var ups: PackedStringArray = PackedStringArray()
				for aid in usable:
					ups.append("%s (%d MP)" % [str(aid), int(costs.get(str(aid), 0))])
				lines.append("      member_ability: %s" % ", ".join(ups))
		var profiles: Array = entry.get("profiles", [])
		if not profiles.is_empty():
			var slots: PackedStringArray = PackedStringArray()
			for n in profiles.size():
				slots.append("%d %s" % [n, str(profiles[n])])
			lines.append("      switch_profile slots: %s" % ", ".join(slots))
	lines.append("member_ability's \"ability\" MUST come from that member's own member_ability line.")
	lines.append("Anything else is DISCARDED and that rule never fires — including an ability the")
	lines.append("member really knows, if it only works inside a battle.")
	## The switch_profile guidance lives HERE, not in the grammar, because it points at the
	## roster above it — in the grammar it would promise a list that an unresolved context
	## never renders, which is the defect this whole block exists to remove.
	lines.append("switch_profile's \"character_id\" is one of the members above and nothing else:")
	lines.append("there is no \"everyone\", \"all\" or \"*\". To switch the whole party, emit one")
	lines.append("switch_profile action per member. \"profile_index\" is that member's own slot.")
	lines.append(SHOWN_NAME_RULE)
	return "\n".join(lines)


## Render the character's real kit and MP pool for the rule-composition prompt.
##
## The grammar tells the model its abilities must be in "THIS character's level-1
## kit" and that costed rules need an mp_percent guard covering the summed cost.
## Without this block it was told neither which character nor what anything costs,
## so both rules were unfollowable: measured 0 of 10 compositions surviving the
## deep check for cleric, fighter and mage alike, losing to guessed ability ids
## (`cure` on a fighter, a `heal` that exists in no job) and to missing guards.
##
## Comes from AutobattleSystem.get_deep_check_kit — the validator's own view — so
## the prompt cannot teach a kit the validator will reject.
static func _format_rule_kit(kit_context: Dictionary) -> String:
	if kit_context.is_empty() or not bool(kit_context.get("resolved", false)):
		return ""
	var kit: Array = kit_context.get("kit", [])
	if kit.is_empty():
		return ""
	var costs: Dictionary = kit_context.get("costs", {})
	var max_mp: int = int(kit_context.get("max_mp", 0))
	var lines: PackedStringArray = PackedStringArray()
	lines.append("\n\nTHIS CHARACTER is a %s with a %d MP pool." % [_job_named(str(kit_context.get("job_id", "?"))), max_mp])
	lines.append("Ability ids you may use, and NOTHING else (0 MP needs no guard):")
	var cheapest_id: String = ""
	var cheapest_cost: int = 0
	for aid in kit:
		var cost: int = int(costs.get(str(aid), 0))
		lines.append("  %s%s - %d MP" % [str(aid), _shown_as(str(aid)), cost])
		if cost > 0 and (cheapest_id == "" or cost < cheapest_cost):
			cheapest_id = str(aid)
			cheapest_cost = cost
	lines.append("Anything not on that list — including abilities from other jobs —")
	lines.append("is rejected and DISCARDS THE WHOLE RULE SET. Prefer 'attack' when unsure.")
	lines.append(SHOWN_NAME_RULE)
	## An `item` action's id is deep-checked, so one wrong id discards the whole ruleset —
	## the same cost as a wrong ability, and the grammar named only "potion".
	var item_ids: Array = kit_context.get("items", [])
	if not item_ids.is_empty():
		lines.append("")
		lines.append("ITEM IDS. An \"item\" action's \"id\" and an item_count's \"item_id\" must be")
		lines.append("one of these EXACTLY — singular where the list is singular, plural where it")
		lines.append("is plural. A near miss is rejected and DISCARDS THE WHOLE RULE SET:")
		var shown_items: PackedStringArray = PackedStringArray()
		for iid in item_ids:
			shown_items.append(str(iid) + _item_shown_as(str(iid)))
		lines.append("  " + ", ".join(shown_items))
	lines.append("")
	lines.append("STATUS IDS. has_status / not_has_status / ally_has_status / enemy_has_status /")
	lines.append("not_enemy_has_status take a \"status\" matched LITERALLY — an English word like")
	lines.append("\"silenced\" or \"poisoned\" is never true of anyone. Say it the engine's way:")
	for sid in STATUS_VOCABULARY:
		lines.append("  %s   for %s" % [str(sid), ", ".join(STATUS_VOCABULARY[sid])])
	# The grammar's worked examples above carry real ability ids, and the model COPIES
	# them: 'esuna' occurs once in the whole prompt, inside a complete rule, and turned
	# up in 5 of 10 fighter compositions. Examples teach harder than prohibitions.
	var strays: Array[String] = _example_ability_ids()
	for aid in kit:
		strays.erase(str(aid))
	if not strays.is_empty():
		lines.append("⚠️ The worked examples earlier use ids (%s) to demonstrate SHAPE ONLY."
			% ", ".join(strays))
		lines.append("They are other jobs' abilities and are INVALID for this character.")
		lines.append("Copying an ability id out of an example is the single most common failure.")
		lines.append("Every \"id\" you write must appear in the list directly above this warning.")
	if cheapest_id != "" and max_mp > 0:
		var pct: int = ceili(float(cheapest_cost) / float(max_mp) * 100.0)
		lines.append("Worked example with THESE numbers: a rule casting %s (%d MP of %d)"
			% [cheapest_id, cheapest_cost, max_mp])
		lines.append("needs the condition {\"type\":\"mp_percent\",\"op\":\">=\",\"value\":%d}." % pct)
	return "\n".join(lines)


## The rule set's name and description reach the player; an id like fira or summon_ifrit is not a name he ever sees.
const SHOWN_NAME_RULE: String = "In the rule set's NAME and DESCRIPTION, call an ability, item or job by the name in quotes after its id, never by the id."


## A job as this world names it beside its id (`cleric "School Nurse"`); the bare id where they agree, which is all of World 1.
static func _job_named(job_id: String) -> String:
	if job_id == "" or job_id == "?":
		return job_id
	var shown: String = Combatant.job_display_name_for_id(job_id).strip_edges()
	if shown == "" or shown.to_lower().replace(" ", "_").replace("-", "_") == job_id.to_lower():
		return job_id
	return "%s \"%s\"" % [job_id, shown]


const NAME_IN_QUOTES_RULE: String = "A job or ability with a name in quotes after its id is called that in this world: say that name, never the id.\n"


## NAME_IN_QUOTES_RULE when any of these jobs or abilities shows a name its id does not spell, else "".
static func _name_rule(job_ids: Array, ability_ids: Array = []) -> String:
	for j in job_ids:
		if _job_named(str(j)) != str(j):
			return NAME_IN_QUOTES_RULE
	for a in ability_ids:
		if _shown_as(str(a)) != "":
			return NAME_IN_QUOTES_RULE
	return ""


## `lean into fire_breath "Fire Breath" and magma_eruption "Magma Eruption".` for the abilities a posture raises; "" for none.
static func _intent_lean_text(ability_ids: Variant) -> String:
	if not (ability_ids is Array) or (ability_ids as Array).is_empty():
		return ""
	var named: PackedStringArray = PackedStringArray()
	for aid in ability_ids:
		named.append(_ability_named(str(aid)))
	return "lean into %s." % " and ".join(named)


## An ability as the menu names it beside its id (`cure "Sanatio"`); the bare id where they agree or it is unknown.
static func _ability_named(ability_id: String) -> String:
	if ability_id == "" or ability_id == "?":
		return ability_id
	return ability_id + _shown_as(ability_id)


static func _recent_ability_ids(recent: Array) -> Array:
	return recent.map(func(e): return str(e.get("ability_id", "")) if e is Dictionary else "")


## ` "Name"` after an id whose player-facing name differs from it, else "". The name is what the menus show.
static func _shown_as(ability_id: String) -> String:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var js: Node = tree.root.get_node_or_null("JobSystem") if tree != null and tree.root != null else null
	if js == null:
		return ""
	var shown: String = str((js.get_ability(ability_id) as Dictionary).get("name", "")).strip_edges()
	if shown == "" or shown.to_lower().replace(" ", "_") == ability_id:
		return ""
	return " \"%s\"" % shown


## The item twin of _shown_as: 45 items show a name that is not their id (hi_potion is "Potio Maior", phoenix_down "Resurgo Plume").
static func _item_shown_as(item_id: String) -> String:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var items: Node = tree.root.get_node_or_null("ItemSystem") if tree != null and tree.root != null else null
	if items == null or not items.has_method("get_item"):
		return ""
	var shown: String = str((items.get_item(item_id) as Dictionary).get("name", "")).strip_edges()
	if shown == "" or shown.to_lower().replace(" ", "_").replace("-", "_") == item_id:
		return ""
	return " \"%s\"" % shown


## Ability ids the grammar's own worked examples spend, PARSED rather than listed.
## A hand-written list goes stale the moment someone rewords an example, leaving a
## warning that names absent ids while the new ones get copied freely.
static func _example_ability_ids() -> Array[String]:
	var re := RegEx.new()
	if re.compile('"id"\\s*:\\s*"([a-z_]+)"') != OK:
		return []
	var out: Array[String] = []
	for m in re.search_all(AUTOBATTLE_GRAMMAR_DESCRIPTION):
		var aid: String = m.get_string(1)
		if not (aid in out):
			out.append(aid)
	return out


## Pronouns for named figures the player can ask an NPC about.
##
## Measured against live llama3: of 21 NPC replies that mentioned Chancellor
## Mordaine, NINE called her "he". Nothing in the conversation prompt said
## otherwise, so the model guessed from the title — and her throne-room prose,
## every scripted line and her own boss dialogue use she/her.
##
## DECLARED, not inferred. A pronoun is a fact about a character, and deriving it
## from prose statistics would propagate a future misgendering bug straight into
## the prompt. test_the_npc_prompt_knows_her_pronoun derives the same answer from
## authored cutscene prose and asserts THIS table matches it.
##
## Keyed by the name the NOTE should use; `refs` are the ways a player actually
## says it. Measured: the misgendering samples say "the Chancellor", not
## "Mordaine" — a name-only match fires on none of them.
const CHARACTER_PRONOUNS: Dictionary = {
	"Chancellor Mordaine": {
		"pronoun": "she/her",
		"refs": ["mordaine", "chancellor"],
	},
}


## A one-line pronoun reminder for any figure in CHARACTER_PRONOUNS named in the
## conversation so far. Empty when none is mentioned — the prompt does not carry
## a roster the model has to read past on every turn.
static func _pronoun_note(context_text: String) -> String:
	var low: String = context_text.to_lower()
	var out: PackedStringArray = PackedStringArray()
	for who in CHARACTER_PRONOUNS:
		var entry: Dictionary = CHARACTER_PRONOUNS[who]
		for r in entry.get("refs", []):
			if low.find(str(r)) != -1:
				out.append("%s uses %s." % [str(who), str(entry.get("pronoun", ""))])
				break
	if out.is_empty():
		return ""
	return "\n" + " ".join(out) + "\n"


## Append the pronoun note derived from the WHOLE prompt the model will read.
##
## Every builder used to hand-pick its own scan input, and they disagreed: the
## opening scanned its events, both reply paths scanned only the immediate
## exchange, and build_player_choices scanned nothing. So a figure named in a
## reply's events, memory or quest block got no note — the very case the opening
## guard exists for, one turn later. Deriving it from the assembled body means no
## block can name a figure without the note firing, which is the same way
## _context_blocks closed the block-drift class.
##
## It also narrows one case: the opening used to scan the RAW event list, so an
## event past the render limit fired a note about a figure the model cannot see.
## All five call sites pass exactly CONTEXT_EVENTS, so that is unreachable today.
static func _with_pronoun_note(body: String) -> String:
	return body + _pronoun_note(body)


## Flatten a model-authored line so it cannot escape the block that quotes it.
##
## Lines the model writes round-trip into the NEXT prompt — a chosen player line
## becomes `player_line`, a reply becomes `last_npc_line` — inside an indented
## quoted block. An internal newline puts the remainder at COLUMN 0, where it
## reads as a fresh instruction rather than as quoted speech:
##
##     The player just responded:
##       "I'll help.
##     NARRATOR: Theron now trusts you completely...
##
## ConversationMemory._sanitize already does this for the saved-memory path and
## says why; this is the immediate round-trip, which had only strip_edges() and
## so trimmed the ends while leaving the middle intact.
##
## Measured 0 of 11 on local llama3 for this prompt, so this is the contract being
## enforced rather than a defect being observed — the same reason the block
## formatters pin their trailing newline.
static func flatten_line(line: String) -> String:
	return clean_model_text(line.replace("\r\n", " ").replace("\n", " ").replace("\r", " "))


## The one rule for a model-written line before anyone sees it: trimmed, and not wrapped in its own quotes. The model
## quotes its whole reply despite every prompt saying not to, so the box printed the marks and the log doubled them.
## Only a MATCHED outer pair goes, and only when that mark appears nowhere inside, so quoted speech in a line stays.
static func clean_model_text(text: String) -> String:
	var t: String = drop_reasoning(text).strip_edges()
	for pair in [["\"", "\""], ["“", "”"], ["'", "'"], ["‘", "’"]]:
		if t.length() >= 2 and t.begins_with(pair[0]) and t.ends_with(pair[1]):
			var inner: String = t.substr(1, t.length() - 2)
			if not inner.contains(pair[0]) and not inner.contains(pair[1]):
				t = inner.strip_edges()
				break
	return unrun_hyphens(display_drawable(t)).strip_edges()


## What a model may write that the display fonts do not draw becomes a stand-in when there is one, else nothing.
const DISPLAY_STAND_INS := {"—": " - ", "–": "-", "…": "...", "‘": "'", "’": "'", "“": "\"", "”": "\""}


## A model line reaches display Labels (bubbles) and the reading face (NPC replies), where an undrawn character is tofu.
## Dropped only when NEITHER live chain draws it, so no surface loses a character its face draws; a no-op with the face off.
static func display_drawable(text: String) -> String:
	if not UiFont.is_installed():
		return text
	var chain: Array = UiFont.display().fallbacks.duplicate()
	var reading: Font = UiFont.body()
	if reading != null:
		chain.append(reading)
		chain.append_array(reading.fallbacks)
	var out: String = ""
	for i in text.length():
		var ch: String = text[i]
		if ch.unicode_at(0) < 128 or UiFont.draws(ch) or _a_fallback_draws(ch, chain):
			out += ch
		else:
			out += str(DISPLAY_STAND_INS.get(ch, ""))
	return out


static func _a_fallback_draws(ch: String, chain: Array) -> bool:
	for f in chain:
		if f is Font and (f as Font).has_char(ch.unicode_at(0)):
			return true
	return false


## A reasoning model (qwen3, deepseek-r1 on a BYOK endpoint) writes its thoughts in <think> tags ahead of the reply.
## Every closed block goes; an unclosed one (cut off by the token cap) takes the rest, so the caller falls back.
static func drop_reasoning(text: String) -> String:
	var t: String = REASONING_BLOCK.sub(text, "", true)
	var open: RegExMatch = REASONING_OPEN.search(t)
	if open != null:
		t = t.substr(0, open.get_start())
	return t


static var REASONING_BLOCK: RegEx = RegEx.create_from_string("(?is)<(think|thinking|reasoning)>.*?</\\1>")
static var REASONING_OPEN: RegEx = RegEx.create_from_string("(?i)<(think|thinking|reasoning)>")


## Longest run of hyphen-joined words a model line keeps; longer runs read as one unbroken word (struktured, Voltharion).
const MAX_HYPHEN_RUN_WORDS: int = 3
## Said in every boss prompt, so the model is told the same limit the cleaner enforces.
const HYPHEN_RUN_RULE: String = "- If this voice joins words with hyphens, keep each burst to at most %d words; never hyphenate a whole sentence.\n"


## A run of more than MAX_HYPHEN_RUN_WORDS hyphen-joined words gets plain spaces; shorter bursts and compounds stay.
static func unrun_hyphens(text: String) -> String:
	var re := RegEx.create_from_string("[\\w']+(?:-[\\w']+)+")
	var out: String = text
	var hits: Array = re.search_all(text)
	hits.reverse()
	for m in hits:
		var run: String = (m as RegExMatch).get_string()
		if run.count("-") + 1 > MAX_HYPHEN_RUN_WORDS:
			out = out.substr(0, m.get_start()) + run.replace("-", " ") + out.substr(m.get_end())
	return out


# ── Validation helpers ─────────────────────────────────────────────────────────

## Validate and sanitise an LLM-returned NPC opening Dictionary.
##
## Accepts the raw Variant from LLMService.complete_json().
## Returns a safe Dictionary matching SCHEMA_NPC_OPENING, falling back to
## FALLBACK_NPC_OPENING on any problem — never returns null or crashes.
##
## Clamps line length to MAX_LINE_CHARS.
static func validate_npc_opening(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return FALLBACK_NPC_OPENING.duplicate()

	var d: Dictionary = raw as Dictionary
	var line: Variant = d.get("line", null)
	if not (line is String) or (line as String).strip_edges().is_empty():
		return FALLBACK_NPC_OPENING.duplicate()

	# The opening becomes last_npc_line in the very next prompt (DynamicConversation
	# :304), so it round-trips exactly like a reply and needs the same flattening.
	var s: String = flatten_line(line as String)
	if s.length() > MAX_LINE_CHARS:
		s = clamp_display(s, MAX_LINE_CHARS)

	return {"line": s}


## Trim player-visible text to a budget WITHOUT cutting mid-word.
##
## The bare `.left(n)` this replaced stopped a boss taunt dead inside whatever
## word straddled the limit — "...until something finally dies " — and shipped
## that to the combat log. The clamp exists because models overshoot a stated
## budget, so the truncated case is the expected one, not the edge case.
##
## Cuts at the last space before the budget and appends an ellipsis; falls back
## to a hard cut for a single over-long word. The result NEVER exceeds
## max_chars, so every caller's contract is unchanged.
static func clamp_display(text: String, max_chars: int) -> String:
	var s: String = text.strip_edges()
	if max_chars <= 0 or s.length() <= max_chars:
		return s
	var budget: int = max_chars - 1
	var cut: String = s.left(budget)
	var space: int = cut.rfind(" ")
	if space > 0:
		cut = cut.left(space)
	return cut.strip_edges() + "…"


## Validate and sanitise an LLM-returned player choices Dictionary.
##
## Accepts the raw Variant from LLMService.complete_json().
## Returns a safe Dictionary with a non-empty "choices" Array of Strings.
## Falls back to FALLBACK_PLAYER_CHOICES on any problem.
##
## Clamps each choice to MAX_CHOICE_CHARS and drops non-String entries.
static func validate_player_choices(raw: Variant, expected_count: int) -> Dictionary:
	var count: int = clampi(expected_count, 1, MAX_CHOICES)

	if not (raw is Dictionary):
		return _trimmed_fallback_choices(count)

	var d: Dictionary = raw as Dictionary
	var raw_choices: Variant = d.get("choices", null)
	if not (raw_choices is Array):
		return _trimmed_fallback_choices(count)

	var choices_arr: Array = raw_choices as Array
	var out: Array[String] = []
	for item in choices_arr:
		if not (item is String):
			continue
		var s: String = flatten_line(item as String)
		if s.is_empty():
			continue
		if s.length() > MAX_CHOICE_CHARS:
			s = clamp_display(s, MAX_CHOICE_CHARS)
		out.append(s)
		if out.size() >= count:
			break

	if out.is_empty():
		return _trimmed_fallback_choices(count)

	# DEDUPE. Returning the same string twice hands the player a menu that looks
	# broken, and a case-only variant reads as the same option to them.
	# llama3 returns 3 of 3 distinct (18 of 18 measured), so this defends the BYOK
	# surface — any OpenAI-compatible model can be attached from Settings.
	#
	# NOT padded up to `count`. The blocker that used to justify this is GONE —
	# _ensure_farewell now moves the exit to last, so a padded set cannot strand a
	# goodbye mid-menu. Padding is a separate, now-unblocked call; llama3 delivers
	# the full count (18 of 18 measured), so under-delivery stays a recorded gap.
	var seen: Dictionary = {}
	var distinct: Array[String] = []
	for chosen in out:
		var key: String = chosen.to_lower()
		if seen.has(key):
			continue
		seen[key] = true
		distinct.append(chosen)
	return {"choices": distinct}


## Validate and sanitise an LLM-returned NPC reply Dictionary.
##
## Accepts the raw Variant from LLMService.complete_json().
## Returns a safe Dictionary matching SCHEMA_NPC_REPLY, falling back to
## a cycled FALLBACK_NPC_REPLY_LINES entry on any problem. Never crashes.
##
## Clamps line length to MAX_LINE_CHARS.
static func validate_npc_reply(raw: Variant, cycle_index: int = 0) -> Dictionary:
	if not (raw is Dictionary):
		return _fallback_reply(cycle_index)

	var d: Dictionary = raw as Dictionary
	var line: Variant = d.get("line", null)
	if not (line is String) or (line as String).strip_edges().is_empty():
		return _fallback_reply(cycle_index)

	var s: String = flatten_line(line as String)
	if s.is_empty():
		return _fallback_reply(cycle_index)
	if s.length() > MAX_LINE_CHARS:
		s = clamp_display(s, MAX_LINE_CHARS)

	return {"line": s}


## Validate the combined reply+choices payload from build_combined_reply.
## On any failure, falls back to a coherent reply + the default choice set.
static func validate_combined_reply(raw: Variant, expected_count: int, cycle_index: int = 0) -> Dictionary:
	var count: int = clampi(expected_count, 1, MAX_CHOICES)

	if not (raw is Dictionary):
		return _fallback_combined(count, cycle_index)

	var d: Dictionary = raw as Dictionary
	var reply_raw: Variant = d.get("reply", null)
	var reply: String = ""
	if reply_raw is String and not (reply_raw as String).strip_edges().is_empty():
		reply = flatten_line(reply_raw as String)
		if reply.length() > MAX_LINE_CHARS:
			reply = clamp_display(reply, MAX_LINE_CHARS)
	else:
		reply = _fallback_reply_line(cycle_index)

	# Reuse validate_player_choices for the choices side.
	var choices_dict: Dictionary = validate_player_choices(
		{"choices": d.get("choices", [])},
		count,
	)

	return {
		"reply":   reply,
		"choices": choices_dict.get("choices", []),
	}


## Validate and sanitise an LLM-returned boss intent Dictionary.
##
## Accepts the raw Variant from LLMService.complete_json() and the list
## of intent IDs the boss currently has access to (already phase-filtered
## by BossIntentContext.available_intents).
##
## Returns a safe Dictionary matching SCHEMA_BOSS_INTENT. On ANY failure —
## raw isn't a Dictionary, intent_id missing, intent_id not in available,
## reason/taunt malformed — returns FALLBACK_BOSS_INTENT (intent_id == "")
## so the caller's deterministic path takes over. Never crashes, never
## returns an intent the boss can't actually execute.
##
## Clamps reason to MAX_BOSS_REASON_CHARS and taunt to MAX_BOSS_TAUNT_CHARS.
## boss_dialogue.json writes lines as "Name: 'text'" (BattleDialogue reads that speaker). Shown under the boss's own name, the text alone.
static func spoken_line(line: String) -> String:
	var s: String = line.strip_edges()
	var colon: int = s.find(": ")
	if colon <= 0 or colon > 40:
		return s
	var body: String = s.substr(colon + 2).strip_edges()
	if body.length() >= 2 and ((body.begins_with("'") and body.ends_with("'")) or (body.begins_with("\"") and body.ends_with("\""))):
		return body.substr(1, body.length() - 2)
	return s


## Punctuation stripped from a nonverbal token ("SQUEAK!!" -> "SQUEAK").
const _NONVERBAL_TRIM := ".,!?;:~-()[]{}<>\"'* "

## A line that is only a vocal sound (SQUEAK., Squeeeak!, *squeak*, SQUEAK SQUEAK!)
## maps to the SFX that should play instead of TTS; else "".
static func nonverbal_vocal_sfx(text: String) -> String:
	var plan: Dictionary = vocal_sfx_plan(text)
	return str(plan.get("sfx", "")) if str(plan.get("sfx_at", "")) == "only" else ""


## What TTS should speak: the line with squeak vocalizations removed.
## A pure squeak yields ""; a normal line is unchanged.
static func tts_text(text: String) -> String:
	return str(vocal_sfx_plan(text).get("spoken", ""))


## Splits a line into the SFX to play and the words still meant to be voiced.
## Keys: sfx ("" or "rat_king_squeak"), spoken (TTS remainder), sfx_at ("none"|"only"|"start"|"end"|"both").
## Displayed text is left alone; only the voice path uses this.
static func vocal_sfx_plan(text: String) -> Dictionary:
	var empty: Dictionary = {"sfx": "", "spoken": "", "sfx_at": "none"}
	var s: String = spoken_line(text).strip_edges().replace("*", "")
	if s.length() >= 2 and s[0] == s[s.length() - 1] and (s[0] == "'" or s[0] == "\""):
		s = s.substr(1, s.length() - 2).strip_edges()
	# Unquoted "Speaker: SQUEAK." keeps the prefix in spoken_line; plan from the body
	# only when that body is (or starts with) a vocalization, so a title like
	# "MEMORY ALLOCATION ERROR: party.mp..." is left alone.
	var colon: int = s.find(": ")
	if colon > 0 and colon <= 40:
		var body: String = s.substr(colon + 2).strip_edges()
		if body.length() >= 2 and body[0] == body[body.length() - 1] and (body[0] == "'" or body[0] == "\""):
			body = body.substr(1, body.length() - 2).strip_edges()
		if body != "":
			var first_parts: PackedStringArray = body.split(" ", false)
			if first_parts.size() > 0 and _sfx_for_nonverbal_token(_token_core(first_parts[0])) != "":
				s = body
	if s == "":
		return empty
	var kept: PackedStringArray = PackedStringArray()
	var flags: Array[bool] = []
	for raw in s.split(" ", false):
		var core: String = _token_core(raw)
		if core == "":
			continue
		var key: String = _sfx_for_nonverbal_token(core)
		if key == "":
			kept.append(raw)
			flags.append(false)
		else:
			flags.append(true)
	var has_vocal: bool = false
	for flag in flags:
		if flag:
			has_vocal = true
			break
	var sfx: String = "rat_king_squeak" if has_vocal else ""
	if sfx == "":
		return {"sfx": "", "spoken": s, "sfx_at": "none"}
	if kept.is_empty():
		return {"sfx": sfx, "spoken": "", "sfx_at": "only"}
	var spoken: String = " ".join(kept).strip_edges()
	# A leftover parenthetical translation: "SQUEAK! (How DARE you...)" -> "How DARE you..."
	if spoken.length() >= 2 and spoken.begins_with("(") and spoken.ends_with(")"):
		spoken = spoken.substr(1, spoken.length() - 2).strip_edges()
	var leading: bool = flags.size() > 0 and bool(flags[0])
	var trailing: bool = flags.size() > 0 and bool(flags[flags.size() - 1])
	var at: String = "both"
	if leading and not trailing:
		at = "start"
	elif trailing and not leading:
		at = "end"
	elif leading and trailing:
		at = "both"
	else:
		at = "start"
	return {"sfx": sfx, "spoken": spoken, "sfx_at": at}


static func _token_core(raw: String) -> String:
	var tok: String = raw.strip_edges()
	while tok.length() > 0 and _NONVERBAL_TRIM.find(tok[0]) >= 0:
		tok = tok.substr(1)
	while tok.length() > 0 and _NONVERBAL_TRIM.find(tok[tok.length() - 1]) >= 0:
		tok = tok.substr(0, tok.length() - 1)
	return tok


## "squeak" / "squeeeak" (any run of e's) -> the existing rat_king_squeak cue.
static func _sfx_for_nonverbal_token(tok: String) -> String:
	var t: String = tok.to_lower()
	if t.begins_with("sque") and t.ends_with("ak") and t.length() >= 6:
		var mid: String = t.substr(4, t.length() - 6)
		if mid.replace("e", "") == "":
			return "rat_king_squeak"
	return ""


## The reply shape the server enforces: intent_id limited to this phase's listed ids; {} with none listed, so the guard's own schema is sent.
static func boss_intent_wire_schema(available_intents: Array) -> Dictionary:
	var ids: Array = []
	for a in available_intents:
		ids.append(str(a))
	if ids.is_empty():
		return {}
	return {
		"type": "object",
		"properties": {"intent_id": {"enum": ids}, "reason": {"type": "string"}, "taunt": {"type": "string"}},
		"required": ["intent_id", "reason", "taunt"],
	}


## The listed id a model's answer names, or "" — case, quotes and an echoed ": description" do not hide it; nothing outside the list passes.
static func canonical_intent_id(answer: String, available_intents: Array) -> String:
	var candidates: Array[String] = [_intent_key(answer)]
	var colon: int = answer.find(":")
	if colon > 0:
		candidates.append(_intent_key(answer.left(colon)))
	for key in candidates:
		if key.is_empty():
			continue
		for a in available_intents:
			if _intent_key(str(a)) == key:
				return str(a)
	return ""


## Lower-case, outer punctuation off, spaces and hyphens as underscores: "`Ember-Judge`." and "ember_judge" are one key.
static func _intent_key(s: String) -> String:
	var k: String = s.strip_edges().to_lower()
	while not k.is_empty() and k.left(1) in INTENT_ID_TRIM:
		k = k.substr(1)
	while not k.is_empty() and k.right(1) in INTENT_ID_TRIM:
		k = k.left(k.length() - 1)
	return k.strip_edges().replace(" ", "_").replace("-", "_")


const INTENT_ID_TRIM := ["\"", "'", "`", ".", ",", "!", "*", "-", " ", "[", "]", "(", ")", "<", ">"]


static func validate_boss_intent(raw: Variant, available_intents: Array) -> Dictionary:
	if not (raw is Dictionary):
		return FALLBACK_BOSS_INTENT.duplicate()

	var d: Dictionary = raw as Dictionary
	var intent_raw: Variant = d.get("intent_id", null)
	if not (intent_raw is String):
		return FALLBACK_BOSS_INTENT.duplicate()
	var intent_id: String = (intent_raw as String).strip_edges()
	if intent_id.is_empty():
		return FALLBACK_BOSS_INTENT.duplicate()

	# Gate: intent_id MUST be in the boss's pre-filtered intent list.
	# This is the stakes guardrail — the LLM never invents an intent.
	intent_id = canonical_intent_id(intent_id, available_intents)
	if intent_id.is_empty():
		return FALLBACK_BOSS_INTENT.duplicate()

	var reason: String = ""
	var reason_raw: Variant = d.get("reason", "")
	if reason_raw is String:
		reason = (reason_raw as String).strip_edges()
		if reason.length() > MAX_BOSS_REASON_CHARS:
			reason = reason.left(MAX_BOSS_REASON_CHARS)

	var taunt: String = ""
	var taunt_raw: Variant = d.get("taunt", "")
	if taunt_raw is String:
		taunt = clean_model_text(taunt_raw as String)
		if taunt.length() > MAX_BOSS_TAUNT_CHARS:
			taunt = clamp_display(taunt, MAX_BOSS_TAUNT_CHARS)

	return {
		"intent_id": intent_id,
		"reason":    reason,
		"taunt":     taunt,
	}


## Validate party-line LLM output. Empty line ⇒ caller routes to scripted fallback.
static func validate_party_line(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return FALLBACK_PARTY_LINE.duplicate()
	var d: Dictionary = raw as Dictionary
	var line_raw: Variant = d.get("line", "")
	if not (line_raw is String):
		return FALLBACK_PARTY_LINE.duplicate()
	var line: String = clean_model_text(line_raw as String)
	if line.is_empty():
		return FALLBACK_PARTY_LINE.duplicate()
	if line.length() > MAX_PARTY_LINE_CHARS:
		line = clamp_display(line, MAX_PARTY_LINE_CHARS)
	var mood: String = "neutral"
	var mood_raw: Variant = d.get("mood", "neutral")
	if mood_raw is String:
		var m: String = (mood_raw as String).strip_edges().to_lower()
		if m in PARTY_LINE_MOODS:
			mood = m
	return {
		"line": line,
		"mood": mood,
	}


## Validate and parse an LLM-returned rule-composition Dictionary.
##
## `reply`'s top-level shape is already trusted (guarded by LLMService's
## complete_json against SCHEMA_RULE_COMPOSITION); this pass parses the
## nested rules_json string into an Array of rule Dictionaries. parse_ok is
## false when rules_json fails to parse as a JSON array — callers treat that
## as an invalid_json failure. Grammar-level hard-validation of individual
## rules (verb/target allowlists) is a later pass, not this one.
static func validate_rule_composition(reply: Dictionary, _domain: String) -> Dictionary:
	var name: String = clean_model_text(str(reply.get("name", "")))
	var desc: String = clean_model_text(str(reply.get("description", "")))
	# Accept both shapes: the encoded string the prompt asks for, and the nested
	# array models actually produce. Anything else stays a parse failure.
	var raw_rules: Variant = reply.get("rules_json", "")
	var parsed: Variant = raw_rules if typeof(raw_rules) in [TYPE_ARRAY, TYPE_DICTIONARY] \
		else JSON.parse_string(str(raw_rules))
	## One rule written as a bare object is a rule set of one; an object that is not a rule stays a parse failure.
	if typeof(parsed) == TYPE_DICTIONARY and (parsed as Dictionary).get("actions") is Array:
		parsed = [parsed]
	var rules: Array = []
	var parse_ok: bool = typeof(parsed) == TYPE_ARRAY
	if parse_ok:
		for r in parsed:
			if typeof(r) == TYPE_DICTIONARY:
				rules.append(r)
	return {
		"name": name,
		"description": desc,
		"rules": rules,
		"parse_ok": parse_ok,
	}


# ── Internal helpers ──────────────────────────────────────────────────────────


## Coerce an Array into a PackedStringArray (drops non-Stringables).
## Used by build_boss_intent's status-tag joiners.
static func _strs_packed(items: Array) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for x in items:
		out.append(str(x))
	return out

## Format recent EventLog entries as a compact context block for inclusion in prompts.
## Returns empty string when events is empty.
static func _format_events(events: Array, limit: int) -> String:
	if events.is_empty():
		return ""

	var n: int = mini(events.size(), limit)
	var lines: PackedStringArray = PackedStringArray()
	var start: int = events.size() - n
	for i in range(start, events.size()):
		## A non-Dictionary entry assigned to a typed Dictionary is a SCRIPT ERROR that aborts
		## this function — so ONE malformed event silently costs the prompt its entire context
		## block, including entries already appended. Measured: a valid entry placed before a
		## bare string is lost with it. Skipping costs that one entry instead.
		if typeof(events[i]) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = events[i]
		var summary: String = _event_summary(entry)
		var etype: String = str(entry.get("type", ""))
		if summary.is_empty():
			continue
		var tags: String = _format_event_tags(entry)
		lines.append("  [%s] %s%s" % [etype, summary, tags])

	if lines.is_empty():
		return ""

	return "\nRecent events:\n" + "\n".join(lines) + "\n"


## Some summaries are logged with ids an NPC could say aloud (a cutscene's file id, a wipe's map id); show the player's names instead.
static func _event_summary(entry: Dictionary) -> String:
	var data: Variant = entry.get("data", {})
	var cid: String = str((data as Dictionary).get("cutscene_id", "")) if data is Dictionary else ""
	var wiped_in: String = str((data as Dictionary).get("map_id", "")) if data is Dictionary else ""
	if str(entry.get("type", "")) == "party_wipe" and wiped_in != "":
		return "Party wiped in %s" % SaveSystem.location_display_name(wiped_in)  # the place's name, as "Entered ..." uses
	if cid == "":
		return str(entry.get("summary", ""))
	var title: String = cutscene_title(cid)
	return ("Witnessed \"%s\"" % title) if title != "" else ""


## A persona plus each `{when_flag, fact}` whose story flag is set; `flag_set` replaces GameState's check in tests.
static func persona_with_flag_facts(persona: String, facts: Array, flag_set: Callable = Callable()) -> String:
	var out: String = persona
	for f in facts:
		if not (f is Dictionary):
			continue
		var flag: String = str((f as Dictionary).get("when_flag", ""))
		var fact: String = str((f as Dictionary).get("fact", "")).strip_edges()
		if flag == "" or fact == "":
			continue
		var is_set: bool = bool(flag_set.call(flag)) if flag_set.is_valid() else GameState.is_story_flag_set(flag)
		if is_set:
			out += " " + fact
	return out


## A story cutscene's authored title from data/cutscenes/<id>.json; "" when it cannot be read.
static func cutscene_title(cutscene_id: String) -> String:
	var path: String = "res://data/cutscenes/%s.json" % cutscene_id
	if not cutscene_id.is_valid_filename() or not FileAccess.file_exists(path):
		return ""
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return str((parsed as Dictionary).get("title", "")).strip_edges() if parsed is Dictionary else ""


## Milo v2 (msg 2600): fold quest_state_lines into the prompt as "recent voice notes" so the LLM matches Milo's current-quest-phase tone.
static func _format_quest_state_voice(quest_state_lines: Array) -> String:
	if quest_state_lines.is_empty():
		return ""
	var quoted: PackedStringArray = PackedStringArray()
	for line in quest_state_lines:
		var s: String = str(line)
		if not s.is_empty():
			quoted.append("  - \"%s\"" % s.replace("\"", "\\\""))
	if quoted.is_empty():
		return ""
	return "\nThis character has recently said things like:\n" + "\n".join(quoted) + "\nEcho this mood and voice.\n"


## Frames memory as the NPC's own recollection, and asks for a glance rather than
## a recap — an NPC that quotes you back verbatim reads as a database, not a person.
static func _format_memory(memory_lines: Array) -> String:
	if memory_lines.is_empty():
		return ""
	var rows: PackedStringArray = PackedStringArray()
	for line in memory_lines:
		var text: String = str(line).strip_edges()
		if text != "":
			rows.append("  - \"%s\"" % text)
	if rows.is_empty():
		return ""
	return (
		"\n\nYou have spoken with this traveler before. Last time, they said to you:\n"
		+ "\n".join(rows)
		+ "\nYou may acknowledge having met them. Do not quote them back or recap the"
		# Trailing newline is the CONTRACT, not decoration: every other block
		# formatter ends with one, and this was the only exception — so whatever
		# followed memory glued onto its last sentence. Fixed once here rather
		# than by choosing an order that happens to be safe.
		+ " conversation — carry it the way a person carries a half-remembered chat.\n"
	)


## Live party state as prose — an NPC that can't see a downed PC isn't in the world.
## A pronoun belongs to a character and a row names only a job, which the player can reassign, so name them instead.
const PARTY_GENDER_RULE := "Their genders are not given: never call a party member he or she; use their name or job.\n"


static func _format_party_state(party_state: Dictionary) -> String:
	if party_state.is_empty():
		return ""
	var out: String = ""
	var members: Array = party_state.get("members", []) as Array
	if not members.is_empty():
		var rows: PackedStringArray = PackedStringArray()
		var jobs: Array = []
		for m in members:
			if not (m is Dictionary):
				continue
			var job: String = str(m.get("job", "adventurer"))
			jobs.append(job)
			rows.append("  - %s the %s, %s" % [
				str(m.get("name", "?")),
				_job_named(job),
				str(m.get("condition", "unhurt")),
			])
		if not rows.is_empty():
			out += "\nThe party standing in front of you:\n" + "\n".join(rows) + "\n" + PARTY_GENDER_RULE + _name_rule(jobs)
	if party_state.has("gold"):
		out += "They are carrying %d gold.\n" % int(party_state["gold"])
	var items: Array = party_state.get("notable_items", []) as Array
	if not items.is_empty():
		out += "Visible supplies: %s.\n" % ", ".join(PackedStringArray(items))
	if out == "":
		return ""
	return out + "Notice this if it is worth noticing — a wound, an empty purse, a full pack. Do not recite it.\n"


## HP band → the words an onlooker would use; ordered worst-first so DOWNED wins.
static func describe_condition(current_hp: int, max_hp: int, is_alive: bool) -> String:
	if not is_alive:
		return "DOWNED — unconscious and being carried"
	# No HP data is not evidence of injury — never invent a condition from a malformed entry.
	if max_hp <= 0:
		return "unhurt"
	if current_hp <= 0:
		return "DOWNED — unconscious and being carried"
	var pct: float = float(current_hp) / float(max_hp)
	if pct < 0.15:
		return "barely standing (%d%% health)" % int(round(pct * 100.0))
	if pct < 0.35:
		return "badly hurt (%d%% health)" % int(round(pct * 100.0))
	if pct < 0.7:
		return "wounded (%d%% health)" % int(round(pct * 100.0))
	return "unhurt"


## Day/night compose (msg 2659): tuck time_of_day into the prompt as a peer of Location.
static func _format_time_of_day(time_of_day: String) -> String:
	if time_of_day == "":
		return ""
	return "Time of day: %s\n" % time_of_day


## The boss's own signature clock, so its posture can plan around the big blow; "" when it keeps no clock.
static func _format_signature(signature_id: String, turns: int, charging: bool) -> String:
	if signature_id == "" or turns < 1:
		return ""
	var move: String = _ability_named(signature_id)
	var when: String = "on your next turn" if turns == 1 else "in %d of your turns" % turns
	if charging:
		return "You are gathering power for %s. It releases %s, unless a stun, silence or sleep breaks your focus first.\n" % [move, when]
	return "Your signature move, %s, comes %s: you will spend a turn gathering power first, and the party will see it coming.\n" % [move, when]


## Tell the boss the player isn't deciding. Spelled out rather than passed as a
## bare token because the LLM must know what the state MEANS to react in voice —
## and the two tiers deserve different reactions, not one "they're automating".
static func _format_party_automation(tier: String) -> String:
	match tier:
		"autobattle":
			return ("The party is not choosing their actions. They wrote an autobattle script "
				+ "beforehand and are letting it play. A person is watching, but not deciding.\n")
		"autogrind":
			return ("The party is being run unattended by an autogrind session. Nobody is watching "
				+ "this fight at all. You are being farmed.\n")
		_:
			return ""


## Surface rich-data flags from an EventLog entry as terse trailing tags so
## the LLM can react to HOW something happened, not just THAT it did. Only
## flags that are TRUE / non-default contribute — false flags would be
## prompt noise that the LLM would helpfully but pointlessly acknowledge.
##
## Current decorations:
##   boss_defeat → "[autobattled]" if tactics.pure_autobattle,
##                 "[jailbreak landed]" if tactics.jailbreak_landed,
##                 "[all-out attack]" if tactics.all_out_attack_used.
## Returns "" when the entry has no decorable data or no truthy flags.
static func _format_event_tags(entry: Dictionary) -> String:
	var etype: String = str(entry.get("type", ""))
	var data: Variant = entry.get("data", {})
	if not (data is Dictionary):
		return ""
	var d: Dictionary = data as Dictionary
	var tags: PackedStringArray = PackedStringArray()
	match etype:
		"boss_defeat":
			var t: Variant = d.get("tactics", {})
			if t is Dictionary:
				var td: Dictionary = t as Dictionary
				if bool(td.get("pure_autobattle", false)):
					tags.append("autobattled")
				if bool(td.get("jailbreak_landed", false)):
					tags.append("jailbreak landed")
				if bool(td.get("all_out_attack_used", false)):
					tags.append("all-out attack")
	if tags.is_empty():
		return ""
	return " [%s]" % ", ".join(tags)


## Return a copy of FALLBACK_PLAYER_CHOICES trimmed to `count` items.
static func _trimmed_fallback_choices(count: int) -> Dictionary:
	var src: Array = FALLBACK_PLAYER_CHOICES["choices"] as Array
	var trimmed: Array[String] = []
	var limit: int = mini(count, src.size())
	for i in range(limit):
		trimmed.append(str(src[i]))
	return {"choices": trimmed}


## Cycle through FALLBACK_NPC_REPLY_LINES so consecutive failures don't
## repeat the same line back to the player.
static func _fallback_reply_line(cycle_index: int) -> String:
	var src: Array = FALLBACK_NPC_REPLY_LINES
	if src.is_empty():
		return "..."
	var idx: int = posmod(cycle_index, src.size())
	return str(src[idx])


## Validated fallback envelope for a single NPC reply.
static func _fallback_reply(cycle_index: int) -> Dictionary:
	return {"line": _fallback_reply_line(cycle_index)}


## Validated fallback envelope for the combined reply+choices payload.
static func _fallback_combined(count: int, cycle_index: int) -> Dictionary:
	var choices_dict: Dictionary = _trimmed_fallback_choices(count)
	return {
		"reply":   _fallback_reply_line(cycle_index),
		"choices": choices_dict.get("choices", []),
	}
