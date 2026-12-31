extends RefCounted
class_name BattleEnemySpawner

## BattleEnemySpawner - Handles enemy creation and spawning for battle encounters
## Extracted from BattleScene to reduce god class complexity

var _scene  # Reference to parent BattleScene (untyped to avoid circular dependency)


## Stats that scale with the day/night night multiplier (msg 2643 cowir-main directive). max_mp and speed are deliberately EXCLUDED — MP affects ability cost balance, speed affects turn order and would compound with autogrind adaptation in ways that need separate rulings.
const NIGHT_SCALED_STATS: Array = ["max_hp", "attack", "defense", "magic"]


## PUBLIC — the canonical night scaling function. Read from GameState.game_constants["night_monster_multiplier"] — defaults to 1.0 (identity, no behavioral change) until struktured rules on the suggested +15-20% range AND on whether it stacks/caps with cowir-autogrind's monster_adaptation_level (+15%/level, same class of multiplier). Ship-safe seam: at 1.0 no stats change even if is_night flips true.
##
## Callers own their site's parity contract:
##   - BattleEnemySpawner.spawn_encounter_enemies (this file) applies it to overworld random encounters.
##   - AutogrindSystem.create_scaled_enemy_data will apply it to autogrind data so BOTH live (spawn_from_data) AND headless (_resolve_headless_battle) inherit identical scaling by construction — see cowir-autogrind msg 2655 parity design.
##   - spawn_forced_enemies deliberately does NOT call this — boss/miniboss/story tuning is precise per msg 2586.
static func apply_night_scaling_to_stats(stats: Dictionary) -> Dictionary:
	var gs: Node = _resolve_game_state()
	if gs == null:
		return stats
	# Defensive against cowir-main's parallel work — is_night() may not exist yet.
	if not gs.has_method("is_night"):
		return stats
	if not bool(gs.is_night()):
		return stats
	if not ("game_constants" in gs):
		return stats
	var mult: float = float(gs.game_constants.get("night_monster_multiplier", 1.0))
	if absf(mult - 1.0) < 0.001:
		return stats  # Identity multiplier — no behavioral change without struktured's ack.
	for stat in NIGHT_SCALED_STATS:
		if stats.has(stat):
			stats[stat] = int(round(float(stats[stat]) * mult))
	return stats


static func _resolve_game_state() -> Node:
	var ml: MainLoop = Engine.get_main_loop()
	if not (ml is SceneTree):
		return null
	return (ml as SceneTree).root.get_node_or_null("GameState")

## Available monster types for random encounters
const MONSTER_TYPES = [
	{
		"id": "slime",
		"name": "Slime",
		"color": Color(0.3, 0.8, 0.3),
		"stats": {"max_hp": 80, "max_mp": 20, "attack": 10, "defense": 8, "magic": 5, "speed": 8},
		"weaknesses": ["fire"],
		"resistances": ["ice"]
	},
	{
		"id": "bat",
		"name": "Bat",
		"color": Color(0.4, 0.3, 0.5),
		"stats": {"max_hp": 50, "max_mp": 15, "attack": 12, "defense": 5, "magic": 6, "speed": 18},
		"weaknesses": ["fire", "lightning"],
		"resistances": []
	},
	{
		"id": "mushroom",
		"name": "Fungoid",
		"color": Color(0.6, 0.4, 0.3),
		"stats": {"max_hp": 100, "max_mp": 25, "attack": 8, "defense": 12, "magic": 10, "speed": 5},
		"weaknesses": ["fire"],
		"resistances": ["poison"]
	},
	{
		"id": "imp",
		"name": "Imp",
		"color": Color(0.8, 0.3, 0.3),
		"stats": {"max_hp": 70, "max_mp": 50, "attack": 8, "defense": 8, "magic": 18, "speed": 14},
		"weaknesses": ["ice", "holy"],
		"resistances": ["fire", "dark"]
	},
	{
		"id": "goblin",
		"name": "Goblin",
		"color": Color(0.5, 0.6, 0.3),
		"stats": {"max_hp": 120, "max_mp": 30, "attack": 15, "defense": 10, "magic": 8, "speed": 12},
		"weaknesses": ["lightning"],
		"resistances": []
	},
	{
		"id": "skeleton",
		"name": "Skeleton",
		"color": Color(0.9, 0.9, 0.85),
		"stats": {"max_hp": 90, "max_mp": 10, "attack": 14, "defense": 6, "magic": 3, "speed": 10},
		"weaknesses": ["holy", "fire"],
		"resistances": ["dark", "poison"]
	},
	{
		"id": "wolf",
		"name": "Dire Wolf",
		"color": Color(0.4, 0.35, 0.3),
		"stats": {"max_hp": 110, "max_mp": 15, "attack": 18, "defense": 8, "magic": 4, "speed": 16},
		"weaknesses": ["fire"],
		"resistances": ["ice"]
	},
	{
		"id": "ghost",
		"name": "Specter",
		"color": Color(0.7, 0.8, 0.9),
		"stats": {"max_hp": 60, "max_mp": 80, "attack": 6, "defense": 4, "magic": 20, "speed": 14},
		"weaknesses": ["holy"],
		"resistances": ["physical", "dark"]
	},
	{
		"id": "snake",
		"name": "Viper",
		"color": Color(0.3, 0.5, 0.2),
		"stats": {"max_hp": 70, "max_mp": 30, "attack": 12, "defense": 7, "magic": 8, "speed": 20},
		"weaknesses": ["ice"],
		"resistances": ["poison"]
	},
	{
		"id": "cave_rat",
		"name": "Cave Rat",
		"color": Color(0.45, 0.35, 0.3),
		"stats": {"max_hp": 90, "max_mp": 15, "attack": 30, "defense": 8, "magic": 10, "speed": 14},
		"weaknesses": ["fire"],
		"resistances": []
	},
	{
		"id": "rat_guard",
		"name": "Rat Guard",
		"color": Color(0.4, 0.35, 0.35),
		"stats": {"max_hp": 160, "max_mp": 25, "attack": 40, "defense": 18, "magic": 12, "speed": 11},
		"weaknesses": ["lightning"],
		"resistances": ["physical"]
	}
]

