extends Node
class_name MonsterSpawner

## MonsterSpawner - Manages visible roaming monsters on the overworld
## Spawns monsters from the zone pool and keeps them within screen + buffer range

const RoamingMonsterScript = preload("res://src/exploration/RoamingMonster.gd")
## The elite marker by preload, not via the autoload: a static rule must not need a live singleton to read a const.
const EncounterSystemScript = preload("res://src/encounters/EncounterSystem.gd")

signal monster_touched(monster_id: String, monster_types: Array, is_elite: bool)

const TILE_SIZE: int = 32
const SPAWN_COUNT_MIN: int = 3
const SPAWN_COUNT_MAX: int = 5
const MIN_SPAWN_DIST_FROM_PLAYER: float = 200.0  # Must be >2x CHASE_RADIUS (96) for reaction time
const MIN_MONSTER_SEPARATION: float = 64.0
const DESPAWN_DISTANCE: float = 640.0
const SPAWN_BUFFER: float = 480.0
const CHECK_INTERVAL: float = 3.0
## A touched roamer's group: up to this many extra copies of its species join it.
const GROUP_EXTRA_MAX: int = 2
## Chained encounters (struktured 2026-10-31): enemies one battle holds -- BattleScene has this many enemy_positions.
const CHAIN_CAPACITY: int = 3
## A chain never runs longer than this many back-to-back battles; groups past it stay on the field. 4 wiped autobattle 0/20 even in W1 (cowir-autogrind BAL_CHAIN, 2026-11-01).
const CHAIN_MAX_BATTLES: int = 2
## A new party's first wins are against one roamer at a time (#1252): on autobattle it beats one wolf 26 times in 27, three about 2 in 3.
const FIRST_FIGHTS_ALONE: int = 3


## Per-instance map dimensions (in tiles). Default to the W1 OverworldScene
## size (100x70), but each overworld script should call set_map_size with its
## own MAP_WIDTH / MAP_HEIGHT after add_child so candidate spawn positions
## clamp to the actual playable area.
##
## Tick 84: pre-fix these were `const`, so W2-W6 (smaller maps: 40x35 to
## 60x50) tried to spawn monsters in coordinates well outside their actual
## bounds. _is_impassable_tile rejected most of them via "no tile data" but
## that meant ~50-70% of spawn attempts were wasted, reducing effective
## monster density in the smaller worlds (worst case W6 Abstract: 40*35 /
## 100*70 = 20% of attempted area was real).
var map_width: int = 100
var map_height: int = 70


func set_map_size(w: int, h: int) -> void:
	"""Configure per-overworld map dimensions. Called by each overworld
	script after add_child. Spawn-position picker clamps candidates to
	(TILE_SIZE, map_width*TILE_SIZE - TILE_SIZE) so attempts land
	inside the actual playable area instead of wasting on dead space."""
	if w > 0:
		map_width = w
	if h > 0:
		map_height = h

## Safe zones (tile rect) where no monsters spawn. Format: Rect2(tile_x, tile_y, w, h)
## Safe-zone rectangles in TILE coordinates: [tile_x, tile_y, width, height].
## Spawner walks every rect and refuses to spawn monsters inside any of them.
##
## Each rect is a 10x8 buffer whose origin is the live entrance tile minus (4, 4).
## The 2026-08-22 resize multiplied every authored cell by MAP_SCALE (W1's gate
## moved with the PNG, to tile (8, 50)) and these rects stayed on the pre-resize
## grid, so roamers spawned on the door the list claimed to protect. W3 was only
## covered by coincidence with a W1 rect that no longer contains Brasston.
## A single global list means one world's rect is also "safe" in the others.
const SAFE_ZONE_RECTS: Array = [
	# W1 Harmonia — PNG landmark V at (8, 50); two tiles wider to the east, where a New Game starts, and two taller
	# to the south, where the first chest stands
	[4, 46, 12, 10],
	# W2 Maple Heights — (43, 9) * MAP_SCALE 3
	[125, 23, 10, 8],
	# W3 Brasston — (11, 26) * MAP_SCALE 3
	[29, 74, 10, 8],
	# W4 Rivet Row — (52, 16) * MAP_SCALE 3
	[152, 44, 10, 8],
	# W5 Node Prime — (49, 20) * MAP_SCALE 3
	[143, 56, 10, 8],
	# W6 Vertex — (19, 16) * MAP_SCALE 2
	[34, 28, 10, 8],
]

