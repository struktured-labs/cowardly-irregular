extends Node

## EncounterSystem - Manages random encounters during exploration
## Classic JRPG step-based encounter system

signal encounter_triggered(enemy_data: Array, terrain_type: String)
signal encounter_check_passed()
signal encounter_rate_changed(new_rate: float)

## Current terrain type for encounters
var current_terrain: String = "plains"

## Encounter configuration
var encounters_enabled: bool = true
var encounter_rate: float = 0.05  # 5% chance per step
var encounter_rate_modifier: float = 1.0  # Multiplier for items/abilities

## Step tracking
var steps_since_last_encounter: int = 0
var minimum_steps_between_encounters: int = 5

## Enemy pools for different areas
var current_enemy_pool: Array[String] = ["slime", "bat"]  # Default enemies
var enemy_pools: Dictionary = {}  # {area_id: [enemy_ids]}

## Special encounter modifiers
var repel_steps_remaining: int = 0  # Steps with no encounters (from repel item)
var forced_encounter_next_step: bool = false  # Force encounter on next step

## Miniboss system
var miniboss_chance: float = 0.05  # 5% chance a random encounter is a miniboss instead
var miniboss_pools: Dictionary = {}  # {area_prefix: [miniboss_ids]}
var current_area_prefix: String = "cave"  # Used to pick relevant miniboss pool
## Set by WhisperingCave (and tests) so floor-gated minibosses can be filtered. 0 / "" = not in a gated dungeon.
var current_dungeon_id: String = ""
var current_dungeon_floor: int = 0
## Earliest floor (inclusive) a species may roll from that dungeon's miniboss pool. Stats are not changed here.
const MINIBOSS_EARLIEST_FLOOR := {
	"treasure_mimic": {"whispering_cave": 3},
}

## Monster database (loaded from JSON)
var monster_database: Dictionary = {}


func _ready() -> void:
	_load_enemy_pools()
	_load_monster_database()

	# Connect to player movement
	# Note: Player will emit moved signal, we'll connect when player is available


const WEATHER_ENCOUNTER_MULTIPLIERS: Dictionary = {"fog": 1.5, "smog": 1.5}


func get_weather_encounter_multiplier() -> float:
	var gs: Node = get_node_or_null("/root/GameState")
	if gs and gs.has_method("get_weather"):
		return float(WEATHER_ENCOUNTER_MULTIPLIERS.get(str(gs.get_weather()), 1.0))
	return 1.0


## Encounter checking
func check_for_encounter() -> bool:
	"""Check if an encounter should trigger. Returns true if encounter triggered."""
	if not encounters_enabled:
		return false

	if repel_steps_remaining > 0:
		_spend_repel_step()
		encounter_check_passed.emit()
		return false

	# Forced encounter
	if forced_encounter_next_step:
		forced_encounter_next_step = false
		_trigger_encounter()
		return true

	# Minimum steps check
	if steps_since_last_encounter < minimum_steps_between_encounters:
		steps_since_last_encounter += 1
		encounter_check_passed.emit()
		return false

	# Roll for encounter
	var chance = encounter_rate * encounter_rate_modifier
	# Weather v2: fog/smog thicken the field — things get the jump on you (×1.5).
	chance *= get_weather_encounter_multiplier()
	## Tick 468: Ninja job's overworld_abilities.reduced_encounter_rate.
	## jobs.json authors Ninja with overworld_abilities = {... ,
	## reduced_encounter_rate: 0.5 ...} ("Ninja: half encounters")
	## but pre-tick no code read the field. Apply the strongest
	## party-wide reduction to the rolled chance so a Ninja primary
	## or secondary actually slows the encounter cadence. Multiplied
	## (not added) so a 0.5 + 0.5 stack still floors at 0.25 (no
	## free silence). Independent from passive encounter_skip — the
	## passive rolls AFTER the rate roll, the job reduces the rate
	## BEFORE the roll, so both layers compose cleanly.
	var enc_reduction: float = _party_encounter_rate_reduction()
	if enc_reduction < 1.0:
		chance *= enc_reduction
	var roll = randf()

	if roll < chance:
		## Tick 440: passive encounter_skip_chance — passives.json
		## authors encounter_skip's meta_effects.encounter_skip_chance
		## = 0.25 ("25% chance to skip random encounters entirely")
		## but pre-fix no code read it. The encounter that would have
		## fired now rolls against the highest party-wide skip chance
		## first; on success, the encounter is silently consumed
		## without firing _trigger_encounter (still advances the
		## minimum-steps gate so the player can't farm repeated rolls
		## by staying still). Maximum-wins so multiple skip-passive
		## bundles take the strongest single source, not stacked.
		var skip_chance: float = _party_encounter_skip_chance()
		if skip_chance > 0.0 and randf() < clampf(skip_chance, 0.0, 1.0):
			steps_since_last_encounter += 1
			encounter_check_passed.emit()
			return false
		_trigger_encounter()
		return true
	else:
		steps_since_last_encounter += 1
		encounter_check_passed.emit()
		return false