const MINIBOSS_TYPES = [
	{
		"id": "cave_troll",
		"name": "Cave Troll",
		"stats": {"max_hp": 400, "max_mp": 30, "attack": 55, "defense": 25, "magic": 10, "speed": 6},
		"weaknesses": ["fire", "lightning"],
		"resistances": ["ice"]
	},
	{
		"id": "shadow_knight",
		"name": "Shadow Knight",
		"stats": {"max_hp": 350, "max_mp": 80, "attack": 48, "defense": 30, "magic": 25, "speed": 12},
		"weaknesses": ["holy", "fire"],
		"resistances": ["dark", "ice"]
	}
]


## Group banners and the bestiary kill toast share this. A bare +"s" said "2 Wolfs" and "2 Glitch Entitys".
static func pluralize_monster_name(monster_name: String) -> String:
	if monster_name.is_empty():
		return monster_name
	var lower: String = monster_name.to_lower()
	# -y after a consonant → -ies (Lady → Ladies, Entity → Entities). Y after a vowel stays (Monkey → Monkeys).
	if lower.ends_with("y") and lower.length() >= 2:
		var penultimate: String = lower.substr(lower.length() - 2, 1)
		if not (penultimate in ["a", "e", "i", "o", "u"]):
			return monster_name.substr(0, monster_name.length() - 1) + "ies"
	# -s, -sh, -ch, -x, -z → -es (Process → Processes, Mailbox → Mailboxes).
	if lower.ends_with("sh") or lower.ends_with("ch") or lower.ends_with("s") or lower.ends_with("x") or lower.ends_with("z"):
		return monster_name + "es"
	# Wolf / Ice Wolf only. A general -f → -ves rule turns "Optimization Itself" into "Itselves".
	if lower.ends_with("wolf"):
		return monster_name.substr(0, monster_name.length() - 1) + "ves"
	return monster_name + "s"


## "2 Wolves and 1 Slime" — the text inside the "appeared!" banner. Same counts dictionary every spawn path builds.
static func encounter_count_phrase(counts: Dictionary) -> String:
	var msg_parts: PackedStringArray = []
	for enemy_name in counts:
		var count: int = int(counts[enemy_name])
		var label: String = str(enemy_name)
		if count > 1:
			label = pluralize_monster_name(label)
		msg_parts.append("%d %s" % [count, label])
	return " and ".join(msg_parts)


func _init(scene) -> void:
	_scene = scene


## Mid-battle summon row. MONSTER_TYPES wins when it lists the id; otherwise monsters.json, so a species outside the early-game roster can still join the fight.
## A summoned monster before any scene dresses it: BattleScene's summons and the grind's Clone Self both build it here.
static func build_summon(monster_type: String, taken_names: Array) -> Combatant:
	var monster_data: Dictionary = resolve_summon_record(monster_type)
	if monster_data.is_empty():
		return null
	var enemy := Combatant.new()
	var stats: Dictionary = monster_data["stats"].duplicate()
	stats["name"] = pick_summon_name(str(monster_data["name"]), taken_names)
	enemy.initialize(stats)
	enemy.set_meta("monster_type", monster_type)
	enemy.set_meta("summoned", true)
	for weakness in monster_data.get("weaknesses", []):
		enemy.elemental_weaknesses.append(str(weakness))
	for resistance in monster_data.get("resistances", []):
		enemy.elemental_resistances.append(str(resistance))
	# Catalog species carry their kit; the hardcoded roster does not, and must not pick one up.
	var kit: Variant = monster_data.get("abilities", [])
	if kit is Array and not (kit as Array).is_empty():
		enemy.job = {"abilities": (kit as Array).duplicate(), "name": str(monster_data.get("name", monster_type))}
	return enemy


static func summon_names_taken(enemies: Array) -> Array:
	var out: Array = []
	for e in enemies:
		if is_instance_valid(e) and BattleUIManager.lists_enemy_in_status_panel(e):
			out.append(str(e.combatant_name))
	return out


static func pick_summon_name(base_name: String, taken: Array) -> String:
	if taken.is_empty():
		return base_name
	var used: Dictionary = {}
	for n in taken:
		var s := str(n)
		if s == base_name:
			used[""] = true
			continue
		used[s.trim_prefix(base_name).strip_edges()] = true
	for letter in ["A", "B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L", "M", "N", "O", "P", "Q", "R", "S", "T", "U", "V", "W", "X", "Y", "Z"]:
		if not used.has(letter):
			return base_name + " " + letter
	var i := 2
	while used.has(str(i)):
		i += 1
	return base_name + " " + str(i)


