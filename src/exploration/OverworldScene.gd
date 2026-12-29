extends Node2D
class_name OverworldScene

## OverworldScene - Main overworld exploration scene
## 100x70 tile world with 6 terrain biomes, villages, caves, and regional encounters

const TileGeneratorScript = preload("res://src/exploration/TileGenerator.gd")
const OverworldPlayerScript = preload("res://src/exploration/OverworldPlayer.gd")
const OverworldControllerScript = preload("res://src/exploration/OverworldController.gd")
const AreaTransitionScript = preload("res://src/exploration/AreaTransition.gd")
const MonsterSpawnerScript = preload("res://src/exploration/MonsterSpawner.gd")
const MapImageLoaderScript = preload("res://src/exploration/MapImageLoader.gd")

## The map is a 1px-per-tile PNG, not an ASCII literal -- see MapImageLoader for why.
const MAP_IMAGE: String = "res://data/maps/overworld_w1.png"
## Which palette decodes MAP_IMAGE. Required: the same character means different things per world
const MAP_WORLD: String = "medieval"
## The 2026-08-22 resize (14f6722d) doubled the MAP and updated exactly five values;
## every literal content coordinate below it (chests, patrols, signs, landmarks, hidden
## passages, Madame Orrery) stayed in the old 100x70 frame. Legacy tile coords scale by this
## at their tile->pixel conversion. Sites reading spawn_points or the PNG scan are already right.
##
## ⛔ THIS USED TO CITE "the H markers sitting at exactly 2x the passage literals" AS THE PROOF,
## AND THAT EVIDENCE IS FALSE. Measured 2026-10-13 by decoding the PNG against map_palette.json:
## the two `H` cells are (12,4) and (162,100); 2x the passage literals would be (34,134) and
## (10,12). Neither matches, at 1x or 2x. The H cells are legacy or serve something else, and a
## HiddenPassage needs no PNG marker at all -- it is a sprite over terrain that is already walkable.
##
## ✅ THE x2 FRAME ITSELF IS CORRECT; what evidences it is that the literals x2 land on terrain
## that matches what each passage CLAIMS to be, which a wrong frame could not produce:
##     w1_frozen_alcove  (5,6)  x2 -> (10,12)   ICE, 8 cells west of Frosthold's gate at (18,12)
##     w1_sunken_ring   (17,67) x2 -> (34,134)  SAND, in the only gap (cols 33-34) through a
##                                              mountain ridge that is solid either side
## `test_the_resize_frame_still_lands_on_its_terrain` pins exactly that, so the frame is checkable
## rather than asserted -- a resize that breaks it reds instead of needing this paragraph believed.
const MAP_SCALE: int = 2

signal exploration_ready()
signal battle_triggered(enemies: Array, terrain: String)
signal area_transition(target_map: String, spawn_point: String)

## Map dimensions (in tiles)
const MAP_WIDTH: int = 200
const MAP_HEIGHT: int = 140

## The painted character grid, kept so encounter zones can read the authored biome
var map_rows: Array[String] = []
const TILE_SIZE: int = 32

## Scene components
var tile_map: TileMapLayer
var player: Node2D  # OverworldPlayer
var camera: Camera2D
var controller: Node  # OverworldController
var tile_generator: Node  # TileGenerator

## Area transitions
var transitions: Node2D

## Roaming monster spawner
var monster_spawner: Node  # MonsterSpawner

## Spawn points
var spawn_points: Dictionary = {}

## Current encounter zone
var _current_zone: String = "central"
var _last_tile_pos: Vector2i = Vector2i(-1, -1)

## Mode 7 perspective
var mode7_enabled: bool = true
var _mode7: Mode7Overlay
var _zone_popup: ZoneNamePopup
var _danger_zone: DangerZone
var _minimap: OverworldMinimap
var _zone_particles: ZoneParticles
var _save_point: SavePoint
var _quest_tracker: QuestTracker
var _weather: WeatherSystem
var _border_indicator: MapBorderIndicator
var _objective_arrow: ObjectiveArrow
var _threat_meter: ThreatMeter
var _lore: W1Landmarks  # owns the landmark providers; freeing it would empty every page


func _ready() -> void:
	_setup_scene()
	_generate_map()
	# msg 2830: terrain colliders shifted to match the warped render.
	Mode7Overlay.apply_terrain_collision_alignment(tile_map, mode7_enabled)
	## After the collider copy is made: the land past the edge is only to look at.
	if mode7_enabled:
		_paint_past_the_edge()
	_setup_transitions()
	_setup_player()
	_setup_camera()
	_setup_controller()
	_setup_monster_spawner()
	_establish_zone_ambient()

	if mode7_enabled:
		_mode7 = Mode7Overlay.new()
		add_child(_mode7)
		_mode7.apply_preset("medieval")
		_mode7.setup(self, player)

	_zone_popup = ZoneNamePopup.new()
	add_child(_zone_popup)
	_zone_popup.setup(self)

	# Danger zone warnings near boss caves
	var danger_pts: Array[Vector2] = []
	var danger_flags: Array[String] = []
	for key in DANGER_CAVE_BOSS_FLAGS:
		if spawn_points.has(key):
			danger_pts.append(spawn_points[key])
			danger_flags.append(DANGER_CAVE_BOSS_FLAGS[key])
	if not danger_pts.is_empty():
		_danger_zone = DangerZone.new()
		add_child(_danger_zone)
		_danger_zone.setup(self, player, danger_pts, danger_flags)

	# Minimap with transition dots
	_minimap = OverworldMinimap.new()
	add_child(_minimap)
	_minimap.setup(self, player, MAP_WIDTH, MAP_HEIGHT, TILE_SIZE, spawn_points)
	_minimap.set_objective(_get_objective_position())

	# Zone ambient particles (leaves, snow, dust, etc.)
	_zone_particles = ZoneParticles.new()
	add_child(_zone_particles)
	_zone_particles.setup(self, player)

	# Quest objective tracker
	_quest_tracker = QuestTracker.new()
	add_child(_quest_tracker)
	_quest_tracker.setup(self)

	# Threat meter (monster proximity)
	_threat_meter = ThreatMeter.new()
	add_child(_threat_meter)
	_threat_meter.setup(self, player, monster_spawner)

	# Weather effects (rain, fog, etc.)
	_weather = WeatherSystem.new()
	add_child(_weather)
	_weather.setup(self, player, "medieval")

	# Map edge indicators
	_border_indicator = MapBorderIndicator.new()
	add_child(_border_indicator)
	_border_indicator.setup(self, player, MAP_WIDTH, MAP_HEIGHT, TILE_SIZE)

	# Objective arrow (screen-edge directional indicator)
	_objective_arrow = ObjectiveArrow.new()
	add_child(_objective_arrow)
	_objective_arrow.setup(self, player)
	_objective_arrow.set_target(_get_objective_position())

	# Signposts at key intersections for navigation
	_place_signposts()

	# Visual landmarks between towns
	_place_landmarks()

	# Readable props anchored on those landmarks
	_place_readables()

	# Village markers (visible building clusters at entrances)
	_place_village_markers()

	# Wandering NPCs on paths between towns
	_place_wanderers()

	# Treasure chests with loot
	_place_treasure_chests()

	# Save crystal at the central crossroads — the one thing W2-W6 had and W1 did not
	_place_save_point()

	# Ambient details (chimney smoke, campfire glow)
	_place_ambient_effects()

	# Runtime lookup keeps this file preload-safe for tests.
	var sm = get_tree().root.get_node_or_null("SoundManager") if is_inside_tree() else null
	if sm:
		sm.play_area_music(_get_music_area_id())

	# Opening hints. The save stamp is the authority, so a New Game in this same session sees them again.
	TutorialHints.show(self, "movement")
	TutorialHints.show(self, "quest_log")

	exploration_ready.emit()


func _process(_delta: float) -> void:
	if player:
		_update_encounter_zone(player.position)
		if _minimap:
			_minimap.update(player.position)
		if _objective_arrow:
			_objective_arrow.update(player.position)
		if _zone_particles:
			_zone_particles.update_position(player.position)
		if _border_indicator:
			_border_indicator.update(player.position)
		if _threat_meter:
			_threat_meter.update(player.position)
	if _danger_zone:
		_danger_zone.process(_delta)
	if _quest_tracker:
		_quest_tracker.update()
	if _mode7:
		_mode7.process_frame()
	if _weather:
		_weather.process(_delta)


