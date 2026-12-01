extends Node
class_name Combatant

## Base class for all battle participants (player characters and enemies)
## Manages stats, AP, status effects, and turn mechanics

signal hp_changed(old_value: int, new_value: int)
signal ap_changed(old_value: int, new_value: int)
signal died()
signal status_added(status: String)
signal status_removed(status: String)
## A stat buff (+1) or debuff (-1) APPEARED (added) or ran out its turns (not added). A refresh, a dispel and a death emit nothing.
signal buff_changed(stat: String, direction: int, added: bool)
## tick 55: emit once per level threshold crossed in gain_exp. The
## rebalance daemon listens (via BattleManager → GameLoop) and uses
## it as a passive progression signal — distinct from wipe/defeat.
signal leveled_up(new_level: int)
## tick 58: emitted when JobSystem.learn_abilities_for_level grants
## a new ability via a level threshold. UI uses this for the "X
## learned Y!" Toast.
signal ability_learned(ability_id: String)
## tick 143: emitted on poison/burn/regen ticks. BattleScene listens
## to spawn floating damage/healing popups. Pre-fix the HP bar
## dropped but no number floated up — players couldn't see status
## effects ticking unless they watched the HP bar carefully. The
## `source` field distinguishes which status caused the tick so
## the popup can color/style differently if desired.
signal status_tick_damage(amount: int, source: String)
signal status_tick_heal(amount: int, source: String)
## Doom is the one lethal timer that deals NO damage, so it fires neither status_tick_damage nor
## hp_changed as it runs down — the ☠ badge was the only feedback, and the kill itself reached the
## player as a bare print(). Emitted every tick so the log can count it down out loud.
signal doom_ticked(turns_left: int)

## Core stats
@export var combatant_name: String = "Unknown"
@export var max_hp: int = 100
@export var max_mp: int = 50
@export var attack: int = 10
@export var defense: int = 10
@export var magic: int = 10
## Magic mitigation. Was `defense * 0.5` inline from the Dec-2025 scaffold onward; split into a real stat 2026-07-29 (struktured ruling) so enemies can be physically tough and magically frail.
@export var magic_defense: int = 5
@export var speed: int = 10

## The stats gear/passives may modify — the single authority. Add a stat here and equipment can move it with no EquipmentSystem change; a stat_mods key outside this list is a typo, caught by test_equipment_stat_mods_regression rather than silently dropped.
const MODDABLE_STATS := ["max_hp", "max_mp", "attack", "defense", "magic", "magic_defense", "speed"]

## How much of its aptitude a SECONDARY job lends, applied in recalculate_stats
## over the primary's stats and before the job-level multiplier. One knob, one
## place: 0.0 restores the pre-2026-09-09 behaviour exactly (secondary worth a
## sprite tint and a menu line only), 1.0 would make a secondary as strong as a
## primary. 0.10 is a starting value, not a tuned one — struktured's call.
const SECONDARY_JOB_STAT_FRACTION: float = 0.10

## Denomination of the stat fields below: ×10 from 2026-07-29, back to 1 with the 2026-10-31 spectrum curve. Every save records it so a file written at another scale is migrated, not loaded at the wrong strength.
const STAT_SCALE := 1
## The ×10 denomination (2026-07-29 to 2026-10-31): what an unmarked save holding magic_defense was written at.
const X10_ERA_SCALE := 10
## The spectrum curve (struktured 2026-10-31): double-digit HP at level 1, 5 digits by the 50s, applied to SCALED_STAT_FIELDS only.
const LEVEL_FLOOR := 0.5
const LEVEL_CURVE := 0.036
## Speed and max_mp keep the old linear growth: a quadratic speed would break turn order and the speed>=18 assassin gate.
const LEVEL_RATE_LINEAR := 0.04
## Exactly the fields the ×10 data pass touched. max_mp/speed are absent because the MP economy and turn order were deliberately left alone.
const SCALED_STAT_FIELDS := ["max_hp", "current_hp", "attack", "defense", "magic", "magic_defense"]


## The denomination a saved stat block was written in.
static func saved_stat_scale(data: Dictionary) -> int:
	var saved: int = int(data.get("stat_scale", 0))
	if saved <= 0:
		# Pre-marker file. magic_defense became a real stat minutes before the ×10 pass, and
		# nothing else separates the two eras, so its presence dates the save. A file written
		# inside that narrow window would be under-migrated; none exist (verified against the
		# five local saves) and the marker makes the ambiguity unreachable from here on.
		saved = X10_ERA_SCALE if data.has("magic_defense") else 1
	return saved


## Which level ladder a save was written on: 2 is the spectrum ladder (2026-10-31); a save without the stamp predates it.
const LEVEL_LADDER := 2


## The spectrum ladder's level for an old-ladder level: W1's 1-20 onto 1-25, then the rest of the campaign onto 25-58.
static func spectrum_level(old_level: int) -> int:
	var lo := float(maxi(1, old_level))
	if lo <= 20.0:
		return roundi(1.0 + (lo - 1.0) * 24.0 / 19.0)
	return roundi(25.0 + (minf(lo, 28.0) - 20.0) * 33.0 / 8.0)


## True when a saved block predates the spectrum curve in its stats or its level ladder.
static func save_needs_migration(data: Dictionary) -> bool:
	return saved_stat_scale(data) != STAT_SCALE or (data.has("job_level") and int(data.get("level_ladder", 0)) < LEVEL_LADDER)


## Bring a saved stat block up to the current denomination and level ladder. No-op when already current.
static func migrate_stat_scale(data: Dictionary) -> Dictionary:
	## Same point in the story (cowir-main 20766): an old level moves to the ladder's level, keeping its share of the next level.
	if data.has("job_level") and int(data.get("level_ladder", 0)) < LEVEL_LADDER:
		var old_level: int = maxi(1, int(data["job_level"]))
		var new_level: int = spectrum_level(old_level)
		data["job_level"] = new_level
		if data.has("job_exp"):
			data["job_exp"] = int(float(data["job_exp"]) * float(new_level) / float(old_level))
		data["level_ladder"] = LEVEL_LADDER
		if new_level != old_level:
			data["migrated_from_level"] = old_level
	var saved: int = saved_stat_scale(data)
	if saved == STAT_SCALE:
		return data
	var factor: float = float(STAT_SCALE) / float(saved)
	for field in SCALED_STAT_FIELDS:
		if data.has(field):
			data[field] = maxi(1 if field != "current_hp" else 0, roundi(float(data[field]) * factor))
	data["stat_scale"] = STAT_SCALE
	## The loader re-derives max stats from the curve, so it needs this to restore current HP/MP as a share of max.
	data["migrated_from_stat_scale"] = saved
	return data


## The multiplier the spectrum curve gives SCALED_STAT_FIELDS at a job level.
static func level_multiplier(level: int) -> float:
	return LEVEL_FLOOR + LEVEL_CURVE * pow(float(max(1, level) - 1), 2.0)


## The multiplier speed and max_mp keep: today's linear growth.
static func linear_level_multiplier(level: int) -> float:
	return 1.0 + float(max(1, level) - 1) * LEVEL_RATE_LINEAR


## The x10-era level a party level corresponds to: the inverse of the ladder (W1 1-25, then the rest up to 58).
static func x10_era_level(level: int) -> float:
	var lv := float(clampi(level, 1, 58))
	if lv <= 25.0:
		return 1.0 + (lv - 1.0) * 19.0 / 24.0
	return 20.0 + (lv - 25.0) * 8.0 / 33.0


## How much bigger a party stat is now than the x10 era made it at the equivalent level.
static func party_x10_ratio(level: int) -> float:
	return level_multiplier(level) / (10.0 * (1.0 + (x10_era_level(level) - 1.0) * LEVEL_RATE_LINEAR))


## A gear stat as it lands on a party member at this level: what equipping grants, so a menu can show it truthfully.
static func gear_mod_at_level(stat: String, value: int, level: int) -> int:
	return roundi(float(value) * party_x10_ratio(level)) if stat in SCALED_STAT_FIELDS else value


## A stat on the curve: a positive stat never rounds to 0 under the level-1 floor of 0.5; a zero stays zero.
static func _grow(value: int, mult: float) -> int:
	return 0 if value <= 0 else maxi(1, int(value * mult))


## Converts a flat number authored in x10 units (gear, item heals and damage, heal and ward amounts) to this combatant.
## Gear is authored in x10 units; the scaled stats convert so a sword keeps today's share at every level.
## The ONE conversion: recalculate_stats and every gear readout (EquipmentSystem.get_applied_equipment_mods).
static func applied_gear_delta(stat: String, raw: int, ratio: float) -> int:
	if raw != 0 and stat in SCALED_STAT_FIELDS:
		return roundi(float(raw) * ratio)
	return raw


## An autoload found through the SceneTree, not "/root/…": a combatant outside the tree (every headless enemy) finds nothing by absolute path.
static func _system(system_name: String) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null(system_name) if tree != null and tree.root != null else null


func x10_ratio() -> float:
	## Through the SceneTree, not has_node("/root/…"): a headless battle's enemies are never in the tree, and an absolute path from outside it finds nothing.
	var tree := Engine.get_main_loop() as SceneTree
	var es: Node = tree.root.get_node_or_null("EncounterSystem") if tree != null and tree.root != null else null
	if has_meta("monster_type") and es != null:
		var row: Variant = es.monster_database.get(str(get_meta("monster_type", "")), null)
		if row is Dictionary and (row as Dictionary).has("spectrum_ratio"):
			var catalog_ratio := float((row as Dictionary)["spectrum_ratio"])
			## A floor's re-levelled spawn converts flat values at ITS level, not the catalog row's.
			if has_meta("spawn_level"):
				return catalog_ratio * party_x10_ratio(int(get_meta("spawn_level"))) / party_x10_ratio(int((row as Dictionary).get("level", 1)))
			return catalog_ratio
	return party_x10_ratio(job_level)

## Current state
var current_hp: int
var current_mp: int
## The AP window. Named because six sites hard-coded these bounds (can_brave the floor alone, the
## four clamps both) and the invariant is not expressible without them: a queue is payable only
## while AP_FLOOR + ADVANCE_CAP <= 0.
const AP_FLOOR: int = -4
const AP_CEILING: int = 4
var current_ap: int = 0  # Action Points: AP_FLOOR to AP_CEILING
var is_defending: bool = false
var is_alive: bool = true

## Warden Lens lethal floor: once per battle, not once per run. Reset in BattleManager.start_battle alongside the other battle-scoped flags — NOT save-persisted, since a floor that stayed spent across a reload would silently weaken the Lens on every continue.
var _lens_floor_used: bool = false

## Status effects and buffs
var status_effects: Array[String] = []
var status_durations: Dictionary = {}  # status_name -> turns remaining (-1 = permanent)
var permanent_injuries: Array[Dictionary] = []
var active_buffs: Array[Dictionary] = []  # {effect: String, stat: String, modifier: float, duration: int}
var active_debuffs: Array[Dictionary] = []

## Elemental affinities
var elemental_weaknesses: Array[String] = []  # Takes 1.5x damage from these
var elemental_resistances: Array[String] = []  # Takes 0.5x damage from these
var elemental_immunities: Array[String] = []   # Takes 0x damage from these

## Job reference and progression
var job = null


## The basic attack's strikes, as [{scale, weapon}]: one full swing unless the job authors `basic_attack_strikes` (the Rogue's blade + bolt).
## Live (_execute_attack) and the grind (_resolve_attack) both loop over THIS, so the two engines cannot disagree on it.
func basic_attack_strikes() -> Array:
	var authored = job.get("basic_attack_strikes", []) if job is Dictionary else []
	var out: Array = []
	if authored is Array:
		for s in authored:
			if s is Dictionary and float(s.get("scale", 0.0)) > 0.0:
				out.append({"scale": float(s["scale"]), "weapon": str(s.get("weapon", ""))})
	return out if not out.is_empty() else [{"scale": 1.0, "weapon": ""}]


## The job's name as the player reads it in the CURRENT world (data/job_world_names.json; W1 is the base name). Story's
## canon ruling 21964: W2-W6 show the world's name everywhere. The one display read of a job name; KEY reads use the id.
static func job_display_name_for_id(job_id: String) -> String:
	var js: Node = (Engine.get_main_loop() as SceneTree).root.get_node_or_null("JobSystem") if Engine.get_main_loop() is SceneTree else null
	var shown: String = str(js.get_job_display_name(job_id)) if js != null and job_id != "" else ""
	return shown if shown != "" else job_id.replace("_", " ").capitalize()


func job_display_name(fallback: String = "Fighter") -> String:
	if not (job is Dictionary):
		return fallback
	var jid := str(job.get("id", ""))
	if jid != "":
		return job_display_name_for_id(jid)
	return str(job.get("name", fallback))


## The job's id, for KEYS (portraits, sprites, lookups): never a display name, which changes per world.
func job_id_key() -> String:
	return str(job.get("id", "")) if job is Dictionary else ""
var job_level: int = 1
var job_exp: int = 0

## Secondary job (accents primary job visuals and provides minor stat bonuses)
var secondary_job = null
var secondary_job_id: String = ""

## Character customization (appearance data)
var customization = null  # CharacterCustomization reference

## Passive system
var equipped_passives: Array[String] = []  # Passive IDs
var max_passive_slots: int = 5
var learned_passives: Array[String] = []  # All unlocked passives

## Learned abilities (purchased from magic shops, persist across job changes)
var learned_abilities: Array[String] = []
var purchased_abilities: Array[String] = []  # shop-bought (item 18) — protected from the dev-toggle strip

