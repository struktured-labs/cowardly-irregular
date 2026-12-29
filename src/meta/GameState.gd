extends Node

## GameState - Manages save/load, game state, and meta-manipulation
## Handles save corruption, time manipulation, and game constant editing

signal save_corrupted(corruption_level: float)
## Tick 178: emitted when a NEW corruption effect lands (added to
## corruption_effects). Distinct from save_corrupted which fires
## on every level increase regardless of whether a new effect was
## applied. UI uses this for the "Reality glitches: VISUAL_GLITCH"
## toast — without it the player has no surface for WHICH effect
## just got applied.
signal corruption_effect_added(effect: String)
## Fires on EVERY corruption_level write, not just raises past a threshold: load and New Game move it too, and an audio surface that only hears raises leaves a loaded corrupt save clean and a fresh save dirty. Named for cowir-autogrind to emit through later.
signal corruption_changed(level: float)
signal game_constant_modified(constant_name: String, old_value, new_value)
## A LIVE text-size change, for surfaces built ONCE and kept. Menus, overlays and cutscenes read the
## scale at construction and need nothing. A persistent HUD cannot: it was built before the change,
## so without this it stays exactly as it was -- which is the state a player sees right after
## raising the setting BECAUSE they could not read it (cowir-story, 2026-10-14).
## ⚠️ `settings_changed` on SettingsMenu is NOT this: measured 20 emits, ZERO `.connect(` anywhere
## in src/, so it reaches nothing. This signal exists to HAVE listeners.
signal text_size_scale_changed(scale: float)
## Tick 264: fired by BestiarySystem.mark_defeated when the per-monster
## kill count crosses a defined milestone (10/50/100/500). UI shows a
## Toast so the grinding loop gets visible reward feedback. BestiarySystem
## itself can't emit (static class, no instance), so the signal hangs off
## GameState — same pattern as save_corrupted / corruption_effect_added.
signal bestiary_kill_milestone(monster_id: String, monster_name: String, count: int)

const SAVE_DIR = "user://saves/"
const SAVE_EXTENSION = ".cowirsave"

## Current game state
var current_save_name: String = ""
var playtime_seconds: float = 0.0
var corruption_level: float = 0.0  # 0.0 to 1.0, affects save stability

## Macro volatility - persistent across battles, drifts up with Speculator use
var macro_volatility: float = 0.0  # 0.0-1.0, soft cap

## Player party state (references to Combatant nodes)
var player_party: Array[Dictionary] = []

## Party leader index (which party member leads the overworld sprite)
var party_leader_index: int = 0

## Economy
var party_gold: int = 500  # Starting gold

## Settings (exposed to UI)
var encounter_rate_multiplier: float = 1.0  # 0.0 to 2.0, controlled via settings menu
var debug_log_enabled: bool = false  # Show debug log overlay (default off)
var debug_all_pcs_unlocked: bool = false  # Bypass spotlight gates (autobattle_locked) on all PCs; off by default so the W1 spotlight-unlock arc plays normally
var show_controller_overlay: bool = true  # Show controller hint overlay during autogrind/battle
var music_volume: int = 100  # 0-100 percent
var sfx_volume: int = 100  # 0-100 percent
var voice_volume: int = 100  # 0-100 percent, the Voice bus (every spoken line)
var default_battle_speed: float = 0.375  # engine scale; labeled "1.5x" = BattleScene.DEFAULT_BATTLE_SPEED (struktured 2026-10-30)
var text_speed: String = "normal"  # slow | normal | fast | instant
# Tick 222: accessibility text-size multiplier. Consumers (CutsceneDialogue etc.) multiply base font sizes by this. 1.0 = default, 0.8 = compact, 1.25/1.5/2.0 = larger for readability.
var text_size_scale: float = 1.0  # 0.8 | 1.0 | 1.25 | 1.5 | 2.0


## The ONE writer, so a change cannot land without its signal. Direct assignment still compiles --
## a ratchet in test/ requires callers outside this file to come through here, because a silent
## assignment is exactly the defect this signal was added to fix.
func set_text_size_scale(value: float) -> void:
	var next: float = clampf(value, 0.8, 2.0)
	if is_equal_approx(next, text_size_scale):
		return
	text_size_scale = next
	text_size_scale_changed.emit(next)
# Tick 226: color-blind friendly palette. When true, DamageNumber swaps lime green → cyan (heal) and orange → bright yellow (crit) — both safer for deuteranopia/protanopia (red-green color blindness, ~5% of males).
var color_blind_mode: bool = false
var reduce_flashes: bool = false  # Accessibility: suppress full-screen battle flashes (photosensitivity)
## How late this player's speakers are, in ms (a TV or Bluetooth adds what the engine cannot measure). Only beat timing reads it.
const SOUND_DELAY_MAX_MS := 300
var sound_delay_ms: int = 0
var screen_shake_enabled: bool = true  # Master gate for camera/screen shake effects
## Advance/Confirm split (work order 2026-09-14). OFF: Advance only queues and Confirm commits.
## ON: the Advance press that fills the queue also commits it — the only behaviour before that date.
var advance_commits_at_limit: bool = false
## Left/Right as confirm and back (Carmelo, 2026-11-06). Off unless settings.json says otherwise.
var left_right_confirm: bool = false
## The companion's tip when the field menu opens. On unless settings.json says otherwise.
var companion_menu_tips: bool = true
var battle_fx_flags: Dictionary = {}  # Sparse per-feature juice overrides (BattleJuice.flag) — the 'ridiculous menu of toggles'
## Dynamic-dialogue master switch persisted to user settings; off by default on web and Android
## (LLMContext.dynamic_dialogue_default). SettingsMenu mirrors this to LLMService.llm_enabled at runtime.
var llm_enabled: bool = LLMContext.dynamic_dialogue_default()

## Phase-1 LLM-strategic-boss flag — opt-in; see BattleManager._should_use_llm_strategy.
var boss_llm_strategy_enabled: bool = false

## Party LLM dialogue flag — opt-in; see BattleManager._maybe_fire_party_line.
var party_llm_dialogue_enabled: bool = false

## Item 9: dash without holding the button — testing/accessibility toggle.
## Hold-to-dash (the `dash` input action) works regardless of this flag.
var dash_always_on: bool = false
## A TV remote has no button to hold, so it runs unless its player turned that off. Kept apart: a pad plugged in later still holds to dash.
var remote_walks: bool = false


## True when the party runs without a dash button held.
func runs_without_holding() -> bool:
	return dash_always_on or (KeyLabel.remote_only() and not remote_walks)


func set_runs_without_holding(on: bool) -> void:
	if KeyLabel.remote_only():
		remote_walks = not on
		dash_always_on = dash_always_on and on
	else:
		dash_always_on = on

## ── BYOK (Bring Your Own Key) — user-provided cloud LLM endpoint ──
##
## User directive 2026-06-22: power users want to plug in their own
## OpenAI / Anthropic-via-OpenRouter / Groq / etc key for a deeper
## model than the desktop default. The HTTPBackend already supports
## base_url + api_format + model + api_key — these fields persist the
## user's choice. SettingsMenu (future tick) writes them; LLMService
## reads them at backend probe time.
##
## Persisted ONLY in settings.json (per-machine), NEVER in per-save
## data — importing someone else's save must not carry their key.
##
## Web export: BYOK is gated off entirely because the browser sandbox
## can't safely hold secrets. Same gate as llm_enabled.
var llm_custom_backend_enabled: bool = false
var llm_custom_base_url: String = ""
var llm_custom_api_format: String = "openai"  ## "openai" | "ollama"
var llm_custom_model: String = ""
var llm_custom_api_key: String = ""  ## SENSITIVE — never log, never print
## Live voice (local TTS server): desktop only, SaveSystem skips these on web like llm_custom_*.
var tts_live_enabled: bool = false
var tts_server_url: String = "http://127.0.0.1:8004"
var tts_model: String = "chatterbox"
## Local model the game starts itself (LocalModelServer); both empty = off. Desktop only, like llm_custom_*.
var llm_local_server_path: String = ""
var llm_local_model_path: String = ""
## Prerendered hero dialogue (Settings: "Voiced Dialogue"). Off until the player
## turns it on — struktured has not ruled a default, so it follows the same opt-in
## pattern as left_right_confirm and tts_live_enabled. Boss and NPC clips already
## in the manifest keep playing either way.
var voiced_dialogue_enabled: bool = false


## ── LLM Rebalance Daemon ───────────────────────────────────────────
##
## User directive 2026-06-22: "the game needs to be constantly
## attempting to rebalance itself using the llm as guidance".
## Opt-in master switch; daemon is the RebalanceDaemon instance below.
var llm_rebalance_enabled: bool = false
var rebalance_daemon: RebalanceDaemon = null


## BYOK can reach an endpoint only with both of these. The Settings toggle and LLMService share this one test.
func byok_config_complete() -> bool:
	return llm_custom_base_url.strip_edges() != "" and llm_custom_model.strip_edges() != ""