## Tick 468: walk the party for the strongest reduced_encounter_
## rate among each member's job overworld_abilities. Returns 1.0
## (no reduction) when no member has the field; a Ninja member
## drops this to 0.5. Multiplicative compose with the rate so two
## Ninjas in party would give 0.25 reduction (down from 0.5).
## Actually we take the MIN here so two Ninjas still grant the
## authored 0.5x — design intent is "one Ninja halves encounters",
## not "two compound to 0.25".
func _party_encounter_rate_reduction() -> float:
	var gs: Node = get_node_or_null("/root/GameState")
	if gs == null or not ("player_party" in gs):
		return 1.0
	var js: Node = get_node_or_null("/root/JobSystem")
	if js == null or not js.has_method("get_job"):
		return 1.0
	var best: float = 1.0
	for member in gs.party_for_queries():
		if not (member is Dictionary):
			continue
		for slot_key in ["job_id", "secondary_job_id"]:
			var jid_v: Variant = member.get(slot_key, "")
			if not (jid_v is String) or (jid_v as String) == "":
				continue
			var job_data: Dictionary = js.get_job(str(jid_v))
			if job_data.is_empty():
				continue
			var oa: Variant = job_data.get("overworld_abilities", {})
			if not (oa is Dictionary):
				continue
			var r: float = float(oa.get("reduced_encounter_rate", 1.0))
			if r > 0.0 and r < best:
				best = r
	return best


## Tick 440: look up the strongest encounter_skip_chance among the
## party's equipped passives. Returns 0.0 when GameState isn't
## available (tests / preload context) or no party member carries a
## skip passive. Max-wins so multiple skip passives don't stack to
## near-100% silence — design intent is "one slot can grant the
## chance", not "stack three to skip everything".
func _party_encounter_skip_chance() -> float:
	var gs: Node = get_node_or_null("/root/GameState")
	if gs == null or not ("player_party" in gs):
		return 0.0
	var ps: Node = get_node_or_null("/root/PassiveSystem")
	if ps == null or not ps.has_method("get_passive"):
		return 0.0
	var max_chance: float = 0.0
	for member in gs.party_for_queries():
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
			var c: float = float(me.get("encounter_skip_chance", 0.0))
			if c > max_chance:
				max_chance = c
	return max_chance


func _trigger_encounter() -> void:
	"""Trigger a random encounter"""
	steps_since_last_encounter = 0

	# Generate enemy party
	var enemy_data = _generate_enemy_party()
	if enemy_data.is_empty():
		# every species here was permakilled — the silence IS the reward
		print("=== The area is quiet. Nothing left here remembers how to attack. ===")
		return

	encounter_triggered.emit(enemy_data, current_terrain)
	print("=== ENCOUNTER! (%s terrain) ===" % current_terrain)
	for enemy in enemy_data:
		print("  - %s" % enemy.get("name", "Unknown"))


func set_terrain(terrain: String) -> void:
	"""Set the current terrain type for encounters"""
	current_terrain = terrain
	print("Terrain set to: %s" % terrain)


## Tick 325: public alias for _generate_enemy_party. OverworldController
## ._generate_enemies (line 126) calls es.generate_enemy_party() expecting
## a public API, but EncounterSystem only had the underscore-prefixed
## private variant — every call hit "Invalid call. Nonexistent function
## 'generate_enemy_party'" and returned null. The controller's
## battle_triggered emit then carried an empty/null enemies array, but
## the parallel ES.encounter_triggered → SceneTransition path provided
## proper enemy data, so the bug stayed invisible while still spamming
## errors to the console on every encounter. Exposing the public alias
## lets the controller call site work as authored without changing
## the call site (or removing the redundant emit).
func generate_enemy_party() -> Array:
	return _generate_enemy_party()


func _generate_enemy_party() -> Array:
	"""Generate a random enemy party from the current pool"""
	# 2% chance for rare Hero Mimics encounter
	if randf() < 0.02:
		return _generate_hero_mimics_party()

	# Miniboss chance - solo miniboss encounter
	if randf() < miniboss_chance:
		var miniboss = _try_generate_miniboss()
		if miniboss.size() > 0:
			return miniboss

	if current_enemy_pool.is_empty():
		# Fallback to default enemies
		return [_create_enemy_data("slime")]

	# Decide party size (1-3 enemies, weighted toward smaller groups)
	var party_size = 1
	var size_roll = randf()
	if size_roll < 0.3:  # 30% chance for 2 enemies
		party_size = 2
	elif size_roll < 0.4:  # 10% chance for 3 enemies
		party_size = 3

	# Necromancer permakill: exterminated species never spawn again
	var draw_pool: Array = _filter_permakilled(current_enemy_pool)
	if draw_pool.is_empty():
		return []  # whole pool exterminated — _trigger_encounter grants the free pass

	var enemy_party = []
	for i in range(party_size):
		var enemy_id = draw_pool[randi() % draw_pool.size()]
		enemy_party.append(_create_enemy_data(enemy_id))

	return enemy_party


const W1_TIERS_PATH: String = "res://data/w1_pool_tiers.json"


## A W1 overworld pool plus its story tier: after the Rat King, its own species re-levelled by dragons defeated (main 26347).
## Levels are assigned by native strength (catalog level, then base max HP), not pool order, so an L1 slime does not take the tier's top level just because it is listed first.
static func tiered_pool(pool_id: String, pool: Array, gs: Object) -> Array:
	var out: Array = pool.duplicate()
	var levels: Array = w1_tier_for(pool_id, gs).get("levels", [])
	if levels.is_empty():
		return out
	var assigned: Dictionary = _tier_level_by_species(pool, levels)
	for species in _pool_species(pool):
		out.append("%s%s%d" % [species, LEVEL_MARK, int(assigned.get(species, levels[-1]))])
	return out