static func resolve_summon_record(monster_type: String) -> Dictionary:
	if monster_type == "":
		return {}
	for mt in MONSTER_TYPES:
		if str(mt.get("id", "")) == monster_type:
			return (mt as Dictionary).duplicate(true)
	var catalog: Dictionary = BattleEnemySpawner.new(null).load_monsters_data()
	if not catalog.has(monster_type):
		return {}
	var row: Variant = catalog[monster_type]
	if not (row is Dictionary):
		return {}
	var stats_in: Variant = (row as Dictionary).get("stats", {})
	if not (stats_in is Dictionary) or (stats_in as Dictionary).is_empty():
		return {}
	var defense: int = int((stats_in as Dictionary).get("defense", 5))
	var abilities: Variant = (row as Dictionary).get("abilities", [])
	return {
		"id": monster_type,
		"name": str((row as Dictionary).get("name", monster_type.replace("_", " ").capitalize())),
		"stats": {
			"max_hp": int((stats_in as Dictionary).get("max_hp", 100)),
			"max_mp": int((stats_in as Dictionary).get("max_mp", 0)),
			"attack": int((stats_in as Dictionary).get("attack", 10)),
			"defense": defense,
			"magic": int((stats_in as Dictionary).get("magic", 5)),
			"magic_defense": int((stats_in as Dictionary).get("magic_defense", int(defense * 0.5))),
			"speed": int((stats_in as Dictionary).get("speed", 10)),
		},
		"weaknesses": (row as Dictionary).get("weaknesses", []),
		"resistances": (row as Dictionary).get("resistances", []),
		"abilities": (abilities as Array).duplicate() if abilities is Array else [],
	}


func spawn_enemies() -> void:
	"""Spawn 1-3 random enemies for the battle - sometimes mixed groups"""
	# Clear any existing enemies. Disconnect known signals before freeing to
	# prevent dangling connections — must cover EVERY signal connected at
	# spawn time (hp_changed, died, status_added, status_removed; see the
	# four .connect() calls at the bottom of this function). Asymmetric
	# cleanup (only the first two) leaves status listeners potentially
	# called with a stale enemy reference if queue_free flushes mid-emit.
	for enemy in _scene.test_enemies:
		if is_instance_valid(enemy):
			for sig_name in ["hp_changed", "died", "status_added", "status_removed"]:
				var sig: Signal = enemy.get(sig_name)
				if sig.get_connections().size() > 0:
					for conn in sig.get_connections():
						sig.disconnect(conn.callable)
			enemy.queue_free()
	_scene.test_enemies.clear()

	# Check for autogrind pre-configured enemies
	if _scene.autogrind_enemy_data.size() > 0:
		spawn_from_data(_scene.autogrind_enemy_data)
		return

	# Check for encounter enemies from exploration (world-specific monsters)
	if _scene.encounter_enemies.size() > 0:
		spawn_encounter_enemies()
		return

	# Check for forced specific enemies (e.g., boss battles)
	if _scene.forced_enemies.size() > 0:
		spawn_forced_enemies()
		return

	# Check for miniboss battle
	if _scene.force_miniboss:
		spawn_miniboss()
		return

	# Random number of enemies (2-3, limited by available positions)
	var max_enemies = mini(3, _scene.enemy_positions.size())
	var num_enemies = randi_range(2, max_enemies)

	# 40% chance of mixed group, 60% chance of same type
	var use_mixed_group = randf() < 0.4 and num_enemies > 1

	# Pick monster types for this encounter
	var monster_types_for_encounter: Array = []
	if use_mixed_group:
		# Pick different types for each enemy
		var available_types = MONSTER_TYPES.duplicate()
		available_types.shuffle()
		for i in range(num_enemies):
			monster_types_for_encounter.append(available_types[i % available_types.size()])
	else:
		# All same type
		var monster_type = MONSTER_TYPES[randi() % MONSTER_TYPES.size()]
		for i in range(num_enemies):
			monster_types_for_encounter.append(monster_type)

	# Track names for encounter message
	var enemy_names: Dictionary = {}

	for i in range(num_enemies):
		var monster_type = monster_types_for_encounter[i]
		var enemy = Combatant.new()

		# Count how many of this type we've spawned for suffix
		var type_count = 0
		for j in range(i):
			if monster_types_for_encounter[j]["id"] == monster_type["id"]:
				type_count += 1

		var stats = monster_type["stats"].duplicate()
		# Only add suffix if there are multiple of the same type. % 3 guards
		# against an out-of-bounds read if num_enemies ever grows past 3
		# (live cap is enemy_positions.size() == 3 today; the modulo matches
		# spawn_from_data and spawn_encounter_enemies so all three spawn
		# paths use the same suffix rule).
		var same_type_total = monster_types_for_encounter.count(monster_type)
		if same_type_total > 1:
			stats["name"] = monster_type["name"] + " " + ["A", "B", "C"][type_count % 3]
		else:
			stats["name"] = monster_type["name"]

		# Slight speed variation for turn order variety
		stats["speed"] = stats["speed"] + i
		# Night scaling seam (msg 2643): applied AFTER speed variation so the +i tiebreaker isn't multiplied. No-op while GameState.night_monster_multiplier is 1.0 (identity, awaiting struktured's ruling).
		stats = apply_night_scaling_to_stats(stats)
		enemy.initialize(stats)
		_scene.add_child(enemy)

		# Store monster type ID for sprite selection
		enemy.set_meta("monster_type", monster_type["id"])

		# Add weaknesses/resistances from monster type
		for weakness in monster_type.get("weaknesses", []):
			enemy.elemental_weaknesses.append(weakness)
		for resistance in monster_type.get("resistances", []):
			enemy.elemental_resistances.append(resistance)

		# Connect signals
		enemy.hp_changed.connect(_scene._on_enemy_hp_changed.bind(i))
		enemy.died.connect(_scene._on_enemy_died.bind(i))
		enemy.status_added.connect(_scene._on_status_added.bind(enemy))
		enemy.status_removed.connect(_scene._on_status_removed.bind(enemy))
		## Tick 143: status-tick damage/heal popups on enemies too.
		enemy.status_tick_damage.connect(_scene._on_status_tick_damage.bind(enemy))
		enemy.status_tick_heal.connect(_scene._on_status_tick_heal.bind(enemy))

		_scene.test_enemies.append(enemy)

		# Track for message
		if monster_type["name"] in enemy_names:
			enemy_names[monster_type["name"]] += 1
		else:
			enemy_names[monster_type["name"]] = 1

	_scene.log_message("[color=gray]%s appeared![/color]" % encounter_count_phrase(enemy_names))

	_scene._update_ui()


