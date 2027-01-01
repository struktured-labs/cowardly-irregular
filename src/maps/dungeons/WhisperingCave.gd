extends Node2D
class_name WhisperingCaveScene

## WhisperingCave - Multi-floor dungeon with Cave Rat King boss on Floor 6
## Progressive difficulty with floor-specific enemy pools

const TileGeneratorScript = preload("res://src/exploration/TileGenerator.gd")
const OverworldPlayerScript = preload("res://src/exploration/OverworldPlayer.gd")
const OverworldControllerScript = preload("res://src/exploration/OverworldController.gd")
const AreaTransitionScript = preload("res://src/exploration/AreaTransition.gd")

signal exploration_ready()
signal battle_triggered(enemies: Array)
signal area_transition(target_map: String, spawn_point: String)
signal floor_changed(new_floor: int)

## Map dimensions (in tiles)
const MAP_WIDTH: int = 25
const MAP_HEIGHT: int = 20
const TILE_SIZE: int = 32

## Floor state
var current_floor: int = 1
var boss_defeated: bool = false
var _transitioning: bool = false  # Prevent rapid re-triggering

## struktured 2026-10-07: the first cave now teaches the Zelda-style gates the W1 dragon
## caves require, so it needs the same duck-typed surface DungeonPuzzleLayer/DungeonMechanics
## read off a DragonCave -- cave_id for persistence keys, switch_effects for the floor-3
## lever, wrap_floors/portal_links/mirror_effects so the layers' generic code never crashes
## reaching for a knob this cave doesn't use.
var cave_id: String = "whispering_cave"
## Matches the hardcoded 1..6 range checks below -- a duck-typed cave_id now makes this
## cave visible to sweeps that probe every cave_id-bearing dungeon's total_floors (e.g.
## test_a_corrupt_saved_floor_never_survives_the_build).
var total_floors: int = 6
## Optional annex off floor 3. Not part of the main descent; the Cave Rat King stays on floor 6.
const SIDE_FLOOR: int = 7
const CAVE_ID := "whispering_cave"
## Floor 3 save crystal, west of the down-stair (same side as the lever) so reaching it does not recross the stair.
const SAVE_CRYSTAL_OFFSET := Vector2i(-2, 0)
const STAIR_TROPE_FLAG := "event_flag_cave_stair_trope"
const STAIR_TROPE_CHAT_ID := "event_chat_cave_stair_trope"
var switch_effects: Dictionary = {
	# Floor 3: opens the chokepoint at (11, 8) into the walk to the far up-stairs.
	"sw0": {"flip": [[11, 8]]},
}
var portal_links: Dictionary = {}
var mirror_effects: Dictionary = {}
var wrap_floors: Array[int] = []
var _puzzle_layer: DungeonPuzzleLayer = null
var _mechanics_layer: DungeonMechanics = null

## Scene components
var tile_map: TileMapLayer
var _deep_rock: DeepRock
var player: Node2D  # OverworldPlayer
var camera: Camera2D
var controller: Node  # OverworldController
var tile_generator: Node  # TileGenerator

## Area transitions
var transitions: Node2D

## Stair sprites
var stair_sprites: Node2D

## Spawn points
const DungeonLightingScript = preload("res://src/exploration/DungeonLighting.gd")

var lighting: DungeonLighting
var ambience: DungeonAmbience  # drips and crystal glints, as every DragonCave has had since .605
## Cells a sign or prop already claimed on this floor (Signpost.floor_spot).
var _sign_taken: Dictionary = {}
## Cells inside a placed signpost's DragonCave.SIGN_ROOM, which no later signpost may take.
var _sign_room: Dictionary = {}
var spawn_points: Dictionary = {}

## Floor layouts (U = stairs up, D = stairs down, B = boss)
var floor_layouts: Dictionary = {
	1: [  # Tutorial floor - entrance; up-stairs are across the floor in the west room
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"M.......................M",
		"M..MMMM......MMMM.......M",
		"M..M..........M.........M",
		"M..MU...T.....M.........M",
		"M..MMMMMMMMMMMM.........M",
		"M.......................M",
		"M......MMM...MMM........M",
		"M......M.......M........M",
		"M......M.......M........M",
		"M......M.......M........M",
		"M......MMM...MMM........M",
		"M.......................M",
		"M.......................M",
		"M...............T.......M",
		"M.......................M",
		"M.......................M",
		"M........DDDD...........M",
		"M........DDDD...........M",
		"MMMMMMMMMMMMMMMMMMMMMMMMM"
	],
	2: [  # Two rooms (both reachable); down-stair sits in the north hall, not in a doorway
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"M.......................M",
		"M.MMMMMMMM..D..MMMMMMMM.M",
		"M.M......M.....M.......MM",
		"M.M..T.............T...MM",
		"M.M......M.....M.......MM",
		"M.MMMMMMMM.....MMMMMMMM.M",
		"M.......................M",
		"M.......................M",
		"M.......................M",
		"M.......................M",
		"M.......................M",
		"M.......................M",
		"M.......................M",
		"M.................MM.MM.M",
		"M..................M.M..M",
		"M..................M.U..M",
		"M..................M.M..M",
		"M.................MM.MM.M",
		"MMMMMMMMMMMMMMMMMMMMMMMMM"
	],
	3: [  # Lever teaches the gate; side halls are open; annex stair (A) is optional; D is a spur
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"M.T....................UM",
		"M.MMMMMMMMMMMMMMMMMMMMMMM",
		"M.......................M",
		"M.MMMMMMMMMMMMMMMMMMMMMMM",
		"M......................AM",
		"M.MMMMMMMMMMMMMMMMMMMMMMM",
		"M.......................M",
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"M...........DMMMMMMMMMMMM",
		"MMMMMLMMMMMMMMMMMMMMMMMMM",
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"MMMMMMMMMMMMMMMMMMMMMMMMM"
	],
	4: [  # Key west of D, door east of D — the one intentional leave-and-return; U is a spur
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"M...........T...........M",
		"M.MMMMM.MMMMM.MMMMM.MMM.M",
		"M.MU..M.M...M.M...M...M.M",
		"M.MMM.M.M.M.M.M.M.MMM.M.M",
		"M.MMM.M.M.M.M.M.M.....M.M",
		"M.MMM...M.M...M.MMMMMMM.M",
		"M.MMMMMMM.MMMMM.........M",
		"MMMMMMMMMMMMMMMGMMMMMMMMM",
		"M.....D.................M",
		"MKMMMMMMMMMMMMMMMMMMMMMMM",
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"MMMMMMMMMMMMMMMMMMMMMMMMM"
	],
	5: [  # Forced gauntlet: outer walk, inner approach, heart chamber (Tally Wall), up-stair spur
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"MD......................M",
		"MMMMMMMMMMMMMMMMMMMMMMM.M",
		"MMMMMMMMMMMMMMMMMMMMMMM.M",
		"MMMMMMMMMMMMMMMMMMMMMMM.M",
		"MMMMMMMMMMMMMMMMMMMMMMM.M",
		"MMMMMMMMMMMMMMMMMMMMMMM.M",
		"MMMMMMMMMMMMMMMMUMMMMMM.M",
		"MMMMMMMMM........MMMMMM.M",
		"MMMMMMMMM..T..MMMMMMMMM.M",
		"MMMMMMMMM.......MMMMMMM.M",
		"MMMMMMMMMMMMMMM.MMMMMMM.M",
		"MMMMMMMMMMMMMMM.MMMMMMM.M",
		"MMMMMMMMMMMMMMM.MMMMMMM.M",
		"MMMMMMMMMMMMMMM.MMMMMMM.M",
		"MMMMMMMMMMMMMMM.MMMMMMM.M",
		"M...............MMMMMMM.M",
		"M.MMMMMMMMMMMMMMMMMMMMM.M",
		"M.......................M",
		"MMMMMMMMMMMMMMMMMMMMMMMMM"
	],
	6: [  # Boss arena — Cave Rat King stays here; layout unchanged
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"M.......................M",
		"M.......................M",
		"M.......................M",
		"M.....MMMMM.MMMMM.......M",
		"M.....M.........M.......M",
		"M.....M.........M.......M",
		"M.........B.............M",
		"M.....M.........M.......M",
		"M.....M.........M.......M",
		"M.....MMMMM.MMMMM.......M",
		"M.......................M",
		"M.......................M",
		"M.......................M",
		"M.......................M",
		"M.......................M",
		"M..........D............M",
		"M.......................M",
		"M.......................M",
		"MMMMMMMMMMMMMMMMMMMMMMMMM"
	],
	7: [  # Optional annex off floor 3 (A). Skippable; no random encounters; relic at T
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"MMMMMMMMAMMMMMMMMMMMMMMMM",
		"MMMMMMMM.MMMMMMMMMMMMMMMM",
		"MMMMMMMM..........MMMMMMM",
		"MMMMMMMMMMMMMMMMM.MMMMMMM",
		"MMMMMMMM..........MMMMMMM",
		"MMMMMMMM.MMMMMMMMMMMMMMMM",
		"MMMMMMMM......TMMMMMMMMMM",
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"MMMMMMMMMMMMMMMMMMMMMMMMM",
		"MMMMMMMMMMMMMMMMMMMMMMMMM"
	]
}