var _player: Node2D = null
var _monsters: Array = []
var _enemy_pool: Array = ["slime", "bat", "goblin"]
var _spawn_parent: Node2D = null
const ELITE_DATA: String = "res://data/field_elites.json"
var _elite_cfg: Dictionary = {}
var _elite_cfg_loaded: bool = false
var _last_elite_at: float = -100000.0
var _check_timer: float = 0.0
var _enabled: bool = true


func _ready() -> void:
	_spawn_parent = Node2D.new()
	_spawn_parent.name = "RoamingMonsters"
	get_parent().add_child(_spawn_parent)


func _process(delta: float) -> void:
	if not _enabled or not _player or not is_instance_valid(_player):
		return
	# Respect encounter rate setting — runtime lookup for preload safety.
	var gs = get_tree().root.get_node_or_null("GameState") if is_inside_tree() else null
	if gs and gs.encounter_rate_multiplier <= 0.0:
		_despawn_all()
		return

	_check_timer -= delta
	if _check_timer <= 0.0:
		_check_timer = CHECK_INTERVAL
		_cull_far_monsters()
		_fill_monsters()


func setup(player: Node2D, enemy_pool: Array) -> void:
	_player = player
	_enemy_pool = enemy_pool if not enemy_pool.is_empty() else ["slime", "bat", "goblin"]
	_fill_monsters()


func set_enemy_pool(pool: Array) -> void:
	_enemy_pool = pool if not pool.is_empty() else ["slime", "bat", "goblin"]


func set_enabled(enabled: bool) -> void:
	_enabled = enabled
	if not enabled:
		_despawn_all()


func _fill_monsters() -> void:
	# Dissolve any roamer whose species was unwritten since it spawned — the extermination is visible, not just statistical
	if GameState and "permakilled_monster_types" in GameState and not GameState.permakilled_monster_types.is_empty():
		for m in _monsters:
			if is_instance_valid(m) and str(m.monster_id) in GameState.permakilled_monster_types:
				m.queue_free()
	var target = randi_range(SPAWN_COUNT_MIN, SPAWN_COUNT_MAX)
	var alive = _monsters.filter(func(m): return is_instance_valid(m))
	_monsters = alive
	var needed = target - _monsters.size()
	for _i in range(needed):
		_try_spawn_monster()
	_try_spawn_elite()


## Field elites -- BD2-style stationary rares. Rolled once per fill tick and only when none
## is alive, so the rate is governed by data/field_elites.json rather than by how often the
## spawner happens to run. struktured 2026-09-06: "There should be a really bad ass RE on
## the overworld more often. I never see one."
func _try_spawn_elite() -> void:
	if not _player or not is_instance_valid(_player):
		return
	var cfg := _elite_config()
	if cfg.is_empty():
		return
	var spawn: Dictionary = cfg.get("spawn", {})
	var alive := 0
	for m in _monsters:
		if is_instance_valid(m) and m.get("elite") == true:
			alive += 1
	if alive >= int(spawn.get("max_alive", 1)):
		return
	var now := float(Time.get_ticks_msec()) / 1000.0
	if now - _last_elite_at < float(spawn.get("min_seconds_between", 300.0)):
		return
	if randf() >= float(spawn.get("chance_per_fill", 0.012)):
		return

	var mid := _elite_species_for_world(cfg)
	if mid == "":
		return
	# Permakill applies to elites too -- an exterminated species does not come back as a rare.
	if GameState and "permakilled_monster_types" in GameState and mid in GameState.permakilled_monster_types:
		return
	var candidate := _find_spawn_position()
	if candidate == Vector2.ZERO:
		return

	_last_elite_at = now
	var monster = RoamingMonsterScript.new()
	monster.monster_id = mid
	monster.monster_types = [mid]
	monster.elite = true
	monster.global_position = candidate
	monster.set_player_ref(_player)
	monster.ground_check = can_roam
	monster.touched.connect(_on_monster_touched.bind(monster))
	_spawn_parent.add_child(monster)
	_monsters.append(monster)


