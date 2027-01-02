extends Node2D
class_name DragonCave

## DragonCave - Base class for dragon cave dungeons
## Smaller maps (20x16), 2-3 floors, configurable via subclass overrides

const TileGeneratorScript = preload("res://src/exploration/TileGenerator.gd")
const OverworldPlayerScript = preload("res://src/exploration/OverworldPlayer.gd")
const OverworldControllerScript = preload("res://src/exploration/OverworldController.gd")
const AreaTransitionScript = preload("res://src/exploration/AreaTransition.gd")
const DungeonLightingScript = preload("res://src/exploration/DungeonLighting.gd")
const DungeonAmbienceScript = preload("res://src/exploration/DungeonAmbience.gd")
const MimicChestScript = preload("res://src/exploration/MimicChest.gd")

signal exploration_ready()
signal battle_triggered(enemies: Array)
signal area_transition(target_map: String, spawn_point: String)
signal floor_changed(new_floor: int)

## Map dimensions (in tiles) - smaller than WhisperingCave
const MAP_WIDTH: int = 20
const MAP_HEIGHT: int = 16


## A floor's size is its own layout's: rows tall, longest row wide. Floors may differ; an unauthored floor keeps 20x16.
func floor_size(floor_num: int) -> Vector2i:
	var rows: Array = floor_layouts.get(floor_num, floor_layouts.get(1, []))
	if rows.is_empty():
		return Vector2i(MAP_WIDTH, MAP_HEIGHT)
	var w := 0
	for r in rows:
		w = maxi(w, str(r).length())
	return Vector2i(w, rows.size())


func map_w() -> int:
	return floor_size(current_floor).x


func map_h() -> int:
	return floor_size(current_floor).y
const TILE_SIZE: int = 32

## Subclass MUST override these
var cave_name: String = "Dragon Cave"
## "Complete a dungeon in under 5 minutes" — jobs.json's own wording for speed_demon.
const SPEEDRUN_CLEAR_MS: int = 300000
var cave_id: String = "dragon_cave"
var boss_id: String = "dragon"
var boss_flag_key: String = "dragon_defeated"
## Who the stair up to the boss floor names ("▲ Pyrroth ⚠"); empty keeps "Boss floor ahead", so a later world's surprise stays one.
var boss_sign_name: String = ""
var boss_cutscene_id: String = ""  # Cutscene JSON ID to play before boss fight (empty = console fallback)
# LLM dialogue persona handle — empty for plain monster bosses, set by
# subclasses (e.g. CastleHarmonia sets "chancellor_mordaine") so BattleManager's
# intent picker has a key into data/boss_dialogue.json. Stashed on the boss
# combatant via set_meta("llm_persona_id", ...) right before battle_triggered.
var boss_llm_persona_id: String = ""
var total_floors: int = 3
## Bump when a cave's floors are re-authored: a save from an older layout restarts this cave at floor 1 with its puzzles reset.
var layout_version: int = 1
## Floors that get a save crystal besides floor 1 and the one before the boss (a long cave's middle).
var extra_save_floors: Array = []
var overworld_exit_spawn: String = "cave_entrance"
## Which overworld map this cave exits back to (default = W1 overworld)
var overworld_exit_map: String = "overworld"
## Optional: story flag and world to unlock on boss defeat (empty = no world unlock)
var unlock_story_flag: String = ""
var unlock_world: int = 0
# Optional list of cutscene_flag_* constants to set on boss defeat. Distinct
# from boss_flag_key (which writes to game_constants["dungeon_flags"] —
# tick 154 moved off player_party[0] to survive party-leader changes) —
# these cutscene_flag_* constants are flat keys on game_constants which is
# what _get_pending_story_cutscene reads. Required for story-gate flags like
# cutscene_flag_world1_mordaine_defeated. (2026-05-23: identified after
# Mordaine scaffold; rat king's WhisperingCave uses a custom
# pending_boss_defeat spec to bridge the same gap.)
var defeat_cutscene_flags: Array[String] = []
# (Tick 105: the legacy `defeat_cutscene` field was removed. It was set by
# subclasses but read only by _on_boss_defeated which had no caller — pure
# dead code. The actual post-victory cutscene mechanism lives in
# GameLoop._get_pending_story_cutscene's defeat-cutscene gates (e.g.
# world1_mordaine_defeat, world2_warden_defeat, …); each gate fires when
# the matching boss-defeat flag is set and the player is in the dungeon's
# map. Wire new defeat cutscenes there, not here.)

## Override in subclass: floor number -> Array of ASCII rows (20 chars × 16 rows)
var floor_layouts: Dictionary = {}

## Override in subclass: floor number -> {"entrance": Vector2} or {"down_stairs": Vector2}
var floor_spawn_points: Dictionary = {}

## Override in subclass: floor number -> Array of enemy type strings
var floor_encounter_pools: Dictionary = {}

## DungeonPuzzleLayer opt-in knobs (struktured 2026-09-06) -- all empty by default, additive.
## Cross-floor portal twin override for a sparse 1-occurrence portal: {"c": {"floor": 4, "cell": [x,y]}}.
var portal_links: Dictionary = {}
## Switch id (from DungeonPuzzleLayer.scan_switches) -> {"flip":[[x,y],...]} | {"reveal":"portal_c"} | {"trap":"encounter"|"warp"}.
var switch_effects: Dictionary = {}
## Chest keys ("<cave_id>_f<floor>_c<index>") that spawn a MimicChest (battle) instead of loot.
var trap_chests: Array[String] = []
## Chest key -> item id override, bypassing the default gold/item alternation.
var forced_item_chests: Dictionary = {}
## Floor numbers where the player wraps off one edge and appears on the opposite edge.
var wrap_floors: Array[int] = []
var _puzzle_layer: DungeonPuzzleLayer = null
## DungeonMechanics opt-in (struktured 2026-10-06): K/Q resource pickups, G/Z locks that spend them. Empty by default.
var _mechanics_layer: DungeonMechanics = null
## DungeonFire opt-in (struktured 2026-11-30): F eternal / N cold braziers and carried flame. Brazier id -> {"crust": [[x,y],...]}.
var brazier_effects: Dictionary = {}
var _fire_layer: DungeonFire = null
## DungeonTraps opt-in (struktured 2026-12-24): floor number -> Array of trap specs. Empty by default.
var floor_traps: Dictionary = {}
var _trap_layer: DungeonTraps = null
## Round 2 (struktured 2026-10-07 ruling): mirror lever id (DungeonMechanics MIRROR_LEVER_CHAR scan order) -> {"a":[[x,y],...], "b":[[x,y],...]}.
var mirror_effects: Dictionary = {}
## Maze-density guard exemption (struktured 2026-10-07, "more maze complexity"): floor number ->
## Array of {"rect":[x0,y0,x1,y1], "reason":"..."} deliberate open rooms the guard must not flag.
var puzzle_chambers: Dictionary = {}

## Floor state
var current_floor: int = 1
var boss_defeated: bool = false
## Wall-clock at entry, floor 1 only — 0 means this run does not qualify for speed_demon.
var _run_started_ms: int = 0
var _transitioning: bool = false

## Scene components
var tile_map: TileMapLayer
var _deep_rock: DeepRock
var player: Node2D
var camera: Camera2D
var controller: Node
var tile_generator: Node
var lighting: DungeonLighting
var ambience: DungeonAmbience

## Area transitions
var transitions: Node2D

## Stair sprites
var stair_sprites: Node2D

## Spawn points (pixel coordinates, populated during map generation)
var spawn_points: Dictionary = {}


func _ready() -> void:
	# Dungeons are never Mode 7 — clear the static so the overworld boost cannot leak in.
	Mode7Overlay.is_active = false
	Mode7Overlay.camera_angle = 0.0  # Defense-in-depth: OverworldPlayer reads this UNCONDITIONALLY, so a leaked non-zero angle would rotate dungeon movement.
	if GameState and not has_meta("restoring_floor"):
		reconcile_layout_version(GameState.game_constants)
	_setup_scene()
	_load_boss_state()
	# Restore floor from save. Without this, a player who quits deep in
	# any dragon cave / Castle Harmonia / Assembly Core / Null Chamber
	# reloads on floor 1 and has to re-descend. The key is scoped by
	# cave_id so each dungeon persists independently.
	## A battle return rebuilds the cave on the floor the fight started on; neither the saved key nor the boss-cleared reset may move it.
	var restoring: bool = has_meta("restoring_floor")
	if GameState and cave_id != "" and not restoring:
		var floor_key := cave_id + "_floor"
		if GameState.game_constants.has(floor_key):
			var saved_floor: int = int(GameState.game_constants[floor_key])
			if saved_floor >= 1 and saved_floor <= total_floors:
				current_floor = saved_floor
		## Tick 153: if the boss is already defeated, reset the saved
		## floor to 1 so re-entering a completed dungeon spawns the
		## player at the entrance, NOT in the empty boss room they
		## last won the fight in. Saved floor reflects "where you
		## were last" — once the boss is dead, the cave's progression
		## arc is complete and players who revisit want grinding
		## access from floor 1, not insta-warp to a depopulated
		## boss arena.
		if boss_defeated and current_floor != 1:
			current_floor = 1
			GameState.game_constants[floor_key] = 1
		## Tick 410: consume the Skiptrotter dungeon_skip flag here so
		## the next dungeon entry warps straight to the boss room.
		## Tick 403 wrote the flag from BattleManager.dungeon_skip arm;
		## this is the single-shot consumer that clears it and jumps
		## to total_floors before _generate_map_for_floor renders the
		## level. Refuses if the boss is already defeated (skipping to
		## an empty boss room would strand the player). Also skips for
		## non-dragon DragonCave subclasses where boss completion is
		## tracked differently — the cave_id "_floor" key gate above
		## already validates this is a dragon-style dungeon.
		var skip_pending: bool = bool(GameState.game_constants.get("meta_dungeon_skip_pending", false))
		## A bossless dungeon (the Rivet Row tunnels) has no boss room to warp to, so it leaves the skip for one that does.
		if skip_pending and not boss_defeated and boss_id != "" and total_floors >= 1:
			current_floor = total_floors
			GameState.game_constants[floor_key] = total_floors
			GameState.game_constants["meta_dungeon_skip_pending"] = false
			GameState.game_constants[cave_id + SKIPPED_SUFFIX] = true
			print("[DUNGEON_SKIP] meta-ability consumed — warped to boss floor %d of %s" % [current_floor, cave_id])
	## Only a run that starts at the entrance is timed: a reload mid-dungeon restores a deeper
	## floor, and the Skiptrotter warp above sets current_floor = total_floors.
	if current_floor == 1:
		_run_started_ms = Time.get_ticks_msec()
		if GameState:
			GameState.game_constants.erase(cave_id + SKIPPED_SUFFIX)  # they came in by the door this time
	_generate_map_for_floor(current_floor)
	_setup_player()
	_setup_camera()
	_setup_controller()

	if SoundManager:
		SoundManager.play_area_music(_get_music_area_id())

	# Tick 249/254: ratchet "At the Cave Mouth" via the centralized
	# helper. Filters to ids containing "dragon_cave" so non-dragon
	# DragonCave subclasses (castle_harmonia / null_chamber / etc.)
	# don't qualify.
	if "dragon_cave" in cave_id and PartyChatSystem:
		PartyChatSystem.fire_event_flag("event_flag_dragon_cave_entered")

	# struktured 2026-07-15: out-of-league warning — a party remark, never a block ("you should be allowed to fight it of course").
	_maybe_warn_out_of_league()

	if warped_here():
		_hold_the_exits()
	exploration_ready.emit()


