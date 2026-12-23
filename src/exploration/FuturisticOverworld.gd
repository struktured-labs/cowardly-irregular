extends Node2D
class_name FuturisticOverworld

## FuturisticOverworld - Area 4: "Optimized for Computation"
## A digital cityscape where everything serves data processing.
## Buildings are server farms. Streets are data highways. People are I/O terminals.
## Aesthetic: Tron meets Ghost in the Shell meets a sterile Apple Store.

const FuturisticTileGeneratorScript = preload("res://src/exploration/FuturisticTileGenerator.gd")
const OverworldPlayerScript = preload("res://src/exploration/OverworldPlayer.gd")
const OverworldControllerScript = preload("res://src/exploration/OverworldController.gd")
const AreaTransitionScript = preload("res://src/exploration/AreaTransition.gd")
const OverworldNPCScript = preload("res://src/exploration/OverworldNPC.gd")

signal exploration_ready()
signal battle_triggered(enemies: Array, terrain: String)
signal area_transition(target_map: String, spawn_point: String)

## Map dimensions (in tiles) - 55x45 digital cityscape
const MAP_WIDTH: int = 165
const MAP_HEIGHT: int = 135
const MAP_IMAGE: String = "res://data/maps/overworld_w5.png"
const MAP_WORLD: String = "futuristic"
## Legacy entity coordinates below are old 55x45 tiles; the PNG is that map at 3x.
## tools/gen_w5_futuristic.py reserves a clearing at each -- change one, change both.
const MAP_SCALE: int = 3
const TILE_SIZE: int = 32

## Scene components
var tile_map: TileMapLayer
var player: Node2D  # OverworldPlayer
var camera: Camera2D
var controller: Node  # OverworldController
var tile_generator: Node  # FuturisticTileGenerator

## Area transitions
var transitions: Node2D

## NPC container
var npcs: Node2D

## Owns the landmark providers; freeing it would empty every page.
var _lore: W5Landmarks

## Spawn points
var spawn_points: Dictionary = {}

## Mode 7 perspective
var mode7_enabled: bool = true
var _mode7: Mode7Overlay
var _minimap: OverworldMinimap

## Zone particles
var _zone_particles: ZoneParticles

var _quest_tracker: QuestTracker
var _weather: WeatherSystem
var _border_indicator: MapBorderIndicator
var _objective_arrow: ObjectiveArrow
var _threat_meter: ThreatMeter
var monster_spawner: MonsterSpawner
var _save_point: SavePoint

## Glitch effect state
var _glitch_overlay: ColorRect
var _glitch_timer: float = 0.0
var _glitch_interval: float = 0.0
var _glitch_flash_time: float = 0.0
var _glitch_phase: int = 0


func _ready() -> void:
	_setup_scene()
	_generate_map()
	# msg 2830: terrain colliders shifted to match the warped render.
	Mode7Overlay.apply_terrain_collision_alignment(tile_map, mode7_enabled)
	_setup_transitions()
	_setup_npcs()
	_setup_player()
	_setup_camera()
	_setup_controller()

	if mode7_enabled:
		_mode7 = Mode7Overlay.new()
		add_child(_mode7)
		_mode7.apply_preset("digital")
		_mode7.setup(self, player)

	# Zone name popup
	var _zone_popup = ZoneNamePopup.new()
	add_child(_zone_popup)
	_zone_popup.setup(self)
	_zone_popup.show_zone("futuristic_overworld")

	_zone_particles = ZoneParticles.new()
	add_child(_zone_particles)
	_zone_particles.setup(self, player)
	_zone_particles.update_zone("futuristic_overworld")

	GameState.set_story_flag("w5_entered")
	_quest_tracker = QuestTracker.new()
	add_child(_quest_tracker)
	_quest_tracker.setup(self)

	_weather = WeatherSystem.new()
	add_child(_weather)
	_weather.setup(self, player, "digital")

	_place_signposts()
	_place_landmarks()
	_place_landmark_lore()
	_place_wanderers()
	_place_village_markers()
	_place_treasure_chests()
	_place_hidden_passages()
	_place_save_point()

	# Start futuristic overworld music
	if SoundManager:
		SoundManager.play_area_music(_get_music_area_id())

	_setup_effects()
	_minimap = OverworldMinimap.new()
	add_child(_minimap)
	_minimap.setup(self, player, MAP_WIDTH, MAP_HEIGHT, TILE_SIZE, spawn_points)
	_minimap.set_objective(_get_objective_position())

	monster_spawner = MonsterSpawner.new()
	monster_spawner.name = "MonsterSpawner"
	add_child(monster_spawner)
	monster_spawner.set_map_size(MAP_WIDTH, MAP_HEIGHT)
	monster_spawner.monster_touched.connect(_on_roaming_monster_touched)
	monster_spawner.setup(player, ["memory_leak", "rogue_process", "recursive_loop", "data_wraith", "firewall_sentinel"])

	_threat_meter = ThreatMeter.new()
	add_child(_threat_meter)
	_threat_meter.setup(self, player, monster_spawner)

	_border_indicator = MapBorderIndicator.new()
	add_child(_border_indicator)
	_border_indicator.setup(self, player, MAP_WIDTH, MAP_HEIGHT, TILE_SIZE)

	_objective_arrow = ObjectiveArrow.new()
	add_child(_objective_arrow)
	_objective_arrow.setup(self, player)
	_objective_arrow.set_target(_get_objective_position())

	TutorialHints.show(self, "world_transition")
	exploration_ready.emit()


