extends Node

## AutogrindSystem - Automated battle grinding with escalating risk/reward
## The more efficient you grind, the more dangerous it becomes
##
## Autogrind rules are party-level: IF [party condition] THEN [profile assignments]
## This mirrors the autobattle system but operates on the whole party:
##   Autobattle = per-character: IF [char condition] THEN [combat action]
##   Autogrind  = per-party:     IF [party condition] THEN [autobattle profile set]

signal grind_started()
signal grind_stopped(results: Dictionary)
signal battle_completed(battle_num: int, results: Dictionary)
signal efficiency_increased(new_multiplier: float)
signal corruption_increased(level: float)
signal interrupt_triggered(reason: String)
signal meta_boss_spawned(boss_name: String)
signal system_collapse()
## The collapse penalty halves the efficiency CAP for 10 battles. Both edges reached the player
## through print() only, while the pillar the penalty attacks is the climbing multiplier itself.
signal post_collapse_penalty_applied(capped_max: float, battles: int)
signal post_collapse_penalty_expired(restored_max: float)
signal region_cracked(region_id: String, crack_level: int)
signal region_advanced(from_region: String, to_region: String, world_num: int)
## Fires once per region per session when monster_adaptation_level crosses ROTATION_SUGGEST_THRESHOLD; suggested may be empty if no next region exists.
signal region_rotation_suggested(current_region_id: String, suggested: Dictionary, adaptation_level: float)
## Fires once per band per session when meta_corruption crosses WARNING/DANGER/CRITICAL. Band is "warning" | "danger" | "critical".
signal corruption_threshold_crossed(band: String, level: float)
signal autobattle_interrupted(reason: String)
signal autogrind_rules_changed()
signal fatigue_event(event_type: String, description: String)

## World region progression order (world_num -> overworld map_id)
const WORLD_REGIONS: Array[Dictionary] = [
	{"world": 1, "region": "overworld", "name": "Medieval Overworld"},
	{"world": 2, "region": "suburban_overworld", "name": "Suburban Overworld"},
	{"world": 3, "region": "steampunk_overworld", "name": "Steampunk Overworld"},
	{"world": 4, "region": "industrial_overworld", "name": "Industrial Overworld"},
	{"world": 5, "region": "futuristic_overworld", "name": "Futuristic Overworld"},
	{"world": 6, "region": "abstract_overworld", "name": "Abstract Overworld"},
]

## System fatigue
var fatigue_events_triggered: int = 0
const FATIGUE_BATTLE_THRESHOLD: int = 30
const FATIGUE_CHANCE: float = 0.05

## Grind state
var is_grinding: bool = false
var battles_completed: int = 0
var total_exp_gained: int = 0
var total_items_gained: Dictionary = {}
var items_consumed: Dictionary = {}  # {item_id: count} — tracks items used during grind session
var per_character_exp: Dictionary = {}  # {char_name: total_exp_gained} — per-character EXP tracking
var injuries_this_session: int = 0  # Tracks new injuries sustained during grind
var _injury_baseline: int = 0  # Total injuries at session start (to detect new ones)
var _ability_learned_this_session: bool = false
var _rare_drop_this_session: bool = false
var _ability_learned_conns: Array = []
var _rare_drop_conn: Callable
var _automation_paused: bool = false
var battles_without_heal: int = 0  # Longest un-broken run of victorious battles with no healing consumed

## Efficiency system
const DEFAULT_MAX_EFFICIENCY := 10.0
## The level of the battle just resolved (GameLoop sets it from the resolver's area_level); 0 = unknown, no halving.
var last_area_level: int = 0
var efficiency_multiplier: float = 1.0  # Increases rewards but also danger
var max_efficiency: float = DEFAULT_MAX_EFFICIENCY
var efficiency_growth_rate: float = 0.1  # Per battle

## Region crack detection
var region_crack_levels: Dictionary = {}  # {region_id: crack_level}
var current_region_id: String = ""
var consecutive_wins: int = 0
var wins_to_crack_region: int = 20  # Wins needed to "crack" a region
var reward_penalty_per_crack: float = 0.15  # -15% rewards per crack level

## Meta-adaptation when cracked
var adaptation_on_crack: bool = true  # Monsters adapt when region cracked

## Danger scaling
var monster_adaptation_level: float = 0.0  # Enemies get stronger
var meta_corruption_level: float = 0.0     # Reality starts breaking

## heal_party spends potions by design ("no free heals"). With this on it spends a healer's MP
## first and only falls back to the inventory — struktured 2026-09-06: "some way to use
## restorative abilities instead of potions". MP regenerates between battles; potions do not.
var prefer_restoratives: bool = false
## The shipped collapse line. Two UI fallbacks typed 5.0 themselves; lower this and they disagreed.
const DEFAULT_CORRUPTION_THRESHOLD := 5.0
var corruption_threshold: float = DEFAULT_CORRUPTION_THRESHOLD  # When system collapse occurs

## Region rotation advisory — fire the suggestion once per region per session
const ROTATION_SUGGEST_THRESHOLD: float = 3.0
var _rotation_suggested_regions: Dictionary = {}

## Corruption threshold bands — fired at most once per band per session so a bumpy corruption graph doesn't repeat-spam the same warning.
const CORRUPTION_BAND_WARNING: float = 3.0
const CORRUPTION_BAND_DANGER: float = 4.0
const CORRUPTION_BAND_CRITICAL: float = 4.5
var _corruption_bands_crossed: Dictionary = {}
var _save_corruption_baseline: float = 0.0

## Interrupt conditions
## ⚠️ A PARTIAL wholesale assign drops corruption_limit and the collapse gate stops firing -- the
## .get() fallback is 999.0, so nothing errors. Use set_interrupt_rules (merges + clamps) unless you
## are a fixture naming all five deliberately, as test_autogrind and the interrupt-gates test do.
var interrupt_rules: Dictionary = {
	"hp_threshold": 20.0,      # Stop if any party member HP < 20%
	"party_death": true,       # Stop if any party member dies
	"item_depleted": true,     # Stop if healing items run out
	"corruption_limit": 4.5,   # Stop before system collapse
	"max_battles": 100         # Safety limit
}

## Permadeath staking (optional high-risk mode)
var permadeath_staking_enabled: bool = false
## ⛔ permadeath_multiplier is NOT the staking reward. Its only non-declaration uses are a print and
## _simulate_battle, whose sole caller _run_automated_battle has ZERO callers — so nothing applies 3x
## on the live path. The real compensation is the growth-rate pair below. Left in place because
## wiring it is a balance ruling, not a repair; the guard reds if it gains a live consumer.
var permadeath_multiplier: float = 3.0  # UNWIRED — see above before quoting it to a player

## The staking trade, in one place, because three surfaces quote it and one of them was wrong.
const BASE_EFFICIENCY_GROWTH: float = 0.1
const STAKING_EFFICIENCY_GROWTH: float = 0.15


## The compensation as a percentage, derived — "+50%" was typed into two captions and printed as
## "3.0x" in a third. A caption that computes this cannot disagree with what the grind does.
static func staking_growth_bonus_percent() -> int:
	return int(round((STAKING_EFFICIENCY_GROWTH / BASE_EFFICIENCY_GROWTH - 1.0) * 100.0))

## Meta-boss triggers
var meta_bosses_enabled: bool = true
var meta_boss_spawn_chance: float = 0.0  # Increases with corruption

## System collapse tracking
var collapse_count: int = 0
## Collapses the PLAYER has been told about. Session-scoped like collapse_count, and it lives here
## rather than in the console because the console is freed and rebuilt at every open.
var collapses_announced: int = 0                    # How many times collapse has occurred
## Meta bosses had NO counter at all, so the session Summary could not report them and the console
## was the only surface that ever mentioned one. A boss spawned during a headless grind with the
## console closed was invisible at the moment AND at session end — a design pillar the player could
## grind straight past. collapse_count at least reached the Summary.
var meta_bosses_spawned: int = 0
var meta_bosses_defeated: int = 0
var achievements_earned_this_session: Array[String] = []  # Ids awarded THIS grind; drives the Summary's "new" tier
var post_collapse_debuff_battles: int = 0      # Remaining battles with reduced max_efficiency

## Permadeath persistence — names of permanently dead characters (loaded/saved via user://autogrind/)
var permadead_characters: Array[String] = []

## Set to true in tests to prevent writes to user://autogrind/*.json — otherwise test-suite runs overwrite the user's real save data with fixture content ("TestChar0" in permadead, test presets in profiles, etc.). No-op in production.
var _test_disable_persistence: bool = false

## Adaptive AI pattern database
## {region_id: {ability_frequency: {}, target_priority: {}, common_opener: "", counter_strategy: "", battles_analyzed: int}}
var learned_patterns: Dictionary = {}

## Battle configuration for grinding
var grind_enemy_template: Dictionary = {}
var grind_party: Array[Combatant] = []
## Everyone the player brought, KO'd or not: the bag is theirs even when the leader who holds it starts down.
var grind_item_bag: Array = []

## ═══════════════════════════════════════════════════════════════════════
## COMBAT SATURATION INDEX (CSI) - Diminishing returns per region
## ═══════════════════════════════════════════════════════════════════════

## CSI constants
const CSI_BASE_GROWTH: float = 0.0025   # Base CSI growth per encounter
const CSI_DECAY_RATE: float = 0.01      # CSI decay per hour away from region
const YIELD_MIN: float = 0.35           # Minimum yield multiplier (never fully zero)
const YIELD_K: float = 2.0              # Yield decay steepness
const AA_ALPHA: float = 0.002           # Automation affinity EMA smoothing factor

## Per-region CSI values {region_id: float 0.0-1.0}
var _region_csi: Dictionary = {}

## Timestamps of last visit per region for decay calculation {region_id: float (unix time)}
var _csi_timestamps: Dictionary = {}

## Automation Affinity - meta tracking of how much the player automates (0.0-1.0)
var _automation_affinity: float = 0.0

## Time-based risk/reward multiplier breakpoints: [minutes, multiplier]
const TIME_MULTIPLIER_CURVE: Array = [
	[0.0, 1.0],
	[5.0, 1.5],
	[10.0, 2.0],
	[20.0, 3.0],
]

## Grind session statistics for per-minute rate tracking
var _grind_stats: Dictionary = {
	"start_time": 0.0,
	"total_exp": 0,
	"total_gold": 0,
	"total_jp": 0,
	"total_encounters": 0,
	"elapsed_seconds": 0.0
}

## Session history — last N completed grind sessions (persisted)
const MAX_SESSION_HISTORY: int = 10
const SESSION_HISTORY_PATH: String = "user://autogrind_history.json"
var session_history: Array = []  # Array of session summary dicts

## ═══════════════════════════════════════════════════════════════════════
## ADAPTIVE AI - Pattern Learning & Counter Strategy
## ═══════════════════════════════════════════════════════════════════════

func update_learned_patterns(region_id: String, battle_summary: Dictionary) -> void:
	"""Update pattern database with battle results"""
	if not learned_patterns.has(region_id):
		learned_patterns[region_id] = {
			"ability_frequency": {},
			"target_priority": {},
			"common_opener": "",
			"counter_strategy": "",
			"battles_analyzed": 0
		}

	var patterns = learned_patterns[region_id]

	if patterns["battles_analyzed"] >= 100:
		return

	patterns["battles_analyzed"] += 1

	# Merge ability frequencies — cap at 50 unique entries
	var ability_freq = patterns["ability_frequency"]
	for ability_id in battle_summary.get("ability_frequency", {}):
		var count = battle_summary["ability_frequency"][ability_id]
		if ability_freq.has(ability_id) or ability_freq.size() < 50:
			ability_freq[ability_id] = ability_freq.get(ability_id, 0) + count

	# Merge target priorities — cap at 50 unique entries
	var target_prio = patterns["target_priority"]
	for ttype in battle_summary.get("target_priority", {}):
		var count = battle_summary["target_priority"][ttype]
		if target_prio.has(ttype) or target_prio.size() < 50:
			target_prio[ttype] = target_prio.get(ttype, 0) + count

	# Track most common opener
	var opener = battle_summary.get("common_opener", "")
	if not opener.is_empty():
		patterns["common_opener"] = opener  # Most recent opener

	# Determine counter strategy
	patterns["counter_strategy"] = _determine_counter_strategy(patterns)


func _determine_counter_strategy(patterns: Dictionary) -> String:
	"""Determine best counter strategy based on learned patterns"""
	var abilities = patterns.get("ability_frequency", {})
	var targets = patterns.get("target_priority", {})

	# Find most used ability type
	var max_ability = ""
	var max_count = 0
	for ability_id in abilities:
		if abilities[ability_id] > max_count:
			max_count = abilities[ability_id]
			max_ability = ability_id

	# Determine counter based on patterns
	if max_ability.begins_with("fire") or max_ability == "fire":
		return "fire_resist"
	elif max_ability.begins_with("ice") or max_ability == "ice" or max_ability == "blizzard":
		return "ice_resist"
	elif max_ability.begins_with("thunder") or max_ability == "thunder":
		return "lightning_resist"
	elif max_ability == "cure" or max_ability == "heal":
		return "focus_healer"
	elif max_ability == "power_strike" or max_ability == "slash":
		return "defense_boost"

	# Check target patterns
	var lowest_hp_focus = targets.get("lowest_hp", 0)
	var total_targets = 0
	for t in targets.values():
		total_targets += t

	if total_targets > 0 and float(lowest_hp_focus) / total_targets > 0.7:
		return "rotate_aggro"

	return "generic_counter"


func get_adaptation_level_for_region(region_id: String) -> int:
	"""Get how adapted enemies are to player strategies in a region"""
	if not learned_patterns.has(region_id):
		return 0
	var battles = learned_patterns[region_id].get("battles_analyzed", 0)
	if battles >= 20:
		return 3  # Fully adapted
	elif battles >= 10:
		return 2  # Moderately adapted
	elif battles >= 5:
		return 1  # Slightly adapted
	return 0


func get_counter_strategy(region_id: String) -> String:
	"""Get the current counter strategy for a region"""
	if not learned_patterns.has(region_id):
		return ""
	return learned_patterns[region_id].get("counter_strategy", "")


func get_learned_patterns_for_region(region_id: String) -> Dictionary:
	"""Get all learned patterns for a region"""
	if not learned_patterns.has(region_id):
		return {}
	return learned_patterns[region_id]


## Conditions whose `value` is compared as a NUMBER. The three sets below must cover
## PARTY_CONDITION_TYPES exactly — a type in none of them is one validate_rule waves through
## without ever looking at its payload, which is how member_status shipped permanently false.
const NUMERIC_CONDITIONS := [
	"party_hp_avg", "party_mp_avg", "party_hp_min", "alive_count", "battles_done",
	"corruption", "efficiency", "member_hp", "member_mp", "win_streak", "time_elapsed",
	"inventory_items", "reached_level",
	"fallen_count",
]

## Conditions that take no value at all — asking for one would reject correct rules.
const NULLARY_CONDITIONS := ["member_dead", "member_injured", "ability_learned", "rare_item_found", "always"]

## Conditions whose `value` is a name rather than a magnitude.
const NAMED_VALUE_CONDITIONS := ["member_status"]


func validate_rule(rule: Dictionary) -> Array[String]:
	## Accepts against PARTY_CONDITION_TYPES / OPERATORS / AUTOGRIND_ACTION_TYPES below, the single source of truth.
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
	for c in rule["conditions"]:
		if typeof(c) != TYPE_DICTIONARY:
			errors.append("condition must be a dictionary: %s" % [c])
			continue
		var ctype: String = str(c.get("type", ""))
		if not PARTY_CONDITION_TYPES.has(ctype):
			errors.append("unknown autogrind condition type: '%s'" % ctype)
			continue
		if c.has("op") and not OPERATORS.has(str(c["op"])):
			errors.append("unknown operator: '%s'" % c["op"])
		## PAYLOAD, not just the type name. A rule whose type is spelled right and whose value is
		## the wrong SHAPE validated clean and then never fired — member_status carried the
		## console's numeric default and asked has_status("0") on every character forever.
		if ctype == "member_status":
			var status_name: Variant = c.get("value", "")
			if typeof(status_name) != TYPE_STRING or str(status_name).strip_edges() == "":
				errors.append("condition 'member_status' needs the status NAME in 'value' (got %s) — a number can never match" % [status_name])
		elif NUMERIC_CONDITIONS.has(ctype) and c.has("value"):
			## Only a value of the WRONG TYPE is an error. An ABSENT one defaults to 0, which is a
			## legal comparison — rejecting it would fail the minimal type-acceptance shapes the
			## picker and the vocabulary tests legitimately build, and that is stricter than the
			## defect this check exists for. member_status above is the opposite case: its default
			## is unusable, so absence there IS the bug.
			var v: Variant = c["value"]
			if not (typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT):
				errors.append("condition '%s' needs a numeric 'value' (got %s)" % [ctype, v])
	for a in rule["actions"]:
		if typeof(a) != TYPE_DICTIONARY:
			errors.append("action must be a dictionary: %s" % [a])
			continue
		var atype: String = str(a.get("type", ""))
		if not AUTOGRIND_ACTION_TYPES.has(atype):
			errors.append("unknown autogrind action type: '%s'" % atype)
			continue
		## "have cleric use restorative" is meaningless without BOTH halves — an absent field would
		## silently no-op, which reads as "my rule never fires" rather than as an incomplete rule.
		if atype == "member_ability":
			if str(a.get("member", "")) == "":
				errors.append("action 'member_ability' requires 'member' (job id or character name)")
			if str(a.get("ability", "")) == "":
				errors.append("action 'member_ability' requires 'ability'")
		if atype == "switch_profile":
			if not a.has("character_id"):
				errors.append("action type 'switch_profile' requires 'character_id'")
			if not a.has("profile_index"):
				errors.append("action type 'switch_profile' requires 'profile_index'")
	return errors


## ═══════════════════════════════════════════════════════════════════════
## COMBAT SATURATION INDEX (CSI) - Diminishing Returns Per Region
## ═══════════════════════════════════════════════════════════════════════

func update_csi(region_id: String, encounter_type: String = "normal") -> void:
	"""Update CSI for a region after an encounter.
	DCSI = base_growth * encounter_weight * mode_weight * level_weight
	CSI is clamped to [0.0, 1.0]."""
	if not _region_csi.has(region_id):
		_region_csi[region_id] = 0.0

	# Encounter weight: normal=1.0, elite=2.0
	var encounter_weight: float = 1.0
	if encounter_type == "elite":
		encounter_weight = 2.0

	# Mode weight: autogrind=1.08, manual=1.0
	var mode_weight: float = 1.08 if is_grinding else 1.0

	# Level weight: scale by adaptation level (higher adaptation = faster saturation)
	var level_weight: float = 1.0 + monster_adaptation_level * 0.1

	var delta_csi: float = CSI_BASE_GROWTH * encounter_weight * mode_weight * level_weight

	# Smooth diminishing returns: growth scales down as CSI approaches 1.0
	# At CSI 0.0 = full growth, CSI 0.5 = 75% growth, CSI 0.8 = 36% growth, CSI 0.95 = 10% growth
	var current_csi = _region_csi[region_id]
	delta_csi *= (1.0 - current_csi * current_csi)

	_region_csi[region_id] = clampf(_region_csi[region_id] + delta_csi, 0.0, 1.0)

	# Record timestamp for this region
	_csi_timestamps[region_id] = Time.get_unix_time_from_system()


func get_yield_multiplier(region_id: String) -> float:
	"""Compute yield multiplier from CSI using exponential decay.
	Y(csi) = Y_min + (1 - Y_min) * exp(-k * csi)
	Returns a value in [Y_min, 1.0] -- higher CSI means lower yield."""
	var csi: float = get_csi(region_id)
	return YIELD_MIN + (1.0 - YIELD_MIN) * exp(-YIELD_K * csi)