var floor_spawn_points: Dictionary = {
	1: {"entrance": Vector2(12, 14)},
	2: {"down_stairs": Vector2(12, 4)},
	3: {"down_stairs": Vector2(11, 9)},
	4: {"down_stairs": Vector2(6, 10)},
	5: {"down_stairs": Vector2(8, 10)},
	6: {"down_stairs": Vector2(11, 16)},
	7: {"entrance": Vector2(12, 4)}  # without one the first open cell was the stair, and it carried the party straight back to floor 3
}


func _ready() -> void:
	# Dungeons are never Mode 7 — clear the static so the overworld boost cannot leak in.
	Mode7Overlay.is_active = false
	Mode7Overlay.camera_angle = 0.0  # Defense-in-depth: OverworldPlayer reads this UNCONDITIONALLY, so a leaked non-zero angle would rotate dungeon movement.
	_setup_scene()

	# Load boss defeated state BEFORE generating map (so boss trigger is set correctly)
	_load_boss_state()

	# Restore floor from save. Without this, a player who quits on floor
	# 5 reloads on floor 1 and has to re-descend — the cave doesn't
	# survive save/load. GameLoop's _current_cave_floor handles in-session
	# battle re-entry; this handles full save/load cycles.
	## A battle return rebuilds the cave on the floor the fight started on; neither the saved key nor the boss-cleared reset may move it.
	var restoring: bool = has_meta("restoring_floor")
	if not restoring and GameState and GameState.game_constants.has("whispering_cave_floor"):
		var saved_floor: int = int(GameState.game_constants["whispering_cave_floor"])
		if saved_floor >= 1 and saved_floor <= SIDE_FLOOR:
			current_floor = saved_floor
	## Tick 153: if the Cave Rat King is already dead, reset the
	## saved floor to 1 so re-entering doesn't drop the player in
	## the empty floor-6 boss room. Same UX rationale as the
	## DragonCave base — completed dungeons re-entry from floor 1.
	if not restoring and boss_defeated and current_floor != 1 and GameState:
		current_floor = 1
		GameState.game_constants["whispering_cave_floor"] = 1

	_generate_map_for_floor(current_floor)
	_setup_player()
	_setup_camera()
	_setup_controller()

	# Start cave music
	if SoundManager:
		SoundManager.play_area_music(_get_music_area_id())

	exploration_ready.emit()


## GameLoop asks the scene for its bed (_derive_current_scene_music_key); without this it answered "overworld", so ending an autogrind here played the field bed underground.
func _get_music_area_id() -> String:
	return "cave"


func _setup_scene() -> void:
	# The Whispering Cave extends Node2D rather than DragonCave, so it inherited none of the
	# dungeon lighting rig -- and it is the FIRST cave in the game. Measured 2026-09-09: every
	# other dungeon builds a Lighting node with 4-6 torches and a cave ambient; this one built
	# neither, so the tutorial dungeon was the one flat-lit room in a game where every later
	# cave has atmosphere.
	_setup_lighting()
	ambience = DungeonAmbience.new()
	ambience.name = "Ambience"
	add_child(ambience)

	tile_generator = TileGeneratorScript.new()
	add_child(tile_generator)

	# Create TileMapLayer
	tile_map = TileMapLayer.new()
	tile_map.name = "TileMap"
	tile_map.tile_set = tile_generator.create_tileset()
	add_child(tile_map)

	_deep_rock = DeepRock.new()
	_deep_rock.name = "DeepRock"
	add_child(_deep_rock)

	# Create transitions container
	transitions = Node2D.new()
	transitions.name = "Transitions"
	add_child(transitions)

	# Create stair sprites container
	stair_sprites = Node2D.new()
	stair_sprites.name = "StairSprites"
	add_child(stair_sprites)

	# Same reusable layers DragonCave wires -- floor 3's lever and floor 4's key/door ride them.
	_puzzle_layer = DungeonPuzzleLayer.new()
	_puzzle_layer.name = "PuzzleLayer"
	add_child(_puzzle_layer)
	_puzzle_layer.attach(self)

	_mechanics_layer = DungeonMechanics.new()
	_mechanics_layer.name = "MechanicsLayer"
	add_child(_mechanics_layer)
	_mechanics_layer.attach(self)