const SKIPPED_SUFFIX := "_skipped"
## Floors already walked out of on this visit (GameLoop forgets them on the way in; a fight on floor 1 rebuilds the cave like a new visit), and what is left of their encounter rate: the way back for a key costs about half the fights.
const WALKED_SUFFIX := "_walked"
const WALKED_RATE := 0.5
const PUZZLE_STATE_SUFFIXES := ["_floor", "_switches", "_mechanics", "_mechanics2", "_fire", SKIPPED_SUFFIX, WALKED_SUFFIX]


static func has_walked(cave: String, floor_num: int) -> bool:
	if GameState == null:
		return false
	for f in GameState.game_constants.get(cave + WALKED_SUFFIX, []):
		if int(f) == floor_num:  # a save hands the numbers back as floats
			return true
	return false


static func remember_walked(cave: String, floor_num: int) -> void:
	if GameState and cave != "" and not has_walked(cave, floor_num):
		var walked: Array = GameState.game_constants.get(cave + WALKED_SUFFIX, []).duplicate()
		walked.append(floor_num)
		GameState.game_constants[cave + WALKED_SUFFIX] = walked


## True on the boss floor of a party the Skiptrotter's warp put there: every gate below is still shut, so walking back would strand them.
func warped_here() -> bool:
	return GameState != null and current_floor == total_floors and total_floors > 1 \
		and bool(GameState.game_constants.get(cave_id + SKIPPED_SUFFIX, false))


## The Warren sets a warped party down ON its portal: the way out answers only once their arrival is over, as after any stair.
func _hold_the_exits() -> void:
	_transitioning = true
	await get_tree().create_timer(0.5).timeout
	_transitioning = false


## What leads off the boss floor takes a warped party to the entrance, the way they came in.
func leave_as_they_came() -> void:
	GameState.game_constants.erase(cave_id + SKIPPED_SUFFIX)
	Toast.show(self, "You skipped the way up, so you leave by the way in.")
	_transition_to_floor(1, "down")


## A save made against an older layout of this cave: its floor number and puzzle ids name cells that moved, so the
## cave restarts at floor 1 with its puzzle state cleared. The boss flag lives elsewhere and is untouched. Returns true if it reset.
func reconcile_layout_version(constants: Dictionary) -> bool:
	if cave_id == "":
		return false
	var key := cave_id + "_layout_version"
	var saved := int(constants.get(key, 1))
	constants[key] = layout_version
	if saved == layout_version:
		return false
	var touched := false
	for suffix in PUZZLE_STATE_SUFFIXES:
		if constants.has(cave_id + suffix):
			constants.erase(cave_id + suffix)
			touched = true
	if touched:
		print("[%s] layout v%d -> v%d: restarting this cave from floor 1" % [cave_id, saved, layout_version])
	return touched


const OUT_OF_LEAGUE_LEVEL_GAP: int = 5
const OUT_OF_LEAGUE_REMARKS: Array = [
	"Cleric: The air here is wrong. We are not ready for what waits below.",
	"Fighter: Whatever rules this place is leagues beyond us. We can still walk away.",
	"Rogue: My instincts say run. My instincts are usually right.",
	"Mage: The ambient power here exceeds anything we've faced. Noted. Loudly.",
	"Bard: I'd sing our eulogy but I'd rather not need to. Tread carefully.",
]

## Non-blocking soft-gate (struktured 2026-07-15): when the resident boss out-levels the party average by OUT_OF_LEAGUE_LEVEL_GAP+, a party member remarks on entry. Warning only — the fight stays available.
func _maybe_warn_out_of_league() -> void:
	if boss_defeated:
		return
	var es = get_node_or_null("/root/EncounterSystem")
	if es == null or not es.monster_database.has(boss_id):
		return
	var boss_level: int = int((es.monster_database[boss_id] as Dictionary).get("level", 0))
	if boss_level <= 0:
		return
	var gl = get_tree().root.get_node_or_null("GameLoop") if is_inside_tree() else null
	if gl == null or not ("party" in gl) or (gl.party as Array).is_empty():
		return
	var total: int = 0
	var count: int = 0
	for m in gl.party:
		if is_instance_valid(m) and "job_level" in m:
			total += int(m.job_level)
			count += 1
	if count == 0:
		return
	if boss_level - (float(total) / float(count)) < float(OUT_OF_LEAGUE_LEVEL_GAP):
		return
	var line: String = OUT_OF_LEAGUE_REMARKS[randi() % OUT_OF_LEAGUE_REMARKS.size()]
	Toast.show_warning(self, line)
	if SoundManager:
		SoundManager.play_ui("menu_error")


func _setup_scene() -> void:
	_setup_lighting()

	ambience = DungeonAmbienceScript.new()
	ambience.name = "Ambience"
	add_child(ambience)

	tile_generator = TileGeneratorScript.new()
	add_child(tile_generator)

	tile_map = TileMapLayer.new()
	tile_map.name = "TileMap"
	tile_map.tile_set = tile_generator.create_tileset()
	add_child(tile_map)

	_deep_rock = DeepRock.new()
	_deep_rock.name = "DeepRock"
	add_child(_deep_rock)

	transitions = Node2D.new()
	transitions.name = "Transitions"
	add_child(transitions)

	stair_sprites = Node2D.new()
	stair_sprites.name = "StairSprites"
	add_child(stair_sprites)

	# Reusable puzzle layer -- always present, a no-op for dungeons that never populate its opt-in knobs.
	_puzzle_layer = DungeonPuzzleLayer.new()
	_puzzle_layer.name = "PuzzleLayer"
	add_child(_puzzle_layer)
	_puzzle_layer.attach(self)

	_mechanics_layer = DungeonMechanics.new()
	_mechanics_layer.name = "MechanicsLayer"
	add_child(_mechanics_layer)
	_mechanics_layer.attach(self)

	_fire_layer = DungeonFire.new()
	_fire_layer.name = "FireLayer"
	add_child(_fire_layer)
	_fire_layer.attach(self)

	_trap_layer = DungeonTraps.new()
	_trap_layer.name = "TrapLayer"
	add_child(_trap_layer)
	_trap_layer.attach(self)


## Authored entrances stay at the tile's top-left. An unauthored floor whose fixed fallback tile is a wall or a stair sensor lands on the crystal tile instead (two tiles west of the up stair).
func _entrance_spawn_px(floor_num: int, rows: Array) -> Vector2:
	var authored := Vector2(-1, -1)
	var spec: Dictionary = floor_spawn_points.get(floor_num, {})
	if spec.has("entrance"):
		authored = spec["entrance"]
	var sz := floor_size(floor_num)
	return entrance_spawn_px(rows, authored, sz.x, sz.y, TILE_SIZE, Vector2(10, 12))


static func entrance_spawn_px(rows: Array, authored: Vector2, map_w: int, map_h: int, tile: int, fallback: Vector2) -> Vector2:
	if authored.x >= 0.0:
		return Vector2(authored.x * tile, authored.y * tile)
	if _fallback_spawn_is_open(rows, fallback, map_w, map_h, tile):
		return Vector2(fallback.x * tile, fallback.y * tile)
	var cell := _open_landing_cell(rows, map_w, map_h, tile)
	return Vector2(cell.x * tile + tile * 0.5, cell.y * tile + tile * 0.5)


static func _fallback_spawn_is_open(rows: Array, fallback: Vector2, map_w: int, map_h: int, tile: int) -> bool:
	if _layout_blocked(rows, int(fallback.x), int(fallback.y), map_w, map_h):
		return false
	return not _body_in_stair(rows, fallback.x * tile, fallback.y * tile, map_w, map_h, tile)


static func _open_landing_cell(rows: Array, map_w: int, map_h: int, tile: int) -> Vector2i:
	var markers := _last_stair_markers(rows, map_w, map_h)
	var anchors: Array[Vector2i] = []
	if markers.has("D"):
		anchors.append(markers["D"])
	if markers.has("U"):
		anchors.append(markers["U"])
	if markers.has("U"):
		var crystal: Vector2i = (markers["U"] as Vector2i) + Vector2i(-2, 0)
		if _landing_ok(rows, crystal, map_w, map_h, tile) and _reaches_marker(rows, crystal, anchors, map_w, map_h):
			return crystal
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for y in range(map_h):
		for x in range(map_w):
			var cell := Vector2i(x, y)
			if not _landing_ok(rows, cell, map_w, map_h, tile):
				continue
			if not _reaches_marker(rows, cell, anchors, map_w, map_h):
				continue
			var dist := 0 if anchors.is_empty() else _nearest_manhattan(cell, anchors)
			if dist < best_d:
				best_d = dist
				best = cell
	return best if best.x >= 0 else Vector2i(1, 1)


static func _landing_ok(rows: Array, cell: Vector2i, map_w: int, map_h: int, tile: int) -> bool:
	if _layout_blocked(rows, cell.x, cell.y, map_w, map_h):
		return false
	var px := float(cell.x * tile) + float(tile) * 0.5
	var py := float(cell.y * tile) + float(tile) * 0.5
	return not _body_in_stair(rows, px, py, map_w, map_h, tile)