func _exit_tree() -> void:
	if _mode7:
		_mode7.cleanup()
	## Stop the outdoor loop so it does not leak into the next scene, the way BaseVillage and
	## BaseInterior already do. Dungeons never touch the ambient layer, so rain followed the player
	## underground and played for the whole cave.
	if SoundManager and SoundManager.has_method("stop_ambient"):
		SoundManager.stop_ambient()


func _setup_scene() -> void:
	tile_generator = TileGeneratorScript.new()
	add_child(tile_generator)

	# Background behind tilemap (covers beyond map edges)
	var bg = ColorRect.new()
	bg.name = "Background"
	# Off-map used to be near-black: a hard slab of void wherever the view cleared the map edge.
	bg.color = Mode7Overlay.void_color("medieval")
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

	# Create boundary walls
	_create_map_boundaries()


func _generate_map() -> void:
	## 100x70 overworld with terrain biomes:
	## NW=Ice/Snow  N=Forest  NE=Swamp/Spooky
	## W=Mountains  CENTER=Grassland  E=Coast
	## SW=Desert    S=Rivers/Bridges  SE=Volcanic
	##
	## The character legend lives in data/maps/map_palette.json, which is the file the
	## loader and the exporter both read -- a copy here would be a second source that
	## drifts silently, and it already had one: this comment omitted "c" (coast) and "l"
	## (lava) while both are used 126 and 108 times in the map.

	print("Generating overworld map %dx%d..." % [MAP_WIDTH, MAP_HEIGHT])

	map_rows.clear()
	# str() coercion, not `= load_rows(...)`: a generic-to-typed assign ABORTS this function
	for row in MapImageLoaderScript.load_rows(MAP_IMAGE, MAP_WORLD):
		map_rows.append(str(row))

	# no padding: the old water-pad turned a failed load into a silent ocean
	if map_rows.size() != MAP_HEIGHT:
		push_error("[MAP] %s yielded %d rows, expected %d -- refusing to pad" % [MAP_IMAGE, map_rows.size(), MAP_HEIGHT])
		return

	# Convert the painted grid to tiles
	var tile_counts = {}
	for y in range(MAP_HEIGHT):
		var row = map_rows[y] if y < map_rows.size() else ""
		for x in range(MAP_WIDTH):
			var char = row[x] if x < row.length() else "~"
			var tile_type = _char_to_tile_type(char)
			var atlas_coords = _get_atlas_coords(tile_type)
			tile_map.set_cell(Vector2i(x, y), 0, atlas_coords)

			tile_counts[tile_type] = tile_counts.get(tile_type, 0) + 1

			# Mark special locations
			_register_spawn_point(char, x, y)

	print("Tile counts: ", tile_counts)

	## A New Game starts here; "default" stays the fallback for every other arrival, on the west edge of the central forest.
	spawn_points[NEW_GAME_SPAWN] = Vector2(NEW_GAME_TILE * TILE_SIZE) + Vector2.ONE * (TILE_SIZE / 2.0)
	spawn_points["default"] = Vector2(80 * TILE_SIZE + TILE_SIZE / 2, 50 * TILE_SIZE + TILE_SIZE / 2)


## Cells painted past each side of the map: what the Mode 7 camera can see from its edge (half a screen at zoom 0.85, and a little for its lag).
const PAST_EDGE := Vector2i(26, 16)
## Woods, then mountains: why nobody walks further. Sea and desert simply go on.
const PAST_EDGE_WOODS_DEPTH := 9


## The map ended in bare sky: at Harmonia, on the west edge, that was half the first screen of a New Game.
func _paint_past_the_edge() -> void:
	if map_rows.is_empty():
		return
	for y in range(-PAST_EDGE.y, MAP_HEIGHT + PAST_EDGE.y):
		for x in range(-PAST_EDGE.x, MAP_WIDTH + PAST_EDGE.x):
			if x >= 0 and x < MAP_WIDTH and y >= 0 and y < MAP_HEIGHT:
				continue
			tile_map.set_cell(Vector2i(x, y), 0, _get_atlas_coords(_char_to_tile_type(past_edge_char(x, y))))


## The terrain drawn at a cell outside the map, from the nearest cell inside it.
func past_edge_char(x: int, y: int) -> String:
	var nx := clampi(x, 0, MAP_WIDTH - 1)
	var ny := clampi(y, 0, MAP_HEIGHT - 1)
	var edge := biome_char_at(nx, ny)
	if edge == "~" or edge == "s" or edge == "M":
		return edge
	if edge == "c":
		return "~"
	return "F" if maxi(absi(x - nx), absi(y - ny)) <= PAST_EDGE_WOODS_DEPTH else "M"


## On the road outside Harmonia: inside the monster-free box, three tiles east of the gate's door box: one nearer and a Confirm facing the village reaches the door.
const NEW_GAME_SPAWN := "new_game"
const NEW_GAME_TILE := Vector2i(12, 53)


## Markers sit under ridge; the Mode 7 collider shift drops that ridge onto the marker tile, so these arrivals step aside to ground that is clear in the DISPLACED frame.
const SPAWN_CLEARANCE := {"1": Vector2i(0, -1), "4": Vector2i(-1, -1), "I": Vector2i(1, 2)}


func _register_spawn_point(char: String, x: int, y: int) -> void:
	var off: Vector2i = SPAWN_CLEARANCE.get(char, Vector2i.ZERO)
	var pos = Vector2((x + off.x) * TILE_SIZE + TILE_SIZE / 2, (y + off.y) * TILE_SIZE + TILE_SIZE / 2)
	match char:
		"C": spawn_points["cave_entrance"] = pos
		"V": spawn_points["village_entrance"] = pos
		"1":
			spawn_points["ice_dragon_cave"] = pos
			spawn_points["ice_cave_entrance"] = pos
		"2":
			spawn_points["shadow_dragon_cave"] = pos
			spawn_points["shadow_cave_entrance"] = pos
		"3":
			spawn_points["lightning_dragon_cave"] = pos
			spawn_points["lightning_cave_entrance"] = pos
		"4":
			spawn_points["fire_dragon_cave"] = pos
			spawn_points["fire_cave_entrance"] = pos
		"W": spawn_points["frosthold_entrance"] = pos
		"E": spawn_points["eldertree_entrance"] = pos
		"G": spawn_points["grimhollow_entrance"] = pos
		"D": spawn_points["sandrift_entrance"] = pos
		"I": spawn_points["ironhaven_entrance"] = pos
		"P":
			spawn_points["steampunk_portal"] = pos
			# W2 return portal aliases — same physical spot.
			spawn_points["suburban_portal"] = pos
		"5": spawn_points["backwards_warren_cave"] = pos  # optional counter-intuitive side dungeon
	# Castle Harmonia portal — placed adjacent to Whispering Cave on the central map.
	# 'C' is the cave marker; we anchor the castle portal one tile east of it.
	if char == "C":
		var castle_pos = Vector2((x + 2) * TILE_SIZE + TILE_SIZE / 2, y * TILE_SIZE + TILE_SIZE / 2)
		spawn_points["castle_entrance"] = castle_pos
		spawn_points["castle_harmonia_entrance"] = castle_pos


func _char_to_tile_type(char: String) -> int:
	match char:
		"~": return TileGeneratorScript.TileType.WATER
		"M": return TileGeneratorScript.TileType.MOUNTAIN
		".": return TileGeneratorScript.TileType.PATH
		"g": return TileGeneratorScript.TileType.GRASS
		"C": return TileGeneratorScript.TileType.CAVE_ENTRANCE
		"V": return TileGeneratorScript.TileType.VILLAGE_GATE
		"F": return TileGeneratorScript.TileType.FOREST
		"B": return TileGeneratorScript.TileType.BRIDGE
		# Biome tiles
		"s": return TileGeneratorScript.TileType.SAND if TileGeneratorScript.TileType.has("SAND") else TileGeneratorScript.TileType.PATH
		"i": return TileGeneratorScript.TileType.ICE if TileGeneratorScript.TileType.has("ICE") else TileGeneratorScript.TileType.PATH
		"S": return TileGeneratorScript.TileType.SWAMP if TileGeneratorScript.TileType.has("SWAMP") else TileGeneratorScript.TileType.GRASS
		"d": return TileGeneratorScript.TileType.DARK_GROUND if TileGeneratorScript.TileType.has("DARK_GROUND") else TileGeneratorScript.TileType.PATH
		"c": return TileGeneratorScript.TileType.COAST if TileGeneratorScript.TileType.has("COAST") else TileGeneratorScript.TileType.PATH
		"l": return TileGeneratorScript.TileType.LAVA if TileGeneratorScript.TileType.has("LAVA") else TileGeneratorScript.TileType.MOUNTAIN
		# Special locations map to visual tiles
		"1", "2", "3", "4": return TileGeneratorScript.TileType.CAVE_ENTRANCE
		"W", "E", "G", "D", "I": return TileGeneratorScript.TileType.VILLAGE_GATE
		"P": return TileGeneratorScript.TileType.BRIDGE  # Portal uses bridge tile
		"H": return TileGeneratorScript.TileType.PATH  # Hidden passage — walkable; HiddenPassage sprite disguises it
		_: return TileGeneratorScript.TileType.GRASS