func _generate_map_for_floor(floor_num: int) -> void:
	"""Generate map for specific floor"""
	spawn_points.clear()

	var map_data = floor_layouts.get(floor_num, floor_layouts[1])

	# Convert map_data to tiles
	for y in range(MAP_HEIGHT):
		var row = map_data[y] if y < map_data.size() else ""
		for x in range(MAP_WIDTH):
			var char = row[x] if x < row.length() else "M"
			var tile_type = _char_to_tile_type(char)
			var atlas_coords = _get_atlas_coords(tile_type)
			tile_map.set_cell(Vector2i(x, y), 0, atlas_coords)

			# Mark special locations
			if char == "U":  # Stairs up
				spawn_points["stairs_up"] = Vector2(x * TILE_SIZE + TILE_SIZE / 2, y * TILE_SIZE + TILE_SIZE / 2)
			elif char == "D":  # Stairs down / exit
				spawn_points["stairs_down"] = Vector2(x * TILE_SIZE + TILE_SIZE / 2, y * TILE_SIZE + TILE_SIZE / 2)
			elif char == "T":  # Treasure
				var key = "treasure_%d" % spawn_points.size()
				spawn_points[key] = Vector2(x * TILE_SIZE + TILE_SIZE / 2, y * TILE_SIZE + TILE_SIZE / 2)
			elif char == "B":  # Boss
				spawn_points["boss"] = Vector2(x * TILE_SIZE + TILE_SIZE / 2, y * TILE_SIZE + TILE_SIZE / 2)
			elif char == "A":  # Side / annex stair (not the main descent)
				spawn_points["stairs_side"] = Vector2(x * TILE_SIZE + TILE_SIZE / 2, y * TILE_SIZE + TILE_SIZE / 2)

	# Set default spawn for this floor
	var authored := Vector2(-1, -1)
	var spec: Dictionary = floor_spawn_points.get(floor_num, {})
	if spec.has("entrance"):
		authored = spec["entrance"]
	spawn_points["default"] = DragonCave.entrance_spawn_px(map_data, authored, MAP_WIDTH, MAP_HEIGHT, TILE_SIZE, Vector2(12, 14))

	# Setup transitions for this floor
	if _deep_rock:
		_deep_rock.rebuild(map_data, Vector2i(MAP_WIDTH, MAP_HEIGHT))
	_place_torches()
	if ambience:
		ambience.rebuild_for_floor(map_data, MAP_WIDTH, MAP_HEIGHT, "cave", 4000 + floor_num)
	_setup_transitions_for_floor(floor_num)

	# Add visual markers for stairs
	_add_stair_visuals()

	if _puzzle_layer:
		_puzzle_layer.rebuild_floor(floor_num)
	if _mechanics_layer:
		_mechanics_layer.rebuild_floor(floor_num)


func _char_to_tile_type(char: String) -> int:
	match char:
		"M": return TileGeneratorScript.TileType.CAVE_WALL  # Cave walls (rocky, atmospheric)
		".": return TileGeneratorScript.TileType.CAVE_FLOOR  # Cave floor (dark stone)
		"T": return TileGeneratorScript.TileType.CAVE_FLOOR  # Treasure (floor)
		"B": return TileGeneratorScript.TileType.CAVE_FLOOR  # Boss (floor)
		"U": return TileGeneratorScript.TileType.CAVE_FLOOR  # Stairs up (floor)
		"D": return TileGeneratorScript.TileType.CAVE_FLOOR  # Stairs down (floor)
		"A": return TileGeneratorScript.TileType.CAVE_FLOOR  # Annex stair (floor)
		"X": return TileGeneratorScript.TileType.CAVE_FLOOR  # Exit (floor)
		# DungeonPuzzleLayer vocabulary: pressure plate S, lever L -- floor, same as DragonCave.
		"S", "L": return TileGeneratorScript.TileType.CAVE_FLOOR
		# DungeonMechanics vocabulary: K/Q resource pickups are floor; G/Z locks render as wall
		# until opened, when the mechanics layer flips the specific cell via tile_map.set_cell.
		"K", "Q": return TileGeneratorScript.TileType.CAVE_FLOOR
		"G", "Z": return TileGeneratorScript.TileType.CAVE_WALL
		_: return TileGeneratorScript.TileType.CAVE_FLOOR


func _get_atlas_coords(tile_type: int) -> Vector2i:
	# Map tile types to atlas coordinates (5-column layout)
	var tile_id = TileGeneratorScript.get_tile_id(tile_type)
	return Vector2i(tile_id % 5, tile_id / 5)


## struktured 2026-10-07: floor 3 teaches the lever, floor 4 teaches the key-and-door --
## gently, in the game's own dry comic voice, beside the thing it's talking about.
const _LORE := {
	3: [
		{"pos": Vector2(5, 9), "text": "A lever. Levers are for pulling. This is the whole tutorial."},
		{"pos": Vector2(3, 5), "text": "A stair that does not go to the king. Some treasures are like that."},
	],
	4: [
		{"pos": Vector2(1, 9), "text": "A key. It opens a door. You are growing up so fast."},
	],
	7: [
		{"pos": Vector2(8, 3), "text": "The drip that made this bead has been working longer than the crown has."},
	],
}