static func _reaches_marker(rows: Array, start: Vector2i, markers: Array[Vector2i], map_w: int, map_h: int) -> bool:
	if markers.is_empty():
		return not _layout_blocked(rows, start.x, start.y, map_w, map_h)
	var want := {}
	for m in markers:
		want[m] = true
	if want.has(start):
		return true
	var seen := {start: true}
	var stack: Array[Vector2i] = [start]
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while not stack.is_empty():
		var cur: Vector2i = stack.pop_back()
		for d in dirs:
			var n: Vector2i = cur + d
			if seen.has(n) or _layout_blocked(rows, n.x, n.y, map_w, map_h):
				continue
			if want.has(n):
				return true
			seen[n] = true
			stack.append(n)
	return false


static func _nearest_manhattan(cell: Vector2i, anchors: Array[Vector2i]) -> int:
	var best := 1 << 30
	for a in anchors:
		var d := absi(cell.x - a.x) + absi(cell.y - a.y)
		if d < best:
			best = d
	return best


## A landing judged by its centre alone sat Fire floor 5's feet in its down stairs, which fired on frame 2.
static func _body_in_stair(rows: Array, px: float, py: float, map_w: int, map_h: int, tile: int) -> bool:
	var feet := Vector2(px, py) + InteractGeometry.PLAYER_COLLISION_OFFSET
	return _point_in_stair(rows, feet.x, feet.y, map_w, map_h, tile, InteractGeometry.PLAYER_COLLISION_RADIUS)


static func _point_in_stair(rows: Array, px: float, py: float, map_w: int, map_h: int, tile: int, reach: float = 0.0) -> bool:
	var half := InteractGeometry.STAIRS_BOX.x * 0.5 + reach
	var markers := _last_stair_markers(rows, map_w, map_h)
	for key in markers:
		var s: Vector2i = markers[key]
		var cx := float(s.x * tile) + float(tile) * 0.5
		var cy := float(s.y * tile) + float(tile) * 0.5
		if absf(px - cx) < half and absf(py - cy) < half:
			return true
	return false


static func _last_stair_markers(rows: Array, map_w: int, map_h: int) -> Dictionary:
	var last := {}
	for y in range(mini(map_h, rows.size())):
		var row: String = rows[y]
		for x in range(mini(map_w, row.length())):
			var ch := row[x]
			if ch == "U" or ch == "D":
				last[ch] = Vector2i(x, y)
	return last


static func _layout_blocked(rows: Array, x: int, y: int, map_w: int, map_h: int) -> bool:
	if x < 0 or y < 0 or x >= map_w or y >= map_h or y >= rows.size():
		return true
	var row: String = rows[y]
	if x >= row.length():
		return true
	var ch := row[x]
	# G/Z/O/W (DungeonMechanics locks/gates) render as wall by default; this fallback-landing
	# helper has no access to persisted open-state and every real floor authors a fixed
	# entrance, so treating them as blocked here (like a freshly-generated, unopened floor) is correct.
	return ch == "M" or ch == "l" or ch == "G" or ch == "Z" or ch == "V" or ch == "F" or ch == "N" or ch == "O" or ch == "W"


func _generate_map_for_floor(floor_num: int) -> void:
	spawn_points.clear()

	var map_data = floor_layouts.get(floor_num, floor_layouts.get(1, []))
	if map_data.is_empty():
		push_warning("[%s] No layout for floor %d" % [cave_name, floor_num])
		return

	var sz := floor_size(floor_num)
	for y in range(sz.y):
		var row = map_data[y] if y < map_data.size() else ""
		for x in range(sz.x):
			var char = row[x] if x < row.length() else "M"
			var tile_type = _char_to_tile_type(char)
			var atlas_coords = _get_atlas_coords_at(tile_type, Vector2i(x, y))
			tile_map.set_cell(Vector2i(x, y), 0, atlas_coords)

			if char == "U":
				spawn_points["stairs_up"] = Vector2(x * TILE_SIZE + TILE_SIZE / 2, y * TILE_SIZE + TILE_SIZE / 2)
			elif char == "D":
				spawn_points["stairs_down"] = Vector2(x * TILE_SIZE + TILE_SIZE / 2, y * TILE_SIZE + TILE_SIZE / 2)
			elif char == "T":
				var key = "treasure_%d" % spawn_points.size()
				spawn_points[key] = Vector2(x * TILE_SIZE + TILE_SIZE / 2, y * TILE_SIZE + TILE_SIZE / 2)
			elif char == "B":
				spawn_points["boss"] = Vector2(x * TILE_SIZE + TILE_SIZE / 2, y * TILE_SIZE + TILE_SIZE / 2)
			elif char == "H":
				var hkey = "secret_%d" % spawn_points.size()
				spawn_points[hkey] = Vector2(x * TILE_SIZE + TILE_SIZE / 2, y * TILE_SIZE + TILE_SIZE / 2)

	spawn_points["default"] = _entrance_spawn_px(floor_num, map_data)
	# Later worlds have walls of their own, with no ledge to repeat.
	if _deep_rock and _char_to_tile_type("M") == TileGeneratorScript.TileType.CAVE_WALL:
		_deep_rock.rebuild(map_data, sz)
	_place_torches()
	if ambience:
		var seed_salt: int = 0
		for ch in cave_id + str(floor_num):
			seed_salt += ch.unicode_at(0)
		ambience.rebuild_for_floor(map_data, sz.x, sz.y, _get_ambient_fx_theme(), seed_salt)

	_apply_camera_limits()
	_setup_transitions_for_floor(floor_num)
	_add_stair_visuals()
	if _puzzle_layer:
		_puzzle_layer.rebuild_floor(floor_num)
	if _mechanics_layer:
		_mechanics_layer.rebuild_floor(floor_num)
	if _fire_layer:
		_fire_layer.rebuild_floor(floor_num)
	if _trap_layer:
		_trap_layer.rebuild_floor(floor_num)


## Cave ambient. Elemental caves override to tint their own dark.
func _get_dungeon_ambient() -> Color:
	return DungeonLightingScript.CAVE_AMBIENT


## Ambient-FX theme for DungeonAmbience.rebuild_for_floor. "cave" gives generic
## drip/crystal/steam dressing; elemental caves override for a themed look.
func _get_ambient_fx_theme() -> String:
	return "cave"


## Base torch. A later world's caves are not lit by fire; roles below keep their own tints.
func _get_torch_tint() -> Color:
	return DungeonLightingScript.TORCH_TINT


func _setup_lighting() -> void:
	lighting = DungeonLightingScript.new()
	lighting.name = "Lighting"
	lighting.ambient = _get_dungeon_ambient()
	add_child(lighting)


## Landmarks earn a torch: the way in, the way on, the treasure, the boss. Derived from
## spawn_points, which _generate_map_for_floor rebuilds per floor, so nothing is pinned
## to a coordinate that a map edit would strand.
func _place_torches() -> void:
	if lighting == null:
		return
	for l in lighting._lamps:
		if is_instance_valid(l):
			l.queue_free()
	lighting._lamps.clear()
	for key in spawn_points:
		var k := str(key)
		var tint := _get_torch_tint()
		var radius := 112
		var energy := 1.0
		if k == "boss":
			tint = Color(1.0, 0.45, 0.30); radius = 176; energy = 1.25
		elif k.begins_with("treasure"):
			tint = Color(1.0, 0.93, 0.60); radius = 88; energy = 0.85
		elif k.begins_with("secret"):
			tint = Color(0.65, 0.85, 1.0); radius = 80; energy = 0.7
		lighting.add_lamp(spawn_points[key], tint, radius, energy)


func _char_to_tile_type(char: String) -> int:
	match char:
		"M": return TileGeneratorScript.TileType.CAVE_WALL
		"l": return TileGeneratorScript.TileType.LAVA
		"i", "j": return TileGeneratorScript.TileType.ICE
		".", "T", "B", "U", "D", "X":
			return TileGeneratorScript.TileType.CAVE_FLOOR
		# DungeonPuzzleLayer vocabulary: portals a-f, pressure plate S, lever L -- all floor.
		"a", "b", "c", "d", "e", "f", "S", "L":
			return TileGeneratorScript.TileType.CAVE_FLOOR
		# DungeonMechanics vocabulary: K/Q resource pickups are floor; G/Z locks render as wall
		# until opened, when the mechanics layer flips the specific cell via tile_map.set_cell.
		"K", "Q", "E":
			return TileGeneratorScript.TileType.CAVE_FLOOR
		# DungeonFire braziers stand ON the floor; the fire layer gives each its own body, so the bowl is not a wall block.
		"F", "N":
			return TileGeneratorScript.TileType.CAVE_FLOOR
		"G", "Z", "V":
			return TileGeneratorScript.TileType.CAVE_WALL
		# round 2 vocabulary (DungeonMechanics): J target/Y plate/R lever are floor; O/W gates
		# render as wall until their puzzle opens them.
		"J", "Y", "R":
			return TileGeneratorScript.TileType.CAVE_FLOOR
		"O", "W":
			return TileGeneratorScript.TileType.CAVE_WALL
		_: return TileGeneratorScript.TileType.CAVE_FLOOR


## Phase-4 per-world dungeon tilesets: subclasses call this with their own wall/floor
## TileType pair so M/"." remap while lava, ice, stairs, portals etc. keep their meaning.
func _remap_wall_floor(char: String, wall_type: int, floor_type: int) -> int:
	match char:
		"M": return wall_type
		"l": return TileGeneratorScript.TileType.LAVA
		"i": return TileGeneratorScript.TileType.ICE
		_: return floor_type


func _get_atlas_coords(tile_type: int) -> Vector2i:
	var tile_id = TileGeneratorScript.get_tile_id(tile_type)
	return Vector2i(tile_id % 5, tile_id / 5)


## Every floor cell drew the one CAVE_FLOOR tile, so its puddle and crystal fleck repeated on a 64px grid; pick a variant per cell, stable across rebuilds.
func _get_atlas_coords_at(tile_type: int, cell: Vector2i) -> Vector2i:
	var tile_id = TileGeneratorScript.get_tile_id_variant(tile_type, cell.x * 73856093 ^ cell.y * 19349663)
	return Vector2i(tile_id % 5, tile_id / 5)