## Mask the API key for UI display: 'sk-abcd…WXYZ' style. The full key
## stays in llm_custom_api_key. This helper is the ONLY safe way to
## surface the key value in logs, settings panels, or telemetry.
func get_llm_custom_api_key_masked() -> String:
	var k := llm_custom_api_key
	if k == "":
		return ""
	if k.length() <= 8:
		return "•".repeat(k.length())
	return k.substr(0, 4) + "…" + k.substr(k.length() - 4)

## Shipped values for every tunable constant — the ONE authority New Game and the load path both rebuild from, so they can never drift apart.
const DEFAULT_GAME_CONSTANTS := {
	"exp_multiplier": 1.0,
	"gold_multiplier": 1.0,
	"damage_multiplier": 1.0,
	"healing_multiplier": 1.0,
	"encounter_rate": 1.0,
	"drop_rate_multiplier": 1.0,
}

## Modifiable by Scriptweaver, and ALSO the store for cutscene_flag_* / dungeon_flags / bestiary keys — which is why the load path rebuilds it instead of merging onto the live dict.
var game_constants: Dictionary = DEFAULT_GAME_CONSTANTS.duplicate(true)

## Tick 418: persistent battle counter. Pre-fix this lived only on
## GameLoop.battles_won as a session-local int that never made it to
## save data — every game restart reset to 0. SaveSystem and
## CutsceneDirector both tried to read a non-existent
## BattleManager.total_battles_won field and silently got 0
## (CutsceneDirector's "playstyle has been more automated" gating
## requires total_battles >= 20 and never fired). Now GameState owns
## the canonical count, persisted via to_dict, and GameLoop syncs
## its session counter to match.
var battles_won: int = 0

## Full Banks unleashed — five actions for four AP, the top of the AP economy (struktured, design B).
var full_banks_unleashed: int = 0

## Autogrind sessions finished on THIS run (#193). AutogrindSystem.session_history is machine-global and capped, so the Records page counts here instead.
var autogrind_sessions: int = 0
## Seconds this run spent grinding, and its best grind (most EXP; 0-battle starts never count). Per-run like the count above (#193).
var autogrind_seconds: float = 0.0
var autogrind_best: Dictionary = {}

## Spotlight duels won — the five 1v1 fights that unlock each party member.
##
## struktured ruling 2026-07-29: "the fights which unlock each of the 5 party members — remove
## from the ratio." They ARE battles the player fought and won, so they belong in battles_won and
## in Records; they are NOT evidence about automation, so the automation ratio subtracts them.
##
## The split matters because battles_won is BOTH a display number and the ratio's denominator, and
## those two want different answers. Previously duels were excluded from both — which made Records
## under-count by five AND inflated the ratio, since a short denominator on a manual-only fight
## always biases toward "automator" (cowir-ai: excluding hand-fought duels from the denominator of
## an automation ratio is backwards on its face).
var spotlight_duels_won: int = 0


## Battles that count as evidence about HOW the player fights. Duels are forced-manual and
## tutorialised, so they say nothing about a player's automation habits either way.
func organic_battles_won() -> int:
	return maxi(0, battles_won - spotlight_duels_won)

## Tick 453: persistent record of bosses defeated at least once.
## Read by BattleManager when the pattern_recognition passive is
## equipped — repeat encounters with a recorded boss get an extra
## damage multiplier (Combatant attack stat already gets the flat
## stat_mods.attack_multiplier from PassiveSystem, this is the
## additional "learn patterns faster" bonus the meta_effect.boss_
## pattern_memory authors).
var previously_fought_bosses: Array[String] = []

## Tick 454: speedrun_timer passive's meta_effects.show_splits +
## track_personal_best. Each defeated boss records the elapsed
## playtime at defeat (boss_splits) plus the best (lowest) playtime
## to defeat the same boss across runs (boss_personal_best). Both
## persist via to_dict so PBs survive quit-and-resume and a fresh
## sub-300s W1 mordaine kill displays correctly even after a
## graveyard side-quest detour later.
var boss_splits: Dictionary = {}
var boss_personal_best: Dictionary = {}

## Meta-save features (unlocked by Time Mage)
var meta_features: Dictionary = {
	"autosave_enabled": false,
	"rewind_enabled": false,
	"restore_points_enabled": false,
	"max_restore_points": 0
}

## Save history for Time Mage rewind
var save_history: Array[Dictionary] = []
var max_history_size: int = 10

## Corruption effects
var corruption_effects: Array[String] = []

## Lens system (layer 3 of the character model — see docs/design/lens-system-*).
## struktured ruling 2026-07-27: Lenses are POOLED, so ownership is party-wide and assignment is
## a free, unrestricted mapping — there is no binding to whoever landed the killing blow.
## Recipe axes unlocked by defeating a masterite of that axis (idempotent; 5 masterites share one axis).
var unlocked_lens_recipes: Array[String] = []
## Autobattle recipes each character has earned by playing by hand (struktured 2026-11-29: "recipe learned card: make it happen").
## Per run like the Lens recipes above: saved under "autobattle_recipes", cleared by reset_game_state().
var recipe_ledger: RecipeLedger = RecipeLedger.new()
## {actor_id, recipe_id} earned but not yet shown. GameLoop shows them after a won battle's victory screen;
## a card earned in a fight that was fled or lost waits for the next won one. Never saved: a battle cannot be saved mid-fight.
var _pending_recipe_reveals: Array = []
## Crafted Lenses in the shared pool. One per axis — crafting is gated on not already owning it.
var owned_lenses: Array[String] = []
## char_id -> axis. A Lens appears at most once here; equipping elsewhere MOVES it.
var lens_assignments: Dictionary = {}

## Serialization bucket for GameLoop.equipment_pool (the live store). Written
## GameLoop→here on sync, read here→GameLoop on load, never the reverse, so
## the two can't drift the way equipment_inventory did.
var equipment_pool: Dictionary = {"weapons": [], "armors": [], "accessories": []}
## Item and gear ids picked up and not yet looked at in a menu (struktured 2026-11-01: "a newly picked up item should
## draw attention to itself"). An id leaves when the cursor rests on its row; picking more up puts it back, because that is news.
var unseen_items: Array[String] = []

## World progression — tracks which worlds are unlocked and story flags
var current_world: int = 1  # 1-6
## Necromancer permakill exterminations — species filtered from encounter draws forever (per-save)
var permakilled_monster_types: Array[String] = []
var worlds_unlocked: int = 1  # Highest world unlocked (1 = only medieval)
var story_flags: Dictionary = {}  # Generic flag store: "w1_boss_defeated": true, etc.

## Pending boss defeat — set by dungeon scenes before triggering a boss battle.
## Read by GameLoop._on_battle_ended on victory to apply the appropriate flags.
## Schema: {
##   "story_flags": Array[String] (always-set on victory),
##   "constants": Array[String] (game_constants[k]=true on victory),
##   "dungeon_flag": String (optional, set on game_constants["dungeon_flags"] — tick 154; legacy saves stored on player_party[0]),
##   "unlock_world": bool (optional, advance worlds_unlocked once),
##   "unlock_story_flag": String (optional, set as story flag on victory),
##   "defeat_cutscene": String (optional, played by dungeon when scene re-instantiates)
## }
var pending_boss_defeat: Dictionary = {}
## The boss whose intro a dungeon cutscene just played; the spawner drops that row's in-battle intro once, then clears it. Not saved.
var boss_intro_cutscene_for: String = ""

var playtime_paused: bool = false

## Day/night clock (struktured directive 2026-07-16): phase 0..1 over a full cycle.
## Consumers already shipped inert: BattleEnemySpawner night_monster_multiplier seam,
## autogrind parity, music night bus, interior tint — all gate on is_night() +
## game_constants defaults, so the clock landing flips nothing until struktured's numbers.
signal time_of_day_changed(band: String)

const DAY_PHASE_NEW_GAME: float = 0.15
var day_phase: float = DAY_PHASE_NEW_GAME

## Weather (2026-09-04, Philly demo-night suggestion): GameState-owned so villages,
## battle, saves, and autobattle scripts all agree — WeatherSystem is a renderer of this.
signal weather_changed(condition: String)