## A roamer's touch group at the pool's story tier: each species fights at the level its native strength earns in that pool; elites and marked ids pass through.
static func tiered_group(pool_id: String, group: Array, gs: Object) -> Array:
	var levels: Array = w1_tier_for(pool_id, gs).get("levels", [])
	var out: Array = []
	if levels.is_empty():
		return group.duplicate()
	# Rank against the zone's full roster, not the touched pack: a group of slimes
	# must all fight at the slime's level, not take L18 because they stand first.
	var roster: Array = _roster_for_pool(pool_id)
	for e in group:
		var base := spawn_base_id(str(e))
		if not roster.has(base):
			roster.append(base)
	var assigned: Dictionary = _tier_level_by_species(roster, levels)
	for i in group.size():
		var id := str(group[i])
		if id.ends_with(ELITE_SUFFIX) or spawn_level_of(id) > 0:
			out.append(group[i])
		else:
			out.append("%s%s%d" % [id, LEVEL_MARK, int(assigned.get(spawn_base_id(id), levels[-1]))])
	return out


## Unique catalog species of a pool, first-seen order, with any @L mark stripped.
static func _pool_species(pool: Array) -> Array:
	var species: Array = []
	for e in pool:
		var base := spawn_base_id(str(e))
		if not species.has(base):
			species.append(base)
	return species


## The zone's authored roster, so a touch group can be ranked in the pool it belongs to.
static func _roster_for_pool(pool_id: String) -> Array:
	var pools: Variant = _read_json("res://data/enemy_pools.json")
	if pools is Dictionary:
		var roster: Variant = (pools as Dictionary).get(pool_id, [])
		return (roster as Array).duplicate() if roster is Array else []
	return []


static var _native_rows_kept: Dictionary = {}
static var catalog_reads: int = 0


## Level and max HP of every species, read from monsters.json once. After the Rat King each zone crossing, roamer touch and grind roster ranked by it
## and parsed all 160 KB again. From the file, not monster_database, so a changed live row cannot move a tier.
static func _native_rows() -> Dictionary:
	if not _native_rows_kept.is_empty():
		return _native_rows_kept
	catalog_reads += 1
	var whole: Variant = _read_json("res://data/monsters.json")
	if whole is Dictionary:
		for id in whole:
			var row: Variant = whole[id]
			if not (row is Dictionary):
				continue
			var stats: Variant = (row as Dictionary).get("stats", {})
			_native_rows_kept[id] = {"level": (row as Dictionary).get("level", 0), "stats": {"max_hp": (stats as Dictionary).get("max_hp", 0) if stats is Dictionary else 0}}
	return _native_rows_kept


## Native strength of a catalog species: (level, max_hp). Missing rows rank last.
static func _native_strength(species: String, db: Dictionary) -> Array:
	var row: Variant = db.get(species, {})
	if not (row is Dictionary):
		return [0, 0]
	var stats: Variant = (row as Dictionary).get("stats", {})
	var hp := int((stats as Dictionary).get("max_hp", 0)) if stats is Dictionary else 0
	return [int((row as Dictionary).get("level", 0)), hp]


## The tier level each unique species in `pool` fights at: strongest first by native
## catalog level, then base max HP. The i-th strongest gets levels[i]. Extras past the
## list keep the last (lowest) level so a weaker species never out-levels a stronger
## one; wrapping like the old pool-order path would hand a mid-list species the top
## level again (volcanic has six species and three levels).
static func _tier_level_by_species(pool: Array, levels: Array) -> Dictionary:
	var assigned: Dictionary = {}
	if levels.is_empty():
		return assigned
	var db: Dictionary = _native_rows()
	var ranked: Array = _pool_species(pool)
	ranked.sort_custom(func(a, b):
		var sa: Array = _native_strength(str(a), db)
		var sb: Array = _native_strength(str(b), db)
		if int(sa[0]) != int(sb[0]):
			return int(sa[0]) > int(sb[0])
		if int(sa[1]) != int(sb[1]):
			return int(sa[1]) > int(sb[1])
		return str(a) < str(b)
	)
	for i in ranked.size():
		assigned[ranked[i]] = int(levels[mini(i, levels.size() - 1)])
	return assigned


## The tier a W1 pool stands at for this save; {} before the Rat King, for a pool outside W1, or with no save.
static func w1_tier_for(pool_id: String, gs: Object) -> Dictionary:
	if gs == null or not gs.has_method("is_story_flag_set"):
		return {}
	var cfg: Variant = _read_json(W1_TIERS_PATH)
	if not (cfg is Dictionary) or not (cfg.get("pools", []) as Array).has(pool_id):
		return {}
	if not gs.is_story_flag_set(str(cfg.get("opens_with", ""))):
		return {}
	var beaten: int = 0
	for flag in cfg.get("dragon_flags", []):
		if gs.is_story_flag_set(str(flag)):
			beaten += 1
	for t in cfg.get("tiers", []):
		if t is Dictionary and int(t.get("dragons_defeated", -1)) == beaten:
			return t
	return {}


static func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func set_dungeon_depth(dungeon_id: String, floor: int) -> void:
	current_dungeon_id = dungeon_id
	current_dungeon_floor = floor


func clear_dungeon_depth() -> void:
	current_dungeon_id = ""
	current_dungeon_floor = 0


## Drops species that are not allowed on this dungeon floor. Unknown / unset depth leaves the pool alone.
func _filter_depth_gated_minibosses(pool: Array) -> Array:
	if current_dungeon_id == "" or current_dungeon_floor <= 0:
		return pool
	var out: Array = []
	for id in pool:
		var gates: Dictionary = MINIBOSS_EARLIEST_FLOOR.get(str(id), {})
		if gates.is_empty() or not gates.has(current_dungeon_id):
			out.append(id)
			continue
		if current_dungeon_floor >= int(gates[current_dungeon_id]):
			out.append(id)
	return out