## Battle Ability folders: each is {id, name, ability_ids, inline}.
## Empty ability_folders means "build the default from equipped jobs":
## the primary job (inline=true) stays on the Ability list; every other
## equipped job becomes a folder row inside Ability. A late-game loadout
## can place any known ability in any folder by writing this array.
var ability_folders: Array = []

## Equipment system
var equipped_weapon: String = ""  # Weapon ID
var equipped_armor: String = ""   # Armor ID
var equipped_accessory: String = ""  # Accessory ID

## Spotlight gate: when true, this PC's turn is forced through autobattle
## eval (stock per-job script) and their manual command menu + autobattle
## editor tab are hidden. Flips to false when their spotlight cutscene
## fires (see _CUTSCENE_COMPLETION_FLAGS in GameLoop). The debug flag
## GameState.debug_all_pcs_unlocked overrides this for all PCs at once.
var autobattle_locked: bool = false

## A guest fights on the player side without being a party member (the field companion): never
## saved in the roster, never counted for a wipe, EXP, or a group attack, and always autobattled.
var is_guest: bool = false
## Stable autobattle/rules id when the display name may change; "" derives it from combatant_name.
var character_id_override: String = ""


## The id rules and autobattle state are keyed by.
func rules_id() -> String:
	if character_id_override != "":
		return character_id_override
	return combatant_name.to_lower().replace(" ", "_")


## An encounter respawn, not a revival: back on his feet at full HP whatever happened in the fight.
func respawn_at_full_hp() -> void:
	var before: int = current_hp
	is_alive = true
	current_hp = max_hp
	if before != current_hp:
		hp_changed.emit(before, current_hp)

## Trust gate: player-owned per-PC delegation. When true, this PC's turn
## routes through autobattle exactly like a spotlight lock, but the source
## is the player's Settings/Trust toggle rather than the story. Kept as a
## separate field so _reconcile_spotlight_locks (story-owned) can't wipe a
## player-set Trust on cutscene completion or save-load.
var player_trust: bool = false

## Job profiles - saves equipment, passives, and autobattle per job combo
## Key format: "primary_job_id:secondary_job_id" (e.g. "fighter:", "fighter:rogue")
var job_profiles: Dictionary = {}

## Inventory system
var inventory: Dictionary = {}  # {item_id: quantity}

## Base stats (before modifiers)
var base_max_hp: int = 100
var base_max_mp: int = 50
var base_attack: int = 10
var base_defense: int = 10
var base_magic: int = 10
var base_magic_defense: int = 5
var base_speed: int = 10

## Turn state
var queued_actions: Array[Dictionary] = []
var turn_order_value: float = 0.0
var doom_counter: int = -1  # Death Sentence countdown (-1 = not doomed)

## Command memory - remembers last menu selections
var last_menu_selection: String = ""  # Top-level: "attack_menu", "ability_menu", "item_menu", etc.
var last_attack_selection: String = ""  # Attack target if Attack was chosen (e.g., "attack_0")
var last_ability_selection: String = ""  # Ability submenu ID if Abilities was chosen
var last_item_selection: String = ""  # Item submenu ID if Items was chosen

## MRU ability slots — most-recently-used abilities (for top-level quick access).
## Persists across battles in-session. Pinned abilities take priority over MRU
## entries; pins are stored separately. Most-recent-first ordering.
var recent_abilities: Array[String] = []
var pinned_abilities: Array[String] = []  # Player-pinned, takes priority over MRU
const MRU_SIZE: int = 2  # Top menu shows 2 quick-access ability slots


func _ready() -> void:
	current_hp = max_hp
	current_mp = max_mp


## Initialize combatant with specific values
func initialize(stats: Dictionary) -> void:
	if stats.has("name"):
		combatant_name = stats["name"]
	if stats.has("max_hp"):
		max_hp = stats["max_hp"]
		current_hp = max_hp
	if stats.has("max_mp"):
		max_mp = stats["max_mp"]
		current_mp = max_mp
	if stats.has("attack"):
		attack = stats["attack"]
	if stats.has("defense"):
		defense = stats["defense"]
	if stats.has("magic"):
		magic = stats["magic"]
	# Derive from defense when a block predates the split — keeps unauthored data at the old value.
	if stats.has("magic_defense"):
		magic_defense = stats["magic_defense"]
	elif stats.has("defense"):
		magic_defense = int(stats["defense"] * 0.5)
	if stats.has("speed"):
		speed = stats["speed"]


## Brave/Default system
func can_brave(ap_cost: int) -> bool:
	# Can go into AP debt up to AP_FLOOR
	return (current_ap - ap_cost) >= AP_FLOOR


func spend_ap(amount: int) -> bool:
	## Tick 369: refuse negative amounts. Pre-fix spend_ap(-3) silently
	## GRANTED 3 AP and returned true as if the cost was paid —
	## can_brave(-3) reads `(current_ap - (-3)) >= -4` which is always
	## true for any valid current_ap, then the clampi(current_ap - (-3),
	## -4, 4) added 3 AP. Callers (group attacks, autobattle queues,
	## Scriptweaver mods) treating the bool return as "AP cost paid"
	## would accidentally let a single character act for free AND gain
	## AP back. No current production caller passes negatives, but the
	## footgun is preserved for symmetry with tick 368's heal/restore_mp
	## guard. Use gain_ap for legitimate AP gain.
	if amount < 0:
		push_warning("[Combatant] spend_ap() called with negative amount %d on %s — refused, returning false (use gain_ap for AP gain)" % [amount, combatant_name])
		return false
	if not can_brave(amount):
		## NOT ONE of the live callers checks this bool, and the executors act BEFORE asking — so a
		## refusal here is a FREE action, silently. Unreachable today only because AP_FLOOR +
		## ADVANCE_CAP == 0 exactly and nothing drains AP mid-queue; both are one edit from false.
		push_warning("[Combatant] spend_ap(%d) refused on %s at AP %d (floor %d) — the action was NOT paid for; caller does not check the return" % [amount, combatant_name, current_ap, AP_FLOOR])
		return false

	# Tick 286: guard ap_changed.emit on actual change. spend_ap(0)
	# was a spurious emit; gain_ap(1) at cap was the worse case.
	# UI listeners shouldn't see "ap changed" for a no-op tick.
	var old_ap = current_ap
	current_ap = clampi(current_ap - amount, AP_FLOOR, AP_CEILING)
	if current_ap != old_ap:
		ap_changed.emit(old_ap, current_ap)
	return true


func gain_ap(amount: int) -> void:
	## Tick 369: refuse negative amounts. Pre-fix gain_ap(-2) silently
	## DRAINED 2 AP (clampi(current_ap + -2, -4, 4)) — a silent
	## bypass of spend_ap's debt-check gate. Symmetric defensive
	## guard with spend_ap above; use spend_ap for legitimate AP cost.
	if amount < 0:
		push_warning("[Combatant] gain_ap() called with negative amount %d on %s — refused (use spend_ap for AP cost)" % [amount, combatant_name])
		return
	# Tick 286: clamp at +4 means gain_ap(1) when current_ap == 4
	# was a no-op that still emitted ap_changed — UI listeners
	# repainted needlessly each turn after reaching cap. Guard on
	# actual change.
	var old_ap = current_ap
	current_ap = clampi(current_ap + amount, AP_FLOOR, AP_CEILING)
	if current_ap != old_ap:
		ap_changed.emit(old_ap, current_ap)


func execute_defer() -> void:
	"""Defer action: skip turn, reduce incoming damage (no AP cost, keeps natural gain)"""
	is_defending = true
	# Note: Defer doesn't give AP directly - it just doesn't cost the 1 AP that actions cost
	# The natural +1 AP per turn is what accumulates when deferring


## Combat actions
## What take_damage will remove for this incoming amount, before a damage_absorb ward and the HP floor, with no side effect.
func damage_preview(amount: int, is_magical: bool = false, defence_scale: float = 1.0) -> int:
	"""The target's side of every hit: vulnerability, defense, defending, exposed, and the
	damage_multiplier dial. take_damage and BattleManager's estimators both call this."""
	amount = max(0, amount)
	# Vulnerability multiplier (msg 2485 Warden's Key crescendo): applied to raw incoming amount BEFORE the defense formula so the crack semantically amplifies incoming damage rather than reducing defense (avoids the base×0.25 stat-clamp in _get_effective_stat). Stacked additively across debuffs with stat="incoming_damage" — each stack's modifier is a percentage bonus, unclamped, so multi-hit crescendos scale smoothly.
	if amount > 0:
		var vuln: float = get_incoming_damage_multiplier()
		if vuln != 1.0:
			amount = int(round(amount * vuln))
			amount = max(0, amount)

	var def_value = get_buffed_stat("magic_defense", magic_defense) if is_magical else get_buffed_stat("defense", defense)
	def_value = def_value * clampf(defence_scale, 0.0, 1.0)
	var denom = max(1, amount + def_value)
	var actual_damage = int((amount * amount) / float(denom))
	actual_damage = max(1, actual_damage)  # Always at least 1 damage

	# Defending reduces damage by 50%
	if is_defending:
		actual_damage = int(actual_damage * 0.5)

	# Exposed status (from group attacks) increases damage taken by 50%
	if has_status("exposed"):
		actual_damage = int(actual_damage * 1.5)

	# Tick 114: apply the global damage_multiplier from game_constants.
	# Scriptweaver writes this knob to nudge incoming damage globally
	# (player + enemy alike). Pre-fix the constant was set in defaults
	# but no code path read it, so Scriptweaver edits were cosmetic.
	# Defensive pattern matches the tick 109/110/113 multipliers:
	# .get(key, 1.0) + clampf [0.1, 10.0]. Runtime lookup keeps this
	# function preload-safe for unit tests (GameState autoload may
	# not be present in pure-class tests).
	var gs_node: Node = _system("GameState")
	if gs_node and "game_constants" in gs_node:
		var dmg_mult: float = clampf(
			float(gs_node.game_constants.get("damage_multiplier", 1.0)),
			0.1, 10.0)
		actual_damage = int(actual_damage * dmg_mult)
	return actual_damage