## Per-world weighted vocabulary; W6 abstract is weatherless BY DESIGN (like Vertex).
const WEATHER_VOCAB: Dictionary = {
	1: [{"id": "clear", "weight": 55, "min_s": 90.0, "max_s": 240.0},
		{"id": "rain", "weight": 30, "min_s": 45.0, "max_s": 120.0},
		{"id": "storm", "weight": 15, "min_s": 40.0, "max_s": 90.0}],
	2: [{"id": "clear", "weight": 70, "min_s": 90.0, "max_s": 240.0},
		{"id": "drizzle", "weight": 30, "min_s": 45.0, "max_s": 120.0}],
	3: [{"id": "clear", "weight": 40, "min_s": 60.0, "max_s": 150.0},
		{"id": "fog", "weight": 60, "min_s": 60.0, "max_s": 180.0}],
	4: [{"id": "clear", "weight": 30, "min_s": 60.0, "max_s": 120.0},
		{"id": "smog", "weight": 70, "min_s": 60.0, "max_s": 180.0}],
	5: [{"id": "clear", "weight": 50, "min_s": 60.0, "max_s": 150.0},
		{"id": "glitchstorm", "weight": 50, "min_s": 30.0, "max_s": 90.0}],
	6: [{"id": "clear", "weight": 100, "min_s": 3600.0, "max_s": 3600.0}],
}

var weather_condition: String = "clear"
var weather_timer: float = 0.0
var _weather_world: int = 0

## LLM event log — append-only ring buffer of deterministic game facts.
## Instantiated in _ready() so it is always available to LLM subsystems.
var event_log: EventLog = null


## The field companion's per-save block (CompanionData.default_state); he is never in player_party.
var companion: Dictionary = CompanionData.default_state()


func companion_joined() -> bool:
	return is_story_flag_set(CompanionData.FLAG_WITH_PARTY)


## The join scene's one outcome: flags, state, and the Calibrant's party override on an enemy.
func join_companion() -> void:
	game_constants[CompanionData.FLAG_JOIN_COMPLETE] = true
	set_story_flag(CompanionData.FLAG_JOIN_COMPLETE.trim_prefix("cutscene_flag_"))
	set_story_flag(CompanionData.FLAG_WITH_PARTY, true)
	set_story_flag(CompanionData.FLAG_LATE_JOIN_PENDING, false)
	companion["state"] = "with_party"
	companion["faction"] = "enemy"
	companion["faction_override"] = "party"
	if not (companion.get("script") is Dictionary) or (companion["script"] as Dictionary).is_empty():
		companion["script"] = CompanionData.default_script()


## Saves from before he existed: past the W4 naming with no join, he never appears; in W2-W4, a late join is owed.
func migrate_companion_for_old_saves() -> void:
	if game_constants.get(CompanionData.FLAG_JOIN_COMPLETE, false) or story_flags.get(CompanionData.FLAG_ARC_SKIPPED, false):
		return
	if game_constants.get("cutscene_flag_world4_chapter4_complete", false):
		set_story_flag(CompanionData.FLAG_ARC_SKIPPED, true)
		set_story_flag(CompanionData.FLAG_LATE_JOIN_PENDING, false)
	elif maxi(current_world, worlds_unlocked) >= 2:
		set_story_flag(CompanionData.FLAG_LATE_JOIN_PENDING, true)


## Story flag helpers
func set_story_flag(flag_name: String, value: bool = true) -> void:
	story_flags[flag_name] = value

## A pool monster's first-sighting intro plays once per save; set only when its panel shows in a live battle.
func pool_intro_heard(species: String) -> bool:
	var heard = game_constants.get("pool_intro_heard", {})
	return heard is Dictionary and bool((heard as Dictionary).get(species, false))


func mark_pool_intro_heard(species: String) -> void:
	var prior = game_constants.get("pool_intro_heard", {})
	var heard: Dictionary = (prior as Dictionary).duplicate() if prior is Dictionary else {}
	heard[species] = true
	game_constants["pool_intro_heard"] = heard


func get_story_flag(flag_name: String) -> bool:
	return story_flags.get(flag_name, false)


## Tick 335: centralized dual-namespace story-flag check. Mirrors the
## ad-hoc pattern in WanderingNPC._flag_set (line ~291), QuestLog
## ._is_quest_flag_set (line ~334), and QuestTracker (line ~94) so
## scattered call sites can converge on a single source of truth.
##
## Checks three places:
##   1. story_flags[flag]                       (the canonical store)
##   2. game_constants["cutscene_flag_" + flag] (cutscene-side writes)
##   3. game_constants[flag]                    (legacy bare-name writes)
##
## Pre-fix the bare get_story_flag() was used by ~7 readers
## (OverworldScene Castle Harmonia gate, HarmoniaVillage Suburban
## portal gate, etc) that would silently disagree with QuestLog /
## WanderingNPC after a save format migration or debug toggle that
## set ONLY the cutscene_flag_ variant. Routing those readers through
## this helper closes the disagreement at the boundary.
func is_story_flag_set(flag_name: String) -> bool:
	if flag_name == "":
		return false
	if story_flags.get(flag_name, false):
		return true
	if game_constants.get("cutscene_flag_" + flag_name, false):
		return true
	if bool(game_constants.get(flag_name, false)):
		return true
	# 4th namespace CANONICALIZED here (2026-07-18): dungeon boss flags live in game_constants.dungeon_flags — QuestLog patched this locally 2026-07-15, but every OTHER consumer (MasteriteEncounter prereqs = all four W1 Masterites invisible, struktured cap) kept missing it.
	var dflags: Variant = game_constants.get("dungeon_flags", {})
	return dflags is Dictionary and bool((dflags as Dictionary).get(flag_name, false))

## True once the player may know Castle Harmonia exists: Theron's reveal has played, or a save is already past it (a dragon seal broken, the castle fought in, World 2 open).
func castle_harmonia_revealed() -> bool:
	if is_world_unlocked(2):
		return true
	for flag in ["world1_harmonia_after_cave_complete", "castle_warden_defeated", "world1_mordaine_defeated"]:
		if is_story_flag_set(flag):
			return true
	if not is_story_flag_set("rat_king_defeated"):
		return false
	for flag in ["fire_dragon_defeated", "ice_dragon_defeated", "lightning_dragon_defeated", "shadow_dragon_defeated"]:
		if is_story_flag_set(flag):
			return true
	return false


func unlock_next_world() -> void:
	if worlds_unlocked < 6:
		worlds_unlocked += 1
		print("[GAMESTATE] World %d unlocked!" % worlds_unlocked)

func is_world_unlocked(world_num: int) -> bool:
	return world_num <= worlds_unlocked


func _ready() -> void:
	_ensure_save_directory()
	event_log = EventLog.new()
	rebalance_daemon = RebalanceDaemon.new()


func _process(delta: float) -> void:
	if not playtime_paused:
		playtime_seconds += delta
		_advance_day_phase(delta)
		_advance_weather(delta)


## Clock advances with playtime (battles included — night can fall mid-dungeon).
func _advance_day_phase(delta: float) -> void:
	var cycle_minutes: float = float(game_constants.get("day_cycle_minutes", 24.0))
	if cycle_minutes <= 0.0:
		return
	var before: String = get_time_of_day_name()
	day_phase = fposmod(day_phase + delta / (cycle_minutes * 60.0), 1.0)
	var after: String = get_time_of_day_name()
	if after != before:
		time_of_day_changed.emit(after)


## Jumps the clock (an inn's night). Fires time_of_day_changed when the band moves, like _advance_day_phase and the save load.
func set_day_phase(phase: float) -> void:
	var before: String = get_time_of_day_name()
	day_phase = fposmod(phase, 1.0)
	if get_time_of_day_name() != before:
		time_of_day_changed.emit(get_time_of_day_name())


func get_time_of_day_name() -> String:
	var p: float = fposmod(day_phase, 1.0)
	if p < 0.10:
		return "dawn"
	if p < 0.50:
		return "day"
	if p < 0.60:
		return "dusk"
	return "night"


func is_night() -> bool:
	return get_time_of_day_name() == "night"


## Weather clock — advances with playtime like the day phase; a world change re-rolls
## here rather than depending on every current_world writer remembering to notify.
func _advance_weather(delta: float) -> void:
	if _weather_world != current_world:
		_weather_world = current_world
		_roll_weather()
		return
	weather_timer -= delta
	if weather_timer <= 0.0:
		_roll_weather()


func _roll_weather() -> void:
	var vocab: Array = WEATHER_VOCAB.get(current_world, WEATHER_VOCAB[6])
	var total: int = 0
	for entry in vocab:
		total += int(entry.get("weight", 0))
	var pick: int = randi_range(1, maxi(total, 1))
	var chosen: Dictionary = vocab[0]
	for entry in vocab:
		pick -= int(entry.get("weight", 0))
		if pick <= 0:
			chosen = entry
			break
	weather_timer = randf_range(float(chosen.get("min_s", 60.0)), float(chosen.get("max_s", 120.0)))
	var before := weather_condition
	weather_condition = str(chosen.get("id", "clear"))
	if weather_condition != before:
		weather_changed.emit(weather_condition)


func get_weather() -> String:
	return weather_condition


## Debug / quest / future-Scriptweaver hook: pin a condition for a duration.
func set_weather(condition: String, duration: float = 120.0) -> void:
	_weather_world = current_world
	weather_timer = maxf(duration, 1.0)
	var before := weather_condition
	weather_condition = condition
	if weather_condition != before:
		weather_changed.emit(weather_condition)