func _get_atlas_coords(tile_type: int) -> Vector2i:
	var tile_id = TileGeneratorScript.get_tile_id(tile_type)
	return Vector2i(tile_id % 5, tile_id / 5)


## Each boss cave's spawn key -> the flag its boss's defeat sets; a cleared cave stops warning.
const DANGER_CAVE_BOSS_FLAGS := {
	"cave_entrance": "rat_king_defeated",
	"ice_dragon_cave": "ice_dragon_defeated",
	"shadow_dragon_cave": "shadow_dragon_defeated",
	"lightning_dragon_cave": "lightning_dragon_defeated",
	"fire_dragon_cave": "fire_dragon_defeated",
	"backwards_warren_cave": "cartographer_wraith_defeated",
}


const W1_SPINE_FLAGS: Array[String] = [
	"rat_king_defeated",
	"fire_dragon_defeated",
	"ice_dragon_defeated",
	"lightning_dragon_defeated",
	"shadow_dragon_defeated",
]


## The road to the capital opens when Theron has shown the party the castle: the cave is behind them, and nobody in Scriptura can spoil him.
func _scriptura_road_is_open(gs: Node) -> bool:
	return gs != null and gs.castle_harmonia_revealed()


func _castle_is_earned(gs: Node) -> bool:
	"""Castle Harmonia opens only after the whole W1 spine; a player who already beat Mordaine keeps access."""
	if gs.is_story_flag_set("world1_mordaine_defeated"):
		return true
	for flag in W1_SPINE_FLAGS:
		if not gs.is_story_flag_set(flag):
			return false
	return true


func w1_spine_remaining(gs: Node) -> Array[String]:
	"""Spine flags still unset, in order — for telegraphing which bosses remain."""
	var remaining: Array[String] = []
	if gs == null or not gs.has_method("is_story_flag_set"):
		return remaining
	for flag in W1_SPINE_FLAGS:
		if not gs.is_story_flag_set(flag):
			remaining.append(flag)
	return remaining


## Cave names for the four elemental seals, matching the AreaTransition indicator strings.
const SPINE_SEAL_NAMES := {
	"fire_dragon_defeated": "the Infernal Grotto",
	"ice_dragon_defeated": "the Glacial Sanctum",
	"lightning_dragon_defeated": "the Stormspire",
	"shadow_dragon_defeated": "the Abyssal Hollow",
}


## The post-Rat-King line promised an open castle; the spine gate makes that false until all five fall.
func _spine_telegraph_text(gs: Node) -> String:
	if gs == null:
		return "The castle showed itself on the northern ridge, then sealed itself just as fast."
	if not gs.castle_harmonia_revealed():
		return "You beat it? Then don't tell me, tell Harmonia. Nobody there has slept."
	var left: Array[String] = w1_spine_remaining(gs)
	left.erase("rat_king_defeated")
	if left.is_empty():
		return "Every seal is broken. The castle stands open on the northern ridge — I'd think twice before walking in."
	var names: Array[String] = []
	for flag in left:
		names.append(str(SPINE_SEAL_NAMES.get(flag, flag)))
	return "The castle showed itself on the northern ridge, then sealed itself just as fast. Still burning: %s." % ", ".join(names)


## Rewrites the rat-king line in place so it keeps its slot in the last-match-wins order.
func _with_spine_telegraph(hints: Array, gs: Node) -> Array:
	var out: Array = []
	for hint in hints:
		var entry: Dictionary = (hint as Dictionary).duplicate()
		if entry.get("flag", "") == "rat_king_defeated":
			entry["text"] = _spine_telegraph_text(gs)
		out.append(entry)
	return out

func _setup_transitions() -> void:
	# Harmonia Village
	_add_area_transition("VillageEntrance", "harmonia_village", "entrance",
		spawn_points.get("village_entrance", Vector2(320, 224)), "Enter Harmonia")

	# Whispering Cave - spawn on adjacent path, not inside mountain
	var cave_pos = spawn_points.get("cave_entrance", Vector2(96, 96))
	## A dungeon builds "default" (its entrance) and no "entrance", so these doors name "default", as W2-W6's do.
	_add_area_transition("CaveEntrance", "whispering_cave", "default", cave_pos, "Enter Cave")
	spawn_points["cave_entrance"] = cave_pos + Vector2(TILE_SIZE, 0)  # Path next to cave
	## One tile east ties Whispering Cave with Castle Harmonia two tiles east, and the castle won; arrive on the grass 2 tiles south instead.
	if mode7_enabled:
		spawn_points["cave_entrance"] = cave_pos + Vector2(0, TILE_SIZE * 2)

	# Dragon caves
	_add_area_transition("IceDragonCave", "ice_dragon_cave", "default",
		spawn_points.get("ice_dragon_cave", Vector2.ZERO), "Enter Glacial Sanctum")
	_add_area_transition("ShadowDragonCave", "shadow_dragon_cave", "default",
		spawn_points.get("shadow_dragon_cave", Vector2.ZERO), "Enter Abyssal Hollow")
	_add_area_transition("LightningDragonCave", "lightning_dragon_cave", "default",
		spawn_points.get("lightning_dragon_cave", Vector2.ZERO), "Enter Stormspire")
	## Drawn 140.6 px north, an arrival ON the Lightning cave stands on Sandrift's painting 4 tiles up; arrive 2 tiles south, on the cave's own.
	if mode7_enabled and spawn_points.has("lightning_dragon_cave"):
		spawn_points["lightning_cave_entrance"] = spawn_points.get("lightning_dragon_cave", Vector2.ZERO) + Vector2(0, TILE_SIZE * 2)
	_add_area_transition("FireDragonCave", "fire_dragon_cave", "default",
		spawn_points.get("fire_dragon_cave", Vector2.ZERO), "Enter Infernal Grotto")
	_add_area_transition("BackwardsWarren", "backwards_warren", "default",
		spawn_points.get("backwards_warren_cave", Vector2.ZERO), "Enter the Backwards Warren")

	# Villages
	_add_area_transition("FrostholdEntrance", "frosthold_village", "entrance",
		spawn_points.get("frosthold_entrance", Vector2.ZERO), "Enter Frosthold")
	_add_area_transition("EldertreeEntrance", "eldertree_village", "entrance",
		spawn_points.get("eldertree_entrance", Vector2.ZERO), "Enter Eldertree")
	_add_area_transition("GrimhollowEntrance", "grimhollow_village", "entrance",
		spawn_points.get("grimhollow_entrance", Vector2.ZERO), "Enter Grimhollow")
	_add_area_transition("SandriftEntrance", "sandrift_village", "entrance",
		spawn_points.get("sandrift_entrance", Vector2.ZERO), "Enter Sandrift")
	_add_area_transition("IronhavenEntrance", "ironhaven_village", "entrance",
		spawn_points.get("ironhaven_entrance", Vector2.ZERO), "Enter Ironhaven")

	# World progression portal — leads to next world (W2 Suburban)
	# Only visible after W1 boss (Mordaine) is defeated, or world 2+ is unlocked.
	# Tick 278: was reading dead story_flag "w1_boss_defeated" (no
	# writer in src/) — the alternative path was permanently false.
	# Mordaine's real defeat flag is cutscene_flag_world1_mordaine
	# _defeated in game_constants (set by CastleHarmonia's
	# defeat_cutscene_flags ratchet).
	var gs = _get_game_state()
	if gs and (gs.is_world_unlocked(2) or gs.game_constants.get("cutscene_flag_world1_mordaine_defeated", false)):
		_add_area_transition("WorldPortal", "suburban_overworld", "entrance",
			spawn_points.get("steampunk_portal", Vector2.ZERO), "Enter the Mundane Sprawl")
		var world_portal: Area2D = transitions.get_node_or_null("WorldPortal")
		if world_portal != null:  # W2's way home lands clear of this box, not on the painted portal inside it
			spawn_points["suburban_portal"] = InteractGeometry.arrival_clear_of_area(world_portal, float(MAP_HEIGHT * TILE_SIZE))

	# Castle Harmonia — gated on rat_king_defeated (Rat King reveals castle).
	# Tick 335: dual-namespace check via GameState.is_story_flag_set so a
	# save-format migration or debug toggle that set ONLY cutscene_flag_
	# rat_king_defeated still reveals the castle. Pre-fix bare
	# get_story_flag would silently miss that and the player would be
	# stranded mid-W1.
	if gs and gs.has_method("is_story_flag_set") and _castle_is_earned(gs):
		_add_area_transition("CastleHarmonia", "castle_harmonia", "default",
			spawn_points.get("castle_entrance", Vector2.ZERO), "Enter Castle Harmonia")

	# Its own gate: it once shared the castle's, and when that came to ask for all four dragons (2026-08-22) the capital, three quests' goal, went with it.
	if _scriptura_road_is_open(gs):
		# Scriptura capital district — the capital notices Harmonia once the cave
		# is cleared (Rowan's letter routes the player here). Anchored beside the
		# Harmonia entrance on the central grassland so it's on known-walkable
		# ground; nudge the offset if playtest wants it elsewhere.
		var scriptura_pos: Vector2 = spawn_points.get("village_entrance", Vector2(320, 224)) \
			+ Vector2(TILE_SIZE * 7, TILE_SIZE * 3)
		_add_area_transition("ScripturaEntrance", "scriptura_plaza", "entrance",
			scriptura_pos, "Road to Scriptura (Capital)")
		spawn_points["scriptura_return"] = scriptura_pos + Vector2(0, TILE_SIZE * 3)
		spawn_points["scriptura_entrance"] = scriptura_pos  # what the minimap and the world map name