func _setup_transitions_for_floor(floor_num: int) -> void:
	"""Setup area transitions for current floor"""
	# Clear existing transitions
	for child in transitions.get_children():
		child.queue_free()

	_sign_taken = Signpost.taken_by_spawns(spawn_points, TILE_SIZE)
	# Reading a sign in a stair or exit halo carries the party off mid-read; the chests already keep out (.948 rule).
	_sign_taken.merge(Signpost.trigger_halo(spawn_points, TILE_SIZE, Signpost.TOUCH_SPAWNS))
	_sign_taken.merge(prop_room(floor_num))
	_sign_room = {}
	for entry in (_LORE.get(floor_num, []) as Array):
		var sign := Signpost.new()
		sign.sign_text = str(entry["text"])
		var kept := _sign_taken.duplicate()
		kept.merge(_sign_room)
		# At 200% floor 3's lever caption reached the crystal five cells along the one-wide corridor.
		kept.merge(DragonCave.caption_reach(sign.sign_text, [save_crystal_cell(floor_num)] if save_crystal_cell(floor_num).x >= 0 else []))
		sign.position = Signpost.floor_spot(floor_layouts.get(floor_num, floor_layouts[1]), Vector2i(entry["pos"] as Vector2), TILE_SIZE, kept)
		_sign_taken[Vector2i(sign.position / TILE_SIZE)] = true
		_sign_room.merge(room_around(Vector2i(sign.position / TILE_SIZE)))
		transitions.add_child(sign)
	_place_stair_signs(floor_num)

	# Place treasure chest per floor (progressively better loot)
	_place_floor_treasure(floor_num)

	# The Warden's tally wall (world1_thirty_seven giver) — floor 5's spiral
	# heart, beside the treasure chamber. First approach plays the Warden
	# encounter cutscene; after that the wall offers the quest.
	if floor_num == 5:
		var TallyWallScript = load("res://src/exploration/TallyWall.gd")
		if TallyWallScript:
			var wall = TallyWallScript.new()
			wall.position = Vector2(TALLY_WALL_CELL.x * TILE_SIZE + TILE_SIZE / 2, TALLY_WALL_CELL.y * TILE_SIZE)
			transitions.add_child(wall)

	# Save crystal on floor 3 (midway rest point)
	if floor_num == 3:
		var save_pt = SavePoint.new()
		save_pt.position = (Vector2(save_crystal_cell(floor_num)) + Vector2(0.5, 0.5)) * TILE_SIZE
		save_pt.save_requested.connect(func():
			if SaveSystem and SaveSystem.has_method("quick_save"):
				SaveSystem.quick_save()
				print("[SAVE] Quick save in Whispering Cave floor 3")
		)
		transitions.add_child(save_pt)

	# Stairs up — plain Area2D sensor at unified 48x48 (same latch-spend fix as DragonCave; ultracode audit defect #9)
	if spawn_points.has("stairs_up"):
		var up_trans = Area2D.new()
		up_trans.name = "StairsUp"
		up_trans.position = spawn_points["stairs_up"]
		_setup_transition_collision(up_trans, InteractGeometry.STAIRS_BOX)
		up_trans.body_entered.connect(_on_stairs_up_entered)
		transitions.add_child(up_trans)

	# Stairs down / exit — floor 1 keeps the real AreaTransition (overworld warp); inter-floor descent is a plain 48x48 sensor
	if spawn_points.has("stairs_down"):
		if floor_num == 1:
			var exit_trans = AreaTransitionScript.new()
			exit_trans.name = "StairsDown"
			exit_trans.require_interaction = false
			exit_trans.position = spawn_points["stairs_down"]
			_setup_transition_collision(exit_trans, InteractGeometry.STAIRS_BOX)
			exit_trans.target_map = "overworld"
			exit_trans.target_spawn = "cave_entrance"
			exit_trans.transition_triggered.connect(_on_transition_triggered)
			transitions.add_child(exit_trans)
		else:
			var down_trans = Area2D.new()
			down_trans.name = "StairsDown"
			down_trans.position = spawn_points["stairs_down"]
			_setup_transition_collision(down_trans, InteractGeometry.STAIRS_BOX)
			down_trans.body_entered.connect(_on_stairs_down_entered)
			transitions.add_child(down_trans)

	# Optional annex stair (A) — floor 3 to the side floor and back. Distinct from U/D so the main descent is unchanged.
	if spawn_points.has("stairs_side"):
		var side_trans = Area2D.new()
		side_trans.name = "StairsSide"
		side_trans.position = spawn_points["stairs_side"]
		_setup_transition_collision(side_trans, InteractGeometry.STAIRS_BOX)
		side_trans.body_entered.connect(_on_stairs_side_entered)
		transitions.add_child(side_trans)

	# Boss trigger on floor 6
	if floor_num == 6:
		print("[BOSS] Floor 6 - boss_defeated: %s, has boss spawn: %s" % [boss_defeated, spawn_points.has("boss")])
		if spawn_points.has("boss"):
			print("[BOSS] Boss spawn point at: %s" % spawn_points["boss"])
		if spawn_points.has("boss") and not boss_defeated:
			var BossTriggerScript = load("res://src/maps/dungeons/BossTrigger.gd")
			var boss_area = BossTriggerScript.new()
			boss_area.name = "BossTrigger"
			boss_area.boss_for_log = "cave_rat_king"
			boss_area.position = spawn_points["boss"]
			boss_area.cave_ref = self
			_setup_transition_collision(boss_area, Vector2(TILE_SIZE * 2, TILE_SIZE * 2))
			transitions.add_child(boss_area)
			print("[BOSS] Cave Rat King boss trigger created at %s (global: %s)" % [boss_area.position, boss_area.global_position])
			print("[BOSS] Boss collision - layer: %d, mask: %d, monitoring: %s, monitorable: %s" % [boss_area.collision_layer, boss_area.collision_mask, boss_area.monitoring, boss_area.monitorable])
			print("[BOSS] Walk to position %s and press A to fight!" % spawn_points["boss"])
		elif boss_defeated:
			var way_out := DragonCave.way_out_beside_the_stair(floor_layouts[floor_num], spawn_points, _sign_taken, TILE_SIZE, "overworld", "cave_entrance")
			_setup_transition_collision(way_out, InteractGeometry.STAIRS_BOX)
			way_out.transition_triggered.connect(_on_transition_triggered)
			transitions.add_child(way_out)


## Every other dungeon names its floor and says where each stair leads; the first one, where people learn dungeons, said nothing.
func stair_sign_texts(floor_num: int) -> Dictionary:
	var out := {"default": "Whispering Cave · the annex" if floor_num == SIDE_FLOOR else "Whispering Cave · Floor %d / %d" % [floor_num, total_floors]}
	if spawn_points.has("stairs_up"):
		if floor_num == total_floors - 1:
			out["stairs_up"] = "▲ Floor %d · way out" % total_floors if boss_defeated else "▲ The Rat King ⚠"
		else:
			out["stairs_up"] = "▲ Floor %d" % (floor_num + 1)
	if spawn_points.has("stairs_down"):
		out["stairs_down"] = "▼ Exit" if floor_num == 1 else "▼ Floor %d" % (floor_num - 1)
	if spawn_points.has("stairs_side"):
		out["stairs_side"] = "◀ Floor 3" if floor_num == SIDE_FLOOR else "▶ The annex"  # the annex's only way out, and floor 3's way in
	return out


## A stair sign stands this many cells clear of every stair, so a scene that starts on arrival has room to set the party down.
const ARRIVAL_ROOM := 3
## Floor 5's tally wall (the Warden's quest giver): its marks fill its row and the next, its "Examine" prompt the row above.
const TALLY_WALL_CELL := Vector2i(11, 9)