## Strips permakilled species from a draw pool (permakill's second promise).
func _filter_permakilled(pool: Array) -> Array:
	if GameState == null or not ("permakilled_monster_types" in GameState) \
			or GameState.permakilled_monster_types.is_empty():
		return pool
	return pool.filter(func(id): return not spawn_base_id(str(id)) in GameState.permakilled_monster_types)


func _try_generate_miniboss() -> Array:
	"""Try to generate a miniboss encounter based on current area"""
	# Find matching miniboss pool for current area
	var pool_key = "miniboss_" + current_area_prefix
	var miniboss_pool: Array = []

	if enemy_pools.has(pool_key):
		miniboss_pool = enemy_pools[pool_key]
	else:
		# Fallback: try all miniboss pools
		for key in enemy_pools:
			if key.begins_with("miniboss_"):
				miniboss_pool.append_array(enemy_pools[key])

	if miniboss_pool.is_empty():
		return []

	miniboss_pool = _filter_permakilled(miniboss_pool)
	miniboss_pool = _filter_depth_gated_minibosses(miniboss_pool)
	if miniboss_pool.is_empty():
		return []
	var miniboss_id = miniboss_pool[randi() % miniboss_pool.size()]
	var miniboss_data = _create_enemy_data(miniboss_id)

	if miniboss_data.get("id", "") == "slime" and miniboss_id != "slime":
		# Fallback triggered, miniboss not in database
		return []

	print("[MINIBOSS ENCOUNTER] %s appears!" % miniboss_data.get("name", "???"))
	return [miniboss_data]


func _generate_hero_mimics_party() -> Array:
	"""Generate the rare Hero Mimics encounter - 4 mimics that copy player abilities"""
	print("[RARE ENCOUNTER] Hero Mimics!")

	var enemy_party = []

	# Get player party data from GameLoop
	var player_party = []
	if get_tree().root.has_node("GameLoop"):
		var game_loop = get_tree().root.get_node("GameLoop")
		player_party = game_loop.party

	# Create 4 Hero Mimics, each copying a party member
	for i in range(4):
		var mimic_data = {
			"id": "hero_mimic",
			"name": "Hero Mimic %d" % (i + 1),
			"max_hp": 100,
			"max_mp": 50,
			"attack": 15,
			"defense": 120,
			"magic": 15,
			"speed": 14,
			"is_mimic": true,
			"mimic_index": i,
			"reward_multiplier": 2.5  # 2.5x rewards
		}

		# Copy stats from corresponding party member if available
		if i < player_party.size():
			var member = player_party[i]
			mimic_data["name"] = "%s Mimic" % member.combatant_name
			mimic_data["max_hp"] = int(member.max_hp * 0.8)  # Slightly weaker
			mimic_data["max_mp"] = member.max_mp
			mimic_data["attack"] = member.attack
			mimic_data["defense"] = int(member.defense * 0.9)
			mimic_data["magic"] = member.magic
			mimic_data["speed"] = member.speed
			# Copy job abilities
			if member.job:
				mimic_data["copied_job"] = member.job.get("id", "fighter")
				mimic_data["copied_abilities"] = member.job.get("abilities", [])

		enemy_party.append(mimic_data)

	return enemy_party


func _create_enemy_data(enemy_id: String) -> Dictionary:
	"""Create enemy data from monster database or fallback"""
	# A spawn-marked level ("goblin@L14"): build the ordinary species, then re-level it for the floor that asked.
	var marked_level := spawn_level_of(enemy_id)
	if marked_level > 0:
		var relevelled: Dictionary = apply_spawn_level(_create_enemy_data(spawn_base_id(enemy_id)), marked_level, monster_database)
		relevelled["id"] = enemy_id
		return relevelled
	# A spawn-marked elite: strip the marker, build the ordinary species, then scale it.
	var spawn_is_elite := enemy_id.ends_with(ELITE_SUFFIX)
	if spawn_is_elite:
		enemy_id = enemy_id.substr(0, enemy_id.length() - ELITE_SUFFIX.length())
		var base: Dictionary = _create_enemy_data(enemy_id)
		base["field_elite"] = true
		return _apply_field_elite_scaling(base)
	# Load from monster database first
	if monster_database.has(enemy_id):
		var db_entry = monster_database[enemy_id]
		var stats = db_entry.get("stats", {})
		var data = {
			"id": db_entry.get("id", enemy_id),
			"name": db_entry.get("name", enemy_id.capitalize()),
			"max_hp": stats.get("max_hp", 800),
			"max_mp": stats.get("max_mp", 20),
			"attack": stats.get("attack", 10),
			"defense": stats.get("defense", 8),
			"magic": stats.get("magic", 5),
			# Codex prints magic_defense; dropping the key makes the fight use defense/2.
			"magic_defense": stats.get("magic_defense", int(stats.get("defense", 8) * 0.5)),
			"speed": stats.get("speed", 8),
			"elemental_weaknesses": db_entry.get("weaknesses", []),
			"elemental_resistances": db_entry.get("resistances", []),
			"abilities": db_entry.get("abilities", []),
			"level": db_entry.get("level", 1),
			"exp_reward": db_entry.get("exp_reward", 10),
			"gold_reward": db_entry.get("gold_reward", 5),
			"drop_table": db_entry.get("drop_table", [])
		}
		# Copy special flags
		for flag in ["boss", "miniboss", "undead", "meta_enemy", "adaptive",
					"autogrind_spawned", "corruption_spawned", "is_mimic",
					"self_aware", "very_dangerous", "extremely_dangerous",
					"can_cause_permadeath", "dialogue", "field_elite"]:
			if db_entry.has(flag):
				data[flag] = db_entry[flag]
		if db_entry.get("field_elite", false):
			data = _apply_field_elite_scaling(data)
		return data

	# Legacy hardcoded fallbacks for enemies not yet in database
	match enemy_id:
		"wolf":
			return {
				"id": "wolf",
				"name": "Feral Wolf",
				"max_hp": 1200,
				"max_mp": 5,
				"attack": 180,
				"defense": 120,
				"magic": 30,
				"speed": 16
			}

		"corrupted_sprite":
			return {
				"id": "corrupted_sprite",
				"name": "Corrupted Sprite",
				"max_hp": 900,
				"max_mp": 40,
				"attack": 100,
				"defense": 80,
				"magic": 200,
				"speed": 14,
				"corruption_effects": ["reality_bending"]
			}

		"glitch_entity":
			return {
				"id": "glitch_entity",
				"name": "Glitch Entity",
				"max_hp": 1100,
				"max_mp": 50,
				"attack": 150,
				"defense": 100,
				"magic": 250,
				"speed": 13,
				"meta_enemy": true
			}

		_:
			# Tick 306: surface unknown enemy_id via push_warning. Pre-fix
			# silent slime-fallback meant a typo'd id in enemy_pools.json
			# (or save-format drift with a renamed monster) spawned slimes
			# everywhere with no diagnostic. To QA the area "wrong
			# monsters" symptom was downstream from a totally invisible
			# miss. Same silent-fail class as tick 304's set_enemy_pool
			# _for_area fix.
			push_warning("[EncounterSystem] _create_enemy_data: unknown enemy_id '%s' — falling back to slime (typo? monsters.json drift? new id in enemy_pools.json without DB entry?)" % enemy_id)
			# Unknown enemy, return basic slime from database or hardcoded
			if monster_database.has("slime"):
				return _create_enemy_data("slime")
			return {
				"id": "slime",
				"name": "Slime",
				"max_hp": 800,
				"max_mp": 20,
				"attack": 100,
				"defense": 80,
				"magic": 50,
				"speed": 8
			}