static func all_weather_conditions() -> Array[String]:
	var out: Array[String] = []
	for world in WEATHER_VOCAB:
		for entry in WEATHER_VOCAB[world]:
			var id := str(entry.get("id", ""))
			if id != "" and not out.has(id):
				out.append(id)
	return out


## Save/Load system
func _ensure_save_directory() -> void:
	"""Create save directory if it doesn't exist"""
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		DirAccess.make_dir_absolute(SAVE_DIR)


func _read_party_formation() -> int:
	return BattleFormation.current


func _write_party_formation(index: int) -> void:
	BattleFormation.current = clampi(index, 0, BattleFormation.NAMES.size() - 1)


func _create_save_data() -> Dictionary:
	"""Create save data dictionary.
	Bug fix (2026-04-30): added macro_volatility and current_save_name —
	previously these were declared as state but never serialized, so
	macro_volatility (Speculator drift) reset to 0.0 on every load."""
	return {
		"version": "0.1.0",
		"timestamp": Time.get_unix_time_from_system(),
		"playtime": playtime_seconds,
		"day_phase": day_phase,
		"weather_condition": weather_condition,
		"weather_timer": weather_timer,
		"corruption_level": corruption_level,
		"macro_volatility": macro_volatility,
		"party_gold": party_gold,
		"player_party": player_party.duplicate(true),
		"party_leader_index": party_leader_index,
		"party_formation": _read_party_formation(),
		"game_constants": game_constants.duplicate(),
		"permakilled_monster_types": permakilled_monster_types.duplicate(),
		"meta_features": meta_features.duplicate(),
		"corruption_effects": corruption_effects.duplicate(),
		"unlocked_lens_recipes": unlocked_lens_recipes.duplicate(),
		"owned_lenses": owned_lenses.duplicate(),
		"lens_assignments": lens_assignments.duplicate(),
		"equipment_pool": equipment_pool.duplicate(true),
		"unseen_items": unseen_items.duplicate(),
		"current_world": current_world,
		"worlds_unlocked": worlds_unlocked,
		"story_flags": story_flags.duplicate(),
		"current_save_name": current_save_name,
		# Copy for a machine that has no settings.json yet. When that file exists it wins — see _apply_save_data.
		"llm_enabled": llm_enabled,
		"boss_llm_strategy_enabled": boss_llm_strategy_enabled,
		"party_llm_dialogue_enabled": party_llm_dialogue_enabled,
		"llm_rebalance_enabled": llm_rebalance_enabled,
		"dash_always_on": dash_always_on,
		"activated_crystals": activated_crystals.duplicate(),
		"quests": quests.duplicate(true),
		"world_atlas": world_atlas.duplicate(true),
		"companion": companion.duplicate(true),
		"event_log": event_log.serialize() if event_log != null else [],
		"rebalance_daemon": rebalance_daemon.to_dict() if rebalance_daemon != null else {},
		## Tick 418: persist the canonical battle counter so
		## CutsceneDirector's autobattle-ratio gating and any other
		## "total battles >= N" thresholds actually fire after enough
		## play. Pre-fix this lived only on GameLoop and reset to 0
		## every restart.
		"battles_won": battles_won,
		"full_banks_unleashed": full_banks_unleashed,
		"autogrind_sessions": autogrind_sessions,
		"autogrind_seconds": autogrind_seconds,
		"autogrind_best": autogrind_best.duplicate(),
		"spotlight_duels_won": spotlight_duels_won,
		## Tick 453: persist the boss-memory list so the pattern_
		## recognition bonus survives a save+load.
		"previously_fought_bosses": previously_fought_bosses,
		## Tick 454: persist speedrun splits + PBs.
		"boss_splits": boss_splits.duplicate(true),
		"boss_personal_best": boss_personal_best.duplicate(true),
		"autobattle_recipes": recipe_ledger.to_dict(),
		## Tick 413: persist save_history so Time Mage rewinds and
		## tick-412 restore points survive save+quit cycles. Pre-fix
		## save_history was in-memory only — quit the game and every
		## restore point evaporated, defeating the "you can revert
		## later" design of the restore_point ability. Strip nested
		## save_history from each snapshot to prevent recursive bloat
		## (each snapshot is already a full save_data; embedding
		## another save_history inside would double the file size per
		## generation). The serialized list is capped naturally by
		## max_history_size (5 default).
		"save_history": _serialize_save_history(),
	}


## Tick 413: deep-strip nested save_history from each snapshot so
## persisting the rewind ring buffer doesn't cause recursive bloat.
func _serialize_save_history() -> Array:
	var out: Array = []
	for snapshot in save_history:
		if not (snapshot is Dictionary):
			continue
		var stripped: Dictionary = snapshot.duplicate(true)
		if stripped.has("save_history"):
			stripped.erase("save_history")
		out.append(stripped)
	return out


## settings.json is the machine's Dynamic Dialogue choice. A save snapshot must not replace it.
func _settings_file_owns_dialogue_preference() -> bool:
	if not is_inside_tree():
		return false
	return FileAccess.file_exists(SaveSystem.SETTINGS_PATH)