func _add_area_transition(trans_name: String, target_map: String, target_spawn: String,
		pos: Vector2, indicator: String) -> void:
	if pos == Vector2.ZERO:
		return  # Skip if spawn point not found in map
	print("[SETUP] Transition '%s' → %s at pos %s" % [trans_name, target_map, pos])
	var trans = AreaTransitionScript.new()
	trans.name = trans_name
	trans.target_map = target_map
	trans.target_spawn = target_spawn
	trans.require_interaction = true  # Press A to enter — prevents accidental teleportation
	trans.indicator_text = indicator
	# Offset position upward in world space to compensate for Mode 7 visual offset.
	# Mode 7 renders the player lower on screen than their collision position,
	# so the player has to walk "above" targets. Shifting zones up fixes the mismatch.
	trans.position = pos + Vector2(0, -TILE_SIZE * 3)  # 3 tiles up — Mode 7 log-warp shifts visual north
	# 2026-07-13: was 4×10 tiles — but Castle Harmonia sits only 2 tiles east of CaveEntrance, so their 4-tile-wide boxes overlapped by 2 tiles and the earlier sibling (Cave) stole every ui_accept in the shared cells → player trying to enter castle got warped to cave. 2×6 is wide enough to catch the player and tall enough for Mode 7's -3-tile Y-offset.
	# The box stays FULL SIZE. Trimming it to dodge a neighbour was tried on 2026-09-09 and
	# was worse: the zone sits 3 tiles above its landmark to compensate for Mode 7, so a box
	# shorter than 6 tiles no longer reaches the landmark it belongs to. Sandrift became
	# unenterable. Overlaps are resolved by AreaTransition instead -- nearest destination wins.
	_setup_transition_collision(trans, Vector2(TILE_SIZE * 2, TILE_SIZE * 6))
	if mode7_enabled:
		_reach_the_painted_landmark(trans)
		trans.painted_landmark_offset = pos - trans.position
	trans.transition_triggered.connect(_on_transition_triggered)
	transitions.add_child(trans)



## The painted town or cave is terrain, drawn MODE7_GROUND_DISPLACEMENT_PX south of the player and the door's gate; stretch the box south over the painting and its own tile row.
const PAINTED_LANDMARK_REACH: float = InteractGeometry.MODE7_GROUND_DISPLACEMENT_PX + TILE_SIZE


static func _reach_the_painted_landmark(trans: Area2D) -> void:
	for c in trans.get_children():
		if c is CollisionShape2D and (c as CollisionShape2D).shape is RectangleShape2D:
			var shape: RectangleShape2D = (c as CollisionShape2D).shape
			shape.size.y += PAINTED_LANDMARK_REACH
			(c as CollisionShape2D).position.y += PAINTED_LANDMARK_REACH * 0.5


func _setup_transition_collision(trans: Area2D, size: Vector2) -> void:
	trans.collision_layer = 4
	trans.collision_mask = 2
	trans.monitoring = true
	trans.monitorable = true

	var collision = CollisionShape2D.new()
	var shape = RectangleShape2D.new()
	shape.size = size
	collision.shape = shape
	trans.add_child(collision)


func _setup_player() -> void:
	player = OverworldPlayerScript.new()
	player.name = "Player"
	player.position = spawn_points.get("default", Vector2(320, 256))
	var gs = _get_game_state()
	var leader = gs.get_party_leader() if gs else null
	var job_id = leader.get("job_id", "fighter") if leader else "fighter"
	player.set_job(job_id)
	add_child(player)


func _setup_camera() -> void:
	camera = Camera2D.new()
	camera.name = "Camera"

	player.add_child(camera)
	camera.make_current()

	Mode7Overlay.apply_camera(camera, mode7_enabled)
	Mode7Overlay.apply_camera_limits(camera, MAP_WIDTH, MAP_HEIGHT, TILE_SIZE)

	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 8.0


func _setup_controller() -> void:
	controller = OverworldControllerScript.new()
	controller.name = "Controller"
	controller.player = player
	controller.encounter_enabled = false  # Roaming monsters handle encounters, not step-based random
	controller.current_area_id = "overworld"

	# Default central zone encounters
	controller.set_area_config("overworld_central", false, 0.05, ["slime", "bat", "goblin"])

	controller.battle_triggered.connect(_on_battle_triggered)
	controller.menu_requested.connect(_on_menu_requested)

	add_child(controller)


func _setup_monster_spawner() -> void:
	monster_spawner = MonsterSpawnerScript.new()
	monster_spawner.name = "MonsterSpawner"
	monster_spawner.monster_touched.connect(_on_roaming_monster_touched)
	add_child(monster_spawner)
	monster_spawner.set_map_size(MAP_WIDTH, MAP_HEIGHT)
	monster_spawner.setup(player, ["slime", "bat", "goblin"])


## Regional encounter zones based on player position
## The zone bed on ENTRY. _update_encounter_zone only fires on a zone CHANGE and _current_zone
## starts at "central", so a spawn resolving to central (the '.', 'B' and 'M' biome chars) never
## reached the router -- which was masked while the previous scene's bed simply kept playing, and
## became silence once _exit_tree started stopping it.
func _establish_zone_ambient() -> void:
	if player == null:
		return
	var tile := Vector2i(int(player.position.x / TILE_SIZE), int(player.position.y / TILE_SIZE))
	_last_tile_pos = tile
	_current_zone = _get_zone_for_tile(tile.x, tile.y)
	_update_zone_ambient(_current_zone)


func _update_encounter_zone(pos: Vector2) -> void:
	var tile_pos = Vector2i(int(pos.x / TILE_SIZE), int(pos.y / TILE_SIZE))
	if tile_pos == _last_tile_pos:
		return
	_last_tile_pos = tile_pos
	var new_zone = _get_zone_for_tile(tile_pos.x, tile_pos.y)
	if new_zone != _current_zone:
		_current_zone = new_zone
		_apply_zone_encounters(new_zone)
		if _zone_popup:
			_zone_popup.show_zone(new_zone)
		if _zone_particles:
			_zone_particles.update_zone(new_zone)
		_update_zone_ambient(new_zone)