func decay_all_csi(hours_elapsed: float) -> void:
	"""Decay CSI for all regions based on time away.
	CSI = max(0, CSI - decay_rate * hours_away)
	Called when loading a save or returning to a region."""
	if hours_elapsed <= 0.0:
		return
	for region_id in _region_csi.keys():
		var decay_amount: float = CSI_DECAY_RATE * hours_elapsed
		_region_csi[region_id] = maxf(0.0, _region_csi[region_id] - decay_amount)


func get_csi(region_id: String) -> float:
	"""Get current CSI for a region (0.0 if never visited)."""
	return _region_csi.get(region_id, 0.0)


func update_automation_affinity(signal_type: String) -> void:
	"""Update automation affinity using exponential moving average.
	AA = (1 - alpha) * AA + alpha * S
	signal_type: "manual" (S=0), "autobattle" (S=0.3), "autogrind" (S=1.0)"""
	var s: float = 0.0
	match signal_type:
		"manual":
			s = 0.0
		"autobattle":
			s = 0.3
		"autogrind":
			s = 1.0
	_automation_affinity = (1.0 - AA_ALPHA) * _automation_affinity + AA_ALPHA * s


func get_automation_affinity() -> float:
	"""Get current automation affinity (0.0-1.0). Higher = more automated playstyle."""
	return _automation_affinity


## The fatigue roster. NAMED, and the draw derives its modulus from it.
## ⛔ It was an inline literal drawn with `randi() % 6`, a hardcoded count beside the array it indexes:
## add a 7th type and it can NEVER be drawn; remove one and the draw indexes past the end and CRASHES.
## Both are live risks right now, because whether `screen_glitch` stays is an open question — and the
## removal option is precisely the one that crashes. Deriving the modulus costs nothing and takes the
## trap off the table before anyone acts on that decision.
const FATIGUE_EVENT_TYPES: Array = ["screen_glitch", "enemy_boost", "party_debuff", "mp_drain", "item_loss", "exp_surge"]


func check_fatigue_event() -> Dictionary:
	if battles_completed < FATIGUE_BATTLE_THRESHOLD:
		return {}
	if randf() > FATIGUE_CHANCE:
		return {}

	fatigue_events_triggered += 1
	var event_type: String = FATIGUE_EVENT_TYPES[randi() % FATIGUE_EVENT_TYPES.size()]
	var description = ""

	match event_type:
		"screen_glitch":
			description = "System instability detected — visual artifacts"
		"enemy_boost":
			description = "Enemies adapting — next battle +20% stats"
		"party_debuff":
			description = "System fatigue — party member weakened"
		"mp_drain":
			description = "System interference — MP reserves fluctuating"
		"item_loss":
			description = "Inventory anomaly — items corrupted"
		"exp_surge":
			description = "Reality fold — experience amplified!"

	fatigue_event.emit(event_type, description)
	return {"type": event_type, "description": description}


func check_fatigue_collapse() -> bool:
	if battles_completed < 50:
		return false
	if fatigue_events_triggered < 5:
		return false
	return randf() < 0.03


## The shortest window a per-minute rate may be extrapolated from. ONE source, because three
## divisors carried three different floors — 0.0001 here, 0.01 in the Dashboard and the Summary — for
## the same computation. A floor is a claim about when a rate becomes meaningful, and three different
## claims about one thing is how they drift.
const MIN_RATE_WINDOW_MINUTES: float = 1.0 / 60.0


func get_grind_stats() -> Dictionary:
	"""Get grind session statistics with per-minute rates.
	⛔ NO KEY LIST HERE ON PURPOSE. This listed EIGHT of the nineteen keys below, and a caller who
	trusts it cannot see csi, yield_multiplier, automation_affinity, items_consumed,
	per_character_exp, save_corruption or the rest. AutogrindController's stats block once dropped
	csi / yield_multiplier / automation_affinity, and all three are among the eleven this list
	omitted — a correlation, not a proven cause, but the cheapest thing to remove either way.
	Read the return statement below; it is the only source that cannot drift."""
	var elapsed: float = _grind_stats["elapsed_seconds"]
	if is_grinding and _grind_stats["start_time"] > 0.0:
		elapsed = Time.get_unix_time_from_system() - _grind_stats["start_time"]

	## Floor of ONE SECOND, not 0.0001 min. The old floor was 6 MILLISECONDS — enough to avoid a
	## division by zero and nothing else, so it let every per-minute rate be extrapolated from a
	## window 10,000x shorter than the one it reports. Measured, 120 EXP at 5 ms elapsed:
	##   0.0001 floor -> "EXP/min 1200000"      1s floor -> "EXP/min 7200"
	## Reachable because LUDICROUS mode resolves battles by math, so a real EXP total lands
	## sub-second. The comment's stated purpose ("avoid division by zero") is still satisfied; the
	## value simply was not doing the job the comment claimed. 1s caps extrapolation at 60x instead
	## of 10,000x and every consumer benefits — Monitor, Dashboard, Summary, History, snapshot.
	var minutes: float = maxf(elapsed / 60.0, MIN_RATE_WINDOW_MINUTES)

	var csi_val = get_csi(current_region_id) if not current_region_id.is_empty() else 0.0
	var yield_val = get_yield_multiplier(current_region_id) if not current_region_id.is_empty() else 1.0

	return {
		"exp_per_min": _grind_stats["total_exp"] / minutes,
		"gold_per_min": _grind_stats["total_gold"] / minutes,
		"jp_per_min": _grind_stats["total_jp"] / minutes,
		"encounters_per_min": _grind_stats["total_encounters"] / minutes,
		"total_exp": _grind_stats["total_exp"],
		"total_gold": _grind_stats["total_gold"],
		"total_encounters": _grind_stats["total_encounters"],
		"elapsed_seconds": elapsed,
		"fatigue_events_triggered": fatigue_events_triggered,
		"csi": csi_val,
		"yield_multiplier": yield_val,
		"automation_affinity": _automation_affinity,
		"items_consumed": items_consumed.duplicate(),
		"per_character_exp": per_character_exp.duplicate(),
		"injuries_this_session": injuries_this_session,
		"battles_without_heal": battles_without_heal,
		"corruption_threshold": corruption_threshold,
		"save_corruption": _get_save_corruption(),
		"save_corruption_delta": _get_save_corruption() - _save_corruption_baseline,
	}


func get_time_multiplier() -> float:
	## Reads the FINALIZED elapsed once stopped, mirroring get_grind_stats — the end-of-session summary is built after is_grinding goes false, so gating on it reported 1.0x for every session.
	var elapsed_sec: float = _grind_stats["elapsed_seconds"]
	if is_grinding and _grind_stats["start_time"] > 0.0:
		elapsed_sec = Time.get_unix_time_from_system() - _grind_stats["start_time"]
	if elapsed_sec <= 0.0:
		return 1.0

	var elapsed_min = elapsed_sec / 60.0

	for i in range(TIME_MULTIPLIER_CURVE.size() - 1):
		var bp_start = TIME_MULTIPLIER_CURVE[i]
		var bp_end = TIME_MULTIPLIER_CURVE[i + 1]
		if elapsed_min <= bp_end[0]:
			var t = (elapsed_min - bp_start[0]) / max(bp_end[0] - bp_start[0], 0.001)
			return lerpf(bp_start[1], bp_end[1], clampf(t, 0.0, 1.0))

	return TIME_MULTIPLIER_CURVE[-1][1]


## ═══════════════════════════════════════════════════════════════════════
## CONTROLLER INTERFACE - Methods called by AutogrindController
## ═══════════════════════════════════════════════════════════════════════

func pre_battle_check() -> String:
	"""Check interrupt conditions before starting a battle.
	Returns empty string if OK to fight, or a reason string to stop."""
	return _check_interrupt_conditions()


func should_spawn_meta_boss() -> bool:
	"""Check if a meta-boss should spawn based on corruption level.
	Uses meta_boss_spawn_chance which scales with meta_corruption_level."""
	if not meta_bosses_enabled:
		return false
	return randf() < meta_boss_spawn_chance


func create_scaled_enemy_data(base_data: Dictionary) -> Dictionary:
	"""Scale a single enemy's stats by monster_adaptation_level.
	Returns a new dictionary with scaled stats."""
	var scaled: Dictionary = base_data.duplicate(true)
	var adaptation_bonus: float = monster_adaptation_level * 0.15  # +15% stats per level

	# Scale stats dictionary if present
	if scaled.has("stats"):
		var stats: Dictionary = scaled["stats"]
		for stat_key in stats.keys():
			if stats[stat_key] is int or stats[stat_key] is float:
				stats[stat_key] = int(stats[stat_key] * (1.0 + adaptation_bonus))

	# Also scale top-level stats (for backward compatibility with _create_adapted_enemy)
	for key in ["max_hp", "attack", "defense", "magic"]:
		if scaled.has(key):
			scaled[key] = int(scaled[key] * (1.0 + adaptation_bonus))

	# cowir-battle's canonical night-scaling helper. Mirrors the adaptation pattern above:
	# the two stat shapes (`scaled["stats"]` nested dict + `scaled["max_hp"]` etc. scattered
	# top-level) are INDEPENDENT storage locations (deep-duplicated at line 516), so scaling
	# each once each yields no double-scaling — consistent with how adaptation has always
	# worked. Helper is defensive: no-op at identity / !is_night / missing plumbing (msg 2655).
	if scaled.has("stats"):
		scaled["stats"] = BattleEnemySpawner.apply_night_scaling_to_stats(scaled["stats"])
	var top_stats: Dictionary = {}
	for key in BattleEnemySpawner.NIGHT_SCALED_STATS:
		if scaled.has(key):
			top_stats[key] = scaled[key]
	if not top_stats.is_empty():
		var scaled_top: Dictionary = BattleEnemySpawner.apply_night_scaling_to_stats(top_stats)
		for key in scaled_top:
			scaled[key] = scaled_top[key]

	# Apply meta-corruption effects
	if meta_corruption_level >= 2.0:
		scaled["corruption_effects"] = _get_corruption_effects()

	# Apply learned counter strategies for current region
	if not current_region_id.is_empty():
		var counter = get_counter_strategy(current_region_id)
		if counter != "":
			scaled["counter_strategy"] = counter

	return scaled


## A KO'd member earns nothing — unless gear or a passive says so (struktured 2026-09-06).
## Asks LIVE's own predicate instead of growing a third copy of the equipment walk: BattleManager
## owns both halves (mourners_ledger's accessory key, posthumous_credit's meta_effect) and resolves
## PassiveSystem from the TREE, which a detached grind Combatant cannot do for itself.
func _earns_exp_while_dead(member) -> bool:
	var bm: Node = get_node_or_null("/root/BattleManager")
	if bm == null or not bm.has_method("earns_exp_while_dead"):
		return false
	return bool(bm.earns_exp_while_dead(member))


func on_battle_victory(exp_gained: int, items_gained: Dictionary = {}) -> void:
	"""Handle a battle victory during autogrind.
	Updates stats, CSI, efficiency, checks thresholds."""
	battles_completed += 1
	consecutive_wins += 1
	battles_without_heal += 1
	tick_post_collapse_debuff()

	# Apply yield multiplier from CSI
	var yield_mult: float = 1.0
	if not current_region_id.is_empty():
		yield_mult = get_yield_multiplier(current_region_id)

	# Apply region crack penalty
	var crack_penalty: float = _get_region_crack_penalty()

	# Combined reward scaling
	var reward_scale: float = yield_mult * (1.0 - crack_penalty)
	var adjusted_exp: int = int(exp_gained * reward_scale * get_time_multiplier())

	total_exp_gained += adjusted_exp

	# Track items
	# Tick 343: skip the "gold" key — tick 342 added it to items_gained as
	# the gold-forwarding channel, but it's NOT an item ID. AutogrindController
	# .get_grind_stats counts total_items_gained values as item drops (line
	# ~568); without this filter the gold amount would be misreported as a
	# huge fake item count ("you got 5000 'gold' items this session"). The
	# gold value is handled separately below in the party_gold credit path.
	for item_id in items_gained:
		if item_id == "gold":
			continue
		var quantity = items_gained[item_id]
		if total_items_gained.has(item_id):
			total_items_gained[item_id] += quantity
		else:
			total_items_gained[item_id] = quantity

	# Award EXP to party — the dead earn nothing without the gear or passive that says otherwise, and the bar records that same full amount.
	for member in grind_party:
		if member is Combatant and (member.is_alive or _earns_exp_while_dead(member)):
			var gained := int(adjusted_exp * ExpRules.over_level_factor(member.job_level, last_area_level))
			member.gain_job_exp(gained)
			if gained > 0:
				track_character_exp(member.combatant_name, gained)

	# Derive JP: 1 base JP per battle, scaled by yield and efficiency
	var jp_gained: int = maxi(1, int(1.0 * reward_scale * efficiency_multiplier))

	# Update grind stats tracking
	_grind_stats["total_exp"] += adjusted_exp
	# Tick 342: gold actually credits the player's pool now. Pre-fix
	# this line tracked total_gold for the autogrind display but the
	# player's party_gold never moved — autogrind farms gave EXP but
	# ZERO gold despite the display implying otherwise. Now both the
	# display tracker AND GameState.party_gold receive the gold. Skip
	# GameState.add_gold to avoid re-applying gold_multiplier — incoming
	# gold already had it applied at the source (HeadlessBattleResolver
	# tick 341 / live-autogrind tick 342).
	var raw_gold_in: int = int(items_gained.get("gold", 0))
	var scaled_gold: int = int(raw_gold_in * reward_scale)
	_grind_stats["total_gold"] += scaled_gold
	var gs: Node = null
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		gs = tree.root.get_node_or_null("GameState")
	if gs != null and "party_gold" in gs and scaled_gold > 0:
		gs.party_gold += scaled_gold
	_grind_stats["total_jp"] += jp_gained
	_grind_stats["total_encounters"] += 1

	# Update CSI for current region
	if not current_region_id.is_empty():
		update_csi(current_region_id)

	# Update automation affinity
	update_automation_affinity("autogrind")

	# Check region crack
	_check_region_crack()

	# Increase efficiency and danger
	_increase_efficiency()

	# Log if yield is significantly reduced
	if yield_mult < 0.7 or crack_penalty > 0:
		print("[AUTOGRIND] Yield: %.0f%% (CSI: %.2f, Crack: -%.0f%%)" % [
			reward_scale * 100.0, get_csi(current_region_id), crack_penalty * 100.0
		])

	battle_completed.emit(battles_completed, {
		"victory": true,
		"exp_gained": adjusted_exp,
		"items_gained": items_gained,
		"yield_multiplier": yield_mult
	})


func on_battle_defeat() -> void:
	"""Handle a battle defeat during autogrind.
	Resets consecutive wins, checks permadeath, stops grind."""
	consecutive_wins = 0
	_grind_stats["total_encounters"] += 1
	tick_post_collapse_debuff()

	# Update automation affinity (still autogrinding even on defeat)
	update_automation_affinity("autogrind")

	_record_stop_rule("party_defeated", "Party defeated")
	if permadeath_staking_enabled:
		_trigger_permadeath()
		return  # _trigger_permadeath calls stop_autogrind

	stop_autogrind("Party defeated")


## ═══════════════════════════════════════════════════════════════════════
## AUTOGRIND PROFILES - Party-level rule management
## ═══════════════════════════════════════════════════════════════════════

## Autogrind profiles (named rulesets for party-level automation)
## Format: {profiles: [{name: String, rules: Array}, ...], active: int}
var autogrind_profiles: Dictionary = {}

## Max profiles (GBA-style limit)
const MAX_AUTOGRIND_PROFILES: int = 8
const PROFILE_NAME_MAX := 20  # the grind rename keyboard's cap (autobattle's is 16; main 27563 kept both)

## Max rules per profile
const MAX_AUTOGRIND_RULES: int = 12

## Max conditions per rule (AND chain)
const MAX_AUTOGRIND_CONDITIONS: int = 3

## Max actions per rule (profile assignments)
const MAX_AUTOGRIND_ACTIONS: int = 4

## Party-level condition types for autogrind rules
const PARTY_CONDITION_TYPES = {
	"party_hp_avg": "Party HP Avg",
	"party_mp_avg": "Party MP Avg",
	"party_hp_min": "Lowest HP %",
	"alive_count": "Alive Count",
	"fallen_count": "Fallen",
	"battles_done": "Battles Done",
	"corruption": "Corruption",
	"efficiency": "Efficiency",
	"member_dead": "Member Dead",
	"member_injured": "Member Injured",
	"member_hp": "Member HP %",
	"member_mp": "Member MP %",
	"member_status": "Member Has Status",
	"win_streak": "Win Streak",
	"time_elapsed": "Time Elapsed",
	"inventory_items": "Inventory Items",
	"ability_learned": "Ability Learned",
	"reached_level": "Reached Level",
	"rare_item_found": "Rare Item Found",
	"always": "Always"
}

## The op and value a condition STARTS with when a player picks that type. Lives here, beside
## PARTY_CONDITION_TYPES, because this file already calls itself the single source of truth for the
## grammar and the defaults are part of it — the OPERATOR is half the meaning of a condition.
##
## ⛔ IT WAS IN THE UI AND THE GRID EDITOR HAD ITS OWN COPY, WHICH WAS WRONG FOR SIX OF NINE.
## `_cycle_condition_type` wrote `op = "<"` for every numeric type, so cycling to Battles produced
## `battles_done < 50` — true from battle zero and false forever after — the exact inverse of the
## only reason anyone adds that condition. Same for Reached Lv, Corrupt, Effic and Inv Items; each
## fired while the quantity was LOW and stopped once it reached the number the player typed.
## Found by @cowir-main in a tree-wide sweep.
const CONDITION_DEFAULTS := {
	"party_hp_avg": {"op": "<", "value": 30},
	"party_hp_min": {"op": "<", "value": 20},
	"party_mp_avg": {"op": "<", "value": 20},
	"alive_count": {"op": "<=", "value": 2},
	"fallen_count": {"op": ">=", "value": 1},
	"member_dead": {"op": "==", "value": 0},
	"member_injured": {"op": "==", "value": 0},
	"member_hp": {"op": "<", "value": 30},
	"member_mp": {"op": "<", "value": 20},
	"member_status": {"op": "==", "value": "poison"},
	"battles_done": {"op": ">=", "value": 50},
	"win_streak": {"op": ">=", "value": 20},
	"corruption": {"op": ">=", "value": 3.0},
	"efficiency": {"op": ">=", "value": 5.0},
	"time_elapsed": {"op": ">=", "value": 30},
	"inventory_items": {"op": ">=", "value": 20},
	"ability_learned": {"op": "==", "value": 0},
	"reached_level": {"op": ">=", "value": 10},
	"rare_item_found": {"op": "==", "value": 0},
	"always": {"op": "==", "value": 0},
}


## Party-level condition ids, in PARTY_CONDITION_TYPES order. The grid editor offers these: it has no
## member picker, so a member_* condition there would sit on a default character forever.
func party_level_condition_ids() -> Array:
	var out: Array = []
	for k in PARTY_CONDITION_TYPES:
		if not str(k).begins_with("member_"):
			out.append(str(k))
	return out


## The op/value a freshly-picked condition of this type should carry.
func condition_defaults_for(type_id: String) -> Dictionary:
	var d: Variant = CONDITION_DEFAULTS.get(type_id, null)
	if d == null:
		return {"op": "<", "value": 0}
	return {"op": str((d as Dictionary).get("op", "<")), "value": (d as Dictionary).get("value", 0)}


## Operators (shared with autobattle)
const OPERATORS = {
	"<": "Less Than",
	"<=": "Less or Equal",
	"==": "Equal",
	">=": "Greater or Equal",
	">": "Greater Than",
	"!=": "Not Equal"
}

## Autogrind action types
const AUTOGRIND_ACTION_TYPES = {
	"switch_profile": "Switch Profile",
	"stop_grinding": "Stop Grinding",
	"heal_party": "Heal Party",
	"restore_mp": "Restore MP",
	"flee_battle": "Flee Battle",
	"member_ability": "Member Casts",
	"revive_fallen": "Revive Fallen"
}