## defence_scale: the share of the target's defence this hit meets (a multi-strike attack's strike, see BattleManager._execute_attack).
func take_damage(amount: int, is_magical: bool = false, defence_scale: float = 1.0) -> int:
	"""Apply damage considering defense/magic defense and defending state"""
	if not is_alive:
		return 0
	# Use attack^2 / (attack + defense) formula for smoother scaling
	# Defense reduces damage but never makes it negligible.
	# Bug fix (2026-04-30): clamp `amount` to non-negative and guard the
	# divisor so amount=0 + def_value=0 (possible with 0-power debuff
	# pings or a ProtectAll buff stripping all attack) doesn't divide by
	# zero. The max(1, ...) below would still return 1, but the divide
	# itself emits a Godot error and produces NaN.
	amount = max(0, amount)

	## Tick 442: shared_damage passive — passives.json authors
	## meta_effects.boss_damage_share = 0.5 with description "When
	## controlling a boss, damage is split 50/50 between you and
	## the boss". Pre-fix the meta_effect was decoration only.
	## boss_control_swap (Bossbinder Mind Swap) sets a
	## _mind_swap_controller meta on the target when it adds the
	## mind_swap status; if that controller has shared_damage
	## equipped, redirect that share of the incoming damage to
	## them before the boss's defense reduction. Reentrancy:
	## controller can't ALSO be mid-redirect (their own mind_swap
	## status gates it), and the per-call _in_shared_damage_redirect
	## flag prevents A→B→A infinite recursion if both ever carry
	## the swap.
	if amount > 0 and has_status("mind_swap") and has_meta("_mind_swap_controller") \
			and not (has_meta("_in_shared_damage_redirect") and get_meta("_in_shared_damage_redirect")):
		var ctrl_v: Variant = get_meta("_mind_swap_controller")
		if ctrl_v is Combatant and (ctrl_v as Combatant).is_alive:
			var ctrl: Combatant = ctrl_v as Combatant
			var share: float = ctrl._get_passive_meta_effect_sum("boss_damage_share")
			if share > 0.0:
				var redirect_amount: int = int(round(amount * clampf(share, 0.0, 1.0)))
				if redirect_amount > 0:
					set_meta("_in_shared_damage_redirect", true)
					ctrl.take_damage(redirect_amount, is_magical)
					set_meta("_in_shared_damage_redirect", false)
					amount = max(0, amount - redirect_amount)
					print("[SHARED_DAMAGE] %d redirected to controller %s" % [redirect_amount, ctrl.combatant_name])

	## One owner for the target's side of a hit, so the command menu quotes this instead of stopping at defense.
	var actual_damage: int = damage_preview(amount, is_magical, defence_scale)

	## Tick 386: damage_absorb status converts incoming damage to
	## healing 1:1 while active. Applied by the fill_the_void ability
	## (effect=damage_absorb, duration=2). Pre-fix the effect fell
	## through to push_warning — the ability burned 12 MP for nothing.
	## Duration and absorb_amount both wear it off. A fully absorbed hit
	## returns 0 and the caller skips the die() branch; an OVERFLOWING
	## hit falls through to the normal damage path, death included.
	if has_status("damage_absorb") and actual_damage > 0:
		## 2026-09-10: the ward has a BUDGET (the ability's absorb_amount, parked here as meta by
		## BattleManager). Damage beyond it lands normally in the SAME hit and the status breaks,
		## so a big swing overwhelms the ward instead of being erased by it. No meta = unlimited,
		## the pre-budget rule, kept for any ability authored without the key.
		var budget: int = int(get_meta("_damage_absorb_budget", -1))
		var absorbed: int = actual_damage if budget < 0 else mini(actual_damage, budget)
		var overflow: int = actual_damage - absorbed
		if budget >= 0:
			budget -= absorbed
			set_meta("_damage_absorb_budget", budget)
			if budget <= 0:
				remove_status("damage_absorb")
				remove_meta("_damage_absorb_budget")
		var old_hp_absorb: int = current_hp
		current_hp = min(max_hp, current_hp + absorbed)
		var healed: int = current_hp - old_hp_absorb
		if healed > 0:
			hp_changed.emit(old_hp_absorb, current_hp)
		# Emit status_tick_heal so BattleScene shows the green popup —
		# tagged with "damage_absorb" so the popup label can distinguish.
		if status_tick_heal != null and healed > 0:
			status_tick_heal.emit(healed, "damage_absorb")
		print("%s absorbed %d damage (healed %d)" % [combatant_name, absorbed, healed])
		if overflow <= 0:
			return 0  # no damage taken
		actual_damage = overflow

	var old_hp = current_hp
	current_hp = max(0, current_hp - actual_damage)

	# Spotlight-duel clutch floor (struktured ruling 2026-07-11 msg 2376).
	if current_hp <= 0 and old_hp == max_hp and is_inside_tree():
		var gl_floor: Node = get_tree().root.get_node_or_null("GameLoop")
		if gl_floor and "_spotlight_duel_active" in gl_floor and bool(gl_floor._spotlight_duel_active):
			current_hp = 1
			print("[SPOTLIGHT-FLOOR] %s clutch-survived a full-HP one-shot at 1 HP" % combatant_name)

	# Warden Lens lethal floor (msg 3179). Deliberately the SAME shape as the spotlight floor above — that's the addendum's §4 learning loop made literal: the duel teaches the mechanic, the masterite tests it, the Lens hands it to you. Differences from the duel floor: once per BATTLE (not per full-HP hit), and it fires from ANY hp, not only full — a Warden holder survives one killing blow per fight whatever their HP was. Checked before death_resistance so the guaranteed floor wins over the chance roll rather than wasting it.
	if current_hp <= 0 and not _lens_floor_used and is_inside_tree():
		var ls: Node = get_tree().root.get_node_or_null("LensSystem")
		if ls and ls.has_method("get_lens_meta_effects"):
			var me: Dictionary = ls.get_lens_meta_effects(combatant_name.to_lower().replace(" ", "_"))
			if bool(me.get("lens_lethal_floor", false)):
				current_hp = 1
				_lens_floor_used = true
				print("[LENS-WARDEN] %s endures a killing blow at 1 HP" % combatant_name)

	## Tick 439: death_resistance passive — meta_effects.death_resist
	## _chance gives a roll to survive a killing blow at 1 HP.
	## Pre-fix the passive description claimed "75% chance to survive
	## a killing blow with 1 HP" but no code path read the meta
	## effect — the passive was pure decoration. Only applies on the
	## lethal hit (current_hp went from > 0 to 0) and on a successful
	## chance roll. The clamp at 1 leaves the combatant alive with a
	## sliver of HP, matching the description.
	if current_hp <= 0 and old_hp > 0:
		var resist_chance: float = _get_passive_meta_effect_sum("death_resist_chance")
		if resist_chance > 0.0 and randf() < clampf(resist_chance, 0.0, 1.0):
			current_hp = 1
			print("[DEATH_RESIST] %s survives a killing blow!" % combatant_name)
	# Flip is_alive BEFORE emitting hp_changed so any UI listener (e.g.
	# BattleUIManager.update_character_status) sees the correct state
	# and grays out the member on the lethal hit. Previously the ordering
	# was hp_changed -> die(), so on the last party death the UI sample
	# happened while is_alive was still true — the last member never
	# grayed out.
	if current_hp <= 0:
		is_alive = false
	# Tick 301: guard the emit on actual change. take_damage(0) is a
	# real call path — int-truncation on a 0.5x resistance against
	# 1-damage attacks, or damage_multiplier set to 0 by Scriptweaver,
	# or 100%-block by a passive — each case left old_hp == current_hp
	# but still re-emitted, prompting redundant UI redraws. Matches
	# the ap_changed (tick 286) and heal (tick 288) guard pattern.
	if current_hp != old_hp:
		hp_changed.emit(old_hp, current_hp)

	# Taking damage wakes up sleeping targets
	if has_status("sleep") and actual_damage > 0:
		remove_status("sleep")

	if current_hp <= 0:
		die()

	return actual_damage


## What heal(amount) will add before the max-HP clamp, with no side effect, so a menu can quote it.
func heal_preview(amount: int) -> int:
	"""The whole multiplier chain a heal passes through on the RECEIVER: curse, the
	healing_multiplier dial (tick 114 — Scriptweaver edits scale healing game-wide), and the
	receiver's own passives. One owner, because an item and a spell both arrive here."""
	if not is_alive or amount < 0:
		return 0
	var heal_amount = amount
	if has_status("curse"):
		heal_amount = int(heal_amount * 0.5)

	# Global healing multiplier — defensive pattern matching tick 109/110/113.
	var gs_node: Node = _system("GameState")
	if gs_node and "game_constants" in gs_node:
		var heal_mult: float = clampf(
			float(gs_node.game_constants.get("healing_multiplier", 1.0)),
			0.1, 10.0)
		heal_amount = int(heal_amount * heal_mult)

	## Tick 373: passive healing_multiplier wiring. Pre-fix passive
	## `healing_boost` (data/passives.json: healing_multiplier=1.5) had
	## ZERO effect on healing — PassiveSystem.get_passive_mods
	## accumulated the multiplier into the total_mods dict but
	## Combatant.heal() only read game_constants["healing_multiplier"]
	## (Scriptweaver knob), never the passive's value. Players equipped
	## the passive seeing "+50% healing" in the description and got
	## nothing. Same defensive [0.1, 10.0] clamp as the game_constants
	## read above so a broken passive can't black-hole or runaway
	## healing.
	var heal_ps: Node = _system("PassiveSystem")
	if heal_ps != null:
		var passive_mods: Dictionary = heal_ps.get_passive_mods(self)
		var passive_heal_mult: float = clampf(
			float(passive_mods.get("healing_multiplier", 1.0)),
			0.1, 10.0)
		heal_amount = int(heal_amount * passive_heal_mult)
	return heal_amount


func heal(amount: int) -> int:
	"""Heal HP, returns actual amount healed. Every multiplier lives in heal_preview, which is
	also what the command menu quotes — the number shown and the number added are one computation."""
	if not is_alive:
		return 0

	## Tick 368: reject negative amounts. Pre-fix heal(-30) would
	## silently DRAIN 30 HP via the current_hp = min(max, hp + -30)
	## arithmetic, bypass the damage path entirely (no die() check,
	## no damage_dealt signal, no shake/popup), then return -30 — the
	## caller would emit healing_done(target, -30) producing a misleading
	## "+(-30) HP!" popup. A typo'd ability/item or Scriptweaver edit
	## with negative heal would silently exploit this.
	if amount < 0:
		push_warning("[Combatant] heal() called with negative amount %d on %s — refused, returning 0 (use take_damage for HP loss)" % [amount, combatant_name])
		return 0

	## One owner for every factor: BattleManager quotes this instead of replicating it.
	var heal_amount: int = heal_preview(amount)

	var old_hp = current_hp
	current_hp = min(max_hp, current_hp + heal_amount)
	var healed = current_hp - old_hp
	# Tick 288: emit hp_changed only on actual change. Pre-fix heal()
	# fired hp_changed even when current_hp was already at max_hp (the
	# clamp pinned it; healed = 0). UI listeners then ran the redraw
	# path uselessly. Matches tick-286 ap_changed guard pattern.
	if healed != 0:
		hp_changed.emit(old_hp, current_hp)
	return healed


func restore_mp(amount: int) -> int:
	"""Restore MP, returns actual amount restored"""
	if not is_alive:
		return 0
	## Tick 368: same negative-amount guard as heal() above. Pre-fix
	## restore_mp(-15) silently drained 15 MP and returned -15 — caller
	## would emit healing_done(target, -15) producing a misleading
	## negative-amount popup. Use spend_mp for legitimate MP drain.
	if amount < 0:
		push_warning("[Combatant] restore_mp() called with negative amount %d on %s — refused, returning 0 (use spend_mp for MP drain)" % [amount, combatant_name])
		return 0
	var old_mp = current_mp
	current_mp = min(max_mp, current_mp + amount)
	return current_mp - old_mp


func spend_mp(amount: int) -> bool:
	"""Try to spend MP, returns false if insufficient"""
	if not is_alive:
		return false
	## Tick 370: refuse negative amounts. Pre-fix spend_mp(-5) returned
	## true (`current_mp < -5` is always false for non-negative MP)
	## then ran `current_mp -= -5`, GRANTING 5 MP through the spend
	## path and bypassing max_mp clamp. Callers using the bool return
	## as "MP cost paid?" gate would let a character cast for free AND
	## gain MP — beyond max_mp, even. Symmetric with tick 368's
	## restore_mp guard and tick 369's spend_ap guard. Use restore_mp
	## for legitimate MP gain (it clamps to max_mp correctly).
	if amount < 0:
		push_warning("[Combatant] spend_mp() called with negative amount %d on %s — refused, returning false (use restore_mp for MP gain)" % [amount, combatant_name])
		return false
	if current_mp < amount:
		return false
	current_mp -= amount
	return true


func die() -> void:
	"""Handle death"""
	# Tick 283: emit hp_changed alongside died IF current_hp wasn't
	# already 0. Pre-fix die() was called from BattleManager's
	# PERMAKILL ability path with no hp_changed signal — so UI
	# listeners (BattleUIManager) updating the HP bar via hp_changed
	# never saw the lethal drop. The bar stayed at the pre-permakill
	# HP value until the next unrelated event triggered a redraw.
	#
	# The guard avoids double-emit on the take_damage → die() path
	# (take_damage already emits hp_changed before calling die at
	# its line ~242). Matches take_damage's is_alive-before-emit
	# ordering so UI listeners see the post-death state on the
	# sample tick.
	var old_hp = current_hp
	is_alive = false
	current_hp = 0
	if old_hp != 0:
		hp_changed.emit(old_hp, current_hp)
	died.emit()


## Whether revive() will actually land. Derived from revive_preview so the predicate and the HP it
## quotes cannot drift — six consumers called revive() blind and announced success regardless.
func can_be_revived() -> bool:
	return revive_preview() > 0


## HP revive(hp_amount) would land, with no side effect; 0 when revive() refuses (permakilled). The menu quotes this.
func revive_preview(hp_amount: int = 0) -> int:
	if "permakilled" in status_effects:
		return 0
	if hp_amount > 0:
		return min(hp_amount, max(1, max_hp))
	return max(1, max_hp / 2)  # Ensure minimum 1 HP


func revive(hp_amount: int = 0) -> void:
	"""Revive with specified HP (or 50% max if not specified)"""
	## Tick 421: refuse revive when permakilled. The permakilled status
	## is the canonical "this PC cannot come back" marker — set by the
	## permanent_death meta_effect (tick 354) AND by the
	## can_cause_permadeath flag enforcement (this tick). Pre-fix
	## Phoenix Down / revive abilities silently brought permakilled
	## PCs back, defeating the "HIGH RISK" design promise of the
	## permanent_death ability and the permadeath_reaper monster.
	if "permakilled" in status_effects:
		print("[REVIVE] refused — %s is permakilled" % combatant_name)
		return
	is_alive = true
	current_hp = revive_preview(hp_amount)
	hp_changed.emit(0, current_hp)


## MRU tracking — push an ability to the front of the recent list, dedupe, cap at MRU_SIZE
func record_ability_use(ability_id: String) -> void:
	if ability_id == "":
		return
	# Pinned abilities don't pollute the MRU list
	if ability_id in pinned_abilities:
		return
	if ability_id in recent_abilities:
		recent_abilities.erase(ability_id)
	recent_abilities.push_front(ability_id)
	if recent_abilities.size() > MRU_SIZE:
		recent_abilities.resize(MRU_SIZE)


## Returns the abilities to show in the top-level quick-access slots:
## pins first (in pin order), then MRU fills any remaining slots.
## A job change keeps the lists, but a shortcut the character can no longer cast is skipped so the bar does not offer a turn that fizzles. Switching back surfaces it again.
func get_quick_slot_abilities(num_slots: int = MRU_SIZE) -> Array[String]:
	var result: Array[String] = []
	for ability_id in pinned_abilities:
		if result.size() >= num_slots:
			break
		if not knows_ability(ability_id):
			continue
		result.append(ability_id)
	for ability_id in recent_abilities:
		if result.size() >= num_slots:
			break
		if ability_id in result or not knows_ability(ability_id):
			continue
		result.append(ability_id)
	return result


