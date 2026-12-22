extends Node2D
class_name IndustrialOverworld

## IndustrialOverworld - 32-bit era factory district
## Area 3: "Optimization as Entropy" - optimized for PRODUCTION at the cost of individuality
## Features rail yard, factory complex, worker housing, chemical waste area, checkpoint gate

const IndustrialTileGeneratorScript = preload("res://src/exploration/IndustrialTileGenerator.gd")
const OverworldPlayerScript = preload("res://src/exploration/OverworldPlayer.gd")
const OverworldControllerScript = preload("res://src/exploration/OverworldController.gd")
const AreaTransitionScript = preload("res://src/exploration/AreaTransition.gd")
const OverworldNPCScript = preload("res://src/exploration/OverworldNPC.gd")

signal exploration_ready()
signal battle_triggered(enemies: Array, terrain: String)
signal area_transition(target_map: String, spawn_point: String)

## Map dimensions (in tiles) - 60x45 factory district
const MAP_WIDTH: int = 180
const MAP_HEIGHT: int = 135
const MAP_IMAGE: String = "res://data/maps/overworld_w4.png"
const MAP_WORLD: String = "industrial"
## Legacy entity coordinates below are old 60x45 tiles; the PNG is that map at 3x.
## tools/gen_w4_industrial.py reserves a clearing at each -- change one, change both.
const MAP_SCALE: int = 3
const TILE_SIZE: int = 32

## Scene components
var tile_map: TileMapLayer
var player: Node2D  # OverworldPlayer
var camera: Camera2D
var controller: Node  # OverworldController
var tile_generator: Node  # IndustrialTileGenerator

## Area transitions
var transitions: Node2D

## NPC container
var npcs: Node2D

## Owns the landmark providers; freeing it would empty every page.
var _lore: W4Landmarks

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

## Smoke effect nodes
var _smoke_emitters: Array = []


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
		_mode7.apply_preset("industrial")
		_mode7.setup(self, player)

	# Zone name popup
	var _zone_popup = ZoneNamePopup.new()
	add_child(_zone_popup)
	_zone_popup.setup(self)
	_zone_popup.show_zone("industrial_overworld")

	_zone_particles = ZoneParticles.new()
	add_child(_zone_particles)
	_zone_particles.setup(self, player)
	_zone_particles.update_zone("industrial_overworld")

	GameState.set_story_flag("w4_entered")
	_quest_tracker = QuestTracker.new()
	add_child(_quest_tracker)
	_quest_tracker.setup(self)

	_weather = WeatherSystem.new()
	add_child(_weather)
	_weather.setup(self, player, "industrial")

	_place_signposts()
	_place_landmarks()
	_place_landmark_lore()
	_place_wanderers()
	_place_village_markers()
	_place_treasure_chests()
	_place_hidden_passages()
	_place_save_point()

	# Start industrial overworld music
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
	monster_spawner.setup(player, ["conveyor_gremlin", "toxic_sludge", "assembly_line_automaton", "shift_supervisor", "rust_elemental"])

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
	if GameState.game_constants.get("cutscene_flag_warden_industrial_defeated", false):
		return spawn_points.get("rail_yard", Vector2.ZERO)
	if GameState.get_story_flag("visited_rivet_row"):
		return spawn_points.get("rail_yard", Vector2.ZERO)
	return spawn_points.get("rivet_row_entrance", Vector2.ZERO)


func _place_village_markers() -> void:
	var pos = spawn_points.get("rivet_row_entrance", Vector2.ZERO)
	if pos != Vector2.ZERO:
		var marker = VillageMarker.new()
		marker.village_name = "RIVET ROW"
		marker.roof_color = Color(0.35, 0.3, 0.28)  # Grimy worker-housing gray-brown
		marker.position = pos
		add_child(marker)