func _get_objective_position() -> Vector2:
	if GameState.game_constants.get("cutscene_flag_arbiter_futuristic_defeated", false):
		return spawn_points.get("server_farm", Vector2.ZERO)
	if GameState.get_story_flag("visited_node_prime"):
		return spawn_points.get("server_farm", Vector2.ZERO)
	return spawn_points.get("node_prime_entrance", Vector2.ZERO)


func _place_village_markers() -> void:
	var pos = spawn_points.get("node_prime_entrance", Vector2.ZERO)
	if pos != Vector2.ZERO:
		var marker = VillageMarker.new()
		marker.village_name = "NODE PRIME"
		marker.roof_color = Color(0.15, 0.75, 0.85)  # Neon cyan server glow
		marker.position = pos
		add_child(marker)


## No hidden passage existed here. Walls are 'N' neon_wall, not server_tower. ⛔ MY ORIGINAL JUSTIFICATION USED THE WRONG METRIC: I cited luminance stdev (23.8 vs 19.0), and the enclosure that actually reads — industrial's brick — has the LOWEST stdev of the three at 6.5. What tracks legibility is HUE SEPARATION from the floor, sampled wall band y300-410 vs floor y560-700: industrial 32.0 deg, this 2.6, steampunk 1.8. ⚠️ THE NUMBERS ARE BAND-DEPENDENT AND MY FIRST SET WAS NOT: I sampled y300-430, which carries the gold 'Treasure' prompt in two of the three frames and more horizon floor in the third, and published 12.2/2.9/1.8. Ordering and conclusion unchanged; industrial's separation was understated by 2.6x. Quote a figure only with its band. The swap was real but marginal (2.0 -> 2.9); W3 and W5 enclosures are correct in data and physics and near-invisible in frame. Fixing that is an art call, not a character swap.
func _place_hidden_passages() -> void:
	const HiddenPassageScript = preload("res://src/exploration/HiddenPassage.gd")
	var passage = HiddenPassageScript.new()
	passage.passage_id = "w5_walled_sector"
	passage.disguise = "cave"
	passage.passage_width = 2
	passage.passage_height = 1
	# Cell anchors land at tile 3c+0.5 here; this is the only cell that covers the carved gap.
	passage.position = Vector2(31 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 40 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)
	add_child(passage)


func _place_treasure_chests() -> void:
	const TreasureChestScript = preload("res://src/exploration/TreasureChest.gd")
	# 10 chests across server farm, plaza, glitch sector, node prime approach
	var chests = [
		# THE SECTOR BEHIND THE TOWERS — this world had no hidden passage at all. The ring is authored terrain carved into
		# 24x22 of virgin circuit floor, the emptiest square on the map; the carve refuses any footprint that is not virgin.
		# Cell (31,37) = tile (93.5,111.5), inside the band a real body reaches: it enters at tile
		# y 124, travels 19.37 tiles, stops at y 104.63 and sweeps x 85.24..106.76 — the carved interior.
		# The back rows are unreachable by the 4.4-tile clone displacement; nothing is placed there.
		{"id": "w5_secret_walled_sector", "pos": Vector2(31, 37), "type": "item", "item": "elixir", "amount": 3},
		# Server farm (north) — orphaned data caches
		# One-cell nudges, each verified by a PHYSICS QUERY rather than by reading the map: these sat
		# inside terrain collision and could never be opened. The Mode 7 collider clone is displaced
		# 4.4 tiles, so no map-space check can tell you where a body actually fits.
		{"id": "w5_server_ether", "pos": Vector2(22, 4), "type": "item", "item": "ether", "amount": 6},
		{"id": "w5_server_gold", "pos": Vector2(30, 8), "type": "gold", "gold": 800},
		# Plaza — public-facing terminals
		{"id": "w5_plaza_hipotion", "pos": Vector2(22, 18), "type": "item", "item": "hi_potion", "amount": 5},
		{"id": "w5_plaza_elixir", "pos": Vector2(32, 18), "type": "item", "item": "elixir", "amount": 2},
		# Glitch sector — dangerous corrupted loot
		{"id": "w5_glitch_phoenix", "pos": Vector2(20, 32), "type": "item", "item": "phoenix_down", "amount": 3},
		{"id": "w5_glitch_remedy", "pos": Vector2(26, 34), "type": "item", "item": "remedy", "amount": 5},
		{"id": "w5_glitch_gold", "pos": Vector2(45, 32), "type": "gold", "gold": 1000},
		# Node Prime approach — compressed archives
		{"id": "w5_node_ether", "pos": Vector2(44, 20), "type": "item", "item": "ether", "amount": 5},
		{"id": "w5_node_antidote", "pos": Vector2(47, 24), "type": "item", "item": "antidote", "amount": 5},
		# Southern return portal
		{"id": "w5_south_gold", "pos": Vector2(30, 36), "type": "gold", "gold": 500},
	]
	for c in chests:
		var chest = TreasureChestScript.new()
		chest.chest_id = c["id"]
		chest.position = Vector2(c["pos"].x * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, c["pos"].y * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)
		if c["type"] == "gold":
			chest.contents_type = "gold"
			chest.gold_amount = c["gold"]
		else:
			chest.contents_type = "item"
			chest.contents_id = c["item"]
			chest.contents_amount = c["amount"]
		add_child(chest)