func _setup_transitions_for_floor(floor_num: int) -> void:
	for child in transitions.get_children():
		child.queue_free()
	# One claimed-cell set per floor, shared by chest, signs and crystal so no two props stand on one cell.
	_sign_taken = Signpost.taken_by_spawns(spawn_points, TILE_SIZE)
	_sign_room = {}
	_crystal_cells = []
	_chest_cells = []
	for sw in DungeonPuzzleLayer.scan_switches(floor_layouts):
		if int(sw["floor"]) == floor_num and str(sw["kind"]) != "plate":
			_chest_cells.append(sw["cell"])
	_lore_texts = {}

	# Treasure chests at each T marker on the floor (plus boss-floor drop)
	_place_floor_treasure(floor_num)

	# Hidden passages at each H marker (disguised cave-wall sections)
	_place_hidden_passages(floor_num)

	# The floor's own lore first: an authored spot never moves, so the crystal steps around its words.
	_reserve_lore_signs(floor_num)

	# Save crystal on entry floor (floor 1) and penultimate floor (rest before boss); placed before the floor and stair signs so none takes its only clean cell
	if floor_num == 1 or floor_num == total_floors - 1 or floor_num in extra_save_floors:
		var save_pt = SavePoint.new()
		## A boss floor has no stair up: there the crystal stands by the stair you arrived on.
		var anchor = "stairs_up" if spawn_points.has("stairs_up") else "stairs_down"
		# The entry floor's crystal stands where you arrive: by the far stair, the walk to it crossed the exit in eight caves.
		if floor_num == 1 and spawn_points.has("default"):
			anchor = "default"
		var pos = spawn_points.get(anchor, Vector2(6 * TILE_SIZE, 6 * TILE_SIZE))
		# A fixed two-tiles-left landed in a wall or the map border in 7 maze floors, some the rest stop before a boss.
		save_pt.position = _save_crystal_position(_cell_of(pos) + Vector2i(-2, 0), floor_num, true)
		# The floor and stair signs, placed next, keep a room clear of the crystal so no caption crosses it.
		var crystal_cell := _cell_of(save_pt.position)
		_crystal_cells.append(crystal_cell)
		for dy in range(-SIGN_ROOM.y, SIGN_ROOM.y + 1):
			for dx in range(-SIGN_ROOM.x, SIGN_ROOM.x + 1):
				_sign_room[crystal_cell + Vector2i(dx, dy)] = true
		save_pt.save_requested.connect(func():
			if SaveSystem and SaveSystem.has_method("quick_save"):
				SaveSystem.quick_save()
				print("[SAVE] Quick save in %s floor %d" % [cave_name, floor_num])
		)
		transitions.add_child(save_pt)

	# A lore sign whose words the crystal could not step around moves aside instead.
	_clear_lore_off_the_crystal(floor_num)

	# In-dungeon orientation signposts (floor indicator, stair directions), after the lore and the crystal
	_place_dungeon_signposts(floor_num)

	# Stairs up (to next floor) — plain Area2D sensor (ultracode audit defect #9/step 10): the old AreaTransition-based sensor self-consumed its one-shot latch on first graze, leaving dead stairs ("can't seem to hit the right button" — struktured, lightning cave); 48x48 replaces the tight 32x32.
	if spawn_points.has("stairs_up"):
		var up_trans = Area2D.new()
		up_trans.name = "StairsUp"
		up_trans.position = spawn_points["stairs_up"]
		_setup_transition_collision(up_trans, InteractGeometry.STAIRS_BOX)
		up_trans.body_entered.connect(_on_stairs_up_entered)
		transitions.add_child(up_trans)

	# Stairs down / exit — floor 1 keeps the real AreaTransition (it warps to the overworld); inter-floor descent is a plain sensor at the unified 48x48 (was 64x64, overhanging every side).
	if spawn_points.has("stairs_down"):
		if floor_num == 1:
			var exit_trans = AreaTransitionScript.new()
			exit_trans.name = "StairsDown"
			exit_trans.require_interaction = false
			exit_trans.position = spawn_points["stairs_down"]
			_setup_transition_collision(exit_trans, InteractGeometry.STAIRS_BOX)
			exit_trans.target_map = overworld_exit_map
			exit_trans.target_spawn = overworld_exit_spawn
			exit_trans.transition_triggered.connect(_on_transition_triggered)
			transitions.add_child(exit_trans)
		else:
			var down_trans = Area2D.new()
			down_trans.name = "StairsDown"
			down_trans.position = spawn_points["stairs_down"]
			_setup_transition_collision(down_trans, InteractGeometry.STAIRS_BOX)
			down_trans.body_entered.connect(_on_stairs_down_entered)
			transitions.add_child(down_trans)

	# Boss trigger on final floor
	if floor_num == total_floors:
		if spawn_points.has("boss") and not boss_defeated:
			var BossTriggerScript = load("res://src/maps/dungeons/BossTrigger.gd")
			var boss_area = BossTriggerScript.new()
			boss_area.name = "BossTrigger"
			boss_area.boss_for_log = boss_id
			boss_area.position = spawn_points["boss"]
			boss_area.cave_ref = self
			_setup_transition_collision(boss_area, Vector2(TILE_SIZE * 2, TILE_SIZE * 2))
			transitions.add_child(boss_area)
			DebugLogOverlay.log("[%s] Boss trigger at %s" % [cave_name, boss_area.position])
		elif boss_defeated and total_floors > 1:
			var way_out := way_out_beside_the_stair(floor_layouts[floor_num], spawn_points, _sign_taken, TILE_SIZE, overworld_exit_map, overworld_exit_spawn)
			_setup_transition_collision(way_out, InteractGeometry.STAIRS_BOX)
			way_out.transition_triggered.connect(_on_transition_triggered)
			transitions.add_child(way_out)


## With the boss gone nothing below is left to do, so a gate to the front door stands near the boss floor's stair. It is pressed, never
## walked into, and it keeps off the boss's own cell, where the victory scenes play.
static func way_out_beside_the_stair(rows: Array, spawns: Dictionary, taken: Dictionary, tile: int, map: String, spawn: String) -> AreaTransition:
	var kept := taken.duplicate()
	kept.merge(Signpost.trigger_halo(spawns, tile, Signpost.TOUCH_SPAWNS))
	var near: Vector2 = spawns.get("stairs_down", spawns["default"])
	var gate: AreaTransition = AreaTransitionScript.new()
	gate.name = "WayOut"
	gate.require_interaction = true
	gate.indicator_text = "Way out"
	gate.position = Signpost.floor_spot(rows, Vector2i(near / tile) + Vector2i(3, 0), tile, kept)
	gate.target_map = map
	gate.target_spawn = spawn
	return gate


func _add_stair_visuals() -> void:
	for child in stair_sprites.get_children():
		child.queue_free()

	if spawn_points.has("stairs_up"):
		stair_sprites.add_child(_create_stair_marker(spawn_points["stairs_up"], true))

	if spawn_points.has("stairs_down"):
		stair_sprites.add_child(_create_stair_marker(spawn_points["stairs_down"], false))

	if current_floor == total_floors and spawn_points.has("boss") and not boss_defeated:
		stair_sprites.add_child(_create_boss_marker(spawn_points["boss"]))


## A marker glyph is centred on its tile; a fixed (-8,-12) offset left the 24 px arrow's box hanging below it.
func _center_label_on_tile(label: Label) -> void:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	label.grow_vertical = Control.GROW_DIRECTION_BOTH
	label.position = Vector2(-TILE_SIZE / 2.0, -TILE_SIZE / 2.0)
	label.size = Vector2(TILE_SIZE, TILE_SIZE)


func _create_stair_marker(pos: Vector2, is_up: bool) -> Node2D:
	var marker = Node2D.new()
	marker.position = pos

	var bg = ColorRect.new()
	bg.size = Vector2(TILE_SIZE, TILE_SIZE)
	bg.position = Vector2(-TILE_SIZE / 2, -TILE_SIZE / 2)
	bg.color = Color(0.3, 0.4, 0.5, 0.7) if is_up else Color(0.5, 0.4, 0.3, 0.7)
	marker.add_child(bg)

	var label = Label.new()
	label.text = "▲" if is_up else "▼"
	_center_label_on_tile(label)
	label.add_theme_font_size_override("font_size", 24)
	label.add_theme_color_override("font_color", Color.WHITE)
	marker.add_child(label)

	marker.ready.connect(func():
		var tween = marker.create_tween()
		tween.set_loops()
		tween.tween_property(label, "modulate:a", 0.5, 0.8)
		tween.tween_property(label, "modulate:a", 1.0, 0.8)
	)

	return marker


func _create_boss_marker(pos: Vector2) -> Node2D:
	var marker = Node2D.new()
	marker.name = "BossMarker"
	marker.position = pos

	## struktured 2026-09-06: "I want bosses to not be labeld as a 'B' tile any longer lets get a sprite there".
	## The sprite is the boss's OWN battle idle frame, so what stalks the map is what you fight.
	var tex := HybridSpriteLoader.monster_frame_texture(boss_id)

	var glow := ColorRect.new()
	glow.size = Vector2(TILE_SIZE * 1.6, TILE_SIZE * 1.6)
	glow.position = -glow.size / 2.0
	glow.color = Color(0.85, 0.15, 0.15, 0.30 if tex != null else 0.8)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marker.add_child(glow)

	var pulse_target: CanvasItem = glow
	if tex != null:
		var spr := Sprite2D.new()
		spr.texture = tex
		spr.centered = true
		# Fit the frame to ~2 tiles tall regardless of whether the sheet is 128 or 256.
		var h: float = maxf(1.0, float(tex.region.size.y))
		spr.scale = Vector2.ONE * (TILE_SIZE * 2.0 / h)
		spr.position = Vector2(0, -TILE_SIZE * 0.35)
		# Same form as BattleScene. The old `not monster_faces_party(id, h > 128.0)` was a
		# DOUBLE inversion: it cancelled for sheets that rely on the size convention, and did
		# NOT cancel for one declaring flip_h — a declaration bypasses the conv argument, so
		# the outer `not` reversed it. cave_rat_king (the only declarer) faced the wrong way
		# here while facing correctly in battle.
		spr.flip_h = HybridSpriteLoader.monster_faces_party(boss_id, tex.region.size.y <= 128.0)
		marker.add_child(spr)
		pulse_target = spr
	else:
		# No sheet for this id — keep a readable marker rather than an empty tile.
		var label := Label.new()
		label.text = "!"
		_center_label_on_tile(label)
		label.add_theme_font_size_override("font_size", 32)
		label.add_theme_color_override("font_color", Color.YELLOW)
		marker.add_child(label)

	marker.ready.connect(func():
		var tween = marker.create_tween()
		tween.set_loops()
		tween.tween_property(pulse_target, "modulate:a", 0.62, 0.7)
		tween.tween_property(pulse_target, "modulate:a", 1.0, 0.7)
	)

	return marker