func spawn_from_data(enemy_data_array: Array) -> void:
	"""Spawn enemies from pre-configured data dictionaries (used by autogrind system)"""
	var enemy_names: Dictionary = {}
	var encounter_has_boss: bool = false
	var max_enemies = mini(enemy_data_array.size(), _scene.enemy_positions.size())

	for i in range(max_enemies):
		var data = enemy_data_array[i]
		var enemy = Combatant.new()

		var stats = {}
		if data.has("stats"):
			stats = data["stats"].duplicate()
		else:
			stats = {
				"max_hp": data.get("max_hp", 100),
				"max_mp": data.get("max_mp", 20),
				"attack": data.get("attack", 10),
				"defense": data.get("defense", 10),
				"magic": data.get("magic", 10),
				# Codex prints magic_defense; dropping the key makes the fight use defense/2.
				"magic_defense": data.get("magic_defense", int(data.get("defense", 10) * 0.5)),
				"speed": data.get("speed", 8)
			}

		# Count duplicates for suffixing
		var type_id = data.get("id", "unknown")
		var type_name = data.get("name", "Monster")
		var same_type_count = 0
		for j in range(i):
			if enemy_data_array[j].get("id", "") == type_id:
				same_type_count += 1

		var total_same = 0
		for ed in enemy_data_array:
			if ed.get("id", "") == type_id:
				total_same += 1

		if total_same > 1:
			stats["name"] = type_name + " " + ["A", "B", "C"][same_type_count % 3]
		else:
			stats["name"] = type_name

		# Slight speed variation
		stats["speed"] = stats.get("speed", 8) + i
		# msg 2655 live/headless parity: night scaling is NOT applied here. cowir-autogrind's create_scaled_enemy_data owns the upstream call to BattleEnemySpawner.apply_night_scaling_to_stats() so BOTH live (this path) AND headless (_resolve_headless_battle in GameLoop) inherit the same scaled dict by construction. Applying it here would double-scale live-tier grinds.
		enemy.initialize(stats)
		_scene.add_child(enemy)

		# Store monster type ID for sprite selection
		enemy.set_meta("monster_type", type_id)
		## Autogrind builds its enemies as inline dicts, so there is no catalog entry to read `boss` from -- the
		## flags ARE the dict. Without this an autogrind meta-boss fought as a random encounter: no boss banner,
		## no boss music, no boss HP treatment, and the boss-damage passive and boss memory both stayed dark.
		if data.get("is_meta_boss", false) or data.get("is_collapse_boss", false) \
				or data.get("boss", false) or data.get("miniboss", false):
			enemy.set_meta("is_boss", true)
			enemy.set_meta("is_miniboss", true)  # For music selection, as spawn_forced_enemies does
			encounter_has_boss = true
		## Rare-encounter bonus (Hero Mimics 2.5x): BattleManager._get_battle_reward_multiplier reads this meta.
		if data.has("reward_multiplier"):
			enemy.set_meta("reward_multiplier", float(data["reward_multiplier"]))
		if data.get("is_mimic", false):
			enemy.set_meta("is_mimic", true)

		# Add weaknesses/resistances from data
		for weakness in data.get("weaknesses", []):
			enemy.elemental_weaknesses.append(weakness)
		for resistance in data.get("resistances", []):
			enemy.elemental_resistances.append(resistance)

		# Store corruption effects if present
		if data.has("corruption_effects"):
			enemy.set_meta("corruption_effects", data["corruption_effects"])

		# Store counter strategy if present (set by AutogrindSystem.create_scaled_enemy_data)
		if data.has("counter_strategy") and not data["counter_strategy"].is_empty():
			enemy.set_meta("counter_strategy", data["counter_strategy"])

		# Connect signals
		enemy.hp_changed.connect(_scene._on_enemy_hp_changed.bind(i))
		enemy.died.connect(_scene._on_enemy_died.bind(i))
		enemy.status_added.connect(_scene._on_status_added.bind(enemy))
		enemy.status_removed.connect(_scene._on_status_removed.bind(enemy))
		## Tick 143: status-tick damage/heal popups on enemies too.
		enemy.status_tick_damage.connect(_scene._on_status_tick_damage.bind(enemy))
		enemy.status_tick_heal.connect(_scene._on_status_tick_heal.bind(enemy))

		_scene.test_enemies.append(enemy)

		# Track for encounter message
		if type_name in enemy_names:
			enemy_names[type_name] += 1
		else:
			enemy_names[type_name] = 1

	var phrase: String = encounter_count_phrase(enemy_names)
	## Same tail as spawn_forced_enemies: the banner is emitted here, so the metas alone never reach it.
	if encounter_has_boss:
		_announce_boss_banner(["[color=yellow]   %s appeared![/color]" % phrase])
	else:
		_scene.log_message("[color=gray]%s appeared![/color]" % phrase)

	_scene._update_ui()