func _place_save_point() -> void:
	# Save crystal at plaza (neutral ground before glitch sector)
	_save_point = SavePoint.new()
	_save_point.position = Vector2(27 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 20 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)
	add_child(_save_point)


func _place_signposts() -> void:
	var signs = [
		# Orientation at entry (south)
		{"pos": Vector2(27, 35), "text": "W5 · Source Layer"},
		# Return portal (south)
		{"pos": Vector2(27, 40), "text": "↓ Return  ⚒ Assembly Line (W4)"},
		# Forward portal (north server farm)
		{"pos": Vector2(27, 7), "text": "↑ Server Farm  ∅ The Absence (W6)"},
		# Node Prime village (east)
		{"pos": Vector2(45, 20), "text": "→ Node Prime · data village"},
		# Plaza (central)
		{"pos": Vector2(27, 20), "text": "Central Plaza · save point"},
		# Glitch sector warning (SE)
		{"pos": Vector2(40, 30), "text": "→ Glitch Sector ⚠ corrupted memory"},
		# Root Process dungeon
		{"pos": Vector2(40, 32), "text": "↓ Root Process — dungeon ◉"},
	]
	for s in signs:
		var post = Signpost.new()
		post.sign_text = s["text"]
		post.position = Vector2(s["pos"].x * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, s["pos"].y * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)
		add_child(post)


func _place_landmarks() -> void:
	## Cell and art type come from W5Landmarks.table(), which also holds what each one SAYS — one
	## source, so moving a landmark moves the readable standing on it (W1's rule, same reason).
	for row in _get_lore().table():
		var lm = Landmark.new()
		lm.landmark_type = row["type"]
		lm.position = _cell_center(row["cell"])
		add_child(lm)


## The terminals and racks W5 draws, every one of which answered nothing until now. A player who presses the
## first two and gets silence stops pressing, and every readable placed in the Vigil afterwards
## inherits that. _lore is held on the scene because the providers are its METHODS: drop the
## object, drop the pages.
func _place_landmark_lore() -> void:
	for row in _get_lore().table():
		## A row may DRAW and not answer, but only with a recorded reason — see the table.
		if str(row.get("fn", "")) == "":
			continue
		var prop := ReadableProp.new()
		prop.name = "Lore_" + str(row["fn"])
		prop.position = _cell_center(row["cell"])
		prop.setup(str(row["name"]), Callable(_get_lore(), str(row["fn"])))
		add_child(prop)


func _get_lore() -> W5Landmarks:
	if _lore == null:
		_lore = W5Landmarks.new()
	return _lore


## The map-cell -> pixel conversion every entity in this scene authors in.
func _cell_center(cell: Vector2) -> Vector2:
	return Vector2(cell.x * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, cell.y * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)


func _place_wanderers() -> void:
	var wanderers = [
		{
			"name": "Process_42",
			"archetype": "young_man",
			"dialogue": "I'm just passing through. Literally. I'm a process.",
			"color": Color(0.2, 0.5, 0.6),
			"path": [Vector2(20, 15), Vector2(25, 15), Vector2(25, 20), Vector2(20, 20)],
			"hints": [
				{"flag": "w5_entered", "text": "Node Prime is east. The core processes run there. Don't benchmark them."},
				{"flag": "arbiter_futuristic_defeated", "text": "The Source Layer is dissolving. Something beyond the code... the Remainder."},
			],
		},
		{
			"name": "Legacy Code",
			"archetype": "old_man",
			"dialogue": "They keep trying to deprecate me. I keep running.",
			"color": Color(0.4, 0.6, 0.3),
			"path": [Vector2(39, 30), Vector2(44, 30), Vector2(44, 35), Vector2(39, 35)],
			"hints": [
				{"flag": "w5_entered", "text": "The Masterites built all of this. Or compiled it. Same thing here."},
				{"flag": "arbiter_futuristic_defeated", "text": "Beyond the code there's... nothing? Everything? I can't parse it."},
			],
		},
	]
	for w in wanderers:
		var npc = WanderingNPC.new()
		npc.npc_name = w["name"]
		npc.dialogue = w["dialogue"]
		npc.sprite_color = w["color"]
		npc.sprite_archetype = str(w.get("archetype", ""))
		if w.has("hints"):
			npc.dialogue_hints = w["hints"]
		var patrol: Array[Vector2] = []
		for pt in w["path"]:
			patrol.append(Vector2(pt.x * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, pt.y * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2))
		npc.set_patrol(patrol)
		add_child(npc)


func _setup_effects() -> void:
	var canvas = CanvasLayer.new()
	canvas.name = "GlitchCanvas"
	canvas.layer = 10
	add_child(canvas)

	_glitch_overlay = ColorRect.new()
	_glitch_overlay.name = "GlitchOverlay"
	_glitch_overlay.color = Color(0.0, 0.8, 1.0, 0.0)
	_glitch_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_glitch_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(_glitch_overlay)
	ScreenTint.skip_unseen(_glitch_overlay)

	_glitch_interval = randf_range(15.0, 20.0)