func _setup_transition_collision(trans: Area2D, size: Vector2) -> void:
	trans.collision_layer = 4
	trans.collision_mask = 2
	## Deferred: a floor change rebuilds the map from INSIDE the stair Area2D's body_entered,
	## so setting these mid-signal threw "Function blocked during in/out signal" 9x (3 per
	## floor change) in one play session. Overlap is still detected on the next physics step.
	trans.set_deferred("monitoring", true)
	trans.set_deferred("monitorable", true)

	var collision = CollisionShape2D.new()
	var shape = RectangleShape2D.new()
	shape.size = size
	collision.shape = shape
	trans.add_child(collision)


func _on_stairs_up_entered(body: Node2D) -> void:
	if body.has_method("set_can_move") and not _transitioning:
		_transition_to_floor(current_floor + 1, "up")


func _on_stairs_down_entered(body: Node2D) -> void:
	if body.has_method("set_can_move") and not _transitioning:
		if warped_here():
			leave_as_they_came()
			return
		_transition_to_floor(current_floor - 1, "down")


func _transition_to_floor(target_floor: int, direction: String = "") -> void:
	if target_floor < 1 or target_floor > total_floors:
		return

	_transitioning = true

	if player and player.has_method("set_can_move"):
		player.set_can_move(false)

	controller.pause_exploration()
	# A stair or portal's body_entered runs inside the physics step, where the new floor's areas are refused.
	if Engine.is_in_physics_frame():
		await get_tree().process_frame

	remember_walked(cave_id, current_floor)
	current_floor = target_floor
	# Persist floor across save/load. Scoped by cave_id so each dungeon
	# tracks independently.
	if GameState and cave_id != "":
		GameState.game_constants[cave_id + "_floor"] = current_floor

	tile_map.clear()
	_generate_map_for_floor(current_floor)

	_update_floor_encounters(current_floor)

	var spawn_key = "default"
	if direction == "up":
		spawn_key = "stairs_down"
	elif direction == "down":
		if target_floor == 1:
			spawn_key = "entrance"
		else:
			spawn_key = "stairs_up"

	if spawn_points.has(spawn_key):
		player.teleport(spawn_points[spawn_key])
	else:
		player.teleport(spawn_points.get("default", Vector2(320, 384)))

	player.reset_step_count()
	# The camera is already current, so a stair teleport otherwise keeps smoothing in from the stair you left.
	if camera:
		camera.reset_smoothing()

	await get_tree().create_timer(0.3).timeout
	if player and player.has_method("set_can_move"):
		player.set_can_move(true)

	controller.resume_exploration()
	floor_changed.emit(current_floor)

	DebugLogOverlay.log("[%s] Floor %d" % [cave_name, current_floor])

	await get_tree().create_timer(0.5).timeout
	_transitioning = false


## A switch that opened stone on another floor says so, and which way, since nothing on this floor moved.
func remote_flip_text(target_floor: int) -> String:
	# A dragon cave CLIMBS: the stair on is ▲ and the last floor is the caldera, so a higher floor is above.
	var where := "above" if target_floor > current_floor else "below"
	return "Somewhere %s, stone grinds open. (Floor %d)" % [where, target_floor]


func show_remote_flip_notice(target_floor: int) -> void:
	Toast.show(self, remote_flip_text(target_floor))


## Portal warp for DungeonPuzzleLayer -- lands the player at an exact pixel position, not a named spawn_points key.
func puzzle_warp_to(target_floor: int, landing_px: Vector2) -> void:
	if target_floor < 1 or target_floor > total_floors or _transitioning:
		return
	_transitioning = true
	if player and player.has_method("set_can_move"):
		player.set_can_move(false)
	controller.pause_exploration()
	if SoundManager:
		SoundManager.play_ui("portal_enter")
	# A stair or portal's body_entered runs inside the physics step, where the new floor's areas are refused.
	if Engine.is_in_physics_frame():
		await get_tree().process_frame
	if target_floor != current_floor:
		remember_walked(cave_id, current_floor)
		current_floor = target_floor
		if GameState and cave_id != "":
			GameState.game_constants[cave_id + "_floor"] = current_floor
		tile_map.clear()
		_generate_map_for_floor(current_floor)
		_update_floor_encounters(current_floor)
	player.teleport(landing_px)
	player.reset_step_count()
	if camera:
		camera.reset_smoothing()
	await get_tree().create_timer(0.2).timeout
	if player and is_instance_valid(player) and player.has_method("set_can_move"):
		player.set_can_move(true)
	controller.resume_exploration()
	floor_changed.emit(current_floor)
	await get_tree().create_timer(0.3).timeout
	_transitioning = false


func _update_floor_encounters(floor_num: int) -> void:
	var base_rate = 0.06
	var encounter_rate = base_rate + (floor_num - 1) * 0.02
	# A bigger floor is more steps, so its per-step rate drops with its area and the walk across costs about the same fights.
	var sz := floor_size(floor_num)
	encounter_rate *= minf(1.0, float(MAP_WIDTH * MAP_HEIGHT) / float(maxi(sz.x * sz.y, 1)))
	if has_walked(cave_id, floor_num):
		encounter_rate *= WALKED_RATE
	var pool = floor_encounter_pools.get(floor_num, [])

	## A bossless dungeon (the Rivet Row tunnels) keeps its last floor's authored encounters.
	var is_boss_floor = (floor_num == total_floors) and boss_id != ""
	if is_boss_floor:
		encounter_rate = 0.0
		controller.encounter_enabled = false
	else:
		controller.encounter_enabled = true

	var area_id = "%s_f%d" % [cave_id, floor_num]
	controller.set_area_config(area_id, is_boss_floor, encounter_rate, pool)
	controller.current_area_id = area_id

	DebugLogOverlay.log("[%s] Encounters: rate=%.0f%%, pool=%s" % [cave_name, encounter_rate * 100, str(pool)])


## now_ms is passed in so the rule is checkable without depending on engine uptime.
func _qualifies_for_speedrun(now_ms: int) -> bool:
	return _run_started_ms > 0 and now_ms - _run_started_ms < SPEEDRUN_CLEAR_MS


func _trigger_boss_battle() -> void:
	controller.pause_exploration()

	## Tick 447: autosave passive — passives.json authors
	## meta_effects.auto_save_before_boss = true with description
	## "Automatically save before boss fights and dangerous
	## encounters", but pre-fix the field was decoration. If any
	## party member equips autosave, force a quicksave RIGHT NOW
	## (before the cutscene + battle_triggered emit) so a wipe
	## rewinds to the moment the boss appeared, not the last
	## village save point. Uses force_quick_save to bypass the
	## interior/battle gate (we're entering the boss intro).
	if _party_wants_auto_save_before_boss():
		var ss: Node = get_node_or_null("/root/SaveSystem")
		if ss != null and ss.has_method("force_quick_save"):
			ss.force_quick_save()
			print("[AUTOSAVE] Pre-boss quicksave fired (autosave passive)")

	# Register pending boss defeat so GameLoop._on_battle_ended applies the
	# flags on victory. The DragonCave instance gets freed during the battle
	# transition, so any handler attached to `self` would never fire.
	var spec: Dictionary = {
		"story_flags": [],
		"constants": [],
		"dungeon_flag": boss_flag_key,
	}
	if unlock_story_flag != "":
		spec["story_flags"].append(unlock_story_flag)
	## speed_demon is the Ninja's ONLY unlock route (jobs.json) and nothing in the repo awarded it,
	## so blade_storm and shadow_strike were unformable. spec is applied by GameLoop on VICTORY only.
	if _qualifies_for_speedrun(Time.get_ticks_msec()):
		spec["story_flags"].append("speed_demon")
	# Push any subclass-declared cutscene_flag_* constants into the
	# game_constants write set so story-cutscene gates trigger on defeat.
	for cf in defeat_cutscene_flags:
		if cf != "":
			spec["constants"].append(cf)
	if unlock_world > 0:
		spec["unlock_world"] = true
		spec["unlock_world_target"] = unlock_world
	# Wave E — pass LLM persona through pending_boss_defeat. Falls back to
	# monster_type in BattleManager so monsters tagged in
	# data/boss_dialogue.json don't strictly need the override; this is
	# belt-and-suspenders for non-monster_type bosses.
	if boss_llm_persona_id != "":
		spec["boss_llm_persona_id"] = boss_llm_persona_id
	GameState.pending_boss_defeat = spec

	await _show_boss_intro()
	battle_triggered.emit([boss_id])


func _show_boss_intro() -> void:
	"""Play boss intro cutscene if available, otherwise print to console"""
	# Try CutsceneDirector with JSON cutscene
	if boss_cutscene_id != "":
		var cutscene_path = "res://data/cutscenes/%s.json" % boss_cutscene_id
		# Tick 213: surface the silent-failure modes that drop the player to a console-only fallback. boss_cutscene_id is set but: (a) JSON missing on disk (typo, data drift, file not yet authored), (b) CutsceneDirector autoload unavailable, (c) director missing play_cutscene method.
		if not FileAccess.file_exists(cutscene_path):
			push_warning("[DragonCave] boss_cutscene_id='%s' but %s does not exist — falling back to console intro (boss will play, but with no cutscene)" % [boss_cutscene_id, cutscene_path])
		else:
			# CutsceneDirector is GameLoop-owned, NOT an autoload — a /root/ lookup silently falls back, and every W1 boss intro (Mordaine + 4 dragons) has been dropping to the console-print fallback. Same class as the TallyWall fix (2026-07-08); route through GameLoop.get_cutscene_director() so the authored intros actually play.
			var game_loop = get_node_or_null("/root/GameLoop")
			var director = null
			if game_loop != null and game_loop.has_method("get_cutscene_director"):
				director = game_loop.get_cutscene_director()
			if director == null:
				push_warning("[DragonCave] boss_cutscene_id='%s' configured but GameLoop.get_cutscene_director() returned null — falling back to console intro" % boss_cutscene_id)
			elif not director.has_method("play_cutscene"):
				push_warning("[DragonCave] boss_cutscene_id='%s' configured but CutsceneDirector lacks play_cutscene method — falling back to console intro" % boss_cutscene_id)
			else:
				## The note means a cutscene SPOKE: play_cutscene returns silently when it refuses (one already playing) or cannot load.
				var started := {"id": ""}
				var on_start := func(id: String) -> void: started["id"] = id
				if director.has_signal("cutscene_started"):
					director.cutscene_started.connect(on_start)
				await director.play_cutscene(boss_cutscene_id)
				if director.has_signal("cutscene_started") and director.cutscene_started.is_connected(on_start):
					director.cutscene_started.disconnect(on_start)
				if started["id"] == boss_cutscene_id:
					GameState.boss_intro_cutscene_for = boss_id
				return

	# Fallback: console print + brief delay
	var lines = _get_boss_intro_dialogue()
	print("")
	print("=== BOSS ENCOUNTER ===")
	print("")
	for line in lines:
		print(line)
	print("")
	print("======================")
	print("")
	await get_tree().create_timer(2.0).timeout