func spawn_forced_enemies() -> void:
	"""Spawn specific enemies from the forced_enemies array (e.g., boss battles)"""
	# Load monster data
	var monsters_data = load_monsters_data()
	if monsters_data.is_empty():
		push_error("Failed to load monsters.json - falling back to random enemies")
		_scene.forced_enemies.clear()
		spawn_enemies()
		return

	var enemy_names: Array = []
	var is_boss_battle = false
	var intro_spoken_by: String = GameState.boss_intro_cutscene_for if GameState else ""
	if GameState:
		GameState.boss_intro_cutscene_for = ""

	for i in range(_scene.forced_enemies.size()):
		var enemy_id = _scene.forced_enemies[i]
		if not monsters_data.has(enemy_id):
			push_warning("Unknown monster ID: %s" % enemy_id)
			continue

		var monster_data = monsters_data[enemy_id]
		var enemy = Combatant.new()
		## Tick 142: prettify enemy_id when monsters.json lacks a "name".
		## The Combatant.name field flows into the battle log, damage
		## popups, gloat lines, and bestiary entries — a raw snake_case
		## leak here surfaces in dozens of player-facing places.
		var stats = {
			"name": monster_data.get("name", enemy_id.replace("_", " ").capitalize()),
			"max_hp": monster_data["stats"].get("max_hp", 100),
			"max_mp": monster_data["stats"].get("max_mp", 0),
			"attack": monster_data["stats"].get("attack", 10),
			"defense": monster_data["stats"].get("defense", 5),
			"magic": monster_data["stats"].get("magic", 5),
			# Codex prints magic_defense; dropping the key makes the fight use defense/2.
			"magic_defense": monster_data["stats"].get("magic_defense", int(monster_data["stats"].get("defense", 5) * 0.5)),
			"speed": monster_data["stats"].get("speed", 10)
		}
		enemy.initialize(stats)
		_scene.add_child(enemy)

		# Store monster type ID for sprite selection
		enemy.set_meta("monster_type", enemy_id)
		if monster_data.get("boss", false) or monster_data.get("miniboss", false):
			enemy.set_meta("is_boss", true)
			enemy.set_meta("is_miniboss", true)  # For music selection
			is_boss_battle = true
			# Store dialogue data for this boss
			if monster_data.has("dialogue"):
				_scene._boss_dialogue_data = monster_data["dialogue"]
				## A duel retry already heard this intro (spec 2026-06-30: retry drops straight to battle); copy, the row is the cached database.
				if intro_spoken_by == enemy_id:
					var dlg: Dictionary = (monster_data["dialogue"] as Dictionary).duplicate(true)
					dlg.erase("intro")
					_scene._boss_dialogue_data = dlg

		# Set abilities from monster data so AI can use them
		if monster_data.has("abilities"):
			enemy.job = {"abilities": monster_data["abilities"], "name": monster_data.get("name", enemy_id.replace("_", " ").capitalize())}

		# Store Masterite metadata for specialized AI
		if monster_data.get("masterite", false):
			enemy.set_meta("masterite", true)
			enemy.set_meta("masterite_type", monster_data.get("masterite_type", ""))
			enemy.set_meta("masterite_phase", monster_data.get("masterite_phase", 1))

		# Wave E — BossDialogue persona handle. Source priority:
		#   1) GameState.pending_boss_defeat.boss_llm_persona_id (dungeon override)
		#   2) monster_data.boss_llm_persona_id (per-monster data)
		# Falls back to monster_type at runtime (no meta needed if persona
		# id equals monster_type, e.g. chancellor_mordaine).
		var persona_id: String = monster_data.get("boss_llm_persona_id", "")
		if GameState and GameState.pending_boss_defeat is Dictionary:
			var pbd_persona: String = str(GameState.pending_boss_defeat.get("boss_llm_persona_id", ""))
			if pbd_persona != "":
				persona_id = pbd_persona
		if persona_id != "":
			enemy.set_meta("llm_persona_id", persona_id)

		# Connect signals
		enemy.hp_changed.connect(_scene._on_enemy_hp_changed.bind(i))
		enemy.died.connect(_scene._on_enemy_died.bind(i))
		enemy.status_added.connect(_scene._on_status_added.bind(enemy))
		enemy.status_removed.connect(_scene._on_status_removed.bind(enemy))
		## Tick 143: status-tick damage/heal popups on enemies too.
		enemy.status_tick_damage.connect(_scene._on_status_tick_damage.bind(enemy))
		enemy.status_tick_heal.connect(_scene._on_status_tick_heal.bind(enemy))

		_scene.test_enemies.append(enemy)
		enemy_names.append(stats["name"])

	# Zero valid ids must NEVER reach start_battle: an empty enemy
	# party trips "all enemies dead" on the first victory check and the
	# battle reports an instant WIN — a typo'd boss/duel id would set
	# defeat flags for a fight that never happened. Mirror the
	# encounter path's fallback so the battle is real and diagnosable.
	if _scene.test_enemies.is_empty():
		push_error("BattleEnemySpawner: forced_enemies %s produced ZERO spawns — falling back to random encounter" % str(_scene.forced_enemies))
		_scene.forced_enemies.clear()
		spawn_enemies()
		return

	# Announcement based on battle type
	if is_boss_battle:
		var boss_lines: Array[String] = []
		for enemy_name in enemy_names:
			boss_lines.append("[color=yellow]   %s appeared![/color]" % enemy_name)
		_announce_boss_banner(boss_lines)
	else:
		for enemy_name in enemy_names:
			_scene.log_message("[color=yellow]%s appeared![/color]" % enemy_name)

	_scene._update_ui()