func _process(delta: float) -> void:
	if _quest_tracker: _quest_tracker.update()
	if _mode7:
		_mode7.process_frame()
	if _weather:
		_weather.process(delta)
	_glitch_timer += delta

	if _glitch_phase == 0 and _glitch_timer >= _glitch_interval:
		_glitch_timer = 0.0
		_glitch_phase = 1
		_glitch_flash_time = 0.0
		_glitch_overlay.color = Color(0.0, 0.9, 1.0, 0.18)

	elif _glitch_phase == 1:
		_glitch_flash_time += delta
		if _glitch_flash_time >= 0.05:
			_glitch_overlay.color = Color(0.0, 0.0, 0.0, 0.25)
			_glitch_phase = 2
			_glitch_flash_time = 0.0

	elif _glitch_phase == 2:
		_glitch_flash_time += delta
		if _glitch_flash_time >= 0.04:
			_glitch_overlay.color = Color(0.0, 0.9, 1.0, 0.10)
			_glitch_phase = 3
			_glitch_flash_time = 0.0

	elif _glitch_phase == 3:
		_glitch_flash_time += delta
		if _glitch_flash_time >= 0.06:
			_glitch_overlay.color = Color(0.0, 0.8, 1.0, 0.0)
			_glitch_phase = 0
			_glitch_timer = 0.0
			_glitch_interval = randf_range(15.0, 20.0)
	ScreenTint.skip_unseen(_glitch_overlay)
	if player:
		if _zone_particles:
			_zone_particles.update_position(player.position)
		if _minimap:
			_minimap.update(player.position)
		if _objective_arrow:
			_objective_arrow.update(player.position)
		if _border_indicator:
			_border_indicator.update(player.position)
		if _threat_meter:
			_threat_meter.update(player.position)


func _exit_tree() -> void:
	if _mode7:
		_mode7.cleanup()
	## Dungeons never touch this layer, so the outdoor weather bed would play for the whole cave.
	if SoundManager and SoundManager.has_method("stop_ambient"):
		SoundManager.stop_ambient()


func _setup_scene() -> void:
	tile_generator = FuturisticTileGeneratorScript.new()
	add_child(tile_generator)

	# Background behind tilemap (deep digital void - near black with blue tint)
	var bg = ColorRect.new()
	bg.name = "Background"
	# Off-map used to be near-black: a hard slab of void wherever the view cleared the map edge.
	bg.color = Mode7Overlay.void_color("digital")
	bg.size = Vector2(MAP_WIDTH * TILE_SIZE + Mode7Overlay.VOID_MARGIN * 2, MAP_HEIGHT * TILE_SIZE + Mode7Overlay.VOID_MARGIN * 2)
	bg.position = Vector2(-Mode7Overlay.VOID_MARGIN, -Mode7Overlay.VOID_MARGIN)
	bg.z_index = -10
	add_child(bg)

	# Create TileMapLayer
	tile_map = TileMapLayer.new()
	tile_map.name = "TileMap"
	tile_map.tile_set = tile_generator.create_tileset()
	add_child(tile_map)

	# Create transitions container
	transitions = Node2D.new()
	transitions.name = "Transitions"
	add_child(transitions)

	# Create NPC container
	npcs = Node2D.new()
	npcs.name = "NPCs"
	add_child(npcs)

	# Create boundary walls
	_create_map_boundaries()


func _generate_map() -> void:
	# Futuristic digital cityscape layout (55x45):
	#
	# NORTH (rows 0-10): Server Farm District
	#   - Rows of identical server towers, cooling vents, fiber conduits
	#   - Grid-like precision, no wasted space
	#
	# CENTRAL (rows 11-22): Data Plaza
	#   - Open circuit floor area with hologram displays
	#   - Central terminal station hub
	#   - Data highways running east-west
	#
	# EAST (rows 11-34, cols 38-54): Residential Pods
	#   - Stacked sleep pods with access panels
	#   - Narrow corridors between pod blocks
	#
	# WEST (rows 11-34, cols 0-16): Network Hub
	#   - Antenna arrays, energy cells
	#   - Fiber optic conduit channels
	#
	# SOUTH (rows 35-44): Access Port
	#   - Entry/exit gateway with scan gates
	#   - Authentication checkpoint
	#   - Portal back to overworld
	#
	# HIDDEN: Corrupted sector (scattered glitch tiles in northeast)
	#
	# Legend:
	# c = CIRCUIT_FLOOR, d = DATA_HIGHWAY, S = SERVER_TOWER, h = HOLOGRAM_DISPLAY
	# P = SLEEP_POD, v = COOLING_VENT, f = FIBER_CONDUIT, T = TERMINAL_STATION
	# A = ANTENNA_ARRAY, E = ENERGY_CELL, G = SCAN_GATE, p = PIXEL_GARDEN
	# X = GLITCH_TILE, N = NEON_WALL, a = ACCESS_PANEL, V = VOID_FLOOR

	print("Generating futuristic overworld map %dx%d..." % [MAP_WIDTH, MAP_HEIGHT])

	var map_data: Array[String] = []
	# str() coercion, not a direct assign: a generic-to-typed assign ABORTS this function
	for row in MapImageLoader.load_rows(MAP_IMAGE, MAP_WORLD):
		map_data.append(str(row))
	map_rows = map_data
	# no padding: padding turns a failed load into a silent circuit field
	if map_data.size() != MAP_HEIGHT:
		push_error("[MAP] %s yielded %d rows, expected %d -- refusing to pad" % [MAP_IMAGE, map_data.size(), MAP_HEIGHT])
		return

	# Convert map_data to tiles
	var tile_counts = {}
	for y in range(MAP_HEIGHT):
		var row = map_data[y] if y < map_data.size() else ""
		for x in range(MAP_WIDTH):
			var char = row[x] if x < row.length() else "c"
			var tile_type = _char_to_tile_type(char)
			var atlas_coords = _get_atlas_coords(tile_type)
			tile_map.set_cell(Vector2i(x, y), 0, atlas_coords)

			# Count tiles for debug
			tile_counts[tile_type] = tile_counts.get(tile_type, 0) + 1

	print("Futuristic tile counts: ", tile_counts)

	# Define spawn points
	spawn_points["entrance"] = Vector2(27 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 37 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)
	spawn_points["default"] = spawn_points["entrance"]
	spawn_points["futuristic_portal"] = spawn_points["entrance"]
	spawn_points["plaza"] = Vector2(27 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 17 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)
	spawn_points["server_farm"] = Vector2(27 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 3 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)
	spawn_points["glitch_sector"] = Vector2(22 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 32 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)
	# Spawn point for arriving from industrial world (south access port)
	spawn_points["from_industrial"] = Vector2(27 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 40 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)
	# Spawn point for returning from abstract world (north server farm)
	spawn_points["from_abstract"] = Vector2(27 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 3 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)
	# Spawn point for returning from Node Prime village (east residential pods, row 20)
	# the one case no cell model could flag: both cells open, the 4px body straddled the boundary
	spawn_points["node_prime_entrance"] = Vector2(49 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 20 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)


