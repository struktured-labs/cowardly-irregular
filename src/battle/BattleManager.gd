extends Node

## BattleManager - Singleton that orchestrates CTB (Conditional Turn-Based) combat
## All combatants select actions first, then actions execute based on computed turn order

signal battle_started()
signal battle_ended(victory: bool)
## A full-bank Advance is about to execute — the flourish + SFX moment (BattleScene, cowir-sfx).
signal full_bank_unleashed(combatant: Combatant, action_count: int)
## Fires next to the "The Glow" flag ratchet (drop with <10% base chance). Signal so autogrind can listen without plumbing drops through GameLoop.
signal rare_drop_found(item_id: String, base_chance: float)
signal selection_phase_started()
signal selection_turn_started(combatant: Combatant)
signal trust_interrupt_window_opened(combatant: Combatant, seconds: float)
signal trust_interrupt_window_closed(combatant: Combatant, interrupted: bool)
signal selection_turn_ended(combatant: Combatant)
signal execution_phase_started()
signal action_executing(combatant: Combatant, action: Dictionary)
signal action_executed(combatant: Combatant, action: Dictionary, targets: Array)
## Emitted when a phase_faces boss swaps face. The face dict rides along so consumers read
## sheet_id / music without a second lookup. BattleScene swaps the sprite; audio may hook it.
signal boss_face_changed(combatant: Combatant, face_name: String, face: Dictionary)
## Voice seam, party-convention mirror: voice_calibrant_<face>_<kind> derives from this the
## way voice_<job>_<trigger> derives from party_combat_line. Inert until a voice pack ships.
signal boss_combat_line(combatant: Combatant, line: String, voice_trigger: String)
signal round_started(round_num: int)
signal round_ended(round_num: int)
## #502 Muses: a Muse appeared (a Bard's petition answered, or a music cameo); the cameo banner and staging listen here.
signal muse_answered(muse_id: String, targets: Array)
## A Muse is coming: the scene brings her on at the song's next solo and calls muse_lands on its first beat.
signal muse_booked
signal damage_dealt(target: Combatant, amount: int, is_crit: bool, element: String, elemental_mod: float)
signal attack_missed(target: Combatant)
## A basic attack's strike `index` (0-based) of `count` is about to resolve; the scene times each strike's number to its own beat.
signal strike_starting(attacker: Combatant, index: int, count: int, weapon: String)
## A hit that never connected for a reason other than a miss. Banner is the sprite text: "IMMUNE" or "BLOCK".
signal hit_negated(target: Combatant, banner: String)
## A cast that could not pay (MP short, or past the AP floor). Its own channel: hit_negated also plays attack_miss.
signal cast_fizzled(caster: Combatant, banner: String)
## A harmful support roll (an ailment or a stat drop) failed on this target, so the miss is heard and logged, not silent.
signal status_resisted(target: Combatant, effect: String)
## A Steal's outcome, so the scene can show the take arcing back or a fizzle (the log line and the cue were the only tells).
signal steal_resolved(caster: Combatant, target: Combatant, success: bool)
## A party member took this item from `target`, by Steal or Mug; it is already in the bag.
signal item_stolen(caster: Combatant, target: Combatant, item_id: String)
signal healing_done(target: Combatant, amount: int)
## struktured 2026-09-07: MP gains and ability AP grants get their own popups (purple / red) — never healing_done's green.
signal mp_restored(target: Combatant, amount: int)
## MP a drain took from its target, so the victim shows the loss the caster's popup shows as a gain.
signal mp_drained(target: Combatant, amount: int)
signal ap_granted(target: Combatant, amount: int)
## True while a line that already has a speech bubble goes out on battle_log_message; the log strip leaves those out.
var log_line_is_speech := false
signal battle_log_message(message: String)
signal monster_summoned(monster_type: String, summoner: Combatant)
## Tick 409: meta_autobattle_editor_requested fires when the
## Scriptweaver create_autobattle_script ability lands. BattleScene
## listens to surface the editor overlay. Pairs with the existing
## meta_autobattle_editor_requested game_constant flag — flag is the
## durable signal for post-battle / mid-frame readers; this signal
## is the immediate hook for the BattleScene UI.
signal meta_autobattle_editor_requested(caster: Combatant)
## W6 non-HP win conditions report progress here (msg 3225). `kind` is the win_condition type, so a listener can score restraint differently from argument. Emitted on every CHANGE including regressions (current < previous) — a reset is the most audible moment in a withhold fight and both audio lanes asked for it.
signal win_condition_progress(kind: String, current: int, needed: int)
signal one_shot_achieved(rank: String, setup_turns: int)
signal autobattle_victory(multiplier: float, total_turns: int)
signal group_attack_executing(participants: Array, group_type: String, targets: Array, formation_id: String)
signal advance_trash_talk(combatant: Combatant, line: String)
## Tick 122: party combat dialogue lines (turn_start/low_hp/big_hit_taken
## /used_signature_ability/victory) want a quip-bubble surface so they
## read as actual character speech, not just battle-log text. Listener
## is BattleScene._on_party_combat_line which calls _spawn_quip_bubble.
signal party_combat_line(combatant: Combatant, line: String, voice_trigger: String)
## Wave E — Boss dialogue / jailbreak signals.
## boss_taunt: emitted when a boss intent picker produces a phase-transition
## taunt or when a jailbreak narration line is generated. BattleScene listens
## and pops a small bubble above the enemy sprite (non-blocking).
signal boss_taunt(boss: Combatant, line: String)
## A cadence boss's authored charge/break bark, sent just before its boss_taunt so the scene can voice it ahead of the bubble.
signal boss_cadence_bark(boss: Combatant, line: String)
## A cadence boss started or stopped charging its signature (edges only: a two-turn charge emits true once).
signal boss_charge_changed(boss: Combatant, charging: bool)
## A monster counter is about to resolve (started) and has resolved (finished): BattleScene lifts its numbers out of the attacker's swing and lands them on a beat of their own.
signal monster_counter_started(monster: Combatant, target: Combatant, ability_id: String)
signal monster_counter_finished(monster: Combatant, target: Combatant, ability_id: String)
## A stun/silence/sleep landing mid-charge broke the breath.
signal boss_charge_broken(boss: Combatant, status: String)
## boss_jailbreak_landed: emitted after a player directive trips a
## vulnerability and the consequence has been applied to the boss. The UI
## shows the diegetic '⚠ DIRECTIVE OVERRIDE ACCEPTED' banner.
signal boss_jailbreak_landed(boss: Combatant, vulnerability_id: String, consequence: Dictionary)
## boss_gloat_line: emitted once at battle end when a boss with a
## data/boss_dialogue.json section was involved — a personality-driven gloat.
## is_victory=true means the PARTY won (the boss concedes/gloats in defeat);
## is_victory=false means the boss WIPED the party (the boss gloats in triumph).
## The line is LLM-narrated when available, otherwise a scripted-pool fallback
## from BossDialogue.get_victory_line / get_defeat_line. NON-BLOCKING and EMITTED
## EXACTLY ONCE: the battle-end flow never awaits the LLM; the model's line is used
## if it lands within GLOAT_WAIT_SEC, else the scripted line speaks at the deadline
## and a late reply is dropped (the battle log only appends, so a second emit would
## print the boss twice). Turbo, with no results screen to read it on, ships the
## scripted line synchronously and asks no model.
signal boss_gloat_line(text: String, is_victory: bool)

enum BattleState {
	INACTIVE,
	STARTING,
	SELECTION_PHASE,      # All combatants selecting actions
	PLAYER_SELECTING,     # Current player is selecting
	ENEMY_SELECTING,      # Current enemy is selecting (AI)
	EXECUTION_PHASE,      # Executing actions in turn order
	PROCESSING_ACTION,    # Currently executing an action
	VICTORY,
	DEFEAT
}

var current_state: BattleState = BattleState.INACTIVE
var current_round: int = 0

## Volatility system (instantiated per battle)
var volatility: VolatilitySystem = null

## Battle participants
var player_party: Array[Combatant] = []
var enemy_party: Array[Combatant] = []
var all_combatants: Array[Combatant] = []

## Selection phase tracking
var selection_order: Array[Combatant] = []  # Order for action selection
var selection_index: int = 0
var current_combatant: Combatant = null
## Y-repeat is filling the party members who have not chosen yet. Enemies still select after them.
var _filling_repeat: bool = false

## Action queue for execution
var pending_actions: Array[Dictionary] = []  # All selected actions before execution
var execution_order: Array[Dictionary] = []  # Sorted by computed turn order

## Cinematic pacing (struktured 2026-07-17 "everyone swarms in 2-3 seconds"): BattleScene sets this during the action_executing dispatch when it plays a performance; the execution loop holds this long before the next action so spotlights serialize. 0 = base pacing (headless/tests/fast modes never touch it).
var presentation_hold: float = 0.0


## #763 (struktured: "the mage's fire attack kills the monster before it lands"): BattleScene sets this
## during the action_executing dispatch when it launches a projectile-style ability sequence (Fire and
## every other AbilityVFX "sequence" spell), to the sequence's impact time in battle seconds.
## _execute_ability awaits it BEFORE resolving the effect, so the HP drop, the death and the despawn all
## happen at the moment the bolt lands instead of on the cast frame. 0 = resolve immediately (headless,
## tests, turbo/console, non-projectile abilities). The timer runs on Engine.time_scale exactly like the
## VFX, so 1.5x / max speed stay in sync.
var impact_hold: float = 0.0
const IMPACT_HOLD_MAX := 3.0
var _ability_exec_depth: int = 0


func _take_impact_hold() -> float:
	var h: float = clampf(impact_hold, 0.0, IMPACT_HOLD_MAX)
	impact_hold = 0.0
	if turbo_mode or not is_inside_tree():
		return 0.0
	return h


func _consume_presentation_hold(base_delay: float) -> float:
	var hold: float = maxf(base_delay, presentation_hold)
	presentation_hold = 0.0
	return hold

## Previous round actions for repeat functionality (Y button)
var previous_round_actions: Dictionary = {}  # {combatant_id: Array[actions]}

## Battle configuration
var is_autobattle_enabled: bool = false  # Legacy global flag
## True only while selection_turn_started announces a turn autobattle plays in the same call; a go-back or a refused pick emits it too and needs the menu.
var opening_auto_turn: bool = false
var autobattle_script: Dictionary = {}  # Legacy script
var escape_allowed: bool = true
## A grind's safety stop tripped mid-battle: party turns retreat (one escape try per round, else heal the weakest, else Defer).
var autogrind_retreat: bool = false
var _retreat_escape_round: int = -1

## Tick 472: custom win_condition seam for the Spotlight Duels'
## non-HP minibosses. Set by GameLoop.start_solo_battle before
## start_battle fires. Empty {} = default "all enemies dead" HP-
## zero behavior. Shape: {"type": "survive_turns"|"status_
## threshold"|"flee_target", "value": int, "status": String}.
## Cleared in end_battle so subsequent normal battles use default.
var _win_condition: Dictionary = {}

## W6 arms (msg 3225). The two Calibrant finales are won by NOT fighting: Warden of Form wants restraint, Arbiter of Essence wants a case argued in order. Both track progress across actions rather than reading state at round end, so both need live counters.
## Consecutive clean rounds for "withhold_attack". Reset to 0 by any player strike, so the counter itself teaches the rule.
var _wc_withhold_rounds: int = 0
## Latched by the action observer when a player strikes; consumed at round end.
var _wc_struck_this_round: bool = false
## Index into the "arbiter_ladder" phases array — how much of the case is made.
var _wc_phase_index: int = 0

## Tempo Lens AP-echo charges remaining THIS ROUND (msg 3179). Re-armed each round from the holder's lens_ap_echo; unspent charges do not bank, so Tempo rewards acting rather than hoarding — which is the axis's own behaviour (20/25 support slots manipulating action economy).
var _lens_ap_echo_charges: int = 0
## Turbo mode - minimize delays between actions for fastest execution
var turbo_mode: bool = false
## Wall-clock wait for the LLM's gloat before the scripted line speaks instead; a results screen can close soon after.
const GLOAT_WAIT_SEC: float = 1.2
## True from the moment a model is asked for the gloat until it (or the scripted line) is emitted; BattleScene holds the results on it.
var boss_gloat_pending: bool = false
## Bumped by start_battle: a line awaited in one battle can tell it is no longer that battle's.
var battle_serial: int = 0
## Cancel tokens for this battle's LLM asks: live ones drop at end_battle, the rest when the next battle starts, so a finished fight frees the single queue.
var _llm_live_token: Dictionary = {"cancelled": false}
var _llm_battle_token: Dictionary = {"cancelled": false}

# wall-clock (not time_scale'd) so 32x battle speed can't distort the stall threshold
const _WD_STALL_MS: int = 10000
var _wd_last_progress_ms: int = 0
# battle-time budget spent since the last bump: each frame adds its wall ms × min(1, time_scale), so a 0.25x beat that ends
# (signature restore) mid-hold can't be judged by the NEW scale against wall ms accrued at the old one (Umbraxis false stall).
var _wd_scaled_ms: float = 0.0
var _wd_last_tick_ms: int = 0
# armed only inside start_battle..end_battle — tests poke states without the lifecycle
var _wd_armed: bool = false
# hard-off under gut_cmdln: a mid-suite recovery end_battles empty parties and poisons awaiting tests
var _wd_env_checked: bool = false
var _wd_disabled_for_tests: bool = false


func _wd_bump() -> void:
	_wd_last_progress_ms = Time.get_ticks_msec()
	_wd_scaled_ms = 0.0
	_wd_last_tick_ms = _wd_last_progress_ms


func _process(_delta: float) -> void:
	if not _wd_armed:
		return
	if not _wd_env_checked:
		_wd_env_checked = true
		for arg in OS.get_cmdline_args():
			if "gut_cmdln" in String(arg):
				_wd_disabled_for_tests = true
				break
	if _wd_disabled_for_tests:
		return
	# Queue #3 audit: ENEMY_SELECTING now watched alongside execution states.
	# Enemy AI selection is normally sub-second, but the LLM boss intent path
	# adds real awaits; a wedged network reply used to leave the battle
	# permanently on the same enemy. Player-selecting is deliberately NOT
	# watched — a thoughtful player can absolutely take >10s.
	var is_watched: bool = (current_state == BattleState.EXECUTION_PHASE
			or current_state == BattleState.PROCESSING_ACTION
			or current_state == BattleState.ENEMY_SELECTING)
	if not is_watched:
		_wd_last_progress_ms = 0
		_wd_scaled_ms = 0.0
		return
	var now: int = Time.get_ticks_msec()
	if _wd_last_progress_ms == 0:
		_wd_last_progress_ms = now
		_wd_last_tick_ms = now
		_wd_scaled_ms = 0.0
		return
	_wd_scaled_ms += float(now - _wd_last_tick_ms) * minf(1.0, maxf(Engine.time_scale, 0.001))
	_wd_last_tick_ms = now
	if _wd_scaled_ms < float(_WD_STALL_MS):
		return
	_wd_scaled_ms = 0.0
	var who: String = current_combatant.combatant_name if current_combatant else "?"
	push_error("BattleManager: %s stalled %dms at %s — watchdog recovering" % [
		BattleState.keys()[current_state], now - _wd_last_progress_ms, who])
	battle_log_message.emit("[color=orange]⚠ Battle stalled — auto-recovering...[/color]")
	_wd_last_progress_ms = now
	_wd_last_tick_ms = now
	if current_state == BattleState.ENEMY_SELECTING:
		_recover_enemy_selection_stall()
	else:
		_execute_next_action()


## Watchdog recovery for a wedged ENEMY_SELECTING turn. Queues a basic
## attack (enemies never defer per the AI convention at line ~1650) on
## the first alive player, then advances the selection order so the
## battle keeps moving. Safe no-op if current_combatant is gone / no
## alive players remain.
func _recover_enemy_selection_stall() -> void:
	var enemy: Combatant = current_combatant
	if enemy == null or not is_instance_valid(enemy) or not enemy.is_alive:
		_end_selection_turn()
		return
	var target: Combatant = null
	for pc in player_party:
		if pc != null and is_instance_valid(pc) and pc.is_alive:
			target = pc
			break
	if target == null:
		_end_selection_turn()
		return
	_queue_action({
		"type": "attack",
		"combatant": enemy,
		"target": target,
		"speed": _compute_action_speed(enemy, "attack"),
	})
	_end_selection_turn()

## Terrain modifiers for elemental damage
var _current_terrain: String = "plains"
var _terrain_modifiers: Dictionary = {"boost": [], "reduce": []}
const TERRAIN_MODIFIER_VALUE: float = 0.25  # +25% or -25% damage
## Steal/Mug gold scales with the target's max_hp, so this divisor is an ABSOLUTE magnitude in ×10-era HP. At the pre-×10 value of 50 a
## slime paid out up to 700 gold against its authored reward of 10. Since the spectrum curve the victim's HP is converted back to those
## units by its own x10_ratio(), so a level-58 boss's 190k HP is not read as 400 slimes.
const STEAL_GOLD_HP_DIVISOR: float = 500.0

## Rules per PC sent to the boss-intent prompt — 5 PCs, so this is a token budget.
const BOSS_INTENT_RULES_PER_PC: int = 4

## Tick 416 removed a dead `autobattle_toggled` signal from here, correctly — it was never
## emitted. ⛔ BUT THE REASON GIVEN WAS WRONG AND SENT READERS SOMEWHERE WORSE: it said "the live
## signal of the same name lives on AutobattleToggleUI where the toggle UI emits it".
## AutobattleToggleUI IS NEVER INSTANTIATED — 0 `.new()`, 0 `.tscn`, 0 `add_child` anywhere; the
## only trace is an unassigned `var _autobattle_toggle_ui` at BattleScene:227. It emits to nobody,
## so no toggle event has ever flowed through it.
## ✅ The LIVE per-character path is `AutobattleSystem.toggle_autobattle(character_id)`, called from
## MenuScene:1261 and AutobattleGridEditor:2006. Trace toggles there.

## One-shot tracking
## Tick 406: per-battle last ability cast by ANY combatant. Reads
## by the mimic_ability path so copy_last_ability has a real target
## to replay. Reset in start_battle alongside other per-battle state.
var _last_ability_cast_id: String = ""
var _last_ability_cast_caster: Combatant = null
## Mimic "copies the last ability used by a party member": the last cast by the player side only.
var _last_party_cast_id: String = ""
## Party casts this battle, caster -> {ability id -> uses}; Player Knowledge reads its target's.
var _ability_uses: Dictionary = {}
var _first_damage_round: int = -1    # Round when first damage was dealt to any enemy
var _first_damage_phase: int = -1    # Execution phase when first damage was dealt
var _execution_phase_count: int = 0  # Number of execution phases so far
var _one_shot_achieved: bool = false  # Whether all enemies died in same execution phase as first damage
## Round-start poison/burn/doom/eidolon kills happen before the next execution phase increments, so an unchanged phase counter is not "died on that swing."
var _casualty_outside_execution: bool = false
var _setup_turns_used: int = 0       # Turns before first damage (for rating)
var _all_enemies_initial_count: int = 0  # Total enemies at battle start

## Tracks bound `_on_combatant_died` Callables per combatant so we can
## disconnect them in _cleanup_battle. is_connected/disconnect with the
## *unbound* Callable always return false on a bound listener — without
## this map, every start_battle stacked another listener and KO callbacks
## fanned out N times after N battles.
var _died_callbacks: Dictionary = {}
var _doom_callbacks: Dictionary = {}
var _cadence_callbacks: Dictionary = {}
var _hp_callbacks: Dictionary = {}
## Lowest HP% any PC REACHED this battle. Final-frame state cannot see a dip that was healed back.
var _battle_low_water_pct: float = 100.0

## Autobattle reward tracking
var _full_autobattle: bool = true          # False if any player turn was manual
var _c3_nonbasic_used: bool = false        # Milo's thesis quest: any player ability/item this battle (execution-level, so advance-embedded use counts)
var _c3_clutch_crit: bool = false          # Milo's thesis quest: a player landed a crit while under 10% HP this battle
var _diamond_said: bool = false  # the formation's step-in is told once a fight
var _cover_mitigation: float = 0.0         # set by _maybe_cover_ally when a hit is redirected, consumed at damage time
var _autobattle_player_turns: int = 0      # Player turns handled by autobattle
var _manual_player_turns: int = 0          # Player turns handled manually

## Boss-gloat context tracking — deterministic facts about how the fight went,
## woven into the LLM gloat prompt (and harmless when LLM is off). Reset per
## battle alongside the autobattle counters.
var _jailbreak_landed_this_battle: bool = false  # A player directive tripped a vuln.
var _all_out_attack_this_battle: bool = false    # The party used a pooled group attack.

## Battle results (populated in end_battle before signal, cleared on next battle)
var _battle_results: Dictionary = {}  # {exp_per_char: int, bonuses: Array, char_results: Array}
## Visual autogrind records EXP and gold here but does not pay them — on_battle_victory is that battle's payer. One-shot; end_battle clears it.
var defer_victory_payout: bool = false
## Chained encounters: groups engaged so far in this chain, set by GameLoop per link. One-shot; end_battle clears it.
var chain_groups: int = 1
## Which battle of a chain this is and how many it has (0/0 = not a chain); set by GameLoop per link, read by BattleScene.
var chain_link: int = 0
var chain_total: int = 0
## Between chain links the party catches its breath: this much of max HP/MP on top of the ordinary post-battle rest.
const CHAIN_BREATHER_FRACTION: float = 0.25
## struktured 2026-10-31: EXP and gold +20% per extra group (cap 2x), drops +10% (cap 1.5x), under any over-level halving.
const CHAIN_REWARD_STEP: float = 0.20
const CHAIN_REWARD_CAP: float = 2.0
const CHAIN_DROP_STEP: float = 0.10
const CHAIN_DROP_CAP: float = 1.5


static func chain_reward_factor(groups: int) -> float:
	return minf(1.0 + CHAIN_REWARD_STEP * float(maxi(groups, 1) - 1), CHAIN_REWARD_CAP)


static func chain_drop_factor(groups: int) -> float:
	return minf(1.0 + CHAIN_DROP_STEP * float(maxi(groups, 1) - 1), CHAIN_DROP_CAP)

## Permanent injury tracking — party members who were KO'd during battle
var _ko_this_battle: Array[Combatant] = []
## Actors whose remaining queued / Advance actions were dropped when they fell this round.
## Cleared at the next round so a raise can take a NEW action; a mid-round raise cannot resume the old queue.
var _ko_dropped_actors: Array[Combatant] = []

## Adaptive AI - Action logging
var _battle_action_log: Array[Dictionary] = []  # Log every player action per battle
## Tick 416: removed dead `battle_actions_logged` signal — the
## autogrind path at GameLoop:4185 already calls
## _summarize_battle_actions() synchronously and feeds the result
## into AutogrindSystem.update_learned_patterns. The signal had no
## listeners, and emitting it from end_battle just computed the
## summary a second time per battle for no reader.

## ⛔ start_battle CLEARED FIELDS AND NEVER METAS, and the party's Combatants are REUSED objects
## (GameLoop holds them across every battle), so a per-battle meta outlived the fight that set it.
## The measured leak: a Summoner's `_summon_followup` holds `remaining_turns` and is removed only
## when it ticks to zero — end the battle with the eidolon still lingering, which is the ordinary way
## a summon fight ends, and it kept hitting in the NEXT encounter. Same class cowir-autogrind found on
## the grind's side of the boundary (11805), from the other direction: theirs never cleared state at
## all, live cleared everything except this.
##
## Cleared unconditionally rather than case by case: every entry is per-FIGHT by construction, and a
## meta that must survive a battle belongs in the save, not on a reused object. Ratcheted by
## test_a_meta_does_not_outlive_its_battle, which derives the set from source so a new one cannot be
## added without landing here or being declared.
##
## ⚠️ HeadlessBattleResolver DECLARES A CONSTANT OF THIS SAME NAME with deliberately DIFFERENT
## contents: its list covers the metas THAT file sets, this one covers live's. They are not meant to
## agree, and neither should be "harmonised" toward the other — two matching names whose contents
## diverge is invisible at authoring, so this note is the guard rather than a ratchet (CLAUDE.md,
## "Two data sources feeding one surface", case (b)).
## RETIREMENT CONDITION, so the note cannot outlive its reason: the day the two engines set the same
## per-battle metas, collapse the copies into one shared declaration and delete this paragraph.
const PER_BATTLE_METAS: Array[String] = [
	"_summon_followup", "_damage_absorb_budget", "_regen_per_turn", "_next_attack_multiplier",
	"_mind_swap_controller", "_steal_response_consumed", "_swayed_stacks", "_utility_spent",
	"_signature_fired", "_cadence", "_base_speed", "_boss_face_index", "_calibrant_recalibrated",
	"_learned_adaptation", "_learns_element_counts", "_last_ability_against", "_bark_n",
	"_in_shared_damage_redirect", "_shadow_step_unswung", "_armor_thorns_element", "_robbed",
	"counter_round", "counters_this_round", "counter_miss_bonus", "_drain_base", "_ult", "_face_signature", "_oath_held", "_oath_due", "_cue_guard", "_cue_cast", "_cue_flank",
	"_cue_blade_round", "_cue_dipped", "_cue_rhythm",
	## ⚠️ TRAILING UNDERSCORE = PREFIX, and these two are why the clear cannot be exact-match only:
	## the boss-bark trackers are COMPOSED (`"_bark_adv_" + face_key`), so removing the literal string
	## would remove nothing. My own ratchet caught them on its first run, one minute after I wrote it —
	## the composed-key blindness three lanes hit today, arriving in the instrument built to find it.
	"_bark_adv_", "_bark_auto_",
]

## Action speed modifiers (lower = faster)
## Subtracted from a priority action's speed. Larger than any reachable speed_value, so a priority
## action outruns the whole queue while priority actions still sort against each other.
const PRIORITY_OFFSET: float = 1000.0

## Twin of HeadlessBattleResolver.MAX_ROUNDS — same name, same value; live had NO cap at all.
const MAX_ROUNDS: int = 50

## Rounds with no new HP low on EITHER side before the deadlock is called; nobody is winning.
const STALEMATE_ROUNDS: int = 15

## Rounds before MAX_ROUNDS that the player is warned, so the end is not a surprise.
const STALL_WARNING_LEAD: int = 10

## Twin of HeadlessBattleResolver.GROUP_ATTACK_COOLDOWN — same name, same value; live had none.
const GROUP_ATTACK_COOLDOWN: int = 3

## The round a formation special last fired on. A battle OPENS with the cooldown already expired —
## the resolver's counter starts cold and delays the opener, and that one difference is deliberate.
var _formation_last_round: int = -GROUP_ATTACK_COOLDOWN

var _lowest_enemy_hp_total: int = -1
var _lowest_player_hp_total: int = -1
var _rounds_since_progress: int = 0
var _stall_warning_sent: bool = false

## The ability types an archetype's UTILITY slot may select, in ONE place — three filters carried
## three hand-written copies. `buff` and `defensive` are authored by NO ability in the game; they are
## kept and LABELLED rather than deleted, so the next reader cannot mistake them for live vocabulary
## the way `debuff`/`status` were mistaken for years (test_the_debuffer_archetype_is_unreachable).
const UTILITY_ABILITY_TYPES: Array[String] = ["support", "song", "summon", "buff", "defensive"]

## Ailments Purgatio (effect "cleanse") removes. HeadlessBattleResolver reads this same const.
## Regen, haste, barrier, reflect, and buffs such as protect and shell are absent on purpose.
const ESUNA_AILMENTS: Array[String] = [
	"poison", "blind", "sleep", "stun", "burning", "curse", "confuse", "fear", "charm", "doom",
	"silence", "pacify", "static", "memory_leak", "festered", "ember_brand",
]

## Who a Mimic replay aims at, by the copied ability's target_type, with the picks live's retarget fallbacks make. The grind asks the same.
static func replay_targets(caster, ability: Dictionary, allies: Array, foes: Array) -> Array:
	var living_foes: Array = DamageRules.legal_hostile_targets(foes.filter(func(t): return is_instance_valid(t) and t.is_alive), foes)
	var living_allies: Array = allies.filter(func(t): return is_instance_valid(t) and t.is_alive)
	match str(ability.get("target_type", "")):
		"single_enemy", "last_attacker":
			living_foes.sort_custom(func(a, b): return a.current_hp < b.current_hp)
			return living_foes.slice(0, 1)
		"all_enemies":
			return living_foes
		"single_ally":
			living_allies.sort_custom(func(a, b): return a.get_hp_percentage() < b.get_hp_percentage())
			return living_allies.slice(0, 1)
		"all_allies", "all_rat_allies":
			return living_allies
		"dead_ally":
			return allies.filter(func(t): return is_instance_valid(t) and not t.is_alive).slice(0, 1)
	return [caster]


## What random_debuff draws from; the grind draws from the same list.
const RANDOM_DEBUFF_POOL: Array[String] = ["poison", "blind", "burn", "confuse", "fear", "silence", "curse"]


## Effects that read the last cast rather than being one; recording them would make Mimic copy itself and Rules Lawyer cite itself.
const READS_LAST_CAST_EFFECTS: Array[String] = ["copy_last_ability", "negate_last_ability"]


## Whether a cast becomes "the last ability" Mimic copies and Rules Lawyer negates. HeadlessBattleResolver asks the same.
static func records_as_last_cast(ability: Dictionary) -> bool:
	return not ability.is_empty() and str(ability.get("effect", "")) not in READS_LAST_CAST_EFFECTS


## Support-arm defaults HeadlessBattleResolver reads too, so the grind's twins cannot drift from live.
const ADAPT_DEF_MOD := 1.3
const ABILITY_WEAKEN_MOD := 0.7
const BRAVE_AP_GRANT := 2
const REASSIGN_STATS: Array[String] = ["attack", "defense", "magic", "speed"]
const REASSIGN_UP_MOD := 1.25
const REASSIGN_DOWN_MOD := 0.75
## What dispel_one may take besides a buff. Formation stances are spared separately.
const DISPEL_ONE_POSITIVE: Array[String] = ["barrier", "invisible", "evasion", "reflect", "physical_reflect", "prismatic_reflect", "magic_block", "regen"]

## FULL BANK (struktured 2026-09-10, design B): at +4 AP an Advance takes FIVE actions for four AP —
## a full bank covers the full party. Fixes the stranded fifth member AND the dead fourth defer,
## which until now bought nothing but debt-avoidance. Players only for now; enemies keep their cap.
const FULL_BANK_AP: int = 4
const FULL_BANK_ACTIONS: int = 5
const ADVANCE_CAP: int = 4

const ACTION_SPEEDS = {
	"attack": 5,
	"ability": 10,
	"item": 8,
	"defend": 0,
	"defer": 0
}


func _ready() -> void:
	# Wave E — listen for player jailbreak landings so we can apply the
	# consequence to the live boss combatant. BossDialogue is autoloaded
	# AFTER BattleManager in project.godot order, so this deferred connect
	# is guarded by a get_node_or_null pass.
	var boss_dlg = get_node_or_null("/root/BossDialogue")
	if boss_dlg and boss_dlg.has_signal("jailbreak_succeeded"):
		if not boss_dlg.jailbreak_succeeded.is_connected(_on_boss_jailbreak_succeeded):
			boss_dlg.jailbreak_succeeded.connect(_on_boss_jailbreak_succeeded)
	## Own signal, so every damage path's crit reaches the party line through one hook.
	if not damage_dealt.is_connected(_on_damage_dealt_for_party_line):
		damage_dealt.connect(_on_damage_dealt_for_party_line)
	if not damage_dealt.is_connected(_douse_ember_brands):
		damage_dealt.connect(_douse_ember_brands)
	if not damage_dealt.is_connected(_speak_to_the_hit):
		damage_dealt.connect(_speak_to_the_hit)
	if not healing_done.is_connected(_rearm_the_dip):
		healing_done.connect(_rearm_the_dip)


func set_terrain(terrain: String) -> void:
	"""Set the current terrain for elemental damage modifiers"""
	_current_terrain = terrain
	_terrain_modifiers = _get_terrain_modifiers(terrain)
	print("[TERRAIN] Battle terrain: %s (boost: %s, reduce: %s)" % [
		terrain,
		_terrain_modifiers["boost"],
		_terrain_modifiers["reduce"]
	])


func _get_terrain_modifiers(terrain: String) -> Dictionary:
	"""Get elemental modifiers for the given terrain"""
	match terrain.to_lower():
		"cave", "dungeon":
			return {"boost": ["ice", "dark"], "reduce": ["fire", "lightning"]}
		"forest", "woods":
			return {"boost": ["fire", "wind"], "reduce": ["water"]}
		"village", "town":
			return {"boost": ["holy"], "reduce": ["dark"]}
		"boss":
			return {"boost": ["dark"], "reduce": []}
		## The four W1 dragon caves (struktured 2026-10-06): each favours its dragon's element. Boost only;
		## a reduce on the opposite element would also blunt the party's natural counter (Ice vs Pyrroth).
		"lava_cave":
			return {"boost": ["fire"], "reduce": []}
		"ice_cave":
			return {"boost": ["ice"], "reduce": []}
		"storm_cave":
			return {"boost": ["lightning"], "reduce": []}
		"dark_cave":
			return {"boost": ["dark"], "reduce": []}
		_:  # "plains" and default
			return {"boost": [], "reduce": []}


## `terrain` overrides the cached battle terrain for callers with no battle running (the grind resolver).
func get_terrain_damage_modifier(element: String, terrain: String = "") -> float:
	"""Get the damage modifier for an element based on current terrain"""
	var mods: Dictionary = _terrain_modifiers if terrain == "" else _get_terrain_modifiers(terrain)
	if element in mods["boost"]:
		return 1.0 + TERRAIN_MODIFIER_VALUE
	elif element in mods["reduce"]:
		return 1.0 - TERRAIN_MODIFIER_VALUE
	return 1.0


## Weather v2 (2026-09-04): twin of the terrain seam, keyed on GameState's live weather.
## Kept as data so the battle UI tag and autobattle docs can render from one source.
const WEATHER_DAMAGE_MODIFIERS: Dictionary = {
	"storm": {"lightning": 1.25},
	"rain": {"fire": 0.75, "water": 1.15, "ice": 1.15},
	"drizzle": {"fire": 0.75, "water": 1.15, "ice": 1.15},
}
const WEATHER_MISS_BONUS: Dictionary = {"fog": 0.15, "smog": 0.15}


## `weather` overrides the live rolling condition, for callers that must not read a global that moves.
func get_weather_damage_modifier(element: String, weather: String = "") -> float:
	if element == "":
		return 1.0
	var mods: Dictionary = WEATHER_DAMAGE_MODIFIERS.get(_current_weather() if weather == "" else weather, {})
	return float(mods.get(element, 1.0))


func get_weather_miss_bonus() -> float:
	return float(WEATHER_MISS_BONUS.get(_current_weather(), 0.0))


func _current_weather() -> String:
	var gs: Node = get_node_or_null("/root/GameState")
	if gs and gs.has_method("get_weather"):
		return str(gs.get_weather())
	return "clear"


## True for a player-side guest (the field companion): present in player_party, not a party member.
## A hero whose duel has not unlocked them takes auto turns by their own autobattle rules, as the tips say; they fell through to the monster AI (#1251).
static func waits_for_spotlight(c: Variant) -> bool:
	if not (is_instance_valid(c) and c is Combatant and "autobattle_locked" in c and c.autobattle_locked):
		return false
	return not (GameState and "debug_all_pcs_unlocked" in GameState and GameState.debug_all_pcs_unlocked)


static func is_guest(c: Variant) -> bool:
	return is_instance_valid(c) and c is Combatant and (c as Combatant).is_guest


## The party proper: player_party without guests.
func core_party() -> Array:
	return player_party.filter(func(p): return is_instance_valid(p) and not is_guest(p))


func core_party_size() -> int:
	return core_party().size()


## A wipe is decided by party members. A guest left standing alone does not keep the battle alive.
func _party_is_standing() -> bool:
	return player_party.any(func(p): return is_instance_valid(p) and p.is_alive and not is_guest(p))


## KO is not death for a guest: he is back at full HP when the battle ends, win or lose.
func _respawn_guests() -> void:
	for p in player_party:
		if is_guest(p):
			(p as Combatant).respawn_at_full_hp()


## Battle initialization
func start_battle(players: Array[Combatant], enemies: Array[Combatant]) -> void:
	"""Initialize and start a new battle"""
	undo_stat_drain(players)  # a battle that never reached end_battle still gives back its drain
	battle_serial += 1
	_release_llm_asks(false)
	current_state = BattleState.STARTING
	current_round = 0
	_stolen_items = []
	MusicMechanics.begin_battle()  # #502: forget the last fight's mood and cameo
	_booked_how = ""
	_beat_bonus.clear()
	autogrind_retreat = false
	_retreat_escape_round = -1
	## A carried-over minimum would read the previous battle's progress as this one's.
	_lowest_enemy_hp_total = -1
	_lowest_player_hp_total = -1
	_rounds_since_progress = 0
	_stall_warning_sent = false
	## A carried-over stamp would read the last battle's formation as this one's.
	_formation_last_round = -GROUP_ATTACK_COOLDOWN
	_wd_armed = true
	_wd_last_progress_ms = 0
	_party_line_cooldowns.clear()
	_party_line_last_kind.clear()
	if not damage_dealt.is_connected(_on_damage_dealt_for_party_dialogue):
		damage_dealt.connect(_on_damage_dealt_for_party_dialogue)
	## Tick 414: feed the rewind ring buffer at battle start so
	## rewind_to_previous_save can "undo this battle". Documented
	## hook from record_history_checkpoint's docstring. Soft call
	## (force=false) respects rewind_enabled — pre-Time-Mage battles
	## skip the deep-duplicate cost.
	if GameState and GameState.has_method("record_history_checkpoint"):
		GameState.record_history_checkpoint(false)

	player_party = players.duplicate()
	enemy_party = enemies.duplicate()
	## Tick 144: connect each party member's status_tick_damage so
	## poison/burn ticks can trigger low_hp + big_hit_taken party
	## lines just like regular damage. Pre-fix a burning Cleric who
	## crossed below 25% from a tick got no reaction quip.
	for member in player_party:
		if not is_instance_valid(member):
			continue
		if not member.status_tick_damage.is_connected(_on_status_tick_damage_for_party_dialogue):
			member.status_tick_damage.connect(_on_status_tick_damage_for_party_dialogue.bind(member))
	all_combatants = players + enemies

	# Reset one-shot tracking
	_first_damage_round = -1
	_first_damage_phase = -1
	_execution_phase_count = 0
	_one_shot_achieved = false
	_setup_turns_used = 0
	_diamond_said = false
	_all_enemies_initial_count = enemies.size()

	## Tick 406: reset per-battle mimic tracking.
	_last_ability_cast_id = ""
	impact_hold = 0.0
	_last_ability_cast_caster = null
	_last_party_cast_id = ""
	_ability_uses = {}

	## Tick 419: gate escape on boss presence. Pre-fix escape_allowed
	## defaulted to true and no code path ever set it false — players
	## could flee from boss battles (Cave Rat King, Mordaine, dragons,
	## etc.). Now reads monsters.json `boss: true` flag on each enemy
	## and disables flee when ANY boss is in the party. Monster
	## database lookup via EncounterSystem since BestiarySystem doesn't
	## carry the boss flag directly; EncounterSystem.monster_database
	## holds the parsed monsters.json.
	escape_allowed = true
	for enemy in enemies:
		if enemy == null or not is_instance_valid(enemy):
			continue
		var monster_type: String = enemy.get_meta("monster_type", "") if enemy.has_method("get_meta") else ""
		if monster_type == "":
			continue
		if EncounterSystem and EncounterSystem.monster_database.has(monster_type):
			var data: Dictionary = EncounterSystem.monster_database[monster_type]
			if bool(data.get("boss", false)):
				escape_allowed = false
				print("[BATTLE] Escape disabled — boss '%s' detected in enemy party" % monster_type)
				break

	## Tick 425: forgotten_variable randomize_stats. monsters.json
	## authors special_behavior = {randomize_stats: true,
	## stat_variance: 0.4, ...} on forgotten_variable (W6 abstract)
	## as the "you never know what you're dealing with" mechanic.
	## Pre-fix the flag was authored but no code read it — every
	## encounter rolled identical stats. Multiplies each combat stat
	## by a random factor in [1-variance, 1+variance] at battle
	## start so each fight feels different. Clamped to [0.1, 4.0]
	## defensively so a typo'd variance like 5.0 can't make stats
	## negative or absurd.
	for enemy in enemies:
		if enemy == null or not is_instance_valid(enemy) or not enemy.has_method("get_meta"):
			continue
		var mtype: String = enemy.get_meta("monster_type", "")
		if mtype == "":
			continue
		if not (EncounterSystem and EncounterSystem.monster_database.has(mtype)):
			continue
		var mdata: Dictionary = EncounterSystem.monster_database[mtype]
		var msb: Variant = mdata.get("special_behavior", {})
		if not (msb is Dictionary):
			continue
		if not bool(msb.get("randomize_stats", false)):
			continue
		var variance: float = clampf(float(msb.get("stat_variance", 0.4)), 0.0, 1.0)
		for stat_name in ["attack", "defense", "magic", "speed"]:
			if not (stat_name in enemy):
				continue
			var base: int = int(enemy.get(stat_name))
			var factor: float = clampf(randf_range(1.0 - variance, 1.0 + variance), 0.1, 4.0)
			enemy.set(stat_name, max(1, int(round(base * factor))))
		print("[BATTLE] %s's stats randomized — atk=%d def=%d mag=%d spd=%d" % [enemy.combatant_name, enemy.attack, enemy.defense, enemy.magic, enemy.speed])
		battle_log_message.emit("[color=cyan]%s's stats shift wildly![/color]" % enemy.combatant_name)

	# Reset autobattle tracking
	_full_autobattle = true
	_autobattle_player_turns = 0
	# A leftover defer from a grind that never reached end_battle must not skip a normal fight's pay.
	defer_victory_payout = false
	_manual_player_turns = 0
	_c3_nonbasic_used = false
	_c3_clutch_crit = false
	_battle_results = {}
	_ko_this_battle.clear()
	_ko_dropped_actors.clear()
	_battle_low_water_pct = 100.0
	# Warden Lens floor is once per BATTLE — clear on both sides so a party member and a lens-holding ally alike start each fight with it available.
	for _c in (players + enemies):
		if _c is Combatant:
			_c._lens_floor_used = false

	# Reset boss-gloat context tracking.
	_jailbreak_landed_this_battle = false
	_all_out_attack_this_battle = false
	boss_gloat_pending = false

	# Clear per-battle combatant state: buffs/debuffs/status effects don't
	# persist across encounters (was a leak — GameLoop reuses party Combatant
	# instances, so Protect/Shell/Armor Break etc. carried over if untouched).
	# permakilled is the exception — clear_transient_statuses keeps that marker.
	# HP/MP are deliberately NOT reset here — those come from the previous
	# battle / inn / item usage.
	#
	# current_ap and queued_actions are also cleared as a defensive guard:
	# GameLoop already resets current_ap to 0 in normal victory paths, but
	# having it here means edge cases (load-save mid-battle, flee, debug
	# warps) can't leak +4 AP into the next encounter.
	# Audio's per-battle state, cleared for the same reason as the six below: SoundManager._combo_step is reset only when an ACTION completes, so any exit that skips that leaks up to +12% pitch onto the next battle's first hit.
	SoundManager.reset_hit_chain()
	for combatant in all_combatants:
		if "active_buffs" in combatant:
			combatant.active_buffs.clear()
		if "active_debuffs" in combatant:
			combatant.active_debuffs.clear()
		if combatant.has_method("clear_transient_statuses"):
			combatant.clear_transient_statuses()
		if "is_defending" in combatant:
			combatant.is_defending = false
		if "doom_counter" in combatant:
			# -1 is the "not doomed" sentinel (Combatant.gd:84). Setting to 0
			# was clobbering the sentinel and would have made update_buff_durations
			# treat the combatant as on the verge of death — but the >0 guard
			# happens to mask that. Still, sentinel-correct is cheap insurance.
			combatant.doom_counter = -1
		if "current_ap" in combatant:
			combatant.current_ap = 0
		if "queued_actions" in combatant:
			combatant.queued_actions.clear()
		## Metas too — see PER_BATTLE_METAS. Fields alone left a Summoner's eidolon lingering into
		## the next encounter, because the party's Combatant objects are reused across battles.
		if combatant.has_method("remove_meta"):
			for meta_key in PER_BATTLE_METAS:
				if meta_key.ends_with("_"):
					## Composed key — clear every meta carrying the prefix.
					for held in combatant.get_meta_list():
						if str(held).begins_with(meta_key):
							combatant.remove_meta(str(held))
				elif combatant.has_meta(meta_key):
					combatant.remove_meta(meta_key)

	# Connect to combatant signals.
	# We bind `combatant` because the `died` signal has no args but
	# _on_combatant_died takes one. is_connected() can't see bound listeners
	# the same way as unbound ones, so we cache the bound Callable to
	# allow proper disconnect in _cleanup_battle (preventing listener leak).
	_casualty_outside_execution = false
	## A battle abandoned before end_battle (a scene freed mid-fight) left these connected; reconnecting errored.
	_disconnect_combatant_signals()
	for combatant in all_combatants:
		var cb = _on_combatant_died.bind(combatant)
		_died_callbacks[combatant] = cb
		combatant.died.connect(cb)
		## hp_changed, not damage_dealt: it is the only signal a status tick and corruption erosion both reach.
		if combatant.has_signal("hp_changed"):
			var hcb = _on_hp_changed_for_low_water.bind(combatant)
			_hp_callbacks[combatant] = hcb
			combatant.hp_changed.connect(hcb)
		## Same bound-Callable caching as died, for the same disconnect reason.
		if combatant.has_signal("doom_ticked"):
			var dcb = _on_doom_ticked.bind(combatant)
			_doom_callbacks[combatant] = dcb
			combatant.doom_ticked.connect(dcb)
		if not _cadence_config(combatant).is_empty() or not _ultimate_ability_of(combatant).is_empty():
			var ccb = _on_cadence_status.bind(combatant)
			_cadence_callbacks[combatant] = ccb
			combatant.status_added.connect(ccb)

	# Clear action log for adaptive AI
	_battle_action_log.clear()

	# Initialize volatility system
	volatility = VolatilitySystem.new()
	volatility.reset_battle()
	## Tick 469: Speculator job's volatility_access. jobs.json
	## authors speculator with `volatility_access: true` but pre-
	## tick no code read the field. The Speculator's market_sense
	## passive scales damage with the volatility band — but with
	## no way to access higher bands, the Speculator's "embraces
	## chaos" fantasy never landed. A Speculator party member now
	## shifts the starting band up one tier (Stable → Shifting,
	## Shifting → Unstable, etc.) so the market_sense scaling
	## actually has room to swing. Multiple Speculators don't
	## compound — one is enough to unlock the next tier per the
	## "access" framing (you have the keys or you don't).
	if _party_has_volatility_access():
		volatility.shift_band(1)
		battle_log_message.emit("[color=purple]✦ Speculator presence — volatility climbs one tier.[/color]")

	## Tick 420: surface authored-but-unread danger flags. monsters.json
	## authors `very_dangerous` (script_error) and `extremely_dangerous`
	## (permadeath_reaper) as warnings — but pre-fix the flags were
	## copied into enemy data by EncounterSystem and never read. Players
	## ran into these without any signal. Emit a distinctive battle_log
	## line so players see "the air smells wrong" before committing.
	## Highest-tier wins (extremely > very) when multiple dangerous
	## enemies share a party.
	var max_danger: int = 0
	var danger_source: String = ""
	for enemy in enemies:
		if enemy == null or not is_instance_valid(enemy):
			continue
		var monster_type: String = enemy.get_meta("monster_type", "") if enemy.has_method("get_meta") else ""
		if monster_type == "" or not (EncounterSystem and EncounterSystem.monster_database.has(monster_type)):
			continue
		var data: Dictionary = EncounterSystem.monster_database[monster_type]
		if bool(data.get("extremely_dangerous", false)) and max_danger < 2:
			max_danger = 2
			danger_source = enemy.combatant_name
		elif bool(data.get("very_dangerous", false)) and max_danger < 1:
			max_danger = 1
			danger_source = enemy.combatant_name
	match max_danger:
		2:
			battle_log_message.emit("[color=red]☠ EXTREME DANGER: %s ☠[/color]" % danger_source)
		1:
			battle_log_message.emit("[color=orange]⚠ Danger: %s ⚠[/color]" % danger_source)

	## Tick 466: monsters.json top-level time_manipulation flag.
	## time_phantom authors `time_manipulation: true` ("A meta-boss
	## that exists between save states. Can rewind its own actions.")
	## but pre-tick the field was decoration — the abilities
	## themselves (rewind_turn, time_stop, temporal_strike,
	## future_sight) were already wired through their effect/meta
	## paths, but the flag itself gave players no signal that the
	## boss they're facing CAN manipulate time. Now emit a cyan
	## "⧗ TEMPORAL ANOMALY" line alongside the danger warnings
	## above. Doesn't share the max_danger tier because the
	## time_phantom IS extremely_dangerous and BOTH lines should
	## fire — players see "you're in trouble" AND "specifically
	## the time-manipulation flavor".
	for enemy in enemies:
		if enemy == null or not is_instance_valid(enemy):
			continue
		var monster_type_t: String = enemy.get_meta("monster_type", "") if enemy.has_method("get_meta") else ""
		if monster_type_t == "" or not (EncounterSystem and EncounterSystem.monster_database.has(monster_type_t)):
			continue
		var data_t: Dictionary = EncounterSystem.monster_database[monster_type_t]
		if bool(data_t.get("time_manipulation", false)):
			battle_log_message.emit("[color=cyan]⧗ TEMPORAL ANOMALY: %s warps the moment[/color]" % enemy.combatant_name)
			break  # one announce per battle even if multiple time-manipulators

	battle_started.emit()
	## Tick 452: boss_insight passive — passives.json authors
	## meta_effects.show_boss_hp / show_boss_weakness /
	## show_boss_intent. Pre-fix all three were decoration. At
	## battle start (after the danger banner above so the order
	## of log lines reads naturally), emit a "[Boss Insight]"
	## line surfacing the requested intel for any boss combatant.
	## show_boss_intent fires per-execution-phase via the time_
	## sense path (already wired tick 451) — keeping it here
	## opens the door to a dedicated intent reveal but for now
	## the HP/weakness reveal is the high-leverage half.
	_maybe_emit_boss_insight()
	_start_new_round()
	# Opening round already ticked and stripped buffs. The row is reapplied after that, or Front Line draws forward with no +10% ATK.
	_reapply_persisted_row()


## Front Line / Back Row live on BattleScene.current_formation, which start_battle's buff wipe does not touch. Sprites and the menu already follow that static; this puts the attack and defense back on.
func _reapply_persisted_row() -> void:
	var scene_script: GDScript = load("res://src/battle/BattleScene.gd") as GDScript
	if scene_script == null:
		return
	scene_script.apply_persisted_formation(player_party)


## Milo's thesis-quest emitters (spec: world1_chapter_three.json _wiring_notes); active-only, notify re-fires per occurrence
func _emit_c3_battle_telemetry(victory: bool, one_hp_survivor: bool) -> void:
	var qs = get_node_or_null("/root/QuestSystem")
	if qs == null or not GameState:
		return
	if qs.get_state("world1_chapter_three") != "active":
		return
	# Exercise progress is invisible without feedback (the quest log
	# only shows the step text) — emit battle-log lines gated to the
	# step the player is actually ON so other steps stay noise-free.
	# Lines are placeholder-voiced; cowir-story may re-voice.
	var on_step: int = int(qs.get_objective_index("world1_chapter_three"))
	# Exercise 1 — letting go: two consecutive victories with zero
	# manual actions. Streak persists across battles in game_constants;
	# any manual win, defeat, or escape resets it.
	var full_auto_win: bool = victory and _full_autobattle and _autobattle_player_turns > 0
	var prev_streak: int = int(GameState.game_constants.get("quest_c3_auto_streak", 0))
	var streak: int = prev_streak + 1 if full_auto_win else 0
	GameState.game_constants["quest_c3_auto_streak"] = streak
	if streak >= 2:
		var auto_was_set: bool = GameState.story_flags.get("quest_world1_chapter_three_autobattle_run", false)
		GameState.set_story_flag("quest_world1_chapter_three_autobattle_run")
		qs.notify_flag("quest_world1_chapter_three_autobattle_run")
		if not auto_was_set:
			battle_log_message.emit("[color=cyan]Exercise complete: two victories without touching anything. Milo will want to hear about this.[/color]")
	elif on_step == 1:
		if streak == 1:
			battle_log_message.emit("[color=cyan]Milo's exercise: one automated victory. One more, hands off.[/color]")
		elif prev_streak > 0 and streak == 0:
			battle_log_message.emit("[color=gray]Milo's exercise resets — that one wasn't hands-off.[/color]")
	# Exercise 2 — holding on: manual victory, zero autobattle turns,
	# every player action a basic attack (defer/advance allowed; any
	# ability or item use — even advance-embedded — disqualifies).
	if victory and _manual_player_turns > 0 and _autobattle_player_turns == 0 and not _c3_nonbasic_used:
		var basic_was_set: bool = GameState.story_flags.get("quest_world1_chapter_three_basics_only", false)
		GameState.set_story_flag("quest_world1_chapter_three_basics_only")
		qs.notify_flag("quest_world1_chapter_three_basics_only")
		if not basic_was_set and on_step == 3:
			battle_log_message.emit("[color=cyan]Exercise complete: raw attacks only. Holding on, demonstrated.[/color]")
	# Exercise 3 — the gap: full spec'd emitter set. One-HP victory,
	# a crit landed from under 10% HP, or beating enemies ≥3 levels
	# above the party average ("under-leveled vs a danger-zone enemy").
	if victory and (one_hp_survivor or _c3_clutch_crit or _c3_underleveled_win()):
		var imp_was_set: bool = GameState.story_flags.get("quest_world1_chapter_three_impossible", false)
		GameState.set_story_flag("quest_world1_chapter_three_impossible")
		qs.notify_flag("quest_world1_chapter_three_impossible")
		if not imp_was_set and on_step == 5:
			battle_log_message.emit("[color=cyan]That shouldn't have worked. Chapter Three material.[/color]")


## True when the strongest enemy this battle out-leveled the party
## average by 3+. Enemy levels come from monsters.json via
## EncounterSystem (enemy Combatants don't reliably carry job_level).
func _c3_underleveled_win() -> bool:
	if player_party.is_empty() or EncounterSystem == null:
		return false
	var total: int = 0
	var count: int = 0
	for pc in player_party:
		if pc and is_instance_valid(pc):
			total += int(pc.job_level)
			count += 1
	if count == 0:
		return false
	var avg_party: float = float(total) / float(count)
	var max_enemy: int = 0
	for enemy in enemy_party:
		if enemy == null or not is_instance_valid(enemy):
			continue
		var mtype: String = str(enemy.get_meta("monster_type", "")) if enemy.has_meta("monster_type") else ""
		if mtype != "" and EncounterSystem.monster_database.has(mtype):
			max_enemy = maxi(max_enemy, int(EncounterSystem.monster_database[mtype].get("level", 0)))
	return max_enemy > 0 and float(max_enemy) - avg_party >= 3.0


## True when on_battle_victory will pay this win. No GameLoop honors the flag alone; a stopped or disconnected grind pays here so the fight is not lost.
func _defer_victory_payout() -> bool:
	if not defer_victory_payout:
		return false
	var gl: Node = get_tree().root.get_node_or_null("GameLoop") if is_inside_tree() else null
	if gl == null:
		return true
	if not ("_is_autogrinding" in gl) or not bool(gl._is_autogrinding):
		return false
	if not gl.has_method("_on_autogrind_battle_ended"):
		return false
	if not battle_ended.is_connected(gl._on_autogrind_battle_ended):
		return false
	var ctrl: Variant = gl.get("_autogrind_controller")
	if ctrl == null or not is_instance_valid(ctrl):
		return false
	if "_current_battle_is_meta_boss" in ctrl and bool(ctrl._current_battle_is_meta_boss):
		return false
	return true


## The rest after a won fight (struktured 2026-10-03: 25% HP and MP "feels very generous" and "should
## be indicated somewhere"). One-line tunable; the results card shows what was actually applied.
const POST_BATTLE_MP_RESTORE_FRACTION := 0.10
const POST_BATTLE_HP_RESTORE_FRACTION := 0.0

## {combatant_name: {"mp": n, "hp": n}} actually applied after the battle numbered `serial`.
var last_post_battle_restore: Dictionary = {}
var last_post_battle_restore_serial: int = -1


## Apply the post-victory rest to `party` and return what each member actually received. Through
## heal()/restore_mp(), whose return is the real amount: 0 at full, 0 for the KO'd (both refuse a corpse).
## The breather between chain links; returns {name: {hp, mp}} as apply_post_battle_restore does.
func apply_chain_breather(party: Array) -> Dictionary:
	var out: Dictionary = {}
	for member in party:
		if member == null or not is_instance_valid(member) or not (member is Combatant) or not member.is_alive:
			continue
		out[str(member.combatant_name)] = {
			"hp": member.heal(int(member.max_hp * CHAIN_BREATHER_FRACTION)),
			"mp": member.restore_mp(int(member.max_mp * CHAIN_BREATHER_FRACTION)),
		}
	return out


func apply_post_battle_restore(party: Array) -> Dictionary:
	var out: Dictionary = {}
	for member in party:
		if member == null or not is_instance_valid(member) or not (member is Combatant):
			continue
		var hp: int = 0
		var mp: int = 0
		if member.is_alive and POST_BATTLE_HP_RESTORE_FRACTION > 0.0:
			hp = member.heal(int(member.max_hp * POST_BATTLE_HP_RESTORE_FRACTION))
		if member.is_alive and POST_BATTLE_MP_RESTORE_FRACTION > 0.0:
			mp = member.restore_mp(int(member.max_mp * POST_BATTLE_MP_RESTORE_FRACTION))
		out[str(member.combatant_name)] = {"hp": hp, "mp": mp}
	last_post_battle_restore = out
	last_post_battle_restore_serial = battle_serial
	return out


## A fight whose scene was taken away before it ended (a grind stopped in the middle of one): nobody won it, so it pays nothing and tells nobody it ended.
## Without this its freed foes counted as beaten ones, and the stop was a free win (cowir-controller 40212, cowir-main 40213).
func abandon_battle() -> void:
	print("[BATTLE] Abandoned at round %d: the fight was left, no rewards" % current_round)
	_respawn_guests()
	_release_llm_asks(true)
	_wd_armed = false
	undo_stat_drain(player_party.filter(func(p): return is_instance_valid(p)))
	defer_victory_payout = false
	chain_groups = 1
	chain_link = 0
	chain_total = 0
	_win_condition = {}
	_wc_withhold_rounds = 0
	_wc_struck_this_round = false
	_wc_phase_index = 0
	SoundManager.stop_voice()
	_cleanup_battle()


## Freed foes leave the roster before anything reads it; a beaten one is still there, only not alive.
func _drop_freed_foes() -> void:
	for i in range(enemy_party.size() - 1, -1, -1):
		if not is_instance_valid(enemy_party[i]):
			enemy_party.remove_at(i)


func end_battle(victory: bool) -> void:
	"""End the current battle"""
	_drop_freed_foes()
	_respawn_guests()
	_release_llm_asks(true)
	_wd_armed = false
	undo_stat_drain(player_party)
	_settle_cadence_edges()
	# Read before clearing. A grind that stopped mid-fight must still be paid here — its settler is gone.
	var defer_payout: bool = victory and _defer_victory_payout()
	defer_victory_payout = false
	var chain_reward: float = chain_reward_factor(chain_groups)
	var chain_drop: float = chain_drop_factor(chain_groups)
	var chain_engaged: int = maxi(chain_groups, 1)
	chain_groups = 1
	chain_link = 0
	chain_total = 0
	## Tick 472: clear the custom win_condition BEFORE any downstream
	## work so a subsequent normal battle starts with default "all
	## enemies dead" behavior. Set once per battle by GameLoop.
	## start_solo_battle from the cutscene step's data.
	_win_condition = {}
	# Clear the W6 progress counters on the SAME line as the condition they
	# belong to. Leaving them set would carry restraint or a half-argued case
	# into an unrelated battle — and only the second such battle would show it.
	_wc_withhold_rounds = 0
	_wc_struck_this_round = false
	_wc_phase_index = 0
	var c3_one_hp: bool = false
	if victory:
		for pc in player_party:
			if pc and pc.is_alive and pc.current_hp == 1:
				c3_one_hp = true
				break
	_emit_c3_battle_telemetry(victory, c3_one_hp)
	if victory:
		current_state = BattleState.VICTORY

		# Tick 249/254: ratchet "Close" via centralized helper if any
		# survivor walked out at exactly 1 HP. Strict ==1 — 0 is KO.
		if PartyChatSystem:
			for pc in player_party:
				if pc and pc.is_alive and pc.current_hp == 1:
					PartyChatSystem.fire_event_flag("event_flag_one_hp_victory")
					break

		## Tick 146: mark each enemy as defeated in the bestiary.
		## Pre-fix mark_seen happened at battle start, but there was
		## no notion of "killed" — encountered ≠ defeated. This loop
		## walks the whole roster (KO does not remove them) and credits
		## only those who went down. A survive / sway / withhold win
		## leaves the rest standing — The Grinding Wound cannot be
		## defeated, only outlasted — and counting them made Monsters
		## Slain and the bestiary lie. Routes through BestiarySystem
		## which auto-mark_seen (defeat implies seen).
		# Tick 260: capture current map id once for the kill loop so
		# the "Last seen: <location>" hint reflects where the kill
		# happened (encounter location often matters more to the
		# autobattle planner than the static enemy_pools mapping).
		var defeat_loc: String = ""
		if MapSystem and "current_map_id" in MapSystem:
			defeat_loc = str(MapSystem.current_map_id)
		for enemy in enemy_party:
			if not is_instance_valid(enemy):
				continue
			if enemy.is_alive:
				continue
			if BestiarySystem.records(enemy):
				var mtype: String = str(enemy.get_meta("monster_type", ""))
				if mtype != "":
					BestiarySystem.mark_defeated(mtype, defeat_loc)
			# Lens recipe unlock (msg 3179): struktured ruled Lenses POOLED, so this needs no killer — only "a masterite of axis X died and we won". Reads masterite_type meta set at spawn (BattleEnemySpawner:437); unlock_recipe is idempotent, so masterites 2..5 of an axis no-op.
			if enemy.has_meta("masterite_type"):
				var axis: String = str(enemy.get_meta("masterite_type", ""))
				if axis != "" and LensSystem:
					LensSystem.unlock_recipe(axis)

		## Tick 453: record any defeated boss/miniboss so the
		## pattern_recognition passive's boss_pattern_memory bonus
		## fires on the NEXT encounter with the same opponent. We
		## append to GameState.previously_fought_bosses (persisted
		## via to_dict so it survives quit-and-resume).
		## Tick 454: while we're walking the enemy_party for boss
		## detection, also stamp the speedrun split + PB. show_splits
		## fires a "[Splits]" battle-log line ONLY when the party has
		## speedrun_timer equipped; the underlying data is always
		## tracked so the player can flip the passive on later and
		## see existing PBs.
		if GameState and "previously_fought_bosses" in GameState:
			for enemy in enemy_party:
				if not is_instance_valid(enemy):
					continue
				var is_boss_or_mini: bool = false
				if enemy.has_meta("is_boss") and enemy.get_meta("is_boss"):
					is_boss_or_mini = true
				elif enemy.has_meta("is_miniboss") and enemy.get_meta("is_miniboss"):
					is_boss_or_mini = true
				if not is_boss_or_mini:
					continue
				var boss_id: String = str(enemy.get_meta("monster_type", ""))
				if boss_id == "":
					continue
				if not (boss_id in GameState.previously_fought_bosses):
					GameState.previously_fought_bosses.append(boss_id)
				_record_boss_split(boss_id, enemy.combatant_name)

		# Check for one-shot achievement
		_check_one_shot()

		# Calculate reward multiplier from enemies (for rare encounters like Hero Mimics)
		var reward_multiplier = _get_battle_reward_multiplier()

		# Apply one-shot bonus multiplier
		var one_shot_exp_bonus = 1.0
		var one_shot_gold_bonus = 1.0
		if _one_shot_achieved:
			var rank = _get_one_shot_rank(_setup_turns_used)
			one_shot_exp_bonus = _get_one_shot_exp_multiplier(rank)
			one_shot_gold_bonus = _get_one_shot_gold_multiplier(rank)
			## Gold is pooled, so its stomp bonus follows the party's highest level, the same rule as each member's EXP.
			if not ExpRules.stomp_bonus_applies(ExpRules.party_top_level(player_party), ExpRules.area_level_of(enemy_party)):
				one_shot_gold_bonus = 1.0

		# Apply autobattle bonus multiplier (stacks with one-shot)
		var autobattle_exp_bonus = 1.0
		if _full_autobattle and _autobattle_player_turns > 0:
			autobattle_exp_bonus = _get_autobattle_exp_multiplier(_autobattle_player_turns)
			autobattle_victory.emit(autobattle_exp_bonus, _autobattle_player_turns)

		# Collect gold from defeated enemies
		var total_gold = 0
		var monsters_data = {}
		if EncounterSystem and not EncounterSystem.monster_database.is_empty():
			monsters_data = EncounterSystem.monster_database
		# Cadence #22: game_constants["gold_multiplier"] parity with HBR:813 + GameLoop._on_autogrind_battle_ended:5075. Pre-fix a Scriptweaver-set gold_multiplier of 2.0 doubled autogrind gold but had ZERO effect on live regular battles — violates the no-hidden-yield-tax pillar (msg 2744). Same defensive .get + clampf([0.1, 10.0]) pattern as the exp_multiplier consumer at line ~838 in this same function.
		var gold_multiplier: float = 1.0
		if GameState and "game_constants" in GameState:
			gold_multiplier = clampf(
				float(GameState.game_constants.get("gold_multiplier", 1.0)),
				0.1, 10.0)
		for enemy in enemy_party:
			# Field elites carry scaled gold on the combatant. The catalog row is the ordinary species.
			var gold := _authored_reward(enemy, monsters_data, "gold_reward", 0)
			if gold > 0:
				# Tick 338: factor reward_multiplier into gold (was EXP-only).
				# Pre-fix rare-encounter monsters (Hero Mimics et al with
				# data.reward_multiplier > 1.0) gave extra EXP but ZERO extra
				# gold — same enemy data, asymmetric reward application.
				# Symptom: "the rare mimic gives me bonus EXP but the same
				# gold as a regular encounter." Aligns with line 441's EXP
				# formula where reward_multiplier IS applied.
				total_gold += int(gold * one_shot_gold_bonus * reward_multiplier * gold_multiplier * chain_reward)
		if total_gold > 0 and not defer_payout:
			# total_gold already includes gold_multiplier; add_gold would apply the dial again.
			GameState.party_gold += total_gold
			print("Party earned %d gold!" % total_gold)

		# Roll item drops from defeated enemies' drop tables.
		# Tick 115: apply the global drop_rate_multiplier from
		# game_constants — the last unwired knob in the
		# game_constants multiplier set. Scriptweaver writes to this
		# knob were cosmetic pre-fix. Defensive .get + clampf pattern
		# matches tick 109/110/113/114. Computed ONCE per battle since
		# game_constants doesn't change mid-victory.
		var drop_rate_mult: float = 1.0
		if GameState and "game_constants" in GameState:
			drop_rate_mult = clampf(
				float(GameState.game_constants.get("drop_rate_multiplier", 1.0)),
				0.1, 10.0)
		var item_drops: Array = []  # [{item: "potion", name: "Potion", qty: 1}]
		for enemy in enemy_party:
			var mt = enemy.get_meta("monster_type", "")
			if mt in monsters_data:
				var drop_table = monsters_data[mt].get("drop_table", [])
				for drop in drop_table:
					# Tick 339: factor reward_multiplier into drop chance too,
					# matching the EXP (line 441) and gold (tick 338) chains.
					# Pre-fix rare-encounter monsters with
					# data.reward_multiplier > 1.0 gave bonus EXP and gold but
					# the SAME drop rate as a regular encounter — the third
					# reward axis was the only one not respecting the
					# rarity flag. Closes the rare-reward asymmetry trio.
					if randf() < drop.get("chance", 0.0) * drop_rate_mult * reward_multiplier * chain_drop:
						var item_id = drop.get("item", "")
						if item_id == "":
							continue
						# Tick 250/254: ratchet "The Glow" via centralized helper
						# on first sub-10%-base-chance drop. Pre-multiplier so a
						# boosted-2x roll on a 5% base still counts as rare.
						if drop.get("chance", 0.0) < 0.10:
							if PartyChatSystem:
								PartyChatSystem.fire_event_flag("event_flag_rare_drop_found")
							rare_drop_found.emit(item_id, drop.get("chance", 0.0))
						_deliver_item(item_id, item_drops)

				# ONE-SHOT REWARD. 2026-09-11: 41 bosses author
				# one_shot.reward_item ("boss_trophy") and nothing had ever read
				# the monster's `one_shot` block — _check_one_shot derives the
				# achievement entirely from battle state (_first_damage_phase,
				# _execution_phase_count), so the rank, the EXP bonus and the
				# gold bonus all worked while the declared ITEM was never granted.
				# boss_trophy exists in items.json ("Proof you beat something that
				# was designed to be hard") and appeared in no drop table, shop or
				# quest, so it was unobtainable by any path in the game.
				# Category 4, no effects, cost 0 — a collectible, so granting it
				# cannot move balance. Goes through the same delivery as a drop so
				# it shows on the victory screen and reaches the EventLog.
				if _one_shot_achieved:
					var one_shot_data: Variant = monsters_data[mt].get("one_shot", {})
					if one_shot_data is Dictionary:
						var trophy: String = str((one_shot_data as Dictionary).get("reward_item", ""))
						if trophy != "":
							_deliver_item(trophy, item_drops)
		if item_drops.size() > 0:
			print("Items dropped: %s" % [item_drops])
			# Tick 253: record obtained items in EventLog for the LLM
			# rebalance context. TYPE_ITEM_OBTAINED was defined since
			# tick 41 but no upstream site emitted it — daemon's prompt
			# only saw wipe/defeat/level_up/area events when items were
			# also high-signal (a rare drop is the bigger evidence that
			# the player out-grew the zone than the kill itself).
			if GameState and "event_log" in GameState and GameState.event_log != null:
				for drop_entry in item_drops:
					GameState.event_log.record(
						EventLog.TYPE_ITEM_OBTAINED,
						"Obtained %s x%d" % [drop_entry["name"], drop_entry["qty"]],
						{
							"item": drop_entry["item"],
							"qty":  drop_entry["qty"],
						}
					)

		# Award job EXP to player party and store results.
		# Tick 109: factor in GameState.game_constants["exp_multiplier"]
		# so RebalanceDaemon nudges actually affect XP gain. Pre-fix, the
		# multiplier was set+persisted but never consumed by combat —
		# meaning the daemon's primary XP knob was cosmetic. Defensive
		# clamp keeps the multiplier in a sane band even if proposals
		# slip past the daemon's SAFE_DELTA gates (e.g. via debug paths).
		# sum authored per-monster exp_reward — flat 50 paid Mordaine (900) like a slime pair and contradicted the bestiary display + autogrind parity
		var base_exp: int = 0
		var monsters_db: Dictionary = {}
		if EncounterSystem and not EncounterSystem.monster_database.is_empty():
			monsters_db = EncounterSystem.monster_database
		for enemy in enemy_party:
			if not is_instance_valid(enemy):
				continue
			# Same override as gold: a field elite's exp_reward meta is the scaled rare, not the catalog row.
			base_exp += _authored_reward(enemy, monsters_db, "exp_reward", 25)
		if base_exp <= 0:
			base_exp = 50
		var exp_multiplier: float = 1.0
		if GameState and "game_constants" in GameState:
			exp_multiplier = clampf(
				float(GameState.game_constants.get("exp_multiplier", 1.0)),
				0.1, 10.0)
		var char_results: Array = []
		var area_level := ExpRules.area_level_of(enemy_party)
		for combatant in player_party:
			# A guest earns nothing and takes no share: he has no row on the victory screen.
			if is_guest(combatant):
				continue
			var exp_gained = 0
			var old_level = combatant.job_level
			var old_exp = combatant.job_exp
			var old_exp_max = combatant.job_level * 100
			# snapshot core stats — gain_job_exp triggers recalculate_stats on a level-up, so diff to show the gains
			var pre_stats := {
				"HP": combatant.max_hp, "MP": combatant.max_mp, "ATK": combatant.attack,
				"DEF": combatant.defense, "MAG": combatant.magic, "SPD": combatant.speed,
			}
			# Collect abilities newly unlocked by any level-up this award — gain_job_exp
			# fires ability_learned per new spell (learn_abilities_for_level). Resolved
			# to display names so the victory screen can announce "Learned Fire!".
			var learned_abilities: Array[String] = []
			var _collect_learned := func(aid: String):
				var nm: String = JobSystem.get_ability(aid).get("name", aid) if JobSystem else aid
				learned_abilities.append(nm)
			if combatant.has_signal("ability_learned"):
				combatant.ability_learned.connect(_collect_learned)
			# The dead learn nothing — unless a passive/accessory says otherwise (struktured 2026-09-06).
			if combatant.is_alive or earns_exp_while_dead(combatant):
				## Stomp bonuses only at or above the member's level; the chain bonus always pays, and every share halves per 3 levels over the fight.
				var stomp: float = one_shot_exp_bonus * autobattle_exp_bonus if ExpRules.stomp_bonus_applies(combatant.job_level, area_level) else 1.0
				exp_gained = int(base_exp * reward_multiplier * stomp * exp_multiplier * chain_reward * ExpRules.over_level_factor(combatant.job_level, area_level))
				if not defer_payout:
					combatant.gain_job_exp(exp_gained)
			if combatant.has_signal("ability_learned") and combatant.ability_learned.is_connected(_collect_learned):
				combatant.ability_learned.disconnect(_collect_learned)
			var leveled_up = combatant.job_level > old_level
			var stat_gains: Dictionary = {}
			if leveled_up:
				var now := {
					"HP": combatant.max_hp, "MP": combatant.max_mp, "ATK": combatant.attack,
					"DEF": combatant.defense, "MAG": combatant.magic, "SPD": combatant.speed,
				}
				for k in pre_stats:
					var delta: int = int(now[k]) - int(pre_stats[k])
					if delta != 0:
						stat_gains[k] = delta
			char_results.append({
				"name": combatant.combatant_name,
				"exp_gained": exp_gained,
				"job_level": combatant.job_level,
				"job_exp": combatant.job_exp,
				"job_exp_before": old_exp,
				"exp_to_next": old_exp_max,
				## Display only: the victory gauge wraps once per level gained (struktured 2026-11-29).
				"job_level_before": old_level,
				"job_name": combatant.job_display_name(),
				"job_id": combatant.job_id_key(),
				"leveled_up": leveled_up,
				"stat_gains": stat_gains,
				"learned_abilities": learned_abilities,
				"is_alive": combatant.is_alive
			})
			if exp_gained > 0 and not defer_payout:
				print("%s gained %d job EXP (Level: %d, EXP: %d/%d)%s" % [
					combatant.combatant_name, exp_gained,
					combatant.job_level, combatant.job_exp, combatant.job_level * 100,
					" LEVEL UP!" if leveled_up else ""
				])

		# Store battle results for victory screen
		var bonuses: Array = []
		## A stomp bonus nobody qualified for is not shown: the party's top level stood above the fight.
		var stomp_paid := ExpRules.stomp_bonus_applies(ExpRules.party_top_level(player_party), area_level)
		if _one_shot_achieved and stomp_paid:
			bonuses.append({"type": "one_shot", "multiplier": one_shot_exp_bonus, "rank": _get_one_shot_rank(_setup_turns_used)})
		if _full_autobattle and _autobattle_player_turns > 0 and stomp_paid:
			bonuses.append({"type": "autobattle", "multiplier": autobattle_exp_bonus, "turns": _autobattle_player_turns})
		if chain_engaged > 1:
			bonuses.append({"type": "chain", "multiplier": chain_reward, "drop_multiplier": chain_drop, "groups": chain_engaged})
			battle_log_message.emit("Chain of %d groups: EXP and gold x%.1f, drops x%.1f" % [chain_engaged, chain_reward, chain_drop])
		# Check for permanent injuries on KO'd party members (25% chance per KO)
		var injuries: Array = []
		for combatant in _ko_this_battle:
			if not is_instance_valid(combatant):
				continue
			if randf() < 0.25:  # 25% chance of injury per KO
				var injury = _roll_permanent_injury(combatant)
				combatant.apply_permanent_injury(injury)
				injuries.append({"name": combatant.combatant_name, "injury": injury})
				battle_log_message.emit("[color=%s]%s sustained a permanent injury: %s (-%d %s)[/color]" % [
					AccessibilityPalette.penalty_bbcode(), combatant.combatant_name, injury["description"], injury["penalty"], injury["stat"].capitalize()])

		_battle_results = {
			"low_water_pct": _battle_low_water_pct,
			"anyone_fell": not _ko_this_battle.is_empty(),
			"char_results": char_results,
			"bonuses": bonuses,
			"base_exp": base_exp,
			"total_gold": total_gold,
			"item_drops": item_drops,
			"stolen_items": _stolen_items,
			"injuries": injuries,
			"total_multiplier": reward_multiplier * (one_shot_exp_bonus * autobattle_exp_bonus if stomp_paid else 1.0) * chain_reward,
			"one_shot_rank": _get_one_shot_rank(_setup_turns_used) if _one_shot_achieved else "",
			"exp_granted_max": char_results.reduce(func(acc, r): return maxi(acc, int(r.get("exp_gained", 0))), 0)
		}

		# Record one-shot in save system if achieved
		var monster_ids: Array = []
		for enemy in enemy_party:
			var monster_type = enemy.get_meta("monster_type", "")
			if not monster_type.is_empty() and monster_type not in monster_ids:
				monster_ids.append(monster_type)

		if _one_shot_achieved:
			var rank = _get_one_shot_rank(_setup_turns_used)
			var save_system = get_node_or_null("/root/SaveSystem")
			if save_system and save_system.has_method("record_one_shot"):
				save_system.record_one_shot(monster_ids, rank, _setup_turns_used)

		# Record autobattle victory in save system if achieved
		if _full_autobattle and _autobattle_player_turns > 0:
			var save_system = get_node_or_null("/root/SaveSystem")
			if save_system and save_system.has_method("record_autobattle_victory"):
				save_system.record_autobattle_victory(monster_ids, _autobattle_player_turns, autobattle_exp_bonus)
	else:
		current_state = BattleState.DEFEAT

	# Tick 416: removed the dead battle_actions_logged signal emit.
	# The autogrind path at GameLoop:4185 already calls
	# _summarize_battle_actions() and feeds it directly into
	# AutogrindSystem.update_learned_patterns.

	# Boss gloat — fire-and-forget, exactly one line: the LLM's if in time, else the scripted one (GLOAT_WAIT_SEC).
	_dispatch_boss_gloat(victory)

	## An in-fight bark would keep talking over the results. Stop it before the victory line starts.
	SoundManager.stop_voice()

	# Party line on victory — one PC speaks first; cooldown still applies.
	if victory:
		_dispatch_victory_party_line()

	battle_ended.emit(victory)
	_cleanup_battle()


## Catalog reward, unless the spawn stamped a scaled override (field elites).
func _authored_reward(enemy, monsters_data: Dictionary, key: String, missing_fallback: int) -> int:
	if not is_instance_valid(enemy):
		return missing_fallback
	if enemy.has_meta(key):
		return int(enemy.get_meta(key))
	var mt := str(enemy.get_meta("monster_type", "")) if enemy.has_meta("monster_type") else ""
	if monsters_data.has(mt):
		return int((monsters_data[mt] as Dictionary).get(key, missing_fallback))
	return missing_fallback


func _get_battle_reward_multiplier() -> float:
	"""Get reward multiplier from defeated enemies (for rare encounters)"""
	var max_multiplier = 1.0
	for enemy in enemy_party:
		## The spawner records it as meta; the `_enemy_data` read below was never written by anything, so the bonus never paid.
		if is_instance_valid(enemy) and enemy.has_meta("reward_multiplier"):
			max_multiplier = max(max_multiplier, float(enemy.get_meta("reward_multiplier")))
			continue
		# Check if enemy has reward_multiplier in their data
		if is_instance_valid(enemy) and enemy.has_method("get") and enemy.get("_enemy_data"):
			var data = enemy.get("_enemy_data")
			if data is Dictionary and data.has("reward_multiplier"):
				max_multiplier = max(max_multiplier, data["reward_multiplier"])
	return max_multiplier


## The party a battle UI should draw: this battle's own members, else the scene's; freed members skipped (a scene freed before end_battle leaves player_party stale).
func live_party_or(fallback: Array) -> Array:
	var live: Array = player_party.filter(func(m): return is_instance_valid(m))
	if not live.is_empty():
		return live
	return fallback.filter(func(m): return is_instance_valid(m))

## Disconnect every died/doom_ticked listener start_battle connected, via the cached bound Callables (is_connected with the unbound method silently no-ops). Walks the maps, not all_combatants, so it also finds a previous battle's combatants.
func _disconnect_combatant_signals() -> void:
	for combatant in _died_callbacks.keys():
		## A freed combatant would abort this loop, skipping the clears below
		if not is_instance_valid(combatant):
			continue
		var cb = _died_callbacks[combatant]
		if cb and combatant.died.is_connected(cb):
			combatant.died.disconnect(cb)
	for combatant in _doom_callbacks.keys():
		if not is_instance_valid(combatant):
			continue
		var dcb = _doom_callbacks[combatant]
		if dcb and combatant.has_signal("doom_ticked") and combatant.doom_ticked.is_connected(dcb):
			combatant.doom_ticked.disconnect(dcb)
	for combatant in _hp_callbacks.keys():
		if not is_instance_valid(combatant):
			continue
		var hcb = _hp_callbacks[combatant]
		if hcb and combatant.has_signal("hp_changed") and combatant.hp_changed.is_connected(hcb):
			combatant.hp_changed.disconnect(hcb)
	for combatant in _cadence_callbacks.keys():
		if not is_instance_valid(combatant):
			continue
		var ccb = _cadence_callbacks[combatant]
		if ccb and combatant.status_added.is_connected(ccb):
			combatant.status_added.disconnect(ccb)
	_died_callbacks.clear()
	_doom_callbacks.clear()
	_hp_callbacks.clear()
	_cadence_callbacks.clear()


func _cleanup_battle() -> void:
	"""Clean up battle state"""
	_disconnect_combatant_signals()

	player_party.clear()
	enemy_party.clear()
	all_combatants.clear()
	selection_order.clear()
	pending_actions.clear()
	execution_order.clear()
	selection_index = 0
	current_combatant = null
	_filling_repeat = false
	_booked_how = ""
	volatility = null
	# state stuck at VICTORY/DEFEAT forever without this — every != INACTIVE gate (toasts, spotlight reconcile) read "in battle" for the rest of the session
	current_state = BattleState.INACTIVE


## Round management
## The one weakness that is live now, by ear: each color stops on its own sound.
const PRISM_CUES := {"fire": "beat_prism_fire", "ice": "beat_prism_ice", "lightning": "beat_prism_lightning", "holy": "beat_prism_holy"}


## Rotate cycling weaknesses (mage duel's prismatic construct) — one element live at a time, shifting every weakness_cycle_turns rounds
func _apply_weakness_cycles() -> void:
	if EncounterSystem == null or EncounterSystem.monster_database.is_empty():
		return
	for enemy in enemy_party:
		if enemy == null or not is_instance_valid(enemy) or not enemy.is_alive:
			continue
		var mt: String = str(enemy.get_meta("monster_type", "")) if enemy.has_meta("monster_type") else ""
		var mdata: Dictionary = EncounterSystem.monster_database.get(mt, {})
		var cycle: Array = mdata.get("weakness_cycle", [])
		if cycle.is_empty():
			continue
		var every: int = maxi(1, int(mdata.get("weakness_cycle_turns", 1)))
		var idx: int = int(float(maxi(0, current_round - 1)) / float(every)) % cycle.size()
		var active: String = str(cycle[idx])
		if enemy.elemental_weaknesses.size() == 1 and enemy.elemental_weaknesses[0] == active:
			continue
		enemy.elemental_weaknesses.clear()
		enemy.elemental_weaknesses.append(active)
		SoundManager.play_sequence_beat(str(PRISM_CUES.get(active, "")))
		battle_log_message.emit("[color=cyan]%s's prism rotates — now vulnerable to %s![/color]" % [enemy.combatant_name, active.to_upper()])
		if current_round % 3 == 2:  # its first turn of the core, then every third: a lesson, not a refrain
			_speak_cue(enemy, "aspect_shift")


## msg 2805 cycle 18: Mordaine phase-2 Calibrant recalibrate. Struktured verdict: "Mordaine too easy" — she's the sorceress-usurper + first mask of the Calibrant, so meta-aware mechanics fit her identity better than stat inflation. Trigger: first time she crosses 50% HP in a battle. Effect: she swaps her weakness element (data-authored) with a resistance element via monster_data.calibrant_recalibrate_swap. Player was leaning into holy → she resists it, exposes a new weakness they must pivot to. Latched one-shot per battle via meta flag.
## Data-driven boss phases that CHANGE the fight instead of scaling it. Party power is flat
## L20->L28, so extra HP buys length, not difficulty — a boss escalates by swapping its kit and
## its elemental profile. Authored as monster_data.phase_faces[]; generic, not Calibrant-only.
func _maybe_advance_boss_face() -> void:
	if EncounterSystem == null or EncounterSystem.monster_database.is_empty():
		return
	for enemy in enemy_party:
		if enemy == null or not is_instance_valid(enemy) or not enemy.is_alive:
			continue
		var mt: String = str(enemy.get_meta("monster_type", "")) if enemy.has_meta("monster_type") else ""
		if mt == "":
			continue
		var faces: Variant = EncounterSystem.monster_database.get(mt, {}).get("phase_faces", null)
		if not (faces is Array) or (faces as Array).is_empty() or enemy.max_hp <= 0:
			continue
		var pct: float = 100.0 * float(enemy.current_hp) / float(enemy.max_hp)
		var idx: int = int(enemy.get_meta("_boss_face_index", 0))
		var landed: int = -1
		# A single big hit can cross two thresholds; land on the LAST one rather than
		# firing every intervening face's line in the same frame.
		while idx < (faces as Array).size() and pct <= float((faces as Array)[idx].get("below_pct", 0.0)):
			landed = idx
			idx += 1
		if landed < 0:
			continue
		enemy.set_meta("_boss_face_index", idx)
		_apply_boss_face(enemy, (faces as Array)[landed])


func _apply_boss_face(enemy: Combatant, face: Dictionary) -> void:
	var abilities: Array = face.get("abilities", [])
	if not abilities.is_empty() and enemy.job is Dictionary:
		var swapped: Array = []
		for a in abilities:
			swapped.append(str(a))
		enemy.job["abilities"] = swapped
	if face.has("weaknesses"):
		enemy.elemental_weaknesses.clear()
		for w in face["weaknesses"]:
			enemy.elemental_weaknesses.append(str(w))
	if face.has("resistances"):
		enemy.elemental_resistances.clear()
		for r in face["resistances"]:
			enemy.elemental_resistances.append(str(r))
	# Phase break clears buffs, matching the Masterite escalation convention.
	enemy.active_buffs.clear()
	_apply_face_stat_scale(enemy, face)
	var face_name: String = str(face.get("name", "another face"))
	var entering: String = _signature_narration(enemy, str(face.get("signature", "")), "telegraph")
	battle_log_message.emit("[color=magenta]✦ %s[/color]" % entering if entering != "" \
		else "[color=magenta]✦ %s takes the face of %s.[/color]" % [enemy.combatant_name, face_name])
	var line: String = str(face.get("line", ""))
	if line != "":
		battle_log_message.emit("[color=magenta]%s[/color]" % line)
	var face_sig: String = str(face.get("signature", ""))
	if face_sig != "":
		enemy.set_meta("_face_signature", face_sig)
		_signature_say(enemy, face_sig, "telegraph")
	_apply_face_win_condition(face, face_name)
	boss_face_changed.emit(enemy, face_name, face)


## A face may scale stats on entry (Pyrroth's Inferno Rage: {"speed": 1.5}); unknown or non-numeric keys are skipped.
func _apply_face_stat_scale(enemy: Combatant, face: Dictionary) -> void:
	var scale: Variant = face.get("stat_scale", null)
	if not (scale is Dictionary):
		return
	for stat in scale:
		var key := str(stat)
		if not (key in enemy) or not (typeof(enemy.get(key)) in [TYPE_INT, TYPE_FLOAT]):
			continue
		var v: float = float(enemy.get(key)) * float(scale[stat])
		enemy.set(key, int(round(v)) if typeof(enemy.get(key)) == TYPE_INT else v)


## A face may change what WINNING means, not just what the boss hits for. Opt-in and inert:
## a face with no `win_condition` key leaves _win_condition exactly as it was, so every boss
## shipped today behaves identically. Authored per-face, so enabling it is one JSON field.
##
## Party power is FLAT across W2-W6 (damage/round 1044 at L20 vs 1049 at L28, measured — one
## equipment catalog covers the game), so more boss HP buys LENGTH, not difficulty. A fight
## gets harder by changing what the player must DO. That is what this is for.
func _apply_face_win_condition(face: Dictionary, face_name: String) -> void:
	var wc: Variant = face.get("win_condition", null)
	if not (wc is Dictionary) or (wc as Dictionary).is_empty():
		return
	_win_condition = (wc as Dictionary).duplicate(true)
	_reset_win_condition_arms()
	battle_log_message.emit("[color=magenta]The terms change: %s.[/color]" % _describe_win_condition())


## Both live arms LATCH, so a naive reassign hands the new phase a pre-satisfied condition.
## survive_turns compares absolute current_round; at round 12 a "survive 3" phase is already
## won. status_threshold reads a `_<status>_stacks` meta that the previous phase filled.
func _reset_win_condition_arms() -> void:
	# survive_turns: stamp the phase's start so the evaluator can count FROM here. Absent on
	# every Spotlight Duel's condition, where the baseline is correctly 0 (the battle start).
	_win_condition["_since_round"] = current_round
	var status_name: String = str(_win_condition.get("status", ""))
	if status_name != "":
		var meta_key: String = "_" + status_name + "_stacks"
		for e in enemy_party:
			if e != null and is_instance_valid(e) and e.has_meta(meta_key):
				e.set_meta(meta_key, 0)


## How far a duel that is not won by damage has come, for the enemy panel: "Hold out 3/7", "Swayed 1/3". "" when health is what counts.
## Rounds are counted as LASTED: a duel to round eight is won as that round begins, so seven are lasted, 0/7 at the first and full at the win.
## A duel's terms are shown before start_battle resets the round, so the count read "Hold out 5/7" off the last fight (#1255): start them at round 0.
func set_duel_terms(terms: Dictionary) -> void:
	_win_condition = terms
	current_round = 0


func duel_goal(enemy: Combatant) -> String:
	var need: int = int(_win_condition.get("value", 0))
	if need <= 0:
		return ""
	match str(_win_condition.get("type", "")):
		"survive_turns":
			var first: int = 0 if _win_condition.has("_since_round") else 1
			var lasted: int = current_round - int(_win_condition.get("_since_round", 0)) - first
			return "Hold out %d/%d" % [clampi(lasted, 0, need - first), need - first]
		"status_threshold":
			var status_name: String = str(_win_condition.get("status", ""))
			if status_name != "":
				return "%s %d/%d" % [status_name.capitalize(), clampi(int(enemy.get_meta("_%s_stacks" % status_name, 0)), 0, need), need]
	return ""


func _describe_win_condition() -> String:
	match str(_win_condition.get("type", "")):
		"survive_turns":
			return "survive %d more turns" % int(_win_condition.get("value", 0))
		"status_threshold":
			return "land %d %s" % [int(_win_condition.get("value", 1)), str(_win_condition.get("status", ""))]
		"withhold_attack":
			return "win without attacking"
		"arbiter_ladder":
			return "answer the ladder"
		_:
			return "defeat it"


func _maybe_trigger_mordaine_recalibrate() -> void:
	if EncounterSystem == null or EncounterSystem.monster_database.is_empty():
		return
	for enemy in enemy_party:
		if enemy == null or not is_instance_valid(enemy) or not enemy.is_alive:
			continue
		var mt: String = str(enemy.get_meta("monster_type", "")) if enemy.has_meta("monster_type") else ""
		if mt == "":
			continue
		var mdata: Dictionary = EncounterSystem.monster_database.get(mt, {})
		var swap: Variant = mdata.get("calibrant_recalibrate_swap", null)
		if not (swap is Dictionary) or (swap as Dictionary).is_empty():
			continue
		if enemy.has_meta("_calibrant_recalibrated"):
			continue
		if enemy.max_hp <= 0 or enemy.current_hp * 2 > enemy.max_hp:
			continue
		enemy.set_meta("_calibrant_recalibrated", true)
		var out_weakness: String = str((swap as Dictionary).get("weakness_out", ""))
		var in_weakness: String = str((swap as Dictionary).get("weakness_in", ""))
		if out_weakness != "":  # she may have adapted this weakness away already; the line below still says RESISTED
			enemy.elemental_weaknesses.erase(out_weakness)
			if not (out_weakness in enemy.elemental_resistances):
				enemy.elemental_resistances.append(out_weakness)
		if in_weakness != "":
			if in_weakness in enemy.elemental_resistances:
				enemy.elemental_resistances.erase(in_weakness)
			if not (in_weakness in enemy.elemental_weaknesses):
				enemy.elemental_weaknesses.append(in_weakness)
		battle_log_message.emit("[color=magenta]✦ %s RECALIBRATES the field.[/color] %s is now RESISTED. %s is the exposed thread. Adapt." % [
			enemy.combatant_name,
			out_weakness.capitalize() if out_weakness != "" else "The favored element",
			in_weakness.capitalize() if in_weakness != "" else "A new element",
		])
		var line: String = str((swap as Dictionary).get("boss_line", ""))
		if line != "":
			battle_log_message.emit("[color=cyan]%s: \"%s\"[/color]" % [enemy.combatant_name, line])


## A boss's signature cast says its line: a brand landing (telegraph), a brand detonating (hit), an eruption braced (counter) or not (hit).
func _say_signature_cast(caster: Combatant, ability: Dictionary, braced: bool, detonated: bool) -> void:
	if caster == null or not is_instance_valid(caster) or not (caster in enemy_party):
		return
	var aid := str(ability.get("id", ""))
	if detonated and _signature_say(caster, Combatant.EMBER_BRAND, "hit"):
		return
	if aid == Combatant.EMBER_BRAND:
		_signature_say(caster, aid, "telegraph")
	elif not _ultimate_config(ability).is_empty():
		_signature_say(caster, aid, "counter" if braced else "hit")


## Ember Brand's second counter (struktured 2026-11-30): ice landing on an enemy douses every brand on the party.
func _douse_ember_brands(target: Combatant, amount: int, _is_crit: bool, element: String, _elemental_mod: float) -> void:
	if element != "ice" or amount <= 0 or target == null or not is_instance_valid(target) or not (target in enemy_party):
		return
	var doused: Array[String] = []
	for p in player_party:
		if p != null and is_instance_valid(p) and p.has_status(Combatant.EMBER_BRAND):
			p.remove_status(Combatant.EMBER_BRAND)
			doused.append(p.combatant_name)
	if not doused.is_empty():
		battle_log_message.emit("[color=cyan]The cold reaches the brand. %s's ember gutters out.[/color]" % ", ".join(doused))
		_signature_say(target, Combatant.EMBER_BRAND, "counter")


## Advance, group attacks, and the round-start tick never reached the ordinary-action phase poll, so an overkill crossing kept the old face.
func _poll_boss_phase_triggers() -> void:
	_maybe_trigger_mordaine_recalibrate()
	_maybe_advance_boss_face()


func _start_new_round() -> void:
	"""Start a new round of combat"""
	current_round += 1
	selection_index = 0
	pending_actions.clear()
	execution_order.clear()
	_ko_dropped_actors.clear()
	_apply_weakness_cycles()
	_rearm_lens_ap_echo()

	# Reset combatants for new round and tick buff/debuff durations
	for combatant in all_combatants:
		if combatant.is_alive:
			combatant.end_turn()
			combatant.reset_for_new_round()
	_poll_guard_cues()

	## Tick 438: passive MP regen — wires mp_recovery's
	## meta_effects.mp_regen_percent (5% per round) into the round
	## start so the passive's "Recover 5% MP at end of each turn"
	## promise actually fires. Pre-fix the meta_effect was authored
	## but no code path read it. Sums across multiple mp_regen
	## passives a future Scriptweaver build might stack.
	for combatant in all_combatants:
		if not combatant.is_alive:
			continue
		_apply_passive_mp_regen(combatant)

	## Tick 456: lingering eidolons. abilities.json authors
	## summon_duration on the four summoner eidolons (ifrit/shiva/
	## ramuh/bahamut) and Pyrroth's Royal Summon etc. Pre-tick the
	## field was unread — the eidolon hit once and vanished, no
	## "lingers for N turns" payoff. Now each summoner with a live
	## _summon_followup meta fires a reduced-damage follow-up hit
	## on all opposing enemies at the start of each new round.
	## summon_boost.summon_duration_bonus extends remaining_turns
	## at setup time so the bonus shows up at the next tick.
	for combatant in all_combatants:
		if not combatant.is_alive:
			continue
		_tick_summon_followup(combatant)

	# Apply corruption effects from enemies that carry them
	_apply_corruption_effects_on_round_start()

	## Tick 426: optimization_itself.strip_buffs — runs each round
	## if the enemy is alive. monsters.json authored:
	##   special_behavior: {strip_buffs: true, strip_buffs_per_turn: 1, ...}
	## Pre-fix nothing read these — the "buffs are unnecessary
	## overhead to be eliminated" gimmick was pure flavor.
	_apply_strip_buffs_on_round_start()

	# Poison and eidolon ticks above can cross a face. Poll before anyone picks from the old kit.
	_poll_boss_phase_triggers()

	## A tick can drop the last boss before anyone picks; the menu was opening on a corpse and the win waited on a command.
	var players_standing := _party_is_standing()
	var enemies_standing := enemy_party.any(func(e): return is_instance_valid(e) and e.is_alive)
	if not enemies_standing and players_standing:
		_casualty_outside_execution = true
	if _check_victory_conditions():
		return
	_casualty_outside_execution = false

	## Victory is tested first on purpose: a kill landing on the last legal round still wins.
	if _resolve_if_going_nowhere():
		return

	# Calculate selection order (players first, then enemies, sorted by speed)
	_calculate_selection_order()

	_music_mechanics_round_start()  # #502: latch this round's music mood, maybe a Muse cameo
	round_started.emit(current_round)
	_start_selection_phase()


## Living HP on one side. The dead contribute 0, so a side's total falls as its members drop.
func _side_hp_total(side: Array) -> int:
	var total: int = 0
	for c in side:
		if c != null and is_instance_valid(c) and c.is_alive:
			total += int(c.current_hp)
	return total


## True when this battle has just been ended because it was never going to end on its own.
## A new low on one side means THAT side is losing, i.e. somebody is making progress; no new low
## anywhere for STALEMATE_ROUNDS means nobody can, which is what a heal loop and a wrong-element
## party both look like. end_battle(false) with survivors is the flee path, not the wipe path —
## GameLoop discriminates on survivors — so a deadlock returns the player to the map, not a game over.
func _resolve_if_going_nowhere() -> bool:
	var enemy_hp: int = _side_hp_total(enemy_party)
	var player_hp: int = _side_hp_total(player_party)
	var progressed: bool = false
	if _lowest_enemy_hp_total < 0 or enemy_hp < _lowest_enemy_hp_total:
		_lowest_enemy_hp_total = enemy_hp
		progressed = true
	if _lowest_player_hp_total < 0 or player_hp < _lowest_player_hp_total:
		_lowest_player_hp_total = player_hp
		progressed = true
	_rounds_since_progress = 0 if progressed else _rounds_since_progress + 1

	## An authored win condition is allowed an unusual damage flow — withhold_attack WANTS zero
	## progress — so the deadlock test is skipped for those and only the hard cap applies.
	var deadlocked: bool = _win_condition.is_empty() and _rounds_since_progress >= STALEMATE_ROUNDS
	var capped: bool = current_round > MAX_ROUNDS
	if not deadlocked and not capped:
		_warn_once_if_stalling()
		return false

	var why: String = "hit MAX_ROUNDS=%d" % MAX_ROUNDS
	if deadlocked:
		why = "deadlocked for %d rounds" % _rounds_since_progress
	print("[BATTLE] Battle %s — disengaging. enemy HP %d, party HP %d" % [why, enemy_hp, player_hp])
	push_warning("[BattleManager] Battle %s at round %d — ending as a disengage; the party may be undertuned, or the enemy has a heal/regen loop nothing in the party's kit can out-damage" % [why, current_round])
	battle_log_message.emit("[color=gray]Neither side can finish this. The party disengages.[/color]")
	end_battle(false)
	return true


## One line, once per battle, while the player can still act on it.
func _warn_once_if_stalling() -> void:
	if _stall_warning_sent or current_round < MAX_ROUNDS - STALL_WARNING_LEAD:
		return
	_stall_warning_sent = true
	battle_log_message.emit("[color=%s]This fight is going nowhere. Change tactics or flee — it will not last much longer.[/color]" % AccessibilityPalette.penalty_bbcode())


## Tick 426: scan the alive enemy_party for monsters with
## special_behavior.strip_buffs and strip strip_buffs_per_turn random
## buffs from the player party each round. Skips silently when no
## qualifying enemy or no buffed party member exists.
func _apply_strip_buffs_on_round_start() -> void:
	if enemy_party.is_empty():
		return
	# Sum strip counts across ALL alive flagged enemies (multiple
	# optimization_itself in one party would stack).
	var total_strips: int = 0
	for enemy in enemy_party:
		if enemy == null or not is_instance_valid(enemy) or not enemy.is_alive:
			continue
		if not enemy.has_method("get_meta"):
			continue
		var monster_type: String = enemy.get_meta("monster_type", "")
		if monster_type == "":
			continue
		if not (EncounterSystem and EncounterSystem.monster_database.has(monster_type)):
			continue
		var data: Dictionary = EncounterSystem.monster_database[monster_type]
		var sb: Variant = data.get("special_behavior", {})
		if not (sb is Dictionary):
			continue
		if not bool(sb.get("strip_buffs", false)):
			continue
		total_strips += max(1, int(sb.get("strip_buffs_per_turn", 1)))
	if total_strips <= 0:
		return
	# Build pool of (party_member, buff_index) pairs from buffed alive PCs.
	var candidates: Array = []
	for member in player_party:
		if member == null or not is_instance_valid(member) or not member.is_alive:
			continue
		if not ("active_buffs" in member):
			continue
		for i in range(member.active_buffs.size()):
			if Combatant.is_formation_stance(member.active_buffs[i]):
				continue
			candidates.append([member, i])
	if candidates.is_empty():
		return
	# Strip up to total_strips random buffs from the pool. Each strip
	# may invalidate later indices in the same member's buff list, so
	# we re-scan candidates after each removal to keep indices fresh.
	var stripped_count: int = 0
	while stripped_count < total_strips and not candidates.is_empty():
		var pick: Array = candidates[randi() % candidates.size()]
		var member: Combatant = pick[0]
		var buff_idx: int = pick[1]
		if buff_idx < member.active_buffs.size():
			var buff_label: String = StatusNames.buff_label(member.active_buffs[buff_idx])
			member.active_buffs.remove_at(buff_idx)
			member.recalculate_stats() if member.has_method("recalculate_stats") else null
			battle_log_message.emit("[color=cyan]Optimization removes %s from %s — overhead eliminated.[/color]" % [buff_label, member.combatant_name])
			stripped_count += 1
		# Re-scan to keep indices in sync after a removal.
		candidates.clear()
		for m in player_party:
			if m == null or not is_instance_valid(m) or not m.is_alive:
				continue
			if not ("active_buffs" in m):
				continue
			for i in range(m.active_buffs.size()):
				if Combatant.is_formation_stance(m.active_buffs[i]):
					continue
				candidates.append([m, i])


## Tick 438: read mp_regen_percent meta_effect across all equipped
## passives and restore MP. Sums across multiple sources so future
## stacked passives all contribute. Floors at 1 MP when any regen
## is active so a tiny percent on a low max_mp doesn't round to 0.
func _apply_passive_mp_regen(combatant: Combatant) -> void:
	if combatant == null or not is_instance_valid(combatant):
		return
	if not ("equipped_passives" in combatant) or not (combatant.equipped_passives is Array):
		return
	var ps: Node = get_node_or_null("/root/PassiveSystem")
	if ps == null:
		return
	var total_pct: float = 0.0
	for passive_id in combatant.equipped_passives:
		var passive: Dictionary = ps.get_passive(str(passive_id))
		if passive.is_empty():
			continue
		var me: Variant = passive.get("meta_effects", {})
		if not (me is Dictionary):
			continue
		total_pct += float(me.get("mp_regen_percent", 0.0))
	if total_pct <= 0.0:
		return
	var amount: int = max(1, int(round(combatant.max_mp * total_pct)))
	var restored: int = combatant.restore_mp(amount)
	if restored > 0:
		mp_restored.emit(combatant, restored)


## Tick 456: fire the lingering-eidolon follow-up. Reads
## _summon_followup meta set by _execute_magic_ability for summon-
## type abilities, applies a reduced-multiplier elemental hit on
## all opposing combatants, and decrements remaining_turns. Clears
## the meta when remaining hits 0 so subsequent summons (or none)
## get a clean slate. summon_boost passive's summon_duration_bonus
## was already baked into remaining_turns at setup time.
## Play the spotlight miniboss identity SFX (bone rattle, prismatic
## shatter, courtly rebuff…) once at first-action. cowir-sfx msg 2165
## surfaced monsters.json's `signature_sfx` field with zero readers —
## 5 W1 spotlight bosses declared identity hits that never played.
## Fires once per battle per combatant; static _signature_fired meta
## flag guards re-fire (dies with the combatant).
func _maybe_play_signature_sfx(combatant: Combatant) -> void:
	if combatant == null or not is_instance_valid(combatant):
		return
	if combatant.get_meta("_signature_fired", false):
		return
	if not combatant.has_meta("monster_type"):
		return
	if EncounterSystem == null or EncounterSystem.monster_database.is_empty():
		return
	var monster_id: String = str(combatant.get_meta("monster_type"))
	var sfx: String = str(EncounterSystem.monster_database.get(monster_id, {}).get("signature_sfx", ""))
	if sfx == "":
		return
	combatant.set_meta("_signature_fired", true)
	if SoundManager:
		SoundManager.play_battle(sfx)


## Sibling of _maybe_play_signature_sfx above. The signature half was wired when cowir-sfx surfaced
## it; victory_sfx was authored in the same rows and left with no reader — 5 real .ogg files.
func victory_cue_for(enemies: Array, fallback: String = "victory_stinger") -> String:
	if EncounterSystem == null or EncounterSystem.monster_database.is_empty():
		return fallback
	for e in enemies:
		if e == null or not is_instance_valid(e) or not e.has_meta("monster_type"):
			continue
		var cue: String = str(EncounterSystem.monster_database.get(str(e.get_meta("monster_type")), {}).get("victory_sfx", ""))
		if cue != "":
			return cue
	return fallback


func _tick_summon_followup(combatant: Combatant) -> void:
	if combatant == null or not is_instance_valid(combatant) or not combatant.is_alive:
		return
	if not combatant.has_meta("_summon_followup"):
		return
	var meta_val: Variant = combatant.get_meta("_summon_followup")
	if not (meta_val is Dictionary):
		combatant.remove_meta("_summon_followup")
		return
	var followup: Dictionary = meta_val
	var remaining: int = int(followup.get("remaining_turns", 0))
	if remaining <= 0:
		combatant.remove_meta("_summon_followup")
		return
	var element: String = str(followup.get("element", ""))
	var multiplier: float = float(followup.get("multiplier", 0.5))
	var base: int = combatant.get_buffed_stat("magic", combatant.magic)
	var damage: int = max(1, int(round(base * multiplier)))
	var opponents: Array[Combatant] = enemy_party if combatant in player_party else player_party
	var hit_any: bool = false
	for target in opponents:
		if target == null or not is_instance_valid(target) or not target.is_alive:
			continue
		var dealt: int = 0
		if element != "":
			dealt = target.take_elemental_damage(damage, element)
		else:
			dealt = target.take_damage(damage, true)
		var elem_text: String = element if element != "" else "magic"
		battle_log_message.emit("[color=cyan]The summon lingers — %s takes %d %s damage![/color]" % [target.combatant_name, dealt, elem_text])
		damage_dealt.emit(target, dealt, false, element, 1.0)
		hit_any = true
	followup["remaining_turns"] = remaining - 1
	if followup["remaining_turns"] <= 0:
		combatant.remove_meta("_summon_followup")
	else:
		combatant.set_meta("_summon_followup", followup)


func _apply_corruption_effects_on_round_start() -> void:
	"""Apply per-round corruption effects from enemies that carry them.
	time_distortion: randomize a corruption enemy's speed modifier each round.
	stat_drain: reduce all alive player stats by 1% per round (permanent within battle)."""
	# Collect all active corruption effects across the live enemy party
	var active_effects: Array = []
	for enemy in enemy_party:
		if enemy.is_alive and enemy.has_meta("corruption_effects"):
			var effects = enemy.get_meta("corruption_effects", [])
			for eff in effects:
				if eff not in active_effects:
					active_effects.append(eff)

	if active_effects.is_empty():
		return

	# time_distortion: enemy speed shifts ±30% each round
	if "time_distortion" in active_effects:
		for enemy in enemy_party:
			if enemy.is_alive and enemy.has_meta("corruption_effects") and \
					"time_distortion" in enemy.get_meta("corruption_effects", []):
				if not enemy.has_meta("_base_speed"):
					enemy.set_meta("_base_speed", enemy.speed)
				var base_speed = enemy.get_meta("_base_speed")
				var shift = randf_range(-0.3, 0.3)
				enemy.speed = maxi(1, int(base_speed * (1.0 + shift)))
		battle_log_message.emit("[color=cyan]Time distorts — enemy speeds fluctuate![/color]")

	# stat_drain: all living party members lose 1% of each stat per round (min 1)
	if "stat_drain" in active_effects:
		for member in player_party:
			if member.is_alive:
				if not member.has_meta("_drain_base"):
					member.set_meta("_drain_base", {"attack": member.attack, "defense": member.defense, "magic": member.magic})
				member.attack = maxi(1, member.attack - maxi(1, int(member.attack * 0.01)))
				member.defense = maxi(1, member.defense - maxi(1, int(member.defense * 0.01)))
				member.magic = maxi(1, member.magic - maxi(1, int(member.magic * 0.01)))
		battle_log_message.emit("[color=purple]Corruption seeps in — party stats erode![/color]")

	## Tick 179: surface authored-but-unimplemented corruption
	## effects. GameState._apply_random_corruption_effect adds these
	## to corruption_effects; push_warning makes any missing runtime
	## handler LOUD in CI/test runs (CLAUDE.md principle #7: silent
	## failures are worse than crashes). Now-handled effects are off
	## this list: encounter_surge (OverworldController._check_encounter),
	## visual_glitch (BattleScene._on_round_started_corruption_glitch).
	## 2026-07-10: bp_instability (AP-gain jitter, _tick round start) and
	## ability_corruption (10% player-cast misfire, _execute_ability) are
	## now WIRED — the corruption roster is fully implemented. The loud-warn
	## stays as a ratchet for any FUTURE effect added without a handler.
	for unimplemented in []:
		if unimplemented in active_effects:
			push_warning("[BattleManager] corruption effect '%s' is in active_effects but has NO runtime handler — added in GameState._apply_random_corruption_effect but never consumed" % unimplemented)


## stat_drain is "permanent within battle": the stats each member had before its first drain, put back as the battle ends.
static func undo_stat_drain(party: Array) -> void:
	for m in party:
		if is_instance_valid(m) and m.has_meta("_drain_base"):
			var base: Dictionary = m.get_meta("_drain_base")
			m.attack = int(base["attack"])
			m.defense = int(base["defense"])
			m.magic = int(base["magic"])
			m.remove_meta("_drain_base")


func _calculate_selection_order() -> void:
	"""Calculate order for action selection (players select first)"""
	var alive_players: Array[Combatant] = []
	var alive_enemies: Array[Combatant] = []

	# is_instance_valid first — a freed entry makes `.is_alive` a SCRIPT ERROR that ABORTS this function, leaving selection_order stale instead of rebuilt.
	for c in player_party:
		if is_instance_valid(c) and c.is_alive:
			alive_players.append(c)
	for c in enemy_party:
		if is_instance_valid(c) and c.is_alive:
			alive_enemies.append(c)

	# Faster effective speed selects first — haste and slow live in buffs, not the raw field.
	alive_players.sort_custom(func(a, b): return a.get_buffed_stat("speed", a.speed) > b.get_buffed_stat("speed", b.speed))
	alive_enemies.sort_custom(func(a, b): return a.get_buffed_stat("speed", a.speed) > b.get_buffed_stat("speed", b.speed))

	# Players select first, then enemies
	selection_order.clear()
	selection_order.append_array(alive_players)
	selection_order.append_array(alive_enemies)


## Selection Phase
func _start_selection_phase() -> void:
	"""Start the selection phase where all combatants choose actions"""
	current_state = BattleState.SELECTION_PHASE
	selection_index = 0
	selection_phase_started.emit()
	_process_next_selection()


func _process_next_selection() -> void:
	"""Move to the next combatant's selection"""
	# Skip combatants with AP debt
	while selection_index < selection_order.size():
		current_combatant = selection_order[selection_index]
		# Observed throwing in the suite: aborting here wedges the selection phase mid-loop — nothing advances and no state changes.
		if not is_instance_valid(current_combatant):
			selection_index += 1
			continue
		if current_combatant.is_alive:
			# Check for AP debt
			if current_combatant.current_ap < 0:
				# Pay AP debt, skip selection
				current_combatant.gain_ap(1)
				print("%s is paying AP debt (%d -> %d)" % [
					current_combatant.combatant_name,
					current_combatant.current_ap - 1,
					current_combatant.current_ap
				])
				## ⛔ THE TURN VANISHED WITH NO EXPLANATION. Advance is sold on "can go into debt"
				## (CLAUDE.md) and the debt is PAID IN TURNS here — the combatant is skipped entirely.
				## That was a print() only, so a player who queued four actions watched their character
				## be passed over with nothing saying why or for how much longer. The Go Back handler
				## twenty lines down already emits for the SAME condition, with the comment "either way
				## the player needs to see why" — the engine knew, in the less important place.
				var _owed: int = -current_combatant.current_ap
				if _owed > 0:
					battle_log_message.emit("[color=%s]%s is paying down Advance — %d turn%s still owed.[/color]" % [
						AccessibilityPalette.penalty_bbcode(), current_combatant.combatant_name,
						_owed, "" if _owed == 1 else "s"])
				else:
					battle_log_message.emit("[color=cyan]%s's Advance debt is settled — they act next turn.[/color]" % current_combatant.combatant_name)
				selection_index += 1
				continue
			break
		selection_index += 1

	# Check if selection is complete
	if selection_index >= selection_order.size():
		_filling_repeat = false
		_start_execution_phase()
		return

	# Start this combatant's selection
	current_combatant.start_turn()

	# Natural AP gain: +1 AP at start of each turn.
	# bp_instability (corruption): the gain jitters 0/+1/+2 for PLAYER turns — the resource economy itself is corrupted (symmetric chaos, not a drain)
	var ap_gain := 1
	if current_combatant in player_party and GameState \
			and "corruption_effects" in GameState and "bp_instability" in GameState.corruption_effects:
		var roll := randf()
		ap_gain = 0 if roll < 0.3 else (2 if roll > 0.7 else 1)
		if ap_gain != 1:
			battle_log_message.emit("[color=magenta]%s's AP flickers %s — the economy is corrupted.[/color]" % [current_combatant.combatant_name, "+2" if ap_gain == 2 else "+0"])
			SoundManager.play_battle("corruption_ap_flicker")
	current_combatant.gain_ap(ap_gain)
	print("%s gains +%d AP (natural gain, now AP: %d)" % [current_combatant.combatant_name, ap_gain, current_combatant.current_ap])

	if current_combatant in player_party:
		current_state = BattleState.PLAYER_SELECTING
	else:
		current_state = BattleState.ENEMY_SELECTING

	# A stunned party member was handed the full menu and its pick was thrown away at execution (.758 Skeleton Knight duel).
	if current_combatant in player_party and _held_turn(current_combatant):
		selection_index += 1
		_process_next_selection()
		return

	# Later allies get their AP above, then the remembered action; the first enemy clears this and selects.
	if _filling_repeat:
		if current_combatant in player_party:
			## Already pooled into a repeated group strike queued earlier this round: that is their turn
			## (the menu's group path skips them the same way), so no second action.
			if not _is_pooled_by_pending_group(current_combatant):
				_queue_repeated_action(current_combatant)
			selection_index += 1
			_process_next_selection()
			return
		_filling_repeat = false

	opening_auto_turn = current_combatant in player_party \
			and (is_autobattle_enabled or AutobattleSystem.is_autobattle_enabled(_get_character_id(current_combatant)))
	var menu_was_skipped := opening_auto_turn
	selection_turn_started.emit(current_combatant)
	opening_auto_turn = false

	# Party-line hook: fire on PC turn start (cooldown-gated, opt-in via GameState flag).
	if current_combatant in player_party:
		_maybe_fire_party_line(current_combatant, "turn_start", {})

	# AI selects automatically for enemies and autobattle players
	var char_id = _get_character_id(current_combatant)
	var is_char_autobattle = AutobattleSystem.is_autobattle_enabled(char_id)
	# Spotlight gate: non-lead PCs route through autobattle until their
	# spotlight cutscene fires. GameState.debug_all_pcs_unlocked overrides.
	var is_spotlight_locked = false
	if "autobattle_locked" in current_combatant and current_combatant.autobattle_locked:
		is_spotlight_locked = true
		if GameState and "debug_all_pcs_unlocked" in GameState and GameState.debug_all_pcs_unlocked:
			is_spotlight_locked = false
		# Their own spotlight duel is the moment they're supposed to play —
		# _unlocked flag only fires on victory, so the lock is still on
		# during the duel. Solo player_party ⇒ this IS their spotlight
		# turn, override so the player controls it manually.
		if is_spotlight_locked and player_party.size() == 1 and current_combatant in player_party:
			is_spotlight_locked = false
	# A guest has no manual mode at all: no debug unlock, no solo-duel override, no Start toggle reaches this.
	if is_guest(current_combatant):
		is_spotlight_locked = true
	# Trust gate: player-owned delegation. Separate field so reconciler
	# doesn't wipe it. Same debug override so the "unlock" test bypass
	# clears both sources at once.
	var is_player_trusted = false
	if "player_trust" in current_combatant and current_combatant.player_trust:
		is_player_trusted = true
		if GameState and "debug_all_pcs_unlocked" in GameState and GameState.debug_all_pcs_unlocked:
			is_player_trusted = false

	# Trust option (a): open a short interrupt window before AI takes over
	# so B/cancel = "actually, I want this turn." Skip the window in other
	# auto paths (global autoscript on, spotlight-locked, enemy) — those
	# aren't player-set intent and shouldn't offer a manual override here.
	if is_player_trusted and current_state == BattleState.PLAYER_SELECTING \
			and not is_autobattle_enabled and not is_char_autobattle and not is_spotlight_locked \
			and trust_window_offered():
		_run_trust_interrupt_window(current_combatant)
		return
	if current_state == BattleState.ENEMY_SELECTING or is_autobattle_enabled or is_char_autobattle or is_spotlight_locked or is_player_trusted:
		_process_ai_selection(current_combatant)
	elif menu_was_skipped:
		# Autobattle went off while the turn was being announced: it is the player's now, so announce it again for its menu.
		selection_turn_started.emit(current_combatant)


## Trust option (a) constants + window state. A REACTION window, so WALL seconds (controller 21831, main 21836): in
## battle time it was 3.6 s of dead air at 1x and unanswerable at the top of the ladder.
const TRUST_INTERRUPT_WINDOW_SECONDS: float = 1.0
## Above this engine scale (and in turbo) there is no window and no offer: the player chose not to watch.
const TRUST_WINDOW_MAX_SCALE: float = 1.0  # "4x" inclusive (main 21841); one number if he wants it higher
var _trust_window_pc: Combatant = null
## The window's wall-clock deadline (ticks_msec), -1 when none is open: one clock closes it and drains its offer.
## Not a SceneTreeTimer: that ticks on frame delta, so a >1 s frame just before arming closed it on its first tick (.841).
var _trust_window_deadline_ms: int = -1


## Seconds left in the open trust window, read off the deadline that closes it; -1.0 when no window is open.
func trust_window_time_left() -> float:
	if _trust_window_deadline_ms < 0:
		return -1.0
	return maxf(0.0, float(_trust_window_deadline_ms - Time.get_ticks_msec()) / 1000.0)


## The window is claimed with ui_cancel, which is button index 0 — the SOUTH face. "B" is that face
## only on a Nintendo pad: an Xbox player was told B when the button that takes the turn is Ⓐ, and a
## PlayStation player B when it is ✕. hint_for_action names the key when no pad is connected.
func _trust_interrupt_token() -> String:
	var ipm = get_node_or_null("/root/InputProfileManager")
	if ipm == null:
		return KeyLabel.first_key("ui_cancel", "Back")
	var tok: String = ipm.hint_for_action("ui_cancel")
	return tok if tok != "" else KeyLabel.first_key("ui_cancel", "Back")


## Whether a trusted turn offers its take-it-back window at the speed the PLAYER chose. Not Engine.time_scale:
## hit-lag and a first signature's forced 1x lower it for a beat at any rung (adhoc 21845).
func trust_window_offered() -> bool:
	if turbo_mode:
		return false
	var chosen: float = Engine.time_scale
	if GameState and "default_battle_speed" in GameState:
		chosen = float(GameState.default_battle_speed)
	return chosen <= TRUST_WINDOW_MAX_SCALE + 0.001


## Emit the window signal, then await the timeout.
## ⚠️ HALF OF WHAT THIS USED TO SAY WAS FALSE, and it was the half a reader would rely on. It read
## "BattleScene renders the take-control affordance and captures CANCEL input". The CAPTURE is real
## — BattleScene:4964 routes ui_cancel to request_trust_interrupt() and :3250 has the menu watchdog
## stand down while the window is open. The RENDER was `pass` in both handlers until 2026-11-05; they now
## show a TrustTurnPill over the member ("<cancel> Take this turn", a bar draining on the window's own timer) beside
## the log line below, and free it on close (controller, cowir-main 21910). (cowir-sfx measured the audio:
## `player_turn` fires earlier in the same function.)
## If request_trust_interrupt() fired during the window, _trust_window_pc
## was cleared and we return without kicking AI — the state is already
## PLAYER_SELECTING and BattleScene's normal command-menu path picks up.
func _run_trust_interrupt_window(pc: Combatant) -> void:
	_trust_window_pc = pc
	## Wall clock, so battle speed, a paused tree and a long frame before arming all leave the full second.
	var deadline: int = Time.get_ticks_msec() + int(TRUST_INTERRUPT_WINDOW_SECONDS * 1000.0)
	_trust_window_deadline_ms = deadline
	trust_interrupt_window_opened.emit(pc, TRUST_INTERRUPT_WINDOW_SECONDS)
	battle_log_message.emit("[color=cyan]%s: Trusted — press %s to take this turn[/color]" % [pc.combatant_name, _trust_interrupt_token()])
	var tree: SceneTree = get_tree()
	while tree and Time.get_ticks_msec() < deadline:
		await tree.process_frame
	if _trust_window_deadline_ms == deadline:
		_trust_window_deadline_ms = -1
	# Untrust intervened → early out (state / menu are handled there).
	if _trust_window_pc != pc:
		trust_interrupt_window_closed.emit(pc, true)
		return
	_trust_window_pc = null
	trust_interrupt_window_closed.emit(pc, false)
	if not is_instance_valid(pc) or not pc.is_alive:
		return
	# If the player picked a menu action during the window they've already
	# advanced the selection; don't queue a stale AI action on top.
	if current_combatant != pc:
		return
	# Trust survived the window intact; hand off to AI as originally routed.
	_process_ai_selection(pc)


## Called by BattleScene's cancel handler while a window is armed. Clears
## player_trust on this PC (one-shot untrust — story-side spotlight lock
## is untouched) and marks the window consumed. Returns true when a live
## window was actually released, false otherwise (so the caller can decide
## whether to swallow the input).
func request_trust_interrupt() -> bool:
	if _trust_window_pc == null or not is_instance_valid(_trust_window_pc):
		return false
	var pc: Combatant = _trust_window_pc
	_trust_window_pc = null
	_trust_window_deadline_ms = -1  # the window is over now, not when its deadline would have passed
	if "player_trust" in pc:
		pc.player_trust = false
	battle_log_message.emit("[color=cyan]%s: Trust released. Take it.[/color]" % pc.combatant_name)
	return true


## True while a trust-interrupt window is armed. BattleScene's input
## handler consults this before swallowing cancel input.
func is_trust_interrupt_window_open() -> bool:
	return _trust_window_pc != null and is_instance_valid(_trust_window_pc)


## A party member certain to lose the round (stun, cannot_act) is told so and held, not menued; sleep/confuse/fear can still lift.
func _held_turn(c: Combatant) -> bool:
	var why := ""
	if c.has_status("stun"):
		why = "stunned"
	elif c.has_status("cannot_act"):
		why = "held"
	if why == "":
		return false
	var key := "stun" if why == "stunned" else "cannot_act"
	var left: int = maxi(1, int(c.status_durations.get(key, 1)))
	battle_log_message.emit("[color=%s]%s is %s and loses this turn%s.[/color]" % [
		AccessibilityPalette.penalty_bbcode(), c.combatant_name, why,
		"" if left <= 1 else " (%d turns left)" % left])
	_queue_action({"type": "held", "combatant": c, "speed": _compute_action_speed(c, "attack")})
	return true


func _end_selection_turn() -> void:
	"""End current combatant's selection turn"""
	if current_combatant:
		selection_turn_ended.emit(current_combatant)

	selection_index += 1
	_process_next_selection()


func _track_manual_player_turn() -> void:
	"""Track that a player manually selected an action (not autobattle)"""
	_full_autobattle = false
	_manual_player_turns += 1


# Tick 231: surface state-machine bugs when player input arrives in the wrong state. Pre-fix 8 player_* entry points silently `return` on state mismatch — UI race conditions or misgated menus disappear without diagnostic. Returns false (caller should also return) so callers stay terse.
func _check_player_selecting_state(action_name: String) -> bool:
	if current_state == BattleState.PLAYER_SELECTING:
		return true
	push_warning("[BattleManager] %s called outside PLAYER_SELECTING (current=%s) — input dropped, likely UI state-machine bug" % [action_name, BattleState.keys()[current_state]])
	return false


## Player actions (called from UI)
func player_attack(target: Combatant) -> void:
	"""Queue a basic attack"""
	if not _check_player_selecting_state("player_attack"):
		return
	_track_manual_player_turn()

	var action = {
		"type": "attack",
		"combatant": current_combatant,
		"target": target,
		"speed": _compute_action_speed(current_combatant, "attack")
	}
	_stamp_recipe_choice(action, current_combatant, [action])
	_stamp_beat(current_combatant, true)
	_queue_action(action)
	_end_selection_turn()


func player_use_ability(ability_id: String, targets: Array, forced: bool = false) -> void:
	"""Queue an ability"""
	if not _check_player_selecting_state("player_use_ability"):
		return
	_track_manual_player_turn()

	var ability = JobSystem.get_ability(ability_id)
	var action = {
		"type": "ability",
		"combatant": current_combatant,
		"ability_id": ability_id,
		"targets": targets,
		"speed": _compute_action_speed(current_combatant, "ability", ability),
		"forced": forced   # the player pressed past "Not enough MP"; execution re-checks it
	}
	_stamp_recipe_choice(action, current_combatant, [action])
	_stamp_beat(current_combatant, str(ability.get("type", "")) == "physical")
	_queue_action(action)
	# Track MRU so this ability surfaces in the top-level quick-access slots next turn.
	# Free-Move abilities (channel/pray/riff) and basic attacks are not tracked
	# — they have their own permanent slot.
	var is_free_move := false
	if current_combatant and current_combatant.job:
		var fm = current_combatant.job.get("free_move", {})
		if fm.get("type", "") == "ability" and fm.get("ability_id", "") == ability_id:
			is_free_move = true
	if not is_free_move:
		current_combatant.record_ability_use(ability_id)
	_end_selection_turn()


## Returns TRUE only when the defer actually consumed the turn. The menu handler nulls its menu reference BEFORE calling this, so a false return means it destroyed the reference for an action that never happened.
func player_defer() -> bool:
	"""Queue Defer action (skip turn, gain AP, defend)"""
	if not _check_player_selecting_state("player_defer"):
		return false
	if current_combatant.has_status("cannot_defer"):
		# Tick 237: BBCode color via AccessibilityPalette so red↔magenta swap follows the color-blind setting.
		battle_log_message.emit("[color=%s]%s cannot defer while exposed![/color]" % [AccessibilityPalette.penalty_bbcode(), current_combatant.combatant_name])
		# Re-show menu instead of silently returning (prevents battle freeze)
		current_state = BattleState.PLAYER_SELECTING
		selection_turn_started.emit(current_combatant)
		return false
	_track_manual_player_turn()

	var action = {
		"type": "defer",
		"combatant": current_combatant,
		"speed": _compute_action_speed(current_combatant, "defer")
	}
	_stamp_recipe_choice(action, current_combatant, [action])
	_queue_action(action)
	## Tick 174: emit the defer log here so EVERY caller gets it.
	## Pre-fix three callers (BattleScene R-key, BattleCommandMenu
	## win98 defer, BattleCommandMenu address-action) emitted their
	## own log lines before calling, but two other callers (legacy
	## button and the Bossbinder Mind Swap path) silently entered
	## without logging. Centralizing here ensures consistent
	## feedback and prevents the "did my defer go through?"
	## confusion the pre-fix silent callers caused. The three
	## pre-emit sites are cleaned up to prevent double-logging.
	battle_log_message.emit("[color=cyan]%s defers![/color]" % current_combatant.combatant_name)
	print("%s chooses to defer" % current_combatant.combatant_name)
	_end_selection_turn()
	return true

## What a queue of N actions actually COSTS at this AP — the fifth is free at a full bank. Every
## readout must ask this rather than computing `queued` itself: the menu and the party panel each
## had their own subtraction, and both told the player a full-bank turn ends at -1 when it ends at 0.
## One authority, three surfaces (Win98Menu, BattleUIManager, and the queue cap below).
## The full-bank GATE is an action count; BILLING is a billable count. Two numbers, so two params.
static func is_full_bank(current_ap: int, queued: int) -> bool:
	return current_ap >= FULL_BANK_AP and queued >= FULL_BANK_ACTIONS


## A defer costs no AP anywhere else, so it is not billed inside a queue — and it ENDS the queue,
## so neither is anything behind it. BREAK, not continue: _execute_advance stops there too.
static func billable_actions(actions: Array) -> int:
	var n: int = 0
	for a in actions:
		if a is Dictionary and str((a as Dictionary).get("type", "")) == "defer":
			break
		n += 1
	return n


static func billed_ap(current_ap: int, queued: int, billable: int = -1) -> int:
	var b: int = billable if billable >= 0 else queued
	## The free fifth is earned by a queue that RUNS TO THE END. A defer mid-queue ends it early,
	## so the tail is neither billed nor discounted — `queued <= b + 1` means at most the defer
	## itself went unbilled, which is the only shape the editor can now produce.
	if is_full_bank(current_ap, queued) and queued <= b + 1:
		return maxi(0, b - 1)
	return b


## ONE rule for both queueing paths (manual menu, autobattle script). A fifth action is honoured
## only at a full bank and is stamped so _execute_advance can refund it; anything over the cap
## below a full bank is truncated rather than refused, so a 5-action script still fires at +3.
func _apply_full_bank_rule(combatant: Combatant, actions: Array) -> Dictionary:
	var kept: Array = actions.duplicate()
	var full_bank: bool = combatant != null and combatant.current_ap >= FULL_BANK_AP
	var cap: int = FULL_BANK_ACTIONS if full_bank else ADVANCE_CAP
	if kept.size() > cap:
		kept = kept.slice(0, cap)
	return {"actions": kept, "full_bank": full_bank and kept.size() == FULL_BANK_ACTIONS}


func player_advance(actions: Array[Dictionary]) -> void:
	"""Queue Advance action (multiple actions in sequence, each costs 1 AP)"""
	if not _check_player_selecting_state("player_advance"):
		return
	if actions.is_empty():
		# Belt-and-suspenders vs the EXECUTE-freeze class: never queue an empty advance — defer keeps the turn meaningful (+1 AP, damage reduction)
		push_warning("player_advance called with no actions — deferring instead")
		player_defer()
		return
	_track_manual_player_turn()

	# Mark this as an advance with all actions
	# Each action will cost 1 AP when executed (first cancels natural gain, rest go to debt)
	var ruled: Dictionary = _apply_full_bank_rule(current_combatant, actions)
	var advance_action = {
		"type": "advance",
		"combatant": current_combatant,
		"actions": ruled["actions"],
		"full_bank": ruled["full_bank"],
		"speed": _compute_action_speed(current_combatant, "attack")  # Use attack speed as base
	}
	_stamp_recipe_choice(advance_action, current_combatant, ruled["actions"])
	_stamp_beat(current_combatant, (ruled["actions"] as Array).any(func(a): return _is_beat_eligible(a)))
	_queue_action(advance_action)
	var n: int = (ruled["actions"] as Array).size()
	print("%s chooses to advance (%d actions, will cost %d AP)" % [current_combatant.combatant_name, n, n - (1 if ruled["full_bank"] else 0)])
	_end_selection_turn()


## What one participant must already hold to join each pooled strike. The COMMAND MENU reads this and
## group_participants() too, so a row is never offered that this function will refuse.
const GROUP_AP_COST: Dictionary = {"all_out_attack": 1, "combo_magic": 2, "limit_break": 4}


## The PCs a group attack pools: the actor, plus everyone after them in the selection order. Members
## EARLIER in the order already chose their own action — they neither pay nor gate
## (test_group_attack_participants_regression).
func group_participants() -> Array[Combatant]:
	var out: Array[Combatant] = []
	if current_combatant == null:
		return out
	out.append(current_combatant)
	for i in range(selection_index + 1, selection_order.size()):
		var c = selection_order[i]
		# A guest never pools: he does not pay, gate, or scale a group attack (his turn is still passed over by it).
		if c in player_party and c.is_alive and not is_guest(c):
			out.append(c)
	return out


## The first participant who cannot pay for this group type, or null when it can be launched now.
## ⛔ The menu used to answer this itself, over ALL alive members and with a phantom +1 AP for the
## actor — whose natural gain is already in current_ap by the time the menu opens. Measured in a live
## battle: actor at 3 AP with the party at 4 showed Limit Break ENABLED and the engine REFUSED it.
func group_ap_shortfall(group_type: String, ap_cost: int = -1) -> Combatant:
	var need: int = ap_cost if ap_cost >= 0 else int(GROUP_AP_COST.get(group_type, 1))
	for member in group_participants():
		if member.current_ap < need:
			return member
	return null


## Rounds a formation special must still wait; 0 when it is available now. DERIVED from current_round
## rather than ticked by its own counter, so there is no increment to lose and nothing to desync.
func formation_cooldown_remaining() -> int:
	return maxi(0, GROUP_ATTACK_COOLDOWN - (current_round - _formation_last_round))


func player_group_attack(group_type: String, formation_id: String = "") -> void:
	"""Initiate a group attack — all alive party members pool AP for a combined strike.
	group_type: "all_out_attack", "limit_break", "combo_magic", or "formation"
	Limit Break requires every participant to have >= 4 AP.
	Combo Magic requires >= 2 AP each and >= 2 distinct magic elements across party.
	The calling combatant's action is queued immediately; remaining alive players are
	auto-queued as participants (their individual selection turns are skipped)."""
	if not _check_player_selecting_state("player_group_attack"):
		return
	_track_manual_player_turn()

	# Participants are the only PCs whose AP/element should gate group attacks.
	var participants: Array[Combatant] = group_participants()

	## Formation specials are the one row the cooldown governs — Carmelo approved this and declined
	## every other balance item, so All-Out Attack and Limit Break stay ungated here.
	if group_type == "formation" and formation_cooldown_remaining() > 0:
		battle_log_message.emit("[color=%s]The formation needs %d more round(s) to re-form![/color]" % [
			AccessibilityPalette.penalty_bbcode(), formation_cooldown_remaining()])
		print("[GROUP] Formation blocked — %d round(s) of cooldown left" % formation_cooldown_remaining())
		current_state = BattleState.PLAYER_SELECTING
		selection_turn_started.emit(current_combatant)
		return

	# Limit Break requires full AP (>= 4) from every PARTICIPATING member.
	if group_type == "limit_break":
		for member in participants:
			if member.current_ap < 4:
				# Tick 237: penalty BBCode.
				battle_log_message.emit("[color=%s]Limit Break requires ALL participants at full AP (4)![/color]" % AccessibilityPalette.penalty_bbcode())
				print("[GROUP] Limit Break blocked — %s has AP %d" % [member.combatant_name, member.current_ap])
				current_state = BattleState.PLAYER_SELECTING
				selection_turn_started.emit(current_combatant)
				return

	# Combo Magic requires >= 2 AP each and >= 2 distinct elements across participants.
	if group_type == "combo_magic":
		for member in participants:
			if member.current_ap < 2:
				# Tick 237: penalty BBCode.
				battle_log_message.emit("[color=%s]Combo Magic requires ALL participants to have >= 2 AP![/color]" % AccessibilityPalette.penalty_bbcode())
				current_state = BattleState.PLAYER_SELECTING
				selection_turn_started.emit(current_combatant)
				return
		var elements = _get_party_elements(participants)
		if elements.size() < 2:
			# Tick 237: penalty BBCode.
			battle_log_message.emit("[color=%s]Combo Magic requires at least 2 different magic elements![/color]" % AccessibilityPalette.penalty_bbcode())
			current_state = BattleState.PLAYER_SELECTING
			selection_turn_started.emit(current_combatant)
			return

	var action = {
		"type": "group",
		"combatant": current_combatant,
		"group_type": group_type,
		"formation_id": formation_id,
		"participants": participants,
		"speed": _compute_action_speed(current_combatant, "attack")
	}
	## Stamped at SELECTION, which is where the resolver resets its own clock — both engines charge
	## the round the party committed on, not the round the strike happens to land in.
	if group_type == "formation":
		_formation_last_round = current_round
	_queue_action(action)
	print("[GROUP] %s initiates group attack '%s' with %d participants" % [
		current_combatant.combatant_name, group_type, participants.size()])

	# Fast-forward past remaining player selections — they are committed to the group action
	while selection_index + 1 < selection_order.size():
		var next = selection_order[selection_index + 1]
		if next in player_party and next.is_alive:
			# Give them their natural AP gain and mark turn ended without queuing a new action
			next.start_turn()
			next.gain_ap(1)
			selection_turn_started.emit(next)
			selection_turn_ended.emit(next)
			selection_index += 1
		else:
			break

	_end_selection_turn()


func go_back_to_previous_player() -> void:
	"""Go back to the previous player's selection (undo their action), skipping those in AP debt"""
	if current_state != BattleState.PLAYER_SELECTING:
		## Tick 183: emit to battle log so player sees feedback.
		## Pre-fix print() only — player hit Go Back, nothing
		## happened, no explanation. Player-action failures belong
		## in the visible log, not push_warning.
		print("Cannot go back - not in player selection state")
		battle_log_message.emit("[color=gray]Can't go back — not currently in selection phase.[/color]")
		return

	# Undo the natural AP gain for current player (they didn't actually take their turn)
	current_combatant.spend_ap(1)
	print("%s's natural AP gain reverted (AP: %d)" % [current_combatant.combatant_name, current_combatant.current_ap])

	# Find a previous player who can actually act (not in AP debt)
	# Snapshot selection_index so we can restore it if no eligible previous
	# player is found — the backward-scan loop below decrements it (and
	# `continue`s past non-players / AP-debt entries) without restoring it,
	# which would otherwise leave selection_index misaligned from the still-
	# current original combatant and re-process earlier PCs (double AP /
	# duplicate action) when the round resumes. (Bug 2026-06-04.)
	var saved_index := selection_index
	var found_player = false
	while selection_index > 0:
		selection_index -= 1
		var prev_combatant = selection_order[selection_index]

		# Skip if not a player
		if prev_combatant not in player_party:
			continue

		# Skip if in AP debt (can't act)
		if prev_combatant.current_ap < 0:
			print("Skipping %s (AP debt: %d)" % [prev_combatant.combatant_name, prev_combatant.current_ap])
			continue

		# Remove their pending action
		for i in range(pending_actions.size() - 1, -1, -1):
			var action = pending_actions[i]
			if action.get("combatant") == prev_combatant:
				pending_actions.remove_at(i)
				_beat_bonus.erase(prev_combatant.get_instance_id())  # a press taken back keeps no beat
				print("Removed %s's pending action" % prev_combatant.combatant_name)
				break

		current_combatant = prev_combatant
		print("Going back to %s (AP: %d)" % [prev_combatant.combatant_name, prev_combatant.current_ap])
		found_player = true
		break

	if not found_player:
		## Tick 183: emit to battle log so player sees feedback.
		## "No previous player" can mean first PC of round or all
		## prior PCs in AP debt — either way the player needs to
		## see why their Go Back didn't work.
		print("Cannot go back - no previous player available")
		battle_log_message.emit("[color=gray]Can't go back — no earlier PC available.[/color]")
		# Restore current player's AP since we couldn't go back
		current_combatant.gain_ap(1)
		# Restore selection_index so it stays aligned with the still-current
		# original combatant. The backward-scan loop decremented it (often to
		# 0) while skipping non-players / AP-debt entries; without this the
		# round would resume from the wrong (earlier) position and re-process
		# combatants who already selected (double AP / duplicate action).
		selection_index = saved_index
		# Re-emit the turn signal so the command menu re-opens. Without this,
		# the caller in BattleCommandMenu._on_win98_go_back_requested has
		# already force-closed the menu, leaving the game in PLAYER_SELECTING
		# state with no input surface — player is stuck unless they toggle
		# autobattle on. (Bug 2026-06-04: user reported "stuck after B".)
		selection_turn_started.emit(current_combatant)
		return

	# Re-emit the selection turn started signal (menu will be shown again)
	selection_turn_started.emit(current_combatant)


func player_item(item_id: String, targets: Array) -> void:
	"""Queue an item use"""
	if not _check_player_selecting_state("player_item"):
		return
	_track_manual_player_turn()

	var action = {
		"type": "item",
		"combatant": current_combatant,
		"item_id": item_id,
		"targets": targets,
		"speed": _compute_action_speed(current_combatant, "item")
	}
	_stamp_recipe_choice(action, current_combatant, [action])
	_queue_action(action)
	_end_selection_turn()


func _queue_action(action: Dictionary) -> void:
	"""Add action to pending queue"""
	pending_actions.append(action)


## ── Autobattle recipes (struktured 2026-11-29 "recipe learned card: make it happen") ──
## A player_* command read through RecipeMatcher AT THE MOMENT OF THE CHOICE (target HP, statuses, AP), stamped on
## the action under this key, and counted only when the round locks in (_start_execution_phase). Counting at the lock
## rather than at the press means Go Back and an autobattle toggle that strips the queue never count a choice that
## was taken back. Only the player_* entry points stamp: AI/autobattle selection, autogrind, Repeat (Y / west face —
## it replays last round's plan rather than choosing one) and group attacks never carry the key.
const RECIPE_CHOICE_KEY := "recipe_choice"


## The recipe ids one command counts toward: the union over its actions and their targets, each id once.
## `actions` is the command itself, or an Advance's queued actions (queued = their count, so a full bank reads as one).
func recipe_choice_ids(actor: Combatant, actions: Array) -> Array[String]:
	var out: Array[String] = []
	if actor == null:
		return out
	var queued: int = actions.size() if actions.size() > 1 else 0
	for a in actions:
		if not (a is Dictionary):
			continue
		var t := str(a.get("type", ""))
		var ability: Dictionary = {}
		if t == "ability":
			var row = JobSystem.get_ability(str(a.get("ability_id", ""))) if JobSystem else null
			ability = row if row is Dictionary else {}
		var targets: Array = []
		if a.get("target") is Combatant:
			targets.append(a["target"])
		for x in a.get("targets", []):
			if x is Combatant:
				targets.append(x)
		if targets.is_empty():
			targets.append(null)
		for target in targets:
			for rid in RecipeMatcher.recipes_for(RecipeMatcher.choice_from(actor, t, ability, target, player_party, queued)):
				if not out.has(rid):
					out.append(rid)
	return out


## A command is MANUAL when a person pressed it: no autobattle on this character, no grind running.
func _is_manual_choice(actor: Combatant) -> bool:
	if actor == null or not (actor in player_party):
		return false
	if is_autobattle_enabled or (AutobattleSystem and AutobattleSystem.is_autobattle_enabled(_get_character_id(actor))):
		return false
	if AutogrindSystem and "is_grinding" in AutogrindSystem and AutogrindSystem.is_grinding:
		return false
	return true


func _stamp_recipe_choice(action: Dictionary, actor: Combatant, actions: Array) -> void:
	if not _is_manual_choice(actor):
		return
	var ids := recipe_choice_ids(actor, actions)
	if ids.is_empty():
		return
	action[RECIPE_CHOICE_KEY] = {"actor_id": _get_character_id(actor), "recipe_ids": ids}


## Counts every stamped choice in this round's queue, once, and strips the stamp so nothing downstream (Repeat's copy) carries it.
func _commit_recipe_choices() -> void:
	for action in pending_actions:
		if not (action is Dictionary) or not action.has(RECIPE_CHOICE_KEY):
			continue
		var rc = action[RECIPE_CHOICE_KEY]
		action.erase(RECIPE_CHOICE_KEY)
		if not (rc is Dictionary) or not (action.get("combatant") in player_party) or GameState == null:
			continue
		var earned: Array[String] = GameState.record_recipe_choice(str(rc.get("actor_id", "")), rc.get("recipe_ids", []), true)
		for rid in earned:
			var r := RecipeCatalog.find(rid)
			print("[RECIPE] %s learned '%s' (%s)" % [str(rc.get("actor_id", "")), str(r.get("name", rid)), rid])


## Drop one combatant's remaining queued actions (pending + execution order + their
## own queued_actions). Unplayed swings were never charged; already-spent AP stays.
## The actor is remembered until the next round so an in-flight Advance cannot resume
## after a mid-round raise.
func _drop_remaining_actions_for(combatant: Combatant) -> void:
	if combatant == null or not is_instance_valid(combatant):
		return
	if combatant not in _ko_dropped_actors:
		_ko_dropped_actors.append(combatant)
	var dropped := 0
	for bucket in [pending_actions, execution_order]:
		for i in range(bucket.size() - 1, -1, -1):
			var action = bucket[i]
			if action is Dictionary and action.get("combatant") == combatant:
				bucket.remove_at(i)
				dropped += 1
	if "queued_actions" in combatant and not combatant.queued_actions.is_empty():
		dropped += combatant.queued_actions.size()
		combatant.queued_actions.clear()
	if dropped > 0:
		battle_log_message.emit("[color=gray]%s's remaining actions are cancelled.[/color]" % combatant.combatant_name)


func _actor_actions_dropped(combatant: Combatant) -> bool:
	return combatant != null and is_instance_valid(combatant) and combatant in _ko_dropped_actors


func clear_pending_player_actions() -> void:
	"""Strip pending + execution-order entries belonging to player party.
	Used by GameLoop._toggle_all_autobattle when disabling autobattle so
	the user regains manual control INSTANTLY rather than after the
	already-queued auto-actions play out. Enemy actions are preserved —
	stripping them would deadlock the round (BattleManager waits for
	enemy actions to fire before advancing).

	Note on execution_order: actions are consumed via pop_front() (see
	~line 1563), so the currently-running action is NOT in execution_order
	anymore — it was already popped before the tween started. Therefore
	clearing all player entries from the live execution_order is safe;
	the running action finishes its tween cleanly without being touched.
	(Pre-2026-05-04 this function tried to 'skip the head' on the
	mistaken assumption that the running action was index 0; that was a
	no-op since it had already been popped.)"""
	for i in range(pending_actions.size() - 1, -1, -1):
		var action = pending_actions[i]
		var c = action.get("combatant", null)
		if c and c in player_party:
			pending_actions.remove_at(i)
	if "execution_order" in self:
		for i in range(execution_order.size() - 1, -1, -1):
			var action = execution_order[i]
			var c = action.get("combatant", null)
			if c and c in player_party:
				execution_order.remove_at(i)


func _compute_action_speed(combatant: Combatant, action_type: String, ability: Dictionary = {}) -> float:
	"""Compute action speed value (lower = executes first)"""
	var base_speed = ACTION_SPEEDS.get(action_type, 10)

	# Abilities can have custom speed modifiers
	if ability.has("speed_modifier"):
		base_speed = int(base_speed * ability["speed_modifier"])

	# Subtract effective speed (higher = lower value = faster). Buffs never write the raw field.
	var effective_speed: int = combatant.get_buffed_stat("speed", combatant.speed)
	var speed_value = base_speed - (effective_speed * 0.5)

	# Add random variance (scaled by volatility)
	var jitter = volatility.get_ctb_jitter() if volatility else 1.0
	speed_value += randf_range(-jitter, jitter)

	## quick_strike authors priority=true and is described as "always goes first"; nothing read it.
	## Offset rather than a flat constant so two priority actions still order by their own speed.
	if bool(ability.get("priority", false)):
		speed_value -= PRIORITY_OFFSET

	return speed_value


## AI Selection
func _process_ai_selection(combatant: Combatant) -> void:
	"""AI selects action for a combatant"""
	var is_player_controlled = combatant in player_party

	# Track autobattle turn for player combatants (for autobattle reward)
	if is_player_controlled and not is_guest(combatant):
		_autobattle_player_turns += 1
	var allies = player_party if is_player_controlled else enemy_party
	var enemies = enemy_party if is_player_controlled else player_party

	# Bossbinder: a controlled / mind-swapped enemy fights its OWN side while
	# the status holds (pre-fix both statuses applied and the AI ignored them —
	# the ability's whole promise). Solo boss with nobody else to hit turns on itself.
	if not is_player_controlled and (combatant.has_status("controlled") or combatant.has_status("mind_swap")):
		allies = player_party
		var own_side: Array = enemy_party.filter(func(e): return e != combatant and e.is_alive)
		enemies = own_side if not own_side.is_empty() else [combatant]
		battle_log_message.emit("[color=magenta]✦ %s turns on its own side![/color]" % combatant.combatant_name)

	var alive_allies = allies.filter(func(a): return a.is_alive)
	var alive_enemies = enemies.filter(func(e): return e.is_alive)

	if alive_enemies.size() == 0:
		# No targets, defer
		var action = {
			"type": "defer",
			"combatant": combatant,
			"speed": _compute_action_speed(combatant, "defer")
		}
		_queue_action(action)
		_end_selection_turn()
		return

	if is_player_controlled and autogrind_retreat:
		_queue_action(_retreat_action(combatant, alive_allies))
		_end_selection_turn()
		return

	# Check for per-character autobattle script (players only)
	var char_id = _get_character_id(combatant)
	## Trust plays the hero's own rules too, as its tip says; a trusted Cleric with autobattle off fell into the monster AI (#1251, #1260).
	var trusted: bool = "player_trust" in combatant and combatant.player_trust
	if is_player_controlled and (AutobattleSystem.is_autobattle_enabled(char_id) or is_guest(combatant) or waits_for_spotlight(combatant) or trusted):
		_process_grid_autobattle(combatant)
		return

	# Cheese It! takes the turn when it is allowed (wall gone, field room, under the per-battle
	# cap, and past the post-clear cooldown). struktured 2026-11-29: not forever.
	## A drawn Royal Flush (or any boss_ultimate) releases on the boss's next turn: nothing below may steal that turn.
	if not is_player_controlled and _ultimate_is_charging(combatant):
		_queue_action(_make_ai_decision(combatant, alive_allies, alive_enemies))
		_end_selection_turn()
		return

	if not is_player_controlled:
		var cheese_action: Dictionary = _maybe_cheese_it_action(combatant)
		if not cheese_action.is_empty():
			_queue_action(cheese_action)
			print("%s (AI) uses %s" % [combatant.combatant_name, cheese_action.get("ability_id", "cheese_it")])
			_end_selection_turn()
			return

	# AI can advance with a small random chance to pressure the party.
	# NOTE: Enemies do NOT defer. Deferring caused stall bugs (battles frozen
	# when all party members deferred and enemies also randomly deferred).
	# Enemies always attack — defer is a player-only mechanic.
	## Enemies only. A player character routed here (trusted / spotlight-locked) used to take
	## this branch too, and it hardcodes basic attacks — a Cleric spent 3 AP on ~41-damage
	## swings instead of casting. PCs fall through to the ability-aware decision below.
	var should_advance = not is_player_controlled and _takes_random_advance(combatant, randf())

	if should_advance and combatant.current_ap >= 1:
		# Queue multiple attacks as advance (each action costs 1 AP)
		# Max 4 actions per advance, but limited by AP (can't go below -4)
		var ap_limit = combatant.current_ap + 4  # How many actions AP allows
		var max_actions = mini(4, ap_limit)  # Cap at 4
		var num_actions = mini(randi_range(2, 3), max_actions)
		var advance_actions: Array[Dictionary] = []
		for i in range(num_actions):
			var target = _choose_target(combatant, alive_enemies, {})
			advance_actions.append({"type": "attack", "target": target})

		var advance_action = {
			"type": "advance",
			"combatant": combatant,
			"actions": advance_actions,
			"speed": _compute_action_speed(combatant, "attack")
		}
		_queue_action(advance_action)
		print("%s (AI) chooses to advance (%d actions)" % [combatant.combatant_name, num_actions])
		_end_selection_turn()
		return

	# Check if monster wants to summon reinforcements
	var can_summon = _can_monster_summon(combatant)
	if can_summon and randf() < 0.12 and not BossCadence.is_charging(combatant.get_meta("_cadence", {})):  # 12% chance to summon
		var summon_action = {
			"type": "summon",
			"combatant": combatant,
			"monster_type": _get_summon_type(combatant),
			"speed": _compute_action_speed(combatant, "summon")
		}
		_queue_action(summon_action)
		print("%s calls for reinforcements!" % combatant.combatant_name)
		_end_selection_turn()
		return

	# Normal AI decision
	var action = _make_ai_decision(combatant, alive_allies, alive_enemies)
	_queue_action(action)
	_end_selection_turn()


## A foe's 15% Advance. A boss on a clock keeps its clock: the Advance and its AP debt broke the Knight's two turns, wind-up, blow.
func _takes_random_advance(combatant: Combatant, roll: float) -> bool:
	return roll < 0.15 and combatant.current_ap >= 0 and _cadence_config(combatant).is_empty()


## The `cadence` row of this combatant's monster, normalised; {} for anyone without one.
func _cadence_config(combatant: Combatant) -> Dictionary:
	if combatant == null or not combatant.has_meta("monster_type") or not EncounterSystem:
		return {}
	var row: Variant = EncounterSystem.monster_database.get(str(combatant.get_meta("monster_type", "")), null)
	return BossCadence.config(row) if row is Dictionary else {}


## Steps the boss's clock: a charge beat telegraphs, a release casts the signature at its full reach. {} plays the ladder.
func _cadence_action(boss: Combatant, alive_enemies: Array, quiet: bool) -> Dictionary:
	var cfg := _cadence_config(boss)
	if cfg.is_empty() or alive_enemies.is_empty():
		return {}
	var before: Dictionary = boss.get_meta("_cadence", {})
	var step: Dictionary = BossCadence.next(before, cfg)
	var after: Dictionary = step["state"]
	boss.set_meta("_cadence", after)
	var now_charging := BossCadence.is_charging(after)
	if not quiet and BossCadence.is_charging(before) != now_charging:
		boss_charge_changed.emit(boss, now_charging)
	var sig := str(cfg["signature"])
	match str(step["beat"]):
		BossCadence.BEAT_CHARGE:
			return {"type": "charge", "combatant": boss, "ability_id": sig, "speed": _compute_action_speed(boss, "attack")}
		BossCadence.BEAT_RELEASE:
			var ability: Dictionary = JobSystem.get_ability(sig)
			if ability.is_empty():
				return {}
			## The breath was drawn on the charge turn, so the release never fizzles for MP.
			boss.current_mp = maxi(boss.current_mp, JobSystem.get_ability_mp_cost(boss, sig))
			var targets: Array = alive_enemies.duplicate() if str(ability.get("target_type", "")) == "all_enemies" \
				else [_choose_target(boss, alive_enemies, ability)]
			return {"type": "ability", "combatant": boss, "ability_id": sig, "targets": targets,
				"speed": _compute_action_speed(boss, "ability", ability)}
	return {}


## The boss's authored charge words from boss_dialogue.json; every key present, empty when unauthored.
func _charge_lines(boss: Combatant) -> Dictionary:
	var dlg = get_node_or_null("/root/BossDialogue")
	if dlg == null or not dlg.has_method("get_charge_lines"):
		return {}
	return dlg.get_charge_lines(_boss_persona_id(boss))


## ---- A sworn foe (monsters.json `oath`): it does not strike a hero who guards, for `patience` rounds in a row, and warns before that ends. Its announced blow is never held.

func _oath_patience(combatant: Combatant) -> int:
	if combatant == null or not combatant.has_meta("monster_type") or not EncounterSystem:
		return 0
	var row: Variant = EncounterSystem.monster_database.get(str(combatant.get_meta("monster_type", "")), {})
	var oath: Variant = (row as Dictionary).get("oath", {}) if row is Dictionary else {}
	return int((oath as Dictionary).get("patience", 0)) if oath is Dictionary else 0


## Guarding now, or with a Defer still to come this round.
func _guards_this_round(hero) -> bool:
	if hero == null or not is_instance_valid(hero) or not (hero is Combatant) or not hero.is_alive:
		return false
	return hero.is_defending or execution_order.any(func(a): return a.get("combatant") == hero and str(a.get("type", "")) == "defer")


## The heroes an action would strike; [] for a guard, a charge or anything aimed at its own side.
func _heroes_struck_by(action: Dictionary) -> Array:
	var out: Array = []
	match str(action.get("type", "")):
		"attack":
			out = [action.get("target")]
		"ability":
			out = action.get("targets", [])
		"advance":
			for sub in action.get("actions", []):
				out.append_array(_heroes_struck_by(sub))
	return out.filter(func(t): return t != null and is_instance_valid(t) and t in player_party)


## What a sworn foe does with its turn: the blow it chose, or, before a guard, no blow at all.
func _keep_oath(foe: Combatant, action: Dictionary) -> Dictionary:
	var patience: int = _oath_patience(foe)
	if patience <= 0:
		return action
	var struck: Array = _heroes_struck_by(action)
	var cfg := _cadence_config(foe)
	var announced: bool = str(action.get("type", "")) == "charge" or (not cfg.is_empty() and str(action.get("ability_id", "")) == str(cfg["signature"]))
	var due: bool = bool(foe.get_meta("_oath_due", false))
	foe.set_meta("_oath_due", false)
	if due and not announced and struck.is_empty():
		## It said "next round, I strike", so it does: a guard or a buff rolled for this turn gives way.
		action = {"type": "attack", "combatant": foe, "target": player_party.filter(func(p): return is_instance_valid(p) and p.is_alive).front(), "speed": action.get("speed", 0.0)}
		struck = _heroes_struck_by(action)
	if announced or not struck.any(func(h): return _guards_this_round(h)):
		foe.set_meta("_oath_held", 0)
		return action
	var held: int = int(foe.get_meta("_oath_held", 0)) + 1
	if held > patience:
		foe.set_meta("_oath_held", 0)
		_say_oath(foe, "struck")
		return action
	foe.set_meta("_oath_held", held)
	## A wind-up is its own warning, so the patience line is only for a next turn that can bring an unannounced blow.
	var winds_up_next: bool = not cfg.is_empty() and str(BossCadence.next(foe.get_meta("_cadence", {}), cfg)["beat"]) != BossCadence.BEAT_PLAIN
	foe.set_meta("_oath_due", held == patience and not winds_up_next)
	_say_oath(foe, "warning" if bool(foe.get_meta("_oath_due")) else "hold")
	return {"type": "oath", "combatant": foe, "speed": action.get("speed", 0.0)}


func _say_oath(foe: Combatant, kind: String) -> void:
	var dlg = get_node_or_null("/root/BossDialogue")
	if dlg != null and dlg.has_method("get_oath_line"):
		_speak_boss_bark(foe, dlg.get_oath_line(_boss_persona_id(foe), kind))


## The announced blow has landed: the boss points at the opening it leaves, unless its guard is already up.
func _speak_the_opening(boss: Combatant, action: Dictionary) -> void:
	var cfg := _cadence_config(boss)
	if cfg.is_empty() or str(action.get("type", "")) != "ability" or str(action.get("ability_id", "")) != str(cfg["signature"]) or not is_battle_active():
		return  # the charge turn names the same ability: the opening comes after the blow, not during the wind-up
	boss.set_meta("_cue_rhythm", player_party.any(func(h): return h != null and is_instance_valid(h) and h.is_alive and h.is_defending))
	if not boss.is_alive or boss.active_buffs.any(func(b): return str(b.get("stat", "")) == "defense" and float(b.get("modifier", 1.0)) > 1.0):
		return
	_speak_cue(boss, "after_release")


## One of the lines a boss keeps for `cue`, spoken because the thing it states has just happened. False when it has none.
func _speak_cue(boss: Combatant, cue: String) -> bool:
	var dlg = get_node_or_null("/root/BossDialogue")
	if boss == null or not is_instance_valid(boss) or not boss.is_alive or dlg == null or not dlg.has_method("get_cue_lines"):
		return false
	var lines: Array = dlg.get_cue_lines(_boss_persona_id(boss), cue)
	if lines.is_empty():
		return false
	_speak_boss_bark(boss, str(lines.pick_random()))
	return true


## The Lockward's counter stance raises his attack while it stands: "Now is a trap" when it goes up, "The flank is open" when it runs out.
func _poll_guard_cues() -> void:
	var dlg = get_node_or_null("/root/BossDialogue")
	if dlg == null or not dlg.has_method("get_cue_lines"):
		return
	for foe in enemy_party:
		if foe == null or not is_instance_valid(foe) or not foe.is_alive or dlg.get_cue_lines(_boss_persona_id(foe), "guard_up").is_empty():
			continue
		var stands: bool = foe.active_buffs.any(func(b): return str(b.get("stat", "")) == "attack" and float(b.get("modifier", 1.0)) > 1.0)
		var was: String = str(foe.get_meta("_cue_guard", ""))
		if stands and was != "up":
			foe.set_meta("_cue_guard", "up")
			foe.set_meta("_cue_flank", false)
			_speak_cue(foe, "guard_up")
		elif not stands and was == "up":
			foe.set_meta("_cue_guard", "down")
			_speak_cue(foe, "guard_down")


## A foe with a changing weakness answers the cast that just hit it, when the answer differs from its last; the Lockward grants a hit through the opening once per opening.
func _speak_to_the_hit(target: Combatant, amount: int, _is_crit: bool, element: String, _elemental_mod: float) -> void:
	_speak_to_the_dip(target, amount)
	if amount <= 0 or target == null or not is_instance_valid(target) or not (target in enemy_party) or not target.has_meta("monster_type") or not EncounterSystem:
		return
	var row: Dictionary = EncounterSystem.monster_database.get(str(target.get_meta("monster_type", "")), {})
	if element != "" and not (row.get("weakness_cycle", []) as Array).is_empty():
		var answer: String = "cast_matched" if target.is_weak_to(element) else "cast_mismatched"
		if str(target.get_meta("_cue_cast", "")) != answer:
			target.set_meta("_cue_cast", answer)
			_speak_cue(target, answer)
	elif str(target.get_meta("_cue_guard", "")) == "down" and not bool(target.get_meta("_cue_flank", false)):
		target.set_meta("_cue_flank", true)
		_speak_cue(target, "flank_struck")


## A hero falls under DIP_AT of max HP: a foe that keeps a "health_dips" line says it, once until that hero is healed past DIP_REARM.
const DIP_AT := 0.6
const DIP_REARM := 0.8
func _speak_to_the_dip(target: Combatant, amount: int) -> void:
	if amount <= 0 or target == null or not is_instance_valid(target) or not (target in player_party) or not target.is_alive or target.max_hp <= 0:
		return
	var share := float(target.current_hp) / target.max_hp
	if share >= DIP_AT or bool(target.get_meta("_cue_dipped", false)):
		return
	for foe in enemy_party:
		if _speak_cue(foe, "health_dips"):
			target.set_meta("_cue_dipped", true)
			return


## A healed hero can dip again.
func _rearm_the_dip(target: Combatant, _amount: int = 0) -> void:
	if target != null and is_instance_valid(target) and target.max_hp > 0 and float(target.current_hp) / target.max_hp >= DIP_REARM:
		target.set_meta("_cue_dipped", false)


## A foe that wants no steel says so when a hero's blow lands on it, at most once a round; the Knight names a blow struck after a guarded release.
func _speak_to_the_blade(attacker: Combatant, target: Combatant, amount: int) -> void:
	if amount <= 0 or not (attacker in player_party) or target == null or not is_instance_valid(target) or not (target in enemy_party):
		return
	if bool(target.get_meta("_cue_rhythm", false)):
		target.set_meta("_cue_rhythm", false)  # guarded the blow, then struck: the rhythm read
		if _speak_cue(target, "rhythm_read"):
			return
	if int(target.get_meta("_cue_blade_round", -1)) == current_round:
		return
	if _speak_cue(target, "blade_struck"):
		target.set_meta("_cue_blade_round", current_round)


## The charge turn: the boss spends it gathering, and says so in its own words when story authored them.
func _execute_boss_charge(boss: Combatant, ability_id: String) -> void:
	var ult: Dictionary = _ultimate_config(JobSystem.get_ability(ability_id))
	if not ult.is_empty():
		_execute_ultimate_charge(boss, ability_id, ult)
		return
	var lines := _charge_lines(boss)
	var authored := str(lines.get("charge_line", ""))
	battle_log_message.emit("[color=cyan]%s[/color]" % authored if authored != "" \
		else "[color=cyan]%s is gathering power for %s![/color]" % [boss.combatant_name, _ability_display_name(ability_id)])
	var barks: Array = lines.get("charge_barks", [])
	if not barks.is_empty():
		_speak_boss_bark(boss, str(barks.pick_random()))


## A status landed on a cadence boss; an interrupting one mid-charge breaks the breath.
func _on_cadence_status(status: String, boss: Combatant) -> void:
	_on_ultimate_status(status, boss)
	if _cadence_config(boss).is_empty():
		return
	var after := BossCadence.on_status(boss.get_meta("_cadence", {}), _cadence_config(boss), status)
	boss.set_meta("_cadence", after)
	if bool(after.get("interrupted", false)):
		var broken_log := str(_charge_lines(boss).get("interrupted_log", ""))
		battle_log_message.emit("[color=yellow]%s[/color]" % broken_log if broken_log != "" \
			else "[color=yellow]%s's charge is broken![/color]" % boss.combatant_name)
		boss_charge_broken.emit(boss, status)
		_speak_boss_bark(boss, str(_charge_lines(boss).get("interrupted_bark", "")))
		boss_charge_changed.emit(boss, false)


## A boss's authored cadence bark: logged in its voice and shown as its taunt bubble. Unauthored ("") says nothing.
func _speak_boss_bark(boss: Combatant, line: String) -> void:
	if line.strip_edges() == "":
		return
	_log_boss_line(boss, line)
	boss_cadence_bark.emit(boss, line)
	boss_taunt.emit(boss, line)


## One spoken line from a signature's authored pool (story's boss_dialogue signatures); "*...*" narration is never voiced. "" when none.
func _signature_line(boss: Combatant, ability_id: String, kind: String) -> String:
	var dlg = get_node_or_null("/root/BossDialogue")
	if boss == null or not is_instance_valid(boss) or dlg == null or not dlg.has_method("get_signature_lines"):
		return ""
	var pool: Array = (dlg.get_signature_lines(_boss_persona_id(boss), ability_id) as Dictionary).get(kind, [])
	var spoken: Array = pool.filter(func(l): return not str(l).begins_with("*"))
	return str(spoken.pick_random()) if not spoken.is_empty() else ""


## A signature's "*...*" narration for the battle log, asterisks dropped; "" when story wrote none (or no ability is named).
func _signature_narration(boss: Combatant, ability_id: String, kind: String) -> String:
	var dlg = get_node_or_null("/root/BossDialogue")
	if ability_id == "" or boss == null or not is_instance_valid(boss) or dlg == null or not dlg.has_method("get_signature_lines"):
		return ""
	for l in (dlg.get_signature_lines(_boss_persona_id(boss), ability_id) as Dictionary).get(kind, []):
		var text: String = str(l).strip_edges()
		if text.begins_with("*") and text.ends_with("*") and text.length() > 2:
			return text.substr(1, text.length() - 2).strip_edges()
	return ""


## The boss says a signature line of `kind`; false when nothing is authored for it.
func _signature_say(boss: Combatant, ability_id: String, kind: String) -> bool:
	var line := _signature_line(boss, ability_id, kind)
	_speak_boss_bark(boss, line)
	return line != ""


## The living enemy whose signature `ability_id` is (the one who speaks when the party answers it), or null.
func _signature_speaker(ability_id: String) -> Combatant:
	for e in enemy_party:
		if e != null and is_instance_valid(e) and e.is_alive and _signature_line(e, ability_id, "counter") != "":
			return e
	return null


## Battle over: every boss still charging stops, once, so a listener never holds its charge state into the next fight.
func _settle_cadence_edges() -> void:
	for c in enemy_party:
		if is_instance_valid(c) and _ultimate_is_charging(c):
			var st: Dictionary = (c.get_meta("_ult") as Dictionary).duplicate()
			st["phase"] = "build"
			c.set_meta("_ult", st)
			boss_charge_changed.emit(c, false)
	for c in enemy_party:
		if is_instance_valid(c) and c.has_meta("_cadence") and BossCadence.is_charging(c.get_meta("_cadence", {})):
			c.set_meta("_cadence", BossCadence.fresh_state())
			boss_charge_changed.emit(c, false)


## The action the live ladder picks for an enemy, with none of the theatre: HeadlessBattleResolver asks this, so a grind
## fights the boss a player does. Its own picker cast the highest-multiplier ability every round (Glacius: Absolute Zero
## on all five, four rounds running) where this ladder rolls utility, a power-weighted spell or a plain attack.
func enemy_choice(combatant: Combatant, alive_allies: Array, alive_enemies: Array) -> Dictionary:
	return _make_ai_decision(combatant, alive_allies, alive_enemies, true)


func _make_ai_decision(combatant: Combatant, alive_allies: Array, alive_enemies: Array, quiet: bool = false) -> Dictionary:
	"""Make AI decision for action selection — behavior varies by monster archetype"""
	# Get available abilities
	var available_abilities = []
	if combatant.job and combatant.job.has("abilities"):
		for ability_id in combatant.job["abilities"]:
			var ability = JobSystem.get_ability(ability_id)
			# Tick 374: route through JobSystem.get_ability_mp_cost so
			# any passive mp_cost_multiplier on enemy combatants (rare
			# but possible for bosses with equipped passives) affects
			# their affordability check too.
			if not ability.is_empty() and combatant.current_mp >= JobSystem.get_ability_mp_cost(combatant, ability_id) \
					and not _self_buff_is_already_worn(combatant, ability):
				available_abilities.append(ability)

	# Wave E — BossDialogue intent picker. Fires for ANY boss with a
	# data/boss_dialogue.json entry (Masterites OR bespoke bosses like
	# Mordaine). Scripted-floor deterministic — picks an intent on phase
	# transition (1→2 at 66% HP, 2→3 at 33% HP), stores it on combatant
	# meta, and emits a non-blocking boss_taunt for BattleScene to bubble.
	# Result of pick_intent feeds the existing archetype/masterite match
	# ladders via combatant.get_meta("llm_intent"); those ladders read
	# the meta to bias their weighted choices (no abilities invented).
	_update_boss_dialogue_phase(combatant, quiet)

	var cadence_action := _cadence_action(combatant, alive_enemies, quiet)
	if not cadence_action.is_empty():
		return cadence_action
	## A clocked signature is the clock's alone: the ladder casting it unannounced would make the charge and enemy_signature_in lie.
	var clocked_sig := str(_cadence_config(combatant).get("signature", ""))
	if clocked_sig != "":
		available_abilities = available_abilities.filter(func(a): return str(a.get("id", "")) != clocked_sig)

	## A boss_ultimate (the Rat King's Royal Flush) is never a ladder pick: it charges and releases on its own gate.
	var ult_action := _ultimate_action(combatant, alive_enemies, quiet)
	if not ult_action.is_empty():
		return ult_action
	available_abilities = available_abilities.filter(func(a): return not (a is Dictionary and a.has("boss_ultimate")))

	var cheese_action: Dictionary = _maybe_cheese_it_action(combatant, available_abilities)
	if not cheese_action.is_empty():
		return cheese_action
	## Don't waste a utility roll on Cheese It! when the cap, cooldown, or a standing wall forbids it.
	available_abilities = available_abilities.filter(
		func(a): return not (bool(a.get("covers_caster", false)) and not _cheese_it_allowed(combatant, a))
	)

	# Masterite bosses use specialized AI
	if combatant.has_meta("masterite") and combatant.get_meta("masterite"):
		return _lock_action_to_taunter(combatant, _make_masterite_decision(combatant, alive_allies, alive_enemies, available_abilities), alive_enemies)

	# Check for adaptive behavior (enemy AI learns from player patterns)
	var adaptation_level = _get_current_adaptation_level()
	var region_id: String = AutogrindSystem.current_region_id if AutogrindSystem else ""
	var intent: String = combatant.get_meta("llm_intent", "")
	# Task 4: widened tags force the counter path even at adaptation_level 0.
	var intent_forces_counter: bool = _intent_forces_counter(intent)
	var counter_strategy: String = _resolve_counter_strategy(region_id, intent)

	if (adaptation_level > 0 or intent_forces_counter) and not counter_strategy.is_empty():
		var ci_bias: Dictionary = _bias_by_intent(combatant.get_meta("llm_intent", ""))
		var counter_chance: float
		if intent_forces_counter:
			# Fresh region (adaptation_level 0): floor so LLM/scripted intent still fires.
			counter_chance = _intent_forced_counter_chance(ci_bias)
		else:
			counter_chance = 0.3 * adaptation_level  # 30%/60%/90%
			# Tick 116: scale counter_chance by the LLM intent's
			# counter_action_chance bias. The "exploit_pattern" intent is
			# specifically about countering the player's patterns — pre-fix
			# its counter_action_chance bias (1.6x) was set in the bias dict
			# but NOTHING read it, so picking "exploit_pattern" produced
			# the same counter rate as no intent at all. Now an LLM that
			# chooses "exploit_pattern" actually counters more often
			# (30/60/90% × 1.6 = 48/96/100% clamped).
			counter_chance = clampf(counter_chance * float(ci_bias.get("counter_action_chance", 1.0)), 0.0, 1.0)
		if randf() < counter_chance:
			var counter_action = _get_counter_action(combatant, counter_strategy, alive_allies, alive_enemies, available_abilities)
			if not counter_action.is_empty():
				if not quiet:
					battle_log_message.emit("The enemy anticipates your strategy...")
				return _lock_action_to_taunter(combatant, counter_action, alive_enemies)

	# Determine AI archetype from stats and abilities
	var archetype = _get_ai_archetype(combatant, available_abilities)
	return _apply_music_aggro(combatant, _execute_archetype_ai(combatant, archetype, available_abilities, alive_allies, alive_enemies), alive_enemies, quiet)


## The stat each self-buff effect raises, as `_execute_support_ability` applies it.
const SELF_BUFF_STAT := {"defense_up": "defense", "magic_defense_up": "magic_defense", "attack_up": "attack", "adapt_resistance": "defense"}
## A worn buff with this many turns left or fewer may be renewed.
const SELF_BUFF_RENEW_TURNS := 1


## True when a self-targeted stat buff would change nothing: the caster already wears one at least as strong with turns left.
## Glacius rolled Frost Armor on 41% of turns whether or not it was up, spending 15 MP and the turn to refresh a 3-turn buff.
func _self_buff_is_already_worn(combatant: Combatant, ability: Dictionary) -> bool:
	if str(ability.get("target_type", "")) != "self" or not SELF_BUFF_STAT.has(str(ability.get("effect", ""))):
		return false
	var stat: String = SELF_BUFF_STAT[str(ability.get("effect", ""))]
	# Adapt authors no strength; its arm falls back to ADAPT_DEF_MOD, so judge it by that.
	var strength: float = float(ability.get("stat_modifier", ADAPT_DEF_MOD if str(ability.get("effect", "")) == "adapt_resistance" else 1.0))
	for buff in combatant.active_buffs:
		if str(buff.get("stat", "")) == stat and float(buff.get("modifier", 1.0)) >= strength \
				and int(buff.get("remaining_turns", 0)) > SELF_BUFF_RENEW_TURNS:
			return true
	return false


## HP per point of the level curve that makes an enemy a tank. 120 keeps all 66 gate-reaching monsters on their x10-era archetype.
const TANK_HP_PER_CURVE := 120.0


## An enemy's authored level (combatants never store it), else its job level.
func _archetype_level(combatant: Combatant) -> int:
	if combatant.has_meta("spawn_level"):
		return int(combatant.get_meta("spawn_level"))   # a floor's re-levelled spawn is judged at the level it fights at
	if combatant.has_meta("monster_type") and EncounterSystem:
		var row: Variant = EncounterSystem.monster_database.get(combatant.get_meta("monster_type", ""), null)
		if row is Dictionary:
			return int((row as Dictionary).get("level", combatant.job_level))
	return combatant.job_level


func _get_ai_archetype(combatant: Combatant, available_abilities: Array) -> String:
	"""Derive AI behavior archetype from combatant stats and abilities"""
	var healing_abilities = available_abilities.filter(func(a): return a.get("type", "") == "healing")
	var magic_abilities = available_abilities.filter(func(a): return a.get("type", "") == "magic")
	var debuff_abilities = available_abilities.filter(func(a): return a.get("type", "") in ["debuff", "status"])

	# Check for explicit ai_pattern in monster data
	if combatant.has_meta("monster_type"):
		var mt = combatant.get_meta("monster_type", "")
		if EncounterSystem and mt in EncounterSystem.monster_database:
			var ai = EncounterSystem.monster_database[mt].get("ai_pattern", "")
			if ai != "":
				return ai

	# Healer: has healing abilities
	if healing_abilities.size() > 0:
		return "healer"
	# Caster: magic stat significantly higher than attack, has magic abilities
	if combatant.magic > combatant.attack * 1.3 and magic_abilities.size() > 0:
		return "caster"
	# Debuffer: has debuff/status abilities and isn't purely physical
	if debuff_abilities.size() > 0:
		return "debuffer"
	# Tank: high HP and defense relative to attack, HP judged against its level's curve so the gate reads the same at every level.
	if combatant.defense > combatant.attack * 0.5 and combatant.max_hp >= TANK_HP_PER_CURVE * Combatant.level_multiplier(_archetype_level(combatant)):
		return "tank"
	# Assassin: very fast, targets wounded enemies
	if combatant.speed >= 18:
		return "assassin"
	# Brute: everything else (high attack, straightforward)
	return "brute"


func _execute_archetype_ai(combatant: Combatant, archetype: String, abilities: Array, alive_allies: Array, alive_enemies: Array) -> Dictionary:
	"""Execute AI logic based on archetype"""
	var action := {}
	match archetype:
		"healer":
			action = _ai_healer(combatant, abilities, alive_allies, alive_enemies)
		"caster":
			action = _ai_caster(combatant, abilities, alive_enemies)
		"debuffer":
			action = _ai_debuffer(combatant, abilities, alive_allies, alive_enemies)
		"tank":
			action = _ai_tank(combatant, abilities, alive_allies, alive_enemies)
		"assassin":
			action = _ai_assassin(combatant, abilities, alive_enemies)
		_:
			action = _ai_brute(combatant, abilities, alive_enemies)
	return _lock_action_to_taunter(combatant, action, alive_enemies)


func _ai_healer(combatant: Combatant, abilities: Array, alive_allies: Array, alive_enemies: Array) -> Dictionary:
	"""Healer AI: prioritize healing low-HP allies, attack only when no one needs healing"""
	var healing_abilities = abilities.filter(func(a): return a.get("type", "") == "healing")
	var low_hp_allies = alive_allies.filter(func(a): return a.get_hp_percentage() < 60.0)

	# Heal the most wounded ally (70% chance when someone is hurt)
	if low_hp_allies.size() > 0 and healing_abilities.size() > 0 and randf() < 0.7:
		low_hp_allies.sort_custom(func(a, b): return a.get_hp_percentage() < b.get_hp_percentage())
		var heal = healing_abilities[randi() % healing_abilities.size()]
		return {
			"type": "ability",
			"combatant": combatant,
			"ability_id": heal.get("id", ""),
			"targets": [low_hp_allies[0]],
			"speed": _compute_action_speed(combatant, "ability", heal)
		}

	# Buff/support abilities if available
	var support_abilities = abilities.filter(func(a): return a.get("type", "") in ["buff", "support"])
	if support_abilities.size() > 0 and randf() < 0.4:
		var buff = support_abilities[randi() % support_abilities.size()]
		## Bad Vibes and Peace Sign are enemy-facing. This branch used to pick a random ally.
		var targets: Array = _utility_targets(combatant, buff, alive_allies, alive_enemies)
		if not targets.is_empty():
			return {
				"type": "ability",
				"combatant": combatant,
				"ability_id": buff.get("id", ""),
				"targets": targets,
				"speed": _compute_action_speed(combatant, "ability", buff)
			}

	## The docstring says "attack only when no one needs healing" and the attack was a BASIC one, so
	## a healer's own offensive kit was decoration: elder_mushroom never released a spore in its life.
	## Same 30% as _ai_brute rather than a new invented number; healing and support still come first.
	var offensive_abilities = abilities.filter(func(a): return a.get("type", "") in ["physical", "magic"])
	if offensive_abilities.size() > 0 and randf() < 0.3:
		var spell = offensive_abilities[randi() % offensive_abilities.size()]
		return {
			"type": "ability",
			"combatant": combatant,
			"ability_id": spell.get("id", ""),
			"targets": [_choose_target(combatant, alive_enemies, spell)],
			"speed": _compute_action_speed(combatant, "ability", spell)
		}

	# Fallback: basic attack
	var target = _choose_target(combatant, alive_enemies, {})
	return {"type": "attack", "combatant": combatant, "target": target, "speed": _compute_action_speed(combatant, "attack")}


func _ai_caster(combatant: Combatant, abilities: Array, alive_enemies: Array) -> Dictionary:
	"""Caster AI: strongly prefer magic abilities, target weaknesses when possible"""
	var magic_abilities = abilities.filter(func(a): return a.get("type", "") == "magic")

	# Wave E — BossDialogue intent bias. Scales the 75% spell-cast roll
	# by the intent's "attack_weight" multiplier (default 1.0 = no change).
	# 'aggress' tilts toward more spells, 'turtle' away unless the intent names a spell. The roll
	# remains randomized — the LLM never names the spell.
	var intent_id: String = combatant.get_meta("llm_intent", "")
	var bias: Dictionary = _bias_by_intent(intent_id)
	## The intent's authored ability bias reaches the caster's picks too, as it does the tank's and assassin's; {} for no intent.
	var ability_bias: Dictionary = _intent_ability_bias(combatant)
	var favoured: Dictionary = _favoured_in_pool(magic_abilities, ability_bias)
	var cast_chance: float = 0.75 * float(bias.get("attack_weight", 1.0))
	## A posture that names a spell does not cut casting: turtle's 0.6 made "Null Field" mean fewer Null Fields.
	if not favoured.is_empty():
		cast_chance = maxf(cast_chance, 0.75)
	cast_chance = clampf(cast_chance, 0.1, 0.99)
	var caster_utility: Dictionary = _ai_utility_action(combatant, abilities, alive_enemies, 0.2, ability_bias)
	if not caster_utility.is_empty():
		return caster_utility

	# 75% chance (intent-biased) to cast a spell if MP allows
	if magic_abilities.size() > 0 and randf() < cast_chance:
		# Prefer spells that exploit target weaknesses
		## Was: keep the single highest-scoring spell. Measured, Mordaine cast firaga 2268 times in
		## 3000 turns and NOTHING else — void_pulse, the W1 final boss's silence, never once. Same
		## single-slot rule the tank and assassin had; scoring still orders the list, the bias just
		## stops it being the only entry that can win. Weakness leads the sort unless an intent names a spell.
		var scored: Array = magic_abilities.duplicate()
		scored.sort_custom(func(a, b): return _caster_spell_score(a, alive_enemies) > _caster_spell_score(b, alive_enemies))
		## The announced spell takes the top slot; the bias then weighs it as before, so the cap still bounds it.
		if not favoured.is_empty():
			scored.erase(favoured)
			scored.push_front(favoured)
		var best_spell = _pick_biased_by_power(scored, ability_bias)
		if best_spell.is_empty():
			best_spell = magic_abilities[0]

		var spell_target = _choose_target(combatant, alive_enemies, best_spell)
		return {
			"type": "ability",
			"combatant": combatant,
			"ability_id": best_spell.get("id", ""),
			"targets": [spell_target],
			"speed": _compute_action_speed(combatant, "ability", best_spell)
		}

	# Fallback: basic attack
	var target = _choose_target(combatant, alive_enemies, {})
	return {"type": "attack", "combatant": combatant, "target": target, "speed": _compute_action_speed(combatant, "attack")}


func _ai_debuffer(combatant: Combatant, abilities: Array, alive_allies: Array, alive_enemies: Array) -> Dictionary:
	"""Debuffer AI: apply status effects early, then fall back to damage"""
	var debuff_abilities = abilities.filter(func(a): return a.get("type", "") in ["debuff", "status"])
	var offensive_abilities = abilities.filter(func(a): return a.get("type", "") in ["physical", "magic"])

	# 55% chance to debuff, preferring targets without existing debuffs
	if debuff_abilities.size() > 0 and randf() < 0.55:
		var debuff = debuff_abilities[randi() % debuff_abilities.size()]
		# Pick a target that doesn't already have too many statuses.
		# Field name: Combatant exposes `status_effects` (Array[String]), not
		# `active_statuses` — the prior code always resolved to 0 and picked
		# alive_enemies[0] every time, defeating the "prefer clean target"
		# heuristic.
		var target = alive_enemies[0]
		var fewest_statuses = 999
		for enemy in alive_enemies:
			var status_count = enemy.status_effects.size() if "status_effects" in enemy else 0
			if status_count < fewest_statuses:
				fewest_statuses = status_count
				target = enemy
		return {
			"type": "ability",
			"combatant": combatant,
			"ability_id": debuff.get("id", ""),
			"targets": [target],
			"speed": _compute_action_speed(combatant, "ability", debuff)
		}

	# Use offensive ability
	if offensive_abilities.size() > 0 and randf() < 0.4:
		var spell = offensive_abilities[randi() % offensive_abilities.size()]
		var target = _choose_target(combatant, alive_enemies, spell)
		return {
			"type": "ability",
			"combatant": combatant,
			"ability_id": spell.get("id", ""),
			"targets": [target],
			"speed": _compute_action_speed(combatant, "ability", spell)
		}

	# Fallback: basic attack
	var target = _choose_target(combatant, alive_enemies, {})
	return {"type": "attack", "combatant": combatant, "target": target, "speed": _compute_action_speed(combatant, "attack")}


## Foe rows are single_enemy and all_enemies. "all_enemies" does not contain the substring "enemy".
## self stays on the caster. all_allies is every living ally. all_rat_allies is every other living ally whose monster id has "rat" as its own token. Any other row keeps the old rule: the most wounded ally under half HP, else the caster.
func _utility_targets(combatant: Combatant, ability: Dictionary, alive_allies: Array, alive_enemies: Array) -> Array:
	var target_type := str(ability.get("target_type", "self"))
	if target_type == "all_enemies":
		return alive_enemies.duplicate()
	if target_type == "single_enemy":
		if alive_enemies.is_empty():
			return []
		var foe: Combatant = _choose_target(combatant, alive_enemies, ability)
		if foe == null:
			return []
		return [foe]
	if target_type == "self":
		return [combatant]
	if target_type == "all_allies":
		if alive_allies.is_empty():
			return [combatant]
		return alive_allies.duplicate()
	if target_type == "all_rat_allies":
		var rats: Array = []
		for ally in alive_allies:
			if ally == null or not is_instance_valid(ally) or not ally.is_alive or ally == combatant:
				continue
			if _monster_id_is_rat(ally):
				rats.append(ally)
		return rats
	var low_hp_allies: Array = alive_allies.filter(func(a): return a != null and a.get_hp_percentage() < 50.0)
	if low_hp_allies.size() > 0:
		low_hp_allies.sort_custom(func(a, b): return a.get_hp_percentage() < b.get_hp_percentage())
		return [low_hp_allies[0]]
	return [combatant]


## A rat is a monster whose id has "rat" as its own underscore token. "curator" contains those letters and is not one.
func _monster_id_is_rat(combatant: Combatant) -> bool:
	if combatant == null or not is_instance_valid(combatant) or not combatant.has_meta("monster_type"):
		return false
	return str(combatant.get_meta("monster_type", "")).split("_").has("rat")


## Shared utility slot. _ai_tank had one; assassin, brute and caster did not, so 25 monsters
## carried support abilities no archetype they reach could ever select — including Voltharion's
## storm_gathering, whose own comment says "without this the telegraph never lands", and two
## Spotlight Duel minibosses. Returns {} when the roll declines, so callers fall through unchanged.
func _ai_utility_action(combatant: Combatant, abilities: Array, alive_enemies: Array, chance: float, bias: Dictionary = {}) -> Dictionary:
	var utility: Array = abilities.filter(func(a): return a.get("type", "") in UTILITY_ABILITY_TYPES)
	## These are OPENERS, not spam. As a flat per-turn roll the slot cost the common roster ~21% of
	## its damage output — measured as party HP lost over 25 rounds — because a howl or a web_shot
	## deals nothing and add_buff only refreshes a duration. Each utility ability fires at most once
	## per combatant per battle, so a wolf howls and then fights, and Voltharion's storm_gathering
	## telegraphs instead of stuttering.
	var spent: Dictionary = combatant.get_meta("_utility_spent", {})
	utility = utility.filter(func(a): return not spent.has(str(a.get("id", ""))))
	if utility.is_empty() or randf() >= chance:
		return {}
	var pick: Dictionary = _pick_uniform(utility, bias)
	## These three archetypes are handed enemies, not allies. A foe row goes to the party;
	## a self-buff stays on the caster. Passing alive_enemies in as allies aimed a self-buff at the party.
	var targets: Array = _utility_targets(combatant, pick, [combatant], alive_enemies)
	if targets.is_empty():
		return {}
	spent[str(pick.get("id", ""))] = true
	combatant.set_meta("_utility_spent", spent)
	return {
		"type": "ability",
		"combatant": combatant,
		"ability_id": pick.get("id", ""),
		"targets": targets,
		"speed": _compute_action_speed(combatant, "ability", pick)
	}


## The pool's most-favoured ability by the intent's bias (first in pool order on a tie), or {} when the bias favours none of it.
func _favoured_in_pool(pool: Array, bias: Dictionary) -> Dictionary:
	var best: Dictionary = {}
	var best_w: float = 1.0
	for a in pool:
		var w: float = float(bias.get(str(a.get("id", "")), 1.0))
		if w > best_w:
			best = a
			best_w = w
	return best


## Caster ordering: raw power, doubled when an enemy is weak to the spell's element. Combatant's
## field is elemental_weaknesses, not weaknesses — a prior typo silently errored at runtime here.
func _caster_spell_score(spell: Dictionary, alive_enemies: Array) -> float:
	var element: String = str(spell.get("element", ""))
	var score: float = _ability_power(spell)
	if element == "":
		return score
	for enemy in alive_enemies:
		if enemy != null and "elemental_weaknesses" in enemy and element in enemy.elemental_weaknesses:
			score *= 2.0
	return score


## Prefers the strongest, without being ONLY the strongest. Three archetypes sorted by power and
## took [0] unconditionally, so a 5-ability boss fought with 1 move: Pyrroth showed magma_eruption
## and nothing else, Voltharion one spell, dark_knight's life_drain lost a 1.5 tie to the sort.
func _pick_biased_by_power(sorted_desc: Array, bias: Dictionary = {}) -> Dictionary:
	if sorted_desc.is_empty():
		return {}
	if sorted_desc.size() > 1 and _bias_touches(sorted_desc, bias):
		var base: Array = [0.5]
		for i in range(1, sorted_desc.size()):
			base.append(0.5 / (sorted_desc.size() - 1))
		return _pick_weighted(sorted_desc, base, bias)
	if sorted_desc.size() == 1 or randf() < 0.5:
		return sorted_desc[0]
	return sorted_desc[1 + randi() % (sorted_desc.size() - 1)]



## Uniform over the pool, scaled by the intent's bias. With no bias naming this pool, the original draw runs unchanged.
func _pick_uniform(pool: Array, bias: Dictionary = {}) -> Dictionary:
	if pool.size() > 1 and _bias_touches(pool, bias):
		var base: Array = []
		for i in pool.size():
			base.append(1.0)
		return _pick_weighted(pool, base, bias)
	return pool[randi() % pool.size()]


func _bias_touches(pool: Array, bias: Dictionary) -> bool:
	if bias.is_empty():
		return false
	for a in pool:
		if bias.has(str(a.get("id", ""))):
			return true
	return false


## The ladder's own odds (`base`) times each ability's authored multiplier, so an intent tilts the pick and never replaces it.
func _pick_weighted(pool: Array, base: Array, bias: Dictionary) -> Dictionary:
	var weights: Array[float] = []
	var total: float = 0.0
	for i in pool.size():
		var w: float = float(base[i]) * float(bias.get(str(pool[i].get("id", "")), 1.0))
		weights.append(w)
		total += w
	var r: float = randf() * total
	for i in pool.size():
		r -= weights[i]
		if r < 0.0:
			return pool[i]
	return pool[pool.size() - 1]

func _ai_tank(combatant: Combatant, abilities: Array, alive_allies: Array, alive_enemies: Array) -> Dictionary:
	"""Tank AI: use defensive abilities, protect allies, heavy single hits"""
	## "summon" joins the utility pool and "magic" the offensive one, because this filter was
	## PERMISSION where it meant PREFERENCE: Pyrroth and Glacius classify as tanks and their breath
	## is magic, so neither dragon could ever pick it. Same for the Rat King's summons.
	## Unified with the shared list; it gains `song`, which no monster in the roster authors.
	var defensive_abilities = abilities.filter(func(a): return a.get("type", "") in UTILITY_ABILITY_TYPES)
	var physical_abilities = abilities.filter(func(a): return a.get("type", "") in ["physical", "magic"])

	var bias: Dictionary = _intent_ability_bias(combatant)
	# Use defensive/buff ability if available (40% chance)
	## An intent naming a utility ability also lifts this gate by its bias (capped 1.5x, so 60%): a lone
	## frost_armor could not be favoured WITHIN its pool, and Glacius's Frost Turtle changed nothing
	## (struktured 2026-10-06). No bias on the pool leaves exactly 0.4 and the same single draw.
	var utility_gate: float = 0.4
	for a in defensive_abilities:
		utility_gate = maxf(utility_gate, 0.4 * minf(float(bias.get(str(a.get("id", "")), 1.0)), 1.5))
	if defensive_abilities.size() > 0 and randf() < utility_gate:
		var buff = _pick_uniform(defensive_abilities, bias)
		## Lure, Infinite Loop, and Performance Review were aimed at the caster or a wounded ally.
		var targets: Array = _utility_targets(combatant, buff, alive_allies, alive_enemies)
		if not targets.is_empty():
			return {
				"type": "ability",
				"combatant": combatant,
				"ability_id": buff.get("id", ""),
				"targets": targets,
				"speed": _compute_action_speed(combatant, "ability", buff)
			}

	# Use strongest physical ability (50% chance)
	if physical_abilities.size() > 0 and randf() < 0.5:
		# Sorted on damage_multiplier: no ability authors `power`, so the old key was constant 0 and "strongest" was whichever happened to be first.
		physical_abilities.sort_custom(func(a, b): return _ability_power(a) > _ability_power(b))
		var ability = _pick_biased_by_power(physical_abilities, bias)
		var target = _choose_target(combatant, alive_enemies, ability)
		return {
			"type": "ability",
			"combatant": combatant,
			"ability_id": ability.get("id", ""),
			"targets": [target],
			"speed": _compute_action_speed(combatant, "ability", ability)
		}

	# Fallback: basic attack — tanks target the highest-threat enemy (most damage)
	var target = alive_enemies[0]
	var highest_atk = 0
	for enemy in alive_enemies:
		var threat = enemy.attack + enemy.magic
		if threat > highest_atk:
			highest_atk = threat
			target = enemy
	return {"type": "attack", "combatant": combatant, "target": target, "speed": _compute_action_speed(combatant, "attack")}


func _ai_assassin(combatant: Combatant, abilities: Array, alive_enemies: Array) -> Dictionary:
	"""Assassin AI: focus wounded targets, use abilities for burst damage"""
	var offensive_abilities = abilities.filter(func(a): return a.get("type", "") in ["physical", "magic"])

	# Target the most wounded enemy (finish them off)
	var target = alive_enemies[0]
	var lowest_hp_pct = 100.0
	for enemy in alive_enemies:
		var hp_pct = enemy.get_hp_percentage()
		if hp_pct < lowest_hp_pct:
			lowest_hp_pct = hp_pct
			target = enemy

	var bias: Dictionary = _intent_ability_bias(combatant)
	var assassin_utility: Dictionary = _ai_utility_action(combatant, abilities, alive_enemies, 0.25, bias)
	if not assassin_utility.is_empty():
		return assassin_utility

	# Use strongest offensive ability on wounded target (60% chance)
	if offensive_abilities.size() > 0 and randf() < 0.6:
		offensive_abilities.sort_custom(func(a, b): return _ability_power(a) > _ability_power(b))
		var ability = _pick_biased_by_power(offensive_abilities, bias)
		return {
			"type": "ability",
			"combatant": combatant,
			"ability_id": ability.get("id", ""),
			"targets": [target],
			"speed": _compute_action_speed(combatant, "ability", ability)
		}

	return {"type": "attack", "combatant": combatant, "target": target, "speed": _compute_action_speed(combatant, "attack")}


func _ai_brute(combatant: Combatant, abilities: Array, alive_enemies: Array) -> Dictionary:
	"""Brute AI: mostly physical attacks, occasionally use abilities"""
	var brute_utility: Dictionary = _ai_utility_action(combatant, abilities, alive_enemies, 0.2)
	if not brute_utility.is_empty():
		return brute_utility

	# 30% chance to use offensive ability
	if randf() < 0.3:
		var offensive_abilities = abilities.filter(
			func(a): return a.get("type", "") in ["physical", "magic"]
		)
		if offensive_abilities.size() > 0:
			var ability = offensive_abilities[randi() % offensive_abilities.size()]
			var target = _choose_target(combatant, alive_enemies, ability)
			return {
				"type": "ability",
				"combatant": combatant,
				"ability_id": ability.get("id", ""),
				"targets": [target],
				"speed": _compute_action_speed(combatant, "ability", ability)
			}

	# Default: basic attack, random target
	var target = _choose_target(combatant, alive_enemies, {})
	return {"type": "attack", "combatant": combatant, "target": target, "speed": _compute_action_speed(combatant, "attack")}


func _make_masterite_decision(combatant: Combatant, alive_allies: Array, alive_enemies: Array, available_abilities: Array) -> Dictionary:
	"""Specialized AI for Masterite bosses - each type fights differently.
	Phase escalation: behavior intensifies at 66% and 33% HP thresholds."""
	var masterite_type = combatant.get_meta("masterite_type", "")
	var hp_pct = combatant.get_hp_percentage()

	# Phase escalation: track and announce phase transitions
	var battle_phase = combatant.get_meta("masterite_battle_phase", 1)
	var new_phase = 1
	if hp_pct < 33.0:
		new_phase = 3
	elif hp_pct < 66.0:
		new_phase = 2
	if new_phase > battle_phase:
		combatant.set_meta("masterite_battle_phase", new_phase)
		var phase_names = {2: "enraged", 3: "desperate"}
		battle_log_message.emit("[color=%s]★ %s becomes %s! ★[/color]" % [AccessibilityPalette.penalty_bbcode(), combatant.combatant_name, phase_names.get(new_phase, "?")])
		# Phase transition: refresh proclamation buff
		combatant.active_buffs.clear()

	# Helper to find ability by ID from available list
	var find_ability = func(id: String) -> Dictionary:
		for a in available_abilities:
			if a.get("id", "") == id:
				return a
		return {}

	# All Masterites open with proclamation if they have no buffs yet
	if combatant.active_buffs.is_empty():
		var proc = find_ability.call("masterite_proclamation")
		if not proc.is_empty():
			return {"type": "ability", "combatant": combatant, "ability_id": "masterite_proclamation", "targets": [combatant], "speed": _compute_action_speed(combatant, "ability", proc)}

	# Wave E — BossDialogue intent bias. Reads the intent stashed by
	# `_update_boss_dialogue_phase` and scales the masterite-specific
	# probability tables below. Default 1.0 keeps the existing weighted
	# match ladder identical when no intent is active.
	var llm_intent: String = combatant.get_meta("llm_intent", "")
	var llm_bias: Dictionary = _bias_by_intent(llm_intent, masterite_type)

	match masterite_type:
		"warden":
			# DEFENSIVE WALL — iron guard, endurance test, crushing blow
			# Phase 2+: guard threshold rises, judgment unlocks
			# Phase 3: advance with guard+crushing combo, endurance every turn
			var warden_guard_threshold = 60.0 if battle_phase == 1 else 80.0
			# Phase 3: advance combo — iron guard then crushing blow in one turn
			if battle_phase >= 3 and combatant.current_ap >= 1 and randf() < 0.4:
				var guard = find_ability.call("masterite_iron_guard")
				var crush = find_ability.call("masterite_crushing_blow")
				if not guard.is_empty() and not crush.is_empty():
					var target = _choose_target(combatant, alive_enemies, {})
					battle_log_message.emit("[color=gray]The Warden braces and swings...[/color]")
					return {"type": "advance", "combatant": combatant, "actions": [
						{"type": "ability", "ability_id": "masterite_iron_guard", "targets": [combatant]},
						{"type": "ability", "ability_id": "masterite_crushing_blow", "targets": [target]},
					], "speed": _compute_action_speed(combatant, "attack")}
			# Wave E — bias 'turtle' UP / 'aggress' DOWN on iron_guard threshold.
			var guard_bias: float = float(llm_bias.get("iron_guard", 1.0))
			if hp_pct < (warden_guard_threshold * guard_bias) and not find_ability.call("masterite_iron_guard").is_empty():
				battle_log_message.emit("[color=gray]The Warden raises its shield...[/color]")
				return {"type": "ability", "combatant": combatant, "ability_id": "masterite_iron_guard", "targets": [combatant], "speed": _compute_action_speed(combatant, "ability")}
			var endurance_chance = [0.4, 0.6, 0.85][battle_phase - 1] * float(llm_bias.get("endurance_test", 1.0))
			if randf() < endurance_chance and not find_ability.call("masterite_endurance_test").is_empty():
				battle_log_message.emit("[color=gray]The Warden tests your resolve...[/color]")
				return {"type": "ability", "combatant": combatant, "ability_id": "masterite_endurance_test", "targets": alive_enemies, "speed": _compute_action_speed(combatant, "ability")}
			var crush_chance: float = 0.6 * float(llm_bias.get("crushing_blow", 1.0))
			if randf() < crush_chance and not find_ability.call("masterite_crushing_blow").is_empty():
				var target = _choose_target(combatant, alive_enemies, {})
				return {"type": "ability", "combatant": combatant, "ability_id": "masterite_crushing_blow", "targets": [target], "speed": _compute_action_speed(combatant, "ability")}
			if battle_phase >= 2 and not find_ability.call("masterite_judgment").is_empty():
				battle_log_message.emit("[color=gray]The Warden passes judgment...[/color]")
				var target = _choose_target(combatant, alive_enemies, {})
				return {"type": "ability", "combatant": combatant, "ability_id": "masterite_judgment", "targets": [target], "speed": _compute_action_speed(combatant, "ability")}

		"arbiter":
			# AGGRESSIVE EXECUTIONER — counter stance, precise strike, execution on wounded
			# Phase 2+: execution threshold rises, more aggressive
			# Phase 3: advance burst combos, execution on anyone below 60%
			var has_atk_buff = combatant.active_buffs.any(func(b): return b.get("stat") == "attack")
			if not has_atk_buff and not find_ability.call("masterite_counter_stance").is_empty():
				battle_log_message.emit("[color=gray]The Arbiter assumes a fighting stance...[/color]")
				return {"type": "ability", "combatant": combatant, "ability_id": "masterite_counter_stance", "targets": [combatant], "speed": _compute_action_speed(combatant, "ability")}
			var exec_threshold = [30.0, 50.0, 60.0][battle_phase - 1]
			var low_targets = alive_enemies.filter(func(e): return e.get_hp_percentage() < exec_threshold)
			if low_targets.size() > 0 and not find_ability.call("masterite_execution").is_empty():
				low_targets.sort_custom(func(a, b): return a.get_hp_percentage() < b.get_hp_percentage())
				battle_log_message.emit("[color=gray]The Arbiter locks onto %s...[/color]" % low_targets[0].combatant_name)
				return {"type": "ability", "combatant": combatant, "ability_id": "masterite_execution", "targets": [low_targets[0]], "speed": _compute_action_speed(combatant, "ability")}
			# Phase 3: advance burst — precise strike + measured blow
			if battle_phase >= 3 and combatant.current_ap >= 1 and randf() < 0.5:
				var precise = find_ability.call("masterite_precise_strike")
				var measured = find_ability.call("masterite_measured_blow")
				if not precise.is_empty() and not measured.is_empty():
					var target = _choose_target(combatant, alive_enemies, {})
					battle_log_message.emit("[color=gray]The Arbiter unleashes a flurry![/color]")
					return {"type": "advance", "combatant": combatant, "actions": [
						{"type": "ability", "ability_id": "masterite_precise_strike", "targets": [target]},
						{"type": "ability", "ability_id": "masterite_measured_blow", "targets": alive_enemies},
					], "speed": _compute_action_speed(combatant, "attack")}
			# Tick 117: arbiter consumes attack_weight bias on its
			# primary offensive rolls. Pre-fix, the arbiter ladder
			# ignored llm_bias entirely (only the warden ladder read
			# it) — so a "aggress" intent on an arbiter boss had ZERO
			# effect on its attack frequency. Now strike + AoE roll
			# rates scale with the same bias the generic spell-cast
			# rate already uses elsewhere.
			var arb_attack_bias: float = float(llm_bias.get("attack_weight", 1.0))
			var strike_chance = clampf([0.5, 0.65, 0.8][battle_phase - 1] * arb_attack_bias, 0.0, 1.0)
			if randf() < strike_chance and not find_ability.call("masterite_precise_strike").is_empty():
				var target = _choose_target(combatant, alive_enemies, {})
				return {"type": "ability", "combatant": combatant, "ability_id": "masterite_precise_strike", "targets": [target], "speed": _compute_action_speed(combatant, "ability")}
			var aoe_chance = clampf([0.4, 0.55, 0.75][battle_phase - 1] * arb_attack_bias, 0.0, 1.0)
			if randf() < aoe_chance and not find_ability.call("masterite_measured_blow").is_empty():
				return {"type": "ability", "combatant": combatant, "ability_id": "masterite_measured_blow", "targets": alive_enemies, "speed": _compute_action_speed(combatant, "ability")}

		"tempo":
			# SPEED MANIPULATOR — haste self, slow enemies, rapid strikes
			# Phase 2+: time tax more frequent, multi-slow
			# Phase 3: advance double-strike, relentless speed control
			# Tick 118: tempo consumes attack_weight bias. The "aggress"
			# intent (1.4x) pushes the boss toward more strikes + faster
			# debuffs; "turtle" (0.6x) trims them down. Pre-fix this
			# ladder ignored llm_bias entirely.
			var tempo_attack_bias: float = float(llm_bias.get("attack_weight", 1.0))
			var has_spd_buff = combatant.active_buffs.any(func(b): return b.get("stat") == "speed")
			if not has_spd_buff and not find_ability.call("masterite_haste").is_empty():
				battle_log_message.emit("[color=gray]Time warps around the Tempo...[/color]")
				return {"type": "ability", "combatant": combatant, "ability_id": "masterite_haste", "targets": [combatant], "speed": _compute_action_speed(combatant, "ability")}
			# Phase 3: advance combo — haste + double quick strike
			# Bias the entry roll so aggress intent makes the double-strike combo more likely.
			var tempo_combo_chance: float = clampf(0.45 * tempo_attack_bias, 0.0, 1.0)
			if battle_phase >= 3 and combatant.current_ap >= 1 and randf() < tempo_combo_chance:
				var quick = find_ability.call("masterite_quick_strike")
				if not quick.is_empty() and alive_enemies.size() > 0:
					var t1 = _choose_target(combatant, alive_enemies, {})
					var t2 = alive_enemies[randi() % alive_enemies.size()] if alive_enemies.size() > 0 else t1
					battle_log_message.emit("[color=gray]The Tempo moves in a blur![/color]")
					return {"type": "advance", "combatant": combatant, "actions": [
						{"type": "ability", "ability_id": "masterite_quick_strike", "targets": [t1]},
						{"type": "ability", "ability_id": "masterite_quick_strike", "targets": [t2]},
					], "speed": _compute_action_speed(combatant, "attack")}
			var tax_chance = clampf([0.35, 0.5, 0.7][battle_phase - 1] * tempo_attack_bias, 0.0, 1.0)
			if randf() < tax_chance and not find_ability.call("masterite_time_tax").is_empty():
				battle_log_message.emit("[color=gray]The Tempo steals your time...[/color]")
				return {"type": "ability", "combatant": combatant, "ability_id": "masterite_time_tax", "targets": alive_enemies, "speed": _compute_action_speed(combatant, "ability")}
			var slow_chance = clampf([0.4, 0.55, 0.7][battle_phase - 1] * tempo_attack_bias, 0.0, 1.0)
			if randf() < slow_chance and not find_ability.call("masterite_slow").is_empty():
				var fastest = alive_enemies.duplicate()
				fastest.sort_custom(func(a, b): return a.speed > b.speed)
				var slow_targets = [fastest[0]] if battle_phase < 3 else fastest.slice(0, mini(2, fastest.size()))
				battle_log_message.emit("[color=gray]The Tempo drags %s through molasses...[/color]" % slow_targets[0].combatant_name)
				return {"type": "ability", "combatant": combatant, "ability_id": "masterite_slow", "targets": slow_targets, "speed": _compute_action_speed(combatant, "ability")}
			if not find_ability.call("masterite_quick_strike").is_empty():
				var target = _choose_target(combatant, alive_enemies, {})
				return {"type": "ability", "combatant": combatant, "ability_id": "masterite_quick_strike", "targets": [target], "speed": _compute_action_speed(combatant, "ability")}

		"curator":
			# TACTICAL RESOURCE DENIAL — dispel buffs, drain MP, audit for damage
			# Phase 2+: targets highest-threat player, multi-dispel
			# Phase 3: advance drain+audit combo, total resource starvation
			# Tick 119: curator consumes attack_weight bias — closes the
			# masterite intent bias series (warden in tick 116, arbiter in
			# 117, tempo in 118, curator now). aggress pushes the curator
			# to drain + cut more often; turtle damps both.
			var curator_attack_bias: float = float(llm_bias.get("attack_weight", 1.0))
			var buffed_targets = alive_enemies.filter(func(e): return e.active_buffs.size() > 0)
			if buffed_targets.size() > 0 and not find_ability.call("masterite_dispel").is_empty():
				var dispel_targets = [buffed_targets[0]] if battle_phase < 3 else buffed_targets.slice(0, mini(3, buffed_targets.size()))
				battle_log_message.emit("[color=gray]The Curator nullifies your enhancements...[/color]")
				return {"type": "ability", "combatant": combatant, "ability_id": "masterite_dispel", "targets": dispel_targets, "speed": _compute_action_speed(combatant, "ability")}
			# Phase 3: advance combo — mana drain then audit the drained target.
			# Bias the combo entry so aggress intent makes the advance more likely.
			var curator_combo_chance: float = clampf(0.45 * curator_attack_bias, 0.0, 1.0)
			if battle_phase >= 3 and combatant.current_ap >= 1 and randf() < curator_combo_chance:
				var drain = find_ability.call("masterite_mana_drain")
				var audit = find_ability.call("masterite_audit")
				if not drain.is_empty() and not audit.is_empty():
					var mp_sorted = alive_enemies.duplicate()
					mp_sorted.sort_custom(func(a, b): return a.current_mp > b.current_mp)
					battle_log_message.emit("[color=gray]The Curator drains and audits %s![/color]" % mp_sorted[0].combatant_name)
					return {"type": "advance", "combatant": combatant, "actions": [
						{"type": "ability", "ability_id": "masterite_mana_drain", "targets": [mp_sorted[0]]},
						{"type": "ability", "ability_id": "masterite_audit", "targets": [mp_sorted[0]]},
					], "speed": _compute_action_speed(combatant, "attack")}
			var drain_chance = clampf([0.45, 0.6, 0.8][battle_phase - 1] * curator_attack_bias, 0.0, 1.0)
			if randf() < drain_chance and not find_ability.call("masterite_mana_drain").is_empty():
				var mp_sorted = alive_enemies.duplicate()
				mp_sorted.sort_custom(func(a, b): return a.current_mp > b.current_mp)
				battle_log_message.emit("[color=gray]The Curator eyes %s's mana reserves...[/color]" % mp_sorted[0].combatant_name)
				return {"type": "ability", "combatant": combatant, "ability_id": "masterite_mana_drain", "targets": [mp_sorted[0]], "speed": _compute_action_speed(combatant, "ability")}
			var cut_chance = clampf([0.4, 0.55, 0.7][battle_phase - 1] * curator_attack_bias, 0.0, 1.0)
			if randf() < cut_chance and not find_ability.call("masterite_resource_cut").is_empty():
				var target = _choose_target(combatant, alive_enemies, {})
				return {"type": "ability", "combatant": combatant, "ability_id": "masterite_resource_cut", "targets": [target], "speed": _compute_action_speed(combatant, "ability")}
			if not find_ability.call("masterite_audit").is_empty():
				var target = _choose_target(combatant, alive_enemies, {})
				return {"type": "ability", "combatant": combatant, "ability_id": "masterite_audit", "targets": [target], "speed": _compute_action_speed(combatant, "ability")}

	# Fallback: basic attack
	var target = _choose_target(combatant, alive_enemies, {})
	return {"type": "attack", "combatant": combatant, "target": target, "speed": _compute_action_speed(combatant, "attack")}


## The foe whose attack or offensive ability last reached a combatant, read by a last_attacker ability.
const STRUCK_BY_META := "_struck_by"


func _note_struck_by(target, attacker: Combatant) -> void:
	if is_instance_valid(target) and target is Combatant and attacker != null and (target in player_party) != (attacker in player_party):
		target.set_meta(STRUCK_BY_META, attacker)


func _choose_target(attacker: Combatant, targets: Array, ability: Dictionary = {}) -> Combatant:
	"""Choose best target for attack/ability"""
	var side: Array = enemy_party if attacker in player_party else player_party
	targets = DamageRules.legal_hostile_targets(targets, side)
	if targets.size() == 0:
		return null

	# Taunt: if attacker is taunted by any alive target, lock onto that taunter.
	var taunter = _find_taunter(attacker, targets)
	if taunter:
		return taunter

	## Counter and Royal Spite answer whoever last struck the caster, while that foe can still be hit.
	if str(ability.get("target_type", "")) == "last_attacker":
		var struck_by = attacker.get_meta(STRUCK_BY_META) if attacker.has_meta(STRUCK_BY_META) else null
		if is_instance_valid(struck_by) and struck_by in targets:
			return struck_by

	# Prefer lowest HP target (60% chance)
	if randf() < 0.6:
		var sorted_targets = targets.duplicate()
		sorted_targets.sort_custom(func(a, b): return a.current_hp < b.current_hp)
		return sorted_targets[0]

	return targets[randi() % targets.size()]


func _find_taunter(attacker: Combatant, targets: Array) -> Combatant:
	"""Return the alive target whose taunt status is currently locking the attacker, or null."""
	if not attacker or not is_instance_valid(attacker):
		return null
	if not "status_effects" in attacker:
		return null
	for status in attacker.status_effects:
		if typeof(status) != TYPE_STRING:
			continue
		if not status.begins_with("taunted_"):
			continue
		var taunter_name = status.substr(len("taunted_"))
		for t in targets:
			if is_instance_valid(t) and t is Combatant and t.is_alive and t.combatant_name == taunter_name:
				return t
	return null


## A monster's Taunt or Lure holds a hero as Provoke holds a monster: a single-target action aimed at a foe goes to the taunter.
func _hero_taunt_lock(attacker: Combatant, target):
	if attacker == null or not (attacker in player_party) or not is_instance_valid(target) or not (target in enemy_party):
		return target
	var foes: Array = enemy_party.filter(func(e): return is_instance_valid(e) and e.is_alive)
	var taunter := _find_taunter(attacker, foes)
	if taunter == null or taunter == target:
		return target
	battle_log_message.emit("[color=yellow]%s is taunted and turns on %s![/color]" % [attacker.combatant_name, taunter.combatant_name])
	return taunter


## Assassin bites and a tank's plain swing never call _choose_target, so Provoke did not move them. Single-target hits aimed at the party retarget; self, allies, and multi-target rows stay.
func _lock_action_to_taunter(combatant: Combatant, action: Dictionary, alive_enemies: Array) -> Dictionary:
	if action.is_empty() or combatant == null:
		return action
	var kind := str(action.get("type", ""))
	if kind == "advance":
		var steps: Array = action.get("actions", [])
		for i in steps.size():
			if typeof(steps[i]) == TYPE_DICTIONARY:
				steps[i] = _lock_action_to_taunter(combatant, steps[i], alive_enemies)
		return action
	var taunter := _find_taunter(combatant, alive_enemies)
	if taunter == null:
		return action
	if kind == "attack":
		var target = action.get("target")
		if is_instance_valid(target) and alive_enemies.has(target):
			action["target"] = taunter
		return action
	if kind == "ability":
		var targets: Array = action.get("targets", [])
		if targets.size() == 1 and is_instance_valid(targets[0]) and alive_enemies.has(targets[0]):
			action["targets"] = [taunter]
		return action
	return action


## Execution Phase
func _start_execution_phase() -> void:
	"""Start executing all queued actions in computed turn order"""
	current_state = BattleState.EXECUTION_PHASE

	# Track execution phase count for one-shot detection
	_execution_phase_count += 1

	# The round is locked in: count the recipe choices its player actions carry. BEFORE the save below, which must not keep them.
	_commit_recipe_choices()

	# Save player actions for repeat functionality (Y button)
	_save_previous_actions()

	# Sort actions by speed (lower speed value = executes first)
	execution_order = pending_actions.duplicate()
	execution_order.sort_custom(func(a, b): return a["speed"] < b["speed"])

	## Tick 451: time_sense passive — passives.json authors
	## meta_effects.preview_enemy_actions = true and preview_turns
	## = 1 with description "Preview enemy actions 1 turn ahead",
	## but pre-fix nothing read those keys. Players equipped Time
	## Sense and got no intel. Emit a battle-log preview of the
	## enemies' queued actions right before execution begins so
	## the player sees what's coming for THIS round (the AP-cost
	## CTB collapse means the queue is the next-N-turns equivalent
	## of the BD preview the description implies). One emit per
	## execution phase — won't spam.
	if _party_wants_action_preview():
		_emit_enemy_action_preview()

	print("\n[color=yellow]>>> Actions executing![/color]")
	execution_phase_started.emit()

	_execute_next_action()


## Tick 454: stamp a split + PB for the just-defeated boss. The
## split is the playtime at defeat (a monotonic counter, perfect
## for a "splits" view that compares first-clear vs PB). When the
## party has speedrun_timer.show_splits equipped, emit a battle-log
## line — new PBs get a gold ★ marker so the player feels the win.
func _record_boss_split(boss_id: String, display_name: String) -> void:
	if boss_id == "":
		return
	if GameState == null or not ("playtime_seconds" in GameState):
		return
	var now: float = float(GameState.playtime_seconds)
	if not (boss_id in GameState.boss_splits):
		GameState.boss_splits[boss_id] = now
	var prior_pb: float = float(GameState.boss_personal_best.get(boss_id, 0.0))
	var new_pb: bool = false
	if prior_pb <= 0.0 or now < prior_pb:
		GameState.boss_personal_best[boss_id] = now
		new_pb = true
	if not _party_wants_splits_emit():
		return
	var pb_disp: float = float(GameState.boss_personal_best.get(boss_id, now))
	var marker: String = " [color=gold]★ NEW PB[/color]" if new_pb else ""
	battle_log_message.emit("[color=cyan][Splits] %s @ %s (PB %s)%s[/color]" % [
		display_name,
		_format_split(now),
		_format_split(pb_disp),
		marker])


## Tick 454: gate. show_splits flag scan, any-wins.
func _party_wants_splits_emit() -> bool:
	var ps: Node = get_node_or_null("/root/PassiveSystem")
	if ps == null or not ps.has_method("get_passive"):
		return false
	for member in player_party:
		if not (member is Combatant):
			continue
		for passive_id in member.equipped_passives:
			var passive: Dictionary = ps.get_passive(str(passive_id))
			if passive.is_empty():
				continue
			var me: Variant = passive.get("meta_effects", {})
			if me is Dictionary and bool(me.get("show_splits", false)):
				return true
	return false


## Tick 454: split formatter — HH:MM:SS for long runs, M:SS for
## short. Inlined locally rather than reaching into GameState's
## get_playtime_formatted (which always emits the long form).
func _format_split(t: float) -> String:
	var total: int = int(t)
	var h: int = total / 3600
	var m: int = (total / 60) % 60
	var s: int = total % 60
	if h > 0:
		return "%d:%02d:%02d" % [h, m, s]
	return "%d:%02d" % [m, s]


## Tick 469: any party member's job (primary OR secondary) authoring
## volatility_access=true triggers the one-tier band bump in
## start_battle. Returns false cleanly when JobSystem isn't
## available. Reads the battle-shape party (Combatant instances)
## rather than the dict-shape GameState.player_party so we honor
## any temporary mid-battle job swaps (jobs.json's per-Combatant
## job field).
func _party_has_volatility_access() -> bool:
	var js: Node = get_node_or_null("/root/JobSystem")
	if js == null or not js.has_method("get_job"):
		return false
	for member in player_party:
		if not (member is Combatant):
			continue
		var job_ids: Array[String] = []
		if member.job is Dictionary:
			var jid: String = str((member.job as Dictionary).get("id", ""))
			if jid != "":
				job_ids.append(jid)
		if "secondary_job_id" in member:
			var sid: String = str(member.secondary_job_id)
			if sid != "":
				job_ids.append(sid)
		for jid in job_ids:
			var job_data: Dictionary = js.get_job(jid)
			if job_data.is_empty():
				continue
			if bool(job_data.get("volatility_access", false)):
				return true
	return false


## Tick 453: apply the pattern_recognition bonus when the attacker
## has boss_pattern_memory equipped AND the target is a recorded
## boss/miniboss. Returns the unmodified damage on the no-bonus
## path so it's safe to wrap any damage call. The check is
## per-Combatant attacker (not party-wide) — the bonus is the
## attacker's reward for remembering, not a party aura.
## returned_sword's Familiar Weight: +10% (or whatever the special_effect
## sums to) damage vs any enemy the party has seen/defeated OR that lives
## in the equipped item's static ledger. Story spec (msg 2158): the sword
## knows more than the party does — the exploit-mindset discovery gradient.
## The static seed is data-only in equipment.json; description stays quiet
## about it so the discovery moment stays earned.
func _apply_familiar_weight_bonus(attacker: Combatant, target: Combatant, damage: int) -> int:
	if attacker == null or target == null or damage <= 0:
		return damage
	var bonus: float = _sum_equipment_special_effect(attacker, "familiar_weight_bonus")
	if bonus <= 0.0:
		return damage
	if not target.has_method("get_meta") or not target.has_meta("monster_type"):
		return damage
	var mtype: String = str(target.get_meta("monster_type", ""))
	if mtype == "":
		return damage
	# Story ledger (party awareness) — the honest, discoverable half.
	var bestiary_hit: bool = BestiarySystem.is_seen(mtype) or BestiarySystem.is_defeated(mtype)
	# Sword-ledger (per-item static seed) — the easter-egg half.
	var seed_hit: bool = mtype in _familiar_weight_static_seed(attacker)
	if not (bestiary_hit or seed_hit):
		return damage
	return int(round(damage * (1.0 + bonus)))


## Union the familiar_weight_static_seed arrays authored on the attacker's
## three equipment slots. Any equipped item can carry a seed — v1 uses only
## returned_sword's, but the sum-across-slots shape means future accessories
## with their own memory stack cleanly. Data-only: no id is authored today.
func _familiar_weight_static_seed(combatant: Combatant) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if combatant == null:
		return out
	var es: Node = get_node_or_null("/root/EquipmentSystem")
	if es == null:
		return out
	var slots := [
		["equipped_weapon", "get_weapon"],
		["equipped_armor", "get_armor"],
		["equipped_accessory", "get_accessory"],
	]
	for slot in slots:
		if not (slot[0] in combatant):
			continue
		var eid: String = str(combatant.get(slot[0]))
		if eid == "":
			continue
		var entry: Dictionary = es.call(slot[1], eid)
		var raw: Variant = entry.get("familiar_weight_static_seed", [])
		if not (raw is Array):
			continue
		for m in raw:
			var mstr: String = str(m)
			if mstr != "" and not (mstr in out):
				out.append(mstr)
	return out


func _apply_pattern_recognition_bonus(attacker: Combatant, target: Combatant, damage: int) -> int:
	if attacker == null or target == null or damage <= 0:
		return damage
	if attacker.equipped_passives.is_empty():
		return damage
	if not target.has_meta("monster_type"):
		return damage
	var is_boss_like: bool = false
	if target.has_meta("is_boss") and target.get_meta("is_boss"):
		is_boss_like = true
	elif target.has_meta("is_miniboss") and target.get_meta("is_miniboss"):
		is_boss_like = true
	if not is_boss_like:
		return damage
	var ps: Node = get_node_or_null("/root/PassiveSystem")
	if ps == null or not ps.has_method("get_passive"):
		return damage
	var has_memory: bool = false
	for passive_id in attacker.equipped_passives:
		var passive: Dictionary = ps.get_passive(str(passive_id))
		if passive.is_empty():
			continue
		var me: Variant = passive.get("meta_effects", {})
		if me is Dictionary and bool(me.get("boss_pattern_memory", false)):
			has_memory = true
			break
	if not has_memory:
		return damage
	var gs: Node = get_node_or_null("/root/GameState")
	if gs == null or not ("previously_fought_bosses" in gs):
		return damage
	var boss_id: String = str(target.get_meta("monster_type", ""))
	if boss_id == "" or not (boss_id in gs.previously_fought_bosses):
		return damage
	return int(round(damage * 1.2))


## Tick 452: scan the party's equipped_passives for the boss_insight
## flags. Returns the OR-union across members so a member with just
## show_boss_hp and another with just show_boss_weakness combine
## cleanly. Empty dict ({}) when no flags are on.
func _party_boss_insight_flags() -> Dictionary:
	var result: Dictionary = {}
	var ps: Node = get_node_or_null("/root/PassiveSystem")
	if ps == null or not ps.has_method("get_passive"):
		return result
	for member in player_party:
		if not (member is Combatant) or not member.is_alive:
			continue
		if member.equipped_passives.is_empty():
			continue
		for passive_id in member.equipped_passives:
			var passive: Dictionary = ps.get_passive(str(passive_id))
			if passive.is_empty():
				continue
			var me: Variant = passive.get("meta_effects", {})
			if not (me is Dictionary):
				continue
			for key in ["show_boss_hp", "show_boss_weakness", "show_boss_intent"]:
				if bool(me.get(key, false)):
					result[key] = true
	return result


## Tick 452: emit a single battle-log line summarizing boss HP /
## weaknesses for any boss combatant in enemy_party. Skipped
## cleanly when no party member has the relevant flags or no boss
## is in play (non-boss encounters don't surface anything).
func _maybe_emit_boss_insight() -> void:
	var flags: Dictionary = _party_boss_insight_flags()
	if flags.is_empty():
		return
	var lines: Array[String] = []
	for e in enemy_party:
		if not is_instance_valid(e) or not e.is_alive:
			continue
		var is_boss: bool = false
		if e.has_meta("is_boss") and e.get_meta("is_boss"):
			is_boss = true
		elif e.has_meta("is_miniboss") and e.get_meta("is_miniboss"):
			is_boss = true
		if not is_boss:
			continue
		var parts: Array[String] = []
		if bool(flags.get("show_boss_hp", false)):
			parts.append("HP %d/%d" % [e.current_hp, e.max_hp])
		if bool(flags.get("show_boss_weakness", false)):
			var weak: Array = e.elemental_weaknesses
			if weak.size() > 0:
				parts.append("weak: %s" % ", ".join(weak))
			else:
				parts.append("no elemental weakness")
		if parts.is_empty():
			continue
		lines.append("[color=white]%s[/color] (%s)" % [e.combatant_name, " · ".join(parts)])
	if lines.is_empty():
		return
	battle_log_message.emit("[color=cyan][Boss Insight] %s[/color]" % " | ".join(lines))


## Tick 451: scan party equipped_passives for preview_enemy_actions.
## Any-wins. Combatant-shape lookup (party here is Combatant
## instances during battle, not Dictionaries).
func _party_wants_action_preview() -> bool:
	var ps: Node = get_node_or_null("/root/PassiveSystem")
	if ps == null or not ps.has_method("get_passive"):
		return false
	for member in player_party:
		if not (member is Combatant) or not member.is_alive:
			continue
		if member.equipped_passives.is_empty():
			continue
		for passive_id in member.equipped_passives:
			var passive: Dictionary = ps.get_passive(str(passive_id))
			if passive.is_empty():
				continue
			var me: Variant = passive.get("meta_effects", {})
			if not (me is Dictionary):
				continue
			if bool(me.get("preview_enemy_actions", false)):
				return true
	return false


## Tick 451: emit a single battle-log line summarizing the enemies'
## queued actions for the upcoming execution phase. Cyan
## "[Time Sense]" badge keeps the source legible.
func _emit_enemy_action_preview() -> void:
	var parts: Array[String] = []
	for action in execution_order:
		var c: Variant = action.get("combatant")
		if not (c is Combatant) or c in player_party or not (c as Combatant).is_alive:
			continue
		var atype: String = str(action.get("type", "act"))
		var label: String = atype
		if atype == "advance":
			var sub: Array = action.get("actions", [])
			label = "advance×%d" % sub.size()
		parts.append("[color=white]%s[/color]→%s" % [(c as Combatant).combatant_name, label])
	if parts.is_empty():
		return
	battle_log_message.emit("[color=cyan][Time Sense] %s[/color]" % " · ".join(parts))


func _save_previous_actions() -> void:
	"""Save current round's player actions for repeat functionality"""
	previous_round_actions.clear()
	for action in pending_actions:
		var combatant = action.get("combatant") as Combatant
		if combatant and combatant in player_party:
			var combatant_id = combatant.combatant_name.to_lower()
			if not previous_round_actions.has(combatant_id):
				previous_round_actions[combatant_id] = []
			# Store action without combatant reference (will be re-bound on replay)
			var saved_action = action.duplicate()
			saved_action.erase("combatant")
			previous_round_actions[combatant_id].append(saved_action)


## ⛔ THE REASON A REPEAT WAS REFUSED, FOR THE PLAYER, NOT THE CONSOLE. Each `return false` below
## had a `print()` beside it and nothing else, so the hint bar advertised Repeat, the press did
## nothing, and the one fact that would have explained it went to stdout. Set here because this is
## where the condition is known; duplicating these tests in BattleScene would be two sources.
var last_repeat_refusal: String = ""


func repeat_previous_actions() -> bool:
	"""Fill remembered actions for party members still choosing, then let the rest of the round select. Returns true if successful."""
	_track_manual_player_turn()  # Repeat is a manual action, not autobattle

	if previous_round_actions.is_empty():
		print("[REPEAT] No previous actions to repeat")
		last_repeat_refusal = "Nothing to repeat yet — this is the first round."
		return false

	if current_state != BattleState.SELECTION_PHASE and current_state != BattleState.PLAYER_SELECTING:
		print("[REPEAT] Can only repeat during selection phase")
		last_repeat_refusal = "Repeat only works while you are choosing actions."
		return false

	if current_combatant == null or not (current_combatant in player_party):
		print("[REPEAT] Can only repeat on a party member's turn")
		last_repeat_refusal = "Repeat only works on a party member's turn."
		return false

	print("[REPEAT] Repeating previous round's actions for players still choosing")
	last_repeat_refusal = ""
	# Menu is already open, so this character's AP was granted. Later allies are filled after theirs.
	_filling_repeat = true
	_queue_repeated_action(current_combatant)
	_end_selection_turn()
	return true


## ⛔ REPEAT ADVERTISES LAST ROUND'S PLAN, AND ALL THREE FALLBACKS BELOW HAND THE MEMBER A BASIC
## ATTACK INSTEAD. That substitution is deliberate and right — an unaffordable cast would otherwise
## fail at execution and spend the turn on nothing — but each site had a print() and nothing else, so
## it reached the log FILE and never the battle log panel. The player pressed Repeat expecting
## "Fire x3", watched a swing, and was told nothing. The whole-party case is refused earlier with a
## reason; these three are the per-member cases that still go ahead.
func _announce_repeat_substitution(combatant: Combatant, why: String) -> void:
	battle_log_message.emit("[color=gray]%s: %s — attacking instead.[/color]"
		% [combatant.combatant_name, why])
	print("[REPEAT] %s: %s, using attack" % [combatant.combatant_name, why])


## One combatant's remembered actions, or a basic attack when none were stored.
func _queue_repeated_action(combatant: Combatant) -> void:
	var combatant_id = combatant.combatant_name.to_lower()
	var actions: Array = previous_round_actions.get(combatant_id, [])
	if actions.is_empty():
		var alive = _get_alive_enemies()
		_queue_action({
			"combatant": combatant,
			"type": "attack",
			"target": alive[0] if alive.size() > 0 else null,
			"speed": _compute_action_speed(combatant, "attack")
		})
		_announce_repeat_substitution(combatant, "nothing to repeat")
		return

	for saved_action in actions:
		var action = saved_action.duplicate()
		action["combatant"] = combatant
		## A repeated Advance pays at today's MP and bag, like the menu queue and autobattle: last turn's
		## "Fire x3" re-queued in full, and every cast past the MP failed at execution and cost its AP.
		if str(action.get("type", "")) == "advance":
			var subs: Array[Dictionary] = []
			for sub in action.get("actions", []):
				subs.append(sub)
			var kept: Array[Dictionary] = _affordable_advance(combatant, subs)
			if kept.is_empty():
				var alive_foes = _get_alive_enemies()
				action = {"combatant": combatant, "type": "attack",
					"target": alive_foes[0] if alive_foes.size() > 0 else null,
					"speed": _compute_action_speed(combatant, "attack")}
				_announce_repeat_substitution(combatant, "the saved Advance is not affordable now")
			elif kept.size() < subs.size():
				## Trimmed, so the saved full_bank flag no longer describes it; re-derive as autobattle does.
				var ruled: Dictionary = _apply_full_bank_rule(combatant, kept)
				action["actions"] = ruled["actions"]
				action["full_bank"] = ruled["full_bank"]
			if str(action.get("type", "")) == "advance":
				action["actions"] = _repeat_retarget_advance_subs(action.get("actions", []))
		elif str(action.get("type", "")) == "group":
			## ⛔ A REPEATED POOLED STRIKE WAS QUEUED BLIND. It carried last round's participant list and was
			## never re-gated, so Y in a fresh battle (everyone at 1 AP) launched Limit Break, and execution's
			## spend_ap(4) pushed the whole party into debt (struktured 2026-12-05). It now meets the same
			## gates the command menu applies to the live pool; failing them, the member swings instead.
			var group_why: String = _repeat_group_refusal(combatant, action)
			if group_why != "":
				var group_foes = _get_alive_enemies()
				action = {"combatant": combatant, "type": "attack",
					"target": group_foes[0] if group_foes.size() > 0 else null,
					"speed": _compute_action_speed(combatant, "attack")}
				_announce_repeat_substitution(combatant, group_why)
			else:
				## Pool whoever is still choosing NOW, not last round's bodies.
				action["participants"] = group_participants()
				if str(action.get("group_type", "")) == "formation":
					_formation_last_round = current_round
		elif str(action.get("type", "")) in ["ability", "item"]:
			## A single repeated cast or item gets the same rule: unaffordable now, it swings instead of
			## failing at execution with "can't use that right now" and spending the turn on nothing.
			var one: Array[Dictionary] = [action]
			if _affordable_advance(combatant, one).is_empty():
				var foes = _get_alive_enemies()
				action = {"combatant": combatant, "type": "attack",
					"target": foes[0] if foes.size() > 0 else null,
					"speed": _compute_action_speed(combatant, "attack")}
				_announce_repeat_substitution(combatant,
					"the saved %s is not affordable now" % str(saved_action.get("type", "")))

		# Validity check MUST happen before `is Combatant` — a freed
		# reference makes `is` error with 'Left operand of is is a
		# previously freed instance' (Godot 4 behaviour, seen in log
		# during Y-button repeat across battles).
		if action.has("target"):
			var target = action["target"]
			var target_valid: bool = is_instance_valid(target)
			var is_stale = (target_valid
				and target is Combatant
				and target.is_alive
				and target not in player_party
				and target not in enemy_party)
			var target_dead: bool = target_valid and target is Combatant and not target.is_alive
			# 2026-07-14: revive-capable actions EXPECT dead targets — don't invalidate them (cowir-music msg 2539). Phoenix Down + revival-type abilities carried this trap.
			var _revives: bool = _action_revives(action)
			if not target_valid or is_stale or (target_dead and not _revives):
				var alive_enemies = _get_alive_enemies()
				action["target"] = alive_enemies[0] if alive_enemies.size() > 0 else null

		# Retarget for abilities/items
		if action.has("targets"):
			if str(action.get("type", "")) == "item":
				action["targets"] = _retarget_repeated_item_targets(combatant, action)
			else:
				var new_targets = []
				var revives: bool = _action_revives(action)
				for target in action["targets"]:
					var is_alive_in_battle = (is_instance_valid(target)
						and target is Combatant
						and target.is_alive
						and (target in player_party or target in enemy_party))
					var is_dead_ally_in_battle = (is_instance_valid(target)
						and target is Combatant
						and not target.is_alive
						and target in player_party)
					if is_alive_in_battle or (revives and is_dead_ally_in_battle):
						new_targets.append(target)
					else:
						# Replace dead/freed/stale targets with first alive enemy
						var alive_enemies = _get_alive_enemies()
						if alive_enemies.size() > 0:
							new_targets.append(alive_enemies[0])
				action["targets"] = new_targets

		_queue_action(action)
		print("[REPEAT] %s: queued %s" % [combatant.combatant_name, action["type"]])


func _is_pooled_by_pending_group(c: Combatant) -> bool:
	for a in pending_actions:
		if str(a.get("type", "")) == "group" and a.get("combatant") != c and c in a.get("participants", []):
			return true
	return false


## The same composition test BattleCommandMenu._detect_formation applies, for one named formation.
func _pool_forms_formation(formation_id: String, pool: Array) -> bool:
	var jobs: Array[String] = []
	for m in pool:
		var job_id: String = str(m.job.get("id", "")) if m.job else ""
		if job_id != "" and job_id not in jobs:
			jobs.append(job_id)
	for f in FormationSpecials.FORMATIONS:
		if str(f.get("id", "")) != formation_id:
			continue
		if pool.size() < int(f.get("min_members", 1)):
			return false
		for req in f.get("required_jobs", []):
			if req not in jobs:
				return false
		return true
	return false


## Why a remembered group strike cannot be launched right now, or "" when it can. Mirrors the gates in
## player_group_attack (pool AP via group_ap_shortfall, formation cooldown, combo-magic elements) so Repeat
## and the command menu cannot disagree. The pool is whoever is still choosing, starting at `combatant`.
func _repeat_group_refusal(combatant: Combatant, action: Dictionary) -> String:
	if combatant != current_combatant:
		return "the group attack can only be launched from the front of the line"
	var group_type: String = str(action.get("group_type", "all_out_attack"))
	var participants: Array[Combatant] = group_participants()
	if group_type == "formation" and formation_cooldown_remaining() > 0:
		return "the formation needs %d more round(s) to re-form" % formation_cooldown_remaining()
	var need: int = int(GROUP_AP_COST.get(group_type, 1))
	if group_type == "formation":
		var fid: String = str(action.get("formation_id", ""))
		need = _formation_ap_cost(fid)
		## The menu only offers a formation the live pool's jobs still form; last battle's party may not.
		if not _pool_forms_formation(fid, participants):
			return "the party no longer has the jobs for that formation"
	var short: Combatant = group_ap_shortfall(group_type, need)
	if short != null:
		return "%s needs %d AP for the group attack (has %d)" % [short.combatant_name, need, short.current_ap]
	if group_type == "combo_magic" and _get_party_elements(participants).size() < 2:
		return "Combo Magic needs at least 2 different magic elements"
	return ""


## A repeated Advance's sub-attacks name LAST round's bodies — across a battle boundary, freed ones.
## The top-level target check above never looked inside "actions", so they reached _execute_attack.
## Same rule as the single-action check: a freed, stale or dead foe becomes the first living enemy.
func _repeat_retarget_advance_subs(subs: Array) -> Array:
	var out: Array = []
	for sub in subs:
		var s: Dictionary = (sub as Dictionary).duplicate() if sub is Dictionary else {}
		if s.has("target") and str(s.get("type", "")) == "attack":
			var t = s["target"]
			if not _repeat_body_is_living(t):
				var alive_enemies = _get_alive_enemies()
				s["target"] = alive_enemies[0] if alive_enemies.size() > 0 else null
		out.append(s)
	return out


## Y-repeat item targets. Living bodies stay (a revive also keeps its corpse). A KO'd non-revive ally slot moves to a living ally who is in neither the saved list nor the rebuilt list; an all-allies item that already names another living ally drops that slot. The same combatant is never queued twice. An empty ally-item result with someone still standing becomes that lowest-HP ally. Nobody valid at all stays empty so _execute_item fizzles without spending.
func _retarget_repeated_item_targets(combatant: Combatant, action: Dictionary) -> Array:
	var saved: Array = (action.get("targets", []) as Array).duplicate()
	var revives: bool = _action_revives(action)
	var ally_item: bool = _repeat_item_stays_on_allies(action)
	var all_allies: bool = _repeat_item_targets_all_allies(action)
	var rebuilt: Array = []
	for target in saved:
		var living: bool = _repeat_body_is_living(target)
		var dead_ally: bool = _repeat_body_is_dead_ally(target)
		if living or (revives and dead_ally):
			_append_repeat_target(rebuilt, target)
			continue
		if not revives and dead_ally and ally_item:
			if all_allies and _saved_lists_another_living_ally(saved, target):
				continue
			var blocked: Array = _repeat_listed_bodies(saved)
			for already in rebuilt:
				if not blocked.has(already):
					blocked.append(already)
			_append_repeat_target(rebuilt, _lowest_living_ally_except(combatant, blocked))
			continue
		var alive_enemies := _get_alive_enemies()
		if alive_enemies.size() > 0:
			_append_repeat_target(rebuilt, alive_enemies[0])
	if rebuilt.is_empty() and ally_item and not revives:
		_append_repeat_target(rebuilt, _living_ally_for_repeat(combatant, null))
	return rebuilt


func _repeat_body_is_living(target: Variant) -> bool:
	return is_instance_valid(target) and target is Combatant and (target as Combatant).is_alive and (target in player_party or target in enemy_party)


func _repeat_body_is_dead_ally(target: Variant) -> bool:
	return is_instance_valid(target) and target is Combatant and not (target as Combatant).is_alive and target in player_party


func _saved_lists_another_living_ally(saved: Array, slot: Variant) -> bool:
	for target in saved:
		if target == slot:
			continue
		if _repeat_body_is_living(target) and target in player_party:
			return true
	return false


func _repeat_listed_bodies(saved: Array) -> Array:
	var bodies: Array = []
	for target in saved:
		if is_instance_valid(target) and target is Combatant and not bodies.has(target):
			bodies.append(target)
	return bodies


func _append_repeat_target(into: Array, body: Variant) -> void:
	if body == null or not is_instance_valid(body) or not (body is Combatant):
		return
	if into.has(body):
		return
	into.append(body)


## Lowest living ally by the same HP% order as _retarget_ally, skipping anyone already saved or rebuilt.
func _lowest_living_ally_except(caster: Combatant, blocked: Array) -> Combatant:
	var ally_party: Array = player_party if caster in player_party else enemy_party
	var valid: Array = []
	for t in ally_party:
		if t == null or not is_instance_valid(t) or not (t is Combatant) or not (t as Combatant).is_alive:
			continue
		if blocked.has(t):
			continue
		valid.append(t)
	if valid.is_empty():
		return null
	valid.sort_custom(func(a, b): return (a as Combatant).get_hp_percentage() < (b as Combatant).get_hp_percentage())
	return valid[0]


## Single-ally, all-allies, and self consumables repeat onto allies. Enemy items and revives do not — those keep the enemy fallback and the dead-ally admit above.
func _repeat_item_stays_on_allies(action: Dictionary) -> bool:
	if str(action.get("type", "")) != "item" or ItemSystem == null:
		return false
	var item := ItemSystem.get_item(str(action.get("item_id", "")))
	if item.is_empty():
		return false
	var tt := int(item.get("target_type", ItemSystem.TargetType.SINGLE_ALLY))
	return tt == ItemSystem.TargetType.SINGLE_ALLY or tt == ItemSystem.TargetType.ALL_ALLIES or tt == ItemSystem.TargetType.SELF


## Mega Potion, Mega Ether, Tent, Megalixir: the saved target list is already the party.
func _repeat_item_targets_all_allies(action: Dictionary) -> bool:
	if str(action.get("type", "")) != "item" or ItemSystem == null:
		return false
	var item := ItemSystem.get_item(str(action.get("item_id", "")))
	if item.is_empty():
		return false
	return int(item.get("target_type", -1)) == ItemSystem.TargetType.ALL_ALLIES


## Lowest living ally, ignoring a stale body from another battle. A dead ally in this party is only a seed _retarget_ally will replace.
func _living_ally_for_repeat(caster: Combatant, original: Variant) -> Combatant:
	var seed: Combatant = null
	if is_instance_valid(original) and original is Combatant and (original as Combatant) in player_party:
		seed = original
	return _retarget_ally(caster, seed, false)


## 2026-07-14 (cowir-music msg 2539): a repeated action against a KO'd ally was routed to the first alive enemy — Phoenix Down + Raise-family abilities EXPECT dead targets. True when the action revives.
func _action_revives(action: Dictionary) -> bool:
	var item_id: String = action.get("item_id", "")
	if item_id != "":
		var item := ItemSystem.get_item(item_id)
		if item and bool(item.get("effects", {}).get("revive", false)):
			return true
	var ability_id: String = action.get("ability_id", "")
	if ability_id != "":
		var ability := JobSystem.get_ability(ability_id)
		if ability:
			if str(ability.get("type", "")) == "revival":
				return true
			if str(ability.get("target_type", "")) == "dead_ally":
				return true
			if ability.has("revive_percentage"):
				return true
	return false


func _get_alive_enemies() -> Array[Combatant]:
	"""Get list of alive enemies"""
	var alive: Array[Combatant] = []
	for enemy in enemy_party:
		if enemy.is_alive:
			alive.append(enemy)
	return alive


func _execute_next_action() -> void:
	"""Execute the next action in the queue"""
	## An awaited continuation can resume AFTER end_battle and resurrect the battle: with a
	## stale action it sets PROCESSING_ACTION, with an empty queue it falls into _start_new_round.
	if not is_battle_active():
		return
	_wd_bump()
	# Check for victory/defeat
	if _check_victory_conditions():
		return

	# Get next action
	if execution_order.size() == 0:
		# Round complete. Credit a withheld round BEFORE re-checking
		# victory — the check above ran on the pre-credit count, so
		# without this the win lands a full round late.
		_advance_withhold_round()
		if _check_victory_conditions():
			return
		round_ended.emit(current_round)
		_start_new_round()
		return

	var action = execution_order.pop_front()
	var combatant = action.get("combatant") as Combatant

	# Skip if combatant died or action is invalid. Also skip if they fell earlier this
	# round and were raised — their old queue was dropped and must not resume.
	if not combatant or not combatant.is_alive or _actor_actions_dropped(combatant):
		_execute_next_action()
		return

	current_combatant = combatant
	current_state = BattleState.PROCESSING_ACTION

	# Tempo Lens AP echo (msg 3179). Implemented as a REFUND rather than a discount: every AP-spending path (basic attack, each Advance sub-action, group attacks) deducts independently, so intercepting "cost" would mean touching five sites and getting the group-attack arithmetic wrong. Granting 1 AP at the action boundary is arithmetically identical and has exactly one seam. Party-only — Tempo shouldn't fund the enemy side.
	if _lens_ap_echo_charges > 0 and combatant in player_party:
		_lens_ap_echo_charges -= 1
		combatant.gain_ap(1)
		battle_log_message.emit("[color=cyan]↻ %s moves on borrowed time.[/color]" % combatant.combatant_name)

	# A pooled strike is every participant's turn. The caller's own skip used to throw the whole group away.
	if str(action.get("type", "")) == "group":
		_maybe_play_signature_sfx(combatant)
		_observe_action_for_win_condition(combatant, action)
		_execute_group_action(action)
		return

	# Status effect behavioral checks
	if combatant.has_status("stun"):
		# One skipped action per authored point. Round-start end_turn does not also spend stun.
		var remaining: int = int(combatant.status_durations.get("stun", 1))
		if remaining <= 1:
			combatant.remove_status("stun")
		else:
			combatant.status_durations["stun"] = remaining - 1
		battle_log_message.emit("[color=yellow]%s[/color] is [color=orange]stunned[/color] and cannot act!" % combatant.combatant_name)
		action_executing.emit(combatant, {"type": "stun_skip"})
		_execute_next_action()
		return

	# Wave F R1 fix — "cannot_act" is the status applied by landed boss
	# jailbreaks (skip_turn / lose_buff_or_stagger fallback). Without this
	# consumer the boss would gain the status but still take its turn
	# normally, silently dropping the mechanical effect of every landed
	# jailbreak that maps to skip_turn.
	if combatant.has_status("cannot_act"):
		# One skipped action per authored point. Round-start end_turn does not also spend cannot_act.
		combatant.spend_action_clock("cannot_act")
		battle_log_message.emit("[color=yellow]%s[/color] cannot act!" % combatant.combatant_name)
		action_executing.emit(combatant, {"type": "cannot_act_skip"})
		_execute_next_action()
		return

	if combatant.has_status("sleep"):
		# 30% chance to wake up each turn
		if randf() < 0.3:
			combatant.remove_status("sleep")
			battle_log_message.emit("[color=yellow]%s[/color] woke up!" % combatant.combatant_name)
		else:
			battle_log_message.emit("[color=yellow]%s[/color] is [color=cyan]asleep[/color]..." % combatant.combatant_name)
			combatant.spend_action_clock("sleep")
			action_executing.emit(combatant, {"type": "sleep_skip"})
			_execute_next_action()
			return

	if combatant.has_status("confuse"):
		# 40% chance to snap out each turn
		if randf() < 0.4:
			combatant.remove_status("confuse")
			battle_log_message.emit("[color=yellow]%s[/color] snapped out of confusion!" % combatant.combatant_name)
		else:
			# One confused action per authored point. Snapping out clears the rest; the round tick does not.
			combatant.spend_action_clock("confuse")
			# Attack a random target (could be ally or enemy)
			var all_alive = []
			for p in player_party:
				if p and p.is_alive:
					all_alive.append(p)
			for e in enemy_party:
				if e and e.is_alive:
					all_alive.append(e)
			if all_alive.size() > 0:
				var random_target = all_alive[randi() % all_alive.size()]
				battle_log_message.emit("[color=yellow]%s[/color] is [color=purple]confused[/color] and attacks wildly!" % combatant.combatant_name)
				_execute_attack(combatant, random_target)
				combatant.spend_restriction_clocks()
				# Continue the execution chain — without this the battle halts
				# after a confused character attacks (action_executed fires but
				# nothing schedules _execute_next_action).
				if turbo_mode:
					await get_tree().process_frame
				else:
					# 2026-07-12: was 0.1/speed_scale which DOUBLE-scaled (create_timer already applies Engine.time_scale) → wall clock 1.6s at 1x. Constant 0.025 gives the intended 0.1s at 1x (time_scale=0.25).
					await get_tree().create_timer(_consume_presentation_hold(0.025)).timeout
				if not is_instance_valid(self):
					return
				_execute_next_action()
				return
			else:
				# No valid targets — skip turn like other status blocks
				action_executing.emit(combatant, {"type": "confuse_skip"})
				combatant.spend_restriction_clocks()
				_execute_next_action()
				return

	if combatant.has_status("fear"):
		# 25% chance to overcome fear each turn
		if randf() < 0.25:
			combatant.remove_status("fear")
			battle_log_message.emit("[color=yellow]%s[/color] overcame their fear!" % combatant.combatant_name)
		elif randf() < 0.5:
			battle_log_message.emit("[color=yellow]%s[/color] is [color=gray]paralyzed with fear[/color]!" % combatant.combatant_name)
			combatant.spend_action_clock("fear")
			action_executing.emit(combatant, {"type": "fear_skip"})
			_execute_next_action()
			return
		# If not skipping, fear still applies — attack proceeds but damage reduction handled elsewhere

	if combatant.has_status("charm"):
		# 35% chance to break free each turn
		if randf() < 0.35:
			combatant.remove_status("charm")
			battle_log_message.emit("[color=yellow]%s[/color] broke free from charm!" % combatant.combatant_name)
		else:
			battle_log_message.emit("[color=yellow]%s[/color] is [color=pink]charmed[/color] and won't act!" % combatant.combatant_name)
			# Duration is spent HERE, not at round start. Puppy Eyes is 1 turn and lands after the party has acted, so the old round-start tick erased it before this skip.
			combatant.spend_action_clock("charm")
			action_executing.emit(combatant, {"type": "charm_skip"})
			_execute_next_action()
			return

	# Boss identity SFX — spotlight-duel minibosses author signature_sfx in monsters.json; fire once on first action
	_maybe_play_signature_sfx(combatant)

	# W6 win conditions watch what the party CHOOSES, so observe before dispatch
	_observe_action_for_win_condition(combatant, action)
	action = _keep_oath(combatant, action)

	# Execute based on action type
	match action.get("type", ""):
		"attack":
			_execute_attack(combatant, action.get("target"))
		"ability":
			await _execute_ability(combatant, action.get("ability_id", ""), action.get("targets", []), bool(action.get("forced", false)))
		"item":
			_execute_item(combatant, action.get("item_id", ""), action.get("targets", []))
		"defer":
			_execute_defer(combatant)
		"retreat":
			_execute_escape_ability(combatant, JobSystem.get_ability("flee"))
		"summon":
			_execute_summon(combatant, action.get("monster_type", "slime"))
		"charge":
			_execute_boss_charge(combatant, str(action.get("ability_id", "")))
		"oath":
			battle_log_message.emit("[color=cyan]%s salutes and holds the blow.[/color]" % combatant.combatant_name)
		"advance":
			_execute_advance(combatant, action)
			return  # Advance handles its own continuation
		"held":
			# Queued by _held_turn; the status checks above spend it. Here only if the status was cured in between.
			battle_log_message.emit("[color=yellow]%s[/color] shakes it off, too late to act this round." % combatant.combatant_name)
			_execute_next_action()
			return
		_:
			push_warning("BattleManager: Unknown action type '%s'" % action.get("type", ""))
			# Do NOT return here — fall through to keep the execution chain alive.
			# A stray unknown action must not freeze the whole battle.
			_execute_next_action()
			return

	# Silence and pacify were read inside the action. A fear that did not skip halved the swing there too.
	if is_instance_valid(combatant):
		combatant.spend_restriction_clocks()

	# Log player action for adaptive AI pattern detection
	_log_player_action(combatant, action)
	# msg 2805 cycle 18: check Mordaine phase 2 recalibrate BEFORE emitting action_executed. Fires once per fight when she crosses 50% HP. Silent no-op for any other enemy — free polling.
	_poll_boss_phase_triggers()
	action_executed.emit(combatant, action, action.get("targets", [action.get("target")]))
	if is_instance_valid(combatant) and combatant in enemy_party:
		_speak_the_opening(combatant, action)
	_poll_guard_cues()

	# Delay between actions — scale with battle speed for snappy feel.
	# 0.1s base lets each action's animation breathe but doesn't add dead
	# air after the tween finishes. Was 0.2s; user reported awkward pauses
	# between monster attacks (2026-06-04).
	# 2026-07-16 msg 2570/2581: was 0.1/speed_scale which DOUBLE-scaled (create_timer already applies Engine.time_scale) → 1.6s wall clock at 1x instead of the intended 0.1s. Constant 0.025 mirrors the 3051 confused-attack fix and restores the authored pacing.
	if turbo_mode:
		await get_tree().process_frame
	else:
		await get_tree().create_timer(_consume_presentation_hold(0.025)).timeout
	if not is_instance_valid(self):
		return
	_execute_next_action()


func _execute_defer(combatant: Combatant) -> void:
	"""Execute defer action"""
	combatant.execute_defer()
	# was print-only — the defensive stance (−50% incoming) had zero in-log confirmation
	battle_log_message.emit("[color=cyan]🛡 %s defends — incoming damage halved this round.[/color]" % combatant.combatant_name)
	## Tick 445: bp_recovery passive — passives.json authors
	## meta_effects.bp_regen_bonus = 1 with description "Recover 1
	## extra BP per turn when Defaulting". CTB-with-AP collapses
	## BP/AP into one resource here, so the bonus grants extra AP
	## at defer time on top of the natural +1 next-turn gain.
	## Pre-fix the meta_effect was decoration. Generic — any
	## future passive authoring bp_regen_bonus stacks via the
	## sum-across-passives helper.
	var bp_bonus: int = int(combatant._get_passive_meta_effect_sum("bp_regen_bonus"))
	if bp_bonus > 0:
		combatant.gain_ap(bp_bonus)
		ap_granted.emit(combatant, bp_bonus)
		battle_log_message.emit("[color=cyan]%s recovers %d extra AP (AP Recovery)![/color]" % [combatant.combatant_name, bp_bonus])
	print("%s defers (AP: %d)" % [combatant.combatant_name, combatant.current_ap])


## Field ceiling shared by BOTH summon paths — the AI roster below and ability summons.
const MAX_FIELD_ENEMIES: int = 5


func _can_monster_summon(combatant: Combatant) -> bool:
	"""Check if this monster can summon reinforcements"""
	# Only enemies can summon
	if combatant in player_party:
		return false

	# Limit total enemies to prevent overwhelming battles
	if _alive_enemy_count() >= MAX_FIELD_ENEMIES:
		return false

	# Check if this monster type can summon
	var monster_type = combatant.get_meta("monster_type", "")
	var summoner_types = ["goblin", "imp", "skeleton", "wolf", "bat"]
	return monster_type in summoner_types


func _get_summon_type(combatant: Combatant) -> String:
	"""Get the type of monster to summon based on summoner"""
	var monster_type = combatant.get_meta("monster_type", "slime")

	# Each monster type summons specific allies
	match monster_type:
		"goblin":
			return ["goblin", "imp"][randi() % 2]
		"imp":
			return ["imp", "bat"][randi() % 2]
		"skeleton":
			return ["skeleton", "ghost"][randi() % 2]
		"wolf":
			return "wolf"
		"bat":
			return "bat"
		_:
			return "slime"


func _execute_summon(combatant: Combatant, monster_type: String) -> void:
	"""Execute summon action - spawn a new enemy"""
	## Re-check: the ceiling is measured at SELECTION, so two summoners in one round both passed it.
	if _alive_enemy_count() >= MAX_FIELD_ENEMIES:
		battle_log_message.emit("[color=purple]%s calls for reinforcements — no room on the field![/color]"
			% combatant.combatant_name)
		return
	## Tick 177: announce in the battle log. Pre-fix the new enemy
	## sprite appeared via the monster_summoned signal but no log
	## line said "X summons a Goblin!" — players got confused why
	## a new enemy showed up mid-battle. The foe's own monsters.json name (the one its panel shows: a snake is a
	## "Swamp Viper"), the id in words only for a type with no data (2026-11-05, the name-from-data class).
	var display_name: String = _monster_display_name(monster_type)
	var lead: String = "" if display_name.begins_with("The ") else ("an " if display_name.substr(0, 1).to_lower() in ["a", "e", "i", "o", "u"] else "a ")
	battle_log_message.emit("[color=purple]%s summons %s%s![/color]" % [combatant.combatant_name, lead, display_name])
	print("  → %s summons %s%s!" % [combatant.combatant_name, lead, display_name])
	monster_summoned.emit(monster_type, combatant)


func _monster_display_name(monster_type: String) -> String:
	var data = EncounterSystem.monster_database.get(monster_type, {}) if EncounterSystem else {}
	var shown: String = str(data.get("name", "")) if data is Dictionary else ""
	return shown if shown != "" else monster_type.replace("_", " ").capitalize()


func _alive_enemy_count() -> int:
	return enemy_party.filter(func(e): return e != null and is_instance_valid(e) and e.is_alive).size()


## Flags BattleScene (and tests) consume when monster_summoned fires. Cheese It! tags its
## four rats as a cover wall without changing the signal signature.
var pending_summon_flags: Dictionary = {}


func take_pending_summon_flags() -> Dictionary:
	var flags: Dictionary = pending_summon_flags.duplicate()
	if bool(pending_summon_flags.get("cheese_wall", false)):
		pending_summon_flags["cheese_wall_index"] = int(pending_summon_flags.get("cheese_wall_index", 0)) + 1
	return flags


## Living Cheese It! wall minions that are covering this caster.
func _living_cover_count(owner: Combatant) -> int:
	if owner == null:
		return 0
	var n: int = 0
	for e in enemy_party:
		if e == null or not is_instance_valid(e) or not e.is_alive:
			continue
		if DamageRules.is_cheese_wall_minion(e) and DamageRules.cheese_wall_owner(e) == owner:
			n += 1
	return n


## The Rat King's Cheese It! row from his kit (covers_caster + a summon_id).
func _cheese_it_ability_of(combatant: Combatant) -> Dictionary:
	if combatant == null or combatant.job == null or not combatant.job.has("abilities"):
		return {}
	for ability_id in combatant.job["abilities"]:
		var row: Dictionary = JobSystem.get_ability(str(ability_id)) if JobSystem else {}
		if bool(row.get("covers_caster", false)) and str(row.get("summon_id", "")) != "":
			return row
	return {}


## struktured 2026-11-29: Cheese It! is capped at max_uses_per_battle (2) and, after a
## wall is fully cleared, cannot be used again until cooldown_rounds_after_clear (1)
## full round has passed. The remainder of the clear round is not a full round, so the
## earliest recast is clear_round + cooldown + 1. The wall must also be gone and there
## must be field room, as before. Once the cap is hit he uses the rest of his kit.
func _sync_cheese_it_clear(owner: Combatant, ability: Dictionary = {}) -> void:
	if owner == null:
		return
	if int(owner.get_meta("cheese_it_uses", 0)) <= 0:
		return
	if _living_cover_count(owner) > 0:
		return
	if owner.has_meta("cheese_it_ready_round"):
		return
	if ability.is_empty():
		ability = _cheese_it_ability_of(owner)
	var wait: int = int(ability.get("cooldown_rounds_after_clear", 1))
	owner.set_meta("cheese_it_ready_round", current_round + wait + 1)


func _note_cheese_it_wall_cleared(owner: Combatant) -> void:
	_sync_cheese_it_clear(owner)


func _cheese_it_allowed(combatant: Combatant, ability: Dictionary = {}) -> bool:
	if combatant == null:
		return false
	if ability.is_empty():
		ability = _cheese_it_ability_of(combatant)
	if ability.is_empty():
		return false
	if _living_cover_count(combatant) > 0:
		return false
	if _alive_enemy_count() >= MAX_FIELD_ENEMIES:
		return false
	var cost: int = JobSystem.get_ability_mp_cost(combatant, str(ability.get("id", ""))) if JobSystem else int(ability.get("mp_cost", 0))
	if combatant.current_mp < cost:
		return false
	_sync_cheese_it_clear(combatant, ability)
	var cap: int = int(ability.get("max_uses_per_battle", 0))
	if cap > 0 and int(combatant.get_meta("cheese_it_uses", 0)) >= cap:
		return false
	if combatant.has_meta("cheese_it_ready_round") and current_round < int(combatant.get_meta("cheese_it_ready_round")):
		return false
	return true


## Cheese It! when it is allowed: first action of the fight, then only after the wall
## is gone, the post-clear cooldown has elapsed, and the per-battle cap is not spent.
func _maybe_cheese_it_action(combatant: Combatant, abilities: Array = []) -> Dictionary:
	var ability: Dictionary = {}
	if not abilities.is_empty():
		for a in abilities:
			if a is Dictionary and bool(a.get("covers_caster", false)) and str(a.get("summon_id", "")) != "":
				ability = a
				break
	else:
		ability = _cheese_it_ability_of(combatant)
	if ability.is_empty() or combatant == null:
		return {}
	if not _cheese_it_allowed(combatant, ability):
		return {}
	return {
		"type": "ability",
		"combatant": combatant,
		"ability_id": str(ability.get("id", "cheese_it")),
		"targets": [combatant],
		"speed": _compute_action_speed(combatant, "ability", ability)
	}


## ---- Boss ultimates (struktured 2026-11-30, t337u) ----------------------------------------------------------
## "one real magic attack which is rare and only when he is below 50% hp. it should hit every party member".
## An ability row with a `boss_ultimate` block is never rolled by the ladder. Each boss turn below `hp_below`
## (with uses left and past the cooldown) rolls `chance`; a hit spends that turn CHARGING (a visible, audible
## telegraph the party can answer: heal up, Shell, defend, or break it with stun/silence/sleep), and the boss's
## NEXT turn releases it on the whole party. State lives on the boss's meta "_ult"; turns count the boss's own.

## The first ability on the combatant's kit carrying a boss_ultimate block, or {}.
func _ultimate_ability_of(combatant: Combatant) -> Dictionary:
	if combatant == null or not is_instance_valid(combatant) or not combatant.job or not combatant.job.has("abilities"):
		return {}
	for ability_id in combatant.job["abilities"]:
		var a: Dictionary = JobSystem.get_ability(str(ability_id))
		if not _ultimate_config(a).is_empty():
			return a
	return {}


## The ability's boss_ultimate block with defaults filled in, or {} when it has none.
static func _ultimate_config(ability: Dictionary) -> Dictionary:
	var raw: Variant = ability.get("boss_ultimate", null)
	if not raw is Dictionary:
		return {}
	var c: Dictionary = raw
	var interrupts: Array = c.get("interrupted_by", ["stun", "silence", "sleep", "cannot_act"])
	return {
		"hp_below": float(c.get("hp_below", 0.5)),
		"chance": float(c.get("chance", 0.3)),
		"max_uses": int(c.get("max_uses_per_battle", 2)),
		"cooldown_turns": int(c.get("cooldown_turns", 3)),
		"interrupted_by": interrupts,
		"charge_log": str(c.get("charge_log", "")),
		"charge_bark": str(c.get("charge_bark", "")),
		"broken_log": str(c.get("broken_log", "")),
	}


static func _ultimate_fresh_state() -> Dictionary:
	return {"phase": "build", "uses": 0, "turns": 0, "ready_turn": 0}


func _ultimate_is_charging(combatant: Combatant) -> bool:
	return combatant != null and is_instance_valid(combatant) and combatant.has_meta("_ult") \
		and str((combatant.get_meta("_ult") as Dictionary).get("phase", "build")) == "charging"


## One boss turn of the ultimate's clock: the release action, the charge action, or {} to let the ladder play.
func _ultimate_action(boss: Combatant, alive_enemies: Array, quiet: bool) -> Dictionary:
	var ability := _ultimate_ability_of(boss)
	if ability.is_empty() or alive_enemies.is_empty():
		return {}
	var cfg := _ultimate_config(ability)
	var aid := str(ability.get("id", ""))
	var st: Dictionary = (boss.get_meta("_ult") as Dictionary).duplicate() if boss.has_meta("_ult") else _ultimate_fresh_state()
	st["turns"] = int(st.get("turns", 0)) + 1
	if str(st.get("phase", "build")) == "charging":
		st["phase"] = "build"
		st["uses"] = int(st.get("uses", 0)) + 1
		st["ready_turn"] = int(st["turns"]) + int(cfg["cooldown_turns"]) + 1
		boss.set_meta("_ult", st)
		if not quiet:
			boss_charge_changed.emit(boss, false)
		## The muck was drawn on the charge turn, so the release never fizzles for MP (as a cadence release).
		boss.current_mp = maxi(boss.current_mp, JobSystem.get_ability_mp_cost(boss, aid))
		return {"type": "ability", "combatant": boss, "ability_id": aid, "targets": alive_enemies.duplicate(),
			"speed": _compute_action_speed(boss, "ability", ability)}
	var hp_ratio: float = float(boss.current_hp) / float(maxi(1, boss.max_hp))
	var eligible: bool = hp_ratio < float(cfg["hp_below"]) \
		and int(st.get("uses", 0)) < int(cfg["max_uses"]) \
		and int(st["turns"]) >= int(st.get("ready_turn", 0)) \
		and not boss.has_status("silence")
	## A posture that names the ultimate (Pyrroth's "eruption") raises its roll by the authored bias, so the intent is armed.
	if eligible and randf() < clampf(float(cfg["chance"]) * float(_intent_ability_bias(boss).get(aid, 1.0)), 0.0, 1.0):
		st["phase"] = "charging"
		boss.set_meta("_ult", st)
		if not quiet:
			boss_charge_changed.emit(boss, true)
		return {"type": "charge", "combatant": boss, "ability_id": aid, "speed": _compute_action_speed(boss, "attack")}
	boss.set_meta("_ult", st)
	return {}


## The charge turn's telegraph: the ability's own log line and the boss's one bark.
func _execute_ultimate_charge(boss: Combatant, ability_id: String, cfg: Dictionary) -> void:
	var line := str(cfg.get("charge_log", ""))
	battle_log_message.emit("[color=lime]%s[/color]" % line if line != "" \
		else "[color=lime]%s is gathering power for %s![/color]" % [boss.combatant_name, _ability_display_name(ability_id)])
	if not _signature_say(boss, ability_id, "telegraph"):
		_speak_boss_bark(boss, str(cfg.get("charge_bark", "")))


## A stun / silence / sleep landing mid-charge breaks the ultimate: no use is spent, and it needs two turns to regather.
func _on_ultimate_status(status: String, boss: Combatant) -> void:
	if not _ultimate_is_charging(boss):
		return
	var cfg := _ultimate_config(_ultimate_ability_of(boss))
	if cfg.is_empty() or not status in (cfg["interrupted_by"] as Array):
		return
	var st: Dictionary = (boss.get_meta("_ult") as Dictionary).duplicate()
	st["phase"] = "build"
	st["ready_turn"] = int(st.get("turns", 0)) + 2
	boss.set_meta("_ult", st)
	var broken := str(cfg.get("broken_log", ""))
	battle_log_message.emit("[color=yellow]%s[/color]" % broken if broken != "" \
		else "[color=yellow]%s's charge is broken![/color]" % boss.combatant_name)
	boss_charge_broken.emit(boss, status)
	boss_charge_changed.emit(boss, false)
	_signature_say(boss, str(_ultimate_ability_of(boss).get("id", "")), "counter")


## Spawns the allies an ability authors, honouring summon_count and the shared field ceiling.
func _execute_ally_summon(caster: Combatant, ability: Dictionary) -> void:
	var summon_id: String = str(ability.get("summon_id", ""))
	if caster == null or summon_id == "":
		return
	## A wall already standing is not refreshed or stacked. Cap and cooldown also refuse here
	## so a forced recast cannot spawn extras or step the king back (struktured 2026-11-29).
	if bool(ability.get("covers_caster", false)):
		_sync_cheese_it_clear(caster, ability)
		if _living_cover_count(caster) > 0:
			battle_log_message.emit("[color=gray]%s calls Cheese It!, but the wall already stands.[/color]" % caster.combatant_name)
			pending_summon_flags = {}
			return
		var cap: int = int(ability.get("max_uses_per_battle", 0))
		if cap > 0 and int(caster.get_meta("cheese_it_uses", 0)) >= cap:
			battle_log_message.emit("[color=gray]%s calls Cheese It!, but Cheese It! is spent.[/color]" % caster.combatant_name)
			pending_summon_flags = {}
			return
		if caster.has_meta("cheese_it_ready_round") and current_round < int(caster.get_meta("cheese_it_ready_round")):
			battle_log_message.emit("[color=gray]%s calls Cheese It!, but the rats need a round to regroup.[/color]" % caster.combatant_name)
			pending_summon_flags = {}
			return
	var flavour: String = str(ability.get("summon_message", ""))
	if flavour != "":
		battle_log_message.emit("[color=purple]%s[/color]" % flavour)
	var wanted: int = maxi(1, int(ability.get("summon_count", 1)))
	pending_summon_flags = {}
	if bool(ability.get("covers_caster", false)):
		pending_summon_flags = {
			"cheese_wall": true,
			"cheese_wall_for": caster,
			"cheese_wall_index": 0,
		}
	var spawned: int = 0
	for _i in wanted:
		## Re-checked per spawn: BattleScene appends to enemy_party inside the signal handler.
		if _alive_enemy_count() >= MAX_FIELD_ENEMIES:
			break
		_execute_summon(caster, summon_id)
		spawned += 1
	pending_summon_flags = {}
	if spawned == 0:
		battle_log_message.emit("[color=gray]%s calls out, but there is no room on the field.[/color]" % caster.combatant_name)
	elif bool(ability.get("covers_caster", false)):
		caster.set_meta("cheese_it_uses", int(caster.get_meta("cheese_it_uses", 0)) + 1)
		if caster.has_meta("cheese_it_ready_round"):
			caster.remove_meta("cheese_it_ready_round")


## Members whose lock replaces this committed strike. A break roll stays in and swings with the group.
func _without_locked_participants(participants: Array) -> Array:
	var acting: Array = []
	for p in participants:
		if not (p is Combatant) or not p.is_alive:
			continue
		var why := ""
		for s in Combatant.GROUP_ACTION_LOCKS:
			if p.has_status(s):
				why = s
				break
		if why != "" and p.forfeit_committed_action():
			battle_log_message.emit("[color=yellow]%s[/color] is %s and drops out of the group attack!" % [p.combatant_name, Combatant.control_lock_label(why)])
			continue
		acting.append(p)
	return acting


func _execute_group_action(action: Dictionary) -> void:
	"""Execute group attack — all participants strike together"""
	var participants: Array = _without_locked_participants(action.get("participants", []))
	var group_type: String = action.get("group_type", "all_out_attack")
	var alive_enemies: Array[Combatant] = []
	for t in DamageRules.legal_hostile_targets(enemy_party.filter(func(e): return e.is_alive), enemy_party):
		if t is Combatant:
			alive_enemies.append(t)

	if alive_enemies.is_empty():
		_execute_next_action()
		return
	# Nobody could swing, but the action still resolved: a boss already under a phase line must change face.
	if participants.is_empty():
		_poll_boss_phase_triggers()
		if _check_victory_conditions():
			return
		_execute_next_action()
		return

	var _formation_id: String = action.get("formation_id", "")
	# Boss-gloat context: remember the party pooled AP into a combined strike so
	# the end-of-fight gloat can reference it ("…an all-out attack, how brutish").
	_all_out_attack_this_battle = true
	# Tick 247/248/254: ratchet "All at Once" via the centralized helper
	# on any pooled strike type (all_out / limit_break / combo / formation).
	if PartyChatSystem:
		PartyChatSystem.fire_event_flag("event_flag_first_group_attack")
	group_attack_executing.emit(participants, group_type, alive_enemies, _formation_id)
	print("[GROUP] Executing %s with %d participants vs %d enemies" % [
		group_type, participants.size(), alive_enemies.size()])

	# The same table the command menu gates these rows on, not a second copy of its numbers
	var ap_cost: int = int(GROUP_AP_COST.get(group_type, 1))

	## ⛔ THE ONE-SHOT SYSTEM WAS BLIND TO THE PARTY'S OWN ALPHA STRIKE. `_record_first_damage` has
	## three call sites — _execute_attack, _execute_physical_ability, _execute_magic_ability — and
	## all NINE `take_damage` sites in the three group paths below call the combatant directly: one
	## in _execute_physical_group, one in _execute_combo_magic, SEVEN across the six formation
	## specials. (Counted per function boundary. A first pass read "seven" from a 120-line window
	## over a 170-line function and cut three of the formation sites off the end — the count a
	## window produces is a fact about the window.) So
	## a party that banked AP for a round and then wiped the field with one All-Out Attack left
	## `_first_damage_phase` at -1, and `_check_one_shot` returns on that sentinel before it reaches
	## its own `all_dead` test. No rank, no 3.0x S-rank EXP, no trophy — for the most canonical
	## one-shot the game has, and at exactly the one setup turn `_get_one_shot_rank` calls S.
	## Measured per group TYPE rather than per hit because the three paths land damage differently
	## (one target loop each, plus the formation specials' six shapes) and the recorder is
	## idempotent anyway: one HP-loss observation around the dispatch answers for all four.
	## Snapshot AFTER the alive filter, so a group action that finds nothing alive records nothing.
	var _hp_before_group: Dictionary = {}
	for e in alive_enemies:
		if is_instance_valid(e):
			_hp_before_group[e] = e.current_hp

	if group_type == "combo_magic":
		_execute_combo_magic(participants, alive_enemies, ap_cost)
	elif group_type == "formation":
		var formation_id: String = action.get("formation_id", "")
		_execute_formation_special(participants, alive_enemies, formation_id)
	else:
		_execute_physical_group(participants, alive_enemies, group_type, ap_cost)

	## All three dispatches above are synchronous (zero `await` between them and here), so this
	## reads post-damage HP rather than a value a coroutine has not written yet.
	for e in _hp_before_group:
		if is_instance_valid(e) and int(e.current_hp) < int(_hp_before_group[e]):
			_record_first_damage()
			break

	# --- Vulnerability Window: all participants become exposed ---
	_apply_vulnerability_window(participants)

	_log_player_action(participants[0] if participants.size() > 0 else null, action)
	action_executed.emit(
		participants[0] if participants.size() > 0 else null,
		action,
		alive_enemies
	)
	_wd_bump()

	# One poll for the whole group action: an overkill Limit Break lands on the last face crossed, not none.
	_poll_boss_phase_triggers()
	if _check_victory_conditions():
		return

	# 2026-07-16 msg 2570/2581: same double-scale fix as _execute_next_action's inter-action delay — constant 0.025 respects Engine.time_scale to land at the intended 0.1s wall at 1x.
	if turbo_mode:
		await get_tree().process_frame
	else:
		await get_tree().create_timer(_consume_presentation_hold(0.025)).timeout
	if not is_instance_valid(self):
		return
	_execute_next_action()


## ⛔ THE SCALE COUNTED THE DEAD AND THE POWER DID NOT. All three group paths sum attack/magic from
## LIVING participants only — the `is_alive` guard sits three lines above each scale line — and then
## raised `participants.size()`, the UNFILTERED roster, to the 1.5 power. A member KO'd between the
## selection phase and the execution phase contributed no power, paid no AP, and still inflated the
## multiplier: a four-strong Limit Break that loses one member hit for pow(4)/pow(3) = 1.33x at the
## current exponent of 1.0, and 1.54x at the 1.5 it carried until 2026-10-26 — the defect is the
## unfiltered roster either way. The three `is_alive` guards are the proof the case is reachable —
## they are dead code otherwise, and the roster is fixed at selection while execution is speed-sorted.
func _living_count(participants: Array) -> int:
	var n: int = 0
	for p in participants:
		if p is Combatant and p.is_alive:
			n += 1
	return n


## Twin of HeadlessBattleResolver's scale — same expression, same exponent, measured together.
## 1.5 made a five-member strike 11.18x one member while total_power already grew with the party,
## so damage scaled ~n^2.5 and ONE Four Heroes cleared the full HP of 42 of the 50 one_shot monsters
## at level 10. 1.0 costs 2.24x, which the group fights absorb now that they no longer pay the
## per-enemy division; a single target has nothing to divide, so that is where the cut lands.
func _group_scale(participants: Array) -> float:
	var contributing: int = 0
	for p in participants:
		if p is Combatant and p.is_alive:
			contributing += 1
	return pow(float(maxi(1, contributing)), 1.0)


func _execute_physical_group(participants: Array, alive_enemies: Array[Combatant], group_type: String, ap_cost: int) -> void:
	"""Execute All-Out Attack or Limit Break — physical combined damage"""
	participants = _without_locked_participants(participants)
	if participants.is_empty():
		return
	var is_limit_break: bool = group_type == "limit_break"
	## Tick 175: announce the group attack name at the top. Pre-fix
	## physical group attacks went straight to per-enemy hit lines
	## ("Group all_out_attack hits X for N!") with no opener — the
	## combo magic path DOES announce ("★ Steam Burst! ★") so this
	## closes the parity gap. Limit Break is the more dramatic
	## variant; gold + ★★★ markers signal the 4-AP commitment.
	if is_limit_break:
		battle_log_message.emit("[color=gold]★★★ LIMIT BREAK! ★★★[/color]")
	else:
		battle_log_message.emit("[color=orange]All-Out Attack![/color] (%d participants)" % _living_count(participants))
	var total_power: float = 0.0
	for p in participants:
		if not (p is Combatant) or not p.is_alive:
			continue
		p.spend_ap(ap_cost)
		total_power += p.get_buffed_stat("attack", p.attack)

	var scale: float = _group_scale(participants)
	var lb_dmg_mult: float = 3.0
	for enemy in alive_enemies:
		if not enemy.is_alive:
			continue
		var raw_damage: int = int(total_power * scale)
		var mitigated: int = 0
		if is_limit_break:
			# 3x damage at 4x the AP of All-Out — same raw formula, same take_damage, so defense applies to both; the trade is burst timing plus _limit_break_cleanse, NOT armor piercing.
			mitigated = max(1, int(raw_damage * lb_dmg_mult))
		else:
			mitigated = max(1, raw_damage)
		var enemy_landed: int = enemy.take_damage(mitigated)
		damage_dealt.emit(enemy, enemy_landed, false, "", 1.0)
		battle_log_message.emit("[color=orange]Group %s hits %s for %d![/color]" % [
			group_type, enemy.combatant_name, enemy_landed])

	if is_limit_break:
		_limit_break_cleanse(participants)


func _limit_break_cleanse(participants: Array) -> void:
	## Named statuses only. The Group-menu tooltip calls this an ultimate assault and promises no full cleanse.
	var cleansable: Array[String] = ["poison", "burning", "blind", "fear", "sleep", "stun", "curse", "charm", "pacify", "silence"]
	var any_cleansed := false
	for p in participants:
		if not (p is Combatant) or not p.is_alive:
			continue
		var cleansed: Array[String] = []
		for status in cleansable:
			if p.has_status(status):
				cleansed.append(status)
				p.remove_status(status)
		# A healthy participant was told "is cleansed" too — five false lines per Limit Break.
		if cleansed.is_empty():
			continue
		any_cleansed = true
		# Tick 238: bonus BBCode (Limit Break cleanse).
		battle_log_message.emit("[color=%s]%s is cleansed by the Limit Break![/color]" % [AccessibilityPalette.bonus_bbcode(), p.combatant_name])
	# Once per Limit Break and only when an ailment came off — same rule as the `cleanse` executor.
	if any_cleansed and SoundManager:
		SoundManager.play_status("cured")


func _execute_combo_magic(participants: Array, alive_enemies: Array[Combatant], ap_cost: int) -> void:
	"""Execute Combo Magic — fuse party elements for massive magic damage"""
	participants = _without_locked_participants(participants)
	if participants.is_empty():
		return
	# Spend AP and sum magic power
	var total_magic: float = 0.0
	for p in participants:
		if not (p is Combatant) or not p.is_alive:
			continue
		p.spend_ap(ap_cost)
		total_magic += p.get_buffed_stat("magic", p.magic)

	# Resolve what combo we get from the party's available elements
	var elements = _get_party_elements(participants)
	var combo = _resolve_combo_element(elements)
	var combo_name: String = combo.get("name", "Magic Burst")
	var combo_element: String = combo.get("element", "")
	var bonus: String = combo.get("bonus_effect", "")

	var scale: float = _group_scale(participants)
	battle_log_message.emit("[color=magenta]★ %s! ★[/color]" % combo_name)

	for enemy in alive_enemies:
		if not enemy.is_alive:
			continue
		var base_damage: int = int(total_magic * scale)

		# Apply combo bonus effects
		var effective_def: float = float(enemy.defense)
		match bonus:
			"armor_pierce":  # Steam: halve defense
				effective_def *= 0.5
			"defense_ignore":  # Shatter: skip defense entirely
				effective_def = 0.0
			"raw_boost":  # Plasma: 1.5x raw damage
				base_damage = int(base_damage * 1.5)

		var mitigated: int = max(1, base_damage - int(effective_def))

		# Apply elemental weakness/resistance
		var elemental_mod: float = 1.0
		if bonus == "all_weakness":  # Prism: find best weakness multiplier
			var best_mod: float = 1.0
			for weakness in enemy.elemental_weaknesses:
				best_mod = max(best_mod, 1.5)
			# Stack with number of weaknesses for true one-shot potential
			if enemy.elemental_weaknesses.size() > 0:
				elemental_mod = best_mod * (1.0 + 0.25 * (enemy.elemental_weaknesses.size() - 1))
		elif not combo_element.is_empty():
			elemental_mod = enemy.calculate_elemental_modifier(combo_element)

		if elemental_mod == 0.0:
			battle_log_message.emit("[color=gray]%s is immune to %s![/color]" % [enemy.combatant_name, combo_name])
			continue

		var final_damage: int = max(1, int(mitigated * elemental_mod))
		var enemy_landed: int = enemy.take_damage(final_damage, true)
		damage_dealt.emit(enemy, enemy_landed, false, combo_element, elemental_mod)
		battle_log_message.emit("[color=magenta]%s blasts %s for %d![/color]" % [
			combo_name, enemy.combatant_name, enemy_landed])


## The AP BattleCommandMenu gated the row on, so the debit cannot drift from the gate
func _formation_ap_cost(formation_id: String) -> int:
	for f in FormationSpecials.FORMATIONS:
		if str(f.get("id", "")) == formation_id:
			return int(f.get("ap_cost", 2))
	return 2


func _execute_formation_special(participants: Array, alive_enemies: Array[Combatant], formation_id: String) -> void:
	"""Execute a Formation Special — unique effect based on party job composition"""
	participants = _without_locked_participants(participants)
	if participants.is_empty():
		return
	## Tick 175: announce that a formation special is starting.
	## Tick 176: reworded to NOT name the formation — each of the
	## six formation branches already emits a descriptor line at
	## the END that names + describes the effect ("★ Four Heroes
	## — balanced strike + party healed 25%! ★"). Repeating the
	## name in both lines read as duplicate logging. The opener
	## now signals the dramatic moment WITHOUT redundancy.
	battle_log_message.emit("[color=gold]✦ FORMATION SPECIAL ✦[/color]")
	# Spend the price the menu gated this row on, not a second copy of it
	var ap_cost: int = _formation_ap_cost(formation_id)
	for p in participants:
		if p is Combatant and p.is_alive:
			p.spend_ap(ap_cost)

	var scale: float = _group_scale(participants)

	match formation_id:
		"four_heroes":
			# Balanced strike + party heal 25%
			var total_power = 0.0
			for p in participants:
				if p is Combatant and p.is_alive:
					total_power += (p.get_buffed_stat("attack", p.attack) + p.get_buffed_stat("magic", p.magic)) * 0.5
			for enemy in alive_enemies:
				if not enemy.is_alive: continue
				var damage = max(1, int(total_power * scale))
				var enemy_landed: int = enemy.take_damage(damage)
				damage_dealt.emit(enemy, enemy_landed, false, "", 1.0)
			# Heal party 25%
			for p in participants:
				if p is Combatant and p.is_alive:
					var heal_amount = int(p.max_hp * 0.25)
					## The REQUESTED amount is not the healed amount: heal() clamps at max_hp and
					## HALVES under curse. Emitting the request floated "+250 HP!" over a member who
					## gained 100 — or 125 while cursed, which is the one mechanic the number was the
					## player's only evidence for.
					var healed: int = p.heal(heal_amount)
					if healed > 0:
						healing_done.emit(p, healed)
			battle_log_message.emit("[color=cyan]★ Four Heroes — balanced strike + party healed 25%! ★[/color]")

		"arcane_tempest":
			# Massive AoE magic, ignores resistances
			var total_magic = 0.0
			for p in participants:
				if p is Combatant and p.is_alive:
					total_magic += p.get_buffed_stat("magic", p.magic)
			for enemy in alive_enemies:
				if not enemy.is_alive: continue
				# Ignore resistance — raw magic damage
				var damage = max(1, int(total_magic * scale))
				var enemy_landed: int = enemy.take_damage(damage, true)
				damage_dealt.emit(enemy, enemy_landed, false, "arcane", 1.0)
			battle_log_message.emit("[color=magenta]★ Arcane Tempest — raw magic storm ignores all resistances! ★[/color]")

		"blade_storm":
			# Multi-hit physical, each can crit
			## ⛔ THE SAME COUNT/SUM ASYMMETRY AS THE SCALE, ONE BRANCH DOWN. The hit budget came from the
			## RAW roster while line 64 re-filters to `living_participants` to pick each attacker — so a
			## four-strong Blade Storm that loses a member still threw 8 strikes, all from the 3 alive.
			var hit_count: int = _living_count(participants) * 2
			for _hit in range(hit_count):
				# Re-filter alive targets each hit (enemies may die mid-storm)
				var living_enemies = alive_enemies.filter(func(e): return e.is_alive)
				var living_participants = participants.filter(func(p): return p is Combatant and p.is_alive)
				if living_participants.is_empty() or living_enemies.is_empty():
					break
				var attacker = living_participants[randi() % living_participants.size()]
				var target = living_enemies[randi() % living_enemies.size()]
				var base_dmg = int(attacker.get_buffed_stat("attack", attacker.attack) * 0.7)
				var is_crit = randf() < 0.3  # 30% crit chance per hit
				if is_crit:
					base_dmg = int(base_dmg * 1.5)
				var damage = max(1, base_dmg)
				var target_landed: int = target.take_damage(damage)
				damage_dealt.emit(target, target_landed, is_crit, "", 1.0)
			battle_log_message.emit("[color=orange]★ Blade Storm — %d rapid strikes! ★[/color]" % hit_count)

		"iron_wall":
			# Party-wide DEF buff + crushing AoE
			for p in participants:
				if p is Combatant and p.is_alive:
					p.add_buff("iron_wall_def", "defense", 1.5, 3)
			var total_atk = 0.0
			for p in participants:
				if p is Combatant and p.is_alive:
					total_atk += p.get_buffed_stat("attack", p.attack)
			for enemy in alive_enemies:
				if not enemy.is_alive: continue
				var damage = max(1, int(total_atk * scale * 0.6))
				var enemy_landed: int = enemy.take_damage(damage)
				damage_dealt.emit(enemy, enemy_landed, false, "", 1.0)
			battle_log_message.emit("[color=cyan]★ Iron Wall — party DEF +50%% (3 turns) + crushing blow! ★[/color]")

		"shadow_strike":
			# 2x vs full-HP targets; defense applies via take_damage (log used to claim otherwise — honoring the flavor is a pending balance call)
			var total_atk = 0.0
			for p in participants:
				if p is Combatant and p.is_alive:
					total_atk += p.get_buffed_stat("attack", p.attack)
			for enemy in alive_enemies:
				if not enemy.is_alive: continue
				var full_hp_bonus = 2.0 if enemy.current_hp == enemy.max_hp else 1.0
				var damage = int(total_atk * scale * full_hp_bonus)
				damage = max(1, damage)
				var enemy_landed: int = enemy.take_damage(damage)
				damage_dealt.emit(enemy, enemy_landed, false, "", 1.0)
			battle_log_message.emit("[color=purple]★ Shadow Strike — 2x on full HP targets! ★[/color]")

		"chaos_theory":
			# Random massive effect — could buff party, could nuke enemies, could backfire
			var roll = randf()
			if roll < 0.4:
				# Jackpot: massive damage to all enemies
				var total_power = 0.0
				for p in participants:
					if p is Combatant and p.is_alive:
						total_power += (p.get_buffed_stat("attack", p.attack) + p.get_buffed_stat("magic", p.magic))
				for enemy in alive_enemies:
					if not enemy.is_alive: continue
					var damage = max(1, int(total_power * scale * 1.5))
					var enemy_landed: int = enemy.take_damage(damage, true)
					damage_dealt.emit(enemy, enemy_landed, false, "", 1.0)
				battle_log_message.emit("[color=gold]★ Chaos Theory — JACKPOT! Massive damage! ★[/color]")
			elif roll < 0.7:
				# Party buff: all stats +30% for 3 turns
				for p in participants:
					if p is Combatant and p.is_alive:
						p.add_buff("chaos_atk", "attack", 1.3, 3)
						p.add_buff("chaos_def", "defense", 1.3, 3)
						p.add_buff("chaos_spd", "speed", 1.3, 3)
				battle_log_message.emit("[color=gold]★ Chaos Theory — party buffed! ATK/DEF/SPD +30%%! ★[/color]")
			elif roll < 0.9:
				# Moderate damage + heal
				var total_power = 0.0
				for p in participants:
					if p is Combatant and p.is_alive:
						total_power += p.get_buffed_stat("attack", p.attack)
				for enemy in alive_enemies:
					if not enemy.is_alive: continue
					var damage = max(1, int(total_power * scale * 0.8))
					var enemy_landed: int = enemy.take_damage(damage)
					damage_dealt.emit(enemy, enemy_landed, false, "", 1.0)
				for p in participants:
					if p is Combatant and p.is_alive:
						var heal = int(p.max_hp * 0.15)
						p.heal(heal)
				battle_log_message.emit("[color=yellow]★ Chaos Theory — moderate damage + party heal! ★[/color]")
			else:
				# Backfire: damage own party lightly
				for p in participants:
					if p is Combatant and p.is_alive:
						var self_dmg = int(p.max_hp * 0.1)
						var p_landed: int = p.take_damage(self_dmg)
						damage_dealt.emit(p, p_landed, false, "", 1.0)
				# Tick 238: penalty BBCode (Chaos Theory backfire).
				battle_log_message.emit("[color=%s]★ Chaos Theory — BACKFIRE! Party takes recoil damage! ★[/color]" % AccessibilityPalette.penalty_bbcode())

		_:
			# Unknown formation — fallback to physical group
			## AP is already spent above; a second debit here would charge this id twice
			_execute_physical_group(participants, alive_enemies, "all_out_attack", 0)
			battle_log_message.emit("[color=orange]★ Formation attack! ★[/color]")


func _apply_vulnerability_window(participants: Array) -> void:
	"""After a group attack, all participants become exposed — 1.5x damage, -2 AP, can't defer.

	Bugs fixed (2026-04-30):
	  1. `clampi(-2, -4, 4)` was setting AP to a literal -2 instead of subtracting 2.
	     Punished high-AP characters (e.g. 4 → -2) and *healed* AP-debt characters
	     (e.g. -4 → -2). Now properly subtracts 2 and clamps.
	  2. Status duration of 1 expired at the very next end_turn (start of next round),
	     before any enemy could exploit the vulnerability window. Bumped to 2 so
	     enemies actually get to land hits during the exposed state."""
	var exposed_any: bool = false
	for p in participants:
		if not (p is Combatant) or not p.is_alive:
			continue
		p.add_status("exposed", 2)
		p.add_status("cannot_defer", 2)
		exposed_any = true
		var old_ap = p.current_ap
		p.current_ap = clampi(p.current_ap - 2, Combatant.AP_FLOOR, Combatant.AP_CEILING)
		if p.has_signal("ap_changed"):
			p.ap_changed.emit(old_ap, p.current_ap)
	## Both statuses have AUTHORED cues that had never played (cowir-music, measured): this window is
	## reached only from _execute_group_action, whose action carries "type": "group", and BattleScene's
	## status-cue dispatch at :4916 is gated on "ability". Same gate the counter-status site at :5228
	## already works around with a direct call — this was the sibling it did not reach.
	## ONCE for the window, not once per participant: 2 x N calls in one frame are deduped by the
	## per-key cooldown, so the naive form is ARBITRARY rather than silent, which is worse to debug.
	if exposed_any and SoundManager:
		SoundManager.play_status_if_authored("status_exposed")
		SoundManager.play_status_if_authored("status_cannot_defer")
	# Tick 238: penalty BBCode (group-exposure debuff).
	battle_log_message.emit("[color=%s]All participants are now exposed! (-2 AP, 1.5x damage taken)[/color]" % AccessibilityPalette.penalty_bbcode())


## Armour that bites back. `frost_armor` (Glacius) authors `reflect_damage_element: "ice"` and its
## description promises "raising defense AND damaging attackers" — only the defense half existed, so the
## key was decoration on a W1 boss's signature move. Generic by element: any defensive ability that
## declares one retaliates in it.
const ARMOR_THORNS_PCT: float = 0.25


func _apply_armor_thorns(target: Combatant, ability: Dictionary, duration: int) -> void:
	var element: String = str(ability.get("reflect_damage_element", ""))
	if element == "" or target == null or not is_instance_valid(target):
		return
	target.add_status("armor_thorns", duration)
	## The element rides on the combatant, not on the status string, so one status serves every element.
	target.set_meta("_armor_thorns_element", element)
	battle_log_message.emit("[color=cyan]%s's armor will bite back![/color] (%s)" % [target.combatant_name, element.capitalize()])


## A physical hit on thorned armour costs the attacker a fraction of what it dealt, in the armour's own
## element — so an attacker resistant to it takes less, and one weak to it takes more.
func _retaliate_armor_thorns(attacker: Combatant, defender: Combatant, damage_dealt_to_defender: int) -> void:
	if attacker == null or not is_instance_valid(attacker) or not attacker.is_alive:
		return
	if defender == null or not is_instance_valid(defender) or not defender.has_status("armor_thorns"):
		return
	var element: String = str(defender.get_meta("_armor_thorns_element", ""))
	if element == "":
		return
	var bite: int = maxi(1, int(damage_dealt_to_defender * ARMOR_THORNS_PCT))
	var taken: int = attacker.take_elemental_damage(bite, element)
	if taken <= 0:
		return
	damage_dealt.emit(attacker, taken, false, element, 1.0)
	battle_log_message.emit("[color=%s]%s's frost bites %s for %d![/color]" % [AccessibilityPalette.penalty_bbcode(), defender.combatant_name, attacker.combatant_name, taken])


func _get_party_elements(participants: Array) -> Array[String]:
	"""Scan participants' magic abilities and return unique elements"""
	var elements: Array[String] = []
	for p in participants:
		if not (p is Combatant) or not p.is_alive:
			continue
		var job_id: String = p.job.get("id", "") if p.job else ""
		if job_id.is_empty():
			continue
		var ability_ids: Array = JobSystem.get_job_abilities(job_id)
		for ability_id in ability_ids:
			var ability: Dictionary = JobSystem.get_ability(ability_id)
			if ability.get("type", "") == "magic" and ability.has("element"):
				var elem: String = ability["element"]
				if elem not in elements:
					elements.append(elem)
	return elements


func _resolve_combo_element(elements: Array[String]) -> Dictionary:
	"""Resolve which combo fusion results from the party's available elements.
	Returns {name, element, bonus_effect}."""
	if elements.size() >= 3:
		return {"name": "Prism Convergence", "element": "prism", "bonus_effect": "all_weakness"}

	var has_fire = "fire" in elements
	var has_ice = "ice" in elements
	var has_lightning = "lightning" in elements

	if has_fire and has_ice:
		return {"name": "Steam Eruption", "element": "steam", "bonus_effect": "armor_pierce"}
	if has_fire and has_lightning:
		return {"name": "Plasma Storm", "element": "plasma", "bonus_effect": "raw_boost"}
	if has_ice and has_lightning:
		return {"name": "Shatter Nova", "element": "shatter", "bonus_effect": "defense_ignore"}

	# Fallback: single element or non-standard combo
	if elements.size() > 0:
		return {"name": "Arcane Burst", "element": elements[0], "bonus_effect": ""}
	return {"name": "Magic Burst", "element": "", "bonus_effect": ""}


## Trash talk lines per job. Full bank always speaks; 3-4 action Advances are a 20% chance plus a short cooldown.
const ADVANCE_TALK_COOLDOWN_ADVANCES := 2
var _advance_talk_cooldown: Dictionary = {}

const ADVANCE_TRASH_TALK = {
	"fighter": ["Every swing I've banked.", "No reserve. Just steel.", "The saved hits, spent."],
	"cleric": ["A longer verse. So be it.", "Every bead, this turn.", "The Loop wants the page."],
	"mage": ["Dumping the buffer.", "Every term, one expression.", "Unrolling the queue."],
	"rogue": ["The whole stash, now.", "No tells left. Watch.", "Spending the edge."],
	"bard": ["Hold for the big number.", "The rest of the set, at once.", "Every bar I've saved."],
	"guardian": ["Brace yourself!", "The wall strikes back!", "You can't break through!", "For the party!"],
	"ninja": ["Shadow combo!", "You won't see this coming!", "Swift as the wind!", "Vanishing strike!"],
	"summoner": ["All of us, together!", "Lend me your power!", "Convergence!", "United we strike!"],
	"speculator": ["Conviction trade!", "High risk, high reward!", "The market favors the bold!", "Leveraged to the max!"],
	# Tick 292: meta-job lines + _default fallback. Pre-fix the get
	# fell back to ADVANCE_TRASH_TALK["fighter"] when the job_id was
	# unknown — meta-job PCs trash-talked in the wrong voice.
	"scriptweaver": ["Chained calls.", "Stack trace incoming.", "Queue length: three.", "git stash, git smash, git ship!"],
	"time_mage": ["Three turns at once.", "I already finished this.", "Sequenced across the timeline.", "Wait for the rewind."],
	"necromancer": ["Three verses, one funeral.", "The chorus rises.", "I have three names ready for the ledger.", "Three steps to the grave."],
	"bossbinder": ["Phase one, two, three.", "Their pattern, mine to play.", "I wore three masks for this.", "Boss-script: triple casting."],
	"skiptrotter": ["Three-action combo, no skip.", "Frame-perfect chain.", "Already past your iframes.", "Speedrun finisher!"],
	"_default": ["Multi-hit incoming!", "Going all out!", "Combo time!", "Take this!"],
}


## Chance a party Advance talks: always on a full bank (or five actions),
## 20% on a 3- or 4-action Advance, never on a short one. Enemies are
## filtered by the caller. A roll in [0, 1) fires when it is less than chance.
static func advance_trash_talk_chance(action_count: int, full_bank: bool) -> float:
	if full_bank or action_count >= 5:
		return 1.0
	if action_count >= 3:
		return 0.2
	return 0.0


## Canonical speaker for a prerendered Advance line: the job title, so a
## renamed character still finds the clip. Unknown jobs keep the shown name.
static func advance_trash_talk_speaker(combatant: Combatant) -> String:
	if combatant == null:
		return ""
	var job_id := str(combatant.job.get("id", "")) if combatant.job else ""
	match job_id:
		"fighter":
			return "Fighter"
		"cleric":
			return "Cleric"
		"mage":
			return "Mage"
		"rogue":
			return "Rogue"
		"bard":
			return "Bard"
		"speculator":
			return "Speculator"
		"guardian":
			return "Guardian"
		"ninja":
			return "Ninja"
		"summoner":
			return "Summoner"
		"scriptweaver":
			return "Scriptweaver"
		"time_mage":
			return "Time Mage"
		"necromancer":
			return "Necromancer"
		"bossbinder":
			return "Bossbinder"
		"skiptrotter":
			return "Skiptrotter"
		_:
			return str(combatant.combatant_name)


func _tick_advance_talk_cooldown(combatant: Combatant) -> void:
	if combatant == null:
		return
	var id: int = combatant.get_instance_id()
	var left: int = int(_advance_talk_cooldown.get(id, 0))
	if left > 0:
		_advance_talk_cooldown[id] = left - 1


func _maybe_emit_advance_trash_talk(combatant: Combatant, action_count: int, full_bank: bool, roll: float = -1.0) -> void:
	if combatant == null or not (combatant in player_party):
		return
	var chance: float = advance_trash_talk_chance(action_count, full_bank)
	if chance <= 0.0:
		return
	var id: int = combatant.get_instance_id()
	# Full-bank and five-action Advances always speak; cooldown only silences 3-4 action repeats.
	if chance < 1.0 and int(_advance_talk_cooldown.get(id, 0)) > 0:
		return
	var rolled: float = randf() if roll < 0.0 else roll
	if rolled >= chance:
		return
	# Tick 292: fall back to "_default" (was "fighter" — wrong
	# voice for any unknown / non-starter job; meta-job PCs were
	# trash-talking in fighter lines).
	var job_id = combatant.job.get("id", "fighter") if combatant.job else "fighter"
	var lines = ADVANCE_TRASH_TALK.get(job_id, ADVANCE_TRASH_TALK["_default"])
	if lines.is_empty():
		return
	var line = lines[randi() % lines.size()]
	_advance_talk_cooldown[id] = ADVANCE_TALK_COOLDOWN_ADVANCES
	advance_trash_talk.emit(combatant, line)


func _execute_advance(combatant: Combatant, advance_action: Dictionary) -> void:
	"""Execute advance action - all queued actions in sequence (each costs 1 AP)"""
	var actions = advance_action.get("actions", []) as Array
	if actions.is_empty():
		## Live playtest freeze 2026-07-01 ("EXECUTE: Bard" hung forever):
		## the caller returns after _execute_advance ("handles its own
		## continuation"), so a bare return here permanently stalled the
		## battle. An empty Advance must keep the execution chain alive.
		push_warning("BattleManager: %s advanced with an empty action queue — skipping" % combatant.combatant_name)
		_execute_next_action()
		return

	# Full bank always talks; 3–4 action Advances stay at 20% plus cooldown. One line per Advance.
	var full_bank: bool = bool(advance_action.get("full_bank", false))
	_tick_advance_talk_cooldown(combatant)

	# Note: Each action costs 1 AP during execution.
	# The natural +1 turn-gain already happened in selection_phase (line 526)
	# before this combatant chose Advance — it offsets the cost of the first
	# sub-action. Granting another +1 here was double-counting and made
	# 4-action Advances end at -2 instead of -3 (per CLAUDE.md design and
	# test_advance_ap_cost_calculation comment "3 - 1 natural gain offset = 2 net").
	# Bug fix (2026-04-30): removed the extra gain_ap(1).
	print("%s advances with %d actions!" % [combatant.combatant_name, actions.size()])
	# was print-only — Defer logs its stance (v3.32.90), so Advance's header should too (parity for the AP-spend pair)
	## ⛔ action_executing was emitted for attack, ability and the status skips — never for advance.
	## So BattleScene's "advance" arm (added this morning for bespoke queue art) has NEVER fired,
	## and the flourish below would have shipped just as dead. Emitting it here is what makes both
	## reachable; the sub-actions still emit their own as they execute.
	action_executing.emit(combatant, {
		"type": "advance", "actions": actions, "full_bank": full_bank,
	})
	if full_bank:
		battle_log_message.emit("[color=gold]★ FULL BANK — %s unleashes %d actions, the fifth is free! ★[/color]" % [combatant.combatant_name, actions.size()])
		full_bank_unleashed.emit(combatant, actions.size())
		## Player-side only: it is the PLAYER's record, and enemies do not get the fifth action today.
		if GameState and combatant in player_party:
			GameState.full_banks_unleashed += 1
	else:
		battle_log_message.emit("[color=orange]⚡ %s advances — %d actions this turn![/color]" % [combatant.combatant_name, actions.size()])

	# After the flourish sets presentation_hold, so a voiced line can extend that hold.
	_maybe_emit_advance_trash_talk(combatant, actions.size(), full_bank)

	## The advance beat's flourish and the first sub-action's lunge started in the SAME frame, so the
	## lunge masked it. BattleScene sets a hold on this beat; only an await here can honour it, because
	## the loop below runs the first sub-action synchronously. Gated on a hold actually being set, so
	## every path that sets none — turbo, the console, 2x+, headless tests — is unchanged.
	if not turbo_mode and presentation_hold > 0.0:
		await get_tree().create_timer(_consume_presentation_hold(0.0)).timeout
		if not is_instance_valid(self):
			return

	# Execute all actions in sequence (each will spend 1 AP)
	var executed: int = 0
	## A queued defer ends the turn, which is what the editor means by graying the rest.
	var queue_ended: bool = false
	for action in actions:
		## Validity first: the loop awaits between steps, and an actor freed meanwhile (battle torn down,
		## a test's teardown) made `.is_alive` a SCRIPT ERROR that killed this coroutine before
		## _execute_next_action, stalling the queue. A freed actor ends its Advance like a fallen one.
		if not is_instance_valid(combatant) or not combatant.is_alive or _actor_actions_dropped(combatant):
			break

		if _check_victory_conditions():
			return

		match action.get("type", ""):
			"attack":
				_execute_attack(combatant, action.get("target"))
				combatant.spend_restriction_clocks()
			"ability":
				await _execute_ability(combatant, action.get("ability_id", ""), action.get("targets", []), bool(action.get("forced", false)))
				if not is_instance_valid(self) or not is_instance_valid(combatant):
					return
				combatant.spend_restriction_clocks()
			"item":
				_execute_item(combatant, action.get("item_id", ""), action.get("targets", []))
				combatant.spend_restriction_clocks()
			## ACTION_TYPES has four members and this match had three, so a rule's defer was skipped.
			"defer":
				_execute_defer(combatant)
				queue_ended = true
			_:
				# Shared/imported autobattle scripts are player-editable
				# JSON — a typo'd sub-action type was silently eaten
				# ("advances with 3 actions!" but only 2 happen).
				push_warning("BattleManager: unknown Advance sub-action type '%s' — skipped" % action.get("type", ""))

		# Log player action for adaptive AI pattern detection
		_log_player_action(combatant, action)
		action_executed.emit(combatant, action, action.get("targets", [action.get("target")]))
		_wd_bump()
		executed += 1
		if turbo_mode:
			await get_tree().process_frame
		else:
			# 2026-07-12: was 0.3/speed_scale — the DIVISION double-scaled because create_timer already applies Engine.time_scale. At 1x (time_scale=0.25) that was create_timer(1.2) → 4.8s wall clock instead of the intended 0.3s. Constant 0.075 gives the correct 0.3s at 1x, scaling proportionally with battle speed.
			await get_tree().create_timer(_consume_presentation_hold(0.075)).timeout
		if not is_instance_valid(self):
			return
		if queue_ended:
			break

	## The fifth action was spent like the other four (each executor charges 1); refund it here
	## so a full-bank Advance nets 4 AP. After, not before: gain_ap at the +4 cap is a no-op.
	## Dying on that swing still paid — the refund is the free action, not a survival bonus.
	## An earlier KO breaks the loop, so unplayed swings are not refunded.
	if full_bank and executed == actions.size() and is_instance_valid(combatant):
		combatant.gain_ap(1)

	# One poll for the whole Advance, so a queue that crosses several thresholds lands on the last face.
	_poll_boss_phase_triggers()

	# Continue to next action — same double-scaling fix as the inner loop above.
	if turbo_mode:
		await get_tree().process_frame
	else:
		await get_tree().create_timer(_consume_presentation_hold(0.075)).timeout
	if not is_instance_valid(self):
		return
	if _check_victory_conditions():
		return
	_execute_next_action()


## original_target is untyped: a typed Combatant parameter rejected a FREED target before the body could retarget (13x in a play log).
func _retarget_enemy(attacker: Combatant, original_target) -> Combatant:
	"""Find a new enemy target if original is dead (auto-retarget like most JRPGs)"""
	if not is_instance_valid(original_target) or not (original_target is Combatant):
		original_target = null
	# Determine which party to target
	var target_party = enemy_party if attacker in player_party else player_party
	if original_target and original_target.is_alive and not DamageRules.covered_by_cheese_wall(original_target, target_party):
		return original_target

	var alive_targets = DamageRules.legal_hostile_targets(
		target_party.filter(func(t): return is_instance_valid(t) and t.is_alive),
		target_party
	)

	if alive_targets.size() == 0:
		return null

	# Pick the target with lowest HP (similar to original targeting)
	alive_targets.sort_custom(func(a, b): return a.current_hp < b.current_hp)
	var new_target = alive_targets[0]

	if original_target:
		print("%s's target %s is gone, retargeting to %s" % [attacker.combatant_name, original_target.combatant_name, new_target.combatant_name])

	return new_target


## Tick 444: Guardian-style auto-cover. If the resolved target is
## a player whose HP% is below another live party member's
## auto_cover_threshold (passive meta_effect), redirect the hit
## to that covering ally. Pre-fix the cover_ally passive's
## meta_effect was decoration. Bias toward the highest threshold
## (the most committed protector wins). Self-cover is excluded
## (a unit can't cover itself). Skipped when attacker is also
## a party member (friendly fire / mind_swap weirdness).
func _maybe_cover_ally(attacker: Combatant, target: Combatant) -> Combatant:
	_cover_mitigation = 0.0
	if attacker == null or target == null:
		return target
	if not is_instance_valid(target) or not target.is_alive:
		return target
	if attacker in player_party:
		return target
	if not (target in player_party):
		return target
	if target.max_hp <= 0:
		return target
	var target_hp_pct: float = float(target.current_hp) / float(target.max_hp)
	var best_coverer: Combatant = null
	var best_threshold: float = 0.0
	for ally in player_party:
		if ally == null or not is_instance_valid(ally) or not ally.is_alive:
			continue
		if ally == target:
			continue
		var threshold: float = ally._get_passive_meta_effect_sum("auto_cover_threshold")
		if threshold <= 0.0:
			continue
		if target_hp_pct >= threshold:
			continue
		if threshold > best_threshold:
			best_threshold = threshold
			best_coverer = ally
	if best_coverer == null:
		return _diamond_steps_in(attacker, target)
	## A protector braces for a hit they chose to take, so the redirect is a net
	## gain rather than a pure HP transfer. Data-driven: absent the meta_effect
	## this is 0.0 and cover behaves exactly as before. Clamped because passive
	## meta_effects SUM and an uncapped stack would make a coverer immortal.
	_cover_mitigation = clampf(best_coverer._get_passive_meta_effect_sum("cover_damage_reduction"), 0.0, 0.75)
	battle_log_message.emit("[color=cyan]%s covers %s![/color]" % [best_coverer.combatant_name, target.combatant_name])
	print("[COVER_ALLY] %s intercepts the hit meant for %s" % [best_coverer.combatant_name, target.combatant_name])
	_hear_the_step_in()
	return best_coverer


## A blow that lands on somebody else than it was aimed at says why, before it lands.
func _hear_the_step_in() -> void:
	if not turbo_mode:
		SoundManager.play_sequence_beat("beat_steps_in")


## Diamond: the tank takes about one in three single blows meant for another hero. A hero who taunted this foe keeps it.
func _diamond_steps_in(attacker: Combatant, target: Combatant) -> Combatant:
	if _find_taunter(attacker, player_party) == target:
		return target
	var taker = BattleFormation.who_takes(target, player_party, randf()) if BattleFormation.current == BattleFormation.DIAMOND else target
	if taker != target:
		_hear_the_step_in()
	if taker != target and not _diamond_said:
		_diamond_said = true
		battle_log_message.emit("[color=cyan]Diamond holds: %s steps in front of %s.[/color]" % [taker.combatant_name, target.combatant_name])
	return taker


func _formation_share(attacker: Combatant, target: Combatant, party_wide: bool) -> float:
	return BattleFormation.blow_share(party_wide) if attacker in enemy_party and target in player_party else 1.0


## Consumed once per covered hit. Cleared on read so a cover that never lands
## (miss, immunity, fizzle) cannot leak its reduction into the next action.
func _consume_cover_mitigation(damage: int) -> int:
	if _cover_mitigation <= 0.0:
		return damage
	var reduced: int = int(round(float(damage) * (1.0 - _cover_mitigation)))
	_cover_mitigation = 0.0
	return max(1, reduced)


func _retarget_ally(caster: Combatant, original_target, include_dead: bool = false) -> Combatant:
	"""Find a new ally target if original is invalid"""
	if not is_instance_valid(original_target) or not (original_target is Combatant):
		original_target = null
	if original_target and (original_target.is_alive or include_dead):
		return original_target

	# Determine which party is allies
	var ally_party = player_party if caster in player_party else enemy_party
	var valid_targets = ally_party.filter(func(t): return is_instance_valid(t) and (t.is_alive or include_dead))

	if valid_targets.size() == 0:
		return null

	# For healing, pick lowest HP ally
	valid_targets.sort_custom(func(a, b): return a.get_hp_percentage() < b.get_hp_percentage())
	return valid_targets[0]


## True when an item's effect bundle heals HP/MP or cures status — the non-revive half of the
## same CTB-guess target set BattleCommandMenu._item_allows_any_ally_target builds the menu from.
func _item_effects_heal(effects: Dictionary) -> bool:
	for key in ["heal_hp", "heal_hp_percent", "heal_mp", "heal_mp_percent", "cure_status", "cure_all_status"]:
		if effects.has(key):
			return true
	return false


## CTB inference (struktured ruling 2026-10-03): a queued single-ally revive is chosen at
## SELECTION time without knowing execution-time state. If the target is still dead when this
## resolves, the premise held — revive them. If they're alive again (or missing), infer the
## first KO'd ally in party order instead of wasting the action. Null if nobody is down. Shared
## by manual and in-battle autobattle execution (both resolve through this same path).
func _smart_retarget_revive(caster: Combatant, original_target: Variant) -> Combatant:
	return smart_revive_target(original_target, player_party if caster in player_party else enemy_party)


## The revive-premise rule itself, shared with the grind's HeadlessBattleResolver so the two cannot drift.
func smart_revive_target(original_target: Variant, ally_party: Array) -> Combatant:
	## can_be_revived, not just !is_alive: a permakilled ally used to satisfy both branches, so a
	## Phoenix Down was CONSUMED on a corpse it could never raise. Fall through to one it can.
	if original_target != null and is_instance_valid(original_target) and original_target is Combatant \
			and original_target in ally_party and not original_target.is_alive \
			and original_target.can_be_revived():
		return original_target
	for member in ally_party:
		if is_instance_valid(member) and not member.is_alive and member.can_be_revived():
			return member
	return null


## At or below this HP%, a Last Stand ally is in danger and a redirected heal may land on them again.
const LOW_HP_KIT_REDIRECT_FLOOR_PCT: float = 10.0


## CTB inference (struktured ruling 2026-10-03): a queued single-ally heal is chosen at
## SELECTION time without knowing execution-time state. If the target is still alive and hurt,
## the premise held. Otherwise — they died, OR they're at full HP, OR they're missing — the one
## rule for "broken premise" is the same either way: redirect to the lowest-HP% ally who is
## actually below max. Null if nobody qualifies, so the heal doesn't fire (and spends nothing)
## for a party that is dead-or-full. A dead original target is NOT special-cased to skip the
## needs-it filter — struktured 2026-10-03 follow-up: "if nobody needs it, it holds, with no
## cost" applies the same whether the premise broke via death or via a full-HP party.
func _smart_retarget_heal(caster: Combatant, original_target: Variant, item_id: String = "") -> Combatant:
	return smart_heal_target(original_target, player_party if caster in player_party else enemy_party, item_id)


## The MP-restore premise rule: the aimed ally if still below max MP, else the living ally lowest on MP, else null.
func smart_mp_target(original_target: Variant, ally_party: Array) -> Combatant:
	var short_of_mp := func(m): return is_instance_valid(m) and m is Combatant and m.is_alive and m.current_mp < m.max_mp
	if original_target != null and original_target in ally_party and short_of_mp.call(original_target):
		return original_target
	var needing: Array = ally_party.filter(short_of_mp)
	if needing.is_empty():
		return null
	needing.sort_custom(func(a, b): return _mp_fraction(a) < _mp_fraction(b))
	return needing[0]


## The cleanse-premise rule: the aimed ally if they still carry an ailment, else the first in party order who does.
func smart_cleanse_target(original_target: Variant, ally_party: Array) -> Combatant:
	if original_target != null and is_instance_valid(original_target) and original_target is Combatant \
			and original_target in ally_party and _has_cleansable_ailment(original_target):
		return original_target
	for m in ally_party:
		if is_instance_valid(m) and _has_cleansable_ailment(m):
			return m
	return null


## False when a spread heal or cleanse would do nothing for anybody: it holds at no cost, as the one-ally kind does.
func spread_is_needed(ability: Dictionary, targets: Array) -> bool:
	if str(ability.get("type", "")) == "healing":
		return targets.any(func(m): return _heal_would_help(m, ""))
	if str(ability.get("effect", "")) == "cleanse":
		return targets.any(func(m): return _has_cleansable_ailment(m))
	return true


func _casts_by_rule(caster: Combatant) -> bool:
	return caster in player_party and (is_autobattle_enabled or AutobattleSystem.is_autobattle_enabled(_get_character_id(caster)))


## True when a living ally carries something the cleanse executor would lift (ESUNA_AILMENTS or a doom count).
func _has_cleansable_ailment(m: Combatant) -> bool:
	if not m.is_alive:
		return false
	return m.doom_counter > 0 or ESUNA_AILMENTS.any(func(st): return m.has_status(st))


## The heal-premise rule itself, shared with the grind's HeadlessBattleResolver so the two cannot drift.
## An item's premise is whatever it mends (HP, MP or a status), read from ItemSystem, so an Ether is not judged on HP.
func smart_heal_target(original_target: Variant, ally_party: Array, item_id: String = "") -> Combatant:
	var original_valid: bool = original_target != null and is_instance_valid(original_target) \
			and original_target is Combatant and original_target in ally_party
	if original_valid and _heal_would_help(original_target, item_id):
		return original_target
	var needing: Array = ally_party.filter(func(m): return is_instance_valid(m) and _heal_would_help(m, item_id))
	## #397: a redirect skips an ally whose kit wants low HP (Last Stand) unless they are near death; aiming still heals.
	needing = needing.filter(func(m): return not (PassiveSystem.rewards_low_hp(m) \
			and m.get_hp_percentage() > LOW_HP_KIT_REDIRECT_FLOOR_PCT and not _item_helps_besides_hp(m, item_id)))
	if needing.is_empty():
		return null
	var mends_hp: bool = item_id == "" or _item_effect_set(item_id, ["heal_hp", "heal_hp_percent"])
	var mends_mp: bool = item_id != "" and _item_effect_set(item_id, ["heal_mp", "heal_mp_percent"])
	if mends_hp:
		needing.sort_custom(func(a, b): return a.get_hp_percentage() < b.get_hp_percentage())
	elif mends_mp:
		needing.sort_custom(func(a, b): return _mp_fraction(a) < _mp_fraction(b))
	return needing[0]


## True when this heal would do something for this living ally: HP for an ability, whatever the item mends for an item.
func _heal_would_help(m: Combatant, item_id: String) -> bool:
	if not m.is_alive:
		return false
	if item_id == "":
		return m.current_hp < m.max_hp
	return ItemSystem.ineffective_use_reason(item_id, [m], true) == ""


## True when the item would mend this ally's MP or a status, which a Last Stand ally may still want.
func _item_helps_besides_hp(m: Combatant, item_id: String) -> bool:
	if item_id == "":
		return false
	var effects: Dictionary = ItemSystem.get_item(item_id).get("effects", {})
	if _item_effect_set(item_id, ["heal_mp", "heal_mp_percent"]) and m.current_mp < m.max_mp:
		return true
	for status_id in (effects.get("cure_status", []) if effects.get("cure_status", []) is Array else []):
		if m.has_status(str(status_id)):
			return true
	return bool(effects.get("cure_all_status", false)) and m.status_effects.any(func(sid): return str(sid) != "permakilled")


func _item_effect_set(item_id: String, keys: Array) -> bool:
	var effects: Dictionary = ItemSystem.get_item(item_id).get("effects", {})
	return keys.any(func(k): return float(effects.get(k, 0)) > 0.0)


func _mp_fraction(m: Combatant) -> float:
	return float(m.current_mp) / float(m.max_mp) if m.max_mp > 0 else 1.0


## `target` is UNTYPED on purpose. A typed `Combatant` parameter makes Godot reject a FREED object at
## the call, before this body runs: "argument 2 (previously freed) is not a subclass of the expected
## argument class" — a SCRIPT ERROR that kills the Advance coroutine, so _execute_next_action never
## runs and the battle stalls until the watchdog (struktured's play log 2026-11-29 19:46: a Y-repeat
## on a new battle's first turn re-queued last fight's Advance at Goblins that no longer existed).
## _retarget_enemy already turns freed/dead/null into a living foe, so the body needs no other change.
func _execute_attack(attacker: Combatant, target) -> void:
	"""Execute a basic physical attack (costs 1 AP)"""
	# AP spent FIRST so fizzled action still commits cost (bug fix 2026-04-30).
	attacker.spend_ap(1)
	# Auto-retarget if original target is dead/invalid
	var actual_target = _retarget_enemy(attacker, target)
	actual_target = _hero_taunt_lock(attacker, actual_target)
	## cover_ally passive. Also applied to SINGLE-TARGET offensive abilities in
	## _execute_ability — this call is no longer the only one. Multi-target is
	## still excluded (an area effect can't be body-blocked), as is a player
	## attacker (friendly fire / mind_swap).
	actual_target = _maybe_cover_ally(attacker, actual_target)
	# Pacify silences offensive actions (consumer for add_status pacify).
	if attacker.has_status("pacify"):
		battle_log_message.emit("[color=cyan]%s is pacified and cannot attack![/color]" % attacker.combatant_name)
		return
	if not actual_target or not is_instance_valid(actual_target):
		## Tick 173: basic attack fizzle in the log (symmetric with
		## ability fizzle). Common: queued attack, target dies first
		## via someone else's action, retargeter finds nobody. Pre-fix
		## the AP was spent silently.
		print("%s's attack fizzles - no valid targets!" % attacker.combatant_name)
		battle_log_message.emit("[color=gray]%s's attack fizzles — no valid targets.[/color]" % attacker.combatant_name)
		return

	_note_struck_by(actual_target, attacker)
	# The swing retires Shadow Step's grace. The status stays up until the next round tick.
	attacker.note_shadow_step_swung()

	# Invisible/evasion give the target untouchable/dodge windows.
	if _target_dodges_physical(attacker, actual_target):
		return

	## Tick 463: monsters.json top-level immunities list. null_entity
	## authors immunities=["physical"] — the W6 abstract boss
	## ignores physical entirely. Pre-tick the field was decoration;
	## every Combatant hit (and the physical_reflect/barrier paths)
	## still landed on physical attacks. Skipped at this point in
	## the flow so the miss preserves the per-hit log line and AP
	## (already spent above). Doesn't burn turn-on-hit hooks
	## (counter, debuff_on_attack) because those expect a real hit.
	if _monster_immune_to_category(actual_target, "physical"):
		_announce_negated_hit(actual_target, "IMMUNE")
		battle_log_message.emit("[color=cyan]%s is IMMUNE to physical — %s's attack passes through nothing![/color]" % [actual_target.combatant_name, attacker.combatant_name])
		return

	action_executing.emit(attacker, {"type": "attack", "target": actual_target})

	## Each strike rolls its own miss and crit; the defence then meets the attack ONCE (cowir-main 25203, struktured's
	## "0.6 of an Attack per hit"): a strike's share of the summed raw is the share of the defence it meets, so two
	## strikes deal the formula's total for their sum at any DEF. A kill ends the attack; the rest are not dealt.
	var strikes: Array = attacker.basic_attack_strikes()
	var rolls: Array = []
	var barrier_left: bool = actual_target.has_status("barrier")
	var reflecting: bool = actual_target.has_status("reflect") or actual_target.has_status("physical_reflect")
	## A stored "next attack xN" (burrow, storm_gathering) is one charge for the WHOLE attack: every strike that connects carries it.
	var charge: float = float(attacker.get_meta("_next_attack_multiplier", 0.0))
	for st in strikes:
		var roll: Dictionary = _roll_attack_strike(attacker, actual_target, float(st["scale"]), charge)
		roll["weapon"] = str(st["weapon"])
		if roll["fate"] == "hit" and barrier_left:
			roll["fate"] = "barrier"
			barrier_left = false
		elif roll["fate"] == "hit" and reflecting:
			roll["fate"] = "reflect"
		rolls.append(roll)
	## Spent once, and only if a strike connected: a full miss keeps it for the next attack.
	if charge > 0.0 and rolls.any(func(r): return r["fate"] != "miss"):
		attacker.set_meta("_next_attack_multiplier", 0.0)
		battle_log_message.emit("[color=cyan]%s emerges with a charged strike![/color] (×%.1f)" % [attacker.combatant_name, charge])
	var raw_total: int = 0
	for roll in rolls:
		if roll["fate"] == "hit":
			roll["damage"] = _strike_hit_bonuses(attacker, actual_target, int(roll["damage"]))
			raw_total += int(roll["damage"])
	for i in rolls.size():
		if i > 0 and not actual_target.is_alive:
			break
		strike_starting.emit(attacker, i, rolls.size(), str(rolls[i]["weapon"]))
		var share: float = float(rolls[i]["damage"]) / raw_total if raw_total > 0 and rolls[i]["fate"] == "hit" else 1.0
		_land_attack_strike(attacker, actual_target, rolls[i], share)


## One strike's rolls, before it meets the target: miss, then the raw number (variance x scale, crit, the attacker's
## one-shot multipliers). `scale` is the strike's share of a full swing. Fate is "miss" or "hit".
func _roll_attack_strike(attacker: Combatant, actual_target: Combatant, scale: float, charge: float = 0.0) -> Dictionary:
	# Miss check: base 10% miss rate, reduced by attacker speed vs target speed
	var base_miss_rate = 0.10
	if attacker.has_status("blind"):
		base_miss_rate += 0.40  # Blind adds 40% miss chance
	base_miss_rate += get_weather_miss_bonus()  # fog/smog thicken the air for BOTH sides
	var speed_diff = float(attacker.speed - actual_target.speed) / max(actual_target.speed, 1)
	var miss_rate = clamp(base_miss_rate - speed_diff * 0.05, 0.02, 0.60)
	if randf() < miss_rate:
		return {"fate": "miss", "damage": 0, "is_crit": false}

	var base_damage = attacker.get_buffed_stat("attack", attacker.attack)
	if attacker.has_status("fear"):
		base_damage = int(base_damage * 0.5)
	var vrange = volatility.get_variance_range(attacker) if volatility else Vector2(0.85, 1.15)
	var variance = MusicMechanics.skewed_roll(vrange.x, vrange.y, randf(), is_autobattle_enabled)  # #502 music damage skew; uniform when neutral
	var damage = int(base_damage * variance * scale)

	# Critical hit calculation (physical attacks can crit)
	var is_crit = false
	var crit_chance = _calculate_crit_chance(attacker, _beat_bonus_for(attacker))
	if randf() < crit_chance:
		is_crit = true
		var crit_multiplier = _get_crit_multiplier(attacker)
		damage = int(damage * crit_multiplier)
		if attacker in player_party and attacker.max_hp > 0 and attacker.current_hp * 10 < attacker.max_hp:
			_c3_clutch_crit = true

	# Market Sense passive: scaling damage bonus based on volatility band
	damage = _apply_market_sense(attacker, damage)
	damage = _apply_music_aggression_damage(attacker, damage)
	damage = _apply_lens_execute_bonus(attacker, actual_target, damage)

	## Tick 435: the attack's stored charge (burrow), read and spent once by _execute_attack, multiplies every strike.
	if charge > 0.0:
		damage = int(damage * charge)

	# Tail event check
	if volatility and volatility.check_tail_event():
		if randf() < 0.5:
			damage *= 2
			battle_log_message.emit("[color=magenta]TAIL EVENT: Critical surge![/color]")
		else:
			damage = max(1, damage / 2)
			battle_log_message.emit("[color=cyan]TAIL EVENT: Market correction![/color]")

	# Corruption effect: reality_bending - attacker ignores target defense on hit
	var reality_bending = attacker.has_meta("corruption_effects") and \
		"reality_bending" in attacker.get_meta("corruption_effects", [])
	if reality_bending:
		# Bypass defense: add target's defense directly to damage (nullifying reduction)
		damage += actual_target.defense
		battle_log_message.emit("[color=purple]Reality bends — %s's defenses shatter![/color]" % actual_target.combatant_name)
	return {"fate": "hit", "damage": damage, "is_crit": is_crit}


## The hit's target-side bonuses on the raw, for a strike that will reach take_damage (not one a barrier eats or a
## reflect bounces). Cover's mitigation is consumed here, by the first such strike.
func _strike_hit_bonuses(attacker: Combatant, actual_target: Combatant, damage: int) -> int:
	## Tick 453: pattern_recognition passive's meta_effects.boss_
	## pattern_memory. The passive's stat_mods.attack_multiplier =
	## 1.2 is already a flat baseline boost on the attacker's
	## attack stat (via PassiveSystem.get_passive_mods, applied at
	## Combatant init time). The meta_effect is the ADDITIONAL
	## bonus the description promises ("+20% damage vs previously
	## fought bosses") — applied per-hit, only when the target's
	## monster_type lives in GameState.previously_fought_bosses.
	damage = _apply_pattern_recognition_bonus(attacker, actual_target, damage)
	damage = _apply_familiar_weight_bonus(attacker, actual_target, damage)
	return _consume_cover_mitigation(damage)


## Land one rolled strike. `defence_share` is the share of the target's defence it meets (its share of the attack's raw).
func _land_attack_strike(attacker: Combatant, actual_target: Combatant, roll: Dictionary, defence_share: float) -> void:
	if roll["fate"] == "miss":
		attack_missed.emit(actual_target)
		var miss_msg = "[color=white]%s[/color] attacks [color=%s]%s[/color]... [color=gray]MISS![/color]" % [attacker.combatant_name, AccessibilityPalette.penalty_bbcode(), actual_target.combatant_name]
		battle_log_message.emit(miss_msg)
		print("%s attacks %s... MISS!" % [attacker.combatant_name, actual_target.combatant_name])
		return
	var damage: int = int(roll["damage"])
	var is_crit: bool = bool(roll["is_crit"])

	# Barrier nullifies the next incoming hit, then expires.
	if roll["fate"] == "barrier":
		actual_target.remove_status("barrier")
		battle_log_message.emit("[color=cyan]%s's Barrier absorbs the attack![/color]" % actual_target.combatant_name)
		_announce_negated_hit(actual_target, "BLOCK")
		# Counter-on-hit hook fires even on nullified hits — boss reads it
		# as a tactical pressure event (the boss WAS attacked).
		_trigger_monster_counter(actual_target, attacker)
		return

	# Physical reflect (reflect or physical_reflect): bounce dmg to attacker.
	if roll["fate"] == "reflect":
		var reflected = attacker.take_damage(damage, false)
		damage_dealt.emit(attacker, reflected, false, "", 1.0)
		battle_log_message.emit("[color=magenta]%s's Reflect bounces %d damage back to %s![/color]" % [actual_target.combatant_name, reflected, attacker.combatant_name])
		_trigger_monster_counter(actual_target, attacker)
		return

	actual_target.blow_share = _formation_share(attacker, actual_target, false)
	var actual_damage = actual_target.take_damage(damage, false, defence_share)
	actual_target.blow_share = 1.0
	damage_dealt.emit(actual_target, actual_damage, is_crit, "", 1.0)
	## Retaliation, not negation: the hit lands in full and then the armour bites back.
	_retaliate_armor_thorns(attacker, actual_target, actual_damage)
	_speak_to_the_blade(attacker, actual_target, actual_damage)

	# Track first damage for one-shot detection
	if actual_target in enemy_party:
		_record_first_damage()

	var crit_text = " [color=orange]CRITICAL![/color]" if is_crit else ""
	var log_msg = "[color=white]%s[/color] attacks [color=%s]%s[/color] for [color=yellow]%d[/color] damage!%s" % [attacker.combatant_name, AccessibilityPalette.penalty_bbcode(), actual_target.combatant_name, actual_damage, crit_text]
	battle_log_message.emit(log_msg)
	print("%s attacks %s for %d damage!%s" % [attacker.combatant_name, actual_target.combatant_name, actual_damage, " CRIT!" if is_crit else ""])

	## Tick 421: enforce can_cause_permadeath. If the attacker's
	## monster data carries the flag and the target just died, mark
	## the target permakilled so Phoenix Down / revival abilities
	## can't bring them back.
	_maybe_apply_permadeath_on_kill(attacker, actual_target)

	## Tick 423: the_absence heals from physical damage. Called
	## AFTER damage is dealt — uses actual_damage so the heal scales
	## with the mitigated number that landed, not the raw value.
	_maybe_heal_from_damage(actual_target, actual_damage, "")

	## Tick 424: empty_set applies a random debuff from its pool
	## on every attack. Authored as W6 abstract's signature mechanic
	## ("erases what you have"). Called AFTER the damage lands so
	## the debuff also stacks on top.
	_maybe_apply_debuff_on_attack(attacker, actual_target)

	## Tick 461: equipment.json special_effects.poison_chance /
	## sleep_chance — poison_dagger authors 0.25, sleep_dagger
	## authors 0.20. Pre-tick neither field was read; the weapons
	## gave the attack stat bonus from stat_mods but their
	## headline gimmick was decoration. Applied AFTER damage lands
	## (matches the empty_set debuff_on_attack pattern above) so
	## the status piles on top of the hit. Each on-hit chance
	## rolls independently — a poison_dagger upgraded with a
	## sleep_dagger off-hand (future dual-wield) could apply both.
	_apply_equipment_on_hit_status(attacker, actual_target)

	# Counter-on-hit: monsters with counter_abilities defined in monsters.json
	# fire a free retaliatory ability after taking a real hit.
	_trigger_monster_counter(actual_target, attacker)


## Tick 463: check the target's monster_data.immunities list for
## a damage-class immunity (e.g. "physical", "magic"). null_entity
## (W6 abstract boss) authors immunities=["physical"]. Returns
## false cleanly when EncounterSystem isn't available or the
## target isn't a monster (player party members never carry this
## field). Designed generically: passing "magic" or any future
## category works as long as monsters.json authors it.
func _monster_immune_to_category(target: Combatant, category: String) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if not target.has_meta("monster_type"):
		return false
	if EncounterSystem == null or not (EncounterSystem.monster_database is Dictionary):
		return false
	var mtype: String = str(target.get_meta("monster_type", ""))
	if mtype == "" or not EncounterSystem.monster_database.has(mtype):
		return false
	var mdata: Dictionary = EncounterSystem.monster_database[mtype]
	var immunities: Variant = mdata.get("immunities", [])
	if not (immunities is Array):
		return false
	return category in immunities


## Sprite text for a hit that was stopped. A miss stays on attack_missed; this is immunity or a ward.
func _announce_negated_hit(target: Combatant, banner: String) -> void:
	if target == null or not is_instance_valid(target):
		return
	hit_negated.emit(target, banner)


## Tick 461: on-hit status apply driven by equipment special_effects.
## Generic over status names — each entry in ON_HIT_STATUSES maps
## an equipment key to (status_name, duration, color). New on-hit
## chances (e.g. confuse_chance, burn_chance) drop in by extending
## the const without touching the loop.
const ON_HIT_STATUSES: Array = [
	{"key": "poison_chance", "status": "poison", "duration": 3, "color": "green", "verb": "poisons"},
	{"key": "sleep_chance", "status": "sleep", "duration": 2, "color": "cyan", "verb": "lulls"},
]


func _apply_equipment_on_hit_status(attacker: Combatant, target: Combatant) -> void:
	if attacker == null or target == null or not is_instance_valid(target) or not target.is_alive:
		return
	for entry in ON_HIT_STATUSES:
		var chance: float = _sum_equipment_special_effect(attacker, entry["key"])
		if chance <= 0.0:
			continue
		## Tick 461: also respect target's status_resistance equipment
		## (resist_ring authors 0.3 = 30% resist). Subtract the resist
		## from the chance so a poison_dagger swing against a
		## resist_ring wearer drops from 0.25 → 0.175.
		var resist: float = _sum_equipment_special_effect(target, "status_resistance")
		var effective: float = resisted_status_chance(chance, resist)
		if effective <= 0.0 or randf() >= effective:
			continue
		target.add_status(entry["status"], entry["duration"])
		battle_log_message.emit("[color=%s]%s %s %s![/color]" % [
			entry["color"], attacker.combatant_name, entry["verb"], target.combatant_name])
		# msg 2796 cowir-sfx cross-check: BS:3729's play_status only fires for ability effects (gated by action_type == "ability"). Weapon procs (poison_dagger, sleep_dagger, future confuse_chance/burn_chance additions to ON_HIT_STATUSES) applied silently — status landed with no sound. SoundManager is an autoload; direct call from BM is safe.
		if SoundManager:
			SoundManager.play_status(entry["status"])


func _execute_ability(caster: Combatant, ability_id: String, targets: Array, forced: bool = false, replay: bool = false) -> void:
	"""Execute an ability (costs 1 AP)"""
	if caster in player_party:
		_c3_nonbasic_used = true
	# ability_corruption (corruption): 10% of PLAYER casts misfire into another
	# ability the caster knows — the routing itself is corrupted
	if caster in player_party and GameState and "corruption_effects" in GameState \
			and "ability_corruption" in GameState.corruption_effects \
			and "learned_abilities" in caster and caster.learned_abilities.size() > 1 \
			and randf() < 0.1:
		var others: Array = caster.learned_abilities.filter(func(a): return str(a) != ability_id)
		if not others.is_empty():
			var swapped: String = str(others[randi() % others.size()])
			battle_log_message.emit("[color=magenta]✦ CORRUPTED CAST — %s's %s comes out as %s![/color]" % [caster.combatant_name, _ability_display_name(ability_id), _ability_display_name(swapped)])
			## The routing is corrupted, so the cast must SOUND wrong — the correct spell's cue plays a beat later and would otherwise read as a normal turn.
			SoundManager.play_battle("corruption_misfire")
			ability_id = swapped
	## Every early return below (no MP, silenced, nobody needs it) is a cast that did nothing; resolving it starts a fresh count.
	_note_cast(ability_id, 1)
	var ability = JobSystem.get_ability(ability_id)
	if ability.is_empty():
		# Loud-fail: a bad ability_id silently consumed the caster's turn
		# with print-only feedback before. Now surfaces in GUT runs and
		# CI logs so a typo in abilities.json / a stale job_aliases.json
		# entry doesn't ship as 'this ability does nothing'.
		print("Error: Unknown ability %s" % ability_id)
		push_warning("BattleManager._execute_ability: unknown ability_id '%s' (caster '%s') — turn consumed, no effect" % [ability_id, caster.combatant_name])
		return

	## A Mimic replay was paid for by Mimic and is not in the caster's kit: it skips only the knows-it and MP gates.
	if not JobSystem.can_use_ability(caster, ability_id) and not (replay and caster != null and not caster.has_status("silence")):
		## Name the reason — "can't use right now" reads as a bug when the cause is a boss debuff.
		if caster != null and caster.has_status("silence"):
			battle_log_message.emit("[color=gray]%s is silenced — %s won't come out![/color]" % [caster.combatant_name, ability["name"]])
			print("%s is silenced and cannot cast %s" % [caster.combatant_name, ability["name"]])
			return
		## MP short: named with the numbers, a banner on the caster and its own fizzle cue, and "(forced)" when the player
		## pressed past the menu's warning (struktured 2026-11-07). Nothing is spent; the next slot runs.
		var mp_need: int = JobSystem.get_ability_mp_cost(caster, ability_id) if caster != null else 0
		if caster != null and caster.knows_ability(ability_id) and caster.current_mp < mp_need:
			battle_log_message.emit("[color=gray]%s doesn't have enough MP for %s! (needs %d, has %d)%s[/color]" % [caster.combatant_name, ability["name"], mp_need, caster.current_mp, " (forced)" if forced else ""])
			cast_fizzled.emit(caster, "NOT ENOUGH MP!")
			return
		## Tick 173: surface in the log. Pre-fix the ability was
		## blocked (insufficient MP, missing prerequisite, etc.) and
		## the player saw nothing — character appeared to pass turn.
		print("%s cannot use %s" % [caster.combatant_name, ability["name"]])
		battle_log_message.emit("[color=gray]%s can't use %s right now.[/color]" % [caster.combatant_name, ability["name"]])
		return

	## One-or-all: two or more names on the list mean the whole side, at each one's share (GroupCast owns the numbers).
	var own_side: Array = player_party if caster in player_party else enemy_party
	var cast: Dictionary = GroupCast.land(ability, targets, own_side, enemy_party if caster in player_party else player_party, _casts_by_rule(caster))
	ability = cast["ability"]
	targets = cast["targets"]
	if GroupCast.is_spread(ability) and not spread_is_needed(ability, targets):
		print("%s holds %s - no one needs it" % [caster.combatant_name, ability["name"]])
		battle_log_message.emit("[color=gray]%s holds %s — no one needs it.[/color]" % [caster.combatant_name, ability["name"]])
		return

	# Auto-retarget dead targets based on ability type
	var retargeted: Array = []
	var ability_type = ability.get("type", "")
	var target_type := str(ability.get("target_type", ""))
	## A party-facing support row is not a heal: a KO'd hero must follow onto the party, not the caster's side.
	var aims_at_foes := target_type in ["single_enemy", "all_enemies"]
	## Eidolon summons deal damage, but they were not in this list, so a foe who died before the cast resolved was replaced by the most wounded ally. Queued Ifrit then burned the party.
	var is_offensive = ability_type in ["physical", "magic"] or (ability_type == "summon" and aims_at_foes)
	var is_revival = ability_type == "revival"

	## single_ally heals get the CTB smart-retarget inference (struktured 2026-10-03); other
	## single_ally abilities (protect/shell/esuna/pray/etc) keep the plain alive-only retarget.
	var is_smart_heal: bool = (ability_type == "healing" and target_type == "single_ally")
	## A one-ally cleanse is aimed at an ailment, which an earlier action can lift: same premise rule as a heal.
	var is_smart_cleanse: bool = (str(ability.get("effect", "")) == "cleanse" and target_type == "single_ally")
	## A one-ally MP restore (Pray) is aimed at an MP shortfall an earlier action can refill: same premise rule.
	var is_smart_mp: bool = (ability_type == "mp_restore" and target_type == "single_ally")

	for target in targets:
		if is_offensive:
			var new_target = _retarget_enemy(caster, target)
			if new_target:
				retargeted.append(new_target)
		elif is_revival:
			var smart_revive_target = _smart_retarget_revive(caster, target)
			if smart_revive_target:
				retargeted.append(smart_revive_target)
		elif aims_at_foes:
			var new_foe = _retarget_enemy(caster, target)
			if new_foe and not retargeted.has(new_foe):
				retargeted.append(new_foe)
		elif is_smart_heal:
			var smart_heal_target = _smart_retarget_heal(caster, target)
			if smart_heal_target and not retargeted.has(smart_heal_target):
				retargeted.append(smart_heal_target)
		elif is_smart_cleanse:
			var ailing = smart_cleanse_target(target, player_party if caster in player_party else enemy_party)
			if ailing and not retargeted.has(ailing):
				retargeted.append(ailing)
		elif is_smart_mp:
			var drained = smart_mp_target(target, player_party if caster in player_party else enemy_party)
			if drained and not retargeted.has(drained):
				retargeted.append(drained)
		else:
			# Healing/support targets allies
			var new_target = _retarget_ally(caster, target, is_revival)
			if new_target:
				retargeted.append(new_target)

	## An all-enemies move lands on the whole opposing side, whoever queued it: the enemy ladder names one target.
	if is_offensive and not retargeted.is_empty():
		var first: Combatant = retargeted[0]
		retargeted = DamageRules.landing_targets(ability, retargeted, player_party if first in player_party else enemy_party)

	## Cover Ally fired on BASIC ATTACKS ONLY, so a protector was bypassed by any
	## monster leading with an ability — 66 of 99 carry a single-target physical,
	## and against those the passive was inert. A single-target offensive ability
	## is exactly as interposable as a basic attack, so it covers too. Multi-target
	## still cannot: you can't body-block an area effect, which is the distinction
	## the original "multi-target abilities don't sensibly cover" was reaching for.
	if retargeted.size() == 1:
		retargeted[0] = _hero_taunt_lock(caster, retargeted[0])
	if is_offensive and retargeted.size() == 1:
		retargeted[0] = _maybe_cover_ally(caster, retargeted[0])
	if is_offensive:
		for struck in retargeted:
			_note_struck_by(struck, caster)

	if retargeted.size() == 0 and targets.size() > 0:
		## Smart-retarget came up empty: nobody down to Raise, or nobody hurt to heal.
		## Named distinctly from the generic fizzle below — these are a correct guess
		## resolving to "no one needed it", not a target dying mid-queue.
		if is_revival:
			print("%s holds %s - everyone is standing" % [caster.combatant_name, ability["name"]])
			battle_log_message.emit("[color=gray]%s holds %s — everyone is standing.[/color]" % [caster.combatant_name, ability["name"]])
			return
		if is_smart_heal:
			print("%s holds %s - no one needs it" % [caster.combatant_name, ability["name"]])
			battle_log_message.emit("[color=gray]%s holds %s — no one needs it.[/color]" % [caster.combatant_name, ability["name"]])
			return
		if is_smart_cleanse:
			print("%s holds %s - no one is ailing" % [caster.combatant_name, ability["name"]])
			battle_log_message.emit("[color=gray]%s holds %s — no one is ailing.[/color]" % [caster.combatant_name, ability["name"]])
			return
		if is_smart_mp:
			print("%s holds %s - no one needs MP" % [caster.combatant_name, ability["name"]])
			battle_log_message.emit("[color=gray]%s holds %s — no one needs MP.[/color]" % [caster.combatant_name, ability["name"]])
			return
		## Tick 173: ability fizzle in the log. Common scenario:
		## party member queues an attack on an enemy, that enemy
		## dies before the action fires (group_attack KO), and
		## retargeting can't find a survivor. Pre-fix this was
		## print-only — character's AP was spent, turn passed,
		## nothing happened, no log explanation.
		print("%s's %s fizzles - no valid targets!" % [caster.combatant_name, ability["name"]])
		battle_log_message.emit("[color=gray]%s's %s fizzles — no valid targets.[/color]" % [caster.combatant_name, ability["name"]])
		return

	# Tick 374: route through JobSystem.get_ability_mp_cost so passives
	# like mp_efficiency / magic_amplifier / elemental_affinity that
	# multiply MP cost actually affect spending. Pre-fix this read the
	# bare ability.mp_cost while can_use_ability (post-tick-374) checks
	# the multiplied cost — a divergence that would let mp_efficiency
	# pass the affordability gate then spend the unmultiplied amount.
	## An ability's own ap_cost: a slot that no longer fits above the floor fizzles before anything is spent.
	## A Mimic replay is free in every currency: Mimic's own slot is the price (cowir-main 34061).
	var slot_ap: int = 0 if replay else 1 + AbilityCost.ap_for(caster, ability_id)
	if slot_ap > 1 and not caster.can_brave(slot_ap):
		battle_log_message.emit("[color=gray]%s doesn't have the AP for %s! (needs %d)[/color]" % [caster.combatant_name, ability["name"], slot_ap])
		cast_fizzled.emit(caster, "NOT ENOUGH AP!")
		return
	var mp_cost = 0 if replay else JobSystem.get_ability_mp_cost(caster, ability_id)
	if not caster.spend_mp(mp_cost):
		# Tick 221: surface MP shortfall to battle_log + push_warning. If we reach here, can_use_ability (line ~2653) said yes but spend_mp said no — that's a real divergence worth surfacing. Pre-fix print-only and the player saw nothing.
		print("%s doesn't have enough MP!" % caster.combatant_name)
		battle_log_message.emit("[color=gray]%s lacks MP for %s.[/color]" % [caster.combatant_name, ability["name"]])
		push_warning("[BattleManager] _execute_ability: '%s' insufficient MP after can_use_ability check passed (cost=%d, have=%d) — can_use_ability / spend_mp divergence" % [ability_id, mp_cost, caster.current_mp])
		return
	# Curator Lens MP tithe (msg 3179): the axis fingerprint showed Curator attacks RESOURCES, never HP — mana_drain / audit / dispel / resource_cut. The Lens gives that back as economy: the holder skims MP whenever any ally spends it. Fires only on a real spend (mp_cost > 0), so free moves and 0-cost abilities don't farm it.
	if mp_cost > 0:
		_apply_lens_mp_tithe(caster)

	# Actions cost 1 AP (cancels out natural gain for net 0), plus the ability's own ap_cost (checked before the MP spend).
	caster.spend_ap(slot_ap)

	action_executing.emit(caster, {"type": "ability", "ability_id": ability_id, "targets": retargeted})
	var ability_name := str(ability.get("name", ""))
	var bang := "" if ability_name.ends_with("!") or ability_name.ends_with("?") or ability_name.ends_with(".") else "!"
	var ability_log = "[color=white]%s[/color] uses [color=aqua]%s[/color]%s%s" % [caster.combatant_name, ability_name, " on everyone" if GroupCast.is_spread(ability) else "", bang]
	battle_log_message.emit(ability_log)
	print("%s uses %s%s" % [caster.combatant_name, ability_name, bang])

	## Tick 406: track last cast so mimic_ability (copy_last_ability)
	## can replay. Skip when the ability IS mimic_ability so a mimic
	## of a mimic doesn't infinite-recurse on itself; mimic still
	## reads the prior cast.
	## Rules Lawyer too: recorded before its own arm ran, it cited itself and refunded its own MP.
	if records_as_last_cast(ability):
		_last_ability_cast_id = ability_id
		_last_ability_cast_caster = caster
		if caster in player_party:
			_last_party_cast_id = ability_id
			note_ability_use(_ability_uses, caster, ability_id)

	## #763: wait for the projectile to land. Only the outermost cast waits (a Mimic replay nested inside
	## an ability resolves right after its parent's impact).
	var _impact_wait: float = _take_impact_hold()
	if _impact_wait > 0.0 and _ability_exec_depth == 0:
		## The post-action hold BattleScene set already counts the flight; don't pay it twice.
		presentation_hold = maxf(0.0, presentation_hold - _impact_wait)
		await get_tree().create_timer(_impact_wait).timeout
		if not is_instance_valid(self) or not is_instance_valid(caster):
			return
		## A target may have left the field during the flight (fled, despawned by a scripted event).
		retargeted = retargeted.filter(func(t): return is_instance_valid(t))
	_ability_exec_depth += 1
	_execute_ability_resolve(caster, ability_id, ability, ability_type, retargeted)
	_ability_exec_depth -= 1


## #502 Muses: a player Bard's petition (Lullaby, Battle Hymn, Discord, Riff) may be answered by the Muse of the song playing.
func _muse_answer(caster: Combatant, ability: Dictionary) -> void:
	if not (caster in player_party):
		return
	var ans: Dictionary = MuseSystem.answer(caster, ability, MuseSystem.next_roll(), is_autobattle_enabled)
	if ans.is_empty():
		return
	_book_muse("petition")


var _booked_how: String = ""
var _landed_muses: Array = []


## Promises one Muse to the song's next solo. The battle's one is spent here, since solos back to back land more than once.
## Turbo and a grind bring nobody: she plays for someone who listens (struktured 2026-12-23, "classic vs automated gaming tension").
func _book_muse(how: String) -> void:
	if _booked_how != "" or turbo_mode or AutogrindSystem.is_grinding:
		return
	_booked_how = how
	_landed_muses.clear()
	MusicMechanics.note_muse_appeared()
	muse_booked.emit()


## The scene, on the first beat of a booked solo. Nothing happens unbooked or once the battle is over; one who plays two solos of a run brings her effect once.
func muse_lands(m: Dictionary) -> void:
	var id := str(m.get("id", ""))
	if _booked_how == "" or id == "" or id in _landed_muses or current_state in [BattleState.INACTIVE, BattleState.VICTORY, BattleState.DEFEAT]:
		return
	_landed_muses.append(id)
	if _booked_how == "petition":
		battle_log_message.emit("[color=violet]♪ %s answers the petition. %s[/color]" % [str(m.get("name", "?")), MuseSystem.line_of(m)])
		_muse_appear(m, _booked_how)
	else:
		apply_music_cameo(m)


## The one place a Muse's effect lands, for a petition and a cameo alike.
func _muse_appear(m: Dictionary, how: String) -> void:
	var touched: Array = MuseSystem.apply(m, player_party, enemy_party, float(MusicMechanics.balance("cameo_heal_pct", 0.10)))
	for c in touched:
		if str(m.get("status", "")) == "heal":
			healing_done.emit(c, maxi(1, int(c.max_hp * float(MusicMechanics.balance("cameo_heal_pct", 0.10)))))
	print("[MUSIC-MECH] muse=%s via=%s status=%s target=%s touched=%d round=%d" % [str(m.get("id", "")), how, str(m.get("status", "")), str(m.get("target", "")), touched.size(), current_round])
	muse_answered.emit(str(m.get("id", "")), touched)


## What the cast resolving now did with its effect. The scene's status cue follows the outcome, not the button press.
var _effect_cast_id: String = ""
var _effect_cast_frame: int = -1
var _effect_landed: int = 0
var _effect_missed: int = 0


## True when `ability_id` was cast this frame and did nothing to anybody: it fizzled, every roll failed, or the hit never connected.
func effect_landed_on_nobody(ability_id: String) -> bool:
	if ability_id == "" or ability_id != _effect_cast_id or _effect_cast_frame != Engine.get_process_frames() or _effect_landed > 0:
		return false
	return _effect_missed > 0 or str(JobSystem.get_ability(ability_id).get("type", "")) in ["physical", "magic"]


func _note_cast(ability_id: String, missed: int) -> void:
	_effect_cast_id = ability_id
	_effect_cast_frame = Engine.get_process_frames()
	_effect_landed = 0
	_effect_missed = missed


## The ability that really resolved for a queued `ability_id` this frame: a corrupted cast and a Mimic come out as another one.
func resolved_cast(ability_id: String) -> String:
	return _effect_cast_id if _effect_cast_id != "" and _effect_cast_frame == Engine.get_process_frames() else ability_id


func _execute_ability_resolve(caster: Combatant, ability_id: String, ability, ability_type, retargeted: Array) -> void:
	_note_cast(ability_id, 0)
	match ability_type:
		"physical":
			_execute_physical_ability(caster, ability, retargeted)
			_muse_answer(caster, ability)
			# mug ("attack and steal in one action") authors success_rate + a
			# steals flag, but the physical path never stole — the steal half was
			# dead. Wire it here (same contained pattern as smoke_bomb's escape):
			# after the hit, roll a gold steal per target.
			if bool(ability.get("steals", false)):
				var _steal_rate: float = _steal_success_rate(caster, float(ability.get("success_rate", 0.5)))
				for _st in retargeted:
					if is_instance_valid(_st) and _st is Combatant and _st.is_alive and not _st.has_meta("_robbed"):
						if _first_steal_guaranteed(_st) or randf() < _steal_rate:
							_award_steal(caster, _st, "mugs")
							# msg 2483: Mug is attack + steal in one action, so its steal-success branch fires the same steal_response the pure Steal handler does — Warden's Key path opens either way. Guarded once per fight by _steal_response_consumed inside the helper.
							_apply_steal_response(_st)
						else:
							battle_log_message.emit("[color=gray]%s couldn't grab anything from %s.[/color]" % [caster.combatant_name, _st.combatant_name])
		"magic":
			_execute_magic_ability(caster, ability, retargeted)
		"healing":
			_execute_healing_ability(caster, ability, retargeted)
		"revival":
			_execute_revival_ability(caster, ability, retargeted)
		"support", "song", "status":
			# Tick 351: "song" (Bard's lullaby/discord/inspiring_melody in
			# abilities.json) and "status" (JobSystem default fallback for
			# lullaby/discord when abilities.json fails to load) both route
			# to the support handler. Pre-fix neither had an arm — every
			# Bard cast fell into the `_:` push_warning and silently
			# fizzled. Same authored-but-unimplemented class as the
			# evasion_up gap in tick 350.
			_execute_support_ability(caster, ability, retargeted)
			if str(ability_type) == "song":
				_muse_answer(caster, ability)
			# smoke_bomb authors guaranteed_escape alongside its blind effect —
			# "guarantee escape or blind enemies". The support handler applied the
			# blind but the escape half was dead (guaranteed_escape is only read in
			# _execute_escape_ability, which type=support never reached). Trigger it
			# here after the blind lands: non-boss = blind + flee to the overworld,
			# boss (escape_allowed=false) = blind only, as the description promises.
			if bool(ability.get("guaranteed_escape", false)):
				_execute_escape_ability(caster, ability)
		## Tick 392: Summoner job's 4 eidolon abilities (summon_ifrit,
		## summon_shiva, summon_ramuh, summon_bahamut) all author
		## type=summon with damage_multiplier + element +
		## target_type=all_enemies — magic-ability shape exactly. Pre-
		## fix every eidolon cast burned 30 MP and silently fizzled to
		## the `_:` push_warning default. Route through the magic
		## execution path so the eidolon damage actually lands. The
		## ally-spawning summons (rat_swarm, pack_call) are not in any
		## player job — so routing all "summon" ability_types to magic
		## doesn't break any player path.
		## CORRECTED: that comment also claimed enemy AI reaches them via _execute_summon. It
		## does not — _execute_summon's only gate is _can_monster_summon's hardcoded roster,
		## which names neither owner, so summon_id/summon_count/summon_message had ZERO readers
		## and the Rat King's Royal Summon cast a 1.0x magic hit at itself. summon_id is the
		## discriminator: authored means spawn allies, absent means eidolon damage.
		"summon":
			if str(ability.get("summon_id", "")) != "" and not (caster in player_party):
				_execute_ally_summon(caster, ability)
			else:
				_execute_magic_ability(caster, ability, retargeted)
		"meta":
			_execute_meta_ability(caster, ability, retargeted)
		"escape":
			_execute_escape_ability(caster, ability)
		"mp_restore":
			_execute_mp_restore_ability(caster, ability, retargeted)
		_:
			# Loud-fail: a new ability_type added to abilities.json
			# without a matching handler used to print-only and
			# silently consume the turn. Same loud-fail pattern as
			# tick 26 (meta_ability) and the support sibling.
			print("Unknown ability type: %s" % ability_type)
			push_warning("BattleManager._execute_ability: unhandled ability_type '%s' (ability '%s') — no execution branch matched" % [ability_type, ability.get("id", "?")])


## A physical ability's amount before crit and variance: the scales_with stat (fear halves it),
## times damage_multiplier and the missing_hp factor. The executor and the preview both call this.
func _physical_ability_amount(caster: Combatant, ability: Dictionary) -> int:
	var scales_with: String = str(ability.get("scales_with", ""))
	var base_damage: int
	match scales_with:
		"defense":
			base_damage = caster.get_buffed_stat("defense", caster.defense)
		"speed":
			base_damage = caster.get_buffed_stat("speed", caster.speed)
		_:
			base_damage = caster.get_buffed_stat("attack", caster.attack)
	if caster.has_status("fear"):
		base_damage = int(base_damage * 0.5)
	var multiplier = ability.get("damage_multiplier", 1.0)
	## Tick 437: missing_hp scaling — last_stand_ability authors this.
	## Caster damage scales linearly from 1.0x to max_multiplier as
	## current_hp drops from full to 0. Pre-fix max_multiplier was
	## also unread, so last_stand was a flat 1.0x ability regardless
	## of HP state — the "more damage the lower your HP" promise
	## silently dropped.
	if scales_with == "missing_hp" and caster.max_hp > 0:
		var hp_pct: float = float(caster.current_hp) / float(caster.max_hp)
		var max_mult: float = float(ability.get("max_multiplier", 5.0))
		var missing_factor: float = 1.0 + (1.0 - hp_pct) * (max_mult - 1.0)
		multiplier *= missing_factor
	return int(base_damage * multiplier)


func _execute_physical_ability(caster: Combatant, ability: Dictionary, targets: Array) -> void:
	# Pacify silences offensive abilities entirely.
	if caster.has_status("pacify"):
		battle_log_message.emit("[color=cyan]%s is pacified and cannot strike![/color]" % caster.combatant_name)
		return

	## Tick 437: scales_with field swaps the base stat. abilities.json
	## authors:
	##   guard_strike: scales_with=defense
	##   throw_shuriken: scales_with=speed
	##   last_stand_ability: scales_with=missing_hp (special — adds a
	##     multiplier scaling with caster's missing HP)
	## Pre-fix the field was never read — all three abilities used
	## the default attack stat as base, so guard_strike on a high-
	## defense tank dealt poverty damage instead of leveraging the
	## tank's signature stat.
	## One owner for the pre-crit amount, so estimate_ability_breakdown quotes the stat this strike uses.
	var pre_crit: int = int(_physical_ability_amount(caster, ability) * DamageRules.spread_factor(targets.size(), caster in enemy_party))
	var crit_chance = DamageRules.ability_crit_chance(ability, _calculate_crit_chance(caster, _beat_bonus_for(caster)))
	# Shadow Step guarantees the next attack, including a physical ability. A basic swing already does this.
	if caster != null and caster.has_status("shadow_step"):
		crit_chance = 1.0
	# Targets the strike actually reached. A miss, a reflect, or a kill gets no secondary.
	var struck: Array = []

	for target in targets:
		if not target or not is_instance_valid(target) or not target.is_alive:
			continue

		# Same grace retirement as a basic swing. crit_chance was already forced, so later targets and hits still crit.
		if caster != null:
			caster.note_shadow_step_swung()

		# Blind miss check for physical abilities
		if caster.has_status("blind"):
			var blind_miss_rate = 0.40
			if randf() < blind_miss_rate:
				attack_missed.emit(target)
				battle_log_message.emit("[color=white]%s[/color]'s attack misses [color=%s]%s[/color]! [color=gray](Blind)[/color]" % [caster.combatant_name, AccessibilityPalette.penalty_bbcode(), target.combatant_name])
				continue

		# Invisible/evasion give the target untouchable/dodge windows.
		## Tick 434: ignores_evasion bypasses the dodge check. authored
		## on glitch_strike — the W6 "you can't dodge a glitch" beat.
		## Pre-fix the field was authored but no code read it, so
		## glitch_strike still missed against invisible/evasion/shadow_
		## step targets.
		if not bool(ability.get("ignores_evasion", false)):
			if _target_dodges_physical(caster, target):
				continue

		## Tick 463: top-level immunities — same gate as basic
		## attack. null_entity authors immunities=["physical"] so
		## every physical ability (Slash, Whirlwind, etc.) should
		## be a no-op against it.
		if _monster_immune_to_category(target, "physical"):
			_announce_negated_hit(target, "IMMUNE")
			battle_log_message.emit("[color=cyan]%s is IMMUNE to physical — %s's strike passes through nothing![/color]" % [target.combatant_name, caster.combatant_name])
			continue

		var damage = pre_crit
		var is_crit = false

		if randf() < crit_chance:
			damage = int(damage * _get_crit_multiplier(caster))
			is_crit = true
			print("Critical hit!")
			if caster in player_party and caster.max_hp > 0 and caster.current_hp * 10 < caster.max_hp:
				_c3_clutch_crit = true

		var phys_vrange = volatility.get_variance_range(caster) if volatility else Vector2(0.9, 1.1)
		damage = int(damage * MusicMechanics.skewed_roll(phys_vrange.x, phys_vrange.y, randf(), is_autobattle_enabled))  # #502 music damage skew
		damage = _apply_market_sense(caster, damage)
		damage = _apply_music_aggression_damage(caster, damage)
		damage = _apply_lens_execute_bonus(caster, target, damage)

		## NO elemental modifier here, deliberately — and the evidence is THIS FUNCTION, not a
		## comment elsewhere. Six abilities carry an element (lightning_dash, dark_slash,
		## cursed_strike, glitch_strike, permakill_strike, toxic_embrace) and this path consults it
		## nowhere: calculate_elemental_modifier 0, take_elemental_damage 0, and
		## _maybe_heal_from_damage receives an EMPTY element. The magic path is 1/2/6. A weapon
		## strike's element is flavour here by construction.
		## I added weather scaling on 2026-09-09 and reverted it the same day: it made weather the
		## ONLY mechanical consequence of an element on a weapon strike, so a storm boosted
		## lightning_dash while the target's lightning IMMUNITY stayed ignored. Making elements live
		## here is a coherent design change — resistance, absorb, weakness visuals and those six
		## abilities' balance move together — and it is struktured's call, not a gap to close.
		## Corroborated INDEPENDENTLY: HeadlessBattleResolver's magic arm applies
		## calculate_elemental_modifier and its physical arm does not. Two damage paths,
		## different authors, same position — so this is the engine's stance, not one file's.

		# Barrier absorbs the next hit.
		if target.has_status("barrier"):
			target.remove_status("barrier")
			battle_log_message.emit("[color=cyan]%s's Barrier absorbs the hit![/color]" % target.combatant_name)
			_announce_negated_hit(target, "BLOCK")
			_trigger_monster_counter(target, caster)
			continue

		# Physical reflect bounces the swing back.
		if target.has_status("reflect") or target.has_status("physical_reflect"):
			var reflected = caster.take_damage(damage, false)
			damage_dealt.emit(caster, reflected, false, "", 1.0)
			battle_log_message.emit("[color=magenta]%s's Reflect bounces %d damage to %s![/color]" % [target.combatant_name, reflected, caster.combatant_name])
			_trigger_monster_counter(target, caster)
			continue

		## Tick 427: optimization_itself adapts to repeated abilities.
		## Reduces damage if the target was hit by the same ability
		## last time, then updates the meta tracker. Applied before
		## take_damage so the adapted value is what lands.
		damage = _apply_counter_repeated_damage_mod(target, ability.get("id", ""), damage)
		damage = _apply_familiar_weight_bonus(caster, target, damage)

		## Tick 431: multi-hit ability support. abilities.json authors
		## `hits` on gold_scatter (3), recursive_strike (3),
		## repetitive_strike (3), temporal_strike (2), thread_slash (3)
		## with low damage_multiplier each — but pre-fix the field was
		## never read, so each multi-hit ability dealt one hit instead
		## of N. Run the damage step `hits` times when authored. Each
		## hit is independent (separate take_damage call → separate
		## absorb/death/permadeath checks), matching the "barrage of
		## smaller hits" design vs one big hit.
		damage = _consume_cover_mitigation(damage)
		var hits: int = max(1, int(ability.get("hits", 1)))
		var actual_damage: int = 0
		target.blow_share = _formation_share(caster, target, str(ability.get("target_type", "")) == "all_enemies")
		for hit_idx in range(hits):
			if not target.is_alive:
				break  # don't keep hitting after a kill
			var hit_damage: int = target.take_damage(damage, false)
			actual_damage += hit_damage
			damage_dealt.emit(target, hit_damage, is_crit, "", 1.0)
			_speak_to_the_blade(caster, target, hit_damage)

			## Tick 421: permadeath enforcement for physical ability path —
			## permakill_strike from the reaper lands here. Per-hit so a
			## single hit in a multi-hit volley can permakill.
			_maybe_apply_permadeath_on_kill(caster, target)

			## Tick 423: the_absence heals from physical damage. Magic
			## abilities and holy-element are intentionally NOT here (data
			## says: "Status effects, debuffs, and holy magic bypass this
			## absorption"). Element gate at the helper covers holy magic.
			_maybe_heal_from_damage(target, hit_damage, "")
		target.blow_share = 1.0

		# Warden's Key crescendo (msg 2481/2483): if Backstab or Mug landed against a target whose steal_response was already consumed, halve the Vault-Cracked debuff modifier — "the crack widens." Fires once per ability cast, not per internal hit, and only when damage actually landed. Engine 25% floor caps meaningful stacks (Steal 0.5 → Backstab 1 = 0.25 → floor); subsequent hits no-op silently.
		if actual_damage > 0:
			_maybe_deepen_warden_crack(caster, target, str(ability.get("id", "")))

		# Track first damage for one-shot detection
		if target in enemy_party:
			_record_first_damage()

		var crit_text = " [color=orange]CRITICAL![/color]" if is_crit else ""
		var hits_text = (" ×%d" % hits) if hits > 1 else ""
		var log_msg = "  → [color=%s]%s[/color] takes [color=yellow]%d[/color] damage!%s%s" % [AccessibilityPalette.penalty_bbcode(), target.combatant_name, actual_damage, hits_text, crit_text]
		battle_log_message.emit(log_msg)
		print("  → %s takes %d damage!" % [target.combatant_name, actual_damage])
		_drain_to_caster(caster, actual_damage, ability)

		# Apply status effect if ability has one — ONE owner, see _apply_ability_status
		_apply_ability_status(caster, target, ability)
		if target.is_alive:
			struck.append(target)

		_trigger_monster_counter(target, caster)

	# toxic_embrace is physical and authors speed_down here. Support was the only caller before.
	_apply_secondary_effect(caster, ability, struck)


## ⛔ SIXTEEN MONSTER ABILITIES AUTHORED A STAT-DOWN THAT REACHED A DEAD TOKEN. The six stat-down
## effects are handled in `_execute_support_ability`'s match, keyed on the effect NAME — so a SUPPORT
## ability authoring `speed_down` gets a real `add_debuff`, and a MAGIC or PHYSICAL one authoring the
## same string falls to `_apply_ability_status`, which wrote `add_status("speed_down")`: a token with
## ZERO `has_status` consumers anywhere in src/. 13 magic + 4 physical, every one monster-cast.
##
## Nothing is invented here. `oxidize` authors stat_modifier 0.6 for 4 turns and says "massively
## reducing defense"; `armor_break` authors 0.5 for 3 and says "shatters armor". The magnitude, the
## duration and the effect name were all already in the data, read with the SAME defaults the
## working path uses.
##
## ⚠️ THIS MIRRORS THE SUPPORT ARMS RATHER THAN OWNING THEM, DELIBERATELY: those arms are
## non-contiguous inside a 700-line match and folding them in is a separate change with its own
## risk. `test_a_stat_down_means_the_same_thing_on_both_paths` asserts the two agree, per CLAUDE.md's
## redundant-source rule — assert AGREEMENT, never model precedence.
##
## ⚠️ `magic_down` is NOT handled: it has no owner on EITHER path, so giving it one would be new
## behaviour with an invented debuff name rather than wiring. Declared, not fixed.
func _apply_stat_down(target: Combatant, effect: String, stat_modifier: float, duration: int) -> bool:
	match effect:
		"defense_down":
			target.add_debuff("Armor Break", "defense", stat_modifier, duration)
			battle_log_message.emit("[color=%s]%s's armor is broken![/color] (DEF -%d%% for %d turns)" % [AccessibilityPalette.penalty_bbcode(), target.combatant_name, int((1.0 - stat_modifier) * 100), duration])
		"magic_defense_down":
			target.add_debuff("Soul Sap", "magic_defense", stat_modifier, duration)
			battle_log_message.emit("[color=%s]%s's magic defense is sapped![/color] (M.DEF -%d%% for %d turns)" % [AccessibilityPalette.penalty_bbcode(), target.combatant_name, int((1.0 - stat_modifier) * 100), duration])
		"attack_down":
			target.add_debuff("Weaken", "attack", stat_modifier, duration)
			battle_log_message.emit("[color=%s]%s is weakened![/color] (ATK -%d%% for %d turns)" % [AccessibilityPalette.penalty_bbcode(), target.combatant_name, int((1.0 - stat_modifier) * 100), duration])
		"magic_down":
			target.add_debuff("Mind Fog", "magic", stat_modifier, duration)
			battle_log_message.emit("[color=%s]%s's mind fogs over![/color] (MAG -%d%% for %d turns)" % [AccessibilityPalette.penalty_bbcode(), target.combatant_name, int((1.0 - stat_modifier) * 100), duration])
		"speed_down":
			target.add_debuff("Slow", "speed", stat_modifier, duration)
			battle_log_message.emit("[color=%s]%s slows down![/color] (SPD -%d%% for %d turns)" % [AccessibilityPalette.penalty_bbcode(), target.combatant_name, int((1.0 - stat_modifier) * 100), duration])
		"all_stats_down":
			target.add_debuff("Despair (ATK)", "attack", stat_modifier, duration)
			target.add_debuff("Despair (DEF)", "defense", stat_modifier, duration)
			target.add_debuff("Despair (SPD)", "speed", stat_modifier, duration)
			target.add_debuff("Despair (MAG)", "magic", stat_modifier, duration)
			battle_log_message.emit("[color=%s]%s sinks into Despair![/color] (all stats -%d%% for %d turns)" % [AccessibilityPalette.penalty_bbcode(), target.combatant_name, int((1.0 - stat_modifier) * 100), duration])
		_:
			return false
	return true


## Strips every active buff and any positive STATUS from one target; returns how many it cleared.
## "Positive" is an inclusion list, not an exclusion, so a new debuff can never make dispel remove it.
## Delegates to Combatant.dispel — the grind needs the same behaviour and a twin here would drift.
func _dispel_target(target) -> int:
	return int(target.dispel()) if target.has_method("dispel") else 0


## The dispel plus its battle-log line — both routes say the same thing to the player.
func _dispel_target_and_log(target) -> int:
	var cleared: int = _dispel_target(target)
	if cleared > 0:
		battle_log_message.emit("[color=%s]%s's enhancements stripped away![/color] (%d cleared)" % [AccessibilityPalette.penalty_bbcode(), target.combatant_name, cleared])
	else:
		battle_log_message.emit("[color=gray]%s had nothing to dispel.[/color]" % target.combatant_name)
	return cleared


## ⛔ ONE OWNER FOR THE POST-DAMAGE STATUS APPLY. This block lived VERBATIM in BOTH
## _execute_physical_ability and _execute_magic_ability, so every rule it carries — the random_debuff
## 1.0 default, the freeze->stun and burn->burning aliases — had to be written twice to be true, and
## `doom` was written into neither.
func _apply_ability_status(caster: Combatant, target: Combatant, ability: Dictionary) -> void:
	## ⛔ THE DEAD ARE NOT AFFLICTED. This apply runs AFTER the damage, so a killing blow also poisoned,
	## blinded or stunned the corpse and the log announced it — and revival exists, so the ally came
	## back still carrying it with the duration untouched by the turns they spent dead. The GRIND has
	## refused this since it was written; live never had the check, and collapsing the two copies of
	## this block carried the omission across faithfully. Parity closed toward the engine that was right.
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return
	var effect = ability.get("effect", "")
	# Tick 354: special-case "random_debuff" — pre-fix add_status
	# ("random_debuff") wrote a literal "random_debuff" string into
	# status_effects, an inert sentinel no downstream consumer
	# recognizes. corrupting_touch / data_corruption JSON descriptions
	# present the debuff as the headline behavior, but omitted
	# effect_chance — which defaulted to 0.0, so the apply never
	# fired even if random_debuff were a real status. Default the
	# chance to 1.0 for random_debuff specifically; other abilities
	# keep their 0.0 default to preserve "you must opt in explicitly"
	# semantics for status_effect.
	var effect_chance: float
	if effect == "random_debuff":
		effect_chance = float(ability.get("effect_chance", 1.0))
	else:
		effect_chance = float(ability.get("effect_chance", 0.0))
	if effect == "" or effect_chance <= 0.0:
		return
	## ⛔ status_resistance HAD ONE READER AND THE PLAYER COULD NOT REACH IT. Tick 461 wired
	## resist_ring into _apply_equipment_on_hit_status, which reads the ATTACKER's equipment for the
	## proc chance — and monsters carry none, so the ring only ever resisted the party's own two
	## daggers. Every status a player actually suffers (65 monster abilities author an effect on the
	## physical/magic routes) arrives here instead. Same formula as that site so there is ONE.
	var resist: float = _sum_equipment_special_effect(target, "status_resistance")
	var effective_chance: float = resisted_status_chance(effect_chance, resist)
	if effective_chance <= 0.0 or randf() >= effective_chance:
		return
	_effect_landed += 1
	var status_to_add: String = effect
	if effect == "random_debuff":
		status_to_add = RANDOM_DEBUFF_POOL[randi() % RANDOM_DEBUFF_POOL.size()]
	var log_effect: String = status_to_add
	## The writer reads the same table the readers (rules, cues) do, so a new alias cannot land under its raw name.
	status_to_add = Combatant.resolve_status_alias(status_to_add)
	## erase/dispel is an ACTION, not a status token; a magic-typed ability never reaches the support arm that holds it.
	if status_to_add == "erase" or status_to_add == "dispel":
		_dispel_target_and_log(target)
		return
	## doom is a COUNTER, not a status — see _inflict_doom.
	if status_to_add == "doom":
		_inflict_doom(target, int(ability.get("countdown", 3)))
		return
	var duration: int = int(ability.get("duration", 3))
	## A stat-down is a DEBUFF, not a status token — see _apply_stat_down.
	var stat_modifier: float = float(ability.get("stat_modifier", ability.get("modifier", 1.0)))
	if _apply_stat_down(target, status_to_add, stat_modifier, duration):
		return
	target.add_status(status_to_add, duration)
	battle_log_message.emit("%s inflicted %s!" % [caster.combatant_name, StatusNames.display(log_effect)])


## ⛔ THE ONE PLACE doom IS SET, AND UNTIL NOW NOTHING COULD REACH IT. Combatant.doom_counter ticks
## down and KOs at zero (Combatant:901), BattleScene paints the "☠ N" badge, cleanse clears it, the
## save carries it and the grind mirrors the cure — six live consumers of a producer that sat in
## _execute_support_ability while all three abilities authoring `effect: "doom"` are magic or
## physical. The damage path added an inert STATUS named doom instead: no tick, no badge, no KO.
## (Spelling the old call literally here would trip test_status_icons_cover_applied_statuses, whose
## sweep reads source text and cannot tell a comment from a call site — its documented limit.)
func _inflict_doom(target: Combatant, countdown: int) -> void:
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return
	target.doom_counter = countdown
	battle_log_message.emit("[color=purple]☠ %s is doomed![/color] (%d turns to KO)" % [target.combatant_name, countdown])


## ⛔ A LETHAL TIMER THAT SAID NOTHING WHILE IT RAN. Doom deals no damage, so it fires neither
## status_tick_damage nor hp_changed — the ☠ badge was the only feedback a player got, and the kill
## reached them as a bare print() on stdout. Every other way to die in this engine narrates itself.
func _on_doom_ticked(turns_left: int, combatant: Combatant) -> void:
	if combatant == null or not is_instance_valid(combatant):
		return
	if turns_left <= 0:
		battle_log_message.emit("[color=purple]☠ %s's time runs out.[/color]" % combatant.combatant_name)
		return
	battle_log_message.emit("[color=purple]☠ %s — %d turn%s left.[/color]" % [
		combatant.combatant_name, turns_left, "" if turns_left == 1 else "s"])


## Strongest matching element_boost buff, or 0.0. MAX not product — buffs already clamp elsewhere.
func _element_buff_bonus(c: Combatant, element: String) -> float:
	if c == null or not is_instance_valid(c) or element == "" or not ("active_buffs" in c):
		return 0.0
	var best: float = 0.0
	for b in c.active_buffs:
		if b is Dictionary and str(b.get("stat", "")) == element + "_damage":
			best = maxf(best, float(b.get("modifier", 0.0)))
	return best


## The caster heals drain_pct% of what the hit dealt; magic and physical both drain through here (Dark Slash is physical).
## heal() returns what LANDED (clamped at max_hp, halved by curse, zero on a dead caster), so the popup and log say that.
func _drain_to_caster(caster: Combatant, actual_damage: int, ability: Dictionary) -> void:
	var drain_pct := float(ability.get("drain_percentage", 0))
	if drain_pct <= 0.0 or actual_damage <= 0 or caster == null:
		return
	var drained: int = caster.heal(int(actual_damage * drain_pct / 100.0))
	if drained > 0:
		healing_done.emit(caster, drained)
		var drain_log = "  → [color=white]%s[/color] drains [color=%s]%d[/color] HP!" % [caster.combatant_name, AccessibilityPalette.bonus_bbcode(), drained]
		battle_log_message.emit(drain_log)
		print("  → %s drains %d HP!" % [caster.combatant_name, drained])


## A spell's power before its multiplier: the caster's magic, except Complement, which turns the target's own defense on it.
## Player Knowledge reads its target's habits: this much more per use of the target's favourite ability this battle.
const KNOWLEDGE_PER_USE := 0.1
## Uses past this add nothing: Player Knowledge tops out at double.
const KNOWLEDGE_CAP_USES := 10


static func _magic_base(caster, target, ability: Dictionary, target_uses: Dictionary = {}) -> float:
	match str(ability.get("scales_with", "")):
		"target_defense":
			if target != null:
				return float(target.get_buffed_stat("defense", target.defense))
		"most_used_ability":
			return float(caster.get_buffed_stat("magic", caster.magic)) * knowledge_multiplier(target_uses)
	return float(caster.get_buffed_stat("magic", caster.magic))


## 1.0 plus KNOWLEDGE_PER_USE for each use of the most-used ability in `uses` (id -> count), capped.
static func knowledge_multiplier(uses: Dictionary) -> float:
	var top := 0
	for n in uses.values():
		top = maxi(top, int(n))
	return 1.0 + KNOWLEDGE_PER_USE * mini(top, KNOWLEDGE_CAP_USES)


## Counts one party cast in `book` (caster -> {ability id -> uses}); both engines keep one per battle.
static func note_ability_use(book: Dictionary, caster, ability_id: String) -> void:
	var mine: Dictionary = book.get(caster, {})
	mine[ability_id] = int(mine.get(ability_id, 0)) + 1
	book[caster] = mine


## The MP a drain takes from `target`: the authored amount, never more than the target holds (both engines call this).
static func mp_drained_from(target, authored: int) -> int:
	if authored <= 0 or target == null:
		return 0
	return clampi(authored, 0, maxi(0, int(target.current_mp)))


func _execute_magic_ability(caster: Combatant, ability: Dictionary, targets: Array) -> void:
	# Pacify silences offensive magic too.
	if caster.has_status("pacify"):
		battle_log_message.emit("[color=cyan]%s is pacified — the spell fizzles![/color]" % caster.combatant_name)
		return

	var multiplier = ability.get("damage_multiplier", 1.0)
	var element = ability.get("element", "")

	## Tick 458: equipment.json special_effects.<element>_damage_bonus
	## family. fire_damage_bonus is authored on flame_sword (1.5);
	## ice/lightning/dark/holy were authored on themed gear but no
	## code path read the fields. Now the caster's three equipment
	## slots get scanned for the matching <element>_damage_bonus and
	## the resulting multiplier bakes into damage_multiplier ABOVE
	## the per-target loop so all targets benefit. Generic key
	## construction (element + "_damage_bonus") reuses the helper
	## from tick 457 without per-element wiring. Skipped when the
	## ability is element-less (matches "no fire scroll, no fire
	## bonus" intent).
	if element != "":
		multiplier *= _element_damage_bonus(caster, element)
		## Buff-side twin of the gear bonus — element_boost, from a support ability.
		var elem_buff: float = _element_buff_bonus(caster, element)
		if elem_buff > 0.0:
			multiplier *= elem_buff

	## msg 2787 Voltharion gimmick: consume _next_attack_multiplier on the magic path (mirror of the physical path around line 3877). Storm Gathering authors next_attack_multiplier=1.8 and Voltharion's kit is 4/5 magic — without this the telegraph never lands. Consume BEFORE the target loop so all AoE targets get the boosted multiplier once, meta clears once. Distinct log line so player sees the unleash and can correlate to the earlier gather.
	var mag_nam: float = float(caster.get_meta("_next_attack_multiplier", 0.0)) if caster != null else 0.0
	if mag_nam > 0.0:
		multiplier *= mag_nam
		caster.set_meta("_next_attack_multiplier", 0.0)
		battle_log_message.emit("[color=yellow]⚡⚡⚡ %s unleashes the gathered storm![/color] (×%.1f)" % [caster.combatant_name, mag_nam])

	## Tick 432: track total damage dealt this cast so
	## damage_to_self_pct (stack_overflow's caster recoil) can apply
	## proportional self-damage after the loop. Pre-fix the field was
	## authored but no code read it — stack_overflow dealt 3.0x to
	## all enemies for free, defeating the "catastrophic damage" /
	## "20% recoil" tradeoff design.
	var total_dealt_for_recoil: int = 0
	var sig_braced := false
	var sig_detonated := false
	var struck: Array = []

	for target in targets:
		if not target or not is_instance_valid(target) or not target.is_alive:
			continue
		var was_branded: bool = target.has_status(Combatant.EMBER_BRAND)
		sig_braced = sig_braced or target.is_defending

		# Invisible makes target untargetable; magic_block cancels the spell.
		if target.has_status("invisible"):
			battle_log_message.emit("[color=gray]%s is invisible — the spell finds nothing![/color]" % target.combatant_name)
			continue
		## Tick 422: phase_out also misses spells. null_entity's
		## phase_out_description says "all actions targeting it this
		## turn fail" — meaning physical AND magical. Wired here
		## symmetric to _target_dodges_physical.
		if _monster_phase_out_check(target):
			battle_log_message.emit("[color=cyan]%s phases out — %s's spell finds nothing![/color]" % [target.combatant_name, caster.combatant_name])
			continue
		if target.has_status("magic_block"):
			target.remove_status("magic_block")
			battle_log_message.emit("[color=cyan]%s's Magic Block cancels the spell![/color]" % target.combatant_name)
			_announce_negated_hit(target, "BLOCK")
			_trigger_monster_counter(target, caster)
			continue

		var damage = int(_magic_base(caster, target, ability, _ability_uses.get(target, {})) * multiplier * DamageRules.spread_factor(targets.size(), caster in enemy_party))
		var mag_vrange = volatility.get_variance_range(caster) if volatility else Vector2(0.9, 1.1)
		damage = int(damage * randf_range(mag_vrange.x, mag_vrange.y))
		## Tick 437: damage_variance amplifies the magic-damage roll
		## randomness. type_error authors 2.0 — "causes random damage"
		## per its description, so the roll spans [0, 2x] instead of
		## the default ~[0.9, 1.1]. Pre-fix the field was authored
		## and described but no code read it; type_error rolled at
		## the normal narrow variance like every other magic spell.
		var dmg_variance: float = float(ability.get("damage_variance", 0.0))
		if dmg_variance > 0.0:
			damage = int(damage * randf_range(0.0, dmg_variance))
		damage = _apply_market_sense(caster, damage)
		damage = _apply_music_aggression_damage(caster, damage)
		damage = _apply_lens_execute_bonus(caster, target, damage)

		# Apply terrain + weather modifiers for elemental damage
		var terrain_mod = 1.0
		## Hoisted from the line below so the battle-log caption can name it; the product is unchanged.
		var weather_mod := 1.0
		if element:
			terrain_mod = get_terrain_damage_modifier(element)
			weather_mod = get_weather_damage_modifier(element)
			damage = int(damage * terrain_mod * weather_mod)

		# Barrier nullifies the next hit (magic counts).
		if target.has_status("barrier"):
			target.remove_status("barrier")
			battle_log_message.emit("[color=cyan]%s's Barrier absorbs the spell![/color]" % target.combatant_name)
			_announce_negated_hit(target, "BLOCK")
			_trigger_monster_counter(target, caster)
			continue

		# Prismatic reflect bounces magic back at the caster.
		if target.has_status("prismatic_reflect"):
			var reflected = caster.take_damage(damage, true)
			damage_dealt.emit(caster, reflected, false, element, 1.0)
			battle_log_message.emit("[color=magenta]%s's Prismatic Reflect bounces %d magic damage to %s![/color]" % [target.combatant_name, reflected, caster.combatant_name])
			_trigger_monster_counter(target, caster)
			continue

		## Tick 427: optimization_itself adapts to repeated magic too.
		damage = _apply_counter_repeated_damage_mod(target, ability.get("id", ""), damage)

		## Tick 434: ignores_defense doubles damage as a rough
		## compensation for take_damage's defense formula. phantom_byte
		## authors this — "ghosts through armor". A true-damage path
		## would bypass the formula entirely, but doubling produces
		## the same effective +damage boost without restructuring the
		## take_damage call. ignores_resistance suppresses the
		## elemental_mod reduction (resistance and immunity both clamp
		## up to 1.0; weakness 1.5x stays). exploit_weakness +
		## fourth_wall_break author it.
		var ignores_defense: bool = bool(ability.get("ignores_defense", false))
		var ignores_resistance: bool = bool(ability.get("ignores_resistance", false))
		if ignores_defense:
			damage *= 2

		damage = _consume_cover_mitigation(damage)
		var actual_damage = 0
		var elemental_mod = target.calculate_elemental_modifier(element) if element != "" else 1.0
		if ignores_resistance and elemental_mod < 1.0:
			elemental_mod = 1.0
		## `hits` on a spell (temporal_strike: 2) was read only by the physical executor, so it landed once
		## live while the grind looped it; struktured 2026-10-06: wire it. Each hit is its own take, popup
		## and death check, as on the physical path; the total feeds drain, recoil and the log below.
		var hits: int = max(1, int(ability.get("hits", 1)))
		target.blow_share = _formation_share(caster, target, str(ability.get("target_type", "")) == "all_enemies")
		for hit_idx in range(hits):
			if not target.is_alive:
				break
			var hit_damage: int = 0
			if element:
				if ignores_resistance:
					# Skip the elemental damage path so 0.5x resistance and
					# 0.0x immunity don't get re-applied inside take_elemental_damage.
					hit_damage = target.take_damage(damage, true)
				else:
					hit_damage = target.take_elemental_damage(damage, element)
			else:
				hit_damage = target.take_damage(damage, true)
			actual_damage += hit_damage
			damage_dealt.emit(target, hit_damage, false, element, elemental_mod)
		target.blow_share = 1.0
		if ignores_defense or ignores_resistance:
			battle_log_message.emit("[color=magenta]✦ %s pierces through %s's defenses![/color]" % [caster.combatant_name, target.combatant_name])

		## Tick 432: accumulate for damage_to_self_pct recoil.
		total_dealt_for_recoil += actual_damage

		## Tick 435: drain_mp restores caster MP per damaging hit.
		## data_drain (drain_mp=20) and memory_drain (drain_mp=15)
		## advertise MP siphon but pre-fix the field was authored and
		## never read — caster paid 15-16 MP to cast and got nothing
		## back. Applied per-target so memory_drain (all_enemies)
		## stacks the restore across the hit count, matching the
		## "drains memories and MP from all enemies" description.
		var drain_mp_amount: int = mp_drained_from(target, int(ability.get("drain_mp", 0)))
		if drain_mp_amount > 0 and actual_damage > 0 and caster != null and caster.is_alive:
			target.current_mp -= drain_mp_amount
			mp_drained.emit(target, drain_mp_amount)
			var restored: int = caster.restore_mp(drain_mp_amount)
			if restored > 0:
				mp_restored.emit(caster, restored)
			battle_log_message.emit("[color=cyan]%s drains %d MP from %s![/color]" % [caster.combatant_name, drain_mp_amount, target.combatant_name])

		## Tick 421: permadeath enforcement for magic ability path —
		## soul_reap / final_death from the reaper land here.
		_maybe_apply_permadeath_on_kill(caster, target)

		## No _maybe_heal_from_damage here: the_absence heals from PHYSICAL damage only, so a spell bypasses it (struktured 2026-11-28).

		## Tick 429: learns_from adaptive resistance. Increments the
		## per-element counter for the target and adds a resistance
		## once the threshold is met.
		_maybe_apply_elemental_adaptation(target, element)

		# Track first damage for one-shot detection
		if target in enemy_party:
			_record_first_damage()

		var elem_text = element if element else "magic"
		## The hit is terrain x weather, so a caption naming terrain alone reported half of a
		## rain-in-a-cave reduction and nothing at all for a storm's +25% on plains.
		var env_mod: float = terrain_mod * weather_mod
		var env_label := "terrain"
		if not is_equal_approx(terrain_mod, 1.0) and not is_equal_approx(weather_mod, 1.0):
			env_label = "terrain/weather"
		elif is_equal_approx(terrain_mod, 1.0):
			env_label = "weather"
		var terrain_text = ""
		if env_mod > 1.0:
			terrain_text = " [color=%s](%s +%d%%)[/color]" % [AccessibilityPalette.bonus_bbcode(), env_label, int(round((env_mod - 1.0) * 100.0))]
		elif env_mod < 1.0:
			terrain_text = " [color=gray](%s -%d%%)[/color]" % [env_label, int(round((1.0 - env_mod) * 100.0))]
		var log_msg = "  → [color=%s]%s[/color] takes [color=cyan]%d[/color] %s damage!%s" % [AccessibilityPalette.penalty_bbcode(), target.combatant_name, actual_damage, elem_text, terrain_text]
		battle_log_message.emit(log_msg)
		print("  → %s takes %d %s damage! (terrain %.2fx weather %.2fx)" % [target.combatant_name, actual_damage, elem_text, terrain_mod, weather_mod])

		_drain_to_caster(caster, actual_damage, ability)

		# Apply status effect if ability has one — ONE owner, see _apply_ability_status
		sig_detonated = sig_detonated or (was_branded and not target.has_status(Combatant.EMBER_BRAND))
		_apply_ability_status(caster, target, ability)
		if target.is_alive:
			struck.append(target)

		_trigger_monster_counter(target, caster)

	## subset_drain's magic_down: a spell's secondary lands on the targets it reached, as a physical strike's does.
	_apply_secondary_effect(caster, ability, struck)
	_say_signature_cast(caster, ability, sig_braced, sig_detonated)

	## Tick 432: damage_to_self_pct caster recoil. Applied AFTER the
	## per-target loop so the caster takes proportional damage to the
	## total dealt across all targets. stack_overflow authors 0.2
	## (20% of total dealt → self). Skips when caster is dead from
	## another effect this cast or no damage was dealt.
	var dmg_to_self_pct: float = float(ability.get("damage_to_self_pct", 0.0))
	if dmg_to_self_pct > 0.0 and total_dealt_for_recoil > 0 and caster != null and is_instance_valid(caster) and caster.is_alive:
		var recoil: int = max(1, int(round(total_dealt_for_recoil * dmg_to_self_pct)))
		## The popup and the log say what landed, not the pre-defense recoil (same fix as the group paths).
		var recoil_landed: int = caster.take_damage(recoil, true)
		damage_dealt.emit(caster, recoil_landed, false, "", 1.0)
		battle_log_message.emit("[color=magenta]%s takes %d recoil from the overflow![/color]" % [caster.combatant_name, recoil_landed])

	## Tick 456: summon ability lingering eidolon. abilities.json
	## authors summon_duration on summon_ifrit/shiva/ramuh/bahamut
	## and the rat king's royal_summon — pre-tick the field was
	## decoration, the eidolon hit once and vanished. Stamp a
	## _summon_followup meta on the caster so _start_new_round
	## fires a reduced follow-up hit. summon_boost passive's
	## meta_effects.summon_duration_bonus extends remaining_turns
	## at setup so the bonus applies to THIS cast (not "next
	## summon"). Also gated on type=="summon" so non-summon
	## elemental hits don't accidentally linger.
	var summon_duration: int = int(ability.get("summon_duration", 0))
	if summon_duration > 0 and str(ability.get("type", "")) == "summon" and caster != null and caster.is_alive:
		var bonus_turns: int = int(caster._get_passive_meta_effect_sum("summon_duration_bonus"))
		var followup: Dictionary = {
			"element": element,
			"multiplier": float(ability.get("damage_multiplier", 1.0)) * 0.5,
			"remaining_turns": summon_duration + bonus_turns,
		}
		caster.set_meta("_summon_followup", followup)


## Critical hit system
## Physical attacks can crit, magic does NOT crit by default

## An ability's damage weight for "pick the strongest" comparisons. `power` is a legacy key 0 of 288 abilities author, so reading it alone made every such comparison constant; damage_multiplier is the field the data and the execution path both use.
func _ability_power(ability: Dictionary) -> float:
	## ⛔ INVERTED — nothing authors `power` (0 of 289 in abilities.json, 0 in JobSystem's
	## hardcoded table); `damage_multiplier` carries all 161. The fallback is the only live read.
	## PRIOR ART: estimate_ability_breakdown below already found this (its comment records 0 of
	## 288) and fixed ITS site only — preferring `power` made every preview assume 1.0x.
	## ⚠️ DO NOT UNIFY THE SITES BY COPYING THAT EXPRESSION: it treats the keys as different
	## UNITS, dividing `power` by 10 where these three read them interchangeably. Precedence and
	## scale are separate questions here. See test_the_primary_read_is_the_authored_key.
	return float(ability.get("power", ability.get("damage_multiplier", 0.0)))


func estimate_attack_damage(attacker: Combatant, target: Combatant) -> int:
	"""Estimate basic attack damage (no variance, no crit) for UI preview"""
	return int(estimate_attack_breakdown(attacker, target)["damage"])


## The same estimate, plus the arithmetic that produced it. Formula Sight (the Scriptweaver's
## `show_formulas` meta_effect) prints `formula`, so the number on the row and the working under it
## are the same computation — never a second copy of the maths that can drift from it.
func estimate_attack_breakdown(attacker: Combatant, target: Combatant) -> Dictionary:
	var atk = attacker.get_buffed_stat("attack", attacker.attack)
	## Final Word multiplies the swing, then take_damage runs amount²/(amount+DEF).
	## Scaling after that division is a different integer, and [KILL] follows the quote.
	var incoming: int = atk
	var lens: float = lens_execute_multiplier(attacker, target)
	if not is_equal_approx(lens, 1.0):
		incoming = int(incoming * lens)
	var def_val = target.get_buffed_stat("defense", target.defense)
	var raw = int((incoming * incoming) / float(max(1, incoming + def_val)))
	var dmg: int = max(1, raw)
	var formula: String = "ATK %d² ÷ (ATK %d + DEF %d) = %d" % [atk, atk, def_val, dmg]
	if not is_equal_approx(lens, 1.0):
		formula = "ATK %d ×execute %.2f = %d; %d² ÷ (%d + DEF %d) = %d" % [atk, lens, incoming, incoming, incoming, def_val, dmg]
	## The number is take_damage's own; the formula above is its defense step, the suffix the rest.
	var landed: int = target.damage_preview(incoming, false)
	formula += _target_side_clause(target, dmg, landed)
	## A multi-strike attack (the Rogue) previews the sum of its strikes, each meeting its share of the defence as it lands.
	var strikes: Array = attacker.basic_attack_strikes()
	if strikes.size() > 1:
		var total: int = 0
		var parts: PackedStringArray = []
		var scale_sum: float = 0.0
		for st in strikes:
			scale_sum += float(st["scale"])
		for st in strikes:
			var each: int = target.damage_preview(int(incoming * float(st["scale"])), false, float(st["scale"]) / scale_sum)
			total += each
			parts.append(str(each))
		return {"damage": total, "formula": formula + "; %d strikes ×%s = %s = %d, then ×variance ×crit each" % [strikes.size(), str(strikes[0]["scale"]), " + ".join(parts), total]}
	return {"damage": landed, "formula": formula + ", then ×variance ×crit"}


## Names the target-side factors damage_preview applied after defense, for Formula Sight.
func _target_side_clause(target: Combatant, after_defense: int, landed: int) -> String:
	if landed == after_defense:
		return ""
	var tags: PackedStringArray = []
	if target.get_incoming_damage_multiplier() != 1.0:
		tags.append("vulnerable")
	if target.is_defending:
		tags.append("defending ×0.5")
	if target.has_status("exposed"):
		tags.append("exposed ×1.5")
	if not is_equal_approx(float(GameState.game_constants.get("damage_multiplier", 1.0)), 1.0):
		tags.append("damage dial")
	return "; %s = %d" % [", ".join(tags), landed]


func estimate_ability_damage(attacker: Combatant, target: Combatant, ability: Dictionary) -> int:
	"""Estimate ability damage for UI preview"""
	return int(estimate_ability_breakdown(attacker, target, ability)["damage"])


## The ability estimate and its working, for Formula Sight. Same single computation as the preview.
func estimate_ability_breakdown(attacker: Combatant, target: Combatant, ability: Dictionary) -> Dictionary:
	# `power` is a legacy key NO ability authors (0 of 288); damage_multiplier is, and it is what execution reads — preferring power made every preview assume 1.0x, understating a 5.0x ability by 5x and suppressing its [KILL] tag.
	var power = float(ability.get("damage_multiplier", float(ability.get("power", 10)) / 10.0)) * 10.0
	var ability_type := str(ability.get("type", "physical"))
	# Eidolon summons execute through _execute_magic_ability; ally spawns carry summon_id and are not this hit.
	var is_eidolon := ability_type == "summon" and str(ability.get("summon_id", "")) == "" and float(ability.get("damage_multiplier", 0.0)) > 0.0
	var is_magical := ability_type == "magic" or is_eidolon

	var stat_val: int
	var stat_name: String
	if is_magical:
		stat_val = int(_magic_base(attacker, target, ability, _ability_uses.get(target, {})))
		stat_name = {"target_defense": "TARGET DEF", "most_used_ability": "MAG x HABIT"}.get(str(ability.get("scales_with", "")), "MAG")
	else:
		## The executor's own base: the scales_with stat, fear, missing HP. `stat_val` is then its amount at x1.0.
		stat_val = _physical_ability_amount(attacker, ability.merged({"damage_multiplier": 1.0}, true))
		stat_name = str(ability.get("scales_with", "attack")).to_upper().replace("_", " ")
		if stat_name == "ATTACK":
			stat_name = "ATK"

	## Same pre-defense scale _execute_magic_ability bakes from <element>_damage_bonus and the element_boost buff. The "~N dmg" row quoted the unarmed hit while a Flame Sword's Fire landed at 1.5×.
	var gear_mult := 1.0
	var buff_mult := 1.0
	if is_magical:
		var gear_element := str(ability.get("element", ""))
		if gear_element != "":
			gear_mult = _element_damage_bonus(attacker, gear_element)
			var elem_buff := _element_buff_bonus(attacker, gear_element)
			if elem_buff > 0.0:
				buff_mult = elem_buff
	## Ability, then gear, then the element buff — the same order _execute_magic_ability multiplies, so the preview truncates where the hit does.
	var multiplier: float = power / 10.0
	if gear_mult > 0.0:
		multiplier *= gear_mult
	if buff_mult > 0.0:
		multiplier *= buff_mult
	var raw = int(stat_val * multiplier)
	var scale_clause := ""
	if not is_equal_approx(gear_mult, 1.0):
		scale_clause += " ×gear %.2f" % gear_mult
	if not is_equal_approx(buff_mult, 1.0):
		scale_clause += " ×elem %.2f" % buff_mult
	## Pre-defense amount. Cast order is lens, terrain/weather, affinity, then take_damage.
	var incoming: int = raw
	var formula: String = "%s %d ×%.1f%s = %d" % [stat_name, stat_val, power / 10.0, scale_clause, raw]

	## Lens multiplies before defense on every executor, and it fires exactly when [KILL] is being read.
	var lens_mod: float = lens_execute_multiplier(attacker, target)
	if not is_equal_approx(lens_mod, 1.0):
		incoming = int(incoming * lens_mod)
		formula += " ×execute %.2f = %d" % [lens_mod, incoming]

	## Magic-only. Terrain/weather, then affinity, both before defense — take_elemental_damage multiplies, then take_damage. A physical strike reads no element.
	var element_val = ability.get("element")
	if is_magical and element_val != null and str(element_val) != "":
		var el: String = str(element_val)
		var env_mod: float = get_terrain_damage_modifier(el) * get_weather_damage_modifier(el)
		if not is_equal_approx(env_mod, 1.0):
			incoming = int(incoming * env_mod)
			formula += " ×terrain/weather %.2f = %d" % [env_mod, incoming]
		var elem_mod: float = target.calculate_elemental_modifier(el)
		incoming = int(incoming * elem_mod)
		formula += " ×%s %.2f = %d" % [el, elem_mod, incoming]
		if elem_mod <= 0.0:
			return {"damage": 0, "formula": formula + " (immune)"}

	var def_val = target.get_buffed_stat("magic_defense", target.magic_defense) if is_magical \
		else target.get_buffed_stat("defense", target.defense)
	var def_name: String = "MDEF" if is_magical else "DEF"
	var mitigated = int((incoming * incoming) / float(max(1, incoming + def_val)))
	formula += "; %d² ÷ (%d + %s %d) = %d" % [incoming, incoming, def_name, def_val, mitigated]
	var landed: int = target.damage_preview(incoming, is_magical)
	formula += _target_side_clause(target, max(1, mitigated), landed)
	## Both executors read `hits` (magic since 2026-10-06): one take_damage per hit, same amount each.
	var hits: int = max(1, int(ability.get("hits", 1)))
	if hits > 1:
		formula += " ×%d hits = %d" % [hits, landed * hits]
	return {"damage": landed * hits, "formula": formula}


func _calculate_crit_chance(attacker: Combatant, beat_bonus: float = 0.0) -> float:
	"""Calculate critical hit chance based on speed and equipment"""
	## Tick 381: shadow_step status → guaranteed crit. Return 1.0 up
	## front and skip the rest of the calc. The swing does not remove the
	## status; a hit on the bearer does, and the duration tick does once
	## the one-tick grace has been spent (duration 1, one round of swings).
	if attacker != null and is_instance_valid(attacker) and attacker.has_status("shadow_step"):
		return 1.0

	# Base crit chance is 5%
	var base_crit = 0.05

	# Speed adds to crit chance: each point of speed is +1% in the shipped mode (DamageRules.crit_mode), on a 5% base, capped at 50%.
	var speed_bonus = DamageRules.speed_crit_bonus(float(attacker.speed), _archetype_level(attacker))

	## Tick 375: read PassiveSystem's accumulated crit_chance mod
	## instead of hardcoding a check for the "critical_strike" passive.
	## Pre-fix the code granted +0.10 when critical_strike was equipped,
	## but data/passives.json authored crit_chance=0.25 — a 15-point
	## code/data divergence that silently nerfed the passive (and
	## ignored any future passive adding crit_chance entirely). Now
	## reads the accumulated mod, so a passive bundle with mixed crit
	## stat_mods stacks correctly.
	var passive_bonus: float = 0.0
	var tree: SceneTree = get_tree() if has_method("get_tree") else null
	var ps: Node = tree.root.get_node_or_null("PassiveSystem") if tree else null
	if ps != null and ps.has_method("get_passive_mods"):
		var mods: Dictionary = ps.get_passive_mods(attacker)
		passive_bonus = clampf(float(mods.get("crit_chance", 0.0)), 0.0, 0.50)

	## Tick 457: equipment special_effects.critical_bonus —
	## equipment.json authors this on assassin_blade, lucky_charm,
	## and similar gear ("+15% crit chance" copy implied by the
	## kit). Pre-tick the field was decoration — _calculate_crit_
	## chance held a stubbed `equip_bonus = 0.0` with a "could add
	## this later" comment. The helper sums across weapon + armor +
	## accessory slots so a build that stacks two crit-bonus items
	## scales naturally (max-clamped at 0.50 to dodge a one-shot
	## crit chain).
	var equip_bonus: float = _sum_equipment_special_effect(attacker, "critical_bonus")
	equip_bonus = clampf(equip_bonus, 0.0, 0.50)

	# Check for active crit_rate buffs (e.g. the jailbreak BACKFIRE
	# "enrage_briefly" consequence stacks a "crit_rate" buff so Mordaine's
	# next turn genuinely hits harder — see _on_boss_jailbreak_succeeded).
	# get_buffed_stat only multiplies attack/magic/defense/speed, so the
	# crit calc must read crit_rate buffs itself or the punishment is a
	# silent no-op. A modifier of 1.5 contributes +0.5 (additive), which
	# the 0.50 cap below pins to a 50% crit spike for the enraged turn.
	var crit_buff = 0.0
	if "active_buffs" in attacker:
		for b in attacker.active_buffs:
			if str(b.get("stat", "")) == "crit_rate":
				crit_buff += (float(b.get("modifier", 1.0)) - 1.0)

	# Cap at 50% crit chance
	## #502: the battle music's mood shifts everyone's crit chance (negative on mellow tracks), floored at 0.
	var music_shift: float = MusicRhythm.music_crit_total(MusicMechanics.crit_shift(is_autobattle_enabled), beat_bonus)  # beat-timed bonus, capped
	return maxf(0.0, min(base_crit + speed_bonus + passive_bonus + equip_bonus + crit_buff + music_shift, DamageRules.crit_cap()))


# ---- #502 music-driven mechanics (numbers in data/music_mechanics.json, rules in MusicMechanics.gd) ----

## Lean an enemy's own AI pick by the battle music: intense turns a Default/support turn into an attack,
## mellow turns a plain attack into a Default. Never invents abilities; a non-enemy is left alone.
func _apply_music_aggro(combatant: Combatant, action: Dictionary, alive_enemies: Array, quiet: bool = false) -> Dictionary:
	if action.is_empty() or combatant == null or not (combatant in enemy_party):
		return action
	var kind: String = ""
	var target_type: String = ""
	if str(action.get("type", "")) == "ability":
		var row: Dictionary = JobSystem.get_ability(str(action.get("ability_id", "")))
		kind = str(row.get("type", ""))
		target_type = str(row.get("target_type", ""))
	var is_boss: bool = bool(combatant.get_meta("is_boss", false))
	## Aggression re-weights offense vs defense first; the intensity lean below is unchanged.
	## Roll only when the music actually leans, so an off or neutral bed never shifts the battle's random sequence.
	var lean: String = ""
	if MusicMechanics.aggression(is_autobattle_enabled) != 0.0:
		lean = MusicMechanics.aggression_swap(str(action.get("type", "")), kind, target_type, is_boss, randf(), is_autobattle_enabled)
	if lean == "":
		lean = MusicMechanics.aggro_lean(str(action.get("type", "")), kind, is_boss, randf(), is_autobattle_enabled)
	if lean == "attack":
		var foes: Array = alive_enemies.filter(func(e): return e != null and is_instance_valid(e) and e.is_alive)
		if foes.is_empty():
			return action
		if not quiet:
			battle_log_message.emit("[color=#ff9a6b]The music riles %s up: it attacks![/color]" % combatant.combatant_name)
		return _lock_action_to_taunter(combatant, {"type": "attack", "combatant": combatant, "target": _choose_target(combatant, foes, {}), "speed": _compute_action_speed(combatant, "attack"), "music_lean": "attack"}, foes)
	if lean == "defer":
		if not quiet:
			battle_log_message.emit("[color=#8fc7ff]The music calms %s: it holds back.[/color]" % combatant.combatant_name)
		return {"type": "defer", "combatant": combatant, "speed": _compute_action_speed(combatant, "defer"), "music_lean": "defer"}
	return action


## Music aggression scales an ENEMY's outgoing damage (party untouched). 1.0 when off or neutral.
func _apply_music_aggression_damage(attacker: Combatant, damage: int) -> int:
	if attacker == null or not (attacker in enemy_party) or damage <= 0:
		return damage
	var f: float = MusicMechanics.enemy_damage_factor(bool(attacker.get_meta("is_boss", false)), is_autobattle_enabled)
	return damage if f == 1.0 else maxi(1, int(round(damage * f)))


## ---- Beat-timed crits (MusicRhythm.gd): sampled when the player CONFIRMS, spent by that round's physical hits ----

signal beat_hit(combatant: Combatant, kind: String)
signal speakers_seem_late()
var _beat_bonus: Dictionary = {}  # instance_id -> {round, bonus}


func _is_beat_eligible(action: Dictionary) -> bool:
	var t: String = str(action.get("type", ""))
	if t == "attack":
		return true
	return t == "ability" and str(JobSystem.get_ability(str(action.get("ability_id", ""))).get("type", "")) == "physical"


func _stamp_beat(combatant: Combatant, eligible: bool) -> void:
	if combatant == null:
		return
	_beat_bonus.erase(combatant.get_instance_id())
	if not eligible or not (combatant in player_party):
		return
	if MusicRhythm.speakers_seem_late(MusicRhythm.press_offset_ms()):
		print("[MUSIC-RHYTHM] presses land late by the same amount: Sound Delay %d ms would fit" % MusicRhythm.suggested_delay_ms)
		speakers_seem_late.emit()
	var j: Dictionary = MusicRhythm.judge_now(false)
	if str(j.get("kind", "")) == "":
		return
	_beat_bonus[combatant.get_instance_id()] = {"round": current_round, "bonus": float(j.get("bonus", 0.0))}
	battle_log_message.emit("[color=#ffe07a]%s strikes %s![/color]" % [combatant.combatant_name, "on the downbeat" if j["kind"] == "downbeat" else "on the beat"])
	print("[MUSIC-RHYTHM] %s %s miss=%.0fms bonus=%.2f" % [combatant.combatant_name, j["kind"], float(j.get("miss_ms", 0.0)), float(j.get("bonus", 0.0))])
	beat_hit.emit(combatant, str(j["kind"]))


## This round's beat bonus for a party attacker, 0 otherwise.
func _beat_bonus_for(attacker: Combatant) -> float:
	if attacker == null or not (attacker in player_party):
		return 0.0
	var b: Variant = _beat_bonus.get(attacker.get_instance_id(), null)
	if not (b is Dictionary) or int((b as Dictionary).get("round", -1)) != current_round:
		return 0.0
	return float((b as Dictionary).get("bonus", 0.0))


func _party_has_bard() -> bool:
	for m in player_party:
		if m != null and is_instance_valid(m) and m.is_alive and m.has_method("job_id_key") and str(m.job_id_key()) == "bard":
			return true
	return false


## Round start: latch the audible track's mood (logged when it starts or stops swaying the fight), then roll a Muse cameo.
func _music_mechanics_round_start() -> void:
	if not MusicMechanics.is_enabled(is_autobattle_enabled):
		return
	var before: String = MusicMechanics.sway_line(is_autobattle_enabled)
	if MusicMechanics.latch_round():
		var i: float = MusicMechanics.intensity(is_autobattle_enabled)
		var sway: String = MusicMechanics.sway_line(is_autobattle_enabled)
		if sway != "" or before != "":  # a song that never swayed the fight took one of the log strip's two lines to say nothing
			battle_log_message.emit("[color=#d7b8ff]Music: %s.[/color]" % (sway if sway != "" else "neutral - no sway, crit +0%"))
		print("[MUSIC-MECH] round %d mood stem=%s intensity=%.2f instrument=%s crit_shift=%.3f" % [current_round, MusicMechanics.latched_stem(), i, MusicMechanics.latched_instrument(), MusicMechanics.crit_shift(is_autobattle_enabled)])
	var muse: Dictionary = MusicMechanics.roll_cameo(current_round, _party_has_bard(), randf(), is_autobattle_enabled)
	if not muse.is_empty():
		_book_muse("cameo")


## A music cameo: the lead instrument's Muse turns up on its own. Public so tests and debug can fire one.
func apply_music_cameo(muse: Dictionary) -> void:
	if muse.is_empty():
		return
	battle_log_message.emit("[color=#ffd76b]Cameo! %s the %s plays the %s.[/color]" % [str(muse.get("name", "?")), str(muse.get("creature", "musician")), str(muse.get("instrument", "music")).replace("_", " ")])
	var line: String = MuseSystem.line_of(muse)
	if line != "":
		battle_log_message.emit("[color=#ffd76b]%s[/color]" % line)
	_muse_appear(muse, "cameo")


## Tick 457: walk the attacker's three equipment slots, look up
## each piece's special_effects in EquipmentSystem, and sum the
## requested key. Returns 0.0 cleanly when the attacker has no
## equipment, the autoload isn't available, or the key isn't
## authored. Designed generically so the unwired companions
## (evasion_bonus, poison_chance, sleep_chance, status_resistance,
## steal_bonus, <elem>_damage_bonus, <elem>_resistance) can reuse
## the same helper as they get wired in follow-up ticks.
## One element's damage scale for a caster: gear's <element>_damage_bonus times a passive's (undead_affinity's dark), each only when authored.
func _element_damage_bonus(caster: Combatant, element: String) -> float:
	var out := 1.0
	var gear := _sum_equipment_special_effect(caster, element + "_damage_bonus")
	if gear > 0.0:
		out *= gear
	if caster != null and is_instance_valid(caster) and caster.has_method("_get_passive_meta_effect_sum"):
		var passive: float = caster._get_passive_meta_effect_sum(element + "_damage_bonus")
		if passive > 0.0:
			out *= passive
	return out


func _sum_equipment_special_effect(combatant: Combatant, key: String) -> float:
	if combatant == null or not is_instance_valid(combatant):
		return 0.0
	var es: Node = get_node_or_null("/root/EquipmentSystem")
	if es == null:
		return 0.0
	var total: float = 0.0
	if "equipped_weapon" in combatant and combatant.equipped_weapon != "":
		var w: Dictionary = es.get_weapon(str(combatant.equipped_weapon))
		var w_se: Variant = w.get("special_effects", {})
		if w_se is Dictionary:
			total += float(w_se.get(key, 0.0))
	if "equipped_armor" in combatant and combatant.equipped_armor != "":
		var a: Dictionary = es.get_armor(str(combatant.equipped_armor))
		var a_se: Variant = a.get("special_effects", {})
		if a_se is Dictionary:
			total += float(a_se.get(key, 0.0))
	if "equipped_accessory" in combatant and combatant.equipped_accessory != "":
		var ac: Dictionary = es.get_accessory(str(combatant.equipped_accessory))
		var ac_se: Variant = ac.get("special_effects", {})
		if ac_se is Dictionary:
			total += float(ac_se.get(key, 0.0))
	return total


## struktured 2026-09-06: "they get no exp (unless they have a special item or passive)" — Posthumous Credit passive or the Mourner's Ledger accessory; both carry exp_while_dead.
func earns_exp_while_dead(combatant: Combatant) -> bool:
	if combatant == null or not is_instance_valid(combatant):
		return false
	if _sum_equipment_special_effect(combatant, "exp_while_dead") > 0.0:
		return true
	# Resolved from HERE (an autoload in the tree), not via the combatant — a detached Combatant has no tree and its own meta-effect summer returns 0.
	var ps: Node = get_node_or_null("/root/PassiveSystem")
	if ps == null or not ps.has_method("get_passive") or not ("equipped_passives" in combatant):
		return false
	for pid in combatant.equipped_passives:
		var me: Variant = ps.get_passive(str(pid)).get("meta_effects", {})
		if me is Dictionary and float((me as Dictionary).get("exp_while_dead", 0.0)) > 0.0:
			return true
	return false


## ⛔ A MONSTER THAT ROBBED THE PARTY PAID THE PARTY. Both steal sites called
## `GameState.add_gold(...)` with no check on which SIDE the caster was on — and `goblin`,
## `spiteful_crow` and `conveyor_gremlin` all author `steal` across seven pools, `goblin` among them,
## so this was early-game and the battle log cheerfully announced the theft while the counter went UP.
## One owner now, because the two sites had already drifted apart in their logging and would have
## drifted apart in their guard too (cowir-autogrind 11786, confirmed behaviourally: 1000 -> 1014).
##
## ⚠️ WHAT THIS DOES NOT DECIDE: whether an enemy's steal should COST the party gold. The amount
## scales with the VICTIM's max_hp, so against a party member it is a far larger number than the same
## ability yields against a goblin — a drain nobody has sized, on monsters a level-3 party meets.
## Being robbed must not PAY you; the penalty is struktured's call. Until then the theft fails
## honestly and the log says so rather than claiming a transfer that did not happen.
func _award_steal(caster: Combatant, target: Combatant, verb: String = "stole") -> void:
	var row: Dictionary = {}
	if caster != null and caster in player_party and target != null and is_instance_valid(target) and EncounterSystem:
		row = EncounterSystem.monster_database.get(str(target.get_meta("monster_type", "")), {})
	var item_id: String = "" if row.is_empty() else StealRules.pick(row, _steal_success_rate(caster, 0.0, 1.0), randf(), randf())
	if item_id == "":
		_award_stolen_gold(caster, target, verb)
		return
	target.set_meta("_robbed", true)
	_deliver_item(item_id, _stolen_items)
	var item_name: String = ItemNameResolver.resolve(item_id)
	battle_log_message.emit("[color=yellow]%s %s %s from %s![/color]" % [caster.combatant_name, verb, item_name, target.combatant_name])
	if GameState and "event_log" in GameState and GameState.event_log != null:
		GameState.event_log.record(EventLog.TYPE_ITEM_OBTAINED, "Stole %s" % item_name, {"item": item_id, "qty": 1})
	if SoundManager:
		SoundManager.play_pickup("gold_pickup")
	item_stolen.emit(caster, target, item_id)


## Items stolen this battle, already in the bag, shaped like item_drops; kept whatever becomes of the fight, as stolen gold is.
var _stolen_items: Array = []


func _award_stolen_gold(caster: Combatant, target: Combatant, verb: String = "stole") -> void:
	if caster == null or not is_instance_valid(caster) or target == null or not is_instance_valid(target):
		return
	var gold_amount: int = randi_range(5, 50) * (1 + int(target.max_hp / (target.x10_ratio() * STEAL_GOLD_HP_DIVISOR)))
	if not (caster in player_party):
		battle_log_message.emit("[color=gray]%s rifles through %s's pack and comes up empty.[/color]" % [
			caster.combatant_name, target.combatant_name])
		return
	target.set_meta("_robbed", true)  # Steal costs nothing (struktured 2026-12-23), so an enemy's pockets are what runs out
	## The log names the coins add_gold credited. The drop-rate dial is already inside that return.
	var credited: int = int(GameState.add_gold(gold_amount))
	print("  → Stole %d gold from %s!" % [credited, target.combatant_name])
	battle_log_message.emit("[color=yellow]%s %s %d gold from %s![/color]" % [
		caster.combatant_name, verb, credited, target.combatant_name])
	# Every other gold gain cues this (victory count-up, treasure chests); a steal credited it in silence.
	if SoundManager:
		SoundManager.play_pickup("gold_pickup")


## The ONE place a steal rate is composed. Two paths roll for a steal — the pure Steal handler and Mug's physical branch — and each grew its own inline clamp, so tick 462 wired thiefs_glove into one and the steal_boost passive reached one. A Rogue equipping a passive promising "+30% steal success" got it on Steal and not on Mug, which reads as randomness rather than as a bug.
func _steal_success_rate(caster: Combatant, base_rate: float, share: float = StealRules.grind_share()) -> float:
	var equip_bonus: float = _sum_equipment_special_effect(caster, "steal_bonus")
	var passive_bonus: float = 0.0
	var ps: Node = get_node_or_null("/root/PassiveSystem")
	if ps and ps.has_method("get_passive_mods"):
		passive_bonus = float(ps.get_passive_mods(caster).get("steal_chance", 0.0))
	return clampf(base_rate + equip_bonus + passive_bonus, 0.0, 1.0) * share


## 2026-07-15 playtest: Lockward is a knife-edge — a first-turn Steal miss lets Counter Stance one-shot the solo Rogue and no recovery is possible. When a target's monsters.json entry sets `first_steal_guaranteed: true`, the FIRST steal/mug this fight always lands (rate-roll bypassed). Subsequent steals fall back to the normal rate. One-shot only, so grinding doesn't turn Rogue into an infinite-steal turret.
func _first_steal_guaranteed(target: Combatant) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if not target.has_method("get_meta") or not target.has_meta("monster_type"):
		return false
	if target.has_meta("_steal_response_consumed") and bool(target.get_meta("_steal_response_consumed", false)):
		return false
	var mtype: String = str(target.get_meta("monster_type", ""))
	if mtype == "" or not EncounterSystem or not EncounterSystem.monster_database.has(mtype):
		return false
	return bool((EncounterSystem.monster_database[mtype] as Dictionary).get("first_steal_guaranteed", false))


## Boss-specific Steal response (cowir-main msg 2474, struktured's artist pitch): a target with a monsters.json `steal_response` definition applies its mechanical effect once per fight on a successful steal. Lockward's tier-1 shape: {type:"defense_break", modifier:0.5, message:"..."} = permanent -50% defense debuff ("Vault-Cracked"). Extensible via new type strings. One-shot guarded via a per-target meta so re-steals still succeed for gold but don't stack the response.
func _apply_steal_response(target: Combatant) -> void:
	if target == null or not is_instance_valid(target):
		return
	if not target.has_method("get_meta") or not target.has_meta("monster_type"):
		return
	if target.has_meta("_steal_response_consumed") and bool(target.get_meta("_steal_response_consumed", false)):
		return
	var mtype: String = str(target.get_meta("monster_type", ""))
	if mtype == "" or not EncounterSystem or not EncounterSystem.monster_database.has(mtype):
		return
	var mdata: Dictionary = EncounterSystem.monster_database[mtype]
	var response: Variant = mdata.get("steal_response", {})
	if not (response is Dictionary) or (response as Dictionary).is_empty():
		return
	var r: Dictionary = response
	var rtype: String = str(r.get("type", ""))
	var message: String = str(r.get("message", ""))
	match rtype:
		"vulnerability":
			# msg 2485 Option 3: initial vulnerability stack. `modifier` here is the ADDITIVE percentage-bonus incoming damage (0.5 = +50%). Applied via add_stacking_vulnerability so subsequent Backstab/Mug hits stack additively rather than replacing the modifier.
			var initial: float = float(r.get("modifier", 0.5))
			target.add_stacking_vulnerability("Vault Crack", initial, 99)
			if message != "":
				battle_log_message.emit("[color=yellow]%s[/color]" % message)
			target.set_meta("_steal_response_consumed", true)
			# Emit cowir-story's steal_success_line (msg 2478) via boss_taunt — same channel phase-transition/masterite-intent quips use, so BattleScene bubbles it as boss speech. Empty pool = degrades silently to just the yellow flavor message above.
			var boss_dlg = get_node_or_null("/root/BossDialogue")
			if boss_dlg and boss_dlg.has_method("get_steal_success_line"):
				var line: String = str(boss_dlg.get_steal_success_line(mtype))
				if line != "":
					boss_taunt.emit(target, line)
			print("[STEAL-RESPONSE] %s: vulnerability +%.0f%% applied to %s" % [mtype, initial * 100.0, target.combatant_name])
		_:
			push_warning("[STEAL-RESPONSE] unknown steal_response type '%s' on %s" % [rtype, mtype])


## Ability ids whose successful hit deepens the Warden's Key crack (msg 2481/2483). Backstab is the specialized escalator; Mug counts too so it stays a valid mid-fight tool after Turn 1's opener rather than becoming Steal-only cover.
const WARDEN_CRACK_DEEPENERS: Array = ["backstab", "mug"]

## msg 2485 Option 3 tuning: each Backstab/Mug hit adds +25% incoming damage on top of Steal's +50% initial vulnerability. Additive, unclamped — the smooth crescendo struktured picked over the plateau shape.
const WARDEN_CRACK_STACK_DELTA: float = 0.25

## Post-hit crescendo on the Warden's Key path: add another WARDEN_CRACK_STACK_DELTA (+25%) to the target's Vault Crack vulnerability on each successful Backstab/Mug hit. No plateau — vulnerability sits outside _get_effective_stat's base×0.25 clamp, so each hit lands harder than the last. Guards: ability must be in WARDEN_CRACK_DEEPENERS, target must have already consumed steal_response this fight, and a Vault Crack vulnerability must already exist (steal_response was of the vulnerability type).
func _maybe_deepen_warden_crack(caster: Combatant, target: Combatant, ability_id: String) -> void:
	if target == null or not is_instance_valid(target):
		return
	if ability_id == "" or not WARDEN_CRACK_DEEPENERS.has(ability_id):
		return
	if not target.has_method("get_meta") or not target.has_meta("_steal_response_consumed"):
		return
	if not bool(target.get_meta("_steal_response_consumed", false)):
		return
	# Only deepen if Vault Crack is already present (steal_response was of the vulnerability type — future steal_response types stay unaffected).
	var has_crack: bool = false
	for debuff in target.active_debuffs:
		if str(debuff.get("effect", "")) == "Vault Crack":
			has_crack = true
			break
	if not has_crack:
		return
	target.add_stacking_vulnerability("Vault Crack", WARDEN_CRACK_STACK_DELTA, 99)
	battle_log_message.emit("[color=yellow]The crack widens — the Warden takes the hit harder.[/color]")
	# Optional cowir-story flavor pool per msg 2481. Same graceful-empty pattern as steal_success_lines.
	var boss_dlg = get_node_or_null("/root/BossDialogue")
	if boss_dlg and boss_dlg.has_method("get_backstab_widens_crack_line"):
		var mtype: String = str(target.get_meta("monster_type", ""))
		if mtype != "":
			var line: String = str(boss_dlg.get_backstab_widens_crack_line(mtype))
			if line != "":
				boss_taunt.emit(target, line)
	print("[WARDEN-CRACK] %s→%s (%s): +%.0f%% incoming (stacked)" % [caster.combatant_name if caster else "?", target.combatant_name, ability_id, WARDEN_CRACK_STACK_DELTA * 100.0])


func _get_crit_multiplier(attacker: Combatant) -> float:
	"""Get critical hit damage multiplier"""
	# Base crit multiplier is 1.5x
	var base_mult: float = 1.5

	## Tick 376: route through PassiveSystem.get_passive_mods's
	## crit_damage_bonus accumulator. Pre-fix the function hardcoded
	## a check for the "devastating_criticals" passive name, but that
	## passive didn't exist in data/passives.json — the +2.0 multiplier
	## was dead code (the `in equipped_passives` check could never be
	## true). Generic accumulator read realizes the latent design
	## intent and lets any future passive add to crit damage. Clamped
	## so a stacked passive bundle can't produce absurd crit damage —
	## [0.0, 1.5] band caps total at base 1.5 + 1.5 = 3.0x.
	var tree: SceneTree = get_tree() if has_method("get_tree") else null
	var ps: Node = tree.root.get_node_or_null("PassiveSystem") if tree else null
	if ps != null and ps.has_method("get_passive_mods"):
		var mods: Dictionary = ps.get_passive_mods(attacker)
		var bonus: float = clampf(float(mods.get("crit_damage_bonus", 0.0)), 0.0, 1.5)
		base_mult += bonus

	return base_mult


## Market Sense passive: scaling damage bonus based on volatility band
## Re-arm the Tempo echo at round start. Charges do NOT accumulate across rounds — a holder who sits still gains nothing to spend later.
func _rearm_lens_ap_echo() -> void:
	_lens_ap_echo_charges = 0
	if LensSystem == null:
		return
	for pc in player_party:
		if pc == null or not is_instance_valid(pc) or not pc.is_alive:
			continue
		var me: Dictionary = LensSystem.get_lens_meta_effects(pc.combatant_name.to_lower().replace(" ", "_"))
		_lens_ap_echo_charges += int(me.get("lens_ap_echo", 0))


## Curator Lens MP tithe (msg 3179). Party-level, so it lives here rather than on Combatant — a Combatant doesn't know its party. The holder need not be the spender; that's the point, it's a party economy Lens. Self-spend still tithes: a Curator-holding Mage funds their own casting slightly, which is a coherent read of "resource management" rather than an exploit (the tithe is strictly smaller than any real cost).
func _apply_lens_mp_tithe(spender: Combatant) -> void:
	if spender == null or LensSystem == null:
		return
	for pc in player_party:
		if pc == null or not is_instance_valid(pc) or not pc.is_alive:
			continue
		var me: Dictionary = LensSystem.get_lens_meta_effects(pc.combatant_name.to_lower().replace(" ", "_"))
		var tithe: int = int(me.get("lens_mp_tithe", 0))
		if tithe > 0:
			pc.restore_mp(tithe)


## Arbiter Lens execute bonus (msg 3179). The axis fingerprint showed Arbiter is THRESHOLD damage, not flat damage — its identity ability is masterite_execution at 3.0x gated on wounded targets, which is why the doc's flat +8% ATK became +5% plus this. Applies to physical AND magic so a Mage holding the Arbiter Lens finishes the same way a Fighter does; the Lens describes the holder's approach, not their weapon.
## The multiplier with no side effect, so the menu can quote Final Word without logging a line per row.
func lens_execute_multiplier(attacker: Combatant, target: Combatant) -> float:
	if attacker == null or target == null or not is_instance_valid(target) or target.max_hp <= 0:
		return 1.0
	if LensSystem == null:
		return 1.0
	var me: Dictionary = LensSystem.get_lens_meta_effects(attacker.combatant_name.to_lower().replace(" ", "_"))
	var threshold: float = float(me.get("lens_execute_threshold", 0.0))
	var bonus: float = float(me.get("lens_execute_bonus", 0.0))
	if threshold <= 0.0 or bonus <= 0.0:
		return 1.0
	# Threshold reads the hp fraction BEFORE this hit lands — "finish the wounded", not "reward whatever this hit leaves behind".
	if float(target.current_hp) / float(target.max_hp) > threshold:
		return 1.0
	return 1.0 + bonus


func _apply_lens_execute_bonus(attacker: Combatant, target: Combatant, damage: int) -> int:
	var mult: float = lens_execute_multiplier(attacker, target)
	if is_equal_approx(mult, 1.0):
		return damage
	battle_log_message.emit("[color=orange]%s moves to finish it.[/color]" % attacker.combatant_name)
	return int(damage * mult)


func _apply_market_sense(combatant: Combatant, damage: int) -> int:
	"""Apply Market Sense passive bonus if equipped."""
	if not volatility or not "market_sense" in combatant.equipped_passives:
		return damage
	# Stable: +5%, Shifting: +15%, Unstable: +25%, Fractured: +40%
	var band_bonuses = [0.05, 0.15, 0.25, 0.40]
	if volatility.global_band >= 0 and volatility.global_band < band_bonuses.size():
		var bonus = band_bonuses[volatility.global_band]
		return int(damage * (1.0 + bonus))
	return damage


func _nudge_macro_volatility(amount: float) -> void:
	"""Slightly increase macro volatility when speculator abilities are used."""
	var game_state = get_node_or_null("/root/GameState")
	if game_state and "macro_volatility" in game_state:
		game_state.macro_volatility = clampf(game_state.macro_volatility + amount, 0.0, 1.0)


## The caster's half of a heal, with no side effect. The receiver's half — curse, the
## healing_multiplier dial, the target's passives — belongs to Combatant.heal_preview.
func heal_cast_amount(caster: Combatant, ability: Dictionary) -> int:
	var base: float = float(ability.get("heal_amount", 0))
	if base <= 0.0 or caster == null:
		return 0
	## heal_amount is authored in x10 units: (ratio + MAG/20) is today's (1 + MAG/20) converted to this level.
	return int(base * (caster.x10_ratio() + caster.get_buffed_stat("magic", caster.magic) / 20.0))


## What this heal will add to THIS target, so a menu quotes the number the cast will deliver.
func estimate_heal_amount(caster: Combatant, target: Combatant, ability: Dictionary) -> int:
	if target == null or not is_instance_valid(target):
		return 0
	return target.heal_preview(heal_cast_amount(caster, ability))


func _execute_healing_ability(caster: Combatant, ability: Dictionary, targets: Array) -> void:
	## ⛔ A healing ability that heals OVER TIME delivered nothing. This executor reads `heal_amount` and
	## nothing else, and `regenerate` (the Cleric's Recreatio, 10 MP) authors none — it authors
	## `effect: regen` with `regen_per_turn: 40`, and the arm that reads those lives in
	## _execute_support_ability, which a `healing`-typed ability never reaches. So the cast spent MP,
	## healed 0, applied no status, and ticked nothing (cowir-autogrind 11638, running cowir-battle's
	## executor-path axis over its own backlog). Routed to the support path's own arm rather than
	## copied: one owner for what "regen" means, and the authored 40 is the only number involved.
	if str(ability.get("effect", "")) != "" and int(ability.get("heal_amount", 0)) <= 0:
		_execute_support_ability(caster, ability, targets)
		return
	## The dial was read here AND inside heal(), so every spell squared it while a potion applied it
	## once — and this read was outside the [0.1, 10.0] clamp that exists to stop a runaway.
	var heal_amount: int = heal_cast_amount(caster, ability)

	var any_healed := false
	for target in targets:
		if not target or not is_instance_valid(target) or not target.is_alive:
			continue

		var healed = target.heal(heal_amount)
		if healed <= 0:
			continue  # already at full HP — skip the "recovers 0 HP" log + +0 popup (parity with the MP-restore fix)
		any_healed = true
		healing_done.emit(target, healed)
		var full: String = " (full)" if target.current_hp >= target.max_hp else ""
		var heal_log = "  → [color=white]%s[/color] recovers [color=%s]%d[/color] HP%s!" % [target.combatant_name, AccessibilityPalette.bonus_bbcode(), healed, full]
		battle_log_message.emit(heal_log)
		print("  → %s recovers %d HP%s!" % [target.combatant_name, healed, full])
	if not any_healed:
		battle_log_message.emit("[color=gray]%s's heal fizzles — no one needed it.[/color]" % caster.combatant_name)


func _execute_revival_ability(caster: Combatant, ability: Dictionary, targets: Array) -> void:
	## Tick 169: emit healing_done + battle_log_message after a
	## revive lands. Pre-fix revive only called target.revive()
	## (which updates HP via hp_changed) and print()'d to the
	## debug console — so the player saw the HP bar pop up but
	## had no battle-log line and no green floating popup. Phoenix
	## Down felt invisible despite working mechanically.
	## Matches the _execute_healing_ability emit shape.
	var revive_pct = ability.get("revive_percentage", 50)

	var any_revived: bool = false
	var refused: Array[String] = []
	for target in targets:
		if not target or not is_instance_valid(target) or target.is_alive:
			continue

		## revive() refuses a permakilled ally and the emits below fired regardless — a green popup
		## plus "is revived with 0 HP!" over a corpse that never stood up. Say what happened instead.
		if not target.can_be_revived():
			refused.append(str(target.combatant_name))
			print("  → %s is permakilled; revive refused" % target.combatant_name)
			continue

		any_revived = true
		var revive_hp = int(target.max_hp * revive_pct / 100.0)
		target.revive(revive_hp)
		# The actual HP after revive may differ from revive_hp due
		# to max_hp clamps. healing_done uses the real current HP
		# so the floating number matches the bar.
		healing_done.emit(target, target.current_hp)
		var _bonus: String = AccessibilityPalette.bonus_bbcode()
		var revive_log: String = "  → [color=%s]%s[/color] is revived with [color=%s]%d[/color] HP!" % [_bonus, target.combatant_name, _bonus, target.current_hp]
		battle_log_message.emit(revive_log)
		print("  → %s is revived with %d HP!" % [target.combatant_name, target.current_hp])

	## One line per refused ally, after the loop, so a mixed target set still reports both halves.
	for who in refused:
		battle_log_message.emit("[color=gray]%s is beyond reviving — that death is permanent.[/color]" % who)
	if not any_revived and refused.is_empty():
		battle_log_message.emit("[color=gray]%s's revival finds no one to raise.[/color]" % caster.combatant_name)


## Named debuffs. A stat modifier below 1.0 is not enough: volatility_down is 0.5 and lands as a buff.
const SUPPORT_DEBUFFS: Array[String] = [
	"attack_down", "defense_down", "magic_down", "speed_down", "magic_defense_down",
	"all_stats_down", "debuff", "ability_weaken", "amplify_poison", "memory_leak_status",
]
const SUPPORT_SILENCES: Array[String] = ["silence", "ability_silence"]
const SUPPORT_AILMENTS: Array[String] = [
	"blind", "charm", "stun", "pacify", "sleep", "poison", "burn", "burning",
	"static", "confuse", "fear", "silence", "curse",
]


## Harmful support: named debuffs, silences, and the ailment list. The grind calls this too.
static func support_effect_is_harmful(effect: String) -> bool:
	return effect in SUPPORT_DEBUFFS or effect in SUPPORT_SILENCES or effect in SUPPORT_AILMENTS


## Chance minus status_resistance, clamped to [0, 1]. Hit procs and support rolls both call this.
static func resisted_status_chance(chance: float, resist: float) -> float:
	return clampf(chance - resist, 0.0, 1.0)


func _resisted_support_chance(target: Combatant, chance: float) -> float:
	return resisted_status_chance(chance, _sum_equipment_special_effect(target, "status_resistance"))


func _support_harm_lands(target: Combatant, chance: float) -> bool:
	var effective: float = _resisted_support_chance(target, chance)
	return effective > 0.0 and randf() < effective


## The predicate decides. Wards and ally buffs keep the raw roll.
func _support_roll_lands(target: Combatant, effect: String, chance: float) -> bool:
	if support_effect_is_harmful(effect):
		var landed: bool = _support_harm_lands(target, chance)
		if landed:
			_effect_landed += 1
		else:
			_effect_missed += 1
			status_resisted.emit(target, effect)
			battle_log_message.emit("[color=gray]%s resists %s.[/color]" % [target.combatant_name, effect.replace("_", " ")])
		return landed
	return randf() < chance


## The simple-status arm mixes wards and ailments. Only the ailments read the ring.
func _status_arm_lands(target: Combatant, effect: String, chance: float) -> bool:
	return _support_roll_lands(target, effect, chance)


func _execute_support_ability(caster: Combatant, ability: Dictionary, targets: Array) -> void:
	if caster != null and is_instance_valid(caster) and str(caster.get_meta("_face_signature", "")) == str(ability.get("id", "_")):
		_signature_say(caster, str(ability["id"]), "hit")
	var effect = ability.get("effect", "")
	var duration = ability.get("duration", 3)
	## The generic buff/debuff arms (the masterite_* family) author `modifier`, not `stat_modifier`,
	## so every one of them applied at 1.0 — mathematically inert, and the log announced "+0%".
	## No ability authors BOTH keys, so the fallback is unambiguous.
	var stat_modifier = ability.get("stat_modifier", ability.get("modifier", 1.0))
	## Lullaby, bark, peace_sign and puppy_eyes author effect_chance and no success_rate; no ability authors both.
	var success_rate = ability.get("success_rate", ability.get("effect_chance", 1.0))

	## Tick 441: encore passive — passives.json authors
	## meta_effects.song_duration_bonus = 1 with description
	## "Song buffs and debuffs last 1 extra turn", but no code
	## path read the field. Players equipped encore on a Bard
	## expecting +1 turn on every song and got base duration.
	## Apply only when the ability is a song (ability.type == "song")
	## so non-song supports (defensive_stance, dispel, blink, etc.)
	## don't pick up free duration. _get_passive_meta_effect_sum
	## already sums across all equipped passives so a future
	## stacked-bonus build scales naturally.
	if caster != null and str(ability.get("type", "")) == "song":
		var bonus: int = int(caster._get_passive_meta_effect_sum("song_duration_bonus"))
		if bonus > 0:
			duration += bonus

	## Tick 472 follow-up: Bard's swayed-stack counter for the
	## bard_hostile_courtier duel win_condition (status_threshold:
	## swayed >= 3). Every song landed on a "sway-listening" target
	## (opt-in via monster_data.tracks_sway_stacks=true, or the
	## specific bard_hostile_courtier monster_type) increments the
	## _swayed_stacks meta counter that _evaluate_custom_win_condition
	## reads for status_threshold. Voice-as-mechanic per cowir-story
	## msg 1931 — any song (lullaby / discord / battle_hymn / inspiring
	## melody) counts as an offered voice, not just the debuff pool.
	if caster != null and str(ability.get("type", "")) == "song":
		for target in targets:
			if target == null or not is_instance_valid(target) or not target.is_alive:
				continue
			var m_type: String = ""
			if target.has_method("get_meta") and target.has_meta("monster_type"):
				m_type = str(target.get_meta("monster_type", ""))
			var tracks_sway: bool = m_type == "bard_hostile_courtier"
			if not tracks_sway and EncounterSystem and EncounterSystem.monster_database.has(m_type):
				var mdata: Dictionary = EncounterSystem.monster_database[m_type]
				if bool(mdata.get("tracks_sway_stacks", false)):
					tracks_sway = true
			if not tracks_sway:
				continue
			var current: int = int(target.get_meta("_swayed_stacks", 0))
			target.set_meta("_swayed_stacks", current + 1)
			print("[SWAY] %s absorbs %s — swayed stacks: %d" % [target.combatant_name, ability.get("id", "song"), current + 1])
			# Type-guard the denominator: `value` means stacks only for
			# status_threshold. withhold_attack authors it as a ROUND count,
			# and since W6 that condition can be live in an ordinary
			# encounter — so an untyped read would print "swayed (1/4)"
			# against the Warden's restraint counter.
			var need: int = int(_win_condition.get("value", 0)) if str(_win_condition.get("type", "")) == "status_threshold" else 0
			var progress_suffix: String = " (%d/%d)" % [current + 1, need] if need > 0 else " (%d)" % (current + 1)
			battle_log_message.emit("[color=magenta]%s is swayed...%s[/color]" % [target.combatant_name, progress_suffix])

	## element_boost had no reader, so Pyrroth's Inferno Rage bought a 2.0x ATTACK buff for a kit
	## that is 4/5 MAGIC — the same defect already fixed on Voltharion's Storm Gathering. Stored as
	## a buff on a stat nothing queries, so the existing duration tick expires it for free.
	## element_boost_modifier is separate from stat_modifier ON PURPOSE: the 2.0 was authored for an
	## ATTACK buff nothing read, so it was never balanced as a magic multiplier. Falls back to it.
	var elem_boost: String = str(ability.get("element_boost", ""))
	if elem_boost != "":
		var elem_mult: float = float(ability.get("element_boost_modifier", stat_modifier))
		for target in targets:
			if target and is_instance_valid(target) and target.is_alive:
				target.add_buff("%s Fury" % elem_boost.capitalize(), elem_boost + "_damage", elem_mult, duration)
				battle_log_message.emit("[color=orange]%s's %s attacks blaze up![/color] (x%.1f for %d turns)" % [target.combatant_name, elem_boost, elem_mult, duration])

	match effect:
		## Tick 170: 10 support-ability branches lacked
		## battle_log_message emits — buff/debuff/taunt/doom applied
		## silently. Player had no log feedback (only the buff icon
		## eventually appearing, which is easy to miss mid-battle).
		## Lime/cyan for buffs, red for debuffs — matches the
		## healing/elemental palette family.
		"taunt":
			for target in targets:
				if target and is_instance_valid(target) and target.is_alive:
					# duration is already the authored value; omitting it stored add_status's default of 3, so Provoke's "2 turns" lasted 3.
					target.add_status("taunted_%s" % caster.combatant_name, duration)
					battle_log_message.emit("[color=yellow]%s taunts %s into focusing on them![/color]" % [caster.combatant_name, target.combatant_name])
		"defense_up":
			for target in targets:
				if target and is_instance_valid(target) and target.is_alive:
					target.add_buff("Praesidium", "defense", stat_modifier, duration)
					battle_log_message.emit("[color=cyan]%s gains Protect![/color] (DEF +%d%% for %d turns)" % [target.combatant_name, int((stat_modifier - 1.0) * 100), duration])
					_apply_armor_thorns(target, ability, duration)
		## Shell — the magic mirror of Protect. take_damage reads magic_defense for magical hits and defense for physical ones, so Protect gave no magic mitigation and nothing raised magic_defense at all: soul_wail could sap it, no ability restored it.
		"magic_defense_up":
			for target in targets:
				if target and is_instance_valid(target) and target.is_alive:
					target.add_buff("Velamen", "magic_defense", stat_modifier, duration)
					battle_log_message.emit("[color=cyan]%s gains Shell![/color] (M.DEF +%d%% for %d turns)" % [target.combatant_name, int((stat_modifier - 1.0) * 100), duration])
		"attack_up":
			for target in targets:
				if target and is_instance_valid(target) and target.is_alive:
					target.add_buff("Berserk", "attack", stat_modifier, duration)
					battle_log_message.emit("[color=orange]%s enters Berserk![/color] (ATK +%d%% for %d turns)" % [target.combatant_name, int((stat_modifier - 1.0) * 100), duration])
		"defense_down":
			for target in targets:
				if target and is_instance_valid(target) and target.is_alive and _support_roll_lands(target, "defense_down", float(success_rate)):
					target.add_debuff("Armor Break", "defense", stat_modifier, duration)
					battle_log_message.emit("[color=%s]%s's armor is broken![/color] (DEF -%d%% for %d turns)" % [AccessibilityPalette.penalty_bbcode(), target.combatant_name, int((1.0 - stat_modifier) * 100), duration])
		## Tick 378: soul_wail's magic_defense_down fell through to the `_:` default and fizzled. The old note here claimed magic and physical share one `defense` stat — untrue since magic_defense became real, and it contradicted the "magic_defense" this very handler passes.
		"magic_defense_down":
			for target in targets:
				if target and is_instance_valid(target) and target.is_alive and _support_roll_lands(target, "magic_defense_down", float(success_rate)):
					target.add_debuff("Soul Sap", "magic_defense", stat_modifier, duration)
					battle_log_message.emit("[color=%s]%s's magic defense is sapped![/color] (M.DEF -%d%% for %d turns)" % [AccessibilityPalette.penalty_bbcode(), target.combatant_name, int((1.0 - stat_modifier) * 100), duration])
		## Tick 380: amplify_poison handler. Pre-fix fester
		## (effect=amplify_poison, multiplier=2.0) fell through to the
		## `_:` push_warning default and silently fizzled. The ability
		## consumed MP+AP, ran the animation, and did nothing.
		##
		## Mechanism: apply a "festered" status to the target. The
		## Combatant.update_buff_durations poison block reads
		## has_status("festered") and doubles poison tick damage when
		## set. Per the data description "Worsen existing poison
		## effects", we apply unconditionally — even to non-poisoned
		## targets — so a fester pre-poison combo amplifies poison
		## applied later (within festered's duration). Skipping the
		## status on non-poisoned targets would also be valid; the
		## current shape rewards strategic ordering more.
		##
		## Default duration 3 turns when the ability doesn't author one.
		## Hardcoded 2x amplification matches the data multiplier; if
		## future abilities want different amplification, that lives in
		## a follow-up tick (status_modifiers dict on Combatant).
		"amplify_poison":
			var amp_duration: int = int(ability.get("duration", 3))
			for target in targets:
				if target and is_instance_valid(target) and target.is_alive and _support_roll_lands(target, "amplify_poison", float(success_rate)):
					target.add_status("festered", amp_duration)
					battle_log_message.emit("[color=%s]%s festers![/color] (poison damage doubled for %d turns)" % [AccessibilityPalette.penalty_bbcode(), target.combatant_name, amp_duration])
		## Tick 382: ability_silence handler — aliases to the existing
		## "silence" status. Pre-fix null_field (effect=ability_silence,
		## duration=1, target=all_enemies) fell through to the `_:`
		## push_warning default. Multiple downstream consumers already
		## gate offensive actions on has_status("silence") (e.g. cast
		## path at line ~2834, magic-ability path); applying "silence"
		## reuses all of them rather than introducing a parallel
		## "ability_silence" status with new consumers.
		"ability_silence":
			for target in targets:
				if target and is_instance_valid(target) and target.is_alive and _support_roll_lands(target, "ability_silence", float(success_rate)):
					target.add_status("silence", duration)
					battle_log_message.emit("[color=%s]%s is silenced![/color] (abilities blocked for %d turns)" % [AccessibilityPalette.penalty_bbcode(), target.combatant_name, duration])
		## Tick 391: counter_next_action handler — aliases to the
		## existing "reflect" status. Pre-fix future_sight
		## (effect=counter_next_action, duration=1, target=self) fell
		## through to `_:` push_warning default. Description "Reads
		## the future to counter the next action perfectly" maps to
		## reflect's bounce-incoming-damage semantic. duration=1 lines
		## up with reflect's typical short window — fires on the next
		## physical attack against the caster and bounces 100%.
		"counter_next_action":
			for target in targets:
				if target and is_instance_valid(target) and target.is_alive:
					target.add_status("reflect", duration)
					battle_log_message.emit("[color=%s]%s reads the future![/color] (reflect next attack, %d turns)" % [AccessibilityPalette.bonus_bbcode(), target.combatant_name, duration])
		## Tick 390: random_stat_change handler. Pre-fix reassign
		## (effect=random_stat_change, duration=3, target=self) fell
		## through to `_:` push_warning default. Description:
		## "Reassigns its own value, randomly altering its stats."
		## Picks a random stat from the 4-stat list and applies a
		## ±25% modifier — the "randomly" part means the result is
		## sometimes a buff, sometimes a debuff (matches meta-job
		## chaos vibe). Pulled from a small list so each cast has a
		## predictable shape but unpredictable outcome.
		"random_stat_change":
			for target in targets:
				if target == null or not is_instance_valid(target) or not target.is_alive:
					continue
				var stat: String = REASSIGN_STATS[randi() % REASSIGN_STATS.size()]
				# 50/50 buff vs debuff. Modifier 1.25x or 0.75x.
				var is_buff: bool = randf() < 0.5
				var mod: float = REASSIGN_UP_MOD if is_buff else REASSIGN_DOWN_MOD
				if is_buff:
					target.add_buff("Reassigned (+)", stat, mod, duration)
					battle_log_message.emit("[color=%s]%s reassigns![/color] (%s +25%% for %d turns)" % [AccessibilityPalette.bonus_bbcode(), target.combatant_name, stat.to_upper(), duration])
				else:
					target.add_debuff("Reassigned (-)", stat, mod, duration)
					battle_log_message.emit("[color=%s]%s reassigns![/color] (%s -25%% for %d turns)" % [AccessibilityPalette.penalty_bbcode(), target.combatant_name, stat.to_upper(), duration])
		## Tick 389: adapt_resistance handler — applies a defense buff.
		## Pre-fix adapt (effect=adapt_resistance, duration=999,
		## target=self) fell through to `_:` push_warning default.
		## Full "learn from last ability type" tracking would require
		## per-target last-hit-element state on Combatant — out of
		## scope for this tick. Simpler mechanical fit: defense up
		## across the board (covers physical and magical damage via
		## the existing get_buffed_stat path; magic ticks at 0.5x
		## defense in take_damage so still benefits). 1.3x default
		## (30% reduction roughly) for the authored duration.
		"adapt_resistance":
			var adapt_mod: float = float(ability.get("stat_modifier", ADAPT_DEF_MOD))
			for target in targets:
				if target and is_instance_valid(target) and target.is_alive:
					target.add_buff("Adapted", "defense", adapt_mod, duration)
					battle_log_message.emit("[color=%s]%s adapts![/color] (DEF +%d%% for %d turns)" % [AccessibilityPalette.bonus_bbcode(), target.combatant_name, int((adapt_mod - 1.0) * 100), duration])
		## Tick 388: ability_weaken handler — applies combined attack
		## + magic debuff. Pre-fix deprecate (effect=ability_weaken,
		## duration=3) fell through to `_:` push_warning default.
		## "Marks a target ability as deprecated, reducing its
		## effectiveness" maps cleanly to a damage-output reduction —
		## stacked attack and magic debuff with the distinct
		## "Deprecated" label so the UI source is legible. Default
		## 30% reduction (stat_modifier=0.7) unless data overrides.
		"ability_weaken":
			var weaken_mod: float = float(ability.get("stat_modifier", ABILITY_WEAKEN_MOD))
			for target in targets:
				if target and is_instance_valid(target) and target.is_alive and _support_roll_lands(target, "ability_weaken", float(success_rate)):
					target.add_debuff("Deprecated (Atk)", "attack", weaken_mod, duration)
					target.add_debuff("Deprecated (Mag)", "magic", weaken_mod, duration)
					battle_log_message.emit("[color=%s]%s is deprecated![/color] (ATK/MAG -%d%% for %d turns)" % [AccessibilityPalette.penalty_bbcode(), target.combatant_name, int((1.0 - weaken_mod) * 100), duration])
		## Tick 387: brave_actions handler. Pre-fix brave
		## (effect=brave_actions, mp_cost=0, bp_cost=1, target=self)
		## fell through to `_:` push_warning default. The Bravely-
		## Default-derived BP system doesn't exist in this engine; the
		## closest mechanical fit is "extra actions this turn" = grant
		## AP to the caster so they can Advance an additional action
		## without paying the natural-gain offset. gain_ap(2) is the
		## documented "extra actions" interpretation; gain_ap clamps
		## at +4 so a maxed-AP combatant gets nothing — fine, brave's
		## value is mid-battle when AP is scarce.
		"brave_actions":
			for target in targets:
				if target and is_instance_valid(target) and target.is_alive and target.has_method("gain_ap"):
					var ap_grant: int = int(ability.get("ap_grant", BRAVE_AP_GRANT))
					target.gain_ap(ap_grant)
					ap_granted.emit(target, ap_grant)
					battle_log_message.emit("[color=%s]%s braves the moment![/color] (+%d AP)" % [AccessibilityPalette.bonus_bbcode(), target.combatant_name, ap_grant])
		## Tick 386: damage_absorb handler. Pre-fix fill_the_void
		## (effect=damage_absorb, duration=2) fell through to `_:`
		## push_warning — the 12 MP cast was pure flavor. Now applies
		## the "damage_absorb" status; the sister Combatant.take_damage
		## block converts incoming damage to healing 1:1 while it holds.
		## 2026-09-10: absorb_amount is now a BUDGET, not documentation.
		## It is authored at 1000 on fill_the_void, which belongs to
		## the_absence — a COMMON W6 enemy that also carries a passive
		## 30% damage→heal. With duration as the only limiter, a cast
		## made it immune AND self-healing against a whole party for two
		## full rounds, which stalls the fight rather than complicating
		## it. An OMITTED absorb_amount still means unlimited, so any
		## future ability authored without the key keeps the old rule.
		"damage_absorb":
			for target in targets:
				if target and is_instance_valid(target) and target.is_alive:
					target.add_status("damage_absorb", duration)
					if ability.has("absorb_amount"):
						target.set_meta("_damage_absorb_budget", maxi(0, roundi(float(ability["absorb_amount"]) * target.x10_ratio())))
					elif target.has_meta("_damage_absorb_budget"):
						target.remove_meta("_damage_absorb_budget")
					battle_log_message.emit("[color=%s]%s will absorb damage as healing![/color] (%d turns)" % [AccessibilityPalette.bonus_bbcode(), target.combatant_name, duration])
		## Tick 385: dispel_and_self_buff handler. Pre-fix
		## reduce_overhead (effect=dispel_and_self_buff,
		## target=single_ally) fell through to `_:` push_warning
		## default — 15 MP + AP wasted. Description: "Strips all buffs
		## from a party member to improve its own performance." Two
		## composite mechanics: dispel target ally + self-buff caster.
		## Defaults (no data fields authored): attack_up 1.3x for 3
		## turns on caster — modest but meaningful. Future abilities
		## with this effect can author `self_buff_stat`, `self_buff_
		## modifier`, `self_buff_duration` to override.
		"dispel_and_self_buff":
			# Step 1: strip the target ally's buffs (sacrifice).
			for target in targets:
				if target == null or not is_instance_valid(target) or not target.is_alive:
					continue
				var stripped: int = 0
				if "active_buffs" in target:
					var stances: Array = target.detach_formation_stances() if target.has_method("detach_formation_stances") else []
					stripped = target.active_buffs.size()
					target.active_buffs.clear()
					if target.has_method("restore_formation_stances"):
						target.restore_formation_stances(stances)
				if target.has_method("recalculate_stats"):
					target.recalculate_stats()
				if stripped > 0:
					battle_log_message.emit("[color=%s]%s's buffs are stripped![/color] (%d cleared)" % [AccessibilityPalette.penalty_bbcode(), target.combatant_name, stripped])
			# Step 2: self-buff the caster (the "improved performance" part).
			if caster != null and is_instance_valid(caster) and caster.is_alive:
				var self_stat: String = str(ability.get("self_buff_stat", "attack"))
				var self_mod: float = float(ability.get("self_buff_modifier", 1.3))
				var self_dur: int = int(ability.get("self_buff_duration", 3))
				caster.add_buff("Overhead Reduced", self_stat, self_mod, self_dur)
				battle_log_message.emit("[color=%s]%s's performance is improved![/color] (%s +%d%% for %d turns)" % [AccessibilityPalette.bonus_bbcode(), caster.combatant_name, self_stat.to_upper(), int((self_mod - 1.0) * 100), self_dur])
		## Tick 383: memory_leak_status handler. Pre-fix memory_leak
		## (effect=memory_leak_status, duration=4) fell through to the
		## `_:` push_warning default — the upfront cast damage (0.5x
		## multiplier) landed but the 4-turn DOT it advertised was
		## silently dropped. Applies the "memory_leak" status; the
		## sister Combatant.update_buff_durations block ticks 3%
		## max_hp per turn (lighter than burn 8%/poison 5%/static 4%
		## since the ability also lands upfront damage and runs longer).
		"memory_leak_status":
			for target in targets:
				if target and is_instance_valid(target) and target.is_alive and _support_roll_lands(target, "memory_leak_status", float(success_rate)):
					target.add_status("memory_leak", duration)
					battle_log_message.emit("[color=%s]%s starts leaking memory![/color] (HP drain for %d turns)" % [AccessibilityPalette.penalty_bbcode(), target.combatant_name, duration])
		## Tick 381: shadow_step handler. Pre-fix the shadow_step
		## ability (effect=shadow_step, duration=1) fell through to
		## the `_:` push_warning default. The description "Vanish into
		## shadows, gaining evasion and guaranteeing next attack crits"
		## maps to two existing mechanics:
		##   - 100% dodge: piggyback on the existing invisible / dodge
		##     check path via a status the dodge helper recognizes.
		##   - Guaranteed crit: _calculate_crit_chance returns 1.0 when
		##     the attacker has the shadow_step status.
		##
		## Self-buff target. Default duration 1 turn per the data.
		"shadow_step":
			var ss_duration: int = int(ability.get("duration", 1))
			for target in targets:
				if target and is_instance_valid(target) and target.is_alive:
					target.add_status("shadow_step", ss_duration)
					battle_log_message.emit("[color=cyan]%s vanishes into shadow![/color] (evade + guaranteed crit, %d turns)" % [target.combatant_name, ss_duration])
		"doom":
			var doom_countdown: int = int(ability.get("countdown", 3))
			for target in targets:
				_inflict_doom(target, doom_countdown)
		"volatility_up_self":
			if volatility:
				caster.add_buff("Leveraged", "volatility", stat_modifier, duration)
				var recoil_pct = ability.get("recoil_pct", 0.1)
				var recoil_dmg = int(caster.max_hp * recoil_pct)
				caster.take_damage(recoil_dmg, false)
				battle_log_message.emit("[color=gold]%s leverages their position![/color] (-%d HP recoil)" % [caster.combatant_name, recoil_dmg])
				_nudge_macro_volatility(0.02)
		"volatility_up_enemy":
			if volatility:
				for target in targets:
					if target and is_instance_valid(target) and target.is_alive:
						target.add_debuff("Overexposed", "volatility", stat_modifier, duration)
						battle_log_message.emit("[color=gold]%s is overexposed![/color]" % target.combatant_name)
				_nudge_macro_volatility(0.02)
		"volatility_down":
			if volatility:
				for target in targets:
					if target and is_instance_valid(target) and target.is_alive:
						target.add_buff("Hedged", "volatility", stat_modifier, duration)
						# Tick 238: bonus BBCode (hedge buff).
						battle_log_message.emit("[color=%s]%s is hedged![/color]" % [AccessibilityPalette.bonus_bbcode(), target.combatant_name])
		"press_the_edge":
			if volatility:
				var band = volatility.global_band
				var multipliers = [1.5, 2.5, 4.0, 6.0]
				var press_damage = int(caster.get_buffed_stat("magic", caster.magic) * multipliers[band])
				volatility.shift_band(-1)
				for target in targets:
					if target and is_instance_valid(target) and target.is_alive:
						var actual_damage = target.take_damage(press_damage, true)
						damage_dealt.emit(target, actual_damage, false, "", 1.0)
						battle_log_message.emit("[color=magenta]PRESS THE EDGE![/color] %s takes [color=yellow]%d[/color] damage! (Band consumed: %s)" % [target.combatant_name, actual_damage, VolatilitySystem.BAND_NAMES[band]])
				_nudge_macro_volatility(0.03)
		"forecast":
			if volatility:
				var band_name = volatility.get_band_name()
				var tail_pct = volatility.get_tail_event_pct()
				battle_log_message.emit("[color=gold]FORECAST: Band=%s, Tail=%.0f%%, Jitter=±%.1f[/color]" % [band_name, tail_pct, volatility.get_ctb_jitter()])
		"scan":
			_execute_scan_effect(caster, targets)
		"circuit_breaker":
			if volatility:
				volatility.shift_band(-1)
				caster.gain_ap(1)
				ap_granted.emit(caster, 1)
				# Tick 238: bonus BBCode (CIRCUIT BREAKER — band-reduce + AP gain).
				battle_log_message.emit("[color=%s]CIRCUIT BREAKER![/color] Band reduced, %s gains +1 AP" % [AccessibilityPalette.bonus_bbcode(), caster.combatant_name])
		"default_stance":
			# Tick 356: the `default` ability (Bravely Default-style
			# defensive stance) sets is_defending = true on the caster,
			# which take_damage already reads at line ~212 for 50% damage
			# reduction. Pre-fix no arm matched and the entire ability
			# fizzled: 0 MP cost, but no defending flag set, no log line.
			# The bp_gain field (Bravely Default's brave-points bank) is
			# not implemented yet — see Combat System Mutation in
			# CLAUDE.md — so we don't read it here. When BP lands, this
			# arm grows by one line.
			for target in targets:
				if target == null or not is_instance_valid(target) or not target.is_alive:
					continue
				target.is_defending = true
				battle_log_message.emit("[color=%s]%s takes a defensive stance![/color]" % [AccessibilityPalette.bonus_bbcode(), target.combatant_name])
		"dispel_one":
			# Tick 355: weaker variant of dispel — removes ONE random buff
			# or positive status from the target. Used by remove_element
			# (abilities.json: "Removes a random buff or positive effect
			# from the target"). Pre-fix no arm matched and every cast
			# silently fizzled. Pool combines active_buffs entries with
			# the same positive-status list dispel uses (tick 353).
			for target in targets:
				if target == null or not is_instance_valid(target) or not target.is_alive:
					continue
				# Build the candidate pool: each buff is one candidate;
				# each positive status the target currently has is one
				# candidate.
				var candidates: Array = []  # [{"type": "buff", "index": int} or {"type": "status", "name": String}]
				if "active_buffs" in target:
					for i in range(target.active_buffs.size()):
						if target.active_buffs[i] is Dictionary and Combatant.is_formation_stance(target.active_buffs[i]):
							continue
						candidates.append({"type": "buff", "index": i})
				for s in DISPEL_ONE_POSITIVE:
					if target.has_status(s):
						candidates.append({"type": "status", "name": s})
				if candidates.is_empty():
					battle_log_message.emit("[color=gray]%s had nothing to dispel.[/color]" % target.combatant_name)
					continue
				var pick: Dictionary = candidates[randi() % candidates.size()]
				var picked_label: String = ""
				if pick["type"] == "buff":
					# Buff index might have shifted? No — we built the
					# pool just now, no mutations between. Safe to index.
					var buff_data: Dictionary = target.active_buffs[pick["index"]]
					picked_label = StatusNames.buff_label(buff_data)
					target.active_buffs.remove_at(pick["index"])
					if target.has_method("recalculate_stats"):
						target.recalculate_stats()
				else:
					picked_label = StatusNames.display(pick["name"])
					target.remove_status(pick["name"])
				battle_log_message.emit("[color=%s]%s loses %s![/color]" % [AccessibilityPalette.penalty_bbcode(), target.combatant_name, picked_label])
		## Tick 407: negate_last_ability (rules_lawyer support ability).
		## "Invokes obscure rules that negate the last ability used
		## against it." Pre-fix fell through to `_:` push_warning.
		## Uses tick 406's last-cast tracker. Refunds the last cast's
		## MP cost AND consumes the tracker so a second cast can't
		## negate the same ability twice. If no recent cast exists,
		## surfaces a gray "nothing to cite" line.
		"negate_last_ability":
			if _last_ability_cast_id == "" or _last_ability_cast_caster == null or not is_instance_valid(_last_ability_cast_caster):
				battle_log_message.emit("[color=gray]%s invokes the rules... but there's nothing to cite.[/color]" % caster.combatant_name)
			else:
				var negated_ability: Dictionary = JobSystem.get_ability(_last_ability_cast_id) if JobSystem else {}
				var cost_refund: int = int(negated_ability.get("mp_cost", 0))
				if cost_refund > 0:
					_last_ability_cast_caster.restore_mp(cost_refund)
				battle_log_message.emit("[color=magenta]✦ %s negates %s's %s![/color]" % [caster.combatant_name, _last_ability_cast_caster.combatant_name, _ability_display_name(_last_ability_cast_id)])
				_last_ability_cast_id = ""
				_last_ability_cast_caster = null
		## Tick 405: break_mind_swap (release_binding ability — Time
		## Mage / Bossbinder release). Pre-fix the support effect fell
		## through to `_:` push_warning. Tick 404 introduced the
		## mind_swap status (applied by boss_control_swap meta_effect)
		## that this ability is supposed to remove — finally wirable
		## end-to-end. Removes mind_swap from the caster (target=self
		## per ability data) and any allies the caller passes; the
		## simple-loop handles both target_type=self and broader scopes.
		"break_mind_swap":
			for target in targets:
				if target and is_instance_valid(target) and target.has_status("mind_swap"):
					target.remove_status("mind_swap")
					## Tick 442: also clear the controller meta set by
					## boss_control_swap so a future hit on the released
					## boss doesn't redirect damage to a stale controller.
					if target.has_meta("_mind_swap_controller"):
						target.remove_meta("_mind_swap_controller")
					battle_log_message.emit("[color=cyan]%s breaks the mind swap![/color]" % target.combatant_name)
		## Tick 384: erase aliases dispel. Pre-fix null_touch
		## (effect=erase) fell through to the `_:` push_warning default
		## even though the description ("erases the target's existence
		## temporarily") matches dispel's strip-all-enhancements semantic
		## exactly. Sharing the case label drops both effect names into
		## the same code path with no behavioral divergence.
		"erase", "dispel":
			## Tick 353 gave dispel an arm here and named 7 abilities. SIX of them are typed `support`
			## and reach it; `void_breath` (Umbraxis, 28 MP, all_enemies) is typed `magic` and routes to
			## _apply_ability_status instead, as does `null_touch`'s `erase`. Both were still fizzling.
			## The body now lives in _dispel_target so the other route calls the same code, not a copy.
			for target in targets:
				if target == null or not is_instance_valid(target) or not target.is_alive:
					continue
				_dispel_target_and_log(target)

		"mp_restore_and_ap":
			# Tick 352: Bard's inspiring_melody (abilities.json line ~437)
			# uses this effect to restore MP + grant AP to all allies.
			# Pre-fix the effect had no handler — inspiring_melody fell
			# through to the `_:` push_warning default and the ability
			# silently fizzled. ap_gain defaults to 1 (matches the
			# canonical data), mp_restore_percent defaults to 5% so a
			# minimal {effect: "mp_restore_and_ap"} ability still does
			# something sensible.
			var mp_pct: float = float(ability.get("mp_restore_percent", 0.05))
			var ap_gain: int = int(ability.get("ap_gain", 1))
			for target in targets:
				if target and is_instance_valid(target) and target.is_alive:
					if mp_pct > 0.0 and "max_mp" in target:
						var mp_restored: int = int(target.max_mp * mp_pct)
						if mp_restored > 0 and target.has_method("restore_mp"):
							target.restore_mp(mp_restored)
					if ap_gain != 0 and target.has_method("gain_ap"):
						target.gain_ap(ap_gain)
			battle_log_message.emit("[color=%s]%s's inspiring melody rallies the party![/color] (+%d AP, +%d%% MP)" % [AccessibilityPalette.bonus_bbcode(), caster.combatant_name, ap_gain, int(mp_pct * 100)])
		"steal":
			## Tick 462: equipment.json special_effects.steal_bonus
			## (thiefs_glove authors 0.25). Pre-tick the field was
			## decoration — the glove gave the stat boost but not the
			## headline +25% steal success the name promised. Add the
			## bonus to the per-cast success rate. Clamp the sum at
			## 1.0 so a future stacked-glove build doesn't go above
			## 100% (the bound also dodges the > 1.0 randf check
			## becoming always-true edge).
			var effective_rate: float = _steal_success_rate(caster, success_rate)
			for target in targets:
				if target and is_instance_valid(target) and target.is_alive:
					if caster in player_party and target.has_meta("_robbed"):
						battle_log_message.emit("[color=gray]%s has nothing left to steal.[/color]" % target.combatant_name)
						steal_resolved.emit(caster, target, false)
						continue
					if _first_steal_guaranteed(target) or randf() < effective_rate:
						_award_steal(caster, target)
						steal_resolved.emit(caster, target, true)
						# Boss-specific steal_response (msg 2474): a successful steal against a target with a monsters.json steal_response definition triggers its mechanical effect exactly once per fight (Lockward's vault-crack = defense-break to 50%). Cowir-main's Option 2. Subsequent steals still succeed for gold; only the response is one-shot.
						_apply_steal_response(target)
					else:
						print("  → %s failed to steal from %s!" % [caster.combatant_name, target.combatant_name])
						battle_log_message.emit("[color=gray]%s couldn't steal anything from %s.[/color]" % [caster.combatant_name, target.combatant_name])
						steal_resolved.emit(caster, target, false)
						# A whiff, and it sounded the same as a success — BattleScene picks by effect name and cannot know which happened.
						if SoundManager:
							SoundManager.play_battle("attack_miss")
		"cleanse":
			## status_cured.ogg was composed and NOTHING played it: the cue is keyed `cured` while the
			## effect is named `cleanse`, so no status_<effect> lookup could ever reach it, and
			## BattleScene's arm played the generic buff instead (@cowir-story found the orphan).
			var any_cleansed := false
			for target in targets:
				if target and is_instance_valid(target) and target.is_alive:
					var cleansed: Array[String] = GroupCast.ailments_lifted(ability, target, ESUNA_AILMENTS)
					for status in cleansed:
						target.remove_status(status)
					if "doom" in cleansed:
						target.doom_counter = 0
					if cleansed.size() > 0:
						any_cleansed = true
						if Combatant.EMBER_BRAND in cleansed and _signature_speaker(Combatant.EMBER_BRAND) != null:
							_signature_say(_signature_speaker(Combatant.EMBER_BRAND), Combatant.EMBER_BRAND, "counter")
						battle_log_message.emit("[color=cyan]%s cleansed %s![/color] (%s)" % [caster.combatant_name, target.combatant_name, ", ".join(cleansed)])
					else:
						battle_log_message.emit("[color=gray]%s has no ailments to cleanse.[/color]" % target.combatant_name)
			## ONCE per cure ACTION, outside both loops — four ailments off two allies is one cure, and
			## a per-status cue would be four plays of which the 80 ms cooldown swallows three, so the
			## log would read "1" either way and only the SUPPRESSED trace could tell them apart.
			## Cued HERE rather than in BattleScene because this is the only place that knows whether
			## an ailment actually came off: a cure that cured nothing must not sound like one.
			if SoundManager:
				if any_cleansed:
					SoundManager.play_status("cured")
				else:
					SoundManager.play_battle("buff")
		"regen":
			## Tick 436: honor authored regen_per_turn override.
			## regenerate ability authors 40 (flat) but pre-fix the
			## regen-status tick in Combatant.update_buff_durations
			## was hardcoded to 5% max_hp. Always set the meta (even
			## to 0 when no override) so a previous regen with an
			## override doesn't leak into a subsequent regen without
			## one. Combatant's tick falls back to the 5% default
			## when the meta is 0.
			for target in targets:
				if target and is_instance_valid(target) and target.is_alive:
					target.add_status("regen", duration)
					if target.has_method("set_meta"):
						target.set_meta("_regen_per_turn", GroupCast.regen_per_turn(ability, target))
					# Tick 238: bonus BBCode (Regen buff).
					battle_log_message.emit("[color=%s]%s gains Regen![/color] (HP restore for %d turns)" % [AccessibilityPalette.bonus_bbcode(), target.combatant_name, duration])
		"attack_down":
			for target in targets:
				if target and is_instance_valid(target) and target.is_alive and _support_roll_lands(target, "attack_down", float(success_rate)):
					target.add_debuff("Weaken", "attack", stat_modifier, duration)
					# Tick 238: penalty BBCode (ATK debuff).
					battle_log_message.emit("[color=%s]%s is weakened![/color] (ATK -%d%% for %d turns)" % [AccessibilityPalette.penalty_bbcode(), target.combatant_name, int((1.0 - stat_modifier) * 100), duration])
		"speed_down":
			for target in targets:
				if target and is_instance_valid(target) and target.is_alive and _support_roll_lands(target, "speed_down", float(success_rate)):
					target.add_debuff("Slow", "speed", stat_modifier, duration)
					# Tick 238: penalty BBCode (SPD debuff).
					battle_log_message.emit("[color=%s]%s slows down![/color] (SPD -%d%% for %d turns)" % [AccessibilityPalette.penalty_bbcode(), target.combatant_name, int((1.0 - stat_modifier) * 100), duration])
		"all_stats_down":
			# Distinct effect names per stat — add_debuff keys on the effect
			# name and refreshes-in-place, so reusing one name would only
			# debuff a single stat.
			for target in targets:
				if target and is_instance_valid(target) and target.is_alive and _support_roll_lands(target, "all_stats_down", float(success_rate)):
					target.add_debuff("Despair (ATK)", "attack", stat_modifier, duration)
					target.add_debuff("Despair (DEF)", "defense", stat_modifier, duration)
					target.add_debuff("Despair (SPD)", "speed", stat_modifier, duration)
					target.add_debuff("Despair (MAG)", "magic", stat_modifier, duration)
					# Tick 238: penalty BBCode (Despair — all-stat debuff).
					battle_log_message.emit("[color=%s]%s sinks into Despair![/color] (all stats -%d%% for %d turns)" % [AccessibilityPalette.penalty_bbcode(), target.combatant_name, int((1.0 - stat_modifier) * 100), duration])
		"buff":
			# Generic stat buff (masterite_* family). Reads the stat field
			# from the ability dict; defaults to attack if unspecified.
			# threat_class threads through to the buff (empty = unclassified) so BattleScene's THREAT_CLASS_BUFFS visual can key off it — e.g. Counter Stance = "reprisal" gets the amber sigil (msg 2462).
			var buff_stat = str(ability.get("stat", "attack"))
			var threat_class: String = str(ability.get("threat_class", ""))
			for target in targets:
				if target and is_instance_valid(target) and target.is_alive:
					## Labelled per ABILITY, not "Empower". add_buff dedupes on the effect name, so one
					## shared label collapsed every masterite_* buff into a single entry keeping the
					## FIRST one's stat — and the arbiter's "do I have an attack buff?" and the
					## tempo's "do I have a speed buff?" could never be satisfied. Both re-cast their
					## stance every turn and never attacked.
					target.add_buff(str(ability.get("name", "Empower")), buff_stat, stat_modifier, duration, threat_class)
					battle_log_message.emit("[color=cyan]%s is empowered![/color] (%s +%d%% for %d turns)" % [target.combatant_name, buff_stat.to_upper(), int((stat_modifier - 1.0) * 100), duration])
		"debuff":
			# Generic stat debuff (masterite_* family). Reads the stat field
			# from the ability dict; defaults to attack if unspecified.
			var debuff_stat = str(ability.get("stat", "attack"))
			for target in targets:
				if target and is_instance_valid(target) and target.is_alive and _support_roll_lands(target, "debuff", float(success_rate)):
					## Per ABILITY, same reason as the buff arm above: add_debuff dedupes on the effect
					## name, so one shared "Sap" collapsed slow, time_tax and resource_cut into a
					## single entry keeping the first one's stat.
					target.add_debuff(str(ability.get("name", "Sap")), debuff_stat, stat_modifier, duration)
					battle_log_message.emit("[color=%s]%s is sapped![/color] (%s -%d%% for %d turns)" % [AccessibilityPalette.penalty_bbcode(), target.combatant_name, debuff_stat.to_upper(), int((1.0 - stat_modifier) * 100), duration])
		# Tick 351: added sleep/poison/burn/confuse/fear/silence/curse to
		# the simple-status arm. These are referenced by abilities.json
		# (lullaby's effect="sleep", etc.) but pre-fix the arm only
		# listed defensive/CC statuses (barrier/invisible/etc.) — every
		# offensive-status effect fell through to the `_:` push_warning
		# default and the casting ability silently fizzled. add_status
		# treats them all the same; the differentiation is in the
		# downstream consumers (take_damage wakes sleepers, DOT ticks
		# in update_buff_durations, has_status("blind") in miss math,
		# etc.).
		## Tick 379: added "static" to the simple-status arm. Pre-fix
		## static_field (effect="static", duration=3) fell through to
		## the `_:` push_warning default and silently fizzled. The
		## status is now applied via add_status; Combatant.update_buff_
		## durations sister-fix processes the lightning DOT tick.
		"storm_charging":
			# msg 2787 Voltharion gimmick: self-buff status. Distinct arm from the "afflicted with" simple-status pool because that emit is negatively-voiced — storm_charging is a TELEGRAPH the player is meant to see and Defer against. Log line names the counterplay explicitly.
			for target in targets:
				if target and is_instance_valid(target) and target.is_alive and randf() < success_rate:
					target.add_status(effect, duration)
					battle_log_message.emit("[color=yellow]⚡ %s gathers the storm! Its NEXT strike will be devastating — Defer to blunt it.[/color]" % target.combatant_name)
		"barrier", "invisible", "blind", "charm", "stun", "pacify", "evasion", "reflect", "physical_reflect", "prismatic_reflect", "magic_block", "sleep", "poison", "burn", "burning", "static", "confuse", "fear", "silence", "curse":
			# Simple status effects — applied as a named status the rest of
			# the battle engine can read via has_status(). Maps the data
			# effect string directly to the status name.
			for target in targets:
				if target and is_instance_valid(target) and target.is_alive and _status_arm_lands(target, str(effect), float(success_rate)):
					target.add_status(effect, duration)
					## Tick 186: prettify the effect name. Pre-fix the
					## multi-word ones (physical_reflect / prismatic_
					## reflect / magic_block) surfaced as raw snake_case
					## in the log. capitalize() alone only handles the
					## first letter; replace+capitalize gives proper
					## Title Case across all 11 listed effects.
					battle_log_message.emit("[color=cyan]%s is afflicted with %s![/color]" % [target.combatant_name, effect.replace("_", " ").capitalize()])
		"evasion_up":
			# Tick 350: dedicated arm for the "_up" variant used by
			# Rogue's smoke_bomb (jobs.json line 409) and any other
			# evasion-granting ability. Pre-fix this fell through to
			# the `_:` push_warning default and the rogue's signature
			# crowd-control did nothing — every smoke_bomb cast was a
			# silent fizzle. The "_up" variant maps to the canonical
			# "evasion" status name so _target_dodges_physical (line
			# 5017) actually fires the 60% dodge roll.
			for target in targets:
				if target and is_instance_valid(target) and target.is_alive and randf() < success_rate:
					target.add_status("evasion", duration)
					battle_log_message.emit("[color=cyan]%s gains Evasion![/color] (60%% dodge chance for %d turns)" % [target.combatant_name, duration])
		"summon_clone":
			# Effect audit 2026-07-03: clone_self authored effect=summon_clone
			# but the ability just consumed MP and played the animation —
			# "Forks a copy of itself" delivered zero forks. Reuse the
			# existing monster_summoned signal (BattleScene handles sprite +
			# party plumbing) with the caster's stored monster_type.
			# Once-per-battle is per combatant, and the copy is born with Clone Self, so the field ceiling is what stops the chain.
			if caster != null and is_instance_valid(caster) and caster.has_meta("monster_type"):
				if _alive_enemy_count() >= MAX_FIELD_ENEMIES:
					battle_log_message.emit("[color=gray]%s tries to fork, but there is no room on the field.[/color]" % caster.combatant_name)
				else:
					var clone_type: String = str(caster.get_meta("monster_type"))
					monster_summoned.emit(clone_type, caster)
					battle_log_message.emit("[color=purple]%s forks a copy of itself![/color]" % caster.combatant_name)
					print("  → %s summons a clone (%s)" % [caster.combatant_name, clone_type])
		## mimic_ability authors type=support, so it routes here — tick 406 put copy_last_ability in _execute_meta_ability's meta_effect match, which a type=support ability never reaches.
		"copy_last_ability":
			_replay_last_ability(caster, targets)
		_:
			# Authored-but-unimplemented support effect (dispel,
			# random_stat_change, adapt_resistance, etc.).
			# These need bespoke handling — make the gap LOUD (push_warning)
			# so it shows up in CI/test runs rather than silently no-opping.
			# (Silent failure is the project's canonical worst failure class.)
			print("  → Unhandled support effect: %s" % effect)
			push_warning("BattleManager._execute_support_ability: unhandled support effect '%s' (ability '%s') applied no mechanical change" % [effect, ability.get("id", "?")])

	## Tick 433: secondary_effect handler. 9 abilities author a
	## follow-up debuff/status on top of their primary effect (enrage's
	## attack_up + defense_down tradeoff, web_shot's speed_down +
	## stun chance, etc.). Pre-fix none were read — every secondary
	## was silently dropped, so enrage was a free 2.0x attack buff
	## with no defense penalty, web_shot only slowed without the
	## stun, howl never frightened any enemies, and so on.
	_apply_secondary_effect(caster, ability, targets)

	## Tick 435: next_attack_multiplier stored on caster meta for the
	## basic-attack path to consume. burrow authors 1.5 — emerge
	## from underground for 1.5x damage. Pre-fix the field was
	## authored but no code read it.
	var nam: float = float(ability.get("next_attack_multiplier", 0.0))
	if nam > 0.0 and caster != null and is_instance_valid(caster):
		caster.set_meta("_next_attack_multiplier", nam)


## Tick 433: secondary_effect dispatcher. Applies the authored
## secondary effect to either secondary_target (e.g. "all_enemies"
## on howl) or the original primary targets. Probability-gated by
## secondary_chance (default 1.0). Maps stat_up/stat_down strings
## to add_buff/add_debuff; other names (fear, stun, etc.) route
## through add_status.
const _SECONDARY_STAT_BUFF_MAP: Dictionary = {
	"attack_up":  ["attack",  "Secondary Attack Up"],
	"defense_up": ["defense", "Secondary Defense Up"],
	"magic_up":   ["magic",   "Secondary Magic Up"],
	"speed_up":   ["speed",   "Secondary Speed Up"],
	"magic_defense_up": ["magic_defense", "Secondary Magic Defense Up"],
}
const _SECONDARY_STAT_DEBUFF_MAP: Dictionary = {
	"attack_down":  ["attack",  "Secondary Attack Down"],
	"defense_down": ["defense", "Secondary Defense Down"],
	"magic_down":   ["magic",   "Secondary Magic Down"],
	"speed_down":   ["speed",   "Secondary Speed Down"],
	"magic_defense_down": ["magic_defense", "Secondary Magic Defense Down"],
}


## Scan reveals a live enemy's elemental intel for the rest of the battle — the
## in-the-moment counterpart to the bestiary's defeat-gated reveal. Flags each
## target with the intel_revealed meta the enemy panel reads (BattleUIManager
## ._enemy_intel_hint); no damage — the MP + 1 AP were already spent upstream.
func _execute_scan_effect(caster: Combatant, targets: Array) -> void:
	var hit := false
	for t in targets:
		if t is Combatant and t.is_alive:
			t.set_meta("intel_revealed", true)
			hit = true
			if BestiarySystem.records(t):
				BestiarySystem.mark_seen(str(t.get_meta("monster_type")))
			battle_log_message.emit("[color=#88ccff]🔍 %s scans %s — weaknesses exposed![/color]" % [caster.combatant_name, t.combatant_name])
	if not hit:
		battle_log_message.emit("[color=gray]%s's scan finds nothing to read.[/color]" % caster.combatant_name)


func _apply_secondary_effect(caster: Combatant, ability: Dictionary, primary_targets: Array) -> void:
	var sec_effect: String = str(ability.get("secondary_effect", ""))
	if sec_effect == "":
		return
	var sec_chance: float = clampf(float(ability.get("secondary_chance", 1.0)), 0.0, 1.0)
	if sec_chance <= 0.0:
		return
	# Sides are the caster's. A fixed enemy_party makes a wolf's howl frighten its own pack.
	var sec_target_tag: String = str(ability.get("secondary_target", ""))
	var sec_targets: Array = []
	var caster_is_player: bool = caster != null and caster in player_party
	var foes: Array = enemy_party if caster_is_player else player_party
	var allies: Array = player_party if caster_is_player else enemy_party
	match sec_target_tag:
		"all_enemies":
			for e in foes:
				if e is Combatant and e.is_alive:
					sec_targets.append(e)
		"all_allies":
			for a in allies:
				if a is Combatant and a.is_alive:
					sec_targets.append(a)
		"self":
			if caster != null and caster.is_alive:
				sec_targets.append(caster)
		_:
			# Default: re-use the primary target list.
			for t in primary_targets:
				if t is Combatant and t.is_alive:
					sec_targets.append(t)
	if sec_targets.is_empty():
		return
	var sec_modifier: float = float(ability.get("secondary_modifier", 0.7))
	var sec_duration: int = int(ability.get("duration", 3))
	for t in sec_targets:
		## Buffs keep the raw chance. Named debuffs, silences, and ailments read the ring.
		var roll: float = sec_chance
		if support_effect_is_harmful(sec_effect):
			roll = _resisted_support_chance(t, sec_chance)
		if roll <= 0.0 or randf() >= roll:
			continue
		if _SECONDARY_STAT_BUFF_MAP.has(sec_effect):
			var bentry: Array = _SECONDARY_STAT_BUFF_MAP[sec_effect]
			t.add_buff(bentry[1], bentry[0], sec_modifier, sec_duration)
			battle_log_message.emit("[color=cyan]%s gains secondary %s![/color]" % [t.combatant_name, bentry[0].to_upper()])
		elif _SECONDARY_STAT_DEBUFF_MAP.has(sec_effect):
			var dentry: Array = _SECONDARY_STAT_DEBUFF_MAP[sec_effect]
			t.add_debuff(dentry[1], dentry[0], sec_modifier, sec_duration)
			_effect_landed += 1  # Subset Drain weakens magic even when its attack-down misses
			battle_log_message.emit("[color=magenta]%s suffers secondary %s![/color]" % [t.combatant_name, dentry[0].to_upper()])
		else:
			# Status effect (fear, stun, poison, etc.) — let downstream
			# consumers gate on the name via has_status.
			t.add_status(sec_effect, sec_duration)
			battle_log_message.emit("[color=cyan]%s is afflicted with %s![/color]" % [t.combatant_name, StatusNames.display(sec_effect)])


## Mimic's replay, shared by both dispatches so it cannot be reachable from only one.
func _replay_last_ability(caster: Combatant, targets: Array) -> void:
	if _last_party_cast_id == "":
		battle_log_message.emit("[color=gray]%s reaches for a memory... but there's nothing to mimic yet.[/color]" % caster.combatant_name)
		return
	var copied: String = _last_party_cast_id
	battle_log_message.emit("[color=magenta]✦ %s mimics %s![/color]" % [caster.combatant_name, _ability_display_name(copied)])
	## Mimic is self-targeted, so its own targets would aim a copied attack at the mimic: aim by the copied ability instead.
	var allies: Array = player_party if caster in player_party else enemy_party
	var foes: Array = enemy_party if caster in player_party else player_party
	_execute_ability(caster, copied, replay_targets(caster, JobSystem.get_ability(copied), allies, foes), false, true)


## A meta ability applies its status HERE, not through an action the cue dispatch can see:
## BattleScene keys on ability.effect and four of these arms carry none, so status_mind_swap /
## status_controlled / status_permakilled were authored, on disk, and never once played. The cue
## is centralised rather than the APPLICATION, because two guards derive the engine's status set
## from the quoted-literal application shape, and wrapping it made them report the opposite of
## the truth. Do not write that shape in prose here: a guard scans this file for it and a comment
## naming one invents a status (measured — my first wording added a phantom called `literal`).
func _cue_status(status: String) -> void:
	if SoundManager:
		SoundManager.play_status(status)


func _execute_meta_ability(caster: Combatant, ability: Dictionary, targets: Array) -> void:
	var meta_effect = ability.get("meta_effect", "")
	var corruption_risk = ability.get("corruption_risk", 0.0)
	var corruption_amount = ability.get("corruption_amount", 0.0)

	## Tick 172: every meta branch now emits battle_log_message.
	## Meta abilities are reality manipulation (Scriptweaver / Time
	## Mage / Necromancer / Bossbinder) — they should feel DRAMATIC
	## in the log, not silent. Pre-fix EVERY branch only printed to
	## debug console; player saw nothing in the visible log even as
	## save state mutated. Magenta palette matches the META category
	## color (AbilitiesMenu META_COLOR, ItemsMenu META_COLOR from
	## the tick 137/138 color audit).
	match meta_effect:
		"formula_modification":
			# Honest atmospherics until the formula-rewrite design lands: the editor opens, the formulas resist, the corruption is real
			print("  → %s opens the formula editor..." % caster.combatant_name)
			battle_log_message.emit("[color=magenta]✦ %s opens the formula editor... the formulas RESIST. Version lock. The attempt is logged.[/color]" % caster.combatant_name)
			GameState.add_corruption(corruption_risk)
		"constant_modification":
			# The flagship promise, finally real: turn ONE tunable dial ±10% (clamped 0.5..2.0). modify_constant adds delta-proportional corruption on top of the cast risk.
			var dials: Array = ["exp_multiplier", "gold_multiplier", "damage_multiplier", "healing_multiplier", "drop_rate_multiplier", "encounter_rate"]
			var dial: String = dials[randi() % dials.size()]
			var old_v: float = float(GameState.game_constants.get(dial, 1.0))
			var new_v: float = clampf(old_v * (1.1 if randf() < 0.5 else 0.9), 0.5, 2.0)
			GameState.modify_constant(dial, new_v)
			print("  → %s modified %s: %.2f → %.2f" % [caster.combatant_name, dial, old_v, new_v])
			battle_log_message.emit("[color=magenta]✦ %s reaches into the constants: %s  %.2f → %.2f[/color]" % [caster.combatant_name, dial, old_v, new_v])
			GameState.add_corruption(corruption_risk)
		"code_inspection":
			# Actually reveal something: the speed-sorted execution order, buffed stats included
			var order: Array = []
			for c in player_party + enemy_party:
				if c and is_instance_valid(c) and c.is_alive:
					order.append(c)
			order.sort_custom(func(a, b): return a.get_buffed_stat("speed", a.speed) > b.get_buffed_stat("speed", b.speed))
			var names: PackedStringArray = []
			for c in order:
				names.append("%s(%d)" % [c.combatant_name, c.get_buffed_stat("speed", c.speed)])
			print("  → [META] Execution order: %s" % " → ".join(names))
			battle_log_message.emit("[color=magenta]✦ %s reads the battle code. Execution order: %s[/color]" % [caster.combatant_name, " → ".join(names)])
		## Tick 396: alias "rewind_turn" to the same rewind path.
		## Pre-fix the rewind_turn meta_effect (used by rewind_turn
		## ability — Time Mage advanced) fell through to `_:`
		## push_warning. Mechanically rewind_turn IS time_rewind from
		## the engine's perspective — both restore the previous save
		## state. The narrative distinction (one turn vs deeper rewind)
		## lives in the dialogue / ability description, not the
		## engine. Sharing the case label drops both effect names into
		## the same code path.
		"time_rewind", "rewind_turn":
			print("  → %s attempts to rewind time..." % caster.combatant_name)
			if GameState.rewind_to_previous_save():
				print("  → [META] Time has been rewound!")
				battle_log_message.emit("[color=magenta]✦ %s rewinds time![/color]" % caster.combatant_name)
			else:
				print("  → [META] No previous save state to rewind to")
				battle_log_message.emit("[color=gray]%s reaches for the timeline... but no rewind point exists.[/color]" % caster.combatant_name)
		"add_corruption":
			print("  → %s channels corrupted power!" % caster.combatant_name)
			battle_log_message.emit("[color=magenta]✦ %s channels corrupted power![/color]" % caster.combatant_name)
			GameState.add_corruption(corruption_amount)
			_execute_magic_ability(caster, ability, targets)
		## Tick 408: recursive_summon (Summoner meta ability).
		## "Summon another Summoner who summons another... (up to 3
		## deep). Exponential power!" Pre-fix the meta_effect fell
		## through to `_:` push_warning. 45 MP wasted.
		##
		## Implementation: count existing "Recursive Summon N" buffs;
		## each cast adds the next stack up to max_depth. Distinct
		## effect names so add_buff doesn't refresh-in-place — three
		## separate 2.0x buffs on magic stack multiplicatively in
		## get_buffed_stat (capped at 4x base by the existing clamp,
		## matching the engine's overall power ceiling).
		"recursive_summon":
			var max_depth: int = int(ability.get("max_depth", 3))
			var per_stack_mult: float = float(ability.get("damage_multiplier", 2.0))
			var stack_duration: int = int(ability.get("duration", 3))
			var existing_stacks: int = 0
			if "active_buffs" in caster:
				for b in caster.active_buffs:
					if str(b.get("effect", "")).begins_with("Recursive Summon"):
						existing_stacks += 1
			if existing_stacks >= max_depth:
				battle_log_message.emit("[color=gray]The spiral collapses on itself — no further recursion.[/color]")
			else:
				var new_stack: int = existing_stacks + 1
				caster.add_buff("Recursive Summon %d" % new_stack, "magic", per_stack_mult, stack_duration)
				battle_log_message.emit("[color=magenta]✦ %s summons another summoner![/color] (stack %d/%d, MAG ×%.1f for %d turns)" % [caster.combatant_name, new_stack, max_depth, per_stack_mult, stack_duration])
		## Tick 406: copy_last_ability (mimic_ability). Replay the last
		## ability cast by ANY combatant this battle. Pre-fix fell
		## through to `_:` push_warning — 10 MP burned, no copy.
		## _execute_ability tracks _last_ability_cast_id, skipping
		## mimic_ability itself so a mimic-of-a-mimic doesn't recurse;
		## the mimic still reads the prior cast.
		"copy_last_ability":
			_replay_last_ability(caster, targets)
		## Tick 404: batch-wire 5 flag-write meta_effects so the casts
		## stop silently fizzling. Actual mechanical implementations
		## live downstream; this tick writes the canonical flags +
		## battle_log so the player sees the cast fire AND so future
		## consumers have a clean signal to read.
		"auto_rewind_on_death":
			# Temporal Shield: 1-shot auto-rewind protection on party wipe.
			if GameState and "game_constants" in GameState:
				GameState.game_constants["meta_auto_rewind_pending"] = true
			battle_log_message.emit("[color=magenta]✦ %s arms the temporal shield![/color] (next wipe → rewind)" % caster.combatant_name)
		"auto_solve_puzzle":
			# Bypass Puzzle: flag the next puzzle to auto-solve.
			if GameState and "game_constants" in GameState:
				GameState.game_constants["meta_auto_solve_puzzle_pending"] = true
			battle_log_message.emit("[color=magenta]✦ %s primes the puzzle bypass.[/color]" % caster.combatant_name)
		"boss_control_swap":
			# Mind Swap: applies a "mind_swap" status on the target so the
			# release_binding ability (effect=break_mind_swap, sister tick
			# candidate) has something to release. Also applies the
			# authored corruption_risk per the boss-control gamble design.
			for target in targets:
				if target and is_instance_valid(target) and target.is_alive:
					target.add_status("mind_swap", int(ability.get("duration", 5)))
					_cue_status("mind_swap")
					## Tick 442: stash the controller so the
					## shared_damage passive (boss_damage_share
					## meta_effect) can find them when the boss takes
					## damage. set_meta is per-instance, lives until
					## release_binding clears the status or the battle
					## ends (Combatants are freed by the scene tree).
					target.set_meta("_mind_swap_controller", caster)
					battle_log_message.emit("[color=magenta]✦ %s mind-swaps with %s![/color]" % [caster.combatant_name, target.combatant_name])
			GameState.add_corruption(corruption_risk)
		"create_restore_point":
			## Tick 412: actually create the restore point via the
			## existing record_history_checkpoint helper. Pre-fix
			## (tick 404) only set a meta_restore_point_pending flag
			## with no consumer — burning 35 MP for a flag that
			## nothing read. record_history_checkpoint(true) bypasses
			## the rewind_enabled gate (the meta ability IS the
			## override), pushes a snapshot onto save_history, and
			## becomes the next rewind_to_previous_save target.
			## Flag is kept for downstream awareness (e.g. UI badges).
			var checkpointed: bool = false
			if GameState and GameState.has_method("record_history_checkpoint"):
				checkpointed = GameState.record_history_checkpoint(true)
			if GameState and "game_constants" in GameState:
				GameState.game_constants["meta_restore_point_pending"] = true
			if checkpointed:
				battle_log_message.emit("[color=magenta]✦ %s anchors a restore point.[/color]" % caster.combatant_name)
			else:
				battle_log_message.emit("[color=gray]%s reaches for a restore point... but the timeline refuses.[/color]" % caster.combatant_name)
		"full_boss_control":
			# Control Override: apply a "controlled" status on the target
			# for the authored duration. Downstream AI path can read it
			# and yield turn choice to the player.
			for target in targets:
				if target and is_instance_valid(target) and target.is_alive:
					target.add_status("controlled", int(ability.get("duration", 1)))
					_cue_status("controlled")
					battle_log_message.emit("[color=magenta]✦ %s overrides %s's control![/color]" % [caster.combatant_name, target.combatant_name])
			GameState.add_corruption(corruption_risk)
		"ng_plus_warp":
			# NG+ Warp: flag for the world-warp UI. Pure marker for now.
			if GameState and "game_constants" in GameState:
				GameState.game_constants["meta_ng_plus_warp_pending"] = true
			battle_log_message.emit("[color=magenta]✦ %s opens the NG+ warp.[/color]" % caster.combatant_name)
		## Tick 403: dungeon_skip (Skiptrotter warp_to_boss ability).
		## "Skip the dungeon and warp directly to the boss room.
		## Missed loot!" Pre-fix the meta_effect fell through to `_:`
		## push_warning. Writes meta_dungeon_skip_pending flag that
		## future dungeon-warp wiring can read on next exploration
		## return. Penalty (no_dungeon_loot) is documented in the
		## ability data but enforcement lives in the warp implementation
		## (a future tick).
		"dungeon_skip":
			if GameState and "game_constants" in GameState:
				GameState.game_constants["meta_dungeon_skip_pending"] = true
			print("  → %s ruptures dungeon space!" % caster.combatant_name)
			battle_log_message.emit("[color=magenta]✦ %s warps past the dungeon — boss room ahead.[/color]" % caster.combatant_name)
		## Tick 402: sequence_break (Skiptrotter sequence_break
		## ability). Pre-fix the meta_effect fell through to `_:`
		## push_warning. Mechanically: writes a meta_sequence_break
		## flag that future world-warp paths can read, and applies the
		## authored corruption_risk (sequence-breaking is dangerous —
		## that's the design payoff). The actual world-skip
		## implementation lives in a future tick; this tick stops the
		## silent fizzle and surfaces the cast.
		"sequence_break":
			if GameState and "game_constants" in GameState:
				GameState.game_constants["meta_sequence_break_pending"] = true
			print("  → %s ruptures the sequence!" % caster.combatant_name)
			battle_log_message.emit("[color=magenta]✦ %s breaks the intended sequence — reality glitches.[/color]" % caster.combatant_name)
			GameState.add_corruption(corruption_risk)
		## Tick 402: autobattle_editor (Scriptweaver create_autobattle_
		## script ability). "Open the autobattle scripting interface
		## mid-battle." Pre-fix the meta_effect fell through to `_:`
		## push_warning. Sets meta_autobattle_editor_requested flag
		## that BattleScene can poll between turns to surface the
		## editor overlay. Actual overlay wiring is downstream; this
		## tick stops the silent fizzle and gives BattleScene a hook.
		"autobattle_editor":
			if GameState and "game_constants" in GameState:
				GameState.game_constants["meta_autobattle_editor_requested"] = true
			print("  → %s pulls open the autobattle editor!" % caster.combatant_name)
			battle_log_message.emit("[color=magenta]✦ %s opens the autobattle editor — script the next sequence.[/color]" % caster.combatant_name)
			## Tick 409: emit the immediate-hook signal so BattleScene
			## can surface the editor without having to poll the flag.
			meta_autobattle_editor_requested.emit(caster)
		## Tick 401: skip_dialogue (Skiptrotter skip_cutscene ability).
		## Pre-fix the meta_effect fell through to `_:` push_warning.
		## Sets game_constants.meta_skip_next_cutscene = true; GameLoop
		## consumes the flag when picking the next pending cutscene
		## (in a follow-up wiring or via a future check) — for now the
		## flag write itself documents the intent and the toast lands
		## so the player sees their ability fire. The actual skip
		## consumption is a downstream concern; this tick stops the
		## silent fizzle and writes the flag that downstream paths
		## can read.
		"skip_dialogue":
			if GameState and "game_constants" in GameState:
				GameState.game_constants["meta_skip_next_cutscene"] = true
			print("  → %s skips the dialogue queue!" % caster.combatant_name)
			battle_log_message.emit("[color=magenta]✦ %s skips the next cutscene![/color]" % caster.combatant_name)
		## Tick 400: reverse_permadeath (Time Mage undo_death ability).
		## "Undo a permanent death". Pre-fix the meta_effect fell
		## through to `_:` push_warning — the 40-MP rescue was a
		## complete no-op. Mechanically: remove permakilled status +
		## revive at 50% max HP, mirroring revival ability shape.
		## target_type=dead_ally filters to dead allies; the for-loop
		## guards on `not is_alive` for the revive (vs the alive guard
		## the kill effects use).
		"reverse_permadeath":
			for target in targets:
				if target == null or not is_instance_valid(target):
					continue
				if target.is_alive:
					continue  # the ability filters target_type=dead_ally; defensive
				# Remove permakilled marker so the death isn't re-applied.
				if "permakilled" in target.status_effects:
					target.remove_status("permakilled")
				target.revive(int(target.max_hp * 0.5))
				var grind: Node = get_node_or_null("/root/AutogrindSystem")
				if grind != null and grind.has_method("release_staked_permadeath"):
					grind.release_staked_permadeath(target.combatant_name)
				healing_done.emit(target, target.current_hp)
				battle_log_message.emit("[color=magenta]✦ %s undoes %s's death![/color]" % [caster.combatant_name, target.combatant_name])
		## Tick 399: mutual_permadeath (Bossbinder's mutual_destruction
		## ability). "Kill both you and the bound boss instantly.
		## Permanent. No takebacks." Pre-fix the meta_effect fell
		## through to `_:` push_warning — the 99-MP terminal sacrifice
		## did absolutely nothing. Mirrors permanent_death's mechanic
		## but applies to caster as well as targets.
		"mutual_permadeath":
			print("  → %s casts MUTUAL DESTRUCTION!" % caster.combatant_name)
			battle_log_message.emit("[color=magenta]✦ %s casts MUTUAL DESTRUCTION![/color]" % caster.combatant_name)
			# Caster dies + permakilled.
			if caster != null and is_instance_valid(caster) and caster.is_alive:
				caster.die()
				caster.add_status("permakilled")
				_cue_status("permakilled")
				battle_log_message.emit("[color=%s]☠ %s has been PERMANENTLY KILLED![/color]" % [AccessibilityPalette.penalty_bbcode(), caster.combatant_name])
			# Targets die + permakilled (same shape as permanent_death).
			for target in targets:
				if target and is_instance_valid(target) and target.is_alive:
					target.die()
					target.add_status("permakilled")
					_cue_status("permakilled")
					battle_log_message.emit("[color=%s]☠ %s has been PERMANENTLY KILLED![/color]" % [AccessibilityPalette.penalty_bbcode(), target.combatant_name])
			GameState.add_corruption(corruption_risk)
		## Tick 398: corrupt_save (save_deletion ability — boss-only
		## terror move). Pre-fix the meta_effect fell through to `_:`
		## push_warning, so a boss using this ability had no real
		## consequence beyond its damage_multiplier=3.0 magic damage
		## (which routes via the add_corruption sister branch since
		## save_deletion is target=all_enemies). The corruption_amount
		## (0.5 — half a corruption point in one cast) was authored but
		## never applied. Wire it through GameState.add_corruption,
		## which clamps to [0, 1] and fires save_corrupted on increase.
		## Damage doesn't fire here — the save_deletion ability also
		## carries damage_multiplier=3.0, and the magic-damage path is
		## the right home for that. This arm is for the corruption
		## side-effect only.
		"corrupt_save":
			print("  → %s attempts to delete the save..." % caster.combatant_name)
			battle_log_message.emit("[color=magenta]✦ %s threatens save corruption![/color]" % caster.combatant_name)
			GameState.add_corruption(corruption_amount)
		## Tick 397: create_save (Time Mage quicksave ability). Pre-fix
		## the meta_effect fell through to push_warning even though the
		## ability description literally says "Create a quicksave during
		## battle". SaveSystem.quick_save / save_game block during
		## battle via can_quick_save — this is the meta-job override.
		## Routed through the new SaveSystem.force_quick_save which
		## bypasses the gate, writes to QUICK_SAVE_SLOT (matches normal
		## quicksave's slot choice), and self-clears the bypass flag.
		"create_save":
			print("  → %s rewinds reality to fork a save..." % caster.combatant_name)
			var save_system: Node = get_node_or_null("/root/SaveSystem")
			if save_system != null and save_system.has_method("force_quick_save"):
				var ok: bool = save_system.force_quick_save()
				if ok:
					battle_log_message.emit("[color=magenta]✦ %s forks a quicksave![/color]" % caster.combatant_name)
				else:
					battle_log_message.emit("[color=gray]%s reaches for a save slot... but the timeline refuses.[/color]" % caster.combatant_name)
			else:
				push_warning("[BattleManager] create_save meta_effect: SaveSystem unavailable")
		## Tick 396: force_weak_attack — applies attack debuff to target.
		## boss_puppet ability uses this. Maps to existing add_debuff
		## on "attack" stat with default 0.5x for 3 turns.
		"force_weak_attack":
			var fw_mod: float = float(ability.get("stat_modifier", 0.5))
			var fw_dur: int = int(ability.get("duration", 3))
			for target in targets:
				if target and is_instance_valid(target) and target.is_alive:
					target.add_debuff("Forced Weak", "attack", fw_mod, fw_dur)
					battle_log_message.emit("[color=magenta]✦ %s forces %s into a weak attack![/color] (ATK -%d%% for %d turns)" % [caster.combatant_name, target.combatant_name, int((1.0 - fw_mod) * 100), fw_dur])
		## Tick 396: time_stop — applies stun for the ability's duration (time_stop authors 2).
		## Time Mage's time_stop ability uses this. Stun status already
		## has engine support (CC arm in support effects).
		"time_stop":
			var ts_dur: int = int(ability.get("duration", 1))
			for target in targets:
				if target and is_instance_valid(target) and target.is_alive:
					target.add_status("stun", ts_dur)
					_cue_status("stun")
					battle_log_message.emit("[color=magenta]✦ Time stops for %s![/color] (stunned for %d turns)" % [target.combatant_name, ts_dur])
		"permanent_death":
			print("  → %s casts PERMAKILL!" % caster.combatant_name)
			battle_log_message.emit("[color=magenta]✦ %s casts PERMAKILL![/color]" % caster.combatant_name)
			for target in targets:
				if target and is_instance_valid(target) and target.is_alive:
					target.die()
					target.add_status("permakilled")
					_cue_status("permakilled")
					# permakill's second promise: the SPECIES never spawns again (enemies only — PCs carry no monster_type)
					var pk_type: String = str(target.get_meta("monster_type", "")) if target.has_meta("monster_type") else ""
					if pk_type != "" and GameState and not pk_type in GameState.permakilled_monster_types:
						GameState.permakilled_monster_types.append(pk_type)
						## Named from its data, as its panel names it: "cartographer_wraith".capitalize() read "The Cartographer Wraith species", and a The-name doubled its article.
						var pk_name := _monster_display_name(pk_type)
						battle_log_message.emit("[color=magenta]%s%s species has been UNWRITTEN. It will not respawn.[/color]" % ["" if pk_name.begins_with("The ") else "The ", pk_name])
					print("  → %s has been PERMANENTLY KILLED!" % target.combatant_name)
					# Tick 238: penalty BBCode (permadeath).
					battle_log_message.emit("[color=%s]☠ %s has been PERMANENTLY KILLED![/color]" % [AccessibilityPalette.penalty_bbcode(), target.combatant_name])
			GameState.add_corruption(corruption_risk)
		_:
			# Loud-fail symmetry with _execute_support_ability (line ~3026):
			# a typo'd meta_effect in abilities.json used to silently consume
			# AP and do nothing — print-only feedback never reached CI or
			# the unit test suite. push_warning surfaces it in GUT runs and
			# during runtime audit logs so the gap gets fixed instead of
			# shipped.
			print("  → Unknown meta effect: %s" % meta_effect)
			push_warning("BattleManager._execute_meta_ability: unknown meta_effect '%s' (ability '%s') applied no mechanical change" % [meta_effect, ability.get("id", "?")])


## One escape try per round (Flee's own odds, refused in a boss fight); everyone else heals the weakest ally if they can, else Defers.
func _retreat_action(combatant: Combatant, alive_allies: Array) -> Dictionary:
	if escape_allowed and _retreat_escape_round != current_round:
		_retreat_escape_round = current_round
		return {"type": "retreat", "combatant": combatant, "speed": _compute_action_speed(combatant, "defer")}
	var weakest: Combatant = null
	for a in alive_allies:
		if a is Combatant and (weakest == null or a.get_hp_percentage() < weakest.get_hp_percentage()):
			weakest = a
	if weakest != null and weakest.current_hp < weakest.max_hp:
		for ability_id in combatant.get_known_abilities():
			var ab: Dictionary = JobSystem.get_ability(str(ability_id))
			if str(ab.get("type", "")) == "healing" and str(ab.get("target_type", "")) in ["single_ally", "all_allies"] \
					and JobSystem.can_use_ability(combatant, str(ability_id)):
				var t: Array[Combatant] = [weakest]
				return {"type": "ability", "combatant": combatant, "ability_id": str(ability_id), "targets": t,
					"speed": _compute_action_speed(combatant, "ability")}
	return {"type": "defer", "combatant": combatant, "speed": _compute_action_speed(combatant, "defer")}


func _execute_escape_ability(caster: Combatant, ability: Dictionary) -> void:
	## Tick 172: every branch now emits battle_log_message. Pre-fix
	## the player tried to escape and saw NOTHING in the visible log
	## — only print() to debug console. The escape result is one of
	## the most important per-turn outcomes; player needs to see it.
	if not escape_allowed:
		print("  → Cannot escape from this battle!")
		battle_log_message.emit("[color=gray]Cannot escape from this battle![/color]")
		return

	# smoke_bomb's description promises "guarantee escape" — honor the authored field instead of rolling
	var success_rate = 1.0 if bool(ability.get("guaranteed_escape", false)) else ability.get("success_rate", 0.5)
	if randf() < success_rate:
		print("  → %s escaped successfully!" % caster.combatant_name)
		# Tick 237: bonus BBCode (escape = positive outcome).
		battle_log_message.emit("[color=%s]%s escaped successfully![/color]" % [AccessibilityPalette.bonus_bbcode(), caster.combatant_name])
		end_battle(false)
	else:
		print("  → %s failed to escape!" % caster.combatant_name)
		battle_log_message.emit("[color=gray]%s failed to escape.[/color]" % caster.combatant_name)


## MP a restore ability gives each recipient before the max-MP clamp. The executor and the Advance
## queue's budget both read this, so a queued Channel credits exactly what it will restore.
func _mp_restore_amount(ability: Dictionary) -> int:
	return int(ability.get("mp_amount", 5))


func _execute_mp_restore_ability(caster: Combatant, ability: Dictionary, targets: Array = []) -> void:
	"""Free-Move MP restore: honors ability.target_type (self / single_ally / all_allies)."""
	var amount: int = _mp_restore_amount(ability)
	var target_type: String = ability.get("target_type", "self")
	var recipients: Array[Combatant] = []
	match target_type:
		"all_allies":
			for ally in player_party:
				if ally and is_instance_valid(ally) and ally.is_alive:
					recipients.append(ally)
		"single_ally":
			for t in targets:
				if is_instance_valid(t) and t is Combatant and t.is_alive:
					recipients.append(t)
			if recipients.is_empty():
				recipients.append(caster)
		_:
			recipients.append(caster)
	var any_restored := false
	for r in recipients:
		var before: int = r.current_mp
		r.current_mp = min(r.max_mp, r.current_mp + amount)
		var restored: int = r.current_mp - before
		if restored <= 0:
			continue  # already full — skip the "+0 MP" popup/log noise (Riff on a full party spammed these)
		any_restored = true
		print("  → %s restores %d MP for %s" % [caster.combatant_name, restored, r.combatant_name])
		battle_log_message.emit("[color=aqua]%s restores [color=cyan]%d MP[/color] for [color=white]%s[/color][/color]" % [caster.combatant_name, restored, r.combatant_name])
		mp_restored.emit(r, restored)
	if not any_restored:
		battle_log_message.emit("[color=gray]%s's MP restore fizzles — everyone's already full.[/color]" % caster.combatant_name)


## The name the item menu shows, via the one shared resolver (data first, the id in words only for an id nothing
## knows): building it from the id said "Phoenix Down" where the menu says "Resurgo Plume" (ai 21928).
func _item_display_name(item_id: String) -> String:
	return ItemNameResolver.resolve(item_id)


## The ability twin (controller 21937): abilities.json "name" (thundaga is "Fulmen Maximum"), not the resolver, which
## checks ITEMS first and would name an ability by an item sharing its id. The id in words only for an unknown id.
func _ability_display_name(ability_id: String) -> String:
	var shown := str(JobSystem.get_ability(ability_id).get("name", "")) if JobSystem else ""
	return shown if shown != "" else ability_id.replace("_", " ").capitalize()


func _execute_item(user: Combatant, item_id: String, targets: Array) -> void:
	"""Execute item use (costs 1 AP)"""
	if user in player_party:
		_c3_nonbasic_used = true
	## A PC draws on the party's one bag (the benched roster during a spotlight), an enemy on its own inventory.
	var bag: Array = consumable_bag(user)
	if ItemSystem.party_item_count(bag, item_id) <= 0:
		## Tick 184: surface to battle_log when user doesn't have
		## the item. Common scenarios: autobattle script targets a
		## consumable that ran out mid-grind, or save-state drift
		## where the item was consumed but the script wasn't told.
		## Pre-fix print() only — character's turn was silently
		## wasted with no in-game explanation.
		print("%s doesn't have item: %s" % [user.combatant_name, item_id])
		var item_display: String = _item_display_name(item_id)
		battle_log_message.emit("[color=gray]%s has no %s left.[/color]" % [user.combatant_name, item_display])
		return

	# Check if this is a revival item (e.g. Phoenix Down)
	var item_data = ItemSystem.get_item(item_id) if ItemSystem else {}
	var item_effects = item_data.get("effects", {})
	var is_revival_item = item_effects.get("revive", false)

	# ItemSystem routes escape_battle here BY CONTRACT (_CALLER_HANDLED_EFFECT_KEYS) and the gate never existed — Smoke Bomb was consumed and did nothing.
	var wants_escape: bool = bool(item_effects.get("escape_battle", false))
	if wants_escape and not escape_allowed:
		print("  → Cannot escape from this battle!")
		battle_log_message.emit("[color=gray]Cannot escape from this battle![/color]")
		return

	# Coward's Clause is field-only. Refuse before AP or consume, same contract as a
	# boss-fight Smoke Bomb: the player must not spend the item to learn it won't fire.
	if bool(item_effects.get("escape_dungeon", false)):
		var why := "%s can't be used in battle" % _item_display_name(item_id)
		if ItemSystem:
			var specific := str(ItemSystem.ineffective_use_reason(item_id, targets, true))
			if specific != "":
				why = specific
		print("  → %s" % why)
		battle_log_message.emit("[color=gray]%s[/color]" % why)
		return

	## Tick 361: route enemy-targeting damage items (holy_water,
	## bomb_fragment, arctic_wind, lightning_bolt) through
	## _retarget_enemy instead of _retarget_ally. Pre-fix every
	## non-revival item was retargeted as an ally — throwing Holy
	## Water at a skeleton via autobattle silently redirected to the
	## party's lowest-HP ally and HEALED the enemy (zero damage)
	## while applying holy damage to the wrong target. Read the
	## item's authored target_type to pick the right retargeter.
	var item_target_type: int = int(item_data.get("target_type", ItemSystem.TargetType.SINGLE_ALLY))
	var targets_enemies: bool = (
		item_target_type == ItemSystem.TargetType.SINGLE_ENEMY
		or item_target_type == ItemSystem.TargetType.ALL_ENEMIES
	)

	## Single-ally heal items get the same CTB smart-retarget inference as abilities
	## (struktured 2026-10-03); other single-ally items (pure buffs) keep the plain retarget.
	var all_ally_item: bool = item_target_type == ItemSystem.TargetType.ALL_ALLIES
	var is_heal_item: bool = not is_revival_item and not targets_enemies and not all_ally_item and _item_effects_heal(item_effects)
	## A Mega Potion reaches every ally once; re-aiming each full one used to stack its heal on the most hurt.
	var is_group_heal_item: bool = not is_revival_item and all_ally_item and _item_effects_heal(item_effects)

	# Auto-retarget: revival items need dead allies; damage items need
	# alive enemies; everything else (heals/cures/buffs) needs alive allies.
	var retargeted: Array[Combatant] = []
	for t in targets:
		if t is Combatant:
			if is_revival_item:
				var smart_revive_target = _smart_retarget_revive(user, t)
				if smart_revive_target:
					retargeted.append(smart_revive_target)
			elif targets_enemies:
				var new_enemy = _retarget_enemy(user, t)
				if new_enemy and not retargeted.has(new_enemy):
					retargeted.append(new_enemy)
			elif is_heal_item:
				var smart_heal_target = _smart_retarget_heal(user, t, item_id)
				if smart_heal_target:
					retargeted.append(smart_heal_target)
			else:
				var new_target = _retarget_ally(user, t, false)
				if new_target:
					retargeted.append(new_target)

	## An all-ally heal reaches the user's whole living side once, whatever list was queued: autobattle names one ally.
	if is_group_heal_item:
		retargeted.clear()
		for m in (player_party if user in player_party else enemy_party):
			if is_instance_valid(m) and m is Combatant and m.is_alive:
				retargeted.append(m)
		if not retargeted.any(func(m): return _heal_would_help(m, item_id)):
			retargeted.clear()

	# Cheese It! wall: an all-enemy item can hit the minions, but not the covered Rat King.
	if targets_enemies and not retargeted.is_empty():
		var side: Array = enemy_party if user in player_party else player_party
		if item_target_type == ItemSystem.TargetType.ALL_ENEMIES:
			var expanded: Array = DamageRules.legal_hostile_targets(side, side)
			if not expanded.is_empty():
				retargeted.clear()
				for body in expanded:
					if body is Combatant:
						retargeted.append(body)
		else:
			var legal_items: Array = DamageRules.legal_hostile_targets(retargeted, side)
			retargeted.clear()
			for body in legal_items:
				if body is Combatant:
					retargeted.append(body)

	# An empty list used to miss this check, so use_item still printed and the bag still lost the item. Escape does not need a body.
	if retargeted.is_empty() and not wants_escape:
		## Smart-retarget came up empty: nobody down to revive, or nobody hurt to heal —
		## a correct guess resolving to "no one needed it", named distinctly from a
		## generic fizzle (which still means the item was wasted and consumed below).
		var item_display: String = _item_display_name(item_id)
		if is_revival_item:
			## "everyone is standing" is false when a corpse IS present and merely unraisable, which
			## is now how a permakilled-only party reaches here. Name the real reason; keep the item.
			var ally_party: Array = player_party if user in player_party else enemy_party
			var unraisable: bool = false
			for m in ally_party:
				if is_instance_valid(m) and not m.is_alive and not m.can_be_revived():
					unraisable = true
					break
			if unraisable:
				print("%s holds %s - the fallen are beyond reviving" % [user.combatant_name, item_display])
				battle_log_message.emit("[color=gray]%s holds %s — the fallen are beyond reviving.[/color]" % [user.combatant_name, item_display])
				return
			print("%s holds %s - everyone is standing" % [user.combatant_name, item_display])
			battle_log_message.emit("[color=gray]%s holds %s — everyone is standing.[/color]" % [user.combatant_name, item_display])
			return
		if is_heal_item or is_group_heal_item:
			print("%s holds %s - no one needs it" % [user.combatant_name, item_display])
			battle_log_message.emit("[color=gray]%s holds %s — no one needs it.[/color]" % [user.combatant_name, item_display])
			return
		print("%s's item fizzles - no valid targets!" % user.combatant_name)
		battle_log_message.emit("[color=gray]%s's %s fizzles — no valid targets.[/color]" % [user.combatant_name, item_display])
		return

	# Actions cost 1 AP (cancels out natural gain for net 0)
	user.spend_ap(1)

	action_executing.emit(user, {"type": "item", "item_id": item_id, "targets": retargeted})

	if ItemSystem and ItemSystem.use_item(user, item_id, retargeted):
		ItemSystem.take_party_item(user, bag, item_id)
		if wants_escape:
			print("  → %s escaped successfully!" % user.combatant_name)
			battle_log_message.emit("[color=%s]%s escaped successfully![/color]" % [AccessibilityPalette.bonus_bbcode(), user.combatant_name])
			end_battle(false)
	else:
		## Tick 183: surface item-use failures to both push_warning
		## (dev/CI surface) and battle_log_message (player surface).
		## Pre-fix print() only — player tried Use Item, nothing
		## happened, no explanation. The most common cause is
		## ItemSystem.use_item returning false (item not found,
		## invalid effects) which tick 181's ItemSystem warnings
		## already surface, but adding it here gives the failure a
		## battle-log surface too.
		print("Failed to use item: %s" % item_id)
		push_warning("[BattleManager] _execute_item: ItemSystem.use_item returned false for '%s' — item not consumed, turn wasted" % item_id)
		battle_log_message.emit("[color=gray]Failed to use %s.[/color]" % _item_display_name(item_id))


## Victory/defeat conditions
func _check_victory_conditions() -> bool:
	# An EMPTIED roster is not a dead roster. _cleanup_battle clears both parties, and [].any()
	# is false, so a second call read the empty party as "nobody alive" and emitted
	# battle_ended(false) — a DEFEAT after a win. Returns "stop" rather than false, because every
	# caller is `if _check_victory_conditions(): return`; false would fall through to
	# _start_new_round() and resurrect a selection state. Keyed on the arrays, not on
	# is_battle_active(): that also covers INACTIVE, which is a battle that never started and
	# whose parties are populated, and gating on it breaks the win-condition harness.
	if player_party.is_empty() and enemy_party.is_empty():
		return true
	if not enemy_party.is_empty() and not enemy_party.any(func(e): return is_instance_valid(e)):
		abandon_battle()
		return true
	## Validity-first suppresses a freed-member SCRIPT ERROR; the verdict is identical either way
	var players_alive = _party_is_standing()
	var enemies_alive = enemy_party.any(func(e): return is_instance_valid(e) and e.is_alive)

	if not players_alive:
		# Tick 247/248/254: ratchet "After the First Time" via the
		# centralized helper. Fires at the wipe trigger (not in
		# end_battle, which also serves the escape path).
		if PartyChatSystem:
			PartyChatSystem.fire_event_flag("event_flag_first_party_wipe")
		end_battle(false)
		return true

	## Tick 472: custom win_condition for the Spotlight Duels'
	## non-HP minibosses (Cleric survive_turns, Bard status_
	## threshold). Set by GameLoop.start_solo_battle from the
	## cutscene step's data. Consulted BEFORE the standard
	## "all enemies dead" check so a Cleric who accidentally KOs
	## the survive-target still gets the intended survive-turns
	## victory (edge case; unlikely with a tuned boss but real
	## for a very early Cleric build). Falls through to standard
	## on unset / hp_zero.
	if not _win_condition.is_empty() and _win_condition.get("type", "hp_zero") != "hp_zero":
		if _evaluate_custom_win_condition():
			end_battle(true)
			return true

	if not enemies_alive:
		end_battle(true)
		return true

	return false


## Tick 472: dispatch on _win_condition.type. Return true when the
## custom victory condition is met so the caller triggers end_battle.
## Types supported today:
##   - "survive_turns" — victory when current_round >= value AND at
##     least one player still standing (checked already by the caller)
##   - "status_threshold" — victory when target enemy has >= value
##     stacks of `status`. Uses stack via has_status count workaround
##     since Combatant doesn't track stacks per status; falls back to
##     "status present" check for boolean statuses.
##   - "flee_target" — victory when the target enemy leaves via any
##     path (dead or removed). Deferred stub for future authors.
## Extensible: new types drop into the match block.
func _evaluate_custom_win_condition() -> bool:
	var wc_type: String = str(_win_condition.get("type", ""))
	match wc_type:
		"survive_turns":
			var target_round: int = int(_win_condition.get("value", 0))
			# `_since_round` is stamped only when a boss FACE swaps the condition mid-fight,
			# so the count runs from that phase rather than from battle start. Absent on every
			# Spotlight Duel (baseline 0), which is why this is additive and changes nothing
			# that ships today. Without it, a phase demanding "survive 3" at round 12 is
			# already won the instant it begins.
			return (current_round - int(_win_condition.get("_since_round", 0))) >= target_round
		"status_threshold":
			var status_name: String = str(_win_condition.get("status", ""))
			var need: int = int(_win_condition.get("value", 1))
			if status_name == "":
				return false
			## Bard's hostile_courtier duel uses status="swayed"; each
			## lullaby / discord land on the courtier increments a
			## `_<status>_stacks` meta counter on the target (wired by
			## the ability handlers). Check the meta counter first —
			## it's the authoritative stack count. Fall back to
			## status_effects list count for statuses that DO stack
			## via multiple add_status calls (rare) but haven't grown
			## a meta counter.
			var meta_key: String = "_" + status_name + "_stacks"
			for e in enemy_party:
				if e == null or not is_instance_valid(e) or not e.is_alive:
					continue
				if e.has_meta(meta_key):
					if int(e.get_meta(meta_key, 0)) >= need:
						return true
					continue
				if not e.has_status(status_name):
					continue
				var stacks: int = 0
				if "status_effects" in e and e.status_effects is Array:
					for s in e.status_effects:
						if str(s) == status_name:
							stacks += 1
				if stacks >= need:
					return true
			return false
		"withhold_attack":
			# W6 Warden of Form. Victory is restraint: survive `value`
			# consecutive rounds without a single player strike. The
			# counter is advanced at round end and zeroed by the action
			# observer, so this arm only reads.
			# A missing/zero `value` must NOT read as "already won" — an
			# unauthored field would hand the player an instant victory
			# that looks like the fight never started.
			var need_rounds: int = int(_win_condition.get("value", 0))
			return need_rounds > 0 and _wc_withhold_rounds >= need_rounds
		"arbiter_ladder":
			# W6 Arbiter of Essence. Victory is a case argued IN ORDER —
			# each phase satisfied by its job acting with a real ability.
			# Advanced by the action observer; this arm only reads.
			return _wc_phase_index >= _arbiter_phases().size() and not _arbiter_phases().is_empty()
		"flee_target":
			# All target enemies dead OR removed. Delegates to the
			# standard "enemies_alive" check in the caller.
			return false
		_:
			return false


## W6 Arbiter phases, normalized. Authored as [{"key","job"}, ...] in the
## win_condition; returns [] for any other type so callers can treat an
## empty ladder as "not an Arbiter fight" without a second type check.
func _arbiter_phases() -> Array:
	if str(_win_condition.get("type", "")) != "arbiter_ladder":
		return []
	var raw: Variant = _win_condition.get("phases", [])
	return raw if raw is Array else []


## True when a player action lands as a STRIKE for withhold purposes.
## Classifies on damage_multiplier rather than ability `type`, because the
## two disagree: 'support' and 'meta' abilities carry multipliers while
## some 'magic' does not. Type would be a proxy; the multiplier is the thing.
func _action_is_strike(action: Dictionary) -> bool:
	match str(action.get("type", "")):
		"attack", "group":
			return true
		"ability":
			var ab: Dictionary = JobSystem.get_ability(str(action.get("ability_id", ""))) if JobSystem else {}
			return float(ab.get("damage_multiplier", 0.0)) > 0.0
		"advance":
			for sub in action.get("actions", []):
				if sub is Dictionary and _action_is_strike(sub):
					return true
			return false
		_:
			return false


## Credit one round of restraint if the party never struck. No-op for every
## other win condition, so the round-end path stays cheap in normal battles.
func _advance_withhold_round() -> void:
	if str(_win_condition.get("type", "")) != "withhold_attack":
		return
	if _wc_struck_this_round:
		_wc_struck_this_round = false
		return
	_wc_withhold_rounds += 1
	var need: int = int(_win_condition.get("value", 0))
	battle_log_message.emit("[color=aqua]The Warden waits.[/color] [color=gray](%d/%d)[/color]" % [_wc_withhold_rounds, need])
	win_condition_progress.emit("withhold_attack", _wc_withhold_rounds, need)


## Action observer for the two W6 arms. Called from _execute_next_action
## before dispatch, so a strike is counted even if it misses or the target
## dies — the Warden judges the swing, not the outcome.
func _observe_action_for_win_condition(combatant: Combatant, action: Dictionary) -> void:
	if _win_condition.is_empty() or combatant == null or not combatant in player_party:
		return
	match str(_win_condition.get("type", "")):
		"withhold_attack":
			if not _action_is_strike(action):
				return
			_wc_struck_this_round = true
			if _wc_withhold_rounds > 0:
				battle_log_message.emit("[color=red]The Warden's form hardens.[/color] Restraint broken — the count returns to zero.")
			_wc_withhold_rounds = 0
			win_condition_progress.emit("withhold_attack", 0, int(_win_condition.get("value", 0)))
		"arbiter_ladder":
			var phases: Array = _arbiter_phases()
			if _wc_phase_index >= phases.size():
				return
			# Only a real ability argues a case; a plain swing says nothing.
			if str(action.get("type", "")) != "ability":
				return
			var want: Dictionary = phases[_wc_phase_index] if phases[_wc_phase_index] is Dictionary else {}
			var jid: String = str(combatant.job.get("id", "")) if combatant.job else ""
			if jid == "" or jid != str(want.get("job", "")):
				return
			_wc_phase_index += 1
			battle_log_message.emit("[color=aqua]%s[/color] enters the record. [color=gray](%d/%d)[/color]" % [str(want.get("key", "?")).capitalize(), _wc_phase_index, phases.size()])
			win_condition_progress.emit("arbiter_ladder", _wc_phase_index, phases.size())


## Signal handlers
## Permanent injury definitions — weighted by stat, scaled by level
## Tick 317: added max_mp arms so MP-heavy classes (Cleric/Mage/Bard)
## have a real injury risk profile. Pre-fix INJURY_TYPES had only
## max_hp/attack/defense/magic/speed — Combatant.apply_permanent_injury
## supported max_mp (tick 287) and recalculate_stats now persists it
## (tick 316), but the natural injury roll never produced one because
## no template existed. Penalties 5/7 ≈ 7-10% of typical caster
## max_mp (Cleric 70, Mage 80), matching the 8-12% calibration of
## the max_hp arms vs Fighter's 100 base.
const INJURY_TYPES = [
	{"stat": "max_hp", "description": "Fractured ribs", "base_penalty": 8},
	{"stat": "max_hp", "description": "Internal bleeding", "base_penalty": 12},
	{"stat": "max_mp", "description": "Mana drain wound", "base_penalty": 5},
	{"stat": "max_mp", "description": "Spirit fracture", "base_penalty": 7},
	{"stat": "attack", "description": "Torn muscle", "base_penalty": 2},
	{"stat": "attack", "description": "Damaged nerve", "base_penalty": 3},
	{"stat": "defense", "description": "Cracked armor plates", "base_penalty": 2},
	{"stat": "defense", "description": "Weakened guard", "base_penalty": 3},
	{"stat": "magic", "description": "Mana channel scarring", "base_penalty": 2},
	{"stat": "magic", "description": "Arcane burnout", "base_penalty": 3},
	{"stat": "speed", "description": "Sprained ankle", "base_penalty": 1},
	{"stat": "speed", "description": "Lingering fatigue", "base_penalty": 2},
]


func _roll_permanent_injury(combatant: Combatant) -> Dictionary:
	"""Roll a random permanent injury for a KO'd combatant"""
	var template = INJURY_TYPES[randi() % INJURY_TYPES.size()]
	# Scale penalty slightly with level (higher level = more to lose)
	var level_scale = 1.0 + combatant.job_level * 0.05
	var penalty = int(template["base_penalty"] * level_scale)
	return {
		"stat": template["stat"],
		"description": template["description"],
		"penalty": max(1, penalty),
		"battle_round": current_round,
	}


func _on_combatant_died(combatant: Combatant) -> void:
	# Every death path (counter, Reflect, status, a normal blow) emits died, so this is the shared flush.
	_drop_remaining_actions_for(combatant)
	if combatant.has_meta("_cadence") and BossCadence.is_charging(combatant.get_meta("_cadence", {})):
		combatant.set_meta("_cadence", BossCadence.fresh_state())
		boss_charge_changed.emit(combatant, false)
	# deferred: died fires inside take_damage, before the killing blow's damage line prints
	call_deferred("_print_defeat_line", combatant.combatant_name)
	# Track party member KOs for permanent injury system
	if combatant in player_party and combatant not in _ko_this_battle:
		_ko_this_battle.append(combatant)
	elif not (combatant in player_party):
		call_deferred("_dispatch_enemy_felled_party_line", combatant.combatant_name)


func _print_defeat_line(name_text: String) -> void:
	print("%s has been defeated!" % name_text)


## Tick 421: enforce the monsters.json `can_cause_permadeath` flag.
## Pre-fix the flag was authored on permadeath_reaper but no code
## path read it — players who lost a PC to the reaper revived them
## normally with Phoenix Down, defeating the design "HIGH RISK"
## promise. Called from damage paths that know the attacker.
## Permakilled status is the same marker meta-ability permanent_death
## uses (tick 354); it persists into the save and blocks revival.
func _maybe_apply_permadeath_on_kill(attacker: Combatant, target: Combatant) -> void:
	if attacker == null or target == null or target.is_alive:
		return
	if not (target in player_party):
		return  # only PCs can be permakilled by monster attacks
	if not attacker.has_method("get_meta"):
		return
	var monster_type: String = attacker.get_meta("monster_type", "")
	if monster_type == "":
		return
	if not (EncounterSystem and EncounterSystem.monster_database.has(monster_type)):
		return
	var data: Dictionary = EncounterSystem.monster_database[monster_type]
	if not bool(data.get("can_cause_permadeath", false)):
		return
	if not target.has_status("permakilled"):
		target.add_status("permakilled")
		battle_log_message.emit("[color=red]☠ %s has been PERMANENTLY ERASED by %s ☠[/color]" % [target.combatant_name, attacker.combatant_name])
		print("[PERMADEATH] %s permakilled by %s" % [target.combatant_name, attacker.combatant_name])


## Utility functions
func get_alive_combatants(party: Array[Combatant]) -> Array[Combatant]:
	var alive: Array[Combatant] = []
	for combatant in party:
		if combatant.is_alive:
			alive.append(combatant)
	return alive


func is_battle_active() -> bool:
	return current_state not in [BattleState.INACTIVE, BattleState.VICTORY, BattleState.DEFEAT]


func is_selecting() -> bool:
	return current_state in [BattleState.SELECTION_PHASE, BattleState.PLAYER_SELECTING, BattleState.ENEMY_SELECTING]


## Autobattle control
func set_autobattle_script(script_name: String) -> void:
	autobattle_script = AutobattleSystem.load_script(script_name)
	if autobattle_script.is_empty():
		autobattle_script = AutobattleSystem.load_script("Aggressive")
	print("Autobattle script set to: %s" % autobattle_script.get("name", "Unknown"))


func toggle_autobattle(enabled: bool) -> void:
	is_autobattle_enabled = enabled
	print("Autobattle %s" % ("enabled" if enabled else "disabled"))


func execute_autobattle_for_current() -> void:
	"""Execute autobattle for the current selecting combatant (called from UI)"""
	# Tick 231: route state check through the warning helper; current_combatant check stays inline (warning for that would be too noisy if combatant was just freed mid-frame).
	if not _check_player_selecting_state("execute_autobattle_for_current"):
		return
	if not current_combatant:
		return
	# Process using AI selection which handles autobattle
	_process_ai_selection(current_combatant)


## Per-character autobattle helpers
func _get_character_id(combatant: Combatant) -> String:
	"""Get character ID for autobattle system (lowercase, underscore-separated)"""
	return combatant.rules_id()


## ═══════════════════════════════════════════════════════════════════════
## ADAPTIVE AI - Action Logging & Pattern Detection
## ═══════════════════════════════════════════════════════════════════════

func _log_player_action(combatant: Combatant, action: Dictionary) -> void:
	"""Log a player action for pattern detection"""
	if combatant not in player_party:
		return  # Only log player actions

	_battle_action_log.append({
		"turn": current_round,
		"character_id": _get_character_id(combatant),
		"action_type": action.get("type", "attack"),
		"ability_id": action.get("ability_id", ""),
		"target_type": _classify_target(action),
		"ap_before": combatant.current_ap
	})

	# Fable's phase barks — the finale boss reacts to HOW the player fights.
	_maybe_boss_phase_bark(combatant, action)

	# Signature-ability dialogue trigger; cooldown handled inside _maybe_fire.
	var ability_id: String = str(action.get("ability_id", ""))
	if ability_id != "" and _is_signature_ability(combatant, ability_id):
		_maybe_fire_party_line(combatant, "used_signature_ability", {"ability_id": ability_id})


func _classify_target(action: Dictionary) -> String:
	"""Classify target type for pattern detection"""
	var target = action.get("target", null)
	if target == null:
		var targets = action.get("targets", [])
		target = targets[0] if targets.size() > 0 else null
	if target == null:
		return "none"
	if target in enemy_party:
		# Check if targeting lowest HP
		var sorted_enemies = enemy_party.filter(func(e): return e.is_alive)
		sorted_enemies.sort_custom(func(a, b): return a.current_hp < b.current_hp)
		if sorted_enemies.size() > 0 and target == sorted_enemies[0]:
			return "lowest_hp"
		return "enemy"
	if target in player_party:
		return "ally"
	return "self"


func _summarize_battle_actions() -> Dictionary:
	"""Summarize battle actions for pattern learning"""
	var summary = {
		"ability_frequency": {},
		"action_type_frequency": {},
		"target_priority": {},
		"avg_ap_usage": 0.0,
		"common_opener": "",
		"total_actions": _battle_action_log.size()
	}

	if _battle_action_log.is_empty():
		return summary

	var total_ap = 0.0
	for entry in _battle_action_log:
		# Count action types
		var atype = entry["action_type"]
		summary["action_type_frequency"][atype] = summary["action_type_frequency"].get(atype, 0) + 1

		# Count abilities
		var ability_id = entry["ability_id"]
		if not ability_id.is_empty():
			summary["ability_frequency"][ability_id] = summary["ability_frequency"].get(ability_id, 0) + 1

		# Count target types
		var ttype = entry["target_type"]
		summary["target_priority"][ttype] = summary["target_priority"].get(ttype, 0) + 1

		total_ap += entry.get("ap_before", 0)

	summary["avg_ap_usage"] = total_ap / _battle_action_log.size()

	# Determine common opener (first action of battle)
	if _battle_action_log.size() > 0:
		var first = _battle_action_log[0]
		summary["common_opener"] = first["action_type"]
		if not first["ability_id"].is_empty():
			summary["common_opener"] = first["ability_id"]

	return summary


## ═══════════════════════════════════════════════════════════════════════
## ADAPTIVE AI - Counter Strategy Logic
## ═══════════════════════════════════════════════════════════════════════

func _get_current_adaptation_level() -> int:
	"""Get adaptation level from AutogrindSystem for current region"""
	if not AutogrindSystem:
		return 0
	return AutogrindSystem.get_adaptation_level_for_region(AutogrindSystem.current_region_id)


func _get_current_counter_strategy() -> String:
	"""Get counter strategy from AutogrindSystem for current region"""
	if not AutogrindSystem:
		return ""
	return AutogrindSystem.get_counter_strategy(AutogrindSystem.current_region_id)


func _get_counter_action(combatant: Combatant, strategy: String, allies: Array, enemies: Array, abilities: Array) -> Dictionary:
	"""Generate a counter action based on learned strategy"""
	match strategy:
		"fire_resist", "ice_resist", "lightning_resist":
			# Use fire/ice/lightning resistance buff if available
			var resist_abilities = abilities.filter(func(a): return "resist" in a.get("id", "") or "shield" in a.get("id", ""))
			if resist_abilities.size() > 0:
				return {
					"type": "ability",
					"combatant": combatant,
					"ability_id": resist_abilities[0]["id"],
					"targets": [combatant],
					"speed": _compute_action_speed(combatant, "ability", resist_abilities[0])
				}
		"focus_healer":
			# Target the healer (usually Mira/cleric)
			var healers = enemies.filter(func(e):
				return e.job and e.job.get("id", "") in ["cleric", "healer"]
			)
			if healers.size() > 0:
				return {
					"type": "attack",
					"combatant": combatant,
					"target": healers[0],
					"speed": _compute_action_speed(combatant, "attack")
				}
		"defense_boost":
			# Match what the ability IS (effect defense_up) before how it is SPELLED — Glacius owns frost_armor and the id-substring test missed it because the word is "armor". Substring kept as a widening for abilities that declare no effect.
			var def_abilities = abilities.filter(func(a): return a.get("effect", "") == "defense_up" or "defense" in a.get("id", "") or "guard" in a.get("id", "") or "shield" in a.get("id", ""))
			if def_abilities.size() > 0:
				return {
					"type": "ability",
					"combatant": combatant,
					"ability_id": def_abilities[0]["id"],
					"targets": [combatant],
					"speed": _compute_action_speed(combatant, "ability", def_abilities[0])
				}
		"rotate_aggro":
			if enemies.size() > 0:
				return {
					"type": "attack",
					"combatant": combatant,
					"target": enemies[randi() % enemies.size()],
					"speed": _compute_action_speed(combatant, "attack")
				}
		"generic_counter":
			if abilities.size() > 0 and enemies.size() > 0:
				var strongest = abilities[0]
				for a in abilities:
					if _ability_power(a) > _ability_power(strongest):
						strongest = a
				var target = enemies[randi() % enemies.size()]
				return {
					"type": "ability",
					"combatant": combatant,
					"ability_id": strongest["id"],
					"targets": [target],
					"speed": _compute_action_speed(combatant, "ability", strongest)
				}

	return {}  # No counter available


## Reasons already spoken this autobattle turn, so one cause cannot repeat per queued action.
var _autobattle_refusals_said: Dictionary = {}


## One line per distinct reason per turn: the Advance loop converts up to FIVE actions, so a silenced caster would otherwise repeat one refusal five times into a six-line panel.
func _say_autobattle_refusal(reason: String) -> void:
	if _autobattle_refusals_said.has(reason):
		return
	_autobattle_refusals_said[reason] = true
	battle_log_message.emit("[color=gray]%s[/color]" % reason)


func _process_grid_autobattle(combatant: Combatant) -> void:
	"""Process grid-based autobattle for a player character"""
	_autobattle_refusals_said.clear()
	var is_player_controlled = combatant in player_party
	var allies = player_party if is_player_controlled else enemy_party
	var enemies = enemy_party if is_player_controlled else player_party

	var alive_allies = allies.filter(func(a): return a.is_alive)
	var alive_enemies = enemies.filter(func(e): return e.is_alive)

	# Get actions from the grid autobattle system
	# (AutobattleSystem accesses BattleManager directly for context)
	var actions = AutobattleSystem.execute_grid_autobattle(combatant)

	if actions.size() == 0:
		# No valid actions found, defer
		var action = {
			"type": "defer",
			"combatant": combatant,
			"speed": _compute_action_speed(combatant, "defer")
		}
		_queue_action(action)
		print("%s (autobattle) defers - no matching rules" % combatant.combatant_name)
		_end_selection_turn()
		return

	if actions.size() == 1:
		# Single action
		var action_data = actions[0]
		var queued_action = _convert_autobattle_action(combatant, action_data, alive_allies, alive_enemies)
		if queued_action:
			_queue_action(queued_action)
			print("%s (autobattle) queues %s" % [combatant.combatant_name, action_data.get("type", "unknown")])
		else:
			# Fallback to defer if action conversion fails
			var defer_action = {
				"type": "defer",
				"combatant": combatant,
				"speed": _compute_action_speed(combatant, "defer")
			}
			_queue_action(defer_action)
		_end_selection_turn()
		return

	# Multiple actions - use Advance
	var advance_actions: Array[Dictionary] = []
	for action_data in actions:
		var converted = _convert_autobattle_action(combatant, action_data, alive_allies, alive_enemies)
		if converted:
			# For advance, we just need type/target/ability_id
			var sub_action = {"type": converted["type"]}
			if converted.has("target"):
				sub_action["target"] = converted["target"]
			if converted.has("targets"):
				sub_action["targets"] = converted["targets"]
			if converted.has("ability_id"):
				sub_action["ability_id"] = converted["ability_id"]
			if converted.has("item_id"):
				sub_action["item_id"] = converted["item_id"]
			advance_actions.append(sub_action)

	advance_actions = _affordable_advance(combatant, advance_actions)

	if advance_actions.size() == 0:
		# All actions failed, defer
		var defer_action = {
			"type": "defer",
			"combatant": combatant,
			"speed": _compute_action_speed(combatant, "defer")
		}
		_queue_action(defer_action)
		_end_selection_turn()
		return

	if advance_actions.size() == 1:
		# Only one valid action, queue it normally
		var single = advance_actions[0]
		single["combatant"] = combatant
		single["speed"] = _compute_action_speed(combatant, single.get("type", "attack"))
		_queue_action(single)
	else:
		# Queue as advance — same full-bank rule as the manual menu, so scripts are never weaker
		var ruled: Dictionary = _apply_full_bank_rule(combatant, advance_actions)
		var advance_action = {
			"type": "advance",
			"combatant": combatant,
			"actions": ruled["actions"],
			"full_bank": ruled["full_bank"],
			"speed": _compute_action_speed(combatant, "attack")
		}
		_queue_action(advance_action)
		print("%s (autobattle) advances with %d actions" % [combatant.combatant_name, (ruled["actions"] as Array).size()])

	_end_selection_turn()


## Whether a queued MP restore lands on its own caster: self and party restores always do; a
## single-ally one (Pray) only when aimed at the caster, or with no target (the executor's fallback).
func _restore_reaches_caster(ability: Dictionary, action: Dictionary, caster: Combatant) -> bool:
	match str(ability.get("target_type", "self")):
		"self", "all_allies":
			return true
		"single_ally":
			var targets: Array = action.get("targets", [])
			var target = action.get("target", null)
			if targets.is_empty() and target == null:
				return true
			return target == caster or targets.has(caster)
	return false


## Each rule action converts on its own against the full MP and bag, so a script could queue three
## Fires on MP for one. Walk the queue in order as the executor will spend it (restores that reach the
## caster credit MP, capped at max) and drop what the turn cannot pay for, rather than burn its AP.
func _affordable_advance(combatant: Combatant, actions: Array[Dictionary]) -> Array[Dictionary]:
	var kept: Array[Dictionary] = []
	var mp: int = combatant.current_mp
	var bag: Array = consumable_bag(combatant)
	var used: Dictionary = {}
	for a in actions:
		var aid: String = str(a.get("ability_id", ""))
		var iid: String = str(a.get("item_id", ""))
		if aid != "":
			var cost: int = JobSystem.get_ability_mp_cost(combatant, aid)
			if cost > mp:
				continue
			mp -= cost
			var ability: Dictionary = JobSystem.get_ability(aid)
			if str(ability.get("type", "")) == "mp_restore" and _restore_reaches_caster(ability, a, combatant):
				mp = mini(combatant.max_mp, mp + _mp_restore_amount(ability))
		elif iid != "":
			if int(used.get(iid, 0)) >= ItemSystem.party_item_count(bag, iid):
				continue
			used[iid] = int(used.get(iid, 0)) + 1
		kept.append(a)
	return kept


func _convert_autobattle_action(combatant: Combatant, action_data: Dictionary, allies: Array, enemies: Array) -> Dictionary:
	"""Convert autobattle action data to BattleManager action format"""
	var action_type = action_data.get("type", "attack")
	var target_data = action_data.get("target", "lowest_hp_enemy")

	# Handle case where target is already a Combatant object or a string
	var resolved_target: Combatant = null
	if target_data is Combatant:
		resolved_target = target_data
	elif target_data is String:
		resolved_target = _resolve_target(combatant, target_data, allies, enemies)
	else:
		resolved_target = _resolve_target(combatant, "lowest_hp_enemy", allies, enemies)

	# Check if targets are already provided as Combatant objects
	var action_targets = action_data.get("targets", [])
	var has_direct_targets = action_targets.size() > 0 and action_targets[0] is Combatant

	match action_type:
		"attack":
			var target = action_targets[0] if has_direct_targets else resolved_target
			if not target:
				return {}
			return {
				"type": "attack",
				"combatant": combatant,
				"target": target,
				"speed": _compute_action_speed(combatant, "attack")
			}

		"ability":
			## Every action here came from _action_def_to_action, which reads the catalog's "id" and emits "ability_id" — so this fallback is UNREACHABLE HERE (measured 2026-09-18: 0 producers reaching THIS function, 0 test drivers). The catalog does author "id" — RuleComposer:1150 reads it as the PRIMARY, upstream of the translator — so neither spelling is legacy; they are the shapes either side of _action_def_to_action. Kept, not deleted: a hand-built action costs it nothing, and deleting an unreachable guard is the risky direction.
			var ability_id = action_data.get("ability_id", action_data.get("id", ""))
			if ability_id.is_empty():
				print("[AUTOBATTLE] No ability_id found in action: %s" % action_data)
				return {}
			var ability = JobSystem.get_ability(ability_id)
			if ability.is_empty():
				print("[AUTOBATTLE] Unknown ability: %s" % ability_id)
				return {}
			if not JobSystem.can_use_ability(combatant, ability_id):
				## Names the real reason — silence is now a second way this fails, and blaming MP
				## for a boss debuff sends the next reader to the wrong system.
				var silenced: bool = combatant.has_status("silence")
				var mp_cost: int = JobSystem.get_ability_mp_cost(combatant, ability_id)
				var why: String = "silenced" if silenced else "MP %d/%d" % [combatant.current_mp, mp_cost]
				print("[AUTOBATTLE] Cannot use ability: %s (%s)" % [ability_id, why])
				## _execute_ability emits this refusal; the pre-check only printed it, so a scripted caster defended with no reason on screen. No defer claim here: the Advance loop calls this too and its other actions still run.
				var ability_name: String = str(ability.get("name", ability_id))
				var reason: String = "%s can't use %s right now." % [combatant.combatant_name, ability_name]
				if silenced:
					reason = "%s is silenced — %s won't come out!" % [combatant.combatant_name, ability_name]
				elif combatant.current_mp < mp_cost:
					reason = "%s hasn't the MP for %s." % [combatant.combatant_name, ability_name]
				_say_autobattle_refusal(reason)
				return {}
			# Tick 111: if the action explicitly carries a `targets` key
			# (AutobattleSystem always does for abilities) but the array
			# is empty, respect that — it means the rule's target_type
			# couldn't resolve to anyone (e.g. "lowest_hp_ally" when the
			# party is full HP and the resolver returned []). DON'T fall
			# back to lowest_hp_enemy: that turns a Cleric's heal rule
			# into a Cleric attack at the lowest-HP enemy, which is the
			# opposite of what the player scripted. Return {} so the
			# autobattle scheduler defers this turn cleanly.
			if action_data.has("targets") and action_targets.size() == 0:
				return {}
			var targets_to_use = action_targets if has_direct_targets else ([resolved_target] if resolved_target else [])
			return {
				"type": "ability",
				"combatant": combatant,
				"ability_id": ability_id,
				"targets": targets_to_use,
				"speed": _compute_action_speed(combatant, "ability", ability)
			}

		"item":
			## Same as the ability arm above: the only producer emits "item_id", so the "id" fallback never fires today.
			var item_id = action_data.get("item_id", action_data.get("id", ""))
			if item_id.is_empty():
				print("[AUTOBATTLE] No item_id found in action: %s" % action_data)
				return {}
			if ItemSystem.party_item_count(consumable_bag(combatant), item_id) <= 0:
				## Routine (the player ran out), but the ability arm logs its routine MP case too.
				print("[AUTOBATTLE] Item not held: %s" % item_id)
				## The original report was a Potion rule deferring silently ON SCREEN; a print never reached the player, so this is the refusal that complaint actually names.
				_say_autobattle_refusal("%s has no %s left." % [combatant.combatant_name, ItemNameResolver.resolve(item_id)])
				return {}
			# Tick 111: same empty-targets handling as ability — if the
			# autobattle rule explicitly produced an empty targets list,
			# fall back to defer rather than re-targeting the item at
			# lowest_hp_enemy (which turns a Phoenix Down rule into
			# "throw it at the enemy" when no ally is down).
			if action_data.has("targets") and action_targets.size() == 0:
				return {}
			var targets_to_use = action_targets if has_direct_targets else ([resolved_target] if resolved_target else [])
			return {
				"type": "item",
				"combatant": combatant,
				"item_id": item_id,
				"targets": targets_to_use,
				"speed": _compute_action_speed(combatant, "item")
			}

		"defer":
			return {
				"type": "defer",
				"combatant": combatant,
				"speed": _compute_action_speed(combatant, "defer")
			}

	return {}


func _resolve_target(combatant: Combatant, target_type: String, allies: Array, enemies: Array) -> Combatant:
	"""Resolve a target based on target type string"""
	match target_type:
		"lowest_hp_enemy":
			if enemies.size() == 0:
				return null
			var sorted_enemies = enemies.duplicate()
			sorted_enemies.sort_custom(func(a, b): return a.get_hp_percentage() < b.get_hp_percentage())
			return sorted_enemies[0]

		"highest_hp_enemy":
			if enemies.size() == 0:
				return null
			var sorted_enemies = enemies.duplicate()
			sorted_enemies.sort_custom(func(a, b): return a.get_hp_percentage() > b.get_hp_percentage())
			return sorted_enemies[0]

		"random_enemy":
			if enemies.size() == 0:
				return null
			return enemies[randi() % enemies.size()]

		"lowest_hp_ally":
			if allies.size() == 0:
				return null
			var sorted_allies = allies.duplicate()
			sorted_allies.sort_custom(func(a, b): return a.get_hp_percentage() < b.get_hp_percentage())
			return sorted_allies[0]

		"self":
			return combatant

		_:
			# msg 3189 (cowir-ai's find, routed here): TARGET_TYPES advertises 10 types and this resolver implemented 5 — the other 5 (all_allies, highest_atk_enemy, highest_speed_enemy, lowest_magic_defense_enemy, weakest_to_ability) fell through to lowest_hp_enemy SILENTLY. Latent today because the grid path pre-resolves to a Combatant before calling, so only a string-target caller reaches this. Rather than duplicate five more arms, delegate to AutobattleSystem._get_target_by_type, which already implements all 10 and is the resolver the live path uses — one implementation of the contract instead of two that can drift.
			var abs_node: Node = get_node_or_null("/root/AutobattleSystem")
			if abs_node and abs_node.has_method("_get_target_by_type"):
				var delegated: Combatant = abs_node._get_target_by_type(combatant, target_type)
				if delegated != null:
					return delegated
			# Genuinely unknown type (not merely unimplemented) — say so instead of quietly picking someone.
			push_warning("[BattleManager] _resolve_target: unknown target_type '%s' — falling back to lowest_hp_enemy" % target_type)
			if enemies.size() == 0:
				return null
			var sorted_enemies = enemies.duplicate()
			sorted_enemies.sort_custom(func(a, b): return a.get_hp_percentage() < b.get_hp_percentage())
			return sorted_enemies[0]


## One-Shot System

func _record_first_damage() -> void:
	"""Record when first damage is dealt to an enemy (starts the one-shot timer)"""
	if _first_damage_round == -1:
		_first_damage_round = current_round
		_first_damage_phase = _execution_phase_count
		_setup_turns_used = current_round - 1  # Turns before damage = setup
		print("[ONE-SHOT] First damage recorded at round %d, execution phase %d (setup turns: %d)" % [
			_first_damage_round, _first_damage_phase, _setup_turns_used
		])


func _check_one_shot() -> void:
	"""Check if one-shot was achieved (all enemies killed in same execution phase as first damage)"""
	var outside := _casualty_outside_execution
	_casualty_outside_execution = false
	if _first_damage_phase == -1 or outside:
		return  # No swing yet, or the kill was a round-start tick rather than that swing

	# Check if all enemies died in the same execution phase as first damage
	_drop_freed_foes()
	var all_dead = not enemy_party.is_empty()
	for enemy in enemy_party:
		if enemy.is_alive:
			all_dead = false
			break

	if all_dead and _execution_phase_count == _first_damage_phase:
		_one_shot_achieved = true
		var rank = _get_one_shot_rank(_setup_turns_used)
		one_shot_achieved.emit(rank, _setup_turns_used)
		print("[ONE-SHOT] Achieved! Rank: %s, Setup turns: %d, Enemies: %d" % [
			rank, _setup_turns_used, _all_enemies_initial_count
		])


func _get_one_shot_rank(setup_turns: int) -> String:
	"""Get one-shot rank based on number of setup turns used"""
	if setup_turns <= 1:
		return "S"   # Raw power overwhelm
	elif setup_turns <= 3:
		return "A"   # Efficient buff chain
	elif setup_turns <= 5:
		return "B"   # Standard setup
	else:
		return "C"   # Slow but valid


func _get_one_shot_exp_multiplier(rank: String) -> float:
	"""Get EXP multiplier for one-shot rank"""
	match rank:
		"S":
			return 3.0
		"A":
			return 2.0
		"B":
			return 1.5
		"C":
			return 1.25
		_:
			return 1.0


func _get_one_shot_gold_multiplier(rank: String) -> float:
	"""Get gold multiplier for one-shot rank"""
	match rank:
		"S":
			return 2.5
		"A":
			return 2.0
		"B":
			return 1.5
		"C":
			return 1.25
		_:
			return 1.0


func get_one_shot_achieved() -> bool:
	"""Check if one-shot was achieved in the current/last battle"""
	return _one_shot_achieved


func get_one_shot_exp_multiplier() -> float:
	"""Get the one-shot EXP multiplier for the current/last battle"""
	if _one_shot_achieved:
		return _get_one_shot_exp_multiplier(_get_one_shot_rank(_setup_turns_used))
	return 1.0


## Autobattle Reward System

func _get_autobattle_exp_multiplier(total_turns: int) -> float:
	"""Get EXP multiplier for full autobattle victory based on total player turns"""
	if total_turns <= 4:
		return 1.5   # Quick fight
	elif total_turns <= 8:
		return 2.0   # Medium fight
	elif total_turns <= 16:
		return 2.5   # Long fight
	else:
		return 3.0   # Marathon


func get_autobattle_achieved() -> bool:
	"""Check if full autobattle was achieved in the current/last battle"""
	return _full_autobattle and _autobattle_player_turns > 0


## Bundle the just-finished battle's tactic fingerprints so external systems
## (EventLog, NPC dialogue context, achievements) can react to HOW the player
## won, not just THAT they won. These flags reset at start_battle, so the
## "current/last" snapshot is what callers get between battles.
##
## Keys:
##   pure_autobattle     — every player turn went through the AI selector
##   autobattle_used     — at least one AI-selected turn occurred (mixed counts)
##   manual_turns        — count of manually-issued commands
##   autobattle_turns    — count of AI-selected commands
##   jailbreak_landed    — a player directive tripped a boss vulnerability
##   all_out_attack_used — the party fired a pooled group attack
func get_battle_tactics_snapshot() -> Dictionary:
	return {
		"pure_autobattle":     get_autobattle_achieved(),
		"autobattle_used":     _autobattle_player_turns > 0,
		"manual_turns":        _manual_player_turns,
		"autobattle_turns":    _autobattle_player_turns,
		"jailbreak_landed":    _jailbreak_landed_this_battle,
		"all_out_attack_used": _all_out_attack_this_battle,
	}


func get_battle_results() -> Dictionary:
	"""Get battle results (populated after victory, cleared on next battle start)"""
	return _battle_results


# ── Wave E — BossDialogue glue ───────────────────────────────────────────────

## Detect phase 1→2→3 transitions for ANY boss combatant. Called once at the
## start of each AI selection turn from `_make_ai_decision`. When a boss has
## an entry in data/boss_dialogue.json we ask BossDialogue for an intent (the
## scripted floor is deterministic; the LLM hook is wired but synchronous),
## stash it on the combatant via set_meta("llm_intent", …), and emit a
## non-blocking taunt for BattleScene to bubble.
##
## STAKES GUARDRAIL: intent_id only biases existing weighted choices in the
## per-archetype AI ladders — it never invents new abilities or sets story
## flags. The LLM is never the rules engine here.
## How absent is the player right now? "" (deciding) / "autobattle" (rules
## written, stepped back) / "autogrind" (left entirely). A gradient rather
## than a boolean because the game's thesis distinguishes those three.
## Autobattle requires EVERY living PC to be scripted — one manual character
## means a person is still making choices, and a boss shouldn't say otherwise.
func _resolve_party_automation_tier() -> String:
	var grind = get_node_or_null("/root/AutogrindSystem")
	if grind != null and grind.has_method("is_battle_automated") and grind.is_battle_automated():
		return "autogrind"
	var living: int = 0
	var scripted: int = 0
	for member in player_party:
		if member == null or not member.is_alive:
			continue
		living += 1
		if is_autobattle_enabled or AutobattleSystem.is_autobattle_enabled(_get_character_id(member)):
			scripted += 1
	return "autobattle" if living > 0 and scripted == living else ""


## Persona lookup: explicit override first (set by dungeon subclass via llm_persona_id meta), else monster_type.
func _boss_persona_id(combatant: Combatant) -> String:
	var persona_id: String = str(combatant.get_meta("llm_persona_id", ""))
	if persona_id != "":
		return persona_id
	var monster_id: String = str(combatant.get_meta("monster_type", ""))
	## A boss id is not always its persona ("fire_dragon" -> "pyrroth"): monsters.json authors that
	## bridge and only spawn_forced_enemies read it, so dungeon bosses arrived with no persona at all.
	if monster_id != "" and EncounterSystem != null and not EncounterSystem.monster_database.is_empty():
		var row: Dictionary = EncounterSystem.monster_database.get(monster_id, {})
		var mapped: String = str(row.get("boss_llm_persona_id", ""))
		if mapped != "":
			return mapped
	return monster_id


## The current intent's authored bias over this boss's own abilities (boss_dialogue.json). {} for no intent or none authored.
func _intent_ability_bias(combatant: Combatant) -> Dictionary:
	var intent: String = str(combatant.get_meta("llm_intent", ""))
	var boss_dlg = get_node_or_null("/root/BossDialogue")
	if intent == "" or boss_dlg == null or not boss_dlg.has_method("intent_bias"):
		return {}
	return boss_dlg.intent_bias(_boss_persona_id(combatant), intent)


## A duel that is not won by damage counts its phases from its own goal, or "Nearly swayed" is said to a Bard who swayed nobody. 0 = the boss's HP decides.
func _duel_phase_by_goal(boss: Combatant) -> int:
	if not (boss in enemy_party) or not EncounterSystem or not bool((EncounterSystem.monster_database.get(str(boss.get_meta("monster_type", "")), {}) as Dictionary).get("spotlight_duel", false)):
		return 0
	var need: float = float(_win_condition.get("value", 0))
	if need <= 0.0:
		return 0
	match str(_win_condition.get("type", "")):
		"status_threshold":
			var had: float = float(boss.get_meta("_%s_stacks" % str(_win_condition.get("status", "")), 0))
			return clampi(1 + int(had * 3.0 / need), 1, 3)
		"survive_turns":
			## "Halfway" at half the rounds, "The last stretch" at three quarters.
			var lasted: float = float(maxi(0, current_round - 1)) / need
			return 3 if lasted >= 0.75 else (2 if lasted >= 0.5 else 1)
	return 0


## Rounds a ward raised by a "<element>_resist" posture stands.
const POSTURE_WARD_ROUNDS := 2


## "Fire. Again. I catalogued this exact flame": the posture was words only, for no boss owns a resist ability. An element already resisted needs no ward.
func _raise_posture_ward(boss: Combatant, intent_id: String, quiet: bool) -> void:
	## One ward at a time: a new posture, resisting or not, takes down the ward of the one it replaces (the model may change the first pick).
	for st in boss.status_effects.duplicate():
		if str(st).ends_with(Combatant.ELEMENT_WARD_SUFFIX):
			boss.remove_status(st)
	if not intent_id.ends_with("_resist"):
		return
	var element: String = intent_id.trim_suffix("_resist")
	var before: float = boss.calculate_elemental_modifier(element)
	if before <= 0.5:
		return
	boss.add_status(element + Combatant.ELEMENT_WARD_SUFFIX, POSTURE_WARD_ROUNDS)
	if not quiet:
		battle_log_message.emit("[color=cyan]%s wards against %s: %s for %d rounds.[/color]" % [boss.combatant_name, element,
			"no longer a weakness" if element in boss.elemental_weaknesses else "half damage", POSTURE_WARD_ROUNDS])
		SoundManager.play_sequence_beat("beat_boss_ward_rise")


func _update_boss_dialogue_phase(combatant: Combatant, quiet: bool = false) -> void:
	var boss_dlg = get_node_or_null("/root/BossDialogue")
	if boss_dlg == null:
		return
	var persona_id: String = _boss_persona_id(combatant)
	if persona_id == "":
		return
	if not boss_dlg.has_entry(persona_id):
		return

	# Compute the current phase (mirrors the Masterite thresholds so
	# bespoke bosses share the 66% / 33% HP gates).
	var hp_pct: float = combatant.get_hp_percentage()
	var new_phase: int = 1
	if hp_pct < 33.0:
		new_phase = 3
	elif hp_pct < 66.0:
		new_phase = 2
	var by_goal: int = _duel_phase_by_goal(combatant)
	if by_goal > 0:
		new_phase = by_goal

	var last_phase: int = combatant.get_meta("boss_dialogue_phase", 0)
	if new_phase <= last_phase:
		return  # No transition this turn — nothing to do.

	combatant.set_meta("boss_dialogue_phase", new_phase)
	var llm_available: bool = false
	var llm_node = get_node_or_null("/root/LLMService")
	if llm_node and llm_node.has_method("is_available"):
		llm_available = llm_node.is_available()
	## pick_intent IGNORES this 4th arg (its param is `_llm_available`); the LLM arrives via the async refine below.
	var pick: Dictionary = boss_dlg.pick_intent(persona_id, new_phase, null, llm_available)
	var intent_id: String = pick.get("intent_id", "")
	if intent_id != "":
		combatant.set_meta("llm_intent", intent_id)
		_raise_posture_ward(combatant, intent_id, quiet)
	## The grind asks for the posture alone: no taunt, no log line, and never the model (headless never calls it).
	if quiet:
		return
	var taunt: String = pick.get("taunt_line", "")
	# On the very first phase advance also surface a phase-transition line
	# from data (if authored) — gives bosses a vocal "you bleed me twice"
	# moment instead of only an intent taunt.
	var transition_line: String = boss_dlg.get_phase_transition_line(persona_id, new_phase)
	if transition_line != "" and last_phase > 0:
		_log_boss_line(combatant, transition_line)
		boss_taunt.emit(combatant, transition_line)
	if taunt != "":
		_log_boss_line(combatant, taunt)
		boss_taunt.emit(combatant, taunt)

	# The boss notices nobody is deciding. ONCE per battle by design — an
	# observation lands, a refrain nags. Pyrroth's persona already held
	# autobattle in contempt with no way to learn it was happening.
	if not bool(combatant.get_meta("boss_noticed_automation", false)):
		var auto_tier: String = _resolve_party_automation_tier()
		if auto_tier != "":
			var auto_line: String = boss_dlg.get_automation_line(persona_id, auto_tier)
			if auto_line != "":
				combatant.set_meta("boss_noticed_automation", true)
				_log_boss_line(combatant, auto_line)
				boss_taunt.emit(combatant, auto_line)

	# Phase 1: strategic-intent refinement. The deterministic pick above
	# fires immediately (no UX stall); when GameState.boss_llm_strategy_enabled
	# is on AND a ready LLM backend is reachable, kick off an async
	# refinement that may override `llm_intent` for the REMAINDER of this
	# phase. The first phase-N turn uses the scripted intent; later turns
	# in the same phase use the LLM-chosen posture. The function is async
	# and intentionally NOT awaited so the enemy's current decision flow
	# isn't blocked by a 1–5s HTTP round-trip.
	if llm_available and _should_use_llm_strategy(persona_id):
		_refine_boss_intent_async(combatant, persona_id, new_phase, boss_dlg)


## A boss line in the battle log under the boss's name, with the authored "Name: '...'" wrapper removed so it is not signed twice.
func _log_boss_line(combatant: Combatant, line: String) -> void:
	log_line_is_speech = true
	battle_log_message.emit("[color=%s]%s: \"%s\"[/color]" % [AccessibilityPalette.penalty_bbcode(), combatant.combatant_name, DialoguePrompts.spoken_line(line)])
	log_line_is_speech = false


## Returns true when LLM strategy is opt-in AND the persona is on the
## showcase list. The list is a DESIGN choice, not a derivation: the intent
## path consumes only `persona` + `scripted_intents`, and the five spotlight
## duel opponents carry both, so no property of the data separates them.
## Guarded by test_a_new_boss_persona_cannot_be_silently_excluded, which
## requires every eligible persona to be classified here or excluded WITH a
## reason — a new one reds instead of being silently deterministic.
## Extending past W1: add the persona block + scripted_intents to
## data/boss_dialogue.json, then add the key here.
func _should_use_llm_strategy(persona_id: String) -> bool:
	var gs = get_node_or_null("/root/GameState")
	if gs == null:
		return false
	if not ("boss_llm_strategy_enabled" in gs) or not gs.boss_llm_strategy_enabled:
		return false
	const ALLOWLIST: Array[String] = [
		"chancellor_mordaine",  # W1 final boss — first showcase
		"pyrroth",              # W1 fire dragon
		"glacius",              # W1 ice dragon
		"voltharion",           # W1 lightning dragon
		"umbraxis",             # W1 shadow dragon
	]
	return persona_id in ALLOWLIST


## Async refinement — builds a BossIntentContext snapshot and awaits
## BossDialogue.pick_intent_async. On success, overrides combatant's
## `llm_intent` meta and emits the LLM-authored taunt. On failure the
## deterministic pick already in place stays — no UI artifact, no NPC
## confusion. Caller MUST NOT await this; it's intentionally fire-and-
## forget so the current turn isn't held up.
##
## Out-of-order guard: if a phase 1→3 swing fires two transitions back
## to back and the phase-2 LLM call lands AFTER the phase-3 one, the
## stale phase-2 result would otherwise overwrite phase 3's intent.
## We pin the snapshot phase against combatant.boss_dialogue_phase when
## the refined result lands — anything stale is dropped silently.
func _refine_boss_intent_async(
	combatant: Combatant,
	persona_id: String,
	phase: int,
	boss_dlg: Node,
) -> void:
	if combatant == null or not is_instance_valid(combatant):
		return
	var ctx := _build_boss_intent_context(combatant, persona_id, phase, boss_dlg)
	if ctx == null:
		return
	var serial: int = battle_serial
	var asked_live: bool = _battle_is_live()
	var refined: Dictionary = await boss_dlg.pick_intent_async(ctx, {"cancel_token": _llm_token_for("boss_intent", asked_live)})
	if not is_instance_valid(combatant):
		return  # Boss died / battle ended while the LLM was thinking.
	if _line_moment_passed(serial, "boss_intent", asked_live):
		return
	# Tick 123: also drop the refined taunt if the boss died during
	# the await. is_instance_valid above only catches the freed-node
	# case (battle scene tore down); a boss that's dead but not yet
	# freed is still memory-valid but shouldn't taunt. Symmetric with
	# tick 121's party-line is_alive guard.
	if not combatant.is_alive:
		return
	# Stale-phase guard: drop the result if the boss has already
	# advanced past the phase this refinement was launched for.
	var current_phase: int = int(combatant.get_meta("boss_dialogue_phase", 0))
	if current_phase > phase:
		return
	## No answer from the model keeps the plan already in place; the envelope then holds a fresh random roll.
	if not bool(refined.get("from_model", false)):
		return
	var refined_id: String = str(refined.get("intent_id", ""))
	if refined_id.is_empty():
		return
	# Compare against the currently-set intent. If they match, no taunt
	# (the deterministic taunt already surfaced — don't echo).
	var current_id: String = str(combatant.get_meta("llm_intent", ""))
	combatant.set_meta("llm_intent", refined_id)
	if refined_id == current_id:
		return
	_raise_posture_ward(combatant, refined_id, false)
	var refined_taunt: String = str(refined.get("taunt_line", ""))
	if refined_taunt.is_empty():
		return
	_log_boss_line(combatant, refined_taunt)
	boss_taunt.emit(combatant, refined_taunt)


## Snapshot the live battle into a BossIntentContext for LLM prompting.
## Strips Node refs — the LLM input is pure data (names, HP%, IDs).
func _build_boss_intent_context(
	combatant: Combatant,
	persona_id: String,
	phase: int,
	boss_dlg: Node,
) -> BossIntentContext:
	var ctx := BossIntentContext.new()
	ctx.boss_id = persona_id
	ctx.phase = phase
	ctx.boss_hp_pct = combatant.get_hp_percentage()
	ctx.boss_mp_pct = float(combatant.current_mp) / float(maxi(combatant.max_mp, 1)) * 100.0
	ctx.boss_ap = combatant.current_ap
	ctx.boss_status = combatant.status_effects.duplicate() if combatant.status_effects != null else []
	# Day/night band for prompt flavour; "" when the clock is absent (older saves / headless).
	var gs_clock: Node = get_node_or_null("/root/GameState")
	if gs_clock != null and gs_clock.has_method("get_time_of_day_name"):
		ctx.time_of_day = str(gs_clock.get_time_of_day_name())
	ctx.party_automation = _resolve_party_automation_tier()
	var cadence_cfg := _cadence_config(combatant)
	if not cadence_cfg.is_empty():
		var clock: Dictionary = combatant.get_meta("_cadence", {})
		ctx.signature_id = str(cadence_cfg["signature"])
		ctx.signature_in = BossCadence.turns_to_release(clock, cadence_cfg)
		ctx.charging = BossCadence.is_charging(clock)

	for member in player_party:
		if member == null:
			continue
		ctx.party.append({
			"name":    str(member.combatant_name),
			"job_id":  str(member.job_id) if "job_id" in member else "",
			"hp_pct":  member.get_hp_percentage(),
			"mp_pct":  float(member.current_mp) / float(maxi(member.max_mp, 1)) * 100.0,
			"ap":      member.current_ap,
			"is_alive": member.is_alive,
			"status":  member.status_effects.duplicate() if member.status_effects != null else [],
		})

	# Available intents — pre-filtered by phase, mirrors the deterministic
	# pick_intent eligibility logic. The validator gates on this list.
	if boss_dlg != null and boss_dlg.has_method("has_entry") and boss_dlg.has_entry(persona_id):
		var entry: Dictionary = boss_dlg._data.get(persona_id, {})
		var scripted: Array = entry.get("scripted_intents", [])
		for it in scripted:
			if not (it is Dictionary):
				continue
			var cond: Dictionary = it.get("conditions", {})
			var min_phase: int = int(cond.get("min_phase", 1))
			if phase >= min_phase and not it.has("cue"):
				ctx.available_intents.append(str(it.get("id", "")))
		# Pull persona text from the showcase personas data if present —
		# falls back to display_name + "boss" if no persona block authored.
		# Tick 137: route through _resolve_boss_display_name so a dungeon-
		# subclass-set combatant_name (e.g. "Mordaine the Usurper") wins
		# over BossDialogue's bare display_name.
		ctx.persona = str(entry.get("persona", ""))
		if ctx.persona.is_empty():
			ctx.persona = "%s, a boss in Cowardly Irregular." % _resolve_boss_display_name(persona_id)

	# Recent actions — feed the player action log so the LLM can see what
	# the party keeps doing (mirrors the prompt's "Recent exchange" block).
	for entry_dict in _battle_action_log:
		if not (entry_dict is Dictionary):
			continue
		ctx.push_recent({
			# The action's own type — the prompt's only discriminating tag.
			"kind":       str(entry_dict.get("action_type", "party_action")),
			"actor":      str(entry_dict.get("character_id", "?")),
			"ability_id": str(entry_dict.get("ability_id", "")),
			"target":     str(entry_dict.get("target_type", "")),
			"damage":     0,
		})

	# Task 8: lead PC's autobattle rules, sliced for prompt-budget hygiene.
	var autobattle = get_node_or_null("/root/AutobattleSystem")
	if player_party.size() > 0 and player_party[0] != null:
		if autobattle != null:
			var lead_script: Dictionary = autobattle.get_character_script(_get_character_id(player_party[0]))
			var rules: Array = lead_script.get("rules", [])
			ctx.player_lead_pc_rules = rules.slice(0, min(5, rules.size()))

	# Every member actually RUNNING automation, rendered as prose the model can read.
	if autobattle != null and autobattle.has_method("describe_script_for_llm"):
		for member in player_party:
			if member == null or not member.is_alive:
				continue
			var cid: String = _get_character_id(member)
			# A script that is switched off is a draft, not a strategy — skip it.
			if not (is_autobattle_enabled or autobattle.is_autobattle_enabled(cid)):
				continue
			var rules_text: String = str(autobattle.describe_script_for_llm(cid, BOSS_INTENT_RULES_PER_PC))
			if rules_text == "":
				continue
			ctx.party_scripts.append({
				"name":   str(member.combatant_name),
				"job_id": str(member.job_id) if "job_id" in member else "",
				"rules":  rules_text,
			})

	# Task 8: region's derived counter strategy + top-3 pattern samples.
	var autogrind = get_node_or_null("/root/AutogrindSystem")
	if autogrind != null:
		var region_id: String = autogrind.current_region_id
		ctx.learned_patterns_counter = autogrind.get_counter_strategy(region_id)
		var full_patterns: Dictionary = autogrind.get_learned_patterns_for_region(region_id)
		var sample: Dictionary = {}
		if full_patterns.has("ability_frequency"):
			sample["ability_frequency"] = _top_n(full_patterns["ability_frequency"], 3)
		if full_patterns.has("target_priority"):
			sample["target_priority"] = _top_n(full_patterns["target_priority"], 3)
		ctx.learned_patterns_sample = sample

	return ctx


## Returns the top-N entries of a numeric-valued Dictionary, highest first.
func _top_n(source: Dictionary, n: int) -> Dictionary:
	var pairs: Array = []
	for k in source.keys():
		pairs.append([source[k], k])
	pairs.sort_custom(func(a, b): return a[0] > b[0])
	var out: Dictionary = {}
	for i in range(min(n, pairs.size())):
		out[pairs[i][1]] = pairs[i][0]
	return out


## Probability multiplier ladder. Returns a Dictionary {ability_id_or_role: float}
## that ladders downstream of the existing weighted match — _ai_caster /
## _ai_brute / _make_masterite_decision can call this and multiply their
## existing roll thresholds. Default of 1.0 (no bias) is returned for any
## intent/archetype combo we haven't explicitly authored, so the bias is
## strictly additive — the existing ladder remains the source of truth.
##
## DESIGN: LLM picks INTENT (a role direction), code chooses the exact
## ability. We never let the LLM name an ability.
func _bias_by_intent(intent_id: String, masterite_type: String = "") -> Dictionary:
	if intent_id == "":
		return {}
	# Mordaine bias table — applied to *any* boss that uses these intents
	# (the masterite_type arg is for masterite-specific scaling, optional).
	#
	# SCOPE, ruled 2026-07-29 (cowir-ai msg-3345/3348, cowir-battle msg-3357),
	# CORRECTED 2026-09-10 by measurement — the note below was FALSE WHEN
	# WRITTEN and its wrongest sentence is the one it was written to settle.
	#
	# It said every ability-weight key is read ONLY inside
	# _make_masterite_decision, and concluded the intent layer is
	# "DIALOGUE-FIRST for non-masterites by construction". _ai_caster has read
	# attack_weight unconditionally since c2ae4e1b (2026-06-14) — six weeks
	# BEFORE that note. Nothing expired; the reader was already there and the
	# consumer was never grepped, so no rot check could have caught it.
	#
	# MEASURED, 400 rolls per intent against the real decision path
	# (test_boss_intent_changes_caster_behaviour): Mordaine classifies caster
	# and his spell rate is 0.99 under "aggress" vs 0.42 under "turtle" — a
	# 2.3x swing the LLM chooses. So the intent layer IS mechanical, for every
	# caster-classified boss, today.
	#
	# The 26-count is right. Mordaine authors all three attack_weight-armed
	# intents (aggress / turtle / exploit_pattern) and is the only W1 boss that
	# does, which is why the note read as true.
	#
	# ⛔ I FIRST WROTE "and the conclusion holds for the four DRAGONS" HERE. It
	# does not, and I had not measured it — the dragons reach a DIFFERENT key.
	# _COUNTER_INTENT_TAGS is exactly the six intents they author, and
	# _resolve_counter_strategy returns the intent id ITSELF for those, so the
	# counter branch fires with no adaptation_level and no AutogrindSystem
	# learning: 0.3 x counter_action_chance(2.0) = 0.60.
	#
	# 🔴 AND FIVE OF THE SIX THEN PRODUCE NOTHING. _get_counter_action is
	# entered, its arm finds no ability it can build an action from, returns
	# empty, and the turn falls through to ordinary AI. Pyrroth, 400 rolls each
	# (test_dragon_intents_are_mechanical_too): fire/ice/lightning_resist,
	# focus_healer and defense_boost all 0.000; rotate_aggro 0.600. The three
	# resist arms filter for an id containing "resist" or "shield" and NO BOSS
	# OWNS ONE. So the LLM picks from six postures and five do nothing.
	# Pinned inverted, not fixed — waking them changes five boss fights.
	#
	# The duels are unaffected: their mechanics run through counter_abilities /
	# steal_response / first_steal_guaranteed and the Prismatic Construct's
	# weakness_cycle, none of which route through here.
	match intent_id:
		"aggress":
			return {
				# Heavy hitters get amplified, defensive picks dampened.
				"attack_weight": 1.4,
				"crushing_blow": 1.5,
				"intimidate": 1.3,
				"iron_guard": 0.4,
			}
		"turtle":
			return {
				"iron_guard": 1.6,
				"endurance_test": 1.4,
				"royal_guard": 1.4,
				"attack_weight": 0.6,
			}
		"exploit_pattern":
			# Mordaine reading the player's autobattle: bias toward counter
			# play. The existing _get_counter_action path already exists in
			# BattleManager; this just nudges its chance up.
			return {
				"counter_action_chance": 1.6,
				"attack_weight": 0.9,
			}
		"fire_resist", "ice_resist", "lightning_resist", "focus_healer", "defense_boost", "rotate_aggro":
			return {"counter_action_chance": 2.0}
		# Umbraxis authors its own names for the three armed postures and reached
		# NO arm, so every intent the LLM picked for it was inert. Measured on the
		# defend board (12% HP, 0 AP, party fresh), llama3 x20: it picks the
		# press-the-attack posture 17/20 and nothing happens either way. Delegated
		# rather than copied so the two can never drift apart.
		# Scoped to the ONE dragon whose ladder reads this: Umbraxis classifies as
		# caster, and _ai_caster is the only ladder consuming attack_weight.
		# Pyrroth/Glacius (tank) and Voltharion (assassin) reach ladders that read
		# no bias at all, so arming their names would advertise a posture that
		# still does nothing — that is a ladder change and struktured's call.
		"null_strike":
			return _bias_by_intent("aggress", masterite_type)
		"null_field":
			return _bias_by_intent("turtle", masterite_type)
		"existential_dread":
			return _bias_by_intent("exploit_pattern", masterite_type)
		_:
			return {}


## Widened counter-strategy intent tags (Task 3 bias table). A boss whose
## llm_intent is one of these forces the counter path at _make_ai_decision.
const _COUNTER_INTENT_TAGS := ["fire_resist", "ice_resist", "lightning_resist",
								"focus_healer", "defense_boost", "rotate_aggro"]


## True when intent_id is one of the widened counter-strategy tags.
func _intent_forces_counter(intent_id: String) -> bool:
	return intent_id in _COUNTER_INTENT_TAGS


## Strategy to feed _get_counter_action: the intent itself when it forces a
## counter, else the deterministic AutogrindSystem strategy for region_id.
func _resolve_counter_strategy(region_id: String, intent_id: String) -> String:
	if _intent_forces_counter(intent_id):
		return intent_id
	var autogrind = get_node_or_null("/root/AutogrindSystem")
	if autogrind == null:
		return ""
	return autogrind.get_counter_strategy(region_id)


## counter_chance floor for intent-forced turns: 0.3 base x widened bias (e.g. 2.0 -> 0.6), independent of adaptation_level.
func _intent_forced_counter_chance(ci_bias: Dictionary) -> float:
	return clampf(0.3 * float(ci_bias.get("counter_action_chance", 1.0)), 0.0, 1.0)


## Apply a landed jailbreak consequence to the boss combatant. Connected to
## BossDialogue.jailbreak_succeeded in `_ready`. STAKES GUARDRAIL: only the
## allowlisted consequence types are honored — anything else is a no-op.
func _on_boss_jailbreak_succeeded(boss_id: String, vulnerability_id: String, consequence: Dictionary) -> void:
	# Find the live boss combatant in enemy_party by persona match.
	var boss: Combatant = null
	for e in enemy_party:
		if not is_instance_valid(e) or not e.is_alive:
			continue
		var persona_id: String = _boss_persona_id(e)
		if persona_id == boss_id:
			boss = e
			break
	if boss == null:
		print("[BossDialogue] jailbreak landed for %s but no live boss combatant found" % boss_id)
		return

	var ctype: String = str(consequence.get("type", ""))
	var params: Dictionary = consequence.get("params", {}) if consequence.has("params") else {}
	var narration: String = str(params.get("narration", ""))

	match ctype:
		"skip_turn":
			# One skipped action per authored point. The skip spends it; round start does not.
			var dur: int = int(params.get("duration", 1))
			boss.add_status("cannot_act", dur)
			battle_log_message.emit("[color=yellow]%s falters![/color]" % boss.combatant_name)
		"lose_buff_or_stagger":
			var buff_id: String = str(params.get("buff_id", ""))
			var stripped: bool = false
			if buff_id != "" and "active_buffs" in boss:
				for i in range(boss.active_buffs.size() - 1, -1, -1):
					var b: Dictionary = boss.active_buffs[i]
					if str(b.get("effect", "")) == buff_id:
						boss.active_buffs.remove_at(i)
						stripped = true
						break
			if not stripped:
				# Fallback: pop the most recently-added buff (any).
				if "active_buffs" in boss and boss.active_buffs.size() > 0:
					boss.active_buffs.pop_back()
					stripped = true
			if not stripped:
				# No buffs to lose — apply a tiny stagger via cannot_act 1.
				boss.add_status("cannot_act", 1)
			battle_log_message.emit("[color=yellow]%s is staggered![/color]" % boss.combatant_name)
		"enrage_briefly":
			# BACKFIRE — Mordaine seizes the mock. Stack a crit-rate
			# buff so the next turn hits harder. Wave F B6 fix — guard
			# the buff so a boss without active_buffs (e.g. a generic
			# monster used as boss stand-in) doesn't crash on add_buff.
			var dur: int = int(params.get("duration", 1))
			if "active_buffs" in boss:
				boss.add_buff("enraged", "crit_rate", 1.5, dur)
			else:
				# Fallback — at least let the player see the narrative beat.
				boss.add_status("cannot_act", 0)  # no-op status; ensures the path is exercised
			battle_log_message.emit("[color=%s]%s ENRAGES! ★[/color]" % [AccessibilityPalette.penalty_bbcode(), boss.combatant_name])
		"taunt_softens":
			# Pure narration; no mechanical change.
			pass
		"none":
			pass
		_:
			# Defensive — BossDialogue should already reject unknown types,
			# but if one slipped through we no-op.
			push_warning("[BattleManager] unknown jailbreak consequence type '%s' — ignored" % ctype)
			return

	if narration != "":
		battle_log_message.emit("[color=#88ccff]%s[/color]" % narration)
		boss_taunt.emit(boss, narration)

	# Boss-gloat context: a player directive landed this battle. The end-of-fight
	# gloat can reference the player having gotten under the boss's skin.
	_jailbreak_landed_this_battle = true

	boss_jailbreak_landed.emit(boss, vulnerability_id, consequence)


## Player-callable entry point invoked from BattleScene when the player
## selects an "Address the Boss" verb directive. Returns true if a
## vulnerability landed (the consequence has already been applied via the
## jailbreak_succeeded signal chain).
func try_player_jailbreak_directive(directive_text: String) -> bool:
	var boss_dlg = get_node_or_null("/root/BossDialogue")
	if boss_dlg == null:
		return false
	# Find the first live boss in enemy_party that has a BossDialogue entry.
	for e in enemy_party:
		if not is_instance_valid(e) or not e.is_alive:
			continue
		var persona_id: String = _boss_persona_id(e)
		if persona_id != "" and boss_dlg.has_entry(persona_id):
			return boss_dlg.try_apply_jailbreak(persona_id, directive_text)
	return false


# ── Wave G — Boss gloat lines (victory / defeat) ─────────────────────────────

## Resolve the boss persona id for the gloat. Unlike the jailbreak path (which
## needs a LIVE boss), the gloat fires at battle end where the boss may already
## be dead (victory) — so we DON'T filter on is_alive. We look for the enemy
## flagged as a boss/miniboss (or any enemy carrying an explicit llm_persona_id)
## that has a data/boss_dialogue.json section. Returns "" if none qualifies —
## the gloat is then skipped entirely (graceful: ordinary trash mobs stay quiet).
func _resolve_gloat_boss_persona() -> String:
	var boss_dlg = get_node_or_null("/root/BossDialogue")
	if boss_dlg == null:
		return ""
	## The scene names and voices the lead boss (lead_boss_index); its words must be the lead's too, not the first knight's.
	var live: Array = enemy_party.filter(func(e): return is_instance_valid(e))
	var lead: int = BattleEnemySpawner.lead_boss_index(
		live.map(func(e): return str(e.get_meta("monster_type", ""))),
		live.map(func(e): return bool(e.get_meta("is_boss", false)) or bool(e.get_meta("is_miniboss", false))),
		EncounterSystem.monster_database if EncounterSystem else {})
	if lead >= 0 and boss_dlg.has_entry(_boss_persona_id(live[lead])):
		return _boss_persona_id(live[lead])
	for e in enemy_party:
		if not is_instance_valid(e):
			continue
		var persona_id: String = _boss_persona_id(e)
		if persona_id == "":
			continue
		## An authored boss_dialogue section IS the boss test — every section in that file belongs to
		## a boss or a duel miniboss. Requiring is_boss/llm_persona_id on top kept every dungeon
		## boss silent, because the encounter spawn path sets neither.
		if boss_dlg.has_entry(persona_id):
			return persona_id
	return ""


## True iff any enemy matching this persona_id had its steal-response consumed this fight (Warden's Key). Consulted by _dispatch_boss_gloat to route the victory line to the differentiated pool. Match by monster_type meta so a bespoke persona override doesn't false-match a different combatant sharing the same llm_persona_id.
func _resolved_boss_had_key_stolen(persona_id: String) -> bool:
	if persona_id == "":
		return false
	for e in enemy_party:
		if not is_instance_valid(e):
			continue
		if str(e.get_meta("monster_type", "")) != persona_id:
			continue
		if e.has_meta("_steal_response_consumed") and bool(e.get_meta("_steal_response_consumed", false)):
			return true
	return false


## Fire-and-forget gloat dispatcher called from end_battle. Resolves the boss
## persona, computes the DETERMINISTIC scripted fallback synchronously, and:
##   - LLM unavailable, or turbo → emits boss_gloat_line immediately with the fallback.
##   - LLM available    → kicks off an async coroutine (NOT awaited here, so the
##                        battle-end flow never blocks) that emits ONE line: the
##                        re-narration if it lands within GLOAT_WAIT_SEC, else the
##                        scripted line at that deadline. A slow backend (cloud BYOK,
##                        a cold model) used to emit nothing until it answered, so a
##                        results screen closed first lost the gloat entirely.
## No-op (no signal) when there is no qualifying boss or no scripted line exists
## for the resolved persona — graceful degradation, never an empty gloat.
func _dispatch_boss_gloat(victory: bool) -> void:
	var persona_id: String = _resolve_gloat_boss_persona()
	if persona_id == "":
		return

	var boss_dlg = get_node_or_null("/root/BossDialogue")
	if boss_dlg == null:
		return

	# victory == party won → boss concedes (victory_lines).
	# victory == false     → boss wiped the party (defeat_lines).
	# Special: victory + the boss got its Warden's Key stolen (msg 2478 cowir-story) → route to victory_lines_stolen_key which differentiates the loss beat when the guardian identity is what actually broke. Falls back to standard victory_lines if the pool isn't authored.
	var fallback: String = ""
	if victory:
		if _resolved_boss_had_key_stolen(persona_id) and boss_dlg.has_method("get_victory_line_stolen_key"):
			fallback = boss_dlg.get_victory_line_stolen_key(persona_id)
		if fallback == "":
			fallback = boss_dlg.get_victory_line(persona_id)
	else:
		fallback = boss_dlg.get_defeat_line(persona_id)

	# No scripted line authored for this boss yet → stay silent rather than
	# emit an empty gloat. The data agent fills these pools concurrently.
	if fallback.strip_edges() == "":
		return

	var llm_node = get_node_or_null("/root/LLMService")
	var llm_available: bool = false
	if llm_node and llm_node.has_method("is_available"):
		llm_available = llm_node.is_available()

	if not llm_available or turbo_mode:
		# Deterministic path — ship the scripted pool line immediately.
		_emit_boss_gloat(fallback, victory)
		return

	# LLM available — capture the context snapshot NOW (enemy_party is about to
	# be cleared by _cleanup_battle) and hand off to the async producer. We do
	# NOT await: end_battle stays synchronous and non-blocking.
	var boss_name: String = _resolve_boss_display_name(persona_id)
	var prompt: String = _build_gloat_prompt(persona_id, boss_name, victory, fallback)
	boss_gloat_pending = true
	_produce_boss_gloat_async(prompt, fallback, victory)


## Detached from end_battle; emits EXACTLY ONE line: the model's within GLOAT_WAIT_SEC (wall clock), else the scripted one then.
func _produce_boss_gloat_async(prompt: String, fallback: String, victory: bool) -> void:
	var llm_node = get_node_or_null("/root/LLMService")
	if llm_node == null or not llm_node.has_method("complete"):
		_emit_boss_gloat(fallback, victory)
		return
	var spoken := {"done": false}
	## The gloat owns its token: it must outlive end_battle, but once the scripted line speaks a late reply only holds the slot.
	var tok := {"cancelled": false}
	## ignore_time_scale: the default battle pace runs the engine at 0.25, which would stretch a scaled wait fourfold.
	get_tree().create_timer(GLOAT_WAIT_SEC, true, false, true).timeout.connect(func() -> void:
		tok["cancelled"] = true
		if not spoken["done"]:
			spoken["done"] = true
			_emit_boss_gloat(fallback, victory))
	## Uncached: the cache only clears on an area change, and a duel loss retries on the same map, so a second identical
	## gloat prompt (spotlight losses log no event to vary it) replayed the first reply word for word.
	var line: Variant = await llm_node.complete(prompt, fallback, {"cache": false, "cancel_token": tok})
	if spoken["done"]:
		return
	spoken["done"] = true
	## complete() hands back the AUTHORED fallback verbatim on any failure; only the model's own words are cleaned, so a recorded line keeps its key.
	var raw: String = str(line)
	## Models overshoot a stated budget and break lines; the taunt and party line are clamped the same way.
	var text: String = raw if raw == fallback else DialoguePrompts.clamp_display(DialoguePrompts.flatten_line(raw), DialoguePrompts.MAX_BOSS_GLOAT_CHARS)
	if text == "":
		text = fallback
	_emit_boss_gloat(text, victory)


## The gloat's name for DialoguePrompts.clean_model_text, the one rule every model-written line goes through.
static func strip_wrapping_quotes(text: String) -> String:
	return DialoguePrompts.clean_model_text(text)


## The only emitter of boss_gloat_line: clears the pending flag on every path, so the results can never wait on a line that already spoke.
func _emit_boss_gloat(text: String, victory: bool) -> void:
	boss_gloat_pending = false
	boss_gloat_line.emit(text, victory)


## Build the LLM gloat prompt, enriched with deterministic EventLog context and
## the how-the-fight-went facts tracked this battle (jailbreak landed?
## autobattle-only? all-out attack?). The scripted pool line is the fallback so
## the LLM only ever RE-NARRATES a line that already works — it is never the
## rules engine and never touches story flags.
func _build_gloat_prompt(persona_id: String, boss_name: String, victory: bool, voice_sample: String = "") -> String:
	var recent_events: Array = []
	var gs = get_node_or_null("/root/GameState")
	if gs and "event_log" in gs and gs.event_log != null:
		recent_events = gs.event_log.recent_varied(5)

	# Deterministic how-the-fight-went facts.
	var facts: Array[String] = []
	## RETROSPECTIVE, unlike _resolve_party_automation_tier's live toggle read: did automation WIN this fight, not is anyone deciding now.
	var auto_tier: String = ""
	var grind_g = get_node_or_null("/root/AutogrindSystem")
	if grind_g != null and grind_g.has_method("is_battle_automated") and grind_g.is_battle_automated():
		auto_tier = "autogrind"
	elif _full_autobattle and _autobattle_player_turns > 0:
		auto_tier = "autobattle"
	if auto_tier == "autobattle":
		facts.append("the party never lifted a finger — every move was automated (autobattle)")
	elif auto_tier == "autogrind":
		facts.append("nobody was even watching — an unattended autogrind session ran this fight")
	if _all_out_attack_this_battle:
		facts.append("the party pooled their power into an all-out group attack")
	if _jailbreak_landed_this_battle:
		facts.append("the player got under the boss's skin with a directive that landed")

	var facts_block: String = ""
	if facts.size() > 0:
		facts_block = "\nHow the fight went:\n"
		for fact in facts:
			facts_block += "  - %s\n" % fact

	var events_block: String = ""
	if recent_events.size() > 0:
		events_block = "\nRecent events:\n"
		var n: int = mini(recent_events.size(), 5)
		var start: int = recent_events.size() - n
		for i in range(start, recent_events.size()):
			var entry: Dictionary = recent_events[i]
			var summary: String = str(entry.get("summary", ""))
			if summary.is_empty():
				continue
			events_block += "  [%s] %s\n" % [str(entry.get("type", "")), summary]

	var situation: String = ""
	if victory:
		situation = (
			"The PARTY has just DEFEATED this boss. Write what the boss says as it "
			+ "falls — a concession, a verdict, or a dark joke, in the boss's own temperament."
		)
	else:
		situation = (
			"The boss has just WIPED the entire party. Write what it says over them, "
			+ "in its own temperament — whatever its persona makes of a win."
		)
	## The "lazy" line came from an UNCONDITIONAL invitation here: the model was told it may mock automation in a fight played by hand.
	if auto_tier != "":
		situation += (
			"\nThe party automated this fight (see below). The boss may needle them for it, "
			+ "but in ITS OWN voice and register — an examiner grades it, a tyrant sneers, "
			+ "an optimizer may even approve. Never a stock villain's insult."
		)
	else:
		situation += "\nThe player chose every action in this fight by hand; do not suggest otherwise."

	var persona_block: String = ""
	var boss_dlg_g = get_node_or_null("/root/BossDialogue")
	if boss_dlg_g and boss_dlg_g.has_method("get_persona"):
		var persona_text: String = str(boss_dlg_g.get_persona(persona_id)).strip_edges()
		if persona_text != "":
			persona_block = "\nPersona — stay in THIS voice, not a generic villain's:\n  %s\n" % DialoguePrompts.unrun_hyphens(persona_text)
	var sample_block: String = ""
	## Authored lines are "Name: 'text'"; the rules below forbid a speaker label, so the sample must not model one.
	var sample_said: String = DialoguePrompts.spoken_line(voice_sample).strip_edges()
	if sample_said != "":
		sample_block = "\nOne of this boss's own lines for this moment (match its voice; do not copy it):\n  %s\n" % DialoguePrompts.unrun_hyphens(sample_said)

	return (
		"You are voicing a boss in a meta-aware JRPG called 'Cowardly Irregular'.\n"
		+ "%s\n" % situation
		+ "\n"
		+ "Boss: %s\n" % boss_name
		+ persona_block
		+ sample_block
		+ facts_block
		+ events_block
		+ "\n"
		+ "Rules:\n"
		+ "- Stay fully in character as the boss; first person.\n"
		+ "- ONE short line, maximum %d characters.\n" % DialoguePrompts.MAX_BOSS_GLOAT_CHARS
		+ DialoguePrompts.HYPHEN_RUN_RULE % DialoguePrompts.MAX_HYPHEN_RUN_WORDS
		+ "- Do NOT include the boss name or a speaker label.\n"
		+ "- Respond with ONLY the line itself, no quotes, no JSON.\n"
	)


## Tick 137: renamed from _gloat_boss_display_name. Used by the
## gloat path (line 4299), the intent-picker context (line 4057),
## and BattleCommandMenu's 'does not react' log line. Single
## canonical resolver for "the player-facing name of a boss
## persona". Resolution order:
##   1. enemy_party combatant_name (e.g. "Mordaine the Usurper")
##   2. BossDialogue.get_display_name (canonical from JSON)
##   3. persona_id prettified (graceful fallback)
## Pure flavour — never affects the deterministic fallback.
func _resolve_boss_display_name(persona_id: String) -> String:
	for e in enemy_party:
		if not is_instance_valid(e):
			continue
		var pid: String = _boss_persona_id(e)
		if pid == persona_id and e.combatant_name != "":
			return e.combatant_name
	var boss_dlg = get_node_or_null("/root/BossDialogue")
	if boss_dlg and boss_dlg.has_method("get_display_name"):
		var dn: String = boss_dlg.get_display_name(persona_id)
		if dn != "":
			return dn
	return persona_id.replace("_", " ").capitalize()


# ── Party LLM combat dialogue ────────────────────────────────────────────────

## Per-character cooldown: combatant_name → round_when_last_spoke. Cleared on battle start.
var _party_line_cooldowns: Dictionary = {}
const PARTY_LINE_COOLDOWN_ROUNDS: int = 8

## Which event kind last claimed a PC's cooldown, so a reaction can tell whether
## it is being blocked by ambient chatter or by another reaction.
var _party_line_last_kind: Dictionary = {}

## Ambient events fire on a schedule rather than in response to anything.
const AMBIENT_PARTY_LINE_EVENTS: Array[String] = ["turn_start"]

## Iconic ability per starter job — used to gate the used_signature_ability trigger.
const SIGNATURE_ABILITIES: Dictionary = {
	"fighter": "power_strike",
	"cleric":  "cure",
	"mage":    "fire",
	"rogue":   "backstab",
	"bard":    "inspiring_melody",
}

## Damage threshold (% of max HP) above which a hit fires the big_hit_taken trigger.
const BIG_HIT_HP_PCT_THRESHOLD: float = 0.30

## HP-fraction below which a downward crossing fires the low_hp trigger.
const LOW_HP_PCT_THRESHOLD: float = 25.0


func _is_signature_ability(combatant: Combatant, ability_id: String) -> bool:
	if combatant == null:
		return false
	var job_id: String = _resolve_party_job_id(combatant)
	if job_id.is_empty():
		return false
	return str(SIGNATURE_ABILITIES.get(job_id, "")) == ability_id


## Gate-and-fire a single PC dialogue line at a battle event. Async + non-awaited by caller.
func _maybe_fire_party_line(combatant: Combatant, event_kind: String, event_data: Dictionary) -> void:
	if combatant == null or not is_instance_valid(combatant):
		return
	if not (combatant in player_party):
		return
	# A guest has no party-line voice.
	if is_guest(combatant):
		return
	if not combatant.is_alive:
		return
	# Tick 120: do NOT short-circuit on party_llm_dialogue_enabled here.
	# Pre-fix, this early-return blocked even the scripted trigger_voices
	# fallback — so when the toggle was off (the default), party
	# dialogue went completely silent. CLAUDE.md design says scripted
	# lines play even without LLM. _run_party_line_async now decides
	# LLM-vs-scripted based on the flag + LLM availability.
	var name_key: String = str(combatant.combatant_name)
	var last_round: int = int(_party_line_cooldowns.get(name_key, -PARTY_LINE_COOLDOWN_ROUNDS - 1))
	# A reaction may take the slot back from ambient chatter, never from another
	# reaction. turn_start fires on EVERY PC turn and so always reached the shared
	# cooldown first; low_hp / big_hit_taken / used_signature_ability were then
	# unreachable for PARTY_LINE_COOLDOWN_ROUNDS, which is most of a battle.
	var held_by_ambient: bool = str(_party_line_last_kind.get(name_key, "")) in AMBIENT_PARTY_LINE_EVENTS
	var preempts: bool = held_by_ambient and not (event_kind in AMBIENT_PARTY_LINE_EVENTS)
	## Settings -> "Dev: Voice Every Line" lifts the cooldown so every trigger speaks (testing the voice pack).
	var every_line: bool = GameState != null and "game_constants" in GameState \
			and bool(GameState.game_constants.get("dev_voice_every_line", false))
	if not every_line and event_kind != "victory" and not preempts \
			and current_round - last_round < PARTY_LINE_COOLDOWN_ROUNDS:
		return
	_party_line_cooldowns[name_key] = current_round
	_party_line_last_kind[name_key] = event_kind
	_run_party_line_async(combatant, event_kind, event_data)


## A KO reads 0% and is already counted by _ko_this_battle, so the dip a REVIVED member survived is what this adds.
func _on_hp_changed_for_low_water(_old_value: int, new_value: int, combatant: Combatant) -> void:
	if combatant == null or not is_instance_valid(combatant) or not (combatant in player_party):
		return
	var cap: int = maxi(int(combatant.max_hp), 1)
	_battle_low_water_pct = minf(_battle_low_water_pct, (float(maxi(new_value, 0)) / float(cap)) * 100.0)


## Hooked to the SIGNAL, not to the five sites that set is_crit — a sixth damage path stays covered.
func _on_damage_dealt_for_party_line(target: Combatant, _amount: int, is_crit: bool, _element: String, _elemental_mod: float) -> void:
	if not is_crit or target == null or not is_instance_valid(target) or target in player_party:
		return
	_fire_moment_line(PartyCombatLineContext.EVENT_CRIT_LANDED, target.combatant_name)


## Deferred by the caller: `died` fires inside take_damage, so the field is mid-update on arrival.
func _dispatch_enemy_felled_party_line(enemy_name: String) -> void:
	## The last enemy's death IS the victory, and _dispatch_victory_party_line speaks for it 4 lines later.
	if _get_alive_enemies().is_empty():
		return
	_fire_moment_line(PartyCombatLineContext.EVENT_ENEMY_FELLED, enemy_name)


## The acting PC speaks; damage_dealt carries no attacker, so current_combatant is who landed it.
func _fire_moment_line(event_kind: String, target_name: String) -> void:
	if current_state == BattleState.VICTORY or current_state == BattleState.DEFEAT or current_state == BattleState.INACTIVE:
		return
	var speaker: Combatant = current_combatant
	if speaker == null or not is_instance_valid(speaker) or not (speaker in player_party) or not speaker.is_alive:
		return
	_maybe_fire_party_line(speaker, event_kind, {PartyCombatLineContext.MOMENT_TARGET: target_name})


## The SPEAKER's own outcome, so a line can say "I levelled" instead of "somebody did".
static func victory_line_payload(speaker_name: String, char_results: Array, rounds: int, one_shot: bool, low_water_pct: float = 100.0, anyone_fell: bool = false) -> Dictionary:
	var leveled: bool = false
	var learned: bool = false
	for r in char_results:
		if not (r is Dictionary) or str((r as Dictionary).get("name", "")) != speaker_name:
			continue
		leveled = bool((r as Dictionary).get("leveled_up", false))
		learned = not ((r as Dictionary).get("learned_abilities", []) as Array).is_empty()
		break
	return {
		PartyCombatLineContext.VICTORY_SELF_LEVELED: leveled,
		PartyCombatLineContext.VICTORY_SELF_LEARNED: learned,
		PartyCombatLineContext.VICTORY_ROUNDS: rounds,
		PartyCombatLineContext.VICTORY_ONE_SHOT: one_shot,
		PartyCombatLineContext.VICTORY_LOW_WATER: low_water_pct,
		PartyCombatLineContext.VICTORY_ANYONE_FELL: anyone_fell,
	}


## Pick the freshest alive PC to deliver the post-battle victory line.
func _dispatch_victory_party_line() -> void:
	if player_party.is_empty():
		return
	var speaker: Combatant = null
	for m in player_party:
		if m == null or not is_instance_valid(m):
			continue
		if not m.is_alive:
			continue
		if speaker == null or m.get_hp_percentage() > speaker.get_hp_percentage():
			speaker = m
	if speaker == null:
		return
	_maybe_fire_party_line(speaker, "victory", victory_line_payload(
		speaker.combatant_name, _battle_results.get("char_results", []), current_round, _one_shot_achieved,
		_battle_low_water_pct, not _ko_this_battle.is_empty()))


## Awaitable producer — kicks off the LLM call OR ships the scripted fallback line.
## LLM lines are text-only, so the voice-pack test (Dev: Voice Every Line) must stay on the scripted, voiced line.
static func _party_line_wants_llm(llm_dialogue_on: bool, voice_test: bool) -> bool:
	return llm_dialogue_on and not voice_test


## A pooled line's whole value is its pre-synthesized VOICE, and turbo or 4x+ suppresses the bubble
## that would play it — so the slot is worth keeping rather than spending on text alone. Keyed to the
## bubble's own threshold rather than a copy. The LLM call is NOT gated on this: its line still
## reaches the battle log, which the player can read at speed.
func _party_line_voice_can_be_heard() -> bool:
	return not turbo_mode and Engine.time_scale < BattleSpeechBubble.SUPPRESS_TIME_SCALE


func _battle_is_live() -> bool:
	return not (current_state in [BattleState.VICTORY, BattleState.DEFEAT, BattleState.INACTIVE])


## The token a line's request carries: cancelled no earlier than _line_moment_passed would drop its reply.
func _llm_token_for(event_kind: String, asked_live: bool) -> Dictionary:
	return _llm_battle_token if event_kind == "victory" or not asked_live else _llm_live_token


## Cancels the asks whose replies can no longer land; live_only keeps victory lines, which may still speak.
func _release_llm_asks(live_only: bool) -> void:
	_llm_live_token["cancelled"] = true
	_llm_live_token = {"cancelled": false}
	if not live_only:
		_llm_battle_token["cancelled"] = true
		_llm_battle_token = {"cancelled": false}


## A line awaited in a battle that has since ended or been replaced: end_battle stops the voice so it cannot talk over the results.
func _line_moment_passed(serial: int, event_kind: String, asked_live: bool) -> bool:
	if serial != battle_serial:
		return true
	if event_kind == "victory" or not asked_live:
		return false
	return not _battle_is_live()


func _run_party_line_async(combatant: Combatant, event_kind: String, event_data: Dictionary) -> void:
	var serial: int = battle_serial
	var asked_live: bool = _battle_is_live()
	var pp = get_node_or_null("/root/PartyPersonas")
	var job_id: String = _resolve_party_job_id(combatant)
	## Built first: tag eligibility needs it on every branch, LLM off included.
	var ctx := _build_party_line_context(combatant, event_kind, event_data)
	var fallback: String = ""
	var fallback_key: String = event_kind
	## -1 = nothing to record. The scripted line is picked on EVERY party line and spoken on only
	## some of them, so its index is marked where it is EMITTED, never where it is picked.
	var fallback_index: int = -1
	if pp != null and pp.has_method("pick_trigger_voice"):
		var picked: Dictionary = pp.pick_trigger_voice(job_id, event_kind, ctx)
		fallback = str(picked.get("line", ""))
		fallback_key = str(picked.get("voice_key", event_kind))
		fallback_index = int(picked.get("index", -1))
	elif pp != null and pp.has_method("get_trigger_voice"):
		fallback = str(pp.get_trigger_voice(job_id, event_kind))

	# Tick 120: party_llm_dialogue_enabled gates the LLM call but NOT
	# the scripted fallback. When the toggle is off (default), we
	# still surface the trigger_voices line so party dialogue isn't
	# completely silent. Same path the LLM-unavailable case takes
	# below.
	var gs = get_node_or_null("/root/GameState")
	var llm_dialogue_on: bool = gs != null and ("party_llm_dialogue_enabled" in gs) and gs.party_llm_dialogue_enabled
	## Dev: Voice Every Line tests the voice pack, and only scripted lines carry a clip (LLM lines stay text-only), so it takes the scripted line.
	var voice_test: bool = GameState != null and "game_constants" in GameState \
			and bool(GameState.game_constants.get("dev_voice_every_line", false))
	if not _party_line_wants_llm(llm_dialogue_on, voice_test):
		if not fallback.is_empty():
			_mark_scripted_spoken(pp, job_id, event_kind, fallback_index)
			_emit_party_line(combatant, fallback, fallback_key)
		return

	## Spec 2a.1 step 3: a moment line outranks the pool; otherwise a ready pooled line speaks with its own synthesized audio.
	var vp = get_node_or_null("/root/VoicePool") if _party_line_voice_can_be_heard() else null
	if vp != null and not (pp != null and pp.has_method("has_moment_line") and pp.has_moment_line(job_id, event_kind, ctx)):
		var pooled: Dictionary = vp.take_line(job_id, event_kind)
		if not pooled.is_empty():
			_emit_party_line(combatant, str(pooled["line"]), str(pooled["token"]))
			return

	var llm = get_node_or_null("/root/LLMService")
	if llm == null or not llm.has_method("is_available") or not llm.is_available():
		if not fallback.is_empty():
			_mark_scripted_spoken(pp, job_id, event_kind, fallback_index)
			_emit_party_line(combatant, fallback, fallback_key)
		return

	if ctx == null:
		if not fallback.is_empty():
			_mark_scripted_spoken(pp, job_id, event_kind, fallback_index)
			_emit_party_line(combatant, fallback, fallback_key)
		return
	var persona: String = ""
	var sig: Array = []
	if pp != null:
		persona = str(pp.get_persona(job_id))
		sig = pp.get_signature_phrases(job_id)
	if persona.is_empty():
		if not fallback.is_empty():
			_mark_scripted_spoken(pp, job_id, event_kind, fallback_index)
			_emit_party_line(combatant, fallback, fallback_key)
		return

	## Authored lines exist: the LLM chooses among the eligible ones, so the line stays voiced.
	var options: Array = VoiceLines.choice_pool(pp.eligible_trigger_entries(job_id, event_kind, ctx), pp.recent_spoken(job_id, event_kind)) if pp != null and pp.has_method("eligible_trigger_entries") else []
	if not options.is_empty():
		var labels: Array[String] = VoiceLines.choice_labels(options.size())
		var fb_label: String = "1"
		for i in options.size():
			if VoiceLines.variant_key(event_kind, int(options[i]["index"])) == fallback_key:
				fb_label = labels[i]
		var choice_prompt: String = DialoguePrompts.build_party_line_choice(persona, sig, ctx.to_dict(), options.map(func(e): return e["line"]))
		var label: String = await llm.choose(choice_prompt, labels, fb_label, {"cache": false, "cancel_token": _llm_token_for(event_kind, asked_live)})
		if not is_instance_valid(combatant) or not combatant.is_alive:
			return
		if _line_moment_passed(serial, event_kind, asked_live):
			return
		var chosen: Dictionary = VoiceLines.entry_for_choice(options, label)
		if chosen.is_empty():
			chosen = VoiceLines.entry_for_choice(options, fb_label)
		pp.mark_spoken(job_id, event_kind, int(chosen["index"]))
		_emit_party_line(combatant, str(chosen["line"]), VoiceLines.variant_key(event_kind, int(chosen["index"])))
		return

	var DialoguePromptsScript = load("res://src/llm/DialoguePrompts.gd")
	if DialoguePromptsScript == null:
		if not fallback.is_empty():
			_mark_scripted_spoken(pp, job_id, event_kind, fallback_index)
			_emit_party_line(combatant, fallback, fallback_key)
		return

	var prompt: String = DialoguePromptsScript.build_party_line(persona, sig, ctx.to_dict())
	var raw: Variant = await llm.complete_json(
		prompt,
		DialoguePromptsScript.PARTY_LINE_GUARD,
		DialoguePromptsScript.FALLBACK_PARTY_LINE,
		{"cancel_token": _llm_token_for(event_kind, asked_live), "wire_schema": DialoguePromptsScript.party_line_wire_schema()},
	)
	if not is_instance_valid(combatant):
		return
	if _line_moment_passed(serial, event_kind, asked_live):
		return
	# Tick 121: if the PC died during the LLM await, suppress the line.
	# Pre-fix, a Cleric crit-killed mid-cast could surface "Mira: 'Cure
	# is just polite negotiation...'" AFTER her HP bar zeroed and the
	# death animation played. The LLM call is several hundred ms;
	# plenty of time for an enemy turn to land a fatal hit.
	# Victory lines are the exception — _dispatch_victory_party_line
	# picks an alive PC explicitly, so this guard is a no-op there too.
	if not combatant.is_alive:
		return
	var validated: Dictionary = DialoguePromptsScript.validate_party_line(raw)
	var line: String = str(validated.get("line", ""))
	if line.is_empty():
		line = fallback
	if line.is_empty():
		return
	# msg 2105: deterministic trigger_voices lines get voice; LLM lines stay text-only.
	var vt: String = fallback_key if (not fallback.is_empty() and line == fallback) else ""
	if vt != "":            # the LLM gave nothing usable, so the scripted line is the one spoken
		_mark_scripted_spoken(pp, job_id, event_kind, fallback_index)
	_emit_party_line(combatant, line, vt)


## The Nature the player chose at character creation, as a voice cue.
##
## This read `combatant.get_meta("personality")` and NOTHING IN THE REPO EVER SET
## THAT META — measured, zero writers — so speaker_personality was always "" and
## the prompt's "Personality trait:" line never rendered. Meanwhile the player
## picks a Nature on the creation screen ("Nature: Brave (+2 ATK, Power Drink)")
## and Combatant already carries the customization that holds it.
##
## The NAME is the cue, not the description: "Brave" is a temperament a model can
## voice, "+2 ATK, Power Drink" is a stat line and would be noise in a dialogue
## prompt. The meta is still honoured first so anything that sets it later wins.
func _resolve_speaker_personality(combatant: Combatant) -> String:
	if combatant == null:
		return ""
	if combatant.has_meta("personality"):
		var m: String = str(combatant.get_meta("personality", ""))
		if m != "":
			return m
	if not ("customization" in combatant) or combatant.customization == null:
		return ""
	var custom = combatant.customization
	if not ("personality" in custom):
		return ""
	var CustomizationScript = load("res://src/character/CharacterCustomization.gd")
	if CustomizationScript == null or not CustomizationScript.has_method("get_personality_name"):
		return ""
	return str(CustomizationScript.get_personality_name(custom.personality))


func _resolve_party_job_id(combatant: Combatant) -> String:
	if combatant == null:
		return ""
	if combatant.job and combatant.job is Dictionary:
		var jid: String = str(combatant.job.get("id", ""))
		if not jid.is_empty():
			return jid
	if "job_id" in combatant:
		return str(combatant.job_id)
	return ""


## The scripted line is about to be SPOKEN, so it enters the shared no-repeat memory; picking it did not.
func _mark_scripted_spoken(pp, job_id: String, event_kind: String, index: int) -> void:
	if pp != null and index >= 0 and pp.has_method("mark_spoken"):
		pp.mark_spoken(job_id, event_kind, index)


func _emit_party_line(combatant: Combatant, line: String, voice_trigger: String = "") -> void:
	if combatant == null or not is_instance_valid(combatant):
		return
	log_line_is_speech = true
	battle_log_message.emit("[color=#9bbfff]%s: \"%s\"[/color]" % [combatant.combatant_name, line])
	log_line_is_speech = false
	# Tick 122: also surface as a speech bubble over the PC's sprite.
	# Pre-fix, party combat lines only appeared in the battle log
	# (scrolling text) — players might not realize a specific PC said
	# it. The quip-bubble path auto-suppresses at high speed / turbo
	# so it doesn't interrupt autogrind.
	party_combat_line.emit(combatant, line, voice_trigger)


## Build a snapshot for the LLM party-line prompt.
func _build_party_line_context(combatant: Combatant, event_kind: String, event_data: Dictionary) -> PartyCombatLineContext:
	var ctx := PartyCombatLineContext.new()
	ctx.event_kind = event_kind
	ctx.event_data = event_data.duplicate() if event_data != null else {}
	ctx.speaker_name = str(combatant.combatant_name)
	ctx.speaker_job_id = _resolve_party_job_id(combatant)
	ctx.speaker_personality = _resolve_speaker_personality(combatant)
	ctx.speaker_hp_pct = combatant.get_hp_percentage()
	ctx.speaker_mp_pct = float(combatant.current_mp) / float(maxi(combatant.max_mp, 1)) * 100.0
	ctx.speaker_ap = combatant.current_ap
	ctx.speaker_status = combatant.status_effects.duplicate() if combatant.status_effects != null else []

	for m in player_party:
		if m == null or not is_instance_valid(m):
			continue
		ctx.party.append({
			"name":     str(m.combatant_name),
			"job_id":   _resolve_party_job_id(m),
			"hp_pct":   m.get_hp_percentage(),
			"is_alive": m.is_alive,
		})

	for e in enemy_party:
		if e == null or not is_instance_valid(e):
			continue
		ctx.enemies.append({
			"name":   str(e.combatant_name),
			"hp_pct": e.get_hp_percentage(),
			"charging": BossCadence.is_charging(e.get_meta("_cadence", {})),
			"charge_broken": bool((e.get_meta("_cadence", {}) as Dictionary).get("interrupted", false)),
		})

	for entry_dict in _battle_action_log:
		if not (entry_dict is Dictionary):
			continue
		ctx.push_recent({
			"actor":      str(entry_dict.get("character_id", "?")),
			"ability_id": str(entry_dict.get("ability_id", "")),
			"target":     str(entry_dict.get("target_type", "")),
			"damage":     0,
		})

	return ctx


## Subscribed to damage_dealt at start_battle; fires low_hp + big_hit_taken party-line triggers.
func _on_damage_dealt_for_party_dialogue(target: Combatant, amount: int, is_crit: bool, _element: String, _elemental_mod: float) -> void:
	if target == null or not is_instance_valid(target):
		return
	if not (target in player_party):
		return
	if not target.is_alive:
		return
	if amount <= 0:
		return
	var post_hp_pct: float = target.get_hp_percentage()
	var pre_hp_pct: float = clampf(float(target.current_hp + amount) / float(maxi(target.max_hp, 1)) * 100.0, 0.0, 100.0)
	var big: bool = is_crit or amount > int(float(target.max_hp) * BIG_HIT_HP_PCT_THRESHOLD)
	var crossing: bool = pre_hp_pct >= LOW_HP_PCT_THRESHOLD and post_hp_pct < LOW_HP_PCT_THRESHOLD
	## Both on one hit -> low_hp: the rarer, one-shot edge, where big_hit_taken repeats (struktured 2026-10-13).
	if crossing:
		_maybe_fire_party_line(target, "low_hp", {"hp_pct": post_hp_pct})
		return
	if big:
		_maybe_fire_party_line(target, "big_hit_taken", {"damage": amount, "is_crit": is_crit})


## Tick 144: parallel handler for status-tick damage (poison/burn).
## Same trigger semantics as _on_damage_dealt_for_party_dialogue but
## is_crit is forced false (DoTs don't crit) and the source string
## ends up in the context dict for any future per-source dialogue
## variations. Without this a burning party member's tick that
## drops them to 24% HP would silently skip the low_hp quip.
func _on_status_tick_damage_for_party_dialogue(amount: int, source: String, target: Combatant) -> void:
	if target == null or not is_instance_valid(target):
		return
	if not (target in player_party):
		return
	if not target.is_alive:
		return
	if amount <= 0:
		return
	var post_hp_pct: float = target.get_hp_percentage()
	var pre_hp_pct: float = clampf(float(target.current_hp + amount) / float(maxi(target.max_hp, 1)) * 100.0, 0.0, 100.0)
	var big: bool = amount > int(float(target.max_hp) * BIG_HIT_HP_PCT_THRESHOLD)
	var crossing: bool = pre_hp_pct >= LOW_HP_PCT_THRESHOLD and post_hp_pct < LOW_HP_PCT_THRESHOLD
	## Both on one hit -> low_hp: the rarer, one-shot edge, where big_hit_taken repeats (struktured 2026-10-13).
	if crossing:
		_maybe_fire_party_line(target, "low_hp", {"hp_pct": post_hp_pct, "source": source})
		return
	if big:
		_maybe_fire_party_line(target, "big_hit_taken", {"damage": amount, "is_crit": false, "source": source})


## Drop routing helpers — equipment IDs go to GameLoop.equipment_pool, not
## the consumable inventory dict. Pre-fix every monster drop went through
## add_item even when the ID resolved to equipment.json (e.g. speed_boots).

## Public seam for battle paths that bypass BattleManager (headless autogrind drop routing).
func route_drop_to_equipment_pool(item_id: String) -> bool:
	return _route_drop_to_equipment_pool(item_id)


## Deliver one item id to the party and record it for the victory screen.
## Extracted 2026-09-11 so the one-shot reward uses the SAME delivery as a drop
## rather than a second copy of it — equipment still routes to the shared pool,
## consumables still land on the party leader, and duplicates still merge by qty.
func _deliver_item(item_id: String, item_drops: Array) -> void:
	if item_id == "":
		return
	# Equipment IDs route to GameLoop.equipment_pool so they end up in the shared
	# equipment inventory (where the Equipment menu reads from); consumables stay
	# on the party leader's inventory dict. Pre-fix EVERY drop went into add_item,
	# leaving equipment as unusable lore items.
	var routed_as_equipment = _route_drop_to_equipment_pool(item_id)
	if not routed_as_equipment:
		deliver_consumable_drop(player_party, item_id)
	# Track for display via shared resolver (tick 135).
	var item_name = ItemNameResolver.resolve(item_id)
	# Merge duplicates
	for existing in item_drops:
		if existing["item"] == item_id:
			existing["qty"] += 1
			return
	item_drops.append({"item": item_id, "name": item_name, "qty": 1})


## The leader holds the party's bag whether KO'd or not. An alive-gate here dropped every consumable, one-shot key items included, won while the leader was down, and the victory screen still listed it. A spotlight duel benches that leader and fights as the duelist alone; the drop still belongs in the benched bag.
func deliver_consumable_drop(party: Array, item_id: String, qty: int = 1) -> void:
	var holder: Variant = _drop_bag_holder(party)
	if holder != null and is_instance_valid(holder) and qty > 0 and holder.has_method("add_item"):
		holder.add_item(item_id, qty)


## A spotlight benches the bag-holder. Drops already pay that roster; a use has to spend it too.
func consumable_bag(user: Combatant) -> Array:
	if user == null or not is_instance_valid(user):
		return []
	if not (user in player_party):
		return [user]
	var gl: Node = get_tree().root.get_node_or_null("GameLoop") if is_inside_tree() else null
	if gl != null and gl.get("_spotlight_duel_active") == true:
		var saved: Variant = gl.get("_spotlight_saved_party")
		if saved is Array and not (saved as Array).is_empty():
			return saved
	return player_party


## During a spotlight the battle party is the duelist. The bag is the benched roster's first member — the same pocket chests, shops, and quest rewards pay.
func _drop_bag_holder(party: Array) -> Variant:
	var gl: Node = get_tree().root.get_node_or_null("GameLoop") if is_inside_tree() else null
	if gl != null and gl.get("_spotlight_duel_active") == true:
		var saved: Variant = gl.get("_spotlight_saved_party")
		if saved is Array and not (saved as Array).is_empty():
			var lead: Variant = (saved as Array)[0]
			if lead != null and is_instance_valid(lead) and lead.has_method("add_item"):
				return lead
	if party.size() > 0 and party[0] != null and is_instance_valid(party[0]):
		return party[0]
	return null


func _route_drop_to_equipment_pool(item_id: String) -> bool:
	## Returns true when the drop was routed as equipment. False means the
	## caller should fall back to add_item (consumable).
	var eq = get_node_or_null("/root/EquipmentSystem")
	if eq == null:
		return false
	var pool_key: String = ""
	if eq.has_method("get_weapon") and not eq.get_weapon(item_id).is_empty():
		pool_key = "weapons"
	elif eq.has_method("get_armor") and not eq.get_armor(item_id).is_empty():
		pool_key = "armors"
	elif eq.has_method("get_accessory") and not eq.get_accessory(item_id).is_empty():
		pool_key = "accessories"
	if pool_key == "":
		return false
	var game_loop = get_tree().root.get_node_or_null("GameLoop") if is_inside_tree() else null
	if game_loop == null or not "equipment_pool" in game_loop:
		return false
	if not game_loop.equipment_pool.has(pool_key):
		game_loop.equipment_pool[pool_key] = []
	game_loop.equipment_pool[pool_key].append(item_id)
	if GameState:
		GameState.note_acquired(item_id)
	return true


func _equipment_display_name(item_id: String, fallback: String) -> String:
	## Pull the display name from equipment.json when items.json doesn't know it.
	var eq = get_node_or_null("/root/EquipmentSystem")
	if eq == null:
		return fallback
	for getter in ["get_weapon", "get_armor", "get_accessory"]:
		if eq.has_method(getter):
			var data: Dictionary = eq.call(getter, item_id)
			if not data.is_empty():
				return str(data.get("name", fallback))
	return fallback


## Support-status consumers (barrier/reflect/evasion/invisible/etc.) and
## monster counter_abilities hook. Reads statuses applied via add_status in
## _execute_support_ability so the support tree is no longer a silent no-op.

func _target_dodges_physical(attacker: Combatant, target: Combatant) -> bool:
	## True if a physical strike misses due to invisible (cannot be targeted)
	## or evasion (chance-based dodge). Both consume one use; invisible falls
	## off only on a hit attempt (lore: the swing reveals them).
	if target == null or not is_instance_valid(target):
		return false
	if target.has_status("invisible"):
		target.remove_status("invisible")
		attack_missed.emit(target)
		battle_log_message.emit("[color=gray]%s strikes thin air — %s was invisible![/color]" % [attacker.combatant_name, target.combatant_name])
		return true
	## Tick 381: shadow_step status grants 100% dodge — same falls-off-
	## on-hit semantic as invisible. The caster also gets a guaranteed
	## crit when THEY attack; that swing leaves this status in place.
	## Pre-fix the shadow_step ability silently fizzled.
	if target.has_status("shadow_step"):
		target.remove_status("shadow_step")
		attack_missed.emit(target)
		battle_log_message.emit("[color=gray]%s strikes thin air — %s was in shadow![/color]" % [attacker.combatant_name, target.combatant_name])
		return true
	if target.has_status("evasion") and randf() < 0.6:
		attack_missed.emit(target)
		battle_log_message.emit("[color=gray]%s evades %s's attack![/color]" % [target.combatant_name, attacker.combatant_name])
		return true
	## Tick 422: monsters.json special_behavior.phase_out gates a
	## chance-based "ceases to exist" miss. null_entity authors this
	## (phase_out_chance: 0.2) but pre-fix no code read it — players
	## hit the null_entity with 100% reliability instead of 80%.
	## Read the monster_database for the target's monster_type.
	if _monster_phase_out_check(target):
		attack_missed.emit(target)
		battle_log_message.emit("[color=cyan]%s phases out — %s's attack passes through nothing![/color]" % [target.combatant_name, attacker.combatant_name])
		return true
	## Tick 375: read PassiveSystem's accumulated `evasion` stat_mod.
	## Pre-fix passive `evasion_up` (data/passives.json: evasion=0.20)
	## was a silent no-op — StatusMenu rendered the "+20% evasion" line
	## but the dodge check never read it. Now passive evasion gives a
	## chance-based miss on every physical strike (separate from the
	## evasion STATUS effect above, which is the temporary 60% dodge
	## from abilities like Smoke Bomb). Clamped at 50% so a stacked
	## passive bundle can't make a target untouchable.
	var tree: SceneTree = get_tree() if has_method("get_tree") else null
	var ps: Node = tree.root.get_node_or_null("PassiveSystem") if tree else null
	if ps != null and ps.has_method("get_passive_mods"):
		var mods: Dictionary = ps.get_passive_mods(target)
		var passive_dodge: float = clampf(float(mods.get("evasion", 0.0)), 0.0, 0.50)
		if passive_dodge > 0.0 and randf() < passive_dodge:
			attack_missed.emit(target)
			battle_log_message.emit("[color=gray]%s evades %s's attack![/color]" % [target.combatant_name, attacker.combatant_name])
			return true
	## Tick 459: equipment.json special_effects.evasion_bonus —
	## ELVEN_CLOAK (0.1) is the only item that authors it; the
	## original note also named thiefs_glove and speed_boots and
	## both were wrong (steal_bonus, and no special_effects block
	## at all). Corrected 2026-09-17 — a reader checking whether
	## evasion is wired picks speed_boots off a list like that,
	## dodges nothing, and "fixes" working code. Pre-tick no code
	## path read the field. The dodge chance
	## the gear name promised was decoration. Walks all three
	## equipment slots via the generic helper from tick 457 and
	## clamps the combined contribution at 50% so a stacked-evade
	## build can't make the target untouchable. Stacks ADDITIVELY
	## with the passive_dodge above — they're separate rolls so a
	## monk with both passive evasion_up and an elven_cloak gets
	## two independent chances to miss the hit.
	var equip_dodge: float = clampf(_sum_equipment_special_effect(target, "evasion_bonus"), 0.0, 0.50)
	if equip_dodge > 0.0 and randf() < equip_dodge:
		attack_missed.emit(target)
		battle_log_message.emit("[color=gray]%s evades %s's attack![/color]" % [target.combatant_name, attacker.combatant_name])
		return true
	return false


## Tick 424: empty_set-style debuff_on_attack. Reads
## special_behavior.debuff_on_attack + debuff_types from monster
## data. Pre-fix empty_set (W6 abstract) authored a random-debuff
## pool but no code path read it — its attacks dealt regular damage
## instead of the "erases what you have" design. Picks one debuff
## from the authored debuff_types pool, applies via add_debuff with
## a -25% stat_modifier and 3-turn duration (matches the existing
## debuff arms' default shape).
##
## Maps each debuff_type string to (stat, label):
##   attack_down  → ("attack", "Attack Erased")
##   defense_down → ("defense", "Defense Erased")
##   magic_down   → ("magic", "Magic Erased")
##   speed_down   → ("speed", "Speed Erased")
const _DEBUFF_ON_ATTACK_MAP: Dictionary = {
	"attack_down":  ["attack",  "Attack Erased"],
	"defense_down": ["defense", "Defense Erased"],
	"magic_down":   ["magic",   "Magic Erased"],
	"speed_down":   ["speed",   "Speed Erased"],
}


func _maybe_apply_debuff_on_attack(attacker: Combatant, target: Combatant) -> void:
	if attacker == null or target == null or not is_instance_valid(target) or not target.is_alive:
		return
	if not attacker.has_method("get_meta"):
		return
	var monster_type: String = attacker.get_meta("monster_type", "")
	if monster_type == "":
		return
	if not (EncounterSystem and EncounterSystem.monster_database.has(monster_type)):
		return
	var data: Dictionary = EncounterSystem.monster_database[monster_type]
	var sb: Variant = data.get("special_behavior", {})
	if not (sb is Dictionary):
		return
	if not bool(sb.get("debuff_on_attack", false)):
		return
	var pool: Variant = sb.get("debuff_types", [])
	if not (pool is Array) or pool.size() == 0:
		return
	var pick: String = str(pool[randi() % pool.size()])
	if not _DEBUFF_ON_ATTACK_MAP.has(pick):
		return  # unknown debuff type — skip silently
	var entry: Array = _DEBUFF_ON_ATTACK_MAP[pick]
	var stat: String = entry[0]
	var label: String = entry[1]
	# 0.75x for 3 turns — matches the existing debuff arms' defaults.
	target.add_debuff(label, stat, 0.75, 3)
	battle_log_message.emit("[color=cyan]%s erases %s's %s![/color]" % [attacker.combatant_name, target.combatant_name, stat.to_upper()])


## Tick 423: the_absence-style heal-from-damage. Reads
## special_behavior.heals_from_damage + heal_percentage from monster
## data. Pre-fix the_absence (W6 abstract) authored a 30% damage→heal
## conversion but no code read it — hitting the_absence was just
## damage, not the design's "you're feeding it". Holy element bypasses
## per the authored description.
func _maybe_heal_from_damage(target: Combatant, damage_amount: int, element: String) -> void:
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return
	if damage_amount <= 0:
		return
	if not target.has_method("get_meta"):
		return
	var monster_type: String = target.get_meta("monster_type", "")
	if monster_type == "":
		return
	if not (EncounterSystem and EncounterSystem.monster_database.has(monster_type)):
		return
	var data: Dictionary = EncounterSystem.monster_database[monster_type]
	var sb: Variant = data.get("special_behavior", {})
	if not (sb is Dictionary):
		return
	if not bool(sb.get("heals_from_damage", false)):
		return
	# Holy element bypass per the_absence's authored description.
	if element == "holy":
		return
	var pct: float = clampf(float(sb.get("heal_percentage", 0.3)), 0.0, 1.0)
	if pct <= 0.0:
		return
	var heal_amount: int = int(round(damage_amount * pct))
	if heal_amount <= 0:
		return
	var actual_healed: int = target.heal(heal_amount)
	if actual_healed > 0:
		healing_done.emit(target, actual_healed)
		battle_log_message.emit("[color=cyan]%s absorbs the impact — heals %d HP![/color]" % [target.combatant_name, actual_healed])


## Tick 429: learns_from adaptive-resistance. monsters.json authors
## `learns_from: ["all"]` (all bosses + dragons + Mordaine + reaper)
## or `["abilities"]` (elite enemies) on 22 monsters as the "this
## fight learns from your tactics" promise. Pre-fix no code path
## read it — boss fights were as static as random encounters.
##
## Implementation: when a flagged enemy gets hit with an elemental
## attack, increment a per-element counter on enemy meta. On the
## third hit with the same element, add it to elemental_resistances
## so the enemy halves further damage from that element. Threshold
## of 3 means a 1-2 cast burst still lands full damage; the
## adaptation only kicks in when the player is over-relying on one
## element. Caps element_resistances accumulation to one resistance
## per battle per enemy so even a 10-fireball spam can't make the
## enemy fully immune.
const _LEARNS_FROM_THRESHOLD: int = 3


func _maybe_apply_elemental_adaptation(target: Combatant, element: String, quiet: bool = false) -> void:
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return
	if element == "" or element == "physical":
		return
	if not target.has_method("get_meta"):
		return
	var monster_type: String = target.get_meta("monster_type", "")
	if monster_type == "":
		return
	if not (EncounterSystem and EncounterSystem.monster_database.has(monster_type)):
		return
	var data: Dictionary = EncounterSystem.monster_database[monster_type]
	var lf: Variant = data.get("learns_from", [])
	if not (lf is Array) or (lf as Array).is_empty():
		return
	# Bail if not "all" or "abilities".
	var qualifies: bool = false
	for tag in lf:
		var t: String = str(tag)
		if t == "all" or t == "abilities":
			qualifies = true
			break
	if not qualifies:
		return
	# One adaptation per battle per enemy — once it's added a
	# resistance, don't keep growing the list.
	if target.get_meta("_learned_adaptation", false):
		return
	# Increment per-element counter on meta.
	var counts: Dictionary = target.get_meta("_learns_element_counts", {})
	var current: int = int(counts.get(element, 0)) + 1
	counts[element] = current
	target.set_meta("_learns_element_counts", counts)
	## Tick 465: per-monster adaptation_speed override.
	## monsters.json authors adaptation_speed=2 on adaptive_slime —
	## faster than the global default 3. Pre-tick the field was
	## decoration: the slime's "I adapt quickly" gimmick was no
	## quicker than any other learns_from monster. When unauthored,
	## fall back to _LEARNS_FROM_THRESHOLD (3) so the bulk of
	## bosses keep their current pacing.
	var threshold: int = _LEARNS_FROM_THRESHOLD
	if data.has("adaptation_speed"):
		threshold = max(1, int(data.get("adaptation_speed", _LEARNS_FROM_THRESHOLD)))
	if current >= threshold:
		target.set_meta("_learned_adaptation", true)
		## One step down: a weakness closes, anything else becomes a resistance. Resisting while still weak changed nothing, for weakness is read first (Pyrroth, playtest 2026-12-26).
		if element in target.elemental_weaknesses:
			target.elemental_weaknesses.erase(element)
			if not quiet:
				battle_log_message.emit("[color=cyan]%s adapts — no longer weak to %s![/color]" % [target.combatant_name, element])
		elif not (element in target.elemental_resistances):
			target.elemental_resistances.append(element)
			if not quiet:
				battle_log_message.emit("[color=cyan]%s adapts — now resistant to %s![/color]" % [target.combatant_name, element])


## Tick 427: optimization_itself.counter_repeated_actions. monsters.json
## authors counter_description: "If the same ability is used twice in
## a row, Optimization Itself adapts and takes reduced damage from
## it." Pre-fix the flag was authored but no code read it — repeating
## an ability did normal damage. Helper checks the target's monster
## flag + meta-tracked last ability used against it. On match, returns
## a reduced damage value; always updates the meta so the next call
## sees the current ability as the "previous". 50% reduction matches
## typical FF-style adapt mechanics (and is conservatively below 100%
## so the player still gets some value from repeated casts).
func _apply_counter_repeated_damage_mod(target: Combatant, ability_id: String, damage: int) -> int:
	if target == null or not is_instance_valid(target) or ability_id == "":
		return damage
	if not target.has_method("get_meta"):
		return damage
	var monster_type: String = target.get_meta("monster_type", "")
	if monster_type == "":
		return damage
	if not (EncounterSystem and EncounterSystem.monster_database.has(monster_type)):
		return damage
	var data: Dictionary = EncounterSystem.monster_database[monster_type]
	var sb: Variant = data.get("special_behavior", {})
	if not (sb is Dictionary):
		return damage
	if not bool(sb.get("counter_repeated_actions", false)):
		return damage
	var adjusted: int = damage
	var prior: String = target.get_meta("_last_ability_against", "")
	if prior == ability_id:
		# 50% reduction on a repeat. Floor at 1 so the player still
		# lands a hit (and triggers downstream signals like
		# damage_dealt) — the design wants reduced, not negated.
		adjusted = max(1, int(round(damage * 0.5)))
		battle_log_message.emit("[color=cyan]%s adapts to %s — damage reduced![/color]" % [target.combatant_name, _ability_display_name(ability_id)])
	target.set_meta("_last_ability_against", ability_id)
	return adjusted


## Tick 422: roll the null_entity-style phase_out chance. monsters.json
## authors special_behavior = {"phase_out": true, "phase_out_chance":
## 0.2, ...} on null_entity (W6 abstract). The attack/spell misses on
## a successful phase-out roll — no consumption, just a chance miss.
## Defensively scoped: only reads the flag from the monster_database
## (the EncounterSystem-loaded copy of monsters.json) and only if the
## target is actually a monster with that flag.
func _monster_phase_out_check(target: Combatant) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if not target.has_method("get_meta"):
		return false
	var monster_type: String = target.get_meta("monster_type", "")
	if monster_type == "":
		return false
	if not (EncounterSystem and EncounterSystem.monster_database.has(monster_type)):
		return false
	var data: Dictionary = EncounterSystem.monster_database[monster_type]
	var sb: Variant = data.get("special_behavior", {})
	if not (sb is Dictionary):
		return false
	if not bool(sb.get("phase_out", false)):
		return false
	var chance: float = clampf(float(sb.get("phase_out_chance", 0.2)), 0.0, 1.0)
	return randf() < chance


func _trigger_monster_counter(monster: Combatant, attacker: Combatant) -> void:
	## Reads counter_abilities from monsters.json and fires a free retaliatory
	## strike at the attacker. Boss-only field on 13 W1/meta encounters; was
	## defined but never read until this hook.
	if monster == null or not is_instance_valid(monster) or not monster.is_alive:
		return
	if attacker == null or not is_instance_valid(attacker) or not attacker.is_alive:
		return
	if not (monster in enemy_party):
		return
	var monster_type: String = monster.get_meta("monster_type", "")
	if monster_type == "":
		return
	if not EncounterSystem or EncounterSystem.monster_database.is_empty():
		return
	var entry: Dictionary = EncounterSystem.monster_database.get(monster_type, {})
	var counters = entry.get("counter_abilities", [])
	if counters == null or counters.is_empty():
		return
	var ability_id: String = str(counters[randi() % counters.size()])
	if ability_id == "":
		return
	# Probabilistic, and each counter this round halves the next one's odds where counter_decay says so (the Rat King, struktured 2026-11-15).
	# A failed roll can raise the next check: cave_rat_king authors counter_miss_bonus 0.1 (40%, then 50%, 60%… until it fires).
	if randf() > MonsterCounter.counter_chance(float(entry.get("counter_decay", 1.0)), monster, current_round):
		MonsterCounter.note_counter_miss(monster, float(entry.get("counter_miss_bonus", 0.0)))
		return
	MonsterCounter.note_counter(monster, current_round)
	var ability: Dictionary = JobSystem.get_ability(ability_id) if JobSystem else {}
	if ability.is_empty():
		return
	## Tick 186: prettify raw-id fallback for missing-name. Pre-fix
	## a Scriptweaver-custom ability without a "name" field would
	## surface as "monster counters with raw_snake_id!" in the
	## log. Standard prettifier as fallback.
	## A boss's first counter of the battle speaks BEFORE it lands; the combatant is new each battle, so the meta is per battle.
	var bark_key := "counter_spoken_" + ability_id
	if not monster.has_meta(bark_key):
		monster.set_meta(bark_key, true)
		var boss_dlg = get_node_or_null("/root/BossDialogue")
		var line: String = boss_dlg.get_counter_first_line(_boss_persona_id(monster)) if boss_dlg != null and boss_dlg.has_method("get_counter_first_line") else ""
		if line != "":
			_log_boss_line(monster, line)
			boss_taunt.emit(monster, line)
	battle_log_message.emit("[color=%s]%s %s %s![/color]" % [AccessibilityPalette.penalty_bbcode(), monster.combatant_name, str(ability.get("counter_verb", "counters with")), ability.get("name", ability_id.replace("_", " ").capitalize())])
	## Skipping AP and MP — counters are free. Support (Adapt) must not fall through to a physical strike: the log already named the ability, and that path never applies its effect.
	var targets: Array = _counter_targets(monster, attacker, ability)
	var atype: String = str(ability.get("type", "physical"))
	monster_counter_started.emit(monster, attacker, ability_id)
	## A counter answers inside the attacker's own cast: what it inflicts is not what that cast did.
	var cast_before := _effect_cast_id
	var landed_before := _effect_landed
	var missed_before := _effect_missed
	match atype:
		"magic":
			_execute_magic_ability(monster, ability, targets)
		"healing":
			_execute_healing_ability(monster, ability, targets)
		"support", "song", "status":
			_execute_support_ability(monster, ability, targets)
		_:
			_execute_physical_ability(monster, ability, targets)
	_effect_cast_id = cast_before
	_effect_landed = landed_before
	_effect_missed = missed_before
	monster_counter_finished.emit(monster, attacker, ability_id)


## Who a counter actually lands on. Adapt and the duel stances are self/ally buffs; a strike still hits the attacker.
func _counter_targets(monster: Combatant, attacker: Combatant, ability: Dictionary) -> Array:
	var target_type := str(ability.get("target_type", "single_enemy"))
	match target_type:
		"self", "single_ally":
			return [monster]
		"all_allies":
			var allies: Array = enemy_party.filter(func(e): return e != null and is_instance_valid(e) and e.is_alive)
			return allies if not allies.is_empty() else [monster]
		"all_enemies":
			var foes: Array = player_party.filter(func(p): return p != null and is_instance_valid(p) and p.is_alive)
			return foes if not foes.is_empty() else [attacker]
		_:
			return [attacker]


## Deterministic combat voice for phase_faces bosses (data: boss_dialogue.json phase_barks,
## keyed by _boss_face_index). Reactions fire ONCE per face; taunts rotate every 4th player
## action. Same battle_log path as Mordaine's recalibrate line — no new UI surface.
func _maybe_boss_phase_bark(combatant: Combatant, action: Dictionary) -> void:
	var boss_dlg = get_node_or_null("/root/BossDialogue")
	if boss_dlg == null or not boss_dlg.has_method("get_phase_barks"):
		return
	for e in enemy_party:
		if e == null or not is_instance_valid(e) or not e.is_alive:
			continue
		## ⛔ RESOLVE THE BOSS KEY THE WAY EVERY OTHER BossDialogue SITE DOES. This read `monster_type`
		## alone and skipped `llm_persona_id`, the explicit override that `_maybe_emit_boss_insight`
		## and the jailbreak/opening-line paths all consult first. Exactly four monsters carry one —
		## the W1 dragons (fire->pyrroth, ice->glacius, lightning->voltharion, shadow->umbraxis) — and
		## they are authored in boss_dialogue.json under the PERSONA name, so a bark lookup by
		## `fire_dragon` returns {} and `continue`s silently.
		## ⚠️ LATENT when fixed: only `the_calibrant` authors phase_barks today (6 faces) and it has no
		## override, so nothing changes now. The trigger is ordinary content work — author a phase bark
		## for any dragon and it would never have fired (cowir-ai).
		var mt: String = _boss_persona_id(e)
		if mt == "":
			continue
		var barks: Dictionary = boss_dlg.get_phase_barks(mt)
		if barks.is_empty():
			continue
		var face_key: String = str(int(e.get_meta("_boss_face_index", 0)))
		var pool: Dictionary = barks.get(face_key, {})
		if pool.is_empty():
			return
		if str(action.get("type", "")) == "advance" and not e.has_meta("_bark_adv_" + face_key):
			e.set_meta("_bark_adv_" + face_key, true)
			_emit_boss_bark(e, pool.get("on_advance", []), 0, "advance")
			return
		var ab = get_node_or_null("/root/AutobattleSystem")
		if ab and ab.has_method("is_autobattle_enabled") \
				and ab.is_autobattle_enabled(_get_character_id(combatant)) \
				and not e.has_meta("_bark_auto_" + face_key):
			e.set_meta("_bark_auto_" + face_key, true)
			_emit_boss_bark(e, pool.get("on_autobattle", []), 0, "autobattle")
			return
		var n: int = int(e.get_meta("_bark_n", 0)) + 1
		e.set_meta("_bark_n", n)
		if n % 4 == 0:
			_emit_boss_bark(e, pool.get("taunts", []), int(n / 4) - 1)
		return


func _emit_boss_bark(e: Combatant, lines: Array, idx: int, kind: String = "taunt") -> void:
	if lines.is_empty():
		return
	var line: String = str(lines[idx % lines.size()])
	log_line_is_speech = true
	battle_log_message.emit("[color=magenta]%s: \"%s\"[/color]" % [e.combatant_name, line])
	log_line_is_speech = false
	var face_key: String = str(int(e.get_meta("_boss_face_index", 0))) if e.has_meta("_boss_face_index") else "0"
	boss_combat_line.emit(e, line, "%s_%s" % [kind, face_key])