## Status effects
func add_status(status: String, duration: int = 3) -> void:
	# Round-start ticks before anyone acts, so a fresh Shadow Step must survive that one tick to reach the swing it promised.
	if status == "shadow_step":
		set_meta("_shadow_step_unswung", true)
	# Tick 285: refresh duration when re-applying the same status.
	# Pre-fix this was a silent no-op when the status already existed —
	# the player couldn't extend a beneficial DOT (regen) or refresh
	# a debuff. Inconsistent with add_buff/add_debuff which both
	# refresh on re-apply. status_added.emit fires only on the
	# first add (UI doesn't need a "refresh" notification — the
	# status icon is already showing).
	if status in status_effects:
		status_durations[status] = duration
		print("%s refreshed status: %s (%d turns)" % [combatant_name, status, duration])
		return
	status_effects.append(status)
	status_durations[status] = duration
	status_added.emit(status)
	print("%s gained status: %s (%d turns)" % [combatant_name, status, duration])


func remove_status(status: String) -> void:
	if status == "shadow_step" and has_meta("_shadow_step_unswung"):
		remove_meta("_shadow_step_unswung")
	if status in status_effects:
		status_effects.erase(status)
		status_durations.erase(status)
		status_removed.emit(status)


## A swing already happened, so the next round-start tick spends a one-turn step. The status stays until that tick.
func note_shadow_step_swung() -> void:
	if has_status("shadow_step") and has_meta("_shadow_step_unswung"):
		remove_meta("_shadow_step_unswung")


## Drop per-battle ailments. Permadeath stays, at duration -1, so the next fight's Raise still refuses.
func clear_transient_statuses() -> void:
	var keep_permadeath := has_status("permakilled")
	status_effects.clear()
	status_durations.clear()
	if keep_permadeath:
		status_effects.append("permakilled")
		status_durations["permakilled"] = -1


## Authored effect names that LAND under a different key — BattleManager aliases these at apply.
## A rule names the authored word (the ability says Burn), so the rule side must resolve before it
## matches, or the rule can never fire. Parity with the applier is asserted by test.
const STATUS_ALIASES := {
	"freeze": "stun",
	"burn": "burning",
	"amplify_poison": "festered",
	"memory_leak_status": "memory_leak",
	"ability_silence": "silence",
}


## Strips every active buff and any positive STATUS; returns how many it cleared. Lives here
## because this class owns both, so BOTH engines call one definition instead of keeping twins.
## "Positive" is an inclusion list, never an exclusion — a new debuff cannot make dispel remove it.
const DISPELLABLE_POSITIVE_STATUSES := [
	"barrier", "invisible", "evasion", "reflect",
	"physical_reflect", "prismatic_reflect", "magic_block",
	"regen",
]


## Front Line / Back Row: the bonus is a buff and the penalty is a debuff. A strip that takes only the buff leaves the row as a pure penalty.
static func is_formation_stance(entry: Dictionary) -> bool:
	return str(entry.get("effect", "")).begins_with("formation_")


func detach_formation_stances() -> Array[Dictionary]:
	var kept: Array[Dictionary] = []
	for i in range(active_buffs.size() - 1, -1, -1):
		if is_formation_stance(active_buffs[i]):
			kept.append(active_buffs[i])
			active_buffs.remove_at(i)
	kept.reverse()
	return kept


func restore_formation_stances(kept: Array) -> void:
	for entry in kept:
		if entry is Dictionary:
			active_buffs.append(entry)


func dispel() -> int:
	var stances := detach_formation_stances()
	var cleared: int = active_buffs.size()
	active_buffs.clear()
	restore_formation_stances(stances)
	for st in DISPELLABLE_POSITIVE_STATUSES:
		if has_status(st):
			remove_status(st)
			cleared += 1
	if cleared > 0:
		recalculate_stats()
	return cleared


## Resolve a rule-supplied status name to the key the engine actually stores.
static func resolve_status_alias(status_name: String) -> String:
	return str(STATUS_ALIASES.get(status_name, status_name))


func has_status(status: String) -> bool:
	return status in status_effects


## These count actions they control, not round-start ticks. The tick runs before anyone acts, so a 1-point hold fell off before it could matter.
const ACTION_CLOCK_STATUSES: Array[String] = [
	"stun", "charm", "sleep", "confuse", "fear", "pacify", "silence", "cannot_act",
]

## Locks that replace a committed pooled strike. Fear still swings; pacify and silence are not strikes.
const GROUP_ACTION_LOCKS: Array[String] = ["stun", "cannot_act", "sleep", "confuse", "charm"]


## One point of an action-clock status. Stun inlines the same arithmetic; the rest call this.
func spend_action_clock(status: String) -> void:
	if not has_status(status):
		return
	var remaining: int = int(status_durations.get(status, 1))
	if remaining <= 1:
		remove_status(status)
	else:
		status_durations[status] = remaining - 1


## True when this combatant cannot join a strike the party already committed. Break rolls match the personal skip.
func forfeit_committed_action() -> bool:
	if has_status("stun"):
		spend_action_clock("stun")
		return true
	if has_status("cannot_act"):
		spend_action_clock("cannot_act")
		return true
	if has_status("sleep"):
		if randf() < 0.3:
			remove_status("sleep")
			return false
		spend_action_clock("sleep")
		return true
	if has_status("confuse"):
		if randf() < 0.4:
			remove_status("confuse")
			return false
		spend_action_clock("confuse")
		return true
	if has_status("charm"):
		if randf() < 0.35:
			remove_status("charm")
			return false
		spend_action_clock("charm")
		return true
	return false


static func control_lock_label(status: String) -> String:
	match status:
		"stun":
			return "stunned"
		"cannot_act":
			return "unable to act"
		"sleep":
			return "asleep"
		"confuse":
			return "confused"
		"charm":
			return "charmed"
		_:
			return status


## Silence, pacify, and a fear that did not skip: the action already read the status. Spend one point now.
func spend_restriction_clocks() -> void:
	spend_action_clock("silence")
	spend_action_clock("pacify")
	spend_action_clock("fear")


## Tick 439: sum a passive meta_effect across equipped_passives.
## Used by take_damage's death_resistance check (death_resist_chance
## meta_effect) but designed generically so future passive
## meta_effects (encounter_skip_chance, boss_damage_share, etc.) can
## reuse it. Returns 0.0 when PassiveSystem autoload isn't present
## (tests, preload context). Sums across all sources so a future
## stacked-passive build adds them.
func _get_passive_meta_effect_sum(key: String) -> float:
	if equipped_passives.is_empty():
		return 0.0
	var tree: SceneTree = get_tree() if has_method("get_tree") else null
	var ps: Node = tree.root.get_node_or_null("PassiveSystem") if tree else null
	if ps == null or not ps.has_method("get_passive"):
		return 0.0
	var total: float = 0.0
	for passive_id in equipped_passives:
		var passive: Dictionary = ps.get_passive(str(passive_id))
		if passive.is_empty():
			continue
		var me: Variant = passive.get("meta_effects", {})
		if not (me is Dictionary):
			continue
		total += float(me.get(key, 0.0))
	return total


## Buffs and Debuffs
func add_buff(effect: String, stat: String, modifier: float, duration: int, class_tag: String = "") -> void:
	"""Add a temporary buff. Refreshes duration if same effect exists; upgrades modifier if stronger. Optional class_tag groups semantically-related buffs (e.g. reprisal) for shared visual/AI reads without renaming the display effect (cowir-sprites msg 2462)."""
	for existing in active_buffs:
		if existing["effect"] == effect:
			existing["remaining_turns"] = duration
			existing["duration"] = duration
			if modifier > existing["modifier"]:
				existing["modifier"] = modifier
			if class_tag != "":
				existing["class"] = class_tag
			print("%s refreshed %s (%.1fx %s for %d turns)" % [combatant_name, effect, existing["modifier"], stat, duration])
			return
	var buff = {
		"effect": effect,
		"stat": stat,
		"modifier": modifier,
		"duration": duration,
		"remaining_turns": duration,
		"class": class_tag,
	}
	active_buffs.append(buff)
	buff_changed.emit(stat, 1, true)
	print("%s gained %s (%.1fx %s for %d turns)" % [combatant_name, effect, modifier, stat, duration])


func add_debuff(effect: String, stat: String, modifier: float, duration: int) -> void:
	"""Add a temporary debuff. Refreshes duration if same effect exists; upgrades to stronger (lower) modifier."""
	# Curator Lens debuff resist (msg 3179): shortens incoming debuffs rather than blocking them, so the Lens never produces a silent nothing-happened — the debuff still lands and still reads in the log, it just runs out sooner. Blocking outright would make a resisted debuff indistinguishable from a bug.
	if duration > 1 and is_inside_tree():
		var ls: Node = get_tree().root.get_node_or_null("LensSystem")
		if ls and ls.has_method("get_lens_meta_effects"):
			var lme: Dictionary = ls.get_lens_meta_effects(combatant_name.to_lower().replace(" ", "_"))
			var resist: float = float(lme.get("lens_debuff_resist", 0.0))
			if resist > 0.0:
				duration = maxi(1, int(round(float(duration) * (1.0 - resist))))
	for existing in active_debuffs:
		if existing["effect"] == effect:
			existing["remaining_turns"] = duration
			existing["duration"] = duration
			if modifier < existing["modifier"]:
				existing["modifier"] = modifier
			print("%s refreshed %s (%.1fx %s for %d turns)" % [combatant_name, effect, existing["modifier"], stat, duration])
			return
	var debuff = {
		"effect": effect,
		"stat": stat,
		"modifier": modifier,
		"duration": duration,
		"remaining_turns": duration
	}
	active_debuffs.append(debuff)
	buff_changed.emit(stat, -1, true)
	print("%s suffered %s (%.1fx %s for %d turns)" % [combatant_name, effect, modifier, stat, duration])


## Vulnerability stacking helper (msg 2485 Warden's Key crescendo). Unlike add_debuff (which refreshes duration and only upgrades to a stronger modifier), this ADDS `delta` to the existing modifier — semantic of "each crack widens the wound." Uses stat="incoming_damage" which get_incoming_damage_multiplier reads to amplify take_damage. Unclamped — the base×0.25 stat floor doesn't apply because this doesn't go through _get_effective_stat.
func add_stacking_vulnerability(effect: String, delta: float, duration: int) -> void:
	for existing in active_debuffs:
		if existing["effect"] == effect:
			existing["modifier"] = float(existing.get("modifier", 0.0)) + delta
			existing["remaining_turns"] = duration
			existing["duration"] = duration
			print("%s: %s stacks to +%.0f%% incoming damage" % [combatant_name, effect, existing["modifier"] * 100.0])
			return
	var vuln = {
		"effect": effect,
		"stat": "incoming_damage",
		"modifier": delta,
		"duration": duration,
		"remaining_turns": duration,
	}
	active_debuffs.append(vuln)
	print("%s: %s applied — +%.0f%% incoming damage" % [combatant_name, effect, delta * 100.0])


## Total incoming-damage multiplier — 1.0 baseline plus the sum of all active_debuffs where stat=="incoming_damage". Consulted at take_damage's pre-defense stage to amplify raw amount. Additive stacking is the whole point (each Warden crack widens the wound; two independent vulnerability effects would still stack cleanly).
func get_incoming_damage_multiplier() -> float:
	var total: float = 1.0
	for d in active_debuffs:
		if str(d.get("stat", "")) == "incoming_damage":
			total += float(d.get("modifier", 0.0))
	return total


func get_buffed_stat(stat_name: String, base_value: int) -> int:
	"""Get stat value with buffs/debuffs applied. Clamped to [25%, 400%] of base, minimum 1."""
	var final_value = float(base_value)

	# Apply buffs
	for buff in active_buffs:
		if buff["stat"] == stat_name:
			final_value *= buff["modifier"]

	# Apply debuffs
	for debuff in active_debuffs:
		if debuff["stat"] == stat_name:
			final_value *= debuff["modifier"]

	# Cap: buffs can at most 4x a stat, debuffs can at most reduce to 25%
	final_value = clampf(final_value, base_value * 0.25, base_value * 4.0)
	# Minimum 1 only if base stat is positive (defense=0 should stay 0)
	if base_value > 0:
		return maxi(1, int(final_value))
	return int(final_value)