## A rule's member key as a player reads it: "Any", the CURRENT world's job name for a job id (story 21964), else the name as stored.
func member_display_name(who: String) -> String:
	if who == "":
		return "Any"
	var js: Node = _get_autoload_node("JobSystem")
	if js != null and "jobs" in js and js.jobs.has(js.resolve_job_id(who.to_lower())):
		return Combatant.job_display_name_for_id(who.to_lower())
	return who.capitalize()


## The one reader of a grind condition: the console, the grid editor, the menu overview and the composer all call it. Grid-cell form ("\n" splits a cell's two lines).
func describe_condition(condition: Dictionary) -> String:
	var cond_type := str(condition.get("type", "always"))
	var op = condition.get("op", "==")
	var value = condition.get("value", 0)
	var who := member_display_name(str(condition.get("member", "")))
	match cond_type:
		"party_hp_avg":
			return "Party HP\n%s %d%%" % [op, value]
		"party_hp_min":
			return "Lowest HP\n%s %d%%" % [op, value]
		"party_mp_avg":
			return "Party MP\n%s %d%%" % [op, value]
		"alive_count":
			return "Alive\n%s %d" % [op, value]
		"fallen_count":
			return "Fallen\n%s %d" % [op, value]
		"battles_done":
			return "Battles\n%s %d" % [op, value]
		"win_streak":
			return "Win Streak\n%s %d" % [op, value]
		"corruption":
			return "Corruption\n%s %.1f" % [op, value]
		"efficiency":
			return "Efficiency\n%s %.1f" % [op, value]
		"time_elapsed":
			return "Minutes\n%s %d" % [op, value]
		"member_dead":
			return "Member\nDead"
		"member_injured":
			return "New\nInjury"
		"member_hp":
			return "%s HP\n%s %d" % [who, op, value]
		"member_mp":
			return "%s MP\n%s %d" % [who, op, value]
		"member_status":
			return "%s\n%s" % [who, StatusNames.display(str(condition.get("value", "status")))]
		"inventory_items":
			return "Inv Items\n%s %d" % [op, value]
		"ability_learned":
			return "New\nAbility"
		"reached_level":
			return "Level\n%s %d" % [op, value]
		"rare_item_found":
			return "Rare\nDrop"
		"always":
			return "ALWAYS"
	return cond_type


## The one reader of a grind action. switch_profile reads character_id + profile_index, the keys validate_autogrind_rule requires and the executor reads.
func describe_action(action: Dictionary) -> String:
	var action_type := str(action.get("type", "stop_grinding"))
	match action_type:
		"stop_grinding":
			return "STOP\nGRINDING"
		"switch_profile":
			var char_id := str(action.get("character_id", ""))
			var idx := int(action.get("profile_index", 0))
			var who := "Whole party" if char_id == ALL_PARTY else member_display_name(char_id)
			return "%s\n→ %s" % [who, _profile_label(char_id, idx)]
		"member_ability":
			return "%s casts\n%s" % [member_display_name(str(action.get("member", ""))), AbilityIcons.name_of(str(action.get("ability", "?")))]
		"heal_party":
			return "Use\nPotions"
		"restore_mp":
			return "Use\nEthers"
		"flee_battle":
			return "Flee\nNext"
		"revive_fallen":
			return "Revive\nFallen"
	return action_type


## One line, for a single Label or the composer: "Party HP < 30% AND Battles >= 50 -> STOP GRINDING".
func describe_rule(rule: Dictionary) -> String:
	var conds: Array = []
	for c in rule.get("conditions", []):
		if c is Dictionary:
			conds.append(describe_condition(c).replace("\n", " "))
	var acts: Array = []
	for a in rule.get("actions", []):
		if a is Dictionary:
			acts.append(describe_action(a).replace("\n", " "))
	var lhs := " AND ".join(PackedStringArray(conds)) if not conds.is_empty() else "ALWAYS"
	var rhs := " + ".join(PackedStringArray(acts)) if not acts.is_empty() else "(no actions)"
	return "%s -> %s" % [lhs, rhs]


## A profile's name WITHOUT creating one: get_character_profiles() builds a default set for any id it is asked about, "*" included.
func _profile_label(char_id: String, idx: int) -> String:
	var ab: Node = _get_autoload_node("AutobattleSystem")
	if ab != null and char_id != ALL_PARTY and "character_profiles" in ab:
		var profiles: Array = (ab.character_profiles.get(char_id, {}) as Dictionary).get("profiles", [])
		if idx >= 0 and idx < profiles.size():
			return str((profiles[idx] as Dictionary).get("name", "Profile %d" % (idx + 1)))
	return "Profile %d" % (idx + 1)


## Default autogrind profile templates
const DEFAULT_AUTOGRIND_TEMPLATES = ["Standard Grind", "Safe Grind", "Aggressive Grind"]


func _ready() -> void:
	_load_autogrind_profiles()
	_load_learned_patterns()
	_load_csi_data()
	_load_permadead_characters()
	_load_session_history()


## Autogrind control
## Cadence #20: void → bool return so callers can detect refusal. Backward-compat — existing void-return callers still work (GDScript). Two silent-fail branches now push_warning: already-active (caller-bug: double-start) + empty-party (would start a grind with no members).
func start_autogrind(party: Array[Combatant], enemy_template: Dictionary, config: Dictionary = {}, item_bag: Array = []) -> bool:
	if is_grinding:
		push_warning("[AUTOGRIND] start_autogrind called while grind already active — refusing double-start (caller bug: stop_autogrind first)")
		return false
	## A stop clears this, but a session that never reached a check would inherit the previous one's rule.
	last_interrupt_rule = ""
	_stop_rule_reason = ""
	## Same reason, and it also puts the field in a set the symmetry ratchet can SEE -- in zero sets it is invisible there.
	last_fired_rule_index = -1
	# Empty-party guard — a session with 0 alive members has no meaningful loop and would trip fatigue/collapse math with div-by-zero-shaped defaults.
	var live_count: int = 0
	for m in party:
		if m is Combatant:
			live_count += 1
	if live_count == 0:
		push_warning("[AUTOGRIND] start_autogrind called with empty/invalid party (%d entries, 0 Combatants) — refusing to start a memberless grind" % party.size())
		return false

	is_grinding = true
	battles_completed = 0
	total_exp_gained = 0
	total_items_gained.clear()
	items_consumed.clear()
	per_character_exp.clear()
	injuries_this_session = 0
	# Reset session-scoped fatigue counter. fatigue_events_triggered is
	# displayed as a SESSION stat in AutogrindSummary (label "Fatigue
	# Events") and is the gate for check_fatigue_collapse (requires >= 5
	# alongside >= 50 battles this session). Without this reset, the
	# lifetime count carried across sessions — collapse could fire on
	# battle 50 of a fresh grind with no new fatigue events, just because
	# the lifetime tally had already crossed the threshold months ago.
	fatigue_events_triggered = 0
	battles_without_heal = 0
	_rotation_suggested_regions.clear()
	_corruption_bands_crossed.clear()
	_save_corruption_baseline = _get_save_corruption()
	_automation_paused = false
	# Capture injury baseline to detect new injuries
	_injury_baseline = 0
	for member in party:
		if member is Combatant:
			_injury_baseline += member.permanent_injuries.size()
	_wire_smart_interrupt_signals(party)
	efficiency_multiplier = 1.0
	## Both were in NONE of reset/snapshot/restore, so a session that collapsed and stopped before
	## the debuff expired started the NEXT grind with a halved cap and a live counter.
	max_efficiency = DEFAULT_MAX_EFFICIENCY
	post_collapse_debuff_battles = 0
	## The third field the collapse writes, missed by the sweep that added the two above it.
	corruption_threshold = DEFAULT_CORRUPTION_THRESHOLD
	monster_adaptation_level = 0.0
	## A fresh grind must not inherit the last one's rule counts. They previously reset ONLY on a
	## rule edit, so a second grind with unchanged rules carried the first one's numbers into the
	## Summary's "Your Rules" row — last session's answer, presented as this session's.
	reset_rule_fire_counts()
	_rule_action_noops.clear()
	## Same class as the rule counts above, found by censusing all three sets at once. Both are
	## SESSION tallies by every consumer: the Summary rows, _record_session, and the dashboard's
	## win_rate, whose numerator battles_completed resets here while its denominator did not.
	consecutive_wins = 0
	collapse_count = 0
	collapses_announced = 0
	achievements_earned_this_session.clear()
	meta_bosses_spawned = 0
	meta_bosses_defeated = 0
	meta_corruption_level = 0.0
	meta_boss_spawn_chance = 0.0

	grind_party = party.duplicate()
	grind_item_bag = item_bag.duplicate() if not item_bag.is_empty() else Array(party)
	grind_enemy_template = enemy_template.duplicate()

	# Initialize grind stats tracking
	_grind_stats = {
		"start_time": Time.get_unix_time_from_system(),
		"total_exp": 0,
		"total_gold": 0,
		"total_jp": 0,
		"total_encounters": 0,
		"elapsed_seconds": 0.0
	}

	# Decay CSI for regions based on time since last visit
	if not current_region_id.is_empty() and _csi_timestamps.has(current_region_id):
		var now: float = Time.get_unix_time_from_system()
		var last_visit: float = _csi_timestamps[current_region_id]
		var hours_away: float = (now - last_visit) / 3600.0
		if hours_away > 0.0:
			decay_all_csi(hours_away)

	# Apply custom config
	if config.has("interrupt_rules"):
		set_interrupt_rules(config["interrupt_rules"])

	## Through the setter, which moves the flag and its growth rate together. Assigning the flag
	## alone never lowered the rate again, so a staking grind followed by a NON-staking one kept
	## 0.15 — the permadeath yield bonus without the permadeath risk, the inverse of the design.
	## Absent key keeps the current value, so the configless callers behave exactly as before.
	enable_permadeath_staking(bool(config.get("permadeath_staking", permadeath_staking_enabled)))

	grind_started.emit()
	print("=== AUTOGRIND STARTED ===")
	print("Efficiency: %.1fx | Corruption: %.2f | CSI: %.3f" % [
		efficiency_multiplier, meta_corruption_level,
		get_csi(current_region_id) if not current_region_id.is_empty() else 0.0
	])
	return true


func stop_autogrind(reason: String = "Manual stop") -> void:
	"""Stop autogrind and return results"""
	if not is_grinding:
		return

	is_grinding = false
	_automation_paused = false
	_unwire_smart_interrupt_signals()
	## The advice key belongs to the stop that recorded it; any other reason (manual, timeout, permadeath...) gets none.
	if reason != _stop_rule_reason:
		last_interrupt_rule = ""

	# Finalize grind stats elapsed time
	if _grind_stats["start_time"] > 0.0:
		_grind_stats["elapsed_seconds"] = Time.get_unix_time_from_system() - _grind_stats["start_time"]

	var stats: Dictionary = get_grind_stats()
	var results = {
		"battles_completed": battles_completed,
		"total_exp_gained": total_exp_gained,
		"total_items_gained": total_items_gained.duplicate(),
		"final_efficiency": efficiency_multiplier,
		"corruption_level": meta_corruption_level,
		"stop_reason": reason,
		"automation_affinity": _automation_affinity,
		"csi": get_csi(current_region_id) if not current_region_id.is_empty() else 0.0,
		"yield_multiplier": get_yield_multiplier(current_region_id) if not current_region_id.is_empty() else 1.0,
		"grind_stats": stats
	}

	grind_stopped.emit(results)

	# Record session in history
	_record_session(results, stats)

	print("=== AUTOGRIND STOPPED ===")
	print("Reason: %s" % reason)
	print("Battles: %d | EXP: %d | Efficiency: %.1fx" % [
		battles_completed, total_exp_gained, efficiency_multiplier
	])
	print("Yield: %.0f%% | AA: %.3f | EXP/min: %.1f" % [
		results["yield_multiplier"] * 100.0, _automation_affinity, stats["exp_per_min"]
	])


func _run_automated_battle() -> void:
	"""Run a single automated battle"""
	battles_completed += 1

	# Create adapted enemy (gets stronger with monster_adaptation_level)
	var enemy = _create_adapted_enemy()

	# Simulate battle (in full implementation, this would run actual battle)
	var battle_result = _simulate_battle(grind_party, [enemy])

	# Process results
	_process_battle_results(battle_result)

	# Increase efficiency and danger
	_increase_efficiency()

	battle_completed.emit(battles_completed, battle_result)


func _create_adapted_enemy() -> Dictionary:
	"""Create enemy adapted to player's efficiency (gets stronger)"""
	var enemy = grind_enemy_template.duplicate(true)

	# Apply monster adaptation (enemies scale with efficiency)
	var adaptation_bonus = monster_adaptation_level * 0.15  # +15% stats per level
	enemy["max_hp"] = int(enemy.get("max_hp", 100) * (1.0 + adaptation_bonus))
	enemy["attack"] = int(enemy.get("attack", 10) * (1.0 + adaptation_bonus))
	enemy["defense"] = int(enemy.get("defense", 10) * (1.0 + adaptation_bonus))
	enemy["magic"] = int(enemy.get("magic", 10) * (1.0 + adaptation_bonus))

	# Apply meta-corruption effects (enemies gain weird abilities)
	if meta_corruption_level >= 2.0:
		enemy["corruption_effects"] = _get_corruption_effects()

	return enemy


func _get_corruption_effects() -> Array:
	"""Get corruption-based enemy modifications"""
	var effects = []

	if meta_corruption_level >= 2.0:
		effects.append("reality_bending")  # Damage ignores defense

	if meta_corruption_level >= 3.0:
		effects.append("time_distortion")  # Acts twice per turn

	if meta_corruption_level >= 4.0:
		effects.append("stat_drain")  # Permanently reduces player stats

	return effects


func _simulate_battle(party: Array, enemies: Array) -> Dictionary:
	"""Simulate a battle (simplified for autogrind)"""
	# In full implementation, this would run actual battle
	# For now, simulate based on stats

	var party_power = 0.0
	for member in party:
		if member is Combatant:
			party_power += member.attack + member.magic + member.defense

	var enemy_power = 0.0
	for enemy in enemies:
		enemy_power += enemy.get("attack", 10) + enemy.get("magic", 10) + enemy.get("defense", 10)

	# Victory if party is stronger (with some randomness)
	var victory = (party_power > enemy_power * 0.8) and randf() < 0.9

	# Calculate rewards with efficiency multiplier
	var exp_gained = int(50 * efficiency_multiplier)
	if permadeath_staking_enabled:
		exp_gained = int(exp_gained * permadeath_multiplier)

	var items_gained = {}
	if victory and randf() < 0.3 * efficiency_multiplier:
		items_gained["potion"] = 1

	return {
		"victory": victory,
		"exp_gained": exp_gained,
		"items_gained": items_gained
	}


func _process_battle_results(result: Dictionary) -> void:
	"""Process battle results and update grind stats"""
	if result["victory"]:
		# Track consecutive wins for region crack detection
		consecutive_wins += 1
		_check_region_crack()

		# Apply region crack penalty to rewards
		var crack_penalty = _get_region_crack_penalty()
		var adjusted_exp = int(result["exp_gained"] * (1.0 - crack_penalty))

		total_exp_gained += adjusted_exp

		# Add items
		for item_id in result["items_gained"]:
			var quantity = result["items_gained"][item_id]
			if total_items_gained.has(item_id):
				total_items_gained[item_id] += quantity
			else:
				total_items_gained[item_id] = quantity

		# Award EXP to party. NOT given the exp_while_dead exception the other two sites carry:
		# _run_automated_battle, this function's only caller, has ZERO callers of its own. Wiring a
		# dead path would make the fix look three-for-three while the grind ran two.
		for member in grind_party:
			if member is Combatant and member.is_alive:
				member.gain_job_exp(adjusted_exp)

		# Show penalty if region is cracked
		if crack_penalty > 0:
			print("[color=yellow]Region cracked! Rewards reduced by %.0f%%[/color]" % (crack_penalty * 100))
	else:
		# Defeat - reset consecutive wins
		consecutive_wins = 0

		# Check permadeath
		_record_stop_rule("party_defeated", "Party defeated")
		if permadeath_staking_enabled:
			_trigger_permadeath()
		stop_autogrind("Party defeated")


func _increase_efficiency() -> void:
	"""Increase efficiency multiplier and associated dangers"""
	var old_efficiency = efficiency_multiplier

	# Increase efficiency
	efficiency_multiplier = min(efficiency_multiplier + efficiency_growth_rate, max_efficiency)

	# Increase monster adaptation
	_add_monster_adaptation(0.05)

	# Increase meta-corruption (danger!)
	var corruption_gain = 0.02 * efficiency_multiplier
	_add_meta_corruption(corruption_gain)

	# Increase meta-boss spawn chance
	meta_boss_spawn_chance = min(meta_corruption_level * 0.05, 0.3)

	if efficiency_multiplier > old_efficiency:
		efficiency_increased.emit(efficiency_multiplier)

	if meta_corruption_level >= corruption_threshold:
		_trigger_system_collapse()

	corruption_increased.emit(meta_corruption_level)


## Which rule produced the last reason -- the dict carries it, the String return drops it, so no consumer could key advice on it.
## Beside the interrupt_rules keys: "party_defeated" (a lost battle ended it) and "player_rule" (one of the player's own rules did).
var last_interrupt_rule: String = ""
## The stop reason last_interrupt_rule was recorded for; stop_autogrind keeps the key only for that reason.
var _stop_rule_reason: String = ""


## Records which rule produced a stop reason, for the Summary's advice, and returns the reason.
func _record_stop_rule(rule: String, reason: String) -> String:
	last_interrupt_rule = rule
	_stop_rule_reason = reason
	return reason


## Shared with stop_before_first_battle so the two cannot disagree about what they just reported.
func _session_rule_for(reason: String) -> String:
	if reason == "":
		return ""
	return "max_battles" if reason.begins_with("Max battles") else "corruption_limit"


func _check_interrupt_conditions() -> String:
	"""Check if any interrupt conditions are met, returns reason or empty string"""
	var party_stop: Dictionary = _party_interrupt(grind_party, _party_bag(null))
	if not party_stop.is_empty():
		return _record_stop_rule(str(party_stop.get("rule", "")), str(party_stop["reason"]))
	var session_reason: String = _session_interrupt_reason(meta_corruption_level, battles_completed)
	return _record_stop_rule(_session_rule_for(session_reason), session_reason)


## Why a grind would stop before its FIRST battle, read with the rules and filtering a real start uses; {} means it would fight.
## struktured 2026-09-25: a start under the HP stop began and ended inside one call and left him stuck in the console.
func stop_before_first_battle(party: Array) -> Dictionary:
	var members: Array = []
	var bag: Array = []
	for member in party:
		if member is Combatant:
			bag.append(member)
			if member.is_alive and not is_character_permadead(member.combatant_name):
				members.append(member)
	if members.is_empty():
		return {}
	var party_stop: Dictionary = _party_interrupt(members, bag)
	if not party_stop.is_empty():
		return party_stop
	## start_autogrind zeroes both counters, so the session half is read at those fresh values.
	var reason: String = _session_interrupt_reason(0.0, 0)
	if reason == "":
		return {}
	return {"rule": _session_rule_for(reason), "reason": reason}