## Virtual - subclass MUST override to provide boss dialogue
func _get_boss_intro_dialogue() -> Array:
	return ["A dragon blocks the path!"]


## Per-dungeon music routing. Default returns "cave", which
## SoundManager.play_area_music maps to _start_dungeon_music("medieval").
## EVERY subclass must override this — the four W1 dragon caves have their
## own SoundManager arms (fire/ice/lightning/shadow) and inheriting the
## default silently played the generic medieval bed in all four; the
## comment here previously asserted the default was correct for them.
## Return a key play_area_music actually matches: its default arm is
## _start_overworld_music(), so an unmatched id plays OVERWORLD music
## inside a dungeon rather than falling back to a cave bed.
func _get_music_area_id() -> String:
	return "cave"


func _place_floor_treasure(floor_num: int) -> void:
	"""Place one chest at each T marker on the current floor, plus a boss-floor reward."""
	# Collect all T-marker positions (named treasure_0, treasure_1, ...)
	var treasure_positions: Array = []
	for key in spawn_points:
		if key.begins_with("treasure_"):
			treasure_positions.append(spawn_points[key])

	# Fallback: if no T markers, drop one chest near stairs_up (legacy behavior)
	if treasure_positions.is_empty() and floor_num < total_floors:
		var near: Vector2 = spawn_points.get("stairs_up", Vector2(8 * TILE_SIZE, 4 * TILE_SIZE))
		## Same hazard as the save crystal: a chest resolved into the cell beside the stairs makes
		## the stair one of its approach cells, and a stair fires on touch.
		treasure_positions.append(_save_crystal_position(_cell_of(near) + Vector2i(2, 1), floor_num))

	for at in treasure_positions:
		_chest_cells.append(_cell_of(at))

	# Loot variety: alternate gold / item by position index and floor depth
	var item_pool = ["potion", "ether", "hi_potion", "antidote"]
	if floor_num >= total_floors - 1:
		item_pool = ["hi_potion", "ether", "phoenix_down", "elixir"]

	for i in range(treasure_positions.size()):
		var chest_key = "%s_f%d_c%d" % [cave_id, floor_num, i]
		if GameState.get_story_flag("chest_" + chest_key):
			continue  # Already opened
		# DungeonPuzzleLayer opt-in: some T markers are mimics, not loot.
		if chest_key in trap_chests:
			var mimic = MimicChestScript.new()
			mimic.chest_id = chest_key
			mimic.cave_ref = self
			mimic.position = treasure_positions[i]
			transitions.add_child(mimic)
			continue
		var chest = TreasureChest.new()
		chest.chest_id = chest_key
		if forced_item_chests.has(chest_key):
			var forced_value: String = str(forced_item_chests[chest_key])
			if forced_value.begins_with("equipment:"):
				chest.contents_type = "equipment"
				chest.contents_id = forced_value.substr(10)
			else:
				chest.contents_type = "item"
				chest.contents_id = forced_value
			chest.contents_amount = 1
			chest.position = treasure_positions[i]
			chest.chest_opened.connect(func(_contents):
				GameState.set_story_flag("chest_" + chest_key)
			)
			transitions.add_child(chest)
			continue
		if i % 2 == 0:
			# Scaling gold — deeper floors and later chests pay more
			chest.contents_type = "gold"
			chest.gold_amount = 100 + floor_num * 75 + i * 40
		else:
			chest.contents_type = "item"
			chest.contents_id = item_pool[(i + floor_num) % item_pool.size()]
			chest.contents_amount = 1 + floor_num
		chest.position = treasure_positions[i]
		chest.chest_opened.connect(func(_contents):
			GameState.set_story_flag("chest_" + chest_key)
		)
		transitions.add_child(chest)


func _place_hidden_passages(floor_num: int) -> void:
	"""One HiddenPassage per H marker — the tile parses as floor, the sprite disguises it as wall."""
	var idx: int = 0
	for key in spawn_points:
		if not key.begins_with("secret_"):
			continue
		var passage = HiddenPassage.new()
		passage.passage_id = "%s_f%d_h%d" % [cave_id, floor_num, idx]
		passage.disguise = "cave"
		passage.position = spawn_points[key]
		transitions.add_child(passage)
		idx += 1


func _place_dungeon_signposts(floor_num: int) -> void:
	"""Orientation helpers inside the cave: floor number, stair direction, boss warning."""
	var floor_label = Signpost.new()
	floor_label.sign_text = "%s · Floor %d / %d" % [cave_name, floor_num, total_floors]
	var default_pos = spawn_points.get("default", Vector2(10 * TILE_SIZE, 12 * TILE_SIZE))
	floor_label.position = _signpost_position(_cell_of(default_pos) + Vector2i(0, -1), floor_num, floor_label.sign_text)
	transitions.add_child(floor_label)

	if spawn_points.has("stairs_up"):
		var up_sign = Signpost.new()
		if floor_num == total_floors - 1 and boss_defeated:
			up_sign.sign_text = "▲ Floor %d · way out" % (floor_num + 1)  # the boss is gone; up there stands the gate to the front door
		elif floor_num == total_floors - 1 and boss_id != "":
			up_sign.sign_text = "▲ %s ⚠" % boss_sign_name if boss_sign_name != "" else "▲ Boss floor ahead ⚠"
		else:
			up_sign.sign_text = "▲ Floor %d" % (floor_num + 1)
		up_sign.position = _signpost_position(_cell_of(spawn_points["stairs_up"]) + Vector2i(-2, 0), floor_num, up_sign.sign_text)
		transitions.add_child(up_sign)

	if spawn_points.has("stairs_down"):
		var down_sign = Signpost.new()
		if floor_num == 1:
			var destination := SaveSystem.location_display_name(overworld_exit_map) if overworld_exit_map.ends_with("_village") else "Overworld"
			down_sign.sign_text = "▼ Exit to %s" % destination
		else:
			down_sign.sign_text = "▼ Floor %d" % (floor_num - 1)
		down_sign.position = _signpost_position(_cell_of(spawn_points["stairs_down"]) + Vector2i(-2, 0), floor_num, down_sign.sign_text)
		transitions.add_child(down_sign)


var _sign_taken: Dictionary = {}


## Centre of the nearest free plain-floor cell to `mark` on this floor (see Signpost.floor_spot); subclasses' lore signs use it too.
func _sign_position(mark: Vector2i, floor_num: int) -> Vector2:
	var rows: Array = floor_layouts.get(floor_num, floor_layouts.get(1, []))
	var kept := _sign_taken.duplicate()
	kept.merge(_under_traps(floor_num))
	var spot := Signpost.floor_spot(rows, mark, TILE_SIZE, kept)
	_sign_taken[_cell_of(spot)] = true
	return spot


## Where a person stands: clear of the words every sign already placed shows, and a cell later signs keep their own words off (Castle F1 guard under the foyer caption at 200%).
func _person_position(mark: Vector2i, floor_num: int) -> Vector2:
	var rows: Array = floor_layouts.get(floor_num, floor_layouts.get(1, []))
	var kept := _sign_taken.duplicate()
	kept.merge(_under_traps(floor_num))
	var firm := kept.duplicate()
	kept.merge(_under_captions())
	var spot := _clean_spot(rows, mark, kept)
	if spot == Vector2.INF:
		spot = Signpost.floor_spot(rows, mark, TILE_SIZE, firm)
	_sign_taken[_cell_of(spot)] = true
	_chest_cells.append(_cell_of(spot))
	return spot


## Cells under the words of every sign placed so far: above its post, or below it by the map top where the words drop.
func _under_captions() -> Dictionary:
	var out := {}
	for sign in transitions.get_children():
		if not sign is Signpost or sign.is_queued_for_deletion() or str(sign.sign_text) == "":
			continue
		var c := _cell_of(sign.position)
		var span := _caption_cells(str(sign.sign_text))
		var rows: Array = range(1, span.y + 1) if c.y < span.y else range(-span.y, 1)
		for dy in rows:
			for dx in range(-span.x, span.x + 1):
				out[c + Vector2i(dx, int(dy))] = true
	return out


## How far another sign keeps from a signpost: its words rise above its post, so a sign two rows below drew them over this one's post (Infernal Grotto, .946).
const SIGN_ROOM := Vector2i(2, 2)
const CAVE_ZOOM: float = 2.0
var _sign_room: Dictionary = {}


## A signpost's cell: `_sign_position`, kept out of every earlier signpost's SIGN_ROOM; NPCs and props do not claim a room.
func _signpost_position(mark: Vector2i, floor_num: int, text: String = "") -> Vector2:
	if _lore_spots.has(mark):
		var kept_spot: Vector2 = _lore_spots[mark]
		_lore_spots.erase(mark)
		return kept_spot
	return _claim_sign_spot(mark, floor_num, true, text)


func _claim_sign_spot(mark: Vector2i, floor_num: int, yields: bool, text: String = "") -> Vector2:
	var rows: Array = floor_layouts.get(floor_num, floor_layouts.get(1, []))
	var kept := _sign_taken.duplicate()
	kept.merge(_under_traps(floor_num))
	kept.merge(_sealed_pockets(floor_num))
	# Reading a sign in a stair's halo carried the party off the floor mid-read (Castle F2, .948).
	kept.merge(Signpost.trigger_halo(spawn_points, TILE_SIZE, Signpost.TOUCH_SPAWNS))
	if yields:
		kept.merge(_sign_room)
		kept.merge(_caption_keep_out(text))
		kept.merge(_dropped_onto_traps(floor_num, text))
	var firm := kept.duplicate()
	if yields:
		kept.merge(_prop_keep_out(text))
	var spot := _clean_spot(rows, mark, kept)
	# A crowded floor with no cell clear of every chest and lever: cover the fewest, and never the crystal (Castle F1 at 200%).
	if spot == Vector2.INF:
		spot = _least_covering_spot(rows, mark, firm, text)
	var cell := _cell_of(spot)
	_sign_taken[cell] = true
	for dy in range(-SIGN_ROOM.y, SIGN_ROOM.y + 1):
		for dx in range(-SIGN_ROOM.x, SIGN_ROOM.x + 1):
			_sign_room[cell + Vector2i(dx, dy)] = true
	return spot