func update_buff_durations() -> void:
	"""Decrease buff/debuff durations, remove expired ones"""
	# Process damage-over-time effects
	# Same ordering fix as take_damage(): flip is_alive BEFORE emitting
	# hp_changed so UI listeners see the correct state on the lethal tick
	# and can gray the sprite in a single pass.
	## Tick 143: status-effect ticks fire status_tick_damage /
	## status_tick_heal so BattleScene can spawn a popup. Pre-fix
	## only hp_changed fired — UI updated the HP bar but never
	## showed the floating number, so status ticks felt invisible.
	if "poison" in status_effects and is_alive:
		## Tick 380: festered status doubles poison damage. Applied by
		## the fester ability (effect="amplify_poison"). Festered alone
		## does nothing — it amplifies poison ticks when both are
		## active. Stays in status_effects independently so a
		## festered-then-poison combo (apply fester first, then poison)
		## also amplifies, rewarding strategic ordering.
		var poison_damage = max(1, int(max_hp * 0.05))  # 5% max HP per turn
		if "festered" in status_effects:
			poison_damage *= 2
		var old_hp_poison = current_hp
		current_hp = max(0, current_hp - poison_damage)
		if current_hp <= 0:
			is_alive = false
		# Tick 302: guard the emit on actual change. Parity with regen
		# below (line ~511) which already gated on healed > 0.
		# Spurious-emit cases: current_hp was already 0 entering the
		# tick (alive-but-at-zero window from a mid-tick revive race),
		# or max_hp == 0 → max(0, 0-1) == 0 (boss with zeroed max_hp).
		if current_hp != old_hp_poison:
			hp_changed.emit(old_hp_poison, current_hp)
			status_tick_damage.emit(poison_damage, "poison")
			print("%s takes %d poison damage!" % [combatant_name, poison_damage])
		if current_hp <= 0:
			die()

	if "burning" in status_effects and is_alive:
		var burn_damage = max(1, int(max_hp * 0.08))  # 8% max HP per turn (fire burns harder than poison)
		var old_hp_burn = current_hp
		current_hp = max(0, current_hp - burn_damage)
		if current_hp <= 0:
			is_alive = false
		# Tick 302: same parity guard as poison above.
		if current_hp != old_hp_burn:
			hp_changed.emit(old_hp_burn, current_hp)
			status_tick_damage.emit(burn_damage, "burn")
			print("%s takes %d burn damage!" % [combatant_name, burn_damage])
		if current_hp <= 0:
			die()

	## Tick 379: lightning DOT — applied by static_field ability.
	## Pre-fix the status was authored but no consumer ticked damage;
	## now mirrors the poison/burn shape at 4% max_hp per turn (lighter
	## than burn's 8% and poison's 5% — static feels like persistent
	## zaps, not a sear). Same lethal-tick guard ordering as the
	## sister DOTs above so a static-kill grays the sprite cleanly.
	if "static" in status_effects and is_alive:
		var static_damage = max(1, int(max_hp * 0.04))
		var old_hp_static = current_hp
		current_hp = max(0, current_hp - static_damage)
		if current_hp <= 0:
			is_alive = false
		if current_hp != old_hp_static:
			hp_changed.emit(old_hp_static, current_hp)
			status_tick_damage.emit(static_damage, "static")
			print("%s takes %d static damage!" % [combatant_name, static_damage])
		if current_hp <= 0:
			die()

	## Tick 383: memory_leak DOT — applied by memory_leak ability.
	## Pre-fix the status was authored but had no consumer (the cast
	## landed 0.5x upfront damage but the advertised 4-turn DOT was
	## silently dropped). 3% max_hp per turn — lighter than burn/poison/
	## static because memory_leak already has upfront damage and lasts
	## a full 4 turns by default (12% total). Mirror lethal-tick guard
	## ordering of the sister DOTs above.
	if "memory_leak" in status_effects and is_alive:
		var leak_damage = max(1, int(max_hp * 0.03))
		var old_hp_leak = current_hp
		current_hp = max(0, current_hp - leak_damage)
		if current_hp <= 0:
			is_alive = false
		if current_hp != old_hp_leak:
			hp_changed.emit(old_hp_leak, current_hp)
			status_tick_damage.emit(leak_damage, "memory_leak")
			print("%s takes %d memory_leak damage!" % [combatant_name, leak_damage])
		if current_hp <= 0:
			die()

	# Process heal-over-time effects
	if "regen" in status_effects and is_alive:
		## Tick 436: read the authored regen_per_turn override stored
		## on meta when the regen status was applied (BattleManager
		## "regen" support arm). Falls back to the 5%-max-hp default
		## when no override is set — keeps existing regen-applying
		## abilities (regen as a buff effect from non-regenerate
		## sources) at their original feel.
		var override_amount: int = int(get_meta("_regen_per_turn", 0)) if has_method("get_meta") else 0
		var regen_heal: int = max(1, override_amount) if override_amount > 0 else max(1, int(max_hp * 0.05))
		var old_hp = current_hp
		current_hp = min(max_hp, current_hp + regen_heal)
		var healed = current_hp - old_hp
		if healed > 0:
			hp_changed.emit(old_hp, current_hp)
			status_tick_heal.emit(healed, "regen")
			print("%s regenerates %d HP!" % [combatant_name, healed])
		if current_hp <= 0:
			die()

	# Tick down status effect durations. Action-clock statuses are excluded: this tick runs BEFORE the next action, and that action spends the point.
	var expired_statuses: Array[String] = []
	for status in status_durations:
		if str(status) in ACTION_CLOCK_STATUSES:
			continue
		# The first tick after a fresh step is the boundary before the swing, so it does not spend the turn. A swing clears the flag, so a step-and-strike in one round still ends on the next tick.
		if str(status) == "shadow_step" and has_meta("_shadow_step_unswung"):
			remove_meta("_shadow_step_unswung")
			continue
		if status_durations[status] > 0:  # -1 = permanent
			status_durations[status] -= 1
			if status_durations[status] <= 0:
				expired_statuses.append(status)
	for status in expired_statuses:
		remove_status(status)
		print("%s's %s wore off" % [combatant_name, status])

	# Update buffs
	for i in range(active_buffs.size() - 1, -1, -1):
		active_buffs[i]["remaining_turns"] -= 1
		if active_buffs[i]["remaining_turns"] <= 0:
			print("%s's %s wore off" % [combatant_name, active_buffs[i]["effect"]])
			var lapsed_stat := str(active_buffs[i].get("stat", ""))
			active_buffs.remove_at(i)
			buff_changed.emit(lapsed_stat, 1, false)

	# Update debuffs
	for i in range(active_debuffs.size() - 1, -1, -1):
		active_debuffs[i]["remaining_turns"] -= 1
		if active_debuffs[i]["remaining_turns"] <= 0:
			print("%s's %s wore off" % [combatant_name, active_debuffs[i]["effect"]])
			var lapsed_stat := str(active_debuffs[i].get("stat", ""))
			active_debuffs.remove_at(i)
			buff_changed.emit(lapsed_stat, -1, false)

	# Update doom counter. Gate on is_alive so a doomed combatant who died
	# earlier in this same update_buff_durations pass (poison / burn lethal
	# tick) doesn't tick doom AGAIN and re-fire died(). Each is_alive guard
	# in the DoT blocks above already prevents the lethal-by-poison ->
	# lethal-by-burn cascade; this is the same defense for doom.
	if doom_counter > 0 and is_alive:
		doom_counter -= 1
		doom_ticked.emit(doom_counter)
		if doom_counter == 0:
			print("%s succumbs to Death Sentence!" % combatant_name)
			die()


## Pyrroth's Ember Brand (struktured 2026-11-30): the marked hero's next fire hit lands double, then the mark is spent.
const EMBER_BRAND := "ember_brand"
const EMBER_BRAND_ELEMENT := "fire"
const EMBER_BRAND_MULT := 2.0


## Elemental damage
func calculate_elemental_modifier(element: String) -> float:
	"""Calculate damage multiplier based on elemental affinity"""
	if element.is_empty():
		return 1.0
	var brand: float = EMBER_BRAND_MULT if element == EMBER_BRAND_ELEMENT and has_status(EMBER_BRAND) else 1.0

	if element in elemental_immunities:
		return 0.0
	elif element in elemental_weaknesses:
		return 1.5 * brand
	elif element in elemental_resistances:
		return 0.5 * brand

	return 1.0 * brand


## A fire hit that landed spends the brand. Called after the hit, never from a preview.
func spend_ember_brand(element: String) -> bool:
	if element != EMBER_BRAND_ELEMENT or not has_status(EMBER_BRAND):
		return false
	remove_status(EMBER_BRAND)
	return true


func take_elemental_damage(base_damage: int, element: String) -> int:
	"""Take damage with elemental modifier"""

	## Tick 443: <element>_absorb meta_effect (passives.json).
	## undead_affinity authors meta_effects.dark_absorb = true with
	## description "+40% dark damage, heal from dark attacks", but
	## pre-fix the field was decoration — dark hits chewed HP just
	## like any other element. Generic by element so future
	## fire_absorb / ice_absorb passives (e.g. dragon attunement
	## sets) drop in with no new wire. Conversion is 1:1 (the full
	## base damage becomes healing) so the absorb feels like a
	## reward, not a soft resist. Heal goes through hp_changed +
	## status_tick_heal so the green popup labels the source.
	if not element.is_empty() and _absorbs_element(element):
		var heal_amount: int = max(1, base_damage)
		var old_hp_abs: int = current_hp
		current_hp = min(max_hp, current_hp + heal_amount)
		var healed: int = current_hp - old_hp_abs
		if healed > 0:
			hp_changed.emit(old_hp_abs, current_hp)
			if status_tick_heal != null:
				status_tick_heal.emit(healed, "absorb_" + element)
		print("%s absorbs %d %s damage!" % [combatant_name, healed, element])
		return 0

	var elemental_mod = calculate_elemental_modifier(element)

	## Tick 460: equipment.json special_effects.<element>_resistance.
	## bone_armor (dark_resistance) and dragon_mail (fire_resistance)
	## author the flag, but pre-tick no code read it — the dragon's
	## namesake protection was decoration. Walk the three equipment
	## slots via the BattleManager helper from tick 457 by reaching
	## through the scene tree (Combatant doesn't carry the helper
	## directly). Halve the elemental_mod on a hit so the equipment
	## stacks multiplicatively with the Combatant's existing
	## elemental_resistances list (a piece + a list entry → 0.25x).
	if _has_equipment_resistance(element):
		elemental_mod *= 0.5

	var actual_damage = int(base_damage * elemental_mod)
	if elemental_mod > 0.0:
		spend_ember_brand(element)

	if elemental_mod == 0.0:
		print("%s is immune to %s!" % [combatant_name, element])
		return 0
	elif elemental_mod > 1.0:
		print("It's super effective!")
	elif elemental_mod < 1.0:
		print("%s resists %s" % [combatant_name, element])

	return take_damage(actual_damage, true)


## Tick 460: generic check for an <element>_resistance entry on any
## of the combatant's three equipment slots. Returns false cleanly
## when EquipmentSystem isn't available (tests, preload). Bool-
## authored values come through float(true) = 1.0 so the > 0.0
## comparison catches both bool and numeric authoring.
func _has_equipment_resistance(element: String) -> bool:
	if element.is_empty():
		return false
	var tree: SceneTree = get_tree() if has_method("get_tree") else null
	var es: Node = tree.root.get_node_or_null("EquipmentSystem") if tree else null
	if es == null:
		return false
	var key: String = element + "_resistance"
	if equipped_weapon != "" and es.has_method("get_weapon"):
		var w: Dictionary = es.get_weapon(equipped_weapon)
		var w_se: Variant = w.get("special_effects", {})
		if w_se is Dictionary and float(w_se.get(key, 0.0)) > 0.0:
			return true
	if equipped_armor != "" and es.has_method("get_armor"):
		var a: Dictionary = es.get_armor(equipped_armor)
		var a_se: Variant = a.get("special_effects", {})
		if a_se is Dictionary and float(a_se.get(key, 0.0)) > 0.0:
			return true
	if equipped_accessory != "" and es.has_method("get_accessory"):
		var ac: Dictionary = es.get_accessory(equipped_accessory)
		var ac_se: Variant = ac.get("special_effects", {})
		if ac_se is Dictionary and float(ac_se.get(key, 0.0)) > 0.0:
			return true
	return false


## Tick 443: generic elemental absorb gate. <element>_absorb keys
## in passive meta_effects (e.g. dark_absorb on undead_affinity)
## convert damage of that element to healing. Bool-authored values
## come through _get_passive_meta_effect_sum as 1.0 via float(true).
func _absorbs_element(element: String) -> bool:
	if element.is_empty():
		return false
	return _get_passive_meta_effect_sum(element + "_absorb") > 0.0


## Permanent injuries (meta mechanic)
func apply_permanent_injury(injury: Dictionary) -> void:
	"""Apply a permanent stat penalty that persists across saves"""
	permanent_injuries.append(injury)

	if injury.has("stat"):
		var stat = injury["stat"]
		var penalty = injury.get("penalty", 0)

		match stat:
			"max_hp":
				max_hp = max(1, max_hp - penalty)
				# Tick 284: emit hp_changed when the clamp actually drops
				# current_hp. Pre-fix permanent injury silently reduced
				# current_hp below max_hp's new ceiling — UI HP bars
				# didn't refresh until the next take_damage / heal /
				# scene reload sampled the value.
				var old_hp_inj: int = current_hp
				current_hp = min(current_hp, max_hp)
				if current_hp != old_hp_inj:
					hp_changed.emit(old_hp_inj, current_hp)
			"attack":
				attack = max(1, attack - penalty)
			"defense":
				defense = max(1, defense - penalty)
			"magic":
				magic = max(1, magic - penalty)
			"magic_defense":
				magic_defense = max(1, magic_defense - penalty)
			"speed":
				speed = max(1, speed - penalty)
			"max_mp":
				# Tick 287: max_mp injury support + clamp emit.
				# Pre-fix not in INJURY_TYPES (BattleManager:3479) but
				# Scriptweaver / custom paths could request it — the
				# match's lack of a branch silently no-op'd. Now mirrors
				# the max_hp clamp logic (no mp_changed signal exists;
				# UI polls current_mp via update_character_status).
				max_mp = max(0, max_mp - penalty)
				current_mp = min(current_mp, max_mp)
			_:
				# Tick 287: surface unknown injury stats. Pre-fix any
				# typo'd or new-stat injury (e.g. "luck" before it was
				# added) silently consumed the permanent_injuries slot
				# without applying its penalty — UI showed the injury
				# in the list but the player's stats were unchanged.
				push_warning("[Combatant] apply_permanent_injury: unknown stat '%s' — no penalty applied, injury still recorded in list (Scriptweaver typo? new stat needing a match arm?)" % stat)


## Turn management
func start_turn() -> void:
	"""Called at the start of this combatant's turn"""
	is_defending = false


func end_turn() -> void:
	"""Called at the end of this combatant's turn"""
	update_buff_durations()