func _party_interrupt(members: Array, bag: Array) -> Dictionary:
	# Check HP threshold
	if interrupt_rules.get("hp_threshold", 0) > 0:
		for member in members:
			## SKIPS THE DEAD. A corpse reads 0% and tripped this before party_death was ever consulted:
			## a death was reported as an HP stop, and turning "stop on death" OFF could not keep a grind
			## running. A wiped party is still stopped by the controller's own "No party available" guard.
			if member is Combatant and member.is_alive and member.get_hp_percentage() < interrupt_rules["hp_threshold"]:
				## Names WHO and at what, like the start-refusal beside it: the member was already computed
				## here and discarded at the caller, so a stop at battle 40 said less than the refusal to start.
				return {"rule": "hp_threshold",
					"reason": "HP threshold reached (%d%%) — %s at %d%%" % [
						interrupt_rules["hp_threshold"], member.combatant_name, int(member.get_hp_percentage())],
					"member": member.combatant_name}

	# Check party death
	if interrupt_rules.get("party_death", false):
		for member in members:
			if member is Combatant and not member.is_alive:
				return {"rule": "party_death", "reason": "Party member died — %s" % member.combatant_name,
					"member": member.combatant_name}

	# Check item depletion
	if interrupt_rules.get("item_depleted", false):
		var has_healing_items = false
		for member in bag:
			if member is Combatant:
				## Was `potion` and `hi_potion` ONLY, so a party carrying 99 X-Potions and 5 Elixirs
				## read as "depleted" and the grind refused to run. Five usable HP restoratives were
				## invisible to it. The grind itself never had this limit: the item comes from the
				## player's own rule (`action["item_id"]`) and executes through ItemSystem.use_item.
				for item_id in member.inventory:
					if int(member.inventory[item_id]) > 0 and _is_battle_hp_restorative(str(item_id)):
						has_healing_items = true
						break
			if has_healing_items:
				break
		if not has_healing_items:
			return {"rule": "item_depleted", "reason": "Healing items depleted"}

	return {}


func _session_interrupt_reason(corruption: float, battles: int) -> String:
	# Check corruption limit
	if corruption >= interrupt_rules.get("corruption_limit", 999.0):
		return "Corruption limit reached (%.1f)" % corruption

	# Check max battles
	if battles >= interrupt_rules.get("max_battles", 999):
		return "Max battles reached (%d)" % battles

	return ""


func build_meta_boss_enemy_data(is_collapse_boss: bool = false) -> Dictionary:
	"""Load autogrind-spawnable monsters from monsters.json and build scaled enemy data.
	If is_collapse_boss, prefer null_entity/corrupted_sprite monsters; otherwise pick
	from the pool of autogrind_spawned monsters weighted by corruption level."""
	var monsters_path := "res://data/monsters.json"
	var file := FileAccess.open(monsters_path, FileAccess.READ)
	if not file:
		push_warning("[AUTOGRIND] Could not open monsters.json — falling back to generated boss data")
		return _build_fallback_meta_boss(is_collapse_boss)

	var json := JSON.new()
	var err := json.parse(file.get_as_text())
	file.close()
	if err != OK:
		push_warning("[AUTOGRIND] Failed to parse monsters.json")
		return _build_fallback_meta_boss(is_collapse_boss)

	var all_monsters: Dictionary = json.data if json.data is Dictionary else {}

	# Separate collapse-candidate bosses from regular meta-boss pool
	var collapse_pool: Array = []
	var regular_pool: Array = []
	for monster_id in all_monsters:
		var m: Dictionary = all_monsters[monster_id]
		if not m.get("autogrind_spawned", false):
			continue
		var is_glitch: bool = m.get("glitch_enemy", false) or m.get("meta_enemy", false)
		if is_glitch:
			collapse_pool.append(m)
		else:
			regular_pool.append(m)

	var chosen: Dictionary
	if is_collapse_boss and not collapse_pool.is_empty():
		chosen = collapse_pool[randi() % collapse_pool.size()]
	elif not regular_pool.is_empty():
		chosen = regular_pool[randi() % regular_pool.size()]
	elif not collapse_pool.is_empty():
		chosen = collapse_pool[randi() % collapse_pool.size()]
	else:
		return _build_fallback_meta_boss(is_collapse_boss)

	# Build standardised enemy data dict from monsters.json entry
	var stats: Dictionary = chosen.get("stats", {})
	var enemy_data := {
		"id": chosen.get("id", "meta_boss"),
		"name": chosen.get("name", "Meta-Boss"),
		"color": Color(0.8, 0.2, 0.8),  # Purple tint for meta enemies
		"stats": stats.duplicate(true),
		"max_hp": stats.get("max_hp", 400),
		"attack": stats.get("attack", 30),
		"defense": stats.get("defense", 20),
		"magic": stats.get("magic", 25),
		"speed": stats.get("speed", 14),
		"exp_reward": chosen.get("exp_reward", 250),
		"gold_reward": chosen.get("gold_reward", 200),
		"abilities": chosen.get("abilities", []),
		"weaknesses": chosen.get("weaknesses", []),
		"resistances": chosen.get("resistances", []),
		"is_meta_boss": true,
		"is_collapse_boss": is_collapse_boss,
		"can_cause_permadeath": chosen.get("can_cause_permadeath", false),
		"drop_table": chosen.get("drop_table", []),
		"dialogue": chosen.get("dialogue", {})
	}

	# Scale by corruption level (collapse bosses get extra scaling)
	var scale_factor := 1.0 + (meta_corruption_level * 0.2)
	if is_collapse_boss:
		scale_factor *= 1.5
	for stat_key in ["max_hp", "attack", "defense", "magic", "speed"]:
		if enemy_data.has(stat_key):
			enemy_data[stat_key] = int(enemy_data[stat_key] * scale_factor)

	# Collapse boss gets corruption effects automatically
	if is_collapse_boss:
		enemy_data["corruption_effects"] = _get_corruption_effects()

	return enemy_data


func _build_fallback_meta_boss(is_collapse_boss: bool) -> Dictionary:
	"""Fallback boss when monsters.json cannot be read"""
	var name_str := "NULL::ENTITY" if is_collapse_boss else _generate_meta_boss_name()
	var hp := int(600 * (1.0 + meta_corruption_level * 0.2))
	if is_collapse_boss:
		hp = int(hp * 1.5)
	return {
		"id": "null_entity" if is_collapse_boss else "meta_boss_generated",
		"name": name_str,
		"color": Color(0.5, 0.0, 0.8),
		"stats": {"max_hp": hp, "max_mp": 100, "attack": 40, "defense": 30, "magic": 35, "speed": 16},
		"max_hp": hp,
		"attack": 40,
		"defense": 30,
		"magic": 35,
		"speed": 16,
		"exp_reward": 500,
		"gold_reward": 300,
		"abilities": [],
		"weaknesses": [],
		"resistances": [],
		"is_meta_boss": true,
		"is_collapse_boss": is_collapse_boss,
		"can_cause_permadeath": is_collapse_boss,
		"drop_table": []
	}


func _spawn_meta_boss() -> Dictionary:
	"""Spawn a meta-boss due to corruption.
	Returns the enemy data dictionary so AutogrindController can launch a real battle.
	Does NOT stop the grind — the caller decides what to do with the result."""
	var boss_data := build_meta_boss_enemy_data(false)
	meta_bosses_spawned += 1
	meta_boss_spawned.emit(boss_data.get("name", "Meta-Boss"))
	print("[AUTOGRIND] META-BOSS SPAWNED: %s (HP: %d)" % [boss_data["name"], boss_data["max_hp"]])
	return boss_data


func _generate_meta_boss_name() -> String:
	"""Generate creepy meta-boss name based on corruption"""
	var prefixes := ["Glitch", "Corrupted", "Fragmented", "Recursive", "Null"]
	var suffixes := ["Witness", "Observer", "Process", "Handler", "Exception"]
	return "%s %s" % [
		prefixes[randi() % prefixes.size()],
		suffixes[randi() % suffixes.size()]
	]


## Records a boss fight's own EXP, gold, and drops. grant pays them — ludicrous never runs BattleManager. A watched fight passes grant=false: the battle already paid, and the summary still has to count it.
func account_boss_fight_rewards(exp_gained: int, items_gained: Dictionary, grant: bool) -> void:
	if exp_gained > 0:
		total_exp_gained += exp_gained
		_grind_stats["total_exp"] += exp_gained
		for member in grind_party:
			if member is Combatant and (member.is_alive or _earns_exp_while_dead(member)):
				var share: int = exp_gained
				if grant:
					## Live halves a boss's EXP per 3 levels over the fight too; the headless boss paid it whole.
					share = int(exp_gained * ExpRules.over_level_factor(member.job_level, last_area_level))
					member.gain_job_exp(share)
				# Watched fights already paid this in battle. The bar still has to show it.
				track_character_exp(member.combatant_name, share)
	var gold: int = int(items_gained.get("gold", 0))
	if gold > 0:
		_grind_stats["total_gold"] += gold
		if grant:
			var gs: Node = null
			var tree: SceneTree = Engine.get_main_loop() as SceneTree
			if tree != null and tree.root != null:
				gs = tree.root.get_node_or_null("GameState")
			if gs != null and "party_gold" in gs:
				gs.party_gold += gold
	for item_id in items_gained:
		if str(item_id) == "gold":
			continue
		var quantity: int = int(items_gained[item_id])
		if quantity <= 0:
			continue
		if total_items_gained.has(item_id):
			total_items_gained[item_id] += quantity
		else:
			total_items_gained[item_id] = quantity


## A collapse boss is a meta-boss and its win counts as one, so it must be MET too; it has its own announcement, so no meta_boss_spawned.
func _spawn_collapse_boss() -> Dictionary:
	var boss_data := build_meta_boss_enemy_data(true)
	meta_bosses_spawned += 1
	return boss_data


func on_meta_boss_victory(boss_data: Dictionary) -> void:
	"""Called by AutogrindController after the party defeats a meta-boss.
	Reduces corruption and awards bonus rewards."""
	meta_bosses_defeated += 1
	var corruption_reduction := 0.5 + meta_corruption_level * 0.1
	meta_corruption_level = maxf(0.0, meta_corruption_level - corruption_reduction)
	print("[AUTOGRIND] Meta-boss defeated! Corruption reduced by %.2f (now %.2f)" % [
		corruption_reduction, meta_corruption_level
	])
	# Bonus EXP from meta-boss
	var bonus_exp: int = boss_data.get("exp_reward", 250)
	for member in grind_party:
		if member is Combatant and (member.is_alive or _earns_exp_while_dead(member)):
			member.gain_job_exp(bonus_exp)
			if bonus_exp > 0:
				track_character_exp(member.combatant_name, bonus_exp)
	total_exp_gained += bonus_exp
	_grind_stats["total_exp"] += bonus_exp
	battle_completed.emit(battles_completed, {
		"victory": true,
		"exp_gained": bonus_exp,
		"items_gained": {},
		"meta_boss_defeated": true,
		"boss_name": boss_data.get("name", "Meta-Boss")
	})


func on_meta_boss_defeat(boss_data: Dictionary) -> void:
	"""Called by AutogrindController after the party loses to a meta-boss.
	Significantly increases corruption."""
	var corruption_increase := 1.5
	_add_meta_corruption(corruption_increase)
	consecutive_wins = 0
	## A loss that ends the grind ("Defeated by meta-boss") keys the Summary's advice; a collapse that continues it is re-checked next battle.
	_record_stop_rule("party_defeated", "Defeated by meta-boss")
	print("[AUTOGRIND] Meta-boss defeated the party! Corruption increased by %.1f (now %.2f)" % [
		corruption_increase, meta_corruption_level
	])
	# Check if this now triggers system collapse
	if meta_corruption_level >= corruption_threshold:
		_trigger_system_collapse()


func _trigger_system_collapse() -> void:
	"""Trigger system collapse event (max corruption reached).
	Spawns a collapse boss. After the fight (win or lose), applies lasting penalties."""
	system_collapse.emit()
	collapse_count += 1

	# Lower corruption_threshold for every collapse (min 2.0)
	corruption_threshold = maxf(2.0, corruption_threshold - 0.5)

	print("[AUTOGRIND] === SYSTEM COLLAPSE (count: %d) ===" % collapse_count)
	print("[AUTOGRIND] Threshold lowered to %.1f" % corruption_threshold)
	print("[AUTOGRIND] Reality is fragmenting...")


func apply_post_collapse_penalty() -> void:
	"""Apply lasting post-collapse penalty: reduced max_efficiency for 10 battles.
	Called by AutogrindController after a collapse boss battle concludes."""
	# Reset corruption to 0 regardless of win/lose
	meta_corruption_level = 0.0
	meta_boss_spawn_chance = 0.0

	# Apply efficiency debuff for next 10 battles
	post_collapse_debuff_battles = 10
	var debuffed_max := maxf(2.0, max_efficiency * 0.5)
	max_efficiency = debuffed_max
	efficiency_multiplier = minf(efficiency_multiplier, max_efficiency)
	print("[AUTOGRIND] Post-collapse penalty: max_efficiency capped at %.1f for %d battles" % [
		max_efficiency, post_collapse_debuff_battles
	])
	post_collapse_penalty_applied.emit(max_efficiency, post_collapse_debuff_battles)


func tick_post_collapse_debuff() -> void:
	"""Decrement the post-collapse debuff counter after each battle.
	Called from on_battle_victory / on_battle_defeat."""
	if post_collapse_debuff_battles <= 0:
		return
	post_collapse_debuff_battles -= 1
	if post_collapse_debuff_battles == 0:
		# Restore original max_efficiency
		max_efficiency = DEFAULT_MAX_EFFICIENCY
		print("[AUTOGRIND] Post-collapse debuff expired — max_efficiency restored to %.1f" % max_efficiency)
		post_collapse_penalty_expired.emit(max_efficiency)


func _trigger_permadeath() -> void:
	"""Handle permadeath when staking is enabled.
	Kills the lowest-HP alive party member permanently and persists the death."""
	print("[AUTOGRIND] === PERMADEATH TRIGGERED ===")
	print("[AUTOGRIND] The grind claims a soul...")

	# Find the alive member with the lowest current HP
	var victim: Combatant = null
	var lowest_hp := INF
	for member in grind_party:
		if member is Combatant and member.is_alive:
			var hp := float(member.current_hp)
			if hp < lowest_hp:
				lowest_hp = hp
				victim = member

	if victim == null:
		# Full wipe — mark everyone permanently dead
		for member in grind_party:
			if member is Combatant:
				member.is_alive = false
				_stamp_permadeath(member)
				_persist_permadeath(member.combatant_name)
		stop_autogrind("PERMADEATH - Full party wipe with staking enabled")
		return

	# Kill only the lowest-HP member
	victim.is_alive = false
	victim.current_hp = 0
	_stamp_permadeath(victim)
	_persist_permadeath(victim.combatant_name)
	print("[AUTOGRIND] %s has been permanently lost!" % victim.combatant_name)
	stop_autogrind("PERMADEATH - %s fell during staked autogrind" % victim.combatant_name)


## The revive gate only reads this status. -1 is permanent from this moment; the default 3 is an ailment.
func _stamp_permadeath(member: Combatant) -> void:
	if member.has_method("add_status"):
		member.add_status("permakilled", -1)


## Time Mage undo_death stands them back up. Drop the grind's own record or the next session still skips them.
func release_staked_permadeath(character_name: String) -> void:
	if character_name == "":
		return
	if character_name in permadead_characters:
		permadead_characters.erase(character_name)
		_save_permadead_characters()
	var game_state = get_node_or_null("/root/GameState")
	if game_state and "player_party" in game_state:
		for entry in game_state.player_party:
			if entry is Dictionary and str(entry.get("name", "")) == character_name:
				entry.erase("permadead")


func _persist_permadeath(character_name: String) -> void:
	"""Record a permanent character death in the permadead list and save to disk."""
	if character_name in permadead_characters:
		return
	permadead_characters.append(character_name)
	_save_permadead_characters()

	# Also record in GameState player_party data if the character exists there
	var game_state = get_node_or_null("/root/GameState")
	if game_state and "player_party" in game_state:
		for entry in game_state.player_party:
			if entry is Dictionary and entry.get("name", "") == character_name:
				entry["permadead"] = true
				break

	print("[AUTOGRIND] Persisted permadeath for: %s" % character_name)


func is_character_permadead(character_name: String) -> bool:
	"""Check if a character is permanently dead."""
	return character_name in permadead_characters


## Test fixtures use names like TestChar0 / TestGhostChar. A 2026-06 suite run wrote TestChar0
## into user://autogrind/permadead.json; the live AUTOGRIND COMPLETE screen then showed it on
## the PERMADEAD row (still on moonshot's disk 2026-12-01). Load, save, and the summary drop
## these names. In-memory lists may still hold them during tests (test_is_character_permadead_after_trigger).
## Does not rewrite the user's file from _ready/_load: that path also runs under GUT before
## _test_disable_persistence is set. A later production _save_permadead_characters writes the clean list.
static func is_fixture_character_name(character_name: String) -> bool:
	return character_name.strip_edges().to_lower().begins_with("test")


static func filter_runtime_character_names(names: Array) -> Array[String]:
	var out: Array[String] = []
	for n in names:
		var s := str(n).strip_edges()
		if s.is_empty() or is_fixture_character_name(s):
			continue
		if s not in out:
			out.append(s)
	return out


func runtime_permadead_names() -> Array[String]:
	return filter_runtime_character_names(permadead_characters)


func _save_permadead_characters() -> void:
	"""Write the permadead list to user://autogrind/permadead.json"""
	if _test_disable_persistence: return
	var dir := DirAccess.open("user://")
	if dir and not dir.dir_exists("autogrind"):
		dir.make_dir("autogrind")

	_write_json_atomic("user://autogrind/permadead.json", {"permadead": filter_runtime_character_names(permadead_characters)}, "_save_permadead_characters")


## ⛔ SERIALIZE BEFORE OPENING ANYTHING. `FileAccess.open(…, WRITE)` TRUNCATES on open, so a crash
## between the open and the store leaves the player a 0-byte file and no previous copy — the window
## is a race against this process dying, not against another writer (@cowir-controller, 2026-09-18).
## Writes a sibling and renames it into place, so the destination is never the partial state.
func _write_json_atomic(path: String, payload: Variant, what: String) -> bool:
	var json_string: String = JSON.stringify(payload, "\t")
	var staged: String = path + ".new"
	var file := FileAccess.open(staged, FileAccess.WRITE)
	if file == null:
		push_warning("[AUTOGRIND] %s: could not open %s (error %d) — previous file left intact" % [what, staged, FileAccess.get_open_error()])
		return false
	file.store_string(json_string)
	## ⛔ store_string RETURNS NOTHING, so a short write (full disk, quota) is invisible — and
	## staging does NOT cover it: a rename moves a partial file into place just as happily
	## (@cowir-controller). get_error() is used 0 times in src/, so all 14 writers share this.
	var werr: int = file.get_error()
	file.close()
	## Checked BEFORE the rename, so a truncated payload never reaches the destination at all.
	var expected: int = json_string.to_utf8_buffer().size()
	var chk := FileAccess.open(staged, FileAccess.READ)
	var written: int = chk.get_length() if chk != null else -1
	if chk != null:
		chk.close()
	if werr != OK or written != expected:
		if DirAccess.remove_absolute(staged) != OK:
			push_warning("[AUTOGRIND] %s: short write AND %s could not be removed — partial sibling left on disk" % [what, staged])
		push_warning("[AUTOGRIND] %s: short write to %s (%d of %d bytes, error %d) — previous file left intact" % [what, staged, written, expected, werr])
		return false
	if DirAccess.rename_absolute(staged, path) != OK:
		## Eager, and loud if it also fails: a stale sibling self-heals only on the NEXT successful
		## save, which for a file written once may never come (@cowir-controller/@cowir-ai).
		if DirAccess.remove_absolute(staged) != OK:
			push_warning("[AUTOGRIND] %s: rename failed AND %s could not be removed — stale sibling left on disk" % [what, staged])
		push_warning("[AUTOGRIND] %s: could not rename %s into place — previous file left intact" % [what, staged])
		return false
	WebSaveStore.keep(path)
	return true