## This floor's save crystal cells, claimed before any sign.
var _crystal_cells: Array[Vector2i] = []
## This floor's chest and lever cells, known before any sign: a caption laid across one hid it and the words (Castle F1 foyer, .949/.950).
var _chest_cells: Array[Vector2i] = []


## Rows a save crystal's prompt rises above it; it grows with Text Size (4 at 100%, 6 at 200%), and a caption reaching them reads across it.
func _crystal_prompt_rows() -> int:
	return 2 + ceili(2.0 * GameState.text_size_scale)
## Each reserved lore sign's text, by its cell, for the crystal to step around.
var _lore_texts: Dictionary = {}


## A sign caption in cells: half its width and the rows it rises above the post, at the cave's 2x zoom and the current Text Size.
func _caption_cells(text: String) -> Vector2i:
	var px := maxi(Signpost.FLAT_FONT, ceili(float(Signpost.reading_px()) / CAVE_ZOOM))
	var line_w := Signpost.FLAT_WIDTH * float(px) / float(Signpost.FLAT_FONT)
	var one_line := UiFont.body().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var lines := maxi(1, ceili(one_line / line_w))
	# Two cells of margin: by a side wall the caption slides in toward the room.
	var half := ceili(WorldToast.words_width(text, line_w, px) * 0.5 / TILE_SIZE) + 2
	# The post's art lifts the words too (Contrarian F1 "Sealed wing" at 200%: 32 px over the chest the estimate cleared).
	var rise := ceili((absf(Signpost.FLAT_BOTTOM) + Signpost.art_rise_in() + float(lines) * px * 1.4) / TILE_SIZE) + 1
	return Vector2i(half, rise)


## Sign cells whose caption would reach a save crystal or its prompt.
func _caption_keep_out(text: String) -> Dictionary:
	var out := {}
	if text == "" or _crystal_cells.is_empty():
		return out
	var span := _caption_cells(text)
	for c in _crystal_cells:
		for dy in range(-_crystal_prompt_rows(), span.y + 1):
			for dx in range(-span.x, span.x + 1):
				out[c + Vector2i(dx, dy)] = true
	return out


## Sign cells whose caption would lie across a chest or a lever: kept clear where the floor has room, unlike a crystal.
func _prop_keep_out(text: String, only: Array = []) -> Dictionary:
	var out := {}
	var props: Array = only if not only.is_empty() else _chest_cells
	if text == "" or props.is_empty():
		return out
	var span := _caption_cells(text)
	for c in props:
		for dy in range(-span.y, span.y + 1):
			for dx in range(-span.x, span.x + 1):
				var at: Vector2i = c + Vector2i(dx, dy)
				# Above the chest only where the words have no room upward and drop below the post (Signpost.FLAT_BELOW).
				if dy > 0 or (dy < 0 and at.y < span.y):
					out[at] = true
	return out




## Plain-floor pockets walled in on every side with no spawn or marker inside: pushed far enough, a sign landed in one (Castle F3, (9, 7)).
func _sealed_pockets(floor_num: int) -> Dictionary:
	var rows: Array = floor_layouts.get(floor_num, [])
	var open_to := {}
	for v in spawn_points.values():
		if v is Vector2:
			open_to[_cell_of(v)] = true
	var seen := {}
	var out := {}
	for y in rows.size():
		var row := str(rows[y])
		for x in row.length():
			var start := Vector2i(x, y)
			if row[x] == "M" or seen.has(start):
				continue
			var pocket: Array[Vector2i] = []
			var reached := false
			var todo: Array[Vector2i] = [start]
			seen[start] = true
			while not todo.is_empty():
				var c: Vector2i = todo.pop_back()
				pocket.append(c)
				if str(rows[c.y])[c.x] != "." or open_to.has(c):
					reached = true
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var n: Vector2i = c + d
					if n.y < 0 or n.y >= rows.size() or n.x < 0 or n.x >= str(rows[n.y]).length():
						continue
					if str(rows[n.y])[n.x] == "M" or seen.has(n):
						continue
					seen[n] = true
					todo.append(n)
			if not reached:
				for c in pocket:
					out[c] = true
	return out


## A free cell near the mark outside `kept`, or Vector2.INF when the whole floor is kept out.
func _clean_spot(rows: Array, mark: Vector2i, kept: Dictionary) -> Vector2:
	var before := kept.duplicate()
	var spot := Signpost.floor_spot(rows, mark, TILE_SIZE, kept)
	return Vector2.INF if before.has(_cell_of(spot)) else spot


## Re-claim any lore spot whose caption reaches a crystal that had no clean cell left (Castle F1, RootProcess F1 at 200%), or a chest or lever where a clean cell exists.
func _clear_lore_off_the_crystal(floor_num: int) -> void:
	for mark in _lore_spots.keys():
		var cell := _cell_of(_lore_spots[mark])
		var text := str(_lore_texts.get(cell, ""))
		if text == "":
			continue
		if not _caption_keep_out(text).has(cell):
			if not _prop_keep_out(text).has(cell) or not _has_clean_cell(floor_num, mark, text, cell):
				continue
		_sign_taken.erase(cell)
		_lore_texts.erase(cell)
		_lore_spots[mark] = _claim_sign_spot(mark, floor_num, true, text)
		_lore_texts[_cell_of(_lore_spots[mark])] = text


## The crystal-safe cell whose caption lies across the fewest chests and levers, nearest the mark on a tie.
func _least_covering_spot(rows: Array, mark: Vector2i, firm: Dictionary, text: String) -> Vector2:
	var each: Array = []
	for p in _chest_cells:
		each.append(_prop_keep_out(text, [p]))
	var best := Vector2i(-1, -1)
	var best_score := 1 << 30
	for r in 48:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var c := mark + Vector2i(dx, dy)
				if c.y < 0 or c.y >= rows.size() or c.x < 0 or c.x >= str(rows[c.y]).length():
					continue
				if not (str(rows[c.y])[c.x] in Signpost.SIGN_GROUND) or firm.has(c):
					continue
				var score := 0
				for k in each:
					score += int((k as Dictionary).has(c))
				if score < best_score:
					best_score = score
					best = c
	if best.x < 0:
		return Signpost.floor_spot(rows, mark, TILE_SIZE, firm)
	return (Vector2(best) + Vector2(0.5, 0.5)) * TILE_SIZE


## Whether some cell clears traps, halos, pockets, the crystal and every chest and lever for this text: only then is a lore spot worth moving off a prop.
func _has_clean_cell(floor_num: int, mark: Vector2i, text: String, own: Vector2i) -> bool:
	var rows: Array = floor_layouts.get(floor_num, floor_layouts.get(1, []))
	var kept := _sign_taken.duplicate()
	kept.erase(own)
	kept.merge(_under_traps(floor_num))
	kept.merge(_sealed_pockets(floor_num))
	kept.merge(Signpost.trigger_halo(spawn_points, TILE_SIZE, Signpost.TOUCH_SPAWNS))
	kept.merge(_sign_room)
	kept.merge(_caption_keep_out(text))
	kept.merge(_prop_keep_out(text))
	return _clean_spot(rows, mark, kept) != Vector2.INF


## Crystal cells a reserved lore caption would reach.
func _lore_keep_out() -> Dictionary:
	var out := {}
	for cell in _lore_texts:
		var span := _caption_cells(str(_lore_texts[cell]))
		for dy in range(-span.y, _crystal_prompt_rows() + 1):
			for dx in range(-span.x, span.x + 1):
				out[(cell as Vector2i) + Vector2i(dx, dy)] = true
	return out

## Authored lore spots, resolved before the floor and stair signs so those yield to them: a lore mark was placed clear of its floor's traps by hand.
var _lore_spots: Dictionary = {}


func _reserve_lore_signs(floor_num: int) -> void:
	_lore_spots = {}
	var lore: Variant = get_script().get_script_constant_map().get("_LORE", {})
	if not lore is Dictionary:
		return
	for entry in ((lore as Dictionary).get(floor_num, []) as Array):
		var mark := Vector2i(entry["pos"] as Vector2)
		if not _lore_spots.has(mark):
			_lore_spots[mark] = _claim_sign_spot(mark, floor_num, false)
			_lore_texts[_cell_of(_lore_spots[mark])] = str(entry["text"])


## Cells above a trap by the map top, where a caption with no room upward drops below its post and onto the spikes (Fire F4 at 200%).
func _dropped_onto_traps(floor_num: int, text: String) -> Dictionary:
	var out := {}
	if text == "":
		return out
	var span := _caption_cells(text)
	for spec in floor_traps.get(floor_num, []):
		for cell in spec["cells"]:
			var c := Vector2i(int(cell[0]), int(cell[1]))
			for dy in range(-span.y, 0):
				for dx in range(-span.x, span.x + 1):
					var at := c + Vector2i(dx, dy)
					if at.y < span.y:
						out[at] = true
	return out


## A trap's own cells and those just below it: a sign's words rise above it, and there they were read across the spikes.
func _under_traps(floor_num: int) -> Dictionary:
	var out := {}
	for spec in floor_traps.get(floor_num, []):
		for cell in spec["cells"]:
			out[Vector2i(int(cell[0]), int(cell[1]))] = true
			for down in range(1, 4):
				for aside in range(-3, 4):
					out[Vector2i(int(cell[0]) + aside, int(cell[1]) + down)] = true
	return out