func _elite_config() -> Dictionary:
	if _elite_cfg_loaded:
		return _elite_cfg
	_elite_cfg_loaded = true
	var f := FileAccess.open(ELITE_DATA, FileAccess.READ)
	if f == null:
		push_warning("[ELITE] %s missing -- field elites disabled" % ELITE_DATA)
		return _elite_cfg
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		push_error("[ELITE] %s did not parse as an object -- field elites disabled" % ELITE_DATA)
		return _elite_cfg
	_elite_cfg = parsed
	return _elite_cfg


## World id comes from the overworld scene that owns this spawner, so one data table serves
## all six. An unmapped world simply has no elite rather than borrowing another world's.
func _elite_species_for_world(cfg: Dictionary) -> String:
	var per: Dictionary = cfg.get("per_world", {})
	var world := ""
	var host: Node = get_parent()
	if host != null:
		var w = host.get("MAP_WORLD")
		if w != null:
			world = str(w)
	if world == "" or not per.has(world):
		return ""
	return str(per[world])


func _try_spawn_monster() -> void:
	if not _player or not is_instance_valid(_player):
		return

	var candidate = _find_spawn_position()
	if candidate == Vector2.ZERO:
		return

	var pool = _get_valid_pool_for_overworld()
	# Necromancer permakill holds for roaming spawns too — the THIRD spawn path (encounter pools + autogrind roster already filter)
	if EncounterSystem and EncounterSystem.has_method("_filter_permakilled"):
		pool = EncounterSystem._filter_permakilled(pool)
	if pool.is_empty():
		return

	var mid = pool[randi() % pool.size()]
	var monster = RoamingMonsterScript.new()
	monster.monster_id = mid
	monster.monster_types = [mid]
	monster.global_position = candidate
	monster.set_player_ref(_player)
	monster.ground_check = can_roam
	monster.touched.connect(_on_monster_touched.bind(monster))
	_spawn_parent.add_child(monster)
	_monsters.append(monster)


## Where the player is DRAWN: Mode 7 shows them north of their true point, and a roamer touches them there.
func _player_seen_pos() -> Vector2:
	return _player.global_position + RoamingMonsterScript.seen_offset()


func _find_spawn_position() -> Vector2:
	var player_pos = _player_seen_pos()
	var map_px_w = map_width * TILE_SIZE
	var map_px_h = map_height * TILE_SIZE

	for _attempt in range(20):
		var angle = randf() * TAU
		var radius = randf_range(MIN_SPAWN_DIST_FROM_PLAYER + 32.0, SPAWN_BUFFER)
		var candidate = player_pos + Vector2(cos(angle), sin(angle)) * radius
		candidate.x = clampf(candidate.x, TILE_SIZE, map_px_w - TILE_SIZE)
		candidate.y = clampf(candidate.y, TILE_SIZE, map_px_h - TILE_SIZE)

		if _in_safe_zone(candidate):
			continue
		if _too_close_to_others(candidate):
			continue
		if _is_impassable_tile(candidate) or not _host_ground(candidate):
			continue
		return candidate

	return Vector2.ZERO


const WATER_CROSSERS_PATH: String = "res://data/overworld_water_crossers.json"
static var _water_crossers: Array = []
static var _water_crossers_read: bool = false


## Species that fly or float may cross water and other ground a walker cannot stand on; the list is data.
static func crosses_water(species: String) -> bool:
	if not _water_crossers_read:
		_water_crossers_read = true
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(WATER_CROSSERS_PATH)) if FileAccess.file_exists(WATER_CROSSERS_PATH) else null
		if parsed is Dictionary:
			_water_crossers = parsed.get("species", [])
	return _water_crossers.has(species)


## A roamer's next step: allowed on ground the map says a walker can stand on, or anywhere for a species that crosses water.
func can_roam(pos: Vector2, species: String) -> bool:
	return not in_harmonias_box(pos) and (_host_ground(pos) or crosses_water(species))