func biome_char_at(tx: int, ty: int) -> String:
	if ty < 0 or ty >= map_rows.size():
		return ""
	var row: String = map_rows[ty]
	if tx < 0 or tx >= row.length():
		return ""
	return row[tx]


## Can a villager or roamer stand at this world point? Judged on the PAINTED map, where they are drawn, not the displaced collider.
func walker_can_stand(world_pos: Vector2) -> bool:
	var ch := biome_char_at(int(floor(world_pos.x / TILE_SIZE)), int(floor(world_pos.y / TILE_SIZE)))
	if ch == "":
		return false
	if _walker_blocked_types.is_empty():
		_walker_blocked_types = TileGeneratorScript.new()._get_impassable_types()
	return not _walker_blocked_types.has(_char_to_tile_type(ch))


var _walker_blocked_types: Array = []


## Painted terrain char -> encounter zone; the authored biome IS the zone
const BIOME_ZONES := {
	"i": "ice", "F": "forest", "S": "swamp", "s": "desert",
	"l": "volcanic", "d": "volcanic", "c": "coast", "~": "coast",
	"g": "plains", ".": "central", "B": "central", "M": "central",
}


func _pool_id_map() -> Dictionary:
	return {
		"central": "overworld_central", "plains": "overworld_plains",
		"forest": "overworld_forest", "ice": "overworld_ice",
		"swamp": "overworld_swamp", "desert": "overworld_desert",
		"volcanic": "overworld_volcanic", "coast": "overworld_coast",
	}


func _zone_pool_ids() -> Array:
	return _pool_id_map().values()


func _get_zone_for_tile(tx: int, ty: int) -> String:
	return BIOME_ZONES.get(biome_char_at(tx, ty), "central")


func _apply_zone_encounters(zone: String) -> void:
	# Source of truth: enemy_pools.json. Zone -> pool_id mapping below.
	var pool_id_map = _pool_id_map()
	var rate_map = {
		"central": 0.05, "forest": 0.06, "ice": 0.06,
		"swamp": 0.06, "desert": 0.06, "volcanic": 0.065, "coast": 0.05, "plains": 0.05,
	}
	var pool_id: String = pool_id_map.get(zone, "")
	if pool_id == "":
		return
	var pool: Array = _load_zone_pool(pool_id)
	## Step encounters are off on this map: the tiered config pool feeds the grind; roamers keep bare ids and tier at the touch.
	controller.set_area_config(pool_id, false, rate_map.get(zone, 0.05), EncounterSystem.tiered_pool(pool_id, pool, get_node_or_null("/root/GameState")))
	if monster_spawner and not pool.is_empty():
		monster_spawner.set_enemy_pool(pool)


func _load_zone_pool(pool_id: String) -> Array:
	# Read pool from data/enemy_pools.json. Falls back to empty Array on miss.
	var path = "res://data/enemy_pools.json"
	if not FileAccess.file_exists(path):
		return []
	var f = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return []
	var txt = f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		return []
	return parsed.get(pool_id, [])


func _place_wanderers() -> void:
	var wanderers = [
		{
			"name": "Merchant",
			"dialogue": "Harmonia's got the best prices... if you can find it.",
			"color": Color(0.5, 0.35, 0.2),
			"archetype": "merchant",
			"path": [Vector2(31, 22), Vector2(34, 22), Vector2(34, 19), Vector2(31, 19)],
			"hints": [
				{"flag": "", "text": "Head west across the bridges — Harmonia Village is just past them."},
				{"flag": "prologue_complete", "text": "Elder Theron mentioned a cave northwest of the village. Sounds dangerous."},
				{"flag": "chapter1_complete", "text": "The Whispering Cave? West of here. Bring potions."},
				{"flag": "rat_king_defeated", "text": "That castle on the ridge past Harmonia... I'd swear it wasn't there last week."},
				{"flag": "world1_mordaine_defeated", "text": "That portal south of the bridge leads somewhere... different."},
			],
		},
		{
			"name": "Lost Pilgrim",
			"dialogue": "I've been walking north for hours... is there a village up here?",
			"color": Color(0.4, 0.4, 0.6),
			"archetype": "traveler",
			"path": [Vector2(30, 9), Vector2(33, 9), Vector2(33, 13), Vector2(30, 13)],
			"hints": [
				{"flag": "", "text": "I heard there's a village to the west. Follow the bridges!"},
				{"flag": "prologue_complete", "text": "Frosthold is out west, up in the ice fields. Eldertree is in the forest."},
				{"flag": "chapter3_complete", "text": "Something terrible lurks in that cave... the ground shakes at night."},
				{"flag": "world1_mordaine_defeated", "text": "The world feels... wider now. Like a door opened somewhere."},
			],
		},
		{
			"name": "Retired Guard",
			"dialogue": "Don't go near the cave. Trust me on this one.",
			"color": Color(0.55, 0.45, 0.35),
			"archetype": "guard",
			"path": [Vector2(12, 20), Vector2(12, 24), Vector2(8, 24), Vector2(8, 20)],
			"hints": [
				{"flag": "", "text": "Harmonia Village is just southwest of here. Talk to Elder Theron."},
				{"flag": "prologue_complete", "text": "The cave northwest of the village... it whispers at night."},
				{"flag": "chapter1_complete", "text": "That cave goes deep. Six floors, they say. A king of rats at the bottom."},
				{"flag": "rat_king_defeated", "text": "You actually beat it? Then look past the cave — the castle is showing itself now. That's not a coincidence."},
				{"flag": "world1_mordaine_defeated", "text": "Beyond the portal... they say the world looks completely different."},
			],
		},
	]
	for w in wanderers:
		var npc = WanderingNPC.new()
		npc.npc_name = w["name"]
		npc.dialogue = w["dialogue"]
		npc.sprite_color = w["color"]
		if w.has("archetype"):
			npc.sprite_archetype = w["archetype"]
			# Sync the dialogue portrait+theme to the archetype (2026-07-18: Lost Pilgrim rendered mysterious/no portrait — every overworld wanderer inherited WanderingNPC's default). CutsceneDialogue safely falls back if the theme key doesn't exist.
			npc.dialogue_portrait = w["archetype"]
			npc.dialogue_theme = w["archetype"]
		if w.has("hints"):
			npc.dialogue_hints = _with_spine_telegraph(w["hints"], _get_game_state())
		var patrol: Array[Vector2] = []
		for pt in w["path"]:
			patrol.append(Vector2(pt.x * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, pt.y * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2))
		npc.set_patrol(patrol)
		add_child(npc)

	_place_quest_npcs()


func _place_quest_npcs() -> void:
	## Madame Orrery's wagon — fools_spread giver on the east road out of
	## Harmonia. Spawn-gated: appears only after the Rat King falls
	## ("It was not there before the cave.").
	var gs = get_node_or_null("/root/GameState")
	var orrery_gate := false
	if gs and gs.has_method("is_story_flag_set"):
		orrery_gate = gs.is_story_flag_set("cutscene_flag_rat_king_defeated")
	if orrery_gate:
		var OverworldNPCScript = load("res://src/exploration/OverworldNPC.gd")
		var orrery = OverworldNPCScript.new()
		orrery.npc_name = "Madame Orrery"
		orrery.npc_id = "madame_orrery_w1"
		orrery.npc_type = "mysterious"
		orrery.dialogue_lines = ["The cards will keep. They have more patience than I do."]
		orrery.position = Vector2(14 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 23 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)
		add_child(orrery)

	# one_chicken_problem: the wandering hen that strayed to the cave approach.
	var ChickenScript = load("res://src/exploration/QuestChicken.gd")
	if ChickenScript:
		var cave_pos: Vector2 = spawn_points.get("cave_entrance", Vector2(96, 96))
		var hen = ChickenScript.new()
		hen.chicken_id = "chicken_cave_approach"
		hen.position = cave_pos + Vector2(TILE_SIZE * 2, TILE_SIZE)
		add_child(hen)