## ⛔ A SAVE CRYSTAL MAY NOT BE APPROACHABLE FROM A CELL THAT TELEPORTS YOU. `_sign_position`
## resolves a mark to the nearest plain-floor cell and its `taken` set excludes each spawn's OWN
## cell — but not the cells AROUND it. So when the authored two-tiles-left mark is not plain floor,
## the ring search lands the crystal in the cell next to the stairs, and the stair becomes one of the
## crystal's approach cells. Stairs fire on `body_entered`, with no input from the player.
##
## Measured 2026-10-13 on Ice and Shadow floor 4 — the PRE-BOSS rest crystal: StairsUp at (560,432)
## with a 48x48 box, crystal resolved to (528,432), so the cell one step east of the crystal IS the
## stair centre. Walking to the save point from that side sent the player UP to the boss floor
## instead of letting them save before the fight. Fire and Lightning were clean, by layout luck.
##
## ✅ TWO CELLS IS PROVABLY ENOUGH AND THE NUMBER COMES FROM THE BOX, NOT THE MAP: a stair's half
## extent is 24 px and cells are 32, so a crystal two cells out puts its nearest approach cell 32 px
## from the stair centre, outside the box. One cell out puts an approach cell ON it. The guard checks
## the actual overlap rather than this distance, so a changed STAIRS_BOX reds there rather than here.
func _save_crystal_position(mark: Vector2i, floor_num: int, clear_of_chests: bool = false) -> Vector2:
	var blocked: Dictionary = _sign_taken.duplicate()
	blocked.merge(Signpost.trigger_halo(spawn_points, TILE_SIZE, Signpost.TOUCH_SPAWNS))
	# A crystal beside a chest makes two prompts fight for one press; five entry floors put it there.
	blocked.merge(Signpost.trigger_halo(spawn_points, TILE_SIZE, spawn_points.keys().filter(func(k): return str(k).begins_with("treasure_"))))
	# A crystal inside a sign's room had the sign's caption drawn across its base and prompt (Castle F1).
	blocked.merge(_sign_room)
	blocked.merge(_lore_keep_out())
	blocked.merge(_sealed_pockets(floor_num))
	# Every chest placed on this floor, not only treasure_ spawns: moved off lore, a crystal landed beside the fallback chest (Steampunk F3).
	if clear_of_chests:
		for n in transitions.get_children():
			if n is TreasureChest or n.get_script() == MimicChestScript:
				for dy in range(-1, 2):
					for dx in range(-1, 2):
						blocked[_cell_of((n as Node2D).position) + Vector2i(dx, dy)] = true
	var rows: Array = floor_layouts.get(floor_num, floor_layouts.get(1, []))
	## ⚠️ AND IT MUST NOT BE SHOVED SOMEWHERE USELESS. Avoiding the stairs alone left Shadow's
	## pre-boss crystal with ONE standable approach cell — the other half of the chest lesson, where
	## "move it until it stops colliding" is satisfiable by moving it where nobody can stand. So keep
	## asking for the next candidate until one has real access.
	##
	## ✅ ACCESS IS COUNTED IN `Signpost.SIGN_GROUND`, THE RESOLVER'S OWN GROUND SET, rather than in a
	## second copy of the tile vocabulary. `_dungeon_tile_type` maps a dozen characters and falls
	## through to FLOOR, so a private re-implementation here would be a second model of the thing
	## being checked — which is how three of my guards this week ended up agreeing with themselves.
	var spot: Vector2 = Vector2.ZERO
	# Every taken cell is one more refusal; eight tries ran out on RootProcess F1 once the lore claimed its marks first.
	for attempt in 48:
		spot = Signpost.floor_spot(rows, mark, TILE_SIZE, blocked)
		var c: Vector2i = _cell_of(spot)
		var access := 0
		for n in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q: Vector2i = c + n
			if q.y < 0 or q.y >= rows.size() or q.x < 0 or q.x >= str(rows[q.y]).length():
				continue
			if str(rows[q.y])[q.x] in Signpost.SIGN_GROUND:
				access += 1
		if access >= 2 and not _crystal_walk_crosses(c, floor_num, rows):
			break
		blocked[c] = true
	_sign_taken[_cell_of(spot)] = true
	return spot


## True when a shortest walk from any spot the party lands on this floor to `cell` steps on a stair or exit it did not land in.
func _crystal_walk_crosses(cell: Vector2i, floor_num: int, rows: Array) -> bool:
	var sz := floor_size(floor_num)
	for k in (["default"] if floor_num == 1 else ["stairs_down", "stairs_up"]):
		if not spawn_points.has(k):
			continue
		var from: Vector2i = _cell_of(spawn_points[k])
		var touch: Dictionary = {}
		for t in ["stairs_up", "stairs_down", "boss"]:
			if spawn_points.has(t):
				var cells := touch_cells(spawn_points[t], TILE_SIZE)
				if not cells.has(from):
					touch.merge(cells)
		if walk_crosses(rows, from, cell, touch, sz.x, sz.y):
			return true
	return false


## Cells where the player's feet touch a stair or exit box centred on `spawn_px`.
static func touch_cells(spawn_px: Vector2, tile: int) -> Dictionary:
	var out: Dictionary = {}
	var half: Vector2 = InteractGeometry.STAIRS_BOX * 0.5
	var c := Vector2i(spawn_px / float(tile))
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var cell := c + Vector2i(dx, dy)
			var feet: Vector2 = (Vector2(cell) + Vector2(0.5, 0.5)) * tile + InteractGeometry.PLAYER_COLLISION_OFFSET
			var near := Vector2(clampf(feet.x, spawn_px.x - half.x, spawn_px.x + half.x), clampf(feet.y, spawn_px.y - half.y, spawn_px.y + half.y))
			if feet.distance_to(near) < InteractGeometry.PLAYER_COLLISION_RADIUS:
				out[cell] = true
	return out


## True when some shortest walk from `from` to `to` steps on a cell in `touch`.
static func walk_crosses(rows: Array, from: Vector2i, to: Vector2i, touch: Dictionary, map_w: int, map_h: int) -> bool:
	var ds := _walk_steps(rows, from, map_w, map_h)
	if not ds.has(to):
		return false
	var dg := _walk_steps(rows, to, map_w, map_h)
	for c in touch:
		if ds.has(c) and dg.has(c) and int(ds[c]) + int(dg[c]) == int(ds[to]):
			return true
	return false


static func _walk_steps(rows: Array, start: Vector2i, map_w: int, map_h: int) -> Dictionary:
	var d: Dictionary = {start: 0}
	var q: Array[Vector2i] = [start]
	var i := 0
	while i < q.size():
		var c: Vector2i = q[i]
		i += 1
		for n in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var m: Vector2i = c + n
			if d.has(m) or _layout_blocked(rows, m.x, m.y, map_w, map_h):
				continue
			d[m] = int(d[c]) + 1
			q.append(m)
	return d


func _cell_of(px: Vector2) -> Vector2i:
	return Vector2i(px / TILE_SIZE)


# (Tick 105: _on_boss_defeated removed. It was dead code with no caller in
# the entire codebase. The boss_defeated state + unlock_story_flag + unlock_world
# + dungeon_flag are all set via GameState.pending_boss_defeat (assembled in
# _trigger_boss before the battle, applied by GameLoop._apply_pending_boss_defeat
# on victory). The defeat cutscene is played by
# GameLoop._get_pending_story_cutscene's per-dungeon defeat-cutscene gates on
# the next pending-cutscene check after victory return. Adding any new boss
# defeat side-effect goes into the pending spec, not here.)


func _load_boss_state() -> void:
	var game_state = get_node_or_null("/root/GameState")
	if game_state and game_state.player_party.size() > 0:
		## Tick 154: read from game_constants["dungeon_flags"] (party-
		## leader-independent). Fall back to the legacy player_party[0]
		## location for save-format migration — old saves stored these
		## on the leader, which silently broke when the player changed
		## leader via cycle_party_leader.
		var flags: Dictionary = {}
		if game_state.game_constants.has("dungeon_flags"):
			flags = game_state.game_constants["dungeon_flags"]
		elif game_state.player_party.size() > 0 and game_state.player_party[0].has("dungeon_flags"):
			flags = game_state.player_party[0]["dungeon_flags"]
		boss_defeated = flags.get(boss_flag_key, false)


func _save_boss_state() -> void:
	var game_state = get_node_or_null("/root/GameState")
	if game_state and game_state.player_party.size() > 0:
		## Tick 154: write to game_constants["dungeon_flags"] so the
		## flag survives a party-leader change. Legacy player_party[0]
		## location ignored on write; load-side fallback handles old
		## saves so progress doesn't vanish on migration.
		if not game_state.game_constants.has("dungeon_flags"):
			game_state.game_constants["dungeon_flags"] = {}
		game_state.game_constants["dungeon_flags"][boss_flag_key] = true


func _setup_player() -> void:
	player = OverworldPlayerScript.new()
	player.name = "Player"
	player.position = spawn_points.get("default", Vector2(320, 384))
	player.set_job("fighter")
	player._is_interior = true  # Dungeons always use interior speed (50% of overworld)
	add_child(player)
	if lighting:
		lighting.add_player_light(player)


func _setup_camera() -> void:
	camera = Camera2D.new()
	camera.name = "Camera"
	player.add_child(camera)
	camera.make_current()
	camera.zoom = Vector2(CAVE_ZOOM, CAVE_ZOOM)

	_apply_camera_limits()
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 8.0


## The camera stops at the edges of the floor it stands on, so a larger floor scrolls and a smaller one shows no void.
func _apply_camera_limits() -> void:
	if camera == null:
		return
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = map_w() * TILE_SIZE
	camera.limit_bottom = map_h() * TILE_SIZE


func _setup_controller() -> void:
	controller = OverworldControllerScript.new()
	controller.name = "Controller"
	controller.player = player
	controller.encounter_enabled = true
	controller.current_area_id = "%s_f1" % cave_id

	_update_floor_encounters(current_floor)

	controller.battle_triggered.connect(_on_battle_triggered)
	controller.menu_requested.connect(_on_menu_requested)
	add_child(controller)


func _on_transition_triggered(target_map: String, spawn_point: String) -> void:
	# Walking back to the overworld clears the persisted floor so a
	# fresh re-entry starts at floor 1 (dungeon-reset semantic). Same
	# behavior as WhisperingCave.
	if target_map != "" and target_map != cave_id and GameState and cave_id != "":
		GameState.game_constants.erase(cave_id + "_floor")
	area_transition.emit(target_map, spawn_point)


func _on_battle_triggered(enemies: Array) -> void:
	battle_triggered.emit(enemies)


func _on_menu_requested() -> void:
	pass


func spawn_player_at(spawn_name: String) -> void:
	if spawn_points.has(spawn_name):
		player.teleport(spawn_points[spawn_name])
		player.reset_step_count()


func resume() -> void:
	controller.resume_exploration()


func pause() -> void:
	controller.pause_exploration()


func set_player_job(job_name: String) -> void:
	if player:
		player.set_job(job_name)


func set_player_appearance(leader) -> void:
	if player and player.has_method("set_appearance_from_leader"):
		player.set_appearance_from_leader(leader)


## Tick 447: check the dict-shaped player_party for any equipped
## passive that authors meta_effects.auto_save_before_boss. Returns
## false cleanly when GameState / PassiveSystem aren't available
## (tests / preload). Any-wins (one passive on one party member
## is enough to trigger the save — it's a safety net).
func _party_wants_auto_save_before_boss() -> bool:
	var gs: Node = get_node_or_null("/root/GameState")
	if gs == null or not ("player_party" in gs):
		return false
	var ps: Node = get_node_or_null("/root/PassiveSystem")
	if ps == null or not ps.has_method("get_passive"):
		return false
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
			if bool(me.get("auto_save_before_boss", false)):
				return true
	return false