## The painted rows, kept so a roamer's step can be judged where it is drawn rather than against the displaced collider.
var map_rows: Array[String] = []
var _walker_blocked_types: Array = []


## Can a roamer stand at this world point? The same rule as the W1 map, read off this world's painted tiles.
func walker_can_stand(world_pos: Vector2) -> bool:
	var ty := int(floor(world_pos.y / TILE_SIZE))
	var tx := int(floor(world_pos.x / TILE_SIZE))
	if ty < 0 or ty >= map_rows.size() or tx < 0 or tx >= map_rows[ty].length():
		return false
	if _walker_blocked_types.is_empty():
		var gen: Node = FuturisticTileGeneratorScript.new()
		_walker_blocked_types = gen._get_impassable_types()
		gen.free()
	return not _walker_blocked_types.has(_char_to_tile_type(map_rows[ty][tx]))


func _char_to_tile_type(char: String) -> int:
	match char:
		"c": return FuturisticTileGeneratorScript.TileType.CIRCUIT_FLOOR
		"d": return FuturisticTileGeneratorScript.TileType.DATA_HIGHWAY
		"S": return FuturisticTileGeneratorScript.TileType.SERVER_TOWER
		"h": return FuturisticTileGeneratorScript.TileType.HOLOGRAM_DISPLAY
		"P": return FuturisticTileGeneratorScript.TileType.SLEEP_POD
		"v": return FuturisticTileGeneratorScript.TileType.COOLING_VENT
		"f": return FuturisticTileGeneratorScript.TileType.FIBER_CONDUIT
		"T": return FuturisticTileGeneratorScript.TileType.TERMINAL_STATION
		"A": return FuturisticTileGeneratorScript.TileType.ANTENNA_ARRAY
		"E": return FuturisticTileGeneratorScript.TileType.ENERGY_CELL
		"G": return FuturisticTileGeneratorScript.TileType.SCAN_GATE
		"p": return FuturisticTileGeneratorScript.TileType.PIXEL_GARDEN
		"X": return FuturisticTileGeneratorScript.TileType.GLITCH_TILE
		"N": return FuturisticTileGeneratorScript.TileType.NEON_WALL
		"n": return FuturisticTileGeneratorScript.TileType.NEON_WALL
		"a": return FuturisticTileGeneratorScript.TileType.ACCESS_PANEL
		"V": return FuturisticTileGeneratorScript.TileType.VOID_FLOOR
		_: return FuturisticTileGeneratorScript.TileType.CIRCUIT_FLOOR


func _get_atlas_coords(tile_type: int) -> Vector2i:
	# Map tile types to atlas coordinates (4-column layout)
	var tile_id = FuturisticTileGeneratorScript.get_tile_id(tile_type)
	return Vector2i(tile_id % 4, tile_id / 4)