func _place_village_markers() -> void:
	var villages = [
		{"key": "village_entrance", "name": "HARMONIA", "roof": Color(0.65, 0.2, 0.15)},
		{"key": "frosthold_entrance", "name": "FROSTHOLD", "roof": Color(0.3, 0.4, 0.6)},
		{"key": "eldertree_entrance", "name": "ELDERTREE", "roof": Color(0.25, 0.45, 0.2)},
		{"key": "grimhollow_entrance", "name": "GRIMHOLLOW", "roof": Color(0.3, 0.2, 0.35)},
		{"key": "sandrift_entrance", "name": "SANDRIFT", "roof": Color(0.65, 0.5, 0.25)},
		{"key": "ironhaven_entrance", "name": "IRONHAVEN", "roof": Color(0.4, 0.35, 0.3)},
	]
	for v in villages:
		var pos = spawn_points.get(v["key"], Vector2.ZERO)
		if pos == Vector2.ZERO:
			continue
		var marker = VillageMarker.new()
		marker.village_name = v["name"]
		marker.roof_color = v["roof"]
		marker.position = pos
		add_child(marker)


## ⛔ W1 WAS THE ONLY WORLD OF SIX WITH NO OVERWORLD SAVE POINT. SuburbanOverworld:230,
## SteampunkOverworld:223, IndustrialOverworld:221, FuturisticOverworld:226 and
## AbstractOverworld:250 each place one at a crossroads or plaza; `OverworldScene.gd` contained
## zero references to SavePoint. So the first world every player crosses — and the largest map,
## 200x140 against the others' smaller grids — was the one where you could not save between a
## village and a dragon cave. `test_every_overworld_can_be_saved_on` derives the set rather than
## naming W1, so a seventh world cannot ship without one either.
##
## ⚠️ CELL CHOSEN BY A PHYSICS SWEEP, NOT OFF THE PAINTED MAP — the Mode 7 collider clone is
## displaced, so painted terrain and standable terrain are two different grids (the rule
## test_overworld_secrets_are_reachable's header records). Of 225 cells that fit a body, had all
## eight neighbours standable AND sat >= 220 px from every other interactable, this is the closest
## to the arrival spawn: 2.8 cells away, 320 px clear of the nearest (the `crossroads_fire`
## readable). The 220 px floor is SAVE_RADIUS 48 plus a faced probe's reach, so no approach to the
## crystal can be contested and the crystal contests nothing.
func _place_save_point() -> void:
	_save_point = SavePoint.new()
	_save_point.position = Vector2(41 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 26 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)
	add_child(_save_point)