## ⛔ A FIELD WITH A SIGNAL MUST BE RESTORED THROUGH THE SIGNAL. `time_of_day_changed` is fired ONLY
## by _advance_day_phase, so the day_phase write below crossed bands and told nobody. SoundManager's
## night ambience and the MusicNight low-pass are signal-driven after _ready, and the only thing that
## re-derives them is GameLoop._start_exploration — so a load that does not rebuild the scene leaves
## both on the old band. Narrow and self-healing today (F3 on the post-battle screen — BATTLE state
## with no active battle is the one route past the guards); the point is that a fourth route inherits
## the notification rather than the gap. corruption_level already pairs its write with an emit here.
##
## ⚠️ Keep additions inside this function SHORT: test_save_audit_part2_regression pins
## `macro_volatility = ...` within `src.substr(idx, 1500)` of the declaration, so a comment block in
## the body pushes a later line out of the window and reds a behaviourally-correct change.
func _apply_save_data(save_data: Dictionary) -> void:
	"""Apply loaded save data to game state"""
	if save_data.has("playtime"):
		playtime_seconds = save_data["playtime"]
	if save_data.has("day_phase"):
		## The listener, not just the number — same pairing corruption_level has below. See the header.
		var band_before: String = get_time_of_day_name()
		day_phase = clampf(float(save_data["day_phase"]), 0.0, 1.0)
		if get_time_of_day_name() != band_before:
			time_of_day_changed.emit(get_time_of_day_name())
	if save_data.has("weather_condition"):
		weather_condition = str(save_data["weather_condition"])
		weather_timer = maxf(float(save_data.get("weather_timer", 0.0)), 0.0)
	if save_data.has("corruption_level"):
		## Tick 156: float() coerce + clampf to documented [0.0, 1.0]
		## range. Pre-fix a corrupted save with negative or >1.0 value
		## would propagate: add_corruption clamps on add but read sites
		## (save_corrupted signal arg, _apply_random_corruption_effect)
		## could fire with out-of-range. Sealing at load.
		corruption_level = clampf(float(save_data["corruption_level"]), 0.0, 1.0)
		corruption_changed.emit(corruption_level)
	if save_data.has("macro_volatility"):
		macro_volatility = float(save_data["macro_volatility"])
	if save_data.has("party_gold"):
		party_gold = save_data["party_gold"]
	if save_data.has("player_party"):
		# JSON.parse returns generic Array — direct assignment to
		# Array[Dictionary] silently fails (SCRIPT ERROR, no crash) and
		# leaves player_party at its default []. (2026-05-12 audit:
		# same root cause as the Combatant.from_dict typed-array fix.)
		## Tick 163: cap at MAX_PARTY_SIZE (CLAUDE.md strict-5) +
		## sanitize per-entry inventory dict (mirrors tick 162's
		## Combatant.inventory cleanup but on the GameState snapshot
		## dict, which ShopScene reads directly without going through
		## Combatant.from_dict). Drops oldest-first if oversized so
		## party_leader_index resolution against position 0 stays
		## meaningful for the player's primary character.
		const MAX_PARTY_SIZE: int = 5
		var typed_party: Array[Dictionary] = []
		for entry in save_data["player_party"]:
			if not (entry is Dictionary):
				continue
			var copied: Dictionary = entry.duplicate(true)
			if copied.has("inventory") and copied["inventory"] is Dictionary:
				var raw_inv: Dictionary = copied["inventory"]
				var sanitized: Dictionary = {}
				for item_id in raw_inv.keys():
					var key: String = str(item_id)
					if key == "":
						continue
					var qty: int = int(raw_inv[item_id])
					if qty <= 0:
						continue
					sanitized[key] = qty
				copied["inventory"] = sanitized
			typed_party.append(copied)
		while typed_party.size() > MAX_PARTY_SIZE:
			# Drop newest (back) — strict-5 party means positions 0-4
			# are the canonical starters (Fighter/Cleric/Mage/Rogue/
			# Bard). Anything beyond is save corruption or migration
			# from an older variable-size design. Trim the tail so the
			# canonical roster's leader-position semantics survive.
			typed_party.pop_back()
		# Resolve legacy job_aliases here too — without this, the carefully-
		# resolved IDs that SaveSystem._deserialize_party writes BEFORE
		# from_dict get silently overwritten with raw aliased IDs (white_mage
		# / black_mage / thief) when game_state.player_party deserializes.
		# Resolving in-place means any caller of from_dict — SaveSystem,
		# time-rewind restore, save-migration tooling — gets canonical IDs.
		var tree: SceneTree = Engine.get_main_loop() as SceneTree
		var job_system: Node = null
		if tree != null and tree.root != null:
			job_system = tree.root.get_node_or_null("JobSystem")
		if job_system != null and job_system.has_method("resolve_job_id"):
			for entry in typed_party:
				if entry.has("job_id") and entry["job_id"] is String:
					entry["job_id"] = job_system.resolve_job_id(entry["job_id"])
				if entry.has("job") and entry["job"] is String:
					entry["job"] = job_system.resolve_job_id(entry["job"])
				if entry.has("secondary_job_id") and entry["secondary_job_id"] is String:
					entry["secondary_job_id"] = job_system.resolve_job_id(entry["secondary_job_id"])
		player_party = typed_party
	if save_data.has("party_leader_index"):
		## Tick 155: int() coerce (JSON.parse returns numeric as
		## float) + clamp to valid range. Pre-fix a corrupted save
		## with an out-of-range index would crash the next consumer
		## reading player_party[party_leader_index]. The clamp uses
		## the loaded player_party.size() — make sure this line
		## stays AFTER the player_party load above. If the saved
		## index is invalid we fall back to 0 (defensive: max with 0
		## handles the empty-party edge case where size()-1 = -1).
		var raw_idx: int = int(save_data["party_leader_index"])
		var max_idx: int = max(0, player_party.size() - 1)
		party_leader_index = clampi(raw_idx, 0, max_idx)
	# Absent key keeps the live row here. Partial applies omit it; the file load resets old saves.
	if save_data.has("party_formation"):
		_write_party_formation(int(save_data["party_formation"]))
	## Tick 363: type-guard Dictionary/Array reads so a corrupted save
	## with null / int / string in these slots warns + skips instead of
	## crashing _apply_save_data with `Trying to assign a value of type
	## 'X' to a variable of type 'Dictionary'`. Same defensive shape as
	## tick 362's player.position guard in SaveSystem.
	if save_data.has("permakilled_monster_types"):
		# typed-array coercion (JSON gives generic Array — direct assign silently keeps [])
		permakilled_monster_types.clear()
		var raw_pk: Variant = save_data["permakilled_monster_types"]
		if raw_pk is Array:
			for x in raw_pk:
				permakilled_monster_types.append(str(x))
	else:
		# absent key = that playthrough permakilled nothing; keeping the live list would EXTERMINATE species this save never touched, since Necromancer permakill removes them from all three spawn paths
		permakilled_monster_types.clear()
	if save_data.has("game_constants"):
		# tick 112 merged onto the LIVE dict (keeps defaults a save predates) — but this dict also holds every cutscene_flag_/dungeon_flags/bestiary key, so the prior save's story progress leaked in while story_flags was replaced; rebuild from DEFAULTS then merge, keeping tick 112 and making the loaded save authoritative
		var raw_gc: Variant = save_data["game_constants"]
		if raw_gc is Dictionary:
			var saved: Dictionary = raw_gc
			var rebuilt: Dictionary = DEFAULT_GAME_CONSTANTS.duplicate(true)
			for key in saved.keys():
				rebuilt[key] = saved[key]
			game_constants = rebuilt
		else:
			push_warning("[GameState] _apply_save_data: game_constants malformed (type=%s) — keeping defaults" % typeof(raw_gc))
	if save_data.has("meta_features"):
		## Tick 150: same MERGE pattern as game_constants (tick 112).
		## Pre-fix this replaced the dict wholesale — old saves missing
		## later-added default keys (e.g. a new "restore_points_v2" entry)
		## would silently lose the defaults on load, leaving consumers
		## crashing on missing-key access. Merging preserves both the
		## saved values AND any defaults the save didn't know about.
		var raw_meta: Variant = save_data["meta_features"]
		if raw_meta is Dictionary:
			var saved_meta: Dictionary = raw_meta
			for key in saved_meta.keys():
				# anchor JSON's floats/truthiness to the default's type so saves stay cycle-stable
				if meta_features.has(key) and meta_features[key] is int:
					meta_features[key] = int(saved_meta[key])
				elif meta_features.has(key) and meta_features[key] is bool:
					meta_features[key] = bool(saved_meta[key])
				else:
					meta_features[key] = saved_meta[key]
		else:
			push_warning("[GameState] _apply_save_data: meta_features malformed (type=%s) — keeping defaults" % typeof(raw_meta))
	if save_data.has("corruption_effects"):
		var raw_ce: Variant = save_data["corruption_effects"]
		if raw_ce is Array:
			var typed_corruption: Array[String] = []
			for ce in raw_ce:
				typed_corruption.append(str(ce))
			corruption_effects = typed_corruption
		else:
			push_warning("[GameState] _apply_save_data: corruption_effects malformed (type=%s) — keeping current list" % typeof(raw_ce))
	else:
		# absent key = an uncorrupted playthrough; keeping the live list carried the prior save's stat_drain/ability_corruption into a clean run — every roster entry has a live consumer
		corruption_effects.clear()

	# Lens system. JSON.parse returns untyped Array, and assigning that straight to an
	# Array[String] is a SILENT script error that leaves the field at its default — the
	# documented trap that ate party data before. Coerce element-by-element.
	for lens_field in ["unlocked_lens_recipes", "owned_lenses"]:
		if not save_data.has(lens_field):
			# absent key = that playthrough had NO Lenses; keeping the live list handed it the prior save's pool (measured: 3 of 5 local saves predate the key)
			match lens_field:
				"unlocked_lens_recipes": unlocked_lens_recipes.clear()
				"owned_lenses": owned_lenses.clear()
			continue
		var raw_lens: Variant = save_data[lens_field]
		if raw_lens is Array:
			var typed_lens: Array[String] = []
			for entry in raw_lens:
				typed_lens.append(str(entry))
			match lens_field:
				"unlocked_lens_recipes": unlocked_lens_recipes = typed_lens
				"owned_lenses": owned_lenses = typed_lens
		else:
			push_warning("[GameState] _apply_save_data: %s malformed (type=%s) — keeping current list" % [lens_field, typeof(raw_lens)])

	if save_data.has("lens_assignments"):
		var raw_la: Variant = save_data["lens_assignments"]
		if raw_la is Dictionary:
			lens_assignments.clear()
			for char_id in raw_la:
				lens_assignments[str(char_id)] = str(raw_la[char_id])
		else:
			push_warning("[GameState] _apply_save_data: lens_assignments malformed (type=%s) — keeping current map" % typeof(raw_la))
	else:
		# pre-Lens save had no assignments, so anything equipped here is the prior save's — same authoritative-load rule as quests/crystals (2026-07-02)
		lens_assignments.clear()

	# Equipment pool: JSON hands back generic Arrays, so coerce each slot
	# explicitly. A silent [] here is a player losing every drop they own.
	if save_data.has("equipment_pool"):
		var raw_pool: Variant = save_data["equipment_pool"]
		if raw_pool is Dictionary:
			var typed_pool: Dictionary = {"weapons": [], "armors": [], "accessories": []}
			for slot_key in typed_pool.keys():
				var raw_slot: Variant = raw_pool.get(slot_key, [])
				if raw_slot is Array:
					for entry in raw_slot:
						typed_pool[slot_key].append(str(entry))
				else:
					push_warning("[GameState] _apply_save_data: equipment_pool['%s'] malformed (type=%s) — slot left empty" % [slot_key, typeof(raw_slot)])
			equipment_pool = typed_pool
		else:
			push_warning("[GameState] _apply_save_data: equipment_pool malformed (type=%s) — keeping current pool" % typeof(raw_pool))
	else:
		# pre-pool save owned no shared gear; keeping the live pool handed it the other save's drops (measured: 2 of 5 local saves predate the key)
		equipment_pool = {"weapons": [], "armors": [], "accessories": []}
	# Typed coercion: a JSON Array assigned to Array[String] aborts the load. A save from before the key has nothing new.
	unseen_items.clear()
	if save_data.get("unseen_items") is Array:
		for entry in save_data["unseen_items"]:
			if str(entry) != "" and not unseen_items.has(str(entry)):
				unseen_items.append(str(entry))
	## Tick 156: world bookkeeping is int 1-6 (matches the 6 worlds
	## shipped). Coerce from JSON's float + clamp to valid range so
	## a corrupted save with 0 or 99 doesn't leak into is_world_unlocked
	## (which compares world_num <= worlds_unlocked — 99 would
	## "unlock" all worlds) or WorldMapMenu's display label.
	if save_data.has("current_world"):
		current_world = clampi(int(save_data["current_world"]), 1, 6)
	# Weather world-pin AFTER current_world lands — else the pre-load world re-rolls
	# away the saved condition on the first frame. Old saves (no key) re-roll fresh.
	_weather_world = current_world if save_data.has("weather_condition") else 0
	if save_data.has("worlds_unlocked"):
		worlds_unlocked = clampi(int(save_data["worlds_unlocked"]), 1, 6)
	if save_data.has("story_flags"):
		# Tick 363: type-guard before .duplicate() — a corrupted save with
		# story_flags=null would crash with Invalid call .duplicate on Nil.
		var raw_sf: Variant = save_data["story_flags"]
		if raw_sf is Dictionary:
			story_flags = raw_sf.duplicate()
		else:
			push_warning("[GameState] _apply_save_data: story_flags malformed (type=%s) — keeping current flags" % typeof(raw_sf))
	if save_data.has("current_save_name"):
		current_save_name = save_data["current_save_name"]
	if save_data.has("llm_enabled") and not _settings_file_owns_dialogue_preference():
		llm_enabled = bool(save_data["llm_enabled"])
		# Menu reads this field; NPCs read LLMService. A GameState that is not in the tree must not retune the live service.
		if is_inside_tree():
			var llm_svc := get_node_or_null("/root/LLMService")
			if llm_svc != null and "llm_enabled" in llm_svc:
				llm_svc.llm_enabled = llm_enabled
	if save_data.has("boss_llm_strategy_enabled"):
		boss_llm_strategy_enabled = bool(save_data["boss_llm_strategy_enabled"])
	if save_data.has("party_llm_dialogue_enabled"):
		party_llm_dialogue_enabled = bool(save_data["party_llm_dialogue_enabled"])
	if save_data.has("llm_rebalance_enabled"):
		llm_rebalance_enabled = bool(save_data["llm_rebalance_enabled"])
	if save_data.has("dash_always_on"):
		dash_always_on = bool(save_data["dash_always_on"])
	# Old-save compat (2026-07-01): absent key means that playthrough
	# HAD none — reset instead of keeping the current session's values,
	# or loading a pre-quest save mid-session leaks quests/crystals
	# across playthroughs. Loads don't reset_game_state first.
	if save_data.has("activated_crystals") and save_data["activated_crystals"] is Dictionary:
		activated_crystals = save_data["activated_crystals"].duplicate()
	else:
		activated_crystals = {}
	if save_data.has("quests") and save_data["quests"] is Dictionary:
		quests = save_data["quests"].duplicate(true)
	else:
		quests = {}
	# Absent means that playthrough explored nothing yet; WorldAtlas reveals a finished world whole on its own.
	world_atlas = save_data["world_atlas"].duplicate(true) if save_data.get("world_atlas") is Dictionary else {}
	# A save from before the companion has no key: sanitize_state hands back the "absent" defaults.
	companion = CompanionData.sanitize_state(save_data.get("companion"))
	# Wave D: restore EventLog. We lazily instantiate if _ready() somehow
	# hasn't run yet (defensive — _apply_save_data is normally called via
	# SaveSystem after autoloads are live). EventLog.restore() handles the
	# typed-array coercion, so we hand the raw Array straight through.
	if event_log == null:
		event_log = EventLog.new()
	if save_data.has("event_log"):
		event_log.restore(save_data["event_log"])
	else:
		event_log.clear()
	# Rebalance daemon: same lazy-instantiate pattern as event_log,
	# then restore pending + applied histories so the player's review
	# queue survives a quit-and-resume.
	if rebalance_daemon == null:
		rebalance_daemon = RebalanceDaemon.new()
	if save_data.has("rebalance_daemon"):
		rebalance_daemon.from_dict(save_data["rebalance_daemon"])

	## Tick 418: restore the canonical battle counter. max(0, ...)
	## clamp defends against a corrupted save with a negative value.
	# else-default (2026-07-04): a pre-tick-418 save lacks the key; without the else it kept the previously-loaded game's count (cross-slot leak)
	if save_data.has("spotlight_duels_won"):
		spotlight_duels_won = max(0, int(save_data["spotlight_duels_won"]))
	else:
		# Pre-split saves never counted duels at all, so there is nothing to subtract and the
		# organic count correctly equals battles_won. Grandfathered rather than guessed.
		spotlight_duels_won = 0
	if save_data.has("battles_won"):
		battles_won = max(0, int(save_data["battles_won"]))
	else:
		battles_won = 0
	## Absent on every save written before Full Bank shipped — those runs banked none.
	full_banks_unleashed = max(0, int(save_data.get("full_banks_unleashed", 0)))
	## Absent on saves written before #193: those runs were never counted, so 0, never the global history.
	autogrind_sessions = max(0, int(save_data.get("autogrind_sessions", 0)))
	autogrind_seconds = maxf(0.0, float(save_data.get("autogrind_seconds", 0.0)))
	var ag_best: Variant = save_data.get("autogrind_best", {})
	autogrind_best = (ag_best as Dictionary).duplicate() if typeof(ag_best) == TYPE_DICTIONARY else {}

	## Tick 453: restore boss memory. Explicit Array[String] coercion
	## via str() in a per-entry loop dodges the typed-array silent-
	## fail trap (CLAUDE.md Common Pitfalls) so the field survives a
	## roundtrip without being silently reset to [].
	## else-default: an old save without the key must not inherit the
	## prior-loaded game's boss memory (pattern_recognition bonus leak).
	if save_data.has("previously_fought_bosses"):
		var raw_bosses: Variant = save_data["previously_fought_bosses"]
		previously_fought_bosses.clear()
		if raw_bosses is Array:
			for b in raw_bosses:
				previously_fought_bosses.append(str(b))
	else:
		previously_fought_bosses.clear()

	## Tick 454: restore speedrun splits + PBs. Dictionary fields
	## don't need the typed-array dance, but a Variant guard keeps
	## a malformed save from silently overwriting them with non-
	## dict garbage. else-default: the loaded save is authoritative —
	## an absent key means no record, not "keep the other slot's".
	if save_data.has("boss_splits") and save_data["boss_splits"] is Dictionary:
		boss_splits = (save_data["boss_splits"] as Dictionary).duplicate(true)
	else:
		boss_splits.clear()
	if save_data.has("boss_personal_best") and save_data["boss_personal_best"] is Dictionary:
		boss_personal_best = (save_data["boss_personal_best"] as Dictionary).duplicate(true)
	else:
		boss_personal_best.clear()
	## A save from before the recipes were wired (.858 and older) has no key: it loads with no progress, never another slot's.
	if save_data.get("autobattle_recipes") is Dictionary:
		recipe_ledger.from_dict(save_data["autobattle_recipes"])
	else:
		recipe_ledger.reset()
	_pending_recipe_reveals.clear()

	## Tick 413: restore save_history from the persisted snapshot.
	## Type-guarded with explicit typed-Array coercion to dodge the
	## documented Array[Dictionary] silent-fail trap (CLAUDE.md
	## Common Pitfalls). Cap at max_history_size on load so a
	## corrupted save with 1000 snapshots doesn't bloat the live
	## ring buffer.
	if save_data.has("save_history"):
		var raw_history: Variant = save_data["save_history"]
		if raw_history is Array:
			var typed_history: Array[Dictionary] = []
			for entry in raw_history:
				if entry is Dictionary:
					typed_history.append(entry.duplicate(true))
			while typed_history.size() > max_history_size:
				typed_history.pop_front()
			save_history = typed_history
		else:
			push_warning("[GameState] _apply_save_data: save_history malformed (type=%s) — keeping current ring buffer" % typeof(raw_history))