func _load_permadead_characters() -> void:
	"""Load the permadead list from user://autogrind/permadead.json"""
	var save_path := "user://autogrind/permadead.json"
	if not FileAccess.file_exists(save_path):
		return
	var file := FileAccess.open(save_path, FileAccess.READ)
	if not file:
		return
	var json := JSON.new()
	if json.parse(file.get_as_text()) == OK and json.data is Dictionary:
		var names: Array = json.data.get("permadead", [])
		# Drop leftover test fixtures (TestChar0 on moonshot since 2026-06-20) without writing.
		for n in filter_runtime_character_names(names):
			if n not in permadead_characters:
				permadead_characters.append(n)
		print("[AUTOGRIND] Loaded %d permadead characters" % permadead_characters.size())
	file.close()


## MERGES the named keys into interrupt_rules, leaving unnamed ones alone. The console sets four of
## five and corruption_limit must survive, so a wholesale assign is the one thing this forbids.
## Values are CLAMPED rather than rejected: this is a safety net, and the failure mode of a silent
## out-of-range write is a net that never fires, which reads exactly like a net that is switched off.
func set_interrupt_rules(rules: Dictionary) -> void:
	for key in rules:
		if not interrupt_rules.has(key):
			push_warning("[AUTOGRIND] set_interrupt_rules ignoring unknown key '%s' — typo, or a rule nothing enforces" % key)
			continue
		match key:
			"hp_threshold":
				interrupt_rules[key] = clampf(float(rules[key]), 0.0, 100.0)
			"max_battles":
				## floor of 1, not 0: `battles_completed >= 0` is true before the first battle, so a
				## zero here stops the grind instantly and looks like the start button doing nothing.
				interrupt_rules[key] = maxi(int(rules[key]), 1)
			"corruption_limit":
				interrupt_rules[key] = maxf(float(rules[key]), 0.0)
			_:
				interrupt_rules[key] = rules[key]


func enable_permadeath_staking(enabled: bool) -> void:
	"""Enable/disable permadeath staking"""
	permadeath_staking_enabled = enabled
	efficiency_growth_rate = STAKING_EFFICIENCY_GROWTH if enabled else BASE_EFFICIENCY_GROWTH
	## Was "%.1fx rewards" reading permadeath_multiplier — announcing 3.0x that nothing applies.
	print("[AUTOGRIND] Permadeath staking: %s (growth rate: %.2f, +%d%% growth)" % [
		"ENABLED" if enabled else "disabled",
		efficiency_growth_rate,
		staking_growth_bonus_percent() if enabled else 0
	])


## Region crack system
func set_current_region(region_id: String) -> void:
	"""Set the current region for crack tracking"""
	if current_region_id != region_id:
		current_region_id = region_id
		consecutive_wins = 0  # Reset on region change

		if not region_crack_levels.has(region_id):
			region_crack_levels[region_id] = 0


func _check_region_crack() -> void:
	"""Check if region should crack (player has mastered it)"""
	if current_region_id.is_empty():
		return

	if consecutive_wins >= wins_to_crack_region:
		# Region cracked! Increase crack level
		var old_level = region_crack_levels.get(current_region_id, 0)
		region_crack_levels[current_region_id] = old_level + 1
		consecutive_wins = 0  # Reset for next crack level

		var new_level = region_crack_levels[current_region_id]
		region_cracked.emit(current_region_id, new_level)

		print("[color=red]═══ REGION CRACKED ═══[/color]")
		print("The game has detected you've mastered this area!")
		print("Crack Level: %d" % new_level)
		print("Monsters will adapt - rewards decreased %.0f%%" % (new_level * reward_penalty_per_crack * 100))
		print("[color=yellow]Move to a new area or devise new strategies![/color]")

		# Apply meta-adaptation
		if adaptation_on_crack:
			_apply_meta_adaptation(new_level)


func _apply_meta_adaptation(crack_level: int) -> void:
	"""Apply meta-adaptation when region is cracked"""
	# Increase monster adaptation significantly (+30% stats per crack level)
	_add_monster_adaptation(crack_level * 0.3)

	# Monsters gain new behaviors
	print("[color=purple]Monsters are adapting...[/color]")
	if crack_level >= 1:
		print("  - Enemies now counter your common strategies")
	if crack_level >= 2:
		print("  - Enemies prioritize interrupting your autobattle logic")
	if crack_level >= 3:
		print("  - Enemies exploit weaknesses in your script")
		# Could trigger corruption increase
		_add_meta_corruption(0.5)


func _get_region_crack_penalty() -> float:
	"""Get reward penalty based on region crack level"""
	if current_region_id.is_empty():
		return 0.0

	var crack_level = region_crack_levels.get(current_region_id, 0)
	return min(crack_level * reward_penalty_per_crack, 0.75)  # Max 75% penalty


func get_current_world_index() -> int:
	"""Get the WORLD_REGIONS index for the current region."""
	## The console sets a DISPLAY name ("Suburban Overworld"); matching it raw fell through to W1, so W2 "advanced" into W2.
	var region: String = current_region_id.to_lower().replace(" ", "_")
	for i in range(WORLD_REGIONS.size()):
		if WORLD_REGIONS[i]["region"] == region:
			return i
	return 0


func get_next_region() -> Dictionary:
	"""Get the next region in world progression order. Returns empty if at end or locked."""
	var current_idx = get_current_world_index()
	var next_idx = current_idx + 1
	if next_idx >= WORLD_REGIONS.size():
		return {}  # Already at final world
	var next = WORLD_REGIONS[next_idx]
	# Use runtime lookup — GameState as a global identifier doesn't
	# resolve in preload() parse contexts used by the test suite, so
	# we keep this runtime-scoped.
	if not has_node("/root/GameState"):
		push_warning("[AUTOGRIND] GameState not available — cannot verify world unlock")
		return {}
	var gs = get_node("/root/GameState")
	if not gs.is_world_unlocked(next["world"]):
		return {}  # World not unlocked yet
	return next


func advance_to_next_region() -> Dictionary:
	"""Advance to the next region if available. Returns the new region info or empty."""
	var next = get_next_region()
	if next.is_empty():
		return {}
	var old_region = current_region_id
	set_current_region(next["region"])
	region_advanced.emit(old_region, next["region"], next["world"])
	print("[AUTOGRIND] Advanced from %s to %s (World %d)" % [old_region, next["region"], next["world"]])
	return next


## ═══════════════════════════════════════════════════════════════════════
## AUTOGRIND PROFILE MANAGEMENT
## ═══════════════════════════════════════════════════════════════════════

func _ensure_autogrind_profiles() -> void:
	"""Ensure autogrind profiles are initialized"""
	if autogrind_profiles.is_empty() or not autogrind_profiles.has("profiles"):
		autogrind_profiles = _create_default_autogrind_profiles()


func _create_default_autogrind_profiles() -> Dictionary:
	"""Create default autogrind profile set"""
	var profile_list = []

	for i in range(DEFAULT_AUTOGRIND_TEMPLATES.size()):
		profile_list.append({"name": DEFAULT_AUTOGRIND_TEMPLATES[i], "rules": shipped_autogrind_rules_for(i)})

	return {"profiles": profile_list, "active": 0}


## Restore the shipped profile set. _create_default_autogrind_profiles is otherwise reachable ONLY on first run, so a clobbered profiles.json is permanent (2026-08-06: slot 0 became `always -> stop_grinding`, which halts every profile because slots 1-2 defer to it).
func reset_autogrind_profiles_to_defaults() -> Dictionary:
	var before_count: int = int((autogrind_profiles.get("profiles", []) as Array).size())
	var before_active: int = int(autogrind_profiles.get("active", 0))
	autogrind_profiles = _create_default_autogrind_profiles()
	_save_autogrind_profiles()
	var after: Array = autogrind_profiles.get("profiles", [])
	return {
		"profiles_before": before_count,
		"profiles_after": after.size(),
		"active_before": before_active,
		"active_after": int(autogrind_profiles.get("active", 0)),
		"rules_in_first": int(((after[0] as Dictionary).get("rules", []) as Array).size()) if after.size() > 0 else 0
	}


## A rule action may target every CURRENT party member. A shipped default has no other way to reach
## one: _party_character_ids derives ids from each member's name.
const ALL_PARTY: String = "*"


func _create_default_autogrind_rules() -> Array:
	"""Create a sensible default autogrind ruleset"""
	return [
		# If party HP is critically low, switch everyone to defensive profiles
		{
			"conditions": [{"type": "party_hp_avg", "op": "<", "value": 30}],
			"actions": [
				{"type": "switch_profile", "character_id": ALL_PARTY, "profile_index": 1}
			],
			"enabled": true
		},
		# If only 2 members alive, stop grinding
		{
			"conditions": [{"type": "alive_count", "op": "<=", "value": 2}],
			"actions": [{"type": "stop_grinding"}],
			"enabled": true
		},
		# Default: use standard profiles
		{
			"conditions": [{"type": "always"}],
			"actions": [
				{"type": "switch_profile", "character_id": ALL_PARTY, "profile_index": 0}
			],
			"enabled": true
		}
	]


func _create_empty_autogrind_rules() -> Array:
	"""Create minimal empty autogrind ruleset"""
	return [
		{
			"conditions": [{"type": "always"}],
			"actions": [{"type": "switch_profile", "character_id": ALL_PARTY, "profile_index": 0}],
			"enabled": true
		}
	]


## Slots 1-2 shipped the SAME one-rule placeholder a brand-new blank profile gets, so "Safe Grind" carried NO stop rule while "Standard Grind" stops at alive_count <= 2 -- the profile named for caution was the least cautious shipped, and byte-identical to "Aggressive Grind".
func shipped_autogrind_rules_for(slot: int) -> Array:
	match slot:
		1:
			return _create_safe_autogrind_rules()
		2:
			return _create_aggressive_autogrind_rules()
		_:
			return _create_default_autogrind_rules()


## Safer than _create_default_autogrind_rules' set by the INJURY stop, the heal, the MP restore and the Defensive preset -- NOT by a tighter party-size stop, which would only refuse small parties; first-match-wins, so the stops sit above the care and the fallback sits last.
func _create_safe_autogrind_rules() -> Array:
	return [
		## A permanent injury is the one cost a grind cannot undo, so the cautious profile hard-stops on it.
		{
			"conditions": [{"type": "member_injured"}],
			"actions": [{"type": "stop_grinding"}],
			"enabled": true
		},
		## MATCHES Standard deliberately: alive_count is ABSOLUTE, so a higher stop refuses a party Standard would grind -- and W1 unlocks the starters one at a time, so a 3-member party is normal.
		{
			"conditions": [{"type": "alive_count", "op": "<=", "value": 2}],
			"actions": [{"type": "stop_grinding"}],
			"enabled": true
		},
		## Standard heals on the AVERAGE at 30; this watches the WEAKEST member at 50.
		{
			"conditions": [{"type": "party_hp_min", "op": "<", "value": 50}],
			"actions": [{"type": "heal_party"}],
			"enabled": true
		},
		{
			"conditions": [{"type": "party_mp_avg", "op": "<", "value": 30}],
			"actions": [{"type": "restore_mp"}],
			"enabled": true
		},
		## Autobattle profile 1 is the job's Defensive preset (AutobattleSystem._create_default_profiles).
		{
			"conditions": [{"type": "always"}],
			"actions": [{"type": "switch_profile", "character_id": ALL_PARTY, "profile_index": 1}],
			"enabled": true
		}
	]


## The mirror of the safe set: it keeps going where Standard would stop, and only the last-resort stop remains.
func _create_aggressive_autogrind_rules() -> Array:
	return [
		## Standard stops with 2 alive; this runs on until one member is left standing.
		{
			"conditions": [{"type": "alive_count", "op": "<=", "value": 1}],
			"actions": [{"type": "stop_grinding"}],
			"enabled": true
		},
		{
			"conditions": [{"type": "party_hp_min", "op": "<", "value": 25}],
			"actions": [{"type": "heal_party"}],
			"enabled": true
		},
		## Autobattle profile 2 is the job's Aggressive preset (AutobattleSystem._create_default_profiles).
		{
			"conditions": [{"type": "always"}],
			"actions": [{"type": "switch_profile", "character_id": ALL_PARTY, "profile_index": 2}],
			"enabled": true
		}
	]


func get_autogrind_rules() -> Array:
	"""Get active autogrind rules"""
	_ensure_autogrind_profiles()
	var data = autogrind_profiles
	var active_idx = data.get("active", 0)
	var profiles = data.get("profiles", [])
	if active_idx < profiles.size():
		return profiles[active_idx].get("rules", [])
	return _create_empty_autogrind_rules()


func set_autogrind_rules(rules: Array) -> bool:
	"""Set active autogrind rules. Returns true on apply, false on rejection.
	Validates via validate_rule and refuses invalid input (push_warning + no mutation).
	The choke point for every rule-write path — clipboard import (ScriptShareManager
	pre-validates too, harmless double-check), grid editor UI, template installer,
	LLM Rule Composer. Callers that instantiate a UI overlay MUST check the return
	so the user sees the rejection rather than a phantom "installed" success."""
	var errors: Array = []
	for i in range(rules.size()):
		if typeof(rules[i]) != TYPE_DICTIONARY:
			errors.append("rule %d: not a dictionary" % i)
			continue
		for e in validate_rule(rules[i]):
			errors.append("rule %d: %s" % [i, str(e)])
	if not errors.is_empty():
		push_warning("[AUTOGRIND] set_autogrind_rules REJECTED — %d invalid rule(s), no mutation: %s" % [errors.size(), str(errors)])
		return false
	## Counts key on rule INDEX and editing renumbers them — insert a rule at the top and every
	## stored count silently describes a different rule. A stale count reads as evidence.
	reset_rule_fire_counts()
	_ensure_autogrind_profiles()
	var active_idx = autogrind_profiles.get("active", 0)
	var profiles = autogrind_profiles.get("profiles", [])
	if active_idx < profiles.size():
		profiles[active_idx]["rules"] = rules
	_save_autogrind_profiles()
	autogrind_rules_changed.emit()
	return true


func get_autogrind_profiles() -> Array:
	"""Get all autogrind profiles"""
	_ensure_autogrind_profiles()
	return autogrind_profiles.get("profiles", [])


func get_active_autogrind_profile_index() -> int:
	"""Get index of active autogrind profile"""
	_ensure_autogrind_profiles()
	return autogrind_profiles.get("active", 0)


func get_active_autogrind_profile_name() -> String:
	"""Get name of active autogrind profile"""
	_ensure_autogrind_profiles()
	var active_idx = autogrind_profiles.get("active", 0)
	var profiles = autogrind_profiles.get("profiles", [])
	if active_idx < profiles.size():
		return profiles[active_idx].get("name", "Default")
	return "Default"


## Cadence #15: bool return (was void) so grid-editor stale-idx bookmarks fail loud instead of silent no-op. Pre-cadence callers that ignore the return still work — GDScript treats it as backward-compatible.
func set_active_autogrind_profile(index: int) -> bool:
	_ensure_autogrind_profiles()
	var profiles = autogrind_profiles.get("profiles", [])
	if index < 0 or index >= profiles.size():
		push_warning("[AUTOGRIND] set_active_autogrind_profile: idx %d out of range [0..%d) — no-op (stale bookmark? off-by-one after delete?)" % [index, profiles.size()])
		return false
	autogrind_profiles["active"] = index
	_save_autogrind_profiles()
	autogrind_rules_changed.emit()
	return true



## Every profile-name writer goes through this (create, rename, an installed composition), so a name can never be
## longer than the rename keyboard allows: an LLM-composed title used to become the profile name uncapped and run off
## the editor's profile pill. Over the cap it is cut with "…" INSIDE the cap. Names already in a save are not touched.
static func cap_profile_name(n: String) -> String:
	if n.length() <= PROFILE_NAME_MAX:
		return n
	return n.substr(0, PROFILE_NAME_MAX - 1).strip_edges() + "…"


func create_new_autogrind_profile(name: String = "") -> int:
	"""Create a new autogrind profile, returns index or -1 if at max"""
	_ensure_autogrind_profiles()
	var profiles = autogrind_profiles.get("profiles", [])

	if profiles.size() >= MAX_AUTOGRIND_PROFILES:
		push_warning("[AUTOGRIND] create_new_autogrind_profile: profile cap reached (%d/%d) — delete a profile first" % [profiles.size(), MAX_AUTOGRIND_PROFILES])
		return -1

	if name.is_empty():
		name = "Custom %d" % (profiles.size() + 1)

	profiles.append({
		"name": cap_profile_name(name),
		"rules": _create_empty_autogrind_rules()
	})

	_save_autogrind_profiles()
	return profiles.size() - 1


func rename_autogrind_profile(index: int, new_name: String) -> bool:
	"""Rename an autogrind profile"""
	_ensure_autogrind_profiles()
	var profiles = autogrind_profiles.get("profiles", [])

	if index < 0 or index >= profiles.size():
		push_warning("[AUTOGRIND] rename_autogrind_profile: idx %d out of range [0..%d) — no-op" % [index, profiles.size()])
		return false
	if new_name.is_empty():
		push_warning("[AUTOGRIND] rename_autogrind_profile: empty name refused for idx %d — no-op" % index)
		return false

	profiles[index]["name"] = cap_profile_name(new_name)
	_save_autogrind_profiles()
	return true


func delete_autogrind_profile(index: int) -> bool:
	"""Delete an autogrind profile (cannot delete last one)"""
	_ensure_autogrind_profiles()
	var profiles = autogrind_profiles.get("profiles", [])

	if profiles.size() <= 1:
		push_warning("[AUTOGRIND] delete_autogrind_profile: only 1 profile remains — refusing to delete the last one (idx %d)" % index)
		return false
	if index < 0 or index >= profiles.size():
		push_warning("[AUTOGRIND] delete_autogrind_profile: idx %d out of range [0..%d) — no-op" % [index, profiles.size()])
		return false

	profiles.remove_at(index)

	var active = autogrind_profiles.get("active", 0)
	if active >= profiles.size():
		autogrind_profiles["active"] = profiles.size() - 1
	elif active > index:
		autogrind_profiles["active"] = active - 1

	_save_autogrind_profiles()
	return true


## ═══════════════════════════════════════════════════════════════════════
## AUTOGRIND RULE EVALUATION
## ═══════════════════════════════════════════════════════════════════════

## Session-scoped observed usage: rule_index -> times it won, plus the evaluations that produced
## them. Never persisted — the question is "did this fire in the grind I just ran".
var _rule_fire_counts: Dictionary = {}
var _rule_eval_count: int = 0
## Rule actions that ran and changed nothing, reason -> times. The reason went only to print(), so a fired rule read as working.
var _rule_action_noops: Dictionary = {}


func get_rule_fire_counts() -> Dictionary:
	return _rule_fire_counts.duplicate()


func get_rule_action_noops() -> Dictionary:
	return _rule_action_noops.duplicate()


## Autobattle's character ids for everyone the player brought, KO'd included: AutobattleSystem._get_character_id's form.
func _party_character_ids() -> Array:
	var ids: Array = []
	for m in _party_bag(null):
		if m is Combatant:
			ids.append(m.combatant_name.to_lower().replace(" ", "_"))
	return ids


func _note_rule_noop(reason: String) -> void:
	_rule_action_noops[reason] = int(_rule_action_noops.get(reason, 0)) + 1


## Evaluations since the counts were last reset — the denominator for a zero.
func get_rule_eval_count() -> int:
	return _rule_eval_count


func reset_rule_fire_counts() -> void:
	_rule_fire_counts.clear()
	_rule_eval_count = 0


## Which rule row last matched, 0-based; -1 when none did. A rule-triggered stop said only "Autogrind rule triggered stop" -- true, and it named neither the row nor anything the player could open.
var last_fired_rule_index: int = -1