func set_enemy_pool(enemy_ids: Array[String]) -> void:
	"""Set the current enemy pool"""
	current_enemy_pool = enemy_ids.duplicate()
	print("Enemy pool set: %s" % str(enemy_ids))


func set_enemy_pool_for_area(area_id: String) -> void:
	"""Set enemy pool based on area/dungeon"""
	if enemy_pools.has(area_id):
		## Tick 366: explicit Array → Array[String] coercion. Pre-fix
		## the plain-Array `.duplicate()` from enemy_pools[area_id]
		## silently failed to assign into the typed `current_enemy_pool:
		## Array[String]` field — same documented silent-fail class as
		## the typed-array JSON save-roundtrip trap (CLAUDE.md Common
		## Pitfalls). Same coercion idiom as OverworldController._push_
		## pool_to_encounter_system. With no callers in production code
		## this was a latent bug; if anything calls this in the future
		## (Scriptweaver, debug console, save-migration tooling), the
		## old code would have silently no-op'd while the print()
		## claimed success.
		var raw_pool: Variant = enemy_pools[area_id]
		if raw_pool is Array:
			var typed: Array[String] = []
			for entry in raw_pool:
				typed.append(str(entry))
			current_enemy_pool = typed
			print("Enemy pool loaded for area: %s" % area_id)
		else:
			push_warning("[EncounterSystem] set_enemy_pool_for_area: enemy_pools['%s'] is not an Array (type=%s) — current_enemy_pool unchanged" % [area_id, typeof(raw_pool)])
	else:
		# Tick 304: surface unknown area_id via push_warning. Pre-fix
		# print() only — silent in Debugger Errors panel. A typo'd
		# area_id (or save-format drift with renamed area) returned
		# silently with current_enemy_pool unchanged, so encounters
		# stayed on the previous area's pool — invisible to QA.
		push_warning("[EncounterSystem] set_enemy_pool_for_area: no enemy pool defined for area '%s' — current_enemy_pool unchanged (typo? data/enemy_pools.json drift?)" % area_id)


## Sane upper bound for the encounter-rate modifier. Cursed items / debuff
## abilities can crank encounters up, but >10x base (50%/step at default rate)
## is already absurd; anything past this is almost certainly a bug. NaN, inf
## and negative values clamp to 0.0 — equivalent to "no encounters this step",
## the safest no-op when caller code is malformed.
const ENCOUNTER_RATE_MODIFIER_MAX: float = 10.0


func set_encounter_rate_modifier(modifier: float) -> void:
	"""Set encounter rate modifier (for items/abilities that affect encounter rate).

	Clamped to [0.0, ENCOUNTER_RATE_MODIFIER_MAX]. A buggy caller (ability with
	a sign bug, a corrupted save) could otherwise lock the player into
	permanent no-encounters (negative product) or NaN math downstream — see
	get_steps_until_guaranteed_encounter for the log() that breaks under
	product == 1.0 / out-of-range values."""
	if is_nan(modifier) or is_inf(modifier):
		modifier = 0.0
	encounter_rate_modifier = clampf(modifier, 0.0, ENCOUNTER_RATE_MODIFIER_MAX)
	print("Encounter rate modifier: %.1fx" % encounter_rate_modifier)


func use_repel(steps: int) -> void:
	"""Prevent encounters for a number of steps (from repel item).

	Tick 365: STACK with any remaining repel instead of overwriting.
	Pre-fix using a fresh Repel mid-active-repel discarded the
	remaining steps from the first one (player burned a 50-step Repel
	at 47 steps remaining and only got 50, losing 47 effective steps).

	Tick 365: clamp negative inputs to 0. Pre-fix a corrupted /
	mis-authored repel_steps value (e.g. -10) silently set
	repel_steps_remaining negative, which `> 0` then read as "no
	repel active" — the player lost the item for zero effect.
	"""
	var add: int = max(0, steps)
	var prior: int = max(0, repel_steps_remaining)
	repel_steps_remaining = prior + add
	print("Repel active for %d steps (added %d to %d remaining)" % [repel_steps_remaining, add, prior])