## Corruption system
func add_corruption(amount: float) -> void:
	"""Add corruption to current save"""
	## Tick 446: save_protection passive — passives.json authors
	## meta_effects.corruption_resistance = 0.5 with description
	## "Reduces save corruption from meta abilities by 50%", but
	## pre-fix the field was decoration. Reduce amount by the
	## strongest resistance among the party's equipped passives
	## BEFORE clamping/applying. Max-wins so equipping the
	## passive on multiple members doesn't stack to immunity.
	## Negative amounts (rare — would mean corruption clearing)
	## are passed through unmodified so the resistance doesn't
	## inadvertently shrink a cleanse.
	if amount > 0.0:
		var resist: float = _party_corruption_resistance()
		if resist > 0.0:
			amount = amount * (1.0 - clampf(resist, 0.0, 1.0))
	var old_level = corruption_level
	corruption_level = clampf(corruption_level + amount, 0.0, 1.0)
	corruption_changed.emit(corruption_level)

	if corruption_level > old_level:
		save_corrupted.emit(corruption_level)
		_apply_random_corruption_effect()


## Tick 446: party-wide max corruption_resistance lookup. Returns
## 0.0 when PassiveSystem isn't available (tests / preload) or no
## member has the passive equipped. Reads the dict-shaped party
## (saves keep Dictionaries, not Combatant instances).
func _party_corruption_resistance() -> float:
	var rows := party_for_queries()
	if rows.is_empty():
		return 0.0
	var ps: Node = get_node_or_null("/root/PassiveSystem")
	if ps == null or not ps.has_method("get_passive"):
		return 0.0
	var best: float = 0.0
	for member in rows:
		if not (member is Dictionary):
			continue
		var ep: Variant = member.get("equipped_passives", [])
		if not (ep is Array):
			continue
		for passive_id in ep:
			var passive: Dictionary = ps.get_passive(str(passive_id))
			if passive.is_empty():
				continue
			var me: Variant = passive.get("meta_effects", {})
			if not (me is Dictionary):
				continue
			var r: float = float(me.get("corruption_resistance", 0.0))
			if r > best:
				best = r
	return best