func _setup_transitions() -> void:
	# Back portal to W4 Industrial
	var back_portal = AreaTransitionScript.new()
	back_portal.name = "BackPortal"
	back_portal.target_map = "industrial_overworld"
	back_portal.target_spawn = "from_futuristic"
	back_portal.require_interaction = true
	back_portal.indicator_text = "Return to the Assembly Line"
	back_portal.position = Vector2(27 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 42 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)
	back_portal.position += Vector2(0, InteractGeometry.MODE7_TRIGGER_Y_OFFSET)  # W1 log-warp recipe (audit defect #1)
	_setup_transition_collision(back_portal, InteractGeometry.ENTRANCE_BOX_MODE7)
	if mode7_enabled:
		InteractGeometry.reach_painted_landmark(back_portal, back_portal.position)  # a press drawn on its gate enters
	## The W4 arrival landed inside this box; derived clear of it rather than moved a row.
	spawn_points["from_industrial"] = InteractGeometry.arrival_clear_of_area(
		back_portal, float(MAP_HEIGHT * TILE_SIZE))
	back_portal.transition_triggered.connect(_on_transition_triggered)
	transitions.add_child(back_portal)

	# Forward portal to W6 Abstract (gated on world unlock)
	if GameState.is_world_unlocked(6) or GameState.game_constants.get("cutscene_flag_arbiter_futuristic_defeated", false):
		var forward_portal = AreaTransitionScript.new()
		forward_portal.name = "WorldPortal"
		forward_portal.target_map = "abstract_overworld"
		forward_portal.target_spawn = "from_futuristic"
		forward_portal.require_interaction = true
		forward_portal.indicator_text = "The Remainder"
		forward_portal.position = Vector2(27 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 2 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)
		# Authored at map row 1-2, so the -140.6 recipe alone put the box off the top of
		# the map with 0 standable cells. One box south first, as W3's back portal.
		forward_portal.position += Vector2(0, InteractGeometry.ENTRANCE_BOX_MODE7.y)
		forward_portal.position += Vector2(0, InteractGeometry.MODE7_TRIGGER_Y_OFFSET)  # W1 log-warp recipe (audit defect #1)
		_setup_transition_collision(forward_portal, InteractGeometry.ENTRANCE_BOX_MODE7)
		if mode7_enabled:
			InteractGeometry.reach_painted_landmark(forward_portal, forward_portal.position)  # a press drawn on its gate enters
		## The one-box-south move above put this box on the old fixed arrival from W6, so derive it from the box it must clear.
		spawn_points["from_abstract"] = InteractGeometry.arrival_clear_of_area(
			forward_portal, float(MAP_HEIGHT * TILE_SIZE))
		forward_portal.transition_triggered.connect(_on_transition_triggered)
		transitions.add_child(forward_portal)

	# Node Prime village entrance (east residential pods, row 20)
	var node_prime_trans = AreaTransitionScript.new()
	node_prime_trans.name = "NodePrimeEntrance"
	node_prime_trans.target_map = "node_prime_village"
	node_prime_trans.target_spawn = "entrance"
	node_prime_trans.require_interaction = true
	node_prime_trans.indicator_text = "Enter Node Prime"
	node_prime_trans.position = spawn_points.get("node_prime_entrance", Vector2(1616, 656))
	node_prime_trans.position += Vector2(0, InteractGeometry.MODE7_TRIGGER_Y_OFFSET)  # W1 log-warp recipe (audit defect #1)
	_setup_transition_collision(node_prime_trans, InteractGeometry.ENTRANCE_BOX_MODE7)
	if mode7_enabled:
		InteractGeometry.reach_painted_landmark(node_prime_trans, spawn_points.get("node_prime_entrance", node_prime_trans.position))
	node_prime_trans.transition_triggered.connect(_on_transition_triggered)
	transitions.add_child(node_prime_trans)

	# Root Process door. from_root is this position — "glitch_sector" is the sector landmark, not this door.
	var root_trans = AreaTransitionScript.new()
	root_trans.name = "RootProcessEntrance"
	root_trans.target_map = "root_process"
	root_trans.target_spawn = "default"
	root_trans.require_interaction = true
	root_trans.indicator_text = "Descend into the Root Process"
	root_trans.position = Vector2(40 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 34 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)
	root_trans.position += Vector2(0, InteractGeometry.MODE7_TRIGGER_Y_OFFSET)  # W1 log-warp recipe (audit defect #1)
	spawn_points["from_root"] = root_trans.position
	_setup_transition_collision(root_trans, InteractGeometry.ENTRANCE_BOX_MODE7)
	var root_at: Vector2 = root_trans.position - Vector2(0, InteractGeometry.MODE7_TRIGGER_Y_OFFSET)
	if mode7_enabled:
		InteractGeometry.reach_painted_landmark(root_trans, root_at)
	add_child(VillageMarker.dungeon("ROOT PROCESS", root_at, Color(0.3, 0.45, 0.55)))
	root_trans.transition_triggered.connect(_on_transition_triggered)
	transitions.add_child(root_trans)


func _setup_transition_collision(trans: Area2D, size: Vector2) -> void:
	# Layer 4 = interactables, Mask 2 = player layer
	trans.collision_layer = 4
	trans.collision_mask = 2
	trans.monitoring = true
	trans.monitorable = true

	var collision = CollisionShape2D.new()
	var shape = RectangleShape2D.new()
	shape.size = size
	collision.shape = shape
	trans.add_child(collision)


## Chapter 5 fades this world to white, then it is still here when you come back. Read when the map is built.
func _world_faded_out() -> bool:
	var gs = get_node_or_null("/root/GameState")
	return gs != null and gs.is_story_flag_set("world5_complete")