func reset_for_new_round() -> void:
	"""Reset per-round state"""
	is_defending = false


## Utility
func get_hp_percentage() -> float:
	if max_hp <= 0:
		return 0.0
	return float(current_hp) / float(max_hp) * 100.0


func get_mp_percentage() -> float:
	if max_mp <= 0:
		return 0.0
	return float(current_mp) / float(max_mp) * 100.0


func to_dict() -> Dictionary:
	"""Serialize combatant state for saving.
	Bug fix (2026-04-30): expanded to include job, secondary_job, level/exp,
	equipment, inventory, and learned_passives. Previously these were missing,
	so any save → load cycle reset characters to fresh defaults at level 1
	with starter equipment. _sync_party_to_game_state in GameLoop.gd was also
	updated to call this function instead of synthesizing 5 fields by hand."""
	var data: Dictionary = {
		"name": combatant_name,
		"max_hp": max_hp,
		"max_mp": max_mp,
		"current_hp": current_hp,
		"current_mp": current_mp,
		"current_ap": current_ap,
		"attack": attack,
		"defense": defense,
		"magic": magic,
		"magic_defense": magic_defense,
		"stat_scale": STAT_SCALE,
		"level_ladder": LEVEL_LADDER,
		"speed": speed,
		"job_level": job_level,
		"job_exp": job_exp,
		"status_effects": status_effects.duplicate(),
		## The damage_absorb ward's remaining BUDGET. Same family as the tick-151 bug directly below:
		## a status that survives save/load and rewind while the thing BOUNDING it does not comes
		## back unbounded. Here "no budget" legitimately means unlimited, so losing it restores the
		## exact defect the budget exists to stop — silently, and only through a Time Mage snapshot.
		"damage_absorb_budget": int(get_meta("_damage_absorb_budget", -1)),
		## Tick 151: serialize the per-status duration counter. Pre-fix
		## status_effects survived save/load (and rewind) but
		## status_durations did not — so any poison/burn/etc that was
		## active during a Time Mage rewind survived the snapshot but
		## had no tick-down counter, becoming effectively permanent.
		## status_durations is iterated in update_status_durations
		## (line ~474); an empty dict skips the loop entirely.
		"status_durations": status_durations.duplicate(),
		## Tick 152: serialize buff/debuff arrays so a Time Mage
		## mid-battle rewind preserves them. Pre-fix only status_effects
		## persisted across snapshot — buffs/debuffs disappeared on
		## rewind, leaving the combatant in a weaker/stronger state
		## than the snapshot moment. Less catastrophic than the
		## status_durations gap (tick 151) since these clear at battle
		## end naturally, but still wrong for the rewind use-case.
		"active_buffs": active_buffs.duplicate(true),
		"active_debuffs": active_debuffs.duplicate(true),
		"permanent_injuries": permanent_injuries.duplicate(),
		"is_alive": is_alive,
		"learned_abilities": learned_abilities.duplicate(),
		"purchased_abilities": purchased_abilities.duplicate(),
		"ability_folders": ability_folders.duplicate(true),
		"job_profiles": job_profiles.duplicate(true),
		"secondary_job_id": secondary_job_id,
		"equipped_weapon": equipped_weapon,
		"equipped_armor": equipped_armor,
		"equipped_accessory": equipped_accessory,
		"learned_passives": learned_passives.duplicate(),
		"equipped_passives": equipped_passives.duplicate(),
		"inventory": inventory.duplicate(),
		"doom_counter": doom_counter,
		"pinned_abilities": pinned_abilities.duplicate(),
		"recent_abilities": recent_abilities.duplicate(),
		"autobattle_locked": autobattle_locked,
		"player_trust": player_trust,
	}
	# The tavern piano and the portrait read this. It used to live only on the live Combatant.
	if customization != null and customization.has_method("to_dict"):
		data["customization"] = customization.to_dict()
	# Job is a Dictionary; only its id is stable across runs (the full dict
	# is reconstructed via JobSystem.assign_job in restore).
	if job and job is Dictionary:
		data["job_id"] = job.get("id", "")
	# Synthetic fields for save-slot UI (legacy "level" key, hp pair).
	data["level"] = job_level
	data["job"] = data.get("job_id", "")
	data["hp"] = current_hp
	return data


func from_dict(data: Dictionary) -> void:
	"""Restore combatant state from saved data"""
	## Tick 157: int() coerce + clamp on all scalar stat fields.
	## JSON.parse returns numerics as float; typed-int fields would
	## auto-truncate, but explicit coerce + clamp catches save
	## corruption (negative HP, AP out of [-4, 4] range, level 0,
	## current_hp > max_hp from an interrupted save). Load order
	## matters: max_hp / max_mp loaded BEFORE current_hp / current_mp
	## so the cap-clamp uses the just-loaded max, not the default.
	if data.has("name"):
		combatant_name = data["name"]
	# A saved nature wins. A file that predates the key gets the New Game nature for the five starters only.
	if data.has("customization") and data["customization"] is Dictionary:
		customization = CharacterCustomization.from_dict_with_script(data["customization"], CharacterCustomization)
	elif not data.has("customization") and customization == null:
		var roster_look = CharacterCustomization.for_roster_name(combatant_name)
		if roster_look != null:
			customization = roster_look
	if data.has("max_hp"):
		# Floor at 1 — max_hp = 0 would divide-by-zero in
		# get_hp_percentage and break recalculate_stats's
		# `max(1, max_hp - penalty)` semantics.
		max_hp = max(1, int(data["max_hp"]))
	if data.has("max_mp"):
		max_mp = max(0, int(data["max_mp"]))
	if data.has("current_hp"):
		# Clamp to [0, max_hp]. Negative HP could happen via save
		# corruption; > max_hp could happen when a save was taken
		# during a +max_hp buff and the buff dropped off.
		current_hp = clampi(int(data["current_hp"]), 0, max_hp)
	if data.has("current_mp"):
		current_mp = clampi(int(data["current_mp"]), 0, max_mp)
	if data.has("current_ap"):
		# AP design range: -4 to +4 (CLAUDE.md combat section).
		current_ap = clampi(int(data["current_ap"]), AP_FLOOR, AP_CEILING)
	if data.has("attack"):
		attack = max(0, int(data["attack"]))
	if data.has("defense"):
		defense = max(0, int(data["defense"]))
	if data.has("magic"):
		magic = max(0, int(data["magic"]))
	# Pre-split saves carry no magic_defense — derive it so loading one is not a silent stat wipe.
	if data.has("magic_defense"):
		magic_defense = max(0, int(data["magic_defense"]))
	elif data.has("defense"):
		magic_defense = max(0, int(int(data["defense"]) * 0.5))
	if data.has("speed"):
		speed = max(0, int(data["speed"]))
	if data.has("job_level"):
		# Floor at 1 — level 0 would break level_mult calculation
		# (1.0 + (0 - 1) * 0.04 = 0.96) and ability-learning gates.
		job_level = max(1, int(data["job_level"]))
	if data.has("job_exp"):
		job_exp = max(0, int(data["job_exp"]))
		# Level 99 has no next level. A pre-fix save can still hold the pile past job_level*100.
		if job_level >= 99:
			job_exp = mini(job_exp, job_level * 100)
	# JSON-roundtrip note: JSON.parse returns generic Array, not Array[T].
	# Assigning to a typed Array[T] field silently fails with a SCRIPT
	# ERROR — the field keeps its prior value (default []). For each
	# Array[String] / Array[Dictionary] field below we coerce element
	# types explicitly via local typed-array build → assign. (2026-05-12:
	# parity audit found status_effects, permanent_injuries,
	# learned_passives, equipped_passives, pinned_abilities, and
	# recent_abilities were all silently lost on save/load.)
	if data.has("status_effects"):
		var typed_status: Array[String] = []
		for s in data["status_effects"]:
			typed_status.append(str(s))
		status_effects = typed_status
	## Restore the ward's budget alongside the status it bounds. -1 (or an absent key, i.e. a save
	## written before this shipped) means the unbudgeted rule, which is what those saves recorded.
	if data.has("damage_absorb_budget") and int(data["damage_absorb_budget"]) >= 0:
		set_meta("_damage_absorb_budget", int(data["damage_absorb_budget"]))
	## Tick 151: per-status duration counter. JSON.parse returns
	## numeric values as float, but status_durations is treated as
	## int (decrement-by-1 + > 0 check). Coerce to int on load.
	## Keys come back as String from JSON regardless of original type,
	## which is fine — status names are strings anyway.
	if data.has("status_durations"):
		var typed_durations: Dictionary = {}
		var raw: Dictionary = data["status_durations"]
		for status_key in raw.keys():
			typed_durations[str(status_key)] = int(raw[status_key])
		status_durations = typed_durations
	if data.has("permanent_injuries"):
		var typed_injuries: Array[Dictionary] = []
		for inj in data["permanent_injuries"]:
			if inj is Dictionary:
				var inj_copy: Dictionary = inj.duplicate(true)
				# JSON parse floats these int fields — coerce back so saves are cycle-stable
				for int_key in ["penalty", "battle_round"]:
					if inj_copy.has(int_key):
						inj_copy[int_key] = int(inj_copy[int_key])
				typed_injuries.append(inj_copy)
		permanent_injuries = typed_injuries
	## Tick 152: typed Array[Dictionary] coercion for buffs/debuffs.
	## Same pattern as permanent_injuries above. JSON.parse returns
	## generic Array; direct assignment to Array[Dictionary] silently
	## fails (Combatant comment at to_dict explains the trap). Inner
	## numeric fields (modifier/duration/remaining_turns) come back
	## as float from JSON — duration counters get coerced to int so
	## the > 0 / decrement-by-1 logic in update_buff_durations
	## doesn't drift on float arithmetic.
	if data.has("active_buffs"):
		var typed_buffs: Array[Dictionary] = []
		for b in data["active_buffs"]:
			if b is Dictionary:
				var entry: Dictionary = b.duplicate(true)
				if entry.has("duration"):
					entry["duration"] = int(entry["duration"])
				if entry.has("remaining_turns"):
					entry["remaining_turns"] = int(entry["remaining_turns"])
				typed_buffs.append(entry)
		active_buffs = typed_buffs
	if data.has("active_debuffs"):
		var typed_debuffs: Array[Dictionary] = []
		for d in data["active_debuffs"]:
			if d is Dictionary:
				var entry: Dictionary = d.duplicate(true)
				if entry.has("duration"):
					entry["duration"] = int(entry["duration"])
				if entry.has("remaining_turns"):
					entry["remaining_turns"] = int(entry["remaining_turns"])
				typed_debuffs.append(entry)
		active_debuffs = typed_debuffs
	## Tick 158: derive is_alive from current_hp instead of trusting
	## the saved bool. Pre-fix a corrupted save with current_hp=0 +
	## is_alive=true would leave the combatant "alive but at 0 HP"
	## until the next take_damage call flipped it. Symmetric:
	## current_hp>0 + is_alive=false would leave a "dead but
	## healable" combatant. The pairing IS enforced everywhere else
	## (die sets is_alive=false AND current_hp=0; revive sets
	## is_alive=true AND current_hp>=1) so derivation is sound and
	## seals load against save corruption.
	is_alive = current_hp > 0
	# Permakill outranks that derivation. A primary job change used to save the corpse at full HP; HP > 0 would stand them up.
	if "permakilled" in status_effects:
		is_alive = false
		current_hp = 0
	if data.has("learned_abilities"):
		learned_abilities.clear()
		for ability_id in data["learned_abilities"]:
			learned_abilities.append(ability_id)
	if data.has("purchased_abilities"):
		purchased_abilities.clear()
		for ability_id in data["purchased_abilities"]:
			purchased_abilities.append(str(ability_id))
	if data.has("ability_folders") and data["ability_folders"] is Array:
		ability_folders = data["ability_folders"].duplicate(true)
	if data.has("job_profiles"):
		job_profiles = data["job_profiles"].duplicate(true)
	# Equipment + secondary job + inventory/passives (all expanded
	# 2026-04-30 bug fix — see to_dict comment).
	if data.has("equipped_weapon"):
		equipped_weapon = data["equipped_weapon"]
	if data.has("equipped_armor"):
		equipped_armor = data["equipped_armor"]
	if data.has("equipped_accessory"):
		equipped_accessory = data["equipped_accessory"]
	if data.has("secondary_job_id"):
		secondary_job_id = data["secondary_job_id"]
	if data.has("learned_passives"):
		## Tick 160: dedupe learned_passives on load. No size cap on
		## learned (no slot limit; can know more than you equip) but
		## duplicates would silently double-count toward UI counters /
		## set membership checks that use array length.
		var typed_lp: Array[String] = []
		var seen_lp: Dictionary = {}
		for p in data["learned_passives"]:
			var sid: String = str(p)
			if sid == "" or seen_lp.has(sid):
				continue
			seen_lp[sid] = true
			typed_lp.append(sid)
		learned_passives = typed_lp
	if data.has("equipped_passives"):
		## Tick 160: enforce slot cap + dedupe on load. PassiveSystem.
		## equip_passive enforces both at write time (slot count check,
		## "already equipped" check) but from_dict bypassed those.
		## A corrupted save with 99 entries would propagate to runtime
		## and stack passive multipliers way past the design balance —
		## or include duplicates whose multipliers compound. Cap by
		## keeping first N (chronological-equip preserved, oldest wins).
		var typed_ep: Array[String] = []
		var seen: Dictionary = {}
		for p in data["equipped_passives"]:
			var sid: String = str(p)
			if sid == "" or seen.has(sid):
				continue
			seen[sid] = true
			typed_ep.append(sid)
			if typed_ep.size() >= max_passive_slots:
				break
		equipped_passives = typed_ep
	if data.has("inventory"):
		## Tick 162: int() coerce + filter non-positive + filter empty
		## key. JSON.parse returns numerics as float; downstream
		## add_item/remove_item treat values as int (`+= quantity`
		## auto-truncates on first mutation but UI rendering before
		## any mutation shows fractional counts). remove_item erases
		## entries that drop to ≤ 0 — mirror that on load so a save
		## with `potion: -5` from corruption doesn't sit as a ghost
		## negative entry showing "-5 potions" in the menu. Empty-key
		## entries (e.g. `"": 3`) are phantom rows that iterate UI
		## sites can't render meaningfully.
		## Tick 395: type-guard before the typed-Dict assignment. Pre-fix
		## a corrupted save with `"inventory": null` (or int/string)
		## crashed with `Trying to assign value of type 'X' to a variable
		## of type 'Dictionary'`. Same class as tick 363/364's GameState
		## guards.
		var raw_inv_v: Variant = data["inventory"]
		if raw_inv_v is Dictionary:
			var raw_inv: Dictionary = raw_inv_v
			var typed_inv: Dictionary = {}
			for item_id in raw_inv.keys():
				var key: String = str(item_id)
				if key == "":
					continue
				var qty: int = int(raw_inv[item_id])
				if qty <= 0:
					continue
				typed_inv[key] = qty
			inventory = typed_inv
		else:
			push_warning("[Combatant] from_dict: inventory malformed (type=%s) — keeping defaults" % typeof(raw_inv_v))
	if data.has("doom_counter"):
		## Tick 158: int() coerce + normalize any negative to the
		## canonical -1 sentinel ("not doomed"). All consumers
		## check `> 0` for active countdown and `== 0` for the
		## kill-trigger, so a value like -5 from save corruption
		## isn't directly harmful — but it muddles the contract,
		## and downstream code that later adds a `== -1` check
		## (cleaner alternative to `<= -1`) would silently miss it.
		var raw_doom: int = int(data["doom_counter"])
		doom_counter = -1 if raw_doom < 0 else raw_doom
	if data.has("pinned_abilities"):
		## Tick 161: dedupe + filter empty. Pinned has no documented
		## cap (player-selected) but duplicates would double-render
		## in the quick-slot menu. The add_to_mru helper at line
		## ~314 enforces "Pinned abilities don't pollute the MRU
		## list" but only on the write path — from_dict was
		## bypassing it.
		var typed_pinned: Array[String] = []
		var seen_pinned: Dictionary = {}
		for ability_id in data["pinned_abilities"]:
			var sid: String = str(ability_id)
			if sid == "" or seen_pinned.has(sid):
				continue
			seen_pinned[sid] = true
			typed_pinned.append(sid)
		pinned_abilities = typed_pinned
	if data.has("recent_abilities"):
		## Tick 161: enforce MRU_SIZE cap + dedupe + filter empty
		## + filter pinned-overlap. MRU adds at add_to_mru (line
		## ~310) enforce all four constraints at write but from_dict
		## bypassed them. A corrupted save with 99 entries would
		## propagate, breaking the quick-slot menu's 2-slot layout.
		## Filter pinned-overlap matches add_to_mru's line 314 guard
		## ("Pinned abilities don't pollute the MRU list").
		var typed_recent: Array[String] = []
		var seen_recent: Dictionary = {}
		var pinned_set: Dictionary = {}
		for pid in pinned_abilities:
			pinned_set[pid] = true
		for ability_id in data["recent_abilities"]:
			var sid: String = str(ability_id)
			if sid == "" or seen_recent.has(sid) or pinned_set.has(sid):
				continue
			seen_recent[sid] = true
			typed_recent.append(sid)
			if typed_recent.size() >= MRU_SIZE:
				break
		recent_abilities = typed_recent
	if data.has("autobattle_locked"):
		autobattle_locked = bool(data["autobattle_locked"])
	if data.has("player_trust"):
		player_trust = bool(data["player_trust"])

	# Resolve legacy job aliases in loaded data
	var job_system = _system("JobSystem")
	if job_system:
		# Resolve job ID in current job dict
		if job and job is Dictionary and job.has("id"):
			job["id"] = job_system.resolve_job_id(job["id"])
		# Resolve secondary job ID
		if secondary_job_id != "":
			secondary_job_id = job_system.resolve_job_id(secondary_job_id)
		if secondary_job and secondary_job is Dictionary and secondary_job.has("id"):
			secondary_job["id"] = job_system.resolve_job_id(secondary_job["id"])
		# Resolve job profile keys (e.g. "fighter:thief" -> "fighter:rogue")
		var resolved_profiles: Dictionary = {}
		for key in job_profiles:
			var parts = key.split(":")
			var resolved_key = job_system.resolve_job_id(parts[0])
			if parts.size() > 1 and parts[1] != "":
				resolved_key += ":" + job_system.resolve_job_id(parts[1])
			else:
				resolved_key += ":" + (parts[1] if parts.size() > 1 else "")
			resolved_profiles[resolved_key] = job_profiles[key]
		job_profiles = resolved_profiles