## Cells a pressable prop and its prompt stand in, so no sign is placed over them (the Rat King's sign hid the wall's prompt).
static func prop_room(floor_num: int) -> Dictionary:
	var out := {}
	if floor_num == 5:
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				out[TALLY_WALL_CELL + Vector2i(dx, dy)] = true
	return out


## A stair's sign stands on the free floor cell nearest the stair BY WALKING, so it is that stair's sign and not one in the next corridor; (-1, -1) when none.
static func nearest_sign_cell(rows: Array, stair: Vector2i, taken: Dictionary) -> Vector2i:
	var seen := {stair: true}
	var todo: Array[Vector2i] = [stair]
	while not todo.is_empty():
		var c: Vector2i = todo.pop_front()
		if c != stair and str(rows[c.y])[c.x] in Signpost.SIGN_GROUND and not taken.has(c):
			return c
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = c + d
			if seen.has(n) or n.y < 0 or n.y >= rows.size() or n.x < 0 or n.x >= str(rows[n.y]).length():
				continue
			seen[n] = true
			if not (str(rows[n.y])[n.x] in "MGl"):
				todo.append(n)
	return Vector2i(-1, -1)


func _place_stair_signs(floor_num: int) -> void:
	var rows: Array = floor_layouts.get(floor_num, floor_layouts[1])
	var said := stair_sign_texts(floor_num)
	var clear := _sign_taken.duplicate()
	clear.merge(_sign_room)
	# A stair sign keeps out of the crystal's room: in floor 3's one-wide corridor its caption crossed the crystal.
	var crystal := save_crystal_cell(floor_num)
	if crystal.x >= 0:
		clear.merge(room_around(crystal))
	for key in ["stairs_up", "stairs_down", "stairs_side"]:
		if spawn_points.has(key):
			var at := Vector2i(Vector2(spawn_points[key]) / TILE_SIZE)
			for dy in range(-ARRIVAL_ROOM, ARRIVAL_ROOM + 1):
				for dx in range(-ARRIVAL_ROOM, ARRIVAL_ROOM + 1):
					clear[at + Vector2i(dx, dy)] = true
	for key in said:
		var sign := Signpost.new()
		sign.sign_text = said[key]
		var at := Vector2i(Vector2(spawn_points[key]) / TILE_SIZE)
		var walk := Vector2i(-1, -1) if key == "default" else nearest_sign_cell(rows, at, clear)
		if walk.x >= 0:
			clear[walk] = true
			sign.position = (Vector2(walk) + Vector2(0.5, 0.5)) * TILE_SIZE
		else:
			sign.position = Signpost.floor_spot(rows, at + Vector2i(0, -1), TILE_SIZE, clear)
		var cell := Vector2i(sign.position / TILE_SIZE)
		_sign_taken[cell] = true
		_sign_room.merge(room_around(cell))
		clear.merge(room_around(cell))
		transitions.add_child(sign)


## The floor's save crystal cell, or (-1, -1) on a floor without one; the crystal and the stair signs both read it.
func save_crystal_cell(floor_num: int) -> Vector2i:
	if floor_num != 3:
		return Vector2i(-1, -1)
	var stair: Vector2 = spawn_points.get("stairs_down", Vector2(5 * TILE_SIZE, 8 * TILE_SIZE))
	return Vector2i(stair / TILE_SIZE) + SAVE_CRYSTAL_OFFSET


## The cells a signpost at `cell` keeps clear of other signposts: its words rise over the posts above it.
static func room_around(cell: Vector2i) -> Dictionary:
	var out := {}
	for dy in range(-DragonCave.SIGN_ROOM.y, DragonCave.SIGN_ROOM.y + 1):
		for dx in range(-DragonCave.SIGN_ROOM.x, DragonCave.SIGN_ROOM.x + 1):
			out[cell + Vector2i(dx, dy)] = true
	return out


func _add_stair_visuals() -> void:
	"""Add visual markers for stairs"""
	# Clear existing stair sprites
	for child in stair_sprites.get_children():
		child.queue_free()

	# Stairs up marker
	if spawn_points.has("stairs_up"):
		var up_marker = _create_stair_marker(spawn_points["stairs_up"], true)
		stair_sprites.add_child(up_marker)

	# Stairs down marker
	if spawn_points.has("stairs_down"):
		var down_marker = _create_stair_marker(spawn_points["stairs_down"], false)
		stair_sprites.add_child(down_marker)

	if spawn_points.has("stairs_side"):
		var side_marker = _create_stair_marker(spawn_points["stairs_side"], false)
		# Teal diamond — clearly not the up/down descent to the Rat King.
		for child in side_marker.get_children():
			if child is ColorRect:
				child.color = Color(0.2, 0.55, 0.55, 0.75)
			elif child is Label:
				child.text = "◆"
		stair_sprites.add_child(side_marker)

	# Boss marker on floor 6 (if boss not defeated)
	if current_floor == 6 and spawn_points.has("boss") and not boss_defeated:
		var boss_marker = _create_boss_marker(spawn_points["boss"])
		stair_sprites.add_child(boss_marker)


## A marker glyph is centred on its tile; a fixed (-8,-12) offset left the 24 px arrow's box hanging below it.
func _center_label_on_tile(label: Label) -> void:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	label.grow_vertical = Control.GROW_DIRECTION_BOTH
	label.position = Vector2(-TILE_SIZE / 2.0, -TILE_SIZE / 2.0)
	label.size = Vector2(TILE_SIZE, TILE_SIZE)


func _create_stair_marker(pos: Vector2, is_up: bool) -> Node2D:
	"""Create a visual marker for stairs"""
	var marker = Node2D.new()
	marker.position = pos

	# Background tile with different color
	var bg = ColorRect.new()
	bg.size = Vector2(TILE_SIZE, TILE_SIZE)
	bg.position = Vector2(-TILE_SIZE/2, -TILE_SIZE/2)
	bg.color = Color(0.3, 0.4, 0.5, 0.7) if is_up else Color(0.5, 0.4, 0.3, 0.7)
	marker.add_child(bg)

	# Arrow indicator
	var label = Label.new()
	label.text = "▲" if is_up else "▼"
	_center_label_on_tile(label)
	label.add_theme_font_size_override("font_size", 24)
	label.add_theme_color_override("font_color", Color.WHITE)
	marker.add_child(label)

	# Pulsing animation - bind to marker so it gets cleaned up when marker is freed
	marker.ready.connect(func():
		var tween = marker.create_tween()
		tween.set_loops()
		tween.tween_property(label, "modulate:a", 0.5, 0.8)
		tween.tween_property(label, "modulate:a", 1.0, 0.8)
	)

	return marker