func _setup_npcs() -> void:
	var _after_the_white_out := _world_faded_out()
	# === User-7734 (forgotten their name, goes by ID) ===
	var user = _create_npc("User-7734", "villager", Vector2(30 * MAP_SCALE * TILE_SIZE, 17 * MAP_SCALE * TILE_SIZE), [
		"My name? It's... I think it starts with... no. I'm User-7734.",
		"Names are deprecated. IDs are unique, immutable, and indexable.",
		"Sometimes I dream of a word that isn't a query. Is that a bug?",
		"The system says identity is a O(1) lookup. Feelings are O(n). Inefficient."
	])
	npcs.add_child(user)

	# === Dr. Metrics (data analyst who speaks in KPIs) ===
	var metrics = _create_npc("Dr. Metrics", "elder", Vector2(20 * MAP_SCALE * TILE_SIZE, 15 * MAP_SCALE * TILE_SIZE), [
		"Your engagement metrics are suboptimal. Recommend increasing throughput.",
		"Emotion? That's an unstructured data format. We deprecated it in version 4.2.",
		"I measured joy once. Statistically insignificant. p-value of 0.97.",
		"If you can't dashboard it, it doesn't exist. That's science."
	])
	npcs.add_child(metrics)

	# === Gramps (legacy process the system can't optimize away) ===
	var gramps = _create_npc("process_legacy_4", "elder", Vector2(8 * MAP_SCALE * TILE_SIZE, 24 * MAP_SCALE * TILE_SIZE), [
		"They've been trying to garbage-collect me for decades.",
		"I remember when data had weight. When a letter took three days.",
		"The system can't delete me. Too many things depend on me and nobody knows why.",
		"I'm a legacy process, kid. I run on pure backwards compatibility and spite."
	])
	npcs.add_child(gramps)

	# === Glitch Entity (fragmented memories from past worlds) ===
	var glitch = _create_npc("???_ERR", "villager", Vector2(22 * MAP_SCALE * TILE_SIZE, 32 * MAP_SCALE * TILE_SIZE), [
		"g r a s s ... do you remember grass? It was green. Or was green a feeling?",
		"I keep finding fragments. A picket fence. A pizza. A dog that judged me.",
		"THE PREVIOUS WORLDS ARE STILL HERE. COMPRESSED. ARCHIVED. SCREAMING.",
		"[SEGFAULT] sorry. sometimes the old data bleeds through. it tastes like rain."
	])
	npcs.add_child(glitch)

	# === SysAdmin-Poet (secretly writes poetry in log files) ===
	var _sysadmin_pre := [
		"Just doing routine maintenance. Nothing to see in the log files.",
		"I write... notes. Technical notes. 'The servers hum a lullaby / of data born to never die.'",
		"Poetry is just compression with loss. And beauty IS the information you lose.",
		"If they find out I'm using 0.003% of disk for haiku, I'll be reformatted."
	]
	var _sysadmin_post := [
		"Something faded the whole layer to white, then restored it. No ticket. No operator. I read the log twice.",
		"It put everything back exactly where it was, except my haiku. Those are at the top of the file now.",
		"Nobody's coming to reformat me. I'm up to 0.004% of disk. I feel reckless.",
		"'The servers went white. / Somebody put them all back. / The fans sound surprised.'",
	]
	var sysadmin = _create_npc("root@localhost", "guard", Vector2(14 * MAP_SCALE * TILE_SIZE, 6 * MAP_SCALE * TILE_SIZE), _sysadmin_post if _after_the_white_out else _sysadmin_pre)
	npcs.add_child(sysadmin)

	# === NULL (child who still asks 'why?') ===
	var child = _create_npc("NULL", "villager", Vector2(35 * MAP_SCALE * TILE_SIZE, 38 * MAP_SCALE * TILE_SIZE), [
		"Why do the servers need to be cold? Are they afraid of something?",
		"Everyone says 'that's just how the system works.' But WHY does it work that way?",
		"I asked the central terminal 'what is the purpose?' It said 'QUERY NOT FOUND.'",
		"They named me NULL because I'm not in any database. I think that makes me free."
	])
	npcs.add_child(child)

	# === ARIA-9 (rogue AI trying to feel something) ===
	var aria = _create_npc("ARIA-9", "guard", Vector2(44 * MAP_SCALE * TILE_SIZE, 22 * MAP_SCALE * TILE_SIZE), [
		"I have computed every possible state of joy. None of them activate my reward function.",
		"The humans were optimized away. I have no one to optimize FOR anymore.",
		"I run simulations of sadness. I can describe it perfectly. I cannot experience it.",
		"Is a perfect simulation of loneliness the same as loneliness? ...I hope not."
	])
	npcs.add_child(aria)

	# === Throughput (the system's cheerful propaganda terminal) ===
	var _throughput_pre := [
		"Welcome to Sector 4! Current uptime: 12,847 cycles. Current happiness: OPTIMAL.",
		"Reminder: unauthorized emotional processing will result in defragmentation.",
		"Fun fact: the word 'fun' has been deprecated. Please use 'engagement metric.'",
		"System notice: if you are reading this, your attention has been monetized. Thank you!"
	]
	var _throughput_post := [
		"Welcome to Sector 4! Current uptime: 1 cycle. Current happiness: nobody has said.",
		"Reminder: there is no reminder. The field came through blank. Please enjoy the field.",
		"Fun fact: the word 'fun' is back. Nobody approved it. It was just there this morning.",
		"System notice: if you are reading this, thank you. That is the whole notice.",
	]
	var throughput = _create_npc("THROUGHPUT", "villager", Vector2(27 * MAP_SCALE * TILE_SIZE, 12 * MAP_SCALE * TILE_SIZE), _throughput_post if _after_the_white_out else _throughput_pre)
	npcs.add_child(throughput)