func _place_treasure_chests() -> void:
	## ⛔ THESE CELLS ARE THE OLD 100x70 FRAME — they render at `pos * MAP_SCALE * TILE_SIZE`, so the
	## map cell is TWICE the literal. Three chests here were authored in PNG-cell coordinates and
	## never rescaled by the 2026-08-22 resize, so they rendered at double and sat ~40-50 cells from
	## the places they are named for: village_potion in open sand, village_gold and cave_hipotion in
	## forest, none with a landmark within six cells.
	## `test_a_chest_is_near_the_place_it_is_named_for` pins the relationship rather than a distance.
	## ⚠️ AND A CHEST IS NOT PLACED RELATIVE TO THE LANDMARK MARK — it is placed relative to the DOOR,
	## which sits 96 px north of its mark and grabs presses at CHEST_GRAB_RADIUS_MODE7 = 128 px. My
	## first re-homing measured against the mark, so cave_hipotion landed 115 px from CaveEntrance and
	## robbed its faced press. Measured floor: the six correct chests sit 194-1089 px from the nearest
	## door, so these three were given ~257 px, and 345+ px from each other so none robs a sibling.
	const TreasureChestScript = preload("res://src/exploration/TreasureChest.gd")
	var chests = [
		# Near Harmonia Village — early game help
		{"id": "w1_village_potion", "pos": Vector2(7, 29), "type": "item", "item": "potion", "amount": 3},
		{"id": "w1_village_gold", "pos": Vector2(2, 27), "type": "gold", "gold": 150},
		# Forest path — reward for exploring north
		{"id": "w1_forest_ether", "pos": Vector2(32, 8), "type": "item", "item": "ether", "amount": 2},
		{"id": "w1_forest_antidote", "pos": Vector2(40, 12), "type": "item", "item": "antidote", "amount": 3},
		# Near cave entrance — preparation supplies
		{"id": "w1_cave_hipotion", "pos": Vector2(7, 19), "type": "item", "item": "hi_potion", "amount": 2},
		# Central crossroads — off the beaten path
		{"id": "w1_central_gold", "pos": Vector2(45, 18), "type": "gold", "gold": 300},
		{"id": "w1_central_phoenix", "pos": Vector2(50, 30), "type": "item", "item": "phoenix_down", "amount": 1},
		# Desert approach — dangerous territory reward
		{"id": "w1_desert_elixir", "pos": Vector2(18, 48), "type": "item", "item": "elixir", "amount": 1},
		# Near Ironhaven — endgame area. (82,58) was the village DOORWAY, one cell east of the gate:
		# measured 0.71 cells from IronhavenEntrance, taking the faced press from 3 of its 5 approach
		# cells and answering "The chest is empty." there for the rest of the campaign once looted.
		# ⚠️ CELL CHOSEN BY PHYSICS, not by the painted map — the same rule the Frozen Alcove above
		# carries. Reading the PNG says (84,57) is grass and (80,61) is lava; the displaced Mode 7
		# collider says (84,57) is SEALED and (80,61) is standable, and it is the collider the player
		# walks into. test_overworld_secrets_are_reachable's header has the list of four grid models
		# that were all wrong. (79,57) and (83,59) are standable and still rob the gate.
		{"id": "w1_iron_gold", "pos": Vector2(80, 61), "type": "gold", "gold": 500},
		# Swamp region — hidden reward. Same defect as the Ironhaven chest, one cell milder: (72,8)
		# sat 1.8 cells from GrimhollowEntrance and took one of its eight approach cells.
		{"id": "w1_swamp_remedy", "pos": Vector2(74, 11), "type": "item", "item": "remedy", "amount": 2},
		# FOUR MORE were stranded by the same re-author and found by the guard written for the two
		# below: village_potion and village_gold were inside mountain, cave_hipotion inside mountain,
		# forest_antidote in WATER. Each is re-anchored on the landmark its own id names — the village
		# at (8,50), the whispering cave at (6,40), a forest patch — rather than on the nearest open
		# cell, which twice would have put two chests on the same tile.
		# ⛔ (126,5) WAS OFF THE MAP. Authored positions are MAP CELLS — x*MAP_SCALE*TILE_SIZE, so the
		# grid is 100x70 and x=126 lands at 8080 px against a 6400 px map. The chest sat 1680 px east
		# of the world, past the boundary wall, in the void. Its coordinate came from
		# find_secret_pockets.py, which works in the PNG's TILE grid (200x140); nothing converted it.
		# The ice hollow is retired: tile (126,7) is a one-tile swamp spine in open water, which a
		# two-tile cell grid cannot address anyway. W1's secret is now the Sunken Ring, below.
		{"id": "w1_secret_sunken_ring", "pos": Vector2(17, 65), "type": "item", "item": "x_potion", "amount": 2},
		# (81,51) is open forest and always was after the re-author — a fine find, not a secret.
		{"id": "w1_secret_magma_vault", "pos": Vector2(81, 51), "type": "gold", "gold": 999},
		# The Frozen Alcove — a 2x1-cell grass bay bitten into the north-west mountain above Frosthold.
		# Cell chosen by PHYSICS, not by the PNG: cell (5,4) and (4,5) both probe BLOCKED, (5,5) clear.
		{"id": "w1_secret_frozen_alcove", "pos": Vector2(5, 5), "type": "item", "item": "megalixir", "amount": 1},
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

	_place_hidden_passages()


func _place_hidden_passages() -> void:
	## A disguised wall is only a secret where removing that cell SEALS something, and for a year W1
	## had nothing that qualified: find_secret_pockets.py reports exactly one pinch, and that pinch is
	## a single tile, which a two-tile cell grid cannot address. The authored answer to that was a
	## coordinate in the WRONG UNIT — see the chest note above — so W1's only secret was in the void.
	## The Sunken Ring is authored terrain instead of a found pocket: a rock crater carved into 256
	## untouched sand pixels of the Sandrift waste, the emptiest region on the map.
	## ⚠️ THE DEPTH RULE IS WHY IT IS A RING AND NOT A CORRIDOR. The collider clone is displaced
	## +140.6 px = 4.4 world tiles, so a body walking north stops 4.4 tiles short of the wall it can
	## see. Measured on the real body: it enters from tile y 138, travels 11.37 tiles and stops at
	## y 126.6 — the back four rows of a 12-tile chamber are unreachable and nothing may be placed
	## there. A wide chamber absorbs that; a narrow dead end is simply sealed.
	var passages = [
		{"id": "w1_sunken_ring", "pos": Vector2(17, 67), "disguise": "mountain", "w": 3, "h": 2},
		# The Frozen Alcove's mouth. The bay behind it is real terrain the PNG has always carried —
		# what it never had was a reason to go in, or anything hiding it. Cell (5,6) probes clear, so
		# the player walks into this wall rather than past it.
		{"id": "w1_frozen_alcove", "pos": Vector2(5, 6), "disguise": "mountain", "w": 3, "h": 1},
	]
	for p in passages:
		var passage = HiddenPassage.new()
		passage.passage_id = p["id"]
		passage.disguise = p["disguise"]
		passage.passage_width = int(p.get("w", 1))
		passage.passage_height = int(p.get("h", 1))
		passage.position = Vector2(p["pos"].x * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, p["pos"].y * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)
		add_child(passage)


func _place_ambient_effects() -> void:
	## Chimney smoke at village locations + campfire flicker at rest areas
	var smoke_positions = [
		spawn_points.get("village_entrance", Vector2.ZERO),
		spawn_points.get("frosthold_entrance", Vector2.ZERO),
		spawn_points.get("eldertree_entrance", Vector2.ZERO),
		spawn_points.get("grimhollow_entrance", Vector2.ZERO),
		spawn_points.get("sandrift_entrance", Vector2.ZERO),
		spawn_points.get("ironhaven_entrance", Vector2.ZERO),
	]
	for pos in smoke_positions:
		if pos == Vector2.ZERO:
			continue
		var smoke = CPUParticles2D.new()
		smoke.name = "ChimneySmoke"
		smoke.position = pos + Vector2(0, -12)
		smoke.amount = 6
		smoke.lifetime = 2.5
		smoke.one_shot = false
		smoke.explosiveness = 0.0
		smoke.randomness = 0.4
		smoke.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		smoke.emission_rect_extents = Vector2(8, 2)
		smoke.gravity = Vector2(3.0, -18.0)
		smoke.initial_velocity_min = 2.0
		smoke.initial_velocity_max = 6.0
		smoke.scale_amount_min = 0.4
		smoke.scale_amount_max = 1.0
		smoke.color = Color(0.6, 0.6, 0.6, 0.25)
		smoke.z_index = 2
		add_child(smoke)


## WeatherSystem hands the ambient layer back here when weather clears and this world has no
## fair-weather bed. Without it W1 stayed silent until the player crossed a zone boundary.
func restore_place_ambient() -> void:
	_update_zone_ambient(_current_zone)


func _update_zone_ambient(zone: String) -> void:
	var sm = get_tree().root.get_node_or_null("SoundManager") if is_inside_tree() else null
	if sm == null:
		return
	## Weather owns this layer while it is on, and hands it back via restore_place_ambient() when
	## it clears. Without this a zone boundary crossed during rain replaced the rain with the new
	## zone's bed, and nothing re-asserted until the weather next changed.
	if _weather and _weather.has_method("owns_ambient") and _weather.owns_ambient():
		return
	var ambient_key = ""
	match zone:
		"forest": ambient_key = "ambient_forest"
		"ice": ambient_key = "ambient_cave"
		"coast": ambient_key = "ambient_coast"
		"plains": ambient_key = "ambient_plains"
		"central": ambient_key = "ambient_plains"
		"desert": ambient_key = "ambient_plains"
		"swamp": ambient_key = "ambient_forest"
		"volcanic": ambient_key = "ambient_dungeon"
	if true:
		if ambient_key != "":
			sm.play_ambient(ambient_key)
		else:
			sm.stop_ambient()


func _place_landmarks() -> void:
	## Cell and art type come from W1Landmarks.table(), which also holds what each one SAYS —
	## one source, so moving a landmark moves the readable standing on it.
	var landmarks: Array = []
	for row in _get_lore().table():
		landmarks.append({"pos": row["cell"], "type": row["type"]})
	# The Survey Stone's visible half; its pages are _survey_stone_entries(), below, not the table.
	landmarks.append({"pos": Vector2(8, 65), "type": Landmark.Type.STATUE})
	for l in landmarks:
		var lm = Landmark.new()
		lm.landmark_type = l["type"]
		lm.position = Vector2(l["pos"].x * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, l["pos"].y * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)
		add_child(lm)


## W1's first readable outside a village. A ReadableProp draws nothing, so it is a hotspot on the
## STATUE that _place_landmarks puts at this same cell; its zone is Mode 7-sized through
## InteractGeometry, which is what made an overworld readable possible at all. Three cells west of
## the "nothing this way" signpost so the two never arbitrate: the probe picks nearest, zones are 2.
func _place_readables() -> void:
	var stone := ReadableProp.new()
	stone.name = "SurveyStone"
	stone.position = Vector2(8 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 65 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)
	stone.setup("The Survey Stone", _survey_stone_entries)
	add_child(stone)
	_place_landmark_lore()


## The other eight landmarks W1 draws. Every one of them answered nothing until now, which is what
## taught the player that overworld scenery is scenery — the Stone above inherits that training.
## _lore is held on the scene because the providers are its METHODS: drop the object, drop the pages.
func _place_landmark_lore() -> void:
	for row in _get_lore().table():
		var prop := ReadableProp.new()
		prop.name = "Lore_" + str(row["fn"])
		prop.position = Vector2(
			row["cell"].x * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2,
			row["cell"].y * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)
		prop.setup(str(row["name"]), Callable(_get_lore(), str(row["fn"])))
		add_child(prop)


func _get_lore() -> W1Landmarks:
	if _lore == null:
		_lore = W1Landmarks.new()
	return _lore


## Re-invoked on every open. The waste reads back the player's own file: whether the rock line has
## been opened, whether what was inside it is still inside it, and how much the numbers still agree.
func _survey_stone_entries() -> Array:
	var gs = _get_game_state()
	var found: bool = gs != null and gs.get_story_flag("secret_w1_sunken_ring")
	var emptied: bool = gs != null and gs.get_story_flag("chest_w1_secret_sunken_ring")
	var corruption: float = gs.corruption_level if gs else 0.0

	var pages: Array = [
		"ROYAL SURVEY OF THE WESTERN WASTE\nSecond Pass. Commissioned to settle the First.\n\nThe First Pass is not available for comment.",

		{"heading": "Chains 1-14", "body": "Measured west to east. Fourteen chains to the rock line.\n\nMeasured east to west. Eleven.\n\nI have checked the chain. I have checked the chain four times. The chain is the only thing in this quadrant I still trust."},

		{"heading": "On the discrepancy", "body": "Things here are further away than they are. I would like that not to be filed as a figure of speech.\n\nWalk at the rock line and it arrives before you do. Walk away and it keeps your pace exactly, and stops when you stop, and it is a rock line, and it does not move."},

		{"heading": "Filed by the office", "body": "The First Pass reported this quadrant empty and was believed, because it is empty.\n\nI report it empty AND three chains short. Those are two findings. The office has entered them as one."},
	]

	if corruption >= 0.35:
		pages.append({"heading": "Chains 1-14, re-measured", "body": "Fourteen.\n\nEleven.\n\nFourteen.\n\nThe chain is the only thing in this quadrant I still trust."})

	if not found:
		pages.append({"heading": "Final entry, Second Pass", "body": "The missing three chains are east of this stone. I have walked the rock line twice and it does not open anywhere.\n\nIt does not open anywhere on the OUTSIDE. I am told that is the same sentence. It is not the same sentence."})
	else:
		pages.append({"heading": "Final entry, annotated", "body": "...it does not open anywhere on the OUTSIDE.\n\n[a later hand, pressed hard enough to score the stone]\n\nIt opens. Three chains, exactly as recorded. The office owes the Second Surveyor an apology it has no form for."})

	if emptied:
		pages.append({"heading": "Inventory, amended", "body": "Contents of the sunken ring: recorded, removed, not returned.\n\nThe survey does not object. The survey notes that a thing measured and then taken is measured once and never again, and that this is the most honest a measurement ever gets."})

	return pages


func _get_objective_position() -> Vector2:
	## Return the world position of the current quest objective for minimap highlighting.
	var gs = _get_game_state()
	if gs:
		# Tick 278: w1_boss_defeated is a dead story_flag (no writer in src/);
		# Mordaine's real flag is cutscene_flag_world1_mordaine_defeated in
		# game_constants. rat_king_defeated still works (set by WhisperingCave).
		if gs.game_constants.get("cutscene_flag_world1_mordaine_defeated", false):
			return spawn_points.get("steampunk_portal", Vector2.ZERO)
		# 2026-09-06 (struktured, post-spine-gate confusion): after the Rat King the marker
		# pointed SOUTH at the W2 portal while the actual next goal was the dragon spine —
		# route it through the spine instead: next unbroken seal, then the castle.
		if gs.get_story_flag("rat_king_defeated") or gs.is_story_flag_set("rat_king_defeated"):
			# Theron reveals the castle on the first return, so the marker leads home before it leads to a seal.
			if not gs.castle_harmonia_revealed():
				return spawn_points.get("village_entrance", Vector2.ZERO)
			var left: Array[String] = w1_spine_remaining(gs)
			left.erase("rat_king_defeated")
			if left.is_empty():
				return spawn_points.get("castle_entrance", Vector2.ZERO)
			var seal_spawns := {
				"fire_dragon_defeated": "fire_dragon_cave",
				"ice_dragon_defeated": "ice_dragon_cave",
				"lightning_dragon_defeated": "lightning_dragon_cave",
				"shadow_dragon_defeated": "shadow_dragon_cave",
			}
			return spawn_points.get(seal_spawns.get(left[0], ""), Vector2.ZERO)
		# chapter1_complete is only ever written to game_constants as
		# "cutscene_flag_chapter1_complete" (by GameLoop on cutscene finish),
		# never to story_flags. Check both namespaces — same dual-namespace
		# guard QuestTracker.gd already uses — so the cave marker appears
		# right after the Elder Theron / chapter1 cutscene, not only after
		# the cave is already cleared (rat_king_defeated / w1_boss_defeated).
		if gs.get_story_flag("chapter1_complete") or gs.game_constants.get("cutscene_flag_chapter1_complete", false):
			return spawn_points.get("cave_entrance", Vector2.ZERO)
	return spawn_points.get("village_entrance", Vector2.ZERO)


## Runtime lookup helper — GameState as a global identifier doesn't
## resolve in preload() parse contexts used by the test suite.
func _get_game_state() -> Node:
	if not is_inside_tree():
		return null
	return get_tree().root.get_node_or_null("GameState")


func _place_signposts() -> void:
	var signs = [
		# Near default spawn — point toward village and cave
		{"pos": Vector2(35, 24), "text": "← Harmonia Village"},
		{"pos": Vector2(35, 20), "text": "← Whispering Cave"},
		# Central crossroads
		{"pos": Vector2(30, 15), "text": "↑ Eldertree / ← Frosthold"},
		# (50,15) was unreachable — no cell within two tiles of it lets a body stand, so the sign could
		# never be read. (48,17) is the nearest standable cell, physics-verified.
		{"pos": Vector2(48, 17), "text": "→ Grimhollow / Dark Lands"},
		# Southern crossroads
		{"pos": Vector2(25, 40), "text": "↓ Sandrift / Desert"},
		{"pos": Vector2(40, 48), "text": "↓ Bridge / Portal South"},
		# Near bridge
		{"pos": Vector2(38, 52), "text": "← Desert  →Volcanic"},
		# Dragon cave warnings
		{"pos": Vector2(13, 9), "text": "⚠ Glacial Sanctum — Ice Dragon"},
		{"pos": Vector2(72, 14), "text": "⚠ Abyssal Hollow — Shadow Dragon"},
		{"pos": Vector2(8, 57), "text": "⚠ Stormspire — Lightning Dragon"},
		{"pos": Vector2(81, 51), "text": "⚠ Infernal Grotto — Fire Dragon"},
		# Ironhaven approach
		{"pos": Vector2(79, 57), "text": "→ Ironhaven Village"},
		# World portal signpost (appears regardless — context clue)
		{"pos": Vector2(88, 30), "text": "← World Portal  ⚙ Mundane Sprawl"},
		# Deep Sandrift: the only thing out here, and it is pointing at the only other thing out here.
		{"pos": Vector2(11, 65), "text": "↦ nothing this way (surveyed twice)"},
		# Scriptura and the Warren were the only two W1 destinations with a transition and NO sign
		# anywhere — and Scriptura holds the Guild scholar that world1_thirty_seven's step 2 needs.
		{"pos": Vector2(9, 26), "text": "← Scriptura Plaza · Scriptweaver's Guild"},
		# The source calls the Warren a "counter-intuitive side dungeon", so this names it without
		# pointing: the dragon caves get ⚠ and a direction, this gets ⚠ and a warning about itself.
		{"pos": Vector2(58, 32), "text": "⚠ The Backwards Warren — optional. It knows."},
	]
	for s in signs:
		if "Scriptura" in s["text"] and not _scriptura_road_is_open(_get_game_state()):
			continue  # no sign to a road that is not there yet
		var post = Signpost.new()
		post.sign_text = s["text"]
		post.position = Vector2(s["pos"].x * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, s["pos"].y * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2)
		add_child(post)


func _on_transition_triggered(target_map: String, spawn_point: String) -> void:
	# Dissolve effect for world-to-world portal transitions
	if "overworld" in target_map and _mode7:
		var ilm = get_tree().root.get_node_or_null("InputLockManager") if is_inside_tree() else null
		if ilm:
			ilm.push_lock("world_transition")
		await _mode7.play_dissolve_out()
		if ilm:
			ilm.pop_lock("world_transition")
	area_transition.emit(target_map, spawn_point)


func _on_battle_triggered(enemies: Array) -> void:
	print("[OVERWORLD] Re-emitting battle_triggered: %s" % [enemies])
	# NOTE: GameLoop expects (enemies, terrain) — pass terrain to match signature
	var terrain = _get_terrain_for_zone(_current_zone)
	battle_triggered.emit(enemies, terrain)


func _get_terrain_for_zone(zone: String) -> String:
	match zone:
		"forest": return "forest"
		"ice": return "ice"
		"swamp": return "swamp"
		"desert": return "desert"
		"volcanic": return "volcanic"
		"coast": return "coast"
		_: return "plains"


func _on_roaming_monster_touched(monster_id: String, _monster_types: Array, is_elite: bool = false) -> void:
	# GameLoop sets LoopState.BATTLE — no need for can_move
	battle_triggered.emit(_touch_group(MonsterSpawner.group_for_touch(monster_id, is_elite), get_node_or_null("/root/GameState")), _get_terrain_for_zone(_current_zone))


## The fight a touched roamer starts: the one rule's group, re-levelled to the story tier of the zone the player stands in.
## A new party meets the touched roamer without its extra copies.
func _touch_group(group: Array, gs: Object) -> Array:
	if MonsterSpawner.first_fight(gs):
		group = group.slice(0, 1)
	return EncounterSystem.tiered_group(str(_pool_id_map().get(_current_zone, "")), group, gs)


func _on_menu_requested() -> void:
	pass  # Handled by GameLoop


## Spawn player at a specific spawn point
func spawn_player_at(spawn_name: String) -> void:
	if spawn_points.has(spawn_name):
		player.teleport(spawn_points[spawn_name])
		player.reset_step_count()
		if spawn_name == NEW_GAME_SPAWN:
			player.current_direction = OverworldPlayerScript.Direction.LEFT
			player._update_sprite()


## Resume exploration after battle/menu
func resume() -> void:
	controller.resume_exploration()
	if monster_spawner:
		monster_spawner.set_enabled(true)


## Pause exploration
func pause() -> void:
	controller.pause_exploration()
	if monster_spawner:
		monster_spawner.set_enabled(false)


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

	_add_boundary_wall(bounds, Vector2(map_w / 2, edge_inset - wall_thickness / 2), Vector2(map_w + wall_thickness * 2, wall_thickness))
	_add_boundary_wall(bounds, Vector2(map_w / 2, map_h - edge_inset + wall_thickness / 2), Vector2(map_w + wall_thickness * 2, wall_thickness))
	_add_boundary_wall(bounds, Vector2(edge_inset - wall_thickness / 2, map_h / 2), Vector2(wall_thickness, map_h + wall_thickness * 2))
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
	return "overworld"