func _create_boss_marker(pos: Vector2) -> Node2D:
	"""Create a visual marker for the boss"""
	var marker = Node2D.new()
	marker.name = "BossMarker"
	marker.position = pos

	## struktured 2026-09-06: "I want bosses to not be labeld as a 'B' tile any longer lets get a sprite there".
	## The sprite is the boss's OWN battle idle frame, so what stalks the map is what you fight.
	var tex := HybridSpriteLoader.monster_frame_texture("cave_rat_king")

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
		spr.flip_h = HybridSpriteLoader.monster_faces_party("cave_rat_king", tex.region.size.y <= 128.0)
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
	# Set collision layers for interaction
	trans.collision_layer = 4  # Interactable layer
	trans.collision_mask = 2   # Detect player
	trans.monitoring = true
	trans.monitorable = true

	var collision = CollisionShape2D.new()
	var shape = RectangleShape2D.new()
	shape.size = size
	collision.shape = shape
	trans.add_child(collision)


func _on_stairs_up_entered(body: Node2D) -> void:
	"""Player entered stairs up - transition to next floor"""
	if body.has_method("set_can_move") and not _transitioning:
		_transition_to_floor(current_floor + 1, "up")


func _on_stairs_down_entered(body: Node2D) -> void:
	"""Player entered stairs down - transition to previous floor"""
	if body.has_method("set_can_move") and not _transitioning:
		_transition_to_floor(current_floor - 1, "down")


func _on_stairs_side_entered(body: Node2D) -> void:
	"""Annex stair: floor 3 <-> side floor. Never part of the main descent."""
	if body.has_method("set_can_move") and not _transitioning:
		var dest: int = SIDE_FLOOR if current_floor != SIDE_FLOOR else 3
		_transition_to_floor(dest, "side")


func _transition_to_floor(target_floor: int, direction: String = "") -> void:
	"""Transition to a different floor"""
	if target_floor < 1 or target_floor > SIDE_FLOOR:
		return
	if target_floor > total_floors and target_floor != SIDE_FLOOR:
		return

	# Set transition lock
	_transitioning = true

	# Disable player movement immediately
	if player and player.has_method("set_can_move"):
		player.set_can_move(false)

	# Fade out
	controller.pause_exploration()
	# A stair's body_entered runs inside the physics step, where the new floor's areas are refused.
	if Engine.is_in_physics_frame():
		await get_tree().process_frame

	# Update floor
	if direction != "side":  # a look into the annex is not a crossing of floor 3
		DragonCave.remember_walked(CAVE_ID, current_floor)
	current_floor = target_floor
	# Quest-tracking flag — set once the player descends past floor 2.
	if current_floor >= 3 and GameState:
		GameState.game_constants["reached_cave_floor_3"] = true
	# Persist current floor so save/load restores deep-in-cave progress.
	if GameState:
		GameState.game_constants["whispering_cave_floor"] = current_floor

	# Clear and regenerate map
	tile_map.clear()
	_generate_map_for_floor(current_floor)

	# Update encounter settings
	_update_floor_encounters(current_floor)

	# Spawn player at appropriate stairs based on direction
	var spawn_key = "default"
	if direction == "up":
		# Going up: spawn at stairs_down of new floor (away from up stairs)
		spawn_key = "stairs_down"
	elif direction == "down":
		# Going down: spawn at stairs_up of new floor (away from down stairs)
		# For floor 1, there are no up stairs, so use default/entrance
		if target_floor == 1:
			spawn_key = "entrance"
		else:
			spawn_key = "stairs_up"
	elif direction == "side":
		spawn_key = "stairs_side"

	if spawn_points.has(spawn_key):
		player.teleport(spawn_points[spawn_key])
	else:
		# Fallback to default
		player.teleport(spawn_points.get("default", Vector2(400, 400)))

	player.reset_step_count()
	# The camera is already current, so a stair teleport otherwise keeps smoothing in from the stair you left.
	if camera:
		camera.reset_smoothing()

	# Re-enable player movement after a short delay
	await get_tree().create_timer(0.3).timeout
	if player and player.has_method("set_can_move"):
		player.set_can_move(true)

	# Fade in
	controller.resume_exploration()
	if direction == "up" and current_floor == 4:
		_maybe_play_stair_trope_chat()
	floor_changed.emit(current_floor)

	DebugLogOverlay.log("[CAVE] Floor %d" % current_floor)

	# Release transition lock after additional delay (prevent immediate re-trigger)
	await get_tree().create_timer(0.5).timeout
	_transitioning = false


func _update_floor_encounters(floor: int) -> void:
	"""Update encounter rate and enemy pool for floor"""
	var base_rate = 0.05
	var encounter_rate = base_rate + (floor - 1) * 0.01  # 0.05 -> 0.10
	var enemy_pool_id = "cave_floor_%d" % floor

	# Floor 5's gauntlet is much longer than the old 17-tile inner path. Hold the rate at
	# floor-1's 5% so the extra walk adds about 2-3 fights, not a grind into the Rat King.
	if floor == 5:
		encounter_rate = 0.05
		enemy_pool_id = "cave_floor_5"
	if DragonCave.has_walked(CAVE_ID, floor):
		encounter_rate *= DragonCave.WALKED_RATE

	# Floor 6 is boss-only - no random encounters
	# The annex is skippable and must not change main-path EXP; no random fights there.
	var is_boss_floor = (floor == 6)
	var is_side_floor = (floor == SIDE_FLOOR)
	if is_boss_floor or is_side_floor:
		encounter_rate = 0.0
		controller.encounter_enabled = false
		if is_side_floor:
			enemy_pool_id = "cave_floor_6"  # empty pool; encounters are off anyway
	else:
		controller.encounter_enabled = true

	controller.set_area_config("whispering_cave_f%d" % floor, is_boss_floor, encounter_rate, [])
	controller.set_enemy_pool(enemy_pool_id)
	controller.current_area_id = "whispering_cave_f%d" % floor
	if EncounterSystem and EncounterSystem.has_method("set_dungeon_depth"):
		EncounterSystem.set_dungeon_depth("whispering_cave", floor)

	DebugLogOverlay.log("[CAVE] Encounters: rate=%.0f%%, pool=%s" % [encounter_rate * 100, enemy_pool_id])