## A New Game starts in Harmonia's box, so roamers turn back at its edge. SAFE_ZONE_RECTS lists every world's villages for spawning; only the W1 map has this one.
func in_harmonias_box(pos: Vector2) -> bool:
	var host: Node = get_parent()
	if host == null or not "spawn_points" in host or not host.spawn_points.has("village_entrance"):
		return false
	var box: Array = SAFE_ZONE_RECTS[0]
	return Rect2(box[0] * TILE_SIZE, box[1] * TILE_SIZE, box[2] * TILE_SIZE, box[3] * TILE_SIZE).has_point(pos)


## The owning map's own answer; a map with no such rule allows every step, as before.
func _host_ground(pos: Vector2) -> bool:
	var host: Node = get_parent()
	return host == null or not host.has_method("walker_can_stand") or bool(host.walker_can_stand(pos))


func _in_safe_zone(pos: Vector2) -> bool:
	var tx = int(pos.x / TILE_SIZE)
	var ty = int(pos.y / TILE_SIZE)
	for rect_arr in SAFE_ZONE_RECTS:
		var rx: int = rect_arr[0]
		var ry: int = rect_arr[1]
		var rw: int = rect_arr[2]
		var rh: int = rect_arr[3]
		if tx >= rx and tx < rx + rw and ty >= ry and ty < ry + rh:
			return true
	return false


func _is_impassable_tile(pos: Vector2) -> bool:
	# Check if the tile at this position has collision (= impassable)
	var tilemap = get_parent().get_node_or_null("TileMap") as TileMapLayer
	if not tilemap:
		return false
	var tile_pos = tilemap.local_to_map(pos)
	var tile_data = tilemap.get_cell_tile_data(tile_pos)
	if not tile_data:
		return true  # No tile = out of bounds, don't spawn
	# Check if tile has any collision polygons (impassable tiles have physics)
	return tile_data.get_collision_polygons_count(0) > 0


func _too_close_to_others(pos: Vector2) -> bool:
	for m in _monsters:
		if not is_instance_valid(m):
			continue
		if m.global_position.distance_to(pos) < MIN_MONSTER_SEPARATION:
			return true
	return false


func _cull_far_monsters() -> void:
	if not _player or not is_instance_valid(_player):
		return
	var player_pos = _player_seen_pos()
	var alive: Array = []
	for m in _monsters:
		if not is_instance_valid(m):
			continue
		# A FIELD ELITE IS A LANDMARK, NOT A ROAMER. It does not wander, and struktured's
		# brief is that it "just sits there" and you "make contact to DECIDE to fight it".
		# Culling it on distance made that decision one-way: fighting it preserved it (it
		# fades and respawns at its origin), while declining and walking 640px away deleted
		# it permanently and the 5-minute cooldown had to elapse before another could roll
		# anywhere. Ignoring a rare must not destroy it. max_alive bounds the cost at one.
		if m.get("elite") == true:
			alive.append(m)
			continue
		if m.global_position.distance_to(player_pos) > DESPAWN_DISTANCE:
			# Tick 85: deactivate BEFORE queue_free — matches _despawn_all.
			# queue_free is end-of-frame, so without deactivate() any
			# body_entered signal queued for this physics frame can still
			# trigger a battle for a monster that's already being culled.
			# Worst case: player walks past the DESPAWN_DISTANCE edge and
			# brushes a culling monster, getting a battle for an enemy
			# that should have vanished.
			if m.has_method("deactivate"):
				m.deactivate()
			m.queue_free()
		else:
			alive.append(m)
	_monsters = alive


func _despawn_all() -> void:
	for m in _monsters:
		if is_instance_valid(m):
			# Deactivate synchronously so any touch() signal queued
			# for this physics frame doesn't leak into battle after
			# exploration was paused (menu opened).
			if m.has_method("deactivate"):
				m.deactivate()
			m.queue_free()
	_monsters.clear()


func _get_valid_pool_for_overworld() -> Array:
	# The per-world roster IS the curation — a medieval sprite-id whitelist here forced every
	# W2+ monster to "slime" (wrong ART and wrong ENCOUNTER). RoamingMonster renders real art
	# when present and a per-id placeholder otherwise, so trust the roster.
	if not _enemy_pool.is_empty():
		return _enemy_pool.duplicate()
	return ["slime"]