## Shared so the two spawn paths cannot drift. This was a block gated on a LOCAL
## inside spawn_forced_enemies, so a boss reached from exploration got no banner
## at all — zero in struktured's whole 2026-10-05 session, Mordaine included.
func _announce_boss_banner(body: Array[String], title: String = "[color=orange]   👑  BOSS BATTLE!  👑[/color]") -> void:
	var rule: String = "[color=%s]═══════════════════════════════[/color]" % AccessibilityPalette.penalty_bbcode()
	_scene.log_message("")
	_scene.log_message(rule)
	_scene.log_message(title)
	for line in body:
		_scene.log_message(line)
	_scene.log_message(rule)
	_scene.log_message("")


## "<species>@elite" is not a catalog key. The base species is. Empty when this id is not that marker.
func _encounter_base_id(enemy_id: String, monsters_data: Dictionary) -> String:
	if EncounterSystem == null:
		return ""
	if EncounterSystem.spawn_level_of(enemy_id) > 0:
		var species: String = EncounterSystem.spawn_base_id(enemy_id)
		return species if monsters_data.has(species) else ""
	var suffix := str(EncounterSystem.ELITE_SUFFIX)
	if suffix == "" or not enemy_id.ends_with(suffix):
		return ""
	var base_id := enemy_id.substr(0, enemy_id.length() - suffix.length())
	if monsters_data.has(base_id):
		return base_id
	return ""


## Flagged species already scale inside _create_enemy_data; a spawn marker must not scale them again.
func _scaled_field_elite_data(base_id: String) -> Dictionary:
	if EncounterSystem == null or not EncounterSystem.has_method("_create_enemy_data"):
		return {}
	var data: Dictionary = EncounterSystem._create_enemy_data(base_id)
	if bool(data.get("field_elite", false)):
		return data
	if EncounterSystem.has_method("_apply_field_elite_scaling"):
		return EncounterSystem._apply_field_elite_scaling(data)
	return data