func _trigger_boss_battle() -> void:
	"""Start the Cave Rat King boss battle"""
	controller.pause_exploration()

	# Register pending boss defeat — GameLoop._on_battle_ended applies these
	# flags on victory. Without this, the cave instance gets freed by
	# _return_to_exploration before any defeat handler can fire, so the
	# Rat King flag silently never gets set.
	# Rat King is mid-boss — only reveals Castle Harmonia portal, no W2 unlock.
	# 'constants' also back-fills the prereq flags that the boss fight
	# logically implies: you cannot reach the rat king without descending
	# past floor 2 AND triggering the chapter-3 cave intro cutscene. The
	# normal setters (in _change_floor / _get_pending_story_cutscene) cover
	# fresh playthroughs; back-fill catches saves that predate either
	# setter so the quest log doesn't stay yellow forever.
	# Tick 106: removed the "defeat_cutscene" key — it was never read by
	# any spec consumer (GameLoop._apply_pending_boss_defeat ignores it).
	# The world1_rat_king_defeat cutscene plays via
	# GameLoop._get_pending_story_cutscene's gate on
	# cutscene_flag_rat_king_defeated in whispering_cave.
	GameState.pending_boss_defeat = {
		"story_flags": ["rat_king_defeated"],
		"constants": [
			"cutscene_flag_rat_king_defeated",
			"reached_cave_floor_3",
			"cutscene_flag_chapter3_complete",
		],
		"dungeon_flag": "cave_rat_king_defeated",
	}

	# Play boss intro cutscene, then trigger battle
	var director = CutsceneDirector.new()
	add_child(director)
	_play_rat_king_intro(director)


## Exploration is already paused: a cutscene that never starts (refused, or its JSON will not load) never finishes, so fight now.
func _play_rat_king_intro(director: Node) -> void:
	director.cutscene_finished.connect(func(_id: String):
		director.queue_free()
		GameState.boss_intro_cutscene_for = "cave_rat_king"
		battle_triggered.emit(["cave_rat_king"])
	, CONNECT_ONE_SHOT)
	director.play_cutscene("world1_rat_king_intro")
	if not director.is_active():
		push_warning("[CAVE] the Rat King's intro cutscene did not start; going straight to the fight, which speaks his intro instead")
		director.queue_free()
		battle_triggered.emit(["cave_rat_king"])


func _floor_4_key_is_collected() -> bool:
	if _mechanics_layer != null:
		var pickups: Array = DungeonMechanics.scan_pickups(floor_layouts)
		for pk in pickups:
			if int(pk.get("floor", 0)) == 4 and str(pk.get("resource", "")) == "key":
				var pid := str(pk.get("id", ""))
				if pid != "" and bool(_mechanics_layer._collected.get(pid, false)):
					return true
	if GameState and GameState.game_constants is Dictionary:
		var mech: Variant = GameState.game_constants.get("whispering_cave_mechanics", {})
		if mech is Dictionary:
			var collected: Variant = (mech as Dictionary).get("collected", [])
			if collected is Array:
				var pickups2: Array = DungeonMechanics.scan_pickups(floor_layouts)
				for pk2 in pickups2:
					if int(pk2.get("floor", 0)) == 4 and str(pk2.get("resource", "")) == "key":
						if str(pk2.get("id", "")) in collected:
							return true
	return false


func _maybe_play_stair_trope_chat() -> void:
	## Fires once the player returns to floor 4 from below with the key already in hand —
	## the moment the leave-and-come-back gimmick lands. cowir-story owns the final lines.
	if current_floor != 4:
		return
	if GameState and GameState.game_constants is Dictionary and bool(GameState.game_constants.get(STAIR_TROPE_FLAG, false)):
		return
	if not _floor_4_key_is_collected():
		return
	# The chat is also a party-chat unlock: write it through fire_event_flag
	# so the wiring / flag-graph audits can see the emitter (same pattern
	# as FirstDungeonLoot).
	if PartyChatSystem:
		PartyChatSystem.mark_viewed(STAIR_TROPE_CHAT_ID)  # it plays itself, so it is never NEW in the list and raises no unlock toast
		PartyChatSystem.fire_event_flag("event_flag_cave_stair_trope")
	elif GameState and GameState.game_constants is Dictionary:
		GameState.game_constants[STAIR_TROPE_FLAG] = true
	_play_stair_trope_chat()


func _play_stair_trope_chat() -> void:
	var director = null
	var game_loop = get_node_or_null("/root/GameLoop")
	if game_loop and game_loop.has_method("get_cutscene_director"):
		director = game_loop.get_cutscene_director()
	var created := false
	if director == null or not director.has_method("play_cutscene"):
		director = CutsceneDirector.new()
		add_child(director)
		created = true
	if created:
		director.cutscene_finished.connect(func(_id: String):
			if is_instance_valid(director):
				director.queue_free()
		, CONNECT_ONE_SHOT)
	director.play_cutscene(STAIR_TROPE_CHAT_ID)


func _place_floor_treasure(floor_num: int) -> void:
	"""Place this floor's authored chests. Floor 1-2 gear uses fixed cells so
	stair-layout work (lane/cave-stairs-far-apart) cannot drag them onto a stair."""
	var chests: Variant = FirstDungeonLoot.floor_chests().get(floor_num, [])
	if not (chests is Array) or chests.is_empty():
		return
	var layout: Array = floor_layouts.get(floor_num, floor_layouts[1])
	var chest_taken: Dictionary = _sign_taken.duplicate()
	chest_taken.merge(Signpost.trigger_halo(spawn_points, TILE_SIZE, Signpost.TOUCH_SPAWNS))
	for raw in chests:
		if not (raw is Dictionary):
			continue
		var data: Dictionary = raw
		var chest_id := str(data.get("id", ""))
		if chest_id == "":
			continue
		if GameState and GameState.get_story_flag("chest_" + chest_id):
			continue
		var chest := TreasureChest.new()
		chest.chest_id = chest_id
		chest.contents_type = str(data.get("type", "item"))
		chest.contents_id = str(data.get("item", ""))
		chest.contents_amount = int(data.get("amount", 1))
		chest.gold_amount = int(data.get("gold", 0))
		if data.has("cell") and data["cell"] is Vector2i:
			chest.position = Signpost.floor_spot(layout, data["cell"], TILE_SIZE, chest_taken)
		else:
			# Floors 3-5 keep the legacy stairs-up offset; halo still blocks stair approaches.
			var pos: Vector2 = spawn_points.get("stairs_up", Vector2(8 * TILE_SIZE, 5 * TILE_SIZE))
			chest.position = Signpost.floor_spot(layout, Vector2i(pos / TILE_SIZE) + Vector2i(3, 0), TILE_SIZE, chest_taken)
		_sign_taken[Vector2i(chest.position / TILE_SIZE)] = true
		if bool(data.get("complaint", false)):
			chest.chest_opened.connect(_on_first_loot_chest_opened)
		transitions.add_child(chest)