func evaluate_autogrind_rules(party: Array) -> Dictionary:
	"""Evaluate autogrind rules against current party state.
	Returns the first matching rule's action set, or empty dict if none match."""
	var rules = get_autogrind_rules()
	## Observed usage. The console predicts what rules WOULD do and nothing said what they DID —
	## which is how a stop_grinding rule stayed inert without anyone noticing. The evaluation count
	## is the denominator: 0 fires across 0 evaluations means "not measured", not "dead".
	_rule_eval_count += 1

	for i in range(rules.size()):
		var rule: Dictionary = rules[i]
		if not rule.get("enabled", true):
			continue

		if _evaluate_party_rule(party, rule):
			_rule_fire_counts[i] = int(_rule_fire_counts.get(i, 0)) + 1
			last_fired_rule_index = i
			return rule

	last_fired_rule_index = -1
	return {}


## A stop the grind would take between battles, asked mid-battle so a watched fight retreats before it wipes (struktured 2026-11-01).
## A retreat ends the grind, so it records its rule for the Summary's advice; "" leaves the last pre-battle check's key alone.
func safety_retreat_reason(party: Array) -> String:
	var threshold := float(interrupt_rules.get("hp_threshold", 0))
	if threshold > 0.0:
		for m in party:
			if m is Combatant and m.is_alive and m.get_hp_percentage() < threshold:
				return _record_stop_rule("hp_threshold", "Safety stop: retreated at %s %d%% HP" % [m.combatant_name, int(m.get_hp_percentage())])
	var rules: Array = get_autogrind_rules()
	for i in rules.size():
		var rule: Dictionary = rules[i]
		if not rule.get("enabled", true):
			continue
		var stops := false
		for a in rule.get("actions", []):
			if a is Dictionary and str((a as Dictionary).get("type", "")) == "stop_grinding":
				stops = true
		if stops and _evaluate_party_rule(party, rule):
			return _record_stop_rule("player_rule", "Safety stop: retreated — your rule #%d fired" % (i + 1))
	return ""


func _evaluate_party_rule(party: Array, rule: Dictionary) -> bool:
	"""Evaluate a party-level rule (AND chain of conditions)"""
	var conditions = rule.get("conditions", [])
	if conditions.size() == 0:
		return true

	for condition in conditions:
		if not _evaluate_party_condition(party, condition):
			return false

	return true


## Resolve a rule's "member" key to a live party member. Matches job id first — struktured
## phrases rules as "if cleric is dead" — then falls back to the character name.
func _resolve_member(party: Array, member_key: String):
	if member_key == "":
		return null
	var want := member_key.to_lower()
	for m in party:
		if not (m is Combatant):
			continue
		if m.job != null and "id" in m.job and str(m.job.id).to_lower() == want:
			return m
	for m in party:
		if not (m is Combatant):
			continue
		## `name` is the NODE name on a Combatant (@Node@28); the character name is
		## `combatant_name`. Comparing Node.name made this fallback DEAD from the day it shipped.
		if str(m.combatant_name).to_lower() == want:
			return m
	return null


## A living party member holding a healing ability they can currently afford. Reads `type` with
## `category` as fallback and `power` with `damage_multiplier` — both fields are authored one way
## and read the other elsewhere in this engine; HeadlessBattleResolver documents the same trap.
## Silence, stun, sleep and cannot_act stay on after the fight that applied them. Battle refuses the cast; so must both between-battle casters.
func _between_battle_cast_blocked(caster, ability_id: String) -> String:
	if not caster.has_method("has_status"):
		return ""
	if caster.has_status("silence"):
		return "%s is silenced — %s won't come out" % [caster.combatant_name, AbilityIcons.name_of(ability_id)]
	if caster.has_status("stun"):
		return "%s is stunned and cannot act" % caster.combatant_name
	if caster.has_status("sleep"):
		return "%s is asleep" % caster.combatant_name
	if caster.has_status("cannot_act"):
		return "%s cannot act" % caster.combatant_name
	return ""


func _find_restorative_caster(party: Array) -> Dictionary:
	var js = _get_autoload_node("JobSystem")
	if js == null or not js.has_method("get_ability"):
		return {}
	for m in party:
		if not (m is Combatant) or not m.is_alive:
			continue
		for ability_id in m.learned_abilities:
			var ability: Dictionary = js.get_ability(ability_id)
			if str(ability.get("type", ability.get("category", ""))) != "healing":
				continue
			## regenerate is type "healing" but authors a regen EFFECT and no heal_amount —
			## picking it would "heal" for 1 and burn the MP.
			if int(ability.get("heal_amount", 0)) <= 0:
				continue
			var cost := int(ability.get("mp_cost", 0))
			if m.current_mp < cost:
				continue
			## heal_party casts through here, not _member_ability_apply, so a silenced Cleric kept healing between fights.
			if _between_battle_cast_blocked(m, ability_id) != "":
				continue
			return {
				"caster": m,
				"ability_id": ability_id,
				"mp_cost": cost,
				"heal_amount": int(ability.get("heal_amount", 0))
			}
	return {}


## Target words that mean "the ally who most needs it" rather than naming a member. Anything else
## is a member key and still fails LOUDLY, so a typo'd member name is not silently swallowed.
const GENERIC_ALLY_TARGETS := ["lowest_hp_ally", "lowest_hp", "ally", "all", "all_allies", "party", "any"]


## Whether member_ability can actually execute an ability between fights, and BY HOW MUCH.
## Between battles this system applies an authored heal_amount / mp_amount and refuses everything
## else BY NAME at runtime with a printed skip line, so a consumer has to know before it OFFERS one.
##
## ⛔ THE OWNER OF A RULE THAT HAD THREE COPIES, and each of us found a different one. The executor
## enforced it inline; AutogrindUI carried a private `_can_apply_between_battles` (2026-09-09, after
## the editor seeded a Fighter's power_strike into a rule that could never fire); and because that
## copy was PRIVATE, src/llm could not reach it and the grind prompt re-derived the rule, listing
## each member's WHOLE kit. @cowir-ai measured the cost on live llama3 2026-09-17: 40 of 53
## member_ability actions named a real ability this refuses — power_strike 20, battle_hymn 19.
##
## Returns the AMOUNTS as well as the verdict so the executor reads the keys ONCE. A predicate that
## answers "can it" while its caller separately re-reads "how much" is still two expressions of one
## fact, which is the shape this function exists to remove.
func between_battle_effect_of(ability_id: String) -> Dictionary:
	var none: Dictionary = {"ok": false, "heal": 0, "mp": 0}
	if ability_id == "":
		return none
	var js = _get_autoload_node("JobSystem")
	if js == null or not js.has_method("get_ability"):
		return none
	var a: Dictionary = js.get_ability(ability_id)
	if a.is_empty():
		return none
	var heal: int = int(a.get("heal_amount", 0))
	var mp: int = int(a.get("mp_amount", 0))
	return {"ok": heal > 0 or mp > 0, "heal": heal, "mp": mp}


## Verdict-only convenience. @cowir-ai's name is kept deliberately: RuleComposer already calls it in
## four places, and collapsing two owners should not also move another lane's call sites.
func ability_works_between_battles(ability_id: String) -> bool:
	return bool(between_battle_effect_of(ability_id).get("ok", false))


## Apply one ability from one named party member, between battles. Reads the AUTHORED amount
## (heal_amount / mp_amount) — reading `power` is the field-mismatch class this engine has now hit
## three times. Returns a reason rather than failing silently: a rule that never fires is the
## hardest kind to debug from the console.
func _member_ability_apply(caster, ability_id: String, target_key: String) -> Dictionary:
	if caster == null:
		return {"ok": false, "reason": "caster not in party"}
	if not caster.is_alive:
		return {"ok": false, "reason": "%s is down" % caster.combatant_name}
	if ability_id == "":
		return {"ok": false, "reason": "no ability named"}
	var js = _get_autoload_node("JobSystem")
	if js == null or not js.has_method("get_ability"):
		return {"ok": false, "reason": "JobSystem unavailable"}
	var ability: Dictionary = js.get_ability(ability_id)
	if ability.is_empty():
		return {"ok": false, "reason": "unknown ability '%s'" % ability_id}
	## knows_ability is struktured's provenance-blind predicate (kit / secondary / learned /
	## purchased / level / free_move). Guarded rather than assumed so a Combatant stub in a test
	## does not abort the whole action.
	if caster.has_method("knows_ability") and not caster.knows_ability(ability_id):
		return {"ok": false, "reason": "%s does not know %s" % [caster.combatant_name, AbilityIcons.name_of(ability_id)]}
	var blocked: String = _between_battle_cast_blocked(caster, ability_id)
	if blocked != "":
		return {"ok": false, "reason": blocked}
	var cost := int(ability.get("mp_cost", 0))
	if caster.current_mp < cost:
		return {"ok": false, "reason": "%s lacks MP for %s" % [caster.combatant_name, AbilityIcons.name_of(ability_id)]}

	## Default target: the ally who most needs it. A `target` naming a MEMBER wins; a target using
	## the generic ally vocabulary means the default, because that is what the grammar promises —
	## "defaults to the lowest-HP living ally" reads as a value, and DialoguePrompts carries the
	## autobattle target words (lowest_hp_ally, self, all_allies) in the same file, so a composer
	## emitting one produced a rule that validated clean and silently did nothing.
	var want := target_key.to_lower()
	var target = _lowest_hp_ally() if target_key == "" or want in GENERIC_ALLY_TARGETS \
		else _resolve_member(grind_party, target_key)
	if target == null:
		if target_key != "" and not want in GENERIC_ALLY_TARGETS:
			return {"ok": false, "reason": "target '%s' names no party member" % target_key}
		return {"ok": false, "reason": "no living ally to target"}

	## Through the owner, not a second read of the same two keys. Both halves came from one call:
	## the landed version asked `ability_works_between_battles` and then re-read heal_amount /
	## mp_amount immediately after, which leaves the duplication this function was written to delete.
	var effect: Dictionary = between_battle_effect_of(ability_id)
	var heal := int(effect.get("heal", 0))
	var mp_amt := int(effect.get("mp", 0))
	if not bool(effect.get("ok", false)):
		return {"ok": false, "reason": "%s has no between-battle effect this system models" % AbilityIcons.name_of(ability_id)}

	caster.current_mp -= cost
	if heal > 0:
		target.heal(heal)
	if mp_amt > 0:
		target.restore_mp(mp_amt)
	return {"ok": true, "caster": caster.combatant_name, "target": target.combatant_name}


func _lowest_hp_ally():
	var best = null
	for m in grind_party:
		if m is Combatant and m.is_alive:
			if best == null or m.current_hp < best.current_hp:
				best = m
	return best


## HeadlessBattleResolver sets termination_reason="stalemate" when a battle exhausts MAX_ROUNDS,
## and cadence #19 added it precisely so a caller could tell "timed out" from "died fairly". NOTHING
## READ IT — 3 writes in the resolver, 0 consumers anywhere. So a party in the middle band ground
## forever, losing every battle, behind a push_warning nobody sees.
## Reachable because my .242 healing fix turned enemy healing on: measured on new_age_retro_hippie,
## a party at atk 150 stalemates at 50 rounds with 6 heals, while atk 60 loses fairly and atk 300
## wins in 2. A stalemate is a property of the MATCHUP, not a dice roll, so repeating it only burns
## real time to reach the same answer — stop on the first one and say why.
func on_battle_stalemate() -> void:
	if not is_grinding:
		return
	stop_autogrind("Battle timed out — this encounter cannot be resolved (the enemy out-heals your party). Try a different region, or a stronger party.")


## Coarse/fine split shared by every member_* type, mirroring member_dead: with a "member" the
## predicate is asked of that character, without one it is asked of ANY. Both shapes must work —
## the picker and the LLM composer build a rule from the type table alone, with no member.
func _member_predicate(party: Array, condition: Dictionary, pred: Callable) -> bool:
	var who := str(condition.get("member", ""))
	if who != "":
		var target = _resolve_member(party, who)
		return target != null and pred.call(target)
	for m in party:
		if m is Combatant and pred.call(m):
			return true
	return false


func _evaluate_party_condition(party: Array, condition: Dictionary) -> bool:
	"""Evaluate a single party-level condition"""
	var cond_type = condition.get("type", "always")
	var op = condition.get("op", "==")
	var value = condition.get("value", 0)

	match cond_type:
		"party_hp_avg":
			var avg = _get_party_hp_avg(party)
			return _compare_op(avg, op, value)

		"party_mp_avg":
			var avg = _get_party_mp_avg(party)
			return _compare_op(avg, op, value)

		"party_hp_min":
			var min_hp = _get_party_hp_min(party)
			return _compare_op(min_hp, op, value)

		"alive_count":
			var count = _get_alive_count(party)
			return _compare_op(count, op, value)

		"fallen_count":
			return _compare_op(_get_fallen_count(party), op, value)

		"battles_done":
			return _compare_op(battles_completed, op, value)

		"corruption":
			return _compare_op(meta_corruption_level, op, value)

		"efficiency":
			return _compare_op(efficiency_multiplier, op, value)

		"member_dead":
			## Optional "member" narrows this to one character; absent keeps the original
			## any-member semantics so every existing rule means what it did before.
			var who = str(condition.get("member", ""))
			if who != "":
				var target = _resolve_member(party, who)
				return target != null and not target.is_alive
			var total = 0
			var alive = _get_alive_count(party)
			for m in party:
				if m is Combatant:
					total += 1
			return total > alive  # True if any member is dead

		"member_hp":
			## A KO'd member reads 0% and is not "low": the row would shadow member_dead below it, and heal_party skips the dead.
			return _member_predicate(party, condition, func(c): return c.is_alive and _compare_op(c.get_hp_percentage(), op, value))

		"member_mp":
			return _member_predicate(party, condition, func(c): return c.is_alive and _compare_op(c.get_mp_percentage(), op, value))

		"member_status":
			var want_status := Combatant.resolve_status_alias(str(condition.get("value", "")))
			## Statuses clear at the NEXT battle's start, so a corpse still wears its poison between fights; the dead are member_dead.
			return _member_predicate(party, condition, func(c): return c.is_alive and c.has_status_named(want_status))

		"member_injured":
			return check_new_injuries() > 0  # True if any new injury this session

		"win_streak":
			return _compare_op(consecutive_wins, op, value)

		"time_elapsed":
			var elapsed_min = 0.0
			if is_grinding and _grind_stats["start_time"] > 0.0:
				elapsed_min = (Time.get_unix_time_from_system() - _grind_stats["start_time"]) / 60.0
			return _compare_op(elapsed_min, op, value)

		"inventory_items":
			return _compare_op(_get_party_unique_item_count(party), op, value)

		"ability_learned":
			return _ability_learned_this_session

		"reached_level":
			return _compare_op(_get_party_max_job_level(party), op, value)

		"rare_item_found":
			return _rare_drop_this_session

		"always":
			return true

	return false


func _compare_op(a: float, op: String, b: float) -> bool:
	"""Compare two values with string operator"""
	match op:
		"<": return a < b
		"<=": return a <= b
		"==": return a == b
		">=": return a >= b
		">": return a > b
		"!=": return a != b
	return false


func _get_party_hp_avg(party: Array) -> float:
	"""Get average HP percentage of alive party members"""
	var total = 0.0
	var count = 0
	for member in party:
		if member is Combatant and member.is_alive:
			total += member.get_hp_percentage()
			count += 1
	return total / max(count, 1)


func _get_party_mp_avg(party: Array) -> float:
	"""Get average MP percentage of alive party members"""
	var total = 0.0
	var count = 0
	for member in party:
		if member is Combatant and member.is_alive:
			total += member.get_mp_percentage()
			count += 1
	return total / max(count, 1)


func _get_party_hp_min(party: Array) -> float:
	"""Get lowest HP percentage in party"""
	var min_hp = 100.0
	for member in party:
		if member is Combatant and member.is_alive:
			min_hp = min(min_hp, member.get_hp_percentage())
	return min_hp


func _get_alive_count(party: Array) -> int:
	"""Get number of alive party members"""
	var count = 0
	for member in party:
		if member is Combatant and member.is_alive:
			count += 1
	return count


func _get_fallen_count(party: Array) -> int:
	var fallen := 0
	for member in party:
		if member is Combatant and not member.is_alive:
			fallen += 1
	return fallen


func _get_party_unique_item_count(party: Array) -> int:
	var seen: Dictionary = {}
	for member in party:
		if member is Combatant:
			for item_id in member.inventory:
				seen[item_id] = true
	return seen.size()


func _get_party_max_job_level(party: Array) -> int:
	var top: int = 0
	for member in party:
		if member is Combatant and member.job_level > top:
			top = member.job_level
	return top


func _wire_smart_interrupt_signals(party: Array) -> void:
	_ability_learned_this_session = false
	_rare_drop_this_session = false
	_ability_learned_conns.clear()
	for member in party:
		if member is Combatant and member.has_signal("ability_learned"):
			var cb: Callable = Callable(self, "_on_smart_interrupt_ability_learned")
			member.ability_learned.connect(cb)
			_ability_learned_conns.append({"combatant": member, "callable": cb})
	var bm: Node = _get_autoload_node("BattleManager")
	if bm != null and bm.has_signal("rare_drop_found"):
		_rare_drop_conn = Callable(self, "_on_smart_interrupt_rare_drop")
		bm.rare_drop_found.connect(_rare_drop_conn)


func _unwire_smart_interrupt_signals() -> void:
	for entry in _ability_learned_conns:
		var member = entry.get("combatant")
		var cb: Callable = entry.get("callable")
		if member != null and is_instance_valid(member) and member.ability_learned.is_connected(cb):
			member.ability_learned.disconnect(cb)
	_ability_learned_conns.clear()
	var bm: Node = _get_autoload_node("BattleManager")
	if bm != null and _rare_drop_conn.is_valid() and bm.rare_drop_found.is_connected(_rare_drop_conn):
		bm.rare_drop_found.disconnect(_rare_drop_conn)


func _on_smart_interrupt_ability_learned(_ability_id: String) -> void:
	_ability_learned_this_session = true


func _on_smart_interrupt_rare_drop(_item_id: String, _base_chance: float) -> void:
	_rare_drop_this_session = true


## Public seam for battle paths that bypass BattleManager's rare_drop_found signal (headless).
func notify_rare_drop(item_id: String, base_chance: float) -> void:
	_on_smart_interrupt_rare_drop(item_id, base_chance)


## Controller bridge — set true when the controller actually ENTERS PAUSED (deferred pause included), false on resume.
func set_automation_paused(paused: bool) -> void:
	_automation_paused = paused


## "Was THIS battle automated?" — the quest manual_only credit gate (kill_n hook) predicate.
## True only while the controller actively chains. A paused grind is NOT automated: manual
## encounters fought during pause credit normally. Headless battles only run while chaining,
## so headless ⇒ automated by construction — refactors must preserve that invariant.
func is_battle_automated() -> bool:
	return is_grinding and not _automation_paused


func _get_autoload_node(name_: String) -> Node:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		return tree.root.get_node_or_null(name_)
	return null


## All meta-corruption INCREASES route here so the threshold-band warning is never skipped.
## (Bands originally fired only on the efficiency path; meta-boss defeat +1.5 and region-crack +0.5 bypassed them.)
func _add_meta_corruption(amount: float) -> void:
	if amount <= 0.0:
		return
	meta_corruption_level += amount
	_maybe_emit_corruption_band()


## All monster-adaptation INCREASES route here so the region-rotation advisory is never skipped.
## (Advisory originally fired only on the efficiency path; region-crack +crack_level*0.3 bypassed it — the
## very moment the "monsters have adapted, consider moving" hint is most apt.)
func _add_monster_adaptation(amount: float) -> void:
	if amount <= 0.0:
		return
	monster_adaptation_level += amount
	_maybe_suggest_region_rotation()


func _maybe_emit_corruption_band() -> void:
	# Fire the signal once per band per session — a bumpy corruption graph shouldn't repeat-spam the same warning.
	var bands := [
		["critical", CORRUPTION_BAND_CRITICAL],
		["danger", CORRUPTION_BAND_DANGER],
		["warning", CORRUPTION_BAND_WARNING],
	]
	for entry in bands:
		var name: String = entry[0]
		var threshold: float = entry[1]
		if meta_corruption_level >= threshold and not _corruption_bands_crossed.get(name, false):
			_corruption_bands_crossed[name] = true
			corruption_threshold_crossed.emit(name, meta_corruption_level)