func spawn_encounter_enemies() -> void:
	"""Spawn enemies from encounter_enemies IDs (world-specific random encounters)"""
	var monsters_data = load_monsters_data()

	var valid_ids: Array = []
	for eid in _scene.encounter_enemies:
		var key := str(eid)
		if monsters_data.has(key) or _encounter_base_id(key, monsters_data) != "":
			valid_ids.append(key)
		else:
			push_warning("Unknown encounter enemy ID: %s — skipping" % key)

	# Fall back to hardcoded MONSTER_TYPES if no valid IDs found
	if valid_ids.is_empty():
		push_warning("No valid encounter enemies found, falling back to defaults")
		_scene.encounter_enemies.clear()
		spawn_enemies()
		return

	var max_enemies = mini(valid_ids.size(), _scene.enemy_positions.size())
	var enemy_names: Dictionary = {}
	var encounter_has_boss: bool = false
	var intro_spoken_by: String = GameState.boss_intro_cutscene_for
	GameState.boss_intro_cutscene_for = ""

	for i in range(max_enemies):
		var enemy_id: String = str(valid_ids[i])
		var base_id := _encounter_base_id(enemy_id, monsters_data)
		var elite_data: Dictionary = {}
		var is_field_elite := false
		if base_id != "" and EncounterSystem.spawn_level_of(enemy_id) > 0:
			elite_data = EncounterSystem._create_enemy_data(enemy_id)   # a floor's re-levelled spawn
		elif base_id != "":
			elite_data = _scaled_field_elite_data(base_id)
			is_field_elite = true
		else:
			base_id = enemy_id
		var monster_data: Dictionary = monsters_data[base_id]
		var enemy = Combatant.new()

		var stats: Dictionary
		if not elite_data.is_empty():
			var catalog_stats: Dictionary = monster_data.get("stats", {})
			stats = {
				"name": elite_data.get("name", monster_data.get("name", base_id.replace("_", " ").capitalize())),
				"max_hp": elite_data.get("max_hp", catalog_stats.get("max_hp", 100)),
				"max_mp": elite_data.get("max_mp", catalog_stats.get("max_mp", 0)),
				"attack": elite_data.get("attack", catalog_stats.get("attack", 10)),
				"defense": elite_data.get("defense", catalog_stats.get("defense", 5)),
				"magic": elite_data.get("magic", catalog_stats.get("magic", 5)),
				"magic_defense": elite_data.get("magic_defense", catalog_stats.get("magic_defense", int(catalog_stats.get("defense", 5) * 0.5))),
				"speed": elite_data.get("speed", catalog_stats.get("speed", 10)),
			}
		else:
			stats = {
				"name": monster_data.get("name", enemy_id.replace("_", " ").capitalize()),
				"max_hp": monster_data["stats"].get("max_hp", 100),
				"max_mp": monster_data["stats"].get("max_mp", 0),
				"attack": monster_data["stats"].get("attack", 10),
				"defense": monster_data["stats"].get("defense", 5),
				"magic": monster_data["stats"].get("magic", 5),
				# Codex prints magic_defense; dropping the key makes the fight use defense/2.
				"magic_defense": monster_data["stats"].get("magic_defense", int(monster_data["stats"].get("defense", 5) * 0.5)),
				"speed": monster_data["stats"].get("speed", 10)
			}

		# Count duplicates for suffixing (e.g., Clockwork Sentinel A, B, C)
		var same_type_count = 0
		for j in range(i):
			if valid_ids[j] == enemy_id:
				same_type_count += 1
		var total_same = valid_ids.count(enemy_id)
		if total_same > 1:
			stats["name"] = stats["name"] + " " + ["A", "B", "C"][same_type_count % 3]

		# Slight speed variation for turn order variety
		stats["speed"] = stats["speed"] + i

		enemy.initialize(stats)
		_scene.add_child(enemy)

		# Base species id: sprites, bestiary credit, and the catalog drop table all key on it.
		enemy.set_meta("monster_type", base_id)
		if not elite_data.is_empty():
			enemy.set_meta("exp_reward", int(elite_data.get("exp_reward", 0)))
			enemy.set_meta("gold_reward", int(elite_data.get("gold_reward", 0)))
			if int(elite_data.get("spawn_level", 0)) > 0:
				enemy.set_meta("spawn_level", int(elite_data["spawn_level"]))

		# Set abilities from monster data so AI can use them
		var ability_source: Dictionary = elite_data if not elite_data.is_empty() else monster_data
		if ability_source.has("abilities"):
			enemy.job = {"abilities": ability_source["abilities"], "name": str(stats.get("name", base_id))}

		# Every exploration battle arrives here: GameLoop passes is_encounter=true
		# for ALL of them, bosses included, so the dragons / Warden / Mordaine
		# took this path and never got the flag spawn_forced_enemies sets at :481.
		if monster_data.get("boss", false) or monster_data.get("miniboss", false):
			enemy.set_meta("is_boss", true)
			enemy.set_meta("is_miniboss", true)
			encounter_has_boss = true
			if monster_data.has("dialogue"):
				## The dungeon's boss_cutscene_id is the intro on this path (12 of 12 declare one), and an
				## in-battle intro ALSO skips BattleManager.start_battle at BattleScene:885. Copy, never
				## erase in place: load_monsters_data returns the cached EncounterSystem.monster_database.
				var dlg: Dictionary = (monster_data["dialogue"] as Dictionary).duplicate(true)
				## Only a door whose cutscene just spoke the intro drops it; a floor re-level or a pool miniboss has no cutscene.
				if intro_spoken_by == base_id:
					dlg.erase("intro")
				_scene._boss_dialogue_data = dlg
		elif is_field_elite and not encounter_has_boss and EncounterSystem.has_method("field_elite_lines"):
			## No cutscene precedes an elite, so its intro stays; it speaks without becoming a boss (no banner, no boss music).
			var elite_lines: Dictionary = EncounterSystem.field_elite_lines(base_id)
			if not elite_lines.is_empty():
				enemy.set_meta("field_elite_speaker", true)
				_scene._boss_dialogue_data = elite_lines
		elif not is_field_elite and not encounter_has_boss and _scene.get("autogrind_console_mode") != true and _pool_intro_lines(base_id, monster_data).size() > 0:
			## A pool monster's monsters.json intro plays on its first live sighting only; the fight's first unheard species speaks.
			var existing = _scene._boss_dialogue_data
			if not (existing is Dictionary and not (existing as Dictionary).is_empty()):
				enemy.set_meta("pool_intro_speaker", true)
				_scene._boss_dialogue_data = _pool_intro_lines(base_id, monster_data)

		# Store Masterite metadata for specialized AI
		if monster_data.get("masterite", false):
			enemy.set_meta("masterite", true)
			enemy.set_meta("masterite_type", monster_data.get("masterite_type", ""))

		# Elite data renames the catalog's weaknesses/resistances to elemental_*.
		if not elite_data.is_empty():
			for weakness in elite_data.get("elemental_weaknesses", []):
				enemy.elemental_weaknesses.append(str(weakness))
			for resistance in elite_data.get("elemental_resistances", []):
				enemy.elemental_resistances.append(str(resistance))
		else:
			for weakness in monster_data.get("weaknesses", []):
				enemy.elemental_weaknesses.append(weakness)
			for resistance in monster_data.get("resistances", []):
				enemy.elemental_resistances.append(resistance)

		# Connect signals
		enemy.hp_changed.connect(_scene._on_enemy_hp_changed.bind(i))
		enemy.died.connect(_scene._on_enemy_died.bind(i))
		enemy.status_added.connect(_scene._on_status_added.bind(enemy))
		enemy.status_removed.connect(_scene._on_status_removed.bind(enemy))
		## Tick 143: status-tick damage/heal popups on enemies too.
		enemy.status_tick_damage.connect(_scene._on_status_tick_damage.bind(enemy))
		enemy.status_tick_heal.connect(_scene._on_status_tick_heal.bind(enemy))

		_scene.test_enemies.append(enemy)

		# Track for encounter message
		var display_name = monster_data.get("name", enemy_id.replace("_", " ").capitalize())
		if display_name in enemy_names:
			enemy_names[display_name] += 1
		else:
			enemy_names[display_name] = 1

	var phrase: String = encounter_count_phrase(enemy_names)
	if encounter_has_boss:
		_announce_boss_banner(["[color=yellow]   %s appeared![/color]" % phrase])
	else:
		_scene.log_message("[color=gray]%s appeared![/color]" % phrase)

	_scene._panels_soon()  # start_battle repaints both panels in this same frame