## One field step against a Repel charge. The world map does not roll step encounters, so this is the tick that path can call without starting a fight.
func consume_repel_step() -> void:
	if repel_steps_remaining > 0:
		_spend_repel_step()


## A Repel ran out in silence and the next roamer simply charged; the step that spends the last charge now says so.
const REPEL_WORN_OFF_SFX := "repel_wears_off"


func _spend_repel_step() -> void:
	repel_steps_remaining -= 1
	if repel_steps_remaining != 0:
		return
	var sm: Node = get_tree().root.get_node_or_null("SoundManager") if is_inside_tree() else null
	if sm != null and sm.has_method("play_ui"):
		sm.play_ui(REPEL_WORN_OFF_SFX)


## Enemy pool loading
func _load_enemy_pools() -> void:
	"""Load enemy pools for different areas"""
	var data_path = "res://data/enemy_pools.json"

	if not FileAccess.file_exists(data_path):
		push_warning("[EncounterSystem] enemy_pools.json not found at %s — falling back to 7-pool hardcoded defaults (33 real pools missing)" % data_path)
		_create_default_enemy_pools()
		return

	var file = FileAccess.open(data_path, FileAccess.READ)
	if not file:
		push_warning("[EncounterSystem] enemy_pools.json exists but FileAccess.open failed — permissions issue? — falling back to defaults")
		_create_default_enemy_pools()
		return

	var json_string = file.get_as_text()
	file.close()

	var json = JSON.new()
	var parse_result := json.parse(json_string)
	if parse_result != OK:
		push_warning("[EncounterSystem] enemy_pools.json parse error: %s — falling back to defaults" % json.get_error_message())
		_create_default_enemy_pools()
		return

	if not (json.data is Dictionary):
		push_warning("[EncounterSystem] enemy_pools.json parsed but root is not a Dictionary — falling back to defaults")
		_create_default_enemy_pools()
		return

	enemy_pools = json.data
	print("Loaded %d enemy pools" % enemy_pools.size())


func _create_default_enemy_pools() -> void:
	"""Create default enemy pools for areas"""
	enemy_pools = {
		"cave_dungeon": ["slime", "bat", "goblin"],
		"forest_dungeon": ["wolf", "corrupted_sprite", "mushroom"],
		"overworld_plains": ["slime", "goblin", "bat"],
		"overworld_forest": ["wolf", "bat", "mushroom"],
		"miniboss_cave": ["cave_troll", "treasure_mimic", "cursed_armor", "crystal_golem"],
		"miniboss_forest": ["blood_wolf_alpha", "ironback_beetle", "elder_mushroom"],
		"miniboss_corrupted": ["rogue_automaton", "shadow_knight"]
	}

	print("Created default enemy pools for %d areas" % enemy_pools.size())


func _load_monster_database() -> void:
	"""Load monster data from monsters.json"""
	var data_path = "res://data/monsters.json"

	if not FileAccess.file_exists(data_path):
		push_warning("[EncounterSystem] monsters.json not found at %s — monster_database empty, all encounters will use hardcoded BattleManager fallbacks" % data_path)
		return

	var file = FileAccess.open(data_path, FileAccess.READ)
	if not file:
		push_warning("[EncounterSystem] monsters.json exists but FileAccess.open failed — monster_database empty")
		return

	var json_string = file.get_as_text()
	file.close()

	var json = JSON.new()
	var parse_result := json.parse(json_string)
	if parse_result != OK:
		push_warning("[EncounterSystem] monsters.json parse error: %s — monster_database empty" % json.get_error_message())
		return

	if not (json.data is Dictionary):
		push_warning("[EncounterSystem] monsters.json parsed but root is not a Dictionary — monster_database empty")
		return

	monster_database = json.data
	print("Loaded %d monsters from database" % monster_database.size())


## Utility
func get_steps_until_guaranteed_encounter() -> int:
	"""Approximate steps until an encounter is very likely (statistical).

	Uses the effective per-step probability (encounter_rate * modifier) so
	abilities that suppress (modifier=0) or amplify (modifier>1) encounters
	are reflected in the estimate.

	Returns -1 when effective probability is <= 0 (encounters are off /
	suppressed). Returns 1 when effective probability is >= 1 (every step
	guarantees an encounter). The interior log() math is undefined at the
	0 and 1 boundaries — guarding those at the API edge is cleaner than
	hoping callers never observe a stray NaN."""
	var effective: float = encounter_rate * encounter_rate_modifier
	if effective <= 0.0:
		return -1  # Never
	if effective >= 1.0:
		return 1  # Guaranteed every step
	# After N steps, probability of at least one encounter is high
	# P(encounter in N steps) = 1 - (1 - rate)^N
	# For 99% chance: N = log(0.01) / log(1 - rate)
	return int(ceil(log(0.01) / log(1.0 - effective)))


func reset_encounter_counter() -> void:
	"""Reset the encounter counter"""
	steps_since_last_encounter = 0


## Quit to Title does not restart the process. These three are this run's: a Repel charge, the grace steps since the last fight, and an ambush plate that already sprung. A New Game must not inherit them.
func reset_for_new_game() -> void:
	repel_steps_remaining = 0
	steps_since_last_encounter = 0
	forced_encounter_next_step = false