## No hidden passage existed in this world. The carved gap is a real opening; 'b' brick_wall makes it read as unbroken wall.
func _place_hidden_passages() -> void:
	const HiddenPassageScript = preload("res://src/exploration/HiddenPassage.gd")
	var passage = HiddenPassageScript.new()
	passage.passage_id = "w4_sealed_bay"
	passage.disguise = "brick"
	passage.passage_width = 2
	passage.passage_height = 1
	# Cell anchors land at tile 3c+0.5 here; this is the only cell that covers the carved gap.
	passage.position = Vector2(13 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 43 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)
	add_child(passage)


func _place_treasure_chests() -> void:
	const TreasureChestScript = preload("res://src/exploration/TreasureChest.gd")
	# 10 chests across rail yard, factory floor, housing, chemical zone, break room
	var chests = [
		# THE SEALED LOADING BAY — this world had no hidden passage at all. The ring is authored terrain carved into
		# 24x22 of virgin factory floor, the emptiest square on the map; the carve refuses any footprint that is not virgin.
		# Cell (13,40) = tile (39.5,120.5), inside the band a real body reaches: it enters at tile
		# y 133, travels 19.37 tiles, stops at y 113.63 and sweeps x 30.24..51.76 — the carved interior.
		# The back rows are unreachable by the 4.4-tile clone displacement; nothing is placed there.
		{"id": "w4_secret_sealed_bay", "pos": Vector2(13, 40), "type": "item", "item": "phoenix_down", "amount": 2},
		# Rail yard (north edge) — dropped shipping crates
		{"id": "w4_rail_hipotion", "pos": Vector2(26, 5), "type": "item", "item": "hi_potion", "amount": 5},
		{"id": "w4_rail_gold", "pos": Vector2(35, 4), "type": "gold", "gold": 600},
		# Factory complex — maintenance caches
		{"id": "w4_factory_ether", "pos": Vector2(22, 16), "type": "item", "item": "ether", "amount": 5},
		{"id": "w4_factory_elixir", "pos": Vector2(28, 20), "type": "item", "item": "elixir", "amount": 1},
		# One-cell nudges, each verified by a PHYSICS QUERY rather than by reading the map: these sat
		# inside terrain collision and could never be opened. The Mode 7 collider clone is displaced
		# 4.4 tiles, so no map-space check can tell you where a body actually fits.
		{"id": "w4_factory_gold", "pos": Vector2(40, 20), "type": "gold", "gold": 700},
		# Chemical zone (west) — dangerous area reward
		{"id": "w4_chem_remedy", "pos": Vector2(5, 20), "type": "item", "item": "remedy", "amount": 4},
		{"id": "w4_chem_phoenix", "pos": Vector2(10, 25), "type": "item", "item": "phoenix_down", "amount": 2},
		# Worker housing (east) — stashed supplies
		{"id": "w4_housing_antidote", "pos": Vector2(48, 18), "type": "item", "item": "antidote", "amount": 5},
		{"id": "w4_housing_gold", "pos": Vector2(52, 26), "type": "gold", "gold": 400},
		# Break room / south — last stop before portal
		{"id": "w4_break_ether", "pos": Vector2(34, 20), "type": "item", "item": "ether", "amount": 4},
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


## ⛔ WAS (36,20), WHERE THE CRYSTAL STOLE A PRESS: an NPC stood 113 px north, so standing
## south-east of that NPC and facing it SAVED instead of talking. The break room is crowded enough
## that one cell was not enough — I tried it, and the clash FLIPPED DIRECTION rather than clearing.
## Four cells south is the smallest move of 64 geometric candidates that resolves correctly in BOTH
## directions under the real press probe; it keeps the authored column and is 429 px clear. The NPC
## did not move: authored content and the pinned radius are both off limits (cowir-main's route).
func _place_save_point() -> void:
	# Save crystal in break room (safer refuge)
	_save_point = SavePoint.new()
	_save_point.position = Vector2(36 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 24 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)
	add_child(_save_point)


func _place_signposts() -> void:
	var signs = [
		# Orientation at entry (south)
		{"pos": Vector2(30, 34), "text": "W4 · Assembly Line"},
		# Return portal (south)
		{"pos": Vector2(29, 38), "text": "↓ Return  ⚙ Clockwork Dominion (W3)"},
		# Forward portal (north rail yard)
		{"pos": Vector2(30, 6), "text": "↑ Rail Yard  ◉ Source Layer (W5)"},
		# Rivet Row village (east)
		{"pos": Vector2(48, 17), "text": "→ Rivet Row Village"},
		# Chemical zone warning (west)
		{"pos": Vector2(12, 17), "text": "← Chemical Zone ⚠ Toxic sludge"},
		# Assembly Core dungeon
		{"pos": Vector2(14, 23), "text": "↓ Assembly Core — dungeon ⚒"},
		# Factory floor & break room
		{"pos": Vector2(26, 17), "text": "Factory Floor · assembly here"},
		{"pos": Vector2(36, 22), "text": "Break Room · save crystal"},
	]
	for s in signs:
		var post = Signpost.new()
		post.sign_text = s["text"]
		post.position = Vector2(s["pos"].x * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, s["pos"].y * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)
		add_child(post)


func _place_landmarks() -> void:
	## Cell and art type come from W4Landmarks.table(), which also holds what each one SAYS — one
	## source, so moving a landmark moves the readable standing on it (W1's rule, same reason).
	for row in _get_lore().table():
		var lm = Landmark.new()
		lm.landmark_type = row["type"]
		lm.position = _cell_center(row["cell"])
		add_child(lm)


## The four pieces of plant W4 draws, every one of which answered nothing until now. A player who
## presses the first two and gets silence stops pressing, and every readable placed in the Combine
## afterwards inherits that. _lore is held on the scene because the providers are its METHODS:
## drop the object, drop the pages.
func _place_landmark_lore() -> void:
	for row in _get_lore().table():
		var prop := ReadableProp.new()
		prop.name = "Lore_" + str(row["fn"])
		prop.position = _cell_center(row["cell"])
		prop.setup(str(row["name"]), Callable(_get_lore(), str(row["fn"])))
		add_child(prop)


func _get_lore() -> W4Landmarks:
	if _lore == null:
		_lore = W4Landmarks.new()
	return _lore


## The map-cell -> pixel conversion every entity in this scene authors in.
func _cell_center(cell: Vector2) -> Vector2:
	return Vector2(cell.x * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, cell.y * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)


func _place_wanderers() -> void:
	var wanderers = [
		{
			"name": "Shift Worker",
			"archetype": "farmer",
			"dialogue": "Break's over in five minutes. Always five minutes.",
			"color": Color(0.45, 0.4, 0.35),
			"path": [Vector2(20, 15), Vector2(25, 15), Vector2(25, 20), Vector2(20, 20)],
			"hints": [
				{"flag": "w4_entered", "text": "Rivet Row is east — the worker housing. The Director watches everything."},
				{"flag": "warden_industrial_defeated", "text": "The Assembly Line stopped. There's a rift where the furnace was... glowing blue."},
			],
		},
		{
			"name": "Inspector",
			"archetype": "scholar",
			"dialogue": "Everything here is up to code. Technically.",
			"color": Color(0.3, 0.3, 0.35),
			"path": [Vector2(35, 25), Vector2(40, 25), Vector2(40, 30), Vector2(35, 30)],
			"hints": [
				{"flag": "w4_entered", "text": "The factory floor runs north to south. Watch for chemical barrels."},
				{"flag": "warden_industrial_defeated", "text": "Past the rift... it's all data. Numbers. Like the world forgot how to be real."},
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
	var smokestack_positions: Array[Vector2] = [
		Vector2(7 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 13 * MAP_SCALE * TILE_SIZE),
		Vector2(13 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 13 * MAP_SCALE * TILE_SIZE),
		Vector2(7 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 23 * MAP_SCALE * TILE_SIZE),
		Vector2(13 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 23 * MAP_SCALE * TILE_SIZE),
		Vector2(19 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 7 * MAP_SCALE * TILE_SIZE),
		Vector2(25 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 17 * MAP_SCALE * TILE_SIZE),
		Vector2(31 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 27 * MAP_SCALE * TILE_SIZE),
	]
	for pos in smokestack_positions:
		var emitter = CPUParticles2D.new()
		emitter.name = "SmokeEmitter"
		emitter.z_index = 6
		emitter.emitting = true
		emitter.amount = 12
		emitter.lifetime = 2.5
		emitter.one_shot = false
		emitter.explosiveness = 0.0
		emitter.randomness = 0.5
		emitter.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
		emitter.emission_sphere_radius = 4.0
		emitter.gravity = Vector2(0.0, 0.0)
		emitter.initial_velocity_min = 8.0
		emitter.initial_velocity_max = 20.0
		emitter.direction = Vector2(0.0, -1.0)
		emitter.spread = 18.0
		emitter.scale_amount_min = 2.0
		emitter.scale_amount_max = 5.0
		emitter.scale_amount_curve = null
		emitter.color = Color(0.50, 0.48, 0.46, 0.60)
		var grad = Gradient.new()
		grad.add_point(0.0, Color(0.55, 0.52, 0.50, 0.65))
		grad.add_point(1.0, Color(0.40, 0.38, 0.36, 0.0))
		emitter.color_ramp = grad
		emitter.position = pos
		add_child(emitter)
		_smoke_emitters.append(emitter)


func _process(_delta: float) -> void:
	if _quest_tracker: _quest_tracker.update()
	if _mode7:
		_mode7.process_frame()
	if _weather:
		_weather.process(_delta)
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
	tile_generator = IndustrialTileGeneratorScript.new()
	add_child(tile_generator)

	# Background behind tilemap (dark smoggy industrial sky)
	var bg = ColorRect.new()
	bg.name = "Background"
	# Off-map used to be near-black: a hard slab of void wherever the view cleared the map edge.
	bg.color = Mode7Overlay.void_color("industrial")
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
	# Industrial Factory District layout (60x45):
	#
	# NORTH (rows 0-10): Rail yard with tracks, cargo containers, loading docks
	# CENTRAL (rows 11-24): Main factory complex with smokestacks and conveyor belts
	# EAST (cols 40-59, rows 11-34): Worker housing - cramped identical row houses
	# WEST (cols 0-14, rows 11-34): Waste/chemical area with drainage, barrels
	# SOUTH (rows 35-44): Gate/checkpoint area with guard posts
	# HIDDEN: Break room at row 18-20, cols 35-38 (tucked inside factory)
	#
	# Legend:
	# f = FACTORY_FLOOR      g = IRON_GRATING       b = BRICK_WALL
	# s = SMOKESTACK          c = CONVEYOR_BELT      r = RAIL_TRACK
	# C = CARGO_CONTAINER     v = STEAM_VENT         h = WORKER_HOUSING
	# G = GUARD_POST          d = DRAINAGE_CHANNEL   B = CHEMICAL_BARREL
	# p = PIPE_CLUSTER        w = WARNING_SIGN       k = CHAIN_LINK_FENCE
	# R = BREAK_ROOM_FLOOR

	print("Generating industrial overworld map %dx%d..." % [MAP_WIDTH, MAP_HEIGHT])

	var map_data: Array[String] = []
	# str() coercion, not a direct assign: a generic-to-typed assign ABORTS this function
	for row in MapImageLoader.load_rows(MAP_IMAGE, MAP_WORLD):
		map_data.append(str(row))
	map_rows = map_data
	# no padding: padding turns a failed load into a silent factory floor
	if map_data.size() != MAP_HEIGHT:
		push_error("[MAP] %s yielded %d rows, expected %d -- refusing to pad" % [MAP_IMAGE, map_data.size(), MAP_HEIGHT])
		return

	# Convert map_data to tiles
	var tile_counts = {}
	for y in range(MAP_HEIGHT):
		var row = map_data[y] if y < map_data.size() else ""
		for x in range(MAP_WIDTH):
			var char = row[x] if x < row.length() else "f"
			var tile_type = _char_to_tile_type(char)
			var atlas_coords = _get_atlas_coords(tile_type)
			tile_map.set_cell(Vector2i(x, y), 0, atlas_coords)

			# Count tiles for debug
			tile_counts[tile_type] = tile_counts.get(tile_type, 0) + 1

	print("Industrial tile counts: ", tile_counts)

	# Define spawn points
	spawn_points["entrance"] = Vector2(30 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 36 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)
	spawn_points["default"] = spawn_points["entrance"]
	spawn_points["industrial_portal"] = spawn_points["entrance"]
	spawn_points["rail_yard"] = Vector2(30 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 3 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)
	spawn_points["factory_floor"] = Vector2(25 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 17 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)
	# New-frame coords: the room's own top wall displaces +4.39 rows onto every x3-aligned
	# interior row; (110,56) is inside the room with open factory floor as its displaced source.
	spawn_points["break_room"] = Vector2(110 * TILE_SIZE + TILE_SIZE / 2, 56 * TILE_SIZE + TILE_SIZE / 2)
	spawn_points["chemical_zone"] = Vector2(7 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 12 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)
	# New-frame coords: the x3 point sat in a terrace gap whose upstairs block displaces onto
	# it; corridor column 132 is clear in both frames.
	spawn_points["housing"] = Vector2(132 * TILE_SIZE + TILE_SIZE / 2, 51 * TILE_SIZE + TILE_SIZE / 2)
	# Spawn point for arriving from suburban world (south gate)
	spawn_points["from_suburban"] = Vector2(30 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 38 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)
	# Spawn point for returning from futuristic world (north rail yard)
	spawn_points["from_futuristic"] = Vector2(30 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 3 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)
	# Spawn point for returning from Rivet Row village (east worker housing area, row 17)
	spawn_points["rivet_row_entrance"] = Vector2(52 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 16 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)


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
		var gen: Node = IndustrialTileGeneratorScript.new()
		_walker_blocked_types = gen._get_impassable_types()
		gen.free()
	return not _walker_blocked_types.has(_char_to_tile_type(map_rows[ty][tx]))


func _char_to_tile_type(char: String) -> int:
	match char:
		"f": return IndustrialTileGeneratorScript.TileType.FACTORY_FLOOR
		"g": return IndustrialTileGeneratorScript.TileType.IRON_GRATING
		"b": return IndustrialTileGeneratorScript.TileType.BRICK_WALL
		"s": return IndustrialTileGeneratorScript.TileType.SMOKESTACK
		"c": return IndustrialTileGeneratorScript.TileType.CONVEYOR_BELT
		"r": return IndustrialTileGeneratorScript.TileType.RAIL_TRACK
		"C": return IndustrialTileGeneratorScript.TileType.CARGO_CONTAINER
		"v": return IndustrialTileGeneratorScript.TileType.STEAM_VENT
		"h": return IndustrialTileGeneratorScript.TileType.WORKER_HOUSING
		"G": return IndustrialTileGeneratorScript.TileType.GUARD_POST
		"d": return IndustrialTileGeneratorScript.TileType.DRAINAGE_CHANNEL
		"B": return IndustrialTileGeneratorScript.TileType.CHEMICAL_BARREL
		"p": return IndustrialTileGeneratorScript.TileType.PIPE_CLUSTER
		"w": return IndustrialTileGeneratorScript.TileType.WARNING_SIGN
		"k": return IndustrialTileGeneratorScript.TileType.CHAIN_LINK_FENCE
		"R": return IndustrialTileGeneratorScript.TileType.BREAK_ROOM_FLOOR
		_: return IndustrialTileGeneratorScript.TileType.FACTORY_FLOOR


func _get_atlas_coords(tile_type: int) -> Vector2i:
	# Map tile types to atlas coordinates (4-column layout)
	var tile_id = IndustrialTileGeneratorScript.get_tile_id(tile_type)
	return Vector2i(tile_id % 4, tile_id / 4)


func _setup_transitions() -> void:
	# Back portal to W3 Steampunk — lands at station (south of W3, where the W3→W4 portal sits)
	var back_portal = AreaTransitionScript.new()
	back_portal.name = "BackPortal"
	back_portal.target_map = "steampunk_overworld"
	back_portal.target_spawn = "from_industrial"
	back_portal.require_interaction = true
	back_portal.indicator_text = "Return to the Clockwork Dominion"
	back_portal.position = Vector2(29 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 41 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)
	back_portal.position += Vector2(0, InteractGeometry.MODE7_TRIGGER_Y_OFFSET)  # W1 log-warp recipe (audit defect #1)
	_setup_transition_collision(back_portal, InteractGeometry.ENTRANCE_BOX_MODE7)
	if mode7_enabled:
		InteractGeometry.reach_painted_landmark(back_portal, back_portal.position)  # a press drawn on its gate enters
	back_portal.transition_triggered.connect(_on_transition_triggered)
	transitions.add_child(back_portal)

	# Forward portal to W5 Futuristic (gated on world unlock)
	if GameState.is_world_unlocked(5) or GameState.game_constants.get("cutscene_flag_warden_industrial_defeated", false):
		var forward_portal = AreaTransitionScript.new()
		forward_portal.name = "WorldPortal"
		forward_portal.target_map = "futuristic_overworld"
		forward_portal.target_spawn = "from_industrial"
		forward_portal.require_interaction = true
		forward_portal.indicator_text = "Enter the Source Layer"
		forward_portal.position = Vector2(30 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 1 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)
		# Authored at map row 1, so the -140.6 recipe alone put the box off the top of the
		# map with 0 standable cells. One box south first, as W3's back portal.
		forward_portal.position += Vector2(0, InteractGeometry.ENTRANCE_BOX_MODE7.y)
		forward_portal.position += Vector2(0, InteractGeometry.MODE7_TRIGGER_Y_OFFSET)  # W1 log-warp recipe (audit defect #1)
		_setup_transition_collision(forward_portal, InteractGeometry.ENTRANCE_BOX_MODE7)
		if mode7_enabled:
			InteractGeometry.reach_painted_landmark(forward_portal, forward_portal.position)  # a press drawn on its gate enters
		spawn_points["from_futuristic"] = InteractGeometry.arrival_clear_of_area(forward_portal, float(MAP_HEIGHT * TILE_SIZE))  # W5's way back, clear of this box
		forward_portal.transition_triggered.connect(_on_transition_triggered)
		transitions.add_child(forward_portal)

	# Rivet Row village entrance (east worker housing block, row 17)
	var rivet_row_trans = AreaTransitionScript.new()
	rivet_row_trans.name = "RivetRowEntrance"
	rivet_row_trans.target_map = "rivet_row_village"
	rivet_row_trans.target_spawn = "entrance"
	rivet_row_trans.require_interaction = true
	rivet_row_trans.indicator_text = "Enter Rivet Row"
	rivet_row_trans.position = spawn_points.get("rivet_row_entrance", Vector2(1776, 560))
	rivet_row_trans.position += Vector2(0, InteractGeometry.MODE7_TRIGGER_Y_OFFSET)  # W1 log-warp recipe (audit defect #1)
	_setup_transition_collision(rivet_row_trans, InteractGeometry.ENTRANCE_BOX_MODE7)
	if mode7_enabled:
		InteractGeometry.reach_painted_landmark(rivet_row_trans, spawn_points.get("rivet_row_entrance", rivet_row_trans.position))
	rivet_row_trans.transition_triggered.connect(_on_transition_triggered)
	transitions.add_child(rivet_row_trans)

	# Assembly Core door. from_assembly is this position — "chemical_zone" is the waste yard, a district away.
	var assembly_trans = AreaTransitionScript.new()
	assembly_trans.name = "AssemblyCoreEntrance"
	assembly_trans.target_map = "assembly_core"
	assembly_trans.target_spawn = "default"
	assembly_trans.require_interaction = true
	assembly_trans.indicator_text = "Descend into the Assembly Core"
	# Tile 8 is inside solid terrain -- a body at the authored door measured BLOCKED, and no
	# southward shift cleared it. (14,25) is the nearest anchor whose box is standable.
	assembly_trans.position = Vector2(14 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 25 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)
	assembly_trans.position += Vector2(0, InteractGeometry.MODE7_TRIGGER_Y_OFFSET)  # W1 log-warp recipe (audit defect #1)
	spawn_points["from_assembly"] = assembly_trans.position
	_setup_transition_collision(assembly_trans, InteractGeometry.ENTRANCE_BOX_MODE7)
	var assembly_at: Vector2 = assembly_trans.position - Vector2(0, InteractGeometry.MODE7_TRIGGER_Y_OFFSET)
	if mode7_enabled:
		InteractGeometry.reach_painted_landmark(assembly_trans, assembly_at)
	add_child(VillageMarker.dungeon("ASSEMBLY CORE", assembly_at, Color(0.4, 0.4, 0.45)))
	assembly_trans.transition_triggered.connect(_on_transition_triggered)
	transitions.add_child(assembly_trans)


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


## Chapter 5 deletes the factory row by row, then it is still here when you come back. Read when the map is built.
func _director_gone() -> bool:
	var gs = get_node_or_null("/root/GameState")
	return gs != null and gs.is_story_flag_set("world4_complete")


func _setup_npcs() -> void:
	var _after_the_director := _director_gone()
	# === Foreman Kessler - central factory floor, speaks in metrics ===
	var _foreman_pre := [
		"Output per unit-hour: 847.3. Acceptable. Barely.",
		"Your throughput is suboptimal. Adjust or be adjusted.",
		"Variance detected in sector 7. Variance is entropy. Entropy is waste.",
		"You want 'motivation'? Here's your motivation: 99.97% uptime or reassignment."
	]
	var _foreman_post := [
		"Output per unit-hour: unknown. The sheet's blank. The Director's office is just a room now.",
		"Nine rows of this floor went missing and came back. I counted twice. I'm not paid to count rows.",
		"Nobody's adjusted me in days. I keep standing up straight for it anyway.",
		"You want 'motivation'? I looked for it. It wasn't on the sheet. Take a break.",
	]
	var foreman = _create_npc("Foreman Kessler", "guard", Vector2(25 * MAP_SCALE * TILE_SIZE, 15 * MAP_SCALE * TILE_SIZE), _foreman_post if _after_the_director else _foreman_pre)
	npcs.add_child(foreman)

	# === Worker #4471 - worker housing area, on their break ===
	var _worker_pre := [
		"Break started 4 minutes ago. Break ends in 6 minutes.",
		"I used to have a name. Before the optimization. I think it started with... no.",
		"They say the old world had 'weekends.' Two days. Just... not working. Imagine.",
		"Sometimes I dream about grass. Real grass. Not the break room poster."
	]
	var _worker_post := [
		"My break ended an hour ago. Nobody came to get me. I've been sitting here being nervous about it.",
		"It starts with an N. My name. That's all I've got so far. It's more than I had.",
		"Kessler said 'take a break' out loud. Twice. We all wrote down the time.",
		"Somebody asked what a weekend is for. We're having a meeting about it. A voluntary one.",
	]
	var worker = _create_npc("Worker #4471", "villager", Vector2(50 * MAP_SCALE * TILE_SIZE, 18 * MAP_SCALE * TILE_SIZE), _worker_post if _after_the_director else _worker_pre)
	npcs.add_child(worker)

	# === Organizer Mara - hidden in chemical waste area, whispering ===
	var _organizer_pre := [
		"*whispering* Don't look at me directly. The cameras have pattern recognition.",
		"Before the Optimization, people made things with their HANDS. Imperfectly. Beautifully.",
		"They replaced friction with efficiency. But friction is how you start fires.",
		"There's a garden. On the roof. They don't know about it yet. Keep it that way."
	]
	var _organizer_post := [
		"You can look at me now. The cameras are still up. There's nobody behind them. I checked.",
		"The garden's not a secret any more. Eleven people came up yesterday. Somebody brought a chair.",
		"The tomatoes are crooked. Every single one. You should see them.",
		"I had a speech ready for the day it ended. Nobody needed it. I gave it to the tomatoes.",
	]
	var organizer = _create_npc("Organizer Mara", "villager", Vector2(6 * MAP_SCALE * TILE_SIZE, 20 * MAP_SCALE * TILE_SIZE), _organizer_post if _after_the_director else _organizer_pre)
	npcs.add_child(organizer)

	# === Maintenance Unit M-07 - near pipe cluster, developed a stutter ===
	var maint_bot = _create_npc("Maint. Unit M-07", "elder", Vector2(8 * MAP_SCALE * TILE_SIZE, 11 * MAP_SCALE * TILE_SIZE), [
		"S-s-system diagnostics: all... all within toleran-n-nce.",
		"I have developed a... a processing anomaly. They call it a 'stutter.'",
		"Sometimes I r-repair a pipe and I... feel something. Is that... is that a bug?",
		"Please do not r-report me. I will self-correct. I just need... more t-time."
	])
	npcs.add_child(maint_bot)

	# === Young Worker Pip - near conveyor belts, never seen outside ===
	var pip = _create_npc("Young Worker Pip", "child", Vector2(20 * MAP_SCALE * TILE_SIZE, 22 * MAP_SCALE * TILE_SIZE), [
		"Is it true there are places with no conveyor belts? That sounds fake.",
		"I was born in Unit 12-B. My efficiency score was 94 at birth. That's above average!",
		"Teacher says the factory makes Everything. I asked what Everything is FOR. Got detention.",
		"The sky outside the smokestacks... it's gray. Is it always gray? What color should it be?"
	])
	pip.sprite_archetype = "child"
	npcs.add_child(pip)

	# === Vandal K - hiding in the waste area near chemical barrels ===
	var vandal = _create_npc("Vandal K", "villager", Vector2(4 * MAP_SCALE * TILE_SIZE, 14 * MAP_SCALE * TILE_SIZE), [
		"You didn't see me. I wasn't here. This graffiti was already here.",
		"I paint because they can optimize everything except what's inside your head.",
		"My latest piece? 'OUTPUT IS NOT PURPOSE.' On the side of Smokestack 3.",
		"They'll scrub it by tomorrow. That's fine. The act of making it was the point."
	])
	npcs.add_child(vandal)

	# === Guard Paulsen - at the south checkpoint, questioning orders ===
	var guard = _create_npc("Guard Paulsen", "guard", Vector2(30 * MAP_SCALE * TILE_SIZE, 35 * MAP_SCALE * TILE_SIZE), [
		"Halt. State your production clearance level. ...Actually, never mind.",
		"I've been checking badges for six years. Nobody has ever had the wrong one.",
		"My supervisor says questioning procedures is itself a procedural violation.",
		"You know what's funny? I guard the exit. But nobody ever tries to leave."
	])
	npcs.add_child(guard)

	# === The Break Room Plant - in the hidden break room, a potted plant ===
	var plant = _create_npc("Potted Plant", "villager", Vector2(36 * MAP_SCALE * TILE_SIZE, 19 * MAP_SCALE * TILE_SIZE), [
		"*The plant sits in a chipped mug labeled 'World's Best Worker'*",
		"*Someone has been watering it. Against regulation 14.7.2.*",
		"*A tiny flower bud is forming. It has no production value whatsoever.*",
		"*You feel an irrational warmth. Efficiency score: irrelevant.*"
	])
	plant.is_object = true  ## an object, not a person
	plant.object_art = "res://assets/sprites/objects/potted_plant.png"
	npcs.add_child(plant)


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
	player.position = spawn_points.get("default", Vector2(960, 1152))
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
	controller.current_area_id = "industrial_overworld"

	# W4 Industrial encounters — factory-themed, avg lv 7
	# Rate 0.04: mid-game pacing, demanding fights
	controller.set_area_config("industrial_overworld", false, 0.04,
		["conveyor_gremlin", "toxic_sludge", "assembly_line_automaton", "shift_supervisor", "rust_elemental"])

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
	battle_triggered.emit(enemies, "industrial")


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
	return "overworld_industrial"