## Who leads a boss fight: of the flagged enemies (both metas are stamped for either), a catalog boss:true outranks a miniboss, then line order; -1 when none.
static func lead_boss_index(monster_ids: Array, flagged: Array, catalog: Dictionary) -> int:
	var lead := -1
	for i in monster_ids.size():
		if i >= flagged.size() or not bool(flagged[i]):
			continue
		var row: Variant = catalog.get(EncounterSystem.spawn_base_id(str(monster_ids[i])), {})
		if row is Dictionary and bool((row as Dictionary).get("boss", false)):
			return i
		if lead < 0:
			lead = i
	return lead


func load_monsters_data() -> Dictionary:
	"""Get monster definitions from EncounterSystem autoload (cached at startup)"""
	if EncounterSystem and not EncounterSystem.monster_database.is_empty():
		return EncounterSystem.monster_database
	# Fallback: load from disk if autoload unavailable (e.g., tests)
	# Tick 322: every failure mode push_warns instead of silently returning
	# an empty dict. Pre-fix all 4 disk-load failures (file missing / open
	# fail / parse fail / non-Dict root) just returned {}; callers fell
	# through to "no valid IDs found" or "Failed to load monsters.json"
	# with no insight into which step actually broke. Symptom looked like
	# "encounter spawning is broken" but the root cause (file gone, file
	# locked, syntax error, wrong root type) was invisible. Same silent-
	# fallback class as ticks 303-306.
	var file_path = "res://data/monsters.json"
	if not FileAccess.file_exists(file_path):
		push_warning("[BattleEnemySpawner] load_monsters_data: monsters.json not found at %s — encounter spawning will fall back to MONSTER_TYPES defaults" % file_path)
		return {}
	var file = FileAccess.open(file_path, FileAccess.READ)
	if not file:
		push_warning("[BattleEnemySpawner] load_monsters_data: monsters.json exists but FileAccess.open failed (error: %s) — file likely locked or permission-denied" % FileAccess.get_open_error())
		return {}
	var json_string = file.get_as_text()
	file.close()
	var json = JSON.new()
	if json.parse(json_string) != OK:
		push_warning("[BattleEnemySpawner] load_monsters_data: monsters.json parse error: %s — encounter spawning will fall back to MONSTER_TYPES defaults" % json.get_error_message())
		return {}
	if not (json.data is Dictionary):
		push_warning("[BattleEnemySpawner] load_monsters_data: monsters.json parsed but root is not a Dictionary (got %s) — encounter spawning will fall back to MONSTER_TYPES defaults" % typeof(json.data))
		return {}
	return json.data


## intro + low_hp of a non-boss species whose first-sighting intro this save has not heard; {} otherwise.
func _pool_intro_lines(species: String, monster_data: Dictionary) -> Dictionary:
	var dlg = monster_data.get("dialogue", {})
	if not (dlg is Dictionary) or not (dlg as Dictionary).has("intro") or GameState == null:
		return {}
	if not GameState.has_method("pool_intro_heard") or GameState.pool_intro_heard(species):
		return {}
	var out := {}
	for key in ["intro", "low_hp"]:
		if (dlg as Dictionary).has(key):
			out[key] = (dlg[key] as Array).duplicate()
	return out


func spawn_miniboss() -> void:
	"""Spawn a single miniboss enemy"""
	# Pick a random miniboss
	var boss_type = MINIBOSS_TYPES[randi() % MINIBOSS_TYPES.size()]

	var enemy = Combatant.new()
	var stats = boss_type["stats"].duplicate()
	stats["name"] = boss_type["name"]
	enemy.initialize(stats)
	_scene.add_child(enemy)

	# Store monster type ID for sprite selection
	enemy.set_meta("monster_type", boss_type["id"])
	## This door had no dialogue at all; it speaks its monsters.json row like the pool roll does (no cutscene precedes it).
	var row: Dictionary = load_monsters_data().get(str(boss_type["id"]), {})
	if row.get("dialogue", null) is Dictionary:
		_scene._boss_dialogue_data = (row["dialogue"] as Dictionary).duplicate(true)
	## BOTH, as the other three spawn paths do for any monster flagged boss or miniboss. These two ARE
	## flagged miniboss in monsters.json, so the same Cave Troll was a boss through an encounter and an
	## ordinary enemy through this door -- five is_boss consumers have no is_miniboss fallback.
	enemy.set_meta("is_boss", true)
	enemy.set_meta("is_miniboss", true)

	# Add weaknesses/resistances
	for weakness in boss_type.get("weaknesses", []):
		enemy.elemental_weaknesses.append(weakness)
	for resistance in boss_type.get("resistances", []):
		enemy.elemental_resistances.append(resistance)

	# Connect signals
	enemy.hp_changed.connect(_scene._on_enemy_hp_changed.bind(0))
	enemy.died.connect(_scene._on_enemy_died.bind(0))
	enemy.status_added.connect(_scene._on_status_added.bind(enemy))
	enemy.status_removed.connect(_scene._on_status_removed.bind(enemy))
	## Tick 143: status-tick damage/heal popups (single-boss path).
	enemy.status_tick_damage.connect(_scene._on_status_tick_damage.bind(enemy))
	enemy.status_tick_heal.connect(_scene._on_status_tick_heal.bind(enemy))

	_scene.test_enemies.append(enemy)

	## Through the shared banner, keeping its own title: a hand-rolled copy of these six lines is what
	## the helper's "so the two spawn paths cannot drift" comment exists to prevent.
	_announce_boss_banner(["[color=yellow]   %s appeared![/color]" % boss_type["name"]],
		"[color=orange]   ⚔️  MINIBOSS BATTLE!  ⚔️[/color]")

	_scene._update_ui()