## An id suffix marking THIS SPAWN's level ("imp@L13"): a dungeon floor re-levels the species it draws so its trash sits near its boss.
const LEVEL_MARK: String = "@L"
## A re-levelled spawn's attack and magic, as a share of its band: floor trash must hit well under its own boss (cowir-main 2026-11-11).
const SPAWN_OFFENSE_DIAL: float = 0.5


## The level a spawn id asks for, or 0 when it carries no level mark.
static func spawn_level_of(enemy_id: String) -> int:
	var at := enemy_id.rfind(LEVEL_MARK)
	if at <= 0:
		return 0
	var tail := enemy_id.substr(at + LEVEL_MARK.length())
	return int(tail) if tail.is_valid_int() and int(tail) > 0 else 0


## The catalog species of a spawn id: the id with its level mark removed.
static func spawn_base_id(enemy_id: String) -> String:
	return enemy_id.substr(0, enemy_id.rfind(LEVEL_MARK)) if spawn_level_of(enemy_id) > 0 else enemy_id


## The catalog's own ordinary monsters set what a level's stats are: median stat per unit of the level curve, by authored level.
const BAND_STATS: Array = ["max_hp", "attack", "defense", "magic", "magic_defense"]
## Levels above this have no ordinary W1 rows to read (bosses and other worlds' dials), so the band holds its last value.
const BAND_TOP_LEVEL: int = 15
## Rewards band as RAW medians per authored level: an L1 slime pays 15 a level where the rest of the catalog pays about 8.5.
const PAY_KEYS: Array = ["exp_reward", "gold_reward"]
## How much of the native band's HP a re-levelled spawn carries; the floor fights are tuned with this one number.
const SPAWN_HP_DIAL: float = 1.0


## {stat: {level: median(stat / level_multiplier(level))}} over ordinary rows (no boss, miniboss or elite) up to BAND_TOP_LEVEL.
static func native_bands(db: Dictionary) -> Dictionary:
	var samples: Dictionary = {}
	for id in db:
		var row: Variant = db[id]
		if not (row is Dictionary) or row.get("boss", false) or row.get("miniboss", false) or row.get("field_elite", false):
			continue
		var lv := int(row.get("level", 0))
		if lv < 1 or lv > BAND_TOP_LEVEL or spawn_level_of(str(id)) > 0:
			continue
		var stats: Dictionary = row.get("stats", {})
		for stat in BAND_STATS:
			if stats.has(stat):
				if not samples.has(stat):
					samples[stat] = {}
				if not samples[stat].has(lv):
					samples[stat][lv] = []
				samples[stat][lv].append(float(stats[stat]) / Combatant.level_multiplier(lv))
		for pay in PAY_KEYS:
			if float(row.get(pay, 0)) > 0.0:
				if not samples.has(pay):
					samples[pay] = {}
				if not samples[pay].has(lv):
					samples[pay][lv] = []
				samples[pay][lv].append(float(row[pay]))
	var bands: Dictionary = {}
	for stat in samples:
		bands[stat] = {}
		for lv in samples[stat]:
			var vals: Array = samples[stat][lv]
			vals.sort()
			var mid := vals.size() / 2
			bands[stat][lv] = vals[mid] if vals.size() % 2 == 1 else (vals[mid - 1] + vals[mid]) / 2.0
	return bands


## A band's value at any level: linear between the authored levels around it, held flat past either end.
## `extend` carries the band's own end-to-end slope past its top (HP: the catalog's ordinary rows stop at L11, and party burst does not).
static func band_at(band: Dictionary, level: int, extend: bool = false) -> float:
	if band.is_empty():
		return 0.0
	var levels: Array = band.keys()
	levels.sort()
	if level <= int(levels[0]):
		return float(band[levels[0]])
	if level >= int(levels[-1]):
		var top := float(band[levels[-1]])
		if not extend or levels.size() < 2:
			return top
		var slope := (top - float(band[levels[0]])) / float(int(levels[-1]) - int(levels[0]))
		return top + maxf(0.0, slope) * float(level - int(levels[-1]))
	for i in range(1, levels.size()):
		if level <= int(levels[i]):
			var lo := int(levels[i - 1])
			var hi := int(levels[i])
			return lerpf(float(band[lo]), float(band[hi]), float(level - lo) / float(hi - lo))
	return float(band[levels[-1]])


## What a re-levelled spawn's reward is multiplied by: the target level's median reward over its own level's; linear in level with no band.
static func spawn_pay_ratio(band: Dictionary, base_level: int, level: int) -> float:
	var own := band_at(band, base_level, true)
	var target := band_at(band, level, true)
	return target / own if own > 0.0 and target > 0.0 else float(level) / float(maxi(1, base_level))


## Re-levels built enemy data to the TARGET level's native band: the species keeps its share of its own level's median (cowir-battle 2026-11-11).
static func apply_spawn_level(data: Dictionary, level: int, db: Dictionary) -> Dictionary:
	var base_level := maxi(1, int(data.get("level", 1)))
	if level <= 0 or level == base_level:
		return data
	var bands := native_bands(db)
	for key in BAND_STATS:
		if not data.has(key):
			continue
		var band: Dictionary = bands.get(key, {})
		var own := band_at(band, base_level, key == "max_hp") * Combatant.level_multiplier(base_level)
		var target := band_at(band, level, key == "max_hp") * Combatant.level_multiplier(level)
		var grown: float = float(data[key]) * (target / own if own > 0.0 else Combatant.level_multiplier(level) / Combatant.level_multiplier(base_level))
		if key in ["attack", "magic"]:
			grown *= SPAWN_OFFENSE_DIAL
		elif key == "max_hp":
			grown *= SPAWN_HP_DIAL
		data[key] = maxi(1, int(round(grown)))
	for pay in PAY_KEYS:
		data[pay] = int(round(float(data.get(pay, 0)) * spawn_pay_ratio(bands.get(pay, {}), base_level, level)))
	data["level"] = level
	data["spawn_level"] = level
	return data