func learn_ability(ability_id: String) -> bool:
	"""Learn a new ability (from magic shop purchase or level-up).
	Returns true if the ability was newly granted, false if the
	combatant already knew it. tick 58: signature changed from void
	to bool so JobSystem.learn_abilities_for_level can dedupe."""
	if ability_id in learned_abilities:
		return false
	learned_abilities.append(ability_id)
	print("%s learned ability: %s" % [combatant_name, ability_id])
	return true


func has_learned_ability(ability_id: String) -> bool:
	"""Check if this combatant has learned a specific ability"""
	return ability_id in learned_abilities


## struktured 2026-09-06: "just have a general guard on if u have the ability or not at all, provenance irrelevant."
## THE predicate for "does this character have X" — kit, learned, purchased, level-unlocked, free move. Shops and can_use_ability both use it; never re-derive per source.
func knows_ability(ability_id: String) -> bool:
	if ability_id == "":
		return false
	if ability_id in learned_abilities or ability_id in purchased_abilities:
		return true
	if job == null or job.is_empty():
		return false
	if ability_id in job.get("abilities", []):
		return true
	var fm: Variant = job.get("free_move", {})
	if fm is Dictionary and str((fm as Dictionary).get("ability_id", "")) == ability_id:
		return true
	var unlocks: Variant = job.get("abilities_at_level", {})
	if unlocks is Dictionary:
		for level_key in (unlocks as Dictionary).keys():
			if int(level_key) <= job_level and (unlocks as Dictionary)[level_key] is Array \
					and ability_id in (unlocks as Dictionary)[level_key]:
				return true
	# struktured 2026-09-06 "2ndary job does nothing apparently": the secondary job lends its base kit.
	if secondary_job is Dictionary and ability_id in (secondary_job as Dictionary).get("abilities", []):
		return true
	return false


## Every ability this character can pick right now, in menu order: primary kit, level unlocks,
## learned, purchased, then the secondary job's kit. Menus and the autobattle editor enumerate
## from HERE so they can never disagree with knows_ability.
func get_known_abilities() -> Array[String]:
	var out: Array[String] = []
	var add := func(id: String) -> void:
		if id != "" and not out.has(id):
			out.append(id)
	if job is Dictionary:
		for id in (job as Dictionary).get("abilities", []):
			add.call(str(id))
		var unlocks: Variant = (job as Dictionary).get("abilities_at_level", {})
		if unlocks is Dictionary:
			for level_key in (unlocks as Dictionary).keys():
				if int(level_key) <= job_level and (unlocks as Dictionary)[level_key] is Array:
					for id in (unlocks as Dictionary)[level_key]:
						add.call(str(id))
	for id in learned_abilities:
		add.call(str(id))
	for id in purchased_abilities:
		add.call(str(id))
	if secondary_job is Dictionary:
		for id in (secondary_job as Dictionary).get("abilities", []):
			add.call(str(id))
	return out


func get_equipped_job_slots() -> Array:
	"""Primary, then secondary, then any later job slots. Each slot is
	{id, name, ability_ids}. A third job later is one more entry here."""
	var slots: Array = []
	if job is Dictionary:
		slots.append(_job_slot_from_dict(job as Dictionary, true))
	if secondary_job is Dictionary:
		slots.append(_job_slot_from_dict(secondary_job as Dictionary, false))
	return slots


func _job_slot_from_dict(job_dict: Dictionary, include_level_unlocks: bool) -> Dictionary:
	var jid := str(job_dict.get("id", ""))
	var ids: Array[String] = []
	var seen: Dictionary = {}
	var add := func(id: String) -> void:
		if id != "" and not seen.has(id):
			seen[id] = true
			ids.append(id)
	for id in job_dict.get("abilities", []):
		add.call(str(id))
	if include_level_unlocks:
		var unlocks: Variant = job_dict.get("abilities_at_level", {})
		if unlocks is Dictionary:
			for level_key in (unlocks as Dictionary).keys():
				if int(level_key) <= job_level and (unlocks as Dictionary)[level_key] is Array:
					for id in (unlocks as Dictionary)[level_key]:
						add.call(str(id))
	var shown: String = job_display_name_for_id(jid) if jid != "" else str(job_dict.get("name", "Job"))
	if shown == "":
		shown = "Job"
	return {
		"id": jid,
		"name": shown,
		"ability_ids": ids,
	}


func build_default_ability_folders() -> Array:
	"""Partition get_known_abilities() into one folder per equipped job.
	The first (primary) folder is inline — its abilities stay on the Ability
	list. Every later job becomes a named folder row inside that list."""
	var known: Array[String] = get_known_abilities()
	var assigned: Dictionary = {}
	var folders: Array = []
	var slots: Array = get_equipped_job_slots()
	for i in slots.size():
		var slot: Dictionary = slots[i]
		var ids: Array[String] = []
		for id in slot.get("ability_ids", []):
			var aid := str(id)
			if known.has(aid) and not assigned.has(aid):
				assigned[aid] = true
				ids.append(aid)
		var slot_id := str(slot.get("id", ""))
		if slot_id == "":
			slot_id = "job_%d" % i
		folders.append({
			"id": slot_id,
			"name": str(slot.get("name", slot_id)),
			"ability_ids": ids,
			"inline": i == 0,
		})
	# Learned / purchased / anything else not in an equipped job kit stays on the main list.
	var leftovers: Array[String] = []
	for id in known:
		if not assigned.has(id):
			leftovers.append(id)
	if leftovers.size() > 0:
		if folders.is_empty():
			folders.append({
				"id": "ability",
				"name": "Ability",
				"ability_ids": leftovers,
				"inline": true,
			})
		else:
			var target := 0
			for i in folders.size():
				if bool(folders[i].get("inline", false)):
					target = i
					break
			var merged: Array[String] = []
			for id in folders[target]["ability_ids"]:
				merged.append(str(id))
			merged.append_array(leftovers)
			folders[target]["ability_ids"] = merged
	# Drop empty non-inline folders (e.g. a secondary whose whole kit already sat on the primary).
	var out: Array = []
	for folder in folders:
		var ids: Variant = folder.get("ability_ids", [])
		if ids is Array and (ids as Array).size() > 0:
			out.append(folder)
	return out


func get_ability_folders() -> Array:
	"""Custom loadout if set, otherwise the default job folders."""
	if ability_folders is Array and not (ability_folders as Array).is_empty():
		var custom: Array = _normalize_ability_folders(ability_folders)
		if not custom.is_empty():
			return custom
	return build_default_ability_folders()


func set_ability_folders(folders: Array) -> void:
	"""Install a custom loadout (empty array restores the job default)."""
	ability_folders = folders.duplicate(true) if not folders.is_empty() else []


func _normalize_ability_folders(raw: Array) -> Array:
	var out: Array = []
	var seen: Dictionary = {}
	var used_ids: Dictionary = {}
	for entry in raw:
		if not (entry is Dictionary):
			continue
		var folder_name := str(entry.get("name", "")).strip_edges()
		var folder_id := str(entry.get("id", "")).strip_edges()
		if folder_id == "":
			folder_id = folder_name.to_lower().replace(" ", "_")
		if folder_id == "":
			folder_id = "folder_%d" % out.size()
		if used_ids.has(folder_id):
			folder_id = "%s_%d" % [folder_id, out.size()]
		used_ids[folder_id] = true
		var ids: Array[String] = []
		var raw_ids: Variant = entry.get("ability_ids", [])
		if raw_ids is Array:
			for a in raw_ids:
				var aid := str(a)
				if aid == "" or seen.has(aid):
					continue
				if not knows_ability(aid):
					continue
				seen[aid] = true
				ids.append(aid)
		if ids.is_empty():
			continue
		var inline_default: bool = out.is_empty()
		out.append({
			"id": folder_id,
			"name": folder_name if folder_name != "" else folder_id.replace("_", " ").capitalize(),
			"ability_ids": ids,
			"inline": bool(entry.get("inline", inline_default)),
		})
	return out


## Job profile management
func get_profile_key() -> String:
	"""Get current job profile key as 'primary_id:secondary_id'"""
	var primary_id = job.get("id", "fighter") if job else "fighter"
	return "%s:%s" % [primary_id, secondary_job_id]