func _get_save_corruption() -> float:
	var gs: Node = _get_autoload_node("GameState")
	if gs != null and "corruption_level" in gs:
		return float(gs.corruption_level)
	return 0.0


func _maybe_suggest_region_rotation() -> void:
	# Once-per-region-per-session advisory — Suggest moving before the region cracks + the danger multiplier kicks in.
	if current_region_id.is_empty():
		return
	if monster_adaptation_level < ROTATION_SUGGEST_THRESHOLD:
		return
	if _rotation_suggested_regions.get(current_region_id, false):
		return
	_rotation_suggested_regions[current_region_id] = true
	var suggested: Dictionary = get_next_region()
	region_rotation_suggested.emit(current_region_id, suggested, monster_adaptation_level)


## The player sees this on the Summary. Rules have no name field -- the row number is what the rule
## editor shows, so it is the one handle that leads back to the rule that did it.
func stop_rule_reason() -> String:
	if last_fired_rule_index < 0:
		return "Autogrind rule triggered stop"
	return "Your rule #%d stopped the grind" % (last_fired_rule_index + 1)


func apply_autogrind_actions(actions: Array) -> void:
	"""Apply autogrind rule actions (switch profiles, stop grinding, heal party, flee, etc.)"""
	for action in actions:
		var action_type = action.get("type", "")

		match action_type:
			"switch_profile":
				var char_id = action.get("character_id", "")
				var profile_idx = action.get("profile_index", 0)
				## A party id is derived from the member's NAME, so a SHIPPED default cannot name one --
				## which is why the originals said "hero"/"mira" and reached nobody. "*" means everyone here now.
				if char_id == ALL_PARTY:
					var reached: Array = _party_character_ids()
					if reached.is_empty():
						_note_rule_noop("Switch Profile: no party to switch")
					var autobattle_all = get_node_or_null("/root/AutobattleSystem")
					for pid in reached:
						if autobattle_all:
							autobattle_all.set_active_profile(str(pid), profile_idx)
					print("[AUTOGRIND] Switched %d party member(s) to profile %d" % [reached.size(), profile_idx])
				## The shipped defaults named "hero" and "mira", who are in no party. set_active_profile created and SAVED a profile for them.
				elif char_id != "" and not _party_character_ids().has(str(char_id)):
					print("[AUTOGRIND] switch_profile skipped: no party member '%s'" % char_id)
					_note_rule_noop("Switch Profile: no party member \"%s\"" % char_id)
				elif char_id != "":
					var autobattle = get_node_or_null("/root/AutobattleSystem")
					if autobattle:
						autobattle.set_active_profile(char_id, profile_idx)
					print("[AUTOGRIND] Switched %s to profile %d" % [char_id, profile_idx])

			"stop_grinding":
				stop_autogrind(_record_stop_rule("player_rule", stop_rule_reason()))

			"member_ability":
				## struktured 2026-09-06: "if mage is dead, have cleric [use] restorative". The
				## condition half shipped in .239; this is the action half. Between battles, like
				## heal_party — it spends the caster's MP rather than a potion.
				var caster = _resolve_member(grind_party, str(action.get("member", "")))
				var ability_id := str(action.get("ability", ""))
				var info: Dictionary = _member_ability_apply(caster, ability_id, str(action.get("target", "")))
				if info.get("ok", false):
					print("[AUTOGRIND] %s used %s on %s" % [info["caster"], ability_id, info["target"]])
				else:
					print("[AUTOGRIND] member_ability skipped: %s" % str(info.get("reason", "unknown")))
					_note_rule_noop("Member Casts: %s" % str(info.get("reason", "unknown")))

			"heal_party":
				# Use potions from inventory to heal party (no free heals). Cadence #18: distinguish "no eligible member" from "no consumable" so a player debugging why their heal_party rule doesn't seem to fire can tell rule-design-mismatch from empty-inventory.
				var healed_count = 0
				var eligible_count = 0
				for member in grind_party:
					if member is Combatant and member.is_alive and member.current_hp < member.max_hp * 0.8:
						eligible_count += 1
						if prefer_restoratives:
							var cast: Dictionary = _find_restorative_caster(grind_party)
							if not cast.is_empty():
								var caster = cast["caster"]
								caster.current_mp -= int(cast["mp_cost"])
								var amount := maxi(1, int(int(cast["heal_amount"]) * (caster.x10_ratio() + caster.get_buffed_stat("magic", caster.magic) / 20.0)))
								member.heal(amount)
								healed_count += 1
								continue
						## The amounts were HARDCODED at 50 and 200; items.json says 500 and 2000, so a
						## player's heal_party rule granted a TENTH of what the potion in their bag
						## promises. Tick 394 fixed exactly this in HeadlessBattleResolver._resolve_item
						## ("route through ItemSystem.use_item so autogrind item use matches live
						## battle exactly") and this second site was missed. Same ruling, applied here.
						for item_id in heal_items_by_preference(member, _party_bag(member)):
							if _party_bag_count(member, item_id) <= 0:
								continue
							if not _apply_item_to(member, item_id):
								continue
							_track_item_consumed(item_id)
							healed_count += 1
							break
				if healed_count > 0:
					print("[AUTOGRIND] heal_party: used potions on %d members" % healed_count)
				elif eligible_count == 0:
					print("[AUTOGRIND] heal_party: no members needed healing (all ≥80%% HP) — no-op")
				else:
					print("[AUTOGRIND] heal_party: %d members needed healing but no potions in party inventory" % eligible_count)
					_note_rule_noop("Heal Party: no free healer, no potions" if prefer_restoratives else "Heal Party: out of potions")

			"restore_mp":
				# Use ethers from inventory to restore MP (no free restores). Cadence #18: same eligibility/consumable split as heal_party above.
				var restored_count = 0
				var eligible_count = 0
				for member in grind_party:
					if member is Combatant and member.is_alive and member.current_mp < member.max_mp * 0.5:
						eligible_count += 1
						## The amounts were a SECOND COPY of items.json (100/30). They agree today, which is the
						## only reason nothing was wrong — the identical copy on the HP side drifted to a TENTH
						## of the authored heal. Routed through ItemSystem so there is one source, per that ruling.
						for item_id in RESTORE_MP_ITEM_ORDER:
							if _party_bag_count(member, item_id) <= 0:
								continue
							if not _apply_item_to(member, item_id, "restore_mp"):
								continue
							_track_item_consumed(item_id)
							restored_count += 1
							break
				if restored_count > 0:
					print("[AUTOGRIND] restore_mp: used ethers on %d members" % restored_count)
				elif eligible_count == 0:
					print("[AUTOGRIND] restore_mp: no members needed MP (all ≥50%% MP) — no-op")
				else:
					print("[AUTOGRIND] restore_mp: %d members needed MP but no ethers in party inventory" % eligible_count)
					_note_rule_noop("Restore MP: out of ethers")

			"revive_fallen":
				## Opt-in (cowir-main 21886): heal_party's fixed list is struktured's balance call, so revives are their own action.
				var revived := 0
				var fallen := 0
				for member in grind_party:
					if not (member is Combatant) or member.is_alive or not member.can_be_revived():
						continue
					fallen += 1
					for item_id in revive_items_cheapest_first(member):
						if not _apply_item_to(member, item_id, "revive_fallen"):
							continue
						_track_item_consumed(item_id)
						revived += 1
						break
				if revived > 0:
					print("[AUTOGRIND] revive_fallen: revived %d members" % revived)
				elif fallen == 0:
					print("[AUTOGRIND] revive_fallen: nobody is down — no-op")
				else:
					print("[AUTOGRIND] revive_fallen: %d members down but no revive item in party inventory" % fallen)
					_note_rule_noop("Revive Fallen: out of revive items")

			"flee_battle":
				# flee_battle is handled by AutogrindController (_skip_next_battle flag). Reaching this branch means the controller filter was bypassed — a real code-path regression. push_warning surfaces it in the editor warnings panel + CI (cadence #18).
				push_warning("[AUTOGRIND] flee_battle action reached AutogrindSystem.apply_autogrind_actions directly — AutogrindController filter regression; falling back to stop_autogrind so the action is never silently ignored")
				stop_autogrind("Flee triggered by autogrind rule (unexpected controller-filter bypass)")


func _track_item_consumed(item_id: String) -> void:
	"""Track an item consumed during the grind session."""
	# Cadence #21: empty string would create a phantom items_consumed[""] entry that leaks into get_items_consumed_summary — refuse it and warn the caller (typo in the id string, or a caller passing an unset var).
	if item_id.is_empty():
		push_warning("[AUTOGRIND] track_item_consumed called with empty item_id — refusing to create phantom entry (caller bug)")
		return
	# Cadence #21: unknown id → still track (so an id drift is visible in the summary), but push_warning so the drift surfaces in the editor warnings panel + CI. Defensive: only checks if ItemSystem is reachable.
	var item_system: Node = _get_autoload_node("ItemSystem")
	if item_system != null and item_system.has_method("get_item"):
		var rec: Dictionary = item_system.get_item(item_id)
		if rec.is_empty():
			push_warning("[AUTOGRIND] track_item_consumed: id '%s' not in items.json — tracking anyway (typo? data drift? new id?)" % item_id)
	items_consumed[item_id] = items_consumed.get(item_id, 0) + 1
	# Iron Vigil streak breaks if any healing item is used, in or between battles.
	if _is_healing_item(item_id):
		battles_without_heal = 0


const _HEAL_EFFECT_KEYS := ["heal_hp", "heal_mp", "heal_hp_percent", "heal_mp_percent", "revive"]

## The ELIGIBLE set, not a drinking order: heal_items_by_preference picks among these. Widening it (x_potion, elixir...) is still struktured's balance call.
const HEAL_PARTY_ITEM_ORDER := ["hi_potion", "potion"]


## Smallest eligible item that covers the missing HP, then the rest strongest-first; the fixed order drank a 2000-HP Hi-Potion on a 35-HP gap.
func heal_items_by_preference(member, bag: Array) -> Array:
	var its: Node = _get_autoload_node("ItemSystem")
	if its == null or not its.has_method("estimate_item_heal") or member == null or not is_instance_valid(member):
		return HEAL_PARTY_ITEM_ORDER.duplicate()
	var deficit: int = int(member.max_hp) - int(member.current_hp)
	var covers: Array = []
	var short: Array = []
	for item_id in HEAL_PARTY_ITEM_ORDER:
		if int(its.party_item_count(bag, item_id)) <= 0:
			continue
		var heal: int = int(its.estimate_item_heal(item_id, member))
		if heal <= 0:
			continue
		(covers if heal >= deficit else short).append([heal, item_id])
	covers.sort_custom(func(a, b): return a[0] < b[0])
	short.sort_custom(func(a, b): return a[0] > b[0])
	return (covers + short).map(func(pair): return pair[1])


## Every battle-usable revive the party holds, cheapest first, read from items.json's effects so a new revive works unchanged.
func revive_items_cheapest_first(member) -> Array:
	var its: Node = _get_autoload_node("ItemSystem")
	if its == null or not ("items" in its):
		return []
	var found: Array = []
	for item_id in its.items:
		var rec: Dictionary = its.items[item_id]
		var fx: Dictionary = rec.get("effects", {})
		if not bool(fx.get("revive", false)) or bool(rec.get("save_point_only", fx.get("save_point_only", false))):
			continue
		if _party_bag_count(member, str(item_id)) <= 0:
			continue
		found.append([int(rec.get("cost", 0)), str(item_id)])
	found.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	return found.map(func(pair): return pair[1])


## The MP twin of HEAL_PARTY_ITEM_ORDER, and UNCHANGED for the same reason: elixir and megalixir
## restore MP (heal_mp_percent) and have never been eligible here either. Widening is the same
## BALANCE ruling already with struktured for the HP side, not a bug fix. This commit changes only
## where the AMOUNTS come from.
const RESTORE_MP_ITEM_ORDER := ["hi_ether", "ether"]


## HP only, and NOT _HEAL_EFFECT_KEYS. That set includes heal_mp, and an Ether does not keep a party
## alive — reusing it would let a party holding nothing but Ethers pass the depletion gate, which is
## a different wrong answer. `revive` counts: a Phoenix Down is what saves a run.
const _HP_RESTORE_KEYS := ["heal_hp", "heal_hp_percent", "revive"]


## The party's one bag. Drops and the starting kit sit on the leader; a wounded ally still drinks from it.
func _party_bag(member) -> Array:
	var bag: Array = []
	for m in (grind_item_bag if not grind_item_bag.is_empty() else Array(grind_party)):
		if m != null and is_instance_valid(m):
			bag.append(m)
	if member != null and is_instance_valid(member) and not (member in bag):
		bag.append(member)
	return bag


func _party_bag_count(member, item_id: String) -> int:
	var item_system: Node = _get_autoload_node("ItemSystem")
	if item_system != null and item_system.has_method("party_item_count"):
		return int(item_system.party_item_count(_party_bag(member), item_id))
	if member != null and is_instance_valid(member) and member.has_method("get_item_count"):
		return int(member.get_item_count(item_id))
	return 0


## Spends one `item_id` from the shared bag (the drinker's own stock first) and applies its real effects.
## Returns false having consumed nothing when the bag cannot pay, so a caller can try the next item.
## A refused id is the exception: it is taken and then ItemSystem declines, same as before.
func _apply_item_to(member, item_id: String, caller: String = "heal_party") -> bool:
	var item_system: Node = _get_autoload_node("ItemSystem")
	if item_system == null or not item_system.has_method("use_item"):
		## No fallback table, on purpose. A second copy of the heal amounts is what produced the 10x
		## divergence; items.json is the one source. Fail loud rather than silently heal a wrong number.
		push_warning("[AUTOGRIND] %s: ItemSystem unavailable — '%s' NOT consumed, nothing applied" % [caller, item_id])
		return false
	var bag: Array = _party_bag(member)
	if item_system.has_method("take_party_item"):
		if not item_system.take_party_item(member, bag, item_id):
			return false
	elif not member.remove_item(item_id, 1):
		return false
	var targets: Array[Combatant] = [member]
	if not item_system.use_item(member, item_id, targets):
		push_warning("[AUTOGRIND] %s: ItemSystem refused '%s' (unknown id or no effects block) — item was consumed" % [caller, item_id])
		return false
	return true


## Can this item restore HP IN a grind? Effects-driven, so a new restorative in items.json works with
## zero code change — the same contract _is_healing_item states for the Iron Vigil streak.
## ⛔ save_point_only is excluded: a Tent heals 50% and cannot be used mid-grind, so counting it says
## "you can still heal" about an item the player cannot reach. Effect keys alone do not separate them.
func _is_battle_hp_restorative(item_id: String) -> bool:
	var item_system: Node = _get_autoload_node("ItemSystem")
	if item_system == null or not item_system.has_method("get_item"):
		## Bare-instance tests without autoloads. Derived from items.json 2026-09-12 (7 of the 8
		## HP-restoring ids; tent is save_point_only), NOT the old two-item pair.
		return item_id in ["potion", "hi_potion", "mega_potion", "x_potion", "elixir", "megalixir", "phoenix_down"]
	var rec: Dictionary = item_system.get_item(item_id)
	var effects = rec.get("effects", {})
	if effects.get("save_point_only", false):
		return false
	for key in _HP_RESTORE_KEYS:
		if key in effects:
			return true
	return false



## Effects-driven so new healing items in items.json break the streak with zero code change.
func _is_healing_item(item_id: String) -> bool:
	var item_system: Node = _get_autoload_node("ItemSystem")
	if item_system == null or not item_system.has_method("get_item"):
		# Fallback for bare-instance tests without autoloads — the original hardcoded set.
		return item_id in ["potion", "hi_potion", "mega_potion", "ether", "hi_ether", "phoenix_down"]
	var rec: Dictionary = item_system.get_item(item_id)
	var effects = rec.get("effects", {})
	for key in _HEAL_EFFECT_KEYS:
		if key in effects:
			return true
	return false


## Corrupts ONE restorative from the party. Returns the id taken, or "" when the party carries none.
## ⚠️ EXISTS BECAUSE THE PLAYER IS TOLD FIRST. check_fatigue_event emits "Inventory anomaly — items
## corrupted" and the controller applies the effect AFTER, so an effect that frequently takes nothing
## makes that message a lie. It became a visible lie when the authored descriptions started reaching
## the console at all — before that the player only saw a generic line, so the gap cost nothing.
##
## Pre-fix it picked ONE random alive member and checked four hardcoded ids, so a five-member party
## carrying X-Potions and Elixirs lost nothing on most rolls. Now every (member, item) pair is a
## candidate and one is chosen at random: the flavour of a random victim survives, and the effect
## cannot silently no-op while the party is holding something.
##
## NOT routed through _track_item_consumed on purpose: a corrupted item was not USED. Counting it
## would inflate the player's items-consumed stat and break their Iron Vigil streak for a heal that
## never happened.
func corrupt_one_restorative(party: Array) -> String:
	var candidates: Array = []
	for member in party:
		if not (member is Combatant) or not member.is_alive:
			continue
		for item_id in member.inventory:
			if int(member.inventory[item_id]) > 0 and _is_healing_item(str(item_id)):
				candidates.append([member, str(item_id)])
	if candidates.is_empty():
		return ""
	var pick: Array = candidates[randi() % candidates.size()]
	pick[0].remove_item(pick[1], 1)
	return str(pick[1])


func track_item_consumed(item_id: String) -> void:
	"""Public API for external callers (GameLoop between-battle healing)."""
	_track_item_consumed(item_id)


func track_character_exp(char_name: String, exp_amount: int) -> void:
	"""Track EXP gained by a specific character during this session."""
	per_character_exp[char_name] = per_character_exp.get(char_name, 0) + exp_amount


func check_new_injuries() -> int:
	"""Count new injuries since session start. Updates injuries_this_session."""
	var current_total = 0
	for member in grind_party:
		if member is Combatant:
			current_total += member.permanent_injuries.size()
	injuries_this_session = max(0, current_total - _injury_baseline)
	return injuries_this_session


## ONE formatter for an {item_id: count} dict, live or from a snapshot. Three surfaces each rolled
## their own and the retired history screen's used str(item_id) — raw ids where the others resolve names.
## ItemNameResolver's own docstring is the precedent: ticks 130-134 made three near-identical copies
## and tick 133 found a typo locked in by one of them. int() because a snapshot loaded from JSON
## carries floats where live state carries ints.
static func format_items_consumed(items: Dictionary, max_entries: int = 0) -> String:
	var parts: Array = items_consumed_parts(items)
	if parts.is_empty():
		return "None"
	## 0 keeps every caller's existing string; the Summary passes a cap so a long list cannot run off its panel.
	if max_entries > 0 and parts.size() > max_entries:
		var kept: Array = parts.slice(0, max_entries)
		kept.append("+%d more" % (parts.size() - max_entries))
		return ", ".join(kept)
	return ", ".join(parts)


## One "<Name> xN" per consumed item, so a caller that must FIT the text can drop entries itself.
static func items_consumed_parts(items: Dictionary) -> Array:
	var parts: Array = []
	for item_id in items:
		parts.append("%s x%d" % [ItemNameResolver.resolve(item_id), int(items[item_id])])
	return parts


func get_items_consumed_summary() -> String:
	"""Get a human-readable summary of items consumed."""
	return format_items_consumed(items_consumed)


## ═══════════════════════════════════════════════════════════════════════
## AUTOGRIND PROFILE SAVE/LOAD
## ═══════════════════════════════════════════════════════════════════════