func _apply_corruption_to_save(save_data: Dictionary) -> Dictionary:
	"""Apply corruption effects when saving"""
	var corrupted_data = save_data.duplicate(true)

	if randf() < corruption_level:
		# Random corruption effects
		var corruption_type = randi() % 5

		match corruption_type:
			0:  # Corrupt player HP
				if corrupted_data.has("player_party"):
					for character in corrupted_data["player_party"]:
						if randf() < 0.3:
							character["current_hp"] = int(character["current_hp"] * randf_range(0.5, 0.9))
			1:  # Corrupt stats
				if corrupted_data.has("player_party"):
					for character in corrupted_data["player_party"]:
						if randf() < 0.3:
							character["attack"] = int(character["attack"] * randf_range(0.8, 1.0))
			2:  # Corrupt BP
				if corrupted_data.has("player_party"):
					for character in corrupted_data["player_party"]:
						character["current_bp"] = randi_range(-2, 0)
			3:  # Add fake corruption effect marker
				if not corrupted_data.has("corruption_effects"):
					corrupted_data["corruption_effects"] = []
				corrupted_data["corruption_effects"].append("data_integrity_compromised")
			4:  # Corrupt game constants
				if corrupted_data.has("game_constants") and game_constants.size() > 0:
					var keys = game_constants.keys()
					var constant = keys[randi() % keys.size()]
					corrupted_data["game_constants"][constant] *= randf_range(0.7, 1.3)

	return corrupted_data


func _apply_random_corruption_effect() -> void:
	"""Apply a random corruption effect to gameplay"""
	var effects = [
		"visual_glitch",
		"stat_drain",
		"bp_instability",
		"encounter_surge",
		"ability_corruption"
	]

	var effect = effects[randi() % effects.size()]
	if not effect in corruption_effects:
		corruption_effects.append(effect)
		## Tick 178: emit the signal so UI surfaces can show a
		## Toast (or any other indicator). Pre-fix only print()
		## fired — debug console only, invisible to the player.
		## The save_corrupted signal already exists but has no
		## listeners; this gives a more specific event ("which
		## effect just landed") for the UI to react to.
		corruption_effect_added.emit(effect)
		print("Corruption effect applied: %s" % effect)


## Game constant modification (Scriptweaver ability)
func modify_constant(constant_name: String, new_value: float) -> bool:
	"""Modify a game constant (causes corruption)"""
	if not game_constants.has(constant_name):
		# Tick 303: surface unknown-constant failures via push_warning
		# (matches JobSystem.assign_job tick 180 pattern). Pre-fix
		# print() only — silent in production debugger panel and
		# invisible to CI. A Scriptweaver typo'd constant name would
		# return false without any diagnostic, looking like the
		# modification succeeded but rolled back.
		push_warning("[GameState] modify_constant: constant '%s' not found in game_constants dict — modification failed (typo? save-format drift?)" % constant_name)
		return false

	var old_value = game_constants[constant_name]
	game_constants[constant_name] = new_value

	# Modifying game constants causes corruption
	var corruption_amount = abs(new_value - old_value) * 0.1
	add_corruption(corruption_amount)

	game_constant_modified.emit(constant_name, old_value, new_value)
	print("Game constant modified: %s = %s (was %s)" % [constant_name, new_value, old_value])
	return true


func get_constant(constant_name: String) -> float:
	"""Get current value of a game constant"""
	return game_constants.get(constant_name, 1.0)


## Time Mage features
func unlock_time_mage_features() -> void:
	"""Unlock meta-save features (called when Time Mage job is obtained)"""
	meta_features["autosave_enabled"] = true
	meta_features["rewind_enabled"] = true
	meta_features["restore_points_enabled"] = true
	meta_features["max_restore_points"] = 5
	print("Time Mage features unlocked!")


func record_history_checkpoint(force: bool = false) -> bool:
	"""Snapshot current state into save_history for Time Mage rewind.

	Bug fix (2026-06-14): save_history was dead — _add_to_history (the only
	function that appends to the ring buffer) had ZERO callers anywhere in
	src/, so save_history stayed empty forever and rewind_to_previous_save()
	always tripped the 'No previous save state' guard. The Time Mage
	'time_rewind' ability (abilities.json 'rewind' → meta_effect 'time_rewind'
	→ BattleManager → GameState.rewind_to_previous_save) was therefore
	permanently non-functional.

	Public checkpoint hook: callers (SaveSystem on save success, BattleManager
	at battle start) invoke this to feed the history. Gated on rewind_enabled
	so we don't pay the deep-duplicate cost before the Time Mage unlock; pass
	force=true to snapshot regardless (used by tests / explicit quicksave).
	Returns true if a checkpoint was actually recorded."""
	if not force and not meta_features.get("rewind_enabled", false):
		return false
	_add_to_history(_create_save_data())
	return true


func _add_to_history(save_data: Dictionary) -> void:
	"""Add save state to history for rewind"""
	save_history.append(save_data.duplicate(true))

	# Keep history size limited
	while save_history.size() > max_history_size:
		save_history.pop_front()


func rewind_to_previous_save() -> bool:
	"""Rewind to previous save state (Time Mage ability)"""
	if not meta_features["rewind_enabled"]:
		print("Error: Rewind not unlocked")
		return false

	if save_history.size() < 2:
		print("Error: No previous save state to rewind to")
		return false

	# Remove current state
	save_history.pop_back()

	# Restore previous state
	var previous_state = save_history.back()
	_apply_save_data(previous_state)

	print("Rewound to previous save state")
	return true


## Coins a base amount credits after the drop-rate dial. add_gold pays this and returns it, so a payout line can name the wallet.
func gold_to_credit(amount: int) -> int:
	if amount <= 0:
		return 0
	var multiplier: float = clampf(
		float(game_constants.get("gold_multiplier", 1.0)),
		0.1, 10.0)
	return int(amount * multiplier)


## Economy methods
func add_gold(amount: int) -> int:
	"""Add gold to party (applies gold_multiplier) and return the coins actually added.
	Tick 113: defensive .get() so a future debug path or pathological
	save that removed the key doesn't crash the entire victory flow.
	Matches the tick 109/110 defensive read pattern in BattleManager
	exp_multiplier + OverworldController encounter_rate, and clamps
	into the same [0.1, 10.0] band as the daemon's safe-delta floor."""
	## Tick 372: refuse negative amounts. Pre-fix add_gold(-50)
	## silently DRAINED 50 gold through `party_gold += -50`. Same
	## exploitable class as ticks 368-371's heal/restore_mp/spend_ap/
	## gain_ap/spend_mp/add_item negative-amount footguns. A typo'd
	## reward table or Scriptweaver mod could silently bankrupt the
	## party. Use spend_gold for legitimate drain.
	if amount < 0:
		push_warning("[GameState] add_gold(%d) — negative amount refused (use spend_gold to drain)" % amount)
		return 0
	var credited: int = gold_to_credit(amount)
	party_gold += credited
	print("Gold gained: %d (base: %d)" % [credited, amount])
	return credited


func spend_gold(amount: int) -> bool:
	"""Spend gold (returns false if insufficient funds)"""
	## Tick 372: refuse negative amounts. Pre-fix spend_gold(-50)
	## passed the `party_gold < -50` gate (always false for valid
	## gold), then ran `party_gold -= -50` GRANTING 50 gold AND
	## returning true so the caller believed it had been spent.
	## Symmetric with spend_mp / remove_item bypasses. Use add_gold
	## for legitimate gain.
	if amount < 0:
		push_warning("[GameState] spend_gold(%d) — negative amount refused (use add_gold to grant)" % amount)
		return false
	if party_gold < amount:
		print("Error: Insufficient gold (have %d, need %d)" % [party_gold, amount])
		return false

	party_gold -= amount
	print("Gold spent: %d (remaining: %d)" % [amount, party_gold])
	return true