func _on_first_loot_chest_opened(_contents: Dictionary) -> void:
	if not FirstDungeonLoot.try_fire_complaint():
		return
	# TreasureChest keeps "Found Steel Sword!" up for 2s. Let that land before the letterbox.
	_play_first_loot_complaint_after_loot()


func _play_first_loot_complaint_after_loot() -> void:
	await get_tree().create_timer(2.2).timeout
	if not is_instance_valid(self) or not is_inside_tree():
		return
	_play_first_loot_complaint()


func _play_first_loot_complaint() -> void:
	## Auto-play the beat once, on the chest open, so it is not only a later party-chat unlock.
	var director = null
	var game_loop = get_node_or_null("/root/GameLoop")
	if game_loop and game_loop.has_method("get_cutscene_director"):
		director = game_loop.get_cutscene_director()
	var created := false
	if director == null or not director.has_method("play_cutscene"):
		director = CutsceneDirector.new()
		add_child(director)
		created = true
	if created:
		director.cutscene_finished.connect(func(_id: String):
			if is_instance_valid(director):
				director.queue_free()
		, CONNECT_ONE_SHOT)
	director.play_cutscene(FirstDungeonLoot.CHAT_ID)


# (Tick 106: removed dead _on_boss_defeated. No caller anywhere — the same
# class of dead code as DragonCave._on_boss_defeated (removed in tick 105).
# The actual flag-setting work happens via GameLoop._apply_pending_boss_defeat
# reading the pending_boss_defeat spec assembled in _trigger_boss above. The
# world1_rat_king_defeat cutscene plays via GameLoop._get_pending_story_cutscene
# gating on cutscene_flag_rat_king_defeated in whispering_cave.)


func _load_boss_state() -> void:
	"""Load boss defeated state from GameState"""
	var game_state = get_node_or_null("/root/GameState")
	if game_state:
		## Tick 154: read from game_constants["dungeon_flags"]
		## (party-leader-independent). Fall back to legacy
		## player_party[0] location for save-format migration.
		var flags: Dictionary = {}
		if game_state.game_constants.has("dungeon_flags"):
			flags = game_state.game_constants["dungeon_flags"]
		elif game_state.player_party.size() > 0 and game_state.player_party[0].has("dungeon_flags"):
			flags = game_state.player_party[0]["dungeon_flags"]
		boss_defeated = flags.get("cave_rat_king_defeated", false)


func _save_boss_state() -> void:
	"""Save boss defeated state to GameState"""
	var game_state = get_node_or_null("/root/GameState")
	if game_state:
		## Tick 154: write to game_constants["dungeon_flags"] so the
		## flag survives a party-leader change.
		if not game_state.game_constants.has("dungeon_flags"):
			game_state.game_constants["dungeon_flags"] = {}
		game_state.game_constants["dungeon_flags"]["cave_rat_king_defeated"] = true


func _setup_player() -> void:
	player = OverworldPlayerScript.new()
	player.name = "Player"
	player.position = spawn_points.get("default", Vector2(400, 544))
	player.set_job("fighter")
	player._is_interior = true  # Dungeons always use interior speed
	add_child(player)
	# .605 gave every DragonCave a light that follows the player; this cave extends Node2D and was left dark.
	if lighting:
		lighting.add_player_light(player)


func _setup_camera() -> void:
	camera = Camera2D.new()
	camera.name = "Camera"
	player.add_child(camera)
	camera.make_current()

	# Zoom in for larger sprites (2x)
	camera.zoom = Vector2(2.0, 2.0)

	var map_pixel_width = MAP_WIDTH * TILE_SIZE
	var map_pixel_height = MAP_HEIGHT * TILE_SIZE

	# Normal camera limits to map bounds
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = map_pixel_width
	camera.limit_bottom = map_pixel_height

	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 8.0


func _setup_controller() -> void:
	controller = OverworldControllerScript.new()
	controller.name = "Controller"
	controller.player = player
	controller.encounter_enabled = true
	controller.current_area_id = "whispering_cave_f1"

	# Configure initial floor (floor 1)
	_update_floor_encounters(current_floor)

	controller.battle_triggered.connect(_on_battle_triggered)
	controller.menu_requested.connect(_on_menu_requested)

	add_child(controller)


func _on_transition_triggered(target_map: String, spawn_point: String) -> void:
	# Clear the persisted floor when the player walks back to the overworld
	# — re-entering the cave should start from floor 1, not pop them
	# back to whichever floor they previously left at.
	if target_map != "" and target_map != "whispering_cave" and GameState:
		GameState.game_constants.erase("whispering_cave_floor")
	area_transition.emit(target_map, spawn_point)


func _on_battle_triggered(enemies: Array) -> void:
	battle_triggered.emit(enemies)


func _on_menu_requested() -> void:
	pass


## Spawn player at a specific spawn point
func spawn_player_at(spawn_name: String) -> void:
	if spawn_points.has(spawn_name):
		player.teleport(spawn_points[spawn_name])
		player.reset_step_count()


## Resume exploration
func resume() -> void:
	controller.resume_exploration()


## Pause exploration
func pause() -> void:
	controller.pause_exploration()


## Set the player's job
func set_player_job(job_name: String) -> void:
	if player:
		player.set_job(job_name)


## Set the player's appearance from the party leader
func set_player_appearance(leader) -> void:
	if player and player.has_method("set_appearance_from_leader"):
		player.set_appearance_from_leader(leader)


## Mirrors DragonCave's rig. Same ambient constant and the same landmark-earns-a-torch rule,
## so the first cave reads like the rest of the game's caves rather than like a lit room.
func _setup_lighting() -> void:
	lighting = DungeonLightingScript.new()
	lighting.name = "Lighting"
	lighting.ambient = DungeonLightingScript.CAVE_AMBIENT
	add_child(lighting)


## Base torch. Mirrors DragonCave's seam so a retune of the W1 flame reaches this cave too.
func _get_torch_tint() -> Color:
	return DungeonLightingScript.TORCH_TINT


## Landmarks earn a torch: the way in, the way on, the treasure, the boss.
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

func _exit_tree() -> void:
	# Leaving the cave must not leave a floor-2 latch on the autoload for the next map.
	if EncounterSystem and EncounterSystem.has_method("clear_dungeon_depth"):
		if EncounterSystem.current_dungeon_id == "whispering_cave":
			EncounterSystem.clear_dungeon_depth()