func _load_autogrind_profiles() -> void:
	"""Load autogrind profiles from file"""
	var save_path = "user://autogrind/profiles.json"

	var dir = DirAccess.open("user://")
	if dir and not dir.dir_exists("autogrind"):
		dir.make_dir("autogrind")

	if FileAccess.file_exists(save_path):
		var file = FileAccess.open(save_path, FileAccess.READ)
		if file:
			var json_string = file.get_as_text()
			file.close()
			var json = JSON.new()
			if json.parse(json_string) == OK:
				var data = json.data
				if data is Dictionary and data.has("profiles"):
					autogrind_profiles = data
					print("Loaded autogrind profiles (%d)" % data.get("profiles", []).size())
					return

	# No saved profiles, will create defaults on first access
	autogrind_profiles = {}


func _save_autogrind_profiles() -> void:
	"""Save autogrind profiles to file"""
	if _test_disable_persistence: return
	var save_path = "user://autogrind/profiles.json"

	var dir = DirAccess.open("user://")
	if dir and not dir.dir_exists("autogrind"):
		dir.make_dir("autogrind")

	_write_json_atomic(save_path, autogrind_profiles, "_save_autogrind_profiles")

	# Also save learned patterns and CSI data
	_save_learned_patterns()
	_save_csi_data()


func _save_learned_patterns() -> void:
	"""Save learned patterns to file"""
	if _test_disable_persistence: return
	var save_path = "user://autogrind/learned_patterns.json"

	var dir = DirAccess.open("user://")
	if dir and not dir.dir_exists("autogrind"):
		dir.make_dir("autogrind")

	_write_json_atomic(save_path, learned_patterns, "_save_learned_patterns")


func _load_learned_patterns() -> void:
	"""Load learned patterns from file"""
	var save_path = "user://autogrind/learned_patterns.json"

	if FileAccess.file_exists(save_path):
		var file = FileAccess.open(save_path, FileAccess.READ)
		if file:
			var json_string = file.get_as_text()
			file.close()
			var json = JSON.new()
			if json.parse(json_string) == OK:
				var data = json.data
				if data is Dictionary:
					learned_patterns = data
					print("Loaded learned patterns (%d regions)" % data.size())
					return

	# No saved patterns
	learned_patterns = {}


## ═══════════════════════════════════════════════════════════════════════
## CSI / AUTOMATION AFFINITY SAVE/LOAD
## ═══════════════════════════════════════════════════════════════════════

func _save_csi_data() -> void:
	"""Save CSI and automation affinity data to file"""
	if _test_disable_persistence: return
	var save_path = "user://autogrind/csi_data.json"

	var dir = DirAccess.open("user://")
	if dir and not dir.dir_exists("autogrind"):
		dir.make_dir("autogrind")

	var data = {
		"region_csi": _region_csi,
		"csi_timestamps": _csi_timestamps,
		"automation_affinity": _automation_affinity
	}

	_write_json_atomic(save_path, data, "_save_csi_data")


func _load_csi_data() -> void:
	"""Load CSI and automation affinity data from file"""
	var save_path = "user://autogrind/csi_data.json"

	if FileAccess.file_exists(save_path):
		var file = FileAccess.open(save_path, FileAccess.READ)
		if file:
			var json_string = file.get_as_text()
			file.close()
			var json = JSON.new()
			if json.parse(json_string) == OK:
				var data = json.data
				if data is Dictionary:
					_region_csi = data.get("region_csi", {})
					_csi_timestamps = data.get("csi_timestamps", {})
					_automation_affinity = data.get("automation_affinity", 0.0)

					# Apply time-based decay since last save
					var now: float = Time.get_unix_time_from_system()
					for region_id in _csi_timestamps.keys():
						var last_time: float = _csi_timestamps[region_id]
						var hours_away: float = (now - last_time) / 3600.0
						if hours_away > 0.0 and _region_csi.has(region_id):
							_region_csi[region_id] = maxf(0.0, _region_csi[region_id] - CSI_DECAY_RATE * hours_away)

					print("Loaded CSI data (AA: %.3f, regions: %d)" % [
						_automation_affinity, _region_csi.size()
					])
					return

	# No saved CSI data
	_region_csi = {}
	_csi_timestamps = {}
	_automation_affinity = 0.0


func save_data() -> Dictionary:
	"""Serialize all persistent autogrind state for save files.
	Returns a dictionary suitable for JSON serialization."""
	# Save profiles and patterns to their own files
	_save_autogrind_profiles()

	return {
		"region_csi": _region_csi.duplicate(),
		"csi_timestamps": _csi_timestamps.duplicate(),
		"automation_affinity": _automation_affinity,
		"region_crack_levels": region_crack_levels.duplicate(),
		"current_region_id": current_region_id,
		"learned_patterns": learned_patterns.duplicate(true),
		"grind_stats": _grind_stats.duplicate()
	}


const SNAPSHOT_PATH: String = "user://autogrind_snapshot.json"


## The `system` half of a grind snapshot, extracted so the WRITER can be tested without
## enabling persistence: _test_disable_persistence makes save_grind_snapshot a no-op by design
## (fixture data twice leaked into real player saves), so a test wanting the real block had to
## hand-build it and silently verified nothing. `elapsed` is a local of the caller, so it is a
## parameter rather than recomputed — the snapshot must record the time the CALLER finalised.
func build_snapshot_system_block(elapsed: float = 0.0) -> Dictionary:
	return {
		"battles_completed": battles_completed,
		"total_exp_gained": total_exp_gained,
		"total_items_gained": total_items_gained.duplicate(),
		"items_consumed": items_consumed.duplicate(),
		"per_character_exp": per_character_exp.duplicate(),
		"efficiency_multiplier": efficiency_multiplier,
		"monster_adaptation_level": monster_adaptation_level,
		"meta_corruption_level": meta_corruption_level,
		"meta_boss_spawn_chance": meta_boss_spawn_chance,
		"consecutive_wins": consecutive_wins,
		"collapse_count": collapse_count,
		"collapses_announced": collapses_announced,
		"max_efficiency": max_efficiency,
		"post_collapse_debuff_battles": post_collapse_debuff_battles,
		"corruption_threshold": corruption_threshold,
		## Resume continues the SAME session, so a badge earned before the pause must still render
		## gold in the Summary. Without this the ledger empties on resume and every one reads dim.
		"achievements_earned_this_session": achievements_earned_this_session.duplicate(),
		## Added with the counters themselves (2026-09-10) — they were wired to the Summary and
		## not to the snapshot, so a resumed grind reported "0 beaten / 0 met" while its
		## siblings collapse_count and fatigue_events_triggered survived the same pause.
		## Resume continues the SAME grind, so the tally must survive the pause — while a fresh start
		## must not inherit it. Both behaviours need the reset on start AND the restore below.
		"rule_eval_count": _rule_eval_count,
		"rule_fire_counts": _rule_fire_counts.duplicate(),
		"rule_action_noops": _rule_action_noops.duplicate(),
		"meta_bosses_spawned": meta_bosses_spawned,
		"meta_bosses_defeated": meta_bosses_defeated,
		## The BASELINE, not injuries_this_session: check_new_injuries recomputes the count from
		## this on the next battle, so a restored count would be silently overwritten one battle later.
		"injury_baseline": _injury_baseline,
		## ability_learned and rare_item_found are live rule conditions. Reset by
		## _wire_smart_interrupt_signals on every start, so a pause cleared what the player's
		## rule was waiting for and the rule went quiet for the rest of the session.
		"ability_learned_this_session": _ability_learned_this_session,
		"rare_drop_this_session": _rare_drop_this_session,
		"fatigue_events_triggered": fatigue_events_triggered,
		"current_region_id": current_region_id,
		"permadeath_staking_enabled": permadeath_staking_enabled,
		"elapsed_seconds": elapsed,
		"grind_stats_gold": _grind_stats.get("total_gold", 0),
		"grind_stats_jp": _grind_stats.get("total_jp", 0),
		"grind_stats_encounters": _grind_stats.get("total_encounters", 0),
		# Session-scoped dedup/streak state — without these, resume re-fires
		# already-shown corruption/rotation toasts and resets the Iron Vigil streak.
		"battles_without_heal": battles_without_heal,
		"corruption_bands_crossed": _corruption_bands_crossed.duplicate(),
		"rotation_suggested_regions": _rotation_suggested_regions.duplicate(),
		"save_corruption_baseline": _save_corruption_baseline,
	}


func save_grind_snapshot(controller_snapshot: Dictionary) -> bool:
	"""Save current grind state for resume after game close.
	Cadence #14: symmetric with load_grind_snapshot's tick-344 hardening —
	every failure mode push_warns so a snapshot-save miss is diagnosable
	from the console instead of vanishing silently."""
	if _test_disable_persistence: return false
	if not is_grinding:
		push_warning("[AUTOGRIND] save_grind_snapshot called while not grinding — caller bug (only save mid-session); snapshot not written")
		return false

	# Finalize elapsed time for snapshot
	var elapsed = 0.0
	if _grind_stats.has("start_time") and _grind_stats["start_time"] > 0.0:
		elapsed = Time.get_unix_time_from_system() - _grind_stats["start_time"]

	var snapshot = {
		"version": 1,
		"saved_at": Time.get_datetime_string_from_system(),
		"controller": controller_snapshot,
		"system": build_snapshot_system_block(elapsed),
	}

	if not _write_json_atomic(SNAPSHOT_PATH, snapshot, "save_grind_snapshot"):
		return false
	print("[AUTOGRIND] Grind snapshot saved (%d battles, %d EXP)" % [battles_completed, total_exp_gained])
	return true


func load_grind_snapshot() -> Dictionary:
	"""Load a saved grind snapshot. Returns empty if none exists.

	Tick 344: every failure mode AFTER existence push_warns instead of
	silently returning {}. Pre-fix a corrupted snapshot (e.g., game
	crashed mid-write, hand-edited JSON, version-bump migration) just
	returned {} — the player's resume button vanished with zero
	diagnostic. The file-missing case stays silent (most players never
	have a snapshot). Same loud-fail pattern as tick 322 (load_monsters_
	data) and tick 323 (load_custom_presets).
	"""
	if not FileAccess.file_exists(SNAPSHOT_PATH):
		return {}
	var file = FileAccess.open(SNAPSHOT_PATH, FileAccess.READ)
	if not file:
		push_warning("[AUTOGRIND] grind snapshot at %s exists but FileAccess.open failed (error %d) — resume disabled this session" % [SNAPSHOT_PATH, FileAccess.get_open_error()])
		return {}
	var json = JSON.new()
	var parse_result: int = json.parse(file.get_as_text())
	file.close()
	if parse_result != OK:
		push_warning("[AUTOGRIND] grind snapshot JSON parse error: %s — file likely corrupted by interrupted write; resume disabled" % json.get_error_message())
		return {}
	if not (json.data is Dictionary):
		push_warning("[AUTOGRIND] grind snapshot parsed but root is not a Dictionary (got %s) — file shape changed; resume disabled" % typeof(json.data))
		return {}
	if json.data.get("version", 0) != 1:
		push_warning("[AUTOGRIND] grind snapshot version mismatch (expected 1, got %s) — snapshot from a different game version; resume disabled" % str(json.data.get("version", 0)))
		return {}
	return json.data


func has_grind_snapshot() -> bool:
	"""Check if a grind snapshot exists (for UI 'Resume' button)."""
	return FileAccess.file_exists(SNAPSHOT_PATH)


## Cadence #11: existence-alone was a silent-fail UX bug — a corrupted snapshot passed has_grind_snapshot() so the Resume button rendered as "RESUME (0 battles, 0 EXP)", click fell through in _resume_autogrind with only a console log, and the menu hid with zero UI feedback. Callers that gate a user-visible Resume button MUST use this loadability probe instead.
func is_snapshot_loadable() -> bool:
	if not FileAccess.file_exists(SNAPSHOT_PATH):
		return false
	# load_grind_snapshot already push_warns on every failure mode (tick 344) —
	# emptying-out here is enough signal for the gate.
	return not load_grind_snapshot().is_empty()


func clear_grind_snapshot() -> void:
	"""Delete the snapshot after clean stop or successful resume."""
	if FileAccess.file_exists(SNAPSHOT_PATH):
		DirAccess.remove_absolute(SNAPSHOT_PATH)
		WebSaveStore.gone(SNAPSHOT_PATH)
		print("[AUTOGRIND] Snapshot cleared")


func restore_system_from_snapshot(system_data: Dictionary) -> void:
	"""Restore AutogrindSystem mid-session state from a snapshot."""
	battles_completed = system_data.get("battles_completed", 0)
	total_exp_gained = system_data.get("total_exp_gained", 0)
	total_items_gained = system_data.get("total_items_gained", {}).duplicate()
	items_consumed = system_data.get("items_consumed", {}).duplicate()
	per_character_exp = system_data.get("per_character_exp", {}).duplicate()
	efficiency_multiplier = system_data.get("efficiency_multiplier", 1.0)
	monster_adaptation_level = system_data.get("monster_adaptation_level", 0.0)
	meta_corruption_level = system_data.get("meta_corruption_level", 0.0)
	meta_boss_spawn_chance = system_data.get("meta_boss_spawn_chance", 0.0)
	consecutive_wins = system_data.get("consecutive_wins", 0)
	collapse_count = system_data.get("collapse_count", 0)
	collapses_announced = int(system_data.get("collapses_announced", 0))
	max_efficiency = float(system_data.get("max_efficiency", DEFAULT_MAX_EFFICIENCY))
	post_collapse_debuff_battles = int(system_data.get("post_collapse_debuff_battles", 0))
	## Defaults to the CURRENT value so a pre-key snapshot keeps start_autogrind's re-baseline.
	corruption_threshold = float(system_data.get("corruption_threshold", corruption_threshold))
	## Array[String] assigned straight from JSON is a SCRIPT ERROR that ABORTS this function --
	## every restore below would silently never run. Coerce element by element.
	achievements_earned_this_session = []
	for earned_id in system_data.get("achievements_earned_this_session", []):
		achievements_earned_this_session.append(str(earned_id))
	_rule_eval_count = int(system_data.get("rule_eval_count", 0))
	## JSON carries STRING keys only. A snapshot round-trips through JSON, so {0: 4} returns as
	## {"0": 4} and every fired.get(i, 0) with an int i silently misses — the fire counts would read
	## zero on resume while the denominator read correctly, which is the worst possible pairing:
	## "0 of 5 fired (214 checks)" is the exact string that means "your rules are broken".
	_rule_fire_counts = {}
	var restored_counts: Dictionary = system_data.get("rule_fire_counts", {})
	for k in restored_counts.keys():
		_rule_fire_counts[int(str(k))] = int(restored_counts[k])
	_rule_action_noops = {}
	var restored_noops: Dictionary = system_data.get("rule_action_noops", {})
	for reason in restored_noops.keys():
		_rule_action_noops[str(reason)] = int(restored_noops[reason])
	meta_bosses_spawned = system_data.get("meta_bosses_spawned", 0)
	meta_bosses_defeated = system_data.get("meta_bosses_defeated", 0)
	fatigue_events_triggered = system_data.get("fatigue_events_triggered", 0)
	current_region_id = system_data.get("current_region_id", "")
	## start_autogrind re-baselines against the ALREADY-injured party, absorbing every pre-pause
	## injury, so the session count restarts at 0 and the member_injured rule condition goes false.
	_injury_baseline = int(system_data.get("injury_baseline", _injury_baseline))
	injuries_this_session = 0
	_ability_learned_this_session = bool(system_data.get("ability_learned_this_session", false))
	_rare_drop_this_session = bool(system_data.get("rare_drop_this_session", false))
	## Via the setter so the flag->growth-rate mapping has ONE definition; a bare assignment
	## restored "staking on" beside the non-staking 0.1 rate, and nothing reads as wrong.
	enable_permadeath_staking(system_data.get("permadeath_staking_enabled", false))

	# Session-scoped dedup/streak state. restore runs AFTER start_autogrind cleared
	# these, so restored values win. Old (pre-field) snapshots lack the keys and
	# keep the cleared defaults — same behavior they had before, no version bump.
	battles_without_heal = int(system_data.get("battles_without_heal", 0))
	_corruption_bands_crossed = (system_data.get("corruption_bands_crossed", {}) as Dictionary).duplicate()
	_rotation_suggested_regions = (system_data.get("rotation_suggested_regions", {}) as Dictionary).duplicate()
	# Missing key ⇒ keep start_autogrind's re-baseline (previous behavior).
	_save_corruption_baseline = float(system_data.get("save_corruption_baseline", _save_corruption_baseline))

	# Reconstruct grind_stats with adjusted start_time
	var saved_elapsed = system_data.get("elapsed_seconds", 0.0)
	_grind_stats = {
		"start_time": Time.get_unix_time_from_system() - saved_elapsed,
		"total_exp": total_exp_gained,
		"total_gold": system_data.get("grind_stats_gold", 0),
		"total_jp": system_data.get("grind_stats_jp", 0),
		"total_encounters": system_data.get("grind_stats_encounters", 0),
		"elapsed_seconds": saved_elapsed,
	}

	print("[AUTOGRIND] System state restored (%d battles, %.1fx efficiency)" % [battles_completed, efficiency_multiplier])


## ═══════════════════════════════════════════════════════════════════════
## SESSION HISTORY
## ═══════════════════════════════════════════════════════════════════════

func _record_session(results: Dictionary, stats: Dictionary) -> void:
	"""Record a completed grind session to history."""
	var entry = {
		"timestamp": Time.get_datetime_string_from_system(),
		"battles": results.get("battles_completed", 0),
		"total_exp": results.get("total_exp_gained", 0),
		"efficiency": results.get("final_efficiency", 1.0),
		"corruption": results.get("corruption_level", 0.0),
		"region": current_region_id,
		"reason": results.get("stop_reason", "Unknown"),
		"duration_sec": stats.get("elapsed_seconds", _grind_stats.get("elapsed_seconds", 0.0)),
		"exp_per_min": stats.get("exp_per_min", 0.0),
		"gold": stats.get("total_gold", 0),
		"collapses": collapse_count,
		"permadeaths": runtime_permadead_names().size(),
		"items_consumed": items_consumed.duplicate(),
	}
	session_history.append(entry)
	## The per-run tally the Records page shows (#193); the history above stays machine-global for the history browser.
	if GameState:
		GameState.autogrind_sessions += 1
	fold_session_into_run(entry)
	if session_history.size() > MAX_SESSION_HISTORY:
		session_history.remove_at(0)
	_save_session_history()


## Adds one finished session to THIS run's Records totals (#193): the time it ran, and whether it is the run's best grind.
## Best is the most total EXP, never the rate (a 1s sprint's rate outranks real grinds); a session that fought nothing is not a grind.
func fold_session_into_run(entry: Dictionary) -> void:
	if GameState == null:
		return
	GameState.autogrind_seconds += maxf(0.0, float(entry.get("duration_sec", 0.0)))
	if int(float(entry.get("battles", 0))) < 1:
		return
	var best: Dictionary = GameState.autogrind_best
	if best.is_empty() or float(entry.get("total_exp", 0.0)) > float(best.get("total_exp", 0.0)):
		GameState.autogrind_best = {"battles": entry.get("battles", 0), "total_exp": entry.get("total_exp", 0),
			"exp_per_min": entry.get("exp_per_min", 0.0), "reason": entry.get("reason", "Unknown")}


func get_session_history() -> Array:
	"""Get the session history array (most recent last)."""
	return session_history


func _save_session_history() -> void:
	"""Persist session history to file."""
	if _test_disable_persistence: return
	_write_json_atomic(SESSION_HISTORY_PATH, session_history, "_save_session_history")


func _load_session_history() -> void:
	"""Load session history from file."""
	if not FileAccess.file_exists(SESSION_HISTORY_PATH):
		return
	var file = FileAccess.open(SESSION_HISTORY_PATH, FileAccess.READ)
	if not file:
		return
	var text = file.get_as_text()
	file.close()
	var json = JSON.new()
	if json.parse(text) == OK and json.data is Array:
		session_history = json.data
		print("[AUTOGRIND] Loaded %d session history entries" % session_history.size())
	else:
		print("[AUTOGRIND] Warning: corrupt session history file, starting fresh")