## An id suffix marking THIS SPAWN as a field elite. Elite-ness belongs to the spawn, not the
## species: five of six worlds promote an ordinary monster to elite duty, so flagging the
## species would make every routine encounter with it an elite fight. The marker rides in the
## id because the id is the only thing that already travels scene -> GameLoop -> BattleScene
## -> here; a "next encounter is elite" latch would leak whenever a battle is blocked.
const ELITE_SUFFIX: String = "@elite"

const FIELD_ELITE_DATA: String = "res://data/field_elites.json"
var _field_elite_cfg: Dictionary = {}
var _field_elite_loaded: bool = false


func _load_field_elite_cfg() -> Dictionary:
	if _field_elite_loaded:
		return _field_elite_cfg
	_field_elite_loaded = true
	var f := FileAccess.open(FIELD_ELITE_DATA, FileAccess.READ)
	if f == null:
		push_warning("[ELITE] %s missing -- field elites fight at their authored stats" % FIELD_ELITE_DATA)
		return _field_elite_cfg
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary:
		_field_elite_cfg = parsed
	else:
		push_error("[ELITE] %s did not parse as an object" % FIELD_ELITE_DATA)
	return _field_elite_cfg


## A field elite's own lines, keyed by species; {} for a species with none (a boss speaks from monsters.json).
func field_elite_lines(species: String) -> Dictionary:
	var lines = _load_field_elite_cfg().get("elite_lines", {}).get(species, {})
	return (lines as Dictionary).duplicate(true) if lines is Dictionary else {}


## The party average at the moment the fight starts, not the monster's authored level.
## Live roster when GameLoop has one — player_party is only refreshed on menu open and save,
## so a level earned since then must still pin the elite. Returns -1 when there is no party
## to measure (tests, boot), which the caller reads as "scale from the authored level".
func _party_average_level() -> float:
	var gs: Node = get_tree().root.get_node_or_null("GameState") if is_inside_tree() else null
	if gs == null:
		return -1.0
	var party = gs.party_for_queries() if gs.has_method("party_for_queries") else gs.get("player_party")
	if party == null or not (party is Array) or party.is_empty():
		return -1.0
	var total := 0.0
	var n := 0
	for c in party:
		if c == null or not ("job_level" in c):
			continue
		total += float(c.job_level)
		n += 1
	return -1.0 if n == 0 else total / float(n)


## Field elites are pinned ABOVE the party -- struktured 2026-09-06: "unfairly strong --
## pinned to be stronger than your party by a lot. Rare drops/exp if you beat it though."
## Every number is read from data/field_elites.json so retuning is a JSON edit, per his
## explicit "make the scaling data, not code".
func _apply_field_elite_scaling(data: Dictionary) -> Dictionary:
	var cfg := _load_field_elite_cfg()
	var sc: Dictionary = cfg.get("scaling", {})
	if sc.is_empty():
		return data

	# base_level was reading a DEFAULT OF 1, because "level" was never copied into the enemy
	# data dict above -- so growth compounded from 1 instead of the authored level and every
	# elite fought 1.4x-1.7x tougher than the table says, worst at low party levels. Measured
	# 2026-09-09: dark_knight (authored 12) resolved to level 6 with hp 10920 against a
	# designed 7800. The source-level test that shipped with it asserted only that this
	# function EXISTS.
	var base_level := float(data.get("level", 1))
	var party_avg := _party_average_level()
	var target := (party_avg if party_avg > 0.0 else base_level) + float(sc.get("level_offset", 5))
	# ...and never below its authored level: a field elite is unfair by definition, so meeting
	# one with a low-level party must not hand you a WEAKER monster than the table describes.
	target = maxf(target, base_level)
	# Growth compounds the gap the further the elite is pinned above where it was authored,
	# so a late-game party does not out-stat a rare that was written for chapter one.
	var gap := maxf(0.0, target - base_level)
	var linear_growth := 1.0 + gap * float(sc.get("per_level_stat_growth", 0.0))
	## The scaled stats ride the level curve (as the party's do) plus the extra per-level margin the table adds over the old +4%.
	var curve_growth := Combatant.level_multiplier(int(round(target))) / Combatant.level_multiplier(int(round(base_level)))
	var growth := curve_growth * (1.0 + gap * maxf(0.0, float(sc.get("per_level_stat_growth", 0.0)) - Combatant.LEVEL_RATE_LINEAR))

	data["level"] = int(round(target))
	data["field_elite"] = true
	for key in [["max_hp", "hp_multiplier"], ["attack", "attack_multiplier"],
				["defense", "defense_multiplier"], ["magic", "magic_multiplier"],
				["magic_defense", "magic_defense_multiplier"], ["speed", "speed_multiplier"]]:
		if data.has(key[0]):
			var g := linear_growth if key[0] == "speed" else growth
			data[key[0]] = int(round(float(data[key[0]]) * float(sc.get(key[1], 1.0)) * g))
	data["exp_reward"] = int(round(float(data.get("exp_reward", 0)) * float(sc.get("exp_multiplier", 1.0))))
	data["gold_reward"] = int(round(float(data.get("gold_reward", 0)) * float(sc.get("gold_multiplier", 1.0))))
	return data