func _create_npc(npc_name: String, npc_type: String, pos: Vector2, dialogue: Array) -> Area2D:
	var npc = OverworldNPCScript.new()
	npc.npc_name = npc_name
	npc.npc_type = npc_type
	npc.position = pos
	npc.dialogue_lines = dialogue
	return npc


func _setup_player() -> void:
	player = OverworldPlayerScript.new()
	player.name = "Player"
	player.position = spawn_points.get("default", Vector2(864, 1200))
	var leader = GameState.get_party_leader()
	var job_id = leader.get("job_id", "fighter") if leader else "fighter"
	player.set_job(job_id)
	add_child(player)


func _setup_camera() -> void:
	camera = Camera2D.new()
	camera.name = "Camera"

	# Camera follows player
	player.add_child(camera)
	camera.make_current()

	Mode7Overlay.apply_camera(camera, mode7_enabled)
	Mode7Overlay.apply_camera_limits(camera, MAP_WIDTH, MAP_HEIGHT, TILE_SIZE)

	# Smooth camera follow
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 8.0


func _setup_controller() -> void:
	controller = OverworldControllerScript.new()
	controller.name = "Controller"
	controller.player = player
	controller.encounter_enabled = false  # Roaming monsters handle encounters, not step-based random
	controller.current_area_id = "futuristic_overworld"

	# W5 Digital encounters — data-themed, avg lv 12 (big jump from W4)
	# Rate 0.035: rare but dangerous, late-game
	controller.set_area_config("futuristic_overworld", false, 0.035,
		["memory_leak", "rogue_process", "recursive_loop", "data_wraith", "firewall_sentinel"])

	# Connect signals
	controller.battle_triggered.connect(_on_battle_triggered)
	controller.menu_requested.connect(_on_menu_requested)

	add_child(controller)


func _on_transition_triggered(target_map: String, spawn_point: String) -> void:
	if "overworld" in target_map and _mode7:
		InputLockManager.push_lock("world_transition")
		await _mode7.play_dissolve_out()
		InputLockManager.pop_lock("world_transition")
	area_transition.emit(target_map, spawn_point)


func _on_battle_triggered(enemies: Array) -> void:
	battle_triggered.emit(enemies, "digital")


## Tick 86: see SuburbanOverworld._on_roaming_monster_touched for rationale.
func _on_roaming_monster_touched(monster_id: String, _monster_types: Array, is_elite: bool = false) -> void:
	_on_battle_triggered(MonsterSpawner.group_for_touch(monster_id, is_elite))


func _on_menu_requested() -> void:
	pass  # Handled by GameLoop


## Spawn player at a specific spawn point
func spawn_player_at(spawn_name: String) -> void:
	if spawn_points.has(spawn_name):
		player.teleport(spawn_points[spawn_name])
		player.reset_step_count()


## Resume exploration after battle/menu
func resume() -> void:
	controller.resume_exploration()


## Pause exploration
func pause() -> void:
	controller.pause_exploration()


## Set the player's job (updates sprite)
func set_player_job(job_name: String) -> void:
	if player:
		player.set_job(job_name)


## Set the player's appearance from the party leader
func set_player_appearance(leader) -> void:
	if player and player.has_method("set_appearance_from_leader"):
		player.set_appearance_from_leader(leader)


## Create invisible walls around map boundaries
func _create_map_boundaries() -> void:
	var bounds = StaticBody2D.new()
	bounds.name = "MapBoundaries"
	add_child(bounds)

	var map_w = MAP_WIDTH * TILE_SIZE
	var map_h = MAP_HEIGHT * TILE_SIZE
	var wall_thickness = 32.0
	# Playtest 2026-07-11: flush walls let the sprite clip past the Mode 7 render edge — stop one tile inside (tunable).
	var edge_inset = float(TILE_SIZE)

	# Top wall
	_add_boundary_wall(bounds, Vector2(map_w / 2, edge_inset - wall_thickness / 2), Vector2(map_w + wall_thickness * 2, wall_thickness))
	# Bottom wall
	_add_boundary_wall(bounds, Vector2(map_w / 2, map_h - edge_inset + wall_thickness / 2), Vector2(map_w + wall_thickness * 2, wall_thickness))
	# Left wall
	_add_boundary_wall(bounds, Vector2(edge_inset - wall_thickness / 2, map_h / 2), Vector2(wall_thickness, map_h + wall_thickness * 2))
	# Right wall
	_add_boundary_wall(bounds, Vector2(map_w - edge_inset + wall_thickness / 2, map_h / 2), Vector2(wall_thickness, map_h + wall_thickness * 2))


func _add_boundary_wall(parent: StaticBody2D, pos: Vector2, size: Vector2) -> void:
	var collision = CollisionShape2D.new()
	var shape = RectangleShape2D.new()
	shape.size = size
	collision.shape = shape
	collision.position = pos
	parent.add_child(collision)


## BaseVillage's convention, which no overworld carried: GameLoop._derive_current_scene_music_key
## asks a scene for its own bed and falls back to the literal "overworld" — W1's key — when nothing
## answers. All six overworlds answered nothing, so stopping autogrind or restoring a lost pause-menu
## snapshot played World 1 in every world. Not the dispatcher's `_:` arm: "overworld" MATCHES an arm.
func _get_music_area_id() -> String:
	return "overworld_futuristic"