func save_current_profile() -> void:
	"""Save current equipment, passives, and autobattle to job profile"""
	var key = get_profile_key()
	var profile = {
		"weapon": equipped_weapon,
		"armor": equipped_armor,
		"accessory": equipped_accessory,
		"passives": equipped_passives.duplicate(),
	}
	var abs = _system("AutobattleSystem")
	if abs:
		var char_id = combatant_name.to_lower().replace(" ", "_")
		profile["autobattle"] = abs.get_character_script(char_id).duplicate(true)
	job_profiles[key] = profile


func load_profile(key: String) -> void:
	"""Load a saved job profile, equipping items and passives"""
	if not job_profiles.has(key):
		return
	var profile = job_profiles[key]

	equipped_weapon = profile.get("weapon", "")
	equipped_armor = profile.get("armor", "")
	equipped_accessory = profile.get("accessory", "")

	equipped_passives.clear()
	for passive_id in profile.get("passives", []):
		equipped_passives.append(passive_id)

	var abs = _system("AutobattleSystem")
	if abs and profile.has("autobattle"):
		var char_id = combatant_name.to_lower().replace(" ", "_")
		abs.set_character_script(char_id, profile["autobattle"].duplicate(true))

	recalculate_stats()


func fork_profile(from_key: String, to_key: String) -> void:
	"""Copy a profile from one key to another (first time with a new combo)"""
	if job_profiles.has(from_key):
		job_profiles[to_key] = job_profiles[from_key].duplicate(true)


## Stat recalculation with modifiers
func recalculate_stats() -> void:
	"""Recalculate all stats based on base stats + modifiers"""
	remove_meta("_drain_base")  # a recompute already undoes stat_drain; a stale record would undo it twice
	# Start with base stats
	max_hp = base_max_hp
	max_mp = base_max_mp
	attack = base_attack
	defense = base_defense
	magic = base_magic
	magic_defense = base_magic_defense
	speed = base_speed
	# A battle guest (the companion) keeps his fixed canon stats: no job, level or passive growth.
	if is_guest:
		return

	# Job mods replace base_*, which is where a confirmed nature was stored. Add those flats back onto the job total so the status screen and hits include the "+2 ATK" the creation line promised.
	var nature: Dictionary = {}
	if customization != null and customization.has_method("nature_flats_if_live"):
		nature = customization.nature_flats_if_live()
	if job and job.has("stat_modifiers"):
		var job_mods = job["stat_modifiers"]
		if job_mods.has("max_hp"):
			max_hp = job_mods["max_hp"]
		if job_mods.has("max_mp"):
			max_mp = job_mods["max_mp"]
		if job_mods.has("attack"):
			attack = int(job_mods["attack"]) + int(nature.get("attack", 0))
		if job_mods.has("defense"):
			defense = int(job_mods["defense"]) + int(nature.get("defense", 0))
		if job_mods.has("magic"):
			magic = int(job_mods["magic"]) + int(nature.get("magic", 0))
		if job_mods.has("magic_defense"):
			magic_defense = job_mods["magic_defense"]
		elif job_mods.has("defense"):
			magic_defense = int(defense * 0.5)
		if job_mods.has("speed"):
			speed = int(job_mods["speed"]) + int(nature.get("speed", 0))

	# struktured 2026-09-06 "2ndary job does nothing apparently". The ABILITY
	# half landed that day (knows_ability / get_known_abilities lend the
	# secondary's base kit). The STAT half never did: assign_secondary_job's
	# own docstring promised a "minor stat boost" and nothing in this pipeline
	# applied one, so a secondary job was worth a sprite tint and a menu line.
	# A secondary lends a FRACTION of its aptitude on top of the primary's — a
	# fighter/mage stays a fighter but is meaningfully more magical than a
	# fighter/rogue. Placed before the level multiplier so lent aptitude scales
	# with job_level exactly as the primary's does, and driven off
	# MODDABLE_STATS for the reason the equipment block below states: a
	# hand-listed six silently omits whatever it does not name.
	if secondary_job is Dictionary and SECONDARY_JOB_STAT_FRACTION > 0.0:
		var sec_mods: Variant = (secondary_job as Dictionary).get("stat_modifiers", {})
		if sec_mods is Dictionary:
			for stat in MODDABLE_STATS:
				# roundi, NOT int(): speed and max_mp were left off the
				# 2026-07-29 x10 pass (see SCALED_STAT_FIELDS), so they sit on a
				# 1-16 scale while max_hp sits near 1000. Truncating 10% of a
				# speed of 9 gives 0, which silently excluded the two smallest
				# stats from lending entirely — caught by the moved-members
				# canary in test_secondary_job_lends_stats_regression.
				var lent: int = roundi(float((sec_mods as Dictionary).get(stat, 0)) * SECONDARY_JOB_STAT_FRACTION)
				if lent != 0:
					set(stat, int(get(stat)) + lent)

	# Job level: the spectrum curve on the scaled stats, linear growth on speed and max_mp.
	var level_mult := level_multiplier(job_level)
	var linear_mult := linear_level_multiplier(job_level)
	max_hp = _grow(max_hp, level_mult)
	max_mp = int(max_mp * linear_mult)
	attack = _grow(attack, level_mult)
	defense = _grow(defense, level_mult)
	magic = _grow(magic, level_mult)
	magic_defense = _grow(magic_defense, level_mult)
	speed = int(speed * linear_mult)

	# Apply passive modifiers (via runtime lookup — autoload identifiers
	# don't resolve in preload() parse contexts used by the test suite,
	# so we keep this runtime-scoped).
	## Driven off MODDABLE_STATS for the reason the secondary-job block above and the equipment block
	## below both state: a hand-listed six silently omits whatever it does not name. This was the last
	## hand-listed block of the three, and magic_defense was the stat it omitted — so a passive could
	## declare magic_defense_multiplier and be inert, which is what damage_reduction's "from all
	## sources" needed. Only MODDABLE_STATS keys are touched: crit_chance, evasion, mp_cost_multiplier
	## and steal_chance are not stats and are read at their point of use, healing_multiplier in heal().
	var stat_ps: Node = _system("PassiveSystem")
	if stat_ps != null:
		var passive_mods = stat_ps.get_passive_mods(self)
		for stat in MODDABLE_STATS:
			var mult: float = float(passive_mods.get(stat + "_multiplier", 1.0))
			if mult != 1.0:
				set(stat, int(int(get(stat)) * mult))

	# Apply equipment modifiers (same test-preload caveat as above).
	var stat_es: Node = _system("EquipmentSystem")
	if stat_es != null:
		var equip_mods = stat_es.get_equipment_mods(self)
		# Driven off MODDABLE_STATS, not a hand-listed six — the old list silently omitted whatever it did not name.
		var gear_ratio := x10_ratio()
		for stat in MODDABLE_STATS:
			var delta: int = applied_gear_delta(stat, int(equip_mods.get(stat, 0)), gear_ratio)
			if delta != 0:
				set(stat, int(get(stat)) + delta)

	# Apply permanent injuries (reductions)
	for injury in permanent_injuries:
		if injury.has("stat") and injury.has("penalty"):
			match injury["stat"]:
				"max_hp":
					max_hp = max(1, max_hp - injury["penalty"])
				"attack":
					attack = max(1, attack - injury["penalty"])
				"defense":
					defense = max(1, defense - injury["penalty"])
				"magic":
					magic = max(1, magic - injury["penalty"])
				"magic_defense":
					magic_defense = max(1, magic_defense - injury["penalty"])
				"speed":
					speed = max(1, speed - injury["penalty"])
				"max_mp":
					# Tick 316: re-apply max_mp injury on every recalc.
					# Pre-fix apply_permanent_injury (tick 287) handled the
					# first application but recalculate_stats was MISSING
					# the max_mp arm — so the very next recalc (equip/
					# unequip/job change) reset max_mp from base + buffs
					# and silently lost the injury penalty. The injury
					# was still in permanent_injuries (visible in the UI)
					# but had zero stat effect from then on. Mirror the
					# floor=0 from apply_permanent_injury since max_mp
					# can legitimately reach 0 (some classes have 0 MP).
					max_mp = max(0, max_mp - injury["penalty"])

	# Clamp current HP/MP to new maxes
	# Same ordering fix as take_damage / update_buff_durations: flip
	# is_alive BEFORE emitting hp_changed so UI listeners see the correct
	# state on a stat-recalc that drops HP to 0 (e.g. unequipping an
	# HP-granting item that would leave current_hp above the new max).
	var old_hp = current_hp
	current_hp = min(current_hp, max_hp)
	var needs_die := current_hp <= 0 and is_alive
	if needs_die:
		is_alive = false
	if current_hp != old_hp:
		hp_changed.emit(old_hp, current_hp)
	if needs_die:
		die()

	var old_mp = current_mp
	current_mp = min(current_mp, max_mp)


func gain_job_exp(amount: int) -> void:
	"""Gain job experience and level up if threshold met.
	Handles multi-level-ups in a single call (e.g. autogrind awards 500+ EXP
	per battle, enough to cross multiple level thresholds). Previously only
	one level-up fired per call, leaving excess EXP stalled at the new level."""
	if amount <= 0:
		return
	job_exp += amount
	# Renamed in tick 55 to avoid shadowing the new `leveled_up` signal.
	var did_level := false
	# Loop while excess EXP crosses the next-level threshold. Each level
	# consumes `job_level * 100` before incrementing, so the threshold grows
	# after each pass. Cap at 99 as a safety (same ceiling used elsewhere).
	while job_exp >= job_level * 100 and job_level < 99:
		job_exp -= job_level * 100
		job_level += 1
		did_level = true
		# deferred: this fires inside the caller's gain print, announcing the level before the EXP that caused it
		call_deferred("_print_level_up_line", job_level)
		leveled_up.emit(job_level)

	# Level 99 is the ceiling. EXP past job_level*100 has no next level, so it must not keep growing.
	if job_level >= 99:
		job_exp = mini(job_exp, job_level * 100)

	if did_level:
		recalculate_stats()
		# Per-level ability unlocks live in JobSystem (data-driven via
		# the abilities_at_level field on each job). Calling
		# learn_abilities_for_level here grants any newly-eligible
		# abilities and emits ability_learned for each one.
		if JobSystem and JobSystem.has_method("learn_abilities_for_level"):
			JobSystem.learn_abilities_for_level(self, job_level)


func _print_level_up_line(new_level: int) -> void:
	print("%s reached job level %d!" % [combatant_name, new_level])


func learn_passive(passive_id: String) -> void:
	"""Learn a new passive ability"""
	if not passive_id in learned_passives:
		learned_passives.append(passive_id)
		print("%s learned passive: %s" % [combatant_name, passive_id])


## Inventory management
func add_item(item_id: String, quantity: int = 1) -> void:
	"""Add item(s) to inventory"""
	## Tick 371: refuse negative quantity. Pre-fix add_item(id, -5)
	## silently DRAINED 5 items via `inventory[id] += -5`, mirror of
	## the spend_mp/spend_ap negative-amount footguns. A typo'd reward
	## table, Scriptweaver mod, or sign-bug in a computed drop count
	## could quietly empty inventories. Use remove_item for legitimate
	## inventory drain.
	if quantity < 0:
		push_warning("[Combatant] add_item('%s', %d) on %s — negative quantity refused (use remove_item to drain)" % [item_id, quantity, combatant_name])
		return
	# Refuse empty item_id — would create an empty-key inventory slot
	# that no caller can reference cleanly.
	if item_id == "":
		push_warning("[Combatant] add_item called with empty item_id on %s — refused" % combatant_name)
		return
	if inventory.has(item_id):
		inventory[item_id] += quantity
	else:
		inventory[item_id] = quantity
	if quantity > 0:
		_note_if_party_acquisition(item_id)


## A drop, chest, shop or quest reward to a party member is news. A starting kit is added BEFORE the member joins the
## party, and a detached combatant (a test, a standalone battle) belongs to no party, so neither marks anything.
func _note_if_party_acquisition(item_id: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	var gl = tree.root.get_node_or_null("GameLoop")
	var gs = tree.root.get_node_or_null("GameState")
	if gl == null or gs == null or not ("party" in gl) or not gs.has_method("note_acquired"):
		return
	var in_party: bool = (gl.party as Array).has(self)
	if not in_party and "_spotlight_saved_party" in gl and gl._spotlight_saved_party is Array:
		in_party = (gl._spotlight_saved_party as Array).has(self)
	if in_party:
		gs.note_acquired(item_id)


func remove_item(item_id: String, quantity: int = 1) -> bool:
	"""Remove item(s) from inventory. Returns false if insufficient quantity."""
	## Tick 371: refuse negative quantity. Pre-fix remove_item(id, -5)
	## passed both gates (inventory.has + `inventory[id] < -5` always
	## false) then ran `inventory[id] -= -5` GRANTING 5 items, AND
	## returned true — symmetric to spend_mp's bypass. Use add_item
	## for legitimate inventory gain.
	if quantity < 0:
		push_warning("[Combatant] remove_item('%s', %d) on %s — negative quantity refused (use add_item to grant)" % [item_id, quantity, combatant_name])
		return false
	if not inventory.has(item_id) or inventory[item_id] < quantity:
		return false

	inventory[item_id] -= quantity
	if inventory[item_id] <= 0:
		inventory.erase(item_id)

	return true


func has_item(item_id: String, quantity: int = 1) -> bool:
	"""Check if inventory contains item(s)"""
	return inventory.has(item_id) and inventory[item_id] >= quantity


func get_item_count(item_id: String) -> int:
	"""Get quantity of an item in inventory"""
	return inventory.get(item_id, 0)