func get_gold() -> int:
	"""Get current party gold"""
	return party_gold


## ── Fast travel — save-crystal activation registry ──
## Keyed by map_id (one crystal per map in practice). Persists per-save.
var activated_crystals: Dictionary = {}

## ── Side quests — structured state (2026-07-01 huddle) ──
## {quest_id: {"state": "active"|"complete", "objective_index": int}}
## QuestSystem owns transitions; story flags mirror key milestones.
var quests: Dictionary = {}

## World Map fog: {"<world>": {"chunks": [chunk index], "places": {spawn key: [tx, ty]}, "at": [tx, ty]}}. WorldAtlas owns it.
var world_atlas: Dictionary = {}


func activate_crystal(map_id: String) -> void:
	if map_id == "":
		return
	activated_crystals[map_id] = true


func is_crystal_activated(map_id: String) -> bool:
	return activated_crystals.get(map_id, false)


## Live Combatants when GameLoop has a party; otherwise the save snapshot, which only updates when the pause menu opens or the game saves.
func party_for_queries() -> Array:
	var live := _live_party_rows()
	if not live.is_empty():
		return live
	var saved: Array = []
	for entry in player_party:
		if entry is Dictionary:
			saved.append(entry)
	return saved


func _live_party_rows() -> Array:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return []
	var gl := tree.root.get_node_or_null("GameLoop")
	if gl == null or not ("party" in gl):
		return []
	var roster: Variant = gl.party
	# A spotlight duel replaces party with the duelist. The full roster is the one these queries mean.
	if "_spotlight_duel_active" in gl and bool(gl._spotlight_duel_active) and "_spotlight_saved_party" in gl:
		var saved_roster: Variant = gl._spotlight_saved_party
		if saved_roster is Array and not (saved_roster as Array).is_empty():
			roster = saved_roster
	if not (roster is Array):
		return []
	var rows: Array = []
	for member in roster:
		if not is_instance_valid(member) or not (member is Combatant):
			continue
		var job_id := ""
		if member.job is Dictionary:
			job_id = str((member.job as Dictionary).get("id", ""))
		rows.append({
			"name": member.combatant_name,
			"job_id": job_id,
			"secondary_job_id": str(member.secondary_job_id),
			"job_level": member.job_level,
			"current_hp": member.current_hp,
			"is_alive": member.is_alive,
			"equipped_passives": member.equipped_passives,
		})
	return rows


## Party leader methods
func get_party_leader() -> Dictionary:
	if player_party.is_empty():
		return {}
	var idx = clampi(party_leader_index, 0, player_party.size() - 1)
	return player_party[idx]


func cycle_party_leader(delta: int) -> void:
	if player_party.is_empty():
		return
	party_leader_index = (party_leader_index + delta + player_party.size()) % player_party.size()


## Utility
func get_playtime_formatted() -> String:
	"""Get formatted playtime string"""
	var hours = int(playtime_seconds / 3600)
	var minutes = int((playtime_seconds - hours * 3600) / 60)
	var seconds = int(playtime_seconds - hours * 3600 - minutes * 60)
	return "%02d:%02d:%02d" % [hours, minutes, seconds]


func note_acquired(item_id: String) -> void:
	if item_id != "" and not unseen_items.has(item_id):
		unseen_items.append(item_id)


func mark_seen(item_id: String) -> void:
	unseen_items.erase(item_id)


func is_unseen(item_id: String) -> bool:
	return unseen_items.has(item_id)


## True only for an id still OWNED: one used up or sold before it was seen must not light a menu entry forever.
func any_unseen_in(owned_ids: Array) -> bool:
	for id in owned_ids:
		if unseen_items.has(str(id)):
			return true
	return false


func reset_game_state() -> void:
	"""Reset game state to defaults.
	Bug fix (2026-04-30): now also clears story_flags, worlds_unlocked,
	current_world, meta_features, party_leader_index, macro_volatility,
	current_save_name. Pre-fix, New Game preserved all these from the
	prior playthrough, so a second New Game would skip prologue and have
	all 6 worlds unlocked from the start. Mirrors _create_save_data."""
	playtime_seconds = 0.0
	day_phase = DAY_PHASE_NEW_GAME
	weather_condition = "clear"
	weather_timer = 0.0
	_weather_world = 0
	corruption_level = 0.0
	corruption_changed.emit(corruption_level)
	## The clock write above stays SILENT on purpose: this function has exactly one caller
	## (GameLoop._on_title_new_game) and it goes straight to _start_exploration, which re-derives both
	## night audio surfaces from a live is_night(). An emit here would be a defensive line with no
	## reachable window AND no safe arm — driving reset_game_state() in a unit test wipes the party
	## state the whole suite shares, which is why test_day_night_clock_regression pins it by source.
	macro_volatility = 0.0
	party_gold = 500
	player_party.clear()
	corruption_effects.clear()
	# Lens state is per-run — without this, New Game starts holding Lenses crafted last run
	# (same leak class as the quests/crystals bleed fixed 2026-07-02).
	unlocked_lens_recipes.clear()
	owned_lenses.clear()
	lens_assignments.clear()
	save_history.clear()

	# Story / world progression
	story_flags.clear()
	current_world = 1
	worlds_unlocked = 1
	current_save_name = ""
	party_leader_index = 0
	_write_party_formation(0)
	pending_boss_defeat = {}
	boss_intro_cutscene_for = ""
	# QuestSystem v1 + fast travel (2026-07-01): without these clears a
	# second New Game starts with prior-run quests already complete and
	# every crystal lit — same leak class as the 2026-04-30 fix above.
	quests.clear()
	companion = CompanionData.default_state()
	activated_crystals.clear()
	world_atlas.clear()
	permakilled_monster_types.clear()
	# Same leak class: a New Game would otherwise inherit last run's gear.
	equipment_pool = {"weapons": [], "armors": [], "accessories": []}
	unseen_items.clear()

	# 2026-07-04: same leak class — these persist via to_dict but weren't
	# reset, so a New Game inherited the prior run's battle count
	# (battles_won → skews CutsceneDirector's "battles >= N" gates) and
	# boss-memory (previously_fought_bosses → the fresh party gets the
	# pattern_recognition damage bonus vs bosses it never fought). boss_
	# splits are last-run defeat times (run-specific). boss_personal_best
	# is deliberately cross-run (a PB survives New Game — see its docstring).
	battles_won = 0
	full_banks_unleashed = 0
	autogrind_sessions = 0
	autogrind_seconds = 0.0
	autogrind_best = {}
	spotlight_duels_won = 0
	previously_fought_bosses.clear()
	boss_splits.clear()
	## No character keeps a recipe card from the last run.
	recipe_ledger.reset()
	_pending_recipe_reveals.clear()
	if rebalance_daemon != null:
		rebalance_daemon.pending.clear()
		rebalance_daemon.applied.clear()

	# same authority the load path rebuilds from, so New Game and a load can never land on different defaults
	game_constants = DEFAULT_GAME_CONSTANTS.duplicate(true)

	# Reset meta features (autosave / rewind / restore points) — start fresh.
	# Mirror the var-default at GameState.gd:50.
	meta_features = {
		"autosave_enabled": false,
		"rewind_enabled": false,
		"restore_points_enabled": false,
		"max_restore_points": 0
	}

	# Wave D: drain EventLog so a New Game doesn't bleed prior-run facts
	# into the next playthrough's LLM prompts. (Without this, a fresh
	# party would still see "Boss Pyrroth defeated" in their first NPC
	# conversation.)
	if event_log != null:
		event_log.clear()


## The one seam a battle choice reaches the ledger through: counts it, and queues any card it earned for the reveal.
## `is_manual` has no default, as in RecipeLedger.record: an autobattle or autogrind turn must say so and count nothing.
func record_recipe_choice(actor_id: String, recipe_ids: Array, is_manual: bool) -> Array[String]:
	var newly: Array[String] = recipe_ledger.record(actor_id, recipe_ids, is_manual)
	for rid in newly:
		_pending_recipe_reveals.append({"actor_id": actor_id, "recipe_id": rid})
	return newly


## The cards waiting to be shown, oldest first, and the queue emptied. Only cards the ledger still holds as earned.
func take_recipe_reveals() -> Array:
	var out: Array = []
	for e in _pending_recipe_reveals:
		if recipe_ledger.is_earned(str(e["actor_id"]), str(e["recipe_id"])):
			out.append(e)
	_pending_recipe_reveals.clear()
	return out


func pending_recipe_reveal_count() -> int:
	return _pending_recipe_reveals.size()


## Serialization methods for SaveSystem
func to_dict() -> Dictionary:
	"""Serialize game state for saving"""
	return _create_save_data()


func from_dict(data: Dictionary) -> void:
	"""Restore game state from saved data"""
	_apply_save_data(data)


func get_play_time() -> float:
	"""Get current playtime in seconds"""
	return playtime_seconds