## The groups that join the fight the touched roamer started, nearest first, and the physics frame they were read on.
var _chain_joiners: Array = []
var _chain_frame: int = -1


func _on_monster_touched(monster_id: String, monster_types: Array, is_elite: bool = false, toucher: Node = null) -> void:
	var alone: bool = is_elite or is_field_elite(monster_id) or first_fight(GameState)
	_chain_joiners = chain_joiners_for(toucher, _monsters) if not alone else []
	_chain_frame = Engine.get_physics_frames()
	monster_touched.emit(monster_id, monster_types, is_elite)


## Each alerted roamer other than the toucher joins as its own group, nearest to the toucher first.
static func chain_joiners_for(toucher: Node, roamers: Array) -> Array:
	if toucher == null or not is_instance_valid(toucher):
		return []
	var near: Array = []
	for m in roamers:
		if m == toucher or not is_instance_valid(m) or not m.has_method("can_join_chain") or not m.can_join_chain():
			continue
		if is_field_elite(m.monster_id):
			continue
		near.append(m)
	near.sort_custom(func(a, b): return a.global_position.distance_squared_to(toucher.global_position) < b.global_position.distance_squared_to(toucher.global_position))
	var groups: Array = []
	for m in near:
		groups.append(group_for_touch(m.monster_id, false))
	return groups


## GameLoop reads the joiners in the SAME physics frame as the touch; anything older belonged to a battle that never began.
func take_chain_joiners() -> Array:
	if _chain_frame != Engine.get_physics_frames():
		return []
	var out: Array = _chain_joiners
	_chain_joiners = []
	_chain_frame = -1
	return out


## One battle if they fit, else back-to-back: first-fit in order, a group never split, the leader's group in battle one.
static func pack_chain(groups: Array, capacity: int = CHAIN_CAPACITY, max_battles: int = CHAIN_MAX_BATTLES) -> Array:
	var links: Array = []
	for g in groups:
		if g.is_empty() or g.size() > capacity:
			continue
		var placed: bool = false
		for link in links:
			if _link_size(link) + g.size() <= capacity:
				link.append(g)
				placed = true
				break
		if not placed and links.size() < max_battles:
			links.append([g])
	return links


static func _link_size(link: Array) -> int:
	var n: int = 0
	for g in link:
		n += g.size()
	return n


## The ONE rule for what a touched roamer fights as, shared by all six overworlds (each used to carry a copy).
## A field elite fights ALONE -- it is the encounter, not the leader of one -- else the species x1..(1+GROUP_EXTRA_MAX).
static func group_for_touch(monster_id: String, is_elite: bool) -> Array:
	if is_elite or is_field_elite(monster_id):
		return [elite_id(monster_id)]
	var enemies: Array = [monster_id]
	for _i in range(randi_range(0, GROUP_EXTRA_MAX)):
		enemies.append(monster_id)
	return enemies


## True until the party has won FIRST_FIGHTS_ALONE battles. A duel counts as one, as it does everywhere else.
static func first_fight(gs: Object) -> bool:
	return gs != null and "battles_won" in gs and int(gs.battles_won) < FIRST_FIGHTS_ALONE


## BestiarySystem is a class_name with STATIC functions, not an autoload: a node lookup here returned null every time,
## so no monster was ever an elite and field elites spawned with the random duplicates the solo rule exists to prevent.
static func is_field_elite(monster_id: String) -> bool:
	return bool(BestiarySystem.get_monster_data(monster_id).get("field_elite", false))


## The elite marker rides IN the id, not in a latch: the id travels to EncounterSystem._create_enemy_data whole, so it
## cannot leak the way a "next encounter is elite" flag would if the battle is blocked (the 2026-09-06 spider wedge).
static func elite_id(monster_id: String) -> String:
	return monster_id if monster_id.ends_with(EncounterSystemScript.ELITE_SUFFIX) else monster_id + EncounterSystemScript.ELITE_SUFFIX
